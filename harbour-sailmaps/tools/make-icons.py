#!/usr/bin/env python3
"""Generate the launcher icons: a white map pin over a folded map, on
transparency (Sailfish recolours white silhouettes per ambience).

Needs Pillow. Run from harbour-sailmaps/: python3 tools/make-icons.py
"""
import math
import os
from PIL import Image, ImageDraw

SIZES = [86, 108, 128, 172, 256]
HERE = os.path.dirname(os.path.abspath(__file__))


def draw(size):
    S = size * 4                      # supersample, then downscale
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    white = (255, 255, 255, 255)
    half = (255, 255, 255, 140)
    # Folded map: three panels, the middle one dimmer, across the lower half.
    top, bot = 0.52 * S, 0.90 * S
    xs = [0.10 * S, 0.37 * S, 0.63 * S, 0.90 * S]
    skew = 0.05 * S
    for i in range(3):
        y0, y1 = (top + skew, bot + skew) if i % 2 else (top, bot)
        d.polygon([(xs[i], y0 if i % 2 == 0 else top), (xs[i + 1], top if i % 2 == 0 else y0 - skew),
                   (xs[i + 1], bot if i % 2 == 0 else y1 - skew), (xs[i], y1 if i % 2 == 0 else bot)],
                  fill=half if i == 1 else white)
    # Pin: circle + point, punched out of the map with a gap.
    cx, cy, r = 0.5 * S, 0.34 * S, 0.22 * S
    tip = (cx, 0.80 * S)
    gap = 0.035 * S
    for grow, colour in ((gap, (0, 0, 0, 0)), (0, white)):
        rr = r + grow
        a = math.asin(rr / (tip[1] - cy))
        p1 = (cx - rr * math.cos(a), cy + rr * math.sin(a))
        p2 = (cx + rr * math.cos(a), cy + rr * math.sin(a))
        d.ellipse([cx - rr, cy - rr, cx + rr, cy + rr], fill=colour)
        d.polygon([p1, p2, (tip[0], tip[1] + grow * 1.6)], fill=colour)
    hole = 0.085 * S
    d.ellipse([cx - hole, cy - hole, cx + hole, cy + hole], fill=(0, 0, 0, 0))
    return im.resize((size, size), Image.LANCZOS)


for s in SIZES:
    out = os.path.join(HERE, os.pardir, "icons", "%dx%d" % (s, s))
    os.makedirs(out, exist_ok=True)
    draw(s).save(os.path.join(out, "harbour-sailmaps.png"))
    print("wrote", os.path.join(out, "harbour-sailmaps.png"))
