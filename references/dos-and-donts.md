# Do and don't: everything the first film paid to learn

That film (37 shots, 114 s) was delivered three times. Each list item below cost a redo, a failed review or wasted
agent runs. Read before starting and again before fanning out.

## Pictures

| don't | do |
|---|---|
| Trace your own render or redraw when the user supplied art | Trace the user's files; they are the look |
| Use painterly, soft or grainy key art | Flat cel, hard ink lines (`key-art.md`) |
| Trace a whole picture as one layer (skin goes grey, colours merge) | One masked layer per character, then per moving part; one shared `palette` per figure |
| Trace thin lines and small faces at 1x | 2x upscale or a line-hardened copy; a separate layer for faces |
| Re-submit a generation that timed out; spend credits unasked | Ask first, state cost, wait on the job |

## Motion

| don't | do |
|---|---|
| Call camera pushes, sways, shakes and flashes "animation" | Animate the figure: limbs, face, hair, cloth, props; camera last |
| Move only the legs under a body that bobs | Whole body, driven from the hips, each part late by a few frames |
| Give two figures the same motion function with a phase offset, or the same step length | Different cycle length, stride, posture and attitude per person |
| Stretch one drawing into a pose it does not contain | Draw the missing piece in code at the art's level, or cut to another picture |
| Swap a traced shoe for a simpler drawn one mid-step; pop between two drawings | One design per thing; get views out of the traced part (turn, bend, tip); in-between over 2 to 3 frames |
| Paint a flat skin patch for a blink (reads as goggles) | `lidSrc` + `lashLine`: the layer's own skin, one lash line, 1-2-1 frames |
| Let feet slide, shrink figures that walk toward camera, scissor legs sideways | Planted foot moves with the ground; depth by scale and height; contact shadow fused to the sole |
| Leave straight cuts, wide under-paint slabs, rim light on cut edges, blur halos | Curved hems that follow the hips, narrow `under`, cover or avoid what a moved part reveals |
| Hold poses on twos or loop a bare sine | Smooth 30 fps, asymmetric curves, vary each cycle, settle with `spring` / `jiggle` |
| Test `f == 27.0` (f is fractional at 30 fps) | `step`, `smoothstep`, `ramp`, `exp` |

## Review

| don't | do |
|---|---|
| Approve from stills, contact sheets or your own description | Consecutive full-size frames per figure (`motion.py`), plus `qa/motion.jpg` for dead areas |
| Let the animator grade its own shot | A blind critic that sees only frames and the plan |
| Say "smooth" or "done" without playback | Say what was checked and what was not; give scores as they are |
| Trust a critic score as the user's taste | Show the user a clip early; their reaction outranks the score |

## Process and cost

| don't | do |
|---|---|
| Fan out all shots before one is proven and shown | Prove the hardest character shot, send a looping clip, then fan out |
| Run critic, fix, critic, fix ... | Animator, ONE critic, ONE fix pass. At most 2 render-and-review rounds per agent |
| Put the most expensive model on every animator | A fast cheaper model for the fan-out (18 shots, 54 agent runs: about 30 min) |
| Stop a run to change the plan while agents are mid-shot | Let in-flight agents finish; change the script for the ones not started |
| Let agents edit the engine, other shots, or leave servers running | Each agent writes only inside its shot folder; engine and art are read-only |
| Render several shots on the GPU at once | `render.mjs` takes a machine-wide lock: just call it and wait |
| Poll agents or re-read their transcripts | Wait for completion; read the files they wrote |
| Send a 500 MB master to a phone | Send the 1280-wide preview (under 30 MB) early and often |
| Deliver only a video when the brief says "code" | Also build the one-file HTML and verify it against the cut |

## Shader gotchas

- GLSL ES 3.00: float literals (`2.0`), no `smoothstep` with decreasing edges (write `1.0 - smoothstep(lo, hi, x)`;
  the build lints it), guard `atan(0,0)` and divisions.
- `PI` and `TAU` are library constants: never `#define` them in a shot (`build.py` refuses it). `half` is a reserved
  word. Compile errors quote line numbers of `build/shot.bundled.glsl`. Define a function before its first use.
- `hash11` / `hash12` take whole numbers (cell indices); positive angles turn clockwise on screen (y is down).
- Big constant arrays fail to compile on ANGLE: geometry lives in the data texture, keep your own tables small.
- `layerDist` is clamped to about 60 px: glows must fade out before that. Only four layers get a distance channel
  (`"dist": true`).
- `fbm` returns about -1..1, `valueNoise` 0..1.
- Keep one traced picture under about 450k edges; tune `k`, `eps`, `min_area`, `merge` rather than adding layers.
- Multi-part shots: output frame counts must add up exactly (18 f is 22.5 frames at 30 fps).
