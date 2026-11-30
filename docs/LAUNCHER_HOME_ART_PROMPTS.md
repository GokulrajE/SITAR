# SITAR launcher: home screen art

Two images for the home screen, generated with Codex (built-in image tool).
Files go in `assets/images/launcher/`.

| File | What it is |
|---|---|
| `home_hero.png` | wide welcome picture at the top of the home screen |
| `home_icons.png` | six soft 3D skill icons in a 3 x 2 sheet (cut out by `tools/key_icons.py`) |

## 1. `home_hero.png`: welcome picture (attach `skill_movement.png`)

```
Match the room, table, light and soft 3D render style of the attached picture.
A warm welcome scene at the SITAR table. An Indian woman of about 64 with short silver hair, wearing a soft blue cotton kurta, sits on a chair at the table, smiling as she touches a glowing marigold flower on the screen with her right hand; her weaker left hand rests on the table frame. Beside her, a female therapist in teal scrubs sits and smiles, one hand open in encouragement. On the far side of the table, a man of about 70 in a wheelchair waits his turn and smiles at them. The screen shows a calm meadow with a few large flowers.
STYLE: Soft 3D animated-film render with realistic human proportions and anatomy, gentle subsurface skin, soft global illumination, warm daylight from a large window on the left, shallow depth of field. Friendly, hopeful and dignified. Not a photograph, not cartoonish.
DEVICE: The SITAR table: a 43-inch flat screen lying horizontally as the table top, about 92 cm wide, with a slim matte-black infrared touch frame on all four edges, set into a simple light-wood table at seated height. No keyboard, no mouse, no cables.
COLOURS: Calm palette of slate blue, teal, warm wood and soft marigold accents. No neon, no purple.
COMPOSITION: Landscape 1536 x 1024. Wide medium shot from the front, camera slightly above table height. The people and the table sit in the right two-thirds of the image; the left third is softly blurred window light and wall only.
AVOID: text, letters, logos, watermarks, UI overlays; extra or missing fingers (five natural fingers on each hand); hospital beds, drips, a sad mood. All people are fictional.
```

## 2. `home_icons.png`: six skill icons (attach `skill_movement.png` for style only)

```
Create one icon sheet: six separate soft 3D icons arranged in a grid of 3 columns and 2 rows, each icon centred in its own equal cell, generous empty space around each, no icon touching another.
Style: soft 3D clay-like render, matching the warm soft lighting of the attached picture: rounded shapes, gentle soft shadows on the objects themselves only, slightly glossy matte materials, front three-quarter view, light from the top left. Calm colours only: teal #3FA7A3, marigold #F2A541, coral #E5674F, warm light wood, cream #F2ECE1, soft slate blue #5B7A90. Every icon uses the same style, scale and lighting.
Row 1, left: ATTENTION - a round magnifying glass with a warm wooden handle, a small red apple seen through the lens.
Row 1, middle: MEMORY - two cream playing cards standing slightly fanned, each showing the same small pink lotus.
Row 1, right: PERCEPTION - a stylised ear shape in soft coral with three teal sound-wave arcs beside it.
Row 2, left: MOVEMENT - an open friendly hand in warm skin tone reaching upward, with two soft marigold motion arcs; five natural fingers.
Row 2, middle: NUMBERS - three chunky rounded wooden counting blocks stacked like a small tower, each with a simple carved dot pattern (one, two, three dots), no digits.
Row 2, right: PEGBOARD - a round flat light-wood plate on three short legs with a small orange cup on top.
Background: one flat, perfectly uniform pure magenta #FF00FF everywhere outside the icons, no gradient, no floor, no shadow on the background, no glow, no outline.
No text, no letters, no numbers, no labels, no borders, no frames, no grid lines.
```

## 3. `home_icon_pegboard.png`: pegboard icon, redone (attach `home_icons.png` for style)

Replaces the pegboard icon in the sheet, whose cup had a handle. `tools/key_icons.py` uses this
file for the last cell when it exists.

```
Create ONE soft 3D icon, centred, matching exactly the style, lighting, materials and scale of the six icons in the attached sheet.
PEGBOARD: a round flat light-wood plate seen from a front three-quarter view, standing on three short rounded wooden legs. Fixed upright in the centre of the plate is a small open orange cup: a simple straight-sided round cup with a thick rim, slightly wider at the top. The cup has NO handle, no saucer, no drink inside.
Calm colours only: warm light wood, orange #E8893A cup with a soft inner shadow.
Canvas 1024 x 1024, the icon about 760 px wide, centred, with empty space all around.
Background: one flat, perfectly uniform pure magenta #FF00FF everywhere outside the icon, no gradient, no floor, no shadow on the background, no glow, no outline.
No text, no letters, no numbers, no labels, no borders.
```
