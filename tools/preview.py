"""Draws the window in a theme, as the client should: python3 tools/preview.py <mode> <theme> <out.html>
Run it from the project folder. Modes are listed in tests/preview.lua, themes in Forvender/Themes.lua.
Needs lupa, numpy and Pillow. Item pictures are stand-ins."""
import base64, io, json, os, re, subprocess, sys
from PIL import Image, ImageChops
import numpy as np
mode, theme, out = sys.argv[1:4]
out = os.path.abspath(out)
root = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
src = open(os.path.join(root, "tests/preview.lua")).read()
src = src.replace('local ns = M.Load("Forvender")', f'\nM.class = "{os.environ.get("CLASS", "DRUID")}"\nForvenderDB = {{ theme = "{theme}", layout = "{os.environ.get("LAYOUT", "full")}" }}\nlocal ns = M.Load("Forvender")', 1)
branch = '''if r.kind == "Texture" and type(r.tex) == "string" and (r.tex:find("AddOns") or r.tex:find("WHITE8X8")) then
				local v, c, m, g = r.vertex or { 1, 1, 1, 1 }, r.coord or { 0, 1, 0, 1 }, r.mask, r.gradient
				out[#out + 1] = ("<img alt='' style='%s' data-art='%s|%s|%s|%.3f|%s|%s|%s|%.2f|%.2f'>"):format(pos, r.tex, table.concat(v, ","), table.concat(c, ","), r:GetEffectiveScale(), r.slice or 0, r.tiled and 1 or 0, m and (m.tex .. "," .. m.slice .. "," .. m:GetEffectiveScale()) or "", g and g[1][4] or 0, g and g[2][4] or 0)
			elseif r.kind == "Texture" and r.fill4 then'''
assert src.count('if r.kind == "Texture" and r.fill4 then') == 1
src = src.replace('if r.kind == "Texture" and r.fill4 then', branch)
assert src.count("\nlocal out = {}\n") == 1 # the stand-in client does not report sizes by itself
src = src.replace("\nlocal out = {}\n", "\nfor _, r in ipairs(M.regions) do for _, f in ipairs(r.hooks.OnSizeChanged or {}) do if r:Rect() then f(r) end end end\nlocal out = {}\n")
from lupa.lua51 import LuaRuntime
os.chdir(root)
L = LuaRuntime(encoding="latin-1")
page = []
L.globals().print = lambda *a: page.append(" ".join(map(str, a)))
L.globals().arg = L.table_from({1: mode})
L.execute(src)
S, cache = 2, {}

def picture(name):
    if "WHITE8X8" in name:
        return Image.new("RGBA", (8, 8), "white")
    if name not in cache:
        base = os.path.join(root, *name.split("\\")[2:])
        cache[name] = Image.open(base + (".tga" if os.path.exists(base + ".tga") else ".blp")).convert("RGBA")
    return cache[name]

def stretch(im, w, h, margin, scale):
    if not margin:
        return im.resize((w, h), Image.LANCZOS)
    m = max(1, round(margin * scale * S)); m = min(m, w // 2, h // 2)
    res, n = Image.new("RGBA", (w, h)), im.width
    xs, ys, ps = [0, m, w - m, w], [0, m, h - m, h], [0, margin, n - margin, n]
    for i in range(3):
        for j in range(3):
            if xs[i + 1] > xs[i] and ys[j + 1] > ys[j]:
                res.paste(im.crop((ps[i], ps[j], ps[i + 1], ps[j + 1])).resize((xs[i + 1] - xs[i], ys[j + 1] - ys[j]), Image.LANCZOS), (xs[i], ys[j]))
    return res

def draw(match):
    style, art = match.group(1), match.group(2)
    name, v, c, scale, margin, tiled, mask, low, high = art.split("|")
    w, h = (max(1, round(float(re.search(k + r":([-\d.]+)px", style).group(1)) * S)) for k in (";width", ";height"))
    v, c, scale = [float(x) for x in v.split(",")] + [1] * (4 - len(v.split(","))), [float(x) for x in c.split(",")], float(scale)
    im = picture(name)
    if len(c) == 8: # an edge that repeats, maybe turned: upper left, lower left, upper right, lower right
        turned = c[2] != c[0]; far = max(c[0::2]); strip = Image.new("RGBA", (int(im.width * far), im.height))
        for x in range(0, strip.width, im.width): strip.paste(im, (x, 0))
        if turned: strip = strip.transpose(Image.TRANSPOSE)
        flip = c[1] == 1
        if flip: strip = strip.transpose(Image.FLIP_LEFT_RIGHT if turned else Image.FLIP_TOP_BOTTOM)
        im, c = strip, [0, 1, 0, 1]
    if abs(c[1] - c[0]) < 1 or abs(c[3] - c[2]) < 1:         # a part of the picture
        im = im.crop((round(min(c[:2]) * im.width), round(min(c[2:]) * im.height), round(max(c[:2]) * im.width), round(max(c[2:]) * im.height)))
    if c[0] > c[1]: im = im.transpose(Image.FLIP_LEFT_RIGHT)
    if c[2] > c[3]: im = im.transpose(Image.FLIP_TOP_BOTTOM)
    if tiled == "1":
        tile = im.resize((round(im.width * scale * S), round(im.height * scale * S)), Image.LANCZOS)
        im = Image.new("RGBA", (w, h))
        for x in range(0, w, tile.width):
            for y in range(0, h, tile.height):
                im.paste(tile, (x, y))
    else:
        im = stretch(im, w, h, int(margin), scale)
    a = np.asarray(im).astype(float)
    if float(low) or float(high):
        a[..., :3] = 0; a[..., 3] = 255 * np.linspace(float(high), float(low), h)[:, None]
    else:
        a = a * np.array(v)
    if mask:
        file, mm, ms = mask.split(",")
        a[..., 3] *= np.asarray(stretch(picture(file), w, h, int(mm), float(ms)))[..., 3] / 255
    buf = io.BytesIO(); Image.fromarray(np.clip(a, 0, 255).astype(np.uint8)).save(buf, "PNG")
    return f"<img alt='' style='{style}' src='data:image/png;base64,{base64.b64encode(buf.getvalue()).decode()}'>"

html = re.sub(r"<img alt='' style='([^']*)' data-art='([^']*)'>", draw, "\n".join(page))
open(out, "w").write(html)
