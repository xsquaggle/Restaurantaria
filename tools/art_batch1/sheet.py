"""Contact sheet of the exports over a sauce-red board, for a visual check (not shipped)."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np

import pngio

EXP, OUT = sys.argv[1], sys.argv[2]
names = sys.argv[3].split(",")
cell = int(sys.argv[4]) if len(sys.argv) > 4 else 256
cols = int(sys.argv[5]) if len(sys.argv) > 5 else 4
rows = (len(names) + cols - 1) // cols
sheet = np.zeros((rows * cell, cols * cell, 3))
bg = np.array([172, 40, 20]) / 255.0  # a cooked-sauce red, so edges and haze show
for i, n in enumerate(names):
    img = pngio.read(os.path.join(EXP, n + ".png")).astype(np.float64) / 255.0
    h, w = img.shape[:2]
    # area downscale to the cell (integer factor where possible)
    f = max(1, int(np.ceil(max(h, w) / cell)))
    hh, ww = (h // f) * f, (w // f) * f
    small = img[:hh, :ww].reshape(hh // f, f, ww // f, f, 4).mean(axis=(1, 3))
    a = small[..., 3:4]
    comp = small[..., :3] * a + bg * (1 - a)
    r, c = divmod(i, cols)
    sheet[r * cell:r * cell + comp.shape[0], c * cell:c * cell + comp.shape[1]] = comp
    sheet[r * cell + comp.shape[0]:(r + 1) * cell, c * cell:(c + 1) * cell] = bg
out = np.concatenate([np.round(sheet * 255).astype(np.uint8), np.full(sheet.shape[:2] + (1,), 255, np.uint8)], axis=2)
pngio.write(OUT, out)
