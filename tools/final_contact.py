from PIL import Image
import os
names = ["alien", "among_us_spritesheet_fixed", "bender_normal_v2",
 "gemini_4id84s4id84s4id8", "gemini_5215mj5215mj5215",
 "gemini_5b3jyh5b3jyh5b3j", "gemini_90j2nr90j2nr90j2",
 "gemini_amiieramiieramii", "gemini_bw9ui0bw9ui0bw9u", "gemini_fyb8ykfyb8ykfyb8"]
out = Image.new('RGB', (5*200, 2*200), (255,255,255))
for i,n in enumerate(names):
    im = Image.open(os.path.join('assets/generated/roster',n+'.png')).convert('RGBA')
    bg = Image.new('RGBA',(192,192),(235,235,235,255))
    bg.alpha_composite(im)
    out.paste(bg.convert('RGB'), ((i%5)*200+4, (i//5)*200+4))
out.save(r'C:\Users\hp\AppData\Local\Temp\opencode\final_contact.png')
print('done')
