-- Checks for the tip jar's moment as numbers (TipJarPlan): the order and spacing of its beats, the
-- coins' falls, and where everything stands on every screen. Pure; run by tests/offline/run.py.

local Client = game:GetService("StarterPlayer").StarterPlayerScripts.Client
local Plan = require(Client.TipJarPlan)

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
local order = { R.shine, R.crouch, R.burst, R.card, R.emblem, R.title, R.land, R.coins, R.hop, R.payoff, R.settle, R.total }
for i = 2, #order do
	check("beat " .. i .. " comes after the one before", order[i] > order[i - 1], true)
end
-- Near the brief's targets (seconds after the last wipe): burst .3, card .7, title 1, landing 1.4,
-- coins 1.9, benefit 2.4 to 3.
for _, beat in { { "burst", R.burst, 0.3 }, { "card", R.card, 0.7 }, { "title", R.title, 1.0 }, { "land", R.land, 1.4 }, { "coins", R.coins, 1.9 }, { "benefit", R.reward, 2.5 }, { "light on Continue", R.settle, 3.0 } } do
	check(beat[1] .. " is within 0.2 s of the brief", math.abs(beat[2] - beat[3]) <= 0.2, true)
end

-- Four coins, one after another, each up the scale; the last is in before the benefit counts.
for n = 2, 4 do
	check("coin " .. n .. " drops after coin " .. (n - 1), Plan.dropAt(n) > Plan.dropAt(n - 1), true)
	check("clink " .. n .. " is higher", Plan.CLINK[n] > Plan.CLINK[n - 1], true)
end
check("the first coin leaves when the beat says", math.abs(Plan.dropAt(1) - R.coins) < 1e-9, true)
check("the last coin is in before the payoff", Plan.dropAt(4) + R.coinFall < R.payoff, true)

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
	check(at .. ": the benefit is clear of the jar", L.rewardY - L.iconPx / 2 >= jarFoot, true)
	check(at .. ": the button is clear of the benefit", L.buttonY - L.buttonH / 2 >= L.rewardY + L.rewardH / 2 - 1, true)
	check(at .. ": the button is inside the card", L.buttonY + L.buttonH / 2 <= L.cardH - 6 and L.buttonW <= L.cardW - 16, true)
	-- The floors: words 16 px, the title 18, a finger's 48.
	check(at .. ": text over the floors", L.labelPx >= 16 and L.titlePx >= 18, true)
	check(at .. ": the button is a finger high", L.buttonH >= 48 and L.buttonW >= 48, true)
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
