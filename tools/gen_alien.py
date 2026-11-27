import sys
sys.path.insert(0, 'tools')
from crop_common import *

SRC = r'assets/generated/roster/alien.png'
OUT = r'assets/generated/roster/alien.png'
im = load(SRC)
frames = [im.crop((c*48, 0, (c+1)*48, 48)) for c in range(4)]
cells = [fit_cell(f, target=45, resample=Image.NEAREST) for f in frames]
# The source sheet only contains four clean frames (row 0); the rest of the
# sheet was blank/garbage. Repeat the clean frames so no cell is empty.
cells = cells * 4
save_sheet(cells, OUT)
print('saved', OUT)
