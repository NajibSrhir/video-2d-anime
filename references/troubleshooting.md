# Troubleshooting: what went wrong on the first film, and the fix

## Picture

| symptom | cause | fix |
|---|---|---|
| Faces and skin go grey after tracing | whole image traced as one layer: skin got merged into nearby classes | one masked layer per character, then per part; shared `palette` |
| Thin ink lines dashed or gone, small faces blank | anti-aliased lines thinner than a class at 1x | trace from a 2x upscale or a line-hardened copy; separate face layer; lower `min_area`, `eps` 0.15 to 0.3 |
| Flat dark clothes look speckled | too many near-identical classes | `merge` 12 to 14, `min_area` 2.5 for that palette |
| A leg or arm is a different shade from the body beside it | each layer chose its own palette | same `"palette"` name on every part of the figure |
| Limbs turn brown or glow along cuts | rim light or `layerDist` read for a layer that has no distance channel (only four exist) | mark the right layers `"dist": true`; multiply rim by the body's alpha, off on cut edges |
| A flat slab of one colour appears at a joint | `under` too wide: under-paint is only nearest colours | per-layer `"under": {"body": 46}`, as narrow as covers the joint; about 12 px where the nearest colour is a rim light |
| Scrolling background shows a smeared figure-shaped patch | the background under the figure is an inpaint | mask that area as a never-painted layer with `"dist": true`, refill it from a clean strip of the same picture, scroll only the ground |
| A face or limb in profile against flat sky loses its outline | the edge is a thin anti-aliased line | `"outline": 1.5` to `2` with `outline_color` on that layer |
| A whole-figure mask covers a slab of background (city, flames) | GrabCut groups similar colours | cut it with colour rules or a polygon before cutting parts |
| A coloured stroke floats in the air after a part moves | the part's rim light or ink line lay just outside its mask | grow the mask onto its own rim and ink colours |
| Blurred smear or dark knot where a part moved away | the background behind figures is an inpaint | keep travel small, cover it (shadow, dust, speed lines), or paint over the knot in the shader |
| Old shadow stays on the ground while the figure moves | shadow is baked into the background | mask the baked shadow as its own unused layer; cast a new one from the posed parts |
| Mask contains sky between hair spikes or scenery between handles | whole-figure mask too generous | remove those by colour before cutting parts |
| Painterly source looks abstract and flat | the tracer needs flat colour | regenerate or redraw that picture in flat cel style |

## Motion

| symptom | cause | fix |
|---|---|---|
| "Looks like a cut-out" | only camera, sway, shake | rig and act the figure (`rig.md`, `motion-recipes.md`) |
| "Only the legs move, everyone moves the same" | one walk function with phase offsets; upper bodies undriven | one hip driver per person, different cycle lengths, delay chain |
| Figure hovers, toes pointing down | the art shows a lifted foot and it was reused for the planted one | planted view of the shoe (from the traced shoe, re-proportioned), contact shadow |
| Legs open and close sideways | feet interpolated in x | each foot on its own track; depth by scale and height |
| A simple drawn shoe or eye looks like a sticker | drawn piece below the art's level of detail | match line weight and shading, or get the view out of the traced part |
| Two drawings alternate on one foot, pops | hard swap | one design; cross over 2 to 3 frames or during fast motion |
| Blink looks like goggles | flat skin patch with a visible edge | `lidSrc` + `lashLine` |
| Straight line at the waist, legs slide out sideways | part boundary is a straight cut | hem drawn as a curve that tilts with the hips; show the leg above the joint only under the body's alpha |
| Wrist or finger tears on a fast move | bend angle past what the mask supports | clamp wrist to about 0.5 rad; spread the motion over elbow and shoulder |
| Characters shrink while walking toward camera | camera pulls back faster than they advance | hold or grow their size a few percent |
| Exact repeat visible | pure loop | vary step height and landing point per cycle; add a non-repeating term to head or hair |
| A flash never shows, or a cut lands late | `f == N` tests with fractional f | `step`, `smoothstep`, `exp(-(f - N) / k)` |
| Joined shot is one frame short or long | part lengths are not whole frames at 30 fps | drop or add one frame at a cut after joining |

## Build and render

| symptom | cause | fix |
|---|---|---|
| Shader fails only in the browser | ANGLE: large const arrays, reversed `smoothstep`, int literals | keep tables in the data texture, run `build.py` (it lints), float literals |
| `'TAU' : undeclared identifier` (or `PI`) | the shot `#define`s a library constant | remove the define; the library provides both |
| Error line number matches nothing in your file | it refers to `build/shot.bundled.glsl` | open that file at the line |
| `no matching overloaded function` for your own function | used before it is defined | move the definition up |
| Glow has a hard edge 60 px out | `layerDist` is clamped | fade the glow before 50 px |
| Renders collide or the machine stalls | several headless browsers on the GPU | always go through `render.mjs` (machine-wide lock) |
| `ffmpeg not found` | no system ffmpeg | `FFMPEG=/path/to/ffmpeg` |
| HTML and rendered frames differ slightly at a cut | the HTML cuts at the exact time, joined frames round to whole frames | expected; compare mid-shot frames |
| The one-file HTML will not open in a preview pane | it is over 100 MB | check it with `film_check.mjs` (headless) and open it in a normal browser |

## Agents and process

| symptom | cause | fix |
|---|---|---|
| A resumed agent fails with "model not found" or a usage limit | it is pinned to the model it started on | start a fresh agent, tell it to check the shot's state on disk first |
| Token budget gone, little to show | big model on every stage, second critic, more than 2 rounds | fast model for fan-out, one critic, one fix, 2 rounds |
| Work lost after changing the plan | running agents were stopped | let them finish; change only what has not started |
| Agents overwrite each other | shared files | one shot folder per agent; engine and art read-only |
| A background command dies at 10 minutes | host limit on background jobs | split the job, or make it resumable |
| User says it looks bad after "all checks passed" | checks were stills and scores | send a playable preview early; their eye is the test |

## Publishing

| symptom | cause | fix |
|---|---|---|
| Build files or caches end up in git | ignore patterns with a slash only match at the top | `**/build/shot.html` style patterns; `git ls-files` by extension before pushing |
| Repo is not "code only" | rendered audio, images or videos committed | render sound from code at build time; keep art out; check history too |
| One-file HTML too big for git (over 100 MB) | every shot's geometry is inside | ship the builder, not the file |
| Private paths in the repo | agents wrote absolute and scratch paths into notes and scripts | scan for home and temp paths and replace before the first commit |
| Traced shapes of someone else's picture | supplied art was third-party | say so to the user before publishing; state provenance and a removal route in a notice |
