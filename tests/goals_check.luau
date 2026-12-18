-- Checks for the shop's stars (Goals): a star counts only when all its goals are met and every
-- star before it is earned; counts never read past what a goal needs; a snapshot with nothing in
-- it is a new game. Pure. Run offline with tests/offline/run.py, or in Studio after a sync.

local Shared = game:GetService("ReplicatedStorage").Shared
local Goals = require(Shared.Goals)
local Progression = require(Shared.Progression)

local failures = {}
local passed = 0
local function check(name: string, got: any, want: any)
	if got == want then
		passed += 1
	else
		table.insert(failures, string.format("%s: got %s, want %s", name, tostring(got), tostring(want)))
	end
end

local function snap(days: number, served: number, level: number, owned: { string }): any
	local upgrades = {}
	for _, u in Progression.Upgrades do
		upgrades[u.id] = table.find(owned, u.id) ~= nil
	end
	return { profile = { shiftsCompleted = days }, progress = { served = served, level = level, upgrades = upgrades } }
end
local function at(...: any): Goals.Progress
	return Goals.progress(Goals.fromSnapshot(snap(...)))
end

local p = Goals.progress(Goals.fromSnapshot({}))
check("new game: no stars", p.stars, 0)
check("new game: star 1 next", p.next and p.next.star, 1)
p = at(1, 1, 1, {})
check("first day done: one star", p.stars, 1)
check("first day done: star 2 next", p.next and p.next.name, "Not falling apart")
check("first day done: four goals", p.next and #p.next.lines, 4)
check("pizzas: 1 of 15", p.next and p.next.lines[1].have, 1)
check("an upgrade not owned counts 0", p.next and p.next.lines[3].have, 0)

p = at(9, 40, 5, { "tipJar", "bench" })
local lines = (p.next :: any).lines
check("count stops at the need", lines[1].have, lines[1].need)
check("pizzas met", lines[1].done, true)
check("oven not fixed", lines[2].done, false)
check("two things bought", lines[3].have, 2)
check("level met", lines[4].done, true)
check("still one star", p.stars, 1)

p = at(9, 40, 5, { "tipJar", "bench", "secondOven" })
check("star 2: the oven counts as a thing bought", p.stars, 2)
check("every star in the list: nothing next", p.next, nil)
p = at(0, 40, 5, { "tipJar", "bench", "secondOven" })
check("a star counts only after the one before it", p.stars, 0)
check("never more stars than places", #Goals.Stars <= Goals.MAX, true)

-- Every goal can be met with what the game has: no goal asks for more things than are sold.
check("three things can be bought", #Progression.Upgrades >= 3, true)

local report = string.format("goals checks: %d passed, %d failed", passed, #failures)
if #failures > 0 then
	error(report .. "\n" .. table.concat(failures, "\n"))
end
return report
