-- Pete's letter, the day card and the star plaque (PaperCard; Astra's v49 audit NOTE-01 and art
-- AR-62, AR-63, AR-68). The letter is drawn at 4:3 on every screen the audit asks for, its words
-- stay in the sheet's free areas (clear of the key and the drawn signature), the body keeps
-- 16 px with a 30% longer copy, and the button is at least 48 px high, on the sheet or under it.
-- The text widths are estimates (PaperCard's 0.55 em); the live labels are a Studio check.

local Client = game:GetService("StarterPlayer").StarterPlayerScripts.Client
local PaperCard = require(Client.PaperCard)
local ScreenArea = require(Client.ScreenArea)

local failures = {}
local passed = 0
local function check(name: string, got: any, want: any)
	if got == want then
		passed += 1
	else
		table.insert(failures, string.format("%s: got %s, want %s", name, tostring(got), tostring(want)))
	end
end

-- The copy, and the same copy 30% longer.
local body = PaperCard.NOTE.lines[1]
check("note: title", PaperCard.NOTE.title, "The keys are yours")
check("note: body", body, "One oven's broken, but the dough is good. Make your first pizza. We'll fix this place together.")
check("note: button", PaperCard.NOTE.button, "Let's open!")
check("note: drawn on the letter", PaperCard.NOTE.letter, "ar62_pete_letter")
local long = math.ceil(#body * 1.3)

-- The card area Main hands over: the game's own area (the screen less Roblox's 58 px row, and on
-- some phones less a home bar or a notch), phones (under 520 px high) as they are, larger screens
-- in the layer's own units (drawn larger by ScreenArea.cardScale).
local function areaOf(x: number, y: number): (Vector2, boolean)
	local compact = y < 520
	local k = if compact then 1 else ScreenArea.cardScale(y)
	return Vector2.new(x / k, y / k), compact
end

local function inside(inner: any, outer: any): boolean
	return inner.x >= outer.x and inner.y >= outer.y and inner.x + inner.w <= outer.x + outer.w and inner.y + inner.h <= outer.y + outer.h
end

-- The five screens of the audit and of the sweep of 24 Dec 2026, by the area the game had on them;
-- a 375 px high phone with a notch and an old 320 px high one are by the same sums, unseen.
for _, screen in { { 667, 317, "phone 667x375" }, { 704, 278, "Android 800x360" }, { 800, 302, "Android 800x360 with no home bar" }, { 750, 324, "notched 874x402" }, { 724, 297, "notched 812x375" }, { 568, 262, "small 568x320" }, { 960, 542, "tablet 960x600" }, { 1024, 710, "iPad 1024x768" }, { 1920, 1003, "HD" } } :: { { any } } do
	local area, compact = areaOf(screen[1], screen[2])
	for _, chars in { #body, long } do
		local L = PaperCard.letterLayout(area, compact, chars)
		local name = string.format("%s, %d chars", screen[3], chars)
		local s = L.sheet
		check(name .. ": sheet at 4:3", math.abs(s.w / s.h - 4 / 3) < 0.01, true)
		check(name .. ": fits the area across", L.w <= area.X - 32, true)
		check(name .. ": fits the area down", L.h <= area.Y - 16, true)
		check(name .. ": title on the sheet", inside(L.title, s), true)
		check(name .. ": body on the sheet", inside(L.body, s), true)
		-- Clear of the key (top left, to x 0.25, y 0.30) and the signature (x 0.78, y 0.78 on).
		check(name .. ": title right of the key", L.title.x >= s.w * 0.25, true)
		check(name .. ": body under the key", L.body.y >= s.h * 0.30, true)
		check(name .. ": body above the signature", L.body.y + L.body.h <= s.h * 0.78, true)
		if not L.below then
			check(name .. ": button on the sheet", inside(L.button, s), true)
			check(name .. ": button above the signature or left of it", L.button.x + L.button.w <= s.w * 0.78 or L.button.y + L.button.h <= s.h * 0.78, true)
		else
			check(name .. ": button under the sheet", L.button.y >= s.h, true)
		end
		check(name .. ": button at least 48 px high", L.button.h >= 48, true)
		check(name .. ": button at least 168 px wide", L.button.w >= 168, true)
		check(name .. ": body 16 px or more", L.textSize >= 16, true)
		check(name .. ": heading 18 px or more", L.titleSize >= 18, true)
		-- The body's estimated lines fit its band at full size.
		local lines = math.ceil(chars * L.textSize * 0.55 / (L.body.w * 0.9))
		-- (The longer copy would shrink on the smallest phone; the note itself does not.)
		check(name .. ": body fits at full size", lines * L.textSize * 1.25 <= L.body.h or (chars == long and area.Y < 270), true)
		check(name .. ": body clear of the button", L.body.y + L.body.h <= L.button.y, true)
		-- Lawson's fault of 24 Dec: on a 360 px high phone the button hung under the letter, over
		-- the tabs. The note's own words keep it on the sheet on every screen.
		if chars == #body then
			check(name .. ": the note's button is on the letter", L.below, false)
		end
		print(string.format("  %s: sheet %dx%d, title %dx%d, body %dx%d (%d lines), button %dx%d %s", name, s.w, s.h, L.title.w, L.title.h, L.body.w, L.body.h, lines, L.button.w, L.button.h, if L.below then "below" else "on the sheet"))
	end
end

-- Screens whose band holds the button are as they were before the short phones' fix: sheet
-- width, body height, button x, y and width.
for _, was in { { 667, 317, 401, 114, 88, 225, 209 }, { 750, 324, 410, 117, 90, 231, 213 }, { 874, 344, 437, 125, 100, 247, 220 }, { 960, 542, 701, 200, 187, 403, 300 }, { 1024, 710, 760, 217, 215, 440, 300 } } do
	local area, compact = areaOf(was[1], was[2])
	local L = PaperCard.letterLayout(area, compact, #body)
	check(string.format("%dx%d: unchanged", was[1], was[2]), string.format("%d %d %d %d %d", L.sheet.w, L.body.h, L.button.x, L.button.y, L.button.w), string.format("%d %d %d %d %d", was[3], was[4], was[5], was[6], was[7]))
end
-- The Android phone: the button keeps the band's foot and its 54 px, higher than its band.
do
	local L = PaperCard.letterLayout(Vector2.new(704, 278), true, #body)
	check("800x360: button 54 high", L.button.h, 54)
	check("800x360: button ends where its band does", math.abs(L.button.y + L.button.h - L.sheet.h * 0.93) <= 1, true)
	check("800x360: the letter uses the height it has", L.h, 262)
end
-- An area shorter than any phone's (or words that do not fit) still moves the button under a
-- smaller sheet, at 54 px, and the whole stays inside the area.
do
	local L = PaperCard.letterLayout(Vector2.new(640, 240), true, #body)
	check("640x240: button below", L.below, true)
	check("640x240: button under the sheet", L.button.y >= L.sheet.h, true)
	check("640x240: button 54 high", L.button.h, 54)
	check("640x240: fits down", L.h <= 240 - 16, true)
	check("640x240: sheet at 4:3", math.abs(L.sheet.w / L.sheet.h - 4 / 3) < 0.01, true)
	check("a long note on the Android phone goes under it too", PaperCard.letterLayout(Vector2.new(704, 278), true, 400).below, true)
end

-- The plaque's star centres, left to right, on the base's own shares.
do
	local P = PaperCard.PLAQUE
	check("plaque: five places", #P.x, 5)
	for i, px in { 163, 339, 512, 688, 862 } do
		check("plaque: star " .. i .. " x", math.abs(P.x[i] * 1024 - px) < 0.01, true)
		if i > 1 then
			check("plaque: star " .. i .. " right of the one before", P.x[i] > P.x[i - 1], true)
		end
	end
	check("plaque: y", math.abs(P.y * 256 - 126) < 0.01, true)
	check("plaque: star side", math.abs(P.star * 1024 - 174) < 0.01, true)
end

-- The day card's picture: 56 px on the small phones, larger with room.
check("picture 667x375", PaperCard.pictureSize(Vector2.new(667, 375), true), 56)
check("picture 800x360", PaperCard.pictureSize(Vector2.new(800, 360), true), 56)
check("picture 874x402", PaperCard.pictureSize(Vector2.new(874, 402), true), 72)
check("picture 1024x768", PaperCard.pictureSize(areaOf(1024, 768)), 112)
for _, id in { "rainy", "friday", "rush", "welldone", "team", "newest", "big", "party", "quiet", "heat" } do
	local spec = PaperCard.day({ card = id, day = 8 })
	check("day card " .. id .. ": has words", spec ~= nil, true)
	check("day card " .. id .. ": picture", spec and spec.picture, "ar68_day_" .. id)
end
check("plain day: no card", PaperCard.day({ day = 6 }), nil)

local summary = string.format("paper card checks: %d passed, %d failed", passed, #failures)
if #failures > 0 then
	error(summary .. "\n" .. table.concat(failures, "\n"))
end
return summary
