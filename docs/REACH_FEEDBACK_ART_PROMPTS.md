# SITAR reach check: try-number badges

The try number shown on the table after each touch in the reach check. Generated with Codex
(built-in image tool) on a flat magenta background, then cut out with `tools/key_sheet.py`.

| File | Use |
|---|---|
| `try_badges_3x1.png` | the try number (1, 2, 3) shown above the touch |

Command (one picture at a time):

    python tools/codex_image.py docs/REACH_FEEDBACK_ART_PROMPTS.md <file-stem> --out assets/images/assessment
    python tools/key_sheet.py assets/images/assessment/<file-stem>.png <columns> <rows>

## Shared block (added to every prompt)

```
STYLE: Soft 3D clay render, like a friendly animated film: smooth rounded shapes, gentle soft light from the top left, subtle soft shadow, warm marigold gold (#F2A541), cream white and a little calm teal (#3FA7A3). Calm, not flashy: no neon, no glow halos, no purple.
BACKGROUND: perfectly flat pure magenta #FF00FF everywhere behind the objects, no gradient, no texture, no shadow on the background, so it can be cut out.
AVOID: text other than the requested numerals, letters, logos, watermarks, borders or grid lines between cells.
```

## 1. `try_badges_3x1.png`: try numbers

```
Three round badges in one row of 3 equal square cells (image 1536 x 512, each cell 512 x 512), each badge centred in its cell and filling about 75% of it, nothing crossing into a neighbouring cell.
Each badge is a thick soft 3D clay coin in marigold gold (#F2A541) with a slightly lighter rim and a soft cream inner ring. In the middle of each coin a large, bold, rounded, embossed cream-white numeral, clearly readable: the first coin shows "1", the second "2", the third "3". Only these three numerals, no other text.
```
