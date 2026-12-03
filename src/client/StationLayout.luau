--!strict
-- Station layout numbers worked out from sizes alone, kept apart from the stations' drawing
-- so a re-skin or a motion pass can reuse them and the offline checks can measure them
-- without a client. Nothing here changes food, input meaning or grades: these are where
-- things are drawn.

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
function StationLayout.make(W: number, H: number, compact: boolean): MakeLayout
	local margin = if compact then 6 else math.clamp(math.round(H * 0.03), 6, 24)
	local gap = if compact then 4 else math.max(4, math.round(W * 0.01))
	local cellH = (H - margin * 2 - gap * 2) / 3
	local cellW = cellH * 76 / 62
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
function StationLayout.flourGauge(width: number, short: boolean): GaugeLayout
	local A = StationLayout.GAUGE_ART
	local pad = if short then 4 else 12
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
	local lineY = pointerY + tri * 0.75 + (if short then 0 else 2)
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
		height = math.ceil(lineY + lineSize + 2 + pad),
	}
end

-- Make's first tool cell holds the step strip and, while flouring, the flour gauge. The strip
-- always keeps at least MIN_STRIP px on wide screens (the Studio sync found it at -8 px at a
-- 567 px game height, 2026-12-01): the gauge drops its title and narrows before the strip
-- gives way. Phones (64 px cells) and, as a last resort, very short wide screens let the
-- gauge take the cell while flouring ("replace"); the strip has the whole cell otherwise.
StationLayout.MIN_STRIP = 52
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
	local function replace(): StepCell
		local w, g = fitWidth(gridW, cellH)
		local width = w or StationLayout.GAUGE_MIN_W
		local h = if g then g.height else StationLayout.flourGauge(width, true).height
		return { mode = "replace", gaugeW = width, short = true, gaugeH = h, gaugeY = math.max(0, (cellH - h) / 2), stripH = cellH }
	end
	if compact then
		return replace()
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
	return replace()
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
