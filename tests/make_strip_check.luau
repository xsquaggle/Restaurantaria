-- The connected Make step strip, revision 3 (StationLayout.stepStrip; Astra's QA round 2,
-- MAKE-01, relayed by Lawson 2026-12-03: "Make the connected Make strip bigger and more
-- colorful ... At 667 x 375, start with a 24 px active icon, a 16 px verb and a 14 px count ...
-- If five nodes crowd the tool area, show the previous, current and next nodes. Keep the
-- current verb and total visible through flour, dough, roll, sauce and cheese."), and the
-- "Flour the board first." cue's place (StationLayout.flourCue). Layout numbers only: what is
-- drawn is checked in Studio.
--
-- Since the v49 audit (MAKE-01: "Roll and Sauce show only three of five icons") the station
-- draws the strip through MakeGuide.stepRow, which keeps every step wherever the row holds
-- them, shortening the connectors (to 4 px) before shrinking the medallions (to a 34 px current
-- one); these checks measure that composition, as drawn.

local Client = game:GetService("StarterPlayer").StarterPlayerScripts.Client
local StationLayout = require(Client.StationLayout)
local MakeGuide = require(Client.MakeGuide)

-- The strip as Make draws it.
local function strip(gridW: number, stripH: number, n: number, index: number, meter: boolean, verbs: any?): any
	return MakeGuide.stepRow(StationLayout.stepStrip(gridW, stripH, n, index, meter, verbs), n, index)
end

local failures = {}
local passed = 0
local function check(name: string, got: any, want: any)
	if got == want then
		passed += 1
	else
		table.insert(failures, string.format("%s: got %s, want %s", name, tostring(got), tostring(want)))
	end
end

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
	{ 667, 375, 0, "phone" },
	{ 667, 375, 44, "phone, HUD in its own row" },
	{ 667, 317, 0, "phone under the top bar" },
	{ 844, 390, 0, "wider phone" },
	{ 1280, 520, 44, "smallest wide, HUD row" },
	{ 1700, 567, 0, "Studio window" },
	{ 1366, 768, 0, "laptop" },
	{ 1920, 1080, 0, "HD" },
	{ 1024, 710, 0, "iPad" },
	{ 1180, 762, 0, "iPad, 10th generation" },
	{ 1376, 974, 0, "iPad Pro" },
	{ 960, 542, 0, "10 inch tablet" },
	{ 800, 302, 0, "short Android phone, 800x360" },
	{ 750, 324, 0, "notched phone" },
}
for _, sz in sizes do
	local L, c = cellFor(sz[1], sz[2], sz[3])
	-- Five steps (a cheese pizza) and six (a pizza with toppings), at every current step,
	-- and with the flour meter in the row where the cell calls for it.
	for _, n in { 5, 6 } do
		for index = 1, n do
			for _, meter in { false, true } do
				if meter and not (c.mode == "inline" and index <= 2) then
					continue
				end
				local name = string.format("%dx%d top %d (%s) step %d/%d%s", sz[1], sz[2], sz[3], sz[4], index, n, if meter then " with meter" else "")
				local S = strip(L.gridW, c.stripH, n, index, meter)
				check(name .. ": plate inside the cell", S.w <= L.gridW + 0.001 and S.h <= c.stripH + 0.001, true)
				check(name .. ": verb at least 16 px", S.verbSize >= 16, true)
				check(name .. ": count at least 14 px", S.countSize >= 14, true)
				check(name .. ": label band holds the verb", S.bandH >= S.verbSize + 4, true)
				check(name .. ": verb has room beside the count", S.verbW >= 6 * S.verbSize * 0.5, true)
				check(name .. ": node row under the band", S.rowTop >= S.bandY + S.bandH, true)
				check(name .. ": node row inside the plate", S.rowTop + S.rowH <= S.h, true)
				-- The current step is always drawn, exactly once, with the largest medallion.
				local cur, count = nil, 0
				for _, node in S.nodes do
					if node.index == index then
						cur = node
						count += 1
						check(name .. ": current state", node.state, "current")
					else
						check(name .. ": state of step " .. node.index, node.state, if node.index < index then "done" else "next")
					end
				end
				check(name .. ": current drawn once", count, 1)
				if cur then
					check(name .. ": active icon at least 24 px", cur.icon >= 24, true)
					check(name .. ": medallion inside the row", cur.d <= S.rowH + 0.001, true)
					for _, node in S.nodes do
						if node ~= cur then
							check(name .. ": other medallions smaller", node.d < cur.d, true)
							check(name .. ": other icons at least 14 px", node.icon >= 14, true)
						end
					end
				end
				-- Nothing overlaps or leaves the plate.
				for i, node in S.nodes do
					check(name .. ": node " .. i .. " inside the plate", node.x - node.d / 2 >= S.pad - 0.001 and node.x + node.d / 2 <= S.w - S.pad + 0.001, true)
					local nextNode = S.nodes[i + 1]
					if nextNode then
						check(name .. ": gap after node " .. i, nextNode.x - nextNode.d / 2 - (node.x + node.d / 2) >= 4, true)
						check(name .. ": in order", nextNode.index, node.index + 1)
					end
				end
				if meter then
					check(name .. ": the active step alone beside the meter", #S.nodes, 1)
				elseif S.windowed then
					-- Only where the row cannot hold every step even with 4 px connectors and the
					-- smallest medallions.
					check(name .. ": windowed only where every step cannot fit", MakeGuide.rowFit(S.w - S.pad * 2, S.rowH, n), nil)
					check(name .. ": window of three", #S.nodes, math.min(3, n))
					check(name .. ": hidden steps before", S.before, S.nodes[1].index > 1)
					check(name .. ": hidden steps after", S.after, S.nodes[#S.nodes].index < n)
				else
					check(name .. ": every step drawn", #S.nodes, n)
				end
			end
		end
	end
end

-- The handoff's own numbers at 667 x 375, and the v49 audit's five connected nodes.
do
	-- The tightest phone: a 317 px tall game area (667 x 375 less Roblox's 58 px top bar). The
	-- v49 audit found three of five nodes here; the connectors now give way first, so all five
	-- fit at full size: a 34 px current medallion (24 px icon) and 25 px others, 4 px apart.
	local L, c = cellFor(667, 317, 0)
	local S = strip(L.gridW, c.stripH, 5, 3, false)
	check("667x317: all five steps drawn", #S.nodes, 5)
	check("667x317: not windowed", S.windowed, false)
	check("667x317: no hidden steps", S.before or S.after, false)
	check("667x317: current medallion at full row height", S.nodes[3].d, math.floor(S.rowH))
	check("667x317: current medallion 34 px", S.nodes[3].d, 34)
	check("667x317: current icon 24 px", S.nodes[3].icon, 24)
	check("667x317: others 25 px", S.nodes[1].d, 25)
	check("667x317: other icons at least 14 px", S.nodes[1].icon >= 14, true)
	for i = 1, 4 do
		local a, b = S.nodes[i], S.nodes[i + 1]
		check("667x317: connector " .. i .. " at least 4 px", b.x - b.d / 2 - (a.x + a.d / 2) >= MakeGuide.CONNECTOR_MIN - 0.001, true)
	end
	-- StationLayout alone would still window this row: the fit is the station's (MakeGuide).
	check("667x317: StationLayout alone windows it", StationLayout.stepStrip(L.gridW, c.stripH, 5, 3, false).windowed, true)
	for index = 1, 5 do
		check("667x317: every step drawn at step " .. index, #strip(L.gridW, c.stripH, 5, index, false).nodes, 5)
	end
	-- Six steps (toppings) need 179 px of row: the phone keeps previous, current, next.
	local S6 = strip(L.gridW, c.stripH, 6, 3, false)
	check("667x317: six steps windowed", S6.windowed, true)
	check("667x317: previous, current, next of six", table.concat({ S6.nodes[1].index, S6.nodes[2].index, S6.nodes[3].index }, ","), "2,3,4")
	check("667: verb 16 px", S.verbSize, 16)
	check("667: count 14 px", S.countSize, 14)
	check("667: short words on the narrow plate", S.narrow, true)
	-- The longest short verb, "Flour board" (11 characters, about 0.58 of the size each), has
	-- room beside the count; the label's left inset is 6 px.
	check("667: room for the longest short verb", S.verbW - 6 >= math.ceil(11 * 0.58 * 16), true)
	check("667: the count's capsule holds 3/5", S.capsuleW >= math.ceil(3 * 0.6 * 14) + 6, true)
	print(string.format("  667x317 (tightest phone): plate %.0f x %.0f, row %.0f px inner, current medallion %d with a %d px icon, others %d with %d px", S.w, S.h, S.w - S.pad * 2, S.nodes[3].d, S.nodes[3].icon, S.nodes[1].d, S.nodes[1].icon))
	-- The rule's floor: five nodes need 34 + 4 * (25 + 4) = 150 px of row.
	check("five-node floor: 150 px fits", MakeGuide.rowFit(150, 34, 5), 34)
	check("five-node floor: 149 px does not", MakeGuide.rowFit(149, 34, 5), nil)
	check("five-node floor: a 33 px row does not", MakeGuide.rowFit(400, 33, 5), nil)
	check("connectors before icons: full size where 4 px connectors fit", MakeGuide.rowFit(44 + 4 * (33 + 4), 44, 5), 44)
	check("connectors before icons: one px less shrinks the medallion", MakeGuide.rowFit(44 + 4 * (33 + 4) - 1, 44, 5), 43)
	-- The 487 px work surface (667 x 375, the HUD in the top bar).
	local La, ca = cellFor(667, 375, 0)
	local Sa = strip(La.gridW, ca.stripH, 5, 3, false)
	check("667x375: all five steps drawn", #Sa.nodes, 5)
	check("667x375: full row height, no shrinking", Sa.nodes[3].d, math.floor(Sa.rowH))
	check("667x375: verb at least 16 px", Sa.verbSize >= 16, true)
	check("667x375: count at least 14 px", Sa.countSize >= 14, true)
	print(string.format("  667x375 (HUD in the top bar): plate %.0f x %.0f, verb %d px, count %d px, current medallion %d with a %d px icon, others %d with %d px", Sa.w, Sa.h, Sa.verbSize, Sa.countSize, Sa.nodes[3].d, Sa.nodes[3].icon, Sa.nodes[1].d, Sa.nodes[1].icon))
	local L2, c2 = cellFor(1920, 1080, 0)
	local S2 = strip(L2.gridW, c2.stripH, 5, 3, false)
	check("1920: every step drawn", S2.windowed, false)
	local Li, ci = cellFor(1024, 710, 0)
	check("iPad: all five steps drawn", strip(Li.gridW, ci.stripH, 5, 3, false).windowed, false)
	local Lp, cp = cellFor(1024, 768, 0)
	local Sp = strip(Lp.gridW, cp.stripH, 5, 3, false)
	check("1024x768: all five steps drawn", #Sp.nodes, 5)
	check("1024x768: full row height, no shrinking", Sp.nodes[3].d, math.floor(Sp.rowH))
	print(string.format("  1024x768: plate %.0f x %.0f, verb %d px, count %d px, current medallion %d with a %d px icon, others %d with %d px", Sp.w, Sp.h, Sp.verbSize, Sp.countSize, Sp.nodes[3].d, Sp.nodes[3].icon, Sp.nodes[1].d, Sp.nodes[1].icon))
	check("1920: bigger than revision 2's 1.9 times cap", S2.h > 60 * 1.9, true)
	print(string.format("  1920x1080: plate %.0f x %.0f, verb %d px, count %d px, current medallion %d with a %d px icon", S2.w, S2.h, S2.verbSize, S2.countSize, S2.nodes[3].d, S2.nodes[3].icon))
end

-- The early-dough cue: under the flour crock, left of the board, inside the station, clear of
-- the crock itself and of the tub the finger is on.
for _, sz in sizes do
	local L, _, compact = cellFor(sz[1], sz[2], sz[3])
	local q = StationLayout.flourCue(L, compact)
	local name = string.format("cue %dx%d top %d", sz[1], sz[2], sz[3])
	local rowTwo = L.margin + 2 * (L.cellH + L.gap)
	local tubTop, tubBottom = L.margin + L.cellH + L.gap, L.margin + 2 * L.cellH + L.gap
	check(name .. ": text at least 16 px", q.textSize >= 16, true)
	check(name .. ": under the crock's cell", q.y >= rowTwo, true)
	check(name .. ": below the tub the finger is on", q.y >= tubBottom and tubTop < q.y, true)
	check(name .. ": inside the tool column, clear of the board", q.x + q.w <= L.left, true)
	check(name .. ": inside the station", q.y + q.h <= L.margin + 3 * L.cellH + 2 * L.gap + 0.001, true)
	check(name .. ": holds its lines", q.h >= q.lines * (q.textSize + 2), true)
	check(name .. ": arrow between the crock and the chip", q.arrowY <= q.y and q.arrowY >= tubBottom - 0.001, true)
	check(name .. ": arrow under the crock", q.arrowX >= L.margin and q.arrowX <= L.margin + L.cellW, true)
end

-- The whole verb always fits its label (Studio check of 5298f46: "Flour the...", "Add
-- the...", "Roll the...", "Spread the..." at 1680 x 605, a 179 px label at 31 px). At every
-- size and every step the chosen verb, at the chosen size, is no wider than the label by the
-- width guess, never under 16 px; the full words are used wherever they fit.
do
	local HudPlan = require(Client.HudPlan)
	local VERBS = {
		{ full = "Flour the board", short = "Flour board" },
		{ full = "Add the dough", short = "Add dough" },
		{ full = "Roll the dough", short = "Roll dough" },
		{ full = "Spread the sauce", short = "Add sauce" },
		{ full = "Add the cheese", short = "Add cheese" },
		{ full = "Add the toppings", short = "Toppings" },
	}
	local verbSizes = table.clone(sizes)
	table.insert(verbSizes, { 1680, 605, 0, "the Studio check's viewport" })
	table.insert(verbSizes, { 1680, 547, 0, "the Studio check's game area under the top bar" })
	for _, sz in verbSizes do
		local L, c = cellFor(sz[1], sz[2], sz[3])
		for _, n in { 5, 6 } do
			for index = 1, n do
				for _, meter in { false, true } do
					if meter and not (c.mode == "inline" and index <= 2) then
						continue
					end
					local v = VERBS[index]
					local S = StationLayout.stepStrip(L.gridW, c.stripH, n, index, meter, v)
					local name = string.format("verb %dx%d top %d step %d/%d%s", sz[1], sz[2], sz[3], index, n, if meter then " with meter" else "")
					local room = S.verbW - math.max(6, math.floor(6 * S.k))
					check(name .. ": a verb is chosen", S.verbText == v.full or S.verbText == v.short, true)
					check(name .. ": at least 16 px", S.verbSize >= 16, true)
					check(name .. ": the whole verb fits its label", HudPlan.textWidth(S.verbText, S.verbSize) <= room, true)
					check(name .. ": reported as fitting", S.verbFits, true)
					check(name .. ": label band still holds the type", S.bandH >= S.verbSize + 4, true)
					local plain = StationLayout.stepStrip(L.gridW, c.stripH, n, index, meter)
					check(name .. ": never larger than the plate's type", S.verbSize <= plain.verbSize, true)
					-- The full words wherever they fit at two thirds of the plate's size or more.
					local floor = math.max(16, math.ceil(plain.verbSize * 0.66))
					if HudPlan.textWidth(v.full, floor) <= room then
						check(name .. ": full words where they fit", S.verbText, v.full)
						check(name .. ": at the largest size that fits", S.verbSize == plain.verbSize or HudPlan.textWidth(v.full, S.verbSize + 1) > room, true)
					else
						check(name .. ": short words where the full would be too small", S.verbText, v.short)
					end
				end
			end
		end
	end
	-- The Studio case in numbers: before the fix the label showed the full verb at the plate's
	-- size whatever its width.
	-- A 1680 x 547 game area (the 605 px viewport less Roblox's 58 px top bar) gives the
	-- measured strip: 31 px type and a 179 px label, the meter in the strip's row.
	local L, c = cellFor(1680, 547, 0)
	local before = StationLayout.stepStrip(L.gridW, c.stripH, 5, 1, c.mode == "inline")
	local after = StationLayout.stepStrip(L.gridW, c.stripH, 5, 1, c.mode == "inline", VERBS[1])
	check("1680x605: the measured 31 px type", before.verbSize, 31)
	check("1680x605: the measured label, about 179 px", math.abs(before.verbW - math.max(6, math.floor(6 * before.k)) - 179) <= 3, true)
	local room = before.verbW - math.max(6, math.floor(6 * before.k))
	check("1680x605: the full verb at the plate's size did not fit (the defect)", HudPlan.textWidth("Flour the board", before.verbSize) > room, true)
	check("1680x605: the verb shown now fits", HudPlan.textWidth(after.verbText, after.verbSize) <= room, true)
	check("1680x605: the full words", after.verbText, "Flour the board")
	check("1680x605: well over the 16 px floor", after.verbSize >= 20, true)
	print(string.format("  1680x605: label room %.0f px; \"Flour the board\" at %d px needs %d (cut off before); now \"%s\" at %d px needs %d", room, before.verbSize, HudPlan.textWidth("Flour the board", before.verbSize), after.verbText, after.verbSize, HudPlan.textWidth(after.verbText, after.verbSize)))
end

local summary = string.format("make strip checks: %d passed, %d failed", passed, #failures)
if #failures > 0 then
	error(summary .. "\n" .. table.concat(failures, "\n"))
end
return summary
