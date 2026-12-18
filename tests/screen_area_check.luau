-- Checks for the device pass of 2026-12-18: how far pictures run past the safe area
-- (ScreenArea), where the painted Order room lies, and Make's board on squarer screens. Run
-- offline with tests/offline/run.py or from the Studio command bar after a sync. Numbers only.

local Client = game:GetService("StarterPlayer").StarterPlayerScripts.Client
local ScreenArea = require(Client.ScreenArea)
local StationLayout = require(Client.StationLayout)

local failures = {}
local passed = 0
local function check(name: string, got: any, want: any)
	if got == want then
		passed += 1
	else
		table.insert(failures, string.format("%s: got %s, want %s", name, tostring(got), tostring(want)))
	end
end

local function box(x0: number, y0: number, x1: number, y1: number): any
	return { x0 = x0, y0 = y0, x1 = x1, y1 = y1 }
end

-- An iPhone 17 Pro in landscape, as Studio's simulator gave it, and a phone with no cut-out.
local notch = ScreenArea.measure(box(-62, -78, 812.4, 324.4), box(0, -58, 750.4, 324.4), box(0, 0, 750.4, 324.4))
check("notch left", notch.bleed.left, 62)
check("notch right", math.round(notch.bleed.right), 62)
check("notch top is past the safe area, not the top bar", notch.bleed.top, 20)
check("notch bottom", notch.bleed.bottom, 0)
local plain = ScreenArea.measure(box(0, -58, 667, 317), box(0, -58, 667, 317), box(0, 0, 667, 317))
for _, side in { "left", "right", "top", "bottom" } do
	check("plain phone " .. side, (plain.bleed :: any)[side], 0)
end
check("a plate stays put with no bleed", ScreenArea.past(0), 0)
check("a plate's corner leaves the screen with it", ScreenArea.past(62) >= 62 + 12, true)
check("the same area", ScreenArea.same(notch, notch), true)
check("another area", ScreenArea.same(notch, plain), false)

-- The painted room: no gap anywhere, and the room reaches the rail.
for _, c in {
	{ "phone", box(0, 0, 667, 375), 487 },
	{ "notched phone", box(-62, -20, 812, 382), 547 },
	{ "iPad", box(0, 0, 1024, 768), 744 },
	{ "iPad Pro", box(0, 0, 1376, 1032), 1046 },
	{ "HD", box(0, 0, 1920, 1080), 1460 },
	{ "wide window", box(0, 0, 2560, 1080), 2100 },
} do
	local name, cover, rail = c[1], c[2] :: any, c[3] :: number
	local x, y, w, h = ScreenArea.paintRoom(cover, rail, 1920, 1080)
	check(name .. ": covers the left", x <= cover.x0 + 1e-6, true)
	check(name .. ": covers the right", x + w >= cover.x1 - 1e-6, true)
	check(name .. ": covers the top", y <= cover.y0 + 1e-6, true)
	check(name .. ": covers the bottom", y + h >= cover.y1 - 1e-6, true)
	check(name .. ": the room reaches the rail", x + ScreenArea.ROOM_SHARE * w >= rail - 1e-6, true)
	check(name .. ": never stretched", math.abs(w / h - 1920 / 1080) < 1e-6, true)
end

check("cards: phone and iPad as laid out", ScreenArea.cardScale(709), 1)
check("cards: larger at 1080p", ScreenArea.cardScale(1022), 1.45)
check("cards: never past 1.8", ScreenArea.cardScale(2000), 1.8)

-- Make's board at the sizes Main gives the station (nav, hint strip and rail taken off).
for _, s in {
	{ "iPad 1024x768", 1024, 710, 0.7 },
	{ "iPad 1180x820", 1180, 762, 0.8 },
	{ "iPad Pro 1376x1032", 1376, 974, 0.72 },
	{ "10 inch tablet 960x600", 960, 542, 0.8 },
	{ "laptop 1366x768", 1366, 710, 0.8 },
	{ "HD", 1920, 1022, 0.8 },
} do
	local name, x, y, least = s[1], s[2] :: number, s[3] :: number, s[4] :: number
	local navH = math.clamp(math.round(y * 0.11), 74, 120)
	local railW = math.clamp(math.round(x * 0.24), 280, 460)
	local W, H = x - railW, y - navH - StationLayout.hintStripHeight(false, y)
	local L = StationLayout.make(W, H, false)
	check(string.format("%s: board at least %d%% of the station (%.0f of %.0f)", name, least * 100, L.mat, H), L.mat >= H * least, true)
	check(name .. ": board clear of the tools", L.cx - L.mat / 2 >= L.margin + L.gridW, true)
	check(name .. ": board inside the station", L.cx + L.mat / 2 <= W and L.mat <= H, true)
	check(name .. ": tools at least 48 px", L.cellW >= 48 and L.cellH >= 48, true)
	local c = StationLayout.makeStepCell(L.cellH, L.gridW, false)
	if c.mode == "beside" then
		local g = StationLayout.flourGauge(c.gaugeW, c.short)
		check(name .. ": the gauge's words clear its track", g.lineY >= g.trackY + 120 * g.k - 1e-6, true)
		check(name .. ": the gauge's card holds its words", g.lineY + g.lineSize + 2 <= g.height, true)
	end
end

if #failures > 0 then
	error("screen_area_check failed:\n" .. table.concat(failures, "\n"))
end
print(string.format("screen_area_check: %d checks passed", passed))
return string.format("screen_area_check: %d checks passed", passed)
