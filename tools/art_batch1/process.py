"""Batch 1 export: crop, register, alpha cleanup and resize only. No pixel is painted or generated.

usage: python -I process.py <source dir> <export dir>
Writes the runtime PNGs and export.json (what was done to each image, with measurements).
"""
import json
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np

import pngio

SRC, OUT = sys.argv[1], sys.argv[2]
REG = json.load(open(sys.argv[3])) if len(sys.argv) > 3 else {}
os.makedirs(OUT, exist_ok=True)
report = {}


def lanczos(x, a=3):
    x = np.asarray(x, np.float64)
    out = np.sinc(x) * np.sinc(x / a)
    out[np.abs(x) >= a] = 0
    return out


def matrix(n_in, n_out, src_of, f):
    """Rows: output pixels; src_of(i) is the source coordinate (continuous, pixel j covers
    [j, j + 1)) of output pixel i's centre; f is the output density per source pixel."""
    f = min(f, 1.0)
    W = np.zeros((n_out, n_in))
    support = 3.0 / f
    for i in range(n_out):
        c = src_of(i)
        j0 = max(0, int(math.floor(c - support)))
        j1 = min(n_in, int(math.ceil(c + support)) + 1)
        if j1 <= j0:
            continue
        js = np.arange(j0, j1)
        w = lanczos((js + 0.5 - c) * f)
        s = w.sum()
        if abs(s) > 1e-9:
            W[i, j0:j1] = w / s
    return W


def resample(img, out_w, out_h, src_x, src_y, fx, fy):
    a = img[..., 3:4].astype(np.float64) / 255.0
    p = np.concatenate([img[..., :3].astype(np.float64) / 255.0 * a, a], axis=2)
    Wx = matrix(img.shape[1], out_w, src_x, fx)
    Wy = matrix(img.shape[0], out_h, src_y, fy)
    out = np.empty((out_h, out_w, 4))
    for c in range(4):
        out[..., c] = Wy @ p[..., c] @ Wx.T
    out = np.clip(out, 0, 1)
    alpha = out[..., 3:4]
    rgb = np.where(alpha > 1e-6, out[..., :3] / np.maximum(alpha, 1e-6), 0)
    res = np.concatenate([np.clip(rgb, 0, 1), alpha], axis=2)
    return np.round(res * 255).astype(np.uint8)


def dilate(m, r=1):
    out = m.copy()
    for _ in range(r):
        o = out.copy()
        o[1:, :] |= out[:-1, :]
        o[:-1, :] |= out[1:, :]
        o[:, 1:] |= out[:, :-1]
        o[:, :-1] |= out[:, 1:]
        o[1:, 1:] |= out[:-1, :-1]
        o[:-1, :-1] |= out[1:, 1:]
        o[1:, :-1] |= out[:-1, 1:]
        o[:-1, 1:] |= out[1:, :-1]
        out = o
    return out


def reconstruct(seed, mask):
    cur = seed & mask
    while True:
        nxt = dilate(cur, 4) & mask
        if (nxt == cur).all():
            return cur
        cur = nxt


def main_component(alpha, thresh=64):
    """The disc: the connected part of alpha > thresh that holds the canvas centre, holes filled."""
    m = alpha > thresh
    h, w = m.shape
    seed = np.zeros_like(m)
    seed[h // 2 - 4:h // 2 + 4, w // 2 - 4:w // 2 + 4] = True
    body = reconstruct(seed, m)
    border = np.zeros_like(m)
    border[0, :] = border[-1, :] = border[:, 0] = border[:, -1] = True
    outside = reconstruct(border & ~body, ~body)
    return ~outside


def disc_of(img):
    m = img[..., 3] > 127
    ys, xs = np.nonzero(m)
    return xs.mean() + 0.5, ys.mean() + 0.5, math.sqrt(m.sum() / math.pi)


def highpass_lum(img, mask):
    lum = img[..., :3].astype(np.float64) @ np.array([0.299, 0.587, 0.114])
    # box blur 15 px via cumulative sums
    k = 15
    pad = np.pad(lum, k, mode="edge")
    cs = np.pad(pad.cumsum(0).cumsum(1), ((1, 0), (1, 0)))
    n = 2 * k + 1
    blur = (cs[n:, n:] - cs[:-n, n:] - cs[n:, :-n] + cs[:-n, :-n]) / (n * n)
    hp = lum - blur
    sel = hp[mask]
    return (hp - sel.mean()) / (sel.std() + 1e-9)


# ---------------------------------------------------------------- cheese bases
OUT_PX = 1024
SRC_PX = 1254
HALF_IN, HALF_OUT = SRC_PX / 2, OUT_PX / 2
yy, xx = np.mgrid[0:OUT_PX, 0:OUT_PX]
rad_out = np.hypot(xx + 0.5 - HALF_OUT, yy + 0.5 - HALF_OUT) / HALF_OUT


def export_base(variant, state, golden_disc):
    name = "cheese_base_%s_%s" % (variant, state)
    img = pngio.read(os.path.join(SRC, name + ".png"))
    cxG, cyG, rG = golden_disc
    cx, cy, r = disc_of(img)
    # Fold registration (register.py): the edit's content at c + (X - c - t) / k lines up with
    # the golden's at X. The golden itself is re-centred on its disc.
    reg = REG.get(name, {"k": 1.0, "tx": 0.0, "ty": 0.0})
    k, tx, ty = reg["k"], reg["tx"], reg["ty"]
    register = name in REG
    scale = HALF_IN / HALF_OUT  # source px per output px for the golden
    C0 = SRC_PX / 2

    def src_x(i):
        return C0 + (cxG + (i + 0.5 - HALF_OUT) * scale - C0 - tx) / k

    def src_y(i):
        return C0 + (cyG + (i + 0.5 - HALF_OUT) * scale - C0 - ty) / k

    out = resample(img, OUT_PX, OUT_PX, src_x, src_y, k / scale, k / scale)
    a = out[..., 3].astype(np.float64)
    inner = rad_out < 0.85
    interior = a[inner]
    level = float(np.percentile(interior, 50))
    # Alpha cleanup: the generator's "opaque" is about 252; lift the interior to 255 (the ramp
    # at the disc's own edge scales with it), then clear everything outside the disc.
    a = np.clip(a * 255.0 / level, 0, 255)
    body = main_component(a)
    disc = dilate(body, 1)
    cleared = int(((a > 0) & ~disc).sum())
    a[~disc] = 0
    # Fully opaque inside the disc (4 px in from its outline); the outline's ramp is kept.
    core = ~dilate(~body, 4)
    a[core] = 255
    out[..., 3] = np.round(a).astype(np.uint8)
    out[..., :3][~disc] = 0
    pngio.write(os.path.join(OUT, name + ".png"), out)
    ocx, ocy, orad = disc_of(out)
    info = {
        "registered": register,
        "fold_registration": reg,
        "source_disc": [round(cx, 1), round(cy, 1), round(r, 1)],
        "out_disc_centre_off": [round((ocx - HALF_OUT) / HALF_OUT, 4), round((ocy - HALF_OUT) / HALF_OUT, 4)],
        "out_disc_radius": round(orad / HALF_OUT, 4),
        "interior_alpha_median_before": level,
        "interior_min_alpha_after_r085": int(out[..., 3][inner].min()),
        "fringe_pixels_cleared": cleared,
    }
    return name, out, info


bases = {}
for variant in ("even", "patchy", "heavy"):
    gimg = pngio.read(os.path.join(SRC, "cheese_base_%s_golden.png" % variant))
    gd = disc_of(gimg)
    for state in ("golden", "melted", "well", "burnt"):
        name, out, info = export_base(variant, state, gd)
        bases[(variant, state)] = out
        report[name] = info
        print(name, info, flush=True)

# Fold alignment check: high-pass luminance correlation of each state against its golden export
# inside radius 0.8, at the registered place and with the output shifted by up to 6 px.
mask = rad_out < 0.8
for variant in ("even", "patchy", "heavy"):
    g = highpass_lum(bases[(variant, "golden")], mask)[mask]
    for state in ("melted", "well", "burnt"):
        e = highpass_lum(bases[(variant, state)], mask)
        best = (-2, 0, 0)
        for dy in range(-6, 7):
            for dx in range(-6, 7):
                c = float((np.roll(np.roll(e, dy, 0), dx, 1)[mask] * g).mean())
                if c > best[0]:
                    best = (c, dx, dy)
        c0 = float((e[mask] * g).mean())
        name = "cheese_base_%s_%s" % (variant, state)
        report[name]["fold_corr_at_place"] = round(c0, 3)
        report[name]["fold_corr_best"] = [round(best[0], 3), best[1], best[2]]
        print(name, "corr", round(c0, 3), "best", best, flush=True)


# ---------------------------------------------------------------- sheets
def groups(alpha, n, thresh):
    cols = (alpha > thresh).sum(axis=0)
    on = cols > 0
    runs = []
    x = 0
    W = len(on)
    while x < W:
        if on[x]:
            x0 = x
            while x < W and on[x]:
                x += 1
            runs.append([x0, x])
        else:
            x += 1
    # merge runs separated by small gaps (crumbs) until n remain
    while len(runs) > n:
        gaps = [runs[i + 1][0] - runs[i][1] for i in range(len(runs) - 1)]
        i = int(np.argmin(gaps))
        runs[i] = [runs[i][0], runs[i + 1][1]]
        del runs[i + 1]
    return runs


def crop_stamp(img, x0, x1, out_px, share, mode):
    a = img[..., 3].astype(np.float64)
    sub = np.zeros_like(a)
    sub[:, x0:x1] = a[:, x0:x1]
    ys, xs = np.nonzero(sub > 64)
    if mode == "radius":
        wts = sub[ys, xs]
        cx, cy = (xs * wts).sum() / wts.sum() + 0.5, (ys * wts).sum() / wts.sum() + 0.5
        d = np.hypot(xs + 0.5 - cx, ys + 0.5 - cy)
        extent = float(np.percentile(d, 99.7))
        half = extent / share
        bw = bh = None
    else:
        bx0, bx1, by0, by1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
        cx, cy = (bx0 + bx1) / 2, (by0 + by1) / 2
        bw, bh = bx1 - bx0, by1 - by0
        half = max(bw, bh) / 2 / share
    s = 2 * half / out_px
    only = img.copy()
    only[:, :x0, 3] = 0
    only[:, x1:, 3] = 0
    out = resample(only, out_px, out_px, lambda i: cx - half + (i + 0.5) * s, lambda i: cy - half + (i + 0.5) * s, 1 / s, 1 / s)
    info = {"source_centre": [round(cx, 1), round(cy, 1)], "canvas_source_px": round(2 * half, 1)}
    if bw is not None:
        info["alpha_width_share"] = round(bw / (2 * half), 4)
        info["alpha_height_share"] = round(bh / (2 * half), 4)
    return out, info


# Raw pinches: sheet a's haze is cleared first (alpha kept only on and right beside the opaque
# shreds), sheet b is clean. Footprint convention of food_cheese_raw: the pinch reaches 0.95 of
# the canvas half width (MakeLayers CHEESE_SHARE).
n = 0
for sheet in ("a", "b"):
    img = pngio.read(os.path.join(SRC, "cheese_raw_pinch_sheet_%s.png" % sheet))
    if sheet == "a":
        a = img[..., 3]
        core = a >= 200
        keep = dilate(core, 2)
        before = int((a > 0).sum())
        img[..., 3] = np.where(keep, a, 0)
        report["cheese_raw_pinch_sheet_a_haze"] = {"alpha_pixels_before": before, "after": int((img[..., 3] > 0).sum())}
    for x0, x1 in groups(img[..., 3], 3, 64):
        n += 1
        out, info = crop_stamp(img, x0, x1, 256, 0.95, "radius")
        name = "cheese_raw_pinch_%d" % n
        pngio.write(os.path.join(OUT, name + ".png"), out)
        info["sheet"] = sheet
        report[name] = info
        print(name, info, flush=True)

# Pile stamps (small, medium, wide): canvas side = the heap's larger extent / 0.95.
img = pngio.read(os.path.join(SRC, "cheese_pile_stamps_sheet.png"))
for k, (x0, x1) in enumerate(groups(img[..., 3], 3, 64)):
    out, info = crop_stamp(img, x0, x1, 256, 0.95, "box")
    name = "cheese_pile_%s" % ("small", "medium", "wide")[k]
    pngio.write(os.path.join(OUT, name + ".png"), out)
    report[name] = info
    print(name, info, flush=True)

# Sauce pours: canvas side = the puddle's larger extent / 0.88 (the dollop's width share).
img = pngio.read(os.path.join(SRC, "sauce_pour_blob_sheet.png"))
for k, (x0, x1) in enumerate(groups(img[..., 3], 3, 64)):
    out, info = crop_stamp(img, x0, x1, 256, 0.88, "box")
    name = "sauce_pour_%d" % (k + 1)
    pngio.write(os.path.join(OUT, name + ".png"), out)
    report[name] = info
    print(name, info, flush=True)

# Thick sauce materials: full bleed, opaque; resized only.
for state in ("raw", "cooked"):
    img = pngio.read(os.path.join(SRC, "sauce_material_thick_%s.png" % state))
    s = SRC_PX / OUT_PX
    out = resample(img, OUT_PX, OUT_PX, lambda i: (i + 0.5) * s, lambda i: (i + 0.5) * s, 1 / s, 1 / s)
    out[..., 3] = 255
    name = "sauce_material_thick_%s" % state
    pngio.write(os.path.join(OUT, name + ".png"), out, alpha=False)
    rgb = out[..., :3].reshape(-1, 3).astype(np.float64)
    report[name] = {"mean_rgb": [round(v) for v in rgb.mean(axis=0)]}
    print(name, report[name], flush=True)

# Soft edge strip: crop to the strip (top rows to just below its edge), resized to 1024 wide.
img = pngio.read(os.path.join(SRC, "sauce_soft_edge_strip.png"))
rows = np.nonzero((img[..., 3] > 8).any(axis=1))[0]
bottom = int(rows.max()) + 1 + 4
crop = img[:bottom]
s = SRC_PX / OUT_PX
out_h = int(round(bottom / s))
out = resample(crop, OUT_PX, out_h, lambda i: (i + 0.5) * s, lambda i: (i + 0.5) * s, 1 / s, 1 / s)
pngio.write(os.path.join(OUT, "sauce_edge_strip.png"), out)
report["sauce_edge_strip"] = {"source_rows": [0, bottom], "out_size": [OUT_PX, out_h]}
print("sauce_edge_strip", report["sauce_edge_strip"], flush=True)

json.dump(report, open(os.path.join(OUT, "export.json"), "w"), indent=1)
print("done", len(report))
