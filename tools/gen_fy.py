import sys
sys.path.insert(0, 'tools')
from crop_common import *
from key_bg import flood_key

SRC = r'assets/new_assets/characters/Gemini_Generated_Image_fyb8ykfyb8ykfyb8.jpg'
OUT = r'assets/generated/roster/gemini_fyb8ykfyb8ykfyb8.png'
im = load(SRC)
rows = {
 'down': [(58,44,189,253),(252,44,383,252),(447,44,577,253),(641,44,772,252)],
 'up': [(57,290,189,494),(252,290,383,493),(447,290,577,494),(641,290,772,493)],
 'right': [(58,529,188,735),(253,529,382,735),(447,529,577,735),(641,530,772,735)],
 'left': [(58,774,188,979),(253,774,382,979),(447,774,577,979),(641,774,772,979)],
}
cells = []
for d in ['down', 'right', 'left', 'up']:
    for (x0,y0,x1,y1) in rows[d]:
        cell = im.crop((x0-3, y0-3, x1+3, y1+3))
        cells.append(fit_cell(largest_component(flood_key(cell, (250,250,250), tol=24), thr=8),
                              target=45, resample=Image.LANCZOS))
save_sheet(cells, OUT)
print('saved', OUT)
