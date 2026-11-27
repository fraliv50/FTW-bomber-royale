import json, os
from PIL import Image
import numpy as np

MAN = json.load(open(r'tools/crop_audit_manifest.json'))
names = ["alien", "among_us_spritesheet_fixed", "bender_normal_v2",
 "gemini_4id84s4id84s4id8", "gemini_5215mj5215mj5215",
 "gemini_5b3jyh5b3jyh5b3j", "gemini_90j2nr90j2nr90j2",
 "gemini_amiieramiieramii", "gemini_bw9ui0bw9ui0bw9u", "gemini_fyb8ykfyb8ykfyb8"]

def top_colors(a, n=6):
    rgb = a[:,:,:3].reshape(-1,3)
    # quantize to reduce unique count
    q = (rgb // 8)
    flat = q[:,0].astype(np.int64)*32*32 + q[:,1]*32 + q[:,2]
    uniq, cnt = np.unique(flat, return_counts=True)
    idx = np.argsort(-cnt)[:n]
    res=[]
    for i in idx:
        c=uniq[i]
        r=(c//(32*32))*8; g=((c//32)%32)*8; b=(c%32)*8
        res.append(((int(r),int(g),int(b)), int(cnt[i])))
    return res

for n in names:
    src = MAN.get(n) if n != 'alien' else r'assets/generated/roster/alien.png'
    out = os.path.join('assets/generated/roster', n + '.png')
    print('='*70, flush=True)
    print(n, flush=True)
    for label, p in [('SRC', src), ('OUT', out)]:
        im = Image.open(p)
        print(f'  {label}: size={im.size} mode={im.mode}', flush=True)
        a = np.array(im.convert('RGBA'))
        h, w = a.shape[:2]
        corners = [a[0,0], a[0,w-1], a[h-1,0], a[h-1,w-1]]
        print('    corners:', [tuple(int(x) for x in c) for c in corners], flush=True)
        print('    top colors:', top_colors(a), flush=True)
