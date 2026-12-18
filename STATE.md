# State

Trust this at the start of a session; run a full Studio-vs-repo check only if a quick check fails (`tools/patch-sync/digest.py` gives one number for the whole tree).

- **Saved on Roblox:** Pete's Pizzeria (placeId 84747567780789), place version 49, saved 18 Dec 2026 = repo branch `claude/project-thread-8kr4tr`, 81 scripts, digest 1211677149. **Not published.** The game is private.
- **Rollback:** version 48 (before levels 4 to 6 and the day cards), 47 (the device pass only), 46 (before it).
- **Only in the place (not in the repo):** 3D models (clean and worn counter, 15 room pieces), uploaded art ids. DevArt and DevModels are in ServerStorage since version 48. The jar, bench and awning models exist as GLBs on Lawson's PC and are not imported yet; they come as two or three meshes each, so `Model3D` and `OrderRoom.UPGRADE_MODELS` need a few lines and a place in the room when they arrive.
- **Current slice:** 2. Done: broken second oven, goals with stars 1 and 2, Pete's note, art out of the download. Open: the worn room (needs art or Lawson's OK for the 3D shell), jar, bench and awning in the room, the purchase reveal, patch the roof.
- **Done ahead:** levels 4 to 6, the next-unlock line and five shop items from slice 3; ten day cards from slice 4.
- **Saves:** the live store held one save on 16 Dec, Lawson's. New fields are added beside the old ones. Publish, then restart the servers: a server still on version 47 or older would drop a newly bought oven or portion cups from a save.
- **Play-tested 18 Dec, memory store, Studio's device simulator:** every main screen at 667x375, 874x402 (notched), 800x360, 1024x768 and 1920x1080, with a fault audit; whole pizzas made by simulated touch at 667x375 and 1024x768; days 8 to 19 by the debug hook. **Not covered:** a real phone or iPad, real save writes, a live server, sound.
- **Check suites run in Studio 18 Dec (new code):** progression, shop, goals, day cards, menu, Make strip, screen area, save settlement. The rest of `tests/offline/run.py` was not run (no Luau CLI on this PC).
