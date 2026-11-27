import sys
sys.path.insert(0, 'tools')
from crop_common import *

SRC = r'assets/new_assets/characters/bender_normal_v2.png'
OUT = r'assets/generated/roster/bender_normal_v2.png'
im = load(SRC)
xs = [(0, 480), (480, 960), (960, 1440), (1440, 1920)]
ys = [0, 420, 860, 1280]

def fr(row, col):
    return im.crop((xs[col][0], ys[row], xs[col][1], ys[row + 1]))

# row0 = back views (up), row1 = front/right views, row2 = side views
down = [fr(1, 0)] * 4                      # only one clean front-facing frame
up = [fr(0, c) for c in range(4)]
left = [fr(2, 0), fr(2, 1), fr(2, 0), fr(2, 1)]
right = [fr(1, 1), fr(1, 2), fr(1, 3), fr(2, 2)]

cells = []
for group in [down, right, left, up]:
    for f in group:
        cells.append(fit_cell(f, target=45, resample=Image.NEAREST))
save_sheet(cells, OUT)
print('saved', OUT)
