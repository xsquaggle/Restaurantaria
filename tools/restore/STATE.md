# Counter restoration: where it stands

24 December 2026, 15:52 UTC. Branch `claude/project-thread-ookma5`. Kept short, so a cut-off session loses nothing.

**Done**

- New modules only, no shared file changed: `src/client/RestorePlan.luau`, `RestorePaint.luau`, `RestoreKit.luau`, `CounterRestore.luau`, `src/shared/RestorePaintData.luau` (generated), `tests/restore_plan_check.luau`, `tests/restore_paint_check.luau`.
- Cloud run at `9643955`: all 55 default check files, 111 + 36 new checks and the style gate passed.
- Offline on the real models (`tools/restore/storyboard.py`, `clip.py`): the board's rig and the texel map check out; three faults found in pictures and fixed.
- Studio, Play-only and unsaved, at 1918x1080 and 667x374: the scene's camera, lettering, stand-in sponge and foam, mouse, touch, hold-to-scrub, Skip and hand-back.

**Proved in the game, 24 Dec 15:40 to 15:51 UTC** (Play-only, unsaved, after Lawson switched on "Allow Mesh / Image APIs")

- The board comes off by drag and by tap, with mouse (1918x1080) and with touch (iphone_7, 667x374): it swings on its upper screw and drops, rigid.
- The rust leaves only under the sponge and takes the clean counter's own colours; "SQUEAKY CLEAN!" at three quarters, then one wipe finishes the right cabinet to the counter's end. Skip from the board ends on the same counter with no loose piece showing.
- Figures with the paint on a 1024 copy of the 2048 picture: 1.7 to 2.0 s to make the pieces before the scene starts, a stroke up to 3.7 ms, a picture update up to 4.1 ms, longest frame 0.088 s on desktop and 0.041 s on the phone preset.
- Found in play and fixed: the clean mesh is stored in studs and the worn one in metres (every cleaned texel took the middle bay's teal); a rusty end piece was left beside the clean cabinet.

**Not done**

- Known gaps of the proof: the body wears the painted picture without its normal, roughness and metalness maps (`CreateSurfaceAppearanceAsync` fell back; reason not yet read); 2048 painting not tried; letting go after the first screw (it hangs) was only seen offline; reduced motion and a real phone not tried; sounds are placeholders.
- The import file of the separated pieces, the fallback without the image tool, the other two cabinets, the hardware, the avatar's wipe, the reveal, the purchase wiring, real sounds (the sound thread supplies them; cue names in `RestorePlan.CUE` stay).

**In hand now** (Lawson, 24 Dec 15:59 UTC, thread message cmsg_01DNUATMmw2nc8JBpy4HHpRSWnSh8xz5W3KCRGBRaJn8ar)

His words: "restore the bump and shine detail during scrubbing, wire the remaining two cabinets, and show SQUEAKY CLEAN only after all three are done. Preserve the localized scrub, corrected clean colours and rigid board behavior, and address the visible seam where the wired cabinet meets the rest... check current usage and coordinate sole Studio ownership before using Studio; work offline while another thread owns it. No paid credits or publishing. Report what you test, what remains untried, and what is saved or pushed. Keep the sponge and suds as stand-ins until the approved artwork is available. Make the restoration feel rewarding for the time and care the player puts into it, with an exceptionally polished, visually pleasing transformation."

Plan, in order:

1. Bump and shine: `RestoreKit.paintable` fell back to a plain texture. Record the error text in the kit's stats, read it in play, and make `CreateSurfaceAppearanceAsync` take the worn model's normal, roughness and metalness maps beside the painted colour picture.
2. Three cabinets: the runner starts all zones (no `zones` argument). Hinges, washers, screw holes, the pine shelf lip and the dark panel behind the crooked door are NOT enamel: give them their own piece (`details`, static worn look) so scrubbing does not repaint them; `pack_data.py` must list the `detail` parts. They are put right in the hardware finish (Milestone B), not here.
3. "SQUEAKY CLEAN!" only when all three are done: `RestorePlan.ready` already asks for three quarters of everything and half of each; check it in play with one cabinet left dirty.
4. The seam: with all three wired the finishing wipe runs the whole counter; give `RestorePaint.wipe` a soft leading edge so the wipe is not a hard line while it moves.
5. Reward and polish inside this step: a sparkle and a note when each cabinet passes its share, a sheen across the clean front at the end (Shine's existing pieces), all from the kit.
6. Then in Studio, Play-only: all three cabinets by mouse and touch, the detail maps, one cabinet left dirty, Skip, stills and a clip at both sizes. Ask the coordinator for sole Studio ownership first; read usage first.

**To resume the Studio proof** (ask the coordinator for a Play-only window first)

1. `python3 -I tools/restore/proof/strip.py <folder>` for the compact copies.
2. Edit: `ServerStorage.RestaurantariaSaveBackend = "memory"`, then Play.
3. Client, through execute_luau: put each compact copy as a ModuleScript beside the game's client modules (`RestorePaintData` under `ReplicatedStorage.Shared`), checking each character count.
4. Run the runner as a ModuleScript from execute_luau (its source plus `return true`), then `ReplicatedStorage.RestoreProof:Invoke("start" | "state" | "skip" | "stop")`.
5. Stop, clear the attribute, check it reads nil.

**Sent to Lawson** (shared folder): stills 01 to 05, the offline clip 02, the integration note, and a Message to Astra with its picture ZIP.
