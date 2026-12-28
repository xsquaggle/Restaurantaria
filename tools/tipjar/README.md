# Tip jar pictures

The seven pictures in `art/tip-jar/` are Blender renders of the game's own model (`prop3d_tip_jar`: the glass and its four coins), with the counter's outline drawn round them.

1. `scene.py` renders the passes (needs `bpy`; paths at the top): the front and back of the glass, the coins one by one, twelve frames of a spinning coin, the grimy jar and the clean glints.
2. `matte.py` and `grow.py` cut them out and add the outline; `pack.py` packs them into the seven files and writes `info.json` (where each piece lies).
3. `comp.py` lays them over each other to check the match; `ask.py` made the sheet shown before the upload. `final.sh` is the full-size run.
4. `gild.py` warms the coins of the finished coin sheet and emblem to the game's own gold (the render's came out greenish beside the coins of the shop). Run it last.
