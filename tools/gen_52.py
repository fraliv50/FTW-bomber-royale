import sys
sys.path.insert(0, 'tools')
from crop_common import *
from key_bg import flood_key

SRC = r'assets/new_assets/characters/Gemini_Generated_Image_5215mj5215mj5215.jpg'
OUT = r'assets/generated/roster/gemini_5215mj5215mj5215.png'
im = load(SRC)
xe = [0, 11, 235, 465, 692, 918, 1151, 1365, im.width]
ye = [0, 8, 198, 389, 580, 760, im.height]

def fr(r, c):
    cell = im.crop((xe[c+1], ye[r+1], xe[c+2], ye[r+2]))
    return largest_component(flood_key(cell, (186, 186, 186), tol=35), thr=8)

picks = {
    'down': [(0,0), (1,0), (1,1), (0,0)],
    'right': [(2,0), (0,3), (0,4), (3,4)],
    'left': [(2,1), (2,2), (2,3), (2,4)],
    'up': [(0,1), (0,2), (1,2), (1,3)],
}
cells = []
for d in ['down', 'right', 'left', 'up']:
    for r, c in picks[d]:
        cells.append(fit_cell(fr(r, c), target=45, resample=Image.LANCZOS))
save_sheet(cells, OUT)
print('saved', OUT)
