import sys
sys.path.insert(0, 'tools')
from crop_common import *
from key_bg import flood_key

SRC = r'assets/new_assets/characters/Gemini_Generated_Image_bw9ui0bw9ui0bw9u.jpg'
OUT = r'assets/generated/roster/gemini_bw9ui0bw9ui0bw9u.png'
im = load(SRC)
bb = {
 'down': [(206,87,296,310),(336,86,430,310),(453,87,559,311),(572,86,681,309)],
 'right': [(195,475,280,699),(321,475,404,699),(457,474,541,700),(581,475,665,699)],
 'left': [(882,87,968,309),(987,87,1072,309),(1086,87,1170,309),(1184,87,1270,309)],
 'up': [(890,476,971,700),(990,479,1071,701),(1085,477,1165,699),(1187,475,1267,698)],
}
cells = []
for d in ['down', 'right', 'left', 'up']:
    for (x0,y0,x1,y1) in bb[d]:
        cell = im.crop((x0-3, y0-3, x1+3, y1+3))
        cells.append(fit_cell(largest_component(flood_key(cell, (194,194,194), tol=25), thr=8),
                              target=45, resample=Image.LANCZOS))
save_sheet(cells, OUT)
print('saved', OUT)
