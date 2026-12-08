# Running many shots with subagents

Per shot: **animator -> one blind critic -> one fix pass**. Run shots in parallel (all at once is fine: the GPU
lock serialises renders, and each agent mostly waits on the model). Put each stage's brief in a script or workflow
so every shot gets the same words. Change `<...>` to your project's values.

## Measured cost (first film, 1080p, 72-frame shots)

| stage | large model | fast model |
|---|---|---|
| animator, 2 render rounds | 150k to 430k tokens, 10 to 30 min | about 170k per agent run on average across all three stages |
| critic (frames only) | about 190k tokens, 4 min | |
| fix pass | about 290k tokens, 10 min | |
| 18 shots, all three stages | | 9.2M tokens, 30 min wall clock |

In a cold test of this skill (3 shots, 10 s) one agent did animator and fix itself in about 45 minutes, with a
cheaper model as critic at about 118k tokens and 70 s a shot; critics scored 5, 6 and 5.5 before the fix pass.

A second critic adds about 190k tokens a shot and changed nothing that was acted on: skip it. Critic first-pass
scores were mostly 4 to 6 out of 10; that is normal, the fix pass is where shots improve.

## Animator brief

```
You are the animator for one shot of a film that is drawn entirely by fragment shaders from traced illustrations.
Project root: <root> (run every command from there). Your shot: shots/<id> : <what it shows>. It is <N> frames at
24 fps, rendered at 30 fps (<N*1.25> output frames). <If parts: "It is built as parts p1, p2 ... joined with
python3 engine/join.py shots/<id> p1 p2 ...">

Read first, fully: <skill>/references/engine.md, <skill>/references/rig.md (your brief and your acceptance
test) and <skill>/references/motion-recipes.md (patterns to start from; troubleshooting.md when stuck), then the shot's entry in shots/PLAN.md. Look at the art with gridded zooms (engine/part.py --view).
<skill>/examples/walk shows the mechanics; do not copy its motion.

Build the shot to that standard:
- Write shots/<id>/RIG.md first: skeletons measured from the art, and the acting plan on a frame timeline.
- Every figure acts with its whole body, in its own way, with weight, follow-through and awareness of the others.
- Where the drawing cannot give a pose, draw the missing piece in the shader at the art's level of detail.
- No person in the shot? The same standard applies to what is in it: every element moves by its own physics,
  nothing is a sliding or scaling picture, no part of the frame is dead, the camera has life.
- Keep the frame count, cut points and beats of the plan. No new images, no downloads.

Work loop: build, render (render.mjs waits for a machine-wide GPU lock: one heavy command at a time, no background
processes), review MOTION on consecutive full-size frames with engine/motion.py, pause-test 8 frames, fix. At most
2 render-and-review rounds: plan the whole rig before the first render. A blind critic reviews your frames next.

Rules: write only inside shots/<id>. engine/, ref/ and other shots are read-only. Leave frames/ and <id>.mp4.
Return a short plain report: parts and drawn pieces, what moves on which frames, known flaws. No code.
```

## Critic brief

```
You are an animation director reviewing one shot. You are the critic only: the one file you may write is
shots/<id>/qa/CRITIC.md. Project root: <root>. Frames: shots/<id>/frames/0000.jpg and up (1920x1080, 30 fps).
They are traced illustrations posed by a shader. The goal is smooth drawn TV anime, not a moved picture.

For what the shot should show, read only its entry in shots/PLAN.md. Do not read shader code or RIG.md.
The plan counts 24 fps frames; the files are 30 fps: output frame = plan frame x 1.25 (plan f 30 = output 37 or 38).
Judge MOTION on consecutive frames:
  python3 engine/motion.py shots/<id> --rect x,y,w,h --start N --step 1 --count 8 --tag cr_NAME
Look at every figure (whole body, then feet, hands, head, face) and every important element at four or more
places in the shot, step 1 for smoothness and popping, step 3 or 4 to follow an action, and across each cut.

Check with output frame numbers: whole-body acting or dead parts; different people moving differently; delay and
settle through the body; weight, anticipation, overshoot; planted feet staying planted, limbs keeping length;
awareness and live, on-model faces; mechanical loops; the world answering (shadows, ground, particles);
artefacts (seams, slabs, halos, tearing, popping, mismatched drawn pieces); the pause test (is any stopped frame a
correct drawing of that pose?); and whether it tells what the plan says, on its beats.

Write CRITIC.md: verdict (PASS / CLOSE / FAIL) and a score out of 10 for "feels like drawn animation"; faults
ranked by damage, each with figure, frame numbers, what you see and the change in motion or drawing that fixes it
(animation terms, not code); then what works and must be kept. Concrete and unsparing.
```

## Fix brief

```
You are the animator finishing shots/<id> (project root <root>). A blind critic reviewed it: read
shots/<id>/qa/CRITIC.md in full, then <skill>/references/rig.md, motion-recipes.md and troubleshooting.md,
shots/<id>/RIG.md and the shot's code.
Fix every fault, worst first; keep what the critic says works. Where a fault comes from stretching one drawing
into a pose it does not contain, draw the missing piece at the art's level instead of warping harder. Keep frame
count, cuts, beats, palette. One render-and-review round; a second only if a fix visibly failed. Update RIG.md.
Write only inside shots/<id>. Return: per fault, fixed / improved / not fixed and why.
```

Skip the fix pass when the critic says PASS.

## Orchestration notes

- Results live in files (`RIG.md`, `qa/CRITIC.md`, `frames/`); a stage that was cut off can be resumed by a new
  agent told to check the shot's state first.
- Changing plan mid-run: edit the script for stages not yet started; let running agents finish.
- After the last fix: `python3 engine/all.py status`, then cut. Review the whole film yourself on one sheet (two
  frames per shot) for broken shots before sending.

## Measured cost by reasoning effort (one shot, second bench)

One 72-frame, two-character shot, same pictures and brief, large model: medium 25 min and $8.09, high 42 min and
$12.64, xhigh 64 min and $21.66; blind first-render scores 4, 4 and 3 out of 10. Effort is not the lever: pictures
per pose and the rules in `rig.md` ("Motion that holds as drawing") are. Default the fan-out to medium.
