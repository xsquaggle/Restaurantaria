# An OFFLINE check of the counter restoration's numbers on the real models: Python copies of
# the game code's maths (RestorePlan's board rig and scrub count, RestorePaint's texel map and
# mixing) drive the exported worn V4 counter in Blender, and a few stills are rendered from the
# restoration's camera. It proves the arithmetic and the sign conventions; it is NOT the game
# (Blender's light, no sponge, no foam, no sound, no input).
#
# Run with an isolated Blender profile (BLENDER_USER_RESOURCES), never with factory settings.
import bpy, bmesh, runpy, os, math, struct, json, sys
import numpy as np
from mathutils import Matrix, Vector

here = os.path.dirname(os.path.abspath(__file__))
out_dir = os.path.join(here, "out")
shots = os.path.join(out_dir, "storyboard")
os.makedirs(shots, exist_ok=True)

for o in list(bpy.data.objects):
    bpy.data.objects.remove(o, do_unlink=True)
g = runpy.run_path(os.path.join(here, "make_paintmap.py"))
N, CZ = g["N"], g["CZ"]
blob = bytes(g["blob"])
parts, worn_obj, wm = g["parts"], g["worn"], g["wm"]
worn_img, clean_img = g["worn_img"], g["clean_img"]
report = {}

# ============================================================ RestorePaint.build, line for line
FRONT, TOP = 1, 2


def span_build(blob, size, fat=1.6):
    n = struct.unpack_from("<I", blob, 4)[0]
    claim = np.zeros(size * size, np.uint8)
    cols = {k: [] for k in ("idx", "a", "b", "cu", "cv", "plane")}
    for p in (1, 2):
        margin = 0.001 if p == 1 else fat
        for t in range(n):
            f = struct.unpack_from("<18fI", blob, 12 + t * 76)
            x0, y0, x1, y1, x2, y2 = [v * size for v in f[0:6]]
            d = (y1 - y2) * (x0 - x2) + (x2 - x1) * (y0 - y2)
            if abs(d) < 1e-9:
                continue
            a0, b0, a1, b1, a2, b2 = f[6:12]
            u0, v0, u1, v1, u2, v2 = f[12:18]
            which = TOP if f[18] == 4 else FRONT
            k0, k1 = (y1 - y2) / d, (y2 - y0) / d
            k2 = -(k0 + k1)
            ad = abs(d)
            m0 = margin * math.hypot(x1 - x2, y1 - y2) / ad
            m1 = margin * math.hypot(x2 - x0, y2 - y0) / ad
            m2 = margin * math.hypot(x0 - x1, y0 - y1) / ad
            row_lo = max(0, math.floor(min(y0, y1, y2) - margin))
            row_hi = min(size - 1, math.ceil(max(y0, y1, y2) + margin))
            col_lo = max(0, math.floor(min(x0, x1, x2) - margin))
            col_hi = min(size - 1, math.ceil(max(x0, x1, x2) + margin))
            for py in range(row_lo, row_hi + 1):
                gy = py + 0.5
                c0 = (-(y1 - y2) * x2 + (x2 - x1) * (gy - y2)) / d
                c1 = (-(y2 - y0) * x2 + (x0 - x2) * (gy - y2)) / d
                c2 = 1 - c0 - c1
                lo, hi, is_open = -math.inf, math.inf, True
                for k, c, m in ((k0, c0, m0), (k1, c1, m1), (k2, c2, m2)):
                    if k > 1e-12:
                        lo = max(lo, (-m - c) / k)
                    elif k < -1e-12:
                        hi = min(hi, (-m - c) / k)
                    elif c < -m:
                        is_open = False
                if not is_open:
                    continue
                px_lo = max(col_lo, math.ceil(lo - 0.5))
                px_hi = min(col_hi, math.floor(hi - 0.5))
                if px_hi < px_lo:
                    continue
                xs = np.arange(px_lo, px_hi + 1)
                at = py * size + xs
                free = claim[at] == 0
                if not free.any():
                    continue
                xs, at = xs[free], at[free]
                claim[at] = 1
                gx = xs + 0.5
                l0, l1 = k0 * gx + c0, k1 * gx + c1
                l2 = 1 - l0 - l1
                cols["idx"].append(at)
                cols["a"].append(l0 * a0 + l1 * a1 + l2 * a2)
                cols["b"].append(l0 * b0 + l1 * b1 + l2 * b2)
                cols["cu"].append(l0 * u0 + l1 * u1 + l2 * u2)
                cols["cv"].append(l0 * v0 + l1 * v1 + l2 * v2)
                cols["plane"].append(np.full(len(at), which, np.uint8))
    return {k: np.concatenate(v) for k, v in cols.items()}


E = span_build(blob, N)
count = len(E["idx"])
mine = set(E["idx"].tolist())
theirs = set(np.flatnonzero(g["zone_map"].ravel() > 0).tolist())
report["texels_span"] = count
report["texels_bbox"] = len(theirs)
report["only_span"] = len(mine - theirs)
report["only_bbox"] = len(theirs - mine)
report["texels_front"] = int((E["plane"] == FRONT).sum())
report["texels_top"] = int((E["plane"] == TOP).sum())


# ============================================================ RestorePaint's noise, bind and mixing
def hash2(x, y):
    x = np.asarray(x, dtype=np.uint64)
    y = np.asarray(y, dtype=np.uint64)
    h = ((x * np.uint64(73856093)) & np.uint64(0xFFFFFFFF)) ^ ((y * np.uint64(19349663)) & np.uint64(0xFFFFFFFF))
    h = (((h ^ (h >> np.uint64(15))) & np.uint64(0xFFFFF)) * np.uint64(40503)) & np.uint64(0xFFFFFFFF)
    h = h ^ (h >> np.uint64(11))
    return (h & np.uint64(0xFFFF)).astype(np.float64) / 0xFFFF


def blotch(a, b, k):
    x, y = a * 34 + 500, b * 34 + 500
    xi, yi = np.floor(x), np.floor(y)
    fx, fy = x - xi, y - yi
    fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    xi, yi = xi.astype(np.int64), yi.astype(np.int64)
    top = hash2(xi, yi) + (hash2(xi + 1, yi) - hash2(xi, yi)) * fx
    bottom = hash2(xi, yi + 1) + (hash2(xi + 1, yi + 1) - hash2(xi, yi + 1)) * fx
    return (top + (bottom - top) * fy) * 0.72 + hash2(k, np.full(len(k), 77)) * 0.28


noise = np.floor(np.clip(blotch(E["a"], E["b"], E["idx"]), 0, 1) * 255)
worn8 = np.floor(worn_img[..., :3] * 255 + 0.5).reshape(-1, 3)
CN = clean_img.shape[0]
clean8 = np.floor(clean_img[..., :3] * 255 + 0.5)
ex = np.clip(E["cu"] * CN - 0.5, 0, CN - 1)
ey = np.clip(E["cv"] * CN - 0.5, 0, CN - 1)
xi = np.minimum(np.floor(ex), CN - 2).astype(int)
yi = np.minimum(np.floor(ey), CN - 2).astype(int)
fx, fy = (ex - xi)[:, None], (ey - yi)[:, None]
clean_e = np.floor((clean8[yi, xi] * (1 - fx) + clean8[yi, xi + 1] * fx) * (1 - fy) + (clean8[yi + 1, xi] * (1 - fx) + clean8[yi + 1, xi + 1] * fx) * fy + 0.5)
worn_e = worn8[E["idx"]]
BREAK = {"gain": 1.25, "grit": 0.45, "width": 0.55}


def broken(m, n):
    t = np.clip((m / 255 * BREAK["gain"] - n / 255 * BREAK["grit"]) / BREAK["width"], 0, 1)
    return t * t * (3 - 2 * t)


class Paint:
    def __init__(self):
        self.mask = np.zeros(count)

    def stroke(self, which, a0, b0, a1, b1, inner, outer):
        da, db = a1 - a0, b1 - b0
        len2 = da * da + db * db
        t = np.clip(((E["a"] - a0) * da + (E["b"] - b0) * db) / len2, 0, 1) if len2 > 0 else 0
        d = np.hypot(E["a"] - (a0 + da * t), E["b"] - (b0 + db * t))
        s = np.clip((d - inner) / (outer - inner), 0, 1)
        w = np.where(d > inner, 1 - s * s * (3 - 2 * s), 1.0)
        m = np.where((d < outer) & (E["plane"] == which), np.floor(w * 255 + 0.5), 0)
        self.mask = np.maximum(self.mask, m)

    def wipe(self, which, lo, hi, level):
        sel = (E["plane"] == which) & (E["a"] >= min(lo, hi)) & (E["a"] <= max(lo, hi))
        self.mask = np.where(sel, np.maximum(self.mask, math.floor(level * 255 + 0.5)), self.mask)

    def preset(self, which, fn):
        m = np.floor(np.clip(fn(E["a"], E["b"]), 0, 1) * 255 + 0.5)
        self.mask = np.where(E["plane"] == which, np.maximum(self.mask, m), self.mask)

    def shelter(self, which, fn):
        global worn_e
        l = np.where(E["plane"] == which, np.clip(fn(E["a"], E["b"]), 0, 1), 0)[:, None]
        worn_e = np.floor(worn_e + (clean_e - worn_e) * l + 0.5)

    def picture(self):
        f = broken(self.mask, noise)[:, None]
        px = worn8.copy()
        px[E["idx"]] = np.floor(worn_e + (clean_e - worn_e) * f + 0.5)
        return px.reshape(N, N, 3) / 255.0


# ============================================================ RestorePlan's board rig, line for line
PULL = {"first": 0.30, "keep": 0.57, "again": 0.45}
TT = {"tapAuto": 0.22, "fall": 0.75, "screw": 0.55}
BOARD = dict(shift=0.006, give=0.03, twist=0.025, wobble=0.014, wobbleHz=9, wobbleFade=0.24, follow=260, followDamp=24, swing=42, swingDamp=3.2,
             minTurn=-0.55, maxTurn=1.9, tilt=0.16, hangTip=0.45, gravity=7.5, hop=0.55, out=0.45, spin=3.6, tumble=2.4, floor=-0.95, clack=-0.46)


def wrap(a):
    return (a + math.pi) % (2 * math.pi) - math.pi


def turn_to(f, t):
    return math.atan2(t[1] - f[1], t[0] - f[0])


class Rig:
    def __init__(self, a, b, c):
        self.a, self.b, self.c = a, b, c
        self.hang = wrap(-math.pi / 2 - turn_to(b, c))
        self.stage, self.held, self.pull, self.base = "set", False, 0.0, 0.0
        self.grab, self.hand = list(c), list(c)
        self.shiftU = self.shiftV = self.twist = 0.0
        self.wobbleAt = math.inf
        self.angle = self.spin = self.tip = 0.0
        self.auto = None
        self.pu = self.pv = self.pz = self.vu = self.vv = self.vz = 0.0
        self.tiltX = self.tiltY = 0.0
        self.freeFor, self.clacked = 0.0, False
        self.handVu = self.handVv = 0.0

    def press(self, u, v):
        if self.stage in ("free", "gone"):
            return
        self.held = True
        self.grab, self.hand = [u, v], [u, v]
        self.handVu = self.handVv = 0.0
        self.base = PULL["again"] if self.stage == "loose" else 0
        self.pull = self.base
        self.wobbleAt = 0

    def free(self, events):
        self.stage, self.held, self.auto = "free", False, None
        events.append("popB")
        ca, sa = math.cos(self.angle), math.sin(self.angle)
        ru, rv = self.c[0] - self.b[0], self.c[1] - self.b[1]
        self.pu = self.b[0] + ru * ca - rv * sa + self.shiftU
        self.pv = self.b[1] + ru * sa + rv * ca + self.shiftV
        tipped = BOARD["tilt"] * self.tip
        along = math.atan2(rv, ru) + self.angle
        self.pz = -math.hypot(ru, rv) * math.sin(tipped)
        self.tiltX, self.tiltY = -math.sin(along) * tipped, -math.cos(along) * tipped
        self.vu = max(-0.9, min(0.9, self.handVu * 0.35))
        self.vv = BOARD["hop"] + max(-0.3, min(0.5, self.handVv * 0.25))
        self.vz = -BOARD["out"]
        way = -1 if self.spin < -0.2 else 1
        self.spin = max(-4, min(4, self.spin)) + way * BOARD["spin"]
        self.freeFor, self.clacked = 0.0, False

    def loosen(self, events):
        self.stage = "loose"
        events.append("popA")
        self.spin += 1.6
        self.shiftU = self.shiftV = self.twist = 0.0

    def move(self, u, v, travel, dt):
        events = []
        if not self.held:
            return events
        if dt > 0:
            k = min(1, dt * 30)
            self.handVu += ((u - self.hand[0]) / dt - self.handVu) * k
            self.handVv += ((v - self.hand[1]) / dt - self.handVv) * k
        self.hand = [u, v]
        self.pull = max(self.pull, self.base + travel * (1 - self.base))
        if self.stage == "set" and self.pull >= PULL["first"]:
            self.loosen(events)
        if self.stage == "loose" and self.pull >= 1:
            self.free(events)
        return events

    def release(self, tap):
        events = []
        if not self.held:
            return events
        self.held = False
        if tap:
            return self.tap()
        if self.stage == "loose" and self.pull > PULL["keep"]:
            self.free(events)
        self.pull = 0
        return events

    def tap(self):
        events = []
        self.held = False
        if self.stage == "set":
            self.loosen(events)
            self.auto = TT["tapAuto"]
        elif self.stage == "loose":
            self.free(events)
        return events

    def step(self, dt):
        B = BOARD
        events = []
        self.wobbleAt += dt
        if self.stage == "set":
            du, dv = self.hand[0] - self.grab[0], self.hand[1] - self.grab[1]
            d = math.hypot(du, dv)
            want = B["shift"] * d / (d + B["give"]) if self.held else 0
            wu = wv = 0.0
            if d > 1e-6:
                wu, wv = du / d * want, dv / d * want
            lever = (self.grab[0] - self.c[0]) * dv - (self.grab[1] - self.c[1]) * du
            wt = max(-1, min(1, lever * 4)) * B["twist"] * d / (d + B["give"]) if self.held else 0
            k = min(1, dt * 26)
            self.shiftU += (wu - self.shiftU) * k
            self.shiftV += (wv - self.shiftV) * k
            self.twist += (wt - self.twist) * k
            self.tip = 0
        elif self.stage == "loose":
            if self.auto is not None:
                self.auto -= dt
                if self.auto <= 0:
                    self.free(events)
                    return events
            steps = max(1, math.ceil(dt / (1 / 120)))
            h = dt / steps
            for _ in range(steps):
                if self.held:
                    want = wrap(turn_to(self.b, self.hand) - turn_to(self.b, self.grab))
                    want = max(B["minTurn"], min(B["maxTurn"], want))
                    acc = B["follow"] * (want - self.angle) - B["followDamp"] * self.spin
                else:
                    acc = -B["swing"] * math.sin(self.angle - self.hang) - B["swingDamp"] * self.spin
                self.spin += acc * h
                self.angle += self.spin * h
                if self.angle < B["minTurn"]:
                    self.angle, self.spin = B["minTurn"], max(0, self.spin) * 0.3
                elif self.angle > B["maxTurn"]:
                    self.angle, self.spin = B["maxTurn"], min(0, self.spin) * 0.3
            k = min(1, dt * 14)
            want_tip = min(1, self.pull) if self.held else B["hangTip"]
            self.tip += (want_tip - self.tip) * k
        elif self.stage == "free":
            self.freeFor += dt
            self.vv -= B["gravity"] * dt
            self.pu += self.vu * dt
            self.pv += self.vv * dt
            self.pz += self.vz * dt
            self.angle += self.spin * dt
            self.tiltX += B["tumble"] * dt
            self.tiltY += B["tumble"] * 0.35 * dt
            if not self.clacked and self.pv < B["clack"]:
                self.clacked = True
                events.append("clack")
            if self.pv < B["floor"] or self.freeFor > TT["fall"]:
                self.stage = "gone"
                if not self.clacked:
                    self.clacked = True
                    events.append("clack")
                events.append("gone")
        return events

    def pose(self):
        B = BOARD
        rattle = 0.0
        if self.wobbleAt < B["wobbleFade"] * 4:
            rattle = B["wobble"] * math.sin(self.wobbleAt * B["wobbleHz"] * 2 * math.pi) * math.exp(-self.wobbleAt / B["wobbleFade"])
        if self.stage == "set":
            return dict(ou=self.c[0], ov=self.c[1], tu=self.shiftU, tv=self.shiftV, tz=0, angle=self.twist + rattle, tiltX=0, tiltY=0)
        if self.stage == "loose":
            turned = self.angle + rattle * 0.5
            along = turn_to(self.b, self.c) + turned
            tipped = B["tilt"] * self.tip
            return dict(ou=self.b[0], ov=self.b[1], tu=0, tv=0, tz=0, angle=turned, tiltX=-math.sin(along) * tipped, tiltY=-math.cos(along) * tipped)
        return dict(ou=self.c[0], ov=self.c[1], tu=self.pu - self.c[0], tv=self.pv - self.c[1], tz=self.pz, angle=self.angle, tiltX=self.tiltX, tiltY=self.tiltY)


def screw_flight(i, t):
    side = -1 if i == 1 else 1
    return side * 0.55 * t, 1.5 * t - 5.2 * t * t, -0.9 * t, side * 14 * t


# RestorePlan's scrub count
SCRUB = dict(cell=0.055, outer=0.21, inner=0.12, count=0.17, need=0.75, needEach=0.5, underBoard=0.6)


class Cover:
    def __init__(self, zone):
        self.z = zone
        self.cols = max(1, round((zone[2] - zone[0]) / SCRUB["cell"]))
        self.rows = max(1, round((zone[3] - zone[1]) / SCRUB["cell"]))
        self.seen = np.zeros((self.rows, self.cols), bool)

    def scrub(self, u0, v0, u1, v1):
        z = self.z
        cw, ch = (z[2] - z[0]) / self.cols, (z[3] - z[1]) / self.rows
        pu = z[0] + (np.arange(self.cols) + 0.5) * cw
        pv = z[1] + (np.arange(self.rows) + 0.5) * ch
        PU, PV = np.meshgrid(pu, pv)
        du, dv = u1 - u0, v1 - v0
        len2 = du * du + dv * dv
        t = np.clip(((PU - u0) * du + (PV - v0) * dv) / len2, 0, 1) if len2 > 0 else 0
        self.seen |= np.hypot(PU - (u0 + du * t), PV - (v0 + dv * t)) <= SCRUB["count"]

    def share(self):
        return float(self.seen.mean())


def under_board(a, b, half_length, half_width, u, v):
    du, dv = b[0] - a[0], b[1] - a[1]
    length = math.hypot(du, dv)
    du, dv = du / length, dv / length
    pu, pv = u - (a[0] + b[0]) / 2, v - (a[1] + b[1]) / 2
    along, across = np.abs(pu * du + pv * dv), np.abs(pv * du - pu * dv)
    return np.clip(np.minimum(half_length - along, half_width - across) / 0.02, 0, 1)


# ============================================================ the pieces, as the game splits them
def piece(name, roles):
    faces = set()
    for p in parts:
        if p["role"] in roles:
            faces.update(p["faces"])
    me = wm.copy()
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.faces.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.index not in faces], context="FACES")
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


body = piece("body", ("body", "detail"))
board = piece("board", ("board",))
shadow = piece("shadow", ("board_shadow",))
screws = [piece("screw1", ("screw_a",)), piece("screw2", ("screw_b",))]
worn_obj.hide_render = True
report["piece_tris"] = {o.name: len(o.data.polygons) for o in (body, board, shadow, *screws)}

mat = wm.materials[0]
body_mat = mat.copy()
body.data.materials.clear()
body.data.materials.append(body_mat)
colour_node = next(n for n in body_mat.node_tree.nodes if n.type == "TEX_IMAGE" and n.image and n.image.name.startswith("PPv4_Color"))


def set_picture(px, tag):
    img = bpy.data.images.new("painted_" + tag, N, N, alpha=False)
    rgba = np.ones((N, N, 4), np.float32)
    rgba[..., :3] = px
    img.pixels.foreach_set(rgba[::-1].ravel())
    img.pack()
    colour_node.image = img


screwA = g["screw_centres"][0]
screwB = g["screw_centres"][1]
faceA = (float(screwA[0]), float(screwA[2]) - CZ)
faceB = (float(screwB[0]), float(screwB[2]) - CZ)
if faceA[1] > faceB[1]:
    faceA, faceB = faceB, faceA
board_part = next(p for p in parts if p["role"] == "board" and p["mat"] == "pine")
faceC = (float(board_part["centre"][0]), float(board_part["centre"][2]) - CZ)
yb = float(board_part["centre"][1])
report["faceA"], report["faceB"], report["faceC"] = faceA, faceB, faceC


def place_board(p):
    p0 = Vector((p["ou"], yb, p["ov"] + CZ))
    pt = p0 + Vector((p["tu"], p["tz"], p["tv"]))
    # Roblox's (X, Y, Z) is Blender's (-x, z, y): tiltX turns about Blender -x, tiltY about z,
    # and the turn in the wall's plane (-angle about Roblox Z) is -angle about Blender y.
    rot = Matrix.Rotation(p["tiltX"], 4, Vector((-1, 0, 0))) @ Matrix.Rotation(p["tiltY"], 4, "Z") @ Matrix.Rotation(-p["angle"], 4, "Y")
    board.matrix_world = Matrix.Translation(pt) @ rot @ Matrix.Translation(-p0)


def place_screw(i, t):
    ob = screws[i - 1]
    if t is None:
        ob.matrix_world = Matrix.Identity(4)
        ob.hide_render = False
        return
    if t >= TT["screw"]:
        ob.hide_render = True
        return
    du, dv, dz, spin = screw_flight(i, t)
    c = faceA if i == 1 else faceB
    centre = Vector((c[0], yb, c[1] + CZ))
    ob.matrix_world = Matrix.Translation(Vector((du, dz, dv))) @ Matrix.Translation(centre) @ Matrix.Rotation(-spin, 4, "Y") @ Matrix.Translation(-centre)
    ob.hide_render = False


# ============================================================ the restoration's camera and a plain room
scene = bpy.context.scene
scene.render.engine = "BLENDER_EEVEE"
W, H = 1920, 1080
scene.render.resolution_x, scene.render.resolution_y, scene.render.resolution_percentage = W, H, 100
scene.render.image_settings.file_format = "PNG"
scene.view_settings.view_transform = "Standard"
STUD = 0.28
eye = Vector((0, -0.476 - 22 * STUD, 0.812 + 1.6 * STUD))
aim = Vector((0, -0.476, 0.812 * (1 - 0.52)))
cam_data = bpy.data.cameras.new("RestoreCam")
cam = bpy.data.objects.new("RestoreCam", cam_data)
scene.collection.objects.link(cam)
cam.location = eye
cam.rotation_euler = (aim - eye).to_track_quat("-Z", "Y").to_euler()
half_wide = math.atan(14 / 2 / 0.9 / 22)
cam_data.sensor_fit = "VERTICAL"
cam_data.angle_y = 2 * math.atan(math.tan(half_wide) / (W / H))
scene.camera = cam
report["fov_deg"] = math.degrees(cam_data.angle_y)
world = bpy.data.worlds.new("Room")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.93, 0.80, 0.62, 1)
world.node_tree.nodes["Background"].inputs[1].default_value = 0.55
scene.world = world
sun = bpy.data.objects.new("Key", bpy.data.lights.new("Key", "SUN"))
sun.data.energy = 3.2
sun.data.color = (1, 0.93, 0.80)
sun.data.angle = math.radians(12)
scene.collection.objects.link(sun)
sun.rotation_euler = (Vector((0.9, 1.0, -1.2))).to_track_quat("-Z", "Y").to_euler()
floor = bpy.data.objects.new("Floor", bpy.data.meshes.new("Floor"))
bmf = bmesh.new()
bmesh.ops.create_grid(bmf, x_segments=1, y_segments=1, size=12)
bmf.to_mesh(floor.data)
bmf.free()
fm = bpy.data.materials.new("FloorMat")
fm.use_nodes = True
fm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.42, 0.27, 0.17, 1)
fm.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.8
floor.data.materials.append(fm)
scene.collection.objects.link(floor)
wall = bpy.data.objects.new("Wall", floor.data.copy())
wm2 = bpy.data.materials.new("WallMat")
wm2.use_nodes = True
wm2.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.86, 0.74, 0.56, 1)
wall.data.materials.clear()
wall.data.materials.append(wm2)
wall.rotation_euler = (math.radians(90), 0, 0)
wall.location = (0, 4.4, 0)
scene.collection.objects.link(wall)


STILLS = os.environ.get("RESTORE_SKIP_STILLS") != "1"


def shot(name):
    if not STILLS:
        return
    scene.render.filepath = os.path.join(shots, name + ".png")
    bpy.ops.render.render(write_still=True)


# ============================================================ the run
paint = Paint()
RIGHT = (0.56, -0.321, 1.69, 0.179)
paint.shelter(FRONT, lambda a, b: under_board(faceA, faceB, 0.622 / 2 - 0.01, 0.0989 / 2 - 0.01, -a, b) * SCRUB["underBoard"])
set_picture(paint.picture(), "start")
place_screw(1, None)
place_screw(2, None)
place_board(Rig(faceA, faceB, faceC).pose())
shot("1_worn")

# A drag: grabbed near the lower screw, pulled down and to the left, a full pull in 0.55 s.
rig = Rig(faceA, faceB, faceC)
grab = (faceA[0] + 0.06, faceA[1] + 0.02)
rig.press(*grab)
DT = 1 / 60
t = 0.0
popA = popB = None
log = []
length0 = math.hypot(faceA[0] - faceB[0], faceA[1] - faceB[1])
worst_stretch = 0.0
want = {"2_gives": 0.26, "3_swings": 0.62, "4_swings_more": 0.93}
done = set()
while rig.stage != "gone" and t < 3:
    travel = min(1.0, t / 0.55)
    hand = (grab[0] - 0.33 * travel, grab[1] - 0.30 * travel)
    for e in rig.move(hand[0], hand[1], travel, DT):
        log.append((round(t, 3), e))
        if e == "popA":
            popA = t
        if e == "popB":
            popB = t
    for e in rig.step(DT):
        log.append((round(t, 3), e))
    p = rig.pose()
    # rigid: the two screw holes of the board stay the same distance apart
    ca, sa = math.cos(p["angle"]), math.sin(p["angle"])

    def posed(q):
        ru, rv = q[0] - p["ou"], q[1] - p["ov"]
        return (p["ou"] + p["tu"] + ru * ca - rv * sa, p["ov"] + p["tv"] + ru * sa + rv * ca)

    qa, qb = posed(faceA), posed(faceB)
    worst_stretch = max(worst_stretch, abs(math.hypot(qa[0] - qb[0], qa[1] - qb[1]) - length0))
    place_board(p)
    place_screw(1, None if popA is None else t - popA)
    place_screw(2, None if popB is None else t - popB)
    shadow.hide_render = popA is not None
    for name, at in want.items():
        if name not in done and travel >= at and rig.stage != "free":
            done.add(name)
            shot(name)
    if popB is not None and "5_drops" not in done and t - popB >= 0.2:
        done.add("5_drops")
        shot("5_drops")
    t += DT
report["drag_log"] = log
report["worst_stretch_m"] = worst_stretch
report["hang_deg"] = math.degrees(rig.hang)

# Let go after the first screw: it hangs.
rig2 = Rig(faceA, faceB, faceC)
rig2.press(*grab)
rig2.move(grab[0] - 0.1, grab[1] - 0.1, 0.4, DT)
rig2.release(False)
peak = 0.0
for _ in range(60 * 4):
    rig2.step(DT)
    peak = max(peak, rig2.angle)
report["hang_rest_deg"] = math.degrees(rig2.angle)
report["hang_tip"] = rig2.tip
report["hang_peak_deg"] = math.degrees(peak)
board.hide_render = False
place_board(rig2.pose())
place_screw(1, 99)
place_screw(2, None)
shadow.hide_render = True
shot("4b_hangs_on_one_screw")

# Board gone: the strip it covered.
board.hide_render = True
place_screw(2, 99)
shot("6_board_gone")

# Scrubbing the right cabinet: one swipe, then two more, then the finishing wipe.
cover = Cover(RIGHT)


def swipe(u0, v0, u1, v1):
    paint.stroke(FRONT, -u0, v0, -u1, v1, SCRUB["inner"], SCRUB["outer"])
    cover.scrub(u0, v0, u1, v1)


swipe(0.72, 0.0, 1.25, -0.09)
set_picture(paint.picture(), "one")
report["share_after_one_short_swipe"] = cover.share()
shot("7_one_swipe")
swipe(1.25, -0.09, 1.6, 0.05)
swipe(1.6, 0.05, 0.8, -0.2)
set_picture(paint.picture(), "three")
report["share_after_three"] = cover.share()
shot("8_three_swipes")
paint.wipe(FRONT, -(RIGHT[2] + 0.03), -(RIGHT[0] - 0.03), 1)
set_picture(paint.picture(), "done")
shot("9_right_cabinet_clean")
json.dump(report, open(os.path.join(out_dir, "storyboard_report.json"), "w"), indent=1, default=str)
print("STORYBOARD", json.dumps(report, default=str))
