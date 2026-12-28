-- Checks for the bench restoration's plan (BenchPlan): the leaves can always be brushed off, by a
-- hand or by the button, and all leave the screen; every piece and rivet ends in its place; the
-- celebration's beats come in Lawson's order; the bench is the largest thing on the card and
-- nothing covers the words; and the bench in the room is in view on every screen. Pure. Run offline
-- with tests/offline/run.py, or in Studio after a sync.

local Client = game:GetService("StarterPlayer").StarterPlayerScripts.Client
local BenchPlan = require(Client.BenchPlan)
local Sounds = require(Client.Sounds)

local failures = {}
local passed = 0
local function check(name: string, got: any, want: any)
	if got == want then
		passed += 1
	else
		table.insert(failures, string.format("%s: got %s, want %s", name, tostring(got), tostring(want)))
	end
end
local function near(name: string, got: number, want: number, within: number)
	if math.abs(got - want) <= within then
		passed += 1
	else
		table.insert(failures, string.format("%s: got %.5f, want %.5f within %.5f", name, got, want, within))
	end
end

local P, S, B, R = BenchPlan.PICTURE, BenchPlan.SWEEP, BenchPlan.BUILD, BenchPlan.REVEAL
-- The views under the game's top row: a small phone, a phone, a tablet, laptops, a big screen.
local VIEWS = { { 667, 339, 36 }, { 844, 354, 36 }, { 1024, 710, 58 }, { 1104, 590, 34 }, { 1366, 710, 58 }, { 1920, 1022, 58 } }

-- ---------------------------------------------------------------- the leaves
-- `hand` moves the brush: called with the field and the frame's length, says when it is done.
local function play(small: boolean, hand: (BenchPlan.Field, number, number) -> ()): (BenchPlan.Field, number)
	local field = BenchPlan.field(small)
	local dt, t = 1 / 60, 0
	while t < 16 and field.count < #field.boards do
		hand(field, t, dt)
		BenchPlan.leavesOn(field, dt)
		for _, b in BenchPlan.ready(field) do
			BenchPlan.finish(field, b)
		end
		BenchPlan.tidy(field, dt)
		t += dt
	end
	return field, t
end
for _, small in { true, false } do
	local field = BenchPlan.field(small)
	check("three boards", #field.boards, 3)
	for _, l in field.leaves do
		check("a leaf is one of the sheet's", l.kind >= 1 and l.kind <= BenchPlan.LEAVES.count, true)
	end
	-- One stroke along each board is enough, whichever way it goes, quick or slow (a slow hand heaps
	-- the leaves higher and squeezes them out over the board's edges), and a little off its middle.
	for _, long in { 0.4, 0.6, 1.2, 2.4, 3.6 } do
		for _, off in { -0.016, 0, 0.016 } do
			for way = -1, 1, 2 do
				local swept, t = play(small, function(f, now, dt)
					local i = math.min(3, math.floor(now / (long + 0.2)) + 1)
					local q = math.clamp((now % (long + 0.2)) / long, 0, 1)
					local b = f.boards[i]
					local reach = b.half + S.reach
					local function at(n: number): (number, number)
						local along = way * (-1 + 2 * n) * reach
						return b.x + along * math.cos(b.tilt), b.y + along * math.sin(b.tilt) + off
					end
					local x0, y0 = at(q)
					local x1, y1 = at(math.min(1, q + dt / long))
					BenchPlan.brush(f, x0, y0, x1, y1, dt)
				end)
				check(string.format("one stroke a board finishes them all (%.1f s, %.3f off, small %s)", long, off, tostring(small)), swept.count, 3)
				check("and no longer than the strokes", t <= 3 * (long + 0.2) + 1e-6, true)
			end
		end
	end
	-- The held button does the same by itself.
	local along = 0
	local held, t = play(small, function(f, _now, dt)
		local x0, y0 = BenchPlan.assistAt(f, along)
		along = math.min(2.9999, along + S.assist * dt)
		local x1, y1 = BenchPlan.assistAt(f, along)
		BenchPlan.brush(f, x0, y0, x1, y1, dt)
		if along >= 2.9999 then
			along = 0
		end
	end)
	check("holding finishes them all", held.count, 3)
	check("holding takes under five seconds", t < 5, true)
	-- Every leaf ends on the floor beside the bench, none on it.
	for _ = 1, 180 do
		BenchPlan.leavesOn(held, 1 / 60)
		BenchPlan.tidy(held, 1 / 60)
	end
	for _, l in held.leaves do
		check("a leaf ends on the floor", l.state, "floor")
		check("beside the bench", math.abs(l.x) > 0.42, true)
	end
	for _, b in held.boards do
		near("no dirt is left", BenchPlan.swept(b), 1, 1e-6)
	end
end
-- A press that does not move takes nothing off.
do
	local field = BenchPlan.field(false)
	local dirt, pushed = BenchPlan.brush(field, 0, 0.08, 0, 0.08, 1 / 60)
	check("a still brush cleans nothing", dirt + pushed, 0)
end
-- Thrown by the bench, all of them are away before the card has settled.
for _, l in BenchPlan.field(false).leaves do
	check("a scattered leaf goes", BenchPlan.scattered(l, BenchPlan.SCATTER.life), nil)
end
check("the leaves are away as the card lands", BenchPlan.SCATTER.life + 0.05 <= R.arrive + 0.05, true)

-- ---------------------------------------------------------------- the build
local last = 0
for _, name in { "frameL", "frameR", "seatB", "seatF", "back" } do
	local at = B.parts[name]
	check(name .. " strikes after the one before", at > last, true)
	near(name .. " waits apart", BenchPlan.flight(at - B.fly, at, B.fly), 1, 1e-6)
	check(name .. " is home when it strikes", BenchPlan.flight(at, at, B.fly), 0)
	last = at
end
local gap = math.huge
for i, at in B.rivets do
	check("rivet " .. i .. " after the pieces", at > last, true)
	if i > 1 then
		check("quicker and quicker", at - B.rivets[i - 1] <= gap + 1e-9, true)
		gap = at - B.rivets[i - 1]
	end
	local far, size = BenchPlan.rivetAt(at, i)
	near("rivet " .. i .. " is home", far, 0, 1e-6)
	near("rivet " .. i .. " at its size", size, 1, 1e-6)
end
check("it gathers itself after the last rivet", B.crouch > B.rivets[#B.rivets], true)
local x, y, squash = BenchPlan.jolt(B.drop)
near("still when it drops (x)", x, 0, 0.002)
near("still when it drops (y)", y, 0, 0.002)
near("still when it drops (size)", squash, 0, 0.006)
near("on the floor when it drops", BenchPlan.gather(B.drop).y, 0, 1e-6)

-- ---------------------------------------------------------------- the beats
local before = -1
for _, beat in { R.creak, R.shine, R.room, R.card, R.arrive, R.emblem, R.title, R.crouch, R.hop, R.land, R.reward, R.count, R.payoff, R.travel, R.settle, R.total } do
	check("the beats are in order", beat > before, true)
	before = beat
end
check("the title is written before the leap", R.title + 14 * R.letterGap <= R.crouch + 0.03, true)
near("it all takes about three seconds", R.total, 3, 0.15)
near("at rest it stands still", math.abs(BenchPlan.pose(R.total + 0.4).y) + math.abs(BenchPlan.pose(R.total + 0.4).squash), 0, 0.002)

-- ---------------------------------------------------------------- the card
for _, v in VIEWS do
	local name = v[1] .. "x" .. v[2]
	local L = BenchPlan.cardLayout(v[1], v[2], v[3])
	local tall = v[2] + v[3]
	local shown = L.heroW * (P.right - P.left)
	check(name .. ": the card fills about four fifths of the height", L.cardH / tall > 0.8 and L.cardH / tall < 0.9, true)
	check(name .. ": the bench breaks out of the card", shown > L.cardW * 1.1, true)
	check(name .. ": and stays on the screen", shown < v[1] * 0.9, true)
	local top = L.cardY - L.cardH / 2
	check(name .. ": the emblem is on the screen", top + L.emblemY - L.emblemPx / 2 >= -v[3], true)
	check(name .. ": the card is on the screen", top + L.cardH <= v[2] + 1, true)
	-- From the top down: the title, the bench's back and seat, the benefit, Continue.
	local back = L.heroY + (P.top - 0.5) * P.aspect * L.heroW - top
	local seat = L.heroY + (P.seat - 0.5) * P.aspect * L.heroW - top
	check(name .. ": the title clears the bench", L.titleY + L.titlePx * 0.5 <= back + 1, true)
	check(name .. ": the seat clears the benefit", seat <= L.rewardY - L.rewardH / 2 + 1, true)
	check(name .. ": the benefit clears Continue", L.rewardY + L.rewardH / 2 <= L.buttonY - L.buttonH / 2 + 1, true)
	check(name .. ": Continue is inside the card", L.buttonY + L.buttonH / 2 < L.cardH, true)
	check(name .. ": a finger's height", L.buttonH >= 48, true)
	local scene = BenchPlan.sceneLayout(v[1], v[2], v[3])
	check(name .. ": the pieces clear the buttons", scene.floor <= v[2] - (if scene.compact then 56 else 74), true)
	check(name .. ": the pieces are under the words", scene.top > scene.pipY, true)
end

-- ---------------------------------------------------------------- in the room
-- The picture as each screen shows it (left, width), the floor line, the counter's top, the rail:
-- worked out from OrderRoom's camera for these screens.
for _, s in { { "big screen", -14, 2071, 643, 683, 1460, false }, { "laptop", -10, 1408, 446, 474, 993, false }, { "small phone", -9, 697, 224, 204, 487, true }, { "wide phone", -10, 911, 248, 224, 638, true }, { "tablet", -177, 1379, 450, 484, 744, false } } do
	local name: string, left: number, wide: number, floor: number, line: number, rail: number, compact: boolean = unpack(s :: any)
	local mid, foot, w = BenchPlan.inRoom(left, wide, floor, line, rail, compact)
	local half = w * (P.right - P.left) / 2
	local high = w * P.aspect * (P.foot - P.top)
	check(name .. ": clear of the rail", mid + half < rail, true)
	check(name .. ": right of the middle", mid - half > rail * 0.5, true)
	check(name .. ": at least nine tenths of it over the counter", foot - line <= high * 0.1 + 0.01, true)
	check(name .. ": large enough to see", half * 2 >= rail * 0.19, true)
end

-- ---------------------------------------------------------------- the sounds
-- Every turn of every cue is a part of the sheet, every part is some cue's, and no two overlap.
local parts = Sounds.SHEETS.bench.parts
local used: { [string]: boolean } = {}
local loudest, loudestName = 0, ""
for name, c in BenchPlan.CUE do
	for turn = 1, math.max(c.files or 1, #c.gain) do
		local voice, gain = BenchPlan.voice(name, turn)
		check(voice .. ": on the sheet", parts[voice] ~= nil, true)
		check(voice .. ": heard, and not over the top", gain > 0 and gain <= 0.35, true)
		used[voice] = true
		if gain > loudest then
			loudest, loudestName = gain, name
		end
	end
end
check("the card is the loudest", loudestName, "card")
check("a tenth count still has a sound", (BenchPlan.voice("count", 10)), "bnc_count")
check("a fourth board starts again", (BenchPlan.voice("board", 4)), "bnc_board_1")
local rows = {}
for name, at in parts do
	check(name .. ": some cue's", used[name], true)
	table.insert(rows, at)
end
check("thirty-six sounds", #rows, 36)
table.sort(rows, function(a, b)
	return a[1] < b[1]
end)
for i = 2, #rows do
	check(string.format("part %d starts clear of the one before", i), rows[i][1] - (rows[i - 1][1] + rows[i - 1][2]) >= 0.1, true)
end

local report = string.format("bench plan checks: %d passed, %d failed", passed, #failures)
if #failures > 0 then
	error(report .. "\n" .. table.concat(failures, "\n"))
end
return report
