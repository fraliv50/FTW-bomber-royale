import sys
from PIL import Image
import numpy as np
p=sys.argv[1]
x0=int(sys.argv[2]); x1=int(sys.argv[3])
a=np.array(Image.open(p).convert('RGBA'))
al=a[:,:,3]
sub=al[:, x0:x1]
rc=(sub>16).sum(axis=1)
# find contiguous runs of rows with content
def runs(mask):
    out=[]; s=None
    for i,v in enumerate(mask):
        if v and s is None: s=i
        if not v and s is not None: out.append((s,i-1)); s=None
    if s is not None: out.append((s,len(mask)-1))
    return out
print('row runs:', [r for r in runs(rc>0) if r[1]-r[0]>2])
for (t,b) in [r for r in runs(rc>0) if r[1]-r[0]>2]:
    cc=(al[t:b+1, x0:x1]>16).sum(axis=0)
    rr=[(s+x0,e+x0) for s,e in runs(cc>0) if e-s>2]
    print(f'  y {t}-{b}: col runs {rr}')
