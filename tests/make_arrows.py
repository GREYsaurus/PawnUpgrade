"""Draws the arrow textures. Needs Pillow. Run from the project folder."""
from PIL import Image, ImageDraw

S = 8  # drawn large, then scaled down for smooth edges
SHAPE = [(32, 7), (56, 33), (42, 33), (42, 56), (22, 56), (22, 33), (8, 33)]


def arrow(top, bottom):
    big = 64 * S
    pts = [(x * S, y * S) for x, y in SHAPE]
    inner = Image.new("L", (big, big), 0)
    ImageDraw.Draw(inner).polygon(pts, fill=255)
    ring = lambda w: (lambda m: (ImageDraw.Draw(m).line(pts + pts[:2], fill=255, width=w * 2 * S, joint="curve"), m)[1])(inner.copy())
    dark, white = ring(6), ring(2)
    fill = Image.new("RGB", (big, big))
    d = ImageDraw.Draw(fill)
    for y in range(big):
        t = min(1, max(0, (y / S - 7) / 49))
        d.line([(0, y), (big, y)], fill=tuple(round(a + (b - a) * t) for a, b in zip(top, bottom)))
    img = Image.new("RGB", (big, big), (0, 0, 0))
    img.paste((255, 255, 255), mask=white)
    img.paste(fill, mask=inner)
    img.putalpha(dark)
    return img.resize((64, 64), Image.LANCZOS)


up = arrow((120, 255, 90), (0, 205, 30))
down = arrow((190, 20, 20), (255, 90, 70)).transpose(Image.FLIP_TOP_BOTTOM)
up.save("PawnUpgrade/Textures/Up.tga")
down.save("PawnUpgrade/Textures/Down.tga")
