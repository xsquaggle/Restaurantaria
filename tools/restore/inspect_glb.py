# Read-only look at a COPY of the exported worn V4 GLB (the file behind the uploaded model).
import bpy, bmesh, json, sys, os
from mathutils import Vector

here = os.path.dirname(os.path.abspath(__file__))
src = sys.argv[sys.argv.index("--") + 1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
out = {"objects": []}
for o in bpy.data.objects:
    d = {"name": o.name, "type": o.type, "loc": [round(x, 4) for x in o.location], "rot": [round(x, 4) for x in o.rotation_euler],
         "scale": [round(x, 4) for x in o.scale], "dims": [round(x, 4) for x in o.dimensions]}
    if o.type == "MESH":
        me = o.data
        d["verts"] = len(me.vertices)
        d["polys"] = len(me.polygons)
        d["tris"] = sum(len(p.vertices) - 2 for p in me.polygons)
        d["uv"] = [u.name for u in me.uv_layers]
        d["mats"] = [s.material.name if s.material else None for s in o.material_slots]
        # world bbox
        ws = [o.matrix_world @ v.co for v in me.vertices]
        d["lo"] = [round(min(w[i] for w in ws), 4) for i in range(3)]
        d["hi"] = [round(max(w[i] for w in ws), 4) for i in range(3)]
        # uv area share and density
        uv = me.uv_layers.active.data
        ua = 0.0
        wa = 0.0
        for p in me.polygons:
            us = [uv[i].uv for i in p.loop_indices]
            a = 0.0
            for i in range(1, len(us) - 1):
                a += abs((us[i].x - us[0].x) * (us[i + 1].y - us[0].y) - (us[i + 1].x - us[0].x) * (us[i].y - us[0].y)) / 2
            ua += a
            wa += p.area
        d["uv_area"] = round(ua, 4)
        d["world_area"] = round(wa, 4)
    out["objects"].append(d)
out["images"] = []
for im in bpy.data.images:
    if im.size[0] == 0:
        continue
    out["images"].append({"name": im.name, "size": list(im.size), "channels": im.channels, "colorspace": im.colorspace_settings.name})
    p = os.path.join(here, "out", "glb_" + im.name.replace(" ", "_").replace(".", "_") + ".png")
    im.save_render(p) if False else im.save(filepath=p)
out["materials"] = {}
for m in bpy.data.materials:
    if not m.use_nodes:
        continue
    out["materials"][m.name] = [f"{l.from_node.name}.{l.from_socket.name} -> {l.to_node.name}.{l.to_socket.name}" for l in m.node_tree.links] + [
        f"IMG {n.name}: {n.image.name}" for n in m.node_tree.nodes if n.type == "TEX_IMAGE" and n.image]
json.dump(out, open(os.path.join(here, "out", "inspect_glb.json"), "w"), indent=1)
print("WROTE glb")
