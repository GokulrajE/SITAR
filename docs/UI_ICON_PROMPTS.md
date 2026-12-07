# SITAR therapist screens: icon sheet

One 3 x 3 sheet of soft 3D icons for the login, check-in, calibration and assessment screens,
in the same clay style as the home skill icons. Generated with Codex, then cut out:

    python tools/codex_image.py docs/UI_ICON_PROMPTS.md ui_icons assets/images/launcher/home_icons.png
    python tools/key_icons.py assets/images/launcher/ui_icons.png assets/images/launcher/ui_icons_3x3.png 3 3

Cells (left to right, top to bottom): 0 therapist, 1 patient, 2 new patient, 3 calibrate,
4 assessment, 5 reach, 6 practice, 7 check-in, 8 sign out.

## 1. `ui_icons.png`: nine icons (attach `home_icons.png` for style)

```
Create one icon sheet: nine separate soft 3D icons in a grid of 3 columns and 3 rows, each icon centred in its own equal square cell, generous empty space around each, no icon touching another.
Style: exactly the soft 3D clay style, lighting, materials and scale of the attached icon sheet: rounded shapes, gentle soft shadows on the objects only, slightly glossy matte materials, front three-quarter view, light from the top left. Calm colours only: teal #3FA7A3, marigold #F2A541, coral #E5674F, warm light wood, cream #F2ECE1, soft slate blue #5B7A90.
Row 1, left: THERAPIST - a teal stethoscope curled around a small cream heart.
Row 1, middle: PATIENT - a simple rounded person bust (head and shoulders) in soft marigold clay, smooth, no face details.
Row 1, right: NEW PATIENT - the same marigold person bust with a small round teal badge showing a white plus sign.
Row 2, left: CALIBRATE - a short light-wood ruler lying diagonally, with a teal crosshair target ring above its middle.
Row 2, middle: ASSESSMENT - a light-wood clipboard with a cream sheet, three short slate lines and one marigold tick mark.
Row 2, right: REACH - an open friendly hand in warm skin tone reaching upward, with a dotted teal arc above it ending in a small marigold star; five natural fingers.
Row 3, left: PRACTICE - a rounded cream tile with a teal play triangle on it.
Row 3, middle: CHECK-IN - a soft coral heart with a gentle cream pulse line across it.
Row 3, right: SIGN OUT - a small cream door standing slightly open, with a marigold arrow pointing out of it.
Background: one flat, perfectly uniform pure magenta #FF00FF everywhere outside the icons, no gradient, no floor, no shadow on the background, no glow, no outline.
No text, no letters, no numbers, no labels, no borders, no frames, no grid lines.
```
