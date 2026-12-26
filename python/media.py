"""Network and transfer code. All YouTube handling runs inside the phone process."""
import re
import time
from pathlib import Path
from urllib.parse import parse_qs, urlsplit
from urllib.request import urlopen

MEDIA = {'.mp4', '.m4v', '.mov', '.m4a', '.mp3', '.aac', '.wav', '.aiff', '.caf'}
AUDIO = MEDIA - {'.mp4', '.m4v', '.mov'}
VIDEO_ID = re.compile(r'[\w-]{11}', re.ASCII)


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


def formats(available, quality):
    """Prefer a playable progressive file on ties. Use AVFoundation for split tracks."""
    usable = [f for f in available if not f.get('has_drm') and f.get('url')
              and f.get('protocol') in ('https', 'm3u8_native', 'm3u8')]

    def aac(f):
        return (f.get('acodec') or '').startswith(('mp4a', 'aac'))

    audio = [f for f in usable if aac(f) and f.get('vcodec') == 'none' and f.get('ext') in ('m4a', 'mp4')]
    best_audio = max(audio, default=None, key=lambda f: (f['protocol'] == 'https', f.get('abr') or 0))
    if quality == 'audio':
        if best_audio:
            return [best_audio]
        raise ValueError('No AAC audio track available. Try a video quality.')
    video = [f for f in usable if f.get('ext') == 'mp4' and (f.get('vcodec') or '').startswith(('avc', 'h264'))
             and (f.get('height') or 0) <= int(quality) and (aac(f) or (best_audio and f.get('acodec') == 'none'))]
    if not video:
        raise ValueError('No compatible H.264 stream at this quality. Try another resolution or import a file.')
    first = max(video, key=lambda f: (f.get('height') or 0, aac(f), f['protocol'] == 'https', f.get('fps') or 0))
    return [first] if aac(first) else [first, best_audio]


def fetch(item, folder, report, should_stop=None):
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
        selected = formats(data.get('formats', []), item['quality'])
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
        metadata['chapters'] = [{'at': int(c['start_time']), 'label': c['title']}
                                for c in data.get('chapters') or [] if c.get('title')]
        return result, metadata
