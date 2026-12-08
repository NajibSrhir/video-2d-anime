#!/usr/bin/env python3
"""Start a video-2d-anime project.   python3 <skill>/scripts/init_project.py PROJECT_DIR [--title "My film"]
Copies the engine into PROJECT_DIR/engine and writes film.json, shots/PLAN.md, ref/ and a .gitignore. Safe to run
again: it refreshes engine/ and leaves everything else alone."""
import sys, shutil, pathlib, json
skill = pathlib.Path(__file__).resolve().parent.parent
proj = pathlib.Path(sys.argv[1]).resolve()
title = sys.argv[sys.argv.index('--title') + 1] if '--title' in sys.argv else proj.name
for d in ('ref', 'shots', 'dist', 'audio'): (proj / d).mkdir(parents=True, exist_ok=True)
if (proj / 'engine').exists(): shutil.rmtree(proj / 'engine')
shutil.copytree(skill / 'engine', proj / 'engine', ignore=shutil.ignore_patterns('__pycache__'))
if not (proj / 'film.json').exists():
    (proj / 'film.json').write_text(json.dumps({"title": title, "fps": 30, "shots": [{"id": "s01", "frames": 72}]}, indent=1) + '\n')
if not (proj / 'shots' / 'PLAN.md').exists():
    (proj / 'shots' / 'PLAN.md').write_text("# Shot plan\n\nOne section per shot: `## <id> (<frames> f) <what it shows> - <image file or parts>`, then what happens on which\nframe (24 fps frame numbers; with a song, put actions on its beats), the layers you expect, and the acting.\n")
if not (proj / '.gitignore').exists():
    (proj / '.gitignore').write_text("frames/\nframes_*/\nqa/\ndist/\n*.mp4\n__pycache__/\n**/build/shot.html\n**/build/*.bundled.glsl\n**/build/data.f32\n**/build/preview.jpg\n.DS_Store\n")
print('project ready at', proj, '\nnext: put key art in ref/, list shots in film.json, plan them in shots/PLAN.md')
