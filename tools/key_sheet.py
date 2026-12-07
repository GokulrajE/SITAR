"""Cut a sprite sheet out of its flat magenta background, keeping every frame in place.

    python tools/key_sheet.py <sheet.png> <columns> <rows> [--cell 256]

Unlike key_icons.py, frames are NOT trimmed or rescaled one by one (that would break an
animation that grows and shrinks): each cell is cut from the grid, keyed, and scaled as a
whole to a square cell of --cell pixels. The result overwrites <sheet.png> (the original is
kept as <sheet>_raw.png the first time).
"""
import shutil
import sys
from pathlib import Path

from PIL import Image

KEY = (255, 0, 255)
INNER, OUTER = 70.0, 160.0   # colour distance: clear below INNER, solid above OUTER


def key(image: Image.Image) -> Image.Image:
    rgba = image.convert("RGBA")
    px = rgba.load()
    for y in range(rgba.height):
        for x in range(rgba.width):
            r, g, b, a = px[x, y]
            d = ((r - KEY[0]) ** 2 + (g - KEY[1]) ** 2 + (b - KEY[2]) ** 2) ** 0.5
            if d <= INNER:
                px[x, y] = (r, g, b, 0)
                continue
            k = min(1.0, (d - INNER) / (OUTER - INNER))
            # Remove the magenta that bled into soft edges: pull red and blue towards green.
            if k < 1.0:
                r = int(r - (1.0 - k) * max(0, r - g) * 0.6)
                b = int(b - (1.0 - k) * max(0, b - g) * 0.6)
            px[x, y] = (r, g, b, int(a * k))
    return rgba


def main() -> None:
    args = sys.argv[1:]
    cell = 256
    if "--cell" in args:
        i = args.index("--cell")
        cell = int(args[i + 1])
        del args[i:i + 2]
    if len(args) != 3:
        raise SystemExit(__doc__)
    path, cols, rows = Path(args[0]), int(args[1]), int(args[2])
    raw = path.with_name(path.stem + "_raw.png")
    if not raw.exists():
        shutil.copyfile(path, raw)
    src = Image.open(raw).convert("RGB")
    w, h = src.width / cols, src.height / rows
    out = Image.new("RGBA", (cell * cols, cell * rows), (0, 0, 0, 0))
    for r in range(rows):
        for c in range(cols):
            box = (round(c * w), round(r * h), round((c + 1) * w), round((r + 1) * h))
            frame = key(src.crop(box)).resize((cell, cell), Image.LANCZOS)
            out.paste(frame, (c * cell, r * cell))
    out.save(path)
    print(f"KEYED {path} ({cols}x{rows} cells of {cell} px)")


if __name__ == "__main__":
    main()
