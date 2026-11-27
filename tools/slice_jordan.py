#!/usr/bin/env python3
import os
from PIL import Image

SRC = r"D:\Jordan Peterson Pixel Sprite Sheet.png"
OUT = r"D:\bomberman clone\game_faithful\assets\generated\roster"
os.makedirs(OUT, exist_ok=True)

im = Image.open(SRC).convert("RGBA")
a = im.getchannel("A")

# vertical runs of content
runs = []; start = None
for x in range(im.width):
    v = sum(1 for y in range(0, im.height, 2) if a.getpixel((x, y)) > 128)
    if v > 5 and start is None:
        start = x
    elif v <= 5 and start is not None:
        if x - start > 8:
            runs.append((start, x))
        start = None
if start is not None:
    runs.append((start, im.width))

print("vertical runs:", runs)
idx = 0
for (x0, x1) in runs:
    if x1 - x0 < 10:
        continue
    # find y bounds
    ys = [y for y in range(im.height) if any(a.getpixel((x, y)) > 128 for x in range(x0, x1))]
    if not ys:
        continue
    y0, y1 = min(ys), max(ys)
    cell = im.crop((x0, y0, x1, y1))
    w, h = cell.size
    if h == 0 or w == 0:
        continue
    scale = min(42.0 / w, 42.0 / h)
    nw = max(1, int(round(w * scale)))
    nh = max(1, int(round(h * scale)))
    cell = cell.resize((nw, nh), Image.LANCZOS)
    out_img = Image.new("RGBA", (48, 48), (0, 0, 0, 0))
    ox = (48 - nw) // 2
    oy = 48 - 3 - nh
    out_img.paste(cell, (ox, oy), cell)
    name = "jordan_%02d" % idx
    out_img.save(os.path.join(OUT, name + ".png"))
    idx += 1
    print("sliced", name, (x0, y0, x1, y1), "->", (nw, nh))
print("total", idx)
