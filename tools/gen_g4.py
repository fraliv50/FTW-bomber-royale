import sys
sys.path.insert(0, 'tools')
from crop_common import *
from key_bg import flood_key

SRC = r'assets/new_assets/characters/Gemini_Generated_Image_4id84s4id84s4id8.jpg'
OUT = r'assets/generated/roster/gemini_4id84s4id84s4id8.png'
im = load(SRC)
xe = [0, 219, 457, 687, 916, 1151, 1373, im.width]
ye = [0, 188, 383, 577, im.height]

def fr(r, c):
    cell = im.crop((xe[c]+2, ye[r]+2, xe[c+1]-2, ye[r+1]-2))
    return largest_component(flood_key(cell, (204, 204, 204), tol=30), thr=8)

picks = {
    'down': [(1,0), (0,0), (0,4), (0,5)],
    'right': [(1,1), (1,2), (1,4), (1,5)],
    'left': [(2,1), (2,2), (2,4), (2,5)],
    'up': [(3,0), (3,3), (3,4), (3,5)],
}
cells = []
for d in ['down', 'right', 'left', 'up']:
    for r, c in picks[d]:
        cells.append(fit_cell(fr(r, c), target=45, resample=Image.LANCZOS))
save_sheet(cells, OUT)
print('saved', OUT)
