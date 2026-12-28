# The bench pictures, rendered from Astra's own model (prop3d_bench_roblox.glb): the whole
# bench and each of its parts from one camera, so the parts laid over each other are the bench.
# usage: python scene.py <parts,...> <width> <samples> <out folder> [dirty|polish|emblem], with bpy
# installed and BENCH_GLB naming the model (models/upgrades/ in the shared folder). post.py then
# draws the house contour round them, cuts the parts and prints their places for BenchPlan.
import bpy, math, sys, os, json
from mathutils import Vector
a=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else sys.argv[1:]
WHAT=a[0].split(','); W=int(a[1]); SPP=int(a[2]); OUT=a[3]; os.makedirs(OUT,exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=os.environ['BENCH_GLB'])
S=bpy.context.scene
def solo(o):
    for p in list(bpy.context.selected_objects): p.select_set(False)
    o.select_set(True); bpy.context.view_layer.objects.active=o
def box(o):
    c=[o.matrix_world@v.co for v in o.data.vertices]
    return Vector([min(p[i] for p in c) for i in range(3)]),Vector([max(p[i] for p in c) for i in range(3)])
P={}
for key in ('frame','wood','fasteners'):
    o=bpy.data.objects['prop3d_bench_'+key]; m=o.matrix_world.copy(); o.parent=None; o.matrix_world=m; solo(o)
    bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
    bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.mesh.remove_doubles(threshold=1e-5); bpy.ops.mesh.separate(type='LOOSE'); bpy.ops.object.mode_set(mode='OBJECT')
    for q in list(bpy.context.selected_objects):
        lo,hi=box(q); mid=(lo+hi)/2
        if key=='frame': n='frameL' if mid.x<0 else 'frameR'
        elif key=='wood': n='back' if mid.z>.6 else ('seatF' if mid.y<0 else 'seatB')
        else: n=('rivetB' if mid.z>.6 else 'rivetT' if mid.z>.3 else 'rivetU')+('L' if mid.x<0 else 'R')
        P[n]=q; q.name=n
        for f in q.data.polygons: f.use_smooth=True
for n,o in P.items():
    if n.startswith('rivet'):      # chunkier, so all six read from the front
        lo,hi=box(o); mid=(lo+hi)/2; k=1.75
        base=Vector((mid.x,hi.y,mid.z)) if n[5]=='B' else Vector((hi.x if n[-1]=='L' else lo.x,mid.y,mid.z))
        if n[5]!='B': base.y=-.238
        for v in o.data.vertices:
            d=v.co-Vector((base.x,mid.y,mid.z)) if n[5]!='B' else v.co-base
            v.co=base+(d*k if n[5]=='B' else Vector((d.x*5.2,d.y*2.1,d.z*2.1)))
def srgb(r,g,b):
    f=lambda c:(c/255/12.92 if c/255<=0.04045 else ((c/255+0.055)/1.055)**2.4); return (f(r),f(g),f(b),1)
def mat(name,build):
    m=bpy.data.materials.new(name); m.use_nodes=True; nt=m.node_tree; nt.nodes.clear()
    out=nt.nodes.new('ShaderNodeOutputMaterial'); b=nt.nodes.new('ShaderNodeBsdfPrincipled'); nt.links.new(b.outputs[0],out.inputs[0]); build(nt,b,out); return m
def ramp(nt,src,stops):
    r=nt.nodes.new('ShaderNodeValToRGB'); e=r.color_ramp.elements; r.color_ramp.interpolation='EASE'
    e[0].position,e[0].color=stops[0]; e[1].position,e[1].color=stops[-1]
    for p,c in stops[1:-1]: e.new(p).color=c
    nt.links.new(src,r.inputs[0]); return r.outputs[0]
def mix(nt,kind,fac,x,y):
    m=nt.nodes.new('ShaderNodeMix'); m.data_type='RGBA'; m.blend_type=kind
    for s,v in (('Factor',fac),('A',x),('B',y)):
        if hasattr(v,'node'): nt.links.new(v,m.inputs[s if s=='Factor' else s])
        else: m.inputs[s].default_value=v
    return m.outputs['Result']
def sock(m,name): return [s for s in m.inputs if s.name==name and s.enabled][0]
def mixc(nt,kind,fac,x,y):
    m=nt.nodes.new('ShaderNodeMix'); m.data_type='RGBA'; m.blend_type=kind
    for s,v in (('Factor',fac),('A',x),('B',y)):
        t=sock(m,s)
        if isinstance(v,(int,float,tuple)): t.default_value=v
        else: nt.links.new(v,t)
    return [o for o in m.outputs if o.enabled][0]
def wood(dirty):
    def b_(nt,b,out):
        N,L=nt.nodes,nt.links
        geo=N.new('ShaderNodeNewGeometry'); mp=N.new('ShaderNodeMapping'); L.new(geo.outputs['Position'],mp.inputs[0])
        mp.inputs['Scale'].default_value=(1.1,7,9)
        n=N.new('ShaderNodeTexNoise'); n.inputs['Scale'].default_value=1.7; n.inputs['Detail'].default_value=2.2; n.inputs['Distortion'].default_value=.5; L.new(mp.outputs[0],n.inputs['Vector'])
        base=ramp(nt,n.outputs[0],[(.28,srgb(222,122,38)),(.45,srgb(240,150,58)),(.58,srgb(250,170,78)),(.74,srgb(255,190,104))])
        # a few long painted grain lines
        w=N.new('ShaderNodeTexWave'); w.wave_type='BANDS'; w.bands_direction='Z'; w.inputs['Scale'].default_value=.36; w.inputs['Distortion'].default_value=7.5; w.inputs['Detail'].default_value=.6; w.inputs['Detail Scale'].default_value=.42; w.inputs['Phase Offset'].default_value=1.3
        mw=N.new('ShaderNodeMapping'); L.new(geo.outputs['Position'],mw.inputs[0]); mw.inputs['Scale'].default_value=(1.55,9,11); L.new(mw.outputs[0],w.inputs['Vector'])
        line=ramp(nt,w.outputs[0],[(.0,(1,1,1,1)),(.10,(0,0,0,1)),(1,(0,0,0,1))])
        fade=N.new('ShaderNodeTexNoise'); fade.inputs['Scale'].default_value=2.4; L.new(geo.outputs['Position'],fade.inputs['Vector'])
        fd=ramp(nt,fade.outputs[0],[(.40,(.12,.12,.12,1)),(.62,(.9,.9,.9,1))]); line=mixc(nt,'MULTIPLY',1.0,line,fd)
        base=mixc(nt,'MULTIPLY',line,base,srgb(222,158,104))
        b.inputs['Roughness'].default_value=.42; b.inputs['Coat Weight'].default_value=.55; b.inputs['Coat Roughness'].default_value=.22
        L.new(base,b.inputs['Base Color'])
        if dirty: grime(nt,b,out,base,geo,srgb(150,132,104),srgb(92,74,52),.86)
    return b_
def grime(nt,b,out,base,geo,dust,mud,most):
    N,L=nt.nodes,nt.links
    n=N.new('ShaderNodeTexNoise'); n.inputs['Scale'].default_value=5.5; n.inputs['Detail'].default_value=4; n.inputs['Roughness'].default_value=.6; L.new(geo.outputs['Position'],n.inputs['Vector'])
    f=ramp(nt,n.outputs[0],[(.30,(.52,.52,.52,1)),(.52,(.74,.74,.74,1)),(.70,(most,most,most,1))])
    grey=N.new('ShaderNodeHueSaturation'); grey.inputs['Saturation'].default_value=.45; grey.inputs['Value'].default_value=.62; L.new(base,grey.inputs['Color']) if not isinstance(base,tuple) else setattr(grey.inputs['Color'],'default_value',base)
    c=mixc(nt,'MIX',f,grey.outputs[0],dust)
    s=N.new('ShaderNodeTexNoise'); s.inputs['Scale'].default_value=9; s.inputs['Detail'].default_value=2; L.new(geo.outputs['Position'],s.inputs['Vector'])
    sp=ramp(nt,s.outputs[0],[(.60,(0,0,0,1)),(.655,(.75,.75,.75,1)),(1,(.75,.75,.75,1))])
    c=mixc(nt,'MIX',sp,c,mud)
    L.new(c,b.inputs['Base Color']); b.inputs['Roughness'].default_value=.95; b.inputs['Coat Weight'].default_value=0; b.inputs['Specular IOR Level'].default_value=.12
def enamel(dirty):
    def b_(nt,b,out):
        N,L=nt.nodes,nt.links; geo=N.new('ShaderNodeNewGeometry'); z=N.new('ShaderNodeSeparateXYZ'); L.new(geo.outputs['Position'],z.inputs[0])
        base=ramp(nt,z.outputs['Z'],[(0,srgb(112,190,166)),(.028,srgb(112,190,166)),(.4,srgb(138,212,188)),(.85,srgb(158,226,204))])
        foot=N.new('ShaderNodeMath'); foot.operation='LESS_THAN'; foot.inputs[1].default_value=.036; L.new(z.outputs['Z'],foot.inputs[0])
        base=mixc(nt,'MIX',foot.outputs[0],base,srgb(58,118,104))
        b.inputs['Roughness'].default_value=.33; b.inputs['Coat Weight'].default_value=.7; b.inputs['Coat Roughness'].default_value=.12
        L.new(base,b.inputs['Base Color'])
        if dirty: grime(nt,b,out,base,geo,srgb(134,140,116),srgb(92,78,56),.78)
    return b_
def gold(nt,b,out):
    b.inputs['Base Color'].default_value=srgb(255,186,44); b.inputs['Metallic'].default_value=.35; b.inputs['Roughness'].default_value=.24; b.inputs['Coat Weight'].default_value=.8
    b.inputs['Emission Color'].default_value=srgb(255,150,20); b.inputs['Emission Strength'].default_value=.12
DIRT='dirty' in a[4:]; POL='polish' in a[4:]
mw,me,mg=mat('w',wood(DIRT)),mat('e',enamel(DIRT)),mat('g',gold)
if DIRT and 'emblem' in a[4:]:      # the loose rivets are dulled in the game; here they are in the picture
    q=[n for n in mg.node_tree.nodes if n.type=='BSDF_PRINCIPLED'][0]; q.inputs['Base Color'].default_value=srgb(150,122,74); q.inputs['Roughness'].default_value=.8; q.inputs['Coat Weight'].default_value=0; q.inputs['Emission Strength'].default_value=0
if POL:
    def shiny(nt,b,out):
        g=nt.nodes.new('ShaderNodeBsdfGlossy'); g.inputs['Roughness'].default_value=.16; fr=nt.nodes.new('ShaderNodeFresnel'); fr.inputs['IOR'].default_value=1.9
        bl=nt.nodes.new('ShaderNodeEmission'); bl.inputs['Strength'].default_value=0; mx=nt.nodes.new('ShaderNodeMixShader'); nt.links.new(fr.outputs[0],mx.inputs[0]); nt.links.new(bl.outputs[0],mx.inputs[1]); nt.links.new(g.outputs[0],mx.inputs[2]); nt.links.new(mx.outputs[0],out.inputs[0])
    mw=me=mg=mat('s',shiny)
for n,o in P.items():
    o.data.materials.clear(); o.data.materials.append(mg if n.startswith('rivet') else me if n.startswith('frame') else mw)
w=bpy.data.worlds.new('w'); S.world=w; w.use_nodes=True; bg=w.node_tree.nodes['Background']; bg.inputs[0].default_value=(1,.93,.84,1); bg.inputs[1].default_value=0.0 if POL else .62
def area(loc,size,e,col=(1,.94,.84),at=(0,0,.5)):
    l=bpy.data.lights.new('a','AREA'); l.size=size; l.energy=e; l.color=col; o=bpy.data.objects.new('a',l); o.location=loc; S.collection.objects.link(o)
    o.rotation_euler=(Vector(at)-Vector(loc)).to_track_quat('-Z','Y').to_euler(); o.visible_camera=False
area((-2.4,-2.6,3.4),1.6,150); area((3.2,-2.4,1.2),2.6,16,(.8,.95,1)); area((0,1.8,3.2),1.4,60,(1,.9,.7),(0,-.1,.9))
if POL: area((-1,-1.5,4),3.5,200)
cam=bpy.data.cameras.new('c'); c=bpy.data.objects.new('c',cam); S.collection.objects.link(c); S.camera=c
cam.sensor_fit='HORIZONTAL'
FOV,TILT,WIDE,AIM,ASP=24,13,2.02,.487,.66     # degrees, degrees, metres across the picture, height aimed at, height over width
t=math.radians(TILT); d=WIDE/2/math.tan(math.radians(FOV)/2); cam.angle=math.radians(FOV)
tgt=Vector((0,0,AIM)); c.location=tgt+Vector((0,-math.cos(t),math.sin(t)))*d; c.rotation_euler=(tgt-c.location).to_track_quat('-Z','Y').to_euler()
S.render.engine='CYCLES'; S.cycles.samples=SPP; S.cycles.use_denoising=True; S.cycles.max_bounces=5; S.render.film_transparent=True; S.view_settings.view_transform='Standard'; S.render.use_persistent_data=True
S.render.resolution_x=W; S.render.resolution_y=round(W*ASP)
G={'hero':list(P),'rivetF':['rivetBL']}
from bpy_extras.object_utils import world_to_camera_view as wv
EMB='emblem' in a[4:]
if EMB:
    for n,o in P.items():
        for v in o.data.vertices: v.co=Vector((v.co.x*.56,v.co.y*1.25,v.co.z))
    ty,tt=math.radians(24),math.radians(20); d*=.78; c.location=tgt+Vector((math.sin(ty)*math.cos(tt),-math.cos(ty)*math.cos(tt),math.sin(tt)))*d; c.rotation_euler=(tgt-c.location).to_track_quat('-Z','Y').to_euler(); S.render.resolution_y=W
bpy.context.view_layer.update()
info={n:[round(v,4) for v in (lambda q:(q.x,1-q.y))(wv(S,c,(box(o)[0]+box(o)[1])/2))] for n,o in P.items()}
json.dump(info,open(OUT+'/places.json','w'),indent=1)
if WHAT==['rivet']:      # one rivet close up (width 6200 for a picture of 256), rounder than the model's
    P['rivetBL'].modifiers.new('s','SUBSURF').render_levels=3; x,y=info['rivetBL']; r=S.render; r.use_border=r.use_crop_to_border=True
    r.border_min_x,r.border_max_x,r.border_min_y,r.border_max_y=x-.03,x+.03,1-y-.03/ASP,1-y+.03/ASP; G['rivet']=['rivetBL']
for n in WHAT:
    show=G.get(n,[n])
    for k,o in P.items(): o.hide_render=k not in show
    S.render.filepath=f'{OUT}/{n}.png'; bpy.ops.render.render(write_still=True)
