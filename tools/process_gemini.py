#!/usr/bin/env python3
"""Convert Gemini 4x4 JPG character sheets into transparent 48x48-frame PNGs.

- removes checkerboard/grid background
- reorders rows from [front,left,back,right] to [down,left,right,up]
- downscales each 256px cell to 48px
"""
import os
from PIL import Image

SRC_DIR = "D:/"
OUT = r"D:\bomberman clone\game_faithful\assets\generated"
os.makedirs(OUT, exist_ok=True)

SHEETS = {
    "hero_human": "Gemini_Generated_Image_s9ni7ds9ni7ds9ni.jpg",
    "hero_knight": "Gemini_Generated_Image_eunl0deunl0deunl.jpg",
}

CELL = 256
INSET = 8          # trim grid lines
TARGET = 48
ROW_ORDER = [0, 1, 3, 2]   # source rows -> down, left, right, up


def is_background(p):
    r, g, b = p[:3]
    # Greyscale checkerboard / grid: near-equal channels, mid-to-light value.
    if max(r, g, b) - min(r, g, b) > 12:
        return False
    return 90 <= (r + g + b) // 3 <= 235


def process(name, filename):
    im = Image.open(os.path.join(SRC_DIR, filename)).convert("RGBA")
    out = Image.new("RGBA", (TARGET * 4, TARGET * 4), (0, 0, 0, 0))
    for new_row, src_row in enumerate(ROW_ORDER):
        for col in range(4):
            cell = im.crop((col * CELL + INSET, src_row * CELL + INSET,
                            col * CELL + CELL - INSET, src_row * CELL + CELL - INSET))
            px = cell.load()
            for y in range(cell.height):
                for x in range(cell.width):
                    if is_background(px[x, y]):
                        px[x, y] = (0, 0, 0, 0)
            cell = cell.resize((TARGET, TARGET), Image.LANCZOS)
            out.paste(cell, (col * TARGET, new_row * TARGET), cell)
    path = os.path.join(OUT, name + ".png")
    out.save(path)
    print("saved", path, out.size)


if __name__ == "__main__":
    for n, f in SHEETS.items():
        process(n, f)
