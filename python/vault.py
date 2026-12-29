# Original work by Mateooo93 and contributors. See ATTRIBUTION.md for GPLv3 section 7(b) attribution terms.
"""Serialized library operations, with separate workers for search and file transfers."""
import base64
import json
import os
import shutil
import sqlite3
import threading
import time
import uuid
import zipfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import media


def new_id():
    return uuid.uuid4().hex


def clean_metadata(data):
    out = {k: str(data.get(k) or '')[:limit] for k, limit in
           [('title', 400), ('channel', 200), ('notes', 50000), ('tags', 2000), ('uploadDate', 32),
            ('audioLanguage', 20)]}
    for key in ('resume', 'duration', 'views'):
        out[key] = max(0, min(int(data.get(key) or 0), 10_000_000_000 if key == 'views' else 31536000))
    for key in ('favorite', 'later', 'watched'):
        out[key] = bool(data.get(key))
    for key in ('bookmarks', 'chapters'):
        out[key] = [{'at': max(0, int(x['at'])), 'label': str(x['label'])[:200]}
                    for x in data.get(key, [])[:1000]]
    langs = []
    for entry in data.get('audioLanguages', [])[:60]:
        if isinstance(entry, dict) and entry.get('code'):
            langs.append({
                'code': str(entry['code'])[:16],
                'label': str(entry.get('label') or entry['code'])[:60],
                'isOriginal': bool(entry.get('isOriginal')),
            })
    out['audioLanguages'] = langs
    return out


class Vault:
    def __init__(self, path, send):
        self.home = Path(path)
        self.files = self.home / 'Media'
        self.stage = self.home / 'Transfers'
        for folder in (self.files, self.stage):
            folder.mkdir(parents=True, exist_ok=True)
        self.send = send
        self.lock = threading.RLock()
        self.network = ThreadPoolExecutor(3)
        self.searches = ThreadPoolExecutor(1)
        self.imports = ThreadPoolExecutor(1)
        self.db = sqlite3.connect(self.home / 'OffTube.sqlite', check_same_thread=False)
        self.db.execute('CREATE TABLE IF NOT EXISTS vault (id TEXT PRIMARY KEY, data TEXT NOT NULL)')
        self.items = {key: json.loads(value) for key, value in self.db.execute('SELECT * FROM vault')}
        self.settings = self.items.pop('settings', {
            'offline': False, 'theme': 'obsidian', 'lists': [],
            'defaultQuality': '720', 'maxConcurrent': 2, 'history': [],
            'audioLanguage': 'original'
        })
        self.jobs = self.items.pop('jobs', {})
        self.settings.setdefault('channels', {})
        self.settings.setdefault('defaultQuality', '720')
        self.settings.setdefault('maxConcurrent', 2)
        self.settings.setdefault('history', [])
        self.settings.setdefault('audioLanguage', 'original')
        self.override_dir = self.home / 'ytdlp_override'
        self.exports = {}
        self.stop_flags = {}
        for job in self.jobs.values():
            if job['status'] != 'error':
                job.update(status='paused', speed=0, eta=0)
        self.search_id = None
        self.running = set()

    def save(self, *keys):
        with self.lock, self.db:
            for key in keys:
                value = self.settings if key == 'settings' else self.jobs if key == 'jobs' else self.items.get(key)
                if value is None:
                    self.db.execute('DELETE FROM vault WHERE id=?', (key,))
                else:
                    self.db.execute('REPLACE INTO vault VALUES (?,?)', (key, json.dumps(value)))

    def emit(self, event, **data):
        self.send(json.dumps(dict(event=event, **data), allow_nan=False))

    def error(self, exc):
        self.emit('notice', text=str(exc)[:280] or 'Could not complete the request.')

    def state(self):
        self.emit(
            'state',
            items=list(self.items.values()),
            settings=self.settings,
            jobs=list(self.jobs.values()),
            ytdlpVersion=media.ytdlp_version(),
        )

    def changes(self):
        self.save('jobs')
        self.emit('jobs', jobs=list(self.jobs.values()))

    def signal_stop(self, key):
        ev = self.stop_flags.get(key)
        if ev:
            ev.set()

    def add(self, source, metadata, lists=(), job=None):
        if not source.stat().st_size:
            raise ValueError('This file is empty.')
        key = new_id()
        name = key + source.suffix.lower()
        info = clean_metadata(metadata)
        target = self.files / name
        source.replace(target)
        self.items[key] = dict(info, id=key, size=target.stat().st_size, name=name,
                               audio=target.suffix in media.AUDIO, lists=list(lists),
                               added=time.time(), played=time.time() if info['resume'] else 0,
                               videoId=str(metadata.get('video') or '')[:20])
        old = self.jobs.pop(job, None)
        try:
            self.save(key, 'jobs', 'settings')
        except Exception:
            self.items.pop(key)
            if old:
                self.jobs[job] = old
            target.replace(source)
            raise
        self.state()
        self.emit('probe', path=str(target), id=key, thumb=str(self.files / (key + '.jpg')))
        self.emit('notice', text='Saved ' + info['title'])

    def import_file(self, path):
        try:
            if path.suffix.lower() == '.offtube':
                with zipfile.ZipFile(path) as archive:
                    if archive.getinfo('info.json').file_size > 1_000_000:
                        raise ValueError('Invalid OffTube metadata.')
                    data = json.loads(archive.read('info.json'))
                    target = self.stage / (new_id() + '.mp4')
                    try:
                        with archive.open('media.mp4') as src, target.open('wb') as dst:
                            shutil.copyfileobj(src, dst, 1024 * 1024)
                        with self.lock:
                            names = [str(n)[:80] for n in data.get('lists', [])[:100] if n]
                            clean_metadata(data)
                            self.settings['lists'] = list(dict.fromkeys(self.settings['lists'] + names))
                            self.add(target, data, names)
                    finally:
                        target.unlink(missing_ok=True)
            elif path.suffix.lower() in media.MEDIA:
                with self.lock:
                    self.add(path, {'title': path.stem, 'channel': 'Files'})
            else:
                raise ValueError('Choose an MP4, MOV, M4A, MP3 or .offtube file.')
        except Exception as exc:
            self.error(exc)

    def lookup(self, query, token):
        try:
            kind, target = media.parse_query(query)
            title, items = media.lookup(query)
            with self.lock:
                if token == self.search_id:
                    self.emit('results', kind=kind, title=title, items=items,
                              channel=target if kind == 'channel' else '',
                              playlistUrl=target if kind == 'playlist' else '')
        except Exception as exc:
            with self.lock:
                if token == self.search_id:
                    self.emit('results', kind='', title='', items=[], error=str(exc)[:280])

    def enqueue(self, row, quality, playlist, audio_lang=None):
        if quality not in ('360', '480', '720', '1080', 'audio'):
            raise ValueError('Pick a video quality.')
        lang = media.norm_lang(audio_lang or row.get('audioLang') or self.settings.get('audioLanguage') or 'original')
        job = dict(
            id=new_id(),
            title=str(row.get('title') or 'Untitled')[:400],
            channel=str(row.get('channel') or '')[:200],
            quality=quality, status='queued', percent=0, speed=0, eta=0,
            playlist=playlist, error='',
            audioLang=lang,
            duration=int(row.get('duration') or 0),
            views=int(row.get('views') or 0),
            uploadDate=str(row.get('uploadDate') or '')[:32],
        )
        if row.get('direct'):
            if media.parse_query(row['direct'])[0] != 'direct':
                raise ValueError('Invalid media link.')
            job['direct'] = row['direct']
        else:
            media.youtube_url(row['video'])
            job['video'] = row['video']
        self.jobs[job['id']] = job

    def pump(self):
        if self.settings['offline']:
            return
        limit = max(1, min(3, int(self.settings.get('maxConcurrent') or 2)))
        for key, job in list(self.jobs.items()):
            if len(self.running) >= limit:
                break
            if job['status'] == 'queued' and key not in self.running:
                self.running.add(key)
                stop_ev = threading.Event()
                self.stop_flags[key] = stop_ev
                job.update(status='saving', speed=0, eta=0, error='')
                self.network.submit(self.download, key, job.copy(), stop_ev)
        self.changes()

    def finish(self, key, failure=None):
        self.running.discard(key)
        self.stop_flags.pop(key, None)
        job = self.jobs.get(key)
        if not job:
            shutil.rmtree(self.stage / key, ignore_errors=True)
        elif isinstance(failure, InterruptedError) or job['status'] == 'paused':
            job.update(status='paused', speed=0, eta=0)
        elif failure and job['status'] in ('saving', 'joining'):
            job.update(status='error', speed=0, eta=0, error=str(failure)[:260])
        self.changes()
        self.pump()

    def download(self, key, job, stop_ev):
        def should_stop():
            return stop_ev.is_set()

        def report(percent, speed=0, eta=0):
            with self.lock:
                if stop_ev.is_set() or key not in self.jobs or self.jobs[key]['status'] != 'saving':
                    raise InterruptedError('Stopped')
                self.jobs[key]['percent'] = percent
                self.jobs[key]['speed'] = speed
                self.jobs[key]['eta'] = eta
                self.emit('progress', id=key, percent=percent, speed=speed, eta=eta)

        folder = self.stage / key
        try:
            report(0)
            folder.mkdir(exist_ok=True)
            files, meta = media.fetch(job, folder, report, should_stop=should_stop)
            with self.lock:
                if stop_ev.is_set() or key not in self.jobs or self.jobs[key]['status'] != 'saving':
                    raise InterruptedError('Stopped')
                report(99)
                self.jobs[key].update(meta)
                if len(files) == 2:
                    self.jobs[key].update(status='joining', speed=0, eta=0)
                    self.changes()
                    self.emit('join', id=key, video=str(files[0]), audio=str(files[1]),
                              output=str(folder / 'movie.mp4'))
                    return
                self.register(key, files[0])
        except Exception as exc:
            with self.lock:
                self.finish(key, exc)

    def register(self, key, source):
        data = self.jobs[key]
        lists = [data['playlist']] if data['playlist'] in self.settings['lists'] else []
        self.add(source, data, lists, key)
        self.finish(key)

    def handle(self, payload):
        try:
            with self.lock:
                self.command(json.loads(payload))
        except Exception as exc:
            self.error(exc)

    def command(self, msg):
        op, key = msg['op'], msg.get('id')
        item = self.items.get(key)
        if op == 'ready':
            self.state()
        elif op == '_import':
            self.imports.submit(self.import_file, Path(msg['path']))
        elif op == '_joined':
            try:
                if key in self.jobs and self.jobs[key]['status'] == 'joining':
                    if msg.get('error'):
                        raise ValueError(msg['error'])
                    self.register(key, self.stage / key / 'movie.mp4')
                else:
                    self.finish(key)
            except Exception as exc:
                self.finish(key, exc)
        elif op == 'settings':
            for k in ('theme', 'offline', 'defaultQuality', 'audioLanguage'):
                if k in msg:
                    self.settings[k] = msg[k]
            if 'maxConcurrent' in msg:
                self.settings['maxConcurrent'] = max(1, min(3, int(msg['maxConcurrent'])))
            if self.settings['offline']:
                self.search_id = None
                for jid, job in list(self.jobs.items()):
                    if job['status'] in ('saving', 'queued'):
                        job.update(status='paused', speed=0, eta=0)
                        self.signal_stop(jid)
            else:
                self.pump()
            self.save('settings', 'jobs')
            self.state()
        elif op == 'clearHistory':
            self.settings['history'] = []
            self.save('settings')
            self.state()
        elif op == 'channel':
            kind, url = media.parse_query(msg['url'])
            if kind != 'channel':
                raise ValueError('Please use a channel link.')
            channels = self.settings['channels']
            if msg.get('remove'):
                channels.pop(url, None)
            else:
                channels[url] = msg['name'][:120] or url
            self.save('settings')
            self.state()
        elif op == '_exported':
            path, data = self.exports.pop(key)
            try:
                if msg.get('error'):
                    raise ValueError(msg['error'])
                self.add(path, data)
            finally:
                path.unlink(missing_ok=True)
        elif op == 'list':
            name = msg['name'].strip()[:80]
            if not name:
                raise ValueError('Give the playlist a name.')
            if msg.get('remove'):
                if name in self.settings['lists']:
                    self.settings['lists'].remove(name)
                for v in self.items.values():
                    v['lists'] = [n for n in v['lists'] if n != name]
                for job in self.jobs.values():
                    if job['playlist'] == name:
                        job['playlist'] = ''
                self.save('settings', 'jobs', *self.items)
            elif msg.get('rename'):
                new_name = str(msg['rename']).strip()[:80]
                if not new_name:
                    raise ValueError('Enter a new playlist name.')
                if name in self.settings['lists'] and new_name != name:
                    self.settings['lists'] = [new_name if n == name else n for n in self.settings['lists']]
                    for v in self.items.values():
                        v['lists'] = [new_name if n == name else n for n in v['lists']]
                    for job in self.jobs.values():
                        if job['playlist'] == name:
                            job['playlist'] = new_name
                    self.save('settings', 'jobs', *self.items)
            elif name not in self.settings['lists']:
                self.settings['lists'].append(name)
                self.save('settings')
            self.state()
        elif op == 'checkYtdlpUpdate':
            def run_check():
                try:
                    info = media.check_ytdlp_update()
                    self.emit('ytdlpStatus', **info)
                except Exception as exc:
                    self.emit('ytdlpStatus', current=media.ytdlp_version(), error=str(exc)[:220])
            self.searches.submit(run_check)
        elif op == 'updateYtdlp':
            def run_update():
                try:
                    self.emit('notice', text='Updating yt-dlp engine…')
                    info = media.install_ytdlp_update(self.override_dir, self.stage)
                    self.emit('ytdlpStatus', **info)
                    self.emit('notice', text=f"yt-dlp updated to {info['current']}")
                except Exception as exc:
                    self.emit('ytdlpStatus', current=media.ytdlp_version(), error=str(exc)[:220])
                    self.error(exc)
            self.searches.submit(run_update)
        elif op == 'fetchAudioTracks':
            vid = str(msg.get('video') or '')
            item_id = key
            def run_tracks():
                try:
                    langs = media.fetch_audio_languages(vid)
                    with self.lock:
                        if item_id in self.items:
                            self.items[item_id]['audioLanguages'] = langs
                            self.save(item_id)
                    self.emit('audioTracks', id=item_id, video=vid, languages=langs)
                except Exception as exc:
                    self.error(exc)
            self.searches.submit(run_tracks)
        elif op in ('search', 'download', 'retry', 'watch', 'resumeAll', 'retryAll'):
            if self.settings['offline']:
                raise ValueError('Turn off Offline Mode in Settings first.')
            if op == 'search':
                q = str(msg['query']).strip()
                if q and not q.startswith(('http://', 'https://')):
                    hist = [h for h in self.settings.get('history', []) if h.lower() != q.lower()]
                    self.settings['history'] = [q] + hist[:13]
                    self.save('settings')
                self.search_id = new_id()
                self.searches.submit(self.lookup, q, self.search_id)
            elif op == 'watch':
                self.emit('browser', url=media.youtube_url(msg['video']))
            elif op == 'download':
                name = msg.get('playlist', '').strip()[:80]
                if name and name not in self.settings['lists']:
                    self.settings['lists'].append(name)
                    self.save('settings')
                audio_lang = msg.get('audioLang')
                for row in msg['rows'][:200]:
                    self.enqueue(row, msg['quality'], name, audio_lang=audio_lang)
                self.pump()
                self.state()
                self.emit('notice', text=f"Queued {min(200, len(msg['rows']))} download(s)")
            elif op == 'retry':
                job = self.jobs.get(key)
                if job and job['status'] in ('paused', 'error'):
                    job.update(status='queued', error='', speed=0, eta=0)
                    self.pump()
            elif op == 'resumeAll':
                for job in self.jobs.values():
                    if job['status'] == 'paused':
                        job.update(status='queued', error='', speed=0, eta=0)
                self.pump()
            elif op == 'retryAll':
                for job in self.jobs.values():
                    if job['status'] in ('paused', 'error'):
                        job.update(status='queued', error='', speed=0, eta=0)
                self.pump()
        elif op == 'pause':
            job = self.jobs.get(key)
            if job and job['status'] in ('queued', 'saving', 'joining'):
                job.update(status='paused', speed=0, eta=0)
                self.signal_stop(key)
                self.changes()
                self.emit('notice', text='Paused download')
        elif op == 'pauseAll':
            for jid, job in list(self.jobs.items()):
                if job['status'] in ('queued', 'saving', 'joining'):
                    job.update(status='paused', speed=0, eta=0)
                    self.signal_stop(jid)
            self.changes()
            self.emit('notice', text='Paused all downloads')
        elif op == 'cancel':
            self.signal_stop(key)
            self.jobs.pop(key, None)
            if key not in self.running and key and re_id(key):
                shutil.rmtree(self.stage / key, ignore_errors=True)
            self.changes()
            self.emit('notice', text='Stopped & removed download')
        elif op == 'cancelAll':
            for jid in list(self.jobs.keys()):
                self.signal_stop(jid)
                self.jobs.pop(jid, None)
                if jid not in self.running and re_id(jid):
                    shutil.rmtree(self.stage / jid, ignore_errors=True)
            self.changes()
            self.emit('notice', text='Cleared download queue')
        elif op == 'clearErrors':
            for jid, job in list(self.jobs.items()):
                if job['status'] == 'error':
                    self.jobs.pop(jid, None)
                    if jid not in self.running and re_id(jid):
                        shutil.rmtree(self.stage / jid, ignore_errors=True)
            self.changes()
        elif op == 'cleanupWatched':
            removed = 0
            deleted_keys = []
            for vid_id, v in list(self.items.items()):
                if v.get('watched') and not v.get('favorite'):
                    (self.files / v['name']).unlink(missing_ok=True)
                    (self.files / (vid_id + '.jpg')).unlink(missing_ok=True)
                    del self.items[vid_id]
                    deleted_keys.append(vid_id)
                    removed += 1
            if deleted_keys:
                self.save(*deleted_keys)
                self.state()
            self.emit('notice', text=f'Cleaned {removed} watched video(s)' if removed else 'No watched non-favorites to clean')
        elif item:
            path = self.files / item['name']
            thumb = self.files / (key + '.jpg')
            if op == 'play':
                if not path.is_file():
                    raise ValueError('File is missing. Import it again from Files.')
                item['played'] = time.time()
                self.save(key)
                self.emit('play', path=str(path), id=key, resume=msg.get('start', item['resume']))
            elif op == 'export':
                audio = bool(msg.get('audio'))
                start, end = int(msg.get('start', 0)), int(msg.get('end', 0))
                if not audio and not (0 <= start < end <= item['duration']):
                    raise ValueError('Choose a valid start and end in seconds.')
                token = new_id()
                output = self.stage / (token + ('.m4a' if audio else '.mp4'))
                self.exports[token] = (output, dict(title=item['title'] + (' · Audio' if audio else ' · Clip'),
                                                    channel=item['channel']))
                self.emit('export', id=token, path=str(path), output=str(output),
                          audio=audio, start=start, end=end)
                self.emit('notice', text='Exporting to your vault…')
            elif op == 'art' and thumb.is_file():
                self.emit('art', id=key, data=base64.b64encode(thumb.read_bytes()).decode())
            elif op == 'delete':
                path.unlink(missing_ok=True)
                thumb.unlink(missing_ok=True)
                del self.items[key]
                self.save(key)
                self.state()
            elif op == 'progress':
                item.update(resume=int(msg['at']), duration=int(msg['duration']), watched=bool(msg['ended']))
                self.save(key)
            elif op == '_probed':
                if msg.get('duration'):
                    item['duration'] = msg['duration']
                    self.save(key)
                self.emit('probed', id=key, duration=item['duration'])
            elif op == 'edit':
                patch = msg['patch']
                for field in ('title', 'favorite', 'later', 'watched', 'notes', 'tags', 'bookmarks'):
                    if field in patch:
                        item[field] = clean_metadata({field: patch[field]})[field]
                if 'lists' in patch:
                    item['lists'] = [n for n in self.settings['lists'] if n in patch['lists']]
                self.save(key)
                self.state()


def re_id(key):
    return len(key) == 32 and all(ch in '0123456789abcdef' for ch in key)


_active_vault = None


def default_vault_path():
    custom = os.environ.get('OFFTUBE_VAULT_DIR', '').strip()
    if custom:
        return Path(custom)
    return Path(os.environ['OFFTUBE_HOME']) / 'Library' / 'Application Support' / 'OffTube'


def start(send):
    global _active_vault
    _active_vault = Vault(default_vault_path(), send)
    return _active_vault.handle


def switch(new_path, send):
    global _active_vault
    old = _active_vault
    if old is not None:
        with old.lock:
            for jid in list(old.stop_flags):
                old.signal_stop(jid)
        for pool in (old.network, old.searches, old.imports):
            pool.shutdown(wait=False)
        try:
            old.db.close()
        except Exception:
            pass
    _active_vault = Vault(Path(new_path), send)
    _active_vault.state()
    return _active_vault.handle
