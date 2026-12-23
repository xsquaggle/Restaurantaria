# Pete’s Pizzeria · UI art handoff

23 December 2026  /  Reference build 77  /  Source snapshot 08317c0

**Start with the two controls.** The eleven PNGs in `Art` are the only upload candidates. The preview and videos are review material. Leave the existing full bowls and the current live assets in place. Claude owns Studio and needs Lawson’s upload approval. This delivery leaves Studio, game scripts and publication untouched.

## 1 · Counts and waiting buttons

| Asset | Import | Use |
|---|---|---|
| `ui_badge_gold.png` | 96 × 96, Fit, centred | Make and Cut counts, plus Bake at Ready or Overdone |
| `ui_button_primary_waiting.png` | 896 × 240, Slice, `Rect.new(128, 112, 768, 128)` | Unavailable Take order, Take out, Fix it in the shop and shop price |

Use the live house font and **cocoa `#482C24`** on both. Leave the base image white-tinted. Use dark icons or the label alone. Do not dim the whole control, bake text into it or add a second highlight. Both files have transparent surroundings. The badge copies the alpha channel of `ui_badge_info` and the button copies that of `ui_button_primary_idle` exactly.

**Tabs.** Hide zero. At compact size, keep the 22 px plate and 14 px digit. Restore white digits on teal and red. Keep the count numeric across states. With multiple ovens, let the most urgent occupied oven choose the colour. A burnt pizza takes precedence over any other state.

| Bake state | Count | Other signal |
|---|---|---|
| Empty | Hidden | Empty pill |
| Baking | Teal | Timer |
| Ready | Gold | Pop once, Ready label and bell |
| Overdone | Gold | Overdone label and lower note |
| Burnt | Red | Burnt label and knock |

**Buttons.** Preserve the existing enabled state, hitbox, press behaviour and automatic mint standby. A pizza in the oven can already be taken out early. Empty Take out uses the waiting skin. Keep active actions red. In `Widgets.button`, use the primary metadata with `SliceScale = height / 240` on both image layers. In `Shop.luau`, the unavailable price currently builds a secondary control. Give that control the primary waiting geometry explicitly. Keep its coin and full-ink price, and leave Back and page arrows alone. Test swapping states at 48 px high and at the widest desktop label.

## 2 · AR-76 cheese

The eight 512 × 512 PNGs use the existing upright and tilted source illustrations from the cheese-pour batch. Both poses now match the occupied bounds of their respective full bowls. Four new states join each current full image. The time between changes in the video is illustrative. In play, filling follows supply, including while the pointer stays down.

| Pinches left, internal only | Upright key | Pour key |
|---|---|---|
| 37–48 | `tool_cheese_bowl` | `tool_cheese_bowl_tilted` |
| 25–36 | `tool_cheese_bowl_75` | `tool_cheese_bowl_tilted_75` |
| 13–24 | `tool_cheese_bowl_50` | `tool_cheese_bowl_tilted_50` |
| 1–12 | `tool_cheese_bowl_low` | `tool_cheese_bowl_tilted_low` |
| 0 | `tool_cheese_bowl_empty` | `tool_cheese_bowl_tilted_empty` |

These are proposed thresholds. The low transition agrees with the current coach. Keep counts off the player-facing gauge.

- Use the same remaining amount already passed to `showGauge` in `Stations/Make.luau`. It includes the visible pour. Never subtract pending cheese twice.
- Update the tray and hand images whenever either pose **or** fill band changes. The existing `pouring` shortcut returns when the tilt alone is unchanged. A held pour must still cross each boundary. Cache both values per tool.
- While held still with supply, keep the tilt and stop the falling strands. At zero stop strands and use the empty bowl. Releasing, Undo, changing tickets and returning from Bake must restore the correct pose and fill.
- Preload both sets. Until a replacement is available, retain the matching full pose and the gauge. Keep the bowl canvas, anchor, input region, distance-based pour and coverage-based melt unchanged.

## 3 · Make praise and Cut

**EXCELLENT!** Use live `Theme.Lettering.stamp` in the existing cream feedback slot, at a resting angle of −4°. Use the same dark green edge as ALL CUT! and drop the check first if space is tight. Fit the word at peak scale inside the phone slot. Land uniformly from 1.16× to 1× in 120 ms, hold 800 ms, fade over 180 ms. Six existing sparkles can clear within 350 ms. Keep the current 95+ and saved-sauce triggers, input and auto-advance. No board overlay or camera shake. Reduced motion shows the settled word. The larger gold flourish belongs to a perfect grade.

**Optional crumbs.** `fx_cut_crumb_puff_sheet.png` is one 1024 × 128 strip. Play cells 0–7 left to right once. Use `ImageRectSize = Vector2.new(128, 128)` and `ImageRectOffset = Vector2.new(128 * i, 0)`. Try 30 ms per frame and a 48–64 px phone canvas. Put the first puff at the blade’s exit on the crust. Its starting centre is near (64, 77) inside the 128 px cell. Skip refused strokes, Undo and reduced motion. Keep the existing tick and final bell. Test without extra crumbs on the last cut if they compete with ALL CUT!

## Import checks

- The manifest records PNG dimensions, names, hashes and slice or frame data. Every PNG decoded as 8-bit RGBA. Each frame has transparent gutters.
- In the middle 40% of each control, the lowest calculated contrast with solid cocoa was 5.91 to 1 for the badge and 8.52 to 1 for the button. The equivalent minima with white were 1.50 and 1.32. These are source measurements. Recheck the live text at small sizes.
- The upright states have identical alpha. Tilted states differ along the lower lip where the last strands disappear. The bowl bounds at 50% alpha match the current full pose in all eight replacements.
- Preview text uses local sample lettering. Retain Fredoka One and the existing lettering helper in Roblox. The still is a mockup over the supplied Studio capture. The silent motion study uses enlarged examples and repeats the stamp and crumbs twice.

See `REVIEW.md` for the comparison, priorities and verification limits. No new art-request numbers were assigned.
