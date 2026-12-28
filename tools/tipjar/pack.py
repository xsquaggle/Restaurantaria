# From the renders in f1 to the seven pictures (1024 px at most a side), and the places on them.
import sys, os, json, numpy as np
from PIL import Image, ImageFilter
sys.path.insert(0,'/tmp/w/art')
from grow import grow, INK
D='f1/'; O='out/'; os.makedirs(O,exist_ok=True)
I=lambda n:Image.open(f'{D}{n}.png').convert('RGBA')
def outlined(im,r,ink=INK):
    # half a pixel under the paint, so no light shows between the two
    a=im.getchannel('A'); g=grow(a,r); b=Image.new('RGBA',im.size,ink+(0,)); b.putalpha(g); b.alpha_composite(im); return b
W=1024
sil=I('dirty').getchannel('A')
g=np.asarray(grow(sil,11),dtype=np.float32)/255; m=np.asarray(sil,dtype=np.float32)/255
L=np.zeros((W,W,4),np.uint8); L[...,:3]=INK; L[...,3]=np.clip(g*(1-m**1.6),0,1)*255+.5
ln=Image.fromarray(L,'RGBA')
fr=np.asarray(I('front')).copy(); a=fr[...,3].astype(np.float32)/255; t=np.clip((a-.08)/.36,0,1); t=t*t*(3-2*t); fr[...,3]=a*(.5+.5*t)*255+.5 # the middle of the glass clearer, so the gold keeps its colour
f=Image.new('RGBA',(W,W)); f.alpha_composite(Image.fromarray(fr)); f.alpha_composite(ln); f.save(O+'tja_jar_front.png')
I('back').save(O+'tja_jar_back.png')
outlined(I('dirty'),11).save(O+'tja_jar_dirty.png')
p=np.asarray(I('polish'),dtype=np.float32); lum=p[...,:3].max(2)*(p[...,3]/255); q=np.zeros((W,W,4),np.uint8); q[...,:3]=255; q[...,3]=np.clip(lum*1.1-6,0,255)
Image.fromarray(q,'RGBA').save(O+'tja_jar_polish.png')
full=Image.fromarray((g*255).astype('uint8'))
# two cells of 512: the soft silhouette, and the same with the jar cut out of it (light that goes round the glass, not through it)
big=Image.new('L',(int(W*1.4+.5),)*2,0); o=(big.width-W)//2; big.paste(full,(o,o)); sm=big.resize((512,512),Image.LANCZOS)
soft=sm.filter(ImageFilter.GaussianBlur(15)); wide=np.asarray(sm.filter(ImageFilter.GaussianBlur(24)),dtype=np.float32)/255; near=np.asarray(sm.filter(ImageFilter.GaussianBlur(9)),dtype=np.float32)/255
hole=np.asarray(sm.filter(ImageFilter.MinFilter(5)).filter(ImageFilter.GaussianBlur(1.2)),dtype=np.float32)/255
ringy=np.clip(np.maximum(wide*1.25,near*.95),0,1)*(1-hole)
s=np.zeros((512,1024,4),np.uint8); s[...,:3]=255; s[:,:512,3]=np.asarray(soft); s[:,512:,3]=ringy*255; Image.fromarray(s,'RGBA').save(O+'tja_jar_glow.png')
ys,xs=np.where(g>0.5); box=dict(left=xs.min()/W,right=(xs.max()+1)/W,top=ys.min()/W,base=(ys.max()+1)/W)
sheet=Image.new('RGBA',(1024,1024)); info={'box':box}
for i in range(12):
    im=I(f'spin{i:02d}'); # 384 px, the coin about 300 across
    a=np.asarray(im.getchannel('A')); w=(np.where(a.max(0)>127)[0]); 
    if i==0: info['spin0']=(int(w[-1]-w[0]+1)); cs=215/(w[-1]-w[0]+1)
    im=outlined(im,5.4/cs); n=int(round(384*cs)); im=im.resize((n,n),Image.LANCZOS); c=Image.new('RGBA',(256,256)); c.alpha_composite(im.crop(((n-256)//2,(n-256)//2,(n-256)//2+256,(n-256)//2+256)) if n>=256 else im, (0,0) if n>=256 else ((256-n)//2,)*2)
    sheet.paste(c,((i%4)*256,(i//4)*256))
S=0.86; side=256/S
for i,k in enumerate('ABCD'):
    im=outlined(I('coin'+k),6.2); a=np.asarray(im.getchannel('A')); y=np.where(a.max(1)>8)[0]; x=np.where(a.max(0)>8)[0]
    cx,cy=(x[0]+x[-1]+1)/2,(y[0]+y[-1]+1)/2; info['coin'+k]=dict(x=round(cx/W,4),y=round(cy/W,4),w=int(x[-1]-x[0]+1),h=int(y[-1]-y[0]+1),size=round(side/W,4))
    c=im.transform((256,256),Image.AFFINE,(1/S,0,cx-side/2,0,1/S,cy-side/2),Image.BICUBIC); sheet.paste(c,(i*256,768))
sheet.save(O+'tja_coin_sheet.png')
e=I('emblem'); e=outlined(e,15); a=np.asarray(e.getchannel('A')); y=np.where(a.max(1)>8)[0]; x=np.where(a.max(0)>8)[0]; cx,cy=(x[0]+x[-1])/2,(y[0]+y[-1])/2; n=max(x[-1]-x[0],y[-1]-y[0])+10
e=e.crop((int(cx-n/2),int(cy-n/2),int(cx-n/2)+int(n),int(cy-n/2)+int(n))).resize((512,512),Image.LANCZOS); e.save(O+'tja_emblem_coin.png')
json.dump(info,open(O+'info.json','w'),default=float,indent=1); print(json.dumps(info,default=float))
