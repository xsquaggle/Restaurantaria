-- Checks the cheese's words (CheeseAdvice, Astra's QA of the Batch 1 build, 2026-12-01): the
-- result card keeps the bare-spot line for a visible miss and gives a preparation line for a
-- pizza that looks fully covered; during Make the guidance says where a visible miss is, or to
-- spread more evenly, and nothing before enough cheese is down. Presentation only: the grades
-- are checked unchanged here too. Run offline (tests/offline/run.py) or from Studio's Edit VM.

local Shared = game:GetService("ReplicatedStorage").Shared
local Client = game:GetService("StarterPlayer").StarterPlayerScripts.Client
local CheeseAdvice = require(Client.CheeseAdvice)
local CheeseMap = require(Shared.CheeseMap)
local CheeseProofs = require(Shared.CheeseProofs)
local MakeCheese = require(Shared.MakeCheese)
local PrepFood = require(Shared.PrepFood)
local G = require(Shared.PrepGeometry)

-- These checks were worked by hand at the plan's weights (coverage credit = coverage), so they
-- hold Config.Cheese.coverageFull at 1; the game's default is 0.8 since 23 Dec 2026 (Lawson,
-- 2026-12-20), which sauce_cheese_check's last section checks. The default is put back at the
-- end: the offline run keeps one Config for every check.
local coverageFullDefault = require(game:GetService("ReplicatedStorage").Shared.Config).Cheese.coverageFull
require(game:GetService("ReplicatedStorage").Shared.Config).Cheese.coverageFull = 1

local failures = {}
local passed = 0
local function check(name: string, got: any, want: any)
	if got == want then
		passed += 1
	else
		table.insert(failures, string.format("%s: got %s, want %s", name, tostring(got), tostring(want)))
	end
end

local function grade(pinches: { any }): any
	local strokes = {}
	for _, p in pinches do
		table.insert(strokes, { p })
	end
	return MakeCheese.grade({ strokes = strokes })
end

-- The Studio hook's clean pass (one pinch on each sauce cell's centre) and the comparison
-- sheet's saved missed patch (that pass without its pinches at x > 0.15 and y > 0.15:
-- tools/cheese_compare; dough-local y points down on screen, so the patch is at the bottom
-- right in the game).
local clean = {}
for i = 1, PrepFood.SAUCE_CELLS do
	local c = PrepFood.centroids[i]
	table.insert(clean, { x = c.x, y = c.y })
end
local missed = {}
for _, p in clean do
	if not (p.x > 0.15 and p.y > 0.15) then
		table.insert(missed, p)
	end
end
local round = G.shape(0.95, 0.95, 0)

-- Grades unchanged (the pinned numbers of PR 3's comparison).
local gc, gm = grade(clean), grade(missed)
check("clean: Cheese 88", gc.score, 88)
check("clean: ceiling 93", gc.detail.ceiling, 93)
check("missed: Cheese 74", gm.score, 74)
check("missed: ceiling 80", gm.detail.ceiling, 80)

-- The clean pass looks fully covered: no visible miss, the preparation line.
local lc = CheeseAdvice.look(clean)
check("clean: no visible miss", CheeseAdvice.visibleMiss(lc), false)
check("clean: result line", CheeseAdvice.resultLine(lc), CheeseAdvice.EVEN_RESULT)
check("clean: Make line", CheeseAdvice.makeLine(clean, round), CheeseAdvice.EVEN_MAKE)

-- The missed patch shows: the bare-spot line, and Make says where.
local lm = CheeseAdvice.look(missed)
check("missed: visible miss", CheeseAdvice.visibleMiss(lm), true)
check("missed: result line", CheeseAdvice.resultLine(lm), CheeseAdvice.BARE_RESULT)
check("missed: Make line", CheeseAdvice.makeLine(missed, round), "Bare patch at the bottom right: shake cheese there")

-- Slice 8a's proofs.
local function proof(name: string): any
	return CheeseProofs.pinches(name)
end
check("even proof: no visible miss", CheeseAdvice.visibleMiss(CheeseAdvice.look(proof("even"))), false)
check("even proof: nothing to say during Make", CheeseAdvice.makeLine(proof("even"), round), nil)
check("half-bare proof: visible miss", CheeseAdvice.visibleMiss(CheeseAdvice.look(proof("miss"))), true)
check("half-bare proof: the bare side named", CheeseAdvice.makeLine(proof("miss"), round), "Bare patch on the right: shake cheese there")
check("heavy pile: visible miss (its bare ring and hole)", CheeseAdvice.visibleMiss(CheeseAdvice.look(proof("pile"))), true)

-- Too little cheese down yet: no coverage line (the shaker prompts cover that).
local few = {}
for i = 1, 10 do
	table.insert(few, clean[i])
end
check("few pinches: no coverage line", CheeseAdvice.makeLine(few, round), nil)

-- Directions as seen on screen (y down).
check("where: middle", CheeseAdvice.where(round, 0.05, 0.05), "in the middle")
check("where: top", CheeseAdvice.where(round, 0, -0.5), "at the top")
check("where: bottom left", CheeseAdvice.where(round, -0.4, 0.4), "at the bottom left")

require(game:GetService("ReplicatedStorage").Shared.Config).Cheese.coverageFull = coverageFullDefault
local summary = string.format("cheese advice checks: %d passed, %d failed", passed, #failures)
if #failures > 0 then
	error(summary .. "\n" .. table.concat(failures, "\n"))
end
return summary
