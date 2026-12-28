"""Cuts Astra's two awning pictures for the game: awn_leaves.png (1024x512, eight pieces in cells of
256, each centred so it turns about its own middle) and awn_emblem.png (512). Only trims, scales and
clears the faint haze her transparent files carry; nothing is redrawn.
usage: python astra.py <leaves original> <emblem original> <out folder>
"""
import sys, pathlib
import numpy as np
from PIL import Image

leaves, emblem, out = sys.argv[1:4]
out = pathlib.Path(out)


def clean(path):
    a = np.asarray(Image.open(path).convert("RGBA")).astype(np.float32)
    # Haze under 8% is not part of the drawing; nearly solid is solid.
    a[..., 3] = np.clip((a[..., 3] - 20) / (245 - 20), 0, 1) * 255
    a[a[..., 3] == 0] = 0
    return Image.fromarray(a.round().astype(np.uint8), "RGBA")


def fit(image, side, fill):
    # Premultiplied, so the clear pixels' colour never bleeds into the outline.
    p = np.asarray(image).astype(np.float32)
    p[..., :3] *= p[..., 3:] / 255
    k = side * fill / max(image.size)
    size = (round(image.width * k), round(image.height * k))
    bands = [Image.fromarray(p[..., i], "F").resize(size, Image.LANCZOS) for i in range(4)]
    q = np.stack([np.asarray(b) for b in bands], -1)
    alpha = np.clip(q[..., 3:], 0, 255)
    rgb = np.where(alpha > 0.5, q[..., :3] * 255 / np.maximum(alpha, 0.5), 0)
    made = Image.fromarray(np.concatenate([np.clip(rgb, 0, 255), alpha], -1).round().astype(np.uint8), "RGBA")
    cell = Image.new("RGBA", (side, side))
    cell.paste(made, ((side - size[0]) // 2, (side - size[1]) // 2))
    return cell


sheet = clean(leaves)
w, h = sheet.width // 4, sheet.height // 2
cuts = []
for i in range(8):
    c = sheet.crop((i % 4 * w, i // 4 * h, i % 4 * w + w, i // 4 * h + h))
    solid = c.getchannel("A").point(lambda v: 255 if v > 60 else 0).getbbox()
    cuts.append(c.crop((max(0, solid[0] - 3), max(0, solid[1] - 3), solid[2] + 3, solid[3] + 3)))
made = Image.new("RGBA", (1024, 512))
for i, c in enumerate(cuts):
    made.paste(fit(c, 256, 0.94), (i % 4 * 256, i // 4 * 256))
made.save(out / "awn_leaves.png")
e = clean(emblem)
box = e.getchannel("A").point(lambda v: 255 if v > 60 else 0).getbbox()
fit(e.crop(box), 512, 0.98).save(out / "awn_emblem.png")
