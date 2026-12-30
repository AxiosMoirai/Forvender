"""Draws Forvender/Art/tabs.tga: the tab pictures of the simple layout, white, four in a row. Our own art."""
import os
from PIL import Image, ImageDraw
S, B = 64, 8 # a cell, and how much larger it is drawn first
W = 5 * B # line width
sheet = Image.new("L", (S * 4, S * 2), 0)

def cell(n, paint):
    im = Image.new("L", (S * B, S * B), 0)
    paint(ImageDraw.Draw(im))
    sheet.paste(im.resize((S, S), Image.LANCZOS), (n % 4 * S, n // 4 * S))

def p(*xy): return [v * B for v in xy]
def line(d, *xy, fill=255, width=W):
    d.line(p(*xy), fill=fill, width=width, joint="curve")
    for i in (0, len(xy) - 2):
        x, y = xy[i] * B, xy[i + 1] * B; d.ellipse([x - width / 2, y - width / 2, x + width / 2, y + width / 2], fill=fill)

def buy(d): # a basket
    d.polygon(p(9, 27, 55, 27, 49, 54, 15, 54), fill=255); line(d, 19, 27, 28, 11); line(d, 45, 27, 36, 11)
    for x in (23, 32, 41): line(d, x, 34, x, 47, fill=0, width=3 * B)
def sell(d): # a pile of coins with one going up
    for y in (47, 37): d.rounded_rectangle(p(8, y, 38, y + 8), 4 * B, fill=255)
    d.rounded_rectangle(p(12, 27, 42, 35), 4 * B, fill=255); line(d, 51, 52, 51, 14); line(d, 42, 23, 51, 13, 60, 23)
def back(d): # an arrow that turns back
    d.arc(p(13, 17, 53, 55), 200 + 70, 150 + 360, fill=255, width=W); line(d, 33, 19.5, 17, 19.5); line(d, 25, 10, 14, 19.5, 25, 29)
def repair(d): # a hammer
    d.line(p(14, 53, 38, 26), fill=255, width=8 * B); d.ellipse(p(10, 49, 18, 57), fill=255); d.polygon(p(23, 17, 33, 8, 56, 29, 47, 38), fill=255)
def junk(d): # a bin
    d.polygon(p(14, 22, 50, 22, 46, 56, 18, 56), fill=255); line(d, 11, 15, 53, 15); line(d, 26, 9, 38, 9)
    for x in (25, 32, 39): line(d, x, 30, x, 48, fill=0, width=3 * B)
def history(d): # a clock
    d.ellipse(p(8, 8, 56, 56), outline=255, width=W); line(d, 32, 19, 32, 33, 42, 39)
def log(d): # a pin on a map
    d.polygon(p(16, 29, 48, 29, 32, 57), fill=255); d.ellipse(p(14, 6, 50, 42), fill=255); d.ellipse(p(25, 17, 39, 31), fill=0)

for n, paint in enumerate((buy, sell, back, repair, junk, history, log)): cell(n, paint)
im = Image.merge("RGBA", [Image.new("L", sheet.size, 255)] * 3 + [sheet])
path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../Forvender/Art/tabs.tga")
im.save(path)
data = open(path, "rb").read()
if data[-18:-2] == b"TRUEVISION-XFILE": open(path, "wb").write(data[:-26]) # the game's own reader wants no footer
