-- The flour amount gauge's states (Lawson 2026-12-01; Astra Reply 23 section 1): "Keep pouring"
-- under Config.Make.flourIdeal stamps, "Just right! Stop pouring" up to flourPlenty (the clump
-- line), "Too much! Stop pouring" past it; the bar is full at flourMaxStamps. flourIdeal 36 is
-- a new proposed number. Guidance only: the Dough grade is unchanged (checked below).

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local MakeDough = require(Shared.MakeDough)

local failures = {}
local passed = 0
local function check(name: string, got: any, want: any)
	if got == want then
		passed += 1
	else
		table.insert(failures, string.format("%s: got %s, want %s", name, tostring(got), tostring(want)))
	end
end

local cfg = Config.Make
check("proposal: ideal from 36 stamps", cfg.flourIdeal, 36)
check("existing: too much past the clump line 64", cfg.flourPlenty, 64)
check("existing: the bar is full at 96", cfg.flourMaxStamps, 96)
for _, c in { { 0, "low" }, { 35, "low" }, { 36, "ideal" }, { 64, "ideal" }, { 65, "over" }, { 96, "over" } } do
	local g = MakeDough.flourGauge(c[1])
	check(c[1] .. " stamps: " .. c[2], g.state, c[2])
	check(c[1] .. " stamps: words", g.text, MakeDough.FLOUR_WORDS[c[2]])
end
check("the band stays fixed", MakeDough.flourGauge(10).from, MakeDough.flourGauge(90).from)
check("band start share", MakeDough.flourGauge(0).from, 36 / 96)
check("band end share", MakeDough.flourGauge(0).to, 64 / 96)
check("the fill never passes the bar", MakeDough.flourGauge(200).share, 1)
-- The pointer only moves forward as flour goes on (one fast pour crossing both lines).
local last, states = -1, {}
for n = 0, 96 do
	local g = MakeDough.flourGauge(n)
	check("forward at " .. n, g.share >= last, true)
	last = g.share
	if states[#states] ~= g.state then
		table.insert(states, g.state)
	end
end
check("one pour passes low, ideal, over in order", table.concat(states, ","), "low,ideal,over")
check("three wordings differ", MakeDough.FLOUR_WORDS.low ~= MakeDough.FLOUR_WORDS.ideal and MakeDough.FLOUR_WORDS.ideal ~= MakeDough.FLOUR_WORDS.over, true)

local summary = string.format("flour gauge checks: %d passed, %d failed", passed, #failures)
if #failures > 0 then
	error(summary .. "\n" .. table.concat(failures, "\n"))
end
return summary
