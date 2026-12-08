// ---- shot engine: traced cel layers painted as signed-distance fills, straight from numbers in uData ----
// A shot file defines   vec3 shot(vec2 fragCoord, float t, float f)   returning LINEAR colour for the frame.
// t = seconds into the shot, f = frame number (24 fps). Use the helpers below; do not sample uData yourself.

#ifndef HAS_DIST_L
const int DIST_L[4] = int[4](1, 2, 3, 4);
#endif
const float SEAM = 0.28;                 // polygons overlap by this much, so no base coat shows between neighbours

vec3 shot(vec2 fragCoord, float t, float f);

vec4 dataAt(int i) { return texelFetch(uData, ivec2(i & 1023, i >> 10), 0); }

// Signed distance to a closed edge list (even-odd rule, so holes work).
float sdEdges(vec2 p, int first, int count) {
    float d = 1e9;
    float s = 1.0;
    for (int i = 0; i < count; i++) {
        vec4 ab = dataAt(first + i);
        vec2 e = ab.zw - ab.xy;
        vec2 w = p - ab.xy;
        vec2 r = w - e * clamp(dot(w, e) / max(dot(e, e), 1e-9), 0.0, 1.0);
        d = min(d, dot(r, r));
        bvec3 c = bvec3(p.y >= ab.y, p.y < ab.w, e.x * w.y > e.y * w.x);
        if (all(c) || all(not(c))) s = -s;
    }
    return s * sqrt(d);
}

// Paint layer L at reference position p. e = size of one output pixel in reference pixels (from camera()).
// Returns linear RGB and coverage. The layer's own ink outline is drawn if shot.json asked for one.
vec4 paintLayer(int L, vec2 p, float e) {
    if (p.x < 0.0 || p.y < 0.0 || p.x >= REF_SIZE.x || p.y >= REF_SIZE.y) return vec4(0.0);
    ivec2 cell = clamp(ivec2(floor(p / CELL)), ivec2(0), GRID - 1);
    int ci = LAYER_CELL0[L] + 2 * (cell.y * GRID.x + cell.x);
    vec4 c0 = dataAt(ci);
    int flag = int(c0.w);
    if (flag == 0) return vec4(0.0);
    float cov = 1.0;
    float dMask = -1e3;
    if (flag == 1) {
        vec4 c1 = dataAt(ci + 1);
        dMask = sdEdges(p, EDGE0 + int(c1.x), int(c1.y));
        cov = fillAA(dMask, e);
        if (cov <= 0.0) return vec4(0.0);
    }
    vec3 col = srgbToLinear(COL[int(c0.z)]);                    // the cell's largest region is its base coat
    float w = max(e, LAYER_SOFT[L]);
    int p0 = int(c0.x);
    int pn = int(c0.y);
    for (int j = 0; j < pn; j++) {
        int k = POLY0 + 2 * (p0 + j);
        vec4 bb = dataAt(k);
        if (p.x < bb.x - w || p.y < bb.y - w || p.x > bb.z + w || p.y > bb.w + w) continue;
        vec4 pi = dataAt(k + 1);
        col = mix(col, srgbToLinear(COL[int(pi.z)]), fillAA(sdEdges(p, EDGE0 + int(pi.x), int(pi.y)) - SEAM, w));
    }
    float ow = LAYER_OUTLINE[L];
    if (ow > 0.0 && flag == 1) col = mix(col, srgbToLinear(LAYER_INK[L]), fillAA(abs(dMask + 0.5 * ow) - 0.5 * ow, e));
    return vec4(col, cov);
}

// Signed distance (reference pixels, + outside, clamped to about +-60) from p to layer L's silhouette. Only four
// layers have one: those marked "dist": true in shot.json (default: the first four masked layers).
float layerDist(int L, vec2 p) {
    vec4 d = texture(uDist, vec2(p.x, REF_SIZE.y - p.y) / REF_SIZE);
    float v = L == DIST_L[0] ? d.r : (L == DIST_L[1] ? d.g : (L == DIST_L[2] ? d.b : (L == DIST_L[3] ? d.a : 1.0)));
    return (v - 0.5) * 128.0;
}

// Camera: the output frame looks at the reference image through a window centred on `center` (reference pixels),
// `viewH` reference pixels tall, rolled by `roll` radians. Returns the reference position of this output pixel
// and writes e, the size of one output pixel in reference pixels (pass it to paintLayer).
vec2 camera(vec2 fragCoord, vec2 center, float viewH, float roll, out float e) {
    e = viewH / iResolution.y;
    vec2 d = (fragCoord - 0.5 * iResolution.xy) * e;
    d.y = -d.y;
    return center + rot2(roll) * d;
}

// Inverse pose helper: where a point comes from if the part around `pivot` is turned by `ang` radians, with
// weight w (0..1) from a soft mask. Use p = turn(p, pivot, ang, w) for each joint, from torso out to tips.
vec2 turn(vec2 p, vec2 pivot, float ang, float w) { return mix(p, pivot + rot2(-ang) * (p - pivot), w); }

// ---------------------------------------------------------------------------------------------------------------
// Character rig. Every deformer is an INVERSE map: give it the reference position you are painting and it returns
// where that paint comes from. Chain them from the body outward (parent first, then child), then paintLayer there.
// ---------------------------------------------------------------------------------------------------------------

// Drawn-animation timing. Pose characters from fa = on2s(f) (a new drawing every 2 frames) and keep the camera and
// effects on f; a body that moves every frame while holding its drawing reads as a sliding cut-out.
float on2s(float f) { return 2.0 * floor(f / 2.0); }
float on3s(float f) { return 3.0 * floor(f / 3.0); }
// 0 -> 1 from frame a over n frames: fast out, small overshoot, settle. For pose changes.
float snap(float f, float a, float n) { float x = clamp((f - a) / max(n, 1e-4), 0.0, 1.0); return 1.0 - exp(-6.0 * x) * cos(7.0 * x) * (1.0 - x); }
// 0 -> 1 -> 0 over frames a .. a+n. For anticipation, blinks, hits.
float bump(float f, float a, float n) { float x = clamp((f - a) / max(n, 1e-4), 0.0, 1.0); return sin(3.14159265 * x); }
// A blink every `every` frames (offset by `seed` frames): returns the eye opening, 1 open .. 0 shut, 5 frames long.
float blinkCurve(float f, float every, float seed) { float x = mod(f + seed, every); return 1.0 - smoothstep(0.0, 2.0, x) * (1.0 - smoothstep(3.0, 6.0, x)); }

// A damped spring answering a step at frame a: 0 -> 1 with `hz` wobbles per second that die out at rate `damp`
// (3 = loose and floppy, 8 = tight). For anything that arrives and settles: a landing, a head stop, a jiggle.
float spring(float f, float a, float hz, float damp) {
    float x = max(f - a, 0.0) / 24.0;
    return f < a ? 0.0 : 1.0 - exp(-damp * x) * cos(6.2831853 * hz * x);
}
// The wobble alone (0 at rest, swings, dies out): add it to hair, cloth, bags, cheeks, antennae after an impact at a.
float jiggle(float f, float a, float hz, float damp) {
    float x = max(f - a, 0.0) / 24.0;
    return f < a ? 0.0 : exp(-damp * x) * sin(6.2831853 * hz * x);
}

// Limb bend (elbow, knee, wrist, neck, waist) inside ONE layer: everything on the side of the joint that `dir`
// points to turns by ang; the turn blends in across `soft` pixels so the outline stays joined. Good to about 0.9 rad.
vec2 bend(vec2 q, vec2 joint, vec2 dir, float ang, float soft) {
    vec2 n = normalize(dir);
    vec2 p = q;
    for (int i = 0; i < 4; i++) {
        float w = smoothstep(-0.5 * soft, 0.5 * soft, dot(p - joint, n));
        p = joint + rot2(-ang * w) * (q - joint);
    }
    return p;
}
// Squash and stretch about a pivot: s = (wide, tall), 1 = as drawn. w = soft mask weight. Also opens and shuts a
// drawn mouth: stretch(p, mouthCentre, vec2(1.0, 0.25), ellipseMask(...)).
vec2 stretch(vec2 p, vec2 pivot, vec2 s, float w) { return mix(p, pivot + (p - pivot) / max(s, vec2(0.02)), w); }
// Slide what is inside an ellipse by d pixels, fully at its centre, nothing at its rim. On a face (c = face centre,
// r = face radii, d about 4..14 px) the features travel across the head: a small head turn or nod. On an eye
// (c = eye centre, r = eye radii, d about 1..4 px) the iris looks around.
vec2 slide(vec2 p, vec2 c, vec2 r, vec2 d) { vec2 u = (p - c) / r; float k = max(1.0 - dot(u, u), 0.0); return p - d * k * (2.0 - k); }
// Blink by geometry: the upper lid comes down to the lower lash line and the skin above follows. c = eye centre,
// r = half width and half height of the open eye, open = 1 as drawn .. 0 shut. Keep eyebrows more than 2 r.y above c.
vec2 blink(vec2 p, vec2 c, vec2 r, float open) {
    float wx = 1.0 - smoothstep(0.80, 1.20, abs(p.x - c.x) / r.x);
    float o = mix(1.0, clamp(open, 0.05, 1.0), wx);
    float top = c.y - r.y;
    float lid = c.y + 0.80 * r.y;
    float top0 = top - 1.0 * r.y;
    float edge = lid - o * (lid - top);
    float y = p.y;
    if (y > top0 && y < lid) y = y > edge ? lid - (lid - y) / o : top0 + (y - top0) * (top - top0) / max(edge - top0, 1e-3);
    return vec2(p.x, y);
}
// Talk, laugh, shout: shut or open a drawn mouth by moving the jaw. c = mouth centre, r = its half width and half
// height as drawn, open = 1 as drawn (below 1 shuts it, above 1 opens it wider, 0.3 .. 1.4). The upper lip stays,
// the lower lip and chin travel, and the skin under the chin takes up the difference.
vec2 jaw(vec2 p, vec2 c, vec2 r, float open) {
    float wx = 1.0 - smoothstep(0.9, 1.6, abs(p.x - c.x) / r.x);
    float o = mix(1.0, clamp(open, 0.15, 1.6), wx);
    float top = c.y - r.y;
    float bot = c.y + r.y;
    float end = bot + 2.4 * r.y;
    float botD = top + o * (bot - top);
    float y = p.y;
    if (y > top && y < end) y = y < botD ? top + (y - top) / o : bot + (y - botD) * (end - bot) / max(end - botD, 1e-3);
    return vec2(p.x, y);
}
// Hair lock, scarf end, skirt hem, bag on a strap: turns about its root, more the further out (ang radians at
// `len` pixels from the root). w = soft mask weight of the thing that sways.
vec2 sway(vec2 p, vec2 root, float len, float ang, float w) { float k = clamp(length(p - root) / len, 0.0, 1.0); return turn(p, root, ang * k * k, w); }

// ---------------------------------------------------------------------------------------------------------------
// Drawing what the illustration does not contain. A pose the art never shows (a flat planted shoe seen from the
// front, a shut eye, an open hand, a knee coming at the lens) cannot be warped out of it: DRAW it here, in the
// art's own flat colours with an ink outline, and composite it over (or instead of) the traced part.
// ---------------------------------------------------------------------------------------------------------------

// A cel-style shape from its signed distance d (reference pixels, negative inside): flat fill plus an ink outline
// inkW pixels wide. Colours are sRGB, measured from the art. Composite with over(). Build d from the vendored
// sdCircle / sdSegment / sdBox / smin and friends (see engine/vendor/references/library-index.md).
vec4 celShape(float d, vec3 fill, vec3 inkCol, float inkW, float e) {
    float cov = fillAA(d - 0.5 * inkW, e);
    float line = fillAA(abs(d) - 0.5 * inkW, e);
    return vec4(mix(srgbToLinear(fill), srgbToLinear(inkCol), line), cov);
}

// A drawn eyelid over an eye of the art: skin comes down to a clean lash line, the iris underneath stays intact.
// c = eye centre, r = half width and half height of the open eye, tilt = the eye's slope in radians, open = 1 (art
// untouched) .. 0 (shut: one curved lash line). skin and lash are sRGB colours measured from the art beside the
// eye. Returns the new linear colour. Use this for blinks, sleepy and smiling eyes instead of blink().
vec3 eyelid(vec3 lin, vec2 p, vec2 c, vec2 r, float tilt, float open, vec3 skin, vec3 lash, float e) {
    if (open > 0.985) return lin;
    vec2 u = (rot2(-tilt) * (p - c)) / r;
    float ax = abs(u.x);
    if (ax > 1.3 || abs(u.y) > 2.2) return lin;
    float arch = sqrt(max(1.0 - min(ax, 1.0) * min(ax, 1.0), 0.0));
    float yTop = -arch;
    float yLid = mix(0.80 * arch, yTop, clamp(open, 0.0, 1.0));
    float px = e / r.y;
    float amt = 1.0 - smoothstep(0.85, 0.985, open);
    float edge = 1.0 - smoothstep(1.0, 1.28, ax);
    float cover = (1.0 - smoothstep(yLid - px, yLid + px, u.y)) * smoothstep(yTop - 1.0, yTop - 0.45, u.y) * edge * amt;
    lin = mix(lin, srgbToLinear(skin), cover);
    float w = (0.13 + 0.11 * (1.0 - open)) * (0.55 + 0.45 * arch);
    float line = (1.0 - smoothstep(w - px, w + px, abs(u.y - yLid))) * (1.0 - smoothstep(1.05, 1.2, ax)) * amt;
    return mix(lin, srgbToLinear(lash), line);
}

// A blink that cannot show a rim: the lid is the layer's OWN skin, cloned from the band between brow and eye, and
// the lash is one line. Use the pair together on the head layer:
//     vec2 ps = lidSrc(p, c, r, tilt, open, 2.0);  vec4 head = paintLayer(L_HEAD, ps, e);
//     head.rgb = mix(head.rgb, srgbToLinear(LASH), lashLine(p, c, r, tilt, open, e));
// c = eye centre, r = half width / half height of the open eye, tilt = its slope in radians, open = 1 .. 0.
// `up` (in r.y units, about 1.6 .. 2.4) says how far above the centre the clean skin band is: it must lie between
// the upper lash and the eyebrow. Blink timing: open, half for 1 frame, shut for 2, half for 1, open.
vec2 lidSrc(vec2 p, vec2 c, vec2 r, float tilt, float open, float up) {
    if (open > 0.985) return p;
    vec2 u = (rot2(-tilt) * (p - c)) / r;
    float ax = abs(u.x);
    if (ax > 1.2 || u.y > 1.0 || u.y < -1.6) return p;
    float arch = sqrt(max(1.0 - min(ax, 1.0) * min(ax, 1.0), 0.0));
    float yLid = mix(0.80 * arch, -arch, clamp(open, 0.0, 1.0));
    if (u.y > yLid || u.y < -arch - 0.55) return p;                 // below the lid, or already skin above the eye
    vec2 src = vec2(u.x * 0.6, -up + 0.25 * (u.y - yLid));           // a calm patch of the skin band
    return c + rot2(tilt) * (src * r);
}
float lashLine(vec2 p, vec2 c, vec2 r, float tilt, float open, float e) {
    if (open > 0.985) return 0.0;
    vec2 u = (rot2(-tilt) * (p - c)) / r;
    float ax = abs(u.x);
    if (ax > 1.2) return 0.0;
    float arch = sqrt(max(1.0 - min(ax, 1.0) * min(ax, 1.0), 0.0));
    float yLid = mix(0.80 * arch, -arch, clamp(open, 0.0, 1.0));
    float px = e / r.y;
    float w = (0.10 + 0.10 * (1.0 - open)) * (0.45 + 0.55 * arch) * (1.0 + 0.35 * u.x * sign(r.x));
    return (1.0 - smoothstep(w - px, w + px, abs(u.y - yLid))) * (1.0 - smoothstep(0.98, 1.1, ax)) * (1.0 - smoothstep(0.85, 0.985, open));
}

// Soft masks in reference pixels: 1 inside, 0 outside, `feather` pixels of ramp.
float boxMask(vec2 p, vec2 lo, vec2 hi, float feather) {
    vec2 d = max(lo - p, p - hi);
    return 1.0 - smoothstep(-0.5 * feather, 0.5 * feather, max(d.x, d.y));
}
float ellipseMask(vec2 p, vec2 c, vec2 r, float feather) {
    float k = length((p - c) / r);
    return 1.0 - smoothstep(1.0 - feather / min(r.x, r.y), 1.0 + feather / min(r.x, r.y), k);
}

// Composite a painted layer (linear RGB + coverage) over what is behind it.
vec3 over(vec3 dst, vec4 src) { return mix(dst, src.rgb, src.a); }

// Smooth 0..1 between frames a and b (24 fps frame numbers), eased.
float ramp(float f, float a, float b) { float x = clamp((f - a) / max(b - a, 1e-4), 0.0, 1.0); return x * x * (3.0 - 2.0 * x); }

// Last step of every shot: vignette, grain, soft highlight shoulder, sRGB encode, dither.
vec4 finish(vec3 lin, vec2 fragCoord, float grain, float vig) {
    vec2 uv = (2.0 * fragCoord - iResolution.xy) / iResolution.y;
    lin *= mix(1.0, vignette(uv, 2.2), vig);
    lin = filmGrain(lin, grain, hash13(vec3(fragCoord, float(iFrame))) * 2.0 - 1.0);
    vec3 hi = max(lin - 0.8, 0.0);
    lin = min(lin, 0.8) + 0.2 * (1.0 - exp(-hi / 0.2));
    return vec4(linearToSrgb(max(lin, 0.0)) + ditherTPDF(fragCoord, iFrame), 1.0);
}
