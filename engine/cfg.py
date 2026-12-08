"""Project config shared by the engine tools. A project is a folder with film.json, ref/, shots/ and engine/.
film.json:
  {"title": "My film", "name": "my-film", "fps": 30,
   "audio": "audio/song.m4a",                                   (optional; any format ffmpeg reads)
   "credit": {"text": "a fan film", "shot": "s12", "from": 98}, (optional; fades in at that OUTPUT frame of the shot)
   "shots": [{"id": "s01", "frames": 72}, {"id": "s02", "frames": 36, "dir": "shots/other"}, ...]}
"frames" are 24 fps frame numbers (the unit shaders are written in); output is sampled at "fps". Shots play in order.
A shot folder is either one engine shot, or parts p1, p2, ... (each an engine shot) played in name order, or in the
order listed in the shot folder's parts.txt."""
import json, os, re, shutil, pathlib
ROOT = pathlib.Path(__file__).resolve().parent.parent

def ffmpeg():
    p = os.environ.get('FFMPEG') or shutil.which('ffmpeg')
    assert p, 'ffmpeg not found: install it, or set FFMPEG=/path/to/ffmpeg'
    return p

def film():
    f = ROOT / 'film.json'
    assert f.exists(), f'{f} is missing: see engine/cfg.py for the format'
    d = json.loads(f.read_text())
    d.setdefault('fps', 30); d.setdefault('title', ROOT.name); d.setdefault('name', re.sub(r'[^a-z0-9]+', '-', d['title'].lower()).strip('-'))
    start = 0
    for s in d['shots']:
        s['start'] = start; start += s['frames']
        s['path'] = ROOT / s.get('dir', 'shots/' + s['id'])
        s['out'] = round(s['frames'] * d['fps'] / 24)             # output frames
    d['total'] = start
    return d

def parts(shot_path):
    """The engine-shot folders of a shot, in play order."""
    shot_path = pathlib.Path(shot_path)
    lst = shot_path / 'parts.txt'
    if lst.exists(): return [shot_path / p for p in lst.read_text().split()]
    ps = sorted((p for p in shot_path.iterdir() if re.fullmatch(r'p\d+', p.name) and (p / 'shot.glsl').exists()), key=lambda p: int(p.name[1:]))
    return ps or [shot_path]
