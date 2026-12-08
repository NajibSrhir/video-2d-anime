#!/usr/bin/env python3
"""Cut the whole film from the shots' rendered frames.   python3 engine/final.py [--name NAME]
Reads film.json. Every shot needs <shot>/frames/ with its output frame count; a shot that is missing or short is
filled with black and listed, so a work-in-progress cut always assembles. Adds the song and the optional credit.
Writes dist/<name>.mp4 (full size) and dist/<name>-preview.mp4 (1280 wide, small enough to send to a phone)."""
import subprocess, sys, pathlib, shutil, os
import cv2, numpy as np
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import cfg
def _link(src, dst):
    try: os.symlink(src, dst)
    except (OSError, NotImplementedError, AttributeError): shutil.copyfile(src, dst)   # Windows without symlink rights
F = cfg.film(); root = cfg.ROOT; FF = cfg.ffmpeg(); FPS = F['fps']
name = sys.argv[sys.argv.index('--name') + 1] if '--name' in sys.argv else F['name']
dist = root / 'dist'; seq = dist / '_seq'
if seq.exists(): shutil.rmtree(seq)
seq.mkdir(parents=True)
missing, size, pos = [], None, 0
black = None
for s in F['shots']:
    fr = sorted((s['path'] / 'frames').glob('[0-9][0-9][0-9][0-9].jpg')) if (s['path'] / 'frames').exists() else []
    n = s['out']
    if len(fr) != n:
        missing.append(f"{s['id']} ({len(fr)}/{n})"); fr = []
    elif size is None: size = cv2.imread(str(fr[0])).shape[:2]
    s['seq0'] = pos
    for i in range(n):
        dst = seq / f'{pos + i:05d}.jpg'
        if fr: _link(fr[i], dst)
        else:
            if black is None:
                black = dist / '_black.jpg'; h, w = size or (1080, 1920); cv2.imwrite(str(black), np.zeros((h, w, 3), np.uint8))
            _link(black, dst)
    pos += n
c = F.get('credit')
if c:
    from PIL import Image, ImageDraw, ImageFont
    s = next(x for x in F['shots'] if x['id'] == c['shot']); n = s['out']; h, w = size or (1080, 1920)
    font = None
    for p in (c.get('font', ''), '/System/Library/Fonts/Supplemental/Bradley Hand Bold.ttf', '/System/Library/Fonts/Noteworthy.ttc', '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf', 'C:/Windows/Fonts/segoepr.ttf'):
        if p and os.path.exists(p): font = ImageFont.truetype(p, round(34 * h / 1080)); break
    font = font or ImageFont.load_default()
    txt = Image.new('L', (w, h), 0); d = ImageDraw.Draw(txt)
    tw = d.textlength(c['text'], font=font); d.text(((w - tw) / 2, 968 * h / 1080), c['text'], fill=255, font=font)
    m = np.asarray(txt, np.float32)[..., None] / 255.0
    a = int(c.get('from', n // 2))
    for i in range(a, n):
        k = min(1.0, (i - a) / 12.0) * min(1.0, max(0.0, (n - 5 - i) / 18.0)) * 0.85
        p = seq / f"{s['seq0'] + i:05d}.jpg"; im = cv2.imread(str(p)).astype(np.float32)
        im = im * (1.0 - m * k) + np.array(c.get('color', [40, 34, 34]), np.float32) * (m * k)
        p.unlink(); cv2.imwrite(str(p), im.astype(np.uint8), [cv2.IMWRITE_JPEG_QUALITY, 96])
out = dist / f'{name}.mp4'
audio = root / F['audio'] if F.get('audio') else None
cmd = [FF, '-y', '-v', 'error', '-framerate', str(FPS), '-i', str(seq / '%05d.jpg')]
if audio: cmd += ['-i', str(audio), '-map', '0:v', '-map', '1:a', '-c:a', 'aac', '-b:a', '256k', '-shortest']
cmd += ['-c:v', 'libx264', '-crf', '16', '-preset', 'medium', '-pix_fmt', 'yuv420p', '-threads', '4', '-movflags', '+faststart', str(out)]
subprocess.run(cmd, check=True)
prev = dist / f'{name}-preview.mp4'
subprocess.run([FF, '-y', '-v', 'error', '-i', str(out), '-vf', 'scale=1280:-2', '-c:v', 'libx264', '-crf', '27', '-preset', 'medium', '-pix_fmt', 'yuv420p', '-threads', '4',
                '-maxrate', '1900k', '-bufsize', '3800k', '-c:a', 'aac', '-b:a', '128k', '-movflags', '+faststart', str(prev)], check=True)
shutil.rmtree(seq)
if black: black.unlink()
print('shots in the cut:', len(F['shots']) - len(missing), 'of', len(F['shots']), '| missing (black):', ', '.join(missing) or 'none')
print('wrote', out, f'{out.stat().st_size / 1e6:.0f} MB', '|', prev, f'{prev.stat().st_size / 1e6:.0f} MB')
