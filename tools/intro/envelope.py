#!/usr/bin/env python3
"""Takes Astra's envelope pack (28 December 2026, six pictures) apart into what moves on its own in
the intro. Nothing is drawn: every part is her pixels, and the flap's shadow is the difference
between her closed envelope and her open one.

    python3 -I tools/intro/envelope.py PACK_FOLDER art/ui/intro

int_env_back   1024 x 1024  her open envelope: the lining, the flap standing up
int_env_front  1024 x 1024  its pocket alone, under the corners of the closed one
int_env_flap   1024 x 1024  the flap folded down, with its shadow on the pocket
int_seal       1024 x 1024  four cells: the whole seal, its left half, its right half (as they fit)
int_roll       1024 x 140   the rolled note, edge to edge
int_emblem     512 x 512    Pete's Pizzeria

Prints what IntroPlan.ENVELOPE needs. Clear pixels carry the colour of the nearest edge: black ones
draw a dark hairline once Roblox shrinks a picture.
"""
import os
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from split_letter import blur, spread  # noqa: E402

SIDE = 86  # the outline at the left is left of this, at the right as far from the other edge


def load(folder, name):
    return np.asarray(Image.open(os.path.join(folder, name)).convert("RGBA")).astype(np.float32)


def save(rgb, alpha, folder, name):
    solid = alpha > 200
    out = np.dstack([np.where((alpha > 8)[..., None], rgb, spread(rgb, solid)), alpha])
    Image.fromarray(out.clip(0, 255).round().astype(np.uint8), "RGBA").save(os.path.join(folder, name))


def bounds(alpha):
    ys, xs = np.where(alpha > 8)
    return int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1


def even(line, r=4):
    """A line's height per column, without its odd pixels."""
    p = np.pad(line, r, mode="edge")
    return np.median(np.stack([p[i:i + len(line)] for i in range(2 * r + 1)]), 0)


def shrunk(rgba, size):
    """Scaled with its colour weighed by its alpha: no dark or pale rim."""
    a = rgba[..., 3:] / 255
    parts = [np.asarray(Image.fromarray(c).resize(size, Image.LANCZOS)) for c in np.moveaxis(np.dstack([rgba[..., :3] * a, a]), 2, 0)]
    alpha = parts[3].clip(0, 1)
    return np.dstack([np.stack(parts[:3], 2) / np.maximum(alpha, 1e-3)[..., None], alpha * 255]).clip(0, 255)


def envelope(pack, folder):
    shut, wide = load(pack, "01-Envelope-Closed.png"), load(pack, "02-Envelope-Open.png")
    n = shut.shape[0]
    yy, xx = np.mgrid[:n, :n].astype(np.float32)
    left, top, right, bottom = bounds(shut[..., 3])
    inner = slice(SIDE, left + right - SIDE)

    # The pocket's upper edge on the open one: the lowest pixel of the lining in each column.
    lip = np.full(n, 430.0)
    lining = (wide[..., 0] < 215) | (wide[..., 1] < 150)
    lining[:431] = True
    lining[700:] = False
    lip[inner] = even(n - 1 - np.argmax(lining[::-1, inner], 0).astype(np.float32)) + 1
    pocket = np.clip(yy - lip[None, :] + 0.5, 0, 1)
    front = np.minimum(wide[..., 3], shut[..., 3]) * pocket
    save(wide[..., :3], front, folder, "int_env_front.png")
    save(wide[..., :3], wide[..., 3], folder, "int_env_back.png")

    # The flap folded down: all of the closed one above its lower edge (its darkest line), and
    # below that what it takes off the light of the pocket.
    edge = np.zeros(n)
    dark = shut[..., :3].sum(2)
    a, b = SIDE + 14, left + right - SIDE - 14
    edge[a:b] = even(440 + np.argmin(dark[440:830, a:b], 0).astype(np.float32))
    for i in range(1, a - left + 1):  # round its corners, where the outline is darker than the edge
        up = 0.72 * i + 0.032 * i * i
        edge[a - i], edge[b - 1 + i] = edge[a] - up, edge[b - 1] - up
    under, over = wide[..., :3], shut[..., :3]
    flap = yy <= edge[None, :]
    below = ~flap & (wide[..., 3] > 250) & (xx >= left + 11) & (xx < right - 11)
    took = np.where(below, (1 - over / np.maximum(under, 1)).max(2) * 1.12, 0).clip(0, 1)
    took = np.where(below, np.maximum(took, blur(took, 1, 1)), 0) * np.clip((edge[None, :] + 96 - yy) / 40, 0, 1)
    took = np.where(took < 0.02, 0, took)
    shade = under - (under - over) / np.maximum(took, 0.02)[..., None]
    alpha = np.where(flap, shut[..., 3], took * 255)
    rgb = np.where(flap[..., None], over, shade.clip(0, 255))
    rgb = np.where((alpha > 5)[..., None], rgb, spread(rgb, (alpha > 40)))
    Image.fromarray(np.dstack([rgb, alpha]).clip(0, 255).round().astype(np.uint8), "RGBA").save(os.path.join(folder, "int_env_flap.png"))
    print("body", (left, top, right, bottom), "lip", lip[n // 2], "flap", edge[n // 2])


def seal(pack, folder):
    art, place = load(pack, "03-Wax-Seal-Whole-and-Broken.png"), load(pack, "06-Wax-Seal-Overlay.png")
    tall, wide = art.shape[:2]
    half = wide // 2
    whole = bounds(art[:, :half, 3])
    both = bounds(art[:, half:, 3])
    gap = np.where(art[:, half:, 3].max(0) <= 8)[0]
    gap = gap[(gap > both[0]) & (gap < both[2])]
    if len(gap):
        cut = np.full(tall, half + int(gap.mean()))
    else:  # their teeth reach past each other: apart where each row is clear
        cut = np.zeros(tall, int)
        for y in range(tall):
            row = np.where(art[y, half:, 3] <= 8)[0]
            row = row[(row > both[0] + 150) & (row < both[2] - 150)]
            cut[y] = half + (int(row.mean()) if len(row) else (both[0] + both[2]) // 2)
    xx = np.repeat(np.arange(wide)[None, :], tall, 0)
    size = max(whole[2] - whole[0], whole[3] - whole[1])
    side = int(round(size * 512 / 468))  # clear room round it: neighbours never bleed in
    cx, cy = (whole[0] + whole[2]) / 2, (whole[1] + whole[3]) / 2
    sheet = np.zeros((1024, 1024, 4), np.float32)

    def cell(where, x, y, at):
        rgba = art * np.dstack([np.ones((tall, wide, 3)), where])
        x0, y0 = int(round(x - side / 2)), int(round(y - side / 2))
        room = np.zeros((side, side, 4), np.float32)
        a, b = max(0, x0), max(0, y0)
        c = rgba[b:y0 + side, a:x0 + side]
        room[b - y0:b - y0 + c.shape[0], a - x0:a - x0 + c.shape[1]] = c
        sheet[at[1]:at[1] + 512, at[0]:at[0] + 512] = shrunk(room, (512, 512))

    cell(xx < half, cx, cy, (0, 0))
    # Each half with its outer edge where the whole one has it: at rest they fit.
    middle = (both[1] + both[3]) / 2
    cell((xx >= half) & (xx < cut[:, None]), half + both[0] + (cx - whole[0]), middle, (512, 0))
    cell(xx >= cut[:, None], half + both[2] - (whole[2] - cx), middle, (0, 512))
    save(sheet[..., :3], sheet[..., 3], folder, "int_seal.png")
    x0, y0, x1, y1 = bounds(place[..., 3])
    print("seal", ((x0 + x1) / 2, (y0 + y1) / 2), "cell px", round((x1 - x0) * side / (whole[2] - whole[0])), "whole", whole, "halves", both)


def main(pack, folder):
    envelope(pack, folder)
    seal(pack, folder)
    art = load(pack, "04-Letter-Roll.png")
    x0, y0, x1, y1 = bounds(art[..., 3])
    out = shrunk(art[y0:y1, x0:x1], (1024, 140))
    save(out[..., :3], out[..., 3], folder, "int_roll.png")
    print("roll", (x1 - x0, y1 - y0))
    art = load(pack, "05-Petes-Emblem.png")
    x0, y0, x1, y1 = bounds(art[..., 3])
    side = int(round(max(x1 - x0, y1 - y0) * 512 / 500))
    room = np.zeros((side, side, 4), np.float32)
    a, b = (side - (x1 - x0)) // 2, (side - (y1 - y0)) // 2
    room[b:b + y1 - y0, a:a + x1 - x0] = art[y0:y1, x0:x1]
    out = shrunk(room, (512, 512))
    save(out[..., :3], out[..., 3], folder, "int_emblem.png")
    print("emblem", (x1 - x0, y1 - y0))


if __name__ == "__main__":
    main(*sys.argv[1:3])
