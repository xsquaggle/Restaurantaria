-- The grade card's plan (GradePlan; Lawson 2026-12-22: the cut and grade card brought to the
-- level-up's quality). Plain logic only: the word and party for a grade, the order of the
-- beats, the coins that fly and what the wallet shows while they land. How it looks and feels
-- is for Studio.

local Client = game:GetService("StarterPlayer").StarterPlayerScripts.Client
local GradePlan = require(Client.GradePlan)

local failures = {}
local passed = 0
local function check(name: string, got: any, want: any)
	if got == want then
		passed += 1
	else
		table.insert(failures, string.format("%s: got %s, want %s", name, tostring(got), tostring(want)))
	end
end

-- Every grade has a word, and a better grade never has a smaller party.
local lastParty = 0
local words = {}
for grade = 0, 100 do
	local band = GradePlan.band(grade)
	check("grade " .. grade .. " has a word", band.word ~= "", true)
	check("grade " .. grade .. " is inside its band", grade >= band.from, true)
	check("grade " .. grade .. " never has a smaller party than the grade below", band.party >= lastParty, true)
	lastParty = band.party
	words[band.word] = true
end
check("a perfect grade is the biggest party", GradePlan.band(100).party, 3)
check("a failed grade is not celebrated", GradePlan.band(40).party, 0)
check("a failed grade has no freeze", GradePlan.timeline(4, 5, GradePlan.band(40).party).freeze, 0)
check("the praise from 95 is the game's own word", GradePlan.band(95).word, "EXCELLENT!")
local count = 0
for _ in words do
	count += 1
end
check("every band is reached", count, #GradePlan.BANDS)
for _, key in { "shake", "punch", "sparks", "bits", "flash", "beams", "beamLight", "warm", "blur" } do
	check("a size of " .. key .. " for every party", #GradePlan.STAGE[key], 4)
	check("no " .. key .. " without a party, or the least of it", GradePlan.STAGE[key][1] <= GradePlan.STAGE[key][4], true)
end

-- The stamps are in tiers (Lawson, 23 Dec 2026): PERFECT has the biggest flourish and wears
-- the crown alone, EXCELLENT is a size up from the rest, and a lower grade never has a larger
-- word than a higher one.
do
	local lastSize = math.huge
	for i, band in GradePlan.BANDS do
		check("the word of " .. band.word .. " is never larger than the one above", band.size <= lastSize, true)
		lastSize = band.size
		check("only the top band wears the crown: " .. band.word, band.crown, i == 1)
	end
	check("PERFECT is the largest word", GradePlan.band(100).size > GradePlan.band(99).size, true)
	check("EXCELLENT is larger than GREAT", GradePlan.band(97).size > GradePlan.band(90).size, true)
	check("PERFECT is gold", GradePlan.band(100).style, "gold")
	check("EXCELLENT keeps the green stamp", GradePlan.band(97).style, "stamp")
	check("the crown has sparkles", GradePlan.STAGE.crown > 0, true)
	check("the crown falls from further", GradePlan.STAGE.crownDrop > 1, true)
	check("a crowned grade takes no longer", GradePlan.timeline(4, 5, GradePlan.band(100).party).ready, GradePlan.timeline(4, 5, GradePlan.band(97).party).ready)
end

-- The weakest part is the lowest score, the first of equals; none when all are full.
check("the weakest part", GradePlan.weakest({ { name = "Make", score = 95 }, { name = "Bake", score = 100 }, { name = "Cut", score = 84 } }), 3)
check("the first of equals", GradePlan.weakest({ { name = "Make", score = 80 }, { name = "Bake", score = 80 } }), 1)
check("none when every part is full", GradePlan.weakest({ { name = "Make", score = 100 }, { name = "Bake", score = 100 } }), nil)
check("none without parts", GradePlan.weakest({}), nil)

-- The chip that wobbles is the one the advice is about, not the lowest score (23 Dec 2026).
do
	local kinds = { "make", "bake", "cut", "service" }
	check("advice about the cheese points at Make", GradePlan.advised(kinds, "make"), 1)
	check("advice about the bake points at Bake", GradePlan.advised(kinds, "bake"), 2)
	check("advice about the cut points at Cut", GradePlan.advised(kinds, "cut"), 3)
	check("advice about the wait points at Service", GradePlan.advised(kinds, "wait"), 4)
	check("a held grade has no chip", GradePlan.advised(kinds, "held"), nil)
	check("no advice, no chip", GradePlan.advised(kinds, nil), nil)
	check("the wait as a part of its own", GradePlan.advised({ "wait", "make", "bake", "cut" }, "wait"), 1)
	local x0, y0, x1, y1 = GradePlan.badgeBox(Vector2.new(300, 120), 316)
	check("the badge's box is as wide as the badge", x1 - x0, GradePlan.badgeSize(316))
	check("it runs from the room's top", y0, 0)
	check("and to under the word", y1 > 120 + GradePlan.badgeSize(316) / 2, true)
end

-- The beats come in order whatever the order holds, and the card stays short.
for parts = 0, 8 do
	for _, coins in { 0, 1, 5, 8, 11, 400 } do
		for party = 0, 3 do
			local T = GradePlan.timeline(parts, coins, party)
			local name = string.format("parts %d coins %d party %d: ", parts, coins, party)
			local order = { "fly", "ring", "fall", "hit", "stamp", "stampHit", "parts", "note", "coins", "ready", "leave" }
			local ok = true
			for i = 2, #order do
				if T[order[i]] < T[order[i - 1]] then
					ok = false
				end
			end
			check(name .. "beats in order", ok, true)
			check(name .. "the number has fallen when it lands", T.fall + T.fallD <= T.hit + 1e-9, true)
			check(name .. "the ring is full when the number lands", T.ring + T.ringD <= T.hit + 1e-9, true)
			check(name .. "the word has fallen when it lands", T.stamp + T.stampD <= T.stampHit + 1e-9, true)
			local flying = GradePlan.flying(coins)
			local last = if flying > 0 then T.coins + (flying - 1) * GradePlan.COIN_GAP + GradePlan.COIN_FLY else T.coins
			check(name .. "every coin has landed when it is ready", last <= T.ready, true)
			check(name .. "everything is shown inside four and a half seconds", T.ready <= 4.5, true)
			check(name .. "the coins leave inside three seconds", T.coins <= 3, true)
			-- The clock with the freeze taken out never runs backwards and comes back whole.
			local before = -1
			local steady = true
			for i = 0, 400 do
				local w = GradePlan.warp(T, i / 100)
				if w < before then
					steady = false
				end
				before = w
			end
			check(name .. "the clock never runs backwards", steady, true)
			check(name .. "a beat after the landing is later by the freeze", math.abs(GradePlan.unwarp(T, T.stampHit) - (T.stampHit + T.freeze)) < 1e-9, true)
			check(name .. "a beat before the landing is where it was", GradePlan.unwarp(T, T.ring), T.ring)
		end
	end
end

-- The coins that fly are bounded; the wallet ends on the exact total however many fly.
check("no coin flies for nothing", GradePlan.flying(0), 0)
check("one coin for one", GradePlan.flying(5), 5)
check("never more than the most", GradePlan.flying(400), GradePlan.MAX_COINS)
for _, coins in { 0, 1, 5, 8, 11, 37, 400 } do
	local flying = GradePlan.flying(coins)
	local shown = 100
	local rising = true
	for landed = 0, flying do
		local now = GradePlan.counted(100, coins, landed, flying)
		if now < shown then
			rising = false
		end
		shown = now
	end
	check(coins .. " coins: the wallet never counts down", rising, true)
	check(coins .. " coins: the wallet ends on the total", GradePlan.counted(100, coins, flying, flying), 100 + coins)
	check(coins .. " coins: nothing is counted before a coin lands", GradePlan.counted(100, coins, 0, math.max(flying, 1)), if coins > 0 and flying > 0 then 100 else 100 + coins)
end

-- The badge is a hero on a small phone and not a wall on a desktop.
check("the badge on a small phone", GradePlan.badgeSize(375), 173)
check("the badge on a desktop", GradePlan.badgeSize(1080), 420)
check("the badge never under its least", GradePlan.badgeSize(200), GradePlan.STAGE.badgeMin)

local summary = string.format("grade plan checks: %d passed, %d failed", passed, #failures)
if #failures > 0 then
	error(summary .. "\n" .. table.concat(failures, "\n"))
end
return summary
