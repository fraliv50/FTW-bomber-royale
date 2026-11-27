import sys
from PIL import Image
import numpy as np
p=sys.argv[1]
a=np.array(Image.open(p).convert('RGBA'))
h,w=a.shape[:2]
cs=int(sys.argv[2]) if len(sys.argv)>2 else 48
print(p, a.shape)
for r in range(h//cs):
    row=[]
    for c in range(w//cs):
        cell=a[r*cs:(r+1)*cs, c*cs:(c+1)*cs]
        al=cell[:,:,3]
        ys,xs=np.where(al>10)
        if len(xs):
            bb=(xs.min(),ys.min(),xs.max(),ys.max())
            row.append(f'{len(xs):4d} bb={bb}')
        else:
            row.append('   EMPTY   ')
    print('row',r, ' | '.join(row))
