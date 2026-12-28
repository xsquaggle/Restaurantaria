import json,subprocess,sys
from PIL import Image, ImageDraw
O='/tmp/w/art/out/'; J=lambda n:Image.open(O+n+'.png').convert('RGBA')
info=json.load(open(O+'info.json'))
W=1024
s=Image.new('RGBA',(2048,1024),(251,240,220,255))
import numpy as np
g=J('tja_jar_glow'); halo=np.asarray(g.crop((512,0,1024,512)).resize((1434,1434))).copy(); halo[...,:3]=(255,196,64); s.alpha_composite(Image.fromarray(halo).crop((205,205,205+1024,205+1024)))
s.alpha_composite(J('tja_jar_back'))
sh=J('tja_coin_sheet')
for i,k in enumerate('ABCD'):
    c=info['coin'+k]; n=round(c['size']*W); cell=sh.crop((i*256,768,i*256+256,1024)).resize((n,n),Image.BICUBIC); s.alpha_composite(cell,(round(c['x']*W-n/2),round(c['y']*W-n/2)))
s.alpha_composite(J('tja_jar_front'))
d=Image.new('RGBA',(1024,1024),(238,190,130,255)); d.alpha_composite(J('tja_jar_dirty')); s.paste(d,(1024,0)); s.convert('RGB').save('/tmp/w/art/c1.jpg',quality=93)
t=Image.new('RGBA',(1024*2,1024),(251,240,220,255)); t.alpha_composite(sh,(0,0)); t.alpha_composite(J('tja_emblem_coin'),(1100,20)); b=Image.new('RGBA',(400,400),(88,56,48,255)); b.alpha_composite(J('tja_jar_polish').resize((400,400))); t.paste(b,(1640,20)); b=Image.new('RGBA',(1000,480),(88,56,48,255)); b.alpha_composite(g.resize((960,480))); t.paste(b,(1040,540)); t.convert('RGB').save('/tmp/w/art/c2.jpg',quality=93)
