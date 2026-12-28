
import json,numpy as np
from PIL import Image, ImageDraw, ImageFont
O='/tmp/w/art/out/'; J=lambda n:Image.open(O+n+'.png').convert('RGBA'); info=json.load(open(O+'info.json')); W=1024
def jar(coins,bg,halo=True):
    s=Image.new('RGBA',(W,W),bg); g=J('tja_jar_glow')
    if halo:
        h=np.asarray(g.crop((512,0,1024,512)).resize((1434,1434))).copy(); h[...,:3]=(255,196,64); s.alpha_composite(Image.fromarray(h).crop((205,205,1229,1229)))
    s.alpha_composite(J('tja_jar_back')); sh=J('tja_coin_sheet')
    if coins:
        for i,k in enumerate('ABCD'):
            c=info['coin'+k]; n=round(c['size']*W); s.alpha_composite(sh.crop((i*256,768,i*256+256,1024)).resize((n,n),Image.BICUBIC),(round(c['x']*W-n/2),round(c['y']*W-n/2)))
    s.alpha_composite(J('tja_jar_front')); return s
CR=(251,240,220,255); BR=(88,56,48,255)
S=Image.new('RGBA',(1600,1000),CR); d=ImageDraw.Draw(S)
try: F=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',19)
except Exception: F=ImageFont.load_default(19)
def put(im,box,label,dark=False):
    x,y,w,h=box
    if dark: d.rectangle((x,y,x+w,y+h),fill=BR)
    im=im.copy(); im.thumbnail((w,h),Image.LANCZOS); S.alpha_composite(im.convert('RGBA'),(x+(w-im.width)//2,y+(h-im.height)//2)); d.text((x+w/2,y+h+16),label,fill=(74,36,24),font=F,anchor='mm')
put(jar(True,CR),(10,10,560,560),'How they look together')
dk=J('tja_jar_dirty'); put(dk,(590,10,480,480),'1  Grimy jar (tinted near black at the start)')
put(J('tja_emblem_coin'),(1110,30,440,440),'2  Coin emblem')
b=Image.new('RGBA',(W,W),(0,0,0,0)); b.alpha_composite(J('tja_jar_back')); put(b,(20,640,290,290),'3  Glass, back'); put(J('tja_jar_front'),(330,640,290,290),'4  Glass, front')
put(J('tja_coin_sheet'),(640,600,340,340),'5  Coins: falling and at rest'); put(J('tja_jar_polish'),(1000,640,260,260),'6  Glass shine',True); put(J('tja_jar_glow'),(1290,640,300,260),'7  Glow and shadow',True)
S.convert('RGB').save('/tmp/w/art/ask.jpg',quality=93)
