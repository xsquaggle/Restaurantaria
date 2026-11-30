#!/usr/bin/env python3
"""Cheese comparison (Astra 2026-11-30): one finished-base image on the baked crust at about
120 px, once as the full disc and once through the game's finished-base mask, side by side.

QA sheet only, never shipped. Everything drawn comes from supplied art: the crust (Astra's
food_crust_regular) and the finished-base image Lawson generates; the mask is the game's own
data (export_mask.luau), used only as transparency. No stand-in art is drawn.

Usage (Python 3 with Pillow):
  python3 -I tests/offline/run.py tools/cheese_compare/export_mask.luau > mask.txt
  python3 -I tools/cheese_compare/compose.py CRUST.png BASE.png mask.txt OUT_DIR [--size 120]
      [--sauce SAUCE_MATERIAL.png]

--sauce (optional, e.g. Astra's sauce_material_cooked_v2.png, a map over the dough-local square
-1..1) lays sauce under the cheese out to the edible edge (0.84), so the gaps the mask leaves
show sauce as in the game. An approximation: the game draws sauce from its own field.

Writes OUT_DIR/cheese_compare_<case>_<size>px.png (true size: full disc left, masked right)
and the same enlarged 4x with nearest-neighbour pixels (..._x4.png) for reading.

Geometry: dough-local units as in the game. The crust's opaque bounding box is the dough's
outer edge (radius 0.95, MakeLayers DOUGH_BODY share 0.949). The base image's opaque bounding
box (or the whole image if it has no transparency) is fitted to the same edge: the finished base
reaches the dough's edge, where the cheese stops. The mask is CheeseMap.look(map).base, inside
where >= 0, read bilinearly between nodes with a one-pixel soft edge. The game's drawing may be
mirrored top to bottom against this sheet; the comparison is about the look, not placement.
"""

import argparse
import pathlib

from PIL import Image

DOUGH = 0.95
WORK = 8  # render at this many times the output size, then downsample (like the engine)


def read_masks(path):
    masks = {}
    lines = pathlib.Path(path).read_text(encoding="utf-8").splitlines()
    i = 0
    while i < len(lines):
        parts = lines[i].split()
        if parts and parts[0] == "MASK":
            name, side, step = parts[1], int(parts[2]), float(parts[3])
            rows = [[float(v) for v in lines[i + 1 + k].split()] for k in range(side)]
            masks[name] = (side, step, rows)
            i += side + 1
        i += 1
    if not masks:
        raise SystemExit("no MASK block found in " + str(path))
    return masks


def opaque_box(im):
    if im.mode == "RGBA":
        box = im.split()[3].point(lambda a: 255 if a >= 128 else 0).getbbox()
        if box:
            return box
    return (0, 0, im.width, im.height)


def fit_disc(im, px, radius_px):
    """The image scaled so its opaque box spans the dough edge, on a px x px canvas."""
    im = im.convert("RGBA")
    x0, y0, x1, y1 = opaque_box(im)
    scale = 2 * radius_px / max(x1 - x0, y1 - y0)
    w, h = round(im.width * scale), round(im.height * scale)
    big = im.resize((w, h), Image.LANCZOS)
    cx, cy = (x0 + x1) / 2 * scale, (y0 + y1) / 2 * scale
    out = Image.new("RGBA", (px, px), (0, 0, 0, 0))
    out.alpha_composite(big, (round(px / 2 - cx), round(px / 2 - cy)))
    return out


def field_alpha(px, unit, side, step, rows, soft):
    """Alpha from a node field (rows top first), inside where >= 0, soft over `soft` units."""
    g = (side - 1) // 2
    data = bytearray(px * px)
    for y in range(px):
        v = (px / 2 - (y + 0.5)) / unit  # dough-local, y up
        fy = g - v / step  # row index (top first)
        for x in range(px):
            u = ((x + 0.5) - px / 2) / unit
            fx = u / step + g
            if not (0 <= fx < side - 1 and 0 <= fy < side - 1):
                continue
            ix, iy = int(fx), int(fy)
            tx, ty = fx - ix, fy - iy
            a = rows[iy][ix] * (1 - tx) + rows[iy][ix + 1] * tx
            b = rows[iy + 1][ix] * (1 - tx) + rows[iy + 1][ix + 1] * tx
            f = a * (1 - ty) + b * ty
            data[y * px + x] = max(0, min(255, round((f / soft + 0.5) * 255)))
    return Image.frombytes("L", (px, px), bytes(data))


def disc_alpha(px, radius_px, soft_px):
    data = bytearray(px * px)
    c = px / 2
    for y in range(px):
        for x in range(px):
            r = ((x + 0.5 - c) ** 2 + (y + 0.5 - c) ** 2) ** 0.5
            data[y * px + x] = max(0, min(255, round(((radius_px - r) / soft_px + 0.5) * 255)))
    return Image.frombytes("L", (px, px), bytes(data))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("crust")
    ap.add_argument("base")
    ap.add_argument("mask")
    ap.add_argument("out_dir")
    ap.add_argument("--size", type=int, default=120)
    ap.add_argument("--sauce")
    args = ap.parse_args()

    size = args.size
    px = size * WORK
    radius_px = px / 2  # the crust's opaque box spans the output width
    unit = radius_px / DOUGH  # pixels per dough-local unit
    crust = fit_disc(Image.open(args.crust), px, radius_px)
    base = fit_disc(Image.open(args.base), px, radius_px)
    if args.sauce:
        sauce = Image.open(args.sauce).convert("RGBA").resize((round(2 * unit), round(2 * unit)), Image.LANCZOS)
        layer = Image.new("RGBA", (px, px), (0, 0, 0, 0))
        layer.alpha_composite(sauce, (round(px / 2 - unit), round(px / 2 - unit)))
        layer.putalpha(Image.composite(layer.split()[3], Image.new("L", (px, px), 0), disc_alpha(px, 0.84 * unit, WORK)))
        crust.alpha_composite(layer)
    out_dir = pathlib.Path(args.out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)

    full = crust.copy()
    full_base = base.copy()
    full_base.putalpha(Image.composite(base.split()[3], Image.new("L", (px, px), 0), disc_alpha(px, radius_px, WORK)))
    full.alpha_composite(full_base)

    for name, (side, step, rows) in read_masks(args.mask).items():
        masked = crust.copy()
        m = field_alpha(px, unit, side, step, rows, WORK / unit)
        mb = base.copy()
        mb.putalpha(Image.composite(base.split()[3], Image.new("L", (px, px), 0), m))
        masked.alpha_composite(mb)
        sheet = Image.new("RGBA", (2 * size + 8, size), (0, 0, 0, 0))
        sheet.alpha_composite(full.resize((size, size), Image.LANCZOS), (0, 0))
        sheet.alpha_composite(masked.resize((size, size), Image.LANCZOS), (size + 8, 0))
        true_path = out_dir / f"cheese_compare_{name}_{size}px.png"
        sheet.save(true_path)
        sheet.resize((sheet.width * 4, sheet.height * 4), Image.NEAREST).save(out_dir / f"cheese_compare_{name}_{size}px_x4.png")
        print(true_path)


if __name__ == "__main__":
    main()
