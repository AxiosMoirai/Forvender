"""Draws every picture in Forvender/Art from scratch: python3 tools/make_art.py
Frames are white with shading, so a theme tints them. Backgrounds repeat without a seam."""
import os, struct
import numpy as np
from PIL import Image

OUT = os.path.join(os.path.dirname(__file__), "..", "Forvender", "Art")
PNG = os.environ.get("PNG_DIR")
rng = np.random.default_rng(7)

def save(name, grey, alpha=None):
    g = np.clip(grey * 255 + .5, 0, 255).astype(np.uint8)
    h, w = g.shape
    depth = 24 if alpha is None else 32
    px = [g, g, g] if alpha is None else [g, g, g, np.clip(alpha * 255 + .5, 0, 255).astype(np.uint8)]
    head = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, w, h, depth, 0 if alpha is None else 8)
    with open(os.path.join(OUT, name + ".tga"), "wb") as f:
        f.write(head + np.dstack(px)[::-1].tobytes())  # rows run bottom to top
    if PNG:
        Image.fromarray(np.dstack(px)).save(os.path.join(PNG, name + ".png"))

def inside(n, radius, inset=0.0, shape="round"):
    """Distance in from the edge of an n x n shape, at each pixel's middle (negative outside)."""
    c = np.abs(np.arange(n) + .5 - n / 2)
    x, y = np.meshgrid(c, c)
    half, r = n / 2 - inset, max(radius - inset, 0)
    if shape == "square" or r == 0:
        return half - np.maximum(x, y)
    if shape == "cut":
        return np.minimum(half - np.maximum(x, y), (2 * half - r - x - y) / np.sqrt(2))
    qx, qy = x - half + r, y - half + r
    return r - (np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx, qy), 0))

cover = lambda d: np.clip(d + .5, 0, 1)
def ring(d, a, b): return cover(d - a) * (1 - cover(d - b))

# --- Window frames: 128 px, corners 48 px, drawn at half size ----------------------------------------------
N, R = 128, 26
d = inside(N, R)
save("window_mask", np.ones((N, N)), cover(d - 2))
line = np.maximum(ring(d, 0, 3.4), ring(d, 6.5, 8) * .45)
save("frame_line", np.ones((N, N)), line)

yy, xx = np.mgrid[0:N, 0:N] + .5
light = np.clip((N - xx - yy) / N, -1, 1) * .12
band = ring(d, 0, 12)
bevel = .62 + .34 * np.exp(-((d - 4) / 2.6) ** 2) - .28 * np.exp(-((d - 11.2) / 1.6) ** 2) + light
shade, alpha = bevel, band
for cx in (17, N - 17):
    for cy in (17, N - 17):
        r = np.hypot(xx - cx, yy - cy)
        a = cover(8.5 - r)
        stud = np.clip(.95 - r * .06 + ((cx - xx) + (cy - yy)) * .035, .2, 1) * np.where(r > 7, .45, 1)
        shade, alpha = shade * (1 - a) + stud * a, np.maximum(alpha, a)
save("frame_brass", np.clip(shade, 0, 1), alpha)

near = np.minimum(np.minimum(xx, N - xx), np.minimum(yy, N - yy))
far = np.maximum(np.minimum(xx, N - xx), np.minimum(yy, N - yy))
hook = ring(d, 8, 10.5) * cover(40 - far)
gem = cover(5.2 - (np.abs(np.minimum(xx, N - xx) - 19) + np.abs(np.minimum(yy, N - yy) - 19)))
save("frame_corners", np.ones((N, N)), np.maximum.reduce([ring(d, 0, 3), hook * .85, gem]))

# --- Panels and tiles: soft-cornered fill, and one corner of an outline for each thickness ------------------
for shape in ("round", "cut", "square"):
    save("fill_" + shape, np.ones((32, 32)), cover(inside(32, 5, 0, shape)))
    for thick, radius in ((1, 5), (2, 5), (3, 7)):
        k = 32 / radius                                     # px for one UI unit; the picture is the top left corner
        big = inside(128, 32, 0, shape)[:32, :32]
        save(f"corner_{shape}_{thick}", np.ones((32, 32)), ring(big, 0 if shape == "square" else -.5, thick * k))

# --- Backgrounds --------------------------------------------------------------------------------------------
def noise(n, scale, slope=0.0):
    """Smooth noise that repeats: random waves up to `scale` a tile."""
    f = np.fft.fftfreq(n) * n
    fx, fy = np.meshgrid(f, f)
    r = np.hypot(fx, fy)
    amp = np.where((r > 0) & (r <= scale), 1 / np.maximum(r, 1) ** slope, 0)
    v = np.fft.ifft2(amp * np.exp(2j * np.pi * rng.random((n, n)))).real
    return (v - v.mean()) / v.std()

means = {}
def back(name, v, mean=.72):
    v = np.clip(v - v.mean() + mean, 0, 1)
    means[name] = round(float(v.mean()), 3)
    save("back_" + name, v)

n = 256
y, x = np.mgrid[0:n, 0:n]
over = ((x // 4 + y // 4) % 2) * 2 - 1                       # which thread lies on top
thread = np.where(over > 0, np.sin((y % 4 + .5) / 4 * np.pi), np.sin((x % 4 + .5) / 4 * np.pi))
back("cloth", .13 * thread + .035 * over + .035 * noise(n, 6, .6) + .02 * noise(n, 90))

pts = rng.random((230, 2)) * n
dist = np.sort(np.stack([np.hypot((x - px + n / 2) % n - n / 2, (y - py + n / 2) % n - n / 2) for px, py in pts]), axis=0)
back("hammered", .012 * np.minimum(dist[1] - dist[0], 9) - .0045 * dist[0] + .03 * noise(n, 5, .5) + .012 * noise(n, 100))

back("paper", .055 * noise(n, 40, 1.1) + .022 * noise(n, 110) + .03 * noise(n, 5))

n = 512
hill = noise(n, 5, 1.0) * 3.2
gy, gx = np.gradient(np.pad(hill, 1, mode="wrap"))
steep = np.hypot(gx, gy)[1:-1, 1:-1] + 1e-4
near_line = np.abs(hill - np.round(hill)) / steep            # px to the nearest height line
back("map", .15 * np.clip(1.5 - near_line, 0, 1) + .03 * noise(n, 60, .9) + .015 * noise(n, 200), .68)

y, x = np.mgrid[0:n, 0:n]
sky = .075 * noise(n, 5, 1.2)
for _ in range(150):
    px, py, s, b = rng.random() * n, rng.random() * n, rng.choice([.8, 1.1, 1.6], p=[.6, .3, .1]), rng.uniform(.12, .4)
    r2 = ((x - px + n / 2) % n - n / 2) ** 2 + ((y - py + n / 2) % n - n / 2) ** 2
    sky += b * np.exp(-r2 / (2 * s * s)) + b * .1 * np.exp(-r2 / (2 * (s * 6) ** 2))
back("stars", sky, .62)
print(means)

# --- Buttons of a controller without a brand: 4 x 4 cells of 64 px, in the order of GENERIC in UI.lua ----------
from PIL import ImageDraw, ImageFont
Z = 8                                                        # drawn this much larger, then made smaller
DARK, EDGE, DIM, LIT = 44, 170, 104, 255
letter = lambda size: ImageFont.load_default(size * Z)       # the font that comes with Pillow

def button(i, draw):
    im = Image.new("LA", (64 * Z, 64 * Z))
    d = ImageDraw.Draw(im)
    box = lambda x0, y0, x1, y1, r, fill, edge=None, w=3: d.rounded_rectangle(
        [x0 * Z, y0 * Z, x1 * Z - 1, y1 * Z - 1], r * Z, (fill, 255), edge and (edge, 255), w * Z)
    text = lambda t, y, size: d.text((32 * Z, y * Z), t, (LIT, 255), letter(size), anchor="mm", stroke_width=Z // 2, stroke_fill=(LIT, 255))
    draw(box, text, d)
    px = np.asarray(im).astype(float) / 255                  # average grey by how much of it is there
    a = px[..., 1]
    small = lambda v: v.reshape(64, Z, 64, Z).mean((1, 3))
    alpha = small(a)
    grey = small(px[..., 0] * a) / np.maximum(alpha, 1e-6)
    cells[i] = (grey, alpha)

cells = {}
def face(on):                                                # four buttons, the one to press is lit
    def draw(box, text, d):
        box(2, 2, 62, 62, 30, DARK, EDGE)
        for k, (cx, cy) in enumerate(((32, 47), (47, 32), (17, 32), (32, 17))):
            r = 9 if k == on else 6
            box(cx - r, cy - r, cx + r, cy + r, r, LIT if k == on else DIM)
    return draw
def shoulder(name):                                          # bumpers are flat, triggers are tall
    def draw(box, text, d):
        top = 14 if name[1] == "1" else 3
        box(2, top, 62, 50 if name[1] == "1" else 61, 12, DARK, EDGE)
        text(name, 32, 27)
    return draw
def stick(name):                                             # a stick seen from above, pressed
    def draw(box, text, d):
        box(2, 2, 62, 62, 30, DARK, EDGE)
        box(9, 9, 55, 55, 23, 70, DIM, 2)
        text(name, 32, 24)
    return draw
def middle(right):                                           # the two small buttons in the middle
    def draw(box, text, d):
        box(2, 10, 62, 54, 14, DARK, EDGE)
        box(12, 22, 28, 42, 7, DIM if right else LIT)
        box(36, 22, 52, 42, 7, LIT if right else DIM)
    return draw
def dpad(on):
    def draw(box, text, d):
        for grow, grey in ((3, EDGE), (0, DARK)):
            box(22 - grow, 5 - grow, 42 + grow, 59 + grow, 4 + grow, grey)
            box(5 - grow, 22 - grow, 59 + grow, 42 + grow, 4 + grow, grey)
        box(22, 20, 42, 44, 0, DARK), box(20, 22, 44, 42, 0, DARK)
        points = [((32, 8), (23, 21), (41, 21)), ((32, 56), (23, 43), (41, 43)), ((8, 32), (21, 23), (21, 41)), ((56, 32), (43, 23), (43, 41))][on]
        d.polygon([(px * Z, py * Z) for px, py in points], (LIT, 255))
    return draw
for i, draw in enumerate([face(0), face(1), face(2), face(3), shoulder("L1"), shoulder("R1"), shoulder("L2"), shoulder("R2"),
                          stick("L3"), stick("R3"), middle(True), middle(False), dpad(0), dpad(1), dpad(2), dpad(3)]):
    button(i, draw)
rows = [[np.hstack([cells[r * 4 + c][k] for c in range(4)]) for r in range(4)] for k in (0, 1)]
save("buttons", np.vstack(rows[0]), np.vstack(rows[1]))
def push(points):                                            # the right stick, pushed up or down, left or right
    def draw(box, text, d):
        box(2, 2, 62, 62, 30, DARK, EDGE)
        box(19, 19, 45, 45, 13, 70, DIM, 2)
        text("R", 32, 17)
        for point in points:
            d.polygon([(px * Z, py * Z) for px, py in point], (LIT, 255))
    return draw
button(16, push((((32, 6), (24, 15), (40, 15)), ((32, 58), (24, 49), (40, 49)))))
button(17, push((((6, 32), (15, 24), (15, 40)), ((58, 32), (49, 24), (49, 40)))))
save("stick", *[np.vstack([cells[16][k], cells[17][k]]) for k in (0, 1)])
