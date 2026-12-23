-- Cheese: choosing the shaker is separate from pouring (Lawson 2026-10-28, real mouse: the
-- cheese poured all over the table as soon as the drag left the bowl; Astra r19 R19-03). The
-- Make station now picks the shaker up with a tap or drag on the bowl, which pours nothing, and
-- pours only during a fresh press on the board (MakeCheese.pour). Deterministic pointer paths
-- on a full round dough (dough-local = pizza-local), sent through the server's own batch check
-- (MakeCheese.validate / add). The "before" rows replay the slice 6 rule (a press on the bowl
-- sprinkled along the whole drag, PrepFood.sampler, kept within PINCH_REACH) and are checked as
-- showing the fault. The three proofs of Astra's shaker rule (even, large miss, heavy pile) are
-- recorded with the current grade, which slice 7a leaves alone (its count and spread terms let a
-- pile or a ring score high: Lawson's call, see the hand-off).

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local PrepFood = require(Shared.PrepFood)
local MakeCheese = require(Shared.MakeCheese)
local MakeDough = require(Shared.MakeDough)

-- These checks were worked by hand at the plan's weights (coverage credit = coverage), so they
-- hold Config.Cheese.coverageFull at 1; the game's default is 0.8 since 23 Dec 2026 (Lawson,
-- 2026-12-20), which sauce_cheese_check's last section checks. The default is put back at the
-- end: the offline run keeps one Config for every check.
local coverageFullDefault = require(game:GetService("ReplicatedStorage").Shared.Config).Cheese.coverageFull
require(game:GetService("ReplicatedStorage").Shared.Config).Cheese.coverageFull = 1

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
local function note(line: string)
	table.insert(report, line)
end

local has = type(MakeCheese.pour) == "function"
check("the pour is shared logic (MakeCheese.pour)", has, true)
check("the timed flow is gone (no flowTime, no tick)", Config.Cheese.flowTime == nil and (not has or (MakeCheese.pour() :: any).tick == nil), true)
check("proposal: move slack", Config.Cheese.moveSlack, 0.03)

local EDGE = MakeDough.BOARD_EDGE
local DT = 1 / 60
local function P(x: number, y: number)
	return { x = x, y = y }
end
local function walk(path: { any }, to: any, step: number)
	local from = path[#path]
	local dx, dy = to.x - from.x, to.y - from.y
	local n = math.max(1, math.ceil(math.sqrt(dx * dx + dy * dy) / step))
	for i = 1, n do
		table.insert(path, P(from.x + dx * i / n, from.y + dy * i / n))
	end
end
local function onBoard(q: any): boolean
	return q.x * q.x + q.y * q.y <= EDGE * EDGE
end

-- One held pour after the shaker was chosen: the pointer visits `path` one sample a frame, then
-- stays still for `still` seconds; returns the pinches, in order.
local function pourAlong(path: { any }, still: number?): { any }
	local out = {}
	if not has then
		return out
	end
	local pour = MakeCheese.pour()
	local now = 0
	local function add(list: { any })
		for _, p in list do
			table.insert(out, p)
		end
	end
	add(pour.press(path[1], onBoard(path[1]), now))
	for i = 2, #path do
		now += DT
		add(pour.move(path[i], onBoard(path[i]), now))
	end
	-- Held still: the pointer reports the same place every frame.
	local stop = now + (still or 0)
	while now < stop - 1e-9 do
		now += DT
		add(pour.move(path[#path], onBoard(path[#path]), now))
	end
	return out
end

-- Stores pinches as the station sends them: batches of batchSize through the server's check.
-- As the Make station sends a pour (emitCheese): pinches past the dough's edge
-- (PrepFood.PINCH_REACH, the edge since slice 8a) land nothing and use no supply, and the
-- pinches after such a gap go out as a new stroke.
local function split(stroke: { any }): { { any } }
	local out, cur = {}, {}
	for _, p in stroke do
		if p.x * p.x + p.y * p.y > PrepFood.PINCH_REACH * PrepFood.PINCH_REACH then
			if #cur > 0 then
				table.insert(out, cur)
				cur = {}
			end
		else
			table.insert(cur, p)
		end
	end
	if #cur > 0 then
		table.insert(out, cur)
	end
	return out
end
local function store(pours: { { any } }): (any, number)
	local cheese = { strokes = {} }
	local refused = 0
	local strokes = {}
	for _, pour in pours do
		for _, part in split(pour) do
			table.insert(strokes, part)
		end
	end
	for _, stroke in strokes do
		local first = true
		local i = 1
		while i <= #stroke do
			local batch = {}
			while #batch < Config.Cheese.batchSize and i <= #stroke do
				table.insert(batch, stroke[i])
				i += 1
			end
			local clean, newStroke = MakeCheese.validate(cheese, { newStroke = first, points = batch })
			if clean then
				MakeCheese.add(cheese, clean, newStroke)
				first = false
			else
				refused += 1
			end
		end
	end
	return cheese, refused
end

------------------------------------------------------------------------------------------
-- 1. Choosing and carrying the shaker pours nothing. The bowl sits left of the board (pizza-local
-- x = -2.4); the drag carries it across the table onto the pizza and sweeps it.

local carryPath = { P(-2.4, 0.2) }
walk(carryPath, P(-0.9, 0), 0.05)
walk(carryPath, P(0.6, 0.3), 0.05)
-- Before (slice 6): the press on the bowl started the sprinkle, so it poured along the way.
local before = {}
do
	local sampler = PrepFood.sampler()
	for _, q in carryPath do
		for _, p in sampler.feed(q) do
			if p.x * p.x + p.y * p.y <= 1.5 ^ 2 then -- the slice 6 reach (PINCH_REACH was 1.5)
				table.insert(before, p)
			end
		end
	end
end
local beforeOff = 0
for _, p in before do
	if p.x * p.x + p.y * p.y > 0.95 * 0.95 then
		beforeOff += 1
	end
end
check("before (slice 6): the carry poured on the table", beforeOff > 0, true)
-- After: the carry is not a pour at all (the station never makes one for it); a pour whose press
-- lands off the board pours nothing, and dragging it onto the pizza does not start it.
local fromBowl = pourAlong(carryPath)
check("after: a press off the board pours nothing, even dragged onto the pizza", #fromBowl, 0)
note(string.format("carry from the bowl across the table: before %d pinches (%d off the dough); after 0", #before, beforeOff))

------------------------------------------------------------------------------------------
-- 2. Distance-based (Lawson 2026-12-22): one pinch at the press, then only with travel.

-- 2a. Stationary holds: one pinch however long, and a trembling hand is still.
for _, seconds in { 0.5, 2.0, 10.0 } do
	check(string.format("held still %.1f s: the one pinch of the press, nothing more", seconds), #pourAlong({ P(0.2, -0.1) }, seconds), 1)
end
do
	local pour = MakeCheese.pour()
	local n = #pour.press(P(0, 0), true, 0)
	local now = 0
	-- 10 s of jitter inside the slack: 600 frames, 0.02 from the press point in turning
	-- directions (12 units of raw travel, 48 pinches' worth if jitter counted).
	for i = 1, 600 do
		now += DT
		n += #pour.move(P(0.02 * math.cos(i * 2.4), 0.02 * math.sin(i * 2.4)), true, now)
	end
	check("held with a trembling hand for 10 s: still one pinch", n, 1)
	check("stillFor: a trembling hand has been still since the press", math.abs(pour.stillFor(now) - now) < 1e-9, true)
	-- Then it moves: cheese falls again, and stillFor starts over.
	n += #pour.move(P(0.6, 0), true, now + DT)
	check("moving on after the hold pours again", n, 1 + 2)
	check("stillFor starts over when the hand moves", pour.stillFor(now + DT), 0)
	-- It follows the hand, not the pinches: a move past the slack that lands no pinch still
	-- counts as moving.
	local landed = #pour.move(P(0.65, 0), true, now + 1)
	check("a short move lands no pinch", landed, 0)
	check("stillFor: a short move is still a move", pour.stillFor(now + 1), 0)
end

-- 2b. Slow and fast strokes over the same path give comparable amounts. The same S-shaped path
-- (length about 4.4) walked at 0.004 a frame (about 18 s), 0.05 a frame and 0.5 a frame (a
-- flick, 7 frames).
local function sPath(step: number): { any }
	local path = { P(-0.7, -0.5) }
	walk(path, P(0.7, -0.5), step)
	walk(path, P(-0.7, 0.1), step)
	walk(path, P(0.7, 0.6), step)
	return path
end
local slow, medium, fast = #pourAlong(sPath(0.004)), #pourAlong(sPath(0.05)), #pourAlong(sPath(0.5))
note(string.format("same path, slow / medium / fast: %d / %d / %d pinches", slow, medium, fast))
check("slow and medium strokes: within one pinch", math.abs(slow - medium) <= 1, true)
check("slow and fast strokes: within one pinch", math.abs(slow - fast) <= 1, true)
-- A slow stroke with pauses in it gives the same as one without.
do
	local paused = {}
	for i, q in sPath(0.05) do
		table.insert(paused, q)
		if i % 10 == 0 then
			for _ = 1, 30 do
				table.insert(paused, q)
			end
		end
	end
	check("pauses along the way add nothing", #pourAlong(paused), medium)
end
-- By the old rule (a pinch every 0.15 s held still, slice 7a) time added cheese; now only the path does.
local sLength = 1.4 + math.sqrt(1.4 ^ 2 + 0.6 ^ 2) + math.sqrt(1.4 ^ 2 + 0.5 ^ 2)
check("the amount is the press plus the path's length / PINCH_STEP", math.abs(medium - (1 + math.floor(sLength / PrepFood.PINCH_STEP))) <= 1, true)

-- 2c. Start and release: every fresh press is one small sprinkle; a released pour is over.
do
	local a = MakeCheese.pour()
	check("press: exactly one pinch, under the shaker", #a.press(P(0.1, 0.1), true, 0), 1)
	check("a second press on the same pour adds nothing", #a.press(P(0.1, 0.1), true, 0.1), 0)
	-- Released (the station drops the pour and makes a new one for the next press).
	local b = MakeCheese.pour()
	check("the next press: one pinch again", #b.press(P(-0.3, 0.2), true, 1), 1)
	check("a pour never pressed pours nothing on a move", #MakeCheese.pour().move(P(0, 0), true, 0), 0)
	-- Three taps store as three strokes of one pinch.
	local cheese = store({ pourAlong({ P(0, 0) }), pourAlong({ P(0.3, 0) }), pourAlong({ P(0, 0.3) }) })
	check("three taps: three strokes, three pinches", #cheese.strokes * 100 + MakeCheese.count(cheese), 303)
end

------------------------------------------------------------------------------------------
-- 3. Leaving the board ends the pour; coming back needs a fresh press.

local out = { P(0, 0) }
walk(out, P(1.3, 0), 0.05)
walk(out, P(0.2, 0.2), 0.05)
local leaving = pourAlong(out)
local afterLeave = 0
for _, p in leaving do
	if p.x * p.x + p.y * p.y > EDGE * EDGE then
		afterLeave += 1
	end
end
check("leaving the board: nothing lands past its edge", afterLeave, 0)
check("leaving the board: the pour stopped (only the way out poured)", #leaving <= math.ceil(EDGE / PrepFood.PINCH_STEP) + 2, true)
note(string.format("press at the centre, out past the board and back: %d pinches, all on the way out", #leaving))

------------------------------------------------------------------------------------------
-- 4. Every pour the server would accept: 200 seeded sweeps with pauses, stored through the
-- server's batch check, none refused.

local seed = 777
local function rand(): number
	seed = (seed * 1103515245 + 12345) % 2147483648
	return seed / 2147483648
end
local refusedTotal, pinchTotal = 0, 0
for _ = 1, 200 do
	local path = { P((rand() - 0.5) * 1.2, (rand() - 0.5) * 1.2) }
	for _ = 1, 1 + math.floor(rand() * 4) do
		walk(path, P((rand() - 0.5) * 1.6, (rand() - 0.5) * 1.6), 0.01 + rand() * 0.08)
		for _ = 1, math.floor(rand() * 20) do
			table.insert(path, path[#path]) -- a pause, held still
		end
	end
	local pinches = pourAlong(path)
	local cheese, refused = store({ pinches })
	refusedTotal += refused
	pinchTotal += MakeCheese.count(cheese)
	check("random pour: spacing as the server checks", PrepFood.strokeSpacingOk(pinches), true)
end
check("random pours: no batch refused by the server", refusedTotal, 0)
note(string.format("200 random held pours: %d pinches stored, %d batches refused", pinchTotal, refusedTotal))

------------------------------------------------------------------------------------------
-- 5. Astra's shaker-rule proofs (10-28 17:05): even, a large miss, a heavy pile (the same three
-- deposits slice 8a's picture proofs use). Recorded with the grade and an independent footprint coverage: the share of a fine grid over the
-- edible area (radius 0.84) within PINCH_RADIUS of a pinch.

local function coverage(pinches: { any }): number
	local hit, total = 0, 0
	for y = -0.84, 0.84, 0.03 do
		for x = -0.84, 0.84, 0.03 do
			if x * x + y * y <= 0.84 * 0.84 then
				total += 1
				for _, p in pinches do
					if (p.x - x) ^ 2 + (p.y - y) ^ 2 <= PrepFood.PINCH_RADIUS ^ 2 then
						hit += 1
						break
					end
				end
			end
		end
	end
	return hit / total
end
-- Even: a held spiral sweep from the middle out to the sauce edge, 2.2 turns in 100 frames (about
-- 26 pinches, inside the grade's 20 to 28, so its result is not the count's penalty).
local spiral = { P(0, 0) }
for i = 1, 100 do
	local t = i / 100
	local r = 0.08 + 0.72 * t
	local a = t * 2 * math.pi * 2.2
	table.insert(spiral, P(r * math.cos(a), r * math.sin(a)))
end
-- Large miss: the same kind of sweep over the left half only.
local half = { P(-0.1, -0.7) }
for i = 1, 6 do
	walk(half, P(if i % 2 == 1 then -0.75 else -0.15, -0.7 + 0.25 * i), 0.02)
end
-- Heavy pile: scrubbed back and forth over one spot (held still it would be one pinch).
local pile = { P(0.3, 0.1) }
for i = 1, 22 do
	walk(pile, if i % 2 == 1 then P(0.5, 0.2) else P(0.3, 0.1), 0.02)
end
local proofs = {
	{ "even", pourAlong(spiral) },
	{ "large miss (left half)", pourAlong(half) },
	{ "heavy pile (scrubbed)", pourAlong(pile) },
}
note("proof                      pinches  inside  map coverage  independent coverage  Cheese grade  notes")
local grades = {}
for _, proof in proofs do
	local cheese, refused = store({ proof[2] })
	check(proof[1] .. ": stored without refusals", refused, 0)
	local g = MakeCheese.grade(cheese)
	local cov = coverage(MakeCheese.pinches(cheese))
	grades[proof[1]] = { g = g, cov = cov }
	note(string.format("%-26s %7d  %6d  %12.3f  %20.3f  %12d  %s", proof[1], g.detail.pinches, g.detail.inside, g.detail.coverage, cov, g.score, table.concat(g.notes, " / ")))
	-- Since slice 8a the grade's coverage is the map's (CheeseMap, 0.04 grid); it agrees with this
	-- independent 0.03 grid within 0.02.
	check(proof[1] .. ": the grade's coverage is the real coverage", math.abs(g.detail.coverage - cov) < 0.02, true)
end
if has then
	check("proofs: the miss covers less than the even pour", grades["large miss (left half)"].cov < grades["even"].cov, true)
	check("proofs: the pile covers less than the even pour", grades["heavy pile (scrubbed)"].cov < grades["even"].cov, true)
end

------------------------------------------------------------------------------------------
-- 6. Supply and Undo. The shaker gives PrepFood.MAX_PINCHES for a pizza; the station stops
-- queueing at the cap (emitCheese) and the server refuses anything past it. Undo takes back the
-- whole last pour and gives its cheese back.

do
	local function zigzag(rows: number): { any }
		local path = { P(-0.7, -0.6) }
		for i = 1, rows do
			walk(path, P(if i % 2 == 1 then 0.7 else -0.7, -0.6 + 1.2 * i / rows), 0.05)
		end
		return path
	end
	local long = pourAlong(zigzag(12)) -- about 17 of travel: more than the shaker holds
	check("a long pour would exceed the supply", #long > PrepFood.MAX_PINCHES, true)
	-- As the station queues it: no more once the room is gone.
	local kept = {}
	for _, p in long do
		if #kept < PrepFood.MAX_PINCHES then
			table.insert(kept, p)
		end
	end
	local cheese, refused = store({ kept })
	check("empty supply: the cap's worth stored, none refused", MakeCheese.count(cheese) * 10 + refused, PrepFood.MAX_PINCHES * 10)
	local more = MakeCheese.validate(cheese, { newStroke = true, points = { P(0, 0) } })
	check("empty supply: the server refuses one more pinch", more, nil)
	check("empty supply: holding or moving on gives nothing the server keeps", select(3, MakeCheese.validate(cheese, { newStroke = false, points = { P(0.1, 0) } })), "too much cheese")

	-- Undo (the server's undoCheese removes the last stroke).
	local two = store({ pourAlong(sPath(0.05)), pourAlong(zigzag(2)) })
	local firstCount, both = #two.strokes[1], MakeCheese.count(two)
	table.remove(two.strokes)
	check("Undo takes back the whole last pour", MakeCheese.count(two), firstCount)
	check("Undo gives its cheese back to the shaker", PrepFood.MAX_PINCHES - MakeCheese.count(two) > PrepFood.MAX_PINCHES - both, true)
	local again = MakeCheese.validate(two, { newStroke = true, points = { P(0, 0) } })
	check("after Undo a new pour is accepted", again ~= nil, true)
	-- Undo at the cap frees the shaker.
	table.remove(cheese.strokes)
	check("Undo on an empty shaker refills it", MakeCheese.count(cheese), 0)
	-- A tap (one pinch) is undone alone.
	local taps = store({ pourAlong(sPath(0.05)), pourAlong({ P(0, 0) }) })
	table.remove(taps.strokes)
	check("Undo after a tap removes just that pinch", MakeCheese.count(taps), firstCount)
end

for _, l in report do
	print("  " .. l)
end
require(game:GetService("ReplicatedStorage").Shared.Config).Cheese.coverageFull = coverageFullDefault
local summary = string.format("cheese pour checks: %d passed, %d failed", passed, #failures)
if #failures > 0 then
	error(summary .. "\n" .. table.concat(failures, "\n"))
end
return summary
