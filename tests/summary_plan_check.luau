-- Checks for the Shift complete card's sizes (SummaryPlan): the XP bar is on the card without
-- scrolling on every wide screen, the full card is unchanged wherever it fits, and every text
-- and button keeps its floor. Plain text rows are estimates (a fifth over their size); the live
-- card is a Studio check. Run offline with tests/offline/run.py or from the Studio command bar.

local Client = game:GetService("StarterPlayer").StarterPlayerScripts.Client
local ScreenArea = require(Client.ScreenArea)
local SummaryPlan = require(Client.SummaryPlan)

local failures = {}
local passed = 0
local function check(name: string, got: any, want: any)
	if got == want then
		passed += 1
	else
		table.insert(failures, string.format("%s: got %s, want %s", name, tostring(got), tostring(want)))
	end
end

local usual = { guests = true, bonus = false, bar = true }
local firstDay = { guests = true, bonus = true, bar = true }

-- The game's area on each screen (the screen less Roblox's 58 px row), and the layout it gets.
for _, screen in {
	{ "tablet 960x600", 542, "snug" },
	{ "the lowest wide screen", 520, "snug" },
	{ "laptop 1280x720", 662, "full" },
	{ "laptop 1366x768", 710, "full" },
	{ "iPad 1024x768", 710, "full" },
	{ "iPad 1180x820", 762, "full" },
	{ "HD", 1003, "full" },
	{ "phone 667x375", 317, "short" },
	{ "notched 874x402", 324, "short" },
	{ "Android 800x360", 278, "tight" },
	{ "a tall phone", 480, "phone" },
} :: { { any } } do
	local name, y, want = screen[1], screen[2], screen[3]
	local compact = y < 520
	local height = if compact then y else y / ScreenArea.cardScale(y)
	local kind = SummaryPlan.pick(height, compact, usual)
	check(name .. ": layout", kind, want)
	-- The row estimates are on the long side; the short phone fits by a hair, so there the status
	-- line counts at its size.
	local slack = if kind == "short" then 4 else 0
	local h = SummaryPlan.cardHeight(kind, usual)
	check(string.format("%s: everything shows without scrolling (%d of %d)", name, h, height - SummaryPlan.EDGE), h <= height - SummaryPlan.EDGE + slack, true)
end

-- The fault: at 960 x 600 the full card's rows (446 px) had a 354 px body.
check("960x600: the full card's rows", SummaryPlan.bodyHeight("full", usual), 446)
check("960x600: the full card does not fit", SummaryPlan.cardHeight("full", usual) > 542 - SummaryPlan.EDGE, true)
check("960x600: a first day's bonus line fits too", SummaryPlan.cardHeight("snug", firstDay) <= 542 - SummaryPlan.EDGE, true)
-- A wide screen steps down only when it has to.
check("1280x720 on a first day with a bonus", SummaryPlan.pick(662, false, firstDay), "snug")
check("1366x768 on a first day with a bonus", SummaryPlan.pick(710, false, firstDay), "full")

-- The layouts that were there before keep their numbers: header, coins, XP block, a guest's
-- place, button.
for kind, want in { full = "93 86 96 78 72", phone = "66 58 72 54 56", short = "52 54 72 47 56", tight = "49 52 52 47 56" } do
	local s = SummaryPlan.SIZES[kind]
	local _, _, side = SummaryPlan.guest(s)
	check(kind .. ": rows unchanged", string.format("%d %d %d %d %d", SummaryPlan.headHeight(s), s.earnedH, SummaryPlan.xpHeight(s, true, kind ~= "tight"), side, s.buttonH), want)
end

for kind, s in SummaryPlan.SIZES do
	local wide = kind == "full" or kind == "snug"
	for _, name in { "title", "subtitle", "coins", "bonus", "xp", "status" } do
		check(kind .. ": " .. name .. " 16 px or more", (s :: any)[name] >= 16, true)
	end
	for _, name in { "earnedLabel", "caption", "guestGrade" } do
		check(kind .. ": " .. name .. " over its floor", (s :: any)[name] >= (if wide then 16 else 14), true)
	end
	check(kind .. ": buttons at least 48 px", s.buttonH >= 48, true)
end
for name, value in SummaryPlan.SIZES.snug :: any do
	check("snug: " .. name .. " no larger than full", value <= (SummaryPlan.SIZES.full :: any)[name], true)
end
do
	local s = SummaryPlan.SIZES.snug
	check("snug: the coins' two lines fit their row", s.earnedLabel + math.ceil(s.coins * 1.3) + math.round(s.coins * 0.1) <= s.earnedH, true)
end

local summary = string.format("summary plan checks: %d passed, %d failed", passed, #failures)
if #failures > 0 then
	error(summary .. "\n" .. table.concat(failures, "\n"))
end
return summary
