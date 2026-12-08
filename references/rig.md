# Rig: these are characters in code, so ANIMATE them

Read this before any shot with a figure in it. The shader API it uses is in `engine.md`.

The first film made with this engine was rejected twice by the person it was made for. First cut (camera moves,
small sways, flashes on traced pictures): "static, looks like image cut-outs". Second (legs stepping under bodies
that all bobbed the same way): "looks so fake ... only legs move and the entire body has the same animation, there
is no real interaction and body physics and movements". The bar is drawn TV anime: every figure acts with its
whole body, in its own way, with weight, and reacts to the others. Output is smooth 30 fps. No new images per pose:
everything comes from the traced art and code.

`f` is the frame number in 24 fps units and is FRACTIONAL (the renderer samples at 30 fps): never test `f == 27.0`,
use `step`, `smoothstep`, `ramp`. `examples/walk/` in the skill folder is the worked example of the tools (part
cutting, under-paint, shared palette, gait, drawn shoes and hems, rim-free blinks, cast shadows, a flowing road):
read its `RIG.md`, `shot.json` and `shot.glsl`. It took three passes and two critics to get there; the lessons are
below so you do not repeat them.

### 0. Analyse the body first, in writing: `shots/<id>/RIG.md`

Look at the art (gridded: `python3 engine/part.py IMAGE --view x,y,w,h --step 20 --out view.jpg`) and write, for
every figure: the view (front, 3/4, side, back), and its skeleton in reference pixels: head centre and radii,
neck, each shoulder, elbow, wrist, the waist, each hip, knee, ankle, eyes (centre, half width, half height), mouth,
hair roots, anything held or worn loose. Say which limbs are hidden or cropped. Then the ACTING: who this person
is in this moment (cocky, exhausted, laughing, afraid), what the body does about it on which frames, who or what
they react to, and the chain each motion travels (hips -> chest -> head -> hair). Only then cut masks.

### 1. Cut the figure into parts

A part is anything that must pass over or under another part, or move far: each arm (shoulder to fingertips, one
layer), each leg (hip to sole), the head with its hair, the body, held objects. Elbows, knees, wrists, the neck
and the waist do NOT need their own layers: they bend inside a layer with `bend`. Up to about 14 layers.

```
python3 engine/part.py IMAGE OUT.png --poly "x,y x,y ..." --within masks/whole.png     # a limb = polygon inside the figure
python3 engine/part.py IMAGE OUT.png --from masks/whole.png --sub masks/legs.png        # the rest of the body
python3 engine/part.py IMAGE OUT.png --flood "x,y,tol;..." --ink 4 --close 5            # a flat-colour part (skin, tights, a bag)
```

Expect to write a short `masks/make_parts.py` per shot (as in the walk example): GrabCut (`mask.py`) gets you a
start and often swallows a slab of similar-coloured background (a lit city, flames); colour rules and polygons
finish it. After cutting, grow each figure mask onto its own rim-light and ink colours (a few 3x3 dilations limited
to those colours) so no outline stays behind in the background and shows as a floating stroke when the part moves.

Read the `_overlay.jpg` every time. Cut limbs where clothing hides the joint (trouser top under the jacket hem,
sleeve at the shoulder seam). Take shoe soles and other bits an older whole-figure mask missed. In `shot.json`:
list parts back to front; give all parts of one figure the same `"palette": "name"` so their colours match exactly;
let a lower part continue under the one that covers its joint with `"under": {"body": 46}` (pixels, per named
layer; keep it narrow, under-paint is only nearest colours and a wide one shows as a flat slab). If the drawing
hides most of a limb, draw the visible twin flipped about the body's centre line (see the walk example). Show a limb
above its joint line only where the covering part's alpha is 1, and keep rim lights off cut edges. Up to four
layers can be `"dist": true` for `layerDist`.

The background behind a figure is unknown: it is filled with a blur. A part may swing well away from where it was
drawn, but look at what it uncovers; if a halo shows, darken or cover it (shadow, dust, speed lines), move the
camera with the figure, or keep that part's travel smaller. A baked cast shadow can be masked as its own unused
layer (the background is then filled under it) and cast again in the shader from the posed parts (`legShadow`).

Lessons from the worked example: an old whole-figure mask often contains background (sky between hair spikes,
foliage between bag handles): remove it by colour before cutting parts. Flat dark clothing traces with speckle at
low `merge`: use `merge` 12–14 and `min_area` 2.5 for that palette. The blurred background fill leaves dark knots
where a gap between limbs was enclosed: paint over them in the shader. For a walk toward the camera, the walk
example flows the road and moves each planted foot by the same map, so feet do not skate.

### 2. Pose with deformers (inverse maps: position in, source position out; chain parent first, then child)

| deformer | use |
|---|---|
| `turn(p, pivot, ang, w)` | rigid turn of a whole part layer about its joint (w = 1), or of a soft-masked region |
| `bend(p, joint, dir, ang, soft)` | elbow, knee, wrist, finger group, neck, waist inside one layer; clean to ±0.9 rad |
| `stretch(p, pivot, s, w)` | squash and stretch; a limb foreshortening toward the camera; breathing chest |
| `sway(p, root, len, ang, w)` | hair locks, scarf ends, skirt hems, straps: more turn further from the root |
| `slide(p, c, r, d)` | features travel across the head (head turn / nod, 4–14 px); iris looks around (1–4 px) |
| `blink(p, c, r, open)`, `blinkCurve(f, every, seed)` | eyelids |
| `jaw(p, c, r, open)` | talking, laughing, shouting; the chin travels |
| `ramp`, `snap`, `bump`, `spring(f, a, hz, damp)`, `jiggle(f, a, hz, damp)` | ease; pose change with overshoot; anticipation or hit; arrive-and-settle; wobble after an impact |

A whole arm: `pA = turn(bodyPose(q), SHOULDER, aSh, 1.0); pA = bend(pA, ELBOW, dirToHand, aEl, 40.0);
pA = bend(pA, WRIST, dirToFingers, aWr, 20.0);` then `paintLayer(L_ARM, pA, e)`. A child always starts from its
parent's source position, so it rides the parent.

### 2b. Draw what the drawing lacks

One illustration holds one pose. Warping it cannot make a flat planted shoe out of a lifted one, a shut eye out
of an open one, an open hand out of a fist, or a knee coming at the lens. A critic failed the worked example for
exactly this ("both boots point toes-down in every frame", "the closing eyes collapse into a scribble"). This is
code: DRAW the missing piece in the shader, in the art's own flat colours with the same ink line, and composite it
over or instead of the traced part for the frames that need it (cross-fade over 1–2 frames, or swap on a cut of
motion). `celShape(d, fill, ink, inkW, e)` paints any signed-distance shape cel-style; `eyelid(...)` is a ready
drawn blink. Measure colours from the art (`python3 -c "import cv2; print(cv2.imread('ref/gen/X.png')[y,x][::-1]/255)"`).
Typical drawn pieces: a front-view shoe planted flat (toe box, sole line, laces), the sole of a lifted foot, a
foreshortened shin or forearm, closed eyelids, an open or changed mouth shape, a hand, cloth folds that open and
close at a bending joint, a hem that hangs and swings over the part below it instead of a straight cut.

Hard lessons from the critiques of the worked example (it scored 4/10, then 5/10, because of these):
- A drawn piece must be indistinguishable from the art beside it: same line weight (thin, varied), same two-tone
  shading, same amount of detail (laces, tongue, tread, seams). A plain filled shape with a heavy even outline
  reads as a sticker. If you cannot draw it to that level, get the pose out of the traced part itself (turn it,
  `bend` it, `stretch` it, tip the toe) rather than swapping in a simpler drawing.
- One design per thing. Never let a traced shoe and a drawn shoe alternate on the same foot; never pop between
  two drawings in one frame: in-between over 2–3 frames, or change during fast motion.
- Blinks: `eyelid()` paints a flat skin patch and showed as goggles (a visible oval with a line across).
  Use `lidSrc()` + `lashLine()` (the lid is the layer's own skin, cloned; no rim), keep the closed eye to one lash
  line at the bottom of the socket, 1-2-1 frames, and never hold a "blink" for more than 3 frames.
- Opened or redrawn eyes must be the character's own eyes (shape, lid weight, iris colour), and must look AT
  something that is where the pupils point.
- Legs walk, feet do not pump: the knee breaks and comes forward under the cloth, folds compress, the cuff rides
  up and drops late, the arriving shoe is 10–15% larger and lower than the one behind, and a tight dark contact
  shadow is fused to every planted sole until the heel peels.
- No straight cut may ever be visible: a hem is a curve that tilts and wrinkles with the hips, and no light line
  runs along it.
- An exact loop shows: offset head, hair or hands inside a repeating cycle.

### 3. What "animated" means here (the critic checks every line)

1. **Whole body, every figure.** Pelvis, chest, head, both arms (shoulder AND elbow), both legs (hip AND knee),
   hands or what they hold, eyes, mouth, hair, loose cloth: each visibly moves on its own curve. `qa/motion.jpg`
   (from `engine/motion.py`) shows dead parts as dark: there must be none on a figure.
2. **No two figures move alike.** Different rhythm, stride, amplitude, posture and attitude per person. Never feed
   two figures the same function with a phase offset, and never let them step on the same clock: give each their
   own cycle length (say 20, 26 and 29 frames) so contacts do not coincide.
3. **Motion travels through the body with delay.** Write each pose as a function of time and call it LATE for what
   follows: chest = hips at f − 1.5, head at f − 3, hair roots at f − 4, hair tips and cloth ends at f − 6..8,
   a held bag at f − 5 with a bigger swing. Things that stop keep going and settle (`spring`, `jiggle`).
4. **Weight.** A landing foot drops the body fast and it recovers slowly; the hip over the standing leg rises, the
   other drops, shoulders tilt the opposite way; arms swing against the legs; a punch starts from the feet and
   hips. Anticipate before every big move (pull back 3–6 frames), overshoot after it.
5. **Planted means planted.** A foot on the ground travels exactly with the ground under it (move the background
   or the figure so that it does); only a lifted foot moves freely.
6. **They are alive and aware.** Eyes lead, then the head, then the body. Figures look at each other and at what
   happens, speak or laugh with jaw AND chest AND shoulders, blink, breathe, shift.
7. **Nothing is a pure sine loop.** Vary each cycle (a longer step, a head toss, a stumble, a glance); use
   asymmetric curves; follow arcs.
8. **The world answers.** Cast shadows follow the posed parts; ground and background move against travel; dust,
   leaves, hair, cloth, water react to steps and hits.
9. **Pause test.** Stop on any frame: it must look like a correct drawing of that pose. Feet on the ground are
   flat on the ground, limbs keep their length and thickness, legs travel forward and back (scale and height),
   not side to side, faces stay on model through blinks and turns, and nobody shrinks while walking toward us.
10. **Clean.** No seams or gaps at joints, no flat slabs of under-paint, no blur halos, no tearing, no popping,
   faces stay on model.

### 4. Review motion, not stills

```
python3 engine/motion.py shots/<id> --rect x,y,w,h --start 30 --step 1 --count 8 --tag figure1
```

writes `qa/motion.jpg` (what moves, what is dead) and `qa/strip_figure1.jpg` (consecutive frames at full size).
Look at every figure this way, at two or three places in the shot, and fix what you see. Keep `RIG.md` true to
what you built.

Deliverable: `shots/<id>/frames/` at 30 fps (90 frames for a 72-frame shot, 45 for 36, 135 for 108, 180 for 144),
`shots/<id>/<id>.mp4`, `RIG.md`, rendered with `node engine/render.mjs shots/<id>` (multi-cut shots: render each
part, then `python3 engine/join.py shots/<id> p1 p2 ...`).

## Motion that holds as drawing (any action, any story)

The story decides WHAT moves; these rules only say how to tell that a move is drawn and not slid. They come from
four blind reviews of the same shot (scores 4, 4, 3, 4 out of 10) whose remarks were the same every time.

- **A move is never one pose carried across the frame.** Any action longer than about 8 frames shows at least
  three silhouettes that differ at a glance (fill the figure black: if the three shapes overlap, it is one pose).
- **Amplitude is judged on screen, not in degrees.** A joint that turns 40 degrees inside a traced sleeve can be
  invisible. A preparation, a reach, a turn or a settle must move the body's mass by about 8% of the figure's
  height or more, or the eye reads a hold.
- **When the art cannot reach the pose, add a picture, do not bend further.** Bending a traced part past what it
  contains tears it (bands across cloth, skin patches, hair that changes shape). Ask for one more key picture for
  that pose (same cast sheet, same framing) and cut or in-between to it over 2 to 3 frames. A written acting
  plan alone did not raise the score (measured); the extra picture is the next thing to try, not yet measured.
- **Fast motion is an opaque drawing.** A smear is one stretched, inked shape held 1 to 2 frames. Transparent
  copies of a limb read as a cross-fade, never as speed.
- **No dead holds.** In any held pose, something with weight changes every 8 to 10 frames and something else
  answers it a few frames later (another character, cloth, hair, the ground).
- **Frame the whole action.** A full-body action is framed wide enough for the whole body and what it stands on;
  push in only on the accent.
- **The drawing survives a freeze.** Stop on any frame at full size: no band, no pasted patch, no torn edge, no
  ghost. These cost more points than weak acting.
- **Proof comes from fresh eyes.** "Seen at frames X to Y" is only true when someone who did not write the shader
  sees it in consecutive full-size frames. The author's own check passed moves the critic could not see.
