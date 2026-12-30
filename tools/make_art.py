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
