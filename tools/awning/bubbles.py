"""Astra's sheet of four solid candy bubbles -> fx_party_bubbles.png (1024 x 1024, 2 by 2).

    python3 tools/awning/bubbles.py <her sheet.png> <out.png>

Each ball is centred in its 512 px cell and made see-through the way a bubble is: clear in the
middle, fuller toward the skin, the rim and the highlights whole. Her colours are not touched.
The clear pixels round a ball carry its rim's colour: black ones drew a dark hairline in the game.
"""
import sys

import numpy as np
from PIL import Image

CELL, BALL = 512, 488  # px of a cell, and of the ball in it
MIDDLE, SKIN = 0.66, 0.95  # how solid the middle and the skin are
RIM = 0.988  # from here out every pixel has the rim's colour


def ball(cell: Image.Image) -> Image.Image:
    solid = np.array(cell)[..., 3] > 128
    ys, xs = np.where(solid)
    box = (xs.min(), ys.min(), xs.max() + 1, ys.max() + 1)
    # Colour that is only a haze round the ball would come in with the scaling: premultiplied.
    p = np.array(cell.crop(box)).astype(np.float32) / 255
    p[..., :3] *= p[..., 3:]
    planes = [Image.fromarray(p[..., i]).resize((BALL, BALL), Image.LANCZOS) for i in range(4)]
    p = np.clip(np.dstack([np.array(q) for q in planes]), 0, 1)
    a = p[..., 3]
    rgb = np.clip(p[..., :3] / np.maximum(a, 1e-3)[..., None], 0, 1)

    at = (np.arange(BALL) + 0.5) / BALL * 2 - 1
    r = np.hypot(*np.meshgrid(at, at))
    skin = np.clip((r - 0.35) / 0.60, 0, 1) ** 2.0
    # A highlight is paler than the paint round it: its weakest channel is up near white.
    weak = rgb.min(axis=2)
    ring = np.round(np.clip(r, 0, 0.999) * 60).astype(int)
    paint = np.array([np.median(weak[ring == i]) if (ring == i).any() else 1 for i in range(61)])[ring]
    shine = np.clip((weak - paint - 0.06) / 0.16, 0, 1) * (r < 0.94)
    see = MIDDLE + (SKIN - MIDDLE) * skin
    see = np.maximum(see, shine * 0.98)
    see = np.where(r > 0.955, np.maximum(see, 0.96), see)
    edge = np.clip((1 - r) * BALL / 2 / 1.5, 0, 1)
    # Where the ball is a hair short of round there is no paint to take: the rim's usual colour.
    rgb[a < 0.6] = np.median(rgb[(r > 0.975) & (r < 0.99) & (a > 0.95)], axis=0)
    whole = np.zeros((CELL, CELL, 4), np.float32)
    pad = (CELL - BALL) // 2
    whole[pad : pad + BALL, pad : pad + BALL, 3] = np.minimum(a, edge) * see
    at = (np.arange(CELL) + 0.5 - CELL / 2) / (BALL / 2)
    x, y = np.meshgrid(at, at)
    inward = np.minimum(1, RIM / np.maximum(np.hypot(x, y), 1e-6))
    col, row = [((v * inward + 1) * BALL / 2).astype(int).clip(0, BALL - 1) for v in (x, y)]
    whole[..., :3] = rgb[row, col]
    return Image.fromarray((whole * 255 + 0.5).astype(np.uint8), "RGBA")


def main(src: str, dst: str) -> None:
    sheet = Image.open(src).convert("RGBA")
    half = sheet.width // 2, sheet.height // 2
    out = Image.new("RGBA", (CELL * 2, CELL * 2))
    for i in range(4):
        x, y = i % 2 * half[0], i // 2 * half[1]
        out.paste(ball(sheet.crop((x, y, x + half[0], y + half[1]))), (i % 2 * CELL, i // 2 * CELL))
    out.save(dst)


main(*sys.argv[1:3])
