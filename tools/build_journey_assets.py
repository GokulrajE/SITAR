"""Makes the game copies of the Journey Home art.

The full-size PNGs from the image generator live in art_source/journey/ (ignored by
git and by Godot). This script writes smaller WebP copies to assets/images/journey/,
which the game loads and git stores. Run it again after adding or redrawing a picture:

    python tools/build_journey_assets.py            # only new or changed pictures
    python tools/build_journey_assets.py --all      # every picture

Sizes: sheets whose sprites are shown large (heroes, rides, world objects) keep their
2048 px canvas; small sprites (Kili, cast, effects, rewards) go to 1024 px; full-screen
pictures keep their size. Reference sheets are not copied: the game never shows them.
"""
import sys
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "art_source" / "journey"
OUT = ROOT / "assets" / "images" / "journey"
SKIP = {"refs"}
FULL_SHEETS = {"heroes", "rides", "world"}
QUALITY = 86
HAZE = 12


def target_width(path: Path, width: int) -> int:
    folder = path.relative_to(SRC).parts[0]
    if path.stem.endswith("_4x4") and folder not in FULL_SHEETS:
        return min(width, 1024)
    return width


def convert(path: Path) -> str:
    dest = OUT / path.relative_to(SRC).with_suffix(".webp")
    dest.parent.mkdir(parents=True, exist_ok=True)
    try:
        image = Image.open(path).convert("RGBA")
    except OSError as error:
        return f"BROKEN {path.relative_to(ROOT)}: {error}"
    width = target_width(path, image.width)
    if width != image.width:
        image = image.resize((width, round(image.height * width / image.width)), Image.LANCZOS)
    # Background removal leaves a faint haze (alpha 1-11) and stray colour under
    # transparent pixels; clear both so nothing bleeds in when the game scales a sprite.
    alpha = image.getchannel("A")
    if alpha.getextrema()[0] < 255:
        alpha = alpha.point(lambda a: 0 if a < HAZE else a)
        image.putalpha(alpha)
        clear = Image.new("RGBA", image.size, (0, 0, 0, 0))
        image = Image.composite(image, clear, alpha.point(lambda a: 255 if a > 0 else 0))
        image.save(dest, "WEBP", quality=QUALITY, alpha_quality=100, method=6)
    else:
        image.convert("RGB").save(dest, "WEBP", quality=QUALITY, method=6)
    return f"{dest.relative_to(ROOT)}  {image.width}x{image.height}  {dest.stat().st_size // 1024} KB"


def main() -> None:
    if not SRC.exists():
        sys.exit(f"No source art in {SRC}")
    every = "--all" in sys.argv
    todo = []
    for path in sorted(SRC.rglob("*.png")):
        if path.relative_to(SRC).parts[0] in SKIP:
            continue
        dest = OUT / path.relative_to(SRC).with_suffix(".webp")
        if every or not dest.exists() or dest.stat().st_mtime < path.stat().st_mtime:
            todo.append(path)
    with ProcessPoolExecutor() as pool:
        for line in pool.map(convert, todo):
            print(line)
    total = sum(p.stat().st_size for p in OUT.rglob("*.webp"))
    print(f"{len(todo)} converted; game copies now {total / 1e6:.1f} MB")


if __name__ == "__main__":
    main()
