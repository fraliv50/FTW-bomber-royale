#!/usr/bin/env python3
"""Normalise all 192x192 character sheets so every frame shares one scale and
ground alignment, WITHOUT clipping wide characters.

Each 48x48 cell is trimmed to its alpha bounding box, then uniformly scaled
to fit inside a 42x42 box (preserving aspect), and placed bottom-centred with
a 3px margin. Wide sprites (e.g. detective with a magnifying glass) are
scaled down until they fit rather than being cropped.
"""
import os
from PIL import Image

FOLDERS = [
    r"D:\bomberman clone\game_faithful\assets\generated",
    r"D:\bomberman clone\game_faithful\assets\generated\directional",
    r"D:\bomberman clone\game_faithful\assets\generated\roster",
]
CELL = 48
MAX_W = 42
MAX_H = 42
BOTTOM_MARGIN = 3


def normalise_cell(cell: Image.Image) -> Image.Image:
    bbox = cell.getchannel("A").getbbox()
    out = Image.new("RGBA", (CELL, CELL), (0, 0, 0, 0))
    if bbox is None:
        return out
    subject = cell.crop(bbox)
    w, h = subject.size
    if w <= 0 or h <= 0:
        return out
    scale = min(MAX_W / w, MAX_H / h)
    nw = max(1, int(round(w * scale)))
    nh = max(1, int(round(h * scale)))
    subject = subject.resize((nw, nh), Image.LANCZOS)
    x = (CELL - nw) // 2
    y = CELL - BOTTOM_MARGIN - nh
    out.paste(subject, (x, y), subject)
    return out


def process(path: str) -> bool:
    im = Image.open(path).convert("RGBA")
    if im.size != (192, 192):
        return False
    out = Image.new("RGBA", (192, 192), (0, 0, 0, 0))
    for row in range(4):
        for col in range(4):
            cell = im.crop((col * CELL, row * CELL, col * CELL + CELL, row * CELL + CELL))
            out.paste(normalise_cell(cell), (col * CELL, row * CELL))
    out.save(path)
    return True


if __name__ == "__main__":
    count = 0
    for folder in FOLDERS:
        if not os.path.isdir(folder):
            continue
        for f in os.listdir(folder):
            if f.endswith(".png") and process(os.path.join(folder, f)):
                count += 1
    print("normalised", count, "sheets")
