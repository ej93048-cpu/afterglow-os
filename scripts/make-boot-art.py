#!/usr/bin/env python3
"""Generate the Afterglow boot splash (Plymouth) frames and the login splash images.

The boot splash is a sunrise on the Horizon: the Afterglow "A" sits just above a thin
sunset line (the same violet, magenta and orange line that runs under the Horizon
taskbar), with a warm glow behind it that slowly swells and settles, like a sun about
to rise. "Afterglow OS" sits quietly near the bottom. The sign-in splash (Splash.qml)
picks up the same picture and spreads the line out to the screen's edges as Plasma
starts, so boot, sign-in and the desktop read as one moment.

Needs Pillow, the Inter font and an SVG renderer (ImageMagick's `magick` or
`rsvg-convert`):

    podman run --rm -v "$PWD":/src:Z -w /src localhost/afterglow:latest python3 scripts/make-boot-art.py
"""
import math
import shutil
import subprocess
from pathlib import Path

from PIL import Image, ImageDraw, ImageEnhance, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent.parent
LOGO = ROOT / "system_files/usr/share/icons/hicolor/scalable/apps/afterglow-logo.svg"
PLY = ROOT / "system_files/usr/share/plymouth/themes/afterglow"
SPLASH = ROOT / "system_files/usr/share/plasma/look-and-feel/org.afterglow.desktop/contents/splash/images"
VIOLET = (139, 92, 246)
MAGENTA = (192, 38, 211)
EMBER = (249, 115, 22)
# The horizon line, left to right: the same stops as the Horizon taskbar's line
# (scripts/make-plasma-style.py), brightest in the middle like a sun just below it.
HORIZON = [(0.00, VIOLET, 0.85), (0.30, MAGENTA, 0.95), (0.50, EMBER, 1.00),
           (0.70, MAGENTA, 0.95), (1.00, VIOLET, 0.85)]
HORIZON_GLOW = [0.32, 0.20, 0.12, 0.07, 0.04, 0.02]   # light rising off the line, row by row

FRAMES = 60          # one slow swell of the sun's glow; Plymouth loops it
LOGO_PX = 112
W, H = 800, 340      # throbber canvas; Plymouth centres it on the screen
LINE_Y = 250         # where the horizon runs across the canvas
LOGO_GAP = 26        # between the logo's foot and the line


def render_logo(size):
    out = PLY / f".logo-{size}.png"
    if shutil.which("magick"):
        cmd = ["magick", "-background", "none", "-density", "384", str(LOGO), "-resize", f"{size}x{size}", str(out)]
    else:
        cmd = ["rsvg-convert", "-w", str(size), "-h", str(size), "-o", str(out), str(LOGO)]
    subprocess.run(cmd, check=True)
    im = Image.open(out).convert("RGBA")
    out.unlink()
    return im


def mix(a, b, t):
    return tuple(round(x + (y - x) * t) for x, y in zip(a, b))


def horizon_colour(x):
    """(rgb, alpha) of the horizon gradient at 0..1 across."""
    for (o1, c1, a1), (o2, c2, a2) in zip(HORIZON, HORIZON[1:]):
        if o1 <= x <= o2:
            t = (x - o1) / (o2 - o1)
            return mix(c1, c2, t), a1 + (a2 - a1) * t
    return HORIZON[-1][1], HORIZON[-1][2]


def horizon(width, height, line_y, fade, core=1.0):
    """The sunset line with its glow rising off it. `fade` (0..0.5) is how much of each
    end fades into the dark; `core` brightens the warm middle (the sun under the line)."""
    im = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    px = im.load()
    for x in range(width):
        t = x / (width - 1)
        rgb, a = horizon_colour(t)
        # Fade both ends out, so on a black screen the line seems to run on forever.
        edge = min(t, 1 - t)
        a *= min(1.0, edge / fade) ** 1.6 if fade > 0 else 1.0
        a *= 0.8 + 0.4 * core * math.exp(-((t - 0.5) / 0.12) ** 2) * 2
        a = min(1.0, a)
        for dy in (0, 1):
            px[x, line_y + dy] = rgb + (round(255 * a),)
        for i, g in enumerate(HORIZON_GLOW):
            px[x, line_y - 1 - i] = rgb + (round(255 * a * g),)
    return im


def sun(width, height, cx, line_y, strength):
    """Warm light behind the logo, rising from where the sun sits under the line.
    Only the sky gets it (a faint reflection spills below the line)."""
    g = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    # (Sized so the blurred light fades out well inside the canvas: no visible edges.)
    for colour, rx, ry, blur, a in ((MAGENTA, 170, 95, 45, 0.5), (EMBER, 100, 55, 30, 0.6), (VIOLET, 230, 70, 50, 0.3)):
        m = Image.new("L", (width, height), 0)
        ImageDraw.Draw(m).ellipse([cx - rx, line_y - ry, cx + rx, line_y + ry], fill=int(255 * a * strength))
        m = m.filter(ImageFilter.GaussianBlur(blur))
        layer = Image.new("RGBA", (width, height), colour + (255,))
        layer.putalpha(m)
        g = Image.alpha_composite(g, layer)
    # Keep the light in the sky: below the line only a faint reflection shows, fading
    # out within a few dozen pixels.
    mask = Image.new("L", (width, height), 255)
    d = ImageDraw.Draw(mask)
    for y in range(line_y + 1, height):
        d.line([(0, y), (width, y)], fill=round(60 * max(0.0, 1 - (y - line_y) / 60)))
    alpha = Image.composite(g.getchannel("A"), Image.new("L", (width, height), 0), mask)
    g.putalpha(alpha)
    return g


def save(im, path):
    """Plymouth's frames go into the initramfs, so keep them small. The splash is drawn
    on black, so flatten each frame onto black and keep 256 well-chosen colours with
    dithering (no banding on these soft gradients), with pure black left transparent so
    the titles shown while updating still draw cleanly. About a fifth of the size."""
    flat = Image.new("RGB", im.size, (0, 0, 0))
    flat.paste(im, mask=im.getchannel("A"))
    q = flat.quantize(255, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.FLOYDSTEINBERG)
    pal = q.getpalette()[:255 * 3] + [0, 0, 0]
    # Map every pure-black pixel onto palette entry 255 and make that one transparent.
    q.putpalette(pal)
    black = Image.eval(flat.convert("L"), lambda v: 255 if v == 0 else 0)
    q.paste(255, mask=black)
    q.save(path, optimize=True, transparency=255)


def font(size):
    for path in ("/usr/share/fonts/rsms-inter-fonts/Inter-Light.otf",
                 "/usr/share/fonts/rsms-inter-vf-fonts/InterVariable.ttf",
                 "/usr/share/fonts/opentype/inter/Inter-Light.otf",
                 "/usr/share/fonts/google-noto/NotoSans-Light.ttf",
                 "/usr/share/fonts/google-noto-vf/NotoSans[wght].ttf"):
        if Path(path).exists():
            return ImageFont.truetype(path, size)
    return ImageFont.load_default()


def wordmark(path, size, alpha):
    text = "A F T E R G L O W   O S"
    f = font(size)
    w = int(f.getlength(text)) + 8
    im = Image.new("RGBA", (w, size + 12), (0, 0, 0, 0))
    ImageDraw.Draw(im).text((4, 2), text, font=f, fill=(255, 237, 225, int(255 * alpha)))
    im.save(path)


def main():
    PLY.mkdir(parents=True, exist_ok=True)
    SPLASH.mkdir(parents=True, exist_ok=True)
    for old in PLY.glob("throbber-*.png"):
        old.unlink()
    logo = render_logo(LOGO_PX)
    lx, ly = (W - LOGO_PX) // 2, LINE_Y - LOGO_GAP - LOGO_PX
    for i in range(FRAMES):
        breath = (1 - math.cos(2 * math.pi * i / FRAMES)) / 2      # 0 -> 1 -> 0
        frame = sun(W, H, W // 2, LINE_Y, 0.35 + 0.65 * breath)
        frame.alpha_composite(horizon(W, H, LINE_Y, 0.42, core=0.6 + 0.4 * breath))
        lit = ImageEnhance.Brightness(logo).enhance(0.88 + 0.12 * breath)
        frame.alpha_composite(lit, (lx, ly))
        save(frame, PLY / f"throbber-{i + 1:04d}.png")
    # A still copy for the end of boot / static uses.
    Image.open(PLY / f"throbber-{FRAMES // 2:04d}.png").save(PLY / "logo.png")
    wordmark(PLY / "watermark.png", 18, 0.55)

    # Sign-in splash: the sun's glow and the logo as separate layers, animated in QML,
    # which also draws the horizon line itself so it can reach the screen's edges.
    sun(W, H, W // 2, LINE_Y, 1.0).save(SPLASH / "halo.png", optimize=True)
    logo2 = render_logo(LOGO_PX * 2)
    logo2.save(SPLASH / "logo.png", optimize=True)
    wordmark(SPLASH / "wordmark.png", 28, 0.85)
    print("plymouth:", len(list(PLY.glob("throbber-*.png"))), "frames; splash images:", sorted(p.name for p in SPLASH.iterdir()))


if __name__ == "__main__":
    main()
