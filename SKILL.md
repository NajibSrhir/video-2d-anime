---
name: video-2d-anime
description: >-
  Turn still key art into a fully animated anime film that is drawn live by fragment shaders: each picture is traced
  into polygon numbers, cut into body parts, rigged and acted in GLSL (walks, punches, faces, hair, cloth, shadows),
  reviewed by a blind critic, then cut to a song as an mp4 and as ONE self-contained HTML with no image or video
  files. Works from the user's own images, from any image generator they use (Higgsfield, ChatGPT images,
  Midjourney, ...), or a mix. Use this skill whenever someone wants an anime, AMV, fan film, animated short, music
  video or animated scene "made in code", "pure code", "with shaders", "in GLSL / WebGL", "from this image", wants a
  still illustration or character brought to life or rigged in code, wants a shader recreation of a picture that
  moves, or asks to remake an existing video this way, even if they never say "shader" or "skill".
---

# Video 2D anime

A film made with this skill is code all the way down: every frame is a fragment shader painting signed-distance
polygons whose coordinates sit in a data texture. The pictures come from key art that is traced ONCE into those
numbers; after that no image is loaded. Characters are cut into parts and animated by inverse deformers, so they
walk, hit, blink and talk instead of sliding around like cut-outs.

```
brief -> plan (shots, beats) -> key art (user's images or a generator) -> trace -> rig + act (one shot proven first)
      -> blind critic -> one fix pass -> cut (mp4) + one playable HTML -> honest report
```

Read the reference that matches the step you are on; do not load them all up front.

| file | read it when |
|---|---|
| `references/dos-and-donts.md` | before you start, and again before fan-out: every expensive mistake already made |
| `references/key-art.md` | getting pictures: the user's own, or prompts for a generator |
| `references/engine.md` | writing any shot: commands, `shot.json`, shader API |
| `references/rig.md` | any shot with a figure: cutting parts, deformers, what "animated" means, how to review |
| `references/motion-recipes.md` | writing the motion: hip driver and delay chain, feet, arms, cloth, faces, hits, interaction, effects (with GLSL) |
| `references/troubleshooting.md` | something looks or goes wrong: symptom, cause, fix for every failure met so far |
| `references/agents.md` | more than about three shots: animator / critic / fix briefs, cost figures |
| `examples/walk/` | a finished rig to learn the mechanics from (three people walking toward the camera) |

## Needs

Python 3 with `opencv-python`, `numpy`, `scipy`, `pillow`; Node 22+ (uses the built-in WebSocket); Google Chrome
(`CHROME=/path` if it is somewhere unusual); `ffmpeg` on PATH (or `FFMPEG=/path`). A GPU that runs WebGL2.

Runs on macOS, Windows and Linux. Commands below are written `python3 ...`; on Windows use `python ...` or
`py -3 ...`, and write paths the way that system does. Microsoft Edge or Chromium work in place of Chrome.
`scripts/check_setup.py` prints the right install command for the machine it runs on.

## 0. Setup check (first use on a new machine)

Run `python3 <this skill>/scripts/check_setup.py`. For each MISSING line, run its fix with the user's yes, then
run the check again until READY. Pictures need one route, chosen by the user and explained in plain words:
- **ChatGPT subscription** (no extra cost): install Codex CLI, the user signs in with ChatGPT themselves.
- **API key** (OpenAI images or Nano Banana, billed per image): the user runs
  `python3 <this skill>/scripts/keys.py set OPENAI_API_KEY` themselves. A hidden box asks for the key and stores
  it in the system keychain (macOS Keychain; `keyring` elsewhere). Never ask them to paste it in the chat, never
  write it in a file or a shell profile. Run a generator with `python3 <this skill>/scripts/keys.py run -- <command>`:
  the key reaches that command only and is never printed.
- **Their own images**: no generator needed.
Never type a password or a key for the user.

**Model and effort (the user chooses, once, before the plan).** Show them this table and let them pick; it is their
money and their time. Measured on one 3-second, two-character shot (72 frames, 1080p), same pictures, same brief,
scored by a blind critic on the first render, API price of a large model:

| reasoning effort | time for one shot | cost of one shot | first-render score |
|---|---|---|---|
| medium | 25 min | $8.09 | 4/10 |
| high | 42 min | $12.64 | 4/10 |
| xhigh | 64 min | $21.66 | 3/10 |

More effort did not buy a better shot. Recommend medium and spend the difference on more shots or on one more
picture per pose (see `references/rig.md`, "Motion that holds as drawing"). On a subscription the cost is quota,
not dollars: say so. Write the choice at the top of `shots/PLAN.md`.

## 1. Brief (one round of questions at most)

Find out only what you cannot decide yourself:
- **Pictures.** If the user gave images, those ARE the look: trace them, never your own redraw of them. If shots
  need art nobody supplied, ask where it should come from (their generator of choice, their own drawing, or none)
  and get a yes before anything that spends their credits.
- **Length and sound.** Song or silent, total length. With a song, get its tempo: actions land on beats.
- **Remake or original.** For a remake, the old film's shot list and timing are the plan.
## 1 bis. Story gate (the user approves before any picture)

The result is never random: the user controls it through the three approvals below, each one blocking until
they agree.
1. **Story.** Propose two or three story ideas in two lines each; the user picks one or gives their own.
2. **Chain of links.** Write the chosen story as a numbered chain, one link per beat (what happens, who acts,
   rough length), so the red thread reads at a glance. The user annotates links; rewrite until they approve.
3. **Pictures.** Show the cast sheet and the key art of each link (step 3) before rigging or rendering any shot.
Only after these three yeses do steps 2 to 7 run; staging and acting inside an approved link stay yours.

## 2. Project and plan

```
python3 <this skill>/scripts/init_project.py <project dir> --title "Film title"
```

It copies the engine into `<project>/engine/` (run every command from the project root) and writes `film.json`
and `shots/PLAN.md`. List the shots in `film.json` (`id`, `frames` in 24 fps units; format in `engine/cfg.py`) and
write each shot in `PLAN.md`: what it shows, which picture(s), what happens on which frame, cuts inside the shot.
Short shots read better than long ones: 1.5 to 3 seconds each, and a shot with several cuts is built as parts.

## 3. Key art

Follow `references/key-art.md`. One picture per shot or per cut, 16:9, flat cel style with clean ink lines: that is
what traces well. Keep characters consistent with a labelled cast sheet. Save to `ref/` at 1920x1080.

## 4. Prove one shot, show it, then fan out

Pick the hardest character shot (people moving), build it yourself to the standard in `references/rig.md`, and
send the user a short looping clip before starting the rest (if the brief says not to ask anything, still build
the hardest shot first and send the clip with the final report). This is the cheapest moment to learn that the look or
the motion is wrong; the first film made this way skipped it and had to be redone twice.

What made shots pass, in order of effect: (1) a written body analysis before any code (`RIG.md`: joints measured
from the art, acting on a frame timeline); (2) one hip driver per character with everything else reading it late;
(3) parts cut where clothing hides the joint, sharing one palette; (4) missing poses drawn at the art's level, not
warped; (5) a blind critic looking at consecutive frames, then one fix pass.

Per shot the loop is always: `RIG.md` (skeleton + acting plan) -> cut parts -> `trace.py` -> `shot.glsl` ->
`build.py` -> `render.mjs` -> look at consecutive frames with `motion.py` -> fix.

## 5. The rest of the shots

One animator per shot, then ONE blind critic, then ONE fix pass. No second critic, no extra loops: they cost more
than they return. A "round" is one full render plus a motion review; `--still` checks are free. Briefs and
measured costs are in `references/agents.md`. Without subagents, do the same three
steps yourself per shot and keep the critic step honest by reviewing only frames, not your own code.

## 6. Cut and package

```
python3 engine/all.py status          # what is built, rendered, reviewed
python3 engine/final.py               # dist/<name>.mp4 + a small preview
python3 engine/all.py build           # (only if pages are stale)
python3 engine/film_html.py           # dist/<name>.html: the whole film, live, in one file
node engine/film_check.mjs dist/<name>.html dist/_check 12,300,900   # draw film frames from the HTML to verify it
```

Send the preview as soon as a first full cut exists, even with weak shots in it, then improve.

## 7. Report

Say what was checked and how (frames, critic scores, playback) and what was not. Give the critic's scores as they
are. Name the weakest shots. Never call motion "smooth" from stills.

## The rules that matter most

1. The user's pictures are the target. Do not trace something you derived from them.
2. Animate characters, not cameras. A layer that only slides, scales or shakes reads as a cut-out.
3. Every figure moves its whole body on its own clock; motion starts at the hips and arrives late at head, hair,
   cloth and props. Feet are planted or swinging, never sliding. Figures react to each other a few frames late.
   The patterns that passed review are in `references/motion-recipes.md`: start from them.
4. What one drawing does not contain (a planted shoe, a shut eye) must be drawn in code at the art's level of
   detail, or coaxed out of the traced part. Never swap in a simpler drawing.
5. Judge consecutive full-size frames. Contact sheets hide every motion fault.
6. One proven shot before many. One critic, one fix. Cheap fast model for the fan-out.
7. Never restart agents that are mid-work to change a plan; never re-submit a paid generation that timed out.
8. Report scores and gaps as they are.
