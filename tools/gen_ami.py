import sys
sys.path.insert(0, 'tools')
from crop_common import *
from key_bg import flood_key

SRC = r'assets/new_assets/characters/Gemini_Generated_Image_amiieramiieramii.jpg'
OUT = r'assets/generated/roster/gemini_amiieramiieramii.png'
im = load(SRC)
xb = [6, 132, 258, 384, 510, 636, 762]
rows = {'down': (222, 372), 'up': (570, 718),
        'right': (832, 982), 'left': (1178, 1352)}

def repair_grid_scar(im2):
    """The source draws a horizontal grid line across the walk-left row at
    source y=1265 (cell y=85). Restore those pixels by vertical interpolation."""
    import numpy as np
    a = np.array(im2).astype(np.int16)
    top = a[77, :, :].copy(); bot = a[89, :, :].copy()
    for y in range(78, 89):
        t = (y - 77) / 12.0
        valid = (top[:, 3] > 8) & (bot[:, 3] > 8)
        a[y, valid] = np.round(top[valid] * (1 - t) + bot[valid] * t).astype(np.int16)
    return Image.fromarray(a.astype(np.uint8), 'RGBA')

def fr(d, c):
    y0, y1 = rows[d]
    cell = im.crop((xb[c]+4, y0+2, xb[c+1]-4, y1-2))
    g = flood_key(cell, (165,165,165), tol=26)
    if d == 'left':
        g = flood_key(g, (105,105,105), tol=20)
        g = flood_key(g, (143,143,143), tol=18)
        g = repair_grid_scar(g)
    return largest_component(g, thr=8)

cells = []
for d in ['down', 'right', 'left', 'up']:
    for c in range(4):
        cells.append(fit_cell(fr(d, c), target=45, resample=Image.LANCZOS))
save_sheet(cells, OUT)
print('saved', OUT)
