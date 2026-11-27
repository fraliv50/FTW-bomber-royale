import sys
sys.path.insert(0, 'tools')
from crop_common import *
from key_bg import flood_key

SRC = r'assets/new_assets/characters/Gemini_Generated_Image_5b3jyh5b3jyh5b3j.png'
OUT = r'assets/generated/roster/gemini_5b3jyh5b3jyh5b3j.png'
im = load(SRC)
xb = [266, 340, 428, 516, 607, 699, 791, 885, 980]
yb = [19, 142, 267, 395, 513, 638, 759, 884, 1000]

def fr(r, c):
    cell = im.crop((xb[c], yb[r], xb[c+1], yb[r+1]))
    return largest_component(flood_key(cell, (191, 191, 191), tol=28), thr=8)

cells = []
for r in [4, 5, 6, 7]:  # walk down, walk up, walk left, walk right
    for c in [0, 1, 2, 3]:
        cells.append(fit_cell(fr(r, c), target=45, resample=Image.LANCZOS))
# reorder from sheet order (down,up,left,right) to required (down,right,left,up)
cells = cells[0:4] + cells[12:16] + cells[8:12] + cells[4:8]
save_sheet(cells, OUT)
print('saved', OUT)
