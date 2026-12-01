-- Make's first tool cell: the step strip and the flour gauge (StationLayout.makeStepCell and
-- StationLayout.flourGauge). The Studio sync of 2026-12-01 found the strip at -8 px at a
-- 567 px game height and the word "Ideal" under the gauge track's rim. These checks rebuild
-- the station size the way Main does (nav, hint strip, rail, an optional 44 px HUD row) at
-- every height from a 667x375 phone up, and require: the strip keeps at least MIN_STRIP px on
-- wide screens (the whole cell on a phone outside the flour step), the gauge fits its cell,
-- and the gauge's word, bracket and track rim never overlap.

local Client = game:GetService("StarterPlayer").StarterPlayerScripts.Client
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

-- Main's buildLayout numbers for a root of x by y (top: 0 with the HUD in Roblox's top bar,
-- 44 without).
local function cellFor(x: number, y: number, top: number): (any, any, boolean)
	local compact = y < 520
	local navH = if compact then 74 else math.clamp(math.round(y * 0.11), 74, 120)
	local railW = if compact then math.max(math.round(x * 0.27), 180) else math.clamp(math.round(x * 0.24), 280, 460)
	local strip = StationLayout.hintStripHeight(compact, y)
	local stationH = y - top - navH - strip
	local L = StationLayout.make(x - railW, stationH, compact)
	return L, StationLayout.makeStepCell(L.cellH, L.gridW, compact), compact
end

local sizes = {
	{ 667, 375, "phone, no top bar" },
	{ 667, 317, "phone under the top bar" },
	{ 1700, 567, "Studio window (sync still)" },
	{ 1280, 520, "smallest wide" },
	{ 1366, 768, "laptop" },
	{ 1920, 1080, "HD" },
	{ 1920, 1022, "HD under the top bar" },
}
for _, sz in sizes do
	-- A phone under Roblox's top bar has the HUD in that bar (top 0).
	for _, top in (if sz[2] == 317 then { 0 } else { 0, 44 }) do
		local name = string.format("%dx%d top %d (%s)", sz[1], sz[2], top, sz[3])
		local L, c, compact = cellFor(sz[1], sz[2], top)
		check(name .. ": strip height positive", c.stripH > 0, true)
		if compact then
			check(name .. ": phone strip has the whole cell", c.stripH, L.cellH)
			check(name .. ": phone gauge takes the cell while flouring", c.mode, "replace")
		else
			-- The one last-resort case: the shortest wide screen with the HUD in its own 44 px row
			-- (no top bar) leaves a 107 px cell, and the gauge takes it while flouring.
			local lastResort = sz[2] < 540 and top == 44
			check(name .. ": wide screens keep the strip while flouring", c.mode, if lastResort then "replace" else "beside")
			if c.mode == "beside" then
				check(name .. ": strip keeps MIN_STRIP beside the gauge", c.stripH >= StationLayout.MIN_STRIP, true)
				check(name .. ": gauge under the strip", c.gaugeY >= c.stripH, true)
			else
				check(name .. ": strip has the whole cell outside flouring", c.stripH, L.cellH)
			end
		end
		check(name .. ": gauge fits the cell", c.gaugeY + c.gaugeH <= L.cellH + 0.001, true)
		check(name .. ": gauge inside the column", c.gaugeW <= L.gridW, true)
		local g = StationLayout.flourGauge(c.gaugeW, c.short)
		check(name .. ": gauge height as laid out", g.height, c.gaugeH)
	end
end

-- The 567 px Studio case in numbers (it was -8 px).
do
	local L, c = cellFor(1700, 567, 0)
	check("567: strip at least 52 px", c.stripH >= 52, true)
	check("567: cell holds strip, gap and gauge", c.stripH + 4 + c.gaugeH <= L.cellH + 0.001, true)
	print(string.format("  1700x567: cell %.0f px, strip %.0f px, gauge %d x %d (%s)", L.cellH, c.stripH, c.gaugeW, c.gaugeH, if c.short then "short" else "full"))
	local L2, c2 = cellFor(1920, 1022, 0)
	print(string.format("  1920x1022: cell %.0f px, strip %.0f px, gauge %d x %d (%s)", L2.cellH, c2.stripH, c2.gaugeW, c2.gaugeH, if c2.short then "short" else "full"))
	local L3, c3 = cellFor(667, 317, 0)
	print(string.format("  667x317: cell %.0f px, gauge %d x %d while flouring", L3.cellH, c3.gaugeW, c3.gaugeH))
end

-- Nothing in the gauge overlaps, full and short, narrow to wide.
for _, short in { false, true } do
	for w = 140, 300, 20 do
		local g = StationLayout.flourGauge(w, short)
		local name = string.format("gauge %d %s", w, if short then "short" else "full")
		if g.labelY then
			check(name .. ": title above the word", g.titleY + g.titleSize + 2 <= g.labelY, true)
			check(name .. ": word above the bracket", g.labelY + g.labelH <= g.bracketY, true)
		end
		check(name .. ": bracket above the track's rim", g.bracketY + g.bracketH <= g.rimTop, true)
		check(name .. ": line under the pointer", g.pointerY + g.tri * 0.75 <= g.lineY, true)
		check(name .. ": card holds the line", g.lineY + g.lineSize + 2 <= g.height, true)
	end
end
check("short form has no word", StationLayout.flourGauge(200, true).labelY, nil)

local summary = string.format("make step cell checks: %d passed, %d failed", passed, #failures)
if #failures > 0 then
	error(summary .. "\n" .. table.concat(failures, "\n"))
end
return summary
