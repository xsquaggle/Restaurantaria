-- Make's first tool cell: the step strip and the flour gauge (StationLayout.makeStepCell and
-- StationLayout.flourGauge). The Studio sync of 2026-12-01 found the strip at -8 px at a
-- 567 px game height and the word "Ideal" under the gauge track's rim. These checks rebuild
-- the station size the way Main does (nav, hint strip, rail, an optional 44 px HUD row) at
-- every height from a 667x375 phone up, and require: the strip keeps at least MIN_STRIP px on
-- wide screens, the gauge fits its cell, and the gauge's word, bracket and track rim never
-- overlap. Since 2026-12-03 (Astra's QA round 2, MAKE-01) a phone keeps the whole strip while
-- flouring and the meter sits bare in the strip's node row ("inline"; it used to take the cell
-- and hide the strip): the meter must fit that row. The strip's own numbers are in
-- make_strip_check.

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
			check(name .. ": phone keeps the strip while flouring, the meter in its row", c.mode, "inline")
		else
			-- A wide screen puts the gauge card under the strip whenever a 64 px strip and the
			-- smallest card (140 px wide, short) both fit the cell; otherwise the strip keeps the
			-- cell and the meter sits in its row, as on a phone. The strip shows either way.
			local fits = L.cellH - 4 - StationLayout.MIN_STRIP >= StationLayout.flourGauge(StationLayout.GAUGE_MIN_W, true).height
			check(name .. ": gauge card under the strip when both fit", c.mode, if fits then "beside" else "inline")
			if c.mode == "beside" then
				check(name .. ": strip keeps MIN_STRIP beside the gauge", c.stripH >= StationLayout.MIN_STRIP, true)
				check(name .. ": gauge under the strip", c.gaugeY >= c.stripH, true)
			else
				check(name .. ": strip has the whole cell outside flouring", c.stripH, L.cellH)
			end
		end
		if c.mode == "inline" then
			-- The bare meter beside the active step, inside the strip's node row.
			local S = StationLayout.stepStrip(L.gridW, c.stripH, 5, 1, true)
			local m = S.meter :: any
			local g = StationLayout.flourGauge(m.w, true, true)
			check(name .. ": meter fits the node row's height", g.height <= m.h + 0.001, true)
			check(name .. ": meter inside the plate", m.x + m.w <= S.w - S.pad + 0.001, true)
			check(name .. ": meter clear of the active medallion", m.x >= S.nodes[1].x + S.nodes[1].d / 2 + 4, true)
			check(name .. ": meter at least 100 px long", m.w >= 100, true)
			check(name .. ": bare meter has no words", g.height < StationLayout.flourGauge(m.w, true).height, true)
		else
			check(name .. ": gauge fits the cell", c.gaugeY + c.gaugeH <= L.cellH + 0.001, true)
			check(name .. ": gauge inside the column", c.gaugeW <= L.gridW, true)
			local g = StationLayout.flourGauge(c.gaugeW, c.short)
			check(name .. ": gauge height as laid out", g.height, c.gaugeH)
		end
	end
end

-- The 567 px Studio case in numbers (it was -8 px).
do
	local L, c = cellFor(1700, 567, 0)
	check("567: strip at least 64 px", c.stripH >= 64, true)
	check("567: cell holds strip, gap and gauge", c.stripH + 4 + c.gaugeH <= L.cellH + 0.001, true)
	print(string.format("  1700x567: cell %.0f px, strip %.0f px, gauge %d x %d (%s)", L.cellH, c.stripH, c.gaugeW, c.gaugeH, if c.short then "short" else "full"))
	local L2, c2 = cellFor(1920, 1022, 0)
	print(string.format("  1920x1022: cell %.0f px, strip %.0f px, gauge %d x %d (%s)", L2.cellH, c2.stripH, c2.gaugeW, c2.gaugeH, if c2.short then "short" else "full"))
	local L3, c3 = cellFor(667, 317, 0)
	local m3 = StationLayout.stepStrip(L3.gridW, c3.stripH, 5, 1, true).meter :: any
	print(string.format("  667x317: cell %.0f px, strip kept, meter %.0f x %d in its row while flouring", L3.cellH, m3.w, StationLayout.flourGauge(m3.w, true, true).height))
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
