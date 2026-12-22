#!/usr/bin/python3
"""Pictures for the installer, from the Dusk wallpaper: make-art.py WALLPAPER LOGO FONT OUT"""
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

wallpaper, logo, font, out = sys.argv[1:5]
out = Path(out)
sky = Image.open(wallpaper).convert("RGB")
mark = Image.open(logo).convert("RGBA")

# Welcome page: the sunset with the name over it.
w, h = 1500, 760
pic = sky.resize((w, w * sky.height // sky.width), Image.LANCZOS)
pic = pic.crop((0, pic.height - h, w, pic.height))
m = mark.resize((132, 132), Image.LANCZOS)
face = ImageFont.truetype(font, 92)
draw = ImageDraw.Draw(pic)
text = "Halflight OS"
tw = draw.textlength(text, font=face)
x = int((w - tw - 132 - 36) / 2)
pic.paste(m, (x, 150), m)
draw.text((x + 168, 150 + 66), text, font=face, fill="#ffffff", anchor="lm")
pic.save(out / "welcome.png")

# Bottom of the step list: the horizon, fading into the plain bar.
strip = sky.resize((820, 820 * sky.height // sky.width), Image.LANCZOS)
strip = strip.crop((180, strip.height - 300, 640, strip.height)).convert("RGBA")
fade = Image.new("L", (1, strip.height))
for y in range(strip.height):
    fade.putpixel((0, y), min(255, int(y / 150 * 255)))
strip.putalpha(fade.resize(strip.size))
strip.save(out / "horizon.png")


# The arrow and tick for the style sheet, drawn large and scaled down so they are smooth.
for name, points, colour in (("arrow", [(12, 22), (32, 42), (52, 22)], "#a0abb7"),
                             ("tick", [(12, 33), (26, 47), (52, 18)], "#10202c")):
    big = Image.new("RGBA", (64, 64))
    ImageDraw.Draw(big).line(points, fill=colour, width=8, joint="curve")
    big.resize((16, 16), Image.LANCZOS).save(out / f"{name}.png")
