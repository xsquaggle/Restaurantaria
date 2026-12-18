# Patch sync

Gets `src/` into the open Studio place when Studio's code may not use the network.

1. `python mkpatch.py <what Studio holds>.json out.luau base_tree`, run from a folder that holds the clone as `repo/` and the sources Studio holds as `base_tree/src`. It writes the line patch and `m_new.json`, the manifest Studio will hold afterwards.
2. Once per Studio session, run `apply.luau` in the Edit datamodel.
3. Run `_G.P = {}`, `out.luau` with `local P = _G.P` before it, then `return _G.applyPatch()`. All of it goes in, or none.
4. `python digest.py m_new.json` gives one number for the whole tree; compare it with the same digest worked out in Studio (sorted `path:length:fnv1a` lines).
