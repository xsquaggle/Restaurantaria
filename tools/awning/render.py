# The awning's pictures, rendered from Lawson's own model (prop3d_awning.glb) made ready for a
# close look: the same five coral and cream stripes, the same teal metal, built again with soft
# puffed cloth, a deeper scalloped edge, sewn seams and rounder hardware (the model in the place is
# flat stripes, made for a small piece on the wall).
#
# usage: python render.py <out folder> <view: hero|room|old|cord> [samples]
# old: the hero's canvas and valance before the sweep (faded, dusty, water-marked).
# cord: the pull cord, a long straight piece of rope and its wooden knob, lit the same way.
# Needs Blender's own Python module (pip install bpy). Writes one transparent PNG per layer, all
# from one camera: bar, arms, canvas, valance (light and shadow of the whole awning on each).
import math, os, sys
import bpy
from mathutils import Vector

out, view = sys.argv[1], sys.argv[2]
old, cord = view == "old", view == "cord"
name_ = view
if old or cord:
    view = "hero"
samples = int(sys.argv[3]) if len(sys.argv) > 3 else 64
os.makedirs(out, exist_ok=True)

HALF = 1.55  # metres, half its width (the model's)
STRIPES = 5
TOP = (0.0, 0.45)  # (y, z) of the cloth at the wall
FRONT = (-0.62, 0.07)  # and at its front edge
SCALLOP, SEAM = 0.265, 0.120  # how far the edge hangs at a scallop's middle and between two
TILT = {"hero": 24.0, "room": 5.0}[view]
SIZE = {"hero": (2048, 640), "room": (1024, 300)}[view]


def srgb(r, g, b):
    f = lambda c: (c / 255 / 12.92) if c / 255 <= 0.04045 else ((c / 255 + 0.055) / 1.055) ** 2.4
    return (f(r), f(g), f(b), 1)


CORAL, CREAM = srgb(232, 72, 52), srgb(250, 226, 188)
TEAL, BRASS = srgb(38, 124, 116), srgb(236, 176, 76)
THREAD_ON_CORAL, THREAD_ON_CREAM = srgb(255, 214, 170), srgb(224, 158, 108)

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


def material(name, colour, rough, metal=0.0, coat=0.0, sheen=0.0, weave=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    p = nt.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = colour
    p.inputs["Roughness"].default_value = rough
    p.inputs["Metallic"].default_value = metal
    p.inputs["Coat Weight"].default_value = coat
    p.inputs["Sheen Weight"].default_value = sheen
    if weave:
        # A soft painted unevenness in the colour, no photographic grain.
        noise = nt.nodes.new("ShaderNodeTexNoise")
        noise.inputs["Scale"].default_value = 3.2
        noise.inputs["Detail"].default_value = 2.0
        ramp = nt.nodes.new("ShaderNodeMapRange")
        ramp.inputs["To Min"].default_value = 1 - weave
        ramp.inputs["To Max"].default_value = 1 + weave
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        mix.blend_type = "MULTIPLY"
        mix.inputs["Factor"].default_value = 1
        mix.inputs[6].default_value = colour
        nt.links.new(noise.outputs["Fac"], ramp.inputs["Value"])
        nt.links.new(ramp.outputs["Result"], mix.inputs[7])
        nt.links.new(mix.outputs[2], p.inputs["Base Color"])
    return m


def aged(m, dust, wet):
    # Dust lies over the colour in soft blotches; the damp has drawn a darker tide line or two.
    nt = m.node_tree
    p = nt.nodes["Principled BSDF"]
    link_ = p.inputs["Base Color"].links[0]
    source = link_.from_socket
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    def noise(scale, detail, low, high, warp=0.0):
        n = nt.nodes.new("ShaderNodeTexNoise")
        n.inputs["Scale"].default_value = scale
        n.inputs["Detail"].default_value = detail
        n.inputs["Distortion"].default_value = warp
        nt.links.new(geo.outputs["Position"], n.inputs["Vector"])
        r = nt.nodes.new("ShaderNodeMapRange")
        r.interpolation_type = "SMOOTHSTEP"
        r.inputs["From Min"].default_value, r.inputs["From Max"].default_value = low, high
        nt.links.new(n.outputs["Fac"], r.inputs["Value"])
        return r.outputs["Result"]
    def mix(a, colour, fac, share):
        k = nt.nodes.new("ShaderNodeMath")
        k.operation = "MULTIPLY_ADD"
        k.inputs[1].default_value = share[1] - share[0]
        k.inputs[2].default_value = share[0]
        nt.links.new(fac, k.inputs[0])
        x = nt.nodes.new("ShaderNodeMix")
        x.data_type = "RGBA"
        x.inputs[7].default_value = colour
        nt.links.new(k.outputs[0], x.inputs["Factor"])
        nt.links.new(a, x.inputs[6])
        return x.outputs[2]
    c = mix(source, dust, noise(2.4, 3.0, 0.38, 0.66, 0.4), (0.38, 0.74))
    c = mix(c, wet, noise(5.5, 2.0, 0.60, 0.72, 0.8), (0.0, 0.30))
    nt.links.new(c, p.inputs["Base Color"])
    p.inputs["Sheen Weight"].default_value = 0
    p.inputs["Roughness"].default_value = 0.95


MAT = {
    "coral": material("coral", CORAL, 0.62, sheen=0.25, weave=0.07),
    "cream": material("cream", CREAM, 0.66, sheen=0.2, weave=0.05),
    "teal": material("teal", TEAL, 0.28, coat=0.6),
    "brass": material("brass", BRASS, 0.3, metal=0.55, coat=0.4),
    "threadA": material("threadA", THREAD_ON_CORAL, 0.6),
    "threadB": material("threadB", THREAD_ON_CREAM, 0.6),
}
if old:
    aged(MAT["coral"], srgb(168, 132, 108), srgb(104, 66, 50))
    aged(MAT["cream"], srgb(184, 160, 126), srgb(126, 98, 70))
    for thread in ("threadA", "threadB"):
        MAT[thread].node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = srgb(176, 142, 108)
layers = {"bar": [], "arms": [], "canvas": [], "valance": []}


def link(name, mesh, layer, mats, smooth=True):
    o = bpy.data.objects.new(name, mesh)
    for m in mats:
        mesh.materials.append(MAT[m])
    if smooth:
        for f in mesh.polygons:
            f.use_smooth = True
    scene.collection.objects.link(o)
    layers[layer].append(o)
    return o


def smoothstep(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


slope = Vector((FRONT[0] - TOP[0], FRONT[1] - TOP[1]))
normal = Vector((slope.y, -slope.x)).normalized()  # out of the cloth, up and to the front
if normal.y < 0:
    normal = -normal


# How far the cloth stands off its flat place: each stripe is puffed between its two seams, and a
# few soft folds run down from the wall and fade before the front edge. s: 0..1 along a stripe.
def puff(x, v):
    w = 2 * HALF / STRIPES
    s = ((x + HALF) / w) % 1.0
    body = (math.sin(math.pi * s)) ** 0.62
    lift = 0.050 * body * (0.35 + 0.65 * math.sin(math.pi * min(1.0, 0.12 + v * 0.80)))
    i = int((x + HALF) / w)
    fold = 0
    for k, (at, amp) in enumerate(((0.30, 0.011), (0.68, 0.009))):
        at2 = at + 0.05 * math.sin(i * 2.3 + k)
        lean = (at2 - 0.5) * 0.22 * v
        d = (s - at2 - lean) / 0.075
        fold += amp * math.exp(-d * d) * smoothstep(0.02, 0.25, v) * (1 - smoothstep(0.55, 0.95, v))
    return lift - fold


def canvas_point(x, v, off=0.0):
    p = Vector(TOP) + slope * v
    # the front edge turns down in a round fold
    d = puff(x, v) + off
    return Vector((x, p.x + normal.x * d, p.y + normal.y * d))


def edge_drop(x):
    w = 2 * HALF / STRIPES
    s = ((x + HALF) / w) % 1.0
    if x >= HALF - 1e-6:
        s = 1.0
    round_ = math.sqrt(max(0.0, 1 - (2 * s - 1) ** 2))
    return SEAM + (SCALLOP - SEAM) * round_ ** 0.85


def valance_point(x, q, off=0.0):
    # Hangs from the front edge of the slope: over in a round fold, then straight down, its middle
    # standing out a little so each scallop is a soft cushion.
    w = 2 * HALF / STRIPES
    s = ((x + HALF) / w) % 1.0
    top = canvas_point(x, 1.0)
    d = edge_drop(x) * q
    r = 0.040
    a = min(math.pi / 2, d / r)
    ahead = r * math.sin(a) * 0.8
    down = r * (1 - math.cos(a)) + max(0.0, d - r * math.pi / 2)
    belly = 0.030 * (math.sin(math.pi * s)) ** 0.7 * math.sin(math.pi * min(1.0, q * 0.9))
    return Vector((x, top.y - ahead - belly - off, top.z - down))


def sheet(name, layer, f, nu, nv, stripe):
    x0 = -HALF + stripe * 2 * HALF / STRIPES
    x1 = x0 + 2 * HALF / STRIPES
    verts, faces = [], []
    for j in range(nv + 1):
        for i in range(nu + 1):
            x = x0 + (x1 - x0) * i / nu
            x = min(max(x, x0 + 1e-4), x1 - 1e-4)
            verts.append(f(x, j / nv))
    for j in range(nv):
        for i in range(nu):
            a = j * (nu + 1) + i
            faces.append((a, a + 1, a + nu + 2, a + nu + 1))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    o = link(name, mesh, layer, ["coral" if stripe % 2 == 0 else "cream"])
    s = o.modifiers.new("thick", "SOLIDIFY")
    s.thickness = 0.014
    s.offset = 0
    b = o.modifiers.new("soft", "BEVEL")
    b.width = 0.006
    b.segments = 3
    b.limit_method = "ANGLE"
    return o


for i in range(STRIPES):
    sheet(f"canvas{i}", "canvas", canvas_point, 60, 40, i)
    sheet(f"valance{i}", "valance", valance_point, 72, 20, i)


# A row of stitches: short fat threads along a line of points.
def stitches(name, layer, points, mat, length=0.034, gap=0.026, thick=0.0056):
    total, seg = 0.0, []
    for a, b in zip(points, points[1:]):
        seg.append((total, a, b))
        total += (b - a).length
    n = max(1, int(total / (length + gap)))
    step = total / n

    def at(d):
        for s, a, b in reversed(seg):
            if d >= s:
                l = (b - a).length
                return a.lerp(b, min(1, (d - s) / l)) if l else a
        return points[0]

    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth = thick
    cu.bevel_resolution = 3
    cu.use_fill_caps = True
    for k in range(n):
        c = (k + 0.5) * step
        sp = cu.splines.new("POLY")
        sp.points.add(3)
        for m in range(4):
            p = at(max(0, min(total, c + length * (m / 3 - 0.5))))
            sp.points[m].co = (*p, 1)
    cu.materials.append(MAT[mat])
    o = bpy.data.objects.new(name, cu)
    scene.collection.objects.link(o)
    layers[layer].append(o)


for i in range(STRIPES):
    x0 = -HALF + i * 2 * HALF / STRIPES
    x1 = x0 + 2 * HALF / STRIPES
    mat = "threadA" if i % 2 == 0 else "threadB"
    inset = 0.045
    # along the scallop, a little inside its hem
    pts = []
    for k in range(61):
        x = x0 + inset + (x1 - x0 - 2 * inset) * k / 60
        q = 1 - 0.036 / edge_drop(x)
        pts.append(valance_point(x, q, 0.010))
    stitches(f"hem{i}", "valance", pts, mat)
    # and across the front of the slope, above the fold
    pts = [canvas_point(x0 + 0.03 + (x1 - x0 - 0.06) * k / 40, 0.915, 0.009) for k in range(41)]
    stitches(f"fold{i}", "canvas", pts, mat)


def box(name, layer, lo, hi, mat, bevel):
    bpy.ops.mesh.primitive_cube_add(size=1, location=[(a + b) / 2 for a, b in zip(lo, hi)])
    o = bpy.context.object
    o.name = name
    o.scale = [b - a for a, b in zip(lo, hi)]
    bpy.ops.object.transform_apply(scale=True)
    m = o.modifiers.new("round", "BEVEL")
    m.width = bevel
    m.segments = 6
    o.data.materials.append(MAT[mat])
    for f in o.data.polygons:
        f.use_smooth = True
    layers[layer].append(o)
    return o


def ball(name, layer, at, r, mat, flat=1.0):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=r, location=at, segments=40, ring_count=24)
    o = bpy.context.object
    o.name = name
    o.scale = (1, flat, 1)
    o.data.materials.append(MAT[mat])
    for f in o.data.polygons:
        f.use_smooth = True
    layers[layer].append(o)


def rod(name, layer, a, b, r, mat):
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth = r
    cu.bevel_resolution = 8
    cu.use_fill_caps = True
    sp = cu.splines.new("POLY")
    sp.points.add(1)
    sp.points[0].co, sp.points[1].co = (*a, 1), (*b, 1)
    cu.materials.append(MAT[mat])
    o = bpy.data.objects.new(name, cu)
    scene.collection.objects.link(o)
    layers[layer].append(o)


# The rail the cloth hangs from, with a rounded cap and a brass bolt at each end.
box("rail", "bar", (-HALF - 0.035, -0.115, 0.425), (HALF + 0.035, 0.0, 0.535), "teal", 0.045)
for s in (-1, 1):
    x = s * (HALF + 0.05)
    box("cap", "bar", (x - 0.055, -0.14, 0.395), (x + 0.055, 0.0, 0.565), "teal", 0.05)
    ball("bolt", "bar", (x, -0.145, 0.48), 0.028, "brass", 0.55)
    # The arm that holds the front edge out, and its knob at the corner.
    rod("arm", "arms", (s * (HALF + 0.06), -0.02, 0.08), (s * (HALF + 0.06), FRONT[0] - 0.02, FRONT[1] - 0.005), 0.030, "teal")
    ball("knob", "arms", (s * (HALF + 0.065), FRONT[0] - 0.03, FRONT[1] - 0.0), 0.060, "teal")
    ball("knobbolt", "arms", (s * (HALF + 0.075), FRONT[0] - 0.086, FRONT[1] + 0.0), 0.024, "brass", 0.6)

if cord:
    for objects in layers.values():
        for o in objects:
            bpy.data.objects.remove(o)
    layers = {"rope": [], "knob": []}
    MAT["rope"] = material("rope", srgb(238, 204, 146), 0.8, weave=0.06)
    MAT["wood"] = material("wood", srgb(222, 138, 62), 0.4, coat=0.45, weave=0.10)
    for strand in range(2):
        cu = bpy.data.curves.new("strand", "CURVE")
        cu.dimensions = "3D"
        cu.bevel_depth = 0.0125
        cu.bevel_resolution = 5
        sp = cu.splines.new("POLY")
        n = 1400
        sp.points.add(n)
        for k in range(n + 1):
            z = 1.15 - 2.3 * k / n
            a = z / 0.085 * math.pi + strand * math.pi
            sp.points[k].co = (0.0105 * math.cos(a), 0.0105 * math.sin(a), z, 1)
        cu.materials.append(MAT["rope"])
        o = bpy.data.objects.new("strand", cu)
        scene.collection.objects.link(o)
        layers["rope"].append(o)
    # The knob: a turned acorn with a brass collar.
    profile = [(0.0, 0.135), (0.020, 0.134), (0.030, 0.124), (0.034, 0.105), (0.062, 0.094), (0.082, 0.070), (0.090, 0.040), (0.088, 0.004), (0.076, -0.034), (0.056, -0.066), (0.034, -0.088), (0.014, -0.100), (0.0, -0.103)]
    def lathe(name, pts, mat):
        n = 48
        verts = [(r * math.cos(2 * math.pi * i / n), r * math.sin(2 * math.pi * i / n), z) for r, z in pts for i in range(n)]
        faces = [(j * n + i, j * n + (i + 1) % n, (j + 1) * n + (i + 1) % n, (j + 1) * n + i) for j in range(len(pts) - 1) for i in range(n)]
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(verts, [], faces)
        o = link(name, mesh, "knob", [mat])
        m = o.modifiers.new("soft", "SUBSURF")
        m.levels = m.render_levels = 2
    lathe("acorn", profile, "wood")
    lathe("collar", [(0.030, 0.118), (0.044, 0.116), (0.048, 0.106), (0.044, 0.096), (0.030, 0.094)], "brass")
    lathe("ring", [(0.082, 0.052), (0.094, 0.048), (0.095, 0.034), (0.090, 0.028), (0.082, 0.026)], "wood")

# ---------------------------------------------------------------- camera and light
target = Vector((0, -0.3, 0.17))
cam = bpy.data.cameras.new("cam")
cam.angle = math.radians(24)
camera = bpy.data.objects.new("cam", cam)
t = math.radians(TILT)
back = 8.75
camera.location = target + Vector((0, -math.cos(t) * back, math.sin(t) * back))
camera.rotation_euler = (math.pi / 2 - t, 0, 0)
scene.collection.objects.link(camera)
scene.camera = camera

if cord:
    target = Vector((0, 0, 0))
    cam.type = "ORTHO"
    cam.ortho_scale = 2 * 8.75 * math.tan(math.radians(12))  # the hero's scale: px a metre, at its middle
    camera.location, camera.rotation_euler = (0, -4, 0), (math.pi / 2, 0, 0)
    SIZE = (2048, 1064)

world = bpy.data.worlds.new("w")
scene.world = world
world.use_nodes = True
bg = world.node_tree.nodes["Background"]
bg.inputs[0].default_value = (1.0, 0.93, 0.86, 1)
bg.inputs[1].default_value = 0.42


def area(at, energy, size, colour):
    l = bpy.data.lights.new("l", "AREA")
    l.energy, l.size, l.color = energy, size, colour
    o = bpy.data.objects.new("l", l)
    o.location = at
    o.rotation_euler = (target - Vector(at)).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(o)


area((-4.2, -3.0, 4.6), 300, 1.3, (1.0, 0.95, 0.86))  # the key, upper left
area((3.5, -6.0, 1.0), 170, 4.0, (1.0, 0.93, 0.85))  # a soft fill
area((0.0, -1.5, -3.0), 25, 3.0, (1.0, 0.80, 0.62))  # warm bounce from the room

scene.render.engine = "CYCLES"
scene.cycles.samples = samples
scene.cycles.use_denoising = True
scene.cycles.max_bounces = 5
scene.render.film_transparent = True
scene.render.filter_size = 1.2
scene.view_settings.view_transform = "Standard"
scene.render.resolution_x, scene.render.resolution_y = SIZE
scene.render.image_settings.file_format = "PNG"
scene.render.image_settings.color_mode = "RGBA"

if old:
    # The metal is not dusty in the game: only the cloth is drawn from this pass.
    draw = ["canvas", "valance"]
else:
    draw = list(layers)
for name in draw:
    for other, objects in layers.items():
        for o in objects:
            o.visible_camera = other == name
            # The arms are seen in the open while the cloth is rolled up: it does not shade them.
            o.visible_shadow = o.visible_diffuse = o.visible_glossy = name != "arms" or other in ("arms", "bar")
    scene.render.filepath = os.path.join(out, f"{name_}_{name}.png")
    bpy.ops.render.render(write_still=True)

# Where the parts are on the picture (px from its upper left), for the layout in the game.
from bpy_extras.object_utils import world_to_camera_view


def px(p):
    c = world_to_camera_view(scene, camera, Vector(p))
    return (round(c.x * SIZE[0], 1), round((1 - c.y) * SIZE[1], 1))


bpy.context.view_layer.update()
if not cord and not old:
    import json

    file = os.path.join(out, "places.json")
    places = json.load(open(file)) if os.path.exists(file) else {}
    places[view] = {
        "wallLeft": px((-HALF, *TOP)), "wallRight": px((HALF, *TOP)),
        "frontLeft": px((-HALF, *FRONT)), "frontRight": px((HALF, *FRONT)),
        "rail": (px((0, -0.115, 0.535)), px((0, -0.115, 0.425))),
        "valanceTop": px(valance_point(-HALF + 0.31, 0)), "valanceLow": px(valance_point(-HALF + 0.31, 1)),
        "seamLow": px(valance_point(-HALF + 0.62, 1)),
    }
    json.dump(places, open(file, "w"))
