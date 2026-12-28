#!/usr/bin/env python3
"""Brings the rendered coins to the house coin's gold (icon_coin): the model's orange face read as
bronze beside it in the game. Hue, brightness and a soft light from the upper left; the brown
outline, the sparkle and the alpha stay as they are.

Usage: python3 -I tools/tipjar/gild.py <in.png> <out.png> <cell px>
"""
import sys

import numpy as np
from PIL import Image, ImageFilter

src, out, cell = sys.argv[1], sys.argv[2], int(sys.argv[3])
image = Image.open(src).convert("RGBA")
alpha = image.getchannel("A")
h, s, v = (np.asarray(c, dtype=np.float32) / 255 for c in image.convert("RGB").convert("HSV").split())

# How much a pixel is coin: orange to yellow, coloured, and not the outline.
coin = np.clip((s - 0.25) / 0.2, 0, 1) * np.clip((v - 0.38) / 0.17, 0, 1) * ((h < 0.2) | (h > 0.97))
hue = np.where(h > 0.9, h - 1, h)
gold = np.interp(hue, [-0.03, 0.05, 0.08, 0.12, 0.16, 0.2], [0.07, 0.1, 0.112, 0.138, 0.15, 0.17])
bright = np.clip(v, 0, 1) ** 0.62

# The house coin draws a dark orange line where its face steps down: the model's own small shadows
# there, made stronger.
lum = image.convert("RGB").convert("L")
near = np.asarray(lum.filter(ImageFilter.GaussianBlur(cell / 42)), dtype=np.float32) / 255
step = np.clip(near - np.asarray(lum, dtype=np.float32) / 255 - 0.012, 0, 0.12) / 0.12
step *= np.asarray(alpha.filter(ImageFilter.MinFilter(9)), dtype=np.float32) / 255 * coin
gold = gold - 0.05 * step
bright = bright * (1 - 0.3 * step)

# The light: strongest at each coin's upper left, gone by its middle.
yy, xx = np.mgrid[0 : image.height, 0 : image.width]
across = ((xx % cell) + (yy % cell)) / (2 * cell)
light = np.clip(1 - across / 0.55, 0, 1) * 0.35 * coin
low = np.clip((across - 0.55) / 0.45, 0, 1) * 0.1 * coin

h2 = h * (1 - coin) + gold * coin
v2 = v * (1 - coin) + bright * coin - low
s2 = np.clip(s * (1 + 0.06 * coin) - light * 0.55, 0, 1)
v2 = np.clip(v2 + light * 0.4, 0, 1)
hsv = Image.merge("HSV", [Image.fromarray(np.uint8(np.clip(c, 0, 1) * 255 + 0.5)) for c in (h2 % 1, s2, v2)])
done = hsv.convert("RGB")
# Exactly as it was wherever there is no coin.
keep = Image.fromarray(np.uint8(np.clip(coin * 8, 0, 1) * 255))
done = Image.composite(done, image.convert("RGB"), keep).convert("RGBA")
done.putalpha(alpha)
done.save(out)
