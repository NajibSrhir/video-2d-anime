#!/usr/bin/env python3
"""Cut a layer mask out of an image with GrabCut, and write an overlay so you can check it.
  python3 engine/mask.py IMAGE OUT.png --rect x,y,w,h [--fg "x,y,r;x,y,r"] [--bg "x,y,r;..."] [--iters 6]
           [--init MASK.png] [--close N] [--open N] [--fill] [--keep-largest]
--rect is the box that surely contains the subject. --fg / --bg are discs you are sure about (centre and radius,
reference pixels). --init starts from an existing mask (white = probably subject) instead of the rect.
Writes OUT.png (white = layer) and OUT_overlay.jpg (outside dimmed)."""
import cv2, numpy as np, argparse
ap = argparse.ArgumentParser()
ap.add_argument('image'); ap.add_argument('out'); ap.add_argument('--rect'); ap.add_argument('--fg', default=''); ap.add_argument('--bg', default='')
ap.add_argument('--iters', type=int, default=6); ap.add_argument('--init'); ap.add_argument('--close', type=int, default=0); ap.add_argument('--open', type=int, default=0)
ap.add_argument('--fill', action='store_true'); ap.add_argument('--keep-largest', action='store_true')
a = ap.parse_args()
img = cv2.imread(a.image); H, W = img.shape[:2]
tri = np.full((H, W), cv2.GC_PR_BGD, np.uint8)
if a.init:
    m0 = cv2.resize(cv2.imread(a.init, 0), (W, H)) > 127
    tri[m0] = cv2.GC_PR_FGD
    tri[cv2.erode(m0.astype(np.uint8), np.ones((11, 11), np.uint8)) > 0] = cv2.GC_FGD
    tri[cv2.dilate(m0.astype(np.uint8), np.ones((41, 41), np.uint8)) == 0] = cv2.GC_BGD
elif a.rect:
    x, y, w, h = [int(v) for v in a.rect.split(',')]
    tri[:] = cv2.GC_BGD; tri[y:y + h, x:x + w] = cv2.GC_PR_FGD
def discs(spec, val):
    for d in filter(None, spec.split(';')):
        x, y, r = [int(float(v)) for v in d.split(',')]
        cv2.circle(tri, (x, y), r, val, -1)
discs(a.fg, cv2.GC_FGD); discs(a.bg, cv2.GC_BGD)
bgm, fgm = np.zeros((1, 65)), np.zeros((1, 65))
cv2.grabCut(img, tri, None, bgm, fgm, a.iters, cv2.GC_INIT_WITH_MASK)
m = ((tri == cv2.GC_FGD) | (tri == cv2.GC_PR_FGD)).astype(np.uint8)
E = lambda k: cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (k, k))
if a.close: m = cv2.morphologyEx(m, cv2.MORPH_CLOSE, E(a.close))
if a.open: m = cv2.morphologyEx(m, cv2.MORPH_OPEN, E(a.open))
if a.keep_largest:
    n, lab, st, _ = cv2.connectedComponentsWithStats(m)
    if n > 1: m = (lab == 1 + np.argmax(st[1:, cv2.CC_STAT_AREA])).astype(np.uint8)
if a.fill:
    m = cv2.drawContours(np.zeros_like(m), cv2.findContours(m, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE)[0], -1, 1, -1)
cv2.imwrite(a.out, m * 255)
ov = img.copy(); ov[m == 0] = (ov[m == 0] * 0.25).astype(np.uint8)
cv2.imwrite(a.out.replace('.png', '_overlay.jpg'), ov, [cv2.IMWRITE_JPEG_QUALITY, 88])
print('mask', a.out, 'covers %.1f%%' % (100 * m.mean()), 'image', W, 'x', H)
