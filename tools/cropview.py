import sys
from PIL import Image
p=sys.argv[1]
box=tuple(int(x) for x in sys.argv[2:6])  # l,t,r,b
out=sys.argv[3] if len(sys.argv)>6 else r'C:\Users\hp\AppData\Local\Temp\opencode\cropview.png'
# actually out is argv[6]
if len(sys.argv)>6: out=sys.argv[6]
im=Image.open(p).convert('RGBA').crop(box)
im.save(out)
print(out, im.size, box)
