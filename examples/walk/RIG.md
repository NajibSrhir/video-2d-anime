# b2r rig: three walking home (ref/gen/b2.png, 1920×1080, y down)

72 frames (24 fps units, f fractional), 90 output frames. Beat = 9 f. All coordinates are reference pixels.

## Layers (shot.json, back to front)

| layer | mask | what |
|---|---|---|
| bg | none | inpainted under every mask |
| shadow | holes.png | never painted. Its distance field marks every filled hole below y 770 (feet, baked shadows, hidden back legs) so the flowing road never samples them |
| nlegf | nob_legF | Left's whole leg; the other leg is its mirror about x = 528.5 (same tights tone) |
| left | n_body | torso + skirt (dist) |
| narm | n_arm | pointing arm, shoulder to fingertip |
| nbag | n_bag | other arm + hand + both bags (dist) |
| ylegf | centre_legF | Centre's whole leg; the other is its mirror about x = 962 |
| centre | y_body | torso + both arms behind the head |
| mlegf | meg_legF | Right's whole leg; the other is its mirror about x = 1406 |
| mhead | m_head | Right's head, hair and neck, painted UNDER his body |
| right | m_body | torso + arms in pockets |
| heads | ny_heads | Left's and Centre's heads with hair |

Masks: `masks/make_parts.py` (+ fill.png / holes.png as noted at its end).

## Drawn or re-posed in the shader (pass 3)

- **One shoe per character, always the traced one.** `legP` + `soleBand` show the art's own shoe in the view the step
  needs: the tread band is opened when the toe tips up (heel strike, late swing), squeezed to a clean thin rim when
  the foot stands flat (only the top rim of the sole is sampled, never the tread squeezed into streaks; the front
  edge of the upper becomes one round curve with the toe lowest), and the upper lengthens when the heel peels.
  `Foot.view / top / big` carry this; the arriving shoe is 10 % larger. Right's boots are untouched art.
- **Legs.** Lifted foot folds the knee (thigh shortens, knee swells and goes out, a hard cel shade falls on the
  shin under the kneecap; Left's is stronger in this pass). Centre's cuffs ride up the sock and drop 1.8 f late.
- **Waists.** Above the cut under each boy's hem the leg layer repeats its first real rows of cloth upward (no
  under-paint slab, no mask edge, so no light line). The trousers may be no wider than the hem just above them and
  open out below it (`tY`, `tM` gates). Hems end at their own drawn curve (`yHemY`, `yHemM`) and wrinkle on the low side.
- **Contact shadows** (`contact`): tight, dark, fused to each planted sole from the strike until the heel peels.
- **Blinks** (`lidDn` + `lashDn`): the lid is the head layer's own skin cloned from the cheek, one lash line, no
  rim; half 1 f, shut 2 f, half 1 f. Right's sigh is a slow half-lid with the brows sliding down 2 px, one blink inside it.
- **Centre's open eyes** (f 30–45.4): the laughing arc lifts into a heavy upper lid over 2.6 f, brown iris cut by the
  lid, lower lid held up by the cheek, iris 3.7 px toward Left's hand (screen-left), head already turning that way.
- **Right's glance**: only the iris slides inside the narrow eye; head turn leads.
- **Clean-ups**: neck slivers in Right's collar piece are removed with their outlines (the head underneath shows
  the chin, the rest is the dark inside of the collar); Left's body under-paint is hidden below her bag hand and
  the dark sleeve/skirt scraps in the bag mask are cut; Centre's other-boot scrap and road scraps are cut from his leg.
- **Road**: asphalt is never sampled from a filled hole; inside one, texture and light come from the clean road
  beside it (`beside`), which removed the pale ghost by Right's boots.

## Skeletons

**Left** (3/4 front, facing image-left). Head centre 527,228 (hair 78×68), face 531,238, neck 543,296. Eyes 540,218
(15×10) and 507,243 (12×9); mouth 528,262 (26×13). Hair crown 528,178, tips at y 270–290. Pointing arm: shoulder
494,332, elbow 447,303, wrist 403,268, fingertip 345,187. Bag arm: shoulder 600,336, elbow 622,450, grip 664,597;
bags hang to y 815. Waist 548,452, pelvis 545,560, skirt 470–690. Legs leave the skirt at y 640: image-left leg
505,640 → sole 508,1020 (knee ≈ 790), image-right leg 552,640 → sole 572,954. Nothing cropped.

**Centre** (front). Head centre 962,180, face 962,196 (52×56), neck 964,248, mouth 960,211 (30×14), eyes drawn shut.
Shoulders 885,300 and 1042,300, elbows 815,170 and 1105,165, hands hidden behind the head. Waist 962,432, pelvis
962,520. Drawn leg 917,525 → sole 935,1018 (boot 105 px); the other leg is mostly hidden in the art → mirrored twin.

**Right** (front). Head centre 1418,180, face 1420,207 (46×46), neck 1418,248 (inside the collar). Eyes 1397,197 and
1445,197 (15×6.5), mouth 1419,232 (closed line). Spikes reach 98 px from 1418,190. Shoulders ≈ 1300,300 and
1520,300, hands in pockets at 1325,535 and 1495,535. Waist 1410,468, pelvis 1410,552. Drawn leg 1446,556 → sole
1447,1021 (boot 84 px); the other (hip 1366,556) is the mirrored twin, because the drawn one is cut where they overlap.

## Ground and feet

Every point of the road recedes straight up the picture with 1/(y − 696) growing by KAPPA = 6.0e-5 per frame; the
asphalt is painted through that same map (two wrapped copies, cross-faded, skipping filled holes). A foot lands on
a point L and `footAt` moves it with exactly that map for its stance, so each foot stays on its own track under its
hip and depth shows as height and size. Then heel-off, lift, passing pose (thigh foreshortens, knee swells), reach.

| | cycle (f / output frames) | first contact | tracks x | stance | lift |
|---|---|---|---|---|---|
| Left | 16 / 20 | −0.5 | 500 / 556 | 60 % | 46–48 px (+16 in the skip) |
| Centre | 20.8 / 26 | 3.2 | 926 / 998 | 60 % | 50–54 px, kicks out 12 px |
| Right | 23.2 / 29 | 7.4 | 1449 / 1363 | 62 % | 36–38 px |

Camera: view height 1012 → 968, so the three grow about 4 % over the shot.

## Delay chain (same in all three, different numbers)

`hipX(f)` gives pelvis offset x, y and tilt. Body drop: lowest shortly after contact, slow rise, quick fall
(`stepBob`). Pelvis sways over the standing foot and its swing side drops. Then, each reading the hips late:

- chest: counter-tilt at f − 1.5..2.2, torso squashes with the landing (f − 1.8..2);
- head: counter-rotation at f − 3..3.5, arrives vertically at f − 2.6..3;
- hair: f − 3.5..6.5 (Right's spike tips last), driven by where the head was;
- Left's skirt f − 4..7 (sway + flare on the drop), bags f − 3..9 (grip, then bag bottoms), with a jiggle after the skip;
- Centre's elbows f − 1.4..2.6, jacket hem f − 4; Right's shoulders roll at f − 3, elbows f − 4.5; both drawn hems f − 1.6..5.

## Acting timeline

**Left: loud, bouncy.** Bob 14 px, quick steps, talking throughout (irregular syllables, two breaths at f 14–18
and 46–50), blinks at f 10 and 47.
- f 0–21 points ahead, arm riding the walk.
- f 13.5 eyes go to the boys; f 17–23 head turns to them; f 20–27 chest and hips lean their way.
- f 21–50 arm half down, elbow folded, while she talks to them (elbow +1.5 f, wrist +3 f behind the shoulder).
- f 44.5–50 dips, f 49–58 skips (higher step, skirt flares, bags swing out and jiggle to rest).
- f 48.5–55 winds up (elbow back and folded); one jab: shoulder f 55, forearm whips out f 56.5 and overshoots, hand and finger f 58, settle.

**Centre: laughing, loose.** Bob 12 px with a long hang, sway 8.5 px, laugh shake of 5.3 f.
- f 1–24 first fit: chest pumps, shoulders rise, elbows open and flap, head thrown back (features ride up, jaw wide).
- f 24–33 catches breath, head comes down.
- f 27–34 leans and turns toward Left; f 29.5–44.5 his eyes open and look at what she points at; f 33–62 second, bigger fit.
- f 53–60 straightens; f 59–65 swings the lean and the grin toward Right.

**Right: reserved.** Bob 11 px, slow steps (23.2 f cycle), shoulders roll against the hips.
- f 8 blink. f 20–22 eyes slide to the other two, f 24–31 head follows.
- f 37.5–43 shoulders lift, f 41.5–45 eyes close, f 43–50 shoulders drop below rest and the head sinks (sigh), f 49.5–53.5 eyes open.
- f 51–59 eyes and head back to the road.
- f 56–60 glances at Centre, f 58.5–65.5 rolls his eyes (head tips back), f 62–69 shifts 7 px away, head turns away to f 71.

## Known limits

- Centre's planted boot still shows small notches on the outer flap edge where the art's side flap is cut for the flat view.
- His trouser top can show a small step beside the hem at the extremes of the hip sway.
- The shoes' flat view is the art's toe-up drawing re-proportioned, not a new drawing: laces and tongue read
  correctly, but the perspective of the upper does not truly change.
- Left's vertical hand is the same drawing turned (no palm-side redraw); the wrist bend is clamped to keep it whole.
- A faint seam remains in the road left of Left, and horizontal repeats in the middle of the road.
- Only the road flows at walking speed; walls and houses only shrink 3 % toward the far street.
