# Shot engine: one illustration → an animated film shot, drawn by a fragment shader

The engine lives in the project's `engine/` folder. How to ANIMATE with it is in `rig.md`: read both.

Each shot of the film is rebuilt from one detailed illustration in `ref/`. The illustration is traced into polygon
layers (numbers in a data texture), and a fragment shader paints those polygons as signed-distance fills every frame.
Because the shader paints from geometry, the camera can move and zoom at any size and stay sharp, and each layer can
be re-posed by sampling it through a warp. `examples/walk/` in the skill folder is a worked example (three people
walking): read its `shot.json`, `shot.glsl` and `RIG.md` before writing your own.

Shots are written in 24 fps frame numbers (`f`), 1920×1080, and rendered at the film's output rate (30 fps by
default), so `f` is fractional. With a song, convert its tempo to frames per beat (160 BPM = 9 frames) and land
actions on beats. Colour is linear inside `shot()`; the engine encodes it.

## Workflow

```
python3 engine/mask.py ref/X.png shots/ID/masks/NAME.png --rect x,y,w,h [--fg "x,y,r;..."] [--bg "x,y,r;..."] [--fill] [--keep-largest] [--close 5]
python3 engine/trace.py shots/ID          # shot.json + masks -> build/data.f32, consts.glsl, preview.jpg
python3 engine/build.py shots/ID          # + shot.glsl -> build/shot.html (lints; fix every ERROR)
node engine/render.mjs shots/ID --still 0,18,36,54     # quick stills in qa/still_NNNN.jpg
node engine/render.mjs shots/ID           # all frames -> frames/, ID.mp4, qa/sheet.jpg, qa/strip.jpg
python3 engine/motion.py shots/ID --rect x,y,w,h --start 30 --count 8 --tag fig   # consecutive frames to judge motion
```

Run everything from the project root. `render.mjs` takes a machine-wide lock, so just call it and wait. A full
1080p shot renders in seconds.

1. **Look at the illustration** (Read the image). Decide which parts move on their own: each becomes a layer with a
   mask. The first layer is always the background and needs no mask. A figure is cut into
   parts as in `rig.md` (often 5–10 layers); scenery that only needs paint stays in the background.
2. **Cut masks** with `engine/mask.py` (GrabCut). Read the `_overlay.jpg` it writes and fix the mask with `--fg` /
   `--bg` discs until the edge follows the drawn outline. You may also build a mask with your own OpenCV code (colour
   thresholds, flood fill) when that is more reliable. Masks are white = layer, same size as the image.
3. **Write `shot.json`**, run `trace.py`, and Read `build/preview.jpg` (source | traced). Tune per layer:
   - `k` colour classes (cel art 12–24, painterly 28–48), `merge` (Lab distance below which classes fuse; 5–8),
     `eps` (0.4 crisp line art, 0.6–0.9 looser), `min_area` (1.5 keeps thin lines, 4+ drops noise),
   - `soft` (reference pixels of edge blend: 0 for cel, 1.5–4 for fire, glow, painted skies),
   - `mode: "grey5"` for black-and-white manga paper, `light_split` (Lab L, e.g. 185) to give white hair its own
     classes, `outline` (px) + `outline_color` to redraw a figure's ink outline from its silhouette (use it when the
     source has an outline: glow-tinted edge pixels otherwise trace as pale lines),
   - `inpaint` (background only): fills the area under the other layers so a moved figure reveals paint.
   Keep total edges under about 400k.
4. **Write `shot.glsl`**: one function `vec3 shot(vec2 fragCoord, float t, float f)` (t seconds, f frame number).
5. **Render stills, then the full shot. Judge motion with `engine/motion.py`** (consecutive full-size frames of each
   figure, plus `qa/motion.jpg` for dead areas): look for popping, tearing at mask seams, parts sliding off their
   joints. `--still` checks are free; a "round" is one full render plus a motion review.

## Shader API (engine/engine.glsl)

```glsl
vec2  camera(vec2 fragCoord, vec2 center, float viewH, float roll, out float e);  // -> reference position q
vec4  paintLayer(int L, vec2 p, float e);     // linear RGB + coverage of layer L at reference position p
float layerDist(int L, vec2 p);               // signed px distance to layer L's silhouette (L >= 1), + outside, +-60
vec2  turn(vec2 p, vec2 pivot, float ang, float w);   // inverse pose: part around pivot turned by ang, weight w
float boxMask(vec2 p, vec2 lo, vec2 hi, float feather);
float ellipseMask(vec2 p, vec2 c, vec2 r, float feather);
vec3  over(vec3 dst, vec4 src);               // composite
float ramp(float f, float a, float b);        // eased 0..1 between frames a and b
// deformers (inverse maps; details and use in rig.md and motion-recipes.md)
vec2  bend(vec2 p, vec2 joint, vec2 dir, float ang, float soft);     // elbow, knee, wrist, neck, waist inside one layer
vec2  stretch(vec2 p, vec2 pivot, vec2 s, float w);                  // squash and stretch about a pivot
vec2  sway(vec2 p, vec2 root, float len, float ang, float w);        // hair, cloth, straps: more turn further out
vec2  slide(vec2 p, vec2 c, vec2 r, vec2 d);                         // features across a head; an iris in an eye
vec2  jaw(vec2 p, vec2 c, vec2 r, float open);                       // talking, laughing
vec2  lidSrc(vec2 p, vec2 c, vec2 r, float tilt, float open, float up);   // blink: lid cloned from the layer's own skin
float lashLine(vec2 p, vec2 c, vec2 r, float tilt, float open, float e);  // ... and its one lash line
vec4  celShape(float d, vec3 fill, vec3 inkCol, float inkW, float e);     // draw a signed-distance shape cel-style
// timing
float snap(float f, float a, float n);   float bump(float f, float a, float n);     // overshoot step; 0 -> 1 -> 0
float spring(float f, float a, float hz, float damp);  float jiggle(float f, float a, float hz, float damp);
float blinkCurve(float f, float every, float seed);    float on2s(float f);
```

Layer ids are constants named from shot.json: `L_BG`, `L_<NAME>`. Reference coordinates are the image's own pixels,
**y down**, origin top-left; `REF_SIZE` is the image size. The vendored library (`engine/vendor/glsl/*.glsl`) is
bundled by name: `fbm` (about −1..1), `valueNoise` (0..1), `gradientNoise`, `hash11/12/13/32`, `rot2`,
`srgbToLinear`, `luminance`, `mixOklab`, `sdCircle`, `sdSegment`, `smin`, and more: see
`engine/vendor/references/library-index.md`. Optional `#define SHOT_GRAIN 0.02` and `#define SHOT_VIGNETTE 0.3`.

**Angles.** Reference coordinates are y down, so a positive angle in `turn`, `bend` and `sway` turns a part clockwise
on screen; `atan(d.y, d.x)` of a y-down vector uses the same sense. **Hashes.** `hash11` and `hash12` take cell
indices: pass whole numbers (`floor(x)`, `n * 7.0 + 3.0`), fractions collapse to the same value. **Names.** `PI` and
`TAU` are library constants: use them, never `#define` them. Compile errors quote line numbers of
`build/shot.bundled.glsl`, not of your `shot.glsl`.

**Camera.** The frame is 16:9 and the illustrations are tall. `viewH` is how many reference pixels the frame is
tall; the frame is `viewH * 16/9` wide. A view wider than the image shows nothing beyond its edges, so either stay
inside the image (`viewH <= REF_SIZE.x * 9/16`) or fill the sides yourself (mirror and dim the background beyond its edge). The camera supports the acting:
animate the figure first (`rig.md`), then add a push, a drift or a cut on a beat.

**Posing.** To move a part, paint its layer at a *source* position: start from `p = q`, then
`p = turn(p, joint, angle, weight)` for each joint, torso outward, where `weight` is a soft mask of the part
(`boxMask`, `ellipseMask`, or smoothsteps on `q`). Keep angles small (0.01–0.06 rad) unless the mask isolates the
part cleanly, or the art tears. Offsets work too (`p.y += rise`). Sample `layerDist` at the same posed `p` so glows
follow the moved silhouette. Squash, stretch, breathing and hair/cloth sway are all pose warps.

**Effects** are yours to write procedurally in `shot()`: glow from `layerDist`, flames from `fbm` drifting upward,
rain, motes, speed lines, flashes on beats, ink reveals (multiply by a mask that grows with `f`). Draw them in
linear light and keep them in the palette of the illustration.

## Rules

- Write only inside `shots/<your id>/`. Do not edit `engine/`, `ref/` or other shots. If the engine blocks you,
  work around it in your shot and say so in your report.
- The illustration is the look. Match it; do not redesign the character.
- No float-literal sloppiness: GLSL ES 3.00 (`2.0`, not `2`), no `smoothstep` with decreasing edges (the lint
  rejects it: write `1.0 - smoothstep(lo, hi, x)`), guard `atan(0,0)` and divisions.
- At most 2 full render-and-review rounds: plan the whole rig and motion before the first render.
- Leave `frames/` in place (the film cut uses them). Delete scratch images you no longer need.
- Final report: layers and how each was masked, what moves and on which beats, edges total, known flaws.

## 16:9 key art and multi-cut shots

Key art made for this pipeline (see `key-art.md`) is 1920×1080, flat cel anime with ink outlines, composed for 16:9. With such an image
`viewH = 1080.0` at `center = (960, 540)` shows the whole picture; anything smaller is a push-in. Do not show beyond
the image edges (`viewH <= 1080`, and keep the window inside 0..1920 × 0..1080), so camera moves are pushes, drifts
and pans inside the picture. Give each moving character or object its own masked layer so it keeps its own colour
classes (one layer for the whole image loses skin tones); up to four layers can carry a distance channel
(`"dist": true`). Typical cel settings: `k` 16–24,
`eps` 0.5, `min_area` 2, `merge` 6, `outline` 0 (the art already has ink lines). A full 1080p image traces in about
10 s; anything up to about 450k edges is fine.

`shots/PLAN.md` says, for every shot, which images to use, the cut points, and what must happen on which frame.

A shot with several cuts is built as **parts**: each part is an engine shot of its own in `shots/<id>/<part>/`
(`p1`, `p2`, ...) with its own `shot.json` (its own `"image"` and `"frames"` = the part's length), masks and
`shot.glsl`, where `f` counts from 0 at the start of the part. Trace, build and render each part with the same
commands (`python3 engine/trace.py shots/<id>/p1`, ...), then join:

```
python3 engine/join.py shots/<id> p1 p2 p3     # -> shots/<id>/frames, <id>.mp4, qa/sheet.jpg, qa/strip.jpg
```

Part lengths at 30 fps rarely divide evenly (18 f = 22.5 frames): after joining, the shot must have exactly
`round(frames * fps / 24)` frames, so drop or add one frame at a cut where needed (a flash frame hides it).

A single-cut shot is built directly in `shots/<id>/` as before. Either way the result must be exactly the shot's
output frame count in `shots/<id>/frames/` plus `shots/<id>/<id>.mp4`.

One traced drawing holds one pose. Bend, turn and slide parts with the deformers in `rig.md`; draw what the drawing
lacks (`rig.md` 2b); cut to a second picture only for a change of view. A reveal can be a mask that grows, an
inversion, or a silhouette (paint the layer's coverage in one flat colour) that fills in.
