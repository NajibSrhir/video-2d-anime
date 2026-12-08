#!/usr/bin/env python3
"""Run a step over every shot of film.json.   python3 engine/all.py build | render | cut | html | status
  build   engine/build.py on every part (traces first where a part has its art and masks but no geometry yet)
  render  engine/render.mjs on every part, joins multi-part shots (slow: one render at a time)
  cut     engine/final.py            html   engine/film_html.py
  status  which shots are built, rendered, reviewed
Add shot ids after the step to limit it:  python3 engine/all.py render s03 s04"""
import subprocess, sys, pathlib
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import cfg
F = cfg.film(); root = cfg.ROOT; eng = pathlib.Path(__file__).resolve().parent
step = sys.argv[1] if len(sys.argv) > 1 else 'status'; only = set(sys.argv[2:])
run = lambda *a: subprocess.run(list(a), cwd=root, check=True)
rel = lambda p: str(p.relative_to(root))
if step == 'cut': run(sys.executable, str(eng / 'final.py')); sys.exit()
if step == 'html': run(sys.executable, str(eng / 'film_html.py')); sys.exit()
for s in F['shots']:
    if only and s['id'] not in only: continue
    ps = cfg.parts(s['path'])
    if step == 'build':
        for p in ps:
            b = p / 'build'
            if not (b / 'consts.glsl').exists():
                import json
                img = root / json.loads((p / 'shot.json').read_text())['image']
                if not img.exists(): print(f'skip {rel(p)}: no geometry and its art {img.name} is not here'); continue
                run(sys.executable, str(eng / 'trace.py'), rel(p))
            run(sys.executable, str(eng / 'build.py'), rel(p))
    elif step == 'render':
        for p in ps: run('node', str(eng / 'render.mjs'), rel(p), '--fps', str(F['fps']))
        if ps != [s['path']]: run(sys.executable, str(eng / 'join.py'), rel(s['path']), *[p.name for p in ps])
    else:
        built = all((p / 'build' / 'shot.html').exists() for p in ps)
        fr = len(list((s['path'] / 'frames').glob('[0-9][0-9][0-9][0-9].jpg'))) if (s['path'] / 'frames').exists() else 0
        print(f"{s['id']:8s} {s['frames']:4d} f  parts {len(ps)}  built {'yes' if built else 'no '}  frames {fr}/{s['out']}  rig notes {'yes' if (s['path'] / 'RIG.md').exists() else 'no '}  critic {'yes' if (s['path'] / 'qa' / 'CRITIC.md').exists() else 'no'}")
