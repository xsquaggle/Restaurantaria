# Pete’s Pizzeria · Level Up UI · AR-69–73

Six transparent RGBA sprites. Preserve the names in the PNG folder. All labels, title lettering and perk illustrations stay separate. There is no external shadow.

| File | Canvas | Display | SliceCenter in source pixels |
|---|---|---|---|
| lvl_hat.png | 512 × 512 | Fit, square | — |
| lvl_burst.png | 256 × 256 | Fit, square | — |
| lvl_card.png | 720 × 544 | Slice | Rect.new(100, 100, 620, 428) |
| lvl_panel.png | 1024 × 520 | Slice | Rect.new(112, 112, 912, 408) |
| lvl_banner.png | 512 × 188 | Slice | Rect.new(84, 72, 428, 108) |
| lvl_pill.png | 320 × 108 | Slice | Rect.new(56, 44, 264, 60) |

## For Claude

- Update the v54 image dimensions and the slice rectangles in the same change as the IDs. Keep the existing panel and card slice scales, the 16 source-pixel card lip and the existing 2× artwork density for the banner and pill. Apply `ScaleType.Slice` and preserve the end caps while stretching the center.
- Both title sprites have square canvases with transparent padding. Set both aspect values to 1. Center the painted bounds. The teal marks face right on the left of the title. For the right side mirror the complete image using offset (256, 0) and size (−256, 256). Replace the old 99 × 138 fallback. Avoid double-tilting the hat at rest.
- Confirm the chosen check clears “Starts next day” by at least 6 logical px at the largest pop on the 667 × 375 layout. Recheck two and three choices on iPad and desktop.

The PNGs passed local dimension, alpha, silhouette and horizontal stretch checks. The four backgrounds have fully opaque faces and pixel-identical columns throughout each horizontal stretch region. The project has not been modified in Studio. Check the imported sprites in game before sign-off.
