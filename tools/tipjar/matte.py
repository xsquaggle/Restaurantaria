# colour and alpha from the pair over black and over white (display values are linearised first)
import sys, numpy as np
from PIL import Image
d=sys.argv[1]
lin=lambda c:np.where(c<=0.04045,c/12.92,((c+0.055)/1.055)**2.4); enc=lambda c:np.where(c<=0.0031308,c*12.92,1.055*np.clip(c,0,None)**(1/2.4)-0.055)
for n in sys.argv[2:]:
    K,W=[lin(np.asarray(Image.open(f'{d}/{n}{t}.png').convert('RGB'),dtype=np.float32)/255) for t in 'KW']
    a=np.clip(1-(W-K).mean(2),0,1); a[a<0.015]=0
    c=np.where(a[...,None]>0,K/np.maximum(a[...,None],1e-3),0)
    # light brighter than its cover: raise the cover until the colour fits
    m=c.max(2); a2=np.where(m>1,np.clip(a*m,0,1),a); c=np.where(a2[...,None]>0,K/np.maximum(a2[...,None],1e-3),0)
    Image.fromarray((np.dstack([enc(np.clip(c,0,1)),a2])*255+0.5).clip(0,255).astype('uint8'),'RGBA').save(f'{d}/{n}.png')
