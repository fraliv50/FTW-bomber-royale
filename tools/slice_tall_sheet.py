#!/usr/bin/env python3
"""Slice a 1536x1024 'tall character' sheet into individual 48x48 sprites."""
import os
import sys
from PIL import Image

SRC = sys.argv[1]
PREFIX = sys.argv[2]
OUT = r"D:\bomberman clone\game_faithful\assets\generated\roster"
os.makedirs(OUT, exist_ok=True)

im = Image.open(SRC).convert("RGBA")
a = im.getchannel("A")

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
        w, h = cell.size
        if h == 0 or w == 0:
            continue
        scale = min(42.0 / w, 42.0 / h)
        nw = max(1, int(round(w * scale)))
        nh = max(1, int(round(h * scale)))
        cell = cell.resize((nw, nh), Image.LANCZOS)
        out_img = Image.new("RGBA", (48, 48), (0, 0, 0, 0))
        out_img.paste(cell, ((48 - nw) // 2, 48 - 3 - nh), cell)
        name = "%s_%02d" % (PREFIX, idx)
        out_img.save(os.path.join(OUT, name + ".png"))
        idx += 1
print("sliced", idx, "sprites for", PREFIX)
