-- Checks for the tip jar's moment as numbers (TipJarPlan): the order and spacing of its beats, the
-- coins' falls, and where everything stands on every screen. Pure; run by tests/offline/run.py.

local Client = game:GetService("StarterPlayer").StarterPlayerScripts.Client
local Plan = require(Client.TipJarPlan)
local TipDrop = require(Client.TipDrop)

local failures = {}
local passed = 0
local function check(name: string, got: any, want: any)
	if got == want then
		passed += 1
	else
		table.insert(failures, string.format("%s: got %s, want %s", name, tostring(got), tostring(want)))
	end
end

-- The brief's order of beats: shine, burst, card, emblem and title, landing, coins, benefit, Continue.
local R = Plan.REVEAL
local order = { R.shine, R.crouch, R.burst, R.card, R.emblem, R.title, R.land, R.coins, R.reward, R.toss[1], R.toss[2], R.settle, R.total }
for i = 2, #order do
	check("beat " .. i .. " comes after the one before", order[i] > order[i - 1], true)
end
-- Near the brief's targets (seconds after the last wipe): burst .3, card .7, title 1, landing 1.4,
-- coins 1.9, benefit 2.4 to 3. The light goes to Continue once the customers have tipped, half a
-- second past the brief's 3.0: they came with his later words for the card (05:54 UTC).
for _, beat in { { "burst", R.burst, 0.3 }, { "card", R.card, 0.7 }, { "title", R.title, 1.0 }, { "land", R.land, 1.4 }, { "coins", R.coins, 1.9 }, { "benefit", R.reward, 2.5 } } do
	check(beat[1] .. " is within 0.2 s of the brief", math.abs(beat[2] - beat[3]) <= 0.2, true)
end

-- Four coins, one after another, each up the scale; the last is in before the benefit counts.
for n = 2, 4 do
	check("coin " .. n .. " drops after coin " .. (n - 1), Plan.dropAt(n) > Plan.dropAt(n - 1), true)
	check("clink " .. n .. " is higher", Plan.CLINK[n] > Plan.CLINK[n - 1], true)
end
check("the first coin leaves when the beat says", math.abs(Plan.dropAt(1) - R.coins) < 1e-9, true)
check("the four are in before the customers tip", Plan.dropAt(4) + R.coinFall < R.toss[1] + R.hop, true)
check("the banner is out before they tip", R.reward + R.roll <= R.toss[1] + R.hop, true)
check("the light goes to Continue as the last tip lands", R.settle >= R.toss[2] + R.hop + R.tossFor and R.settle <= R.toss[2] + R.hop + R.tossFor + 0.2, true)

-- A coin falls through the opening, never through the rim, and ends in its place.
local H = Plan.HERO
for i, coin in Plan.COINS do
	local lastY = -math.huge
	local through = false
	for step = 0, 60 do
		local x, y, inside = Plan.fall(coin, step / 60)
		check("coin " .. i .. " only falls", y >= lastY, true)
		lastY = y
		if inside and not through then
			through = true
			check("coin " .. i .. " enters by the mouth", math.abs(x - H.mouth[1]) <= H.mouthHalf, true)
		end
	end
	local x, y = Plan.fall(coin, 1)
	check("coin " .. i .. " ends in its place", math.abs(x - coin.x) < 1e-6 and math.abs(y - coin.y) < 1e-6, true)
	check("coin " .. i .. " rests inside the glass", x > H.left and x < H.right and y > H.mouth[2] and y < H.base, true)
end

-- A customer's coin: one throw from beside the jar, over the rim and in, never through the glass.
for i, tip in Plan.TIPS do
	local side = 500
	local function at(x: number, y: number): Vector2
		return Vector2.new(400 + (x - 0.5) * side, 100 + y * side)
	end
	local from, mouth, rest = at(0.5 + tip.side * 0.55, 1.15), at(H.mouth[1], H.mouth[2] - 0.06), at(tip.x, tip.y)
	local top = at(0.5, Plan.TIP.top).Y
	local highest, was, entered = math.huge, false, 0
	for step = 0, 200 do
		local x, y, inside = Plan.tossed(step / 200, from, top, mouth, rest)
		highest = math.min(highest, y)
		if inside and not was then
			entered += 1
			check("tip " .. i .. " goes in by the mouth", math.abs(x - mouth.X) <= H.mouthHalf * side, true)
		elseif was and not inside then
			entered += 1
		end
		was = inside
		-- Over the rim's near corner the whole coin is above it.
		if not inside and math.abs(x - at(H.mouth[1], 0).X) < 0.3 * side and y > top + 1 and y < mouth.Y then
			check("tip " .. i .. " clears the rim", y + Plan.TIP.wide * side / 2 <= at(0, H.rimL[2]).Y + 0.04 * side, true)
		end
	end
	check("tip " .. i .. " goes in once", entered, 1)
	check("tip " .. i .. " goes up as high as it says", math.abs(highest - top) < 1, true)
	local x0, y0 = Plan.tossed(0, from, top, mouth, rest)
	local x1, y1 = Plan.tossed(1, from, top, mouth, rest)
	check("tip " .. i .. " leaves the customer", math.abs(x0 - from.X) < 0.01 and math.abs(y0 - from.Y) < 0.01, true)
	check("tip " .. i .. " ends in the pile", math.abs(x1 - rest.X) < 0.01 and math.abs(y1 - rest.Y) < 0.01, true)
	check("tip " .. i .. " rests inside the glass", tip.x > H.left and tip.x < H.right and tip.y > H.mouth[2] and tip.y < H.base, true)
end
check("the later tip is higher", Plan.TIPS[2].clink > Plan.TIPS[1].clink and Plan.TIPS[1].clink > Plan.CLINK[4], true)

-- In the room: more coins for a bigger tip, three at most, and the grade never waits long.
check("one coin flies for a small tip", TipDrop.flying(1) .. TipDrop.flying(2), "11")
check("two for a good one", TipDrop.flying(3) .. TipDrop.flying(5), "22")
check("three for a big one", TipDrop.flying(6) .. TipDrop.flying(9), "33")
for coins = 1, 9 do
	local landed, lead = TipDrop.lasts(coins, false)
	check("the grade waits for the coins, " .. coins, lead > landed and lead <= 1.6, true)
end

-- The view: nearer, and never past what the room's own view shows beside the counter.
for _, v in { { 90, 1500, 640, 1920, 1080 }, { 40, 1700, 600, 1920, 1080 }, { 20, 560, 220, 667, 375 } } do
	local x, _, near = Plan.lookAt(v[1], v[2], v[3], v[4], v[5])
	check("the view is nearer, " .. v[2], near >= 1, true)
	check("nothing beside the room comes in on the left, " .. v[2], near == 1 or x - v[4] / near / 2 >= -0.5, true)
	check("nor on the right, " .. v[2], near == 1 or x + v[4] / near / 2 <= v[4] + 0.5, true)
end

-- The spin sheet: every turn lands on one of its twelve cells.
for turns = -3, 3, 0.07 do
	local cell = Plan.frame(turns)
	check("a spin frame is on the sheet", cell >= 1 and cell <= Plan.SHEET.frames, true)
end
local cx, cy = Plan.cell(16)
check("the last cell's corner", cx == 768 and cy == 768, true)

-- One wipe from either side cleans the whole jar.
check("wiped to the right", Plan.cleaned(1, 1), 1)
check("wiped to the left", Plan.cleaned(0, -1), 1)
check("half way", Plan.cleaned(0.5, 1), 0.5)
check("past the edge", Plan.cleaned(1.4, 1), 1)
check("before the edge", Plan.cleaned(-0.4, 1), 0)

-- The card on every screen: area under the top bar and the bar's height.
for _, screen in { { 1104, 588, 36, "desktop window" }, { 1920, 1022, 58, "HD" }, { 1024, 732, 36, "iPad" }, { 960, 564, 36, "tablet 960x600" }, { 667, 338, 37, "phone 667x375" }, { 874, 365, 37, "notched 874x402" }, { 800, 323, 37, "Android 800x360" }, { 568, 283, 37, "small 568x320" } } :: { { any } } do
	local x, y, inset, at = screen[1], screen[2], screen[3], screen[4]
	local L = Plan.layout(x, y, inset)
	local top, foot = L.cardY - L.cardH / 2, L.cardY + L.cardH / 2
	check(at .. ": the card is about four fifths of the screen", L.cardH / (y + inset) >= 0.78 and L.cardH / (y + inset) <= 0.88, true)
	check(at .. ": the card ends on the screen", foot <= y - 2, true)
	check(at .. ": the emblem starts on the screen", top + L.emblemY - L.emblemPx / 2 >= -inset, true)
	check(at .. ": the jar stands out past both sides of the card", L.jarW > L.cardW * 1.04, true)
	check(at .. ": the jar is inside the screen", L.jarW < x * 0.9, true)
	check(at .. ": the jar is the biggest thing on the card", L.jarW * (H.base - H.top) / (H.right - H.left) > L.cardH * 0.42, true)
	-- Down the card: title, jar, benefit, button; nothing over anything else.
	local jarTop = L.jarY + (H.top - 0.5) * L.jar - top
	local jarFoot = L.jarY + (H.base - 0.5) * L.jar - top
	check(at .. ": the title is clear of the jar", L.titleY + L.titlePx * 0.5 <= jarTop + 1, true)
	check(at .. ": the benefit is clear of the jar", L.rewardY - L.rewardH / 2 >= jarFoot, true)
	check(at .. ": the button is clear of the benefit", L.buttonY - L.buttonH / 2 >= L.rewardY + L.rewardH / 2 - 1, true)
	check(at .. ": the button is inside the card", L.buttonY + L.buttonH / 2 <= L.cardH - 6 and L.buttonW <= L.cardW - 16, true)
	-- The floors: words 16 px, the title 18, a finger's 48.
	check(at .. ": text over the floors", L.linePx >= 16 and L.boastPx >= 16 and L.titlePx >= 18, true)
	check(at .. ": the button is a finger high", L.buttonH >= 48 and L.buttonW >= 48, true)
	-- The bubbles rise at the two sides, clear of the title's ends.
	for n = 1, 24 do
		local keep = L.titleMost / 2 + 20
		local lane = Plan.lane((Plan.bubble(n)), x, keep)
		check(at .. ": bubble " .. n .. " keeps to the open air", lane >= 0 and lane <= x and math.abs(lane - x / 2) >= math.min(keep, x * 0.44) - 0.01, true)
	end
	-- The dark jar before the wipe stands on the counter, all of it in view.
	local side, middle = Plan.stand(x, y, y * 0.6, y * 0.16)
	check(at .. ": the dark jar is in view", middle + (H.top - 0.5) * side >= y * 0.15, true)
	check(at .. ": the dark jar is big enough to wipe", side * (H.right - H.left) >= 96, true)
end

-- Every sound cue is at or under a button press.
for name, cue in Plan.CUE do
	check("cue " .. name .. " is no louder than a press", cue.gain <= 1 and cue.gain > 0, true)
end

local report = string.format("tip jar plan checks: %d passed, %d failed", passed, #failures)
if #failures > 0 then
	error(report .. "\n" .. table.concat(failures, "\n"))
end
return report
