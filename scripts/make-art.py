#!/usr/bin/env python3
"""Generate Afterglow OS wallpaper + theme previews. Needs Pillow only.

Run from the repo root (make art does this inside the OS image, which has Pillow):
    python3 scripts/make-art.py
"""
import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
WALL = ROOT / "system_files/usr/share/wallpapers/Afterglow/contents/images"
LNF = ROOT / "system_files/usr/share/plasma/look-and-feel/org.afterglow.desktop/contents/previews"

BG_TOP = (13, 15, 20)      # #0d0f14
BG_BOTTOM = (18, 14, 30)   # faint purple tint at the bottom
PURPLE = (139, 92, 246)    # #8b5cf6 accent
VIOLET = (167, 139, 250)   # #a78bfa lighter accent
MAGENTA = (192, 38, 211)   # #c026d3 secondary glow


def gradient(w, h):
    img = Image.new("RGB", (w, h))
    px = img.load()
    for y in range(h):
        t = y / (h - 1)
        row = tuple(round(a + (b - a) * t) for a, b in zip(BG_TOP, BG_BOTTOM))
        for x in range(w):
            px[x, y] = row
    return img


def glow(size, center, radius, color, alpha, blur):
    """A soft coloured blob, returned as an RGBA layer."""
    layer = Image.new("RGBA", size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    cx, cy = center
    d.ellipse((cx - radius, cy - radius, cx + radius, cy + radius), fill=(*color, alpha))
    return layer.filter(ImageFilter.GaussianBlur(blur))


def neon_lines(size, s):
    """Thin diagonal neon strokes with a blurred halo underneath."""
    w, h = size
    sharp = Image.new("RGBA", size, (0, 0, 0, 0))
    thick = Image.new("RGBA", size, (0, 0, 0, 0))  # wide, faint copy that becomes the glow
    d = ImageDraw.Draw(sharp)
    dt = ImageDraw.Draw(thick)
    angle = math.radians(-28)
    dx, dy = math.cos(angle), math.sin(angle)
    # (offset along the perpendicular, length, width, colour, alpha)
    strokes = [
        (0.62, 0.55, 6, PURPLE, 255),
        (0.66, 0.40, 3, VIOLET, 220),
        (0.71, 0.30, 2, MAGENTA, 200),
        (0.58, 0.22, 2, VIOLET, 160),
    ]
    for off, length, width, color, a in strokes:
        # line centre sits on a diagonal band through the lower-right of the screen
        cx, cy = w * off, h * (0.35 + off * 0.45)
        half = length * w / 2
        pts = (cx - dx * half, cy - dy * half, cx + dx * half, cy + dy * half)
        d.line(pts, fill=(*color, a), width=max(1, round(width * s)))
        dt.line(pts, fill=(*color, round(a * 0.55)), width=max(2, round(width * 7 * s)))
    halo = thick.filter(ImageFilter.GaussianBlur(14 * s))
    halo2 = thick.filter(ImageFilter.GaussianBlur(70 * s))
    core = sharp.filter(ImageFilter.GaussianBlur(2 * s))
    out = Image.new("RGBA", size, (0, 0, 0, 0))
    out.alpha_composite(halo2)
    out.alpha_composite(halo)
    out.alpha_composite(core)
    out.alpha_composite(sharp)
    # white-hot centre on the main stroke, like a real neon tube
    hot = Image.new("RGBA", size, (0, 0, 0, 0))
    off, length = strokes[0][0], strokes[0][1]
    cx, cy = w * off, h * (0.35 + off * 0.45)
    half = length * w / 2
    ImageDraw.Draw(hot).line(
        (cx - dx * half, cy - dy * half, cx + dx * half, cy + dy * half),
        fill=(235, 225, 255, 230), width=max(1, round(2 * s)),
    )
    out.alpha_composite(hot)
    return out


def wallpaper(w, h):
    s = w / 3840
    img = gradient(w, h).convert("RGBA")
    img.alpha_composite(glow((w, h), (w * 0.18, h * 0.95), 900 * s, PURPLE, 120, 380 * s))
    img.alpha_composite(glow((w, h), (w * 0.88, h * 0.08), 620 * s, MAGENTA, 60, 320 * s))
    img.alpha_composite(glow((w, h), (w * 0.62, h * 0.62), 520 * s, PURPLE, 55, 300 * s))
    img.alpha_composite(neon_lines((w, h), s))
    # very light film grain so the gradients don't band on 8-bit panels
    noise = Image.effect_noise((w, h), 6).convert("L").point(lambda v: max(0, v - 128) // 6)
    img.alpha_composite(Image.merge("RGBA", (noise, noise, noise, noise)))
    return img.convert("RGB")


def main():
    WALL.mkdir(parents=True, exist_ok=True)
    LNF.mkdir(parents=True, exist_ok=True)

    big = wallpaper(3840, 2160)
    big.save(WALL / "3840x2160.png", optimize=True)
    big.resize((2560, 1440), Image.LANCZOS).save(WALL / "2560x1440.png", optimize=True)
    big.resize((1920, 1080), Image.LANCZOS).save(WALL / "1920x1080.png", optimize=True)
    big.resize((400, 225), Image.LANCZOS).save(WALL.parent / "screenshot.png")

    # Look-and-feel previews shown in System Settings → Global Theme.
    big.resize((1920, 1080), Image.LANCZOS).save(LNF / "fullscreenpreview.jpg", quality=88)
    preview = big.resize((600, 338), Image.LANCZOS).convert("RGBA")
    bar = Image.new("RGBA", (600, 22), (13, 15, 20, 215))
    preview.alpha_composite(bar, (0, 338 - 22))
    d = ImageDraw.Draw(preview)
    for i in range(6):  # centered taskbar icons
        x = 250 + i * 18
        d.rounded_rectangle((x, 338 - 17, x + 12, 338 - 5), 3, fill=(*(PURPLE if i == 0 else VIOLET), 255 if i == 0 else 140))
    preview.convert("RGB").save(LNF / "preview.png")
    print("wrote wallpaper and previews")


if __name__ == "__main__":
    main()
