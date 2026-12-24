# Read-only look at a COPY of counter_v4_worn.blend and counter_v3_clean.blend.
# Lists the worn mesh's loose parts per material, its UV maps and the worn material's
# node wiring, and checks whether the worn body shares the clean counter's UV layout.
import bpy, bmesh, json, sys, os
from mathutils import Vector

out = {}
here = os.path.dirname(os.path.abspath(__file__))


def r(v, n=4):
    return [round(x, n) for x in v]


def islands(obj):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.faces.ensure_lookup_table()
    seen = set()
    res = []
    for f in bm.faces:
        if f.index in seen:
            continue
        stack = [f]
        seen.add(f.index)
        faces = []
        while stack:
            g = stack.pop()
            faces.append(g)
            for e in g.edges:
                for h in e.link_faces:
                    if h.index not in seen:
                        seen.add(h.index)
                        stack.append(h)
        mats = {}
        lo = Vector((1e9, 1e9, 1e9))
        hi = Vector((-1e9, -1e9, -1e9))
        tris = 0
        for g in faces:
            mats[g.material_index] = mats.get(g.material_index, 0) + 1
            tris += len(g.verts) - 2
            for v in g.verts:
                lo = Vector((min(lo.x, v.co.x), min(lo.y, v.co.y), min(lo.z, v.co.z)))
                hi = Vector((max(hi.x, v.co.x), max(hi.y, v.co.y), max(hi.z, v.co.z)))
        res.append({"faces": len(faces), "tris": tris, "mats": mats, "lo": r(lo), "hi": r(hi)})
    bm.free()
    res.sort(key=lambda d: (-d["faces"]))
    return res


def nodes(mat):
    info = []
    if not mat or not mat.use_nodes:
        return info
    for n in mat.node_tree.nodes:
        d = {"name": n.name, "type": n.type}
        if n.type == "TEX_IMAGE" and n.image:
            d["image"] = n.image.name
            d["size"] = list(n.image.size)
            d["path"] = n.image.filepath
            d["packed"] = bool(n.image.packed_file)
        if n.type == "UVMAP":
            d["uv"] = n.uv_map
        if n.type == "BSDF_PRINCIPLED":
            for k in ("Base Color", "Roughness", "Metallic"):
                s = n.inputs[k]
                d[k] = "linked" if s.is_linked else (r(s.default_value) if hasattr(s.default_value, "__len__") else round(s.default_value, 3))
        info.append(d)
    links = []
    for l in mat.node_tree.links:
        links.append(f"{l.from_node.name}.{l.from_socket.name} -> {l.to_node.name}.{l.to_socket.name}")
    return {"nodes": info, "links": links}


def uv_probe(obj, slot=None):
    # centroid, normal and UV centroid of every front-facing polygon (normal mostly -Y)
    me = obj.data
    uv = me.uv_layers.active.data if me.uv_layers.active else None
    rows = []
    for p in me.polygons:
        if slot is not None and p.material_index != slot:
            continue
        if p.normal.y > -0.9:
            continue
        us = [uv[i].uv for i in p.loop_indices] if uv else []
        if us:
            cu = sum((Vector((u.x, u.y)) for u in us), Vector((0, 0))) / len(us)
        else:
            cu = Vector((0, 0))
        rows.append({"c": r(p.center, 3), "area": round(p.area, 5), "uv": r(cu, 4), "m": p.material_index,
                     "uvs": [r(u, 4) for u in us], "vs": [r(me.vertices[me.loops[i].vertex_index].co, 3) for i in p.loop_indices]})
    return rows


which = sys.argv[sys.argv.index("--") + 1]
name = "Counter_Worn" if which == "worn" else "Counter_Clean"
obj = bpy.data.objects[name]
me = obj.data
out["blender"] = bpy.app.version_string
out["object"] = name
out["matrix_identity"] = all(abs(obj.matrix_world[i][j] - (1 if i == j else 0)) < 1e-6 for i in range(4) for j in range(4))
out["verts"] = len(me.vertices)
out["polys"] = len(me.polygons)
out["tris"] = sum(len(p.vertices) - 2 for p in me.polygons)
out["uv_layers"] = [u.name for u in me.uv_layers]
out["active_uv"] = me.uv_layers.active.name if me.uv_layers.active else None
out["color_attrs"] = [c.name for c in me.color_attributes]
out["materials"] = [s.material.name if s.material else None for s in obj.material_slots]
out["modifiers"] = [m.type for m in obj.modifiers]
out["islands"] = islands(obj)
out["mat_nodes"] = {s.material.name: nodes(s.material) for s in obj.material_slots if s.material}
front = uv_probe(obj)
out["front_polys"] = len(front)
# keep the big front faces only (doors, frames) to compare UV layouts between files
front.sort(key=lambda d: -d["area"])
out["front_big"] = front[:60]
out["objects"] = [{"name": o.name, "type": o.type, "hide": o.hide_render, "dims": r(o.dimensions, 3)} for o in bpy.data.objects]
out["cameras"] = [{"name": o.name, "loc": r(o.location, 3), "rot": r(o.rotation_euler, 4), "lens": o.data.lens, "type": o.data.type,
                   "ortho": o.data.ortho_scale, "sensor": o.data.sensor_width} for o in bpy.data.objects if o.type == "CAMERA"]
out["scene"] = {"engine": bpy.context.scene.render.engine, "view": bpy.context.scene.view_settings.view_transform,
                "look": bpy.context.scene.view_settings.look, "unit_scale": bpy.context.scene.unit_settings.scale_length}
with open(os.path.join(here, "out", f"inspect_{which}.json"), "w") as f:
    json.dump(out, f, indent=1)
print("WROTE", which, out["polys"], out["tris"], len(out["islands"]))
