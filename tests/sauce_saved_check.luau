-- Saving sauce (Lawson 2026-12-01: "if the player manages to perfectly cover the pizza with two
-- scoops instead of three, it should let it pass you on to the next cheese round and should give
-- you a slight bonus"). MakeSauce.saved: fewer ladles than Config.Sauce.targetPours whose
-- coverage, against half an even layer of the sauce poured, reaches savedCover with no spill
-- note count as the full amount (no "Not enough sauce", no amount ceiling) and add savedBonus to
-- the order grade (Scoring.order, capped at 100, never past a hold). Prints the before / after table the hand-off quotes, with
-- the earlier rule computed by switching saving off (savedCover above 1). Lawson 2026-12-02
-- (option B): a pass saves only when the picture draws at least savedSolid of the pizza as solid
-- sauce, so two ladles that still show dotted patches are graded as two ladles.

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local MakeCheese = require(Shared.MakeCheese)
local MakeDough = require(Shared.MakeDough)
local MakeSauce = require(Shared.MakeSauce)
local PrepFood = require(Shared.PrepFood)
local Recipes = require(Shared.Recipes)
local Scoring = require(Shared.Scoring)

local failures = {}
local passed = 0
local report = {}
local function check(name: string, got: any, want: any)
	if got == want then
		passed += 1
	else
		table.insert(failures, string.format("%s: got %s, want %s", name, tostring(got), tostring(want)))
	end
end
local function P(x: number, y: number)
	return { x = x, y = y }
end
local function circle(r: number): { any }
	local out = {}
	for i = 0, 40 do
		local a = 2 * math.pi * i / 40
		out[i + 1] = P(r * math.cos(a), r * math.sin(a))
	end
	return out
end
local function sauceOf(pours: { any }, spreads: { { any } }): any
	local actions = {}
	for _, p in pours do
		table.insert(actions, { kind = "pour", x = p.x, y = p.y })
	end
	for _, s in spreads do
		table.insert(actions, { kind = "spread", points = s })
	end
	return { actions = actions }
end
local function ring(n: number, r: number): { any }
	local out = {}
	for k = 0, n - 1 do
		local a = math.pi / 2 + k * 2 * math.pi / n
		table.insert(out, P(r * math.cos(a), r * math.sin(a)))
	end
	return out
end

local cfg = Config.Sauce
check("proposal: savedCover 0.9 (bareBelow)", cfg.savedCover, cfg.bareBelow)
check("proposal: savedBonus 2", cfg.savedBonus, 2)
check("Lawson's option B: the picture must show 90% solid", cfg.savedSolid, 0.9)
check("unchanged: targetPours 3", cfg.targetPours, 3)

-- Clean Make parts around the sauce (grade_check's fixtures): a floured dough rolled 90/0/90
-- and one pinch on each of the 24 cell centroids.
local function line(deg: number): any
	local a = math.rad(deg)
	return { x1 = -1.2 * math.cos(a), y1 = -1.2 * math.sin(a), x2 = 1.2 * math.cos(a), y2 = 1.2 * math.sin(a) }
end
local function cleanDough(): any
	local m = MakeDough.new()
	local grid = {}
	for gx = -7, 7 do
		local stroke = {}
		for gy = -7, 7 do
			local p = P(gx * 0.15, gy * 0.15)
			if p.x * p.x + p.y * p.y <= 0.76 * 0.76 then
				table.insert(stroke, p)
			end
		end
		table.insert(grid, stroke)
	end
	m.flour = grid
	m.placed = true
	for _, deg in { 90, 0, 90 } do
		table.insert(m.strokes, line(deg))
	end
	return m
end
local strokes = {}
for i = 1, 24 do
	strokes[i] = { PrepFood.centroids[i] }
end
local function grade(score: number): any
	return { score = score, notes = {} }
end

local spreads = { circle(0.2), circle(0.4), circle(0.6), circle(0.75) }
local records = {
	{ "three ladles, spread (today's clean)", sauceOf(ring(3, 0.4), { circle(0.3), circle(0.5), circle(0.7) }) },
	{ "three ladles, spread wide", sauceOf(ring(3, 0.4), spreads) },
	{ "two ladles, spread wide", sauceOf(ring(2, 0.4), spreads) },
	{ "two ladles, spread (three circles)", sauceOf(ring(2, 0.4), { circle(0.3), circle(0.5), circle(0.7) }) },
	{ "two ladles, spread densely", sauceOf(ring(2, 0.4), { circle(0.15), circle(0.3), circle(0.45), circle(0.6), circle(0.72) }) },
	{ "two ladles near the centre, spread", sauceOf({ P(0.2, 0), P(-0.2, 0) }, { circle(0.3), circle(0.5), circle(0.7) }) },
	{ "two ladles, barely spread", sauceOf(ring(2, 0.4), { circle(0.4) }) },
	{ "two ladles, spread to the crust", sauceOf(ring(2, 0.4), { circle(0.2), circle(0.4), circle(0.6), circle(0.75), circle(0.88) }) },
	{ "one ladle, spread wide", sauceOf({ P(0, 0) }, spreads) },
}

local function run(sauce: any): (any, any, any)
	local make = cleanDough()
	make.sauce = sauce
	make.cheese = { strokes = strokes }
	local m = Scoring.make(Recipes.ById.cheese, make, {})
	local o = Scoring.order(grade(100), m, grade(100), grade(100))
	return MakeSauce.grade(sauce), m, o
end

-- The fixture's cheese (real coverage 0.699) holds every order at 93, so a second column pins
-- the cheese's coverage credit to full (as grade_check does) to show the sauce's own effect.
local function pinned(sauce: any): (any, any)
	local keep = Config.Cheese.coverageFull
	Config.Cheese.coverageFull = 0.69
	local _, _, o = run(sauce)
	local keepCover = cfg.savedCover
	cfg.savedCover = 2
	local _, _, o0 = run(sauce)
	cfg.savedCover = keepCover
	Config.Cheese.coverageFull = keep
	return o0, o
end
table.insert(report, "| Sauce record | Ladles | Coverage | Picture solid | Saved | Sauce before > after | Notes after | Order before > after | Order, cheese credit pinned full |")
table.insert(report, "|---|---|---|---|---|---|---|---|---|")
local savedAny = false
for _, rec in records do
	local name, sauce = rec[1], rec[2]
	local keep = cfg.savedCover
	cfg.savedCover = 2 -- the earlier rule: saving switched off
	local g0, _, o0 = run(sauce)
	cfg.savedCover = keep
	local g1, m1, o1 = run(sauce)
	local saved = g1.detail.saved
	local solid = MakeSauce.pictureSolid((MakeSauce.replay(sauce)))
	if saved then
		check(name .. ": saved only when the picture shows it covered", solid >= cfg.savedSolid, true)
		savedAny = true
		check(name .. ": counts as the full amount", g1.detail.amount, 1)
		check(name .. ": no 'Not enough sauce'", table.find(g1.notes, "Not enough sauce"), nil)
		check(name .. ": bonus in the order", o1.bonus, cfg.savedBonus)
		check(name .. ": order = min(100, weighted + bonus) when not held", o1.grade, if o1.held then o1.grade else math.min(100, o1.weighted + cfg.savedBonus))
		check(name .. ": no amount ceiling", (function()
			for _, c in m1.detail.ceilings do
				if c.name == "sauceAmount" then
					return false
				end
			end
			return true
		end)(), true)
	else
		check(name .. ": unchanged sauce", g1.score, g0.score)
		check(name .. ": unchanged order", o1.grade, o0.grade)
		check(name .. ": no bonus", o1.bonus, 0)
	end
	check(name .. ": saving never lowers a grade", o1.grade >= o0.grade, true)
	local p0, p1 = pinned(sauce)
	check(name .. ": pinned, saving never lowers a grade", p1.grade >= p0.grade, true)
	table.insert(report, string.format("| %s | %d | %.3f | %.2f | %s | %d > %d | %s | %d > %d%s | %d > %d%s |", name, g1.detail.pours, g1.detail.coverage, solid, if saved then "yes" else "no", g0.score, g1.score, if #g1.notes > 0 then table.concat(g1.notes, "; ") else "none", o0.grade, o1.grade, if o1.held then " (held)" else "", p0.grade, p1.grade, if p1.held then " (held)" else ""))
end
check("at least one two-ladle record saves sauce", savedAny, true)
check("one ladle never saves", MakeSauce.isSaved(records[#records][2]), false)
check("three ladles never 'save'", MakeSauce.isSaved(records[1][2]), false)

-- The bonus never lifts past 100, nor past a hold.
local full = { score = 100, notes = {}, detail = { sauce = { detail = { saved = true } }, ceilings = {} } }
check("bonus capped at 100", Scoring.order(grade(100), full, grade(100), grade(100)).grade, 100)
local heldMake = { score = 90, notes = {}, detail = { sauce = { detail = { saved = true } }, ceilings = { { name = "cheeseCover", value = 70, note = "x" } } } }
check("bonus never lifts past a hold", Scoring.order(grade(100), heldMake, grade(100), grade(100)).grade, 70)

for _, l in report do
	print("  " .. l)
end
local summary = string.format("sauce saved checks: %d passed, %d failed", passed, #failures)
if #failures > 0 then
	error(summary .. "\n" .. table.concat(failures, "\n"))
end
return summary
