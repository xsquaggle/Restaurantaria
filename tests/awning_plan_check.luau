-- Checks for the awning restoration's plan (AwningPlan): the sweep can always be finished, the cord
-- answers a pull and a tap, the cloth ends open and flat, the card, its confetti and its bubbles
-- arrive on one frame and nothing crosses the words, and the awning in the room stays in view on
-- every screen. Pure. Run offline with tests/offline/run.py, or in Studio after a sync.

local Client = game:GetService("StarterPlayer").StarterPlayerScripts.Client
local AwningPlan = require(Client.AwningPlan)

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

local P, R = AwningPlan.PICTURE, AwningPlan.REVEAL
-- The views under the game's top row: a small phone, a phone, a tablet, laptops, a big screen.
local VIEWS = { { 667, 317, 58 }, { 844, 332, 58 }, { 1024, 710, 58 }, { 1104, 590, 34 }, { 1366, 710, 58 }, { 1920, 1022, 58 } }

-- ---------------------------------------------------------------- the sweep
for _, small in { true, false } do
	local leaves = AwningPlan.leaves(small)
	local perStripe = {}
	for _, leaf in leaves do
		perStripe[leaf.stripe] = (perStripe[leaf.stripe] or 0) + 1
		check("a leaf is one of the sheet's", leaf.kind >= 1 and leaf.kind <= AwningPlan.LEAVES.count, true)
	end
	for s = 1, AwningPlan.STRIPES do
		check("every stripe has leaves", (perStripe[s] or 0) >= 3, true)
	end
	-- One hand over all of it, and the leaves gone: every stripe finishes and no dust is left.
	local field = AwningPlan.field(48, leaves)
	for u = 0, 1, 0.02 do
		AwningPlan.brush(field, u, u + 0.02, 0.06)
	end
	for _, leaf in leaves do
		AwningPlan.gone(field, leaf.stripe)
	end
	check("all stripes finish", #AwningPlan.finished(field), AwningPlan.STRIPES)
	for _ = 1, 60 do
		AwningPlan.tidy(field, 1 / 30)
	end
	local worst = 0
	for _, d in field.dust do
		worst = math.max(worst, d)
	end
	check("no dust is left", worst, 0)
end

-- ---------------------------------------------------------------- the cloth
for _, pull in { 0, 0.5, 1 } do
	for u = 0, 1.013, 0.0533 do
		local rest = AwningPlan.hang(u, pull)
		check("half shut is a number", rest == rest and rest > 0.3 and rest < 0.9, true)
		near("the cloth starts where it hung", AwningPlan.unfurl(0, u, pull), rest, 0.02)
		near("and ends open", AwningPlan.unfurl(R.total, u, pull), 1, 0.01)
		near("the valance hangs still again", AwningPlan.swing(R.total + 1, u), 1, 0.01)
	end
end
near("flat cloth has no shade", AwningPlan.shade(0), 1, 0.01)
check("the darkest fold still reads as its colour", AwningPlan.shade(1) >= 0.8, true)
check("a gust ends", AwningPlan.gust(1), 0)

-- ---------------------------------------------------------------- the card's arrival
local last = 0
for _, name in { "fall", "drop", "shine", "room", "burst", "card", "arrive", "emblem", "title", "gust", "land", "reward", "payoff", "settle", "total" } do
	check("beats run in order: " .. name, (R :: any)[name] > last, true)
	last = (R :: any)[name]
end
check("about three seconds from the pull", R.total <= 3.2, true)
local first: number? = nil
for t = 0, 0.6, 1 / 600 do
	local _, size = AwningPlan.pop(t)
	if size >= 1 and not first then
		first = t
	end
end
near("the confetti goes off on the frame the card reaches its size", R.arrive - R.card, first or -1, 1 / 60)
local _, settled, tilt = AwningPlan.pop(1)
near("the card settles", settled, 1, 0.004)
near("level", tilt, 0, 0.02)

for _, v in VIEWS do
	local at = v[1] .. "x" .. v[2]
	local L = AwningPlan.cardLayout(v[1], v[2], v[3])
	local tall = v[2] + v[3]
	check(at .. " card about four fifths of the screen", L.cardH / tall > 0.78 and L.cardH / tall < 0.86, true)
	check(at .. " the awning breaks out of the card", L.heroW * (P.seenR - P.seenL) / P.w > L.cardW * 1.08, true)
	check(at .. " and stays on screen", L.heroW * (P.seenR - P.seenL) / P.w < v[1], true)
	check(at .. " Continue is a full target", L.buttonH >= 48, true)
	check(at .. " Continue is on the card", L.buttonY + L.buttonH / 2 < L.cardH, true)
	check(at .. " the label reads", L.labelPx >= 16, true)
	local left, right = 0, 0
	local crossed = false
	local words = L.cardW / 2 * 0.86
	for _, paper in AwningPlan.confetti(L, v[1], v[2], v[3]) do
		for t = 0, 5.2, 0.05 do
			local f = AwningPlan.paperAt(paper, t, L)
			if not f then
				break
			end
			if paper.front and math.abs(f.x - L.x) < words and f.y > L.cardY - L.cardH / 2 + L.titleY - L.titlePx / 2 then
				crossed = true
			end
		end
		check(at .. " the paper is gone in the end", AwningPlan.paperAt(paper, 6, L), nil)
		if paper.vx < 0 then
			left += 1
		else
			right += 1
		end
	end
	check(at .. " no paper crosses the words", crossed, false)
	check(at .. " the fan is even", math.abs(left - right) <= 0.14 * (left + right), true)
	for _, b in AwningPlan.bubbles(L, v[1], v[2], v[3]) do
		check(at .. " a bubble's middle is beside the card", math.abs(b.x - L.x) > L.cardW / 2 - 1, true)
		for t = 0, 3, 0.3 do
			local size = AwningPlan.bubbleAt(b, t, t * 1.7, t - 1, 1, L)
			check(at .. " a bubble keeps a sane size", size == size and size >= -0.01 and size < 1.6, true)
		end
	end

	-- The hands-on scene: the awning, its cord and the buttons fit.
	local S = AwningPlan.sceneLayout(v[1], v[2], v[3])
	check(at .. " the scene's awning is wide", S.w >= v[1] * 0.6, true)
	check(at .. " and open it ends above the screen's foot", S.y + (P.seenB - P.h / 2) * S.k < v[2], true)
end

-- ---------------------------------------------------------------- in the room
-- The picture fills the screen; `bar` is the top bar's lower edge.
for _, case in { { 667, 375, 98 }, { 844, 390, 96 }, { 1104, 624, 74 }, { 1920, 1080, 110 }, { 1024, 768, 98 } } do
	local at = case[1] .. "x" .. case[2]
	local w = math.max(case[1], case[2] * 16 / 9)
	local x0 = (w - case[1]) / 2
	local box = AwningPlan.inRoom(AwningPlan.painted(w, w * 9 / 16), case[3], x0, x0 + case[1] * 0.75)
	local x, y, wide = AwningPlan.onWindow(box)
	local k = wide / P.w
	check(at .. " its bar is under the top bar", y - (P.h / 2 - P.seenT) * k >= case[3], true)
	check(at .. " its left end is in view", x - (P.w / 2 - P.seenL) * k >= x0, true)
	check(at .. " its right end is clear of the rail", x + (P.seenR - P.w / 2) * k <= x0 + case[1] * 0.75, true)
	check(at .. " big enough to see", (P.seenR - P.seenL) * k >= 220, true)
	check(at .. " it hangs on the wall, over the guests", y + (P.seenB - P.h / 2) * k < case[2] * 0.62, true)
end

-- The painting behind the close-up reaches the screen's sides, notch and wide screens included.
for _, v in { { 667, 317, 0 }, { 749, 331, -47 }, { 750, 344, -62 }, { 1079, 751, 0 }, { 1920, 1022, 0 }, { 2560, 1022, 0 } } do
	local at = v[1] .. "x" .. v[2]
	local S = AwningPlan.sceneLayout(v[1], v[2], 58)
	local painted = AwningPlan.PAINTED
	local mid = S.window.x + S.window.w / 2
	local share = painted.x + painted.w / 2
	local hasL, hasR = share / painted.w * S.window.w, (1 - share) / painted.w * S.window.w
	local close = AwningPlan.closer(mid - v[3], hasL, v[1] - v[3] - mid, hasR)
	check(at .. " the painting fills the screen's left", mid - hasL * close <= v[3], true)
	check(at .. " and its right", mid + hasR * close >= v[1] - v[3], true)
	check(at .. " without coming much closer", close <= (if v[1] > 2000 then 1.4 else 1.2), true)
end
check("no closer than it has to", AwningPlan.closer(300, 400, 300, 900), 1)

local report = string.format("awning plan checks: %d passed, %d failed", passed, #failures)
if #failures > 0 then
	error(report .. "\n" .. table.concat(failures, "\n"))
end
return report
