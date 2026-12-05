#!/usr/bin/env python3
"""Artwork for the Afterglow installer (Anaconda): sidebar, top bar and logos.

Cut from the Afterglow wallpaper so the installer looks like the desktop it installs.
Run inside the OS image (needs Pillow + ImageMagick + Inter):
    podman run --rm -v "$PWD":/src:Z -w /src localhost/afterglow:latest bash -c \
        'dnf5 -y -q install rsms-inter-fonts; python3 scripts/make-installer-art.py'
"""
import subprocess
from pathlib import Path

from PIL import Image, ImageDraw, ImageEnhance, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "installer/pixmaps"
WALL = ROOT / "system_files/usr/share/wallpapers/Afterglow/contents/images/3840x2160.png"
LOGO = ROOT / "system_files/usr/share/icons/hicolor/scalable/apps/afterglow-logo.svg"


def font(size, weight="Light"):
    for p in (f"/usr/share/fonts/rsms-inter-fonts/Inter-{weight}.otf",
              "/usr/share/fonts/rsms-inter-fonts/Inter-Regular.otf",
              "/usr/share/fonts/google-noto/NotoSans-Regular.ttf"):
        if Path(p).exists():
            return ImageFont.truetype(p, size)
    return ImageFont.load_default()


def logo(size):
    tmp = OUT / ".logo.png"
    subprocess.run(["magick", "-background", "none", "-density", "384", str(LOGO), "-resize", f"{size}x{size}", str(tmp)], check=True)
    im = Image.open(tmp).convert("RGBA")
    tmp.unlink()
    return im


def glow_behind(im, colour=(139, 92, 246), blur=18, pad=40):
    w, h = im.size
    out = Image.new("RGBA", (w + 2 * pad, h + 2 * pad), (0, 0, 0, 0))
    a = Image.new("L", out.size, 0)
    a.paste(im.getchannel("A"), (pad, pad))
    halo = Image.new("RGBA", out.size, colour + (255,))
    halo.putalpha(a.filter(ImageFilter.GaussianBlur(blur)).point(lambda v: int(v * 0.8)))
    out.alpha_composite(halo)
    out.alpha_composite(im, (pad, pad))
    return out


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    wall = Image.open(WALL).convert("RGBA")

    # Sidebar (406x767): a tall slice through the neon strokes, darkened a touch so text reads.
    W, H = wall.size
    crop_w = int(H * 406 / 767)
    x0 = int(W * 0.47)
    side = wall.crop((x0, 0, x0 + crop_w, H)).resize((406, 767), Image.LANCZOS)
    side = ImageEnhance.Brightness(side).enhance(0.85)
    side.convert("RGB").save(OUT / "sidebar-bg.png", optimize=True)

    # Sidebar logo: the mark with a glow, "AFTERGLOW OS" underneath.
    mark = glow_behind(logo(96), blur=16, pad=28)
    text = "AFTERGLOW OS"
    f = font(17, "Medium")
    tw = int(f.getlength(text)) + 4
    canvas = Image.new("RGBA", (max(mark.width, tw + 20), mark.height + 30), (0, 0, 0, 0))
    canvas.alpha_composite(mark, ((canvas.width - mark.width) // 2, 0))
    d = ImageDraw.Draw(canvas)
    # letter-spaced wordmark
    x = (canvas.width - (tw + len(text) * 2)) // 2
    for ch in text:
        d.text((x, mark.height - 8), ch, font=f, fill=(240, 236, 255, 235))
        x += f.getlength(ch) + 2
    canvas.save(OUT / "sidebar-logo.png", optimize=True)

    # Top bar (1040x132): a wide, dark strip of the wallpaper's glow.
    top = wall.crop((0, int(H * 0.78), W, int(H * 0.78) + int(W * 132 / 1040))).resize((1040, 132), Image.LANCZOS)
    top = ImageEnhance.Brightness(top).enhance(0.9)
    top.convert("RGB").save(OUT / "topbar-bg.png", optimize=True)

    # Small header logo (119x36)
    hdr = Image.new("RGBA", (150, 36), (0, 0, 0, 0))
    hdr.alpha_composite(logo(30), (0, 3))
    ImageDraw.Draw(hdr).text((38, 8), "Afterglow", font=font(17, "SemiBold"), fill=(255, 255, 255, 255))
    hdr.save(OUT / "anaconda_header.png", optimize=True)
    print(sorted(p.name for p in OUT.iterdir()))


if __name__ == "__main__":
    main()
