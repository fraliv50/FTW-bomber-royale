import sys
from PIL import Image
p = sys.argv[1]
scale = int(sys.argv[2]) if len(sys.argv)>2 else 4
out = sys.argv[3] if len(sys.argv)>3 else r'C:\Users\hp\AppData\Local\Temp\opencode\zoom.png'
im = Image.open(p).convert('RGBA')
im = im.resize((im.width*scale, im.height*scale), Image.NEAREST)
im.save(out)
print(out, im.size)
