#!/usr/bin/env python3
"""Draws the placeholder "vector" art set for Enormegg.

Run from anywhere:  python3 tools/make_art.py
Writes PNGs into art/vector/. Dev-only tool (needs Pillow); the game never runs it.

Style: flat shapes, soft rounded edges, one deep-plum outline colour, and a single
shared PALETTE so every piece looks good together. Shapes are drawn at a larger size
and scaled down so the edges come out smooth.

The hollow, hollow_front and egg sizes are matched to art/layout.json.
"""
import math
import random
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "art" / "vector"

PALETTE = {
    "outline": (61, 44, 74),
    "sky_top": (164, 214, 236),
    "sky_bottom": (228, 243, 236),
    "sun": (247, 212, 107),
    "cloud": (255, 255, 255),
    "hill_far": (184, 220, 195),
    "hill": (156, 201, 166),
    "tree": (111, 174, 115),
    "trunk": (164, 120, 98),
    "lawn": (125, 186, 110),
    "lawn_dark": (94, 158, 90),
    "hollow": (88, 140, 82),
    "hollow_deep": (70, 116, 68),
    "egg": (255, 245, 224),
    "egg_shade": (242, 222, 192),
    "egg_speckle": (226, 196, 156),
    "white": (255, 255, 255),
    "coral": (242, 140, 122),
    "butter": (247, 212, 107),
    "lilac": (185, 163, 227),
    "water": (140, 196, 240),
    "heat": (255, 200, 160),
    "dust": (232, 216, 190),
    # building materials
    "teal": (118, 196, 190),
    "teal_light": (168, 222, 214),
    "coral_light": (250, 186, 168),
    "lilac_dark": (150, 124, 204),
    "straw": (240, 204, 112),
    "straw_dark": (212, 168, 76),
    "wood": (220, 172, 124),
    "wood_dark": (182, 132, 94),
    "rope": (226, 190, 146),
    "stone": (184, 182, 196),
    "stone_light": (214, 212, 224),
    "lantern_glass": (255, 226, 140),
    "cream": (252, 240, 222),
    "cream_dark": (238, 218, 190),
}

LABEL_FONT = "/System/Library/Fonts/Supplemental/Arial Rounded Bold.ttf"

random.seed(7)  # same picture every run


class Pic:
    """An RGBA canvas drawn at `ss` times the final size."""

    def __init__(self, w, h, ss=4, bg=(0, 0, 0, 0)):
        self.w, self.h, self.ss = w, h, ss
        self.img = Image.new("RGBA", (w * ss, h * ss), bg)
        self.draw = ImageDraw.Draw(self.img)

    def P(self, pts):
        return [(x * self.ss, y * self.ss) for x, y in pts]

    def line(self, pts, color, width, closed=False):
        p = self.P(pts)
        if closed:
            p = p + [p[0], p[1]]
        w = max(1, round(width * self.ss))
        self.draw.line(p, fill=color, width=w, joint="curve")
        r = w / 2
        for x, y in (p[0], p[-1]):
            self.draw.ellipse((x - r, y - r, x + r, y + r), fill=color)

    def shape(self, pts, fill, width=8, outline=True):
        self.draw.polygon(self.P(pts), fill=fill)
        if outline and width:
            self.line(pts, PALETTE["outline"], width, closed=True)

    def circle(self, cx, cy, r, fill, width=8, outline=True):
        s = self.ss
        if outline and width:
            o = r + width / 2
            self.draw.ellipse(((cx - o) * s, (cy - o) * s, (cx + o) * s, (cy + o) * s),
                              fill=PALETTE["outline"])
            r = r - width / 2
        self.draw.ellipse(((cx - r) * s, (cy - r) * s, (cx + r) * s, (cy + r) * s), fill=fill)

    def blob(self, circles, fill, width=8):
        """Union of circles with one shared outline (clouds, bushes, tree crowns)."""
        s = self.ss
        for cx, cy, r in circles:
            o = r + width / 2
            self.draw.ellipse(((cx - o) * s, (cy - o) * s, (cx + o) * s, (cy + o) * s),
                              fill=PALETTE["outline"])
        for cx, cy, r in circles:
            i = r - width / 2
            self.draw.ellipse(((cx - i) * s, (cy - i) * s, (cx + i) * s, (cy + i) * s), fill=fill)

    def rrect(self, x0, y0, x1, y1, r, fill, width=8, outline=True):
        s = self.ss
        if outline and width:
            o = width / 2
            self.draw.rounded_rectangle(((x0 - o) * s, (y0 - o) * s, (x1 + o) * s, (y1 + o) * s),
                                        radius=(r + o) * s, fill=PALETTE["outline"])
            x0, y0, x1, y1, r = x0 + o, y0 + o, x1 - o, y1 - o, max(0, r - o)
        self.draw.rounded_rectangle((x0 * s, y0 * s, x1 * s, y1 * s), radius=r * s, fill=fill)

    def label(self, text, cx, cy, max_w, max_h):
        """The material's name, plum with a white edge, shrunk to fit max_w x max_h."""
        size = max_h
        while True:
            try:
                font = ImageFont.truetype(LABEL_FONT, round(size * self.ss))
            except OSError:
                font = ImageFont.load_default(round(size * self.ss))
            if font.getlength(text) <= max_w * self.ss or size <= 10:
                break
            size -= 2
        self.draw.text((cx * self.ss, cy * self.ss), text, font=font, anchor="mm",
                       fill=PALETTE["outline"], stroke_width=round(size * 0.13 * self.ss),
                       stroke_fill=PALETTE["white"])

    def save(self, name, rgb=False):
        out = self.img.resize((self.w, self.h), Image.LANCZOS)
        if rgb:
            out = out.convert("RGB")
        OUT.mkdir(parents=True, exist_ok=True)
        out.save(OUT / name)
        print("wrote", OUT / name)


def ellipse_pts(cx, cy, rx, ry, a0=0.0, a1=2 * math.pi, n=160, rot=0.0):
    pts = []
    for i in range(n + 1):
        a = a0 + (a1 - a0) * i / n
        x, y = math.cos(a) * rx, math.sin(a) * ry
        pts.append((cx + x * math.cos(rot) - y * math.sin(rot),
                    cy + x * math.sin(rot) + y * math.cos(rot)))
    return pts


def mix(a, b, t):
    return tuple(round(a[i] + (b[i] - a[i]) * t) for i in range(3))


# ---------------------------------------------------------------- background

BG_W, BG_H = 2732, 1536  # wider than 4:3 so it covers wide screens; safe area is the middle 2048
SAFE_X0 = (BG_W - 2048) / 2  # background x of the 2048 screen's left edge


def lawn_y(x):
    return 905 + 22 * math.sin(x * 0.0023 + 0.8)


def flower(p, x, y, petal):
    p.line([(x, y + 6), (x + 4, y + 60)], PALETTE["lawn_dark"], 6)
    for k in range(5):
        a = -math.pi / 2 + k * 2 * math.pi / 5
        p.circle(x + math.cos(a) * 17, y + math.sin(a) * 17, 14, petal, width=4)
    p.circle(x, y, 10, PALETTE["butter"] if petal != PALETTE["butter"] else PALETTE["white"], width=4)


def tuft(p, x, y, s=1.0):
    c = PALETTE["lawn_dark"]
    p.line([(x - 12 * s, y), (x - 18 * s, y - 26 * s)], c, 5)
    p.line([(x, y), (x, y - 34 * s)], c, 5)
    p.line([(x + 12 * s, y), (x + 19 * s, y - 24 * s)], c, 5)


def background():
    p = Pic(BG_W, BG_H, ss=2)
    ss = p.ss
    # sky: gentle vertical blend
    for y in range(BG_H * ss):
        t = min(1.0, y / (BG_H * ss * 0.6))
        p.draw.line([(0, y), (BG_W * ss, y)], fill=mix(PALETTE["sky_top"], PALETTE["sky_bottom"], t))

    # (the sun and moon are separate pieces now: sun.png, moon.png, moved by the game)

    def cloud(cx, cy, s):
        p.blob([(cx - 95 * s, cy + 10 * s, 48 * s), (cx - 35 * s, cy - 28 * s, 68 * s),
                (cx + 45 * s, cy - 12 * s, 60 * s), (cx + 110 * s, cy + 12 * s, 42 * s),
                (cx, cy + 18 * s, 50 * s)], PALETTE["cloud"], width=7)

    cloud(560, 250, 1.0)
    cloud(1320, 215, 0.75)
    cloud(2530, 420, 0.6)

    far = [(x, 640 - 80 * math.sin(x * 0.0019 + 0.4) - 35 * math.sin(x * 0.0051 + 2.0))
           for x in range(-40, BG_W + 41, 8)]
    p.shape(far + [(BG_W + 40, BG_H + 40), (-40, BG_H + 40)], PALETTE["hill_far"], width=7)

    def near_y(x):
        return 770 - 60 * math.sin(x * 0.0026 + 2.4) - 25 * math.sin(x * 0.006)

    near = [(x, near_y(x)) for x in range(-40, BG_W + 41, 8)]
    p.shape(near + [(BG_W + 40, BG_H + 40), (-40, BG_H + 40)], PALETTE["hill"], width=7)

    for tx, r in ((380, 62), (520, 46), (2250, 58), (2400, 44)):
        ty = near_y(tx) + 12
        p.shape([(tx - 10, ty), (tx - 10, ty - r * 1.6), (tx + 10, ty - r * 1.6), (tx + 10, ty)],
                PALETTE["trunk"], width=6)
        p.blob([(tx, ty - r * 1.9, r), (tx - r * 0.55, ty - r * 1.55, r * 0.7),
                (tx + r * 0.55, ty - r * 1.6, r * 0.7)], PALETTE["tree"], width=7)

    for bx in (300, 2440):
        by = lawn_y(bx) + 10
        p.blob([(bx - 90, by - 30, 60), (bx - 20, by - 70, 80), (bx + 70, by - 40, 66),
                (bx + 130, by - 10, 46)], PALETTE["lawn_dark"], width=7)

    lawn = [(x, lawn_y(x)) for x in range(-40, BG_W + 41, 8)]
    p.shape(lawn + [(BG_W + 40, BG_H + 40), (-40, BG_H + 40)], PALETTE["lawn"], width=8)

    # keep the area around the egg and its hollow clean
    def clear(x, y):
        return not (SAFE_X0 + 560 < x < SAFE_X0 + 1490 and y > 960)

    for _ in range(60):
        x = random.uniform(40, BG_W - 40)
        y = random.uniform(lawn_y(x) + 50, BG_H - 30)
        if clear(x, y):
            tuft(p, x, y, random.uniform(0.7, 1.1))

    flowers = [(420, 1060, "coral"), (560, 1160, "lilac"), (250, 1250, "butter"),
               (700, 990, "butter"), (820, 1110, "coral"), (480, 1390, "lilac"),
               (1960, 1050, "butter"), (2120, 1170, "coral"), (2330, 1020, "lilac"),
               (2500, 1180, "butter"), (1880, 1260, "lilac"), (2260, 1360, "coral")]
    for x, y, c in flowers:
        if clear(x, y):
            flower(p, x, y, PALETTE[c])

    p.save("background.png", rgb=True)


# ---------------------------------------------------------------- hollow

def hollow():
    p = Pic(800, 190)
    p.shape(ellipse_pts(400, 95, 380, 85), PALETTE["hollow"], width=8)
    p.shape(ellipse_pts(400, 108, 300, 56), PALETTE["hollow_deep"], outline=False)
    p.save("hollow.png")


def hollow_front():
    """Front lip of grass, drawn in front of the egg so it sits inside the hollow.

    Placed at world (1024, 1175), 820x150, so the hollow's centre (1024, 1128) is at (410, 28).
    """
    p = Pic(820, 150)
    cx, cy, rx, ry = 410, 28, 384, 40
    arc = ellipse_pts(cx, cy, rx, ry, 0, math.pi, n=120)  # lower half, right to left
    p.shape(arc + [(cx - rx, 150), (cx + rx, 150)], PALETTE["lawn"], outline=False)
    p.line(arc, PALETTE["outline"], 8)
    for t in (0.18, 0.33, 0.62, 0.8):
        a = math.pi * t
        tuft(p, cx + math.cos(a) * rx, cy + math.sin(a) * ry + 10, 0.8)
    p.save("hollow_front.png")


# ---------------------------------------------------------------- egg

EGG_W, EGG_H, EGG_MARGIN = 960, 1280, 24


def egg_pts(cx, top, bottom, halfw, k=0.17, n=240, dx=0.0, dy=0.0, shrink=1.0):
    raw = []
    for i in range(n):
        t = 2 * math.pi * i / n
        y = -math.cos(t)                     # -1 top, 1 bottom
        x = math.sin(t) * (1 + k * y)        # wider near the bottom, narrower on top
        raw.append((x, y))
    mx = max(abs(x) for x, _ in raw)
    cy, hh = (top + bottom) / 2, (bottom - top) / 2
    return [(cx + dx + x / mx * halfw * shrink, cy + dy + y * hh * shrink) for x, y in raw]


EGG_KINDS = {
    # suffix: (base, shade, speckle, speckle shape)
    "": (PALETTE["egg"], PALETTE["egg_shade"], PALETTE["egg_speckle"], "speckle"),
    "puddle": ((222, 240, 252), (190, 218, 240), (124, 180, 222), "drop"),
    "ember": ((255, 230, 204), (248, 198, 164), (236, 132, 98), "speckle"),
}


def egg(suffix=""):
    base, shade, speckle, shape = EGG_KINDS[suffix]
    rnd_state = random.getstate()
    random.seed(7)  # same spots for every kind
    p = Pic(EGG_W, EGG_H)
    cx, top, bottom = EGG_W / 2, EGG_MARGIN, EGG_H - EGG_MARGIN
    halfw = EGG_W / 2 - EGG_MARGIN
    outline = egg_pts(cx, top, bottom, halfw)

    # colour layer, later cut to the egg's shape
    layer = Pic(EGG_W, EGG_H, bg=shade + (255,))
    layer.shape(egg_pts(cx, top, bottom, halfw, dx=-34, dy=-44, shrink=0.96), base, outline=False)
    for _ in range(16):
        sx = random.uniform(cx - halfw * 0.7, cx + halfw * 0.75)
        sy = random.uniform(top + 260, bottom - 140)
        r = random.uniform(9, 24)
        rot = random.uniform(0, math.pi)
        if shape == "drop":
            layer.shape([(sx, sy - r * 2.0)] + ellipse_pts(sx, sy, r, r, -0.25 * math.pi, 1.25 * math.pi, n=24), speckle, outline=False)
        else:
            layer.shape(ellipse_pts(sx, sy, r * 1.25, r, rot=rot), speckle, outline=False)
    layer.shape(ellipse_pts(cx - halfw * 0.42, top + 320, 52, 120, rot=0.42), PALETTE["white"], outline=False)
    layer.circle(cx - halfw * 0.2, top + 175, 22, PALETTE["white"], outline=False)

    mask = Pic(EGG_W, EGG_H)
    mask.shape(outline, (255, 255, 255, 255), outline=False)
    layer.img.putalpha(mask.img.split()[3])
    p.img.alpha_composite(layer.img)
    p.line(outline, PALETTE["outline"], 13, closed=True)
    p.save("egg.png" if suffix == "" else "egg_%s.png" % suffix)
    random.setstate(rnd_state)


# ---------------------------------------------------------------- small pieces

def drop():
    p = Pic(64, 96)
    cx, cy, r, tip = 32, 64, 24, (32, 8)
    a = math.degrees(math.acos(r / (cy - tip[1])))
    arc = ellipse_pts(cx, cy, r, r, math.radians(-90 + a), math.radians(270 - a), n=60)
    p.shape([tip] + arc, PALETTE["water"], width=5)
    p.shape(ellipse_pts(24, 62, 6, 10, rot=0.3), PALETTE["white"], outline=False)
    p.save("drop.png")


def heat_line():
    """A wavy outlined squiggle that rises off the egg when it's too hot."""
    p = Pic(80, 170)
    pts = [(40 + 16 * math.sin(y / 140 * 2 * math.pi * 1.25), y) for y in range(14, 157, 3)]
    p.line(pts, PALETTE["outline"], 18)
    p.line(pts, PALETTE["heat"], 10)
    p.save("heat_line.png")


def dust():
    """A small puff of dust that drifts off the egg when it's too dry."""
    p = Pic(120, 90)
    p.blob([(38, 56, 24), (66, 40, 28), (92, 58, 20), (62, 64, 20)], PALETTE["dust"], width=5)
    p.save("dust.png")


def frost():
    """Tileable grey pattern: soft cloudy base plus white six-pointed crystals.
    The shader uses it for the frost's uneven edge and its sparkle."""
    size = 512
    grid = Image.new("L", (16, 16))
    grid.putdata([random.randint(90, 170) for _ in range(256)])
    tiled = Image.new("L", (48, 48))
    for i in range(3):
        for j in range(3):
            tiled.paste(grid, (i * 16, j * 16))
    base = tiled.resize((size * 3, size * 3), Image.BICUBIC).crop((size, size, size * 2, size * 2))
    d = ImageDraw.Draw(base)
    for _ in range(46):
        x, y = random.uniform(0, size), random.uniform(0, size)
        length = random.uniform(8, 26)
        rot = random.uniform(0, math.pi)
        for ox in (-size, 0, size):
            for oy in (-size, 0, size):
                for k in range(6):
                    a = rot + k * math.pi / 3
                    d.line([(x + ox, y + oy),
                            (x + ox + math.cos(a) * length, y + oy + math.sin(a) * length)],
                           fill=255, width=2)
    OUT.mkdir(parents=True, exist_ok=True)
    base.convert("RGB").save(OUT / "frost.png")
    print("wrote", OUT / "frost.png")


# ---------------------------------------------------------------- building materials
#
# Each material has a compact <id>.png (tray icon, and what you drag) and, where the
# shape needs to change, <id>_<slot kind>.png for how it looks in that kind of slot.
# The game falls back to <id>.png when a variant is missing.

M = 14  # margin around every piece so outlines aren't cut off


def tarp(w, h, scallops=4, bulge=0.1):
    p = Pic(w, h)
    x0, x1, y0, y1 = M, w - M, M, h - M - 10
    top = [(x0 + (x1 - x0) * i / 60, y0 + h * bulge * (1 - math.sin(math.pi * i / 60))) for i in range(61)]
    bottom, pegs = [], []
    sag = min(40, (x1 - x0) / scallops * 0.18)
    for k in range(scallops, 0, -1):
        xa, xb = x0 + (x1 - x0) * k / scallops, x0 + (x1 - x0) * (k - 1) / scallops
        pegs.append((xa, y1))
        for i in range(21):
            f = i / 20
            bottom.append((xa + (xb - xa) * f, y1 - sag * math.sin(math.pi * f)))
    pegs.append((x0, y1))
    p.shape(top + bottom, PALETTE["teal"], width=8)
    for k in range(1, scallops):  # soft fold lines
        x = x0 + (x1 - x0) * k / scallops
        p.line([(x, y0 + h * bulge * 0.6 + 16), (x, y1 - sag - 10)], PALETTE["teal_light"], 7)
    for x, y in pegs:
        p.circle(x, y, 10, PALETTE["white"], width=5)
    return p


def canopy(p, cx, hb, rx, ry, panels):
    """An umbrella's scalloped dome, its bottom edge at height hb."""
    dome = ellipse_pts(cx, hb, rx, ry, math.pi, 2 * math.pi, n=120)
    scal = []
    for k in range(panels, 0, -1):
        xa, xb = cx - rx + 2 * rx * k / panels, cx - rx + 2 * rx * (k - 1) / panels
        for i in range(17):
            f = i / 16
            scal.append((xa + (xb - xa) * f, hb - ry * 0.12 * math.sin(math.pi * f)))
    p.shape(dome + scal, PALETTE["coral"], width=8)
    for k in range(1, panels):
        x = cx - rx + 2 * rx * k / panels
        p.line([(cx, hb - ry + 6), (x, hb - ry * 0.1)], PALETTE["coral_light"], 7)
    p.circle(cx, hb - ry - 4, 12, PALETTE["butter"], width=5)


def wood_line(p, pts, width):
    p.line(pts, PALETTE["outline"], width + 8)
    p.line(pts, PALETTE["wood"], width)


def umbrella(w, h, panels=6):
    """The tray icon: a hand umbrella with a hooked handle."""
    p = Pic(w, h)
    cx, hb = w / 2, h * 0.6
    rx, ry = w / 2 - M - 4, hb - M - 18
    # handle first, so the canopy overlaps it
    hook_r = min(w, h) * 0.07
    shaft_end = h - M - hook_r * 2
    wood_line(p, [(cx, hb - 10), (cx, shaft_end)], 8)
    wood_line(p, ellipse_pts(cx - hook_r, shaft_end, hook_r, hook_r, 0, math.pi, n=30), 8)
    canopy(p, cx, hb, rx, ry, panels)
    return p


def garden_umbrella(w, h, pole_x, hb, ry, panels=6):
    """The umbrella as a roof: a big canopy over the middle, hanging from an arm on a
    pole that stands in the ground beside the egg (layout.json "art_box" matches w x h)."""
    p = Pic(w, h)
    cx, rx = w / 2, w / 2 - M - 6
    top, bend = M + 26, 60
    arm = [(pole_x, h - M - 30)]
    arm += [(pole_x, top + bend)]
    arm += ellipse_pts(pole_x + bend, top + bend, bend, bend, math.pi, 1.5 * math.pi, n=20)
    arm += ellipse_pts(cx - bend * 0.7, top + bend * 0.7, bend * 0.7, bend * 0.7, 1.5 * math.pi, 2 * math.pi, n=20)
    arm += [(cx, hb - ry - 10)]
    wood_line(p, arm, 16)
    # a weighted foot so it clearly stands up by itself
    p.rrect(pole_x - 70, h - M - 40, pole_x + 70, h - M, 14, PALETTE["wood_dark"])
    canopy(p, cx, hb, rx, ry, panels)
    p.label("umbrella", cx, hb - ry * 0.42, rx * 0.8, 70)
    return p


def rope_tie(w, h, corner_dx, peg_dx):
    """The rope as a roof tie: two guy lines from the roof's lower corners down to pegs
    in the ground, like a tent. Matches the "roof_tie" slot box in layout.json: the
    corners are corner_dx from the middle at the top, the pegs peg_dx out at the bottom."""
    p = Pic(w, h)
    cx = w / 2
    ground = h - M - 6
    for side in (-1, 1):
        a = (cx + side * corner_dx, M + 10)
        b = (cx + side * peg_dx, ground - 34)
        c = ((a[0] + b[0]) / 2 + side * 30, (a[1] + b[1]) / 2 + 30)  # a little sag
        pts = [((1 - t) ** 2 * a[0] + 2 * (1 - t) * t * c[0] + t * t * b[0],
                (1 - t) ** 2 * a[1] + 2 * (1 - t) * t * c[1] + t * t * b[1]) for t in (i / 60 for i in range(61))]
        p.line(pts, PALETTE["outline"], 22)
        p.line(pts, PALETTE["rope"], 13)
        for i in range(3, 58, 4):  # twist marks
            (x0, y0), (x1, y1) = pts[i], pts[i + 1]
            dx, dy = x1 - x0, y1 - y0
            n = math.hypot(dx, dy) or 1
            nx, ny = -dy / n * 5, dx / n * 5
            p.line([(x0 + nx, y0 + ny), (x1 - nx, y1 - ny)], PALETTE["wood_dark"], 3)
        # knot loop at the roof corner
        p.circle(a[0], a[1], 15, PALETTE["rope"], width=7)
        p.circle(a[0], a[1], 5, PALETTE["outline"], outline=False)
        # wooden peg in the ground
        px = b[0]
        p.shape([(px - 16, ground - 44), (px + 16, ground - 44), (px + 6, ground), (px - 6, ground)],
                PALETTE["wood"], width=6)
        p.rrect(px - 22, ground - 54, px + 22, ground - 38, 6, PALETTE["wood_dark"], width=6)
    return p


def blanket(w, h):
    p = Pic(w, h)
    x0, y0, x1, y1 = M, M, w - M, h - M
    r = min(w, h) * 0.14
    p.rrect(x0, y0, x1, y1, r, PALETTE["lilac"])
    # two stripes along the long side
    long_x = (x1 - x0) >= (y1 - y0)
    for t in (0.3, 0.7):
        if long_x:
            y = y0 + (y1 - y0) * t
            p.line([(x0 + 10, y), (x1 - 10, y)], PALETTE["lilac_dark"], max(6, (y1 - y0) * 0.07))
        else:
            x = x0 + (x1 - x0) * t
            p.line([(x, y0 + 10), (x, y1 - 10)], PALETTE["lilac_dark"], max(6, (x1 - x0) * 0.07))
    # stitched edge
    inset, dash = 18, 18
    path = [(x0 + inset, y0 + inset), (x1 - inset, y0 + inset), (x1 - inset, y1 - inset),
            (x0 + inset, y1 - inset), (x0 + inset, y0 + inset)]
    for (ax, ay), (bx, by) in zip(path, path[1:]):
        n = int(math.hypot(bx - ax, by - ay) // (dash * 2))
        for i in range(n):
            f0, f1 = (2 * i) / (2 * n), (2 * i + 1) / (2 * n)
            p.line([(ax + (bx - ax) * f0, ay + (by - ay) * f0), (ax + (bx - ax) * f1, ay + (by - ay) * f1)],
                   PALETTE["white"], 4)
    return p


def cushion(w, h):
    p = Pic(w, h)
    x0, y0, x1, y1 = M + 8, M + 8, w - M - 8, h - M - 8
    bx, by = (x1 - x0) * 0.04, (y1 - y0) * 0.1
    pts = []
    for i in range(30):
        f = i / 30
        pts.append((x0 + (x1 - x0) * f, y0 - by * math.sin(math.pi * f) + 6))
    for i in range(30):
        f = i / 30
        pts.append((x1 + bx * math.sin(math.pi * f) - 6, y0 + (y1 - y0) * f))
    for i in range(30):
        f = i / 30
        pts.append((x1 - (x1 - x0) * f, y1 + by * math.sin(math.pi * f) - 6))
    for i in range(30):
        f = i / 30
        pts.append((x0 - bx * math.sin(math.pi * f) + 6, y1 - (y1 - y0) * f))
    p.shape(pts, PALETTE["butter"], width=8)
    cx, cy = w / 2, h / 2
    for sx, sy in ((x0, y0), (x1, y0), (x1, y1), (x0, y1)):
        p.line([(sx + (cx - sx) * 0.1, sy + (cy - sy) * 0.1), (sx + (cx - sx) * 0.22, sy + (cy - sy) * 0.22)],
               PALETTE["straw_dark"], 5)
    if w > h * 2:  # long bolster: buttons at the ends, clear of the name
        for bx_ in (x0 + (x1 - x0) * 0.1, x1 - (x1 - x0) * 0.1):
            p.circle(bx_, cy, min(w, h) * 0.08, PALETTE["coral"], width=4)
    else:
        p.circle(cx, cy + min(w, h) * 0.22, min(w, h) * 0.05, PALETTE["coral"], width=4)
    return p


def straw(w, h, ties=2):
    p = Pic(w, h)
    x0, y0, x1, y1 = M, M, w - M, h - M
    r = min(w, h) * 0.3
    p.rrect(x0, y0, x1, y1, r, PALETTE["straw"])
    long_x = (x1 - x0) >= (y1 - y0)
    rnd = random.Random(w * 7 + h)
    for _ in range(int(max(w, h) / 9)):
        if long_x:
            y = rnd.uniform(y0 + 16, y1 - 16)
            a = rnd.uniform(x0 + r * 0.6, x1 - r * 0.6 - 40)
            b = min(a + rnd.uniform(40, 120), x1 - r * 0.6)
            p.line([(a, y), (b, y + rnd.uniform(-4, 4))], PALETTE["straw_dark"], 4)
        else:
            x = rnd.uniform(x0 + 16, x1 - 16)
            a = rnd.uniform(y0 + r * 0.6, y1 - r * 0.6 - 40)
            b = min(a + rnd.uniform(40, 120), y1 - r * 0.6)
            p.line([(x, a), (x + rnd.uniform(-4, 4), b)], PALETTE["straw_dark"], 4)
    for k in range(1, ties + 1):
        t = k / (ties + 1)
        if long_x:
            x = x0 + (x1 - x0) * t
            p.shape([(x - 14, y0 - 2), (x + 14, y0 - 2), (x + 14, y1 + 2), (x - 14, y1 + 2)], PALETTE["rope"], width=6)
        else:
            y = y0 + (y1 - y0) * t
            p.shape([(x0 - 2, y - 14), (x1 + 2, y - 14), (x1 + 2, y + 14), (x0 - 2, y + 14)], PALETTE["rope"], width=6)
    return p


def crate(w, h):
    p = Pic(w, h)
    x0, y0, x1, y1 = M, M, w - M, h - M
    p.rrect(x0, y0, x1, y1, 10, PALETTE["wood"])
    f = min(w, h) * 0.12  # frame width
    planks = max(2, round((y1 - y0) / 90))
    for k in range(1, planks):
        y = y0 + (y1 - y0) * k / planks
        p.line([(x0 + f, y), (x1 - f, y)], PALETTE["wood_dark"], 6)
    for xa, xb in ((x0, x0 + f), (x1 - f, x1)):
        p.shape([(xa, y0), (xb, y0), (xb, y1), (xa, y1)], PALETTE["wood_dark"], width=6)
    for ya, yb in ((y0, y0 + f), (y1 - f, y1)):
        p.shape([(x0, ya), (x1, ya), (x1, yb), (x0, yb)], PALETTE["wood_dark"], width=6)
    for x, y in ((x0 + f / 2, y0 + f / 2), (x1 - f / 2, y0 + f / 2), (x0 + f / 2, y1 - f / 2), (x1 - f / 2, y1 - f / 2)):
        p.circle(x, y, 6, PALETTE["outline"], outline=False)
    return p


def crate_box(p, x0, y0, x1, y1):
    """One wooden crate seen from the front: solid planks inside a frame, a nail per corner."""
    p.rrect(x0, y0, x1, y1, 8, PALETTE["wood"])
    f = min(x1 - x0, y1 - y0) * 0.12
    planks = max(2, round((y1 - y0) / 60))
    for k in range(1, planks):
        y = y0 + (y1 - y0) * k / planks
        p.line([(x0 + f, y), (x1 - f, y)], PALETTE["wood_dark"], 5)
    for xa, xb in ((x0, x0 + f), (x1 - f, x1)):
        p.shape([(xa, y0), (xb, y0), (xb, y1), (xa, y1)], PALETTE["wood_dark"], width=6)
    for ya, yb in ((y0, y0 + f), (y1 - f, y1)):
        p.shape([(x0, ya), (x1, ya), (x1, yb), (x0, yb)], PALETTE["wood_dark"], width=6)
    for x, y in ((x0 + f / 2, y0 + f / 2), (x1 - f / 2, y0 + f / 2), (x0 + f / 2, y1 - f / 2), (x1 - f / 2, y1 - f / 2)):
        p.circle(x, y, 5, PALETTE["outline"], outline=False)


def crate_stack(w, h, n=3):
    """A wall of crates piled on top of each other, each a little off-line."""
    p = Pic(w, h)
    x0, y0, x1, y1 = M, M, w - M, h - M
    bh = (y1 - y0) / n
    shifts = [0, 10, -8, 6]
    for k in range(n):  # bottom first, so the upper boxes overlap the lower outlines
        top = y1 - bh * (k + 1)
        inset = 6 * k
        dx = shifts[k % len(shifts)]
        crate_box(p, x0 + inset + dx, top + 4, x1 - inset + dx - (2 if k else 0), y1 - bh * k)
    return p


def bale_stack(w, h, n=3):
    """A wall of straw bales piled up, each tied twice with string."""
    p = Pic(w, h)
    x0, y0, x1, y1 = M, M, w - M, h - M
    bh = (y1 - y0) / n
    rnd = random.Random(w * 3 + h)
    for k in range(n):
        top, bot = y1 - bh * (k + 1) + 4, y1 - bh * k
        dx = [0, -8, 7][k % 3]
        a, b = x0 + dx + 4 * k, x1 + dx - 4 * k
        p.rrect(a, top, b, bot, 26, PALETTE["straw"])
        for _ in range(int((b - a) * (bot - top) / 900)):
            yy = rnd.uniform(top + 14, bot - 14)
            s0 = rnd.uniform(a + 18, b - 60)
            p.line([(s0, yy), (min(s0 + rnd.uniform(30, 80), b - 18), yy + rnd.uniform(-3, 3))], PALETTE["straw_dark"], 4)
        for t in (0.3, 0.7):
            x = a + (b - a) * t
            p.shape([(x - 9, top - 2), (x + 9, top - 2), (x + 9, bot + 2), (x - 9, bot + 2)], PALETTE["rope"], width=5)
    return p


def draped(w, h, fill, fold, stitch=False):
    """A sheet hung over a stick pushed into the ground, falling to both sides like a
    little tent. Its two bottom corners lie flat on the grass, where the stones go."""
    p = Pic(w, h)
    cx = w / 2
    top, ground = 46, h - M - 18
    stick_top = M + 4
    wood_line(p, [(cx, stick_top + 10), (cx, top + 30)], 16)
    p.circle(cx, stick_top + 10, 13, PALETTE["wood_dark"], width=6)
    half = w / 2 - M - 6
    left, right = [], []
    for i in range(41):  # bell curve: narrow at the stick, wide at the ground
        f = i / 40
        y = top + (ground - 34 - top) * f
        x = 26 + (half - 30) * (f ** 1.6)
        left.append((cx - x, y))
        right.append((cx + x, y))
    hem = []
    folds = 4
    for i in range(61):  # wavy bottom edge between the flat corners
        f = i / 60
        x = cx + half - 2 * half * f
        wave = 10 * math.sin(f * math.pi * folds) ** 2
        hem.append((x, ground - wave))
    corner_r = [(cx + half, ground - 34), (cx + half + 6, ground - 6), (cx + half, ground)]
    corner_l = [(cx - half, ground), (cx - half - 6, ground - 6), (cx - half, ground - 34)]
    cap = ellipse_pts(cx, top, 26, 22, math.pi, 2 * math.pi, n=20)  # rounded over the stick
    outline = cap + right + corner_r[1:] + hem + corner_l[1:] + left[::-1]
    p.shape(outline, fill, width=8)
    for k in range(1, folds):  # folds from the stick down to the dips in the hem
        f = k / folds
        p.line([(cx + (f - 0.5) * 30, top + 30), (cx - half + 2 * half * f, ground - 14)], fold, 7)
    if stitch:
        for x, y in ((cx - half + 34, ground - 14), (cx + half - 34, ground - 14)):
            p.circle(x, y, 6, PALETTE["white"], width=4)
    return p



def sun():
    """The sun: a round butter disc with short soft rays."""
    p = Pic(240, 240)
    c = 120
    for k in range(10):
        a = 2 * math.pi * k / 10
        p.line([(c + math.cos(a) * 84, c + math.sin(a) * 84), (c + math.cos(a) * 104, c + math.sin(a) * 104)],
               PALETTE["outline"], 20)
        p.line([(c + math.cos(a) * 84, c + math.sin(a) * 84), (c + math.cos(a) * 104, c + math.sin(a) * 104)],
               PALETTE["butter"], 11)
    p.circle(c, c, 70, PALETTE["sun"], width=8)
    p.circle(c - 24, c - 26, 16, (255, 236, 170), outline=False)
    p.save("sun.png")


def moon():
    """A crescent moon, cream with the plum outline."""
    p = Pic(200, 200)
    outer = ellipse_pts(100, 100, 82, 82, n=120)
    p.shape(outer, PALETTE["cream"], width=8)
    # bite out the inside to leave a crescent: paint the hole clear, then outline its edge
    s = p.ss
    p.draw.ellipse(((136 - 70) * s, (78 - 70) * s, (136 + 70) * s, (78 + 70) * s), fill=(0, 0, 0, 0))
    inner = [(x, y) for x, y in ellipse_pts(136, 78, 70, 70, n=160) if math.hypot(x - 100, y - 100) <= 84]
    p.line(inner, PALETTE["outline"], 8)
    p.circle(62, 128, 8, PALETTE["cream_dark"], outline=False)
    p.circle(48, 96, 5, PALETTE["cream_dark"], outline=False)
    p.save("moon.png")


def rope(w, h):
    p = Pic(w, h)
    cx, cy = w / 2 - 8, h / 2 + 4
    rx, ry = w / 2 - M - 22, h / 2 - M - 14
    tail = [(cx + rx * 0.6, cy + ry * 0.7), (cx + rx + 6, cy + ry * 0.9), (w - M - 6, h - M - 6)]
    p.line(tail, PALETTE["outline"], 24)
    p.line(tail, PALETTE["rope"], 14)
    for k in range(4):
        s = 1 - k * 0.22
        ring = ellipse_pts(cx, cy, rx * s, ry * s, n=90)
        p.line(ring, PALETTE["outline"], 24, closed=True)
        p.line(ring, PALETTE["rope"], 14, closed=True)
    return p


def stone(w, h):
    p = Pic(w, h)
    cx, cy = w / 2, h / 2 + 6
    rx, ry = w / 2 - M - 6, h / 2 - M - 4
    pts = []
    for i in range(120):
        a = 2 * math.pi * i / 120
        k = 1 + 0.06 * math.sin(3 * a + 0.5) + 0.04 * math.sin(5 * a + 1.3)
        y = math.sin(a) * ry * k
        pts.append((cx + math.cos(a) * rx * k, cy + (y * 0.8 if y > 0 else y)))
    p.shape(pts, PALETTE["stone"], width=8)
    p.shape(ellipse_pts(cx - rx * 0.35, cy - ry * 0.4, rx * 0.25, ry * 0.18, rot=-0.3), PALETTE["stone_light"], outline=False)
    return p


def lantern(w, h):
    p = Pic(w, h)
    cx = w / 2
    bw, top, bot = w * 0.36, h * 0.3, h - M - 22
    handle = ellipse_pts(cx, top - 26, bw * 0.55, h * 0.16, math.pi, 2 * math.pi, n=40)
    p.line(handle, PALETTE["outline"], 12)
    p.rrect(cx - bw * 0.75, top + 6, cx + bw * 0.75, bot - 4, 18, PALETTE["lantern_glass"])
    p.shape(ellipse_pts(cx, (top + bot) / 2, bw * 0.32, (bot - top) * 0.22), PALETTE["white"], outline=False)
    for x in (cx - bw * 0.3, cx + bw * 0.3):
        p.line([(x, top + 14), (x, bot - 12)], PALETTE["lilac_dark"], 6)
    p.shape([(cx - bw * 0.95, top + 14), (cx - bw * 0.55, top - 30), (cx + bw * 0.55, top - 30),
             (cx + bw * 0.95, top + 14)], PALETTE["lilac_dark"], width=8)
    p.rrect(cx - bw, bot - 12, cx + bw, bot + 14, 8, PALETTE["lilac_dark"])
    return p


def labelled(p, text, name):
    """Puts the name in the middle of the piece and saves it."""
    p.label(text, p.w / 2, p.h / 2, p.w * 0.72, min(70, p.h * 0.32))
    p.save(name)


def materials():
    labelled(tarp(400, 300, scallops=2, bulge=0.12), "tarp", "tarp.png")
    labelled(tarp(1060, 280, scallops=4, bulge=0.12), "tarp", "tarp_roof.png")
    labelled(draped(340, 700, PALETTE["teal"], PALETTE["teal_light"]), "tarp", "tarp_wall.png")

    labelled(umbrella(400, 320, panels=4), "umbrella", "umbrella.png")
    # roof box art_box is 1160x1000 from y 215 to 1215; pole at x 720, canopy edge at y 528
    garden_umbrella(1160, 1000, pole_x=720 - (1024 - 580), hb=528 - 215, ry=190).save("umbrella_roof.png")

    labelled(blanket(380, 280), "blanket", "blanket.png")
    labelled(blanket(820, 130), "blanket", "blanket_bedding.png")
    labelled(draped(340, 700, PALETTE["lilac"], PALETTE["lilac_dark"], stitch=True), "blanket", "blanket_wall.png")
    labelled(blanket(1060, 230), "blanket", "blanket_roof.png")

    labelled(cushion(360, 260), "cushion", "cushion.png")
    labelled(cushion(680, 130), "cushion", "cushion_bedding.png")

    labelled(straw(380, 260, ties=2), "straw", "straw.png")
    labelled(straw(860, 130, ties=3), "straw", "straw_bedding.png")
    labelled(bale_stack(250, 700), "straw", "straw_wall.png")
    labelled(straw(1060, 240, ties=4), "straw", "straw_roof.png")

    labelled(crate(340, 300), "crate", "crate.png")
    labelled(crate_stack(250, 700), "crate", "crate_wall.png")

    labelled(rope(320, 240), "rope", "rope.png")
    # roof_tie box is 1600x770, x 224-1824, y 508-1278; roof corners at x 470/1578, y 532
    rope_tie(1600, 770, corner_dx=554, peg_dx=754).save("rope_tie.png")
    labelled(stone(300, 220), "stone", "stone.png")
    labelled(lantern(220, 330), "lantern", "lantern.png")


# ---------------------------------------------------------------- tray and helpers

def rain_streak():
    """One falling raindrop streak; the game slants it with the wind."""
    p = Pic(16, 100)
    p.line([(8, 8), (8, 92)], PALETTE["white"] + (200,), 7)
    p.line([(8, 30), (8, 92)], PALETTE["water"] + (255,), 5)
    p.save("rain_streak.png")


def wind_line():
    """A curly gust line that blows across the garden from the left."""
    p = Pic(320, 90)
    pts = [(14 + x, 64 - 10 * math.sin(x / 300 * math.pi * 1.4)) for x in range(0, 227, 4)]
    ex, ey = pts[-1]
    r0 = 26
    for i in range(1, 41):  # curl up and back over itself, getting smaller
        a = math.pi / 2 - 1.7 * math.pi * i / 40
        r = r0 * (1 - 0.35 * i / 40)
        pts.append((ex + r * math.cos(a), ey - r0 + r * math.sin(a) + (r0 - r)))
    p.line(pts, PALETTE["outline"], 13)
    p.line(pts, PALETTE["white"], 6)
    p.save("wind_line.png")


def sparkle():
    """A four-point star for the success sparkles."""
    p = Pic(100, 100)
    pts = []
    for i in range(8):
        a = -math.pi / 2 + i * math.pi / 4
        r = 44 if i % 2 == 0 else 14
        pts.append((50 + math.cos(a) * r, 50 + math.sin(a) * r))
    p.shape(pts, PALETTE["butter"], width=6)
    p.circle(44, 44, 5, PALETTE["white"], outline=False)
    p.save("sparkle.png")


def reset_button():
    """The hidden reset: a quiet round button with a circular arrow, and a ring that
    fills while it is held down."""
    p = Pic(120, 120)
    p.circle(60, 60, 50, PALETTE["cream"], width=6)
    arc = ellipse_pts(60, 60, 26, 26, math.radians(-60), math.radians(230), n=60)
    p.line(arc, PALETTE["outline"], 9)
    ex, ey = arc[-1]
    a = math.radians(230)
    tx, ty = -math.sin(a), math.cos(a)   # direction the arc is heading
    nx, ny = math.cos(a), math.sin(a)
    p.shape([(ex + tx * 18, ey + ty * 18), (ex + nx * 14 - tx * 4, ey + ny * 14 - ty * 4),
             (ex - nx * 14 - tx * 4, ey - ny * 14 - ty * 4)], PALETTE["outline"], width=4)
    p.save("reset.png")

    ring = Pic(140, 140)
    ring.draw.ellipse((8 * ring.ss, 8 * ring.ss, 132 * ring.ss, 132 * ring.ss), outline=PALETTE["butter"],
                      width=14 * ring.ss)
    ring.save("reset_ring.png")


def tray():
    p = Pic(2000, 200)
    p.rrect(10, 10, 1990, 230, 60, PALETTE["cream"])
    p.line([(70, 40), (1930, 40)], PALETTE["white"], 8)
    p.save("tray.png")


def badge():
    p = Pic(64, 64)
    p.circle(32, 32, 26, PALETTE["white"], width=5)
    p.save("badge.png")


def slot_glow():
    """Nine-patch glow for a slot you can drop into. White, tinted in the game."""
    size, inset, r = 160, 26, 30
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    glow = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    ImageDraw.Draw(glow).rounded_rectangle((inset, inset, size - inset, size - inset), radius=r,
                                           outline=(255, 255, 255, 200), width=16)
    img.alpha_composite(glow.filter(ImageFilter.GaussianBlur(9)))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle((inset, inset, size - inset, size - inset), radius=r,
                        fill=(255, 255, 255, 60), outline=(255, 255, 255, 255), width=7)
    OUT.mkdir(parents=True, exist_ok=True)
    img.save(OUT / "slot_glow.png")
    print("wrote", OUT / "slot_glow.png")


# ---------------------------------------------------------------- hatching

def zigzag(teeth=7, amp=46, split=0.47):
    """The crack line across the egg canvas (left to right), split = fraction of the
    egg's height from the top."""
    top, bottom = EGG_MARGIN, EGG_H - EGG_MARGIN
    y = top + (bottom - top) * split
    pts = []
    for i in range(teeth * 2 + 1):
        x = -20 + (EGG_W + 40) * i / (teeth * 2)
        pts.append((x, y + (amp if i % 2 else -amp) * (1 if i not in (0, teeth * 2) else 0.3)))
    return pts


def egg_mask(grow=0.0):
    cx, top, bottom = EGG_W / 2, EGG_MARGIN, EGG_H - EGG_MARGIN
    halfw = EGG_W / 2 - EGG_MARGIN
    m = Pic(EGG_W, EGG_H)
    m.shape(egg_pts(cx, top - grow, bottom + grow, halfw + grow), (255, 255, 255, 255), outline=False)
    return m.img.split()[3]


def hatch_pieces(suffix=""):
    """Splits egg.png along a zigzag into egg_top.png and egg_bottom.png (same canvas as
    the egg, so they line up with it), and draws crack_1..3.png, the cracks that spread
    across the shell before it opens. Run after egg()."""
    tail = "" if suffix == "" else "_" + suffix
    egg_img = Image.open(OUT / ("egg%s.png" % tail)).convert("RGBA").resize((EGG_W * 4, EGG_H * 4), Image.LANCZOS)
    zz = zigzag()
    inside = egg_mask(grow=8)
    for name, region in (("egg_top.png", [(-40, -40), (EGG_W + 40, -40)] + zz[::-1]),
                         ("egg_bottom.png", zz + [(EGG_W + 40, EGG_H + 40), (-40, EGG_H + 40)])):
        p = Pic(EGG_W, EGG_H)
        cut = Pic(EGG_W, EGG_H)
        cut.shape(region if name == "egg_bottom.png" else [(-40, -40), (EGG_W + 40, -40)] + zz[::-1],
                  (255, 255, 255, 255), outline=False)
        piece = Image.new("RGBA", egg_img.size, (0, 0, 0, 0))
        piece.paste(egg_img, (0, 0), cut.img.split()[3])
        p.img.alpha_composite(piece)
        edge = Pic(EGG_W, EGG_H)
        edge.line(zz, PALETTE["outline"], 13)
        a = edge.img.split()[3]
        edge.img.putalpha(Image.composite(a, Image.new("L", a.size, 0), inside))
        p.img.alpha_composite(edge.img)
        p.save(name.replace(".png", tail + ".png"))
    if suffix != "":
        return  # the cracks are the same for every kind
    # cracks: each file adds more of the zigzag, with little branches
    n = len(zz)
    spans = [(5, 9), (2, 12), (0, n)]
    branches = [[(6, -1, 40)], [(3, 1, 36), (10, -1, 34)], []]
    inner = egg_mask(grow=-10)
    for k, ((a0, a1), br) in enumerate(zip(spans, branches), start=1):
        p = Pic(EGG_W, EGG_H)
        seg = zz[a0:a1]
        p.line(seg, PALETTE["outline"], 11)
        for idx, side, length in br:
            x, y = zz[idx]
            p.line([(x, y), (x + 18, y + side * length), (x + 6, y + side * length * 1.7)], PALETTE["outline"], 8)
        a = p.img.split()[3]
        p.img.putalpha(Image.composite(a, Image.new("L", a.size, 0), inner))
        p.save(f"crack_{k}.png")


HATCH_W, HATCH_H = 520, 540


def _leaf(p, bx, by, ang, ln, col, wid=24):
    tx, ty = bx + math.sin(ang) * ln, by - math.cos(ang) * ln
    nx, ny = math.cos(ang) * wid, math.sin(ang) * wid
    leaf = [(bx - nx * 0.6, by - ny * 0.6)]
    for i in range(1, 20):
        t = i / 20
        w = math.sin(math.pi * t) * (1 - 0.35 * t)
        leaf.append((bx + (tx - bx) * t - nx * w, by + (ty - by) * t - ny * w))
    leaf.append((tx, ty))
    for i in range(19, 0, -1):
        t = i / 20
        w = math.sin(math.pi * t) * (1 - 0.35 * t)
        leaf.append((bx + (tx - bx) * t + nx * w, by + (ty - by) * t + ny * w))
    leaf.append((bx + nx * 0.6, by + ny * 0.6))
    p.shape(leaf, col, width=8)


BABY = dict(cx=HATCH_W / 2, cy=300, r=188)


def _baby_puffs():
    cx, cy, r = BABY["cx"], BABY["cy"], BABY["r"]
    puffs = [(cx, cy, r - 12)]
    for i in range(26):  # lots of small puffs: extra fluffy
        a = 2 * math.pi * i / 26
        puffs.append((cx + math.cos(a) * (r - 18), cy + math.sin(a) * (r - 18), 27))
    return puffs


def _heart(cx, cy, s):
    pts = []
    for i in range(80):
        t = 2 * math.pi * i / 80
        x = 16 * math.sin(t) ** 3
        y = -(13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t))
        pts.append((cx + x * s, cy + y * s))
    return pts


def baby_layers():
    """The baby that hatches, in layers on one canvas so they line up. White layers are
    tinted in the game by the chosen colour (body, wings, ears, patterns); the rest keep
    their own colours. data/baby.json lists the options."""
    cx, cy, r = BABY["cx"], BABY["cy"], BABY["r"]
    W, H = HATCH_W, HATCH_H

    # little feet, peeking out under the body
    p = Pic(W, H)
    for side in (-1, 1):
        fx = cx + side * 64
        for k in (-1, 0, 1):
            p.shape(ellipse_pts(fx + k * 17, cy + r + 20, 13, 17), PALETTE["butter"], width=7)
    p.save("baby_feet.png")

    # body: fluffy round ball, white so it can be tinted
    p = Pic(W, H); p.blob(_baby_puffs(), PALETTE["white"], width=10); p.save("baby_body.png")

    # body-shaped mask, for clipping the patterns
    mask = Pic(W, H); mask.blob(_baby_puffs(), PALETTE["white"], width=0)
    mask_a = mask.img.split()[3]

    def clipped(p, name):
        a = p.img.split()[3]
        from PIL import ImageChops
        p.img.putalpha(ImageChops.multiply(a, mask_a))
        p.save(name)

    # patterns (white, tinted a shade darker than the body)
    p = Pic(W, H)
    rnd = random.Random(11)
    for x, y, rr in ((cx - 120, cy - 120, 22), (cx + 130, cy - 90, 18), (cx - 160, cy + 40, 20), (cx + 165, cy + 50, 24),
                     (cx - 70, cy - 170, 14), (cx + 60, cy - 165, 16), (cx - 120, cy + 140, 16), (cx + 120, cy + 150, 18)):
        p.circle(x, y, rr, PALETTE["white"], outline=False)
    clipped(p, "baby_pattern_spots.png")
    p = Pic(W, H)
    for k in range(-3, 4):
        x = cx + k * 66
        p.shape([(x - 14, cy - r - 10), (x + 14, cy - r - 10), (x + 22, cy + r + 10), (x - 6, cy + r + 10)], PALETTE["white"], outline=False)
    clipped(p, "baby_pattern_stripes.png")
    p = Pic(W, H)
    p.shape(_heart(cx, cy + 96, 4.2), PALETTE["white"], outline=False)
    clipped(p, "baby_pattern_heart.png")
    p = Pic(W, H)
    for ang in range(0, 360, 30):
        a = math.radians(ang)
        p.shape(_heart(cx + math.cos(a) * (r - 30), cy + math.sin(a) * (r - 30), 1.2), PALETTE["white"], outline=False)
    clipped(p, "baby_pattern_hearts.png")

    # belly (cream)
    p = Pic(W, H); p.shape(ellipse_pts(cx, cy + 92, 112, 82), PALETTE["cream"], outline=False); p.save("baby_belly.png")

    # face: cheeks and beak
    p = Pic(W, H)
    for side in (-1, 1):
        p.shape(ellipse_pts(cx + side * 112, cy + 32, 40, 25), PALETTE["coral_light"], outline=False)
        p.circle(cx + side * 112 - 12, cy + 26, 5, PALETTE["white"], outline=False)
    by_ = cy + 22
    p.shape([(cx - 15, by_ - 4), (cx + 15, by_ - 4), (cx, by_ + 15)], PALETTE["butter"], width=6)
    p.save("baby_face.png")

    # eyes
    ex, ey = 74, cy - 22
    def eyes(name, kind):
        p = Pic(W, H)
        for side in (-1, 1):
            x = cx + side * ex
            if kind == "blink":
                p.line(ellipse_pts(x, ey + 12, 34, 24, math.pi * 1.1, math.pi * 1.9, n=30), PALETTE["outline"], 12)
            elif kind == "dot":
                p.circle(x, ey + 4, 22, PALETTE["outline"], outline=False)
                p.circle(x - 7, ey - 4, 7, PALETTE["white"], outline=False)
            else:
                p.shape(ellipse_pts(x, ey, 37, 47), PALETTE["outline"], outline=False)
                p.shape(ellipse_pts(x, ey + 22, 26, 14), (98, 78, 128), outline=False)  # soft shine low in the eye
                if kind == "sparkle":
                    star = []
                    for k in range(8):
                        a = -math.pi / 2 + math.pi * k / 4
                        rr = 15 if k % 2 == 0 else 5
                        star.append((x - 8 + math.cos(a) * rr, ey - 10 + math.sin(a) * rr))
                    p.shape(star, PALETTE["white"], outline=False)
                    p.circle(x + 12, ey + 15, 5, PALETTE["white"], outline=False)
                else:
                    p.circle(x - 12, ey - 16, 14, PALETTE["white"], outline=False)
                    p.circle(x + 13, ey + 14, 6, PALETTE["white"], outline=False)
                    p.circle(x + 14, ey - 20, 4, PALETTE["white"], outline=False)
                if kind == "lashes":
                    for k in range(3):
                        a = math.radians(-150 + k * 25) if side < 0 else math.radians(-30 - k * 25)
                        bx, by = x + math.cos(a) * 35, ey + math.sin(a) * 45
                        p.line([(bx, by), (bx + math.cos(a) * 16, by + math.sin(a) * 16)], PALETTE["outline"], 7)
        p.save(name)
    for kind in ("shiny", "sparkle", "lashes", "dot"):
        eyes("baby_eyes_%s.png" % kind, kind)
    eyes("baby_eyes_blink.png", "blink")

    # hats (own canvases; placed at the hatchling's cap_at)
    p = Pic(260, 150)  # flower crown
    p.line([(30, 112), (130, 126), (230, 112)], PALETTE["tree"], 12)
    for x, y, col in ((50, 100, PALETTE["coral"]), (130, 92, PALETTE["butter"]), (210, 100, PALETTE["lilac"])):
        for k in range(5):
            a = 2 * math.pi * k / 5
            p.circle(x + math.cos(a) * 22, y + math.sin(a) * 22, 17, col, width=6)
        p.circle(x, y, 13, PALETTE["butter"] if col != PALETTE["butter"] else PALETTE["coral"], width=6)
    p.save("baby_hat_flower.png")
    p = Pic(240, 150)  # bow
    p.shape([(120, 75), (30, 22), (18, 75), (30, 128)], PALETTE["coral"], width=8)
    p.shape([(120, 75), (210, 22), (222, 75), (210, 128)], PALETTE["coral"], width=8)
    p.circle(120, 75, 26, PALETTE["coral_light"], width=8)
    p.save("baby_hat_bow.png")
    p = Pic(220, 170)  # tiny party hat
    p.shape([(110, 14), (46, 150), (174, 150)], PALETTE["teal"], width=8)
    for k in range(3):
        y = 60 + k * 32
        half = (y - 14) / 136 * 64
        p.line([(110 - half + 6, y), (110 + half - 6, y + 10)], PALETTE["white"], 8)
    p.circle(110, 16, 16, PALETTE["butter"], width=6)
    p.save("baby_hat_party.png")


def hatchling_wing():
    """One little wing (the left one; the game mirrors it for the right), white so the
    game can tint it a shade darker than the body."""
    p = Pic(150, 170)
    pts = []
    for i in range(61):
        t = i / 60
        a = math.pi * 2 * t
        rx, ry = 52, 66
        x = 92 + math.cos(a) * rx * (1 - 0.25 * math.sin(a))
        y = 82 + math.sin(a) * ry
        pts.append((x - (20 if math.sin(a) > 0.4 else 0) * math.sin(a), y))
    p.shape(pts, PALETTE["white"], width=9)
    for k in range(2):
        y = 92 + k * 26
        p.line([(58 + k * 8, y), (100, y - 6)], (225, 225, 232), 6)
    p.save("hatchling_wing.png")


def zzz():
    """A sleepy z (drawn as a shape) that floats up when the egg dozes off."""
    p = Pic(110, 120)
    pts = [(22, 24), (88, 24), (30, 96), (90, 96)]
    p.line(pts, PALETTE["outline"], 26)
    p.line(pts, PALETTE["white"], 14)
    p.save("zzz.png")


def lives_art():
    """A heart for each life (full and lost), and the big play-again button."""
    p = Pic(120, 110)
    p.shape(_heart(60, 52, 3.2), PALETTE["coral"], width=8)
    p.shape(_heart(46, 40, 0.9), PALETTE["coral_light"], outline=False)
    p.save("life_heart.png")
    p = Pic(120, 110)
    p.shape(_heart(60, 52, 3.2), PALETTE["cream_dark"], width=8)
    p.save("life_heart_empty.png")
    p = Pic(260, 260)
    p.circle(130, 130, 112, PALETTE["lawn"], width=12)
    arc = ellipse_pts(130, 130, 62, 62, -math.pi * 0.35, math.pi * 1.35, n=60)
    p.line(arc, PALETTE["white"], 24)
    ex, ey = arc[-1]
    p.shape([(ex - 34, ey - 8), (ex + 18, ey - 30), (ex + 10, ey + 28)], PALETTE["white"], outline=False)
    p.save("play_again.png")


def maker_art():
    """The baby maker's panel, tab pictures, selection ring and done button."""
    p = Pic(2000, 330, ss=2)
    p.rrect(M, M, 2000 - M, 330 - M, 60, PALETTE["cream"], width=10)
    p.save("maker_panel.png")
    p = Pic(180, 180)
    p.rrect(M, M, 180 - M, 180 - M, 36, (255, 246, 214), width=0, outline=False)
    p.rrect(M, M, 180 - M, 180 - M, 36, (0, 0, 0, 0), width=0, outline=False)
    s = p.ss
    p.draw.rounded_rectangle((M * s, M * s, (180 - M) * s, (180 - M) * s), radius=36 * s, outline=PALETTE["butter"], width=12 * s)
    p.save("maker_select.png")
    p = Pic(200, 200)
    p.circle(100, 100, 82, PALETTE["lawn"], width=10)
    p.line([(60, 102), (90, 132), (144, 72)], PALETTE["white"], 22)
    p.save("maker_done.png")
    S = 120
    p = Pic(S, S)  # colour: three paint dots
    for x, y, col in ((40, 46, PALETTE["coral"]), (80, 46, PALETTE["teal"]), (60, 82, PALETTE["lilac"])):
        p.circle(x, y, 22, col, width=6)
    p.save("maker_tab_color.png")
    p = Pic(S, S)
    p.circle(60, 60, 44, PALETTE["lilac"], width=7)
    for x, y in ((44, 44), (76, 52), (52, 80), (78, 80)):
        p.circle(x, y, 7, PALETTE["lilac_dark"], outline=False)
    p.save("maker_tab_pattern.png")
    p = Pic(S, S)
    p.shape(ellipse_pts(60, 60, 26, 34), PALETTE["outline"], outline=False)
    p.circle(52, 48, 9, PALETTE["white"], outline=False)
    p.circle(69, 72, 4, PALETTE["white"], outline=False)
    p.save("maker_tab_eyes.png")
    p = Pic(S, S)
    p.shape([(60, 60), (16, 34), (10, 60), (16, 86)], PALETTE["coral"], width=6)
    p.shape([(60, 60), (104, 34), (110, 60), (104, 86)], PALETTE["coral"], width=6)
    p.circle(60, 60, 14, PALETTE["coral_light"], width=6)
    p.save("maker_tab_hat.png")


# ---------------------------------------------------------------- progress bar

def timeline_bar():
    """The progress bar's track (cream) and its fill (butter), same size so they line up."""
    w, h = 1100, 84
    p = Pic(w, h)
    p.rrect(M, M, w - M, h - M, (h - 2 * M) / 2, PALETTE["cream"])
    p.save("timeline_bar.png")
    f = Pic(w, h)
    f.rrect(M + 4, M + 4, w - M - 4, h - M - 4, (h - 2 * M - 8) / 2, PALETTE["butter"], outline=False)
    f.save("timeline_fill.png")


def _curl(p, x0, y0, length, r0, width=10):
    pts = [(x0 + x, y0 - 6 * math.sin(x / length * math.pi)) for x in range(0, int(length) + 1, 3)]
    ex, ey = pts[-1]
    for i in range(1, 31):
        a = math.pi / 2 - 1.7 * math.pi * i / 30
        r = r0 * (1 - 0.35 * i / 30)
        pts.append((ex + r * math.cos(a), ey - r0 + r * math.sin(a) + (r0 - r)))
    p.line(pts, PALETTE["outline"], width + 7)
    p.line(pts, PALETTE["white"], width)


def _cloud(p, cx, cy, s, fill):
    p.blob([(cx - 30 * s, cy + 6 * s, 20 * s), (cx - 6 * s, cy - 12 * s, 27 * s),
            (cx + 24 * s, cy - 2 * s, 22 * s), (cx + 4 * s, cy + 10 * s, 22 * s)], fill, width=7)


def _drop(p, x, y, r):
    pts = [(x, y - r * 1.8)] + ellipse_pts(x, y, r, r, -0.25 * math.pi, 1.25 * math.pi, n=24)
    p.shape(pts, PALETTE["water"], width=5)


def timeline_icons():
    S = 120
    # sun
    p = Pic(S, S); c = S / 2
    for k in range(8):
        a = 2 * math.pi * k / 8
        p.line([(c + math.cos(a) * 40, c + math.sin(a) * 40), (c + math.cos(a) * 52, c + math.sin(a) * 52)], PALETTE["outline"], 14)
        p.line([(c + math.cos(a) * 40, c + math.sin(a) * 40), (c + math.cos(a) * 52, c + math.sin(a) * 52)], PALETTE["butter"], 7)
    p.circle(c, c, 32, PALETTE["sun"], width=7)
    p.save("icon_sun.png")
    # a breeze: one curl
    p = Pic(S, S); _curl(p, 12, 74, 60, 18); p.save("icon_wind.png")
    # gusts: two curls
    p = Pic(S, S); _curl(p, 10, 54, 58, 16, 9); _curl(p, 24, 96, 50, 14, 9); p.save("icon_gusts.png")
    # dusk: half a sun sinking behind a hill line
    p = Pic(S, S)
    p.shape(ellipse_pts(c, 80, 36, 36, math.pi, 2 * math.pi, n=40), PALETTE["coral"], width=7)
    for k in range(5):
        a = math.pi + math.pi * (k + 0.5) / 5
        p.line([(c + math.cos(a) * 46, 80 + math.sin(a) * 46), (c + math.cos(a) * 56, 80 + math.sin(a) * 56)], PALETTE["outline"], 8)
    p.line([(10, 82), (S - 10, 82)], PALETTE["outline"], 8)
    p.save("icon_dusk.png")
    # rain: a cloud and three drops
    p = Pic(S, S); _cloud(p, c, 50, 1.1, PALETTE["cloud"])
    for x, y in ((36, 92), (60, 100), (84, 92)):
        _drop(p, x, y, 8)
    p.save("icon_rain.png")
    # heavy rain: a grey cloud and more drops
    p = Pic(S, S); _cloud(p, c, 46, 1.15, PALETTE["stone"])
    for x, y in ((28, 86), (50, 100), (72, 86), (94, 100), (40, 112), (82, 112)):
        _drop(p, x, y, 6.5)
    p.save("icon_storm.png")
    # night: a crescent moon and a star
    p = Pic(S, S)
    p.shape(ellipse_pts(54, 62, 38, 38, n=80), PALETTE["cream"], width=7)
    sc = p.ss
    p.draw.ellipse(((72 - 32) * sc, (50 - 32) * sc, (72 + 32) * sc, (50 + 32) * sc), fill=(0, 0, 0, 0))
    inner = [(x, y) for x, y in ellipse_pts(72, 50, 32, 32, n=120) if math.hypot(x - 54, y - 62) <= 40]
    p.line(inner, PALETTE["outline"], 7)
    star = []
    for k in range(10):
        a = -math.pi / 2 + math.pi * k / 5
        r = 14 if k % 2 == 0 else 6
        star.append((96 + math.cos(a) * r, 30 + math.sin(a) * r))
    p.shape(star, PALETTE["butter"], width=5)
    p.save("icon_moon.png")


def timeline_marker():
    """The little egg that travels along the progress bar."""
    p = Pic(90, 112)
    p.shape(egg_pts(45, 10, 102, 34), PALETTE["egg"], width=7)
    p.shape(ellipse_pts(33, 40, 7, 11, rot=0.4), PALETTE["white"], outline=False)
    p.save("timeline_marker.png")


def timeline_goal():
    """The end of the bar: a cracked egg with a sparkle, where it hatches."""
    p = Pic(130, 140)
    p.shape(egg_pts(62, 22, 130, 42), PALETTE["egg"], width=7)
    zz = [(24, 70), (38, 60), (50, 74), (62, 60), (74, 74), (86, 60), (100, 70)]
    p.line(zz, PALETTE["outline"], 6)
    star = []
    for k in range(8):
        a = -math.pi / 2 + math.pi * k / 4
        r = 20 if k % 2 == 0 else 7
        star.append((106 + math.cos(a) * r, 26 + math.sin(a) * r))
    p.shape(star, PALETTE["butter"], width=5)
    p.save("timeline_goal.png")


# ---------------------------------------------------------------- feelings: big clear cues

def _snowflake(p, cx, cy, r, w=7):
    for k in range(6):
        a = math.pi / 2 + math.pi * k / 3
        ex, ey = cx + math.cos(a) * r, cy + math.sin(a) * r
        arm = [(cx, cy), (ex, ey)]
        p.line(arm, PALETTE["outline"], w + 6)
        for t in (0.55,):
            bx, by = cx + math.cos(a) * r * t, cy + math.sin(a) * r * t
            for da in (-0.6, 0.6):
                tip = (bx + math.cos(a + da) * r * 0.35, by + math.sin(a + da) * r * 0.35)
                p.line([(bx, by), tip], PALETTE["outline"], w + 6)
    for k in range(6):
        a = math.pi / 2 + math.pi * k / 3
        ex, ey = cx + math.cos(a) * r, cy + math.sin(a) * r
        p.line([(cx, cy), (ex, ey)], PALETTE["white"], w)
        bx, by = cx + math.cos(a) * r * 0.55, cy + math.sin(a) * r * 0.55
        for da in (-0.6, 0.6):
            tip = (bx + math.cos(a + da) * r * 0.35, by + math.sin(a + da) * r * 0.35)
            p.line([(bx, by), tip], PALETTE["white"], w)


def _sun_icon(p, c, r, ray):
    for k in range(8):
        a = 2 * math.pi * k / 8
        seg = [(c + math.cos(a) * (r + 8), c + math.sin(a) * (r + 8)), (c + math.cos(a) * (r + ray), c + math.sin(a) * (r + ray))]
        p.line(seg, PALETTE["outline"], 15)
        p.line(seg, PALETTE["coral"], 8)
    p.circle(c, c, r, PALETTE["butter"], width=7)


def _egg_icon(p, cx, top, bottom, hw, rot=0.0):
    pts = egg_pts(cx, top, bottom, hw)
    if rot:
        oy = bottom
        pts = [(cx + (x - cx) * math.cos(rot) - (y - oy) * math.sin(rot), oy + (x - cx) * math.sin(rot) + (y - oy) * math.cos(rot)) for x, y in pts]
    p.shape(pts, PALETTE["egg"], width=7)


def feelings_art():
    """Effects for the egg's feelings (snowflakes when cold, sweat when hot, a puddle
    when wet), the thought bubble over the little egg on the progress bar with one
    picture per problem, and the needs bar (icons, gauge track, comfy zone, dot)."""
    p = Pic(90, 90); _snowflake(p, 45, 45, 32, 6); p.save("snowflake.png")
    p = Pic(56, 80)
    cx, cy, r, tip = 28, 54, 19, (28, 8)
    a = math.degrees(math.acos(r / (cy - tip[1])))
    arc = ellipse_pts(cx, cy, r, r, math.radians(-90 + a), math.radians(270 - a), n=60)
    p.shape([tip] + arc, (196, 232, 255), width=5)
    p.shape(ellipse_pts(22, 52, 5, 8, rot=0.3), PALETTE["white"], outline=False)
    p.save("sweat.png")
    p = Pic(560, 120, ss=2)
    p.shape(ellipse_pts(280, 62, 262, 46), PALETTE["water"], width=7)
    p.shape(ellipse_pts(200, 52, 90, 12), (190, 226, 250), outline=False)
    p.shape(ellipse_pts(380, 72, 60, 9), (190, 226, 250), outline=False)
    p.save("puddle.png")

    # thought bubble: a round bubble (not cloud-shaped, so it doesn't look like the sky's
    # clouds) with a soft butter rim and two small puffs leading up to the little egg
    p = Pic(230, 250)
    p.circle(58, 22, 11, PALETTE["white"], width=6)
    p.circle(80, 52, 17, PALETTE["white"], width=6)
    p.circle(120, 146, 98, PALETTE["outline"], outline=False)
    p.circle(120, 146, 92, PALETTE["butter"], outline=False)
    p.circle(120, 146, 82, PALETTE["white"], outline=False)
    p.save("bubble.png")
    S = 140
    p = Pic(S, S); _snowflake(p, 70, 70, 54, 9); p.save("bubble_cold.png")
    p = Pic(S, S); _sun_icon(p, 70, 36, 30)
    p.circle(58, 66, 5, PALETTE["outline"], outline=False); p.circle(82, 66, 5, PALETTE["outline"], outline=False)
    p.save("bubble_hot.png")
    p = Pic(S, S); _cloud(p, 70, 52, 1.25, PALETTE["stone_light"])
    for x, y in ((42, 104), (70, 116), (98, 104)):
        _drop(p, x, y, 10)
    p.save("bubble_wet.png")
    p = Pic(S, S)
    _egg_icon(p, 70, 22, 124, 38, rot=0.32)
    for k, (x, y) in enumerate(((22, 52), (16, 84), (118, 40), (124, 74))):
        side = -1 if x < 70 else 1
        arc = ellipse_pts(x, y, 12, 16, -math.pi / 2 if side > 0 else math.pi / 2, math.pi / 2 if side > 0 else 1.5 * math.pi, n=20)
        p.line(arc, PALETTE["outline"], 7)
    p.save("bubble_wobbly.png")

    # needs bar
    p = Pic(110, 110)  # warm: a thermometer
    p.rrect(42, 12, 68, 74, 13, PALETTE["white"], width=7)
    p.circle(55, 80, 22, PALETTE["coral"], width=7)
    p.rrect(50, 36, 60, 80, 5, PALETTE["coral"], outline=False)
    p.save("need_warm.png")
    p = Pic(110, 110); _drop(p, 55, 66, 28); p.save("need_dry.png")
    p = Pic(110, 110); _egg_icon(p, 55, 12, 100, 32)
    p.line([(18, 102), (92, 102)], PALETTE["outline"], 8)
    p.save("need_steady.png")
    w, h = 420, 64
    p = Pic(w, h); p.rrect(M, M, w - M, h - M, (h - 2 * M) / 2, PALETTE["cream"]); p.save("gauge_track.png")
    p = Pic(w, h)  # warm: cold blue on the left, hot red on the right
    p.rrect(M, M, w - M, h - M, (h - 2 * M) / 2, PALETTE["cream"])
    s_ = p.ss
    for x in range(M + 6, w - M - 6):
        t = (x - M) / (w - 2 * M)
        col = mix(PALETTE["water"], PALETTE["cream"], min(1, t * 2.2)) if t < 0.5 else mix(PALETTE["cream"], PALETTE["coral"], max(0, (t - 0.55) * 2.2))
        p.draw.rectangle((x * s_, (M + 6) * s_, (x + 1) * s_, (h - M - 6) * s_), fill=col)
    p.save("gauge_track_warm.png")
    p = Pic(w, h); p.rrect(M + 5, M + 5, w - M - 5, h - M - 5, (h - 2 * M - 10) / 2, (140, 206, 120), outline=False); p.save("gauge_zone.png")
    p = Pic(70, 70); p.circle(35, 35, 24, PALETTE["white"], width=7); p.save("gauge_dot.png")
    p = Pic(70, 70); p.circle(35, 35, 24, PALETTE["coral"], width=7); p.save("gauge_dot_bad.png")


def picker_art():
    """The full-screen "pick your next egg" page: a soft background with sparkles, a
    woven nest for each egg, and a ring that pings round an egg to invite a tap."""
    w, h = 2048, 1536
    p = Pic(w, h, ss=1)
    top, bottom = (196, 176, 236), (255, 226, 196)
    for y in range(h):
        p.draw.line((0, y, w, y), fill=mix(top, bottom, y / h))
    p.draw.ellipse((-300, 1180, w + 300, 2100), fill=(170, 214, 150))
    p.draw.ellipse((-300, 1215, w + 300, 2100), fill=(150, 200, 132))
    rnd = random.Random(11)
    for _ in range(46):
        x, y, r = rnd.uniform(40, w - 40), rnd.uniform(40, 1100), rnd.uniform(5, 14)
        star = []
        for k in range(8):
            a = -math.pi / 2 + math.pi * k / 4
            rr = r if k % 2 == 0 else r * 0.38
            star.append((x + math.cos(a) * rr, y + math.sin(a) * rr))
        p.draw.polygon(star, fill=(255, 250, 236))
    p.save("picker_bg.png", rgb=True)
    p = Pic(460, 200)
    bowl = ellipse_pts(230, 70, 205, 110, 0, math.pi, n=80)
    p.shape([(25, 70)] + bowl + [(435, 70)], PALETTE["straw_dark"], width=9)
    p.shape(ellipse_pts(230, 70, 205, 40), PALETTE["straw"], width=9)
    for k in range(9):
        x = 60 + k * 42
        p.line([(x, 108 + abs(k - 4) * -4), (x + 26, 150 - abs(k - 4) * 6)], PALETTE["outline"], 5)
    for k in range(6):
        a = math.pi * (0.15 + 0.7 * k / 5)
        x0 = 230 + math.cos(a) * 190
        p.line([(x0 - 30, 64), (x0 + 30, 78)], PALETTE["straw_dark"], 6)
    p.save("picker_nest.png")
    p = Pic(300, 300)
    p.draw.ellipse((M * p.ss, M * p.ss, (300 - M) * p.ss, (300 - M) * p.ss), outline=PALETTE["white"] + (255,), width=16 * p.ss)
    p.save("tap_ring.png")


if __name__ == "__main__":
    materials()
    rain_streak()
    wind_line()
    sparkle()
    reset_button()
    tray()
    badge()
    slot_glow()
    background()
    sun()
    moon()
    timeline_bar()
    timeline_icons()
    timeline_marker()
    timeline_goal()
    hollow()
    hollow_front()
    egg()
    egg("puddle")
    egg("ember")
    drop()
    heat_line()
    dust()
    frost()
    hatch_pieces()
    hatch_pieces("puddle")
    hatch_pieces("ember")
    baby_layers()
    hatchling_wing()
    maker_art()
    lives_art()
    zzz()
    feelings_art()
    picker_art()
