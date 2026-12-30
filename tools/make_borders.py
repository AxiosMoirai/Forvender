"""Draws the borders of the larger boxes, all by us: python3 tools/make_borders.py <Art folder>
For each theme and class a corner (one 64 x 64 cell of borders.tga, for the top left; the addon turns it for the others) and
an edge that repeats (edge_<name>.tga, 64 x 16). Both are grey and get their colour in the game. 2 pixels are 1 unit; a corner
reaches 10 units out of the box, and an edge has the box's edge in its middle."""
import math, os, sys
from PIL import Image, ImageDraw, ImageFilter, ImageChops
import numpy as np

OVER = 16
K = 2 * OVER
ORDER = ["forever", "night", "goblin", "map", "tide", "warrior", "paladin", "hunter",
         "rogue", "priest", "shaman", "mage", "warlock", "druid"]
R2 = math.sqrt(2)
def dia(u, v): return ((u + v) / R2, (u - v) / R2)      # u: from the corner into the box, v: across


class Cell:
    def __init__(self, w=64, h=64, left=10, top=10, scale=1.0):
        self.size, self.at, self.k, self.mid = (w, h), (left, top), scale, (1.5, 1.5) if h == 64 else (0, 0)
        n = (w * OVER, h * OVER)
        self.mask, self.shade, self.motif = Image.new("L", n), Image.new("L", n, 255), Image.new("L", n)
    def px(self, x, y): return tuple((m + (q - m) * self.k + a) * K for q, m, a in zip((x, y), self.mid, self.at))
    def shape(self, draw, light, motif=True):
        m = Image.new("L", self.mask.size); draw(ImageDraw.Draw(m))
        self.shade.paste(round(light * 255), mask=m); self.mask = ImageChops.lighter(self.mask, m)
        if motif: self.motif = ImageChops.lighter(self.motif, m)
    def cut(self, points, light=.12): self.shape(lambda d: d.polygon([self.px(*p) for p in points], 255), light)
    def poly(self, points, light=.9, motif=True): self.shape(lambda d: d.polygon([self.px(*p) for p in points], 255), light, motif)
    def dpoly(self, points, light=.9): self.poly([dia(*p) for p in points], light)
    def both(self, points, a=.95, b=.68):                # one half and its mirror image, lit from the left
        self.dpoly(points, b); self.dpoly([(u, -v) for u, v in points], a)
    def disc(self, x, y, r, light=.9, motif=True):
        (a, b), (c, d_) = self.px(x - r, y - r), self.px(x + r, y + r); self.shape(lambda d: d.ellipse((a, b, c, d_), fill=255), light, motif)
    def ring(self, x, y, r, w, light=.9):
        (a, b), (c, d_) = self.px(x - r, y - r), self.px(x + r, y + r); self.shape(lambda d: d.ellipse((a, b, c, d_), outline=255, width=round(w * K * self.k)), light)
    def done(self):
        grow = self.motif.filter(ImageFilter.GaussianBlur(K * .6)).point(lambda v: min(255, v * 5))   # a dark edge
        a = ImageChops.lighter(self.mask, grow)
        s = Image.new("L", self.mask.size, 20); s.paste(self.shade, mask=self.mask)
        prem = ImageChops.multiply(s, a)
        a, prem = (np.asarray(i.resize(self.size, Image.BOX), float) for i in (a, prem))
        return np.where(a > 0, prem / np.maximum(a, 1) * 255, 0).clip(0, 255), a


def star(c, n, long, short, turn=0.0, x=2.0, y=2.0, a=1.0, b=.62):
    for i in range(n):
        t = 2 * math.pi * i / n + turn; h = math.pi / n
        tip, l, r = [(x + q * math.cos(w), y + q * math.sin(w)) for q, w in ((long, t), (short, t - h), (short, t + h))]
        c.poly([(x, y), tip, l], a); c.poly([(x, y), tip, r], b)


def arc(r, a, b, n=24): return [(r * math.cos(math.radians(a + (b - a) * i / n)), r * math.sin(math.radians(a + (b - a) * i / n))) for i in range(n + 1)]


def forever(c):                                          # a bronze corner plate with studs
    c.poly([(-4, -4), (18, -4), (14, 3), (9, 3), (3, 9), (3, 14), (-4, 18)], .6)
    c.poly([(-3, -3), (16.3, -3), (13.5, 1.8), (8.4, 1.8), (1.8, 8.4), (1.8, 13.5), (-3, 16.3)], .88)
    for x, y, r in ((1, 1, 2.8), (11.5, -.6, 1.4), (-.6, 11.5, 1.4)): c.disc(x, y, r + .6, .3); c.disc(x, y, r, 1); c.disc(x + .3, y + .3, r * .6, .74)
def night(c):                                            # crescent moon and a star
    x, y = 1.5, 1.5; o = [dia(p, q) for p, q in arc(8, 75, 285, 60)]; i = [dia(p + 3.4, q) for p, q in arc(6.2, 262, 98, 60)]
    c.poly([(x + p, y + q) for p, q in o + i], .95); star(c, 4, 5, 1.4, 0, 4.4, 4.4)
def goblin(c):                                           # a cog
    for i in range(8):
        t = math.pi * i / 4 + math.pi / 8; f = lambda r, w: (1.5 + r * math.cos(t) - w * math.sin(t), 1.5 + r * math.sin(t) + w * math.cos(t))
        c.poly([f(4, -2.2), f(9, -1.6), f(9, 1.6), f(4, 2.2)], .8)
    c.disc(1.5, 1.5, 6.6, .95); c.disc(1.5, 1.5, 4.6, .6); c.disc(1.5, 1.5, 2.3, .1)
def compass(c):                                          # a compass rose
    c.ring(1.5, 1.5, 6.4, 1.2, .7); star(c, 4, 7, 2.2, math.pi / 4, 1.5, 1.5, .8, .5); star(c, 4, 10.5, 2.6, 0, 1.5, 1.5)
def tide(c):                                             # an anchor
    o = [dia(3.2 - p, q) for p, q in arc(9.5, -66, 66)]; i = [dia(3.6 - p, q) for p, q in arc(6.8, 56, -56)]
    c.poly(o + i, .85)
    for s in (1, -1): c.dpoly([(-4, 8.4 * s), (2.6, 10.6 * s), (1.6, 5 * s)], .95)
    c.dpoly([(-5, -1.2), (9.5, -1.2), (9.5, 1.2), (-5, 1.2)], 1); c.dpoly([(5.8, -4.8), (8, -4.8), (8, 4.8), (5.8, 4.8)], .8)
    x, y = dia(12, 0); c.ring(x, y, 2.9, 1.3, .95)
def warrior(c):                                          # a two-bladed axe
    c.dpoly([(-6.5, -1.1), (15, -1.1), (15, 1.1), (-6.5, 1.1)], .55)
    c.both([(.2, .8), (-4.2, 6.4), (-3.4, 8.6), (1.4, 9.8), (6.2, 8.6), (7, 6.4), (2.6, .8)], .85, .62)
    c.both([(-4.2, 6.4), (-3.4, 8.6), (1.4, 9.8), (6.2, 8.6), (7, 6.4), (1.4, 7.9)], 1, 1); c.dpoly([(-1.2, -2), (4, -2), (4, 2), (-1.2, 2)], .9)
def paladin(c):                                          # a shield with a sun cross
    c.both([(-8, 0), (-6, 4), (-6.6, 7.4), (1, 7.2), (7, 4.6), (13, 0)], .95, .75)
    c.both([(-6, 0), (-4.4, 3.4), (-4.8, 5.8), (.8, 5.6), (6, 3.6), (10.6, 0)], .5, .38)
    c.dpoly([(-6, -1), (10, -1), (10, 1), (-6, 1)], 1); c.dpoly([(-1.6, -5.6), (.4, -5.6), (.4, 5.6), (-1.6, 5.6)], 1)
    x, y = dia(-.6, 0); c.disc(x, y, 2.5, 1)
def hunter(c):                                           # an arrow
    c.dpoly([(-2, -1), (14, -1), (14, 1), (-2, 1)], .6); c.both([(-12, 0), (1.5, 6.2), (-1.4, 0)], 1, .62)
    for u in (6.5, 10.5): c.both([(u, .6), (u + 4, 5), (u + 6.6, 5), (u + 2.8, .6)], .95, .72)
def rogue(c):                                            # a dagger
    c.both([(-12, 0), (-7, 2.4), (3.4, 3.2), (3.4, 0)], 1, .55); c.dpoly([(3.4, -6), (2, -7.4), (6, -6), (6, 6), (2, 7.4), (3.4, 6)], .85)
    c.dpoly([(6, -1.4), (12, -1.4), (12, 1.4), (6, 1.4)], .5); x, y = dia(13, 0); c.disc(x, y, 2.3, .95)
def priest(c):                                           # rays in a halo
    star(c, 4, 7.4, 1.5, math.pi / 4, 1.5, 1.5, .8, .6); c.ring(1.5, 1.5, 6.4, 1.6, .85); star(c, 4, 11, 2.4, 0, 1.5, 1.5); c.disc(1.5, 1.5, 2, 1)
def shaman(c):                                           # lightning on a carved disc
    c.disc(1.5, 1.5, 7.8, .75); c.disc(1.5, 1.5, 6.3, .16)
    c.poly([(3.4, -9.5), (-5, 3), (.2, 3), (-2.6, 12.5), (8.4, -.8), (3, -.8), (6.8, -9.5)], 1); c.poly([(-2.6, 12.5), (8.4, -.8), (5.6, -.8), (1.8, 3.4)], .66)
def mage(c):                                             # an arcane crystal in a broken ring
    for a in range(4): o = arc(8, a * 90 + 14, a * 90 + 76); i = arc(6.6, a * 90 + 76, a * 90 + 14); c.poly([(1.5 + x, 1.5 + y) for x, y in o + i], .75)
    c.both([(-9.5, 0), (0, 4.8), (11, 0)], 1, .5); c.both([(-9.5, 0), (0, 1.9), (11, 0)], .86, .7)
def warlock(c):                                          # a horned skull
    for s, l in ((1, .68), (-1, .95)):
        c.dpoly([(3, 3 * s), (-1, 4.4 * s), (-4, 4.6 * s), (-10.5, 2.6 * s), (-7.5, 7 * s), (-2.6, 9 * s), (2.6, 8 * s), (6, 4 * s)], l)
    c.both([(-2.4, 0), (-1.6, 4), (4, 5.6), (7.4, 4), (8.4, 2.6), (12, 1.8), (12, 0)], .95, .75)
    for s in (1, -1): c.dpoly([(3, 1 * s), (3, 4.4 * s), (6.6, 3 * s), (6.2, 1 * s)], .06)
    c.dpoly([(9.4, -.4), (12, -.4), (12, .4), (9.4, .4)], .06)
def druid(c):                                            # three leaves
    for f in ((lambda u, v: dia(u, v)), (lambda u, v: (u + 9, v - .5)), (lambda u, v: (v - .5, u + 9))):
        big = f(0, 1) == dia(0, 1); q = 1 if big else .62; o = 0 if big else -2; d = 1 if big else -1
        half = lambda s: [f(d * p * q + o, s * w * q) for p, w in ((-11, 0), (-6.5, 3), (-1.5, 4.5), (4, 3.4), (9, 0))]
        c.poly(half(1), .68); c.poly(half(-1), .97); c.poly([f(d * p * q + o, w * q) for p, w in ((-8.5, -.3), (11, -.7), (11, .7), (-8.5, .3))], .22)


# Edges: 32 units long, y = 0 on the box's edge, the outside is up. What leaves on the right comes back on the left.
def wrap(e, draw):                                       # feathers lie on the next one, everything else on the one before
    for shift in (32, 0, -32) if draw == e_hunter else (-32, 0, 32): draw(lambda pts, l=.9, s=shift: e.poly([(x + s, y) for x, y in pts], l), lambda x, y, r, l=.9, s=shift: e.disc(x + s, y, r, l), lambda x, y, r, w, l=.9, s=shift: e.ring(x + s, y, r, w, l))
def bar(p, y0, y1, l): p([(-1, y0), (33, y0), (33, y1), (-1, y1)], l)
def oval(x, y, a, b, n=28): return [(x + a * math.cos(2 * math.pi * i / n), y + b * math.sin(2 * math.pi * i / n)) for i in range(n)]
def link(p, x, a, b, w, l): p(oval(x, 0, a, b) + [oval(x, 0, a, b)[0]] + [oval(x, 0, a - w, b - w)[0]] + oval(x, 0, a - w, b - w)[::-1], l)

def feather(p, x, y, n, w, turn=0, a=1, b=.7):
    """A feather from its quill at (x, y): n long, w half as wide, light above its shaft and darker below."""
    c, s = math.cos(math.radians(turn)), math.sin(math.radians(turn))
    f = lambda u, v: (x + u * c - v * s, y + u * s + v * c)
    top = [(.12, .1), (.2, .62), (.36, .95), (.55, 1), (.75, .86), (.9, .5), (1, .05)]
    edge = lambda side, k=1, o=0: [f(q * n + (o if q > .5 else -o * .3), side * (r * w * k + o)) for q, r in top]
    p(edge(-1, 1, .75) + edge(1, 1, .75)[::-1], .06)                          # dark rim, so that each lies on the one before
    p(edge(-1) + [f(n, 0), f(.12 * n, 0)], a); p(edge(1) + [f(n, 0), f(.12 * n, 0)], b)
    for side, q in ((-1, .5), (1, .4)): p([f(q * n, side * .5), f((q + .16) * n, side * w * 1.1), f((q + .24) * n, side * w * 1.1)], .1)
    p([f(-.02 * n, -.32), f(.93 * n, -.12), f(.93 * n, .12), f(-.02 * n, .32)], .22 if a > .6 else 1)

def e_forever(p, d, r): bar(p, -2, 2, .55); bar(p, -1.5, .4, .95); [d(x, 0, 1.3, 1) for x in (8, 24)]
def e_night(p, d, r):
    bar(p, -.5, .5, .75)
    for x, q in ((8, 3.2), (24, 2)): p([(x - q, 0), (x - .6, -.6), (x, -q), (x + .6, -.6), (x + q, 0), (x + .6, .6), (x, q), (x - .6, .6)], 1)
def e_goblin(p, d, r): bar(p, -1.7, 1.7, .6); bar(p, -1.2, 0, .95); [p([(x - 1.8, -2.9), (x + 1.8, -2.9), (x + 1.8, 2.9), (x - 1.8, 2.9)], .8) for x in (0, 16)]
def e_map(p, d, r): bar(p, -1.8, 1.8, .85); [p([(x, y), (x + 8, y), (x + 8, y + 1.2), (x, y + 1.2)], .15) for x, y in ((0, -1.2), (16, -1.2), (8, 0), (24, 0))]
def e_tide(p, d, r): bar(p, -2, 2, .5); [p([(x - 1.6, 2), (x + .8, 2), (x + 2.6, -2), (x + .2, -2)], 1) for x in range(0, 33, 4)]
def e_warrior(p, d, r):
    for x in (0, 16): link(p, x, 5.6, 3.1, 1.5, .95)
    for x in (8, 24): p([(x - 4.6, -.95), (x + 4.6, -.95), (x + 4.6, .95), (x - 4.6, .95)], .66)
def e_paladin(p, d, r): bar(p, -2.2, 2.2, .85); bar(p, -1.2, 1.2, .35); [p([(x - 3, 0), (x, -2.2), (x + 3, 0), (x, 2.2)], 1) for x in (8, 24)]
def e_hunter(p, d, r):                                   # feathers crossing over each other, each tip on the next one
    for i, x in enumerate((21, 13, 5, -3)): feather(p, x, (1.7, -1.7)[i % 2], 14.5, 2.6, (-13, 13)[i % 2], *((1, .72) if i % 2 else (.8, .55)))
def e_rogue(p, d, r): [(p([(x - 7.6, 0), (x, -1.7), (x + 7.6, 0)], 1), p([(x - 7.6, 0), (x, 1.7), (x + 7.6, 0)], .55)) for x in (0, 16)]; [d(x, 0, 1, .8) for x in (8, 24)]
def e_priest(p, d, r): bar(p, -.4, .4, .7); [d(x, 0, q, 1) for x, q in ((0, 1.3), (8, 2.3), (16, 1.3), (24, 1.3))]
def e_shaman(p, d, r):
    bar(p, -3, -2.2, .7); bar(p, 2.2, 3, .7)
    for x in range(0, 32, 8): p([(x, 1.7), (x + 4, -1.7), (x + 8, 1.7), (x + 5.9, 1.7), (x + 4, 0), (x + 2.1, 1.7)], 1)
def e_mage(p, d, r):
    bar(p, -3.1, -2.4, .75); bar(p, 2.4, 3.1, .75); b = lambda *q, l=1: [p([(x0 - .5, y0), (x0 + .5, y0), (x1 + .5, y1), (x1 - .5, y1)], l) for x0, y0, x1, y1 in q]
    b((4, -1.7, 4, 1.7), (4, -1.7, 6, 0), (6, 0, 4, 1)); b((11, 1.7, 13, -1.7), (13, -1.7, 15, 1.7)); b((20, -1.7, 20, 1.7), (22, -1.7, 22, 1.7), (20, -.8, 22, .8)); d(28, 0, 1.4, 1); d(28, 0, .5, .1)
def e_warlock(p, d, r):
    bar(p, -.2, 1.6, .6)
    for x, h in ((0, 3.6), (8, 2.6), (16, 3.8), (24, 2.8)): p([(x, .8), (x + 2, -h * .5), (x + 6.4, -h), (x + 5, -h * .3), (x + 7, .8)], 1); p([(x + 2, 1), (x + 5.5, 1), (x + 5, 3.2)], .7)
def e_druid(p, d, r):
    w = lambda x: math.sin(2 * math.pi * x / 16)
    p([(x / 2, w(x / 2) - .55) for x in range(-2, 68)] + [(x / 2, w(x / 2) + .55) for x in range(67, -3, -1)], .55)
    for x, s in ((1, -1), (9, 1), (17, -1), (25, 1)):    # a leaf on every bend
        f = lambda u, v: (x + u * .94 - s * v * .34, w(x) + s * u * .34 + v * .94 - s * .2)
        p([f(0, 0), f(2, 1.6), f(4.4, 1.5), f(8, 0)], 1); p([f(0, 0), f(2, -1.6), f(4.4, -1.5), f(8, 0)], .72)


DRAW = {"map": compass}
SCALE = {"shaman": .88, "hunter": .86, "tide": .92, "warrior": .92, "warlock": .95, "druid": .95}
if __name__ == "__main__":
    out = sys.argv[1]
    sheet = np.zeros((256, 256, 4), np.uint8)
    def pack(c): grey, a = c.done(); return np.dstack([grey, grey, grey, a]).round().astype(np.uint8)
    for i, name in enumerate(ORDER):
        c = Cell(scale=SCALE.get(name, 1)); DRAW.get(name, globals().get(name))(c); y, x = i // 4 * 64, i % 4 * 64; sheet[y:y + 64, x:x + 64] = pack(c)
        e = Cell(64, 16, 0, 4); wrap(e, globals()["e_" + name]); Image.fromarray(pack(e)).save(os.path.join(out, "edge_" + name + ".tga"))
    Image.fromarray(sheet).save(os.path.join(out, "borders.tga"))
    for name in ["borders"] + ["edge_" + name for name in ORDER]:  # as plain as the files of make_art.py: no footer
        path = os.path.join(out, name + ".tga"); data = open(path, "rb").read()
        if data.endswith(b"TRUEVISION-XFILE.\0"): open(path, "wb").write(data[:-26])
