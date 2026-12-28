# House chocolate contours round the renders, each part cut to its own box, the glow, the polish light.
import sys, json, numpy as np
from PIL import Image, ImageFilter
from scipy.ndimage import distance_transform_edt as edt, gaussian_filter as blur
import os
clean,dirty,pol,out=sys.argv[1:5]; os.makedirs(out,exist_ok=True); INK=np.array([74,36,24],float)
def I(d,n): return np.asarray(Image.open(f'{d}/{n}.png').convert('RGBA')).astype(np.float32)
H=I(clean,'hero'); h,w=H.shape[:2]; k=w/1400
PAD=int(20*k)
def pad(a): return np.pad(a,((PAD,PAD),(PAD,PAD),(0,0)))
def ring(alpha,r):      # 1 inside the grown silhouette, soft edge
    d=blur(edt(alpha<128).astype(np.float32),1.6*k); return np.clip(r-d+.5,0,1)
def over(top,bot):
    ta,ba=top[...,3:]/255,bot[...,3:]/255; oa=ta+ba*(1-ta)
    c=(top[...,:3]*ta+bot[...,:3]*ba*(1-ta))/np.maximum(oa,1e-4); return np.dstack([c,oa*255])
def inked(a,r):
    a=pad(a); g=ring(a[...,3],r); b=np.zeros_like(a); b[...,:3]=INK; b[...,3]=g*255; return over(a,b)
FINAL=float(sys.argv[5]) if len(sys.argv)>5 else 1.0      # the saved size against the drawn one
def down(im,size):      # with the colour weighed by how solid it is, so no pale fringe
    p=np.asarray(im).astype(np.float32); p=p.copy(); p[...,:3]*=p[...,3:]/255
    q=np.stack([np.asarray(Image.fromarray(p[...,i]).resize(size,Image.LANCZOS)) for i in range(4)],-1); a=np.clip(q[...,3:],0,255)
    return Image.fromarray(np.dstack([np.clip(np.where(a>.5,q[...,:3]*255/np.maximum(a,.5),0),0,255),a]).round().astype(np.uint8),'RGBA')
def save(a,n,box=None,size=None):
    im=Image.fromarray(np.clip(a+.5,0,255).astype(np.uint8),'RGBA')
    if box: im=im.crop(box)
    if FINAL!=1 and not size: size=(max(1,round(im.width*FINAL)),max(1,round(im.height*FINAL)))
    elif size: size=(round(size[0]*FINAL),round(size[1]*FINAL))
    if size: im=down(im,size)
    im.save(f'{out}/{n}.png'); return im
OUTER,PART=10*k,8*k
places=json.load(open(clean+'/places.json')); meta={'canvas':[w+2*PAD,h+2*PAD],'parts':{}}
order=['frameL','frameR','seatB','seatF','back']
def cut(a,n):
    al=a[...,3]>3; ys,xs=np.where(al.any(1))[0],np.where(al.any(0))[0]; b=(max(0,int(xs[0])-2),max(0,int(ys[0])-2),min(a.shape[1],int(xs[-1])+3),min(a.shape[0],int(ys[-1])+3)); return b
whole=None
for n in order:
    a=inked(I(clean,n),PART); b=cut(a,n); save(a,'bnc_'+n,b); save(inked(I(dirty,n),PART),'bnc_'+n+'_dirty',b)
    cw,ch=meta['canvas']; meta['parts'][n]={'x':(b[0]+b[2])/2/cw,'y':(b[1]+b[3])/2/ch,'w':(b[2]-b[0])/cw,'h':(b[3]-b[1])/ch,'px':[b[2]-b[0],b[3]-b[1]]}
    whole=a if whole is None else over(a,whole)
if os.path.exists(f'{clean}/rivetF.png'):
    a=inked(I(clean,'rivetF'),PART*.8); b=cut(a,'r'); save(a,'bnc_rivet',b); meta['rivet']={'w':(b[2]-b[0])/meta['canvas'][0]}
for n,p in places.items():
    if n.startswith('rivet'): meta['parts'][n]={'x':(p[0]*w+PAD)/(w+2*PAD),'y':(p[1]*h+PAD)/(h+2*PAD)}
# the finished bench: the same contours (thinner between the parts), full light and shade, thick outline
hero=pad(H); alpha=hero[...,3]
lines=np.zeros(alpha.shape,np.float32); cover=np.zeros(alpha.shape,bool)
for n in reversed(order):
    m=pad(I(clean,n))[...,3]; g=ring(m,4.2*k)*(m<128); lines=np.maximum(lines,g*(~cover)*(alpha>128)); cover|=m>=128
L=np.zeros_like(hero); L[...,:3]=INK; L[...,3]=lines*255*.92
hero2=over(L,hero); hero2[...,3]=np.maximum(hero[...,3],0)
g=np.zeros_like(hero); g[...,:3]=INK; g[...,3]=ring(alpha,OUTER)*255
hero2=over(hero2,g)
# the two rivets on the backrest keep their own contour, as the loose ones have
r=inked(I(clean,'rivetF'),PART*.8); hero2=over(r,hero2)
dx=round((places['rivetBR'][0]-places['rivetBL'][0])*w); hero2=over(np.roll(r,dx,1),hero2)
save(hero2,'bnc_hero'); save(whole,'preview_parts')
p=pad(I(pol,'hero')); lum=p[...,:3].max(2)*(p[...,3]/255); q=np.full_like(p,255); q[...,3]=np.clip(lum*1.15-8,0,255); save(q,'bnc_polish',None,(meta['canvas'][0]//2,meta['canvas'][1]//2))
m=blur(np.clip(alpha/255,0,1),1.0*k); m=np.clip((1-ring(255-alpha,3*k)),0,1)*np.clip(alpha/255,0,1); s_=np.full_like(p,255); s_[...,3]=np.clip(m*255*.72+q[...,3]*.6,0,255); save(s_,'bnc_light',None,(meta['canvas'][0]//2,meta['canvas'][1]//2))
W2,H2=int(w*1.24),int(h*1.36); gl=np.zeros((H2,W2),np.uint8); oy,ox=(H2-h)//2,(W2-w)//2; sil=H[...,3].astype(np.uint8); gl[oy:oy+h,ox:ox+w]=sil
gi=Image.fromarray(gl).resize((640,round(640*H2/W2)),Image.LANCZOS).filter(ImageFilter.GaussianBlur(11)); z=Image.new('RGBA',gi.size,(255,255,255,0)); z.putalpha(gi); z.save(f'{out}/bnc_glow.png')
meta['glow']=[W2/meta['canvas'][0],H2/meta['canvas'][1]]
json.dump(meta,open(f'{out}/meta.json','w'),indent=1); print(json.dumps(meta))
