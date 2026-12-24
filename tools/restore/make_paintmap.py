# Builds the counter restoration's "paint map" from COPIES of the approved files:
#   uploaded_v4_copy.glb   the exported worn V4 counter (the file behind the model in the game)
#   v3_clean_copy.blend    the approved clean counter (same shape, the mended look)
# Nothing here draws or reshapes anything. For every triangle of the worn counter's body that
# the camera can see it records: where the triangle sits in the worn texture, where it sits on
# the counter (so a sponge at a place on the counter finds its texels), and where the SAME
# surface sits in the clean counter's texture (so a cleaned texel takes the approved clean
# colour). It also lists the loose pieces (board, screws, shadow) so the game can lift them.
#
# Run with an isolated Blender profile (BLENDER_USER_RESOURCES), never with factory settings.
import bpy, json, sys, os, struct, math, base64
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

here = os.path.dirname(os.path.abspath(__file__))
out_dir = os.path.join(here, "out")
N = 1024
CZ = 0.406  # half the counter's height in metres: Roblox centres the mesh on its box

# ---------------------------------------------------------------- worn (uploaded) mesh
before = set(bpy.data.objects)
bpy.ops.import_scene.gltf(filepath=os.path.join(here, "uploaded_v4_copy.glb"))
worn = [o for o in bpy.data.objects if o not in before and o.type == "MESH"][0]
wm = worn.data
assert all(len(p.vertices) == 3 for p in wm.polygons)
wco = np.array([tuple(worn.matrix_world @ v.co) for v in wm.vertices], dtype=np.float64)
wtri = np.array([tuple(p.vertices) for p in wm.polygons], dtype=np.int64)
wloop = np.array([tuple(p.loop_indices) for p in wm.polygons], dtype=np.int64)
wuv_all = np.array([tuple(l.uv) for l in wm.uv_layers.active.data], dtype=np.float64)
wnorm = np.array([tuple(p.normal) for p in wm.polygons], dtype=np.float64)

# loose parts, welding split vertices by position
keys = {}
rep = np.zeros(len(wco), dtype=np.int64)
for i, c in enumerate(wco):
    k = (round(c[0] * 20000), round(c[1] * 20000), round(c[2] * 20000))
    rep[i] = keys.setdefault(k, i)
parent = list(range(len(wco)))


def find(a):
    while parent[a] != a:
        parent[a] = parent[parent[a]]
        a = parent[a]
    return a


for t in wtri:
    a = find(rep[t[0]])
    for j in (1, 2):
        b = find(rep[t[j]])
        if a != b:
            parent[b] = a
comp_of = np.array([find(rep[t[0]]) for t in wtri])
comps = {}
for fi, c in enumerate(comp_of):
    comps.setdefault(int(c), []).append(fi)

islands = json.load(open(os.path.join(out_dir, "inspect_worn.json")))["islands"]
MAT = ["enamel", "door_shadow", "washer", "hole", "under_board", "pine", "brass", "fibre", "hinge"]
parts = []
for c, faces in comps.items():
    vs = wco[np.unique(wtri[faces].ravel())]
    lo, hi = vs.min(axis=0), vs.max(axis=0)
    best = None
    for k, isl in enumerate(islands):
        if abs(isl["tris"] - len(faces)) > 4:  # the export dropped two zero-area triangles
            continue
        d = max(np.abs(lo - np.array(isl["lo"])).max(), np.abs(hi - np.array(isl["hi"])).max())
        if best is None or d < best[0]:
            best = (d, k)
    assert best and best[0] < 2e-3, (len(faces), lo, hi, best)
    isl = islands[best[1]]
    parts.append({"faces": faces, "lo": lo, "hi": hi, "island": best[1], "mat": MAT[int(list(isl["mats"].keys())[0])]})
assert len(parts) == 43

# name the roles the game needs. Blender +x is the screen's right (the board's cabinet).
BOARD_BOX = (np.array([0.88, -0.48, 0.17]), np.array([1.53, -0.4405, 0.50]))


def inside(p, box):
    return bool((p["lo"] >= box[0] - 1e-4).all() and (p["hi"] <= box[1] + 1e-4).all())


screw_centres = []
for p in parts:
    c = (p["lo"] + p["hi"]) / 2
    size = p["hi"] - p["lo"]
    p["centre"], p["size"] = c, size
    p["role"] = "body" if p["mat"] == "enamel" else "detail"
    if inside(p, BOARD_BOX):
        if p["mat"] == "pine":
            p["role"] = "board"
        elif p["mat"] == "under_board" and size[0] > 0.5:
            p["role"] = "board_shadow"
        elif p["mat"] in ("brass", "hole") and size[0] < 0.06:
            p["role"] = "screw"
            if p["mat"] == "brass":
                screw_centres.append(c)
        else:
            p["role"] = "board"  # fibres and dark marks lie on the board's face
    if p["mat"] == "enamel" and size[0] > 3.8 and p["lo"][2] > 0.6 and size[2] > 0.1:
        p["name"] = "top"
assert len(screw_centres) == 2
screw_centres.sort(key=lambda c: c[0])
for p in parts:
    if p["role"] == "screw":
        p["role"] = "screw_a" if abs(p["centre"][0] - screw_centres[0][0]) < 0.05 else "screw_b"

# ---------------------------------------------------------------- clean mesh and its UV maps
with bpy.data.libraries.load(os.path.join(here, "v3_clean_copy.blend")) as (src, dst):
    dst.objects = ["Counter_Clean"]
clean = dst.objects[0]
cm = clean.data
cverts = [tuple(v.co) for v in cm.vertices]
cpolys = [tuple(p.vertices) for p in cm.polygons]
bvh = BVHTree.FromPolygons(cverts, cpolys, all_triangles=False)
cuv = cm.uv_layers.active.data
cnorm = [Vector(p.normal) for p in cm.polygons]
affine = {}
worst_fit = 0.0


def clean_affine(pi):
    """UV = A . position + b on one clean polygon (its UVs are a flat projection)."""
    global worst_fit
    if pi in affine:
        return affine[pi]
    p = cm.polygons[pi]
    P = np.array([cverts[v] for v in p.vertices])
    U = np.array([tuple(cuv[l].uv) for l in p.loop_indices])
    c = P.mean(axis=0)
    X = np.hstack([P - c, np.ones((len(P), 1))])
    sol, *_ = np.linalg.lstsq(X, U, rcond=1e-6)
    worst_fit = max(worst_fit, float(np.abs(X @ sol - U).max()))
    affine[pi] = (c, sol)
    return affine[pi]


def clean_uv_for(tri_pts, normal):
    centre = tri_pts.mean(axis=0)
    best = None
    for loc, nrm, idx, dist in bvh.find_nearest_range(Vector(centre), 0.03):
        dot = cnorm[idx].dot(Vector(normal))
        score = dist - 0.004 * dot
        if best is None or score < best[0]:
            best = (score, idx, dist, dot)
    if best is None:
        return None, None
    c, sol = clean_affine(best[1])
    X = np.hstack([tri_pts - c, np.ones((3, 1))])
    return X @ sol, best


# ---------------------------------------------------------------- the paint triangles
rows = []
stats = {"skipped_back": 0, "no_clean": 0, "far": 0, "flipped": 0}
zone_names = {1: "left", 2: "centre", 3: "right", 4: "top"}
for p in parts:
    if p["role"] != "body":
        continue
    is_top = p.get("name") == "top"
    for fi in p["faces"]:
        n = wnorm[fi]
        if n[1] > 0.3 or n[2] < -0.5:
            stats["skipped_back"] += 1
            continue
        pts = wco[wtri[fi]]
        uv = wuv_all[wloop[fi]]
        cu, best = clean_uv_for(pts, n)
        if cu is None:
            stats["no_clean"] += 1
            continue
        if best[2] > 0.012:
            stats["far"] += 1
        if best[3] < 0.5:
            stats["flipped"] += 1
        cx = pts[:, 0].mean()
        zone = 4 if is_top else (3 if cx > 0.52 else (1 if cx < -0.53 else 2))
        if zone == 4:
            ab = np.stack([-pts[:, 0], pts[:, 1]], axis=1)
        else:
            ab = np.stack([-pts[:, 0], pts[:, 2] - CZ], axis=1)
        rows.append((uv[:, 0], 1 - uv[:, 1], ab[:, 0], ab[:, 1], cu[:, 0], 1 - cu[:, 1], zone))

blob = bytearray(struct.pack("<4sII", b"PPT1", len(rows), N))
for wu, wv, a, b, cu_, cv_, zone in rows:
    blob += struct.pack("<18fI", wu[0], wv[0], wu[1], wv[1], wu[2], wv[2], a[0], b[0], a[1], b[1], a[2], b[2],
                        cu_[0], cv_[0], cu_[1], cv_[1], cu_[2], cv_[2], zone)
open(os.path.join(out_dir, "paint_tris.bin"), "wb").write(blob)

# ---------------------------------------------------------------- a check picture, made the way the game will
def load_rgba(img, size):
    px = np.array(img.pixels[:], dtype=np.float32).reshape(img.size[1], img.size[0], 4)[::-1]
    if img.size[0] != size:
        f = img.size[0] // size
        px = px.reshape(size, f, size, f, 4).mean(axis=(1, 3))
    return px


worn_img = load_rgba(bpy.data.images["PPv4_Color"], N)
clean_img_src = next(i for i in bpy.data.images if i.name.startswith("clean_color"))
clean_img = load_rgba(clean_img_src, clean_img_src.size[0])
CN = clean_img.shape[0]
transfer = worn_img.copy()
zone_map = np.zeros((N, N), dtype=np.uint8)
ab_map = np.zeros((N, N, 2), dtype=np.float32)
counts = {1: 0, 2: 0, 3: 0, 4: 0}
for margin, only_free in ((0.0, False), (1.6, True)):
    for wu, wv, a, b, cu_, cv_, zone in rows:
        x = wu * N
        y = wv * N
        x0, x1 = int(math.floor(x.min() - margin)), int(math.ceil(x.max() + margin))
        y0, y1 = int(math.floor(y.min() - margin)), int(math.ceil(y.max() + margin))
        x0, y0, x1, y1 = max(x0, 0), max(y0, 0), min(x1, N - 1), min(y1, N - 1)
        if x1 < x0 or y1 < y0:
            continue
        gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
        d = (y[1] - y[2]) * (x[0] - x[2]) + (x[2] - x[1]) * (y[0] - y[2])
        if abs(d) < 1e-12:
            continue
        l0 = ((y[1] - y[2]) * (gx - x[2]) + (x[2] - x[1]) * (gy - y[2])) / d
        l1 = ((y[2] - y[0]) * (gx - x[2]) + (x[0] - x[2]) * (gy - y[2])) / d
        l2 = 1 - l0 - l1
        if margin == 0:
            m = (l0 >= -1e-6) & (l1 >= -1e-6) & (l2 >= -1e-6)
        else:
            # distance outside each edge, in texels
            e0 = l0 * abs(d) / math.hypot(x[1] - x[2], y[1] - y[2])
            e1 = l1 * abs(d) / math.hypot(x[2] - x[0], y[2] - y[0])
            e2 = l2 * abs(d) / math.hypot(x[0] - x[1], y[0] - y[1])
            m = (e0 >= -margin) & (e1 >= -margin) & (e2 >= -margin)
        if only_free:
            m &= zone_map[y0:y1 + 1, x0:x1 + 1] == 0
        if not m.any():
            continue
        cu = l0 * cu_[0] + l1 * cu_[1] + l2 * cu_[2]
        cv = l0 * cv_[0] + l1 * cv_[1] + l2 * cv_[2]
        sx = np.clip((cu * CN - 0.5).round().astype(int), 0, CN - 1)
        sy = np.clip((cv * CN - 0.5).round().astype(int), 0, CN - 1)
        col = clean_img[sy, sx]
        sub = transfer[y0:y1 + 1, x0:x1 + 1]
        sub[m] = col[m]
        zsub = zone_map[y0:y1 + 1, x0:x1 + 1]
        counts[zone] += int(m.sum())
        zsub[m] = zone
        asub = ab_map[y0:y1 + 1, x0:x1 + 1]
        asub[m, 0] = (l0 * a[0] + l1 * a[1] + l2 * a[2])[m]
        asub[m, 1] = (l0 * b[0] + l1 * b[1] + l2 * b[2])[m]


def save_png(arr, name):
    h, w = arr.shape[:2]
    img = bpy.data.images.new(name, w, h, alpha=True)
    img.pixels = arr[::-1].astype(np.float32).ravel()
    img.filepath_raw = os.path.join(out_dir, name + ".png")
    img.file_format = "PNG"
    img.save()


save_png(transfer, "check_clean_in_worn_layout")


def front_view(tex, name, W=1568, H=324):
    # splat the front zones' texels where they sit on the counter (a: -1.96..1.96, b: -0.406..0.406)
    pic = np.zeros((H, W, 4), dtype=np.float32)
    pic[..., 3] = 1
    ys, xs = np.nonzero((zone_map > 0) & (zone_map < 4))
    a = ab_map[ys, xs, 0]
    b = ab_map[ys, xs, 1]
    px = np.clip(((1.96 - a) / 3.92 * W).astype(int), 0, W - 1)  # screen right is mesh -X
    py = np.clip(((0.406 - b) / 0.812 * H).astype(int), 0, H - 1)
    for dx in (0, 1):
        for dy in (0, 1):
            pic[np.clip(py + dy, 0, H - 1), np.clip(px + dx, 0, W - 1)] = tex[ys, xs]
    save_png(pic, name)


front_view(worn_img, "check_front_worn")
front_view(transfer, "check_front_clean")

manifest = {
    "atlas": N,
    "triangles": len(rows),
    "texels": counts,
    "stats": stats,
    "worst_affine_fit": worst_fit,
    "mesh_metres": {"size": [3.92, 0.812, 0.952], "note": "Roblox mesh-local = (-x, z - 0.406, y) of Blender metres; studs = metres / 0.28"},
    "parts": [
        {"role": p["role"], "mat": p["mat"], "tris": len(p["faces"]),
         # centre and size in Roblox mesh-local metres
         "centre": [round(-float(p["centre"][0]), 5), round(float(p["centre"][2]) - CZ, 5), round(float(p["centre"][1]), 5)],
         "size": [round(float(p["size"][0]), 5), round(float(p["size"][2]), 5), round(float(p["size"][1]), 5)]}
        for p in sorted(parts, key=lambda q: -len(q["faces"]))
    ],
    "screws": [[round(-float(c[0]), 5), round(float(c[2]) - CZ, 5), round(float(c[1]), 5)] for c in screw_centres],
}
json.dump(manifest, open(os.path.join(out_dir, "paint_manifest.json"), "w"), indent=1)
try:
    import zstandard
    z = zstandard.ZstdCompressor(level=19).compress(bytes(blob))
    open(os.path.join(out_dir, "paint_tris.zst.b64"), "wb").write(base64.b64encode(z))
    print("ZSTD", len(blob), len(z))
except Exception as e:
    print("NOZSTD", e)
open(os.path.join(out_dir, "paint_tris.b64"), "wb").write(base64.b64encode(bytes(blob)))
print("DONE", len(rows), counts, stats, "fit", worst_fit)
