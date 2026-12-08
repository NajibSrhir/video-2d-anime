#!/usr/bin/env python3
"""Look at a rendered shot's MOTION.   python3 engine/motion.py shots/<id> [--rect x,y,w,h] [--start N] [--step 1] [--count 8] [--tag name]
Reads shots/<id>/frames/ (output frames, 30 fps). Writes into shots/<id>/qa/:
  motion.jpg          how much every pixel changes over the shot (black = never moves, white = moves a lot), beside
                      a mid frame. A figure, or a part of one, that stays dark is dead: nothing is animating it.
  strip_<tag>.jpg     `count` consecutive frames (every `step`-th, from output frame `start`) cropped to --rect at
                      full size, in rows of 4, frame numbers printed. This is what motion review is done on."""
import cv2, numpy as np, argparse, pathlib

def bell_blur(img, sigma):
    """Separable bell-curve blur, kernel size and edges as OpenCV picks them for ksize (0, 0)."""
    depth = 2 if img.dtype == np.uint8 else 3
    k = int(round(sigma * (3 if depth == 2 else 4) * 2 + 1)) | 1
    x = np.arange(k, dtype=np.float64) - (k - 1) / 2
    w = np.exp(-x * x / (2 * sigma * sigma)); w /= w.sum()
    return cv2.sepFilter2D(img, -1, w, w, borderType=cv2.BORDER_REFLECT_101)

ap = argparse.ArgumentParser(); ap.add_argument('shot'); ap.add_argument('--rect'); ap.add_argument('--start', type=int, default=0)
ap.add_argument('--step', type=int, default=1); ap.add_argument('--count', type=int, default=8); ap.add_argument('--tag', default='a')
a = ap.parse_args()
shot = pathlib.Path(a.shot); fr = sorted((shot / 'frames').glob('[0-9][0-9][0-9][0-9].jpg')); assert fr, 'no frames rendered'
(shot / 'qa').mkdir(exist_ok=True)
small = np.stack([cv2.cvtColor(cv2.resize(cv2.imread(str(f)), (960, 540), interpolation=cv2.INTER_AREA), cv2.COLOR_BGR2GRAY) for f in fr]).astype(np.float32)
d = np.abs(np.diff(small, axis=0)); act = d.mean(0); act = bell_blur(act, 2)
heat = cv2.applyColorMap(np.clip(act * 12, 0, 255).astype(np.uint8), cv2.COLORMAP_INFERNO)
mid = cv2.resize(cv2.imread(str(fr[len(fr) // 2])), (960, 540))
cv2.imwrite(str(shot / 'qa' / 'motion.jpg'), np.hstack([mid, heat]), [cv2.IMWRITE_JPEG_QUALITY, 88])
print(f'{len(fr)} frames; mean change per frame {act.mean():.2f} (of 255); share of picture that barely moves (<0.4): {100 * (act < 0.4).mean():.0f}%')
if a.rect:
    x, y, w, h = [int(v) for v in a.rect.split(',')]
    idx = [a.start + i * a.step for i in range(a.count) if a.start + i * a.step < len(fr)]
    tiles = []
    for i in idx:
        t = cv2.imread(str(fr[i]))[y:y + h, x:x + w].copy()
        cv2.putText(t, str(i), (8, 28), cv2.FONT_HERSHEY_SIMPLEX, 0.8, (0, 0, 0), 4); cv2.putText(t, str(i), (8, 28), cv2.FONT_HERSHEY_SIMPLEX, 0.8, (255, 255, 255), 2)
        tiles.append(t)
    while len(tiles) % 4: tiles.append(np.zeros_like(tiles[0]))
    sheet = np.vstack([np.hstack(tiles[r:r + 4]) for r in range(0, len(tiles), 4)])
    if sheet.shape[1] > 3840: sheet = cv2.resize(sheet, None, fx=3840 / sheet.shape[1], fy=3840 / sheet.shape[1], interpolation=cv2.INTER_AREA)
    out = shot / 'qa' / f'strip_{a.tag}.jpg'; cv2.imwrite(str(out), sheet, [cv2.IMWRITE_JPEG_QUALITY, 88]); print('wrote', out, 'frames', idx)
