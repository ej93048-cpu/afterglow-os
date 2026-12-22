#!/usr/bin/python3
"""Draw the Halflight wallpapers: make-wallpapers.py WALLPAPERS-FOLDER
A clear blue sky that warms towards the horizon, over three still hills."""
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

W, H = 3840, 2160
# Name: (sky from top to horizon, the colours of the three hills)
LOOKS = {
    "HalflightDusk": ([(0, "#18232e"), (.34, "#2a4356"), (.54, "#5f7f8e"), (.64, "#b9a684"), (.74, "#e2ab6c")],
                      ("#2c3c49", "#212d38", "#182028")),
    "HalflightNight": ([(0, "#0c1219"), (.4, "#13212e"), (.62, "#22394a"), (.74, "#47626f")],
                       ("#17232d", "#111a22", "#0c1218")),
    "HalflightMorning": ([(0, "#5b87a6"), (.36, "#93b4c4"), (.58, "#d3d9d2"), (.74, "#f3d9ae")],
                         ("#7c98a3", "#587684", "#3c5664")),
}
# The top edge of each hill: its start and cubic curves, on a 1440x900 page.
HILLS = [((0, 640), [(180, 600, 300, 628, 470, 606), (640, 584, 800, 560, 980, 596), (1160, 632, 1260, 580, 1440, 612)]),
         ((0, 716), [(240, 672, 420, 730, 660, 702), (900, 674, 1080, 650, 1440, 716)]),
         ((0, 800), [(300, 760, 620, 812, 900, 782), (1180, 752, 1280, 760, 1440, 790)])]


def rgb(h):
    return np.array([int(h[i:i + 2], 16) for i in (1, 3, 5)], float)


def draw(folder, name, look, hills):
    stops = np.array([s for s, _ in look])
    colours = np.array([rgb(c) for _, c in look])
    y = np.linspace(0, 1, H)
    rows = np.stack([np.interp(y, stops, colours[:, k]) for k in range(3)], 1)
    # A little noise hides the steps a slow gradient shows on 8-bit screens.
    noise = np.random.default_rng(4).uniform(-.9, .9, (H, W, 1)).astype(np.float32)
    sky = Image.fromarray(np.clip(rows[:, None].astype(np.float32) + noise + .5, 0, 255).astype(np.uint8))

    # Hills are drawn as masks at twice the size, for smooth edges.
    for colour, (start, curves) in zip(hills, HILLS):
        points, at = [start], start
        for x1, y1, x2, y2, x3, y3 in curves:
            for t in np.linspace(0, 1, 200)[1:]:
                a, b, c, d = (1 - t) ** 3, 3 * t * (1 - t) ** 2, 3 * t * t * (1 - t), t ** 3
                points.append((a * at[0] + b * x1 + c * x2 + d * x3, a * at[1] + b * y1 + c * y2 + d * y3))
            at = (x3, y3)
        mask = Image.new("L", (W * 2, H * 2))
        k = W * 2 / 1440
        top = H * 2 - 900 * k          # the page is 16:10, the picture 16:9: keep the bottom
        ImageDraw.Draw(mask).polygon([(px * k, py * k + top) for px, py in points] + [(W * 2, H * 2), (0, H * 2)], fill=255)
        sky.paste(Image.new("RGB", (W, H), colour), mask=mask.resize((W, H), Image.LANCZOS))

    out = Path(folder) / name / "contents"
    (out / "images").mkdir(parents=True, exist_ok=True)
    sky.save(out / "images/3840x2160.jpg", quality=93, subsampling=0)
    sky.resize((500, 281), Image.LANCZOS).save(out / "screenshot.jpg", quality=88)


for name, (look, hills) in LOOKS.items():
    draw(sys.argv[1], name, look, hills)
