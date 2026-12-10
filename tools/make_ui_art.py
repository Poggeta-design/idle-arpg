"""Draws the interface textures (stone panels, buttons, frames) into
assets/ui. Everything is generated, so tweak the colours here and re-run:
python tools/make_ui_art.py
"""
import os, random
from PIL import Image, ImageDraw

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "ui")
os.makedirs(OUT, exist_ok=True)
random.seed(3)


def stone(w, h, base, spread=7):
    img = Image.new("RGBA", (w, h))
    px = img.load()
    # Blotchy noise: a few soft cells plus fine grain.
    cells = [(random.randrange(w), random.randrange(h), random.uniform(-1, 1)) for _ in range(w * h // 300 + 3)]
    for y in range(h):
        for x in range(w):
            v = random.uniform(-1, 1) * spread * 0.5
            for cx, cy, s in cells:
                dx = min(abs(x - cx), w - abs(x - cx))
                dy = min(abs(y - cy), h - abs(y - cy))
                d2 = dx * dx + dy * dy
                if d2 < 200:
                    v += s * spread * (1 - d2 / 200)
            px[x, y] = tuple(max(0, min(255, int(c + v))) for c in base) + (255,)
    return img


def frame(img, outer, gold, inner, width=2, studs=True):
    d = ImageDraw.Draw(img)
    w, h = img.size
    d.rectangle([0, 0, w - 1, h - 1], outline=outer)
    for i in range(width):
        shade = tuple(int(c * (1.0 - 0.18 * i)) for c in gold)
        d.rectangle([1 + i, 1 + i, w - 2 - i, h - 2 - i], outline=shade)
    d.rectangle([1 + width, 1 + width, w - 2 - width, h - 2 - width], outline=inner)
    if studs:
        stud = tuple(min(255, int(c * 1.35)) for c in gold)
        for cx, cy in ((3, 3), (w - 4, 3), (3, h - 4), (w - 4, h - 4)):
            d.polygon([(cx, cy - 3), (cx + 3, cy), (cx, cy + 3), (cx - 3, cy)], fill=stud, outline=outer)
    return img


def bevel(img, light, dark):
    d = ImageDraw.Draw(img)
    w, h = img.size
    d.line([(3, 3), (w - 4, 3)], fill=light)
    d.line([(3, h - 4), (w - 4, h - 4)], fill=dark)
    return img


# Big window and side panels.
frame(stone(96, 96, (22, 17, 14)), (6, 4, 3), (118, 90, 52), (10, 8, 6), 2).save(os.path.join(OUT, "panel.png"))
# Plainer, darker inset (lists, tooltips' bodies).
frame(stone(48, 48, (14, 11, 9), 4), (4, 3, 2), (58, 46, 34), (8, 6, 5), 1, studs=False).save(os.path.join(OUT, "inset.png"))
# Tooltip.
frame(stone(48, 48, (12, 9, 8), 4), (0, 0, 0), (140, 108, 62), (6, 5, 4), 1, studs=False).save(os.path.join(OUT, "tooltip.png"))

# Buttons.
for name, base, gold, light, dark in [
    ("button", (40, 31, 25), (96, 74, 46), (70, 56, 42), (20, 15, 12)),
    ("button_hover", (56, 43, 33), (176, 136, 74), (96, 76, 56), (26, 20, 15)),
    ("button_pressed", (26, 20, 16), (214, 170, 96), (18, 14, 11), (60, 48, 36)),
    ("button_disabled", (24, 20, 17), (48, 40, 33), (30, 25, 21), (18, 15, 13)),
]:
    img = frame(stone(48, 28, base, 5), (6, 4, 3), gold, (14, 11, 9), 1, studs=False)
    bevel(img, light, dark).save(os.path.join(OUT, name + ".png"))

# Item slot frame (equipment doll and inventory tiles).
for name, gold in [("slot", (88, 68, 44)), ("slot_hover", (200, 158, 88))]:
    img = stone(56, 56, (12, 10, 8), 4)
    d = ImageDraw.Draw(img)
    d.rectangle([0, 0, 55, 55], outline=(4, 3, 2))
    d.rectangle([1, 1, 54, 54], outline=gold)
    d.rectangle([2, 2, 53, 53], outline=(6, 5, 4))
    # Inner shadow at the top for depth.
    for i in range(6):
        d.line([(3, 3 + i), (52, 3 + i)], fill=(0, 0, 0, 90 - i * 15))
    img.save(os.path.join(OUT, name + ".png"))
print("done")
