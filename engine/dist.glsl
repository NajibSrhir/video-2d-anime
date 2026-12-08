#ifndef HAS_DIST_L
const int DIST_L[4] = int[4](1, 2, 3, 4);
#endif
// One-time pass: signed distance to each layer's silhouette (layers 1..4 in R, G, B, A), +-64 px around 0.5.
vec4 dataAt(int i) { return texelFetch(uData, ivec2(i & 1023, i >> 10), 0); }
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
void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    vec2 q = vec2(fragCoord.x, iResolution.y - fragCoord.y) * (REF_SIZE.y / iResolution.y);
    vec4 o = vec4(1.0);
    for (int c = 0; c < 4; c++) {
        int L = DIST_L[c];
        if (L < 1 || L >= NLAYER) continue;
        float v = clamp(0.5 + sdEdges(q, SIL_BASE + LAYER_SIL0[L], LAYER_NSIL[L]) / 128.0, 0.0, 1.0);
        if (c == 0) o.r = v; else if (c == 1) o.g = v; else if (c == 2) o.b = v; else o.a = v;
    }
    fragColor = o;
}
