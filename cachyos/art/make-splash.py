#!/usr/bin/python3
"""Draws the pictures of the boot splash from logo.svg and the Dusk wallpaper:
make-splash.py THEME-FOLDER WALLPAPER.jpg      (needs rsvg-convert and Pillow)"""
import re
import subprocess
import sys
from pathlib import Path

from PIL import Image

out, wallpaper = Path(sys.argv[1]), sys.argv[2]
svg = (Path(__file__).parent / "logo.svg").read_text()


def draw(text, size, name):
    subprocess.run(["rsvg-convert", "-w", str(size), "-o", out / name], input=text.encode(), check=True)


def only(part):
    """The logo with just the pieces marked data-part=`part`."""
    return re.sub(r'<path [^>]*data-part="(?!%s")[^>]*/>\n?' % part, "", svg)


for size, end in ((192, ""), (400, "-large")):
    draw(svg, size, f"logo{end}.png")
    draw(only("light"), size, f"light{end}.png")
    draw(only("shade"), size, f"shade{end}.png")
field = ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 340 46"><rect x="1" y="1" width="338" height="44" rx="10" '
         'fill="#18232e" fill-opacity=".72" stroke="#7fb2d9" stroke-opacity=".55" stroke-width="1.5"/></svg>')
draw(field, 340, "field.png")
draw('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 16 16"><circle cx="8" cy="8" r="4.500" fill="#e6eaee"/></svg>', 16, "bullet.png")
Image.open(wallpaper).convert("RGB").resize((1920, 1080), Image.LANCZOS).save(out / "wallpaper.png", optimize=True)
