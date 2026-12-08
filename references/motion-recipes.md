# Motion recipes: body animation, physics and interaction that passed review

Patterns lifted from the shots that worked, written against the engine's deformers (`engine.md`, `rig.md`). All
are inverse maps: `p` goes in as the position you are painting and comes out as where that paint is taken from.
`f` is the fractional 24 fps frame. Copy the pattern, measure your own joints, tune amplitudes on frames.
`examples/walk/shot.glsl` is the full working version of sections 1 to 6.

## 1. One driver per body: the hips

Everything a body does is read from ONE function of time, its pelvis. The rest of the body calls the same
function LATE. That single habit is what turns "parts wobbling" into "a person moving".

```glsl
// x, y offset in px, z = tilt in rad. xs counts steps: a foot lands at every whole number.
vec4 hipA(float f) {
    float xs = (f - A_LAND) / A_HALF;                       // A_HALF = frames per step, different for every character
    float n = floor(xs);
    float amp = 14.0 + 3.0 * (hash11(n * 3.1) - 0.5);       // no two steps the same height
    float y = amp * (0.42 - stepBob(xs, 0.13, 0.58));       // weight: lowest just after contact, slow rise, quick fall
    float x = -5.5 * sin(PI * xs);                          // over the standing leg
    float tilt = 0.034 * sin(PI * (xs + 0.14));             // hip of the lifted leg drops
    return vec4(x, y, tilt, 0.0);
}
// body height through one step: lowest `lowAt` after the contact, rises for `rise` of the step, then falls fast
float stepBob(float x, float lowAt, float rise) {
    float y = fract(x - lowAt);
    return y < rise ? 0.5 - 0.5 * cos(PI * y / rise) : 0.5 + 0.5 * cos(PI * (y - rise) / (1.0 - rise));
}
```

## 2. The delay chain (follow-through)

```glsl
float chestAng(float f) { return -1.35 * hipA(f - 1.5).z; }                         // shoulders counter the hips, 1.5 f late
float chestSquash(float f) { return 1.0 + 0.003 * (hipA(f - 1.8).y - hipA(f).y); }  // the torso takes the landing
float headAng(float f) { return -0.55 * chestAng(f - 1.5) - 0.35 * hipA(f - 3.0).z; }

vec2 root(vec2 q, float f) { vec4 h = hipA(f); return turn(q - h.xy, HIP, h.z, 1.0); }
vec2 chest(vec2 q, float f) { vec2 p = bend(root(q, f), WAIST, vec2(0.0, -1.0), chestAng(f), 60.0);
                              return stretch(p, WAIST, vec2(1.0, chestSquash(f)), 1.0 - smoothstep(430.0, 470.0, p.y)); }
vec2 head(vec2 q, float f) { return turn(chest(q, f), NECK, headAng(f), 1.0); }
```

Typical delays: chest 1.5 to 2.2 f, head 2.6 to 3.5, hair roots 3.5 to 4.5, hair tips and cloth ends 6 to 8, a held
bag 3 to 9 with a bigger swing. A child always starts from its parent's source position, so it rides the parent.

## 3. Cloth, hair and props are driven by DIFFERENCES of delayed motion

Soft things do not copy the body, they answer its acceleration:

```glsl
vec4 h1 = hipA(f - 1.0), h4 = hipA(f - 4.0), h7 = hipA(f - 7.0);
float w = smoothstep(468.0, 540.0, p.y);                                            // the hanging part of a skirt
p = sway(p, BELT, 235.0, 0.012 * (h4.x - h1.x) - 1.6 * h4.z + 0.010 * (h7.x - h4.x), w);   // swings late
p = stretch(p, BELT, vec2(1.0 + 0.0045 * (h1.y - h4.y) * smoothstep(470.0, 690.0, p.y), 1.0), w);   // flares on the way down
// a heavy bag: bends at the grip, its bottom later still, and it bounces after the body
p = bend(p, GRIP, vec2(0.0, 1.0), 0.020 * (hipA(f - 6.0).x - hipA(f - 3.0).x) + 0.26 * jiggle(f, HIT, 1.25, 3.2), 22.0);
p.y += wBag * 0.22 * (hipA(f - 6.0).y - hipA(f - 3.0).y);
```

After any stop or impact add `jiggle(f, frame, hz, damp)` (loose things: 1.2 Hz, damp 3; tight: 2.4 Hz, damp 5).

## 4. Feet that own the ground

A foot is in one of two states. **Planted**: it moves exactly with the ground under it (the same map that moves
the background), never on its own. **Swinging**: it lifts, the knee folds, it passes and reaches for the next
landing point. Size and height give depth for a walk toward camera, never sideways travel.

```glsl
// stance fraction of the cycle on the ground, then the swing
float x = fract((f - land) / C) * C, st = stance * C;
vec2 g = groundMove(L0, min(x, st));                       // planted: ride the ground from the landing point L0
if (x > st) { float s = (x - st) / (C - st);               // swinging
    g = mix(g, L1, s * s * (3.0 - 2.0 * s));               // to the next landing point (vary L1 a few px per step)
    lift = liftH * pow(sin(PI * pow(s, 0.72)), 0.85); }    // early lift, late reach
// contact shadow: tight, dark, fused to the sole from strike until the heel peels
float contact = on * (1.0 - smoothstep(0.30, 1.0, dot((q - g) / vec2(0.6 * w, 6.0), (q - g) / vec2(0.6 * w, 6.0))));
```

The leg hangs from the posed hip to that foot: thigh and shin shorten as the foot lifts (the knee comes at the
lens and swells about 10%), the cuff rides up and drops a frame or two late, the arriving shoe is 10 to 15%
larger. Show the sole only on a lifted foot; a planted shoe is seen from front-above. If the drawing hides one
leg, draw the visible leg twice, mirrored about the body's centre line. Cast the long shadow from the POSED legs
(sample the leg layers along the light direction), and mask the baked shadow out of the background first.

## 4b. Running or walking in profile: solve the leg from the foot

Give each foot a target every frame: planted = it moves with the scrolling ground; swinging = a path through
toe-off, heel-up behind, knee-high passing, reach, landing (keys relative to the hip). Solve the leg from hip H and
ankle target T with two-bone IK (thigh length A, shin length B, measured from the art), then pose the leg layer:

```glsl
vec2 d = T - H; float L = clamp(length(d), 80.0, A + B - 2.0);
float thigh = atan(d.y, d.x) - acos(clamp((A * A + L * L - B * B) / (2.0 * A * L), -1.0, 1.0));   // knee forward, figure facing +x
float knee  = PI - acos(clamp((A * A + B * B - L * L) / (2.0 * A * B), -1.0, 1.0));              // 0 = straight
vec2 p = turn(root(q, f), HIP, thigh - THIGH_DRAWN, 1.0);
p = bend(p, KNEE, ANKLE - KNEE, knee - KNEE_DRAWN, 30.0);
p = bend(p, ANKLE, footDir, footAngle, 14.0);                  // keep a planted sole flat on the ground
```

`bend` is clean to about 0.9 rad from the drawn angle: if one leg is drawn nearly straight and must fold, paint both
legs from the leg that is drawn bent and darken the far one; keep the unused leg as a never-painted layer so the
background is filled under it. For a tracking shot, the hole where the figure was drawn would scroll across the
screen as a smear: mask it as a never-painted layer with `"dist": true`, refill those pixels from a clean strip of
the same picture, keep distant layers nearly still and scroll only the ground at run speed.

## 5. Arms: shoulder leads, elbow follows, wrist drags and flicks

```glsl
float ant = bump(f, 48.5, 7.0);                                              // anticipation: pull back first
float aSh = -0.16 * ant + 0.15 * thrust(f, 55.0, 7.0);                       // shoulder goes first
float aEl = elbow(f) + 0.10 * jiggle(f, 57.5, 2.2, 5.0);                     // forearm 1.5 f later, overshoots, settles
float aWr = -0.34 * thrust(f, 58.0, 3.0) + 0.14 * jiggle(f, 59.0, 2.4, 5.0)  // hand 3 f later
          + 1.25 * (elbow(f - 2.4) - elbow(f));                              // and it DRAGS behind the moving elbow
vec2 p = chest(q, f);
p = turn(p, SHOULDER, aSh, 1.0);
p = bend(p, ELBOW, WRIST - ELBOW, aEl, 36.0);
p = bend(p, WRIST, handDir, clamp(aWr, -0.42, 0.50), 18.0);                  // clamp: a wrist tears past about 0.5 rad
// a thrust that arrives at frame a and relaxes
float thrust(float f, float a, float hold) { float x = f - a; return x < 0.0 ? 0.0 : exp(-x / hold) * (1.0 - exp(-x / 0.7)); }
```

One clear accent beats four even sweeps. Lift the shoulder and collar with a raised arm
(`p.y -= lift * ellipseMask(...)` on the body layer). Idle arms still swing against the legs.

## 6. Faces and awareness

- **Look chain**: eyes first (`slide` the iris 1 to 4 px), head 2 to 4 frames later (`turn` at the neck plus
  `slide` of the face features 4 to 14 px), chest and hips after that. Write each as `ramp(f, a, b) - ramp(f, c, d)`.
- **Blink**: `lidSrc` + `lashLine`, three drawings (half, shut, shut, half), never held:
  `float blink3(float f, float a) { float x = f - a; return (x < 0.0 || x >= 4.0) ? 1.0 : ((x < 1.0 || x >= 3.0) ? 0.5 : 0.0); }`
- **Talk and laugh**: `jaw` for the mouth, plus the chest (`stretch` 1 to 2%), shoulders and head rocking on the same
  rhythm a frame or two apart. A laugh comes in fits (an envelope times a fast shake), not a constant wobble.
- **Reactions**: B answers A 4 to 8 frames after A's action peaks: a glance, a lean away, an eye-roll, a sigh
  (shoulders up over 6 frames, dropped over 7, head sinking). Without this, figures share a frame but not a scene.
- Keep eyes the character's own shape; move only the iris inside them.

## 7. Hits: punches, kicks, impacts

Frames at 24 fps: anticipation 4 to 6 (body coils away, weight on the back foot), strike 2 to 3 (limb stretched
10 to 20% along its axis with `stretch`, a smear or speed lines, camera pushes with it), contact 1 to 2 (white or
inverted flash by `exp(-(f - HIT) / 0.7)`, hit-stop: hold the pose), follow-through 6 to 10 (overshoot with
`spring`, cloth and hair arrive late with `jiggle`). The hit starts at the feet: hips turn first, chest, then
shoulder, elbow, fist, each 1 to 1.5 frames later. The target reacts on the contact frame: squash toward the blow,
head snaps away 1 frame later, debris and dust leave from the contact point, the camera shakes with a decaying
`exp`. Put the contact on a beat.

## 8. Things that are not people

Fire, smoke, water, ink, energy, snow, crowds, buildings: each moves by its own rule, no part of the frame is dead.
- Fire and smoke: `fbm` fields scrolling upward at two speeds, warping the traced layer's sample position; licks
  detach as separate blobs.
- Water and reflections: horizontal shimmer rows, ripples expanding from where something touches.
- Ink and titles: strokes revealed in stroke order by a growing mask, wet edge bleeding, splatter flying on beats.
- Energy and lightning: re-seeded every 2 to 3 frames (`floor(f / 2.0)`), never a smooth slide.
- Rain, snow, embers, petals: per-cell hashed particles with their own speed and size, parallax in two or three
  depths, and they react (pushed out by a shockwave, sucked toward a vortex).
- A place: parallax between traced layers, lights flicker, signs sway, a slow camera move with an eased start and
  stop. A machine or prop: it has weight, it settles, it casts a contact shadow.

## 9. The world answers

Background moves against travel (flow the ground toward its vanishing point; planted feet use the same map).
Cast shadows come from posed parts. Light on the figures breathes with the scene (rim light only on real outline
edges, not on cut edges between parts). Every step, landing and hit leaves something: dust, a ripple, a shake.
