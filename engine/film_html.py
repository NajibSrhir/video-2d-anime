#!/usr/bin/env python3
"""Pack the whole film into ONE playable HTML.   python3 engine/film_html.py [--out dist/NAME.html]
Reads film.json, takes every part's built page (<part>/build/shot.html), lifts out the shader source and the gzip
geometry, and writes one file that draws the film live: no image or video files, the picture is fragment shaders
painting polygon numbers. The song, if film.json names one, is embedded as audio."""
import re, json, base64, subprocess, sys, pathlib
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import cfg
F = cfg.film(); root = cfg.ROOT
out = root / (sys.argv[sys.argv.index('--out') + 1] if '--out' in sys.argv else f"dist/{F['name']}.html")

def grab(html, name):
    m = re.search(r'^const ' + name + r' = (.*);\s*$', html, re.M)
    assert m, name
    return m.group(1)

parts, blobs, warn = [], [], []
for s in F['shots']:
    dirs = cfg.parts(s['path'])
    pages = [(x / 'build' / 'shot.html') for x in dirs]
    if not all(p.exists() for p in pages):                # not built yet: the film plays black for this shot
        warn.append(f"{s['id']}: no built page (engine/build.py), left black")
        parts.append(dict(id=s['id'], start=s['start'], frames=s['frames'], blank=True)); blobs.append(None); continue
    htmls = [p.read_text() for p in pages]
    metas = [json.loads(grab(h, 'META')) for h in htmls]
    tot = sum(m['frames'] for m in metas)
    if tot != s['frames']: warn.append(f"{s['id']}: parts sum to {tot} frames, film.json says {s['frames']}")
    f0 = s['start']
    for x, m, html in zip(dirs, metas, htmls):
        last = x is dirs[-1]
        length = s['start'] + s['frames'] - f0 if last else m['frames']      # the last part runs to the end of the shot
        parts.append(dict(id=s['id'] if len(dirs) == 1 else f"{s['id']}/{x.name}", start=f0, frames=length, w=m['w'], h=m['h'], dw=m['dw'], dh=m['dh']))
        blobs.append((json.loads(grab(html, 'SHOT')), json.loads(grab(html, 'DIST')), json.loads(grab(html, 'DATA_B64')))); f0 += m['frames']

info = dict(total=F['total'], audio=bool(F.get('audio')))
c = F.get('credit')
if c:
    s = next(x for x in F['shots'] if x['id'] == c['shot'])
    info['credit'] = dict(text=c['text'], start=s['start'], frames=s['frames'], **{'from': int(c.get('from', s['out'] // 2))})
src = ''
if F.get('audio'):
    a = root / F['audio']; mime = {'.m4a': 'audio/mp4', '.mp4': 'audio/mp4', '.mp3': 'audio/mpeg', '.ogg': 'audio/ogg', '.wav': 'audio/wav'}.get(a.suffix.lower())
    if mime is None or a.suffix.lower() == '.wav':                              # shrink anything big or unknown to AAC
        t = root / 'dist' / '_song.m4a'; t.parent.mkdir(exist_ok=True)
        subprocess.run([cfg.ffmpeg(), '-y', '-v', 'error', '-i', str(a), '-vn', '-c:a', 'aac', '-b:a', '192k', '-movflags', '+faststart', str(t)], check=True)
        raw, mime = t.read_bytes(), 'audio/mp4'; t.unlink()
    else: raw = a.read_bytes()
    src = f'data:{mime};base64,' + base64.b64encode(raw).decode()

tpl = (pathlib.Path(__file__).resolve().parent / 'film.html').read_text()
esc = lambda s: json.dumps(s).replace('</', '<\\/')
chunks = [f'<script type="application/json" id="g{k}">{esc(dict(shot=b[0], dist=b[1]))}</script>\n<script type="text/plain" id="d{k}">{b[2]}</script>' for k, b in enumerate(blobs) if b]
title = F['title'].replace('&', '&amp;').replace('<', '&lt;')
html = (tpl.replace('__TITLE__', title).replace('/*__PARTS__*/[]', json.dumps(parts)).replace('/*__FILM__*/{}', json.dumps(info))
           .replace('<!--__BLOBS__-->', '\n'.join(chunks)).replace('__AUDIO__', src))
out.parent.mkdir(exist_ok=True); out.write_text(html)
print(f"{len(parts)} parts from {len(F['shots'])} shots -> {out} {out.stat().st_size / 1e6:.0f} MB")
for w in warn: print('WARNING', w)
