import sys
sys.path.insert(0,'tools')
from PIL import Image, ImageDraw
import numpy as np
from key_bg import flood_key, score_key
from crop_common import largest_component

src = sys.argv[1]
out = sys.argv[2]
cols = int(sys.argv[3]); rowsn = int(sys.argv[4])
xlines = [int(x) for x in sys.argv[5].split(',')] if len(sys.argv)>5 else []
ylines = [int(y) for y in sys.argv[6].split(',')] if len(sys.argv)>6 else []
key = tuple(int(v) for v in sys.argv[7].split(',')) if len(sys.argv)>7 else (204,204,204)
tol = int(sys.argv[8]) if len(sys.argv)>8 else 30

im = Image.open(src).convert('RGBA')
W,H = im.size
xedges=[0]+xlines+[W]
yedges=[0]+ylines+[H]
cw=[xedges[i+1]-xedges[i] for i in range(cols)]
ch=[yedges[i+1]-yedges[i] for i in range(rowsn)]
scale=1.0
maxw=200
tw=int(max(cw)*scale); th=int(max(ch)*scale)
mont=Image.new('RGB',(cols*tw, rowsn*(th+18)),(0,170,230))
d=ImageDraw.Draw(mont)
for r in range(rowsn):
    for c in range(cols):
        crop=im.crop((xedges[c]+2,yedges[r]+2,xedges[c+1]-2,yedges[r+1]-2))
        if key == (-1,-1,-1):
            k=score_key(crop, dark_max=175, bright_min=232, sat_min=15)
        else:
            k=largest_component(flood_key(crop,key,tol), thr=8)
        # composite scaled
        k.thumbnail((tw,th),Image.LANCZOS)
        x=c*tw+(tw-k.width)//2; y=r*(th+18)+(th-k.height)//2
        mont.paste(k.convert('RGB'),(x,y),k)
        d.text((c*tw+4,r*(th+18)+th+2),f'r{r}c{c}',fill=(0,0,0))
mont.save(out)
print(out,mont.size)
