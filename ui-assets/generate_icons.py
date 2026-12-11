#!/usr/bin/env python3
"""Generate the UI icon atlases for "Thi Tran Cau Ca" (Roblox fishing game).

Draws every icon procedurally with vector shapes (no external images, no fonts),
so the art is original and the script is fully deterministic.

Outputs (in ui-assets/):
  icons_atlas.png   - 1024x1024, 8x8 cells of 128 px, order = Icons.Names (src/client/UI/Icons.luau)
  items_atlas.png   - 1024x1024, 8x8 cells of 128 px, order = ItemIcons.Names (src/client/UI/ItemIcons.luau)
  preview_icons.png / preview_items.png - review sheets with names under each cell

Run from the repo root:  python3 ui-assets/generate_icons.py   (needs: pip install pillow)
"""
import math
import os
import random
import re
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT, "ui-assets")
ICONS_LUA = os.path.join(ROOT, "src", "client", "UI", "Icons.luau")
ITEMS_LUA = os.path.join(ROOT, "src", "client", "UI", "ItemIcons.luau")
RARITIES_LUA = os.path.join(ROOT, "src", "shared", "Rarities.luau")

CELL = 128
COLS = 8
SS = 4  # supersampling factor
BIG = CELL * SS
OUTLINE = 6  # outline thickness in 128-px units

# Names appended after Teleport (added even if Icons.luau does not list them yet)
EXTRA_ICON_NAMES = ["Robux", "Hand", "Water", "Sound", "Home", "Eye", "Hourglass", "Sparkle", "Up", "Down"]

# ---------------------------------------------------------------------------
# Colours
# ---------------------------------------------------------------------------
OUT = (27, 36, 51)
W = (255, 255, 255)
WS = (196, 208, 228)  # shade for white glyphs
CLEAR = (0, 0, 0, 0)
RED = (240, 82, 82)
GOLD = (255, 204, 60)
GOLD_D = (224, 150, 30)
BLUE = (84, 160, 255)
GREEN = (96, 200, 100)
BROWN = (176, 112, 62)
BROWN_D = (120, 74, 42)
PURPLE = (176, 104, 255)
PINK = (255, 150, 178)
RAINBOW = [(255, 90, 90), (255, 170, 60), (255, 230, 80), (110, 220, 110), (80, 170, 255), (180, 110, 255)]


def mix(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(3))


def light(c, t=0.4):
    return mix(c, W, t)


def dark(c, t=0.3):
    return mix(c, (0, 0, 0), t)


# ---------------------------------------------------------------------------
# Geometry helpers (all coordinates in 128-px cell units)
# ---------------------------------------------------------------------------
def rot(pts, ang, cx=64, cy=64):
    a = math.radians(ang)
    ca, sa = math.cos(a), math.sin(a)
    return [(cx + (x - cx) * ca - (y - cy) * sa, cy + (x - cx) * sa + (y - cy) * ca) for x, y in pts]


def star_pts(cx, cy, ro, ri, n=5, start=-90):
    pts = []
    for i in range(n * 2):
        r = ro if i % 2 == 0 else ri
        a = math.radians(start + i * 180 / n)
        pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return pts


def ellipse_pts(cx, cy, rx, ry, ang=0, n=48):
    pts = [(cx + rx * math.cos(2 * math.pi * i / n), cy + ry * math.sin(2 * math.pi * i / n)) for i in range(n)]
    return rot(pts, ang, cx, cy) if ang else pts


def heart_pts(cx, cy, s, n=64):
    pts = []
    for i in range(n):
        t = 2 * math.pi * i / n
        x = 16 * math.sin(t) ** 3
        y = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)
        pts.append((cx + x * s, cy - y * s))
    return pts


def bez(p0, p1, p2, p3, n=32):
    pts = []
    for i in range(n + 1):
        t = i / n
        u = 1 - t
        pts.append((
            u ** 3 * p0[0] + 3 * u * u * t * p1[0] + 3 * u * t * t * p2[0] + t ** 3 * p3[0],
            u ** 3 * p0[1] + 3 * u * u * t * p1[1] + 3 * u * t * t * p2[1] + t ** 3 * p3[1],
        ))
    return pts


def frame(origin, ang):
    """Return a function mapping local (s, t) -> cell coords, s along angle ang, t perpendicular."""
    a = math.radians(ang)
    ux, uy = math.cos(a), math.sin(a)
    nx, ny = -uy, ux

    def f(s, t=0.0):
        return (origin[0] + s * ux + t * nx, origin[1] + s * uy + t * ny)

    return f


# ---------------------------------------------------------------------------
# Drawer: main layer gets an automatic thick dark outline; back = soft glow; front = no outline
# ---------------------------------------------------------------------------
_DISK_CACHE = {}


def dilate(mask, r):
    if r not in _DISK_CACHE:
        _DISK_CACHE[r] = [(dx, dy) for dx in range(-r, r + 1, 2) for dy in range(-r, r + 1, 2)
                          if dx * dx + dy * dy <= r * r]
    acc = mask
    for dx, dy in _DISK_CACHE[r]:
        acc = ImageChops.lighter(acc, ImageChops.offset(mask, dx, dy))
    return acc.filter(ImageFilter.MaxFilter(3))


class D:
    def __init__(self):
        self.layers = {k: Image.new("RGBA", (BIG, BIG), CLEAR) for k in ("back", "main", "front")}
        self.draws = {k: ImageDraw.Draw(v) for k, v in self.layers.items()}

    @staticmethod
    def _p(pts):
        return [(x * SS, y * SS) for x, y in pts]

    @staticmethod
    def _box(cx, cy, rx, ry):
        return [(cx - rx) * SS, (cy - ry) * SS, (cx + rx) * SS, (cy + ry) * SS]

    def poly(self, pts, fill, layer="main"):
        self.draws[layer].polygon(self._p(pts), fill=fill)

    def ell(self, cx, cy, rx, ry=None, fill=W, layer="main"):
        self.draws[layer].ellipse(self._box(cx, cy, rx, rx if ry is None else ry), fill=fill)

    def ring(self, cx, cy, rx, ry, w, fill, layer="main"):
        self.draws[layer].ellipse(self._box(cx, cy, rx + w / 2, ry + w / 2), outline=fill, width=int(w * SS))

    def rect(self, x0, y0, x1, y1, fill, r=0, layer="main"):
        box = [x0 * SS, y0 * SS, x1 * SS, y1 * SS]
        if r:
            self.draws[layer].rounded_rectangle(box, radius=r * SS, fill=fill)
        else:
            self.draws[layer].rectangle(box, fill=fill)

    def line(self, pts, w, fill, layer="main", caps=True):
        self.draws[layer].line(self._p(pts), fill=fill, width=int(w * SS), joint="curve")
        if caps:
            for x, y in (pts[0], pts[-1]):
                self.ell(x, y, w / 2, fill=fill, layer=layer)

    def arc(self, cx, cy, r, a0, a1, w, fill, layer="main"):
        self.draws[layer].arc(self._box(cx, cy, r + w / 2, r + w / 2), a0, a1, fill=fill, width=int(w * SS))

    def chord(self, cx, cy, rx, ry, a0, a1, fill, layer="main"):
        self.draws[layer].chord(self._box(cx, cy, rx, ry), a0, a1, fill=fill)

    def pie(self, cx, cy, rx, ry, a0, a1, fill, layer="main"):
        self.draws[layer].pieslice(self._box(cx, cy, rx, ry), a0, a1, fill=fill)

    def glow(self, cx, cy, r, col, alpha=200):
        self.ell(cx, cy, r, fill=col + (alpha,), layer="back")

    def sparkle(self, cx, cy, r, col=W):
        self.poly(star_pts(cx, cy, r + 3, (r + 3) * 0.4, 4), OUT, "front")
        self.poly(star_pts(cx, cy, r, r * 0.3, 4), col, "front")

    def finish(self):
        main = self.layers["main"]
        outline = Image.new("RGBA", (BIG, BIG), OUT + (255,))
        outline.putalpha(dilate(main.getchannel("A"), OUTLINE * SS))
        img = self.layers["back"].filter(ImageFilter.GaussianBlur(6 * SS))
        for layer in (outline, main, self.layers["front"]):
            img = Image.alpha_composite(img, layer)
        return img.convert("RGBa").resize((CELL, CELL), Image.LANCZOS).convert("RGBA")


# ---------------------------------------------------------------------------
# Shared shape builders
# ---------------------------------------------------------------------------
def gem(d, cx, cy, r, col, layer="main"):
    """Faceted round gem; col may be 'rainbow'."""
    if col == "rainbow":
        for i, c in enumerate(RAINBOW):
            d.pie(cx, cy, r, r, i * 60 - 90, i * 60 - 30, c, layer)
    else:
        d.ell(cx, cy, r, fill=dark(col, 0.2), layer=layer)
        d.ell(cx - r * 0.1, cy - r * 0.12, r * 0.78, fill=col, layer=layer)
    d.ell(cx - r * 0.35, cy - r * 0.38, r * 0.28, fill=W, layer=layer)


def fish_shape(d, cx, cy, s, body, belly, fin, eye=True):
    f = lambda x, y: (cx + x * s, cy + y * s)
    d.poly([f(10, -14), f(-6, -30), f(-14, -14)], fin)
    d.poly([f(20, 0), f(44, -22), f(38, 0), f(44, 22)], fin)
    d.ell(cx - 6 * s, cy, 34 * s, 22 * s, fill=body)
    d.chord(cx - 6 * s, cy, 34 * s, 22 * s, 25, 155, belly)
    if eye:
        d.ell(cx - 26 * s, cy - 5 * s, 5 * s, fill=OUT)
        d.ell(cx - 24.5 * s, cy - 6.5 * s, 1.7 * s, fill=W)
        d.arc(cx - 26 * s, cy, 14 * s, -55, 55, 3 * s, OUT)


def flask(d, cx, cy, r, liquid, glass=W, cork=BROWN, neck=10):
    d.rect(cx - neck, cy - r - 22, cx + neck, cy - r + 8, glass, r=3)
    d.rect(cx - neck - 3, cy - r - 30, cx + neck + 3, cy - r - 18, cork, r=4)
    d.ell(cx, cy, r, fill=glass)
    d.chord(cx, cy, r - 4, r - 4, 10, 170, liquid)
    d.chord(cx, cy, r - 4, r - 4, 60, 120, dark(liquid, 0.18))
    d.ell(cx - r * 0.42, cy - r * 0.35, r * 0.16, r * 0.26, fill=W)
    d.ell(cx + r * 0.25, cy + r * 0.32, r * 0.1, fill=light(liquid, 0.6))


def crystal(d, cx, cy_bot, w, h, ang, col):
    """Hexagonal crystal standing on (cx, cy_bot), rotated by ang degrees."""
    hw = w / 2
    tip = h * 0.22
    body = [(cx - hw, cy_bot - 6), (cx - hw, cy_bot - h + tip), (cx, cy_bot - h), (cx + hw, cy_bot - h + tip),
            (cx + hw, cy_bot - 6), (cx, cy_bot)]
    left = [(cx - hw, cy_bot - 6), (cx - hw, cy_bot - h + tip), (cx - hw * 0.3, cy_bot - h + tip * 1.2),
            (cx - hw * 0.3, cy_bot - 2)]
    right = [(cx + hw * 0.3, cy_bot - h + tip * 1.2), (cx + hw, cy_bot - h + tip), (cx + hw, cy_bot - 6),
             (cx + hw * 0.3, cy_bot - 2)]
    top = [(cx - hw * 0.3, cy_bot - h + tip * 1.2), (cx, cy_bot - h), (cx + hw * 0.3, cy_bot - h + tip * 1.2)]
    R = lambda p: rot(p, ang, cx, cy_bot)
    if col == "rainbow":
        base, lc, rc, tc = (236, 240, 255), (255, 200, 230), (170, 220, 255), W
    else:
        base, lc, rc, tc = col, light(col, 0.45), dark(col, 0.22), light(col, 0.75)
    d.poly(R(body), base)
    d.poly(R(left), lc)
    d.poly(R(right), rc)
    d.poly(R(top), tc)


def chestplate(d, col, trim, gemcol=None):
    body = [(30, 30), (50, 22), (64, 32), (78, 22), (98, 30), (106, 56), (94, 62), (92, 106), (36, 106), (34, 62),
            (22, 56)]
    d.poly(body, col)
    d.poly([(64, 32), (78, 22), (98, 30), (106, 56), (94, 62), (92, 106), (64, 106)], dark(col, 0.12))
    d.poly([(36, 36), (48, 30), (50, 46), (40, 56)], light(col, 0.45))
    d.line([(50, 22), (64, 40), (78, 22)], 6, trim)
    d.line([(64, 44), (64, 86)], 3, dark(col, 0.35))
    d.rect(36, 88, 92, 98, trim, r=3)
    if gemcol:
        gem(d, 64, 62, 9, gemcol)


def amulet(d, gemcol, frame_col):
    d.arc(64, 50, 22, 200, 340, 4, frame_col)
    d.ell(64, 80, 26, fill=frame_col)
    d.poly([(44, 70), (64, 44), (84, 70)], frame_col)
    d.ell(64, 80, 18, fill=dark(gemcol, 0.25))
    d.ell(62, 78, 15, fill=gemcol)
    d.poly([(52, 72), (64, 58), (76, 72)], gemcol)
    d.ell(57, 72, 5, fill=light(gemcol, 0.75))


# ---------------------------------------------------------------------------
# UI icons (white glyph + coloured details)
# ---------------------------------------------------------------------------
ICONS = {}


def icon(fn):
    ICONS[fn.__name__[3:]] = fn
    return fn


@icon
def ic_Fish(d):
    fish_shape(d, 60, 66, 1.12, W, WS, W)
    d.ell(58, 54, 4, fill=(150, 205, 255))
    d.ell(70, 62, 4, fill=(150, 205, 255))


@icon
def ic_Bag(d):
    d.arc(64, 34, 14, 180, 360, 8, W)
    d.rect(26, 32, 102, 110, WS, r=18)
    d.rect(26, 32, 102, 102, W, r=18)
    d.line([(30, 56), (98, 56)], 3, OUT, caps=False)
    d.rect(42, 68, 86, 100, (255, 178, 60), r=8)
    d.rect(42, 68, 86, 78, (230, 140, 40), r=4)
    d.rect(58, 74, 70, 84, W, r=2)


@icon
def ic_Character(d):
    d.pie(64, 108, 40, 38, 180, 360, W)
    d.chord(64, 108, 40, 38, 300, 360, WS)
    d.poly([(54, 72), (64, 86), (74, 72)], BLUE)
    d.ell(64, 44, 22, fill=W)
    d.chord(64, 44, 22, 22, 20, 160, WS)


@icon
def ic_Shop(d):
    d.rect(26, 46, 102, 108, W)
    d.rect(26, 100, 102, 108, WS)
    d.rect(52, 72, 76, 108, (110, 175, 255))
    d.rect(32, 62, 46, 82, (110, 175, 255))
    d.rect(82, 62, 96, 82, (110, 175, 255))
    for i in range(4):
        x0 = 20 + i * 22
        c = RED if i % 2 == 0 else W
        d.rect(x0, 22, x0 + 22, 44, c)
        d.ell(x0 + 11, 44, 11, 8, fill=c)


@icon
def ic_Quest(d):
    d.rect(34, 28, 94, 100, W)
    d.rect(34, 28, 44, 100, WS)
    for y, x1 in ((48, 84), (62, 84), (76, 72)):
        d.line([(50, y), (x1, y)], 4, OUT)
    d.rect(24, 18, 104, 34, GOLD, r=8)
    d.rect(24, 94, 104, 110, GOLD, r=8)
    d.rect(24, 26, 104, 34, GOLD_D, r=4)
    d.rect(24, 102, 104, 110, GOLD_D, r=4)


@icon
def ic_Craft(d):
    f = frame((40, 96), -45)
    d.line([f(0), f(52)], 13, (226, 160, 96))
    d.line([f(0), f(16)], 13, (190, 120, 70))
    h = frame(f(58), 45)
    pts = [h(-30, -13), h(26, -13), h(26, 13), h(-30, 13)]
    d.poly(pts, W)
    d.poly([h(-30, 4), h(26, 4), h(26, 13), h(-30, 13)], WS)


@icon
def ic_Map(d):
    d.poly([(20, 30), (48, 20), (48, 98), (20, 108)], W)
    d.poly([(48, 20), (80, 30), (80, 108), (48, 98)], WS)
    d.poly([(80, 30), (108, 20), (108, 98), (80, 108)], W)
    d.line([(30, 90), (44, 76), (58, 72)], 4, RED)
    d.line([(66, 64), (76, 54)], 4, RED)
    d.line([(84, 40), (98, 54)], 5, RED)
    d.line([(98, 40), (84, 54)], 5, RED)


@icon
def ic_Settings(d):
    pts = []
    for k in range(8):
        c = k * 45
        for da, r in ((-15, 34), (-9, 48), (9, 48), (15, 34)):
            a = math.radians(c + da)
            pts.append((64 + r * math.cos(a), 64 + r * math.sin(a)))
    d.poly(pts, W)
    d.ell(64, 64, 24, fill=WS)
    d.ell(64, 64, 13, fill=CLEAR)


@icon
def ic_Close(d):
    d.line([(36, 36), (92, 92)], 22, W)
    d.line([(92, 36), (36, 92)], 22, W)


@icon
def ic_Plus(d):
    d.line([(64, 28), (64, 100)], 22, W)
    d.line([(28, 64), (100, 64)], 22, W)


@icon
def ic_Coin(d):
    d.ell(64, 64, 44, fill=GOLD_D)
    d.ell(64, 60, 42, 40, fill=GOLD)
    d.ring(64, 60, 30, 28, 4, GOLD_D)
    d.poly(star_pts(64, 60, 19, 8), (255, 240, 170))
    d.ell(42, 40, 6, fill=(255, 245, 205))


@icon
def ic_Pearl(d):
    d.ell(62, 68, 40, fill=(226, 200, 236))
    d.ell(59, 64, 36, fill=(252, 244, 255))
    d.ell(46, 50, 11, 8, fill=W)
    d.ell(76, 84, 6, fill=(236, 220, 246))
    d.sparkle(98, 30, 10)


@icon
def ic_Bait(d):
    pts = bez((26, 92), (48, 124), (64, 36), (102, 46))
    d.line(pts, 20, (255, 160, 182))
    d.line(bez((30, 90), (50, 114), (64, 32), (98, 42)), 6, (255, 205, 215), caps=False)
    for i in (8, 14, 20):
        x, y = pts[i]
        d.ell(x, y, 3.2, fill=(210, 100, 130))
    d.ell(96, 44, 3, fill=OUT)


@icon
def ic_GroundBait(d):
    d.chord(64, 68, 38, 26, 180, 360, (176, 122, 72))
    for x, y in ((50, 56), (66, 50), (78, 60), (58, 62)):
        d.ell(x, y, 3.5, fill=(220, 170, 110))
    d.chord(64, 68, 44, 40, 0, 180, W)
    d.chord(64, 68, 44, 40, 50, 130, WS)
    d.rect(16, 62, 112, 74, W, r=6)


@icon
def ic_Rod(d):
    d.line([(32, 102), (98, 24)], 7, W)
    d.line([(30, 104), (44, 88)], 13, (226, 160, 96))
    d.ell(56, 92, 11, fill=WS)
    d.ell(56, 92, 4, fill=OUT)
    d.line([(98, 24), (98, 74)], 2.2, OUT, layer="front", caps=False)
    d.chord(98, 80, 8, 8, 180, 360, RED)
    d.chord(98, 80, 8, 8, 0, 180, W)


@icon
def ic_Hook(d):
    d.line([(76, 32), (76, 80)], 11, W)
    d.arc(58, 80, 18, 0, 180, 11, W)
    d.line([(40, 80), (40, 62)], 11, W)
    d.poly([(30, 66), (40, 46), (50, 66)], W)
    d.ring(76, 24, 8, 8, 7, W)


@icon
def ic_Armor(d):
    chestplate(d, W, GOLD)


@icon
def ic_Charm(d):
    amulet(d, PURPLE, W)


@icon
def ic_Potion(d):
    flask(d, 64, 76, 32, (240, 80, 110), W, (210, 150, 90))


@icon
def ic_Sword(d):
    f = frame((48, 82), -45)
    d.poly([f(0, -8), f(48, -8), f(62, 0), f(48, 8), f(0, 8)], W)
    d.poly([f(0, 0), f(62, 0), f(48, 8), f(0, 8)], WS)
    d.line([f(-2, -18), f(-2, 18)], 9, GOLD)
    d.line([f(-6), f(-24)], 9, (190, 120, 70))
    d.ell(*f(-30), 7, fill=GOLD)


@icon
def ic_Shield(d):
    def shp(s, dy=0):
        pts = [(0, -44), (38, -32), (36, 4), (0, 46), (-36, 4), (-38, -32)]
        pts = [(x, y) for x, y in pts]
        curve = bez((36, 4), (32, 26), (14, 38), (0, 46), 10) + bez((0, 46), (-14, 38), (-32, 26), (-36, 4), 10)
        full = [(0, -44), (38, -32)] + curve + [(-38, -32)]
        return [(64 + x * s, 64 + dy + y * s) for x, y in full]
    d.poly(shp(1), W)
    d.poly(shp(0.7, 1), BLUE)
    d.poly(star_pts(64, 62, 16, 7), W)


@icon
def ic_Heart(d):
    d.poly(heart_pts(64, 64, 2.9), W)
    d.poly(heart_pts(64, 64, 2.9)[34:58] + [(64, 70)], WS)
    d.ell(44, 46, 7, 5, fill=(255, 210, 220))


@icon
def ic_Mana(d):
    c = (110, 170, 255)
    d.poly([(64, 16), (96, 58), (64, 112), (32, 58)], c)
    d.poly([(64, 16), (32, 58), (64, 112)], (170, 215, 255))
    d.poly([(64, 16), (52, 58), (76, 58)], W)
    d.poly([(52, 58), (76, 58), (64, 112)], (140, 195, 255))


@icon
def ic_Star(d):
    d.poly(star_pts(64, 68, 50, 22), W)
    d.poly([(64, 68)] + star_pts(64, 68, 50, 22)[3:7], WS)


@icon
def ic_Waste(d):
    d.poly([(32, 40), (96, 40), (88, 110), (40, 110)], W)
    d.poly([(74, 40), (96, 40), (88, 110), (72, 110)], WS)
    for x in (52, 64, 76):
        d.line([(x, 54), (x, 96)], 4, OUT)
    d.rect(52, 18, 76, 32, W, r=4)
    d.rect(58, 24, 70, 32, CLEAR)
    d.rect(24, 30, 104, 42, W, r=4)


def wheat_stalk(d, x, y, ang, col, shade, n=4, s=1.0):
    f = frame((x, y), ang)
    d.line([f(0), f(70 * s)], 4.5 * s, shade)
    for i in range(n):
        p = f(30 * s + i * 11 * s)
        for side in (-1, 1):
            g = frame(p, ang)
            c = g(4 * s, side * 8 * s)
            d.poly(ellipse_pts(c[0], c[1], 10 * s, 5.5 * s, ang + side * 35, 20), col)
    c = f(80 * s)
    d.poly(ellipse_pts(c[0], c[1], 10 * s, 5.5 * s, ang, 20), col)


@icon
def ic_Wheat(d):
    wheat_stalk(d, 64, 112, -90, (255, 222, 120), W, 4, 1.05)


@icon
def ic_Training(d):
    d.ell(64, 64, 46, fill=W)
    d.ell(64, 64, 34, fill=RED)
    d.ell(64, 64, 22, fill=W)
    d.ell(64, 64, 10, fill=RED)


@icon
def ic_Gym(d):
    d.line([(32, 64), (96, 64)], 9, WS)
    for sx in (1, -1):
        x = lambda v: 64 + sx * v
        d.rect(min(x(40), x(26)), 32, max(x(40), x(26)), 96, W, r=6)
        d.rect(min(x(26), x(16)), 44, max(x(26), x(16)), 84, WS, r=5)


@icon
def ic_Dojo(d):
    d.rect(34, 40, 46, 110, W)
    d.rect(82, 40, 94, 110, W)
    d.rect(40, 40, 46, 110, WS)
    d.rect(88, 40, 94, 110, WS)
    d.rect(24, 52, 104, 62, RED)
    d.poly([(12, 24), (64, 30), (116, 24), (108, 42), (20, 42)], RED)
    d.rect(58, 42, 70, 52, RED)


@icon
def ic_Meditation(d):
    pk = (255, 196, 220)
    for ang, cx, cy, ry in ((-68, 34, 80, 26), (68, 94, 80, 26)):
        d.poly(ellipse_pts(cx, cy, 12, ry, ang), pk)
    for ang, cx in ((-32, 44), (32, 84)):
        d.poly(ellipse_pts(cx, 70, 13, 30, ang), WS)
    d.poly(ellipse_pts(64, 62, 15, 36), W)
    d.rect(26, 96, 102, 106, (120, 200, 255), r=5)


@icon
def ic_Lock(d):
    d.arc(64, 50, 20, 180, 360, 11, W)
    d.line([(44, 50), (44, 60)], 11, W, caps=False)
    d.line([(84, 50), (84, 60)], 11, W, caps=False)
    d.rect(28, 56, 100, 110, WS, r=10)
    d.rect(28, 56, 100, 102, W, r=10)
    d.ell(64, 76, 8, fill=OUT)
    d.poly([(59, 78), (69, 78), (71, 96), (57, 96)], OUT)


@icon
def ic_Check(d):
    d.line([(26, 66), (52, 92), (102, 38)], 22, W)


@icon
def ic_Arrow(d):
    d.poly([(18, 52), (64, 52), (64, 26), (110, 64), (64, 102), (64, 76), (18, 76)], W)
    d.poly([(18, 66), (64, 66), (64, 76), (18, 76)], WS)


@icon
def ic_Pin(d):
    d.ell(64, 50, 32, fill=W)
    d.poly([(35, 62), (64, 112), (93, 62)], W)
    d.ell(64, 50, 14, fill=RED)


@icon
def ic_Sell(d):
    f = frame((64, 64), -45)
    d.poly([f(-44, -24), f(26, -24), f(48, 0), f(26, 24), f(-44, 24)], W)
    d.poly([f(-44, 8), f(41, 8), f(26, 24), f(-44, 24)], WS)
    d.ell(*f(26, 0), 6, fill=CLEAR)
    d.ell(*f(-14, 0), 14, fill=GOLD)
    d.ell(*f(-14, 0), 7, fill=GOLD_D)


@icon
def ic_Language(d):
    d.ell(64, 64, 46, fill=W)
    d.chord(64, 64, 46, 46, 30, 150, WS)
    d.ring(64, 64, 18, 46, 4, OUT)
    d.line([(18, 64), (110, 64)], 4, OUT, caps=False)
    d.line([(26, 42), (102, 42)], 4, OUT, caps=False)
    d.line([(26, 86), (102, 86)], 4, OUT, caps=False)
    d.line([(64, 18), (64, 110)], 4, OUT, caps=False)


@icon
def ic_STR(d):
    # flexed arm: upper arm, bicep bulge, forearm up, fist
    d.rect(18, 76, 92, 108, W, r=14)
    d.poly([(70, 92), (68, 40), (96, 34), (100, 96)], W)
    d.ell(50, 74, 26, 22, fill=W)
    d.ell(86, 32, 18, 16, fill=W)
    d.rect(18, 98, 92, 108, WS, r=6)
    d.arc(50, 82, 16, 200, 340, 4, OUT)
    d.line([(76, 26), (96, 26)], 3, OUT, caps=False)


@icon
def ic_VIT(d):
    d.poly(heart_pts(64, 64, 2.9), W)
    d.line([(64, 44), (64, 80)], 12, GREEN)
    d.line([(46, 62), (82, 62)], 12, GREEN)


@icon
def ic_END(d):
    d.poly([(72, 14), (32, 70), (60, 70), (48, 114), (98, 52), (70, 52), (86, 14)], (255, 220, 80))
    d.poly([(72, 14), (32, 70), (46, 70), (78, 20)], (255, 244, 190))


@icon
def ic_INT(d):
    d.ell(64, 50, 32, fill=(255, 238, 140))
    d.poly([(44, 68), (84, 68), (78, 88), (50, 88)], (255, 238, 140))
    d.ell(52, 40, 8, 10, fill=(255, 250, 215))
    d.line([(54, 72), (58, 58), (64, 70), (70, 58), (74, 72)], 3.5, (220, 150, 40))
    d.rect(48, 86, 80, 104, WS, r=4)
    d.line([(48, 94), (80, 94)], 3, OUT, caps=False)
    d.ell(64, 106, 7, 5, fill=OUT)


@icon
def ic_LUK(d):
    c, cs = (126, 216, 110), (90, 180, 86)
    d.line([(64, 66), (74, 110)], 7, cs)
    for ang in (0, 90, 180, 270):
        f = frame((64, 60), ang - 90)
        h = heart_pts(0, 0, 1.25)
        pts = [f(-y + 24, x) for x, y in h]
        d.poly(pts, c)
    d.ell(64, 60, 6, fill=cs)


@icon
def ic_CHA(d):
    d.poly([(24, 92), (18, 40), (44, 62), (64, 28), (84, 62), (110, 40), (104, 92)], GOLD)
    d.poly([(64, 28), (84, 62), (110, 40), (104, 92), (64, 92)], (246, 186, 50))
    for x, y in ((18, 38), (64, 26), (110, 38)):
        d.ell(x, y, 6, fill=GOLD)
    d.rect(22, 86, 106, 104, GOLD_D, r=4)
    d.ell(64, 95, 6, fill=RED)
    d.ell(42, 95, 4, fill=BLUE)
    d.ell(86, 95, 4, fill=BLUE)


@icon
def ic_Left(d):
    d.line([(78, 26), (42, 64), (78, 102)], 22, W)


@icon
def ic_Right(d):
    d.line([(50, 26), (86, 64), (50, 102)], 22, W)


@icon
def ic_Up(d):
    d.line([(26, 80), (64, 42), (102, 80)], 22, W)


@icon
def ic_Down(d):
    d.line([(26, 48), (64, 86), (102, 48)], 22, W)


@icon
def ic_Flee(d):
    d.rect(20, 18, 70, 110, W, r=4)
    d.rect(29, 27, 61, 110, OUT)
    d.poly([(29, 27), (50, 34), (50, 110), (29, 110)], WS)
    d.line([(56, 64), (88, 64)], 14, W)
    d.poly([(82, 42), (110, 64), (82, 86)], W)


@icon
def ic_Clock(d):
    d.ell(64, 64, 46, fill=W)
    d.chord(64, 64, 46, 46, 30, 150, WS)
    for a in range(0, 360, 90):
        x, y = 64 + 36 * math.cos(math.radians(a)), 64 + 36 * math.sin(math.radians(a))
        d.ell(x, y, 3.5, fill=OUT)
    d.line([(64, 64), (64, 36)], 6, OUT)
    d.line([(64, 64), (84, 74)], 6, OUT)
    d.ell(64, 64, 5, fill=RED)


@icon
def ic_Scale(d):
    d.line([(64, 32), (64, 100)], 8, W)
    d.rect(38, 98, 90, 110, W, r=4)
    d.line([(20, 38), (108, 38)], 8, W)
    for cx in (26, 102):
        d.line([(cx, 38), (cx - 14, 72)], 2.2, OUT, layer="front", caps=False)
        d.line([(cx, 38), (cx + 14, 72)], 2.2, OUT, layer="front", caps=False)
        d.chord(cx, 70, 18, 14, 0, 180, WS)
        d.rect(cx - 18, 68, cx + 18, 72, W)
    d.ell(64, 30, 7, fill=GOLD)


@icon
def ic_Info(d):
    d.ell(64, 64, 46, fill=W)
    d.chord(64, 64, 46, 46, 30, 150, WS)
    d.ell(64, 40, 8, fill=OUT)
    d.rect(56, 54, 72, 94, OUT, r=5)


@icon
def ic_Skip(d):
    d.poly([(18, 30), (56, 64), (18, 98)], W)
    d.poly([(50, 30), (88, 64), (50, 98)], W)
    d.line([(50, 32), (50, 96)], 3, OUT, caps=False)
    d.rect(90, 30, 106, 98, W, r=4)


@icon
def ic_Play(d):
    d.poly([(36, 22), (106, 64), (36, 106)], W)
    d.poly([(36, 64), (106, 64), (36, 106)], WS)


@icon
def ic_Knife(d):
    f = frame((50, 80), -45)
    d.poly([f(0, -12), f(52, -12), f(66, -10), f(48, 4), f(0, 12)], W)
    d.poly([f(0, 2), f(50, 2), f(48, 4), f(0, 12)], WS)
    d.line([f(-6, 0), f(-34, 0)], 15, (190, 120, 70))
    d.ell(*f(-14, 0), 2.5, fill=OUT)
    d.ell(*f(-26, 0), 2.5, fill=OUT)


@icon
def ic_Bubbles(d):
    for cx, cy, r in ((48, 76, 30), (88, 44, 20), (90, 92, 13)):
        d.ell(cx, cy, r, fill=(190, 230, 255))
        d.ell(cx, cy, r * 0.78, fill=(225, 244, 255))
        d.ell(cx - r * 0.4, cy - r * 0.4, r * 0.22, fill=W)


@icon
def ic_Trophy(d):
    d.ring(30, 46, 11, 13, 7, GOLD_D)
    d.ring(98, 46, 11, 13, 7, GOLD_D)
    d.rect(32, 22, 96, 44, GOLD)
    d.chord(64, 44, 32, 34, 0, 180, GOLD)
    d.chord(64, 44, 32, 34, 40, 140, GOLD_D)
    d.rect(57, 76, 71, 92, GOLD_D)
    d.rect(38, 90, 90, 106, GOLD, r=4)
    d.poly(star_pts(64, 46, 13, 6), W)


@icon
def ic_Book(d):
    d.rect(30, 18, 98, 110, W, r=6)
    d.rect(40, 98, 98, 110, WS, r=3)
    d.line([(44, 103), (94, 103)], 2.5, OUT, caps=False)
    d.rect(30, 18, 44, 110, BLUE, r=5)
    d.rect(54, 36, 88, 52, BLUE, r=3)
    d.line([(56, 64), (86, 64)], 4, WS)


@icon
def ic_Gift(d):
    d.poly(ellipse_pts(48, 32, 16, 10, 25), RED)
    d.poly(ellipse_pts(80, 32, 16, 10, -25), RED)
    d.rect(28, 56, 100, 110, WS, r=4)
    d.rect(28, 56, 100, 100, W, r=4)
    d.rect(20, 40, 108, 60, W, r=4)
    d.rect(57, 40, 71, 110, RED)
    d.ell(64, 38, 8, fill=(200, 60, 60))


@icon
def ic_Skill(d):
    o, m, i = (255, 140, 50), (255, 205, 70), (255, 248, 210)
    d.ell(64, 80, 32, fill=o)
    d.poly([(32, 82), (40, 46), (54, 58), (62, 14), (78, 50), (90, 36), (96, 82)], o)
    d.ell(64, 88, 20, fill=m)
    d.poly([(44, 88), (56, 60), (64, 70), (72, 48), (84, 88)], m)
    d.ell(64, 94, 10, fill=i)


@icon
def ic_Wrench(d):
    f = frame((36, 94), -45)
    d.line([f(0), f(46)], 15, W)
    c = f(58)
    d.ell(c[0], c[1], 22, fill=W)
    g = frame(c, -45)
    d.poly([g(4, -8), g(30, -8), g(30, 8), g(4, 8)], CLEAR)
    d.ell(36, 94, 4, fill=CLEAR)


@icon
def ic_Teleport(d):
    pc = (178, 112, 255)
    d.glow(64, 70, 34, pc, 170)
    d.ring(64, 92, 40, 13, 8, pc)
    d.ring(64, 92, 24, 7, 6, W)
    d.poly([(30, 92), (40, 36), (88, 36), (98, 92)], (220, 196, 255, 0), "main")
    d.sparkle(44, 52, 12)
    d.sparkle(80, 34, 9, (230, 210, 255))
    d.sparkle(78, 66, 7)


@icon
def ic_Robux(d):
    d.poly(star_pts(64, 64, 46, 46, 3, -90), W)
    d.poly(star_pts(64, 64, 46, 46, 3, -90)[3:] + [(64, 64)], WS)
    d.poly(star_pts(64, 64, 28, 28, 3, -90), CLEAR)
    d.rect(56, 56, 72, 72, W)


@icon
def ic_Hand(d):
    for x0, y0, y1 in ((38, 26, 64), (52, 16, 64), (66, 18, 64), (80, 28, 66)):
        d.rect(x0, y0, x0 + 12, y1, W, r=6)
    d.line([(46, 84), (22, 60)], 14, W)
    d.rect(36, 52, 92, 108, W, r=18)
    d.chord(64, 108, 28, 18, 180, 360, WS)
    for x in (51, 65, 79):
        d.line([(x, 40), (x, 58)], 2.6, OUT, caps=False)


@icon
def ic_Water(d):
    c = (110, 186, 255)
    d.ell(64, 76, 32, fill=c)
    d.poly([(34, 66), (64, 14), (94, 66)], c)
    d.chord(64, 76, 32, 32, 20, 160, (80, 150, 235))
    d.poly(ellipse_pts(50, 76, 6, 12, 20), (215, 238, 255))


@icon
def ic_Sound(d):
    d.rect(20, 48, 44, 80, W, r=3)
    d.poly([(38, 48), (66, 24), (66, 104), (38, 80)], W)
    d.poly([(38, 64), (66, 64), (66, 104), (38, 80)], WS)
    d.arc(66, 64, 20, -45, 45, 8, W)
    d.arc(66, 64, 36, -48, 48, 8, W)


@icon
def ic_Home(d):
    d.rect(82, 24, 96, 52, W)
    d.rect(30, 56, 98, 110, W)
    d.rect(30, 102, 98, 110, WS)
    d.rect(54, 78, 74, 110, (236, 150, 80), r=3)
    d.poly([(14, 64), (64, 18), (114, 64), (102, 68), (64, 34), (26, 68)], RED)


@icon
def ic_Eye(d):
    top = [(64 + 48 * t, 64 - 30 * (1 - t * t)) for t in [i / 20 - 1 for i in range(41)]]
    bot = [(64 + 48 * t, 64 + 30 * (1 - t * t)) for t in [1 - i / 20 for i in range(41)]]
    d.poly(top + bot, W)
    d.ell(64, 64, 20, fill=BLUE)
    d.ell(64, 64, 9, fill=OUT)
    d.ell(57, 57, 4.5, fill=W)


@icon
def ic_Hourglass(d):
    d.poly([(34, 26), (94, 26), (70, 64), (94, 102), (34, 102), (58, 64)], W)
    d.poly([(44, 36), (84, 36), (66, 60), (62, 60)], (255, 205, 90))
    d.poly([(42, 102), (64, 80), (86, 102)], (255, 205, 90))
    d.rect(24, 16, 104, 28, (226, 160, 96), r=4)
    d.rect(24, 100, 104, 112, (226, 160, 96), r=4)


@icon
def ic_Sparkle(d):
    d.poly(star_pts(56, 70, 44, 13, 4), W)
    d.poly(star_pts(98, 30, 16, 5, 4), W)
    d.poly(star_pts(100, 92, 10, 3.5, 4), (255, 230, 120))


# ---------------------------------------------------------------------------
# Item icons (full colour, tiered)
# ---------------------------------------------------------------------------
def tcol(t):
    return TIER_COLORS[t]


def tgem(t):
    return "rainbow" if t >= 10 else tcol(t)


def tier_fx(d, t, cx=64, cy=64, r=46, spots=None):
    if t >= 8:
        d.glow(cx, cy, r, tcol(t) if t < 10 else (255, 240, 200), 150 + (t - 8) * 30)
    if t >= 8:
        spots = spots or [(24, 26, 9), (104, 100, 7), (102, 24, 6)]
        for i, (x, y, r2) in enumerate(spots[: t - 7]):
            d.sparkle(x, y, r2, W if t < 10 else RAINBOW[i * 2 % 6])


def item_rod(d, t):
    base, tip = (28, 104), (98, 26)
    ang = math.degrees(math.atan2(tip[1] - base[1], tip[0] - base[0]))
    length = math.hypot(tip[0] - base[0], tip[1] - base[1])
    f = frame(base, ang)
    tier_fx(d, t, 64, 64, 44, [(30, 30, 9), (104, 100, 7), (82, 56, 6)])
    if t <= 2:
        shaft = [(170, 112, 62), (204, 150, 88)][t - 1]
    elif t == 10:
        shaft = (236, 240, 255)
    else:
        shaft = mix(tcol(t), W, 0.1)
    hw0 = 3.2 + t * 0.22
    d.poly([f(0, -hw0), f(length, -1.8), f(length, 1.8), f(0, hw0)], shaft)
    d.poly([f(24, -hw0 * 0.9), f(length, -1.8), f(length, -0.4), f(24, -hw0 * 0.1)], light(shaft, 0.5))
    # guides
    if t >= 4:
        gc = GOLD if t >= 6 else (210, 216, 228)
        for s in (62, 86):
            d.ring(*f(s, -hw0 * 0.6 - 2.5), 2.2, 2.2, 1.8, gc)
    # handle
    grip = BROWN_D if t < 5 else (52, 58, 74)
    d.line([f(-2), f(26)], 9 + t * 0.4, grip)
    if t >= 3:
        for s in (6, 18) if t < 7 else (4, 12, 20):
            d.line([f(s, -6 - t * 0.2), f(s, 6 + t * 0.2)], 2.6, tcol(t) if t < 10 else GOLD, caps=False)
    d.ell(*f(-3), 5 + t * 0.2, fill=GOLD if t >= 6 else (90, 60, 40))
    # reel
    rr = 7 + t * 0.55
    rc = f(30, rr + 3)
    reel = (150, 155, 165) if t <= 2 else (GOLD if t >= 7 else (214, 220, 232))
    d.line([f(30, 3), rc], 4, dark(reel, 0.1))
    d.ell(rc[0], rc[1], rr, fill=dark(reel, 0.2))
    d.ell(rc[0] - 1, rc[1] - 1, rr - 2, fill=reel)
    if t >= 3:
        gem(d, rc[0], rc[1], 2.5 + t * 0.35, tgem(t))
    else:
        d.ell(rc[0], rc[1], 2.5, fill=OUT)
    # line + bobber
    d.line([tip, (tip[0], 84)], 1.8, OUT, layer="front", caps=False)
    top = RED if t < 3 else (tcol(t) if t < 10 else (255, 120, 200))
    d.chord(tip[0], 90, 7, 7, 180, 360, top)
    d.chord(tip[0], 90, 7, 7, 0, 180, W)
    if t >= 8:
        d.sparkle(tip[0], tip[1], 6 + (t - 8))


def hook_metal(t):
    return {1: (128, 134, 146), 2: (178, 184, 196), 3: (210, 140, 80), 4: (214, 224, 240), 8: (255, 204, 60),
            10: (240, 244, 255)}.get(t) or mix((205, 212, 225), tcol(t), 0.6)


def item_hook(d, t):
    tier_fx(d, t, 60, 66, 44, [(30, 28, 8), (100, 90, 7), (100, 30, 6)])
    m = hook_metal(t)
    md = dark(m, 0.3)
    w = 9 + t * 0.2
    d.line([(76, 30), (76, 80)], w, md)
    d.arc(58, 80, 18, 0, 180, w, md)
    d.line([(40, 80), (40, 62)], w, md)
    d.poly([(30, 68), (40, 46), (50, 68)], md)
    d.line([(74, 32), (74, 80)], w * 0.45, m)
    d.arc(58, 80, 19, 20, 170, w * 0.45, m)
    d.line([(38, 78), (38, 64)], w * 0.45, m)
    d.ring(76, 24, 7, 7, 6, md)
    d.arc(76, 24, 7, 160, 290, 3, light(m, 0.5))
    if t >= 3:
        gem(d, 76, 50, 4.5 + t * 0.35, tgem(t))
    if t >= 6:
        gem(d, 76, 70, 3.5 + t * 0.25, tgem(t))
    if t >= 5:
        # little feather flash at the eye
        fc = tcol(t) if t < 10 else (255, 140, 210)
        d.poly(ellipse_pts(90, 30, 12, 5, -30), fc)
        d.poly(ellipse_pts(88, 38, 11, 4.5, 10), light(fc, 0.35))


def worm(d, col, stripe):
    pts = bez((26, 92), (48, 124), (64, 36), (102, 46))
    d.line(pts, 18, col)
    d.line(bez((30, 89), (50, 114), (64, 33), (98, 42)), 5, light(col, 0.45), caps=False)
    for i in (7, 12, 17, 22):
        x, y = pts[i]
        d.ell(x, y, 3, fill=stripe)
    d.ell(97, 44, 2.6, fill=OUT)


def shrimp(d, col):
    cx, cy, R = 62, 68, 26
    angs = [200 + i * 26 for i in range(7)]
    for i, a in enumerate(reversed(angs)):
        r = 14 - (6 - i) * 1.3
        k = 6 - i
        x, y = cx + R * math.cos(math.radians(angs[k])), cy + R * math.sin(math.radians(angs[k]))
        d.ell(x, y, 15 - k * 1.4, fill=col if k % 2 == 0 else dark(col, 0.08))
    a = math.radians(angs[-1] + 18)
    tx, ty = cx + R * math.cos(a), cy + R * math.sin(a)
    d.poly([(tx - 4, ty - 2), (tx + 14, ty + 4), (tx + 6, ty + 18)], dark(col, 0.12))
    hx, hy = cx + R * math.cos(math.radians(angs[0])), cy + R * math.sin(math.radians(angs[0]))
    d.ell(hx - 4, hy - 4, 3, fill=OUT)
    d.line([(hx - 10, hy - 2), (20, 30)], 2, OUT, layer="front", caps=False)
    d.line([(hx - 8, hy + 2), (16, 50)], 2, OUT, layer="front", caps=False)
    for k in range(1, 5):
        x, y = cx + R * math.cos(math.radians(angs[k])), cy + R * math.sin(math.radians(angs[k]))
        d.line([(x, y + 10), (x - 2, y + 18)], 2.2, dark(col, 0.3), layer="front", caps=False)
    d.ell(52, 50, 4, 3, fill=light(col, 0.5))


def crank_lure(d, body, belly, stripe, eye=GOLD):
    d.line([(46, 82), (46, 96)], 2, OUT, layer="front", caps=False)
    d.line([(82, 80), (82, 96)], 2, OUT, layer="front", caps=False)
    for x in (46, 82):
        d.arc(x - 5, 96, 5, 0, 180, 2.6, OUT, layer="front")
        d.arc(x + 5, 96, 5, 0, 180, 2.6, OUT, layer="front")
    d.poly([(96, 62), (112, 48), (112, 78)], stripe if stripe != "rainbow" else RAINBOW[4])
    d.poly([(30, 64), (16, 80), (24, 86), (36, 72)], (190, 226, 255))
    d.ell(62, 62, 36, 21, fill=body)
    d.chord(62, 62, 36, 21, 15, 165, belly)
    if stripe == "rainbow":
        for i, c in enumerate(RAINBOW[:5]):
            d.line([(56 + i * 8, 46), (50 + i * 8, 64)], 4, c)
    else:
        for i in range(3):
            d.line([(58 + i * 12, 46), (52 + i * 12, 62)], 5, stripe)
    d.ell(38, 56, 7, fill=eye)
    d.ell(38, 56, 3.5, fill=OUT)
    d.ell(52, 50, 6, 3, fill=light(body, 0.6))


def item_bait(d, t):
    c = tcol(t)
    tier_fx(d, t, 64, 64, 44)
    if t == 1:
        worm(d, (214, 140, 120), (170, 92, 80))
    elif t == 2:
        worm(d, (240, 110, 130), (110, 200, 110))
    elif t == 3:
        shrimp(d, (255, 150, 112))
    elif t == 4:
        shrimp(d, (90, 214, 214))
    elif t == 5:
        # spoon lure
        d.ring(64, 22, 5, 5, 4, (190, 196, 208))
        d.poly(rot(ellipse_pts(64, 60, 18, 34), 0), (214, 220, 234))
        d.poly(ellipse_pts(64, 64, 12, 24), c)
        d.poly(ellipse_pts(60, 52, 4, 10), light(c, 0.6))
        d.line([(64, 94), (64, 104)], 3, OUT, layer="front", caps=False)
        for dx in (-6, 6):
            d.arc(64 + dx, 104, 6, 0, 180, 3, OUT, layer="front")
    elif t == 6:
        # spinner
        d.line([(30, 30), (100, 92)], 3, (190, 196, 208))
        d.poly(ellipse_pts(50, 44, 22, 12, 40), c)
        d.poly(ellipse_pts(46, 40, 10, 5, 40), light(c, 0.55))
        for i, (x, y) in enumerate(((70, 64), (78, 71), (86, 78))):
            d.ell(x, y, 6, fill=[RED, GOLD, RED][i])
        d.poly(ellipse_pts(98, 92, 8, 14, -40), (255, 220, 120))
    elif t == 7:
        crank_lure(d, c, (255, 220, 210), dark(c, 0.35))
    elif t == 8:
        crank_lure(d, (255, 206, 60), (255, 244, 180), (230, 140, 30), RED)
    elif t == 9:
        # glowing squid jig
        d.poly([(40, 30), (88, 30), (96, 64), (32, 64)], c)
        d.chord(64, 30, 24, 18, 180, 360, c)
        for i, x in enumerate((36, 48, 60, 72, 84, 94)):
            d.line([(x - 2 if x < 64 else x, 62), (x - 6 + (i % 2) * 8, 98)], 6, light(c, 0.3) if i % 2 else c)
        d.ell(52, 50, 6, fill=W)
        d.ell(76, 50, 6, fill=W)
        d.ell(53, 51, 3, fill=OUT)
        d.ell(77, 51, 3, fill=OUT)
        d.ell(56, 26, 6, 4, fill=light(c, 0.6))
    else:
        crank_lure(d, (244, 246, 255), (255, 255, 255), "rainbow", (255, 120, 200))


def item_groundbait(d, t):
    c = tcol(t)
    mash = mix((150, 100, 60), c if t < 10 else (255, 200, 120), 0.45 if t > 1 else 0.1)
    rng = random.Random("gb%d" % t)
    tier_fx(d, t, 64, 64, 46)
    if t <= 5:
        bowl = (196, 136, 82) if t <= 3 else (236, 240, 248)
        d.chord(64, 68, 36, 24, 180, 360, mash)
        d.chord(64, 68, 36, 24, 200, 250, light(mash, 0.3))
        for _ in range(5 + t):
            d.ell(rng.uniform(40, 88), rng.uniform(52, 64), rng.uniform(2, 3.5), fill=light(mash, 0.45))
        d.chord(64, 68, 44, 40, 0, 180, bowl)
        d.chord(64, 68, 44, 40, 50, 130, dark(bowl, 0.15))
        d.rect(16, 62, 112, 74, light(bowl, 0.2), r=6)
        if t >= 3:
            d.line([(30, 86), (98, 86)], 5, c, caps=False) if t >= 4 else None
            d.ell(64, 92, 6, fill=c)
    else:
        sack = (222, 186, 124)
        d.rect(26, 50, 102, 112, sack, r=24)
        d.rect(66, 50, 102, 112, dark(sack, 0.12), r=24)
        d.rect(66, 50, 80, 90, dark(sack, 0.12))
        d.poly([(36, 54), (92, 54), (102, 30), (26, 30)], sack)
        d.ell(64, 30, 38, 9, fill=dark(sack, 0.25))
        d.ell(64, 30, 32, 6, fill=mash)
        d.chord(64, 28, 26, 16, 180, 360, mash)
        for _ in range(4 + t):
            d.ell(rng.uniform(46, 82), rng.uniform(16, 28), rng.uniform(2, 3.5),
                  fill=light(mash, 0.5) if t < 10 else RAINBOW[rng.randrange(6)])
        d.rect(34, 50, 94, 60, c if t < 10 else GOLD, r=4)
        gem(d, 64, 84, 8 + (t - 6), tgem(t))


def scale_shape(d, cx, cy, s, col):
    pts = [(cx + x * s, cy + y * s) for x, y in
           [(0, 30)] + [(26 * math.cos(math.radians(a)), -4 + 26 * math.sin(math.radians(a))) for a in
                        range(160, 381, 10)]]
    d.poly(pts, dark(col, 0.12))
    inner = [(cx + x * s * 0.86, cy - 2 * s + y * s * 0.86) for x, y in
             [(0, 30)] + [(26 * math.cos(math.radians(a)), -4 + 26 * math.sin(math.radians(a))) for a in
                          range(160, 381, 10)]]
    d.poly(inner, col)
    for k in (0.55, 0.85):
        d.arc(cx, cy + 22 * s, 30 * s * k, 230, 310, 2.4 * s, light(col, 0.55))
    d.ell(cx - 9 * s, cy - 14 * s, 5 * s, 3.5 * s, fill=light(col, 0.75))


def item_material(d, t):
    c = tcol(t)
    if t <= 2:
        scale_shape(d, 64, 62, 1.5, mix(c, (150, 200, 230), 0.25) if t == 1 else c)
    elif t <= 4:
        scale_shape(d, 64, 40, 0.95, dark(c, 0.15))
        scale_shape(d, 40, 76, 0.95, c)
        scale_shape(d, 88, 76, 0.95, c)
    else:
        tier_fx(d, t, 64, 64, 46)
        if t >= 7:
            d.chord(64, 104, 42, 14, 180, 360, (130, 136, 150))
        if t <= 6:
            crystal(d, 64, 112, 38 + (t - 5) * 4, 92, 0, c)
        else:
            col = tgem(t)
            crystal(d, 44, 106, 24, 56, -24, col)
            crystal(d, 86, 106, 24, 60, 24, col)
            crystal(d, 64, 110, 32, 90, 0, col)
            if t >= 8:
                crystal(d, 70, 112, 14, 30, 40, col)


ITEM_SPECIAL = {}


def item(name):
    def deco(fn):
        ITEM_SPECIAL[name] = fn
        return fn
    return deco


@item("Armor_1")
def it_armor1(d):
    chestplate(d, (182, 120, 70), (120, 78, 44))


@item("Armor_2")
def it_armor2(d):
    chestplate(d, (176, 186, 202), (120, 128, 146))


@item("Armor_3")
def it_armor3(d):
    chestplate(d, (255, 204, 70), (230, 140, 40), RED)


@item("Armor_4")
def it_armor4(d):
    d.glow(64, 64, 44, (110, 220, 240), 140)
    chestplate(d, (120, 222, 240), (180, 110, 255), (180, 110, 255))
    d.sparkle(102, 24, 7)


@item("Charm_1")
def it_charm1(d):
    amulet(d, (110, 210, 110), (196, 204, 220))


@item("Charm_2")
def it_charm2(d):
    amulet(d, (80, 160, 255), (196, 204, 220))


@item("Charm_3")
def it_charm3(d):
    amulet(d, (180, 90, 255), GOLD)


@item("Charm_4")
def it_charm4(d):
    d.glow(64, 76, 34, (255, 160, 40), 160)
    amulet(d, (255, 150, 40), GOLD)
    d.sparkle(98, 56, 7)


@item("Potion_Small")
def it_potion_s(d):
    flask(d, 64, 84, 24, (240, 70, 90), (232, 244, 255), BROWN, 8)


@item("Potion_Large")
def it_potion_l(d):
    flask(d, 64, 74, 34, (240, 70, 90), (232, 244, 255), GOLD, 11)
    d.rect(48, 72, 80, 90, (255, 240, 200), r=3)
    d.line([(64, 75), (64, 87)], 3.5, RED, caps=False)
    d.line([(58, 81), (70, 81)], 3.5, RED, caps=False)


@item("Waste")
def it_waste(d):
    f = frame((64, 66), -20)
    can = [f(-34, -20), f(30, -20), f(34, -12), f(30, 20), f(-34, 20)]
    d.poly(can, (160, 170, 180))
    d.poly([f(-14, -20), f(8, -20), f(8, 20), f(-14, 20)], (200, 110, 80))
    d.poly([f(-34, 6), f(30, 6), f(30, 20), f(-34, 20)], (130, 140, 150))
    d.poly(ellipse_pts(*f(-34, 0), 7, 20, -20), (110, 118, 128))
    d.ell(*f(20, -8), 4, fill=(150, 100, 60))
    d.ell(*f(-24, 10), 3, fill=(150, 100, 60))
    # fish bone
    d.line([(28, 104), (78, 104)], 3.5, (236, 236, 220), layer="front")
    for x in (40, 50, 60, 70):
        d.line([(x, 96), (x, 112)], 2.5, (236, 236, 220), layer="front")
    d.poly([(78, 104), (90, 96), (90, 112)], (236, 236, 220), "front")
    d.ell(24, 104, 6, fill=(236, 236, 220), layer="front")


@item("Wheat")
def it_wheat(d):
    for x, ang, s in ((48, -104, 0.95), (80, -76, 0.95), (64, -90, 1.05)):
        wheat_stalk(d, x if x != 64 else 64, 112, ang, (250, 206, 90), (214, 160, 60), 4, s)
    d.rect(52, 88, 76, 96, (200, 120, 60), r=3)


@item("Junk_Shoe")
def it_shoe(d):
    leather = (150, 96, 58)
    d.poly([(40, 22), (74, 22), (74, 70), (106, 78), (112, 98), (24, 98), (30, 60)], leather)
    d.poly([(40, 22), (52, 22), (48, 70), (30, 70)], light(leather, 0.2))
    d.rect(22, 94, 114, 108, (70, 52, 40), r=5)
    for y in (36, 48, 60):
        d.line([(66, y), (80, y + 4)], 3, (230, 220, 190))
    d.ell(92, 88, 5, fill=OUT)
    d.rect(36, 74, 52, 88, (120, 140, 90), r=2)
    d.poly(ellipse_pts(104, 30, 5, 8), (120, 190, 255))


def draw_item(d, name):
    m = re.match(r"^(Rod|Hook|Bait|GroundBait|Material)_(\d+)$", name)
    if m:
        t = int(m.group(2))
        if t not in TIER_COLORS:
            raise SystemExit("No rarity colour for tier %d (item %s)" % (t, name))
        {"Rod": item_rod, "Hook": item_hook, "Bait": item_bait, "GroundBait": item_groundbait,
         "Material": item_material}[m.group(1)](d, t)
    elif name in ITEM_SPECIAL:
        ITEM_SPECIAL[name](d)
    else:
        raise SystemExit("ERROR: no drawing function for item icon '%s' - add one to generate_icons.py" % name)


# ---------------------------------------------------------------------------
# Lua parsing
# ---------------------------------------------------------------------------
def read(path):
    with open(path, encoding="utf-8") as fh:
        return fh.read()


def strip_comments(src):
    return re.sub(r"--[^\n]*", "", src)


def parse_icon_names():
    src = strip_comments(read(ICONS_LUA))
    m = re.search(r"Icons\.Names\s*=\s*\{(.*?)\n\}", src, re.S)
    if not m:
        raise SystemExit("ERROR: could not find 'Icons.Names = {' in " + ICONS_LUA)
    names = re.findall(r'"([^"]+)"', m.group(1))
    for extra in EXTRA_ICON_NAMES:
        if extra not in names:
            names.append(extra)
    return names


def parse_item_names():
    src = strip_comments(read(ITEMS_LUA))
    m = re.search(r"for\s+_\s*,\s*prefix\s+in\s*\{([^}]*)\}\s*do\s*for\s+tier\s*=\s*1\s*,\s*(\d+)", src, re.S)
    m2 = re.search(r"for\s+_\s*,\s*id\s+in\s*\{(.*?)\}", src, re.S)
    if not m or not m2:
        raise SystemExit("ERROR: could not parse ItemIcons.Names in " + ITEMS_LUA)
    names = []
    for prefix in re.findall(r'"([^"]+)"', m.group(1)):
        for t in range(1, int(m.group(2)) + 1):
            names.append(prefix + str(t))
    names += re.findall(r'"([^"]+)"', m2.group(1))
    return names


def parse_tier_colors():
    src = read(RARITIES_LUA)
    colors = {}
    for tier, r, g, b in re.findall(
            r"Tier\s*=\s*(\d+).*?Color\s*=\s*Color3\.fromRGB\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*\)", src, re.S):
        colors[int(tier)] = (int(r), int(g), int(b))
    if len(colors) < 10:
        raise SystemExit("ERROR: expected 10 rarity colours in " + RARITIES_LUA)
    return colors


TIER_COLORS = {}


# ---------------------------------------------------------------------------
# Atlas + preview
# ---------------------------------------------------------------------------
def build_atlas(names, draw_fn):
    atlas = Image.new("RGBA", (CELL * COLS, CELL * COLS), CLEAR)
    for i, name in enumerate(names):
        d = D()
        draw_fn(d, name)
        atlas.paste(d.finish(), ((i % COLS) * CELL, (i // COLS) * CELL))
    return atlas


def build_preview(atlas, names, badge):
    lab = 16
    pw, ph = CELL + 8, CELL + lab + 8
    img = Image.new("RGB", (pw * COLS, ph * ((len(names) + COLS - 1) // COLS)), (70, 110, 170))
    dr = ImageDraw.Draw(img)
    font = ImageFont.load_default()
    for i, name in enumerate(names):
        x, y = (i % COLS) * pw + 4, (i // COLS) * ph + 4
        for cy in range(0, CELL, 16):
            for cx in range(0, CELL, 16):
                if (cx // 16 + cy // 16) % 2 == 0:
                    dr.rectangle([x + cx, y + cy, x + cx + 15, y + cy + 15], fill=(84, 126, 186))
        if badge:
            hue = [(70, 150, 230), (240, 150, 50), (90, 180, 110), (200, 90, 90), (150, 100, 220)][i % 5]
            dr.ellipse([x + 4, y + 4, x + CELL - 4, y + CELL - 4], fill=hue)
        cell = atlas.crop(((i % COLS) * CELL, (i // COLS) * CELL, (i % COLS + 1) * CELL, (i // COLS + 1) * CELL))
        img.paste(cell, (x, y), cell)
        dr.text((x + 2, y + CELL + 2), "%d %s" % (i + 1, name), fill=(255, 255, 255), font=font)
    return img


def fit(names, label):
    """The atlas has 8x8 = 64 cells; names after the 64th stay emoji-only in game."""
    cap = COLS * COLS
    if len(names) > cap:
        print("NOTE: %s.Names has %d names; only the first %d fit in the atlas. Skipped (emoji only): %s"
              % (label, len(names), cap, ", ".join(names[cap:])))
    return names[:cap]


def main():
    global TIER_COLORS
    TIER_COLORS = parse_tier_colors()
    icon_names = fit(parse_icon_names(), "Icons")
    item_names = fit(parse_item_names(), "ItemIcons")

    missing = [n for n in icon_names if n not in ICONS]
    if missing:
        raise SystemExit("ERROR: no drawing function for icon(s): %s - add ic_<Name> to generate_icons.py"
                         % ", ".join(missing))

    os.makedirs(OUT_DIR, exist_ok=True)
    icons = build_atlas(icon_names, lambda d, n: ICONS[n](d))
    icons.save(os.path.join(OUT_DIR, "icons_atlas.png"))
    build_preview(icons, icon_names, True).save(os.path.join(OUT_DIR, "preview_icons.png"))
    print("icons_atlas.png: %d icons" % len(icon_names))

    items = build_atlas(item_names, draw_item)
    items.save(os.path.join(OUT_DIR, "items_atlas.png"))
    build_preview(items, item_names, False).save(os.path.join(OUT_DIR, "preview_items.png"))
    print("items_atlas.png: %d icons" % len(item_names))


if __name__ == "__main__":
    main()
