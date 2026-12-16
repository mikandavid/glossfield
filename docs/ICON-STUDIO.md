# The Glossfield icon studio

A great icon looks like a tiny object you could pick up, not a logo floating on a rounded tile. Imagine a desktop illustrator making shareware in 2007. Clarity comes first. Use [the review grid](icons.png), `icons/ghostty`, `icons/obsidian`, `icons/mail`, `icons/clock` and `icons/terminal` as scale and lighting references.

## Start with the object

1. Identify the app by its real bundle ID. Check `./glossfield icons scan`, the [catalog](CATALOG.md), and existing PRs before drawing. Don't scrape app bundles for artwork. A beta or alternate edition might need an alias instead of a duplicate.
2. Write two **different silhouettes**: for a backup utility try a miniature vault with a rewind dial versus a spinning brass pocket watch. For a database try a filing cabinet with one colored drawer versus stacked chrome disks. Pick the more recognizable **24 pt** outline. A user should be able to tell two adjacent blue apps apart without text.
3. Draw one object, optionally with one secondary prop. Use the app's characteristic hue plus one accent. Aim for 80–90% occupancy on the longest axis with clear transparent gutters. Wide objects can be a little larger than dense circular ones. Optically center the weight, not the bounding rectangle.
4. Light from the upper left: a small bright edge on the light side, a darker contour on the other, a narrow rim, a broad color gradient, one controlled reflection. Think enamel, warm brass or transparent colored plastic. Keep shadows soft, close and inside the image. No sparkles everywhere, sticker borders, muddy airbrushing, baked-in wallpaper, long shadows, generic app tiles, tiny lettering, caption bars or checkerboard backgrounds.

## First choice: Codex image generation

If you have a signed-in Codex subscription with image generation available, open this checkout in Codex and ask:

```text
Use $glossfield-icons for the missing public apps. Use built-in image_gen
within my included usage, inspect each at 24–96 pt, and refine weak ones.
Keep everything local until I approve a PR. No API billing.
```

[The repository skill](../.agents/skills/glossfield-icons/SKILL.md) gives the full tool selection, prompts, alpha checks and visual critique loop. In Claude Code or another agent, `./glossfield icons provider` checks the Codex CLI's login method without reading token files. Offer to hand the approved brief to Codex when available. Sign-in alone cannot confirm subscription limits. No usable session? Use the painter below. The installer never makes image-generation calls itself.

## Draw locally, without an image model

Copy [bolt.json](bolt.json) into `.local/` as a syntax reference and replace the composition. Do **not** make a collection of recolored bolts. The painter in [Atelier.swift](../tools/Atelier.swift) accepts a JSON array, painted back-to-front on a 128 × 128 grid with `(0,0)` at **bottom left**. Its output is a 256 px transparent PNG.

| Field | Meaning |
| --- | --- |
| `kind` | `rect`, `oval`, `poly` (closed), `line` (open) |
| `points` | `[x,y,width,height]` for boxes, or `[x1,y1,x2,y2,…]` for paths |
| `fill` | Array of six-digit RGB colors without `#`; bottom to top by default |
| `stroke`, `width` | Contour color and thickness; try 1.5–2.5 grid units |
| `angle`, `radius`, `opacity`, `shadow` | Gradient angle (0 horizontal), rectangle corner radius, alpha from 0 to 1, shadow blur in grid units |

```sh
mkdir -p .local
cp docs/bolt.json .local/spark.json
./glossfield icons add spark 'Spark' org.example.Spark .local/spark.json
./glossfield icons sheet spark
open .local/review.png
```

Substitute real metadata. Re-running `add` with the same slug replaces that private draft. Keep your editable recipe in `.local/`. `add` also accepts an original transparent PNG, downsamples it, and strips text metadata. It doesn't remove an opaque canvas. No other artist's PNGs, system symbols, extracted vendor artwork or proprietary Microsoft assets in the public library.

## If using an image generator

Only use a service the user authorized. Confirm cost before spending, and send **only** the public object brief. Never attach a desktop screenshot, app inventory, personal paths, reference logo or internal name. Here's a starting prompt:

> A single original desktop icon: [specific physical object, distinctive pose and accent]. Late-2000s, meticulously hand-retouched miniature, large legible silhouette, slight three-quarter view. Upper-left softbox, saturated [material] body with one thin highlight, darker occlusion at joins, fine dark rim, tiny contact shadow. Centered with about 7% margin, isolated on true transparent RGBA. No caption, text, frame, background plate or nearby objects. Must read at 24 pixels.

If no image service is available, draw with layers. A missing image API is not a reason to skip the work or send files to a different provider.

## Review, revise, repeat

Run `./glossfield icons sheet slug-one slug-two` and inspect the actual PNG, not just the command output. The top row is a 96 pt light-background inspection. The lower strip shows 24, 32 and 44 pt on glass. Inspect at **half the PNG's pixel width** for point-size judgment. For reference: `./glossfield icons sheet --public ghostty photos mail` overwrites the local review image; save the first sheet to compare.

| Pass | Look for | If it fails |
| --- | --- | --- |
| Silhouette | Can you name the object with color removed at 24 pt? | Remove detail. Widen small gaps or change the pose. |
| Weight | Is it as prominent as the neighbors without crowding? | Adjust the silhouette and centering, not just shadow opacity. |
| Edge | Any fringe, opaque square, chopped shadow or bright matte at 96 pt? | Fix the alpha and margins in the original. |
| Material | Does the light hit all pieces from the same direction? | Rebuild one continuous highlight and simplify the palette. |
| Uniqueness | Is this obviously the intended app beside its closest rival? | Change the metaphor, shape or accent. Don't add a label. |

Record the weakest criterion and a concrete improvement. Make a second candidate, rerender, compare side-by-side, and keep the better version. Repeat until each test passes. If uncertain, keep it local and ask for feedback. Never claim to have looked at an image you couldn't open.

Run `./glossfield icons apply && ./glossfield restart` to use your drafts. Then follow [the contribution workflow](../CONTRIBUTING.md) to share only what was approved.
