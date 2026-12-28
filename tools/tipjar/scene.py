# Blender renders of the real tip jar model (prop3d_tip_jar_roblox.glb). bpy, Cycles, CPU.
import bpy, sys, math, os
from mathutils import Vector, Matrix
argv=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else sys.argv[1:]
WHAT=argv[0].split(','); RES=int(argv[1]); SPP=int(argv[2]); OUT=argv[3]
os.makedirs(OUT,exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath='/tmp/w/ref/jar.glb')
S=bpy.context.scene
glass=bpy.data.objects['prop3d_tip_jar_glass']; coins=bpy.data.objects['prop3d_tip_jar_coins']
for o in (glass,coins):
    bpy.context.view_layer.objects.active=o
    for p in bpy.context.selected_objects: p.select_set(False)
    o.select_set(True)
    m=o.matrix_world.copy(); o.parent=None; o.matrix_world=m
    bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
    bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.mesh.remove_doubles(threshold=1e-5); bpy.ops.object.mode_set(mode='OBJECT')
# coins apart
bpy.context.view_layer.objects.active=coins
bpy.ops.object.select_all(action='DESELECT') if False else None
for p in list(bpy.context.selected_objects): p.select_set(False)
coins.select_set(True); bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.separate(type='LOOSE'); bpy.ops.object.mode_set(mode='OBJECT')
parts=[o for o in bpy.data.objects if o.type=='MESH' and o is not glass]
def box(o):
    c=[o.matrix_world@v.co for v in o.data.vertices]
    return Vector([min(p[i] for p in c) for i in range(3)]),Vector([max(p[i] for p in c) for i in range(3)])
named={}
for o in parts:
    lo,hi=box(o); mid=(lo+hi)/2
    if hi.z>0.1: named['D']=o
    elif mid.x>0: named['C']=o
    elif mid.z>0.045: named['B']=o
    else: named['A']=o
for k,o in named.items(): o.name='coin'+k
for o in parts+[glass]:
    for p in o.data.polygons: p.use_smooth=True
    bpy.context.view_layer.objects.active=o
    if o is glass:
        pass
    else:
        for p in list(bpy.context.selected_objects): p.select_set(False)
        o.select_set(True)
        b=o.modifiers.new('bev','BEVEL'); b.width=0.0019; b.segments=3; b.limit_method='ANGLE'; b.angle_limit=math.radians(35); b.harden_normals=False
        ss=o.modifiers.new('sub','SUBSURF'); ss.levels=2; ss.render_levels=2
if True:
    bpy.context.view_layer.objects.active=glass
    for p in list(bpy.context.selected_objects): p.select_set(False)
    glass.select_set(True); bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.mesh.tris_convert_to_quads(face_threshold=math.radians(60),shape_threshold=math.radians(60)); bpy.ops.object.mode_set(mode='OBJECT')
    print('glass faces',len(glass.data.polygons),'quads',sum(len(p.vertices)==4 for p in glass.data.polygons))
    s=glass.modifiers.new('sub','SUBSURF'); s.levels=2; s.render_levels=2
print('coins',{k:[round(x,3) for x in (box(o)[0]+box(o)[1])/2] for k,o in named.items()})

def ramp(nt,stops,interp='EASE'):
    r=nt.nodes.new('ShaderNodeValToRGB'); r.color_ramp.interpolation=interp
    e=r.color_ramp.elements
    while len(e)>1: e.remove(e[-1])
    e[0].position,e[0].color=stops[0][0],stops[0][1]
    for p,c in stops[1:]:
        x=e.new(p); x.color=c
    return r
def srgb(r,g,b,a=1.0):
    f=lambda c:(c/255/12.92 if c/255<=0.04045 else ((c/255+0.055)/1.055)**2.4)
    return (f(r),f(g),f(b),a)
g1=lambda v:(v,v,v,1)

def coin_material():
    m=bpy.data.materials.new('gold'); m.use_nodes=True; nt=m.node_tree; N=nt.nodes; L=nt.links; N.clear()
    out=N.new('ShaderNodeOutputMaterial'); b=N.new('ShaderNodeBsdfPrincipled')
    at=N.new('ShaderNodeAttribute'); at.attribute_name='Color'
    sep=N.new('ShaderNodeRGBToBW'); L.new(at.outputs['Color'],sep.inputs[0])
    # the model's own tones (recess, rim, star), moved onto the game coin's gold
    r=ramp(nt,[(0.36,srgb(206,92,0)),(0.48,srgb(230,124,0)),(0.60,srgb(240,146,2)),(0.74,srgb(248,170,8))],'LINEAR')
    L.new(sep.outputs[0],r.inputs[0]); L.new(r.outputs[0],b.inputs['Base Color'])
    b.inputs['Metallic'].default_value=0.0; b.inputs['Roughness'].default_value=0.30; b.inputs['Specular IOR Level'].default_value=0.4
    b.inputs['Coat Weight'].default_value=0.9; b.inputs['Coat Roughness'].default_value=0.14
    L.new(r.outputs[0],b.inputs['Emission Color']); b.inputs['Emission Strength'].default_value=0.20
    L.new(b.outputs[0],out.inputs[0]); return m
gold=coin_material()
for o in parts:
    o.data.materials.clear(); o.data.materials.append(gold)

def glass_material(name,half,mode):
    """half: -1 the front half, 1 the back, 0 both. mode: 'glass' or 'polish'."""
    m=bpy.data.materials.new(name); m.use_nodes=True; nt=m.node_tree; N=nt.nodes; L=nt.links; N.clear()
    out=N.new('ShaderNodeOutputMaterial')
    at=N.new('ShaderNodeAttribute'); at.attribute_name='Color'
    lw=N.new('ShaderNodeLayerWeight'); lw.inputs[0].default_value=0.5
    geo=N.new('ShaderNodeNewGeometry')
    # body colour: deep sea green at grazing angles, pale in the middle
    col=ramp(nt,[(0.0,srgb(150,212,196)),(0.35,srgb(116,192,175)),(0.68,srgb(66,152,138)),(1.0,srgb(24,98,92))])
    L.new(lw.outputs['Facing'],col.inputs[0])
    # the thick foot is a deeper green
    pz=N.new('ShaderNodeSeparateXYZ'); L.new(geo.outputs['Position'],pz.inputs[0])
    ft=N.new('ShaderNodeMapRange'); ft.inputs['From Min'].default_value=0.036; ft.inputs['From Max'].default_value=0.028; L.new(pz.outputs['Z'],ft.inputs['Value'])
    fz=N.new('ShaderNodeSeparateXYZ'); L.new(geo.outputs['True Normal'],fz.inputs[0])
    side=N.new('ShaderNodeMapRange'); side.inputs['From Min'].default_value=0.5; side.inputs['From Max'].default_value=0.2; L.new(fz.outputs['Z'],side.inputs['Value'])
    foot=N.new('ShaderNodeMath'); foot.operation='MULTIPLY'; L.new(ft.outputs[0],foot.inputs[0]); L.new(side.outputs[0],foot.inputs[1])
    fc=N.new('ShaderNodeMix'); fc.data_type='RGBA'; L.new(foot.outputs[0],fc.inputs['Factor']); L.new(col.outputs[0],fc.inputs['A']); fc.inputs['B'].default_value=srgb(70,156,140)
    class _c: outputs=[fc.outputs['Result']]
    col=_c
    dm=N.new('ShaderNodeMix'); dm.data_type='RGBA'; dm.blend_type='MULTIPLY'; dm.inputs['Factor'].default_value=1; L.new(col.outputs[0],dm.inputs['A']); dm.inputs['B'].default_value=(0.42,0.42,0.42,1)
    dif=N.new('ShaderNodeBsdfDiffuse'); L.new(dm.outputs['Result'],dif.inputs['Color'])
    emi=N.new('ShaderNodeEmission'); L.new(col.outputs[0],emi.inputs['Color']); emi.inputs['Strength'].default_value=0.66
    add=N.new('ShaderNodeAddShader'); L.new(dif.outputs[0],add.inputs[0]); L.new(emi.outputs[0],add.inputs[1])
    # how solid: the model's own alpha (rim and base thick, walls thin) and the angle
    fr=ramp(nt,[(0.0,g1(0.02)),(0.40,g1(0.05)),(0.62,g1(0.24)),(0.84,g1(0.75)),(1.0,g1(1.0))])
    L.new(lw.outputs['Facing'],fr.inputs[0])
    al=N.new('ShaderNodeMath'); al.operation='MULTIPLY'; L.new(at.outputs['Alpha'],al.inputs[0]); al.inputs[1].default_value=0.80 if half!=1 else 1.25
    mx=N.new('ShaderNodeMath'); mx.operation='ADD'; mx.use_clamp=True; L.new(al.outputs[0],mx.inputs[0])
    frm=N.new('ShaderNodeMath'); frm.operation='MULTIPLY'; L.new(fr.outputs[0],frm.inputs[0]); frm.inputs[1].default_value=0.8
    L.new(frm.outputs[0],mx.inputs[1])
    mx2=N.new('ShaderNodeMath'); mx2.operation='MULTIPLY_ADD'; mx2.use_clamp=True; L.new(foot.outputs[0],mx2.inputs[0]); mx2.inputs[1].default_value=0.42; L.new(mx.outputs[0],mx2.inputs[2]); mx=mx2
    tr=N.new('ShaderNodeBsdfTransparent')
    body=N.new('ShaderNodeMixShader'); L.new(mx.outputs[0],body.inputs[0]); L.new(tr.outputs[0],body.inputs[1]); L.new(add.outputs[0],body.inputs[2])
    gl=N.new('ShaderNodeBsdfGlossy'); gl.inputs['Roughness'].default_value=0.07; gl.inputs['Color'].default_value=(1,1,1,1)
    fres=N.new('ShaderNodeFresnel'); fres.inputs['IOR'].default_value=1.6
    fm=N.new('ShaderNodeMath'); fm.operation='MULTIPLY_ADD'; L.new(fres.outputs[0],fm.inputs[0]); fm.inputs[1].default_value=1.0; fm.inputs[2].default_value=0.03; fm.use_clamp=True
    coat=N.new('ShaderNodeMixShader'); L.new(fm.outputs[0],coat.inputs[0]); L.new(body.outputs[0],coat.inputs[1]); L.new(gl.outputs[0],coat.inputs[2])
    last=coat
    if mode=='polish':
        blk=N.new('ShaderNodeEmission'); blk.inputs['Strength'].default_value=0
        pm=N.new('ShaderNodeMixShader'); pm.inputs[0].default_value=0.8; L.new(blk.outputs[0],pm.inputs[1]); L.new(gl.outputs[0],pm.inputs[2]); last=pm
    # only front faces: the wall's inner side adds nothing but fog
    bf=N.new('ShaderNodeMixShader'); L.new(geo.outputs['Backfacing'],bf.inputs[0]); t3=N.new('ShaderNodeBsdfTransparent')
    L.new(last.outputs[0],bf.inputs[1]); L.new(t3.outputs[0],bf.inputs[2]); last=bf
    if half!=0:
        sep=N.new('ShaderNodeSeparateXYZ'); L.new(geo.outputs['Position'],sep.inputs[0])
        s0=N.new('ShaderNodeMapRange'); s0.inputs['From Min'].default_value=-0.0006; s0.inputs['From Max'].default_value=0.0006
        L.new(sep.outputs['Y'],s0.inputs['Value'])
        ns=N.new('ShaderNodeSeparateXYZ'); L.new(geo.outputs['True Normal'],ns.inputs[0])
        def rng(sock,a,b_):
            r=N.new('ShaderNodeMapRange'); r.inputs['From Min'].default_value=a; r.inputs['From Max'].default_value=b_; L.new(sock,r.inputs['Value']); return r.outputs[0]
        up=rng(ns.outputs['Z'],0.25,0.6); low=rng(sep.outputs['Z'],0.075,0.055)
        fl=N.new('ShaderNodeMath'); fl.operation='MULTIPLY'; L.new(up,fl.inputs[0]); L.new(low,fl.inputs[1])
        # true normals flip toward the viewer on back faces, so ask the outside: the floor is seen from above
        st=N.new('ShaderNodeMath'); st.operation='MAXIMUM'; L.new(s0.outputs[0],st.inputs[0]); L.new(fl.outputs[0],st.inputs[1])
        cut=N.new('ShaderNodeMixShader'); L.new(st.outputs[0],cut.inputs[0])
        t2=N.new('ShaderNodeBsdfTransparent')
        if half<0: L.new(last.outputs[0],cut.inputs[1]); L.new(t2.outputs[0],cut.inputs[2])
        else: L.new(t2.outputs[0],cut.inputs[1]); L.new(last.outputs[0],cut.inputs[2])
        last=cut
    L.new(last.outputs[0],out.inputs[0]); return m

def soot_material():
    m=bpy.data.materials.new('soot'); m.use_nodes=True; nt=m.node_tree; N=nt.nodes; L=nt.links; N.clear()
    out=N.new('ShaderNodeOutputMaterial'); b=N.new('ShaderNodeBsdfPrincipled'); L.new(b.outputs[0],out.inputs[0])
    tc=N.new('ShaderNodeTexCoord'); mp=N.new('ShaderNodeMapping'); L.new(tc.outputs['Object'],mp.inputs[0])
    n1=N.new('ShaderNodeTexNoise'); n1.inputs['Scale'].default_value=16; n1.inputs['Detail'].default_value=5; n1.inputs['Roughness'].default_value=0.62; L.new(mp.outputs[0],n1.inputs[0])
    n2=N.new('ShaderNodeTexNoise'); n2.inputs['Scale'].default_value=70; n2.inputs['Detail'].default_value=3; L.new(mp.outputs[0],n2.inputs[0])
    r1=ramp(nt,[(0.36,srgb(20,14,14)),(0.50,srgb(38,28,26)),(0.62,srgb(66,50,44)),(0.78,srgb(104,84,72))],'EASE'); L.new(n1.outputs[0],r1.inputs[0])
    r2=ramp(nt,[(0.40,g1(0.62)),(0.58,g1(1.0)),(0.72,g1(1.3))],'EASE'); L.new(n2.outputs[0],r2.inputs[0])
    mul=N.new('ShaderNodeMix'); mul.data_type='RGBA'; mul.blend_type='MULTIPLY'; mul.inputs['Factor'].default_value=1
    L.new(r1.outputs[0],mul.inputs['A']); L.new(r2.outputs[0],mul.inputs['B'])
    # dust settles on what faces up
    geo=N.new('ShaderNodeNewGeometry'); sp=N.new('ShaderNodeSeparateXYZ'); L.new(geo.outputs['Normal'],sp.inputs[0])
    up=ramp(nt,[(0.35,g1(0)),(0.95,g1(0.85))]); L.new(sp.outputs['Z'],up.inputs[0])
    d=N.new('ShaderNodeMix'); d.data_type='RGBA'; L.new(up.outputs[0],d.inputs['Factor']); L.new(mul.outputs['Result'],d.inputs['A']); d.inputs['B'].default_value=srgb(120,100,86)
    L.new(d.outputs['Result'],b.inputs['Base Color']); b.inputs['Roughness'].default_value=0.85
    bp=N.new('ShaderNodeBump'); bp.inputs['Strength'].default_value=0.35; bp.inputs['Distance'].default_value=0.004; L.new(n1.outputs[0],bp.inputs['Height']); L.new(bp.outputs[0],b.inputs['Normal'])
    return m

# light: a big warm key from the upper left, a strip on the right, a soft top, a low fill
def area(name,loc,look,sx,sy,power,colour):
    l=bpy.data.lights.new(name,'AREA'); l.shape='RECTANGLE'; l.size=sx; l.size_y=sy; l.energy=power; l.color=colour
    o=bpy.data.objects.new(name,l); S.collection.objects.link(o); o.location=loc
    o.rotation_euler=(Vector(look)-Vector(loc)).to_track_quat('-Z','Y').to_euler(); return o
area('key',(-0.75,-0.85,0.75),(0,0,0.14),0.30,0.75,13,(1,0.96,0.88))
area('strip',(0.85,-0.55,0.42),(0,0,0.14),0.10,0.7,5,(0.92,1,1))
area('top',(0.0,0.15,1.15),(0,0,0.1),0.8,0.5,9,(1,0.98,0.94))
area('back',(0.1,1.0,0.55),(0,0,0.14),0.9,0.5,6,(1,0.93,0.8))
w=bpy.data.worlds.new('w'); S.world=w; w.use_nodes=True
nt=w.node_tree; bg=nt.nodes['Background']; 
tc=nt.nodes.new('ShaderNodeTexCoord'); sx=nt.nodes.new('ShaderNodeSeparateXYZ'); nt.links.new(tc.outputs['Generated'],sx.inputs[0])
rr=nt.nodes.new('ShaderNodeValToRGB'); rr.color_ramp.elements[0].position=0.3; rr.color_ramp.elements[0].color=srgb(196,150,110); rr.color_ramp.elements[1].position=0.75; rr.color_ramp.elements[1].color=srgb(255,250,240)
mr=nt.nodes.new('ShaderNodeMapRange'); mr.inputs['From Min'].default_value=-1; nt.links.new(sx.outputs['Z'],mr.inputs['Value']); nt.links.new(mr.outputs[0],rr.inputs[0]); nt.links.new(rr.outputs[0],bg.inputs[0]); bg.inputs[1].default_value=0.75
lp=nt.nodes.new('ShaderNodeLightPath'); dk=nt.nodes.new('ShaderNodeBackground'); dk.inputs[0].default_value=srgb(40,120,116); dk.inputs[1].default_value=0.55
mxw=nt.nodes.new('ShaderNodeMixShader'); isg=nt.nodes.new('ShaderNodeMath'); isg.operation='MULTIPLY'; isg.inputs[1].default_value=1.0
nt.links.new(lp.outputs['Is Glossy Ray'],isg.inputs[0]); nt.links.new(isg.outputs[0],mxw.inputs[0]); nt.links.new(bg.outputs[0],mxw.inputs[1]); nt.links.new(dk.outputs[0],mxw.inputs[2])
nt.links.new(mxw.outputs[0],nt.nodes['World Output'].inputs[0])
WORLD_DARK=dk; WORLD_MIX=isg

cam=bpy.data.cameras.new('cam'); C=bpy.data.objects.new('cam',cam); S.collection.objects.link(C); S.camera=C
TILT=15.0; FOV=22.0; MID=Vector((0,0,0.137)); DIST=1.085
cam.angle=math.radians(FOV)
t=math.radians(TILT)
def aim(mid,dist,tilt=t):
    C.location=mid+Vector((0,-math.cos(tilt)*dist,math.sin(tilt)*dist)); C.rotation_euler=(mid-C.location).to_track_quat('-Z','Y').to_euler()
aim(MID,DIST)
R=S.render; R.engine='CYCLES'; S.cycles.device='CPU'; S.cycles.samples=SPP; S.cycles.use_denoising=True; S.cycles.denoiser='OPENIMAGEDENOISE'
S.cycles.max_bounces=12; S.cycles.transparent_max_bounces=24; S.cycles.caustics_reflective=False; S.cycles.caustics_refractive=False
R.film_transparent=True; R.resolution_x=RES; R.resolution_y=RES; R.image_settings.file_format='PNG'; R.image_settings.color_mode='RGBA'; R.image_settings.color_depth='8'
S.view_settings.view_transform='Standard'; S.view_settings.look='None'; R.threads_mode='AUTO'
def show(*objs):
    for o in bpy.data.objects:
        if o.type=='MESH': o.hide_render=o not in objs
def shoot(name):
    R.filepath=os.path.join(OUT,name+'.png'); bpy.ops.render.render(write_still=True)
CAMW=None
def pair(name):
    global CAMW
    if CAMW is None:
        mx=nt.nodes.new('ShaderNodeMixShader'); CAMW=nt.nodes.new('ShaderNodeBackground')
        prev=nt.nodes['World Output'].inputs[0].links[0].from_socket
        nt.links.new(lp.outputs['Is Camera Ray'],mx.inputs[0]); nt.links.new(prev,mx.inputs[1]); nt.links.new(CAMW.outputs[0],mx.inputs[2]); nt.links.new(mx.outputs[0],nt.nodes['World Output'].inputs[0])
    R.film_transparent=False
    for tag,v in (('K',0.0),('W',1.0)):
        CAMW.inputs[0].default_value=(v,v,v,1); CAMW.inputs[1].default_value=1; shoot(name+tag)
    R.film_transparent=True
def skin(m):
    glass.data.materials.clear(); glass.data.materials.append(m)
for w_ in WHAT:
    aim(MID,DIST)
    if w_=='front': show(glass); skin(glass_material('gf',-1,'glass')); pair('front')
    if w_=='back': show(glass); skin(glass_material('gb',1,'glass')); pair('back')
    if w_=='polish':
        # long windows for the light that travels over the glass
        k=bpy.data.objects['key']; k.data.size=0.22; k.data.size_y=1.5; k.data.energy=30
        s_=bpy.data.objects['strip']; s_.data.size=0.16; s_.data.size_y=1.4; s_.data.energy=14
        t_=bpy.data.objects['top']; t_.data.energy=20
    if w_=='polish': WORLD_DARK.inputs[1].default_value=0; bg.inputs[1].default_value=0; show(glass); skin(glass_material('gp',-1,'polish')); shoot('polish')
    if w_=='dirty': show(glass); skin(soot_material()); shoot('dirty')
    if w_ in ('coins','spin','emblem'):
        WORLD_MIX.inputs[1].default_value=0.0
        for n_ in ('back','top','strip'): bpy.data.objects[n_].visible_glossy=False
    if w_=='coins':
        for k in 'ABCD':
            show(named[k]); shoot('coin'+k)
    if w_ in ('spin','emblem'):
        # the star coin on its own, a star on both faces
        d=named['D']; lo,hi=box(d); c=(lo+hi)/2
        import numpy as np
        P=np.array([d.matrix_world@v.co for v in d.data.vertices]); q=P-P.mean(0); u,sv,vt=np.linalg.svd(q,full_matrices=False)
        n=Vector(vt[2]); 
        if n.y>0: n=-n
        rot=n.rotation_difference(Vector((0,-1,0))).to_matrix().to_4x4()
        me=d.data.copy(); base=bpy.data.objects.new('spin',me); S.collection.objects.link(base)
        me.transform(rot@Matrix.Translation(-Vector(P.mean(0))))
        ys=[v.co.y for v in me.vertices]; zs=[v.co.z for v in me.vertices]; xs=[v.co.x for v in me.vertices]
        print('spin box',min(xs),max(xs),min(ys),max(ys),min(zs),max(zs))
        import pickle; pickle.dump(1,open('/tmp/w/art/x','wb'))
        globals()['spin_obj']=base
        b=base.modifiers.new('bev','BEVEL'); b.width=0.0019; b.segments=3; b.limit_method='ANGLE'; b.angle_limit=math.radians(35); ss=base.modifiers.new('sub','SUBSURF'); ss.levels=2; ss.render_levels=2
        base.location=(0,0,0)
        aim(Vector((0,0,0)),0.36 if w_=='spin' else 0.345,math.radians(6))
        show(base)
        if w_=='spin':
            for i in range(int(argv[4]) if len(argv)>4 else 12):
                base.rotation_euler=(math.radians(180/12*i-(180 if i>6 else 0)),0,math.radians(8)); shoot(f'spin{i:02d}')
        else:
            WORLD_MIX.inputs[1].default_value=0.0
            base.rotation_euler=(math.radians(-4),math.radians(-12),math.radians(20))
            two=bpy.data.objects.new('two',me); S.collection.objects.link(two)
            b2=two.modifiers.new('bev','BEVEL'); b2.width=0.0019; b2.segments=3; b2.limit_method='ANGLE'; b2.angle_limit=math.radians(35); s2_=two.modifiers.new('sub','SUBSURF'); s2_.levels=2; s2_.render_levels=2
            two.scale=(0.72,)*3; two.location=(0.060,0.045,-0.026); two.rotation_euler=(math.radians(8),math.radians(16),math.radians(-24))
            # a four-point sparkle, modelled: a thick soft star
            import bmesh
            bm=bmesh.new(); ring=[]
            pts=[]
            for a in range(64):
                th=a/64*2*math.pi; c_,s2=math.cos(th),math.sin(th); r_=0.025/((abs(c_)**0.62+abs(s2)**0.62)**(1/0.62))
                pts.append((r_*c_,r_*s2*1.22))
            for (y,k_) in ((0.0,1.0),(-0.004,0.86),(-0.006,0.5)):
                ring.append([bm.verts.new((x*k_,y,z*k_)) for x,z in pts])
            for j in range(2):
                for a in range(64):
                    bm.faces.new((ring[j][a],ring[j][(a+1)%64],ring[j+1][(a+1)%64],ring[j+1][a]))
            bm.faces.new(ring[2]); bm.faces.new(list(reversed(ring[0])))
            sm=bpy.data.meshes.new('spark'); bm.normal_update(); bmesh.ops.recalc_face_normals(bm,faces=bm.faces); bm.to_mesh(sm); so=bpy.data.objects.new('spark',sm); S.collection.objects.link(so)
            mt=bpy.data.materials.new('sparkm'); mt.use_nodes=True; pb=mt.node_tree.nodes['Principled BSDF']; pb.inputs['Base Color'].default_value=srgb(255,246,214); pb.inputs['Emission Color'].default_value=srgb(255,246,214); pb.inputs['Emission Strength'].default_value=0.6
            sm.materials.append(mt); so.location=(0.064,-0.03,0.060); so.rotation_euler=(0,math.radians(10),0)
            aim(Vector((0.012,0,0.008)),0.53,math.radians(6))
            show(base,two,so); shoot('emblem')
