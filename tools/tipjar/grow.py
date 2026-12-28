import cv2, numpy as np
from PIL import Image
INK=(74,36,24)
def grow(mask,r):
    W,H=mask.size; m=np.asarray(mask.resize((W*2,H*2),Image.BILINEAR)); d=cv2.distanceTransform((m<=127).astype('uint8'),cv2.DIST_L2,5)
    g=np.clip(2*r-d+0.5,0,1)*255
    return Image.fromarray(g.astype('uint8')).resize((W,H),Image.LANCZOS)
