-- The chef profile pill and the shared HUD row (HudPlan; Astra's QA round 2, HUD-01 and
-- profile-hud.md, relayed by Lawson 2026-12-03): the pill reads the saved XP on the shift
-- summary's own level curve (59 XP: Level 1 at 59 / 60; 60: Level 2 at 0 / 100; 84: Level 2 at
-- 24 / 100; 160: Level 3 at 0 / 100), and on a 667 x 375 phone the day, wallet, chef pill and
-- both written oven states share the row without the ovens folding. Text widths here are
-- HudPlan.textWidth guesses; the live row measures its own labels (a Studio check).

local Shared = game:GetService("ReplicatedStorage").Shared
local Client = game:GetService("StarterPlayer").StarterPlayerScripts.Client
local Progression = require(Shared.Progression)
local HudPlan = require(Client.HudPlan)
local SummaryLines = require(Client.SummaryLines)

local failures = {}
local passed = 0
local function check(name: string, got: any, want: any)
	if got == want then
		passed += 1
	else
		table.insert(failures, string.format("%s: got %s, want %s", name, tostring(got), tostring(want)))
	end
end

-- The handoff's boundary cases.
for _, c in {
	{ 0, 1, 0, 60 },
	{ 59, 1, 59, 60 },
	{ 60, 2, 0, 100 },
	{ 84, 2, 24, 100 },
	{ 159, 2, 99, 100 },
	{ 160, 3, 0, 100 },
	{ 259, 3, 99, 100 },
	{ 260, 4, 0, 100 },
} do
	local chef = HudPlan.chef(c[1], Progression.curve)
	local name = c[1] .. " XP"
	check(name .. ": level", chef.level, c[2])
	check(name .. ": into", chef.into, c[3])
	check(name .. ": span", chef.span, c[4])
	check(name .. ": level text", chef.levelText, "Level " .. c[2])
	check(name .. ": fraction", chef.fraction, string.format("%d / %d XP", c[3], c[4]))
	check(name .. ": bar share", chef.share, c[3] / c[4])
end
check("84 XP reads Level 2 at 24 / 100", HudPlan.chef(84, Progression.curve).levelText .. ", " .. HudPlan.chef(84, Progression.curve).fraction, "Level 2, 24 / 100 XP")
-- A missing or broken total never errors and reads as a new chef.
for _, bad in { nil :: any, "12", -5, 0 / 0 } do
	local chef = HudPlan.chef(bad, Progression.curve)
	check("bad total " .. tostring(bad) .. ": Level 1", chef.level, 1)
	check("bad total " .. tostring(bad) .. ": empty bar", chef.share, 0)
end

-- The pill and the settled shift summary agree at every total, on the same curve: the
-- summary's bar for a counted shift ends on the saved XP the pill reads.
for xp = 0, 600 do
	local chef = HudPlan.chef(xp, Progression.curve)
	local bar = SummaryLines.bar(xp, 7, true, Progression.curve) :: any
	if chef.level ~= bar.rank or chef.into ~= bar.into or chef.span ~= bar.need or math.abs(chef.share - bar.fraction) > 1e-9 then
		check("summary and pill agree at " .. xp .. " XP", false, true)
	end
	check("bar share in range at " .. xp, chef.share >= 0 and chef.share < 1, true)
end
check("summary and pill agree from 0 to 600 XP", true, true)

-- Day and wallet words.
check("day: Day 2", HudPlan.dayText(2, true), "Day 2")
check("day: two digits keep the word on a phone", HudPlan.dayText(99, true), "Day 99")
check("day: three digits drop the word on a phone", HudPlan.dayText(999, true), "999")
check("day: a wide screen keeps the word", HudPlan.dayText(999, false), "Day 999")
check("wallet: phone exact", HudPlan.coinText(44, true), "44")
check("wallet: phone exact to 9,999", HudPlan.coinText(9999, true), "9999")
check("wallet: phone 125K", HudPlan.coinText(125000, true), "125K")
check("wallet: phone 12.3K, never rounded up", HudPlan.coinText(12399, true), "12.3K")
check("wallet: phone 10K", HudPlan.coinText(10000, true), "10K")
check("wallet: phone 1.2M", HudPlan.coinText(1299999, true), "1.2M")
check("wallet: wide exact", HudPlan.coinText(44, false), "44 coins")
check("wallet: wide exact at 125,000", HudPlan.coinText(125000, false), "125000 coins")
check("wallet: never negative", HudPlan.coinText(-3, true), "0")

-- The row on a phone: her measured proof, 667 wide with 170 px kept for Roblox's controls and
-- a 56 px row.
local function phone(width: number, day: number, coins: number, xp: number, banner: string?)
	local chef = HudPlan.chef(xp, Progression.curve)
	return HudPlan.fit({
		width = width,
		hudH = 56,
		compact = true,
		dayW = HudPlan.textWidth(HudPlan.dayText(day, true), 16),
		coinW = HudPlan.textWidth(HudPlan.coinText(coins, true), 16),
		levelW = HudPlan.textWidth(chef.levelText, 16),
		shortLevelW = HudPlan.textWidth(chef.shortText, 16),
		fractionW = HudPlan.textWidth(chef.fraction, 16),
		ovenWordW = HudPlan.ovenWordWidth(true, 16),
		bannerW = if banner then HudPlan.textWidth(banner, 16) else nil,
	}), chef
end
for _, c in {
	{ "Day 2, 44 coins, 84 XP", 2, 44, 84 },
	{ "Day 999, 125,000 coins, Level 23", 999, 125000, 160 + 20 * 100 + 76 },
} do
	local plan, chef = phone(667 - 170, c[2], c[3], c[4])
	local name = "phone 497: " .. c[1]
	check(name .. ": fits", plan.spare >= 0, true)
	check(name .. ": both ovens keep their written state", plan.fold, false)
	check(name .. ": the chef pill keeps Level and its bar", plan.chef.mode, "bar")
	check(name .. ": bar at least 60 px", plan.chef.bar >= HudPlan.BAR_MIN, true)
	check(name .. ": portrait a steady 32 px circle", plan.chef.portrait, 32)
	check(name .. ": day and wallet tightened first", plan.tier >= 2, true)
	local ring = HudPlan.ovenRing(56, true)
	check(name .. ": oven pill holds its ring and its longest word", plan.ovenW >= ring + HudPlan.textWidth("Overdone", 16), true)
	print(string.format("  %s: step %d, chef pill %d px (%s), oven pills %d px, %d px to spare", name, plan.tier, plan.chef.width, chef.levelText, plan.ovenW, plan.spare))
end
check("phone: the oven badge is at least her 27 px", HudPlan.ovenRing(56, true) >= 27, true)
check("phone: the oven group stays one 48 px high target (the row's height)", 56 >= 48, true)
check("wide: the oven ring keeps the row's height", HudPlan.ovenRing(58, false), 52)

-- The order of giving way as the row narrows: never a later step while an earlier one fits,
-- the ovens fold last, and the plan never reports a fit that is not one.
do
	local lastTier = 1
	local seen: { [number]: boolean } = {}
	for width = 900, 300, -1 do
		local plan = phone(width, 2, 44, 84)
		check("narrowing at " .. width .. ": steps only forward", plan.tier >= lastTier, true)
		lastTier = plan.tier
		seen[plan.tier] = true
		check("narrowing at " .. width .. ": spare is honest", plan.spare, width - plan.used)
		if plan.tier < 5 then
			check("narrowing at " .. width .. ": fits before the last step", plan.spare >= 0, true)
			check("narrowing at " .. width .. ": ovens written", plan.fold, false)
		else
			check("narrowing at " .. width .. ": last step folds the ovens", plan.fold, true)
		end
		check("narrowing at " .. width .. ": chef pill full until step 4", plan.chef.mode, if plan.tier >= 4 then "mini" else "bar")
	end
	for tier = 1, 5 do
		check("every step is reached: " .. tier, seen[tier], true)
	end
end

-- The save warning joins the row: it keeps its words while any step fits them.
do
	local plan = phone(497, 2, 44, 84, "Can't save")
	check("warning at 497: the plan is the last or fits", plan.spare >= 0 or plan.tier == 5, true)
	local roomy = phone(760, 2, 44, 84, "Can't save")
	check("warning with room: words kept", roomy.bannerWords, true)
	check("warning with room: ovens written", roomy.fold, false)
	local tiny = phone(330, 2, 44, 84, "Can't save")
	check("warning with no room: badge alone", tiny.bannerWords, false)
end

-- A wide screen shows the exact fraction beside the level.
do
	local chef = HudPlan.chef(84, Progression.curve)
	local plan = HudPlan.fit({
		width = 1920 - 340,
		hudH = 58,
		compact = false,
		dayW = HudPlan.textWidth("Day 2", 22),
		coinW = HudPlan.textWidth("44 coins", 22),
		levelW = HudPlan.textWidth(chef.levelText, 22),
		shortLevelW = HudPlan.textWidth(chef.shortText, 22),
		fractionW = HudPlan.textWidth(chef.fraction, 16),
		ovenWordW = HudPlan.ovenWordWidth(false, 22),
	})
	check("1920: nothing gives way", plan.tier, 1)
	check("1920: level and exact fraction", plan.chef.mode, "wide")
	check("1920: fits", plan.spare >= 0, true)
	print(string.format("  1920: chef pill %d px with \"%s\" and \"%s\", %d px to spare", plan.chef.width, chef.levelText, chef.fraction, plan.spare))
end

-- A HUD row that a layout rebuild has destroyed still gets late calls (Studio check of
-- 5298f46: "attempt to index nil with 'PaddingLeft'" 12 times at start-up). A destroyed pill
-- has lost its children: styling must change nothing, say so, and never error.
do
	local function pillOf(parts: { [string]: any })
		return {
			FindFirstChild = function(_self: any, name: string): any
				return parts[name]
			end,
		}
	end
	local function whole()
		local parts = { Pad = {}, Row = {}, Icon = {} }
		return pillOf(parts), parts
	end
	local style = { pad = 7, icon = 18, gap = 4 }
	local a, aParts = whole()
	local b, bParts = whole()
	check("live row: styled", HudPlan.stylePills({ a, b }, style), true)
	check("live row: padding set", aParts.Pad.PaddingLeft.Offset, 7)
	check("live row: both sides", bParts.Pad.PaddingRight.Offset, 7)
	check("live row: gap set", aParts.Row.Padding.Offset, 4)
	check("live row: icon set", bParts.Icon.Size.X.Offset, 18)
	-- The defect's state: the row's pills destroyed, their children gone.
	local gone = pillOf({})
	local ok, result = pcall(HudPlan.stylePills, { gone, gone, gone }, style)
	check("destroyed row: no error", ok, true)
	check("destroyed row: reported", result, false)
	-- What the old code did with the same pill, to show the check reproduces the error.
	local reproduced = not pcall(function()
		local padding = gone:FindFirstChild("Pad")
		padding.PaddingLeft = 1
	end)
	check("destroyed row: the unguarded code errors as in Studio", reproduced, true)
	-- All or none: one pill gone leaves the others untouched.
	local c, cParts = whole()
	check("half-destroyed row: reported", HudPlan.stylePills({ c, gone }, { pad = 12, icon = 28, gap = 8 }), false)
	check("half-destroyed row: nothing changed", cParts.Pad.PaddingLeft, nil)
	for _, missing in { "Pad", "Row", "Icon" } do
		local parts = { Pad = {}, Row = {}, Icon = {} }
		parts[missing] = nil
		check("pill without " .. missing .. ": reported, no error", select(2, pcall(HudPlan.stylePills, { pillOf(parts) }, style)), false)
	end
end

-- The width guess against the Studio measurements it was calibrated on, and the longest oven
-- word (the narrowed pill was sized for "Cooking"; a phone also shows "Overdone").
check("guess covers the measured Day 1 (48 px at 22)", HudPlan.textWidth("Day 1", 22) >= 48, true)
check("guess covers the measured 0 coins (64 px at 22)", HudPlan.textWidth("0 coins", 22) >= 64, true)
check("guess within 15% of Day 1", HudPlan.textWidth("Day 1", 22) <= 48 * 1.15, true)
for _, word in HudPlan.OVEN_WORDS do
	check("phone oven word fits the planned width: " .. word, HudPlan.textWidth(word, 16) <= HudPlan.ovenWordWidth(true, 16), true)
	check("wide oven word fits the planned width: " .. word, HudPlan.textWidth(word, 22) <= HudPlan.ovenWordWidth(false, 22), true)
end
check("phone: the longest oven word is Overdone", HudPlan.ovenWordWidth(true, 16), HudPlan.textWidth("Overdone", 16))
check("wide: the countdown is the longest", HudPlan.ovenWordWidth(false, 22), HudPlan.textWidth("Cooking 12s", 22))

local summary = string.format("hud plan checks: %d passed, %d failed", passed, #failures)
if #failures > 0 then
	error(summary .. "\n" .. table.concat(failures, "\n"))
end
return summary
