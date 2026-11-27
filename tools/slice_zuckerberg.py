#!/usr/bin/env python3
"""Slice the Retro Mark Zuckerberg sprite sheet into individual frames."""
import os
from PIL import Image

SRC = r"D:\Retro Mark Zuckerberg Sprite Sheet.png"
OUT = r"D:\bomberman clone\game_faithful\assets\generated\roster"
os.makedirs(OUT, exist_ok=True)

im = Image.open(SRC).convert("RGBA")
a = im.getchannel("A")

# Find content bands (rows of sprites)
bands = []
start = None
for y in range(im.height):
    has = any(a.getpixel((x, y)) > 128 for x in range(0, im.width, 4))
    if has and start is None:
        start = y
    elif not has and start is not None:
        if y - start > 30:
            bands.append((start, y))
        start = None
if start is not None and im.height - start > 30:
    bands.append((start, im.height))
print("bands:", bands)

idx = 0
for (y0, y1) in bands:
    xruns = []
    start = None
    for x in range(im.width):
        v = sum(1 for y in range(y0, y1, 2) if a.getpixel((x, y)) > 128)
        if v > 3 and start is None:
            start = x
        elif v <= 3 and start is not None:
            if x - start > 8:
                xruns.append((start, x))
            start = None
    if start is not None:
        xruns.append((start, im.width))
    for (x0, x1) in xruns:
        cell = im.crop((x0, y0, x1, y1))
        name = "zuck_%02d" % idx
        # Normalize to 48px height, keep aspect, bottom-center.
        w, h = cell.size
        if h == 0:
            continue
        scale = 40.0 / h
        nw = max(1, int(round(w * scale)))
        nh = 40
        if nw > 44:
            s2 = 44.0 / nw
            nw = 44
            nh = max(1, int(round(nh * s2)))
        cell = cell.resize((nw, nh), Image.LANCZOS)
        out_img = Image.new("RGBA", (48, 48), (0, 0, 0, 0))
        ox = (48 - nw) // 2
        oy = 48 - 3 - nh
        out_img.paste(cell, (ox, oy), cell)
        out_img.save(os.path.join(OUT, name + ".png"))
        idx += 1
print("sliced", idx, "sprites")
