import sys
from PIL import Image
import numpy as np
p=sys.argv[1]; x0=int(sys.argv[2]); x1=int(sys.argv[3]); step=int(sys.argv[4]) if len(sys.argv)>4 else 1
a=np.array(Image.open(p).convert('RGBA'))
al=a[:,:,3]
rc=(al[:,x0:x1]>16).sum(axis=1)
for y in range(0,len(rc),step):
    print(y, int(rc[y:y+step].max()))
