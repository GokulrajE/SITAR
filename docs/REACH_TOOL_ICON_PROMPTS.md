# SITAR reach check: therapist menu icons

One 3 x 2 sheet of soft 3D icons for the therapist's gear menu in the reach check, in the
same clay style as the other SITAR icons. Generated with Codex, then cut out:

    python tools/codex_image.py docs/REACH_TOOL_ICON_PROMPTS.md reach_tools assets/images/launcher/ui_icons_3x3.png --out assets/images/assessment
    python tools/key_icons.py assets/images/assessment/reach_tools.png assets/images/assessment/reach_tools_3x2.png 3 2

Cells (left to right, top to bottom): 0 settings, 1 prompt, 2 leaned, 3 invalid, 4 skip, 5 end.

## 1. `reach_tools.png`: six icons (attach `ui_icons_3x3.png` for style)

```
Create one icon sheet: six separate soft 3D icons in a grid of 3 columns and 2 rows, each icon centred in its own equal square cell, generous empty space around each, no icon touching another.
Style: exactly the soft 3D clay style, lighting, materials and scale of the attached icon sheet: rounded shapes, gentle soft shadows on the objects only, slightly glossy matte materials, front three-quarter view, light from the top left. Calm colours only: teal #3FA7A3, marigold #F2A541, coral #E5674F, warm light wood, cream #F2ECE1, soft slate blue #5B7A90.
Row 1, left: SETTINGS - a chunky rounded cream gear wheel with a small teal centre.
Row 1, middle: PROMPT - a rounded cream speech bubble with a small marigold hand pointing inside it.
Row 1, right: LEANED - a simple rounded marigold person bust seen from the side, leaning forward, with a small curved teal arrow over its back showing the lean.
Row 2, left: INVALID - a round soft coral tile with a thick cream cross on it.
Row 2, middle: SKIP - a rounded cream tile with two teal forward chevrons on it.
Row 2, right: END - a small light-wood finish flag pole with a marigold flag.
Background: one flat, perfectly uniform pure magenta #FF00FF everywhere outside the icons, no gradient, no floor, no shadow on the background, no glow, no outline.
No text, no letters, no numbers, no labels, no borders, no frames, no grid lines.
```
