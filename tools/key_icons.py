"""Cut icons out of their flat magenta background and lay them on a clean grid.

    python tools/key_icons.py                                  (the home skill icons)
    python tools/key_icons.py <source.png> <target.png> <columns> <rows>

Default: reads assets/images/launcher/home_icons.png (3 x 2 icons on #FF00FF) and
writes home_icons_3x2.png (3 x 2 cells of 512 px, transparent).
Each icon is trimmed, scaled to fit 440 px and centred in its cell.
For the default sheet, a single redone icon (see OVERRIDES) replaces its cell.
"""
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "assets/images/launcher/home_icons.png"
TARGET = ROOT / "assets/images/launcher/home_icons_3x2.png"
# Single icons that replace a cell of the sheet when they exist: (row, column) -> file.
OVERRIDES = {(1, 2): ROOT / "assets/images/launcher/home_icon_pegboard.png"}
CELL, FIT = 512, 440
KEY = (255, 0, 255)
INNER, OUTER = 60.0, 150.0  # colour distance: fully clear below INNER, fully solid above OUTER


def key(image: Image.Image) -> Image.Image:
    rgba = image.convert("RGBA")
    pixels = rgba.load()
    for y in range(rgba.height):
        for x in range(rgba.width):
            r, g, b, _ = pixels[x, y]
            distance = ((r - KEY[0]) ** 2 + (g - KEY[1]) ** 2 + (b - KEY[2]) ** 2) ** 0.5
            alpha = min(1.0, max(0.0, (distance - INNER) / (OUTER - INNER)))
            if alpha <= 0.0:
                pixels[x, y] = (0, 0, 0, 0)
            elif alpha < 1.0:
                # Remove the magenta mixed into soft edges.
                def clean(c, k):
                    return int(min(255, max(0, (c - (1 - alpha) * k) / alpha)))
                pixels[x, y] = (clean(r, KEY[0]), clean(g, KEY[1]), clean(b, KEY[2]), int(alpha * 255))
    return rgba


def main() -> None:
    source, target, cols, rows, overrides = SOURCE, TARGET, 3, 2, OVERRIDES
    if len(sys.argv) == 5:
        source, target = ROOT / sys.argv[1], ROOT / sys.argv[2]
        cols, rows, overrides = int(sys.argv[3]), int(sys.argv[4]), {}
    sheet = key(Image.open(source))
    out = Image.new("RGBA", (CELL * cols, CELL * rows), (0, 0, 0, 0))
    w, h = sheet.width / cols, sheet.height / rows
    for row in range(rows):
        for col in range(cols):
            override = overrides.get((row, col))
            if override and override.exists():
                cell = key(Image.open(override))
            else:
                cell = sheet.crop((int(col * w), int(row * h), int((col + 1) * w), int((row + 1) * h)))
            box = cell.getchannel("A").point(lambda a: 255 if a > 24 else 0).getbbox()
            if not box:
                raise SystemExit(f"cell {row},{col} is empty")
            icon = cell.crop(box)
            scale = FIT / max(icon.size)
            icon = icon.resize((round(icon.width * scale), round(icon.height * scale)), Image.LANCZOS)
            out.alpha_composite(icon, (col * CELL + (CELL - icon.width) // 2, row * CELL + (CELL - icon.height) // 2))
    out.save(target)
    print("saved", target)


if __name__ == "__main__":
    main()
