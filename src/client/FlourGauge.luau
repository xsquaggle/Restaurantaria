--!strict
-- The flour amount gauge (Lawson 2026-12-01: "it's a little too easy to accidentally overpour
-- and leave clumps. We could have a bar that shows how much flour you want to ideally pour";
-- Astra Reply 23 section 1 and flour-gauge-reference.png). Read-only: the bar fills left to
-- right with the flour on the board (MakeDough.flourGauge), a fixed bracket marks the ideal
-- band, a pointer sits at the fill's leading edge, flour past the band is hatched, and one line
-- says what to do. The line's words come from the station (MakeGuide.flour, 2026-12-03), which
-- knows whether the scoop is held and whether flour is landing: "Keep pouring" only while it
-- lands, "Pick up the scoop" or "Place the dough" at rest. The bar itself follows the count.
--
-- Supplied art: the r21 cheese gauge track and fill (ui_cheese_remaining_track / _fill, Astra
-- reused them for this). Code-drawn UI marks BY ASTRA'S DIRECTION (Reply 23: "Draw bracket,
-- ticks, pointer and excess hatching as scalable UI"), declared for Lawson: the cream backing
-- card, the bracket and its two ticks, the triangular pointer and the hatching. Sizes and
-- colours are her proposals.
--
-- Short form (short wide screens; StationLayout.makeStepCell decides): no title or "Ideal"
-- word (the bracket stays); a narrow card uses the short line ("Just right!"). Bare form (a
-- phone: the meter set into the step strip's node row): the track, fill, bracket, pointer and
-- hatching alone, no card and no words; the footer carries the line.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Art = require(ReplicatedStorage.Shared.Art)
local Assets = require(ReplicatedStorage.Shared.Assets)
local MakeDough = require(ReplicatedStorage.Shared.MakeDough)
local StationLayout = require(script.Parent.StationLayout)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)

local FlourGauge = {}

-- Astra's palette from the reference: cream card, deep teal marks, the warning red.
local CARD = Color3.fromHex("#FFF6E3")
local CARD_EDGE = Color3.fromHex("#D9B98F")
local MARK = Color3.fromHex("#1E4D4A")
local WARN = Color3.fromHex("#A63A2A")
local HATCH = Color3.fromHex("#8A5A12")

export type Gauge = { frame: Frame, height: number, narrow: boolean, set: (Gauge, number, string?, boolean?) -> () }

-- `onWood` (with `bare`): the bare meter stands on the worktop, not on the step strip's teal
-- plate, so its marks are the card's deep teal and it keeps the station's own layer.
function FlourGauge.new(parent: Instance, width: number, short: boolean, bare: boolean?, onWood: boolean?): Gauge
	-- Every y comes from StationLayout.flourGauge (offline-checked): the "Ideal" word above the
	-- bracket, the bracket on the track's visible rim, nothing overlapping.
	local L = StationLayout.flourGauge(width, short, bare)
	-- Bare, it lies on the step strip's plate (ZIndex 6 to 11).
	local z = if bare and not onWood then 7 else 0
	local meta = Assets.Meta.cheeseGauge
	local pad, trackW, trackH, k = L.pad, L.trackW, L.trackH, L.k
	local lineSize = L.lineSize
	local frame = Ui.new("Frame", {
		Name = "FlourAmount",
		BackgroundColor3 = CARD,
		BackgroundTransparency = if bare then 1 else 0,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(width, L.height),
		ZIndex = 5 + z,
		Visible = false,
		Parent = parent,
	})
	if not bare then
		Ui.new("UICorner", { CornerRadius = UDim.new(0, if short then 8 else 14), Parent = frame })
		Ui.new("UIStroke", { Color = CARD_EDGE, Thickness = 2, Parent = frame })
	end
	-- On the teal plate the marks are cream; on the cream card, deep teal.
	local mark = if bare and not onWood then CARD else MARK
	if L.titleY then
		Ui.text({
			Name = "Title",
			Text = "Flour amount",
			FontFace = Theme.Font.bodyBold,
			TextSize = L.titleSize,
			TextColor3 = Theme.Colour.ink,
			Position = UDim2.fromOffset(pad, L.titleY),
			Size = UDim2.fromOffset(trackW, L.titleSize + 2),
			ZIndex = 6 + z,
			Parent = frame,
		})
	end
	-- The fill area inside the well, in track px: share s sits at fillX + s * fillW.
	local fillX, fillW = meta.clipX * k, meta.clipW * k
	local wellTop, wellH = L.wellTop, L.wellH
	local g0 = MakeDough.flourGauge(0)
	local fromX, toX = fillX + g0.from * fillW, fillX + g0.to * fillW
	local bracketH = L.bracketH
	if L.labelY then
		Ui.text({
			Name = "Ideal",
			Text = "Ideal",
			FontFace = Theme.Font.bodyBold,
			TextSize = L.labelSize,
			TextColor3 = MARK,
			TextXAlignment = Enum.TextXAlignment.Center,
			Position = UDim2.fromOffset(pad + fromX, L.labelY),
			Size = UDim2.fromOffset(toX - fromX, L.labelSize + 2),
			ZIndex = 6 + z,
			Parent = frame,
		})
	end
	local trackY = L.trackY
	local track = Ui.new("ImageLabel", {
		Name = "Track",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(pad, trackY),
		Size = UDim2.fromOffset(trackW, trackH),
		ZIndex = 6 + z,
		Parent = frame,
	})
	Art.apply(track, "ui_cheese_remaining_track")
	local clip = Ui.new("Frame", {
		Name = "Clip",
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Position = UDim2.fromOffset(fillX, wellTop),
		Size = UDim2.fromOffset(0, wellH),
		ZIndex = 7 + z,
		Parent = track,
	})
	local fill = Ui.new("ImageLabel", {
		Name = "Fill",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(-fillX, -wellTop),
		Size = UDim2.fromOffset(trackW, trackH),
		ZIndex = 7 + z,
		Parent = clip,
	})
	Art.apply(fill, "ui_cheese_remaining_fill")
	-- Excess hatching: diagonal strokes over the fill past the band's end.
	local hatch = Ui.new("Frame", {
		Name = "Excess",
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Position = UDim2.fromOffset(toX, wellTop),
		Size = UDim2.fromOffset(0, wellH),
		ZIndex = 8 + z,
		Parent = track,
	})
	local spacing = if short then 5 else 7
	for i = 0, math.ceil((fillX + fillW - toX + wellH) / spacing) do
		Ui.new("Frame", {
			BackgroundColor3 = HATCH,
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(i * spacing - wellH / 2, wellH / 2),
			Size = UDim2.fromOffset(2, wellH * 1.6),
			Rotation = 35,
			ZIndex = 8 + z,
			Parent = hatch,
		})
	end
	-- The fixed bracket: a bar over the band, on the rim, and two ticks down through the well.
	local bracketY = L.bracketY
	Ui.new("Frame", {
		Name = "Bracket",
		BackgroundColor3 = mark,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(pad + fromX, bracketY),
		Size = UDim2.fromOffset(toX - fromX + 2, 2),
		ZIndex = 9 + z,
		Parent = frame,
	})
	for _, x in { fromX, toX } do
		Ui.new("Frame", {
			Name = "Tick",
			BackgroundColor3 = mark,
			BorderSizePixel = 0,
			Position = UDim2.fromOffset(pad + x, bracketY),
			Size = UDim2.fromOffset(2, trackY + wellTop + wellH - bracketY),
			ZIndex = 9 + z,
			Parent = frame,
		})
	end
	-- The pointer: a small triangle under the fill's leading edge (the top half of a turned
	-- square, clipped).
	local tri = L.tri
	local pointer = Ui.new("Frame", {
		Name = "Pointer",
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromOffset(pad + fillX, L.pointerY),
		Size = UDim2.fromOffset(tri * 1.5, tri * 0.75),
		ZIndex = 9 + z,
		Parent = frame,
	})
	Ui.new("Frame", {
		BackgroundColor3 = mark,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 1, 0),
		Size = UDim2.fromOffset(tri, tri),
		Rotation = 45,
		ZIndex = 9 + z,
		Parent = pointer,
	})
	local line = Ui.text({
		Name = "State",
		Visible = not bare,
		Text = "",
		FontFace = Theme.Font.bodyBold,
		TextSize = lineSize,
		TextColor3 = Theme.Colour.ink,
		TextWrapped = false,
		Position = UDim2.fromOffset(pad, L.lineY),
		Size = UDim2.fromOffset(trackW, lineSize + 2),
		ZIndex = 6 + z,
		Parent = frame,
	})

	-- A backstop for a narrow card: a line wider than the card shrinks (never under the 14 px
	-- floor) instead of running past its edge.
	line.TextScaled = true
	Ui.new("UITextSizeConstraint", { MinTextSize = 14, MaxTextSize = lineSize, Parent = line })

	local gauge = {} :: Gauge
	gauge.frame = frame
	gauge.height = L.height
	-- The short words when the full line would not fit ("Just right! Stop pouring" at 20 px
	-- needs about 240 px).
	gauge.narrow = trackW < (if short then 200 else 240)
	local shown, shownText, shownWarn = -1, "", false
	-- text: the line to show (the caller picks the short form for a narrow card); warn: in the
	-- warning red. Without a text the line keeps the gauge's own words for the count.
	function gauge.set(_self: Gauge, count: number, text: string?, warn: boolean?)
		local g = MakeDough.flourGauge(count)
		local words = text or g.text
		local red = if warn ~= nil then warn else g.state == "over"
		if words ~= shownText or red ~= shownWarn then
			shownText, shownWarn = words, red
			line.Text = words
			line.TextColor3 = if red then WARN else Theme.Colour.ink
		end
		if count == shown then
			return
		end
		shown = count
		local edge = fillX + g.share * fillW
		clip.Size = UDim2.fromOffset(g.share * fillW, wellH)
		fill.Visible = g.share > 0
		hatch.Size = UDim2.fromOffset(math.max(0, edge - toX), wellH)
		hatch.Visible = edge > toX
		pointer.Position = UDim2.fromOffset(pad + edge, pointer.Position.Y.Offset)
	end
	return gauge
end

return FlourGauge
