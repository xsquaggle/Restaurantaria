# Tab animation art: smoke frames

`fx_smoke_puff_1.png` to `fx_smoke_puff_8.png` (256 x 256, transparent): the eight frames of
Lawson's `fx_smoke_puff_sheet.png` (art-batches/batch-03-31-45, sha256 `bd5a9578...4da38`),
cut out one by one. Processing only: crop each frame to its own pixels, one shared scale for
all eight (the tallest frame is 240 px), and each placed with its foot on the bottom centre of
its canvas (y = 250, the foot's own middle at x = 128), so the puff stays on the chimney while
the frames change. Nothing repainted.

Used by `src/client/TabFx.luau` for the Bake tab's chimney smoke. Not uploaded yet: they need
asset ids in `src/shared/Assets.luau` under these names. Until then the smoke is a declared
stand-in (soft discs). Upload from these files, not from the shared-folder copies.
