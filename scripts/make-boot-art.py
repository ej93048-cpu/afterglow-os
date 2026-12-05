#!/usr/bin/env python3
"""Generate the Afterglow boot splash (Plymouth) frames and the login splash images.

The boot splash is the Afterglow "A" on black with a violet glow that slowly brightens
and fades, like embers; "Afterglow OS" sits quietly near the bottom. Needs ImageMagick,
Pillow and the Inter font (installed on the fly below if missing):

    podman run --rm -v "$PWD":/src:Z -w /src localhost/afterglow:latest python3 scripts/make-boot-art.py
"""
import math
import subprocess
from pathlib import Path

from PIL import Image, ImageDraw, ImageEnhance, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent.parent
LOGO = ROOT / "system_files/usr/share/icons/hicolor/scalable/apps/afterglow-logo.svg"
PLY = ROOT / "system_files/usr/share/plymouth/themes/afterglow"
SPLASH = ROOT / "system_files/usr/share/plasma/look-and-feel/org.afterglow.desktop/contents/splash/images"
VIOLET = (139, 92, 246)
MAGENTA = (192, 38, 211)
FRAMES = 60          # one breath of the glow; Plymouth loops it
LOGO_PX = 136
CANVAS = 320


def render_logo(size):
    out = PLY / f".logo-{size}.png"
    subprocess.run(["magick", "-background", "none", "-density", "384", str(LOGO),
                    "-resize", f"{size}x{size}", str(out)], check=True)
    im = Image.open(out).convert("RGBA")
    out.unlink()
    return im


def halo(strength):
    """Soft violet-to-magenta glow behind the logo tile."""
    g = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    for colour, grow, blur, a in ((MAGENTA, 30, 34, 0.55), (VIOLET, 14, 20, 0.9)):
        m = Image.new("L", (CANVAS, CANVAS), 0)
        c = CANVAS // 2
        r = LOGO_PX // 2 + grow
        ImageDraw.Draw(m).rounded_rectangle([c - r, c - r, c + r, c + r], radius=34 + grow, fill=int(255 * a * strength))
        m = m.filter(ImageFilter.GaussianBlur(blur))
        layer = Image.new("RGBA", (CANVAS, CANVAS), colour + (255,))
        layer.putalpha(m)
        g = Image.alpha_composite(g, layer)
    return g


def font(size):
    for path in ("/usr/share/fonts/rsms-inter-fonts/Inter-Light.otf",
                 "/usr/share/fonts/rsms-inter-vf-fonts/InterVariable.ttf",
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
    ImageDraw.Draw(im).text((4, 2), text, font=f, fill=(235, 230, 255, int(255 * alpha)))
    im.save(path)


def main():
    PLY.mkdir(parents=True, exist_ok=True)
    SPLASH.mkdir(parents=True, exist_ok=True)
    for old in PLY.glob("throbber-*.png"):
        old.unlink()
    logo = render_logo(LOGO_PX)
    off = (CANVAS - LOGO_PX) // 2
    for i in range(FRAMES):
        breath = (1 - math.cos(2 * math.pi * i / FRAMES)) / 2      # 0 -> 1 -> 0
        frame = halo(0.2 + 0.8 * breath)
        lit = ImageEnhance.Brightness(logo).enhance(0.88 + 0.12 * breath)
        frame.alpha_composite(lit, (off, off))
        frame.save(PLY / f"throbber-{i + 1:04d}.png", optimize=True)
    # A still copy for the end of boot / static uses.
    Image.open(PLY / f"throbber-{FRAMES // 2:04d}.png").save(PLY / "logo.png")
    wordmark(PLY / "watermark.png", 18, 0.55)

    # Login splash: the glow and wordmark as separate layers, animated in QML.
    halo(1.0).save(SPLASH / "halo.png", optimize=True)
    logo2 = render_logo(LOGO_PX * 2)
    logo2.save(SPLASH / "logo.png", optimize=True)
    wordmark(SPLASH / "wordmark.png", 28, 0.85)
    print("plymouth:", len(list(PLY.glob("throbber-*.png"))), "frames; splash images:", sorted(p.name for p in SPLASH.iterdir()))


if __name__ == "__main__":
    main()
