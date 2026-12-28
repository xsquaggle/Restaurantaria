# The hand brush that pushes the leaves off (bnc_brush), modelled here and lit like the bench.
# usage: python brush.py <width> <samples> <out.png>, with bpy installed; its house contour is added at the end.
import bpy, math, sys, os, random, re
from mathutils import Vector
W,SPP,OUT=int(sys.argv[1]),int(sys.argv[2]),sys.argv[3]
bpy.ops.wm.read_factory_settings(use_empty=True); S=bpy.context.scene
src=open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'scene.py')).read()
exec(src[src.index('def srgb('):src.index("DIRT='dirty'")])      # the bench's own wood, enamel and gold
def add(name,me,m,bevel=0,seg=6,sub=0):
    o=bpy.data.objects.new(name,me); S.collection.objects.link(o); me.materials.append(m)
    if bevel: b=o.modifiers.new('b','BEVEL'); b.width=bevel; b.segments=seg; b.limit_method='NONE'
    if sub: s=o.modifiers.new('s','SUBSURF'); s.levels=s.render_levels=sub
    for p in me.polygons: p.use_smooth=True
    return o
def slab(hx,hy,z0,z1,n,arch=0,taper=1.0):     # a rounded-ended block along x, its top arched like a hand brush's back
    import bmesh
    bm=bmesh.new(); ring=[]
    for k in range(n):
        t=2*math.pi*k/n; c,s=math.cos(t),math.sin(t); e=.42
        ring.append((hx*abs(c)**e*math.copysign(1,c),hy*abs(s)**e*math.copysign(1,s)))
    a=[bm.verts.new((x,y,z0)) for x,y in ring]; b=[bm.verts.new((x*taper,y*taper,z1+arch*(1-(x/hx)**2))) for x,y in ring]
    for k in range(n): bm.faces.new((a[k],a[(k+1)%n],b[(k+1)%n],b[k]))
    bm.faces.new(b); bm.faces.new(a[::-1]); me=bpy.data.meshes.new('s'); bm.to_mesh(me); bm.free(); return me
mw,me_=mat('w',wood(False)),mat('e',enamel(False))
def bristle(nt,b,out):
    geo=nt.nodes.new('ShaderNodeNewGeometry'); z=nt.nodes.new('ShaderNodeSeparateXYZ'); nt.links.new(geo.outputs['Position'],z.inputs[0])
    nt.links.new(ramp(nt,z.outputs['Z'],[(0,srgb(255,252,240)),(.14,srgb(253,240,212)),(.32,srgb(222,190,142))]),b.inputs['Base Color']); b.inputs['Roughness'].default_value=.7
mb=mat('b',bristle)
# z: bristles 0 to .34, the mint collar to .46, the wooden back above it
add('back',slab(.90,.31,.41,.66,96,.13,.94),mw,.075,10)
add('collar',slab(.945,.345,.30,.44,96),me_,.04,8)
random.seed(4)
import bmesh
for row in range(4):
    for i in range(17):
        x=-.83+1.66*i/16; y=(-.24,-.08,.08,.24)[row]; bm=bmesh.new(); r0,r1=.043,.057
        lean=.09*x+random.uniform(-.014,.014); top=[];bot=[]
        for k in range(12):
            t=2*math.pi*k/12; top.append(bm.verts.new((x+r0*math.cos(t),y+r0*math.sin(t),.33))); bot.append(bm.verts.new((x+lean+r1*math.cos(t),y*1.25+r1*math.sin(t),random.uniform(-.004,.012))))
        for k in range(12): bm.faces.new((bot[k],bot[(k+1)%12],top[(k+1)%12],top[k]))
        bm.faces.new(bot[::-1]); me=bpy.data.meshes.new('t'); bm.to_mesh(me); bm.free(); add('t',me,mb,.017,4)
w=bpy.data.worlds.new('w'); S.world=w; w.use_nodes=True; bg=w.node_tree.nodes['Background']; bg.inputs[0].default_value=(1,.93,.84,1); bg.inputs[1].default_value=.62
exec(src[src.index('def area('):src.index("if POL: area")].replace('at=(0,0,.5)','at=(0,0,.3)'))
cam=bpy.data.cameras.new('c'); c=bpy.data.objects.new('c',cam); S.collection.objects.link(c); S.camera=c; cam.angle=math.radians(24)
tgt=Vector((0,0,.40)); ty,tt=math.radians(-9),math.radians(17); d=2.12/2/math.tan(math.radians(12))
c.location=tgt+Vector((math.sin(ty)*math.cos(tt),-math.cos(ty)*math.cos(tt),math.sin(tt)))*d; c.rotation_euler=(tgt-c.location).to_track_quat('-Z','Y').to_euler()
S.render.engine='CYCLES'; S.cycles.samples=SPP; S.cycles.use_denoising=True; S.render.film_transparent=True; S.view_settings.view_transform='Standard'
S.render.resolution_x=S.render.resolution_y=W; S.render.filepath=OUT; bpy.ops.render.render(write_still=True)
# the house contour, thick outside and thin where the parts meet is left to the shading
import numpy as np
from PIL import Image
from scipy.ndimage import distance_transform_edt as edt, gaussian_filter as blur
q=np.asarray(Image.open(OUT).convert('RGBA')).astype(np.float32); k=W/512
g=np.clip(7*k-blur(edt(q[...,3]<128),1*k)+.5,0,1); a=q[...,3:]/255; rgb=q[...,:3]*a+np.array([74,36,24])*(1-a); al=np.maximum(a[...,0],g)
im=Image.fromarray(np.dstack([rgb,al*255]).astype(np.uint8),'RGBA').rotate(3,Image.BICUBIC); im.resize((512,512),Image.LANCZOS).save(OUT)
