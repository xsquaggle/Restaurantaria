# Batch 1 art export (1 Dec 2026)

How Lawson's Batch 1 images became the uploaded runtime PNGs. Processing only: crop, alpha
cleanup, resize and re-registration. Nothing is painted or generated.

Needs Python 3 with numpy (Blender's bundled Python works); `pngio.py` reads and writes PNG with
numpy and zlib only.

```
python -I register.py <originals dir> registration.json
python -I process.py <originals dir> <export dir> registration.json
python -I sheet.py <export dir> sheet.png name1,name2,... 256 4
```

- **Bases** (12, 1024 px over the dough-local -1..1 square): each golden image is re-centred on
  its disc; melted, well and burnt are re-registered to their golden by fold correlation
  (`register.py`: scale about the canvas centre and shift, phase correlation at half size, then
  refined at full size; `registration.json` holds the values and the correlation before and
  after). Interior alpha (the generator's 252-253) is lifted to 255 and everything outside the
  disc is cleared. Lanczos-3 on premultiplied colour.
- **Raw pinches** (6, 256 px): sheet a's haze is cleared (alpha kept only on and within 2 px of
  the opaque shreds); each pinch is centred on its alpha mass and reaches 0.95 of the canvas
  half width (food_cheese_raw's footprint).
- **Pile heaps** (3) and **pours** (3), 256 px: centred on their alpha box, width 0.95 (heaps)
  or 0.88 (pours) of the canvas; the measured shares are in `Assets.Meta`.
- **Thick sauce** (raw, cooked): resized to 1024, opaque.
- **Sauce edge strip**: exported (cropped to the strip) but not integrated or uploaded.

`tests/studio/art_ab.luau` draws the same input with `Config.FoodArt.batch1` off and on in
Studio, for before/after stills.
