#!/usr/bin/env python3
"""Cut body-part masks out of flat cel art, and look at an image with a coordinate grid.
  python3 engine/part.py IMAGE --view x,y,w,h [--step 50] --out VIEW.jpg        # gridded zoom, to read coordinates
  python3 engine/part.py IMAGE OUT.png [ops]                                    # build a mask
Ops (applied in this order):
  --from MASK.png            start from this mask (else empty)
  --flood "x,y,tol;..."      add the flat-colour region under each seed (tol = colour tolerance, 10..30)
  --poly "x,y x,y x,y;..."   add polygons
  --add A.png,B.png          add other masks
  --clip "x,y x,y x,y;..."   keep only what is inside these polygons (cut a sleeve from the jacket at the shoulder)
  --within MASK.png          keep only what is inside this mask (e.g. the whole character)
  --sub A.png,B.png          remove other masks
  --ink N                    grow N pixels, but only onto dark ink pixels: takes the part's outline with it
  --close N --open N --fill --keep-largest
Writes OUT.png (white = part) and OUT_overlay.jpg (part tinted, 100 px grid)."""
import cv2, numpy as np, argparse, sys
ap = argparse.ArgumentParser()
ap.add_argument('image'); ap.add_argument('out', nargs='?')
for k in ('view', 'from_', 'flood', 'poly', 'add', 'clip', 'within', 'sub'): ap.add_argument('--' + k.rstrip('_'), dest=k, default='')
ap.add_argument('--step', type=int, default=50); ap.add_argument('--ink', type=int, default=0); ap.add_argument('--close', type=int, default=0); ap.add_argument('--open', type=int, default=0)
ap.add_argument('--fill', action='store_true'); ap.add_argument('--keep-largest', action='store_true'); ap.add_argument('--out', dest='vout', default='')
a = ap.parse_args()
img = cv2.imread(a.image); H, W = img.shape[:2]
def grid(im, x0, y0, sc, step):
    im = im.copy()
    for x in range((x0 // step + 1) * step, x0 + im.shape[1] // sc, step):
        X = (x - x0) * sc; cv2.line(im, (X, 0), (X, im.shape[0]), (255, 255, 0) if x % (2 * step) == 0 else (120, 120, 0), 1)
        if x % (2 * step) == 0: cv2.putText(im, str(x), (X + 2, 12), cv2.FONT_HERSHEY_SIMPLEX, 0.4, (0, 0, 0), 3); cv2.putText(im, str(x), (X + 2, 12), cv2.FONT_HERSHEY_SIMPLEX, 0.4, (255, 255, 0), 1)
    for y in range((y0 // step + 1) * step, y0 + im.shape[0] // sc, step):
        Y = (y - y0) * sc; cv2.line(im, (0, Y), (im.shape[1], Y), (255, 255, 0) if y % (2 * step) == 0 else (120, 120, 0), 1)
        if y % (2 * step) == 0: cv2.putText(im, str(y), (2, Y - 3), cv2.FONT_HERSHEY_SIMPLEX, 0.4, (0, 0, 0), 3); cv2.putText(im, str(y), (2, Y - 3), cv2.FONT_HERSHEY_SIMPLEX, 0.4, (255, 255, 0), 1)
    return im
if a.view:
    x, y, w, h = [int(v) for v in a.view.split(',')]
    sc = max(1, min(4, 1600 // max(w, 1)))
    crop = cv2.resize(img[y:y + h, x:x + w], None, fx=sc, fy=sc, interpolation=cv2.INTER_CUBIC)
    out = a.vout or 'view.jpg'
    cv2.imwrite(out, grid(crop, x, y, sc, a.step), [cv2.IMWRITE_JPEG_QUALITY, 90]); print('view', out, 'scale', sc); sys.exit(0)
rd = lambda p: cv2.resize(cv2.imread(p, 0), (W, H)) > 127
polys = lambda spec: [np.array([[float(v) for v in pt.split(',')] for pt in pl.split()], np.int32) for pl in filter(None, spec.split(';'))]
m = rd(a.from_) if a.from_ else np.zeros((H, W), bool)
if a.flood:
    den = cv2.bilateralFilter(img, 7, 40, 5)
    for s in filter(None, a.flood.split(';')):
        x, y, tol = [int(float(v)) for v in s.split(',')]
        fm = np.zeros((H + 2, W + 2), np.uint8)
        cv2.floodFill(den, fm, (x, y), 0, (tol,) * 3, (tol,) * 3, 4 | cv2.FLOODFILL_MASK_ONLY | cv2.FLOODFILL_FIXED_RANGE | (255 << 8))
        m |= fm[1:-1, 1:-1] > 0
for pl in polys(a.poly): t = np.zeros((H, W), np.uint8); cv2.fillPoly(t, [pl], 1); m |= t > 0
for p in filter(None, a.add.split(',')): m |= rd(p)
if a.clip:
    t = np.zeros((H, W), np.uint8)
    for pl in polys(a.clip): cv2.fillPoly(t, [pl], 1)
    m &= t > 0
if a.within: m &= rd(a.within)
for p in filter(None, a.sub.split(',')): m &= ~rd(p)
if a.ink:
    dark = cv2.cvtColor(img, cv2.COLOR_BGR2HSV)[..., 2] < 95
    for _ in range(a.ink): m |= (cv2.dilate(m.astype(np.uint8), np.ones((3, 3), np.uint8)) > 0) & dark
    if a.within: m &= rd(a.within)
m = m.astype(np.uint8)
E_ = lambda k: cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (k, k))
if a.close: m = cv2.morphologyEx(m, cv2.MORPH_CLOSE, E_(a.close))
if a.open: m = cv2.morphologyEx(m, cv2.MORPH_OPEN, E_(a.open))
if a.keep_largest:
    n, lab, st, _ = cv2.connectedComponentsWithStats(m)
    if n > 1: m = (lab == 1 + np.argmax(st[1:, cv2.CC_STAT_AREA])).astype(np.uint8)
if a.fill: m = cv2.drawContours(np.zeros_like(m), cv2.findContours(m, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE)[0], -1, 1, -1)
cv2.imwrite(a.out, m * 255)
ov = img.copy(); ov[m > 0] = (0.55 * ov[m > 0] + 0.45 * np.array([255, 0, 255])).astype(np.uint8); ov[m == 0] = (ov[m == 0] * 0.6).astype(np.uint8)
ys, xs = np.nonzero(m)
if len(xs):
    x0, y0, x1, y1 = max(xs.min() - 40, 0), max(ys.min() - 40, 0), min(xs.max() + 40, W), min(ys.max() + 40, H)
    sc = max(1, min(3, 1400 // max(x1 - x0, 1)))
    ov = grid(cv2.resize(ov[y0:y1, x0:x1], None, fx=sc, fy=sc, interpolation=cv2.INTER_CUBIC), int(x0), int(y0), sc, 50 if sc > 1 else 100)
cv2.imwrite(a.out.replace('.png', '_overlay.jpg'), ov, [cv2.IMWRITE_JPEG_QUALITY, 88])
print('mask', a.out, 'covers %.2f%%' % (100 * m.mean()), 'bbox', (int(xs.min()), int(ys.min()), int(xs.max()), int(ys.max())) if len(xs) else None)
