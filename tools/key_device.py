"""Cut a device picture out of its flat background colour, keeping the same colour inside it.

    python tools/key_device.py <raw.png> <out.png> [max side, default 1024]

Only the background that touches the picture's edge is removed (flood fill from the border),
so a green light on a device drawn on green, or a magenta part on magenta, stays. Pockets
of background enclosed by the device are removed only where they are almost exactly the key
colour. The edge is
softened by one pixel and colour spill from the background is taken off the rim. The result
is trimmed to the device with a small margin and scaled so its longer side is at most
<max side>.
"""
import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter

THRESH = 110        # how far from the key colour still counts as background
STRICT = 60         # enclosed pockets (inside a wheel, between an arm and a column): only
                    # pixels this close to the key colour are removed
MARGIN = 16         # px kept round the device after trimming
MARK = (1, 2, 3)    # a colour that does not occur in the pictures


def key_colour(image: Image.Image) -> tuple:
    w, h = image.size
    corners = [image.getpixel(p) for p in [(2, 2), (w - 3, 2), (2, h - 3), (w - 3, h - 3)]]
    return max(set(corners), key=corners.count)


def cut(raw: Image.Image) -> Image.Image:
    rgb = raw.convert("RGB")
    key = key_colour(rgb)
    filled = rgb.copy()
    w, h = filled.size
    # Seed the fill all along the border, wherever it is background.
    for x in range(0, w, 8):
        for y in (0, h - 1):
            if _near(filled.getpixel((x, y)), key):
                ImageDraw.floodfill(filled, (x, y), MARK, thresh=THRESH)
    for y in range(0, h, 8):
        for x in (0, w - 1):
            if _near(filled.getpixel((x, y)), key):
                ImageDraw.floodfill(filled, (x, y), MARK, thresh=THRESH)
    # Alpha: 0 where the fill reached, 255 elsewhere; soften the rim by one pixel.
    marked = Image.new("RGB", (w, h), MARK)
    diff = ImageChops.difference(filled, marked).convert("L")
    alpha = diff.point(lambda v: 255 if v > 0 else 0)
    # Enclosed pockets of background: almost exactly the key colour.
    channels = ImageChops.difference(rgb, Image.new("RGB", (w, h), key)).split()
    total = ImageChops.add(ImageChops.add(channels[0], channels[1]), channels[2])
    alpha = ImageChops.darker(alpha, total.point(lambda v: 0 if v < STRICT else 255))
    alpha = alpha.filter(ImageFilter.MinFilter(3)).filter(ImageFilter.GaussianBlur(0.8))
    out = rgb.copy()
    _despill(out, alpha, key)
    out.putalpha(alpha)
    return out


def _near(c: tuple, key: tuple) -> bool:
    return sum(abs(a - b) for a, b in zip(c, key)) < THRESH


def _despill(image: Image.Image, alpha: Image.Image, key: tuple) -> None:
    """On the rim (partly transparent pixels), pull the key colour's channels down."""
    px = image.load()
    al = alpha.load()
    w, h = image.size
    green = key[1] > key[0] and key[1] > key[2]
    for y in range(h):
        for x in range(w):
            a = al[x, y]
            if a == 0 or a == 255:
                continue
            r, g, b = px[x, y]
            if green:
                g = min(g, max(r, b))
            else:
                m = g
                r, b = min(r, max(m, (r + b) // 4)), min(b, max(m, (r + b) // 4))
            px[x, y] = (r, g, b)


def main() -> None:
    if len(sys.argv) < 3:
        raise SystemExit(__doc__)
    raw = Image.open(sys.argv[1])
    side = int(sys.argv[3]) if len(sys.argv) > 3 else 1024
    out = cut(raw)
    box = out.getchannel("A").point(lambda v: 255 if v > 8 else 0).getbbox()
    if box:
        box = (max(box[0] - MARGIN, 0), max(box[1] - MARGIN, 0),
               min(box[2] + MARGIN, out.width), min(box[3] + MARGIN, out.height))
        out = out.crop(box)
    scale = min(1.0, side / max(out.size))
    if scale < 1.0:
        out = out.resize((round(out.width * scale), round(out.height * scale)), Image.LANCZOS)
    Path(sys.argv[2]).parent.mkdir(parents=True, exist_ok=True)
    out.save(sys.argv[2])
    print("saved", sys.argv[2], out.size)


if __name__ == "__main__":
    main()
