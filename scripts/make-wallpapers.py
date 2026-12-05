#!/usr/bin/env python3
"""Generate the Afterglow wallpaper collection (V27). Needs Pillow only.

Each wallpaper becomes its own Plasma wallpaper package in
system_files/usr/share/wallpapers/Afterglow-<Name>/ (3840x2160, 2560x1440, 1920x1080
and a screenshot), so they all show up in Plasma's wallpaper picker. The original
"Afterglow Neon" (scripts/make-art.py) stays the default.

    python3 scripts/make-wallpapers.py            # all of them
    python3 scripts/make-wallpapers.py Aurora     # just one
"""
import json
import math
import random
import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
WALLS = ROOT / "system_files/usr/share/wallpapers"
W, H = 3840, 2160

INK = (13, 15, 20)          # #0d0f14 background
NIGHT = (20, 14, 36)        # deep violet
PURPLE = (139, 92, 246)     # #8b5cf6 accent
VIOLET = (167, 139, 250)    # #a78bfa
MAGENTA = (217, 70, 239)    # #d946ef
FUCHSIA = (192, 38, 211)    # #c026d3
HOT = (240, 232, 255)       # white-hot neon core


# ---------------------------------------------------------------- helpers
def vgradient(top, bottom, w=W, h=H):
    """Vertical gradient, built small and stretched (fast and smooth)."""
    col = Image.new("RGB", (1, 256))
    for y in range(256):
        t = y / 255
        col.putpixel((0, y), tuple(round(a + (b - a) * t) for a, b in zip(top, bottom)))
    return col.resize((w, h), Image.BICUBIC).convert("RGBA")


def blob(center, radius, color, alpha, blur, size=(W, H)):
    layer = Image.new("RGBA", size, (0, 0, 0, 0))
    cx, cy = center
    ImageDraw.Draw(layer).ellipse((cx - radius, cy - radius, cx + radius, cy + radius),
                                  fill=(*color, alpha))
    return layer.filter(ImageFilter.GaussianBlur(blur))


def neon(draw_fn, glow=1.0, size=(W, H)):
    """Draws the shape with draw_fn(draw, width_scale, alpha_scale) three times:
    a wide soft halo, a tighter glow and the sharp tube, then stacks them."""
    out = Image.new("RGBA", size, (0, 0, 0, 0))
    for wscale, ascale, blur in ((9, 0.35, 60 * glow), (4, 0.6, 14 * glow), (1, 1.0, 1.2)):
        layer = Image.new("RGBA", size, (0, 0, 0, 0))
        draw_fn(ImageDraw.Draw(layer), wscale, ascale)
        out.alpha_composite(layer.filter(ImageFilter.GaussianBlur(blur)))
    return out


def grain(img, amount=6):
    noise = Image.effect_noise(img.size, amount).convert("L").point(lambda v: max(0, v - 128) // 6)
    img.alpha_composite(Image.merge("RGBA", (noise, noise, noise, noise)))
    return img


def vignette(img, strength=150):
    mask = Image.new("L", (W // 8, H // 8), 0)
    ImageDraw.Draw(mask).ellipse((-W // 40, -H // 40, W // 8 + W // 40, H // 8 + H // 40), fill=255)
    mask = mask.filter(ImageFilter.GaussianBlur(W // 60)).resize(img.size, Image.BICUBIC)
    shade = Image.new("RGBA", img.size, (*INK, strength))
    shade.putalpha(ImageChops.invert(mask).point(lambda v: v * strength // 255))
    img.alpha_composite(shade)
    return img


def mix(a, b, t):
    return tuple(round(x + (y - x) * t) for x, y in zip(a, b))


# ---------------------------------------------------------------- the set
def horizon():
    """Synthwave dusk: a striped sun sinking into a neon grid."""
    img = vgradient((10, 8, 22), (46, 16, 58))
    horizon_y = int(H * 0.62)
    img.alpha_composite(blob((W / 2, horizon_y), 1300, FUCHSIA, 90, 420))
    # sun with horizontal cut-outs
    r = 620
    sun = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    grad = vgradient((255, 196, 120), MAGENTA, 2 * r, 2 * r)
    disc = Image.new("L", (2 * r, 2 * r), 0)
    d = ImageDraw.Draw(disc)
    d.ellipse((0, 0, 2 * r, 2 * r), fill=255)
    for i in range(7):
        y = int(r * 1.05 + i * i * 9 + i * 38)
        d.rectangle((0, y, 2 * r, y + 10 + i * 5), fill=0)
    grad.putalpha(disc)
    sun.alpha_composite(grad, (int(W / 2 - r), int(horizon_y - r * 1.25)))
    img.alpha_composite(sun.filter(ImageFilter.GaussianBlur(40)))
    img.alpha_composite(sun)
    # floor
    floor = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(floor).rectangle((0, horizon_y, W, H), fill=(*INK, 255))
    img.alpha_composite(floor)

    def grid(d, ws, a):
        for i in range(-24, 25):          # lines converging on the vanishing point
            x0 = W / 2 + i * 34
            x1 = W / 2 + i * 420
            d.line((x0, horizon_y, x1, H), fill=(*PURPLE, round(200 * a)), width=max(1, round(3 * ws)))
        y, step = horizon_y + 14, 16.0
        while y < H:                        # rows, further apart as they come closer
            t = (y - horizon_y) / (H - horizon_y)
            d.line((0, y, W, y), fill=(*mix(PURPLE, MAGENTA, t), round(220 * a)), width=max(1, round(3 * ws)))
            step *= 1.38
            y += step
    img.alpha_composite(neon(grid, 0.8))

    def rim(d, ws, a):
        d.line((0, horizon_y, W, horizon_y), fill=(*MAGENTA, round(255 * a)), width=max(1, round(4 * ws)))
    img.alpha_composite(neon(rim, 1.4))
    return vignette(grain(img), 120)


def aurora():
    """Ribbons of violet and magenta light rolling across a night sky."""
    img = vgradient((8, 9, 16), NIGHT)
    rnd = random.Random(7)
    stars = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(stars)
    for _ in range(900):
        x, y = rnd.uniform(0, W), rnd.uniform(0, H * 0.8)
        s = rnd.choice((1, 1, 1, 2, 2, 3))
        d.ellipse((x, y, x + s, y + s), fill=(230, 225, 255, rnd.randint(60, 200)))
    img.alpha_composite(stars)
    ribbons = [(0.34, 230, PURPLE, 0.0), (0.46, 180, MAGENTA, 1.7), (0.56, 140, VIOLET, 3.1)]
    for base, amp, color, phase in ribbons:
        layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        d = ImageDraw.Draw(layer)
        for x in range(0, W, 6):
            t = x / W
            y = H * base + amp * math.sin(t * 5.2 + phase) + amp * 0.45 * math.sin(t * 13 + phase * 2)
            height = 260 + 160 * math.sin(t * 3.3 + phase)
            for k in range(14):            # curtain: brightest at the bottom edge
                a = round(70 * (1 - k / 14) ** 1.6)
                d.line((x, y - k * height / 14, x, y - (k + 1) * height / 14), fill=(*color, a), width=7)
        img.alpha_composite(layer.filter(ImageFilter.GaussianBlur(28)))
        img.alpha_composite(layer.filter(ImageFilter.GaussianBlur(5)))
    # dark hills
    hills = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    pts = [(0, H)]
    for x in range(0, W + 40, 40):
        t = x / W
        pts.append((x, H * 0.82 - 90 * math.sin(t * 4.1 + 0.5) - 50 * math.sin(t * 11)))
    pts.append((W, H))
    ImageDraw.Draw(hills).polygon(pts, fill=(*INK, 255))
    img.alpha_composite(hills)
    return vignette(grain(img), 110)


def nebula():
    """A violet nebula cloud with a bright core and scattered stars."""
    img = vgradient(INK, (16, 11, 28))
    rnd = random.Random(42)
    clouds = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    for _ in range(70):
        t = rnd.random()
        cx = W * (0.25 + 0.55 * t) + rnd.gauss(0, 260)
        cy = H * (0.75 - 0.45 * t) + rnd.gauss(0, 220)
        color = rnd.choice((PURPLE, PURPLE, MAGENTA, VIOLET, FUCHSIA))
        clouds.alpha_composite(blob((cx, cy), rnd.uniform(140, 420), color, rnd.randint(18, 46), 0))
    img.alpha_composite(clouds.filter(ImageFilter.GaussianBlur(150)))
    img.alpha_composite(clouds.filter(ImageFilter.GaussianBlur(60)))
    wisps = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    for _ in range(260):
        t = rnd.random()
        cx = W * (0.22 + 0.6 * t) + rnd.gauss(0, 330)
        cy = H * (0.78 - 0.5 * t) + rnd.gauss(0, 260)
        color = rnd.choice((VIOLET, MAGENTA, PURPLE, HOT))
        wisps.alpha_composite(blob((cx, cy), rnd.uniform(20, 90), color, rnd.randint(10, 40), 0))
    img.alpha_composite(wisps.filter(ImageFilter.GaussianBlur(22)))
    dark = Image.new("RGBA", (W, H), (0, 0, 0, 0))   # dust lanes cutting through the glow
    dd = ImageDraw.Draw(dark)
    for k in range(3):
        pts = [(x, H * (0.52 + 0.1 * k) - x * 0.28 + 70 * math.sin(x / 260 + k)) for x in range(0, W + 60, 60)]
        dd.line(pts, fill=(*INK, 150), width=70 - 18 * k, joint="curve")
    img.alpha_composite(dark.filter(ImageFilter.GaussianBlur(45)))
    img.alpha_composite(blob((W * 0.56, H * 0.46), 160, HOT, 120, 90))
    stars = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(stars)
    for _ in range(1400):
        x, y = rnd.uniform(0, W), rnd.uniform(0, H)
        s = rnd.choice((1, 1, 2, 2, 3))
        d.ellipse((x, y, x + s, y + s), fill=(235, 230, 255, rnd.randint(50, 220)))
    for _ in range(14):                      # a few bright stars with a soft glow
        x, y = rnd.uniform(0, W), rnd.uniform(0, H)
        stars.alpha_composite(blob((x, y), 18, HOT, 160, 14))
        d.ellipse((x - 3, y - 3, x + 3, y + 3), fill=(255, 255, 255, 255))
    img.alpha_composite(stars)
    return vignette(grain(img), 140)


def embers():
    """Glowing embers drifting up out of a warm magenta haze."""
    img = vgradient(INK, (34, 12, 40))
    img.alpha_composite(blob((W * 0.5, H * 1.05), 1500, FUCHSIA, 110, 450))
    img.alpha_composite(blob((W * 0.3, H * 1.0), 800, PURPLE, 90, 300))
    rnd = random.Random(11)
    sparks = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(sparks)
    for _ in range(420):
        y = H * (1 - rnd.random() ** 1.7)            # denser near the bottom
        x = rnd.uniform(0, W)
        heat = y / H                                   # 1 at the fire, 0 at the top
        r = rnd.uniform(2, 7) * (0.35 + heat)
        color = mix(MAGENTA, (255, 190, 130), rnd.random() * 0.6)
        trail = rnd.uniform(10, 60) * (0.5 + heat)
        fade = 0.25 + 0.75 * heat
        d.line((x, y, x - trail * 0.25, y + trail), fill=(*color, round(rnd.randint(60, 150) * fade)), width=max(1, round(r * 0.6)))
        d.ellipse((x - r, y - r, x + r, y + r), fill=(*color, round(rnd.randint(150, 255) * fade)))
    img.alpha_composite(sparks.filter(ImageFilter.GaussianBlur(18)))
    img.alpha_composite(sparks.filter(ImageFilter.GaussianBlur(4)))
    img.alpha_composite(sparks)
    return vignette(grain(img), 130)


def prism():
    """Low-poly shards in violet shades, lit from the lower right."""
    img = vgradient(INK, NIGHT)
    rnd = random.Random(3)
    cols, rows = 16, 9
    pts = {}
    for i in range(cols + 1):
        for j in range(rows + 1):
            jx = 0 if i in (0, cols) else rnd.uniform(-0.38, 0.38)
            jy = 0 if j in (0, rows) else rnd.uniform(-0.38, 0.38)
            pts[i, j] = ((i + jx) * W / cols, (j + jy) * H / rows)
    shards = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    edges = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ds, de = ImageDraw.Draw(shards), ImageDraw.Draw(edges)
    light = (0.82 * W, 0.78 * H)
    for i in range(cols):
        for j in range(rows):
            quad = (pts[i, j], pts[i + 1, j], pts[i + 1, j + 1], pts[i, j + 1])
            tris = (quad[0], quad[1], quad[2]), (quad[0], quad[2], quad[3])
            if rnd.random() < 0.5:
                tris = (quad[0], quad[1], quad[3]), (quad[1], quad[2], quad[3])
            for tri in tris:
                cx = sum(p[0] for p in tri) / 3
                cy = sum(p[1] for p in tri) / 3
                dist = math.hypot(cx - light[0], cy - light[1]) / math.hypot(W, H)
                lit = max(0.0, 1 - dist * 1.7) ** 1.8
                color = mix(mix(INK, NIGHT, rnd.random()), mix(PURPLE, MAGENTA, rnd.random() * 0.5), lit * 0.85)
                ds.polygon(tri, fill=(*color, 255))
                if lit > 0.25:
                    de.line(tri + (tri[0],), fill=(*VIOLET, round(90 * lit)), width=2)
    img.alpha_composite(shards)
    img.alpha_composite(edges.filter(ImageFilter.GaussianBlur(6)))
    img.alpha_composite(edges)
    img.alpha_composite(blob(light, 700, PURPLE, 60, 320))
    return vignette(grain(img), 120)


def ripple():
    """Contour-line waves, like neon sound on a dark lake."""
    img = vgradient(INK, (17, 12, 30))
    img.alpha_composite(blob((W * 0.7, H * 0.55), 900, PURPLE, 50, 400))

    def waves(d, ws, a):
        n = 18
        for k in range(n):
            t = k / (n - 1)
            base = H * (0.38 + 0.42 * t)
            color = mix(PURPLE, MAGENTA, t)
            amp = 40 + 120 * math.sin(math.pi * t)
            pts = []
            for x in range(-20, W + 40, 16):
                u = x / W
                y = base + amp * math.sin(u * 7.5 + t * 2.2) * math.exp(-((u - 0.62) ** 2) * 3.2)
                pts.append((x, y))
            alpha = round((120 + 135 * math.sin(math.pi * t)) * a)
            d.line(pts, fill=(*color, alpha), width=max(2, round(4 * ws)), joint="curve")
    img.alpha_composite(neon(waves, 0.8))
    return vignette(grain(img), 120)


SET = {
    # package dir name: (display name, generator)
    "Horizon": ("Afterglow Horizon", horizon),
    "Aurora": ("Afterglow Aurora", aurora),
    "Nebula": ("Afterglow Nebula", nebula),
    "Embers": ("Afterglow Embers", embers),
    "Prism": ("Afterglow Prism", prism),
    "Ripple": ("Afterglow Ripple", ripple),
}


def write_package(key, name, img):
    pkg = WALLS / f"Afterglow-{key}"
    images = pkg / "contents/images"
    images.mkdir(parents=True, exist_ok=True)
    rgb = img.convert("RGB")
    rgb.save(images / "3840x2160.png", optimize=True)
    rgb.resize((2560, 1440), Image.LANCZOS).save(images / "2560x1440.png", optimize=True)
    rgb.resize((1920, 1080), Image.LANCZOS).save(images / "1920x1080.png", optimize=True)
    rgb.resize((400, 225), Image.LANCZOS).save(pkg / "contents/screenshot.png")
    meta = {"KPlugin": {"Authors": [{"Name": "Afterglow OS"}], "Id": f"Afterglow-{key}",
                        "License": "CC-BY-SA-4.0", "Name": name}}
    (pkg / "metadata.json").write_text(json.dumps(meta, indent=4) + "\n")


def main():
    keys = sys.argv[1:] or list(SET)
    for key in keys:
        name, fn = SET[key]
        write_package(key, name, fn())
        print("wrote", name)


if __name__ == "__main__":
    main()
