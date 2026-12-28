-- Checks for the three pizza-making notes of 28 Dec 2026 (Lawson, after playing the flow):
-- "Could the cut result explain what went wrong, such as bad cuts, rather than only showing the
-- score?", "I'd like feedback such as "Great job" to pop up if I let go at a lower amount while
-- sprinkling cheese" and "could the scoop be visible beforehand". The cut's reason (Scoring.cut's
-- faults, CutAdvice, ResultLines.said, GradePlan's second line), the cheese's cheers and footer
-- (CheeseCoach), and where the scoop rests (StationLayout). Words and places only: no score,
-- grade or coin is changed by any of it. How it looks is for Studio.

local Client = game:GetService("StarterPlayer").StarterPlayerScripts.Client
local Shared = game:GetService("ReplicatedStorage").Shared
local CheeseCoach = require(Client.CheeseCoach)
local CutAdvice = require(Client.CutAdvice)
local GradePlan = require(Client.GradePlan)
local ResultLines = require(Client.ResultLines)
local StationLayout = require(Client.StationLayout)
local Config = require(Shared.Config)
local Scoring = require(Shared.Scoring)

local failures = {}
local passed = 0
local function check(name: string, got: any, want: any)
	if got == want then
		passed += 1
	else
		table.insert(failures, string.format("%s: got %s, want %s", name, tostring(got), tostring(want)))
	end
end

-- A cut through the point `off` from the middle, at `deg`; s, c: its straightness and completeness.
local function line(deg: number, off: number?, s: number?, c: number?): any
	local a, d = math.rad(deg), off or 0
	local nx, ny = -math.sin(a) * d, math.cos(a) * d
	return { x1 = nx - math.cos(a), y1 = ny - math.sin(a), x2 = nx + math.cos(a), y2 = ny + math.sin(a), straightness = s or 1, completeness = c or 1 }
end

------------------------------------------------------------------------------------------
-- The cut's faults and their words.

local good = Scoring.cut(4, { line(0), line(90) })
check("clean cut: full marks", good.score, 100)
check("clean cut: no faults", #good.detail.faults, 0)
check("clean cut: no line", CutAdvice.line(good), nil)
check("clean cut: no tag", CutAdvice.tag(good), nil)

local wobbly = Scoring.cut(4, { line(0, 0, 0.2), line(90, 0, 0.2) })
check("wobbly: named with its number", CutAdvice.line(wobbly), "Cut: 2 wobbly cuts")
check("wobbly: tag", CutAdvice.tag(wobbly), "2 wobbly cuts")
local short = Scoring.cut(4, { line(0, 0, 1, 0.3), line(90) })
check("short: said in full when alone", CutAdvice.line(short), "Cut: 1 cut stopped short of the crust")
check("short: tag", CutAdvice.tag(short), "1 cut short")
local uneven = Scoring.cut(4, { line(0), line(35) })
check("uneven: said in full when alone", CutAdvice.line(uneven), "Cut: the slices came out uneven")
check("uneven: tag", CutAdvice.tag(uneven), "uneven slices")
local off = Scoring.cut(4, { line(0, 0.5), line(90) })
check("off centre: tag", CutAdvice.tag(off), "1 off centre")

-- A missing cut is said first, whatever else cost more (seen in Studio on 28 Dec: the guest asked
-- for more slices while the card spoke of the other two faults).
local missing = Scoring.cut(6, { line(0, 0.4, 0.2), line(90, 0.4, 0.2) })
check("missing cut: first", string.find(CutAdvice.line(missing) or "", "Cut: 2 cuts made, 3 needed", 1, true), 1)
check("missing cut: tag", CutAdvice.tag(missing), "2 of 3 cuts")
check("ranked: the count leads", CutAdvice.ranked({ detail = { faults = { { kind = "wobble", count = 1, cost = 20 }, { kind = "count", count = 1, cost = 4, of = 2 } } } })[1].kind, "count")

-- Served whole, and shapes the client may meet.
local whole = Scoring.cut(6, {})
check("uncut: says something", CutAdvice.line(whole) ~= nil, true)
check("uncut: tag", CutAdvice.tag(whole), "not cut")
check("no cut: no line", CutAdvice.line(nil), nil)
check("no cut: no tag", CutAdvice.tag(nil), nil)
check("an older result with notes only", CutAdvice.line({ score = 60, notes = { "2 cuts were crooked" } }), "Cut: 2 cuts were crooked")

-- Whatever the player does, a cut that lost real points gives a reason, in at most two faults,
-- and never one that cost less than the smallest worth naming.
do
	-- A small generator of its own: the offline runner has no Random.
	local seed = 28
	local function between(a: number, b: number): number
		seed = (seed * 48271) % 2147483647
		return a + (b - a) * seed / 2147483647
	end
	local silent, uncounted, long, cheap, unsorted, longest = 0, 0, 0, 0, 0, 0
	for _ = 1, 4000 do
		local slices = ({ 4, 6, 8 })[math.floor(between(1, 3.999))]
		local need = slices / 2
		local n = math.max(1, need + (if between(0, 1) < 0.2 then math.floor(between(-1, 1.999)) else 0))
		local mess = between(0, 1)
		local lines = {}
		for i = 1, n do
			lines[i] = line((i - 1) * 180 / n + between(-25, 25) * mess, between(-0.5, 0.5) * mess, 1 - between(0, 1) * mess, 1 - 0.7 * between(0, 1) * mess)
		end
		local cut = Scoring.cut(slices, lines)
		local said = CutAdvice.line(cut)
		if cut.score <= 85 and not said then
			silent += 1
		end
		if n ~= need and not string.find(said or "", "needed", 1, true) then
			uncounted += 1
		end
		if said then
			longest = math.max(longest, #said)
			local _, commas = string.gsub(said, ", ", "")
			-- "2 cuts made, 3 needed" has a comma of its own.
			if commas > 2 then
				long += 1
			end
		end
		local last = math.huge
		for _, fault in cut.detail.faults do
			-- A wrong count, and the one reason a low score is given when no fault stands out, may.
			if fault.cost < Config.Cut.noteMinPoints - 0.06 and fault.kind ~= "count" and #cut.detail.faults > 1 then
				cheap += 1
			end
			if fault.cost > last then
				unsorted += 1
			end
			last = fault.cost
		end
	end
	check("a cut of 85 or less always says why", silent, 0)
	check("a wrong number of cuts is always said", uncounted, 0)
	check("never more than two faults", long, 0)
	check("no fault too small to matter", cheap, 0)
	check("the server's faults are costliest first", unsorted, 0)
	check("the line stays short (" .. longest .. ")", longest <= 60, true)
end

------------------------------------------------------------------------------------------
-- What the card and the receipt say with it.

local function part(score: number, notes: { string }?): any
	return { score = score, notes = notes or {} }
end
local function model(over: { [string]: any }): any
	local r = { join = "split", overall = 80, tip = 9, wait = part(100), make = part(100), bake = part(100), cut = part(100) }
	for k, v in over do
		r[k] = v
	end
	return ResultLines.model(r, "Test")
end
do
	local a, b = ResultLines.said(model({ cut = wobbly }))
	check("the cut alone: its reason is the advice", a, "Cut: 2 wobbly cuts")
	check("the cut alone: said once", b, "")
	local m = model({ bake = part(20, { "Baked 7s short of well" }), cut = wobbly })
	a, b = ResultLines.said(m)
	check("another mistake leads: it is still the advice", a, m.notes[1])
	check("another mistake leads: the cut has its own line", b, "Cut: 2 wobbly cuts")
	check("the receipt's tag", m.cutTag, "2 wobbly cuts")
	a, b = ResultLines.said(model({}))
	check("nothing wrong: nothing said", a .. b, "")
end

-- The second line on the card: its beat, its room, and nothing moved without it.
for party = 0, 3 do
	local plain, with = GradePlan.timeline(4, 5, party), GradePlan.timeline(4, 5, party, true)
	check("party " .. party .. ": the reason follows the advice", with.cut > with.note, true)
	check("party " .. party .. ": and is written before the card can leave", with.cut + GradePlan.ROLL <= with.ready, true)
	check("party " .. party .. ": the card stands longer for it", with.leave - with.ready > plain.leave - plain.ready, true)
	for _, key in { "ring", "hit", "stampHit", "parts", "note" } do
		check("party " .. party .. ": the " .. key .. " beat is where it was", with[key], plain[key])
	end
end
for _, room in { { h = 316, floor = 251, compact = true }, { h = 280, floor = 224, compact = true }, { h = 595, floor = 499, compact = false }, { h = 1022, floor = 914, compact = false } } do
	local name = string.format("room %d: ", room.h)
	local one = GradePlan.fitBadge(room.h, room.floor, room.compact, 1, 1, 1)
	local two = GradePlan.fitBadge(room.h, room.floor, room.compact, 1, 1, 1, 1)
	check(name .. "the badge never grows for a second line", two <= one, true)
	local S = GradePlan.stack(two, room.compact, 1, 1, 1, 1)
	check(name .. "the second line clears the first", S.cutY - S.cutH / 2 >= S.adviceY + S.adviceH / 2, true)
	check(name .. "the words keep their floor", S.advice >= (if room.compact then 14 else 18), true)
	local only = GradePlan.stack(two, room.compact, 1, 1, 1)
	check(name .. "one line lies where the first of two does", math.abs(only.adviceY - S.adviceY) <= 2, true)
	check(name .. "both end above the tabs", GradePlan.MARGIN + two * 0.5 + S.bottom <= room.floor + GradePlan.BAR, true)
end

------------------------------------------------------------------------------------------
-- The cheese's cheers: never more than the grade will say, never for too much.

check("cheer: 84", (CheeseCoach.cheer(84, 20) :: any).word, "NICE!")
check("cheer: 85", (CheeseCoach.cheer(85, 21) :: any).word, "GREAT JOB!")
check("cheer: 70", (CheeseCoach.cheer(70, 17) :: any).word, "NICE!")
check("cheer: 69 is not cheered", CheeseCoach.cheer(69, 17), nil)
check("cheer: too much cheese is not", CheeseCoach.cheer(88, Config.Cheese.manyAbove + 1), nil)
for score = 0, 100 do
	local cheer = CheeseCoach.cheer(score, 22)
	if cheer then
		check("cheer at " .. score .. ": the grade would say GOOD! or better", GradePlan.band(score).party >= cheer.party, true)
	end
end
check("footer: a thin start", CheeseCoach.short(30, 6), CheeseCoach.KEEP)
check("footer: nearly there", CheeseCoach.short(75, 18), CheeseCoach.MORE)
check("footer: silent once the amount is right", CheeseCoach.short(82, Config.Cheese.fewBelow), nil)
check("pinches: only those on the pizza count", CheeseCoach.inside({ { x = 0, y = 0 }, { x = 0.5, y = 0.5 }, { x = 0.99, y = 0.3 } }), 2)
for _, art in CheeseCoach.BITS do
	check("the cheese's own picture: " .. art, (require(Shared.Assets) :: any).get(art) ~= nil, true)
end

------------------------------------------------------------------------------------------
-- The scoop at rest: its bowl in the flour, its handle over the rim, on every crock size.
for _, side in { 63, 112, 180, 254 } do
	local canvas = side * 1.1
	local R = StationLayout.scoopRest(side, canvas)
	check("crock " .. side .. ": the bowl lies in the flour", math.sqrt(R.x * R.x + R.y * R.y) < side * 0.2, true)
	local reach = math.sqrt(R.endX * R.endX + R.endY * R.endY)
	check("crock " .. side .. ": the handle comes over the rim", reach > side * 0.4 and reach < side * 0.75, true)
	check("crock " .. side .. ": toward the player's lower right", R.endX > 0 and R.endY > 0, true)
end

local report = string.format("pizza notes checks: %d passed, %d failed", passed, #failures)
if #failures > 0 then
	error(report .. "\n" .. table.concat(failures, "\n"))
end
return report
