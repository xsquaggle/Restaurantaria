# An OFFLINE clip of the board coming off, three ways (dragged, tapped, let go early and then
# pulled), driven by the Python copy of the game code's board rig on the exported worn V4
# counter. It shows the motion design; it is NOT the game (Blender's light, no sound, no input:
# the white ring stands for the player's pointer).
import bpy, bmesh, runpy, os, math, json
from mathutils import Matrix, Vector

os.environ["RESTORE_SKIP_STILLS"] = "1"
here = os.path.dirname(os.path.abspath(__file__))
S = runpy.run_path(os.path.join(here, "storyboard.py"))
Rig, place_board, place_screw = S["Rig"], S["place_board"], S["place_screw"]
board, shadow, screws, scene = S["board"], S["shadow"], S["screws"], S["scene"]
faceA, faceB, faceC, CZ, yb = S["faceA"], S["faceB"], S["faceC"], S["CZ"], S["yb"]
paint, set_picture = S["Paint"](), S["set_picture"]
# the bare, sheltered-strip picture (no scrubbing in this clip)
paint.shelter(1, lambda a, b: S["under_board"](faceA, faceB, 0.622 / 2 - 0.01, 0.0989 / 2 - 0.01, -a, b) * 0.6)
set_picture(paint.picture(), "clip")

frames = os.path.join(here, "out", "clip")
os.makedirs(frames, exist_ok=True)
scene.render.resolution_x, scene.render.resolution_y = 1280, 720
scene.render.image_settings.file_format = "JPEG"
scene.render.image_settings.quality = 92

# the pointer: a small white ring just in front of the board
ring = bpy.data.objects.new("Pointer", bpy.data.meshes.new("Pointer"))
bm = bmesh.new()
bmesh.ops.create_circle(bm, cap_ends=False, radius=0.03, segments=32)
ring_outer = [v for v in bm.verts]
ret = bmesh.ops.extrude_edge_only(bm, edges=bm.edges[:])
for v in [e for e in ret["geom"] if isinstance(e, bmesh.types.BMVert)]:
    v.co *= 0.72
bm.to_mesh(ring.data)
bm.free()
rm = bpy.data.materials.new("PointerMat")
rm.use_nodes = True
bsdf = rm.node_tree.nodes["Principled BSDF"]
bsdf.inputs["Base Color"].default_value = (1, 1, 1, 1)
bsdf.inputs["Emission Color"].default_value = (1, 1, 1, 1)
bsdf.inputs["Emission Strength"].default_value = 2.5
ring.data.materials.append(rm)
scene.collection.objects.link(ring)
ring.rotation_euler = (math.radians(90), 0, 0)


def pointer(at, down):
    ring.hide_render = at is None
    if at is not None:
        ring.location = (at[0], yb - 0.08, at[1] + CZ)
        s = 0.8 if down else 1.15
        ring.scale = (s, s, s)


DT = 1 / 60
frame_no = 0
marks = []


def render(skip_odd=True):
    global frame_no
    if frame_no % 2 == 0:
        scene.render.filepath = os.path.join(frames, "f%04d.jpg" % (frame_no // 2))
        bpy.ops.render.render(write_still=True)
    frame_no += 1


class Take:
    def __init__(self, name):
        self.rig = Rig(faceA, faceB, faceC)
        self.t = 0.0
        self.popA = self.popB = None
        marks.append((frame_no // 2, name))
        board.hide_render = False
        shadow.hide_render = False

    def events(self, evs):
        for e in evs:
            if e == "popA":
                self.popA = self.t
            if e == "popB":
                self.popB = self.t

    def tick(self, hand=None, down=False):
        self.events(self.rig.step(DT))
        place_board(self.rig.pose())
        place_screw(1, None if self.popA is None else self.t - self.popA)
        place_screw(2, None if self.popB is None else self.t - self.popB)
        shadow.hide_render = self.popA is not None
        board.hide_render = self.rig.stage == "gone"
        pointer(hand, down)
        render()
        self.t += DT

    def rest(self, seconds, hand=None):
        for _ in range(round(seconds / DT)):
            self.tick(hand)

    def drag(self, start, by, seconds, upto=1.0):
        self.rig.press(*start)
        n = round(seconds / DT)
        for i in range(1, n + 1):
            travel = upto * i / n
            hand = (start[0] + by[0] * travel, start[1] + by[1] * travel)
            self.events(self.rig.move(hand[0], hand[1], travel, DT))
            self.tick(hand, True)
            if self.rig.stage in ("free", "gone"):
                break
        return hand

    def until_gone(self, extra=0.45):
        while self.rig.stage != "gone" and self.t < 20:
            self.tick()
        self.rest(extra)


grab = (faceA[0] + 0.06, faceA[1] + 0.02)

# 1. dragged
take = Take("Dragged off")
take.rest(0.25, hand=(grab[0] + 0.25, grab[1] - 0.2))
take.rig.wobbleAt = 0  # the idle rattle that says it is loose
take.rest(0.45, hand=(grab[0] + 0.1, grab[1] - 0.08))
take.drag(grab, (-0.33, -0.30), 0.55)
take.until_gone()

# 2. tapped
take = Take("Tapped")
take.rest(0.45, hand=(faceC[0] + 0.1, faceC[1] - 0.1))
take.rig.press(faceC[0], faceC[1])
take.tick((faceC[0], faceC[1]), True)
take.tick((faceC[0], faceC[1]), True)
take.events(take.rig.release(True))
take.until_gone()

# 3. let go early, it hangs; then pulled off
take = Take("Let go early, then pulled")
take.rest(0.3, hand=(grab[0] + 0.1, grab[1] - 0.1))
hand = take.drag(grab, (-0.33, -0.30), 0.3, upto=0.45)
take.events(take.rig.release(False))
take.rest(1.5, hand=(hand[0] - 0.1, hand[1] - 0.05))
low = (faceB[0] - 0.02, faceB[1] - 0.38)
take.rest(0.2, hand=low)
take.drag(low, (-0.05, -0.32), 0.4)
take.until_gone()

json.dump({"marks": marks, "frames": frame_no // 2, "fps": 30}, open(os.path.join(here, "out", "clip_marks.json"), "w"))
print("CLIP", frame_no // 2, marks)
