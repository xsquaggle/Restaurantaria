--!strict
-- The flour amount gauge (Lawson 2026-12-01: "it's a little too easy to accidentally overpour
-- and leave clumps. We could have a bar that shows how much flour you want to ideally pour";
-- Astra Reply 23 section 1 and flour-gauge-reference.png). Read-only: the bar fills left to
-- right with the flour on the board (MakeDough.flourGauge), a fixed bracket marks the ideal
-- band, a pointer sits at the fill's leading edge, flour past the band is hatched, and one line
-- says "Keep pouring", "Just right! Stop pouring" or "Too much! Stop pouring".
--
-- Supplied art: the r21 cheese gauge track and fill (ui_cheese_remaining_track / _fill, Astra
-- reused them for this). Code-drawn UI marks BY ASTRA'S DIRECTION (Reply 23: "Draw bracket,
-- ticks, pointer and excess hatching as scalable UI"), declared for Lawson: the cream backing
-- card, the bracket and its two ticks, the triangular pointer and the hatching. Sizes and
-- colours are her proposals.
--
-- Compact (667 x 375): the tool column is about 160 px wide and 64 px tall, so the card has no
-- title or "Ideal" word (the bracket stays) and the line is the short form ("Just right!").

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Art = require(ReplicatedStorage.Shared.Art)
local Assets = require(ReplicatedStorage.Shared.Assets)
local MakeDough = require(ReplicatedStorage.Shared.MakeDough)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)

local FlourGauge = {}

-- Astra's palette from the reference: cream card, deep teal marks, the warning red.
local CARD = Color3.fromHex("#FFF6E3")
local CARD_EDGE = Color3.fromHex("#D9B98F")
local MARK = Color3.fromHex("#1E4D4A")
local WARN = Color3.fromHex("#A63A2A")
local HATCH = Color3.fromHex("#8A5A12")
FlourGauge.SHORT = { low = "Keep pouring", ideal = "Just right!", over = "Too much!" }

export type Gauge = { frame: Frame, height: number, set: (Gauge, number) -> () }

function FlourGauge.new(parent: Instance, width: number, compact: boolean): Gauge
	local meta = Assets.Meta.cheeseGauge
	local pad = if compact then 4 else 12
	local titleSize = 16
	local labelSize = 14
	local lineSize = if compact then 16 else 20
	local trackW = width - pad * 2
	local k = trackW / meta.width
	local trackH = meta.height * k
	local y = pad
	local frame = Ui.new("Frame", {
		Name = "FlourAmount",
		BackgroundColor3 = CARD,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(width, 0),
		ZIndex = 5,
		Visible = false,
		Parent = parent,
	}, {
		Ui.new("UICorner", { CornerRadius = UDim.new(0, if compact then 8 else 14) }),
		Ui.new("UIStroke", { Color = CARD_EDGE, Thickness = 2 }),
	})
	if not compact then
		Ui.text({
			Name = "Title",
			Text = "Flour amount",
			FontFace = Theme.Font.bodyBold,
			TextSize = titleSize,
			TextColor3 = Theme.Colour.ink,
			Position = UDim2.fromOffset(pad, y),
			Size = UDim2.fromOffset(trackW, titleSize + 2),
			ZIndex = 6,
			Parent = frame,
		})
		y += titleSize + 2
	end
	-- The fill area inside the well, in track px: share s sits at fillX + s * fillW.
	local fillX, fillW = meta.clipX * k, meta.clipW * k
	local wellTop, wellH = meta.clipY * k, meta.clipH * k
	local g0 = MakeDough.flourGauge(0)
	local fromX, toX = fillX + g0.from * fillW, fillX + g0.to * fillW
	local bracketH = if compact then 4 else 6
	if not compact then
		Ui.text({
			Name = "Ideal",
			Text = "Ideal",
			FontFace = Theme.Font.bodyBold,
			TextSize = labelSize,
			TextColor3 = MARK,
			TextXAlignment = Enum.TextXAlignment.Center,
			Position = UDim2.fromOffset(pad + fromX, y),
			Size = UDim2.fromOffset(toX - fromX, labelSize + 2),
			ZIndex = 6,
			Parent = frame,
		})
		y += labelSize + 2
	end
	-- The track sits so the bracket's arms reach down to the well's top edge.
	local trackY = y + bracketH - wellTop
	local track = Ui.new("ImageLabel", {
		Name = "Track",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(pad, trackY),
		Size = UDim2.fromOffset(trackW, trackH),
		ZIndex = 6,
		Parent = frame,
	})
	Art.apply(track, "ui_cheese_remaining_track")
	local clip = Ui.new("Frame", {
		Name = "Clip",
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Position = UDim2.fromOffset(fillX, wellTop),
		Size = UDim2.fromOffset(0, wellH),
		ZIndex = 7,
		Parent = track,
	})
	local fill = Ui.new("ImageLabel", {
		Name = "Fill",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(-fillX, -wellTop),
		Size = UDim2.fromOffset(trackW, trackH),
		ZIndex = 7,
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
		ZIndex = 8,
		Parent = track,
	})
	local spacing = if compact then 5 else 7
	for i = 0, math.ceil((fillX + fillW - toX + wellH) / spacing) do
		Ui.new("Frame", {
			BackgroundColor3 = HATCH,
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(i * spacing - wellH / 2, wellH / 2),
			Size = UDim2.fromOffset(2, wellH * 1.6),
			Rotation = 35,
			ZIndex = 8,
			Parent = hatch,
		})
	end
	-- The fixed bracket: a bar over the band and two ticks down through the well.
	local bracketY = trackY + wellTop - bracketH
	Ui.new("Frame", {
		Name = "Bracket",
		BackgroundColor3 = MARK,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(pad + fromX, bracketY),
		Size = UDim2.fromOffset(toX - fromX + 2, 2),
		ZIndex = 9,
		Parent = frame,
	})
	for _, x in { fromX, toX } do
		Ui.new("Frame", {
			Name = "Tick",
			BackgroundColor3 = MARK,
			BorderSizePixel = 0,
			Position = UDim2.fromOffset(pad + x, bracketY),
			Size = UDim2.fromOffset(2, bracketH + wellH),
			ZIndex = 9,
			Parent = frame,
		})
	end
	-- The pointer: a small triangle under the fill's leading edge (the top half of a turned
	-- square, clipped).
	local tri = if compact then 8 else 12
	local pointer = Ui.new("Frame", {
		Name = "Pointer",
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromOffset(pad + fillX, trackY + wellTop + wellH + 1),
		Size = UDim2.fromOffset(tri * 1.5, tri * 0.75),
		ZIndex = 9,
		Parent = frame,
	})
	Ui.new("Frame", {
		BackgroundColor3 = MARK,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 1, 0),
		Size = UDim2.fromOffset(tri, tri),
		Rotation = 45,
		ZIndex = 9,
		Parent = pointer,
	})
	y = trackY + wellTop + wellH + 1 + tri * 0.75 + (if compact then 0 else 2)
	local line = Ui.text({
		Name = "State",
		Text = "",
		FontFace = Theme.Font.bodyBold,
		TextSize = lineSize,
		TextColor3 = Theme.Colour.ink,
		TextWrapped = false,
		Position = UDim2.fromOffset(pad, y),
		Size = UDim2.fromOffset(trackW, lineSize + 2),
		ZIndex = 6,
		Parent = frame,
	})
	y += lineSize + 2 + pad
	frame.Size = UDim2.fromOffset(width, y)

	local gauge = {} :: Gauge
	gauge.frame = frame
	gauge.height = y
	local shown = -1
	function gauge.set(_self: Gauge, count: number)
		if count == shown then
			return
		end
		shown = count
		local g = MakeDough.flourGauge(count)
		local edge = fillX + g.share * fillW
		clip.Size = UDim2.fromOffset(g.share * fillW, wellH)
		fill.Visible = g.share > 0
		hatch.Size = UDim2.fromOffset(math.max(0, edge - toX), wellH)
		hatch.Visible = edge > toX
		pointer.Position = UDim2.fromOffset(pad + edge, pointer.Position.Y.Offset)
		line.Text = if compact then FlourGauge.SHORT[g.state] else g.text
		line.TextColor3 = if g.state == "over" then WARN else Theme.Colour.ink
	end
	return gauge
end

return FlourGauge
