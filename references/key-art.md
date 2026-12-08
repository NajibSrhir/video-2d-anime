# Key art: where the pictures come from

The engine traces flat-coloured pictures into polygons. Any source works if the picture has these properties.

## What traces well

- 16:9, delivered or cropped to **1920x1080** (`ref/<shot>.png`). Compose for the frame: the camera can push in
  but cannot look beyond the picture's edges.
- **Flat cel shading**: two or three tones per colour, crisp even ink outlines, flat background shapes, sharp
  everywhere. Soft gradients, film grain, blur, glow and painterly brushwork trace into mush (the weakest shot of
  the first film came from a painterly image).
- Characters **large in frame** with limbs apart from the body where they must move: a hand in a pocket or a leg
  hidden behind the other cannot be animated freely. Small faces lose their features.
- One picture per shot, or per cut inside a shot. A pose change bigger than a rig can do (standing to crouching,
  front view to side view) is a cut to a second picture, not a warp.

## A. The user's own images

Use them as they are. They define the look: match them, do not "improve" or redraw them, and do not trace your own
render of them. If one is tall or square, either keep the whole image and fill the sides in the shader, or stay
inside it with the camera. Thin anti-aliased lines vanish at 1x: trace from a 2x upscale, or from a copy whose
lines you hardened (black-hat filter), and give faces their own layer.

## B. A generator the user has (Higgsfield, ChatGPT images, Midjourney, ...)

Ask before spending their credits, state the cost when the tool can estimate it, and never re-submit a job that
timed out (it usually still completes and you pay twice). Test with one or two images before a batch.

1. **Cast sheet.** Crop each character from the user's art (or generate one neutral full-body per character), put
   them side by side on one image with the NAME written under each, and pass it as the image reference on every
   request, with the sentence "Use the character designs from the reference sheet exactly (NAME, NAME)".
2. **Prompt** = what the shot shows (who, pose, framing, place, light) + this style block, which is what made
   generated frames trace cleanly:

   > Style: one frame of Japanese TV anime key animation, clean cel shading with two or three flat tones per
   > colour, crisp even black ink outlines around every shape, flat colour fills, sharp focus everywhere,
   > background in flat painted shapes. No text, no watermark, no border, no blur, no film grain.

3. Ask for 16:9 at the highest resolution on offer, download, centre-crop to 16:9, resize to 1920x1080.
4. Look at every image before tracing: wrong character, extra fingers, text, a pose that hides limbs. Regenerate
   only the ones that fail, with a changed prompt. If a prompt is refused, reword the action (an impact as "a fist
   bump with radiating white lines", for instance), do not retry it unchanged.

With the Higgsfield MCP or CLI: upload the cast sheet as media, use its GPT-image model at high quality, 2k, 16:9
(about 2 credits an image when this was written; ask the tool for the current price), submit in batches and wait
on the jobs. Any other generator: same prompt, same cast sheet as the reference image.

## C. No pictures at all

Then the shapes have to be written by hand as signed-distance drawing in GLSL (`celShape` in the engine, the
vendored library's `sd*` functions). That works for effects, titles, props and simple stylised figures; it does
not reach the detail of traced key art. Say so before starting.
