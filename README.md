# video-2d-anime

An agent skill for making **anime that is drawn live by fragment shaders**. Key art (your own pictures, or images
from any generator you use) is traced once into polygon numbers; a GLSL engine paints those polygons as
signed-distance fills, cuts characters into parts, and animates them with inverse deformers: walk cycles, punches,
blinks, talking jaws, hair and cloth that follow through, shadows cast from the posed limbs. The result is an mp4
and ONE self-contained HTML that plays the whole film with no image or video files.

## Install

```bash
# installed at ~/.claude/skills/video-2d-anime
```

Any agent that reads `SKILL.md` folders can use it; with other tools, point the agent at `SKILL.md`.
Needs: Python 3 (`pip install opencv-python numpy scipy pillow`), Node 22+, Google Chrome, ffmpeg.
Works on macOS, Windows and Linux (on Windows type `python` or `py -3` where this page says `python3`;
Edge or Chromium work in place of Chrome). Run `python3 scripts/check_setup.py` first: it lists what is missing
and the install command for your system.

## Use

Ask for what you want: "make a 30 second anime of X in pure code from these images", "bring this illustration to
life with shaders", "remake this video as a shader film". The skill walks the agent through: brief, shot plan, key
art, tracing, rigging one shot and showing it to you, fanning out the rest with one critic and one fix pass per
shot, the cut, the single HTML, and an honest report.

By hand:

```bash
python3 scripts/init_project.py ~/my-film --title "My film"
cd ~/my-film            # put art in ref/, shots in film.json, then per shot:
python3 engine/trace.py shots/s01 && python3 engine/build.py shots/s01 && node engine/render.mjs shots/s01
python3 engine/final.py && python3 engine/film_html.py
```

## What is in here

| path | what |
|---|---|
| `SKILL.md` | the workflow and the rules that matter most |
| `references/dos-and-donts.md` | every expensive mistake the first film made, as a do / don't table |
| `references/key-art.md` | using your own images, or prompting a generator so the art traces well |
| `references/engine.md`, `references/rig.md` | the shot engine and how to animate characters with it |
| `references/motion-recipes.md` | GLSL patterns for body animation, physics and interaction that passed review |
| `references/troubleshooting.md` | symptom, cause, fix for every failure met on the first film |
| `references/agents.md` | animator / critic / fix briefs and measured token costs |
| `engine/` | tracer, part cutter, shader engine, headless renderer, motion review, film cut, one-file HTML packer |
| `examples/walk/` | a finished three-character walk rig (shader, layer list, rig notes; no art) |

## Honest limits

- It animates what a drawing contains. Big pose changes need another picture or pieces drawn in code.
- Flat cel art traces well; painterly art does not.
- Quality depends on the review step: blind critics scored first passes of the first film 4 to 6 out of 10; the fix
  pass is where shots improve. Expect to iterate on hero shots.
