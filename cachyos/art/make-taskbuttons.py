#!/usr/bin/python3
"""Draws the app buttons on the taskbar (Plasma's widgets/tasks.svg): a light tile and a blue
line for the app in front, a short grey line under other open ones, amber when one wants attention.

    make-taskbuttons.py > ../overlay/usr/share/plasma/desktoptheme/halflight/widgets/tasks.svg
"""
C, M, R, IN = 20, 12, 6, 4      # corner and middle of the nine pieces, corner radius, room above and below
SIZE = 2 * C + M
LINE, GREY, AMBER = "#7fb2d9", "#a0abb7", "#e6a95c"
LONG = 5                        # how far the line of the app in front reaches past the middle
# prefix: (tile colour, tile opacity, line colour, line opacity)
STATES = {
    "normal": (None, 0, GREY, 1), "normal-hover": ("#ffffff", .09, GREY, 1),
    "minimized": (None, 0, GREY, .55), "minimized-hover": ("#ffffff", .09, GREY, .55),
    "focus": ("#ffffff", .11, LINE, 1), "focus-hover": ("#ffffff", .15, LINE, 1),
    "attention": (AMBER, .28, AMBER, 1), "attention-hover": (AMBER, .38, AMBER, 1),
    "hover": ("#ffffff", .09, None, 0),
}
ROWS, COLS = ("top", "", "bottom"), ("left", "", "right")


def piece(r, c, tile, opacity, line, strength):
    more = LONG if line in (LINE, AMBER) else 0
    w, h = (C, M, C)[c], (C, M, C)[r]
    out = f'<rect width="{w}" height="{h}" fill="#000" fill-opacity="0"/>'
    if tile:
        if r != 1 and c != 1:       # a rounded corner, drawn top left and turned into place
            sx, sy = (1, -1)[c == 2], (1, -1)[r == 2]
            shape = (f'<path transform="translate({C if sx < 0 else 0} {C if sy < 0 else 0}) scale({sx} {sy})" '
                     f'd="M{C} {C}H0V{IN + R}A{R} {R} 0 0 1 {R} {IN}H{C}Z"')
        else:
            shape = f'<rect y="{IN if r == 0 else 0}" width="{w}" height="{h if r == 1 else h - IN}"'
        out += f'{shape} fill="{tile}" fill-opacity="{opacity}"/>'
    if line and r == 2:
        y = C - IN - 4
        shape = {0: f"M{C} {y}v3h-{.5 + more}a1.5 1.5 0 0 1 0-3Z", 1: f"M0 {y}h{M}v3H0Z", 2: f"M0 {y}v3h{.5 + more}a1.5 1.5 0 0 0 0-3Z"}[c]
        out += f'<path d="{shape}" fill="{line}" fill-opacity="{strength}"/>'
    return out


body, top = [], 0
for prefix, look in STATES.items():
    for r, row in enumerate(ROWS):
        for c, col in enumerate(COLS):
            x, y = (0, C, C + M)[c], top + (0, C, C + M)[r]
            body.append(f'<g id="{prefix}-{row + col or "center"}" transform="translate({x} {y})">{piece(r, c, *look)}</g>')
    for i, side in enumerate(("top", "bottom", "left", "right")):
        body.append(f'<rect id="{prefix}-hint-{side}-margin" x="{SIZE + 10 + i * 10}" y="{top}" width="6" height="6" fill="#f0f"/>')
    top += SIZE + 10
print(f'<svg xmlns="http://www.w3.org/2000/svg" width="{SIZE + 60}" height="{top}">')
print("\n".join(body))
print("</svg>")
