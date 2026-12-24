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

**Status of that plan, 24 Dec 16:04 UTC:** steps 1 to 5 are written and pushed at `9cffa89` (the kit keeps hardware as its own `details` piece, `needEach` 0.7, the wipe has a soft edge, a cabinet passing its share gets suds and a note, the reason a paintable look fails is kept in `session.look`). NONE of it has run in Studio or in a cloud run yet. The coordinator said at 15:59 UTC that this thread is the sole Studio user until it says Studio is free. Usage read at 16:03 UTC: 5-hour window 41%, weekly Fable 73%. Still to add after the first run: a sheen and sparkles on the clean front (Shine's existing pieces).

**To run the Studio proof** (Play-only; tell the coordinator when Studio is free again)

1. `python3 -I tools/restore/proof/strip.py <folder>` writes the compact copies and prints each one's character count.
2. Edit: confirm place 84747567780789, `ServerStorage.RestaurantariaSaveBackend` nil, then set it to `"memory"`; Play.
3. Client, through execute_luau: define a helper that makes a ModuleScript (or LocalScript) with a given Source beside the game's client modules (`RestorePaintData` goes under `ReplicatedStorage.Shared`), and put each compact copy with it. Each put must report the printed count plus one. `CounterRestore` is long: send it as two halves joined in the second call.
4. Put `RestoreProofRunner` as a LocalScript (game scripts may use the mesh and image tools now). Then `ReplicatedStorage.RestoreProof:Invoke("start", { pictureLimit = 1024 })` runs all three cabinets; `{ zones = { "right" } }` limits it. `Invoke("state")` returns the phase, `look`, `fault` and the timing figures; `"skip"` and `"stop"` as named.
5. Screen points come from the client: `camera:WorldToScreenPoint(counter.CFrame * Vector3.new(-u * s, v * s, -0.46 * s))` with `s = counter.Size.X / counter.MeshSize.X` and the counter named `proof_worn_counter`; the board's middle is u 1.2016, v -0.0719; the cabinets' rows are v -0.07 between u -1.6 and -0.7, -0.4 and 0.4, 0.7 and 1.55. Injected input uses those points as they are. On a phone preset the finger goes about 20 px below the row.
6. A change during the session: patch the loaded module's Source with a plain find-and-replace, put it again (and `CounterRestore` again, so it requires the new copy), then `stop` and `start`.
7. Phone: `StudioDeviceSimulatorService:SetDeviceAsync("iphone_7")` from Edit, `stop`, wait 2 s, `start`; afterwards `SetDeviceAsync("hd_1080")` and `SetScalingModeAsync(Enum.DeviceSimulatorScalingMode.FitToWindow)`.
8. Stop Play, set the attribute to nil, check it reads nil and that nothing named Restore, restore_ or proof_ is left; 565 scripts.

**Sent to Lawson** (shared folder): stills 01 to 05, the offline clip 02, the integration note, and a Message to Astra with its picture ZIP.
