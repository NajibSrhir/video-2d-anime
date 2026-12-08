#!/usr/bin/env python3
"""Join the parts of a multi-cut shot.   python3 engine/join.py shots/<id> p1 p2 ...
Each part is its own engine shot in shots/<id>/<part>/ (own shot.json with its own "frames", own shot.glsl) that has
been fully rendered. Copies the parts' frames in order into shots/<id>/frames/, and writes shots/<id>/<id>.mp4,
qa/sheet.jpg (8 frames across the shot) and qa/strip.jpg (8 consecutive frames across the middle cut)."""
import subprocess, sys, pathlib, shutil
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import cfg
FF = cfg.ffmpeg()
try: FPS = str(cfg.film()['fps'])
except AssertionError: FPS = '30'
shot = pathlib.Path(sys.argv[1]).resolve(); parts = sys.argv[2:]
out = shot / 'frames'
if out.exists(): shutil.rmtree(out)
out.mkdir(parents=True); (shot / 'qa').mkdir(exist_ok=True)
n, cuts = 0, []
for p in parts:
    fr = sorted((shot / p / 'frames').glob('[0-9][0-9][0-9][0-9].jpg'))
    assert fr, f'part {p} has no rendered frames'
    for f in fr:
        shutil.copyfile(f, out / f'{n:04d}.jpg'); n += 1
    cuts.append(n)
run = lambda a: subprocess.run([FF, '-y', '-v', 'error', *a], check=True)
run(['-framerate', FPS, '-i', str(out / '%04d.jpg'), '-c:v', 'libx264', '-crf', '14', '-preset', 'medium', '-pix_fmt', 'yuv420p', '-threads', '3', str(shot / f'{shot.name}.mp4')])
step = max(1, n // 8); mid = max(0, min(n - 8, cuts[len(cuts) // 2 - 1] - 4 if len(cuts) > 1 else n // 2 - 4))
run(['-framerate', FPS, '-i', str(out / '%04d.jpg'), '-vf', f"select='not(mod(n\\,{step}))',scale=640:-2,tile=4x2", '-frames:v', '1', '-q:v', '3', str(shot / 'qa' / 'sheet.jpg')])
run(['-framerate', FPS, '-start_number', str(mid), '-i', str(out / '%04d.jpg'), '-vf', 'scale=640:-2,tile=4x2', '-frames:v', '1', '-q:v', '3', str(shot / 'qa' / 'strip.jpg')])
print(f'joined {len(parts)} parts, {n} frames (cuts end at {cuts}) -> {shot / (shot.name + ".mp4")}, qa/sheet.jpg, qa/strip.jpg (frames {mid}-{mid + 7})')
