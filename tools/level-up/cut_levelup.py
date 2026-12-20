# Cuts the level-up card's stand-in pieces out of Lawson's approved picture
# (Level-2-approved-direction.png, 1334 x 750). Each piece is DECLARED STAND-IN art: a crop of
# the approved mockup, with the words and pictures that lay over it filled in from the piece's
# own clean pixels and its outside made transparent. Final art is asked of Astra
# (ART-REQUESTS-PENDING.md, section A9).
#
# Run: <Blender python> -I cut_levelup.py <approved picture> <out folder>
import sys, json, subprocess, tempfile, os
from collections import deque
import numpy as np
import img

SRC = img.load(sys.argv[1])[:, :, :3]
OUT = sys.argv[2]
UP = 2  # pieces are saved at twice the picture's size, so a desktop card does not blur them


def rr_sdf(w, h, r, scale=1.0, top=0.0, height=None):
    """Signed distance (px of the scaled image) to a rounded rect w wide, from `top` down
    `height`; negative inside. The grid is the whole w x h piece."""
    height = h if height is None else height
    W, H = int(round(w * scale)), int(round(h * scale))
    y, x = np.mgrid[0:H, 0:W].astype(np.float32)
    x = (x + 0.5) / scale
    y = (y + 0.5) / scale - top
    qx = np.abs(x - w / 2) - (w / 2 - r)
    qy = np.abs(y - height / 2) - (height / 2 - r)
    outside = np.sqrt(np.maximum(qx, 0) ** 2 + np.maximum(qy, 0) ** 2)
    inside = np.minimum(np.maximum(qx, qy), 0)
    return (outside + inside - r) * scale


def shape_sdf(w, h, r, lip, scale=1.0):
    """The piece's silhouette: its rounded body, and the same body `lip` px lower (its lower
    lip or rim)."""
    body = rr_sdf(w, h, r, scale, 0, h - lip)
    if lip <= 0:
        return body
    return np.minimum(body, rr_sdf(w, h, r, scale, lip, h - lip))


def extend(rgb, known, rounds=6):
    """Spreads known colours into unknown pixels, a ring at a time."""
    rgb = rgb.copy()
    known = known.copy()
    for _ in range(rounds):
        acc = np.zeros_like(rgb)
        cnt = np.zeros(known.shape, np.float32)
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                if dx == 0 and dy == 0:
                    continue
                k = np.roll(np.roll(known, dy, 0), dx, 1)
                c = np.roll(np.roll(rgb, dy, 0), dx, 1)
                acc += c * k[:, :, None]
                cnt += k
        fill = (~known) & (cnt > 0)
        rgb[fill] = acc[fill] / cnt[fill][:, None]
        known = known | fill
    return rgb


def resize(rgb, w2, h2):
    h, w = rgb.shape[:2]
    a = np.concatenate([rgb, np.ones((h, w, 1), np.float32)], 2)
    tmp = os.path.join(tempfile.gettempdir(), "lvl_up_tmp.png")
    img.save(tmp, a)
    raw = subprocess.run([img.FFMPEG, "-v", "error", "-i", tmp, "-vf", f"scale={w2}:{h2}:flags=lanczos", "-f", "rawvideo", "-pix_fmt", "rgba", "-"], capture_output=True, check=True).stdout
    os.remove(tmp)
    return np.frombuffer(raw, np.uint8).reshape(h2, w2, 4)[:, :, :3].astype(np.float32) / 255.0


def fit_radius(inset_of_row, rmax=80):
    """inset_of_row[k]: how far the shape's edge is from the box's side k rows from its top."""
    best, err = 1, 1e9
    for r in np.arange(2, rmax, 0.5):
        e = 0.0
        for k, inset in enumerate(inset_of_row):
            dy = k + 0.5
            want = r - np.sqrt(max(r * r - (r - dy) ** 2, 0)) if dy < r else 0
            e += (want - inset) ** 2
        if e / len(inset_of_row) < err:
            best, err = r, e / len(inset_of_row)
    return best, err


def corner_insets(piece, bg, rows, thr):
    out = []
    for k in range(rows):
        d = np.abs(piece[k] - bg).max(1)
        out.append(float(np.argmax(d[:90] > thr)))
    return out


def finish(name, rgb, r, lip, note, slice_px=None, scale=UP):
    """rgb: the piece at picture size with its outside still showing; r: its corner radius;
    lip: px of lower lip under the body."""
    h, w = rgb.shape[:2]
    rgb = extend(rgb, shape_sdf(w, h, r, lip) < -1.5, 8)
    W, H = int(round(w * scale)), int(round(h * scale))
    big = resize(rgb, W, H)
    alpha = np.clip(0.5 - shape_sdf(w, h, r, lip, scale), 0, 1)[:H, :W]
    img.save(f"{OUT}/{name}.png", np.concatenate([big, alpha[:, :, None]], 2))
    meta = {"name": name, "width": W, "height": H, "note": note}
    if slice_px:
        meta["slice"] = [int(round(v * scale)) for v in slice_px]
    print(meta)
    return meta


metas = []

# ---------------------------------------------------------------------------------------
# The perk card: card 1, x 106..465, y 366..637. The last 8 rows are its darker lower lip.
x0, x1, y0, y1 = 106, 466, 366, 638
LIP = 8
card = SRC[y0:y1, x0:x1].copy()
w, h = x1 - x0, y1 - y0
r_card, e = fit_radius(corner_insets(card, SRC[360, 300], 30, 0.08))
print("card radius", r_card, "err", round(e, 3))
# Between its corners every row of the card is one colour. Column 150 is clear of the picture
# and the name; from the pill's top (y 565) down, the face carries on the slope it has just
# above the pill.
mid = card[:, 150 - x0].copy()
top_of_pill, face_end = 565 - y0, 622 - y0
fit_rows = np.arange(top_of_pill - 50, top_of_pill - 2)
for ch in range(3):
    k, b = np.polyfit(fit_rows, mid[fit_rows, ch], 1)
    mid[top_of_pill - 2 : face_end, ch] = k * np.arange(top_of_pill - 2, face_end) + b
edge = int(r_card) + 6
card[:, edge : w - edge] = mid[:, None, :]
# In the corner zones the pill's ends still lie on the face: the face there takes its row's colour.
face = np.zeros((h, w), bool)
face[: h - LIP] = rr_sdf(w, h - LIP, max(r_card - 8, 2)) < -8.5
side = np.ones((h, w), bool)
side[:, edge : w - edge] = False
rows = np.arange(h) >= top_of_pill - 2
fix = face & side & rows[:, None]
card[fix] = np.repeat(mid[:, None, :], w, 1)[fix]
c = int(round(r_card)) + 12
metas.append(finish("lvl_card", card, r_card, LIP, "perk card, nine-slice; 8 px lower lip (16 in this file)", [c, c, w - c, h - c - LIP]))

# ---------------------------------------------------------------------------------------
# The benefit pill inside card 1: x 122..449, y 566..617, and a 2 px light rim under it.
x0, x1, y0, y1 = 122, 450, 566, 620
LIP = 2
pill = SRC[y0:y1, x0:x1].copy()
r_pill, e = fit_radius(corner_insets(pill, SRC[560, 117], 14, 0.05), 40)
print("pill radius", r_pill, "err", round(e, 3))
mid = pill[:, 140 - x0].copy()
cap = 32
wide = np.concatenate([pill[:, :cap], np.repeat(mid[:, None, :], 16, 1), pill[:, -cap:]], 1)
metas.append(finish("lvl_pill", wide, r_pill, LIP, "benefit pill, nine-slice", [cap - 4, 22, cap + 16 + 4, (y1 - y0) - 24]))

# ---------------------------------------------------------------------------------------
# The unlock banner: x 106..1227, y 198..287, and a 4 px light rim under it.
x0, x1, y0, y1 = 106, 1228, 198, 292
LIP = 4
ban = SRC[y0:y1, x0:x1].copy()
r_ban, e = fit_radius(corner_insets(ban, SRC[194, 200], 24, 0.04), 60)
print("banner radius", r_ban, "err", round(e, 3))
mid = ban[:, 200 - x0].copy()
cap = 48
wide = np.concatenate([ban[:, :cap], np.repeat(mid[:, None, :], 32, 1), ban[:, -cap:]], 1)
metas.append(finish("lvl_banner", wide, r_ban, LIP, "unlock banner, nine-slice", [cap - 6, 36, cap + 32 + 6, (y1 - y0) - 40]))

# ---------------------------------------------------------------------------------------
# The panel: x 64..1269, y 70..681. Everything on its face (title, banner, cards) is replaced by
# the face's own colour; the frame, the light line and the bevel are the picture's.
x0, x1, y0, y1 = 64, 1270, 70, 682
pan = SRC[y0:y1, x0:x1].copy()
w, h = x1 - x0, y1 - y0
ins = []
for k in range(40):
    row = pan[k]
    red = (row[:, 0] - row[:, 1]) > 0.18
    ins.append(float(np.argmax(red[:90])))
r_pan, e = fit_radius(ins)
print("panel radius", r_pan, "err", round(e, 3), ins[:10])
L, T, R, B = 105 - x0, 115 - y0, 1228 - x0, 638 - y0
top_c, bot_c = SRC[150, 200], SRC[330, 250]
for y in range(T, B):
    t = (y - T) / (B - T - 1)
    pan[y, L:R] = top_c * (1 - t) + bot_c * t
# The title stands out past the top of the frame, and the cards' shadows lie on the lower bevel.
# Between the corners every row of the frame's top and bottom bands is one colour, a little
# different at the two ends (the light comes from the upper left): each band is rebuilt as a
# blend between a clean column near its left end and one near its right end.
def band(rows, left_col, right_col, fix_shadow=False):
    a, b = pan[rows, left_col - x0].copy(), pan[rows, right_col - x0].copy()
    if fix_shadow:
        a[0:6] = a[7]
        b[0:6] = b[7]
    xs = np.arange(140, w - 140)
    t = ((xs - 140) / (len(xs) - 1))[None, :, None]
    pan[rows, 140 : w - 140] = a[:, None, :] * (1 - t) + b[:, None, :] * t


band(slice(0, T), 250, 1100)
band(slice(B, h), 200, 1130, True)
# In the corner zones the shadow's six rows take the bevel's own colour from just below them.
pan[B : B + 6, L:R] = pan[B + 7, L:R][None, :, :]
PW = 1024
sc = PW / w
cz = 132  # the frame, bevel and corner, in px of the picture
metas.append(finish("lvl_panel", pan, r_pan, 0, "panel, nine-slice", [cz, cz, w - cz, h - cz], sc))

# ---------------------------------------------------------------------------------------
# Loose pieces on the panel's face: cut by colour from the face around them.


REF = 250  # a column of the picture with nothing on the panel's face or frame


def keyed(name, box, seed, note, thr=0.07):
    bx0, by0, bx1, by1 = box
    crop = SRC[by0:by1, bx0:bx1]
    h, w = crop.shape[:2]
    big = resize(crop, w * UP, h * UP)
    H, W = big.shape[:2]
    # What lies behind the piece, row by row (the face, and at the top the frame).
    bg = resize(np.repeat(SRC[by0:by1, REF][:, None, :], w, 1), w * UP, h * UP)
    diff = np.abs(big - bg).max(2)
    solid = diff > thr
    # The piece: everything joined to the seed points; its enclosed light areas belong to it.
    seen = np.zeros((H, W), bool)
    q = deque()
    for sx, sy in seed:
        px, py = (sx - bx0) * UP, (sy - by0) * UP
        if solid[py, px]:
            seen[py, px] = True
            q.append((py, px))
    while q:
        y, x = q.popleft()
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (1, -1), (-1, 1), (-1, -1)):
            yy, xx = y + dy, x + dx
            if 0 <= yy < H and 0 <= xx < W and solid[yy, xx] and not seen[yy, xx]:
                seen[yy, xx] = True
                q.append((yy, xx))
    # Outside: the background joined to the border without crossing the piece.
    out = np.zeros((H, W), bool)
    q = deque()
    for x in range(W):
        for y in (0, H - 1):
            if not seen[y, x]:
                out[y, x] = True
                q.append((y, x))
    for y in range(H):
        for x in (0, W - 1):
            if not seen[y, x] and not out[y, x]:
                out[y, x] = True
                q.append((y, x))
    while q:
        y, x = q.popleft()
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            yy, xx = y + dy, x + dx
            if 0 <= yy < H and 0 <= xx < W and not seen[yy, xx] and not out[yy, xx]:
                out[yy, xx] = True
                q.append((yy, xx))
    inside = ~out
    # A soft edge: the piece's rim pixels are a mix of its outline and the face.
    alpha = inside.astype(np.float32)
    rim = inside & (np.roll(out, 1, 0) | np.roll(out, -1, 0) | np.roll(out, 1, 1) | np.roll(out, -1, 1))
    alpha[rim] = np.clip((diff[rim] - 0.03) / 0.35, 0.15, 1)
    rgb = big.copy()
    a3 = alpha[:, :, None]
    un = np.clip((big - (1 - a3) * bg) / np.maximum(a3, 0.15), 0, 1)
    rgb[rim] = un[rim]
    ys, xs = np.where(inside)
    pad = 4
    ya, yb, xa, xb = max(ys.min() - pad, 0), min(ys.max() + pad + 1, H), max(xs.min() - pad, 0), min(xs.max() + pad + 1, W)
    img.save(f"{OUT}/{name}.png", np.concatenate([rgb, a3], 2)[ya:yb, xa:xb])
    meta = {"name": name, "width": int(xb - xa), "height": int(yb - ya), "note": note}
    print(meta)
    return meta


metas.append(keyed("lvl_hat", (336, 82, 480, 198), [(410, 150), (400, 120)], "chef hat by the title"))
metas.append(keyed("lvl_burst", (270, 104, 350, 196), [(300, 150), (305, 132), (305, 168)], "teal marks left of the title (mirrored for the right)"))

json.dump(metas, open(f"{OUT}/pieces.json", "w"), indent=1)
