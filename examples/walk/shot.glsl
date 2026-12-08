// b2r  The three walking home down the hill at sunset (ref/gen/b2.png), RIGGED. See RIG.md for the skeletons and
// the acting timeline. Every figure has its own hip function (bob, sway, tilt); chest, head, hair, cloth and bags
// read that same function LATE, so motion starts at the hips and arrives further out a few frames after.
// The road under them flows toward its vanishing point and a planted foot rides that same flow.

#define SHOT_GRAIN 0.016
#define SHOT_VIGNETTE 0.22

#define TWOPI 6.2831853

const vec2 SUN = vec2(-0.80, 0.225);     // where a shadow falls, per pixel of height
const vec2 VP0 = vec2(962.0, 640.0);     // far end of the street: the still background shrinks toward it
const vec2 RVP = vec2(930.0, 696.0);     // where the kerbs of the road they walk on meet
const float KAPPA = 6.0e-5;              // road speed: 1 / (y - RVP.y) of a point on the road grows by this each frame

float recOf(float f) { return mix(1.03, 1.0, clamp(f / 72.0, 0.0, 1.0)); }
vec2 toBg(vec2 P, float f) { return VP0 + (P - VP0) / recOf(f); }       // screen position -> background picture
vec2 toScr(vec2 P, float f) { return VP0 + (P - VP0) * recOf(f); }
// a point lying on the road, `fr` frames later (background picture coordinates)
// (straight up the picture: every foot keeps to its own track, depth shows as height and size)
vec2 flowG(vec2 P, float fr) { float y = max(P.y - RVP.y, 1.0); return vec2(P.x, RVP.y + y / (1.0 + KAPPA * fr * y)); }

// a point in a filled hole (dS = its distance value, below 20): the nearest clean asphalt to its left or right
vec2 beside(vec2 s, float dS, out float best) {
    float o = 36.0 - dS;
    vec2 r = s; best = -1e3;
    for (int i = 0; i < 4; i++) {
        vec2 c = s + vec2((i < 2 ? o : o + 75.0) * ((i & 1) == 0 ? 1.0 : -1.0), 0.0);
        float d = layerDist(L_SHADOW, c);
        if (d > best + (i < 2 ? 0.0 : 6.0)) { best = d; r = c; }
    }
    return r;
}
// the road surface `f` frames into the shot: where in the picture this bit of asphalt was painted. The picture has
// only so much road, so the depth wraps; `shift` picks one of two copies and w says how far this one is from its seam.
vec2 roadSrc(vec2 q, float f, float shift, out float w) {
    float yy = max(q.y - RVP.y, 30.0);
    float yTop = max(124.0, abs(q.x - RVP.x) / 2.9 + 14.0);          // highest row where the road is this wide
    float dN = 1.0 / 378.0, dF = 1.0 / yTop;
    float P = max(dF - dN, 1e-5);
    float c = fract((1.0 / yy - dN - KAPPA * f) / P + shift);
    w = 1.0 - abs(2.0 * c - 1.0);
    vec2 s = vec2(q.x, RVP.y + 1.0 / (dN + c * P));
    // never from the filled holes under feet and baked shadows: take the asphalt beside the hole instead, so a
    // column of road under a figure is not a different picture from the columns next to it
    float dS = layerDist(L_SHADOW, s);
    if (dS < 20.0) {
        float best;
        vec2 sn = beside(s, dS, best);
        float k = smoothstep(6.0, 20.0, dS);
        s = mix(sn, s, k);
        w *= max(k, 0.85 * smoothstep(6.0, 20.0, best));
    }
    return s;
}

// ---- timing helpers ----
// height of the body through one step (x counts steps, contact at whole numbers): lowest `lowAt` after the contact,
// then a slow rise taking `rise` of the step, then a quick fall into the next contact. 0 low .. 1 high.
float stepBob(float x, float lowAt, float rise) {
    float y = fract(x - lowAt);
    return y < rise ? 0.5 - 0.5 * cos(PI * y / rise) : 0.5 + 0.5 * cos(PI * (y - rise) / (1.0 - rise));
}
// a thrust that arrives at frame a and relaxes
float thrust(float f, float a, float hold) { float x = f - a; return x < 0.0 ? 0.0 : exp(-x / hold) * (1.0 - exp(-x / 0.7)); }

// ---- feet ----
struct Foot { vec2 g; float h; float sw; float t; float push; float view; float top; float big; };
// ground point, height, swing 0..1, frames since landing, heel-off 0..1, then how the SHOE is seen: view = how much of
// its sole faces us (1 = as drawn, toe up; 0.16 = standing flat, seen from front-above), top = how long its upper looks
// (1 as drawn, 1.3 flat, 1.7 heel up and toes down), big = extra size as it comes at the lens.
// One foot of a walker with a cycle of C frames. It lands at frame land + C n on the point L (screen), rides the road
// for stance * C frames (heel strike, flat, heel peels off), then lifts, passes and reaches for the next landing.
Foot footAt(float f, float land, float C, vec2 L, vec2 var, float stance, float liftH, float outX, float early) {
    float cyc = (f - land) / C;
    float n = floor(cyc);
    float x = (cyc - n) * C;
    float fl = land + n * C;
    float st = stance * C;
    vec2 L0 = L + var * (2.0 * hash11(n * 7.13 + L.x) - 1.0);
    vec2 L1 = L + var * (2.0 * hash11((n + 1.0) * 7.13 + L.x) - 1.0);
    Foot o;
    float xs = min(x, st);
    vec2 g = toScr(flowG(toBg(L0, fl), xs), fl + xs);
    o.h = 0.0; o.sw = 0.0; o.t = x;
    o.push = smoothstep(st - 3.6, st, x);
    float strike = 1.0 - smoothstep(0.0, 2.6, x);
    o.view = mix(mix(0.16, 1.25, strike), 0.08, o.push);
    o.top = mix(mix(1.30, 1.0, strike), 1.70, o.push);
    o.big = 1.0 + 0.10 * strike;
    if (x > st) {
        float s = (x - st) / (C - st);
        float k = pow(s, early);
        float e = k * k * (3.0 - 2.0 * k);
        g = mix(g, L1, e);
        o.h = liftH * pow(sin(PI * pow(s, 0.72)), 0.85);
        g.x += outX * sin(PI * s);
        o.sw = s;
        o.push = 1.0 - smoothstep(0.30, 0.58, s);
        o.view = mix(0.08, 1.25, smoothstep(0.18, 0.85, s));
        o.top = mix(1.70, 1.0, smoothstep(0.10, 0.80, s));
        o.big = 1.0 + 0.10 * smoothstep(0.45, 0.95, s);
    }
    o.g = g;
    return o;
}
Foot mirrorFoot(Foot a, float cx) { a.g.x = 2.0 * cx - a.g.x; return a; }
float footScale(Foot ft, vec2 F0) { return clamp(pow(max(ft.g.y - RVP.y, 60.0) / (F0.y - RVP.y), 0.75), 0.72, 1.30); }

// What the art gives for one leg. who: 0 Left, 1 Centre, 2 Right. yCuff = where the trouser cuff ends (art y).
struct LegArt { vec2 H0; vec2 F0; float shoe; float kneeX; float kneeW; float kneeR; float yCuff; int who; };
// The drawn shoe (toe up, sole to the camera): x = top of the tread we see, y = bottom of the shoe, per column.
vec2 soleBand(int who, float x) {
    if (who == 1) {
        float yB = 964.0 + 54.0 * smoothstep(925.0, 940.0, x) - 19.0 * smoothstep(975.0, 981.0, x);
        float yb = 959.0 + 13.0 * (1.0 - smoothstep(928.0, 936.0, x));
        return vec2(min(yb, yB), yB);
    }
    float a = max(abs(x - 520.0) - 16.0, 0.0);
    float yB = 1020.0 - 0.05 * a * a;
    float yb = 985.0 + 0.012 * (x - 526.0) * (x - 526.0);
    return vec2(min(yb, yB), yB);
}
// A leg seen from the front, drawn from H0 (where it leaves the body) to F0 (under the sole), `shoe` pixels of shoe.
// It is redrawn from Hd to the posed foot: thigh, shin and shoe each keep their own length, a lifted foot folds the
// knee (the thigh shortens toward the camera, the knee swells and goes out), the cuff rides up the sock by `cuff`
// pixels, and the SAME traced shoe is shown in the view the step needs: its tread band is squeezed to a sole line
// when it stands flat and opened when the toe tips up; its upper lengthens when the heel peels. Kd = the knee.
vec2 legP(vec2 q, LegArt A, vec2 Hd, Foot ft, float cuff, out vec2 Kd) {
    bool own = A.who != 2;                                             // Right's boots stay exactly as they were
    float sc = footScale(ft, A.F0) * (own ? ft.big : 1.0);
    float U = A.who == 1 ? 46.0 : 37.0, B = A.who == 1 ? 59.0 : 35.0;
    float shoeH = own ? U * ft.top + B * ft.view : A.shoe;
    float hk = ft.h + (own ? 13.0 * ft.push * step(ft.sw, 0.6) : 0.0);  // the heel coming off the road already breaks the knee
    vec2 A0 = vec2(A.F0.x, A.F0.y - A.shoe);
    vec2 K0 = mix(A.H0, A0, 0.50);
    vec2 Fd = ft.g - vec2(0.0, ft.h);
    vec2 Ad = vec2(Fd.x, Fd.y - shoeH * sc);
    float tot = max(Ad.y - Hd.y, 60.0);
    float thigh = clamp(0.5 * (tot + hk) - 0.86 * hk, 0.24 * tot, 0.62 * tot);
    float shin = tot - thigh;
    Kd = vec2(mix(Hd.x, Ad.x, thigh / tot) + A.kneeX * hk / 30.0, Hd.y + thigh);
    vec2 p;
    float cd;
    float d = (q.y - Ad.y) / sc;
    if (q.y < Hd.y) { p.y = A.H0.y + (q.y - Hd.y); cd = Hd.x; }
    else if (q.y < Kd.y) { float t = (q.y - Hd.y) / thigh; p.y = mix(A.H0.y, K0.y, t); cd = mix(Hd.x, Kd.x, t); }
    else if (q.y < Ad.y) {
        float t = (q.y - Kd.y) / shin;
        cd = mix(Kd.x, Ad.x, t);
        float tc = (A.yCuff - K0.y) / (A0.y - K0.y);
        if (tc < 1.0) {
            float tco = clamp(tc - cuff / shin, 0.4, 0.97);
            p.y = t < tco ? mix(K0.y, A.yCuff, t / tco) : mix(A.yCuff, A0.y, (t - tco) / (1.0 - tco));
        } else p.y = mix(K0.y, A0.y, t);
    }
    else { p.y = A0.y + d; cd = Ad.x; }
    float cs = mix(A.H0.x, A0.x, clamp((p.y - A.H0.y) / (A0.y - A.H0.y), 0.0, 1.0));
    float k = mix(1.0, sc, smoothstep(A.H0.y, A0.y, p.y)) * (1.0 + A.kneeW * hk * exp(-pow((p.y - K0.y) / 80.0, 2.0)));
    p.x = cs + (q.x - cd) / k;
    if (own && d > 0.0) {
        vec2 sb = soleBand(A.who, p.x);
        float Us = max(sb.x - A0.y, 1.0);
        float fl0 = 1.0 - smoothstep(0.22, 0.50, ft.view);
        // standing flat, seen from front-above: the toe is the lowest point and the front edge is one round curve
        float uX = clamp((p.x - (A.who == 1 ? 953.0 : 523.0)) / (A.who == 1 ? 26.0 : 36.0), -1.4, 1.4);
        float Uo = max(mix(Us, U * (1.0 - 0.13 * uX * uX), fl0) * ft.top, 1.0);
        if (d < Uo) p.y = A0.y + d * Us / Uo;
        else {
            // standing flat we see only the rim of the sole: a clean thin edge, never the tread squeezed into streaks
            float band = sb.y - sb.x, sIn = (d - Uo) / max(ft.view, 0.05);
            float fl = 1.0 - smoothstep(0.22, 0.50, ft.view);
            bool offSole = sIn > band || band < 3.0 || (A.who == 1 && (p.x < 931.0 || p.x > 976.0));
            if (fl > 0.5 && offSole) p.y = 5000.0;
            else p.y = sb.x + sIn * mix(1.0, min(1.0, 7.0 / max(band, 1.0)), fl);
        }
    }
    return p;
}
// the shadow a leg lays on the road, away from the low sun; a lifted foot's shadow parts from the shoe
float legShade(int L, vec2 q, float e, LegArt A, vec2 Hd, Foot ft, float cx) {
    float G = ft.g.y + 3.0;
    float h = (q.y - G) / SUN.y;
    if (h <= 0.0 || h > 520.0) return 0.0;
    vec2 ps = vec2(q.x - SUN.x * h, G - h);
    if (cx > 0.0) { ps.x = 2.0 * cx - ps.x; Hd.x = 2.0 * cx - Hd.x; ft = mirrorFoot(ft, cx); }
    vec2 Kd;
    return paintLayer(L, legP(ps, A, Hd, ft, 0.0, Kd), e * 3.0).a;
}
const vec3 INK = vec3(0.07, 0.055, 0.07);
// A whole leg with its shoe, always the traced one. shade = how dark the shin goes under a knee that comes forward.
vec4 legPaint(int L, vec2 q, float e, LegArt A, vec2 Hd, Foot ft, float cuff, float cx, float shade) {
    if (cx > 0.0) { q.x = 2.0 * cx - q.x; Hd.x = 2.0 * cx - Hd.x; ft = mirrorFoot(ft, cx); }
    vec2 Kd;
    vec2 p = legP(q, A, Hd, ft, cuff, Kd);
    // above the cut under the hem there is only under-paint and a mask edge: continue the real cloth upward instead
    float S = A.who == 1 ? 525.0 : (A.who == 2 ? 559.0 : -1.0);
    if (p.y < S) p.y = S + 1.5 + 0.06 * (S - p.y);
    vec4 lg = paintLayer(L, p, e);
    if (A.who == 1) {
        // road-coloured scraps the leg mask took in beside the boot, and the piece of his OTHER boot behind the sock
        if (p.y > 901.0) lg.a *= 1.0 - step(0.5, lg.g / max(lg.r, 1e-3)) * step(0.12, lg.g);
        float xr = 957.0 + 2.5 * smoothstep(895.0, 900.0, p.y) + 16.0 * smoothstep(942.0, 953.0, p.y);
        lg.a *= 1.0 - smoothstep(xr - 0.6, xr + 0.6, p.x) * smoothstep(864.0, 868.0, p.y);
    }
    // the knee comes at us: below it the shin falls back into its shade (a hard cel edge under the kneecap)
    float amt = smoothstep(5.0, 34.0, ft.h + 13.0 * ft.push * step(ft.sw, 0.6)) * step(0.5, float(2 - A.who));
    if (amt > 0.0) {
        float R = A.kneeR;
        float dA = length(q - (Kd + vec2(0.0, -0.80 * R))) - R;
        float yEnd = min(A.yCuff, A.F0.y - A.shoe) - 3.0;
        float m = smoothstep(-e, e, dA) * step(Kd.y - 0.2 * R, q.y) * (1.0 - smoothstep(yEnd - 2.0, yEnd + 2.0, p.y));
        lg.rgb *= mix(1.0, shade, amt * m);
    }
    return lg;
}
// a tight dark contact shadow, fused to a planted sole from the strike until the heel peels
float contact(vec2 q, Foot ft, float w) {
    float on = ft.sw > 0.0 ? smoothstep(0.90, 1.0, ft.sw) : 1.0 - smoothstep(0.30, 1.0, ft.push);
    vec2 d = (q - ft.g - vec2(-0.10 * w, 0.0)) / vec2(0.60 * w, 6.0);
    return on * (1.0 - smoothstep(0.30, 1.0, dot(d, d)));
}
// Eyelids that cannot show a rim: the lid is the head layer's own skin, cloned from the cheek just under the eye
// (dn, in r.y units), and the lash is one line, heavier at the outer corner (outer = +1 or -1 in x).
vec2 lidDn(vec2 p, vec2 c, vec2 r, float tilt, float open, float dn) {
    if (open > 0.985) return p;
    vec2 u = (rot2(-tilt) * (p - c)) / r;
    float ax = abs(u.x);
    if (ax > 1.2 || u.y > 1.0 || u.y < -1.7) return p;
    float arch = sqrt(max(1.0 - min(ax, 1.0) * min(ax, 1.0), 0.0));
    float yLid = mix(0.80 * arch, -arch, clamp(open, 0.0, 1.0));
    if (u.y > yLid || u.y < -arch - 0.62) return p;
    vec2 src = vec2(u.x * 0.55, dn + 0.2 * (u.y - yLid));
    return c + rot2(tilt) * (src * r);
}
float lashDn(vec2 p, vec2 c, vec2 r, float tilt, float open, float outer, float thick, float e) {
    if (open > 0.985) return 0.0;
    vec2 u = (rot2(-tilt) * (p - c)) / r;
    float ax = abs(u.x);
    if (ax > 1.2) return 0.0;
    float arch = sqrt(max(1.0 - min(ax, 1.0) * min(ax, 1.0), 0.0));
    float yLid = mix(0.80 * arch, -arch, clamp(open, 0.0, 1.0));
    float px = e / r.y;
    float w = thick * (0.11 + 0.10 * (1.0 - open)) * (0.40 + 0.60 * arch) * (1.0 + 0.40 * u.x * outer);
    return (1.0 - smoothstep(w - px, w + px, abs(u.y - yLid))) * (1.0 - smoothstep(0.98, 1.1, ax)) * (1.0 - smoothstep(0.85, 0.985, open));
}
vec2 fwd(vec2 P, vec2 pivot, float ang, vec2 off) { return off + pivot + rot2(ang) * (P - pivot); }   // pose a point

// =====================================================================================================================
// LEFT: loud, bouncy, quick. Points and talks, turns to the boys, waves them on, skips, jabs at it again.
// =====================================================================================================================
const vec2 N_HIP = vec2(545.0, 560.0), N_WAIST = vec2(548.0, 452.0), N_NECK = vec2(543.0, 296.0);
const vec2 N_SH = vec2(494.0, 332.0), N_EL = vec2(447.0, 303.0), N_WR = vec2(403.0, 268.0);
const vec2 N_SHL = vec2(600.0, 336.0), N_GRIP = vec2(664.0, 597.0);
const float N_LAND = -0.5, NH = 8.0;                       // 16-frame cycle: quick                                  // she is a touch ahead of the beat

float nHop(float f) { return bump(f, 49.0, 9.0); }
float nTurn(float f) { return ramp(f, 17.0, 23.0) - ramp(f, 53.0, 58.5); }
float nEyes(float f) { return ramp(f, 13.5, 15.5) - ramp(f, 50.0, 52.0); }
float nLean(float f) { return ramp(f, 20.0, 27.5) - ramp(f, 55.0, 62.0); }
float nRelax(float f) { return ramp(f, 21.0, 27.0) - ramp(f, 46.0, 50.0); }   // arm half down while she talks to them
// the pointing shoulder: drops when the arm relaxes, pulls down in the wind-up, lifts with the jab
float nShDrop(float f) { return 5.5 * nRelax(f + 0.5) + 2.5 * bump(f, 48.5, 7.0) - 4.5 * thrust(f, 54.6, 6.0); }
float nElB(float f) { return 0.42 * nRelax(f - 1.5) + 0.60 * bump(f - 1.0, 48.5, 7.0) - 0.26 * thrust(f, 56.5, 3.6); }
vec4 hipN(float f) {
    float xs = (f - N_LAND) / NH;
    float n = floor(xs);
    float A = 14.0 + 3.0 * (hash11(n * 3.1 + 2.0) - 0.5) + 9.0 * nHop(f);
    float y = A * (0.42 - stepBob(xs, 0.13, 0.58)) + 7.0 * bump(f, 44.5, 5.5) - 9.0 * nHop(f);
    float x = -5.5 * sin(PI * xs) + 5.0 * nLean(f);
    float tilt = 0.034 * sin(PI * (xs + 0.14));
    return vec4(x, y, tilt, 0.0);
}
float nChestA(float f) { return -1.35 * hipN(f - 1.5).z + 0.045 * nLean(f) - 0.02 * bump(f, 45.0, 5.0); }
float nChestS(float f) { return 1.0 + 0.0030 * (hipN(f - 1.8).y - hipN(f).y); }          // the torso takes the landing
vec2 rootN(vec2 q, float f) { vec4 h = hipN(f); return turn(q - h.xy, N_HIP, h.z, 1.0); }
vec2 chestN(vec2 q, float f) {
    vec2 p = turn(rootN(q, f), N_WAIST, nChestA(f), 1.0);
    return stretch(p, N_WAIST, vec2(1.0, nChestS(f)), 1.0);
}
vec2 bodyN(vec2 q, float f) {
    vec2 p = rootN(q, f);
    p = bend(p, N_WAIST, vec2(0.0, -1.0), nChestA(f), 60.0);
    p = stretch(p, N_WAIST, vec2(1.0, nChestS(f)), 1.0 - smoothstep(430.0, 470.0, p.y));
    p.y -= nShDrop(f) * ellipseMask(p, vec2(500.0, 325.0), vec2(72.0, 56.0), 46.0);          // shoulder and collar go with the arm
    // skirt: hangs from the belt, swings late, flares when she comes down
    vec4 h4 = hipN(f - 4.0), h1 = hipN(f - 1.0), h7 = hipN(f - 7.0);
    float wSk = smoothstep(468.0, 540.0, p.y);
    p = sway(p, vec2(546.0, 462.0), 235.0, 0.012 * (h4.x - h1.x) - 1.6 * h4.z + 0.010 * (h7.x - h4.x), wSk);
    float flare = 1.0 + 0.0045 * (h1.y - h4.y) * smoothstep(470.0, 690.0, p.y);
    p = stretch(p, vec2(548.0, 470.0), vec2(flare, 1.0 + 0.0028 * (h4.y - h1.y)), wSk);
    return p;
}
float nHeadA(float f) { return -0.55 * nChestA(f - 1.5) - 0.35 * hipN(f - 3.0).z + 0.065 * nTurn(f) + 0.018 * nRelax(f) * sin(TWOPI * (f - 28.5) / 6.3); }
vec2 headN(vec2 q, float f) {
    vec2 p = chestN(q, f);
    p.y -= 0.30 * (hipN(f - 2.6).y - hipN(f).y);                           // the head arrives after the shoulders
    p = turn(p, N_NECK, nHeadA(f), 1.0);
    // hair: the bob swings from the crown, after the head; tips fly out when she drops
    float wFace = ellipseMask(p, vec2(531.0, 240.0), vec2(50.0, 50.0), 16.0);
    float wHair = (1.0 - wFace) * smoothstep(205.0, 262.0, p.y);
    vec4 h5 = hipN(f - 5.5), h2 = hipN(f - 2.5);
    float hsw = 0.011 * (h5.x - h2.x) + 0.9 * (nHeadA(f - 3.5) - nHeadA(f - 0.5)) + 0.05 * (nTurn(f - 3.0) - nTurn(f));
    p = sway(p, vec2(528.0, 178.0), 118.0, hsw, wHair);
    p = stretch(p, vec2(528.0, 215.0), vec2(1.0 + 0.0035 * (h2.y - h5.y), 1.0 + 0.0030 * (h5.y - h2.y)), wHair);
    // face: turns toward the boys (features cross the head), eyes go first
    p = slide(p, vec2(531.0, 238.0), vec2(64.0, 60.0), vec2(9.0 * nTurn(f), -1.5 * nTurn(f)));
    float ey = nEyes(f) - nTurn(f) * 0.45;
    p = slide(p, vec2(540.0, 218.0), vec2(13.0, 8.0), vec2(3.2 * ey, 0.0));
    p = slide(p, vec2(507.0, 243.0), vec2(11.0, 8.0), vec2(2.8 * ey, 0.0));
    float talk = (1.0 - 0.8 * bump(f, 13.5, 4.5)) * (1.0 - 0.8 * bump(f, 46.0, 4.5));
    float syl = pow(abs(sin(PI * f / 4.3 + 0.9 * sin(f * 0.37))), 0.7);
    return jaw(p, vec2(528.0, 262.0), vec2(26.0, 13.0), 0.38 + 0.80 * syl * talk + 0.25 * nHop(f));
}
// pointing arm: shoulder, elbow, wrist
vec2 armN(vec2 q, float f) {
    float xs = (f - N_LAND) / NH;
    float walk = sin(PI * (xs - 0.45));
    // one accent: she winds up (elbow back and folded) and jabs at it. Shoulder goes first, the forearm whips out
    // 1.5 frames later and overshoots, the hand and finger 3 frames later.
    float ant = bump(f, 48.5, 7.0);
    float aSh = 0.020 * walk - 0.15 * nRelax(f) - 0.16 * ant + 0.15 * thrust(f, 55.0, 7.0) + 0.006 * (hipN(f - 3.0).y - hipN(f).y);
    float aEl = nElB(f) + 0.10 * jiggle(f, 57.5, 2.2, 5.0) + 0.05 * jiggle(f, 27.0, 1.8, 6.0) - 0.05 * jiggle(f, 50.0, 1.8, 6.0) - 0.03 * sin(PI * (xs - 0.75));
    // the wrist drags behind the elbow while the arm travels, flicks past the pose when it stops and settles
    float aWr = 0.30 * nRelax(f - 3.0) + 0.30 * bump(f - 2.2, 48.5, 7.0) - 0.34 * thrust(f, 58.0, 3.0) + 0.14 * jiggle(f, 59.0, 2.4, 5.0) + 0.05 * sin(TWOPI * f / 11.0)
              + 1.25 * (nElB(f - 2.4) - nElB(f)) - 0.70 * (nElB(f - 5.2) - nElB(f - 2.6));
    float reach = 0.09 * thrust(f, 56.0, 6.0) - 0.07 * ant;
    vec2 p = chestN(q, f);
    p.y -= nShDrop(f);
    p = turn(p, N_SH, aSh, 1.0);
    vec2 ax = normalize(N_WR - N_SH);
    float along = dot(p - N_SH, ax);
    p -= ax * along * (1.0 - 1.0 / (1.0 + reach)) * smoothstep(0.0, 40.0, along);
    p = bend(p, N_EL, N_WR - N_EL, aEl, 36.0);
    p = bend(p, N_WR, vec2(-0.58, -0.81), clamp(aWr, -0.42, 0.50), 18.0);
    return p;
}
// the other arm and the bags: arm from the shoulder, bags from the grip, their bottoms later still
vec2 bagN(vec2 q, float f) {
    float xs = (f - N_LAND) / NH;
    vec2 p = chestN(q, f);
    p = turn(p, N_SHL, 0.045 * sin(PI * (xs - 0.55)) - 0.03 * nLean(f) + 0.05 * nHop(f - 1.0), 1.0);
    vec4 h3 = hipN(f - 3.0), h6 = hipN(f - 6.0), h9 = hipN(f - 9.0);
    float th = 0.020 * (h6.x - h3.x) + 0.085 * sin(PI * ((f - 5.0 - N_LAND) / NH - 0.2)) + 0.03 + 0.26 * jiggle(f, 57.5, 1.25, 3.2) + 0.10 * (nLean(f - 5.0) - nLean(f - 1.0));
    float th2 = 0.020 * (h9.x - h6.x) + 0.07 * sin(PI * ((f - 8.0 - N_LAND) / NH - 0.2)) + 0.16 * jiggle(f, 59.5, 1.25, 3.2);
    p = bend(p, N_GRIP, vec2(0.0, 1.0), th, 22.0);
    float wB = smoothstep(600.0, 640.0, p.y);
    p = sway(p, N_GRIP, 220.0, th2, wB);
    p.y += wB * 0.22 * (h6.y - h3.y);                                      // heavy: they bounce after her
    return p;
}

// =====================================================================================================================
// CENTRE: laughing, hands behind his head, long loose stride. Two fits of laughter, leans in to Left, then at Right.
// =====================================================================================================================
const vec2 Y_HIP = vec2(962.0, 520.0), Y_WAIST = vec2(962.0, 432.0), Y_NECK = vec2(964.0, 248.0);
const float Y_LAND = 3.2, YH = 10.4;                       // 20.8-frame cycle: long and loose
float yFit(float f) { return ramp(f, 1.0, 4.0) * (1.0 - ramp(f, 17.0, 24.0)) + ramp(f, 33.0, 37.5) * (1.0 - ramp(f, 55.0, 62.0)); }
float yShake(float f) { return sin(TWOPI * f / 5.3 + 0.6 * sin(f * 0.21)) * (0.18 + 0.82 * yFit(f)); }
float yToN(float f) { return ramp(f, 27.0, 34.0) - ramp(f, 53.0, 60.0); }           // toward Left (she waves at him)
float yToM(float f) { return ramp(f, 59.0, 65.0); }                                  // then he turns it on Right
vec4 hipY(float f) {
    float xs = (f - Y_LAND) / YH;
    float n = floor(xs);
    float A = 15.0 + 5.0 * (hash11(n * 5.7 + 1.0) - 0.5);
    float y = A * (0.45 - stepBob(xs, 0.20, 0.50)) - 2.5 * yFit(f);
    float x = 8.5 * sin(PI * (xs - 0.08)) - 7.0 * yToN(f) + 6.0 * yToM(f);
    float tilt = -0.066 * sin(PI * (xs + 0.05));
    return vec4(x, y, tilt, 0.0);
}
float yLook(float f) { return ramp(f, 30.0, 32.6) - ramp(f, 43.0, 45.4); }          // eyes open: what is she pointing at?
float yChestA(float f) { return -1.45 * hipY(f - 1.8).z - 0.050 * yToN(f - 1.0) + 0.045 * yToM(f - 1.0) + 0.006 * yShake(f - 0.5); }
float yChestS(float f) { return 1.0 + 0.0026 * (hipY(f - 2.0).y - hipY(f).y) + 0.011 * yShake(f) + 0.012 * yFit(f); }
vec2 rootY(vec2 q, float f) { vec4 h = hipY(f); return turn(q - h.xy, Y_HIP, h.z, 1.0); }
vec2 chestY(vec2 q, float f) {
    vec2 p = turn(rootY(q, f), Y_WAIST, yChestA(f), 1.0);
    return stretch(p, Y_WAIST, vec2(1.0, yChestS(f)), 1.0);
}
vec2 bodyY(vec2 q, float f) {
    vec2 p = rootY(q, f);
    p = bend(p, Y_WAIST, vec2(0.0, -1.0), yChestA(f), 70.0);
    p = stretch(p, Y_WAIST, vec2(1.0, yChestS(f)), 1.0 - smoothstep(405.0, 455.0, p.y));
    // elbows: they open and close with the laugh and flap with the stride, each a little after the chest
    float xs = (f - Y_LAND) / YH;
    float dipE = 0.010 * (hipY(f - 2.5).y - hipY(f - 0.5).y);                 // elbows drop after each plant, then rebound
    float flapL = 0.050 * yShake(f - 1.4) + 0.045 * sin(PI * (xs - 0.55)) + 0.04 * yFit(f - 2.0) - dipE;
    float flapR = 0.050 * yShake(f - 2.0) - 0.045 * sin(PI * (xs - 0.70)) + 0.04 * yFit(f - 2.6) - dipE;
    float wL = smoothstep(0.0, 70.0, 905.0 - p.x) * (1.0 - smoothstep(300.0, 380.0, p.y));
    float wR = smoothstep(0.0, 70.0, p.x - 1020.0) * (1.0 - smoothstep(300.0, 380.0, p.y));
    p = turn(p, vec2(900.0, 300.0), -flapL, wL);
    p = turn(p, vec2(1026.0, 300.0), flapR, wR);
    p.x = mix(p.x, 905.0 + (p.x - 905.0) / (1.0 + 0.9 * flapL), step(p.x, 905.0) * (1.0 - smoothstep(300.0, 380.0, p.y)));
    p.x = mix(p.x, 1020.0 + (p.x - 1020.0) / (1.0 + 0.9 * flapR), step(1020.0, p.x) * (1.0 - smoothstep(300.0, 380.0, p.y)));
    // the hood settles after the body
    p.y -= ellipseMask(p, vec2(965.0, 268.0), vec2(88.0, 46.0), 34.0) * 0.45 * (hipY(f - 3.5).y - hipY(f - 0.5).y);
    // jacket hem swings behind the hips
    float wHem = smoothstep(440.0, 505.0, p.y);
    p.x -= wHem * 0.5 * (hipY(f - 4.0).x - hipY(f - 1.0).x);
    // the hem rides the hips: it bunches into wrinkles on the side that drops
    float low = clamp(hipY(f - 2.5).z * (p.x - 962.0) / 4.6, 0.0, 1.0);
    p.y += smoothstep(452.0, 492.0, p.y) * ((0.7 + 3.2 * low) * sin(0.105 * (p.x - 962.0) + 1.0) - 2.5 * low);
    return p;
}
float yBack(float f) { return 0.25 + 0.75 * yFit(f - 1.5); }                         // head thrown back in a fit
float yHeadA(float f) { return -0.5 * yChestA(f - 1.5) - 0.3 * hipY(f - 3.2).z - 0.060 * yToN(f - 2.5) + 0.055 * yToM(f - 2.0) + 0.012 * yShake(f - 1.2); }
// the hoodie's own hem in the art (the dark line under it); the body layer was cut straight, below it
float yHemY(float x) { return 497.2 + (x < 925.0 ? 0.0028 * (x - 925.0) * (x - 925.0) : 0.18 * max(x - 935.0, 0.0)); }
vec2 headY(vec2 q, float f) {
    vec2 p = chestY(q, f);
    p.y -= 0.30 * (hipY(f - 2.8).y - hipY(f).y) - 3.5 * yBack(f) - 1.6 * yShake(f - 1.0);
    p = turn(p, Y_NECK, yHeadA(f), 1.0);
    // hair lags the head
    float wHair = 1.0 - smoothstep(150.0, 182.0, p.y);
    p = sway(p, vec2(964.0, 200.0), 95.0, 1.2 * (yHeadA(f - 3.5) - yHeadA(f - 0.5)) + 0.010 * (hipY(f - 6.0).x - hipY(f - 3.0).x) + 0.02 * yShake(f - 3.0), wHair);
    p = slide(p, vec2(962.0, 196.0), vec2(52.0, 56.0), vec2(-7.0 * yToN(f - 1.5) + 6.0 * yToM(f - 1.0), -5.5 * yBack(f) + 2.0));
    return jaw(p, vec2(960.0, 211.0), vec2(30.0, 14.0), 0.62 + 0.45 * yBack(f) + 0.22 * yShake(f));
}

// =====================================================================================================================
// RIGHT: reserved, hands in pockets, short flat steps. Watches the other two sideways, sighs, gives Centre room.
// =====================================================================================================================
const vec2 M_HIP = vec2(1410.0, 552.0), M_WAIST = vec2(1410.0, 468.0), M_NECK = vec2(1418.0, 248.0);
const float M_LAND = 7.4, MH = 11.6;                       // 23.2-frame cycle: slow
float mGl(float f) { return bump(f, 54.0, 7.5); }                                    // the glance at Centre: head first
float mEyes(float f) { return ramp(f, 22.0, 24.0) - ramp(f, 51.0, 53.5) + 0.9 * bump(f, 56.0, 5.0) - 1.1 * ramp(f, 64.0, 66.0); }
float mRoll(float f) { return bump(f, 58.5, 7.0); }                                   // eyes to heaven at Centre's laugh   // + = toward the others
float mTurn(float f) { return ramp(f, 20.0, 27.0) - ramp(f, 53.0, 59.0) - 0.7 * ramp(f, 65.5, 71.0); }
float mSigh(float f) { return ramp(f, 37.5, 43.0) - 1.35 * ramp(f, 43.0, 50.0) + 0.35 * ramp(f, 51.0, 59.0); }   // shoulders up, then let go
float mAway(float f) { return ramp(f, 62.0, 69.0); }
vec4 hipM(float f) {
    float xs = (f - M_LAND) / MH;
    float n = floor(xs);
    float y = (11.0 + 4.0 * (hash11(n * 4.3 + 0.7) - 0.5)) * (0.5 - stepBob(xs, 0.20, 0.60)) + 2.0 * max(-mSigh(f), 0.0);
    float x = -5.0 * sin(PI * (xs + 0.05)) + 7.0 * mAway(f) + 2.2 * sin(0.173 * f + 0.8);          // no two cycles alike
    float tilt = 0.030 * sin(PI * (xs + 0.20));
    return vec4(x, y, tilt, 0.0);
}
float mChestA(float f) { return -1.7 * hipM(f - 2.2).z + 0.018 * mAway(f) - 0.012 * mTurn(f); }
float mChestS(float f) { return 1.0 + 0.0020 * (hipM(f - 2.0).y - hipM(f).y) + 0.020 * mSigh(f); }
vec2 rootM(vec2 q, float f) { vec4 h = hipM(f); return turn(q - h.xy, M_HIP, h.z, 1.0); }
vec2 chestM(vec2 q, float f) {
    vec2 p = turn(rootM(q, f), M_WAIST, mChestA(f), 1.0);
    return stretch(p, M_WAIST, vec2(1.0, mChestS(f)), 1.0);
}
vec2 bodyM(vec2 q, float f) {
    vec2 p = rootM(q, f);
    p = bend(p, M_WAIST, vec2(0.0, -1.0), mChestA(f), 80.0);
    p = stretch(p, M_WAIST, vec2(1.0, mChestS(f)), 1.0 - smoothstep(440.0, 500.0, p.y));
    // shoulders roll: one comes forward (drops and widens) as the other goes back, a beat after the hips
    float xs = (f - 3.0 - M_LAND) / MH;
    float roll = sin(PI * (xs + 0.2));
    float up = 1.0 - smoothstep(300.0, 420.0, p.y);
    p.y += up * 5.5 * roll * clamp((p.x - 1410.0) / 110.0, -1.0, 1.0);
    p.x = 1410.0 + (p.x - 1410.0) / (1.0 + 0.030 * roll * sign(p.x - 1410.0) * up);
    // elbows ride out and in against the pockets
    float wE = smoothstep(380.0, 440.0, p.y) * (1.0 - smoothstep(500.0, 545.0, p.y));
    float el = 0.045 * sin(PI * ((f - 4.5 - M_LAND) / MH + 0.2)) + 0.03 * mSigh(f - 2.0);
    p.x = 1410.0 + (p.x - 1410.0) / (1.0 + wE * smoothstep(60.0, 110.0, abs(p.x - 1410.0)) * el * sign(p.x - 1410.0));
    // the high collar gives a little after the chest
    float wHem = smoothstep(470.0, 540.0, p.y);
    p.x -= wHem * 0.4 * (hipM(f - 4.0).x - hipM(f - 1.0).x);
    float low = clamp(hipM(f - 2.5).z * (p.x - 1413.0) / 1.9, 0.0, 1.0);
    p.y += smoothstep(515.0, 545.0, p.y) * ((0.5 + 2.4 * low) * sin(0.12 * (p.x - 1413.0) + 0.4) - 2.0 * low) * (1.0 - smoothstep(60.0, 80.0, abs(p.x - 1413.0)));
    return p;
}
float mHeadA(float f) { return -0.6 * mChestA(f - 1.5) - 0.4 * hipM(f - 3.5).z - 0.075 * mTurn(f) - 0.030 * mGl(f) + 0.012 * sin(0.31 * f + 1.0) + 0.02 * max(-mSigh(f - 1.0), 0.0) - 0.03 * mRoll(f - 1.0); }
vec2 headM(vec2 q, float f) {
    vec2 p = chestM(q, f);
    float dip = bump(f, 43.0, 13.0);                                           // head sinks with the sigh
    p.y -= 0.30 * (hipM(f - 3.0).y - hipM(f).y) + 2.5 * dip - 2.5 * mRoll(f) - 2.0 * ramp(f, 38.0, 43.0) * (1.0 - ramp(f, 43.0, 47.0));
    p = turn(p, M_NECK, mHeadA(f), 1.0);
    // spikes: stiff near the scalp, the tips arrive late
    vec2 hr = p - vec2(1418.0, 190.0);
    float wSp = smoothstep(50.0, 98.0, length(hr)) * (1.0 - smoothstep(196.0, 214.0, p.y));
    float lagA = 1.6 * (mHeadA(f - 4.0) - mHeadA(f - 0.5)) + 0.010 * (hipM(f - 6.5).x - hipM(f - 3.0).x) + 0.006 * (hipM(f - 6.0).y - hipM(f - 3.0).y) * sign(hr.x);
    p = sway(p, vec2(1418.0, 195.0), 100.0, lagA + 0.05 * (dip - bump(f - 3.0, 43.0, 13.0)), wSp);
    p = slide(p, vec2(1420.0, 207.0), vec2(46.0, 46.0), vec2(-10.0 * mTurn(f) - 4.0 * mGl(f) + 1.5 * sin(0.21 * f), 2.5 * dip - 3.0 * mRoll(f)));
    // the glance: only the iris travels, inside the narrow eye; the lids stay where they are
    float ey = clamp(mEyes(f) - 0.4 * mTurn(f), -1.0, 1.0);
    p = slide(p, vec2(1401.5, 197.2), vec2(8.5, 3.0), vec2(-2.6 * ey, -0.5 * mRoll(f)));
    p = slide(p, vec2(1438.5, 197.4), vec2(8.5, 3.0), vec2(-2.6 * ey, -0.5 * mRoll(f)));
    return p;
}
// his jacket's own hem (the dark curve); the body layer was cut straight across below it
float yHemM(float x) { float u = clamp((x - 1413.0) / 62.0, -1.1, 1.1); return min(556.8, 560.5 - 26.0 * u * u) + 1.0e4 * step(73.0, abs(x - 1412.0)); }
// inside the face below the ears (art coordinates): what the head layer may show there
float mJawIn(vec2 p) {
    float xl = p.y < 232.0 ? mix(1379.0, 1387.0, (p.y - 215.0) / 17.0) : (p.y < 246.0 ? mix(1387.0, 1409.0, (p.y - 232.0) / 14.0) : mix(1409.0, 1420.0, (p.y - 246.0) / 3.5));
    float xr = p.y < 226.0 ? mix(1454.0, 1451.0, (p.y - 215.0) / 11.0) : (p.y < 244.0 ? mix(1451.0, 1433.0, (p.y - 226.0) / 18.0) : mix(1433.0, 1421.0, (p.y - 244.0) / 5.5));
    float face = step(xl - 1.5, p.x) * step(p.x, xr + 1.5) * step(p.y, 250.5);
    float neck = step(1392.0, p.x) * step(p.x, 1441.0) * step(238.0, p.y) * step(p.y, 254.0);
    return max(face, 0.0 * neck);
}

// a blink in three drawings: half (1 frame), shut (2), half (1)
float blink3(float f, float a) { float x = f - a; return (x < 0.0 || x >= 4.0) ? 1.0 : ((x < 1.0 || x >= 3.0) ? 0.5 : 0.0); }
float leafy(vec3 c) { return smoothstep(0.76, 0.96, c.g / max(c.r, 1e-3)) * smoothstep(0.02, 0.08, c.g); }
vec4 lay(vec4 dst, vec4 src) { return vec4(over(dst.rgb, src), max(dst.a, src.a)); }
// puff of dust where a foot comes down; it stays on the road and thins out
float dust(vec2 q, Foot ft, float f, float land, float C) {
    float x = mod(f - land, C);
    if (x > 7.0) return 0.0;
    vec2 d = (q - ft.g - vec2(0.0, 2.0)) / vec2(26.0 + 7.0 * x, 5.0 + 1.6 * x);
    return exp(-dot(d, d)) * smoothstep(0.0, 0.8, x) * (1.0 - x / 7.0);
}

vec3 shot(vec2 fragCoord, float t, float f) {
    // ---- camera: travels back with them ----
    float z = ramp(f, 0.0, 66.0);
    float vh = mix(1012.0, 968.0, z);                                 // they gain on the camera a little
    vec2 c = mix(vec2(960.0, 553.0), vec2(960.0, 560.0), z);
    c.y += 2.0 * (0.5 - stepBob(f / 9.0, 0.2, 0.6));
    c.x += 3.5 * sin(PI * (f - 2.0) / 9.0) - 5.0 * (ramp(f, 22.0, 34.0) - ramp(f, 54.0, 64.0));
    float e;
    vec2 qc = camera(fragCoord, c, vh, 0.0014 * sin(PI * (f - 4.0) / 9.0), e);
    qc = clamp(qc, vec2(0.5), REF_SIZE - 0.5);
    vec2 q = toBg(qc, f);

    // ---- background, with rustling foliage ----
    vec4 bg = paintLayer(L_BG, q, e);
    float tree = max(ellipseMask(q, vec2(250.0, 150.0), vec2(440.0, 270.0), 60.0),
                 max(ellipseMask(q, vec2(1730.0, 340.0), vec2(230.0, 140.0), 50.0), ellipseMask(q, vec2(250.0, 560.0), vec2(190.0, 330.0), 60.0)));
    float lf = leafy(bg.rgb);
    if (tree > 0.01) {
        vec2 w = vec2(fbm(q * 0.018 + vec2(t * 0.9, 0.0), 3), fbm(q * 0.018 + vec2(7.3, t * 0.8), 3));
        float gust = 0.55 + 0.45 * sin(t * 2.1 + q.x * 0.004);
        vec4 b2 = paintLayer(L_BG, q + 3.4 * w * gust * tree, e);
        float l2 = leafy(b2.rgb);
        bg = mix(bg, b2, max(lf, l2));
        lf = max(lf, l2);
    }
    // the fill behind Right's legs has a dark knot in it (the gap between his legs, smeared): paint the wall beside it
    float knot = ellipseMask(q, vec2(1402.0, 838.0), vec2(34.0, 62.0), 22.0);
    if (knot > 0.0) bg.rgb = mix(bg.rgb, paintLayer(L_BG, vec2(1338.0 + 0.2 * (q.x - 1402.0), q.y), e).rgb, knot);
    // behind and under the bags the fill is a blur: paint the town beside them there instead
    float dBag = layerDist(L_NBAG, q);
    float lowB = smoothstep(755.0, 790.0, q.y);
    float hb = (1.0 - smoothstep(2.0, mix(10.0, 30.0, lowB), dBag)) * smoothstep(585.0, 602.0, q.y) * (1.0 - smoothstep(838.0, 856.0, q.y));
    if (hb > 0.0) {
        vec3 up = paintLayer(L_BG, vec2(q.x + 105.0, 400.0 + (q.y - 590.0) * 0.62), e).rgb;
        vec3 dn = paintLayer(L_BG, vec2(768.0 + 0.45 * abs(768.0 - q.x), q.y), e).rgb;
        bg.rgb = mix(bg.rgb, mix(up, dn, lowB), hb);
    }
    // the road runs away under them
    vec2 rr = q - RVP;
    float sl = rr.x / max(rr.y, 30.0);
    float road = smoothstep(116.0, 128.0, rr.y) * (1.0 - smoothstep(2.75, 3.10, -sl)) * (1.0 - smoothstep(2.35, 2.80, sl));
    if (road > 0.0) {
        vec3 acc = vec3(0.0);
        float wt = 0.0;
        for (int i = 0; i < 4; i++) {
            if (i >= 2 && wt > 0.25) break;                               // two more copies only where both first ones fall in a filled hole
            float w;
            vec2 rs = roadSrc(q, f, i < 2 ? 0.5 * float(i) : 0.5 * float(i) - 0.75, w);
            w = w * w * (i < 2 ? 1.0 : 1.0 - wt / 0.25);
            if (w > 1e-4) { acc += w * paintLayer(L_BG, clamp(rs, vec2(1.0), REF_SIZE - 1.0), e * 1.5).rgb; wt += w; }
        }
        vec3 rc = wt > 1e-3 ? acc / wt : bg.rgb;
        float far = smoothstep(116.0, 190.0, rr.y);                     // near the crest the road keeps its painted light
        float dH = layerDist(L_SHADOW, q);
        float clean = smoothstep(6.0, 20.0, dH);                        // but never the smeared fill under a figure:
        vec3 lit = bg.rgb;                                              // there the light comes from the road beside it
        if (clean < 1.0) {
            float best;
            vec2 qn = beside(q, min(dH, 20.0), best);
            float cn = smoothstep(6.0, 20.0, best);
            lit = mix(paintLayer(L_BG, clamp(qn, vec2(1.0), REF_SIZE - 1.0), e).rgb, bg.rgb, clean);
            clean = max(clean, cn);
        }
        rc *= mix(mix(vec3(1.0), lit / max(rc, vec3(0.02)), clean), vec3(1.0), 0.35 + 0.65 * far);
        bg.rgb = mix(bg.rgb, rc, road * smoothstep(0.0, 0.02, wt));
        lf *= 1.0 - road;
    }
    vec3 lin = bg.rgb;
    // leaves flicker as the light comes through them
    float fl = valueNoise(q * 0.045 + vec2(t * 2.6, -t * 1.9)) * valueNoise(q * 0.11 - vec2(t * 3.4, t * 1.2));
    lin *= 1.0 + lf * (0.95 * fl - 0.12);
    lin += lf * vec3(1.0, 0.82, 0.28) * 0.20 * smoothstep(0.42, 0.7, fl);

    // dappled shade drifting over the walls and the road
    float ground = smoothstep(780.0, 860.0, q.y) + (1.0 - smoothstep(380.0, 470.0, q.x)) * smoothstep(280.0, 420.0, q.y)
                 + smoothstep(1500.0, 1740.0, q.x) * smoothstep(380.0, 480.0, q.y);
    float dap = fbm(q * vec2(0.012, 0.02) + vec2(t * 0.55, t * 0.2), 3);
    lin *= 1.0 + 0.11 * clamp(ground, 0.0, 1.0) * (1.0 - lf) * dap;

    // sun on the bay: glitter and a breathing warm bloom
    vec3 warm = srgbToLinear(vec3(1.0, 0.68, 0.30));
    float sea = boxMask(q, vec2(560.0, 334.0), vec2(1330.0, 398.0), 16.0);
    vec2 gp = vec2(q.x / 9.0, q.y / 3.5);
    vec2 gid = floor(gp);
    vec3 gr = hash32(gid + 3.0);
    vec2 go = gp - gid - 0.5;
    float tw = pow(max(0.0, sin(t * (5.0 + 5.0 * gr.x) + TWOPI * gr.y)), 6.0) * step(0.62, gr.z);
    lin += sea * tw * vec3(1.0, 0.86, 0.55) * 0.55 * exp(-dot(go, go) * 14.0) * smoothstep(0.25, 0.5, luminance(lin));
    vec2 sd = (q - vec2(960.0, 318.0)) / vec2(620.0, 250.0);
    float bloom = exp(-dot(sd, sd) * 1.6) * (0.085 + 0.02 * sin(t * 2.4));
    lin += warm * bloom;

    // ---- the walkers' feet and hips this frame: three cadences (16, 20.8 and 23.2 frames a cycle) ----
    vec4 hN = hipN(f), hY = hipY(f), hM = hipM(f);
    float hop = nHop(f);
    Foot nF = footAt(f, N_LAND, 2.0 * NH, vec2(500.0, 1016.0), vec2(0.0, 5.0), 0.60, 46.0 + 16.0 * hop, -5.0, 0.80);
    Foot nB = footAt(f, N_LAND + NH, 2.0 * NH, vec2(556.0, 1014.0), vec2(0.0, 5.0), 0.60, 48.0 + 16.0 * hop, 5.0, 0.80);
    Foot yF = footAt(f, Y_LAND + YH, 2.0 * YH, vec2(926.0, 1028.0), vec2(0.0, 7.0), 0.60, 52.0, -12.0, 1.15);
    Foot yB = footAt(f, Y_LAND, 2.0 * YH, vec2(998.0, 1026.0), vec2(0.0, 7.0), 0.60, 56.0, 12.0, 1.15);
    Foot mF = footAt(f, M_LAND + MH, 2.0 * MH, vec2(1449.0, 1024.0), vec2(0.0, 3.0), 0.62, 36.0, 3.0, 1.0);
    Foot mB = footAt(f, M_LAND, 2.0 * MH, vec2(1363.0, 1022.0), vec2(0.0, 3.0), 0.62, 38.0, -3.0, 1.0);
    // Centre's cuffs ride up the sock with the foot, come down nearly two frames after it, then stack on the boot
    float cYF = 0.40 * footAt(f - 1.8, Y_LAND + YH, 2.0 * YH, vec2(926.0, 1028.0), vec2(0.0, 7.0), 0.60, 52.0, -12.0, 1.15).h - 5.0 * bump(yF.t, 1.8, 4.5);
    float cYB = 0.40 * footAt(f - 1.8, Y_LAND, 2.0 * YH, vec2(998.0, 1026.0), vec2(0.0, 7.0), 0.60, 56.0, 12.0, 1.15).h - 5.0 * bump(yB.t, 1.8, 4.5);
    LegArt NLEG = LegArt(vec2(505.0, 640.0), vec2(508.0, 1020.0), 72.0, -9.0, 0.0090, 30.0, 2000.0, 0);
    LegArt YLEG = LegArt(vec2(917.0, 525.0), vec2(935.0, 1018.0), 105.0, -9.0, 0.0078, 56.0, 868.0, 1);
    LegArt MLEG = LegArt(vec2(1446.0, 556.0), vec2(1447.0, 1021.0), 84.0, 3.0, 0.0050, 40.0, 2000.0, 2);
    const float NCX = 528.5, YCX = 962.0, MCX = 1406.0;                    // each hidden leg is the mirror of the drawn one
    vec2 nFh = fwd(NLEG.H0, N_HIP, hN.z, hN.xy), nBh = fwd(vec2(2.0 * NCX - NLEG.H0.x, NLEG.H0.y), N_HIP, hN.z, hN.xy);
    vec2 yFh = fwd(YLEG.H0, Y_HIP, hY.z, hY.xy), yBh = fwd(vec2(2.0 * YCX - YLEG.H0.x, YLEG.H0.y), Y_HIP, hY.z, hY.xy);
    vec2 mFh = fwd(MLEG.H0, M_HIP, hM.z, hM.xy), mBh = fwd(vec2(2.0 * MCX - MLEG.H0.x, MLEG.H0.y), M_HIP, hM.z, hM.xy);

    // ---- shadows cast on the road by the posed legs, the skirt and the bags; a contact shadow under each planted shoe ----
    float sh = 0.0, ct = 0.0;
    if (qc.y > 880.0) {
        sh = max(sh, legShade(L_NLEGF, qc, e, NLEG, nFh, nF, -1.0));
        sh = max(sh, legShade(L_NLEGF, qc, e, NLEG, nBh, nB, NCX));
        sh = max(sh, legShade(L_YLEGF, qc, e, YLEG, yFh, yF, -1.0));
        sh = max(sh, legShade(L_YLEGF, qc, e, YLEG, yBh, yB, YCX));
        sh = max(sh, legShade(L_MLEGF, qc, e, MLEG, mFh, mF, -1.0));
        sh = max(sh, legShade(L_MLEGF, qc, e, MLEG, mBh, mB, MCX));
        ct = max(contact(qc, nF, 38.0), contact(qc, nB, 38.0));
        ct = max(ct, max(contact(qc, yF, 56.0), contact(qc, yB, 56.0)));
        ct = max(ct, max(contact(qc, mF, 54.0), contact(qc, mB, 54.0)));
        float G = 0.5 * (nF.g.y + nB.g.y) + 4.0;
        float hh = (qc.y - G) / SUN.y;
        if (hh > 0.0) {
            vec2 ps = vec2(qc.x - SUN.x * hh, G - hh);
            sh = max(sh, 1.0 - smoothstep(-2.0, 2.0, layerDist(L_NBAG, bagN(ps, f))));
            sh = max(sh, (1.0 - smoothstep(-2.0, 2.0, layerDist(L_LEFT, bodyN(ps, f)))) * step(ps.y, G - 300.0));
        }
    }
#ifndef NOFIG
    lin *= mix(vec3(1.0), vec3(0.36, 0.33, 0.42), 0.92 * sh);
    lin *= mix(vec3(1.0), vec3(0.20, 0.17, 0.25), ct);
#endif
    float du = dust(qc, nF, f, N_LAND, 2.0 * NH) + dust(qc, nB, f, N_LAND + NH, 2.0 * NH) + dust(qc, yF, f, Y_LAND + YH, 2.0 * YH)
             + dust(qc, yB, f, Y_LAND, 2.0 * YH) + 0.6 * (dust(qc, mF, f, M_LAND + MH, 2.0 * MH) + dust(qc, mB, f, M_LAND, 2.0 * MH));
    lin = mix(lin, srgbToLinear(vec3(0.80, 0.68, 0.56)), 0.20 * clamp(du, 0.0, 1.0));

    // ---- Left ----
    vec4 fig = vec4(0.0);
    if (qc.x < 810.0) {
        vec4 a = legPaint(L_NLEGF, qc, e, NLEG, nBh, nB, 0.0, NCX, 0.72);
        vec4 b = legPaint(L_NLEGF, qc, e, NLEG, nFh, nF, 0.0, -1.0, 0.72);
        if (nB.g.y > nF.g.y) { vec4 s = a; a = b; b = s; }
        a.rgb *= 0.80;                                                     // the far leg sits in the near one's shade
        vec4 lg = lay(a, b);
        vec2 pb = bodyN(qc, f);
        vec4 bd = paintLayer(L_LEFT, pb, e);
        lg.a *= mix(bd.a, 1.0, smoothstep(640.0, 650.0, rootN(qc, f).y));
        // below her hand the body layer continues under the bags as flat under-paint: it must not show when they swing
        if (pb.y > 578.0) bd.a *= smoothstep(-1.5, 0.5, layerDist(L_NBAG, pb));
        fig = lay(lg, bd);
        vec2 pbg = bagN(qc, f);
        vec4 bag = paintLayer(L_NBAG, pbg, e);
        // a scrap of skirt the bag mask took in beside the handles
        bag.a *= 1.0 - step(pbg.x, 600.5 - 0.085 * max(pbg.y - 662.0, 0.0)) * step(600.0, pbg.y) * step(pbg.y, 708.0);
        // and the dark pieces of sleeve and skirt left of the handles and of the bag's own edge
        float xE = pbg.y < 652.0 ? min(646.0, 662.0 - 0.473 * (pbg.y - 597.0)) - 2.0 : 623.5 - 0.238 * (pbg.y - 652.0);
        bag.a *= 1.0 - step(pbg.x, xE) * step(582.0, pbg.y) * step(pbg.y, 712.0) * (1.0 - smoothstep(0.03, 0.07, max(bag.r, max(bag.g, bag.b))));
        vec4 arm = paintLayer(L_NARM, armN(qc, f), e);
        vec2 phd = headN(qc, f);
        // blink: both eyes, the lid is her own skin, one lash line, half 1 frame / shut 2 / half 1
        float o = min(blink3(f, 10.0), blink3(f, 47.0));
        const vec2 NE1 = vec2(537.0, 217.5), NR1 = vec2(16.0, 7.5), NE2 = vec2(504.0, 235.0), NR2 = vec2(10.5, 6.5);
        vec2 pe = lidDn(lidDn(phd, NE1, NR1, -0.19, o, 2.0), NE2, NR2, -0.25, o, 1.7);
        vec4 hd = paintLayer(L_HEADS, pe, e) * step(phd.x, 760.0);
        float ln = max(lashDn(phd, NE1, NR1, -0.19, o, 1.0, 1.25, e), lashDn(phd, NE2, NR2, -0.25, o, -1.0, 1.25, e));
        hd.rgb = mix(hd.rgb, srgbToLinear(vec3(0.17, 0.10, 0.09)), ln);
        fig = lay(lay(lay(fig, bag), arm), hd);
    }
    if (qc.x > 760.0 && qc.x < 1240.0) {
        // ---- Centre ----
        vec4 a = legPaint(L_YLEGF, qc, e, YLEG, yBh, yB, cYB, YCX, 0.70);
        vec4 b = legPaint(L_YLEGF, qc, e, YLEG, yFh, yF, cYF, -1.0, 0.70);
        if (yB.g.y > yF.g.y) { vec4 s = a; a = b; b = s; }
        a.rgb *= 0.86;
        // trouser cloth between the thighs, so no background shows through the seat
        vec2 pr = rootY(qc, f);
        vec4 seat = vec4(srgbToLinear(vec3(0.105, 0.095, 0.135)), fillAA(max(abs(pr.x - 962.0) - mix(34.0, 5.0, clamp((pr.y - 515.0) / 250.0, 0.0, 1.0)), abs(pr.y - 640.0) - 125.0), e));
        vec4 lg = lay(lay(seat, a), b);
        vec2 pb = bodyY(qc, f);
        vec4 bd = paintLayer(L_CENTRE, pb, e);
        lg.a *= mix(bd.a, 1.0, smoothstep(514.0, 516.0, pr.y));
        // the trousers come out from under the hem: no wider than the cloth above them, opening out below it
        float tY = clamp((pr.y - 510.0) / 64.0, 0.0, 1.0);
        if (tY < 1.0 && pr.y > 500.0) lg.a *= paintLayer(L_CENTRE, bodyY(qc - vec2(sign(pr.x - 962.0) * 22.0 * tY * tY, pr.y - 506.0), f), e).a;
        // the hoodie ends at its own drawn hem: the trousers come out from under that curve
        bd.a *= 1.0 - smoothstep(-e, e, pb.y - yHemY(pb.x));
        vec2 phd = headY(qc, f);
        vec4 hd = paintLayer(L_HEADS, phd, e) * step(760.0, phd.x);
        // his eyes are drawn shut in a laugh. When he looks over at what she points at they open halfway, smiling:
        // the drawn arc lifts into a heavy upper lid, the cheek holds the lower lid up, brown iris cut by the lid.
        float lk = yLook(f);
        if (lk > 0.0) {
            vec3 YSK = paintLayer(L_HEADS, vec2(942.0, 192.0), e).rgb;
            for (int i = 0; i < 2; i++) {
                vec2 ec = i == 0 ? vec2(950.0, 178.5) : vec2(996.5, 178.5);
                vec2 u = phd - ec;
                float xn = u.x / 12.5;
                if (abs(xn) < 1.25 && abs(u.y) < 12.0) {
                    float x2 = min(xn * xn, 1.0);
                    float arcOld = -3.0 + 5.5 * x2;
                    float yU = mix(arcOld, -6.2 + 7.2 * x2, lk);
                    float yLo = mix(arcOld, 2.4 - 1.4 * x2, lk);
                    float inX = 1.0 - smoothstep(1.0, 1.08, abs(xn));
                    float clr = (1.0 - smoothstep(2.4, 3.4, abs(u.y - arcOld))) * inX * smoothstep(0.0, 0.25, lk);
                    vec3 col = mix(hd.rgb, YSK, clr);
                    float open = fillAA(max(yU - u.y, u.y - yLo), e) * inX;
                    vec3 eye = srgbToLinear(vec3(0.985, 0.96, 0.925));
                    vec2 iu = u - vec2(-3.7 * lk, -1.4);                          // toward her pointing hand, screen-left
                    float ir = length(iu);
                    eye = mix(eye, srgbToLinear(vec3(0.58, 0.34, 0.17)), fillAA(ir - 4.9, e));
                    eye = mix(eye, srgbToLinear(vec3(0.30, 0.15, 0.08)), fillAA(abs(ir - 4.9) - 0.55, e));
                    eye = mix(eye, srgbToLinear(vec3(0.15, 0.08, 0.06)), fillAA(ir - 2.1, e));
                    eye = mix(eye, vec3(1.0), fillAA(length(iu - vec2(-1.7, -1.9)) - 1.0, e));
                    eye *= mix(0.80, 1.0, smoothstep(1.2, 2.4, u.y - yU));          // the lid's shade on the eye
                    col = mix(col, eye, open);
                    float wU = (1.25 + 0.55 * lk) * (0.55 + 0.45 * sqrt(1.0 - x2));
                    col = mix(col, srgbToLinear(INK), fillAA(abs(u.y - yU) - wU, e) * inX);
                    col = mix(col, srgbToLinear(vec3(0.45, 0.24, 0.16)), 0.75 * fillAA(abs(u.y - yLo) - 0.45, e) * inX * smoothstep(0.35, 0.8, lk));
                    hd.rgb = col;
                }
            }
        }
        fig = lay(fig, lay(lay(lg, bd), hd));
    }
    if (qc.x > 1200.0) {
        // ---- Right: his chin sits inside the collar, so the head is painted first ----
        vec4 a = legPaint(L_MLEGF, qc, e, MLEG, mBh, mB, 0.0, MCX, 1.0);
        vec4 b = legPaint(L_MLEGF, qc, e, MLEG, mFh, mF, 0.0, -1.0, 1.0);
        if (mB.g.y > mF.g.y) { vec4 s = a; a = b; b = s; }
        a.rgb *= 0.82;
        vec4 lg = lay(a, b);
        vec2 pb = bodyM(qc, f);
        vec4 bd = paintLayer(L_RIGHT, pb, e);
        vec2 pr = rootM(qc, f);
        lg.a *= mix(bd.a, 1.0, smoothstep(548.0, 550.0, pr.y));
        float tM = clamp((pr.y - 546.0) / 40.0, 0.0, 1.0);
        if (tM < 1.0 && pr.y > 536.0) lg.a *= paintLayer(L_RIGHT, bodyM(qc - vec2(sign(pr.x - 1410.0) * 26.0 * tM, pr.y - 541.0), f), e).a;
        bd.a *= 1.0 - smoothstep(-e, e, pb.y - yHemM(pb.x));               // the jacket ends at its own curved hem
        // the collar piece carries slivers of his neck: they belong to the head underneath, not on top of the chin
        if (pb.y > 224.0 && pb.y < 254.0 && pb.x > 1376.0 && pb.x < 1456.0) {
            float sk = bd.r - bd.b;
            for (int i = 0; i < 4; i++) {
                vec4 nb = paintLayer(L_RIGHT, pb + 2.6 * vec2(i < 2 ? 1.0 : 0.0, i < 2 ? 0.0 : 1.0) * ((i & 1) == 0 ? 1.0 : -1.0), e);
                sk = max(sk, nb.a * (nb.r - nb.b));
            }
            bd.a *= 1.0 - smoothstep(0.10, 0.20, sk);
        }
        vec2 phd = headM(qc, f);
        // lids: a normal blink early and late; through the sigh they sink halfway and he blinks once inside it
        float slow = 1.0 - 0.55 * ramp(f, 41.5, 44.5) * (1.0 - ramp(f, 49.5, 52.0));
        float o = min(min(blink3(f, 8.0), blink3(f, 67.0)), min(blink3(f, 45.5), slow));
        const vec2 ME1 = vec2(1400.5, 197.0), ME2 = vec2(1439.0, 197.2), MR = vec2(10.5, 3.7);
        // the brows come down with the slow lids
        vec2 pbr = slide(phd, vec2(1420.0, 185.5), vec2(44.0, 6.5), vec2(0.0, 2.2 * (1.0 - slow) / 0.55));
        vec2 pe = lidDn(lidDn(pbr, ME1, MR, 0.03, o, 3.0), ME2, MR, -0.03, o, 3.0);
        vec4 hd = paintLayer(L_MHEAD, pe, e);
        float ln = max(lashDn(phd, ME1, MR, 0.03, o, -1.0, 2.0, e), lashDn(phd, ME2, MR, -0.03, o, 1.0, 2.0, e));
        hd.rgb = mix(hd.rgb, srgbToLinear(vec3(0.07, 0.06, 0.08)), ln);
        // under the jaw and beside it the head layer is only under-paint: keep the face and neck, the rest is the
        // dark inside of the collar, and nothing at all outside it
        if (phd.y > 221.0) {
            float inF = mJawIn(phd);
            hd.rgb = mix(srgbToLinear(vec3(0.067, 0.059, 0.067)), hd.rgb, inF);
            hd.a *= mix(step(1377.0, phd.x) * step(phd.x, 1455.0) * smoothstep(222.0, 226.0, phd.y), 1.0, inF);
        }
        fig = lay(fig, lay(lay(lg, hd), bd));
    }
    float rimA = 0.0;
    // backlight: a thin warm rim just inside the silhouettes, strongest toward the sun
    float rim = rimA * (0.5 + 0.5 * exp(-dot(sd, sd) * 0.8)) * (0.85 + 0.15 * sin(t * 2.4));
    fig.rgb += warm * 0.16 * rim * (1.0 - smoothstep(0.25, 0.6, luminance(fig.rgb)));
    fig.rgb += warm * bloom * 0.45;
#ifndef NOFIG
    lin = over(lin, fig);
#endif

    // ---- a few leaves let go of the tree and cross the frame ----
    for (int i = 0; i < 9; i++) {
        float fi = float(i);
        vec3 r = hash32(vec2(fi * 3.7 + 1.0, 11.0));
        float life = fract(t / (2.6 + 1.6 * r.x) + r.y);
        vec2 lp = vec2(60.0 + 520.0 * r.z + life * (420.0 + 500.0 * r.x) + 36.0 * sin(t * 2.2 + fi * 2.0),
                       170.0 + 180.0 * r.y + life * (520.0 + 300.0 * r.z) + 14.0 * sin(t * 3.1 + fi));
        vec2 dl = rot2(t * (2.0 + 2.0 * r.x) + fi) * (q - lp);
        float s = 5.0 + 4.0 * r.y;
        float k = length(dl / vec2(s, s * (0.35 + 0.3 * abs(sin(t * 3.0 + fi * 1.7)))));
        float a = (1.0 - smoothstep(1.0 - 1.2 * e / s, 1.0 + 1.2 * e / s, k)) * smoothstep(0.0, 0.08, life) * (1.0 - smoothstep(0.85, 1.0, life));
        vec3 lc = mix(srgbToLinear(vec3(0.93, 0.86, 0.36)), srgbToLinear(vec3(0.45, 0.50, 0.16)), step(0.5, r.z));
        lin = mix(lin, lc * (0.8 + 0.3 * step(dl.y, 0.0)), a);
    }

    // gentle warm grade that deepens a touch as the camera settles
    lin *= mix(vec3(1.0), vec3(1.035, 1.0, 0.955), 0.6 + 0.4 * z);
    return lin;
}
