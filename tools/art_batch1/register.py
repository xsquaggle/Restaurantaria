"""Finds the scale and shift that line each bake edit's folds up with its golden image.

usage: python -I register.py <source dir> <out json>
For each variant and state (melted, well, burnt) it searches scale k (about the canvas centre)
and shift t so that edit(c + (x - c - t) / k) best matches golden(x) on high-pass luminance
inside the disc (phase correlation at half resolution, then a local refinement at full
resolution). Prints the correlation before (identity) and after.
"""
import json
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np

import pngio

SRC, OUT = sys.argv[1], sys.argv[2]
N = 1254
C = N / 2


def lum(img):
    return img[..., :3].astype(np.float64) @ np.array([0.299, 0.587, 0.114])


def box(a, k):
    pad = np.pad(a, k, mode="edge")
    cs = np.pad(pad.cumsum(0).cumsum(1), ((1, 0), (1, 0)))
    n = 2 * k + 1
    return (cs[n:, n:] - cs[:-n, n:] - cs[n:, :-n] + cs[:-n, :-n]) / (n * n)


def highpass(l, k):
    return l - box(l, k)


def warp(l, k, tx, ty, n_out, scale_out):
    """Samples l (n x n) at c + (x - c - t) / k for the output grid (bilinear)."""
    n = l.shape[0]
    c = n / 2
    ii = (np.arange(n_out) + 0.5) * scale_out
    xs = c + (ii - c - tx) / k - 0.5
    ys = c + (ii - c - ty) / k - 0.5
    x0 = np.clip(np.floor(xs).astype(int), 0, n - 2)
    y0 = np.clip(np.floor(ys).astype(int), 0, n - 2)
    fx = np.clip(xs - x0, 0, 1)
    fy = np.clip(ys - y0, 0, 1)
    a = l[np.ix_(y0, x0)]
    b = l[np.ix_(y0, x0 + 1)]
    cc = l[np.ix_(y0 + 1, x0)]
    d = l[np.ix_(y0 + 1, x0 + 1)]
    fx = fx[None, :]
    fy = fy[:, None]
    return (a * (1 - fx) + b * fx) * (1 - fy) + (cc * (1 - fx) + d * fx) * fy


def corr(a, b, m):
    a, b = a[m], b[m]
    a = (a - a.mean()) / (a.std() + 1e-9)
    b = (b - b.mean()) / (b.std() + 1e-9)
    return float((a * b).mean())


H = N // 2
yy, xx = np.mgrid[0:H, 0:H]
rh = np.hypot(xx + 0.5 - H / 2, yy + 0.5 - H / 2) / (H / 2)
win = np.clip((0.82 - rh) / 0.12, 0, 1)  # soft disc window inside the cheese
mask_h = rh < 0.8
yyf, xxf = np.mgrid[0:N, 0:N]
mask_f = np.hypot(xxf + 0.5 - C, yyf + 0.5 - C) / C < 0.8

result = {}
for variant in ("even", "patchy", "heavy"):
    g_full = highpass(lum(pngio.read(os.path.join(SRC, "cheese_base_%s_golden.png" % variant))), 12)
    g = box(g_full, 1)[::2, ::2][:H, :H]
    G = np.fft.fft2(g * win)
    for state in ("melted", "well", "burnt"):
        e_full = highpass(lum(pngio.read(os.path.join(SRC, "cheese_base_%s_%s.png" % (variant, state)))), 12)
        before = corr(g_full, e_full, mask_f)
        best = None
        for k in np.arange(0.95, 1.035, 0.005):
            w = warp(e_full, k, 0, 0, H, 2.0)
            F = G * np.conj(np.fft.fft2(w * win))
            r = np.real(np.fft.ifft2(F / (np.abs(F) + 1e-9)))
            iy, ix = np.unravel_index(np.argmax(r), r.shape)
            dy = iy if iy < H / 2 else iy - H
            dx = ix if ix < H / 2 else ix - H
            peak = r[iy, ix]
            if best is None or peak > best[0]:
                best = (peak, k, dx * 2.0, dy * 2.0)
        _, k, tx, ty = best
        # local refinement at full resolution: k step 0.001, shift step 0.5 px
        cur = corr(g_full, warp(e_full, k, tx, ty, N, 1.0), mask_f)
        for step_k, step_t in ((0.002, 1.0), (0.001, 0.5), (0.0005, 0.25)):
            improved = True
            while improved:
                improved = False
                for dk, dtx, dty in ((step_k, 0, 0), (-step_k, 0, 0), (0, step_t, 0), (0, -step_t, 0), (0, 0, step_t), (0, 0, -step_t)):
                    c2 = corr(g_full, warp(e_full, k + dk, tx + dtx, ty + dty, N, 1.0), mask_f)
                    if c2 > cur + 1e-5:
                        cur, k, tx, ty = c2, k + dk, tx + dtx, ty + dty
                        improved = True
        name = "cheese_base_%s_%s" % (variant, state)
        result[name] = {"k": round(float(k), 5), "tx": round(float(tx), 2), "ty": round(float(ty), 2), "corr_before": round(before, 3), "corr_after": round(cur, 3)}
        print(name, result[name], flush=True)
json.dump(result, open(OUT, "w"), indent=1)
