"""Chalk-doodle art for the "living chalk drawing" identity (vertical slice).

Everything is drawn in code with cairo, then a chalk grain is pressed into the alpha so fills look rubbed
and lines look like real chalk on slate. Usage: python3 art/doodle.py <out_dir>
"""
import math
import random
import sys

import cairocffi as cairo
import numpy as np

SLATE = (0x2F, 0x4A, 0x40)
CHALK = (0xF1, 0xEE, 0xE4)
INK = (0x2A, 0x21, 0x38)
PAL = {
    "steel": "#CFD6E2", "knight": "#8EC9E8", "plume": "#F2A7A0", "skin": "#F6D7BF", "boot": "#7C8DB5",
    "gold": "#F3D98B", "wood": "#D9A46C", "wood_dark": "#B27E4E", "leaf": "#9ED29B", "leaf_dark": "#6FB27A",
    "trunk": "#C79A6B", "rock": "#BDB6CF", "rock_dark": "#958DAE", "grass": "#A6D99A", "sand": "#F2DFAE",
    "path": "#F3D98B", "cape": "#C9B6E8",
}


def rgb(hex_or_tuple, a=1.0):
    if isinstance(hex_or_tuple, str):
        h = hex_or_tuple.lstrip("#")
        r, g, b = (int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))
    else:
        r, g, b = (c / 255 for c in hex_or_tuple)
    return r, g, b, a


class Sheet:
    """Two layers: fills (rubbed chalk) and lines (chalk strokes); grain is applied per layer."""

    def __init__(self, w, h, seed=1):
        self.w, self.h = w, h
        self.fill = cairo.ImageSurface(cairo.FORMAT_ARGB32, w, h)
        self.line = cairo.ImageSurface(cairo.FORMAT_ARGB32, w, h)
        self.f = cairo.Context(self.fill)
        self.l = cairo.Context(self.line)
        for c in (self.f, self.l):
            c.set_line_cap(cairo.LINE_CAP_ROUND)
            c.set_line_join(cairo.LINE_JOIN_ROUND)
        self.rng = random.Random(seed)

    def j(self, v):
        return v + self.rng.uniform(-1, 1)

    def _trace(self, c, pts, closed, wobble):
        p = [(x + self.rng.uniform(-wobble, wobble), y + self.rng.uniform(-wobble, wobble)) for x, y in pts]
        c.move_to(*p[0])
        for q in p[1:]:
            c.line_to(*q)
        if closed:
            c.close_path()

    def shape(self, pts, color, line=CHALK, width=4.0, shade=None, closed=True):
        """Rubbed fill, optional hatch shade on the right/bottom, then a doubled chalk outline."""
        if color is not None:
            self.f.set_source_rgba(*rgb(color))
            self._trace(self.f, pts, True, 0.6)
            self.f.fill()
            if shade is not None:
                self._hatch(pts, shade)
        if line is not None:
            for k in range(2):
                self.l.set_source_rgba(*rgb(line, 0.9 if k == 0 else 0.55))
                self.l.set_line_width(width * (1.0 if k == 0 else 0.6))
                self._trace(self.l, pts, closed, 1.1 + k * 0.8)
                self.l.stroke()

    def stroke(self, pts, line=CHALK, width=4.0, alpha=0.95):
        for k in range(2):
            self.l.set_source_rgba(*rgb(line, alpha if k == 0 else alpha * 0.5))
            self.l.set_line_width(width * (1.0 if k == 0 else 0.6))
            self._trace(self.l, pts, False, 0.9 + k * 0.7)
            self.l.stroke()

    def dot(self, x, y, r, color):
        self.l.set_source_rgba(*rgb(color))
        self.l.arc(self.j(x), self.j(y), r, 0, math.tau)
        self.l.fill()

    def _hatch(self, pts, shade):
        xs = [p[0] for p in pts]
        ys = [p[1] for p in pts]
        cx = (min(xs) + max(xs)) / 2
        c = self.f
        c.save()
        self._trace(c, pts, True, 0)
        c.clip()
        w, h = max(xs) - min(xs), max(ys) - min(ys)
        c.move_to(cx + w * 0.05, min(ys) - 8)
        c.line_to(max(xs) + 8, min(ys) - 8)
        c.line_to(max(xs) + 8, max(ys) + 8)
        c.line_to(min(xs) - 8, max(ys) + 8)
        c.line_to(min(xs) - 8, max(ys) - h * 0.3)
        c.close_path()
        c.clip()
        c.set_source_rgba(*rgb(shade, 0.7))
        c.set_line_width(2.4)
        span = w + h
        for t in np.arange(-span * 0.5, span, 9.0):
            x0 = cx + t * 0.45
            c.move_to(x0 + self.rng.uniform(-2, 2), min(ys) - 4)
            c.line_to(x0 - (max(ys) - min(ys)) * 0.5 + self.rng.uniform(-2, 2), max(ys) + 4)
        c.stroke()
        c.restore()

    def image(self, grain_seed=3):
        """Composite with chalk grain pressed into each layer's alpha; returns RGBA uint8."""
        out = np.zeros((self.h, self.w, 4), np.float32)
        rng = np.random.default_rng(grain_seed)
        fine = rng.random((self.h, self.w)).astype(np.float32)
        coarse = np.kron(rng.random((self.h // 4 + 1, self.w // 4 + 1)), np.ones((4, 4)))[: self.h, : self.w]
        tooth = 0.55 * fine + 0.45 * coarse
        for surf, lo, hi in ((self.fill, 0.62, 1.0), (self.line, 0.35, 1.0)):
            surf.flush()
            a = np.frombuffer(surf.get_data(), np.uint8).reshape(self.h, self.w, 4).astype(np.float32) / 255
            bgr, alpha = a[..., :3], a[..., 3:4]
            col = np.where(alpha > 0, bgr / np.maximum(alpha, 1e-4), 0)[..., ::-1]
            keep = np.clip((tooth - (1 - hi)) / (hi - lo + 1e-4) + lo, 0, 1)[..., None]
            alpha = alpha * np.where(alpha > 0, keep, 0)
            out[..., :3] = col * alpha + out[..., :3] * (1 - alpha)
            out[..., 3:4] = alpha + out[..., 3:4] * (1 - alpha)
        rgb_ = np.where(out[..., 3:4] > 0, out[..., :3] / np.maximum(out[..., 3:4], 1e-4), 0)
        return np.dstack([rgb_ * 255, out[..., 3:4] * 255]).clip(0, 255).astype(np.uint8)


def blob(circles, size, step=3):
    """Outline of a union of circles (cx, cy, r) as one polygon, so canopies read as one shape."""
    import cv2
    mask = np.zeros((size[1], size[0]), np.uint8)
    for cx, cy, r in circles:
        cv2.circle(mask, (int(cx), int(cy)), int(r), 255, -1, cv2.LINE_AA)
    contours, _ = cv2.findContours(mask, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE)
    c = max(contours, key=cv2.contourArea)[::step, 0]
    return [(float(x), float(y)) for x, y in c] + [(float(c[0][0]), float(c[0][1]))]


def ellipse(cx, cy, rx, ry, n=36, a0=0.0, a1=math.tau):
    return [(cx + rx * math.cos(a0 + (a1 - a0) * i / n), cy + ry * math.sin(a0 + (a1 - a0) * i / n)) for i in range(n + 1)]


def rrect(x, y, w, h, r=10):
    pts = []
    for cx, cy, a in ((x + w - r, y + r, -math.pi / 2), (x + w - r, y + h - r, 0), (x + r, y + h - r, math.pi / 2), (x + r, y + r, math.pi)):
        pts += ellipse(cx, cy, r, r, 6, a, a + math.pi / 2)
    return pts


def hero(angle, frame=0, colours=None, seed=0):
    """Chibi knight; angle 0 faces the camera, pi/2 faces screen-right, pi faces away."""
    pal = dict(PAL, **(colours or {}))
    s = Sheet(256, 256, seed=seed * 31 + int(angle * 10) + frame)
    f, side = math.cos(angle), math.sin(angle)
    bob = (0, -4, 0, -4)[frame % 4]
    step = (0, 7, 0, -7)[frame % 4]
    cx = 128
    # ground shadow keeps the billboard planted
    s.f.set_source_rgba(0.08, 0.14, 0.12, 0.45)
    s.f.save(); s.f.translate(cx, 238); s.f.scale(1, 0.28); s.f.arc(0, 0, 50, 0, math.tau); s.f.restore(); s.f.fill()
    cape = [(cx - 34, 156 + bob), (cx + 34, 156 + bob), (cx + 46 - side * 14, 222), (cx - 46 - side * 14, 222)]
    if f > -0.2:
        s.shape(cape, pal["cape"], shade="#A894CF")
    # legs + boots, visible below the tunic
    for k, d in ((-1, step), (1, -step)):
        lx = cx + k * 15 * max(abs(f), 0.4) + side * 6 * k * 0
        s.shape(rrect(lx - 12, 200 + d * 0.4, 24, 32 - abs(d) * 0.3, 9), pal["boot"], width=3.5)
    # arms (mitts) — the far arm first
    for k in (-1, 1):
        ax = cx + k * 44 * max(abs(f), 0.3) + side * 8
        if abs(side) > 0.6 and k * side < 0:
            continue
        s.shape(ellipse(ax, 182 + bob + (step if k > 0 else -step) * 0.4, 13, 15, 16), pal["steel"], width=3.5)
    s.shape([(cx - 32, 152 + bob), (cx + 32, 152 + bob), (cx + 40, 206 + bob), (cx - 40, 206 + bob)], pal["knight"], shade="#6FAFD3")
    s.stroke([(cx - 38, 190 + bob), (cx + 38, 190 + bob)], line=pal["gold"], width=6)
    s.dot(cx + side * 20, 190 + bob, 6, pal["gold"])
    if f < -0.2:
        s.shape([(cx - 40, 150 + bob), (cx + 40, 150 + bob), (cx + 50, 224), (cx - 50, 224)], pal["cape"], shade="#A894CF")
    if abs(side) > 0.3:
        sx = cx + (50 if side > 0 else -50)
        s.shape([(sx - 5, 150 + bob), (sx + 5, 150 + bob), (sx + 5, 210 + bob), (sx, 220 + bob), (sx - 5, 210 + bob)], pal["steel"], width=3)
        s.stroke([(sx - 13, 160 + bob), (sx + 13, 160 + bob)], line=pal["gold"], width=6)
    # helmet: big round head, crest of three feathers
    hy = 104 + bob
    px = cx - side * 14
    for k, (dx, h) in enumerate(((-14, 40), (0, 52), (14, 40))):
        s.shape(ellipse(px + dx * max(abs(f), 0.4), hy - 58 - h * 0.45, 11, h * 0.5, 18), pal["plume"], width=3.5)
    s.shape(ellipse(cx, hy, 62, 57), pal["steel"], shade="#A9B3C6")
    if f > -0.15:
        vx = cx + side * 30
        vw = 44 * max(f, 0.42)
        s.shape(rrect(vx - vw, hy - 10, vw * 2, 38, 16), "#3B3550", line=CHALK, width=3.5)
        for k in (-1, 1):
            if f < 0.35 and k * side < 0:
                continue
            ex = vx + k * vw * (0.45 if f > 0.35 else 0.0)
            s.dot(ex, hy + 9, 8, "#FFFFFF")
            s.dot(ex + side * 3, hy + 10, 4, INK)
        if f > 0.5:
            for k in (-1, 1):
                s.dot(vx + k * vw * 1.12, hy + 26, 7, "#F2A7A0")
    else:
        for k in (-1, 0, 1):
            s.stroke([(cx + k * 22, hy - 30), (cx + k * 25, hy + 30)], line="#A9B3C6", width=4)
    return s.image(seed + 7)


def chest(seed=0, open_=False):
    s = Sheet(256, 256, seed)
    s.shape(rrect(40, 118, 176, 106, 12), PAL["wood"], shade=PAL["wood_dark"])
    s.shape([(36, 120), (220, 120), (208, 70), (48, 70)], PAL["wood"], shade=PAL["wood_dark"])
    for x in (74, 182):
        s.stroke([(x, 72), (x, 222)], line=PAL["gold"], width=9)
    s.shape(rrect(112, 112, 32, 38, 6), PAL["gold"], width=3.5)
    s.dot(128, 128, 5, INK)
    for k in range(3):
        s.stroke([(54 + k * 6, 160 + k * 18), (96 + k * 6, 160 + k * 18)], line=PAL["wood_dark"], width=3, alpha=0.7)
    return s.image(seed + 11)


def tree(seed=0):
    s = Sheet(256, 320, seed)
    s.shape([(112, 316), (120, 190), (138, 190), (148, 316)], PAL["trunk"], shade="#A87C52")
    rng = random.Random(seed)
    circles = [(90 + rng.uniform(-6, 6), 150, 56), (166 + rng.uniform(-6, 6), 146, 58), (128, 96, 68), (128, 170, 60)]
    s.shape(blob(circles, (256, 320)), PAL["leaf"], shade=PAL["leaf_dark"], width=5)
    for k in range(5):
        x, y = rng.uniform(80, 176), rng.uniform(80, 180)
        s.stroke(ellipse(x, y, 10, 6, 10, 0.3, 2.6), line="#D8F2C8", width=3, alpha=0.8)
    return s.image(seed + 5)


def rock(seed=0):
    s = Sheet(256, 192, seed)
    s.shape([(30, 176), (44, 104), (98, 62), (162, 58), (214, 100), (230, 176)], PAL["rock"], shade=PAL["rock_dark"])
    s.stroke([(98, 62), (118, 120), (96, 176)], line=CHALK, width=3, alpha=0.6)
    return s.image(seed + 3)


def island(size=1024, seed=4):
    """Top-down island drawn on transparent ground: sand rim, grass, a chalk path, a white chalk coastline."""
    s = Sheet(size, size, seed)
    rng = random.Random(seed)
    c, n = size / 2, 48
    base = [c * (0.78 + 0.1 * math.sin(i * 0.9 + 1.3) + 0.05 * math.sin(i * 2.3)) for i in range(n)]
    rim = [(c + base[i] * math.cos(i / n * math.tau), c + base[i] * math.sin(i / n * math.tau)) for i in range(n)]
    grass = [(c + (base[i] - 46) * math.cos(i / n * math.tau), c + (base[i] - 46) * math.sin(i / n * math.tau)) for i in range(n)]
    s.shape(rim + [rim[0]], PAL["sand"], width=7)
    s.shape(grass + [grass[0]], PAL["grass"], line="#DDF3CF", width=4)
    path = [(c - 360, c + 120), (c - 180, c + 60), (c, c + 40), (c + 160, c - 40), (c + 330, c - 160)]
    for k in range(-14, 15, 7):
        s.stroke([(x, y + k) for x, y in path], line=PAL["path"], width=12, alpha=0.9)
    for _ in range(70):
        x, y = rng.uniform(c - 330, c + 330), rng.uniform(c - 330, c + 330)
        if (x - c) ** 2 + (y - c) ** 2 < 300 ** 2:
            s.stroke([(x, y), (x + 5, y - 12), (x + 10, y)], line="#7FBF7A", width=3, alpha=0.8)
    return s.image(seed + 2)


def sea(size=512, seed=9):
    s = Sheet(size, size, seed)
    rng = random.Random(seed)
    for _ in range(26):
        x, y = rng.uniform(0, size), rng.uniform(0, size)
        pts = [(x + t * 9, y + 6 * math.sin(t * 0.9)) for t in range(9)]
        s.stroke(pts, line="#A9DCC6", width=3, alpha=0.55)
    return s.image(seed)


def bridge(seed=6):
    """The player's chalk bridge: the brightest thing on screen."""
    s = Sheet(512, 128, seed)
    for k in range(4):
        y = 30 + k * 22
        s.stroke([(10, y), (170, y - 3), (340, y + 3), (502, y)], line="#FFFBEF", width=10, alpha=1.0)
    for x in range(20, 500, 44):
        s.stroke([(x, 22), (x + 6, 106)], line="#FFF4C2", width=7, alpha=1.0)
    return s.image(seed)


def cloud(seed=12):
    s = Sheet(384, 192, seed)
    s.shape(blob([(110, 120, 52), (180, 96, 66), (260, 118, 54), (190, 140, 48)], (384, 192)), "#E9F1EC", line=CHALK, width=4)
    return s.image(seed)


def shadow(seed=13):
    """Soft scribbled contact shadow, laid flat under every doodle."""
    s = Sheet(256, 128, seed)
    s.f.set_source_rgba(0.06, 0.12, 0.10, 0.55)
    s.f.save(); s.f.translate(128, 64); s.f.scale(1, 0.46); s.f.arc(0, 0, 118, 0, math.tau); s.f.restore(); s.f.fill()
    for k in range(9):
        y = 30 + k * 8
        s.stroke([(60 + k * 3, y), (196 - k * 3, y + 4)], line="#1E322B", width=3, alpha=0.5)
    return s.image(seed)


def panel(w=96, h=96, seed=2):
    s = Sheet(w, h, seed)
    s.f.set_source_rgba(*rgb(SLATE, 0.96))
    s.f.rectangle(0, 0, w, h)
    s.f.fill()
    s.shape(rrect(5, 5, w - 10, h - 10, 10), None, width=3.5)
    return s.image(seed)


def save(img, path):
    import cv2
    cv2.imwrite(path, cv2.cvtColor(img, cv2.COLOR_RGBA2BGRA))


if __name__ == "__main__":
    out = sys.argv[1] if len(sys.argv) > 1 else "art/doodle"
    import os
    os.makedirs(out, exist_ok=True)
    # 8 facings x 4 walk frames, one 2048x1024 atlas (256 px cells), row = facing, column = frame
    atlas = np.zeros((256 * 8, 256 * 4, 4), np.uint8)
    for d in range(8):
        for fr in range(4):
            atlas[d * 256:(d + 1) * 256, fr * 256:(fr + 1) * 256] = hero(d * math.tau / 8, fr, seed=d)
    save(atlas, f"{out}/knight_atlas.png")
    save(hero(math.tau / 8 * 7, 0, seed=1), f"{out}/knight.png")
    save(chest(1), f"{out}/chest.png")
    save(tree(2), f"{out}/tree.png")
    save(tree(8), f"{out}/tree_b.png")
    save(rock(3), f"{out}/rock.png")
    save(island(), f"{out}/island.png")
    save(sea(), f"{out}/sea.png")
    save(bridge(), f"{out}/bridge.png")
    save(panel(), f"{out}/panel.png")
    save(cloud(), f"{out}/cloud.png")
    save(shadow(), f"{out}/shadow.png")
