-- Checks for the receipt's advice and the customer's matching line (audit MOT-01, v49:
-- "Explain the decisive mistake"). The receipt's first note names the hold that set the grade,
-- else the station with the largest weighted loss, with that station's own cause; the bake's
-- advice tells an early pull from a late one by the ticket's doneness; Service never takes the
-- cooking lesson's place unless it is the only loss; the customer names the same station and
-- cause. Words only: every grade, coin and score shown is the server's, unchanged. Run offline
-- with tests/offline/run.py or from the Studio command bar after a sync. Wording is a proposal.

local Client = game:GetService("StarterPlayer").StarterPlayerScripts.Client
local ResultLines = require(Client.ResultLines)
local ServeReaction = require(Client.ServeReaction)
local Config = require(game:GetService("ReplicatedStorage").Shared.Config)

local failures = {}
local passed = 0
local function check(name: string, got: any, want: any)
	if got == want then
		passed += 1
	else
		table.insert(failures, string.format("%s: got %s, want %s", name, tostring(got), tostring(want)))
	end
end
local function near(name: string, got: number, want: number)
	check(name .. string.format(" (%.4f vs %.4f)", got, want), math.abs(got - want) <= 1e-6, true)
end

local function part(score: number, notes: { string }?): any
	return { score = score, notes = notes or {} }
end
-- A served result in the server's shape (ShiftService's customer.result): split join.
local function result(overall: number, tip: number, over: { [string]: any }): any
	local r = { join = "split", overall = overall, tip = tip, wait = part(100), make = part(100), bake = part(100), cut = part(100) }
	for k, v in over do
		r[k] = v
	end
	return r
end

-- The receipt's note at phone size: never longer than the longest line it has shown (the
-- cheese advice before it was shortened on 23 Dec 2026).
local LONGEST = #"Next time, spread the raw cheese more evenly"
local BARE = "Spread cheese over the bare spots"
local EVEN = "Next time, spread the cheese more evenly."

-- One served order: the receipt's model and the customer's reaction, with the numbers checked
-- unchanged (grade, coins, the parts and Service are the result's own).
local function serve(name: string, r: any, cast: number?, cheeseSay: string?): (any, ServeReaction.Reaction)
	local m = ResultLines.model(r, "Test", cheeseSay)
	check(name .. ": grade unchanged", m.gradeText, string.format("%d%%", r.overall))
	check(name .. ": grade number unchanged", m.grade, r.overall)
	check(name .. ": coins unchanged", m.coins, r.tip)
	check(name .. ": Make unchanged", m.parts[1].score, r.make.score)
	check(name .. ": Bake unchanged", m.parts[2].score, r.bake.score)
	check(name .. ": Cut unchanged", m.parts[3].score, r.cut.score)
	check(name .. ": Service unchanged", m.service, r.wait.score)
	if m.notes[1] then
		check(name .. ": the note fits the receipt", #m.notes[1] <= LONGEST, true)
	end
	return m, ServeReaction.pick(r, m, cast, 1)
end

check("weights are the playtest 50 / 30 / 20", Config.Grade.weights.make == 0.5 and Config.Grade.weights.bake == 0.3 and Config.Grade.weights.cut == 0.2, true)
check("the split join", Config.Grade.join, "split")

------------------------------------------------------------------------------------------
-- The recorded phone example (capture 20): Make 84, Bake 14, Cut 100, Service 40, 66%, +7.
-- Losses 8, 25.8 and 0: Bake decides, though the cheese was the card's only line before.

local w = Config.Grade.weights
near("phone: Make loss", (100 - 84) * w.make, 8)
near("phone: Bake loss", (100 - 14) * w.bake, 25.8)
near("phone: Cut loss", (100 - 100) * w.cut, 0)
local phone = result(66, 7, {
	wait = part(40, { "Waited longer than they liked" }),
	make = part(84, { "Cheese patchy, with bare parts" }),
	bake = part(14, { "Baked 11s short of regular" }),
})
local m, re = serve("phone", phone, 1, BARE)
check("phone: Bake leads", m.lead, "bake")
check("phone: the advice", m.notes[1], "Wait for Regular bake before taking it out.")
check("phone: cheese kept after it", m.notes[2], BARE)
check("phone: the customer says underdone", re.line, "A little underdone for me.")
check("phone: same cause", re.problem, "under")
check("phone: pay row unchanged", m.pay, "+7 coins · Service 40")

------------------------------------------------------------------------------------------
-- The recorded iPad example (capture 43): Make 95, Bake 0, Cut 0, Service 92, 48%, +6.
-- Losses 2.5, 30 and 20: Bake decides, ahead of the uncut pizza; Well done was asked for.

local ipad = result(48, 6, {
	wait = part(92, { "Waited longer than they liked" }),
	make = part(95, { "Cheese patchy, with bare parts" }),
	bake = part(0, { "Baked 14s short of well" }),
	cut = part(0, { "The pizza wasn't cut" }),
})
m, re = serve("iPad", ipad, 1, EVEN)
check("iPad: Bake leads", m.lead, "bake")
check("iPad: the advice", m.notes[1], "Wait for Well done before taking it out.")
check("iPad: no raw cheese first", m.notes[1] ~= EVEN, true)
check("iPad: Marta says underdone", re.line, "A little underdone for me.")
check("iPad: same cause", re.problem, "under")
check("iPad: pay row unchanged", m.pay, "+6 coins · Service 92")

------------------------------------------------------------------------------------------
-- Too late and burnt: the opposite advice, the same cause on both.

m, re = serve("late", result(82, 10, { bake = part(40, { "Baked 8s past light" }) }), 2)
check("late: Bake leads", m.lead, "bake")
check("late: the advice", m.notes[1], "Take it out sooner, at Light bake.")
check("late: the customer", re.line, "A bit more done than I asked for.")
check("late: same cause", re.problem, "over")
m, re = serve("burnt", result(70, 8, { bake = part(0, { "Burnt" }) }), 1)
check("burnt: the advice", m.notes[1], "Burnt. Take it out at the ticket's bake.")
check("burnt: Marta's burnt line", re.line, ServeReaction.POOLS[1].burnt)
check("burnt: same cause", re.problem, "burnt")
for _, id in { "light", "regular", "well" } do
	for _, note in { "Baked 9s short of " .. id, "Baked 9s past " .. id } do
		local line = ResultLines.bakeLine(note) :: string
		check("advice fits the receipt: " .. note, #line <= LONGEST, true)
		check("advice has words for the customer: " .. note, ServeReaction.problem(line) ~= nil, true)
	end
end
check("burnt advice fits", #ResultLines.BAKE_BURNT <= LONGEST, true)
check("raw alone gives no direction", ResultLines.bakeLine("Still raw"), nil)

------------------------------------------------------------------------------------------
-- A cheese-led loss: Make costs most and cheese is its cause, so cheese still leads.

m, re = serve("cheese", result(82, 10, {
	make = part(70, { "Cheese patchy, with bare parts" }),
	bake = part(90, { "Baked 3s past regular" }),
}), 2, BARE)
check("cheese: Make leads", m.lead, "make")
check("cheese: the cheese advice", m.notes[1], BARE)
check("cheese: the customer", re.line, "The cheese missed a few spots.")
check("cheese: same cause", re.problem, "cheese")
-- A pizza that looks fully covered keeps the preparation line, and the customer names no
-- other station in its place.
m, re = serve("cheese, looks even", result(82, 10, {
	make = part(70, { "Cheese patchy, with bare parts" }),
	bake = part(90, { "Baked 3s past regular" }),
}), 2, EVEN)
check("looks even: the preparation line", m.notes[1], EVEN)
check("looks even: no bake complaint instead", re.problem, nil)

------------------------------------------------------------------------------------------
-- An undercut order: Cut costs most.

m, re = serve("undercut", result(86, 10, { cut = part(30, { "Made 1 cut, the order needed 2" }) }), 2)
check("undercut: Cut leads", m.lead, "cut")
check("undercut: the cut note", m.notes[1], "Made 1 cut, the order needed 2")
check("undercut: the customer", re.line, "I asked for more slices than this!")
check("undercut: same cause", re.problem, "slices")

------------------------------------------------------------------------------------------
-- A true capped score: the cheese ceiling held the grade (86 weighted) to 60, so it leads
-- although Bake's weighted loss (9) is larger than Make's (5).

local capped = result(60, 7, {
	weighted = 86,
	held = { name = "cheeseAmount", value = 60, note = "Not enough cheese on the dough" },
	make = part(90, { "Not enough cheese on the dough: grade held to 60" }),
	bake = part(70, { "Baked 5s short of regular" }),
})
m, re = serve("capped", capped, 2)
check("capped: the hold leads", m.lead, "held")
check("capped: the hold's problem, not its formula", m.notes[1], "Not enough cheese on the dough")
check("capped: the bake still listed", m.notes[2], "Baked 5s short of regular")
check("capped: the customer", re.line, "Could use more cheese.")
check("capped: same cause", re.problem, "cheese")

------------------------------------------------------------------------------------------
-- A perfect pizza: praise, no correction.

m, re = serve("perfect", result(100, 12, {}), 1)
check("perfect: no notes", #m.notes, 0)
check("perfect: nothing leads", m.lead, nil)
check("perfect: Marta's praise", re.line, ServeReaction.POOLS[1].excellent)
check("perfect: pleased", re.mood, "pleased")
check("perfect: nothing named", re.problem, nil)

------------------------------------------------------------------------------------------
-- Service: only when it is the only loss, and never in the cooking lesson's place.

m, re = serve("wait only", result(100, 11, { wait = part(55, { "Waited longer than they liked" }) }), 2)
check("wait only: Service leads", m.lead, "wait")
check("wait only: the wait note", m.notes[1], "Waited longer than they liked")
check("wait only: pay row", m.pay, "+11 coins · Service 55")
check("wait only: the grade is untouched, so praise", re.line, ServeReaction.POOLS[2].excellent)
m, re = serve("wait and bake", result(85, 9, {
	wait = part(40, { "Waited longer than they liked" }),
	bake = part(50, { "Baked 7s short of well" }),
}), 2)
check("wait and bake: Bake leads", m.lead, "bake")
check("wait and bake: the advice", m.notes[1], "Wait for Well done before taking it out.")
check("wait and bake: the wait kept after", table.find(m.notes, "Waited longer than they liked") ~= nil, true)
check("wait and bake: the customer names the bake", re.problem, "under")

local report = string.format("result advice checks: %d passed, %d failed", passed, #failures)
if #failures > 0 then
	error(report .. "\n" .. table.concat(failures, "\n"))
end
return report
