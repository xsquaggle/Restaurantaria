--!strict
-- Station layout numbers worked out from sizes alone, kept apart from the stations' drawing
-- so a re-skin or a motion pass can reuse them and the offline checks can measure them
-- without a client. Nothing here changes food, input meaning or grades: these are where
-- things are drawn.

local HudPlan = require(script.Parent.HudPlan)

local StationLayout = {}

-- The reserved hint strip between the work surface and the tab bar. Phones use 31 px (34
-- before slice 4): the 3 px go back to the stations so the Make board reaches the agreed
-- 190 px pizza frame on a 667x375 phone. 31 px still holds one 16 px line in Astra's chip.
function StationLayout.hintStripHeight(compact: boolean, screenY: number): number
	return if compact then 31 else math.clamp(math.round(screenY * 0.05), 40, 56)
end

-- The pizza frame F is radius 1 in pizza-local units and the visible mat radius 1 / 0.9.
StationLayout.FRAME_SHARE = 0.9

export type MakeLayout = {
	margin: number,
	gap: number,
	cellW: number,
	cellH: number,
	gridW: number,
	F: number, -- pizza frame, px
	mat: number, -- visible mat (the board's disc), px
	left: number, -- x where the board's column starts
	cx: number,
	cy: number,
}

-- Make's dough, sauce and cheese steps: the tool column (two across, three rows) on the left
-- and the board on the right. The board meets the station's top and bottom on a phone.
-- The tools' cells follow the station's height, which on a squarer screen (an iPad's 4:3) took
-- most of the width and left a board half the size of the toppings step's (241 px of a 591 px
-- station, device pass 2026-12-18). There the cells give way, down to CELL_MIN or a sixth of
-- the width, until the board is BOARD_SHARE of the station's height, what a 16:9 screen gets.
StationLayout.BOARD_SHARE = 0.85
StationLayout.CELL_MIN = 110
function StationLayout.make(W: number, H: number, compact: boolean): MakeLayout
	local margin = if compact then 6 else math.clamp(math.round(H * 0.03), 6, 24)
	local gap = if compact then 4 else math.max(4, math.round(W * 0.01))
	local cellH = (H - margin * 2 - gap * 2) / 3
	local cellW = cellH * 76 / 62
	if not compact then
		local wanted = math.min(H - margin * 2, H * StationLayout.BOARD_SHARE)
		local room = (W - margin * 3 - gap - wanted) / 2
		cellW = math.min(cellW, math.max(room, StationLayout.CELL_MIN, W * 0.16))
	end
	local gridW = cellW * 2 + gap
	local matMax = math.min(H - (if compact then 0 else margin * 2), W - gridW - margin * 3)
	local F = math.floor(matMax * StationLayout.FRAME_SHARE)
	local mat = math.ceil(F / StationLayout.FRAME_SHARE - 1e-9)
	local left = margin * 2 + gridW
	return {
		margin = margin,
		gap = gap,
		cellW = cellW,
		cellH = cellH,
		gridW = gridW,
		F = F,
		mat = mat,
		left = left,
		cx = left + (W - margin - left) / 2,
		cy = H / 2,
	}
end

-- The flour amount gauge (FlourGauge) laid out for a width: every y in px from the card's top.
-- The track art (the r21 cheese gauge, 512 x 128) is opaque from y 8 to 120 and its well runs
-- y 36 to 92. The bracket sits on top of the track's visible rim and the word "Ideal" above
-- the bracket, so neither touches the rim (the Studio sync found "Ideal" under it, 2026-12-01).
-- `short` drops the title and the "Ideal" word and tightens the padding, for small cells.
StationLayout.GAUGE_ART = { width = 512, height = 128, rimTop = 8, wellTop = 36, wellH = 56, clipX = 37, clipW = 438 }
export type GaugeLayout = {
	short: boolean,
	pad: number,
	trackW: number,
	trackH: number,
	k: number,
	titleY: number?,
	labelY: number?,
	labelH: number,
	titleSize: number,
	labelSize: number,
	bracketY: number,
	bracketH: number,
	trackY: number,
	rimTop: number, -- the track's visible top, px from the card's top
	wellTop: number, -- inside the track
	wellH: number,
	pointerY: number,
	tri: number,
	lineY: number,
	lineSize: number,
	height: number,
}
function StationLayout.flourGauge(width: number, short: boolean, bare: boolean?): GaugeLayout
	local A = StationLayout.GAUGE_ART
	-- `bare` (the meter set into the step strip's node row): the track, bracket and pointer
	-- alone, no card, padding or words.
	local pad = if bare then 0 elseif short then 4 else 12
	local titleSize, labelSize = 16, 14
	local bracketH = if short then 4 else 6
	local tri = if short then 8 else 12
	local lineSize = if short then 16 else 20
	local trackW = width - pad * 2
	local k = trackW / A.width
	local y = pad
	local titleY, labelY = nil, nil
	if not short then
		titleY = y
		y += titleSize + 2
		labelY = y
		y += labelSize + 2
	end
	local bracketY = y
	-- The track's visible rim starts 1 px under the bracket bar.
	local trackY = bracketY + bracketH + 1 - A.rimTop * k
	local wellTop, wellH = A.wellTop * k, A.wellH * k
	local pointerY = trackY + wellTop + wellH + 1
	-- Under the pointer and under the track's lower rim, whichever is lower: on a wide gauge the
	-- rim reaches further down than the pointer, and the words lay across it (iPad, 2026-12-18).
	local lineY = math.max(pointerY + tri * 0.75, trackY + (A.height - A.rimTop) * k) + (if short then 0 else 2)
	return {
		short = short,
		pad = pad,
		trackW = trackW,
		trackH = A.height * k,
		k = k,
		titleY = titleY,
		labelY = labelY,
		labelH = if short then 0 else labelSize + 2,
		titleSize = titleSize,
		labelSize = labelSize,
		bracketY = bracketY,
		bracketH = bracketH,
		trackY = trackY,
		rimTop = trackY + A.rimTop * k,
		wellTop = wellTop,
		wellH = wellH,
		pointerY = pointerY,
		tri = tri,
		lineY = lineY,
		lineSize = lineSize,
		height = if bare then math.ceil(pointerY + tri * 0.75) else math.ceil(lineY + lineSize + 2 + pad),
	}
end

-- Make's first tool cell holds the step strip and, while flouring, the flour gauge. The strip
-- always keeps at least MIN_STRIP px on wide screens (the Studio sync found it at -8 px at a
-- 567 px game height, 2026-12-01): the gauge drops its title and narrows before the strip
-- gives way ("beside": the gauge card sits under the strip, below the active first step).
-- Phones (64 px cells) and, as a last resort, very short wide screens keep the whole strip and
-- set a bare meter into its node row beside the active flour step ("inline"; Astra's QA round
-- 2, MAKE-01: the gauge used to take the cell and the step strip stepped aside, so no verb or
-- count showed while flouring). The words then stand in the footer alone.
-- 64 px since 2026-12-03 (52 before): the plate a 667 x 375 phone gets, the least that holds a
-- 16 px verb and a 24 px active icon.
StationLayout.MIN_STRIP = 64
StationLayout.GAUGE_MAX_W = 300
StationLayout.GAUGE_MIN_W = 140
export type StepCell = { mode: string, gaugeW: number, short: boolean, gaugeH: number, gaugeY: number, stripH: number }
function StationLayout.makeStepCell(cellH: number, gridW: number, compact: boolean): StepCell
	local function fitWidth(start: number, room: number): (number?, GaugeLayout?)
		local w = start
		while w >= StationLayout.GAUGE_MIN_W do
			local g = StationLayout.flourGauge(w, true)
			if g.height <= room then
				return w, g
			end
			w -= 4
		end
		return nil, nil
	end
	local function inline(): StepCell
		-- The meter's own size comes from the strip (StationLayout.stepStrip's meter).
		return { mode = "inline", gaugeW = 0, short = true, gaugeH = 0, gaugeY = 0, stripH = cellH }
	end
	if compact then
		return inline()
	end
	local inner = 4
	local room = cellH - inner - StationLayout.MIN_STRIP
	local w0 = math.min(gridW, StationLayout.GAUGE_MAX_W)
	for _, short in { false, true } do
		local g = StationLayout.flourGauge(w0, short)
		if g.height <= room then
			return { mode = "beside", gaugeW = w0, short = short, gaugeH = g.height, gaugeY = cellH - g.height, stripH = cellH - g.height - inner }
		end
	end
	local w, g = fitWidth(w0, room)
	if w and g then
		return { mode = "beside", gaugeW = w, short = true, gaugeH = g.height, gaugeY = cellH - g.height, stripH = cellH - g.height - inner }
	end
	return inline()
end

-- The connected step strip (revision 3; Astra's QA round 2, MAKE-01 and
-- make-step-strip-design.png, relayed by Lawson 2026-12-03: "Make the connected Make strip
-- bigger and more colorful"): one teal plate, a cream label band across its top with the
-- current verb and the count ("Roll dough", "3/5"), and the steps as medallions on one
-- connector below. Her 186 x 60 proportion, as large as the cell allows (up to 2.4 times).
-- The current medallion is the largest, with at least a 24 px icon on a 667 x 375 phone; when
-- every step would crowd the row, only the previous, the current and the next are drawn (the
-- count keeps the total). `meter`: the flour meter sits in the node row beside the active
-- flour step (makeStepCell "inline"), and the other nodes step aside for that step alone.
StationLayout.STRIP_MAX = 2.4
StationLayout.STRIP_ICON = 0.72 -- the current icon's share of its medallion
export type StripNode = { index: number, state: string, x: number, d: number, icon: number }
export type StepStrip = {
	w: number,
	h: number,
	k: number,
	pad: number,
	bandY: number,
	bandH: number,
	verbSize: number,
	countSize: number,
	capsuleW: number,
	verbW: number,
	narrow: boolean,
	verbText: string, -- the verb as it fits the label ("" when no verbs were given)
	verbFits: boolean, -- false: even the short verb at 16 px is wider than the label (by the guess)
	cy: number,
	rowTop: number,
	rowH: number,
	windowed: boolean,
	before: boolean, -- steps hidden before the first node drawn
	after: boolean, -- steps hidden after the last node drawn
	nodes: { StripNode },
	meter: { x: number, y: number, w: number, h: number }?,
}
-- verbs: the current step's verb in full and short ("Flour the board", "Flour board"). The
-- label takes the full verb at the largest type size that fits, down to two thirds of the
-- plate's size; under that the short verb at its largest fit. Never under 16 px (the Studio
-- check of 5298f46 found every verb cut off at 1680 x 605: "Flour the..." in a 179 px label
-- at 31 px). Widths are HudPlan.textWidth guesses, wide on purpose; the label itself also
-- shrinks to fit at run time, to the same 16 px floor.
function StationLayout.stepStrip(gridW: number, stripH: number, n: number, index: number, meter: boolean, verbs: { full: string, short: string }?): StepStrip
	local h = math.min(stripH, 60 * StationLayout.STRIP_MAX)
	local w = math.min(gridW, h * 186 / 60)
	h = math.min(h, w * 60 / 186 * 1.25)
	local k = h / 60
	local pad = math.max(4, math.floor(5 * k))
	local verbSize = math.max(16, math.floor(15 * k))
	local countSize = math.max(14, math.floor(12 * k))
	local bandY = math.max(3, math.floor(3 * k))
	local bandH = math.max(verbSize + 6, math.floor(21 * k))
	local narrow = w < 220
	-- The count's capsule: "3/5" on a narrow plate, "3 of 5" otherwise (three or six
	-- characters at about 0.56 of the size, the widest pair of digits allowed for).
	local capsuleW = math.ceil(countSize * (if narrow then 1.7 else 3.4)) + math.floor(8 * k)
	local verbW = w - pad * 2 - capsuleW - math.floor(6 * k)
	-- The verb's own room: the label starts max(6, 6k) px inside the band.
	local verbRoom = verbW - math.max(6, math.floor(6 * k))
	local verbText, verbFits = "", true
	if verbs then
		local function largest(text: string): number
			local size = verbSize
			while size > 16 and HudPlan.textWidth(text, size) > verbRoom do
				size -= 1
			end
			return size
		end
		-- The full words down to two thirds of the plate's type size; under that the short
		-- words read better large than the full words small.
		local fullSize = largest(verbs.full)
		if HudPlan.textWidth(verbs.full, fullSize) <= verbRoom and fullSize >= math.max(16, math.ceil(verbSize * 0.66)) then
			verbText, verbSize = verbs.full, fullSize
		else
			verbText, verbSize = verbs.short, largest(verbs.short)
			verbFits = HudPlan.textWidth(verbText, verbSize) <= verbRoom
		end
	end
	local rowTop = bandY + bandH + math.max(2, math.floor(2 * k))
	local rowH = h - rowTop - math.max(3, math.floor(3 * k))
	local inner = w - pad * 2
	local dCur = math.floor(rowH)
	local dOther = math.floor(dCur * 0.76)
	local gapMin = math.max(6, math.floor(6 * k))
	local first, last = 1, n
	local windowed = false
	if meter then
		first, last = index, index
	elseif dCur + (n - 1) * (dOther + gapMin) > inner then
		-- Every step at a smaller size first, as long as the current icon keeps 24 px and the others
		-- 14 (an iPad's column; Astra response 27: "Restore all five icons"); else three of them.
		local fit = math.floor((inner - (n - 1) * gapMin) / (1 + (n - 1) * 0.76))
		if fit * StationLayout.STRIP_ICON >= 24 and math.floor(fit * 0.76) * 0.62 >= 14 then
			dCur = fit
			dOther = math.floor(fit * 0.76)
		else
			windowed = true
		end
	end
	if windowed then
		first = math.clamp(index - 1, 1, math.max(1, n - 2))
		last = math.min(n, first + 2)
	end
	local nodes: { StripNode } = {}
	local shown = last - first + 1
	local total = dCur + (shown - 1) * dOther
	-- Even gaps between the medallions; a windowed row keeps to the left with the gap it needs.
	local gap = if shown > 1 then (inner - total) / (shown - 1) else 0
	if windowed then
		gap = math.min(gap, dOther * 0.9)
	end
	local x = pad
	for i = first, last do
		local d = if i == index then dCur else dOther
		table.insert(nodes, {
			index = i,
			state = if i == index then "current" elseif i < index then "done" else "next",
			x = x + d / 2,
			d = d,
			-- Kept at 24 and 14 px on the shortest phones (360 px high), where the shares alone
			-- would draw them at 20 and 13.
			icon = if i == index
				then math.max(math.floor(d * StationLayout.STRIP_ICON), math.min(24, math.floor(d * 0.84)))
				else math.max(math.floor(d * 0.62), math.min(14, math.floor(d * 0.72))),
		})
		x += d + gap
	end
	local m = nil
	if meter then
		local mx = pad + dCur + math.max(6, math.floor(6 * k))
		m = { x = mx, y = rowTop, w = w - pad - mx, h = rowH }
	end
	return {
		w = w,
		h = h,
		k = k,
		pad = pad,
		bandY = bandY,
		bandH = bandH,
		verbSize = verbSize,
		countSize = countSize,
		capsuleW = capsuleW,
		verbW = verbW,
		narrow = narrow,
		verbText = verbText,
		verbFits = verbFits,
		cy = rowTop + rowH / 2,
		rowTop = rowTop,
		rowH = rowH,
		windowed = windowed,
		before = first > 1,
		after = last < n,
		nodes = nodes,
		meter = m,
	}
end

-- The "Flour the board first." cue (MAKE-01): a chip in the free cell under the flour crock
-- (the resting pin's cell, empty until the dough is on the board), with an arrow up at the
-- real scoop. Left of the dough tub the finger is on and clear of the board. One line where
-- the cell is wide enough, else two.
export type FlourCue = { x: number, y: number, w: number, h: number, textSize: number, lines: number, arrow: number, arrowX: number, arrowY: number }
function StationLayout.flourCue(L: MakeLayout, compact: boolean): FlourCue
	local textSize = if compact then 16 else 18
	local padX, padY = if compact then 8 else 12, if compact then 5 else 8
	-- "Flour the board first." is 22 characters; two lines break after "the" (9 and 12).
	local oneLine = math.ceil(22 * textSize * 0.52) + padX * 2
	local twoLines = math.ceil(12 * textSize * 0.52) + padX * 2
	local lines = if oneLine <= L.cellW then 1 else 2
	local w = if lines == 1 then oneLine else twoLines
	local arrow = if compact then 16 else 22
	local x0 = L.margin
	local y0 = L.margin + 2 * (L.cellH + L.gap)
	local h = lines * (textSize + 2) + padY * 2
	return {
		x = x0,
		-- Under the arrow, which straddles the gap below the crock.
		y = y0 + arrow * 0.5,
		w = w,
		h = math.min(h, L.cellH - arrow * 0.5),
		textSize = textSize,
		lines = lines,
		arrow = arrow,
		arrowX = x0 + math.min(L.cellW, w) / 2,
		arrowY = y0 - L.gap / 2,
	}
end

-- Where to put the centre of a rotated tool image so that its contact point (a share of
-- the canvas, Astra's anchor) lands on the pointer. Roblox turns an image about its centre,
-- whatever its AnchorPoint, so an anchor away from the centre drifts off the pointer when
-- the tool tips; this keeps the bowl (ladle) or the floury scoop bowl on the evaluated
-- point at any angle and size. Rotation in degrees, clockwise on screen as Roblox draws it.
function StationLayout.toolCentre(px: number, py: number, w: number, h: number, contactX: number, contactY: number, degrees: number): (number, number)
	local dx, dy = (contactX - 0.5) * w, (contactY - 0.5) * h
	local a = math.rad(degrees)
	local c, s = math.cos(a), math.sin(a)
	return px - (dx * c - dy * s), py - (dx * s + dy * c)
end

-- Contact anchors and tilts from Astra's r14 art contract. The ladle's interaction pivot is
-- the bowl's centre; 25 degrees to pour and -10 to spread are her provisional starting
-- values (not motion approval). The scoop's (0.5, 0.35) is her art-directed bowl centre.
StationLayout.LADLE_CONTACT = { x = 0.49963, y = 0.74373 }
StationLayout.LADLE_POUR, StationLayout.LADLE_SPREAD = 25, -10
StationLayout.SCOOP_CONTACT = { x = 0.5, y = 0.35 }
StationLayout.SCOOP_TILT = -20
-- Where the scoop lies while nobody holds it (Lawson, 28 Dec 2026: "could the scoop be visible
-- beforehand"): its bowl in the hollow the crock's picture has in its flour, its handle out over
-- the rim, away from the dough. `x`, `y` are the bowl's middle from the crock's middle, as shares
-- of the crock's drawn side; the turn is a little further round than in the hand.
StationLayout.SCOOP_REST = { x = 0.1, y = -0.06, tilt = -35 }
-- The bowl's middle and the handle's end from the crock's middle, px, for a crock drawn `side`
-- across and a scoop drawn on a `canvas` square.
StationLayout.SCOOP_HANDLE_END = 0.94 -- down the scoop's canvas
function StationLayout.scoopRest(side: number, canvas: number): { x: number, y: number, tilt: number, endX: number, endY: number }
	local R = StationLayout.SCOOP_REST
	local a = math.rad(R.tilt)
	local reach = (StationLayout.SCOOP_HANDLE_END - StationLayout.SCOOP_CONTACT.y) * canvas
	local x, y = side * R.x, side * R.y
	return { x = x, y = y, tilt = R.tilt, endX = x - reach * math.sin(a), endY = y + reach * math.cos(a) }
end

-- The pizza on an oven rack: the share of the window it spans and how much flatter than round
-- it is drawn for the oven's perspective. Common to every pizza (Astra r14: frame the oven
-- better, never flatten one pizza less than another); stored food geometry is untouched.
-- Before slice 4: span 0.82, flatten 0.58, centre 0.58, glass 0.35 transparent.
StationLayout.OVEN = { span = 0.8, flatten = 0.7, centreY = 0.56, glassTransparency = 0.6 }

-- The drawn pizza's size on the rack for a window of w x h: the width the span allows,
-- unless the flattened height would leave the window, then the height decides.
function StationLayout.ovenPizza(w: number, h: number): (number, number)
	local o = StationLayout.OVEN
	local width = w * o.span
	local room = 2 * math.min(o.centreY, 1 - o.centreY) * h
	if width * o.flatten > room then
		width = room / o.flatten
	end
	return width, width * o.flatten
end

return StationLayout
