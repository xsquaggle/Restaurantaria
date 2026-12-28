#!/usr/bin/env python3
"""Takes Astra's letter (AR-62, one 1024 x 768 picture) apart into what moves on its own in the
intro: the blank sheet with its flour and curl, the key with its ribbon, and Pete's signature.
Nothing is drawn: the key and the signature are her pixels, cut out; the paper under them is filled
from her own paper (its colour at each distance from the burnt rim, and its grain).

    python3 -I tools/intro/split_letter.py PETE_HANDOVER_01.png art/ui/intro

Writes int_letter_sheet.png (1024 x 768), int_key.png, int_signature.png and prints where the last
two lie on the sheet (IntroPlan.PARTS). Clear pixels carry the colour of the nearest edge: black
ones draw a dark hairline once Roblox shrinks a picture.
"""
import sys

import numpy as np
from PIL import Image, ImageFilter

KEY = (8, 20, 280, 252)  # where to look for each, on the sheet
SIGN = (784, 588, 1006, 744)


def box(x, r, axis):
    x = np.moveaxis(x, axis, 0)
    c = np.cumsum(np.concatenate([np.repeat(x[:1], r + 1, 0), x, np.repeat(x[-1:], r, 0)]), 0, dtype=np.float64)
    return np.moveaxis(((c[2 * r + 1:] - c[:-2 * r - 1]) / (2 * r + 1)).astype(np.float32), 0, axis)


def blur(x, r, times=3):
    for _ in range(times):
        x = box(box(x, r, 0), r, 1)
    return x


def grow(m, r):
    return np.asarray(Image.fromarray(m.astype(np.uint8) * 255).filter(ImageFilter.MaxFilter(2 * r + 1))) > 127


def shrink(m, r):
    return np.asarray(Image.fromarray(m.astype(np.uint8) * 255).filter(ImageFilter.MinFilter(2 * r + 1))) > 127


def spread(img, known, relax=0):
    """Fills what is not known from what is, smoothly: averages up a pyramid, then evened out."""
    w = known.astype(np.float32)
    levels = [(img * w[..., None], w)]
    while min(levels[-1][1].shape) > 2:
        c, w = levels[-1]
        c = np.pad(c, ((0, c.shape[0] % 2), (0, c.shape[1] % 2), (0, 0)))
        w = np.pad(w, ((0, w.shape[0] % 2), (0, w.shape[1] % 2)))
        c2 = c[::2, ::2] + c[1::2, ::2] + c[::2, 1::2] + c[1::2, 1::2]
        w2 = w[::2, ::2] + w[1::2, ::2] + w[::2, 1::2] + w[1::2, 1::2]
        k = np.minimum(w2, 1) / np.maximum(w2, 1e-6)
        levels.append((c2 * k[..., None], np.minimum(w2, 1)))
    c, w = levels[-1]
    est = c / np.maximum(w[..., None], 1e-6)
    for c, w in levels[-2::-1]:
        size = (c.shape[1], c.shape[0])
        up = np.stack([np.asarray(Image.fromarray(est[..., i]).resize(size, Image.BILINEAR)) for i in range(3)], 2)
        est = c + (1 - w[..., None]) * up
    out = np.where(known[..., None], img, est).astype(np.float32)
    hole = ~known[1:-1, 1:-1, None]
    for _ in range(relax):
        even = (out[:-2, 1:-1] + out[2:, 1:-1] + out[1:-1, :-2] + out[1:-1, 2:]) / 4
        out[1:-1, 1:-1] = np.where(hole, even, out[1:-1, 1:-1])
    return out


def pieces(m):
    lab, sizes = np.zeros(m.shape, int), [0]
    for y, x in zip(*np.where(m)):
        if lab[y, x]:
            continue
        stack, n = [(y, x)], len(sizes)
        lab[y, x] = n
        count = 0
        while stack:
            p, q = stack.pop()
            count += 1
            for u, v in ((p + 1, q), (p - 1, q), (p, q + 1), (p, q - 1)):
                if 0 <= u < m.shape[0] and 0 <= v < m.shape[1] and m[u, v] and not lab[u, v]:
                    lab[u, v] = n
                    stack.append((u, v))
        sizes.append(count)
    return lab, sizes


def is_key(c):
    r, g, b = c[..., 0], c[..., 1], c[..., 2]
    # Gold and red hold hardly any blue; the paper and the shadow on it do. The bead is green.
    m = (b < 0.35 * r) | (r - g > 84) | (g > r + 6)
    lab, sizes = pieces(m)
    m = lab == int(np.argmax(sizes))
    lab, sizes = pieces(~m)  # its highlights are pale: closed again, all but the hole in its bow
    for i, n in enumerate(sizes):
        if i and n < 700:
            m = m | (lab == i)
    return m


def cut(rgb, at, mask):
    """The masked thing with a soft edge one px wide, in its own colours."""
    x0, y0, x1, y1 = at
    c = rgb[y0:y1, x0:x1]
    edge = np.clip((blur(mask.astype(np.float32), 1, 2) - 0.42) * 1.9 + 0.2, 0, 1)
    sure = shrink(mask, 1)
    ys, xs = np.where(edge > 0)
    a, b, d, e = max(0, xs.min() - 2), max(0, ys.min() - 2), xs.max() + 3, ys.max() + 3
    colour = np.where(sure[..., None], c, spread(c, sure))
    out = np.dstack([colour, edge * 255])[b:e, a:d]
    return Image.fromarray(out.clip(0, 255).round().astype(np.uint8), "RGBA"), (int(x0 + a), int(y0 + b))


def main(source, folder):
    art = np.asarray(Image.open(source).convert("RGBA")).astype(np.float32)
    rgb, alpha = art[..., :3], art[..., 3]
    tall, wide = alpha.shape
    solid = alpha > 250
    paper = spread(rgb, solid)
    yy, xx = np.mgrid[:tall, :wide]

    def inside(at):
        return (xx >= at[0]) & (xx < at[2]) & (yy >= at[1]) & (yy < at[3])

    # How far every pixel is from the sheet's edge, and the paper's colour at that distance.
    depth, left = np.zeros((tall, wide), np.int32), solid.copy()
    for k in range(1, 100):
        depth[left] = k
        left = shrink(left, 1)
    off = np.abs(paper - np.array([253, 234, 196])).sum(2) > 70
    key = grow(inside((14, 28, 272, 244)) & off & (depth > 7), 15) & inside((14, 28, 272, 244)) & (depth > 4)
    red = (rgb[..., 0] - rgb[..., 1] > 70) & (rgb.mean(2) < 205)
    sign = grow(inside((785, 590, 1005, 742)) & red & (depth > 16), 6)
    hole = key | sign
    clean = ~hole & solid & (yy > 240) & (yy < 560)
    rim = np.array([np.median(paper[clean & (depth == max(1, k))], 0) for k in range(100)], np.float32)
    model = blur(rim[depth], 1)
    fill = paper.copy()
    grain = paper - blur(paper, 6)
    for (x0, y0, x1, y1), (gx, gy) in ((KEY, (330, 300)), (SIGN, (560, 380))):
        x0, y0, x1, y1 = x0 - 8, y0 - 12, min(wide, x1 + 14), min(tall, y1 + 14)
        s = np.s_[max(0, y0):y1, max(0, x0):x1]
        rest = spread((paper - model)[s], ~hole[s], 700)
        h, w = rest.shape[:2]
        fill[s] = model[s] + rest + grain[gy:gy + h, gx:gx + w]
    blank = np.where(hole[..., None], fill, np.where(alpha[..., None] > 8, rgb, paper))
    Image.fromarray(np.dstack([blank, alpha]).clip(0, 255).round().astype(np.uint8), "RGBA").save(folder + "/int_letter_sheet.png")

    x0, y0, x1, y1 = KEY
    picture, at = cut(rgb, KEY, is_key(rgb[y0:y1, x0:x1]) & key[y0:y1, x0:x1])
    picture.save(folder + "/int_key.png")
    print("key", at, picture.size)
    x0, y0, x1, y1 = SIGN
    picture, at = cut(rgb, SIGN, (rgb[..., 0] - rgb[..., 1] > 88)[y0:y1, x0:x1])
    picture.save(folder + "/int_signature.png")
    print("signature", at, picture.size)


if __name__ == "__main__":
    main(*sys.argv[1:3])
