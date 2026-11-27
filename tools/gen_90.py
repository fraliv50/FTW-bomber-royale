import sys
sys.path.insert(0, 'tools')
from crop_common import *
from key_bg import flood_key

SRC = r'assets/new_assets/characters/Gemini_Generated_Image_90j2nr90j2nr90j2.jpg'
OUT = r'assets/generated/roster/gemini_90j2nr90j2nr90j2.png'
im = load(SRC)
bb = [
 [(104,61,193,239),(389,61,485,233),(539,61,617,239),(658,61,756,232)],
 [(104,297,193,478),(389,297,486,476),(542,297,621,478),(667,297,768,478)],
 [(103,534,193,715),(388,527,479,710),(539,527,620,714),(676,527,768,710)],
 [(103,768,193,951),(387,765,478,948),(539,765,623,951),(672,765,768,948)],
]
cells = []
for row in bb:
    for (x0,y0,x1,y1) in row:
        cell = im.crop((x0-4, y0-4, x1+4, y1+4))
        cells.append(fit_cell(flood_key(cell, (255,255,255), tol=22),
                              target=45, resample=Image.LANCZOS))
save_sheet(cells, OUT)
print('saved', OUT, len(cells))
