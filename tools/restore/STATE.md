# Counter restoration: where it stands

24 December 2026, 06:05 UTC. Branch `claude/project-thread-ookma5`. Kept short, so a cut-off session loses nothing.

**Done**

- New modules only, no shared file changed: `src/client/RestorePlan.luau`, `RestorePaint.luau`, `RestoreKit.luau`, `CounterRestore.luau`, `src/shared/RestorePaintData.luau` (generated), `tests/restore_plan_check.luau`, `tests/restore_paint_check.luau`.
- Cloud run at `9643955`: all 55 default check files, 111 + 36 new checks and the style gate passed.
- Offline on the real models (`tools/restore/storyboard.py`, `clip.py`): the board's rig and the texel map check out; three faults found in pictures and fixed.
- Studio, Play-only and unsaved, at 1918x1080 and 667x374: the scene's camera, lettering, stand-in sponge and foam, mouse, touch, hold-to-scrub, Skip and hand-back.

**Not done**

- The board coming off and the rust cleaned under the sponge have NOT run in the game. Roblox refuses EditableImage and EditableMesh in a play session until the experience's "Allow Mesh / Image APIs" is on. Lawson was asked on 24 Dec 05:16 UTC.
- The import file of the separated pieces, the fallback without the image tool, the other two cabinets, the hardware, the avatar's wipe, the reveal, the purchase wiring, real sounds (the sound thread supplies them; cue names in `RestorePlan.CUE` stay).

**To resume the Studio proof** (ask the coordinator for a Play-only window first)

1. `python3 -I tools/restore/proof/strip.py <folder>` for the compact copies.
2. Edit: `ServerStorage.RestaurantariaSaveBackend = "memory"`, then Play.
3. Client, through execute_luau: put each compact copy as a ModuleScript beside the game's client modules (`RestorePaintData` under `ReplicatedStorage.Shared`), checking each character count.
4. Run the runner as a ModuleScript from execute_luau (its source plus `return true`), then `ReplicatedStorage.RestoreProof:Invoke("start" | "state" | "skip" | "stop")`.
5. Stop, clear the attribute, check it reads nil.

**Sent to Lawson** (shared folder): stills 01 to 05, the offline clip 02, the integration note, and a Message to Astra with its picture ZIP.
