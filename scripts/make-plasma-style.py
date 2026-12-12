#!/usr/bin/env python3
"""Generate the "Afterglow" Plasma style (taskbar, popups, tooltips). Needs Pillow.

Plasma draws each surface from a 9-piece frame in an SVG: corners, edges and a centre
(stretched to size), a matching "mask-" frame that sets where KWin blurs the background,
and "shadow-" pieces drawn around the outside. Anything not provided here (buttons,
sliders, ...) falls back to Breeze, which already follows the Afterglow colour scheme.

Look: dark violet-tinted glass, generous rounded corners, a thin violet rim that glows
slightly, and a soft shadow with a hint of violet. Tweak the STYLE table and re-run.

A taskbar along the top of the screen (the Horizon bar) gets its own "north-" frame:
the same glass, with its bottom edge drawn as the horizon, a sunset line that runs
violet to magenta to an ember glow in the middle and back, with light rising off it.
Plasma picks "north-" pieces for top-edge panels and falls back to the plain ones.

The Ember Line (the default taskbar since 27.03.5, along the bottom) gets a "south-" frame:
the same horizon, flipped to the bar's top edge with its light falling into the bar, on
lighter frosted glass (more see-through where KWin can blur behind it). The taskbar's
apps ("widgets/tasks") light that line above them: ember over the app you're in, a soft
lilac over other open apps, amber when one wants attention.
"""
import base64
import gzip
import io
import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "system_files/usr/share/plasma/desktoptheme/afterglow"

GLASS = (16, 18, 27)          # base surface colour (matches the colour scheme's window bg)
VIOLET = (139, 92, 246)       # accent
# The horizon line along the bottom of the Horizon bar, left to right (offset, colour,
# opacity): the Afterglow logo's colours, brightest in the middle like a sun just set.
HORIZON = [(0.00, (139, 92, 246), 0.85), (0.30, (192, 38, 211), 0.95),
           (0.50, (249, 115, 22), 1.00), (0.70, (192, 38, 211), 0.95), (1.00, (139, 92, 246), 0.85)]
HORIZON_GLOW = [0.32, 0.20, 0.12, 0.07, 0.04, 0.02]   # light rising off the line, row by row

# How see-through the Ember Line's glass is, per variant (see VARIANTS): it's lighter than
# other surfaces so the wallpaper shows through, frosted by KWin's blur.
SOUTH_ALPHA = {"translucent": 0.58, "": 0.90, "opaque": 1.0}

# The taskbar apps' marks on the line: (colour, opacity) for each state, and the
# faint fill behind an app you point at or are in.
TASK_LINE = {"normal": ((196, 181, 253), 0.55), "focus": None, "hover": ((196, 181, 253), 0.55),
             "attention": ((251, 191, 36), 0.95), "minimized": ((196, 181, 253), 0.30)}
TASK_FILL = {"normal": 0.0, "focus": 0.08, "hover": 0.06, "attention": 0.05, "minimized": 0.0}
EMBER = [(0.0, (192, 38, 211), 1.0), (1.0, (249, 115, 22), 1.0)]

# per surface: corner radius, content margin, rim opacity, shadow size/offset/strength
STYLE = {
    "dialogs/background":       dict(radius=14, margin=8, rim=0.42, shadow=28, drop=6, dark=0.60, glow=0.16),
    "widgets/panel-background": dict(radius=14, margin=4, rim=0.38, shadow=22, drop=5, dark=0.55, glow=0.14),
    "widgets/tooltip":          dict(radius=10, margin=8, rim=0.32, shadow=18, drop=4, dark=0.50, glow=0.10),
}
# fill opacity per variant: translucent = blur available, base = compositing only, opaque = none
VARIANTS = {"translucent": 0.74, "": 0.93, "opaque": 1.0}

K = 0.5523  # bezier constant for a quarter circle
E = 8       # size of stretchable edge/centre pieces


def rgb(c):
    return "#%02x%02x%02x" % c


class Sheet:
    def __init__(self):
        self.parts, self.x = [], 0

    def slot(self, w, h):
        """Reserve a w*h area on the sheet; returns its origin."""
        ox = self.x
        self.x += w + 4
        return ox, 0

    def group(self, pid, w, h, body):
        ox, oy = self.slot(w, h)
        # transparent rect pins the element's bounds to exactly w*h
        self.parts.append(f'<g id="{pid}"><rect x="{ox}" y="{oy}" width="{w}" height="{h}" fill="#000" fill-opacity="0"/>'
                          + body(ox, oy) + "</g>")

    def rect(self, pid, w, h, fill="#ff00ff"):
        ox, oy = self.slot(w, h)
        self.parts.append(f'<rect id="{pid}" x="{ox}" y="{oy}" width="{w}" height="{h}" fill="{fill}"/>')

    def svg(self):
        return (f'<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" '
                f'width="{self.x}" height="512" viewBox="0 0 {self.x} 512">' + "".join(self.parts) + "</svg>")


def quarter(cx, cy, dx, dy, r):
    """Path pieces for a quarter circle around (cx,cy) bulging towards (dx,dy)."""
    p1 = (cx + dx * r, cy)
    p2 = (cx, cy + dy * r)
    c1 = (cx + dx * r, cy + dy * r * K)
    c2 = (cx + dx * r * K, cy + dy * r)
    return p1, c1, c2, p2


def arc(cx, cy, dx, dy, r, start):
    """SVG path segment for a quarter arc of radius r; start=True begins with M."""
    p1, c1, c2, p2 = quarter(cx, cy, dx, dy, r)
    head = f"M{p1[0]:.3f},{p1[1]:.3f} " if start else f"L{p1[0]:.3f},{p1[1]:.3f} "
    return head + f"C{c1[0]:.3f},{c1[1]:.3f} {c2[0]:.3f},{c2[1]:.3f} {p2[0]:.3f},{p2[1]:.3f}"


def ring(cx, cy, dx, dy, r_out, r_in):
    """Filled quarter ring between two radii (outer arc there, inner arc back)."""
    p1, c1, c2, p2 = quarter(cx, cy, dx, dy, r_in)
    back = f"L{p2[0]:.3f},{p2[1]:.3f} C{c2[0]:.3f},{c2[1]:.3f} {c1[0]:.3f},{c1[1]:.3f} {p1[0]:.3f},{p1[1]:.3f} Z"
    return arc(cx, cy, dx, dy, r_out, True) + " " + back


def horizon_gradient(gid):
    stops = "".join(f'<stop offset="{o}" stop-color="{rgb(c)}" stop-opacity="{a}"/>' for o, c, a in HORIZON)
    return f'<defs><linearGradient id="{gid}" x1="0" y1="0" x2="1" y2="0">{stops}</linearGradient></defs>'


def frame(sheet, prefix, R, fill, alpha, rim, highlight=True, horizon=False, horizon_top=False):
    # Everything here is filled, never stroked: Plasma sizes each piece from its bounding
    # box, and a stroke pokes half a pixel outside it. That made the pieces 1 px too big,
    # which shows up as seams along the edges and gaps next to the corners.
    corners = {"topleft": (-1, -1), "topright": (1, -1), "bottomleft": (-1, 1), "bottomright": (1, 1)}
    fa = f'fill="{rgb(fill)}" fill-opacity="{alpha:.3f}"'
    rim_fill = f'fill="{rgb(VIOLET)}" fill-opacity="{rim:.3f}"'
    hi_fill = 'fill="#ffffff" fill-opacity="0.07"'

    for name, (dx, dy) in corners.items():
        def body(ox, oy, dx=dx, dy=dy):
            cx = ox + (R if dx < 0 else 0)
            cy = oy + (R if dy < 0 else 0)
            out = f'<path {fa} d="M{cx},{cy} {arc(cx, cy, dx, dy, R, False)} Z"/>'
            if rim:
                out += f'<path {rim_fill} d="{ring(cx, cy, dx, dy, R, R - 1)}"/>'
                if highlight and dy < 0:
                    out += f'<path {hi_fill} d="{ring(cx, cy, dx, dy, R - 1, R - 2)}"/>'
            return out
        sheet.group(prefix + name, R, R, body)

    def edge(name, w, h, line):
        def body(ox, oy):
            out = f'<rect {fa} x="{ox}" y="{oy}" width="{w}" height="{h}"/>'
            if horizon_top and name == "top":
                # The Ember Line: the horizon along the top edge, light falling into the bar.
                gid = prefix.replace("-", "") + "horizon"
                out += horizon_gradient(gid)
                out += f'<rect fill="url(#{gid})" x="{ox}" y="{oy}" width="{w}" height="2"/>'
                for i, a in enumerate(HORIZON_GLOW):
                    out += f'<rect fill="url(#{gid})" fill-opacity="{a}" x="{ox}" y="{oy + 2 + i}" width="{w}" height="1"/>'
                return out
            if horizon and name == "bottom":
                # Plasma stretches this piece along the whole bar (hint-stretch-borders),
                # so the gradient runs from one end of the bar to the other.
                gid = prefix.replace("-", "") + "horizon"
                out += horizon_gradient(gid)
                y = oy + h - 2
                out += f'<rect fill="url(#{gid})" x="{ox}" y="{y}" width="{w}" height="2"/>'
                for i, a in enumerate(HORIZON_GLOW):
                    out += f'<rect fill="url(#{gid})" fill-opacity="{a}" x="{ox}" y="{y - 1 - i}" width="{w}" height="1"/>'
                return out
            if rim and line:
                x, y, lw, lh = line(ox, oy)
                out += f'<rect {rim_fill} x="{x}" y="{y}" width="{lw}" height="{lh}"/>'
                if highlight and name == "top":
                    out += f'<rect {hi_fill} x="{ox}" y="{oy + 1}" width="{w}" height="1"/>'
            return out
        sheet.group(prefix + name, w, h, body)

    edge("top", E, R, lambda ox, oy: (ox, oy, E, 1))
    edge("bottom", E, R, lambda ox, oy: (ox, oy + R - 1, E, 1))
    edge("left", R, E, lambda ox, oy: (ox, oy, 1, E))
    edge("right", R, E, lambda ox, oy: (ox + R - 1, oy, 1, E))
    edge("center", E, E, None)


def shadow_tiles(R, S, drop, dark, glow):
    """Raster a soft shadow around a rounded rect, cut out under the surface, sliced in 9."""
    inner = 64
    pad = S + 8
    W = inner + 2 * pad
    img = Image.new("RGBA", (W, W), (0, 0, 0, 0))

    def layer(colour, alpha, grow, blur, dy):
        m = Image.new("L", (W, W), 0)
        ImageDraw.Draw(m).rounded_rectangle(
            [pad - grow, pad - grow + dy, pad + inner + grow, pad + inner + grow + dy], radius=R + grow,
            fill=int(255 * alpha))
        m = m.filter(ImageFilter.GaussianBlur(blur))
        solid = Image.new("RGBA", (W, W), colour + (255,))
        solid.putalpha(m)
        return solid

    img = Image.alpha_composite(img, layer(VIOLET, glow, 2, S * 0.45, 0))      # faint violet halo
    img = Image.alpha_composite(img, layer((0, 0, 0), dark, 0, S * 0.33, drop))  # dark drop shadow
    # nothing under the surface itself (it may be see-through)
    hole = Image.new("L", (W, W), 255)
    ImageDraw.Draw(hole).rounded_rectangle([pad, pad, pad + inner, pad + inner], radius=R, fill=0)
    a = img.getchannel("A")
    img.putalpha(Image.composite(a, Image.new("L", (W, W), 0), hole))

    # crop to the shadow's reach: S outside the surface, plus R inside for the corners
    o = pad - S
    img = img.crop((o, o, W - o, W - o))
    T = S + R                     # corner tile size
    n = img.width
    mid = n // 2
    tiles = {
        "topleft": (0, 0, T, T), "topright": (n - T, 0, n, T),
        "bottomleft": (0, n - T, T, n), "bottomright": (n - T, n - T, n, n),
        "top": (mid - E // 2, 0, mid + E // 2, S), "bottom": (mid - E // 2, n - S, mid + E // 2, n),
        "left": (0, mid - E // 2, S, mid + E // 2), "right": (n - S, mid - E // 2, n, mid + E // 2),
    }
    return {k: img.crop(v) for k, v in tiles.items()}


def png_b64(im):
    buf = io.BytesIO()
    im.save(buf, "PNG", optimize=True)
    return base64.b64encode(buf.getvalue()).decode()


def build(element, variant, alpha):
    st = STYLE[element]
    R, S = st["radius"], st["shadow"]
    sheet = Sheet()
    # The taskbar also gets the Horizon bar's "north-" frame (for top-edge panels) and the
    # Ember Line's "south-" frame (for bottom-edge panels).
    prefixes = ["", "north-", "south-"] if element == "widgets/panel-background" else [""]
    for pre in prefixes:
        a = SOUTH_ALPHA[variant] if pre == "south-" else alpha
        frame(sheet, pre, R, GLASS, a, st["rim"], horizon=pre == "north-", horizon_top=pre == "south-")
        if a < 1:
            # blur region: same shape, fully opaque
            frame(sheet, "mask-" + pre, R, (0, 0, 0), 1.0, 0, highlight=False)
        for side in ("top", "bottom", "left", "right"):
            size = st["margin"]
            sheet.rect(f"{pre}hint-{side}-margin", size, size)
    # Stretch edges and centre instead of tiling them: tiled 8-px pieces show faint seams
    # (a striped "comb" along the rim). Plasma only stretches if these hints exist.
    sheet.rect("hint-stretch-borders", 1, 1)
    if alpha < 1:
        sheet.rect("mask-hint-stretch-borders", 1, 1)
    # shadow
    for name, im in shadow_tiles(R, S, st["drop"], st["dark"], st["glow"]).items():
        w, h = im.size
        sheet.group("shadow-" + name, w, h, lambda ox, oy, im=im, w=w, h=h:
                    f'<image x="{ox}" y="{oy}" width="{w}" height="{h}" xlink:href="data:image/png;base64,{png_b64(im)}"/>')
    # How far the shadow tiles sit outside the surface. Must be S on every side: the tiles
    # are cut S from the surface, and the drop (light from above) is already baked into
    # the image. Any other value shifts the cut-out and shadow shows through the corners.
    for side in ("top", "bottom", "left", "right"):
        sheet.rect(f"shadow-hint-{side}-margin", S, S)

    path = OUT / (variant + "/" if variant else "") / (element + ".svgz")
    path.parent.mkdir(parents=True, exist_ok=True)
    with open(path, "wb") as raw, gzip.GzipFile(fileobj=raw, mode="wb", mtime=0) as f:
        f.write(sheet.svg().encode())   # mtime=0: identical output on every run
    return path


def build_tasks():
    """The taskbar apps' backgrounds: a mark on the bar's line above each open app.

    On the Ember Line ("south-") the mark sits along the top edge, right on the horizon
    line; elsewhere along the bottom. Each state is a 9-piece frame whose top (or bottom)
    edge carries the mark, so it stretches with the app's width, short of the corners."""
    R, line = 6, 2
    sheet = Sheet()
    for pre, at_top in (("", False), ("south-", True)):
        for state, mark in TASK_LINE.items():
            p = pre + state
            fill = f'fill="#ffffff" fill-opacity="{TASK_FILL[state]}"'
            gid = (pre + state + "ember").replace("-", "")

            def paint(ox, oy, w, h, edge, gid=gid, mark=mark, fill=fill, state=state):
                out = f'<rect {fill} x="{ox}" y="{oy}" width="{w}" height="{h}"/>' if TASK_FILL[state] else ""
                if edge:
                    y = oy if at_top else oy + h - line
                    if mark is None:
                        stops = "".join(f'<stop offset="{o}" stop-color="{rgb(c)}" stop-opacity="{a}"/>' for o, c, a in EMBER)
                        out += f'<defs><linearGradient id="{gid}" x1="0" y1="0" x2="1" y2="0">{stops}</linearGradient></defs>'
                        out += f'<rect fill="url(#{gid})" x="{ox}" y="{y}" width="{w}" height="{line}"/>'
                    else:
                        out += f'<rect fill="{rgb(mark[0])}" fill-opacity="{mark[1]}" x="{ox}" y="{y}" width="{w}" height="{line}"/>'
                return out

            for corner, (dx, dy) in {"topleft": (-1, -1), "topright": (1, -1),
                                     "bottomleft": (-1, 1), "bottomright": (1, 1)}.items():
                def rounded(ox, oy, dx=dx, dy=dy, fill=fill, state=state):
                    if not TASK_FILL[state]:
                        return ""
                    cx, cy = ox + (R if dx < 0 else 0), oy + (R if dy < 0 else 0)
                    return f'<path {fill} d="M{cx},{cy} {arc(cx, cy, dx, dy, R, False)} Z"/>'
                sheet.group(p + "-" + corner, R, R, rounded)
            sheet.group(p + "-top", E, R, lambda ox, oy: paint(ox, oy, E, R, at_top))
            sheet.group(p + "-bottom", E, R, lambda ox, oy: paint(ox, oy, E, R, not at_top))
            sheet.group(p + "-left", R, E, lambda ox, oy: paint(ox, oy, R, E, False))
            sheet.group(p + "-right", R, E, lambda ox, oy: paint(ox, oy, R, E, False))
            sheet.group(p + "-center", E, E, lambda ox, oy: paint(ox, oy, E, E, False))
            for side in ("top", "bottom", "left", "right"):
                sheet.rect(f"{p}-hint-{side}-margin", 4, 4)
    sheet.rect("hint-stretch-borders", 1, 1)
    path = OUT / "widgets/tasks.svgz"
    with open(path, "wb") as raw, gzip.GzipFile(fileobj=raw, mode="wb", mtime=0) as f:
        f.write(sheet.svg().encode())
    return path


def main():
    for variant, alpha in VARIANTS.items():
        for element in STYLE:
            print(build(element, variant, alpha).relative_to(ROOT))
    print(build_tasks().relative_to(ROOT))

    (OUT / "metadata.json").write_text(json.dumps({
        "KPlugin": {
            "Authors": [{"Name": "Afterglow OS"}],
            "Category": "",
            "Description": "Dark violet glass with rounded corners and a soft glowing rim",
            "EnabledByDefault": True,
            "Id": "afterglow",
            "License": "GPL-2.0+",
            "Name": "Afterglow",
            "Version": "1.0",
        },
        "X-Plasma-API": "5.0",
    }, indent=4) + "\n")
    # Blur + contrast behind see-through surfaces; taskbar goes opaque when a window is maximised.
    (OUT / "plasmarc").write_text(
        "[ContrastEffect]\nenabled=true\ncontrast=0.35\nintensity=0.55\nsaturation=1.6\n\n"
        "[BlurBehindEffect]\nenabled=true\n\n"
        "[AdaptiveTransparency]\nenabled=true\n")
    print((OUT / "metadata.json").relative_to(ROOT))


if __name__ == "__main__":
    main()
