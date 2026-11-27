#!/usr/bin/env python3
"""Slice the CC0 DENZI monster sheet into individual 48x48 enemy sprites."""
import os
from PIL import Image

SRC = r"D:\bomberman clone\game\assets\cc0\denzi\32x32_ortho_monster_Denzi121202-1.png"
OUT = r"D:\bomberman clone\game\assets\cc0\sliced"
os.makedirs(OUT, exist_ok=True)

im = Image.open(SRC).convert("RGBA")
# Grid is 32x32 cells; columns/rows chosen by visual inspection of the sheet.
MONSTERS = {
    "ghoul_1": (2, 0), "ghoul_2": (3, 0), "ghoul_3": (4, 0),
    "quasit": (7, 0),
    "mennas_1": (2, 1), "mennas_2": (3, 1), "mennas_3": (5, 1), "mennas_4": (6, 1),
    "mennas_5": (0, 2),
}
for name, (col, row) in MONSTERS.items():
    cell = im.crop((col * 32, row * 32, col * 32 + 32, row * 32 + 32))
    cell = cell.resize((48, 48), Image.NEAREST)
    cell.save(os.path.join(OUT, "enemy_" + name + ".png"))
    print("saved", name)
