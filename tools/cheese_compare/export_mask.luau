-- Exports the game's finished-base cheese mask (CheeseMap.look(map).base, the field the "base"
-- view draws: inside where >= 0) for the cheese comparison (Astra 2026-11-30). Offline only:
--   python3 -I tests/offline/run.py tools/cheese_compare/export_mask.luau > mask.txt
-- Case "clean": the Studio test hook's clean cheese (one pinch on each of the 24 sauce cells'
-- centres), the pass behind the audit's stills. Case "missed": that pass with a patch left out. Prints "MASK <case> <side> <step>" then one
-- row per grid y (top first) of the node values, then "END".

local Shared = game:GetService("ReplicatedStorage").Shared
local CheeseMap = require(Shared.CheeseMap)
local PrepFood = require(Shared.PrepFood)

local cases = {}
do
	local pinches = {}
	for i = 1, PrepFood.SAUCE_CELLS do
		local c = PrepFood.centroids[i]
		table.insert(pinches, { x = c.x, y = c.y })
	end
	table.insert(cases, { name = "clean", pinches = pinches })
	-- "missed": the same pass with every pinch in the upper right (x > 0.15 and y > 0.15)
	-- left out, a deliberate player miss that a shaping change must keep visible.
	local missed = {}
	for _, p in pinches do
		if not (p.x > 0.15 and p.y > 0.15) then
			table.insert(missed, p)
		end
	end
	table.insert(cases, { name = "missed", pinches = missed })
end

local G = CheeseMap.G
for _, case in cases do
	local look = CheeseMap.look(CheeseMap.build(case.pinches))
	print(string.format("MASK %s %d %.4f variant=%s baseCoverage=%.3f gradeCoverage=%.3f pinches=%d", case.name, CheeseMap.SIDE, CheeseMap.GRID_STEP, look.variant, look.baseCoverage, look.measure.coverage, #case.pinches))
	for gy = G, -G, -1 do
		local row = table.create(CheeseMap.SIDE)
		for gx = -G, G do
			table.insert(row, string.format("%.4f", look.base[CheeseMap.index(gx, gy)]))
		end
		print(table.concat(row, " "))
	end
	print("END")
end
