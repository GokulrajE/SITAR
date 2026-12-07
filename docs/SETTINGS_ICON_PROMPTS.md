# SITAR Home: settings icons

One 4 x 2 sheet of soft 3D icons for the gear on Home. Tapping the gear fans these out as
round glass buttons, like the therapist's gear in the assessments. Same clay style as the
other SITAR icons. Generated with Codex, then cut out:

    python tools/codex_image.py docs/SETTINGS_ICON_PROMPTS.md settings_icons assets/images/launcher/ui_icons_3x3.png --out assets/images/launcher
    python tools/key_icons.py assets/images/launcher/settings_icons.png assets/images/launcher/settings_icons_4x2.png 4 2

Cells (left to right, top to bottom): 0 record the boards, 1 touch test, 2 touch lab,
3 mm grid, 4 full screen, 5 sound on, 6 sound off, 7 credits.

## 1. `settings_icons.png`: eight icons (attach `ui_icons_3x3.png` for style)

```
Create one icon sheet: eight separate soft 3D icons in a grid of 4 columns and 2 rows, each icon centred in its own equal square cell, generous empty space around each, no icon touching another. Wide landscape image, 4 cells across and 2 down.
Style: exactly the soft 3D clay style, lighting, materials and scale of the attached icon sheet: rounded shapes, gentle soft shadows on the objects only, slightly glossy matte materials, front three-quarter view, light from the top left. Calm colours only: teal #3FA7A3, marigold #F2A541, coral #E5674F, warm light wood, cream #F2ECE1, soft slate blue #5B7A90.
Row 1, 1st: RECORD THE BOARDS - a small round light-wood board standing on three short stubby legs, with a marigold cup with NO handle fixed on top of it.
Row 1, 2nd: TOUCH TEST - a cream fingertip touching a flat teal glass pane, with two soft cream ripple rings spreading out from the touch.
Row 1, 3rd: TOUCH LAB - a rounded teal magnifying glass with a light-wood handle, over three small marigold dots in a row.
Row 1, 4th: MM GRID - a square cream tile with a neat teal grid of lines, and a small marigold ruler lying across one corner.
Row 2, 1st: FULL SCREEN - a rounded soft slate blue screen with four small marigold arrows at its corners pointing outward.
Row 2, 2nd: SOUND ON - a rounded cream speaker with two curved teal sound waves coming out of it.
Row 2, 3rd: SOUND OFF - the same rounded cream speaker with a small soft coral cross beside it instead of waves.
Row 2, 4th: CREDITS - a rounded cream ribbon rosette with a marigold star in its middle.
Background: one flat, perfectly uniform pure magenta #FF00FF everywhere outside the icons, no gradient, no floor, no shadow on the background, no glow, no outline.
No text, no letters, no numbers, no labels, no borders, no frames, no grid lines between cells.
```
