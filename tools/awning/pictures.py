# From render.py's layers to the pictures the game loads: adds the house's chocolate outline and
# seam lines, cuts the cloth into halves and packs everything into 1024 px sheets.
# usage: python pictures.py <render folder> <out folder>   (Pillow, numpy, scipy)
# Prints the places AwningPlan.luau holds (SHEET, HERO, ROOM).
import json, sys
import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter
from scipy.ndimage import distance_transform_edt

src, out = sys.argv[1], sys.argv[2]
INK = (74, 33, 24)
W = 2048
OUT = 9  # the outline's width at the hero's size (the counter's is 0.4% of its width too)


def load(n):
    return Image.open(f"{src}/{n}.png").convert("RGBA")


def grown(alpha, r):
    # Everything within r px of the shape, with a soft edge: a true round outline.
    away = distance_transform_edt(np.asarray(alpha) < 128)
    return Image.fromarray((np.clip(r + 0.5 - away, 0, 1) * 255).astype(np.uint8), "L").filter(ImageFilter.GaussianBlur(0.6))


def lined(im, r=OUT, keep=None):
    edge = grown(im.getchannel("A"), r)
    if keep is not None:
        edge = ImageChops.multiply(edge, keep)
    base = Image.new("RGBA", im.size, INK + (0,))
    base.putalpha(edge)
    base.alpha_composite(im)
    return base


def solid(im):
    # The colour under clear and half-clear pixels is the outline's, so scaling never fringes white.
    a = np.asarray(im).copy()
    clear = a[..., 3] == 0
    a[clear, :3] = INK
    return Image.fromarray(a, "RGBA")


P = json.load(open(f"{src}/places.json"))["hero"]
railY = P["rail"][1][1]
frontY = P["valanceTop"][1]


def seams(im, part, strength=0.62, width=4.5):
    # A thin chocolate line where two stripes meet, as inside Astra's emblem.
    k = 3
    m = Image.new("L", (im.width * k, im.height * k), 0)
    d = ImageDraw.Draw(m)
    for i in range(1, 5):
        s = i / 5
        x0 = P["wallLeft"][0] + (P["wallRight"][0] - P["wallLeft"][0]) * s
        x1 = P["frontLeft"][0] + (P["frontRight"][0] - P["frontLeft"][0]) * s
        if part == "canvas":
            y0, y1 = P["wallLeft"][1], P["frontLeft"][1] + 6
            d.line([(x0 * k, y0 * k), (x1 * k, y1 * k)], fill=int(255 * strength), width=int(width * k))
        else:
            d.line([(x1 * k, (frontY - 4) * k), (x1 * k, (P["seamLow"][1] + 20) * k)], fill=int(255 * strength), width=int(width * k))
    if part == "valance":
        # and along the fold
        d.line([(P["frontLeft"][0] * k, (frontY + 5) * k), (P["frontRight"][0] * k, (frontY + 5) * k)], fill=0, width=1)
    m = m.resize(im.size, Image.LANCZOS)
    m = ImageChops.multiply(m, im.getchannel("A"))
    ink = Image.new("RGBA", im.size, INK + (0,))
    ink.putalpha(m)
    r = im.copy()
    r.alpha_composite(ink)
    return r


rows = {"canvas": (int(railY) - 22, int(P["frontLeft"][1]) + 14), "valance": (int(frontY) - 8, int(P["valanceLow"][1]) + OUT + 5)}
X0, X1 = int(P["frontLeft"][0]) - OUT - 6, int(P["frontRight"][0]) + OUT + 7
MID = (X0 + X1) // 2
LAP = 4


def cloth(prefix):
    c = seams(load(f"{prefix}_canvas"), "canvas")
    v = seams(load(f"{prefix}_valance"), "valance")
    c = lined(c)
    # The slope runs on behind the valance: no line at its front edge, and its last colours go on
    # down, so nothing dark shows at the fold while the two move.
    a = np.asarray(c).copy()
    x0, x1, front_ = int(P["frontLeft"][0]), int(P["frontRight"][0]), int(P["frontLeft"][1])
    for x in range(x0 - OUT - 2, x1 + OUT + 3):
        a[front_ - 14:, x] = a[front_ - 14, x]
    c = Image.fromarray(a, "RGBA")
    # The valance has no line along its top: there it is one cloth with the slope.
    keep = Image.new("L", v.size, 0)
    ImageDraw.Draw(keep).rectangle((0, int(P["frontLeft"][1]) + 2, v.width, v.height), fill=255)
    v = lined(v, keep=keep.filter(ImageFilter.GaussianBlur(2)))
    return {"canvas": c, "valance": v}


def pack(parts):
    sheet = Image.new("RGBA", (1024, 1024), INK + (0,))
    y, places = 0, {}
    for name in ("canvas", "valance"):
        top, low = rows[name]
        for side, (a, b) in enumerate(((X0, MID + LAP), (MID - LAP, X1))):
            piece = parts[name].crop((a, top, b, low))
            assert b - a <= 1024, b - a
            sheet.paste(piece, (0, y))
            places[f"{name}{side + 1}"] = {"x": 0, "y": y, "w": b - a, "h": low - top, "from": a, "top": top}
            y += low - top + 4
    assert y <= 1028, y
    return solid(sheet), places


clean = cloth("hero")
sheet, places = pack(clean)
sheet.save(f"{out}/awn_cloth.png")
pack(cloth("old"))[0].save(f"{out}/awn_dust.png")


# The light that travels over the cloth: white, strongest where the cloth stands out to it.
def lit(im):
    a = np.asarray(im).astype(np.float32)
    lum = a[..., :3].max(axis=2) / 255
    ink = a[..., :3].sum(axis=2) < 260
    v = np.clip((lum - 0.55) / 0.45, 0, 1) ** 1.5 * 0.72 + 0.28
    v[ink] = 0
    r = np.zeros_like(a)
    r[..., :3] = 255
    r[..., 3] = a[..., 3] * v
    m = Image.fromarray(r.astype(np.uint8), "RGBA")
    m.putalpha(m.getchannel("A").filter(ImageFilter.GaussianBlur(1.2)))
    return m


light = Image.new("RGBA", (1024, 1024), (255, 255, 255, 0))
light.paste(pack({k: lit(v) for k, v in clean.items()})[0].getchannel("A"), (0, 0))
al = pack({k: lit(v) for k, v in clean.items()})[0].getchannel("A")
light = Image.new("RGBA", (1024, 1024), (255, 255, 255, 0))
light.putalpha(al)
light.save(f"{out}/awn_light.png")

# The hard parts: the rail in two halves, a knob, an arm, the cord and its knob, and the soft
# silhouette for the gold light behind and the shadow under.
parts = Image.new("RGBA", (1024, 1024), INK + (0,))
bar = lined(load("hero_bar"))
bb = bar.getbbox()
at = {}
mid = W // 2
y = 0
for side, (a, b) in enumerate(((bb[0] - 1, mid + LAP), (mid - LAP, bb[2] + 1))):
    p = bar.crop((a, bb[1] - 1, b, bb[3] + 1))
    parts.paste(p, (0, y))
    at[f"rail{side + 1}"] = {"x": 0, "y": y, "w": p.width, "h": p.height, "from": a, "top": bb[1] - 1}
    y += p.height + 4
arms = load("hero_arms")
# The left arm and its knob: the right one is the same, mirrored in the game by a negative size.
arm = lined(arms.crop((0, 0, 260, 640)))
ab = arm.getbbox()
arm = arm.crop((ab[0] - 1, ab[1] - 1, ab[2] + 1, ab[3] + 1))
arm2 = lined(arms.crop((W - 260, 0, W, 640)))
ab2 = arm2.getbbox()
arm2 = arm2.crop((ab2[0] - 1, ab2[1] - 1, ab2[2] + 1, ab2[3] + 1))
parts.paste(arm, (0, y))
at["arm1"] = {"x": 0, "y": y, "w": arm.width, "h": arm.height, "from": ab[0] - 1, "top": ab[1] - 1}
parts.paste(arm2, (arm.width + 6, y))
at["arm2"] = {"x": arm.width + 6, "y": y, "w": arm2.width, "h": arm2.height, "from": W - 260 + ab2[0] - 1, "top": ab2[1] - 1}
kx = arm.width + arm2.width + 12
rope = load("cord_rope")
knob = lined(load("cord_knob"), 8)
kb = knob.getbbox()
knob = knob.crop((kb[0] - 1, kb[1] - 1, kb[2] + 1, kb[3] + 1))
parts.paste(knob, (kx, y))
at["knob"] = {"x": kx, "y": y, "w": knob.width, "h": knob.height}
# The rope: one long clean run (its turns repeat; the stretch inside the knob is left out).
rb = rope.getbbox()
turn = 0.085 * 2 * W / (2 * 8.75 * np.tan(np.radians(12)))  # px for one full turn of the two strands
run = rope.crop((rb[0] - 14, 0, rb[2] + 14, int(rope.height / 2 - 90)))
turns = int(run.height // turn) - 1
piece = run.crop((0, 20, run.width, 20 + int(round(turn * turns))))
tall = Image.new("RGBA", (piece.width, 1024), (0, 0, 0, 0))
yy = 0
while yy < 1024:
    tall.paste(piece, (0, yy))
    yy += piece.height
rl = lined(tall, 7)
rx = 1024 - rl.width
parts.paste(rl.crop((0, 0, rl.width, 1024 - y - 2)), (rx, y))
at["rope"] = {"x": rx, "y": y, "w": rl.width, "h": 1024 - y - 2}
gy = y + max(arm.height, knob.height) + 8
whole = Image.new("L", (W, 640), 0)
for im in (clean["canvas"], clean["valance"], bar):
    whole = ImageChops.lighter(whole, im.getchannel("A"))
pad = 140
soft = Image.new("L", (W + 2 * pad, 640 + 2 * pad), 0)
soft.paste(whole, (pad, pad))
g = soft.resize((880, round(880 * soft.height / soft.width)), Image.LANCZOS).filter(ImageFilter.GaussianBlur(16))
white = Image.new("RGBA", g.size, (255, 255, 255, 0))
white.putalpha(g)
print("glow", white.size, "at", gy, "rope x", rx)
assert gy + g.height <= 1024 and g.width < rx, (gy, g.size, rx)
parts = solid(parts)
parts.paste(white, (0, gy))
at["glow"] = {"x": 0, "y": gy, "w": g.width, "h": g.height, "pad": pad}
parts.save(f"{out}/awn_parts.png")

# The room's own small copy, from the Order camera's height, without the thick outline: the
# painting it hangs on has none.
q = Image.new("RGBA", (1024, 300), (0, 0, 0, 0))
for n in ("arms", "canvas", "valance", "bar"):
    q.alpha_composite(load(f"room_{n}"))
q = lined(q, 2)
bbq = q.getbbox()
q = q.crop((bbq[0] - 2, bbq[1] - 2, bbq[2] + 2, bbq[3] + 2))
solid(q).save(f"{out}/awn_room.png")

print(json.dumps({"cloth": places, "parts": at, "room": q.size, "X": [X0, X1, MID, LAP], "P": P}, indent=1))
