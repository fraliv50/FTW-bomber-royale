import sys, os
sys.path.insert(0, 'tools')
from crop_common import *

SRC = r'assets/new_assets/characters/among_us_spritesheet_fixed.png'
OUT = r'assets/generated/roster/among_us_spritesheet_fixed.png'
im = load(SRC)
xs = [(760, 955), (990, 1185), (1220, 1420), (1455, 1655), (1690, 1895)]
rows = {
    'down': (205, 383),
    'right': (1080, 1265),
    'left': (888, 1062),
    'up': (558, 712),
}
cells = []
for d in ['down', 'right', 'left', 'up']:
    y0, y1 = rows[d]
    frames = []
    for x0, x1 in xs:
        f = im.crop((x0, y0, x1, y1))
        bb = alpha_bbox(f)
        frames.append((f, bb))
    print(d, [(b[2]-b[0], b[3]-b[1]) for _, b in frames])
    # skip transition frames that face the opposite way (first of walk-right,
    # last of walk-left)
    picks = {'down': [0, 1, 2, 3], 'right': [1, 2, 3, 4],
             'left': [0, 1, 2, 3], 'up': [0, 1, 2, 3]}[d]
    for i in picks:
        cells.append(fit_cell(frames[i][0], target=44, resample=Image.NEAREST))
save_sheet(cells, OUT)
print('saved', OUT)
