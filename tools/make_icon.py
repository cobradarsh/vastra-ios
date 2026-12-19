"""Draws Vastra's app icon: a gold hanger with a stylist's sparkle on the Dusk palette's deep violet glow.

python tools/make_icon.py   ->   App/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png and shots/icon-preview.png
"""
import math
import os

from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "App", "Assets.xcassets", "AppIcon.appiconset", "AppIcon-1024.png")
S = 4  # drawn four times larger, then scaled down, for smooth edges
N = 1024 * S

BG_TOP = (45, 43, 85)        # Dusk surface #2D2B55
BG_BOTTOM = (20, 20, 25)     # a touch below Dusk background #1A1A1F
VIOLET = (106, 90, 205)      # #6A5ACD
ORCHID = (166, 120, 185)     # #A678B9
CREAM = (248, 228, 190)      # near Dusk text #F0D9B5, a little brighter
SAFFRON = (244, 166, 42)     # Dusk accent #F4A62A
DY = 62                      # the whole mark moved down to sit in the middle


def lerp(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(3))


def background():
    small = Image.new("RGB", (64, 64))
    px = small.load()
    for y in range(64):
        for x in range(64):
            t = min(1.0, (x * 0.35 + y) / 80)
            px[x, y] = lerp(BG_TOP, BG_BOTTOM, t)
    img = small.resize((N, N), Image.BICUBIC)
    # Two soft lights, as in the palette pictures: violet at the top left, orchid at the bottom right.
    glow = Image.new("RGB", (N, N), (0, 0, 0))
    mask = Image.new("L", (N, N), 0)
    for (cx, cy, r, color, a) in ((230, 210, 430, VIOLET, 150), (850, 880, 360, ORCHID, 95)):
        layer = Image.new("L", (N, N), 0)
        ImageDraw.Draw(layer).ellipse(((cx - r) * S, (cy - r) * S, (cx + r) * S, (cy + r) * S), fill=a)
        layer = layer.filter(ImageFilter.GaussianBlur(170 * S))
        glow.paste(color, (0, 0), layer)
        mask = Image.composite(layer, mask, layer)
    return Image.composite(glow, img, mask)


def bezier(p0, p1, p2, steps=40):
    pts = []
    for i in range(steps + 1):
        t = i / steps
        x = (1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * p1[0] + t * t * p2[0]
        y = (1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * p1[1] + t * t * p2[1]
        pts.append((x, y))
    return pts


def hanger_mask(width):
    """The hanger as one smooth line: hook, neck, shoulders and bar."""
    m = Image.new("L", (N, N), 0)
    d = ImageDraw.Draw(m)
    w = width * S
    apex = (512, 440)
    left, right = (176, 700), (848, 700)
    # Hook: a circle whose right edge is the top of the neck, curled over to the left.
    r = 62
    cx, cy = 512 - r, 316
    hook = []
    for i in range(0, 61):
        a = math.radians(-i * 235 / 60)     # from the right edge, up and over, to the lower left
        hook.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    hook.reverse()
    neck = [(512, 316), apex]
    shoulder_l = bezier(apex, (330, 548), left)
    bar = [left, right]
    shoulder_r = bezier(right, (694, 548), apex)
    path = hook + neck[1:] + shoulder_l[1:] + bar[1:] + shoulder_r[1:]
    # Straight pieces with a round cap at every point: smooth joins with no nicks.
    pts = [(x * S, (y + DY) * S) for x, y in path]
    for a, b in zip(pts, pts[1:]):
        d.line([a, b], fill=255, width=w)
    for x, y in pts:
        d.ellipse((x - w / 2, y - w / 2, x + w / 2, y + w / 2), fill=255)
    return m


def sparkle(d, cx, cy, size, fill, power=3.4):
    """A four-pointed star: sharp points on the axes, curved in between (an astroid, a little slimmer)."""
    pts = []
    for i in range(240):
        t = 2 * math.pi * i / 240
        c, s_ = math.cos(t), math.sin(t)
        x = math.copysign(abs(c) ** power, c) * size
        y = math.copysign(abs(s_) ** power, s_) * size
        pts.append(((cx + x) * S, (cy + y) * S))
    d.polygon(pts, fill=fill)


def main():
    img = background()

    # Gold: cream at the top, saffron at the bottom.
    gold = Image.new("RGB", (64, 64))
    px = gold.load()
    for y in range(64):
        for x in range(64):
            px[x, y] = lerp(CREAM, SAFFRON, min(1, max(0, (y - 14) / 44)))
    gold = gold.resize((N, N), Image.BICUBIC)

    # A soft warm light under the hanger, then the hanger.
    m = hanger_mask(40)
    halo = m.filter(ImageFilter.GaussianBlur(28 * S)).point(lambda v: int(v * 0.55))
    img.paste(SAFFRON, (0, 0), halo)
    img.paste(gold, (0, 0), m)

    d = ImageDraw.Draw(img)
    sparkle(d, 730, 262 + DY, 92, CREAM)
    sparkle(d, 822, 172 + DY, 40, CREAM)

    img = img.resize((1024, 1024), Image.LANCZOS)
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    img.save(OUT, "PNG")
    shots = os.path.join(ROOT, "shots")
    os.makedirs(shots, exist_ok=True)
    # Preview as the Home Screen shows it: rounded corners, at full size and at 180 and 120 px.
    preview = Image.new("RGB", (1024 + 260, 1024), (12, 12, 14))
    corner = Image.new("L", (1024, 1024), 0)
    ImageDraw.Draw(corner).rounded_rectangle((0, 0, 1023, 1023), radius=230, fill=255)
    preview.paste(img, (0, 0), corner)
    for size, y in ((180, 60), (120, 300), (60, 470)):
        small = img.resize((size, size), Image.LANCZOS)
        c = Image.new("L", (size, size), 0)
        ImageDraw.Draw(c).rounded_rectangle((0, 0, size - 1, size - 1), radius=int(size * 0.225), fill=255)
        preview.paste(small, (1024 + 40, y), c)
    preview.save(os.path.join(shots, "icon-preview.png"))
    print("wrote", OUT)


if __name__ == "__main__":
    main()
