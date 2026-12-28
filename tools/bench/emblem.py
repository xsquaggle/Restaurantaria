# A small emblem from a square render (scene.py's emblem view, or brush.py's): the thick house
# contour, set at a slight angle and fitted to its square.
# usage: python emblem.py <render.png> <out.png> [size 768] [degrees 9] [contour 0.027, of its size]
# (the rivet: scene.py rivet 6200 48 <folder>, then 192 0 0.153)
import sys, numpy as np
from PIL import Image
from scipy.ndimage import distance_transform_edt as edt, gaussian_filter as blur
size=int(sys.argv[3]) if len(sys.argv)>3 else 768; turn=float(sys.argv[4]) if len(sys.argv)>4 else 9
im=Image.open(sys.argv[1]).convert('RGBA'); pad=im.width//5
big=Image.new('RGBA',(im.width+2*pad,)*2,(74,36,24,0)); big.paste(im,(pad,pad))
q=np.asarray(big).astype(np.float32); x0,y0,x1,y1=big.getchannel('A').point(lambda v:255*(v>8)).getbbox()
r=max(x1-x0,y1-y0)*(float(sys.argv[5]) if len(sys.argv)>5 else .027)
g=np.clip(r-blur(edt(q[...,3]<128),r*.16)+.5,0,1); a=q[...,3:]/255
rgb=q[...,:3]*a+np.array([74,36,24])*(1-a); al=np.maximum(a[...,0],g)
o=Image.fromarray(np.dstack([rgb,al*255]).astype(np.uint8),'RGBA').rotate(turn,Image.BICUBIC,fillcolor=(74,36,24,0))
o=o.crop(o.getchannel('A').point(lambda v:255*(v>8)).getbbox()); k=size*.97/max(o.size); o=o.resize((round(o.width*k),round(o.height*k)),Image.LANCZOS)
s=Image.new('RGBA',(size,size),(74,36,24,0)); s.paste(o,((size-o.width)//2,(size-o.height)//2)); s.save(sys.argv[2])
