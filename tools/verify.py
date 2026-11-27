import os
from PIL import Image
import numpy as np
names = ["alien", "among_us_spritesheet_fixed", "bender_normal_v2",
 "gemini_4id84s4id84s4id8", "gemini_5215mj5215mj5215",
 "gemini_5b3jyh5b3jyh5b3j", "gemini_90j2nr90j2nr90j2",
 "gemini_amiieramiieramii", "gemini_bw9ui0bw9ui0bw9u", "gemini_fyb8ykfyb8ykfyb8"]
for n in names:
    p = os.path.join('assets/generated/roster', n+'.png')
    im = Image.open(p)
    a = np.array(im.convert('RGBA'))
    sizes=[]
    for r in range(4):
        for c in range(4):
            cell=a[r*48:(r+1)*48, c*48:(c+1)*48]
            al=cell[:,:,3]
            ys,xs=np.where(al>16)
            sizes.append((xs.max()-xs.min()+1 if len(xs) else 0,
                          ys.max()-ys.min()+1 if len(ys) else 0))
    print(n, 'size',im.size,'mode',im.mode,
          'empty cells',sum(1 for w,h in sizes if w==0),
          'bbox range',min(sizes),max(sizes),
          'alpha>0 frac',round(float((a[:,:,3]>16).mean()),3))
