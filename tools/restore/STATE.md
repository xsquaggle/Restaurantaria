# Counter restoration: where it stands

28 December 2026, 04:13 UTC. Branch `claude/project-thread-ookma5`. The two sections below are current; everything after them is the history of 24 December.

**The counter is sold and played (in the place: private version 106, not published; 105 is the same with a grey flash at the swap, 104 is the celebration alone, 102 the state before it).**

- Sold in the shop, page 2: `counter`, "Restore counter", 180 coins, level 4. Both numbers are PROPOSALS, not approved by Lawson. The server decides and saves it like every other upgrade (an id in the save's existing `upgrades` list; no new saved field). It counts as a thing bought for the star goals, like the others.
- `patienceShare = 0.1`: the shift's patience is (150 s + bench + perks, after the day's card) x 1.1, once. Read from the server's own snapshot in play: 176 s for every guest with the bench (160 without the counter).
- The room shows the worn counter until the save owns it (`OrderRoom`), then the clean one. A reload or a new day shows the clean one and plays nothing.
- `CounterMoment.play` runs the scene from the purchase: the shop's own thanks, the worn room out of focus with the sponge and "LET'S FIX IT UP!" (words are a proposal) for about 3 seconds while the pieces are made out of sight, then board, scrub, celebration, and back to the shop on the page it was left. The purchase is already saved by then, so Skip, a fault or a closed game loses nothing.
- Players whose game may not use the mesh and image tools get the light-only version: the counter restores itself and the same celebration follows (run once with `plain = true`).
- Seen in Studio, memory store: bought from the Cut and the Order station at 1918x1080, scrub by hand, celebration, Continue, next day; bought and skipped at 667x374; reduced motion with the window changed from 667x374 to 1918x1080 in the middle of the scrub; the whole scene with the hold button at 705x338 (samsung_galaxy_a06). No error or warning in the console.
- Fixed on the way: words, pips and buttons follow a change of window size; on a very low phone the camera tips so the counter stands above the buttons and the words above the worktop, and the warm floor reaches the screen's edge; the OWNED! stamp lies on the counter's wide picture.
- The four small-screen fixes of `claude/project-thread-33cu3y` are merged and were seen at their sizes.
- Played by Lawson on 28 Dec 2026 ("Looks and feels great!"). He saw the restored front stand grey for a moment at the swap (0.28 s in our own recording). Cause: it waited at Transparency 1, and Roblox fetches a SurfaceAppearance's maps only once the part is drawn; `PreloadAsync` does not cover them (its docs). Now it waits at 0.98 from the start of the scene (`FAINT`), and a Skip in the first second keeps the scrubbed front (`WARM`). Seen frame by frame at 1700x653: hold to scrub, Continue, and Skip from the board, no grey frame. Not seen: the first-second branch itself, a slow connection.
- Not done: a real phone; the live game with other players' permissions; sounds; the items under "Not done" below that are still open.

**The celebration (Lawson's brief, 26 Dec 19:24 UTC): replaces the ending card of 24 December.** The scrubbed counter is the hero; the panel arrives behind it; Shift Complete is the house style it is built from.

- Built: `src/client/RestoreReveal.luau` (rewritten), beats, layout and cues in `RestorePlan.luau` (`REVEAL`, `HERO`, `revealLayout`, `CUE`), the hand-over in `CounterRestore.luau`, six picture ids `rst_*` in `src/shared/Assets.luau`. It reuses `Widgets.lettering`, `Widgets.button`, `Shine`, `Motion`, `MotionPlan`, `Theme` and Shift Complete's panel art and light. The medallions, boxed before-and-after, meter, turning rays and small button are gone.
- The counter on the panel is a picture made in Blender from the approved clean counter, laid exactly over the room's counter, wiped in under the shine, and then the room's own counter is hidden until the card closes, so two are never seen. If its picture id is missing a ViewportFrame of the real mesh stands in (run once with all six ids removed: complete, no fault, only the emblem's place is empty).
- Pictures, uploaded with Lawson's written yes (26 Dec 19:37 UTC, those six only): hero counter, its polish layer, its glow; Astra's sponge emblem, patience icon and bubble.
- In the place: private versions 103 and 104 (104 is current; 102 is the rollback). Nothing published. The modules there are `tools/restore/proof/strip.py` copies without comments and with an empty paint table (runs need `studioMap = true`); up to version 104 no game script started the scene.
- Seen in Studio on the memory store: full runs at 1918x1080 (button hold and a hand-dragged scrub) and 667x374, short runs on iphone_16_pro and ipad_10th_generation. Continue by click, Space and controller B; a tap or Space in the middle of the celebration (jumps to the finished card); Skip from the board; reduced motion (no flight, bounce or particles; the same finished card, complete in the frame it appears). After each: no fault, blur and card gone, camera back, nothing left in the world, only the save line in the console. Longest frame in the celebration 32 ms on this PC, which says nothing about a phone.
- Checks: 66 of the new beat and layout checks passed inside Studio; the style gate passed here. The rest of the offline suite needs a cloud run.

**Not done**

- A real phone; controller B in the middle of the celebration; sounds (the cues use the kit's thump, tick and note).
- Still drawn in code in the scrub, waiting for Astra: the sponge under the hand, the suds, the three progress pips.
- For Lawson's eye: the counter picture is plain (flat faces, soft grey handles). A richer render needs his OK for one more upload.
- Known: a small size step where the shine passes from the room's counter to the picture.

---

# History, 24 December

24 December 2026, 16:44 UTC (read from the clock; earlier stamps of mine in this stretch were estimates and ran about 20 minutes fast, and are corrected below). Branch `claude/project-thread-ookma5`. Kept short, so a cut-off session loses nothing.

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

**Proved in the game, 24 Dec 16:05 to 16:35 UTC** (Play-only, unsaved; Lawson's ask of 15:59 UTC, thread message cmsg_01DNUATMmw2nc8JBpy4HHpRSWnSh8xz5W3KCRGBRaJn8ar, and his Shift Complete clip as the feel to aim at)

- All three cabinets scrub. A cabinet that is seven tenths scrubbed finishes itself from where the sponge is (0.45 s), with a ring, twinkles, a sheen and a "clean" note that climbs with each one; the hint counts down ("2 more to go!"). Its wipe fades on the upright beside it, so there is no straight line against a rusty neighbour (Lawson, 16:12 UTC: the board pull and scrub "feel absolutely amazing"; the straight line was what he wanted gone).
- "SQUEAKY CLEAN!" comes only when every cabinet has finished: with two done and one left rusty for ten seconds the scene stayed in the scrub. The finish then starts on release, or 0.7 s after the words if the finger stays down.
- The scrub ends on the approved clean counter's own faces and maps (`RestoreKit.front`: a copy of the clean mesh without its wooden top), under the worn top, behind a short flash, with a sheen, twinkles and confetti (the kit's own `Shine`). Skip ends on the same front.
- The body keeps its bump, roughness and metal maps while it is painted: the engine here builds a look only from pictures held in memory ("NormalMap value should be an EditableImage Content"; an asset's own map and a fixed copy were both refused), so they are read in small (512, 256, 256).
- Memory, measured with a probe that counts how many blank 1024 pictures the client will still make: 19 with the scene down; 0 with the first version up (six editable piece meshes took 14, three full-size maps the rest; and the pieces were only given back when the collector ran). Now each piece is a fixed copy (`RestoreKit.fixed`, `CreateDataModelContentAsync`) and its editable mesh is destroyed at once: 18 of 19 free with the scene up, 19 after it stops.
- A mesh read from an asset cannot lose faces in a running game ("EditableMesh is fixed-size"), so faces are copied into a new mesh instead. A client holds editable pictures no larger than 1024 a side (docs), so that is the default.
- Runs: mouse at 1918x1080 (full run recorded in one take, 22.9 s; the board hanging on one screw after an early let-go, then a tap); simulated touch on iphone_7, 667x374 (full run recorded, hold-to-scrub to the end in about 4.5 s, Skip from the board). Frame times with the recorder on: 24 to 25 ms a frame scrubbing against 23 ms idle; longest frame 51 ms (desktop run) and 40 ms (phone preset); a stroke up to 7.9 ms, a picture update up to 4 ms. Preparation before the scene: 3.4 to 4.2 s (picture and map 1.9 s, pieces 0.75 s, the rest the surface maps and the clean front).
- Hand-back checked each time: no leftovers, the game's screens back, field of view 26.40, and in Edit after Stop the attribute nil, 565 scripts, hd_1080 Fit to Window.

**Not done**

- Untried: a real phone, reduced motion, real sounds (placeholders; the sound thread supplies them: "clean" now plays once per finished cabinet, climbing, and "squeaky" once at the end), a player without the mesh and image tools (the fallback is not written). The cloud run at `c5ffa36` passed (default list, both restore checks, the style gate).
- Known rough edges: the crooked door, its hinges and the shelf's plank change to the clean ones in one frame under the flash (a proper beat for them belongs to the hardware step); the preparation takes 3 to 4 s and should start while the purchase is being confirmed; the sponge, suds, twinkles and confetti are stand-ins until Astra's pictures come.
- Next: the import file of the separated pieces and the fallback without the editable tools; the avatar's wipe of the wooden top and the reveal with +10% patience; the purchase wiring (integration note); real sounds.

**The ending card (Lawson, 24 Dec 17:33 UTC, on the first finish: "It is not nearly rewarding enough. Playful, bubbly, dopamine inducing ending vfx card is what I need. I need it even better than seen in then reference").** His reference is `Petes-Counter-Restoration.html` in the project files: its ending is turning rays, a sprung title with two stars, and a plate where the bonus counts up beside a meter that fills past its end.

Built: `src/client/RestoreReveal.luau`, started by CounterRestore after the finish (phase "reveal"); beats in `RestorePlan.REVEAL`, new cues card, star, swish, count, reward, pop in `RestorePlan.CUE` (the sound thread has not been told; the coordinator holds that while weekly usage is tight). Cloud run passed at `ba83311` (141 plan checks, everything compiles); `a215e73` adds two fixes and has not had a cloud run.

Run in Studio, Play-only, 24 Dec 20:50 to 21:02 UTC, GUI only: the card slams in after the finish with rays, rising bubbles, three badges, the title, the count-up to +10% and the meter's gold end, the Continue button (it hands on: phase done, not skipped); the line follows a drag; at 667x374 the card is 380x260 and fits, text 16 and 30, button 48 high. The four play touches ran with it: pips light, bubbles pop under the sponge (8 in one run), no fault.

Seen with the room, 24 Dec 21:05 to 21:10 UTC. The first run's captures showed a black room because Studio's window was minimized (a minimized Studio draws no 3D, and ViewportFrames stay empty). Lawson then wrote (20:56 UTC): "You may finish my Fable limit and go into usage credits on this thread if necessary." I restored the window on the second screen without activating it and behind everything (`SetWindowPlacement` with SW_SHOWNOACTIVATE, then `SetWindowPos` HWND_BOTTOM), worked, and put it back minimized exactly as found. Always check `IsIconic` on RobloxStudioBeta's main window before a visual Studio test.

- Works with real 3D at 1918x1080 and 667x374: the top's wipe; the card over a dimmed room with rays and bubbles; the before-and-after (both models draw in ViewportFrames; the line sweeps, then follows a drag by mouse and by touch); the count-up, the meter's gold end, confetti; Continue. Longest frame by phase (new `dt_<phase>` stats): board 21 ms, enter 32, scrub 37, finish 33, reveal 30. No fault.
- Fixed from what was seen: the veil left the top safe-area strip undimmed; the line's knob was clipped at the picture's edge; a label's outline stayed after its text faded.
- Clips 23 (desktop) and 24 (phone) and stills 25 to 27 sent to Lawson; files 20 to 22 are the black-room ones and are superseded.
- Left for Lawson at 21:10 UTC: Studio in Play, scene at the board, replay loop on (`RestoreProofLoop` in the running client), window minimized as he had it. The Edit side is clean (attribute nil, 565 scripts, hd_1080 Fit to Window). To end: stop Play.

Still to do on the card: Astra's art for the star badges, bubbles, sparkle, a patience icon and a crest (all drawn stand-ins now); real sounds for the new cues; a reduced-motion run; a real phone. Open for Lawson's eye: how dark the veil is, the card's size on desktop, whether the count-up is long enough.

**Written and pushed, NOT yet run in Studio** (Lawson, 24 Dec 16:05 UTC: "think outside the box about how to make the counter restoration feel bubbly, playful, and rewarding in that polished Roblox style"; I answered with seven ideas and wrote the four small ones)

- Bubbles you can pop: big slow bubbles float up from fresh scrubbing (`floatUp`, `floats`); the sponge or a finger passing through one pops it (`RestorePlan.pops`, a segment test) with a ring, a twinkle, a tick in the hand and a new quiet cue `pop` whose pitch climbs a five-note scale (`RestorePlan.popPitch`). Hold-to-scrub pops them too. Never required.
- A pip over the counter for each cabinet (`showPips`, `lightPip`): a dim socket that turns gold with a pop when its cabinet comes clean; they hop in turn at the finish. A drawn stand-in until Astra supplies a star (the game's `icon_xp_star` is the XP star, so it is not reused here).
- A soft sponge against the rigid board: a spring knocked by press and let-go (`RestorePlan.jelly`) and a stretch along a fast rub.
- A tick in the hand (`buzz`, `HapticEffect` with a custom waveform, only when `UserInputService.PreferredInput` is not keyboard and mouse) on screws, pops, each cabinet and the finish; and the camera leans in a touch (`RestorePlan.lean`, 1.8% a cabinet, 4% at the finish).
- To check in Studio: that the pips read against the room behind them at both sizes, that bubbles do not crowd a phone, the sponge's wobble, that the lean does not disturb aiming, and frame times with the extra pieces. Haptics cannot be felt in Studio.
- The bigger ideas wait for Lawson's pick and Astra's art: a keepsake behind the board, a waiting customer who cheers with hearts for the patience bonus, one big swipe for the wooden top and a lasting glint on the restored counter.

**To run the Studio proof** (Play-only; tell the coordinator when Studio is free again)

1. `python3 -I tools/restore/proof/strip.py <folder>` writes the compact copies and prints each one's character count.
2. Edit: confirm place 84747567780789, `ServerStorage.RestaurantariaSaveBackend` nil, then set it to `"memory"`; Play.
3. Client, through execute_luau: define a helper that makes a ModuleScript (or LocalScript) with a given Source beside the game's client modules (`RestorePaintData` goes under `ReplicatedStorage.Shared`), and put each compact copy with it. Each put must report the printed count plus one. `CounterRestore` is long: send it as two halves joined in the second call.
4. Put `RestoreProofRunner` as a LocalScript (game scripts may use the mesh and image tools; the command console may not, so a probe must be a LocalScript too). Then `ReplicatedStorage.RestoreProof:Invoke("start")` runs all three cabinets; `{ zones = { "right" } }` limits it. `Invoke("state")` returns the phase, `look`, `fault` and the timing figures; `"skip"` and `"stop"` as named.
5. One mouse call must hold a whole drag (a screenshot between two calls drops it); to record, put the recorder's start, the input and its stop in one turn, because a recording ends at 30 s. Buttons are pressed at their AbsolutePosition as it is (no inset added). Screen points come from the client: `camera:WorldToScreenPoint(counter.CFrame * Vector3.new(-u * s, v * s, -0.46 * s))` with `s = counter.Size.X / counter.MeshSize.X` and the counter named `proof_worn_counter`; the board's middle is u 1.2016, v -0.0719; the cabinets' rows are v -0.07 between u -1.6 and -0.7, -0.4 and 0.4, 0.7 and 1.55. Injected input uses those points as they are. On a phone preset the finger goes about 20 px below the row.
6. A change during the session: patch the loaded module's Source with a plain find-and-replace, put it again (and `CounterRestore` again, so it requires the new copy), then `stop` and `start`.
7. Phone: `StudioDeviceSimulatorService:SetDeviceAsync("iphone_7")` from Edit, `stop`, wait 2 s, `start`; afterwards `SetDeviceAsync("hd_1080")` and `SetScalingModeAsync(Enum.DeviceSimulatorScalingMode.FitToWindow)`.
8. Stop Play, set the attribute to nil, check it reads nil and that nothing named Restore, restore_ or proof_ is left; 565 scripts.

**Sent to Lawson** (shared folder): stills 01 to 05, the offline clip 02, the integration note, and a Message to Astra with its picture ZIP.
