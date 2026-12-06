#!/usr/bin/env python3
"""Writes the release codename under an "AFTERGLOW OS" wordmark image, in place.

    brand-codename.py CODENAME FONT_PX image.png [image.png ...]

Used at image build time (build.d/15-codename.sh: startup splash and boot screen) and
by scripts/brand-iso.sh (installer sidebar). Needs Pillow (in the OS image).
The codename comes out in Afterglow violet, spaced like the wordmark: "BYZANTIUM".
"""
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

FONTS = [
    "/usr/share/fonts/rsms-inter-fonts/Inter-Medium.ttf",
    "/usr/share/fonts/rsms-inter-fonts/Inter-Regular.ttf",
    "/usr/share/fonts/dejavu-sans-fonts/DejaVuSans.ttf",
]
VIOLET = (167, 139, 250)   # #a78bfa


def font(px):
    for f in FONTS:
        if Path(f).is_file():
            return ImageFont.truetype(f, px)
    return ImageFont.load_default()


def add_codename(path, codename, px):
    img = Image.open(path).convert("RGBA")
    f = font(px)
    text = codename.upper()
    spacing = round(px * 0.45)            # letter spacing, like the wordmark
    widths = [f.getlength(c) for c in text]
    width = round(sum(widths) + spacing * (len(text) - 1))
    gap = round(px * 0.6)
    line_h = round(px * 1.3)
    w = max(img.width, width + 4)
    out = Image.new("RGBA", (w, img.height + gap + line_h), (0, 0, 0, 0))
    out.alpha_composite(img, ((w - img.width) // 2, 0))
    # match the wordmark's own opacity so the codename doesn't outshine it
    alpha = img.getchannel("A").getextrema()[1] or 255
    d = ImageDraw.Draw(out)
    x = (w - width) / 2
    y = img.height + gap
    for c, cw in zip(text, widths):
        d.text((x, y), c, font=f, fill=(*VIOLET, alpha))
        x += cw + spacing
    out.save(path)


def main():
    if len(sys.argv) < 4:
        sys.exit(__doc__)
    codename, px = sys.argv[1], int(sys.argv[2])
    for p in sys.argv[3:]:
        add_codename(p, codename, px)
        print(f"codename {codename} -> {p}")


if __name__ == "__main__":
    main()
