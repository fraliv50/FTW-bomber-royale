import sys
from PIL import Image
p=sys.argv[1]
maxw=int(sys.argv[2]) if len(sys.argv)>2 else 1024
out=sys.argv[3] if len(sys.argv)>3 else r'C:\Users\hp\AppData\Local\Temp\opencode\preview.png'
im=Image.open(p).convert('RGBA')
if im.width>maxw:
    h=round(im.height*maxw/im.width)
    im=im.resize((maxw,h), Image.LANCZOS)
else:
    im=im.convert('RGB')
im.save(out)
print(out, im.size)
