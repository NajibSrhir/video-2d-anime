#!/usr/bin/env python3
"""Trace a shot's image into polygon layers for the shader.   python3 engine/trace.py shots/<id>
Reads shots/<id>/shot.json:
  {"image": "ref/3.jpg", "frames": 72,
   "layers": [                       # back to front; the first is the background and covers everything
     {"name": "bg",   "mode": "grey5" | "kmeans", "k": 16, "eps": 0.5, "min_area": 3, "soft": 0, "inpaint": true},
     {"name": "hero", "mask": "masks/hero.png", "k": 24, "eps": 0.4, "min_area": 1.5, "merge": 7,
      "light_split": 185, "outline": 2.1, "outline_color": [0.045, 0.04, 0.085], "soft": 0}]}
Each layer after the first needs a mask (white = that layer). "soft" is an edge blend width in reference pixels for
painterly art (0 = crisp cel). "inpaint" fills the background under the other layers so a moved figure reveals paint.
A masked layer can also carry paint where the layers above hide it, so a part that moves away reveals something:
"under": N extends the layer N pixels in under the layers above it ({"body": 46, "legf": 10} = per layer above),
"hidden": "masks/x.png" names that area yourself.
"palette": "name" makes every layer with that name share one colour palette (use it for the parts of one figure,
so a leg and the body beside it get exactly the same navy).
The hidden area is filled with the layer's own nearest colours.
Writes shots/<id>/build/{data.f32, consts.glsl, meta.json, preview.jpg} and prints budgets."""
import cv2, numpy as np, sys, json, os
from scipy import ndimage

def bell_blur(img, sigma):
    """Separable bell-curve blur, kernel size and edges as OpenCV picks them for ksize (0, 0)."""
    depth = 2 if img.dtype == np.uint8 else 3
    k = int(round(sigma * (3 if depth == 2 else 4) * 2 + 1)) | 1
    x = np.arange(k, dtype=np.float64) - (k - 1) / 2
    w = np.exp(-x * x / (2 * sigma * sigma)); w /= w.sum()
    return cv2.sepFilter2D(img, -1, w, w, borderType=cv2.BORDER_REFLECT_101)

shot_dir = sys.argv[1].rstrip('/')
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
spec = json.load(open(f'{shot_dir}/shot.json'))
os.makedirs(f'{shot_dir}/build', exist_ok=True)
SC, CELL, MARGIN, DW = 3, 32, 3, 1024
src = cv2.imread(os.path.join(root, spec['image']) if not os.path.isabs(spec['image']) else spec['image'])
H, W = src.shape[:2]
GX, GY = int(np.ceil(W / CELL)), int(np.ceil(H / CELL))
layers = spec['layers']
masks = [np.ones((H, W), bool)]
for L in layers[1:]:
    m = cv2.imread(f"{shot_dir}/{L['mask']}", 0)
    assert m is not None and m.shape[:2] == (H, W), f"mask {L['mask']} missing or not {W}x{H}"
    masks.append(m > 127)
union = np.zeros((H, W), bool)
for m in masks[1:]: union |= m

PAL_CACHE = {}
def classify(img, sel, L):
    """Return (label image at SC x, palette BGR) for the pixels selected by sel (bool, 1x)."""
    den = cv2.bilateralFilter(img, 5, 30, 3)
    up = cv2.resize(den, None, fx=SC, fy=SC, interpolation=cv2.INTER_CUBIC)
    if L.get('mode') == 'grey5':
        v = cv2.cvtColor(up, cv2.COLOR_BGR2HSV)[..., 2].astype(int); s_ = cv2.cvtColor(up, cv2.COLOR_BGR2HSV)[..., 1].astype(int)
        lab = np.full(v.shape, 2, np.int32)
        lab[v < 150] = 1; lab[v < 88] = 0; lab[(v > 208) & (s_ < 45)] = 3; lab[(v > 236) & (s_ < 40)] = 4
        near = L.get('tint_near')                       # near a glowing figure only ink / paper can be told apart
        if near:
            d = cv2.resize(cv2.distanceTransform((~union).astype(np.uint8), cv2.DIST_L2, 5), None, fx=SC, fy=SC, interpolation=cv2.INTER_LINEAR)
            z = d < near; lab[z] = np.where(v[z] < 112, 0, 2)
        vs = cv2.cvtColor(img, cv2.COLOR_BGR2HSV)[..., 2].astype(int)
        far = sel & (cv2.distanceTransform((~union).astype(np.uint8), cv2.DIST_L2, 5) > (near or 0) + 20)
        med = lambda mm, dflt: np.median(img[mm], axis=0) if mm.sum() > 20 else np.array(dflt, float)
        pal = [med(far & (vs < 88), (9, 9, 9)), med(far & (vs >= 88) & (vs < 150), (120, 120, 120)), med(far & (vs >= 150) & (vs <= 208), (182, 182, 182)),
               med(far & (vs > 208) & (vs <= 236), (222, 222, 222)), med(far & (vs > 236), (248, 248, 248))]
        return lab, np.array(pal, np.float32)
    K = int(L.get('k', 16))
    labimg = cv2.cvtColor(den, cv2.COLOR_BGR2LAB).astype(np.float32)
    grp = L.get('palette')
    if grp and grp in PAL_CACHE: cen = PAL_CACHE[grp]
    if grp:                                             # one palette for every part of the same figure
        gsel = np.zeros((H, W), bool)
        for j, LL in enumerate(layers):
            if j > 0 and LL.get('palette') == grp: gsel |= masks[j]
        K = max(int(LL.get('k', 16)) for LL in layers if LL.get('palette') == grp)
        sel = gsel
    px = labimg[sel]
    if len(px) > 400000: px = px[np.random.default_rng(1).choice(len(px), 400000, replace=False)]
    crit = (cv2.TERM_CRITERIA_EPS + cv2.TERM_CRITERIA_MAX_ITER, 50, 0.2)
    cv2.setRNGSeed(7)
    split = L.get('light_split')
    if split and (px[:, 0] > split).sum() > 500 and (px[:, 0] <= split).sum() > 500:
        _, _, c1 = cv2.kmeans(px[px[:, 0] > split], min(5, K // 3), None, crit, 4, cv2.KMEANS_PP_CENTERS)
        _, _, c2 = cv2.kmeans(px[px[:, 0] <= split], K - len(c1), None, crit, 4, cv2.KMEANS_PP_CENTERS)
        cen = np.vstack([c1, c2])
    else:
        _, _, cen = cv2.kmeans(px, K, None, crit, 4, cv2.KMEANS_PP_CENTERS)
    if grp and grp in PAL_CACHE: cen = PAL_CACHE[grp]
    keep = []
    for c in cen[np.argsort(-cen[:, 0])]:
        if all(np.linalg.norm((c - k_) * np.array([1.0, 1.4, 1.4])) > float(L.get('merge', 6)) for k_ in keep): keep.append(c)
    cen = np.array(keep, np.float32)
    if grp: PAL_CACHE[grp] = cen
    upl = cv2.cvtColor(up, cv2.COLOR_BGR2LAB).astype(np.float32)
    best = np.full(upl.shape[:2], 1e18, np.float32); lab = np.zeros(upl.shape[:2], np.int32)
    for c in range(len(cen)):
        dd = ((upl - cen[c]) ** 2).sum(-1); lab[dd < best] = c; best = np.minimum(best, dd)
    return lab, cv2.cvtColor(cen.reshape(-1, 1, 3).astype(np.uint8), cv2.COLOR_LAB2BGR).reshape(-1, 3).astype(np.float32)

def underpaint(li):
    """(extended mask, image) for layer li: its own area plus what it continues into under the layers above."""
    L = layers[li]; own = masks[li]
    above = np.zeros((H, W), bool)
    for m in masks[li + 1:]: above |= m
    hid = np.zeros((H, W), bool)
    und = L.get('under', 0)                 # a number (under every layer above) or {"layer name": pixels, ...}
    names = [l['name'] for l in layers]
    for nm, px in (und.items() if isinstance(und, dict) else [(None, und)]):
        if float(px) <= 0: continue
        assert nm is None or (nm in names and names.index(nm) > li), f'"under": {nm} is not a layer above {L["name"]}'
        k = 2 * int(px) + 1
        hid |= (above if nm is None else masks[names.index(nm)]) & (cv2.dilate(own.astype(np.uint8), cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (k, k))) > 0)
    if L.get('hidden'):
        hm = cv2.imread(f"{shot_dir}/{L['hidden']}", 0)
        assert hm is not None and hm.shape[:2] == (H, W), f"hidden mask {L['hidden']} missing or not {W}x{H}"
        hid |= hm > 127
    hid &= ~own
    if not hid.any(): return own, src
    near = cv2.dilate(above.astype(np.uint8), np.ones((9, 9), np.uint8)) > 0      # the upper layer's ink edge
    valid = (cv2.erode(own.astype(np.uint8), np.ones((5, 5), np.uint8)) > 0) & ~near
    if valid.sum() < 50: valid = own
    idx = ndimage.distance_transform_edt(~valid, return_distances=False, return_indices=True)
    fill = cv2.medianBlur(np.ascontiguousarray(src[idx[0], idx[1]]), 9)
    img = src.copy(); z = hid | (own & near & ~valid); img[z] = fill[z]
    return own | hid, img

tex_cells, tex_polys, edge_rows, sil_rows = [], [], [], []
cols, col0, layer_meta = [], 0, []
n_edges = 0
preview = np.zeros((H * 2, W * 2, 3), np.uint8)
for li, L in enumerate(layers):
    img = src
    if li == 0:
        sel = ~union
        if L.get('inpaint', True) and union.any():
            img = cv2.inpaint(src, cv2.dilate(union.astype(np.uint8), cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (17, 17))) * 255, 6, cv2.INPAINT_TELEA)
            sel = np.ones((H, W), bool)
        mbig = np.ones((H * SC, W * SC), bool)
    else:
        sel, img = underpaint(li)
        mbig = bell_blur(cv2.resize(sel.astype(np.float32), None, fx=SC, fy=SC, interpolation=cv2.INTER_CUBIC), 0.8 * SC) > 0.5
    lab, pal = classify(img, sel, L)
    lab = np.where(mbig, lab, -1)
    eps, mina = float(L.get('eps', 0.5)), float(L.get('min_area', 3))
    cell0 = len(tex_cells)
    npoly = npts = 0
    for gy in range(GY):
        for gx in range(GX):
            x0, y0 = max(gx * CELL - MARGIN, 0) * SC, max(gy * CELL - MARGIN, 0) * SC
            x1, y1 = min((gx + 1) * CELL + MARGIN, W) * SC, min((gy + 1) * CELL + MARGIN, H) * SC
            raw = lab[y0:y1, x0:x1]
            inside = raw >= 0
            if not inside.any():
                tex_cells += [(0, 0, 0, 0), (0, 0, 0, 0)]; continue
            crop = np.pad(raw, 1, constant_values=-1)
            off = np.array([x0, y0], np.float32)
            found = []
            for c in np.unique(crop):
                if c < 0: continue
                cs, _ = cv2.findContours((crop == c).astype(np.uint8), cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE)
                for ct in cs:
                    a = cv2.contourArea(ct) / (SC * SC)
                    if a < mina: continue
                    pp = cv2.approxPolyDP(ct, eps * SC, True)[:, 0, :].astype(np.float32)
                    if len(pp) >= 3: found.append((a, int(c), (pp - 1 + off) / SC))
            found.sort(key=lambda t: -t[0])
            base = found[0][1] if found else 0
            found = found[1:]
            flag, ms, mn = 2, 0, 0
            if not inside.all():                              # the layer's edge crosses this cell: keep its outline here
                flag = 1
                cs, _ = cv2.findContours(np.pad(inside, 1).astype(np.uint8), cv2.RETR_CCOMP, cv2.CHAIN_APPROX_NONE)
                rows = []
                for ct in cs:
                    pp = cv2.approxPolyDP(ct, 0.35 * SC, True)[:, 0, :].astype(np.float32)
                    if len(pp) >= 3:
                        pp = (pp - 1 + off) / SC; rows.append(np.hstack([pp, np.roll(pp, -1, axis=0)]))
                if rows:
                    r = np.vstack(rows); ms, mn = n_edges, len(r); edge_rows.append(r); n_edges += len(r)
                else: flag = 0
            tex_cells += [(len(tex_polys) // 2, len(found), col0 + base, flag), (ms, mn, 0, 0)]
            # preview tile
            X0, Y0, X1, Y1 = gx * CELL * 2, gy * CELL * 2, min((gx + 1) * CELL, W) * 2, min((gy + 1) * CELL, H) * 2
            tile = np.zeros((Y1 - Y0, X1 - X0, 3), np.uint8); tile[:] = pal[base]
            for a, c, pp in found:
                bb = (pp[:, 0].min(), pp[:, 1].min(), pp[:, 0].max(), pp[:, 1].max())
                tex_polys += [bb, (n_edges, len(pp), col0 + c, 0)]
                edge_rows.append(np.hstack([pp, np.roll(pp, -1, axis=0)])); n_edges += len(pp)
                cv2.fillPoly(tile, [np.round(pp * 2 - np.array([X0, Y0])).astype(np.int32)], pal[c].tolist(), lineType=cv2.LINE_AA)
                npoly += 1; npts += len(pp)
            mt = cv2.resize(inside[(gy * CELL * SC - y0):(gy * CELL * SC - y0) + (Y1 - Y0) * SC // 2, (gx * CELL * SC - x0):(gx * CELL * SC - x0) + (X1 - X0) * SC // 2].astype(np.uint8), (X1 - X0, Y1 - Y0)) > 0
            preview[Y0:Y1, X0:X1][mt] = tile[mt]
    # whole-layer silhouette for the distance buffer
    s0, sn = 0, 0
    if li > 0:
        rows = []
        cs, _ = cv2.findContours(mbig.astype(np.uint8), cv2.RETR_CCOMP, cv2.CHAIN_APPROX_NONE)
        for ct in cs:
            if cv2.contourArea(ct) / (SC * SC) > 40:
                pp = cv2.approxPolyDP(ct, 0.5 * SC, True)[:, 0, :].astype(np.float32) / SC
                rows.append(np.hstack([pp, np.roll(pp, -1, axis=0)]))
        r = np.vstack(rows); s0, sn = len(np.vstack(sil_rows)) if sil_rows else 0, len(r); sil_rows.append(r)
    oc = L.get('outline_color', [0.045, 0.04, 0.085])
    layer_meta.append(dict(name=L['name'], cell0=cell0, sil0=s0, nsil=sn, soft=float(L.get('soft', 0)), outline=float(L.get('outline', 0)), oc=oc))
    cols += [c[::-1] / 255.0 for c in pal]; col0 = len(cols)
    print(f"layer {li} {L['name']:10s} classes {len(pal):3d} polys {npoly:6d} pts {npts:7d} silhouette {sn}")

POLY0 = len(tex_cells)
EDGE0 = POLY0 + len(tex_polys)
edges = np.vstack(edge_rows) if edge_rows else np.zeros((0, 4), np.float32)
sil = np.vstack(sil_rows) if sil_rows else np.zeros((1, 4), np.float32)
SIL0 = EDGE0 + len(edges)
data = np.vstack([np.array(tex_cells, np.float32), np.array(tex_polys, np.float32).reshape(-1, 4), edges.astype(np.float32), sil.astype(np.float32)])
DH = int(np.ceil(len(data) / DW))
full = np.zeros((DW * DH, 4), np.float32); full[:len(data)] = data
full.tofile(f'{shot_dir}/build/data.f32')
NL = len(layers)
fa = lambda vals, fmt='%.2f': ','.join(fmt % v for v in vals)
consts = [f"// Written by engine/trace.py for {shot_dir}. Geometry lives in uData (RGBA32F, {DW} x {DH}).",
          f"const vec2 REF_SIZE = vec2({W}.0, {H}.0);", f"const float CELL = {CELL}.0;", f"const ivec2 GRID = ivec2({GX}, {GY});",
          f"const int POLY0 = {POLY0};", f"const int EDGE0 = {EDGE0};", f"const int SIL_BASE = {SIL0};", f"const int NLAYER = {NL};", f"const int NCOL = {len(cols)};",
          f"const int LAYER_CELL0[NLAYER] = int[NLAYER]({','.join(str(m['cell0']) for m in layer_meta)});",
          f"const int LAYER_SIL0[NLAYER] = int[NLAYER]({','.join(str(m['sil0']) for m in layer_meta)});",
          f"const int LAYER_NSIL[NLAYER] = int[NLAYER]({','.join(str(m['nsil']) for m in layer_meta)});",
          f"const float LAYER_SOFT[NLAYER] = float[NLAYER]({fa(m['soft'] for m in layer_meta)});",
          f"const float LAYER_OUTLINE[NLAYER] = float[NLAYER]({fa(m['outline'] for m in layer_meta)});",
          "const vec3 LAYER_INK[NLAYER] = vec3[NLAYER](" + ','.join('vec3(%s)' % fa(m['oc'], '%.3f') for m in layer_meta) + ");",
          "const vec3 COL[NCOL] = vec3[NCOL](" + ','.join('vec3(%s)' % fa(c, '%.4f') for c in cols) + ");"]
dl = [i for i, L in enumerate(layers) if i > 0 and L.get('dist')] or list(range(1, min(NL, 5)))
assert len(dl) <= 4, 'at most four layers can have "dist": true'
consts += ["#define HAS_DIST_L", "const int DIST_L[4] = int[4](%s);" % ','.join(str(v) for v in (dl + [-1] * 4)[:4])]
for i, m in enumerate(layer_meta): consts.append(f"const int L_{m['name'].upper()} = {i};")
open(f'{shot_dir}/build/consts.glsl', 'w').write('\n'.join(consts) + '\n')
json.dump(dict(w=W, h=H, dw=DW, dh=DH, frames=int(spec.get('frames', 72)), layers=[m['name'] for m in layer_meta]), open(f'{shot_dir}/build/meta.json', 'w'))
small = cv2.resize(preview, (W, H), interpolation=cv2.INTER_AREA)
cv2.imwrite(f'{shot_dir}/build/preview.jpg', np.hstack([src, small]), [cv2.IMWRITE_JPEG_QUALITY, 88])
print('total edges', len(edges), '| data texture', DW, 'x', DH, '| mean abs diff to source', np.abs(small.astype(int) - src).mean().round(2))
