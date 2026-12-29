# Original work by Mateooo93 and contributors. See ATTRIBUTION.md for GPLv3 section 7(b) attribution terms.
"""Network and transfer code. All YouTube handling runs inside the phone process."""
import json
import re
import shutil
import sys
import time
import zipfile
from pathlib import Path
from urllib.parse import parse_qs, urlsplit
from urllib.request import Request, urlopen

MEDIA = {'.mp4', '.m4v', '.mov', '.m4a', '.mp3', '.aac', '.wav', '.aiff', '.caf'}
AUDIO = MEDIA - {'.mp4', '.m4v', '.mov'}
VIDEO_ID = re.compile(r'[\w-]{11}', re.ASCII)

LANG_NAMES = {
    'original': 'Original',
    'en': 'English',
    'fr': 'French',
    'es': 'Spanish',
    'ar': 'Arabic',
    'de': 'German',
    'it': 'Italian',
    'pt': 'Portuguese',
    'ja': 'Japanese',
    'ko': 'Korean',
    'hi': 'Hindi',
    'ru': 'Russian',
    'zh': 'Chinese',
    'nl': 'Dutch',
    'pl': 'Polish',
    'tr': 'Turkish',
    'sv': 'Swedish',
    'id': 'Indonesian',
    'vi': 'Vietnamese',
    'uk': 'Ukrainian',
}


def norm_lang(code):
    raw = str(code or '').strip().lower().replace('_', '-')
    if not raw or raw in ('orig', 'original', 'default', 'und'):
        return 'original'
    return raw.split('-')[0]


def lang_label(code):
    base = norm_lang(code)
    return LANG_NAMES.get(base, base.upper())


def is_original_track(fmt):
    note = str(fmt.get('format_note') or '').lower()
    if 'original' in note:
        return True
    pref = fmt.get('language_preference')
    if pref is not None and pref >= 10:
        return True
    return False


def is_dubbed_track(fmt):
    note = str(fmt.get('format_note') or '').lower()
    if 'dubbed' in note or 'auto-dubbed' in note:
        return True
    pref = fmt.get('language_preference')
    if pref is not None and pref < 0:
        return True
    return False


def audio_lang_score(fmt, preferred_lang='original'):
    pref = norm_lang(preferred_lang)
    track_lang = str(fmt.get('language') or '').strip().lower().replace('_', '-')
    track_base = track_lang.split('-')[0] if track_lang else ''
    orig = is_original_track(fmt)
    dubbed = is_dubbed_track(fmt)

    if pref == 'original':
        if orig:
            return 5
        if not dubbed and not track_base:
            return 4
        if not dubbed:
            # Prefer non-dubbed tracks over auto-dubbed tracks; break ties toward English if unmarked.
            return 3 if track_base == 'en' else 2.5
        return 1 if track_base == 'en' else 0

    if track_lang == pref or track_base == pref:
        return 6 if orig else 5
    if orig:
        return 3
    if not dubbed:
        return 2
    return 0


def list_audio_languages(available):
    seen = {}
    for f in available or []:
        if f.get('has_drm') or not f.get('url'):
            continue
        if not (f.get('acodec') or '').startswith(('mp4a', 'aac')):
            continue
        if f.get('vcodec') != 'none' and f.get('acodec') == 'none':
            continue
        raw = str(f.get('language') or '').strip().lower().replace('_', '-')
        base = raw.split('-')[0] if raw and raw != 'und' else ''
        orig = is_original_track(f)
        dubbed = is_dubbed_track(f)
        if not base and not orig:
            continue
        key = base or 'original'
        label = lang_label(key)
        if orig:
            label = f"{label} (Original)" if base else "Original"
        elif dubbed:
            label = f"{label} (Dubbed)"
        entry = seen.get(key)
        if not entry or (orig and not entry['isOriginal']):
            seen[key] = {'code': key, 'label': label, 'isOriginal': orig}
    langs = sorted(seen.values(), key=lambda x: (not x['isOriginal'], x['label']))
    return langs


def parse_query(text):
    text = text.strip()
    if not text:
        raise ValueError('Enter a search or video link.')
    if re.fullmatch(r'@[\w.-]{2,100}', text):
        return 'channel', 'https://www.youtube.com/' + text + '/videos'
    url = urlsplit(text if '://' in text else 'https://' + text)
    host = (url.hostname or '').lower()
    parts = url.path.strip('/').split('/')
    query = parse_qs(url.query)
    if host in ('youtu.be', 'youtube.com', 'm.youtube.com', 'www.youtube.com', 'music.youtube.com'):
        playlist = query.get('list', [''])[0]
        video = query.get('v', [''])[0]
        if host == 'youtu.be' and parts and parts[0]:
            video = parts[0]
        elif len(parts) > 1 and parts[0] in ('live', 'shorts', 'embed'):
            video = parts[1]
        # Explicit playlist URL (/playlist?list=...) takes priority
        if parts and parts[0] == 'playlist' and re.fullmatch(r'[A-Za-z0-9_-]{2,100}', playlist):
            return 'playlist', 'https://www.youtube.com/playlist?list=' + playlist
        if VIDEO_ID.fullmatch(video):
            return 'video', video
        if re.fullmatch(r'[A-Za-z0-9_-]{2,100}', playlist):
            return 'playlist', 'https://www.youtube.com/playlist?list=' + playlist
        if parts and re.fullmatch(r'@[\w.-]{2,100}', parts[0]):
            return 'channel', 'https://www.youtube.com/' + parts[0] + '/videos'
        if len(parts) > 1 and parts[0] == 'channel' and re.fullmatch(r'UC[\w-]{22}', parts[1]):
            return 'channel', 'https://www.youtube.com/channel/' + parts[1] + '/videos'
        raise ValueError('Paste a video, playlist or channel link.')
    if '://' in text:
        if url.scheme == 'https' and host and Path(url.path).suffix.lower() in MEDIA:
            return 'direct', text
        raise ValueError('Use a YouTube link or a direct HTTPS audio or video file.')
    return 'search', 'ytsearch24:' + text


def youtube_url(video):
    if not VIDEO_ID.fullmatch(video):
        raise ValueError('Invalid YouTube video ID.')
    return 'https://www.youtube.com/watch?v=' + video


class Quiet:
    def debug(self, *_): pass
    def warning(self, *_): pass
    def error(self, *_): pass


def client(**options):
    from yt_dlp import YoutubeDL
    return YoutubeDL({
        'logger': Quiet(), 'noprogress': True, 'quiet': True, 'cachedir': False,
        'socket_timeout': 18, 'retries': 3, 'fragment_retries': 3, 'js_runtimes': {},
        'hls_prefer_native': True, 'fixup': 'never', 'noplaylist': True, 'color': 'no_color', **options,
    })


def describe(info):
    vid = info.get('id') or ''
    up = str(info.get('upload_date') or '')
    if not up and info.get('timestamp'):
        try:
            up = time.strftime('%Y%m%d', time.gmtime(int(info['timestamp'])))
        except Exception:
            up = ''
    return {
        'video': vid,
        'title': info.get('title') or vid,
        'channelId': info.get('channel_id') or '',
        'channel': info.get('channel') or info.get('uploader') or '',
        'duration': int(info.get('duration') or 0),
        'views': int(info.get('view_count') or 0),
        'uploadDate': up,
    }


def lookup(text):
    kind, query = parse_query(text)
    if kind == 'direct':
        return '', [{'direct': query, 'title': Path(urlsplit(query).path).name, 'channel': urlsplit(query).hostname}]
    if kind == 'video':
        query = youtube_url(query)
    limit = 36 if kind == 'channel' else 200
    opts = {'extract_flat': 'in_playlist', 'playlistend': limit, 'ignore_no_formats_error': True}
    if kind in ('playlist', 'channel'):
        opts['noplaylist'] = False
    with client(**opts) as ydl:
        data = ydl.extract_info(query, download=False)
        raw_entries = data.get('entries', [data]) or []
        items = []
        for v in raw_entries:
            if not v:
                continue
            vid = v.get('id', '')
            title = v.get('title') or ''
            if title in ('[Deleted video]', '[Private video]'):
                continue
            if VIDEO_ID.fullmatch(vid):
                items.append(describe(v))
        return (data.get('title') or '') if kind in ('playlist', 'channel') else '', items


def formats(available, quality, preferred_lang='original'):
    """Prefer the requested/original audio track; use AVFoundation to join split tracks."""
    usable = [f for f in available if not f.get('has_drm') and f.get('url')
              and f.get('protocol') in ('https', 'm3u8_native', 'm3u8')]

    def aac(f):
        return (f.get('acodec') or '').startswith(('mp4a', 'aac'))

    audio = [f for f in usable if aac(f) and f.get('vcodec') == 'none' and f.get('ext') in ('m4a', 'mp4')]
    best_audio = max(
        audio,
        default=None,
        key=lambda f: (
            audio_lang_score(f, preferred_lang),
            f['protocol'] == 'https',
            f.get('abr') or 0,
        ),
    )
    if quality == 'audio':
        if best_audio:
            return [best_audio]
        raise ValueError('No AAC audio track available. Try a video quality.')
    video = [f for f in usable if f.get('ext') == 'mp4' and (f.get('vcodec') or '').startswith(('avc', 'h264'))
             and (f.get('height') or 0) <= int(quality) and (aac(f) or (best_audio and f.get('acodec') == 'none'))]
    if not video:
        raise ValueError('No compatible H.264 stream at this quality. Try another resolution or import a file.')

    # Avoid picking a progressive MP4 whose audio is a wrong/dubbed language when a better M4A track exists.
    best_audio_score = audio_lang_score(best_audio, preferred_lang) if best_audio else -1

    def video_key(f):
        has_good_embedded_audio = aac(f) and (
            best_audio is None or audio_lang_score(f, preferred_lang) >= best_audio_score
        )
        return (
            f.get('height') or 0,
            has_good_embedded_audio,
            f['protocol'] == 'https',
            f.get('fps') or 0,
        )

    first = max(video, key=video_key)
    if aac(first) and (best_audio is None or audio_lang_score(first, preferred_lang) >= best_audio_score):
        return [first]
    return [first, best_audio]


def fetch_audio_languages(video_id):
    url = youtube_url(video_id)
    with client() as ydl:
        data = ydl.extract_info(url, download=False)
        return list_audio_languages(data.get('formats', []))


def ytdlp_version():
    try:
        from yt_dlp import version as ytdlp_ver
        return str(getattr(ytdlp_ver, '__version__', 'unknown'))
    except Exception:
        return 'unknown'


def check_ytdlp_update():
    current = ytdlp_version()
    req = Request(
        'https://api.github.com/repos/yt-dlp/yt-dlp/releases/latest',
        headers={'User-Agent': 'OffTube-iOS/2.1', 'Accept': 'application/vnd.github+json'},
    )
    with urlopen(req, timeout=15) as resp:
        data = json.loads(resp.read().decode('utf-8'))
    latest = str(data.get('tag_name') or '').lstrip('v')
    has_update = bool(latest and latest != current)
    dl_url = 'https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp'
    for asset in data.get('assets') or []:
        if asset.get('name') == 'yt-dlp' and asset.get('browser_download_url'):
            dl_url = asset['browser_download_url']
            break
    return {'current': current, 'latest': latest or current, 'hasUpdate': has_update, 'downloadUrl': dl_url}


def install_ytdlp_update(override_dir, stage_dir):
    info = check_ytdlp_update()
    override_path = Path(override_dir)
    stage_path = Path(stage_dir)
    tmp_zip = stage_path / 'yt-dlp-update.zip'
    extract_tmp = stage_path / 'yt-dlp-extract'
    stage_path.mkdir(parents=True, exist_ok=True)
    shutil.rmtree(extract_tmp, ignore_errors=True)
    extract_tmp.mkdir(parents=True, exist_ok=True)

    try:
        req = Request(info['downloadUrl'], headers={'User-Agent': 'OffTube-iOS/2.1'})
        with urlopen(req, timeout=45) as resp, tmp_zip.open('wb') as out:
            shutil.copyfileobj(resp, out, 256 * 1024)
        if not zipfile.is_zipfile(tmp_zip):
            raise ValueError('Downloaded yt-dlp archive was invalid.')
        with zipfile.ZipFile(tmp_zip) as zf:
            for name in zf.namelist():
                if name.startswith(('yt_dlp/', 'yt_dlp_ejs/')) and '..' not in Path(name).parts:
                    zf.extract(name, extract_tmp)
        if not (extract_tmp / 'yt_dlp' / 'YoutubeDL.py').is_file():
            raise ValueError('Updated yt-dlp package is missing core files.')
        old_backup = stage_path / 'yt-dlp-old'
        shutil.rmtree(old_backup, ignore_errors=True)
        if override_path.exists():
            override_path.replace(old_backup)
        extract_tmp.replace(override_path)
        shutil.rmtree(old_backup, ignore_errors=True)

        # Hot-reload pure-Python yt_dlp inside the running process.
        override_str = str(override_path)
        sys.path[:] = [p for p in sys.path if p != override_str]
        sys.path.insert(0, override_str)
        for mod_name in [k for k in sys.modules if k == 'yt_dlp' or k.startswith(('yt_dlp.', 'yt_dlp_ejs'))]:
            sys.modules.pop(mod_name, None)

        new_ver = ytdlp_version()
        return {'current': new_ver, 'latest': new_ver, 'hasUpdate': False, 'updated': True}
    finally:
        tmp_zip.unlink(missing_ok=True)
        shutil.rmtree(extract_tmp, ignore_errors=True)


def fetch(item, folder, report, should_stop=None, preferred_lang='original'):
    start = time.monotonic()
    last = -1

    def check_stop():
        if should_stop and should_stop():
            raise InterruptedError('Stopped')

    def update(percent, speed=0, eta=0, force=False):
        nonlocal last
        check_stop()
        elapsed = time.monotonic() - start
        if force or elapsed - last >= 0.30:
            report(percent, speed=speed, eta=eta)
            last = elapsed

    check_stop()
    if item.get('direct'):
        url = item['direct']
        if parse_query(url)[0] != 'direct':
            raise ValueError('Invalid file link.')
        dest = folder / ('media' + Path(urlsplit(url).path).suffix.lower())
        with urlopen(url, timeout=25) as response, dest.open('wb') as out:
            if urlsplit(response.url).scheme != 'https' or response.headers.get_content_type() == 'text/html':
                raise ValueError('This link did not return media.')
            total = int(response.headers.get('Content-Length') or 0)
            while True:
                check_stop()
                chunk = response.read(128 * 1024)
                if not chunk:
                    break
                out.write(chunk)
                elapsed = max(0.01, time.monotonic() - start)
                spd = out.tell() / elapsed
                eta = int((total - out.tell()) / spd) if total and spd > 0 else 0
                update(min(99, out.tell() * 100 // total) if total else 0, speed=int(spd), eta=eta)
            if total and out.tell() != total:
                raise ValueError('Transfer interrupted. Retry to download again.')
        return [dest], {}

    url = youtube_url(item['video'])
    with client() as ydl:
        check_stop()
        data = ydl.extract_info(url, download=False)
        check_stop()
        if data.get('is_live'):
            raise ValueError('Wait for the live stream to finish before saving it.')
        lang_pref = item.get('audioLang') or preferred_lang or 'original'
        available_formats = data.get('formats', [])
        selected = formats(available_formats, item['quality'], preferred_lang=lang_pref)
        chosen_audio_fmt = selected[-1] if selected else {}
        chosen_lang = norm_lang(chosen_audio_fmt.get('language') or ('original' if is_original_track(chosen_audio_fmt) else ''))
        result = []
        for i, fmt in enumerate(selected):
            check_stop()
            update(100 * i // len(selected), force=True)

            def progress(status):
                check_stop()
                total = status.get('total_bytes') or status.get('total_bytes_estimate') or 0
                fraction = min(1, (status.get('downloaded_bytes') or 0) / total) if total else 0
                spd = int(status.get('speed') or 0)
                eta = int(status.get('eta') or 0)
                update(int(98 * (i + fraction) / len(selected)), speed=spd, eta=eta)

            dest = folder / ('track' + str(i) + ('.m4a' if fmt.get('vcodec') == 'none' else '.mp4'))
            with client(progress_hooks=[progress]) as dl:
                info = {**data, **fmt}
                info.pop('requested_formats', None)
                info.pop('requested_downloads', None)
                success, _ = dl.dl(str(dest), info)
                check_stop()
                if not success or not dest.is_file():
                    raise ValueError('Download did not finish. Tap retry.')
            result.append(dest)
        metadata = describe(data)
        metadata['audioLanguage'] = chosen_lang
        metadata['audioLanguages'] = list_audio_languages(available_formats)
        metadata['chapters'] = [{'at': int(c['start_time']), 'label': c['title']}
                                for c in data.get('chapters') or [] if c.get('title')]
        return result, metadata
