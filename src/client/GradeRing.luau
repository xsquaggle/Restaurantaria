--!strict
-- The receipt's grade ring (Lawson 2026-12-02: "the grade for that pizza can pop up with a
-- cool animation"; Astra's grade-rings.png). One shown value drives everything: the arc from
-- twelve o'clock clockwise (3.6 degrees a point), its colour along ServeSequence.HUE and the
-- number in the middle, a darker shade of the same colour. "Grade" under it in cocoa.
--
-- Plain scalable UI, not drawn art (a ring stroke is fine as UI): a faint full track, and the
-- arc as the same stroke shown in two clipped halves, each cut by a hard-edged UIGradient
-- turned to the arc's end (the oven ring's method, on a stroke as the save spinner draws
-- its arc). Check in Studio: the stroke's gradient and the halves' clipping.
--
-- Since 23 Dec 2026 the ring has some depth (Lawson: "The grade ring/bar feels flat next to
-- the dimensional result medallion and needs to fit the rest of the result better"), still
-- as plain UI strokes, DECLARED as UI marks and not art: the track lies in a soft dark seat,
-- the arc is three strokes (its colour, a darker outer rim, a lighter band inside), and a
-- small bead with a glint rides the arc's leading end. A drawn ring would be Astra's.

local ServeSequence = require(script.Parent.ServeSequence)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)

local GradeRing = {}

local HALF = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0),
	NumberSequenceKeypoint.new(0.5, 0),
	NumberSequenceKeypoint.new(0.5001, 1),
	NumberSequenceKeypoint.new(1, 1),
})
local COCOA = Color3.fromHex("#674D3A")

local function rgb(c: { number }): Color3
	return Color3.fromRGB(math.round(c[1]), math.round(c[2]), math.round(c[3]))
end

export type Ring = {
	frame: Frame,
	-- The part that pops when the grade lands (the ring and its words together).
	body: Frame,
	numeral: TextLabel,
	label: TextLabel,
	shown: number,
	set: (Ring, number) -> (),
}

-- A ring `diameter` px across (an even number keeps the two halves meeting cleanly) with a
-- `thickness` px stroke; the number at `numeralSize`, "Grade" at `labelSize`.
function GradeRing.new(diameter: number, thickness: number, numeralSize: number, labelSize: number): Ring
	local d = diameter
	local t = thickness
	local frame = Ui.new("Frame", {
		Name = "GradeRing",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(d, d),
	})
	local body = Ui.new("Frame", {
		Name = "Body",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		Parent = frame,
	})
	-- A stroke is drawn outside its frame. `inset`: px its outer edge lies inside the ring's own;
	-- `width`: its thickness; `clear`: its transparency.
	local function circle(parent: Instance, x: number, colour: Color3, z: number, inset: number?, width: number?, clear: number?): (Frame, UIStroke)
		local o, w = inset or 0, width or t
		local c = Ui.new("Frame", {
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(x + o + w, o + w),
			Size = UDim2.fromOffset(d - (o + w) * 2, d - (o + w) * 2),
			ZIndex = z,
			Parent = parent,
		}, {
			Ui.new("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		})
		local s = Ui.new("UIStroke", {
			Thickness = w,
			Color = colour,
			Transparency = clear or 0,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Parent = c,
		})
		return c, s
	end
	-- The track in its seat: a soft dark ring a pixel wider all round, the track, and a thin
	-- shade along its outer lip.
	local rim = math.max(2, math.round(t * 0.24))
	local band = math.max(2, math.round(t * 0.26))
	circle(body, 0, Theme.Colour.ink, 1, -1, t + 2, 0.8)
	circle(body, 0, Color3.fromRGB(table.unpack(ServeSequence.TRACK)), 1)
	circle(body, 0, Theme.Colour.ink, 1, 0, math.max(1, math.round(t * 0.14)), 0.86)
	-- The arc's three strokes, each in two clipped halves: the colour, the darker rim, the light band.
	local LAYERS = { { inset = 0, width = t, shade = 0 }, { inset = 0, width = rim, shade = -0.26 }, { inset = math.round(t * 0.48), width = band, shade = 0.42 } }
	local strokes: { { stroke: UIStroke, shade: number } } = {}
	local cuts: { [string]: { UIGradient } } = { right = {}, left = {} }
	local halves: { Frame } = {}
	for _, side in { "right", "left" } do
		local clip = Ui.new("Frame", {
			Name = "Arc" .. side,
			BackgroundTransparency = 1,
			ClipsDescendants = true,
			Position = UDim2.fromOffset(if side == "right" then d / 2 else 0, 0),
			Size = UDim2.fromOffset(d / 2, d),
			ZIndex = 2,
			Visible = false,
			Parent = body,
		})
		for _, layer in LAYERS do
			local _, s = circle(clip, if side == "right" then -d / 2 else 0, Color3.new(1, 1, 1), 2, layer.inset, layer.width)
			table.insert(cuts[side], Ui.new("UIGradient", { Transparency = HALF, Parent = s }))
			table.insert(strokes, { stroke = s, shade = layer.shade })
		end
		table.insert(halves, clip)
	end
	-- The bead on the arc's leading end, with its glint.
	local beadD = math.max(6, math.round(t * 1.3))
	local bead = Ui.new("Frame", {
		Name = "Bead",
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(beadD, beadD),
		ZIndex = 3,
		Visible = false,
		Parent = body,
	}, {
		Ui.new("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		Ui.new("Frame", {
			Name = "Glint",
			BackgroundColor3 = Theme.Colour.white,
			BackgroundTransparency = 0.25,
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.36, 0.34),
			Size = UDim2.fromScale(0.32, 0.32),
			ZIndex = 3,
		}, { Ui.new("UICorner", { CornerRadius = UDim.new(0.5, 0) }) }),
	})
	local beadEdge = Ui.new("UIStroke", { Thickness = math.max(1, math.round(t * 0.14)), ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = bead })
	-- The number and "Grade" stacked in the middle.
	local words = Ui.new("Frame", {
		Name = "Words",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(d - t * 2, numeralSize + labelSize),
		ZIndex = 3,
		Parent = body,
	})
	local numeral = Ui.text({
		Name = "Grade",
		Text = "0%",
		FontFace = Theme.Font.display,
		TextSize = numeralSize,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.new(1, 0, 0, numeralSize),
		ZIndex = 3,
		Parent = words,
	})
	local label = Ui.text({
		Name = "Label",
		Text = "Grade",
		FontFace = Theme.Font.bodyBold,
		TextSize = labelSize,
		TextColor3 = COCOA,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, numeralSize - 2),
		Size = UDim2.new(1, 0, 0, labelSize),
		ZIndex = 3,
		Parent = words,
	})
	local ring: Ring
	ring = {
		frame = frame,
		body = body,
		numeral = numeral,
		label = label,
		shown = -1,
		set = function(r: Ring, value: number)
			local v = math.clamp(math.floor(value + 0.5), 0, 100)
			if v == r.shown then
				return
			end
			r.shown = v
			local angle = ServeSequence.angle(v)
			for _, cut in cuts.right do
				cut.Rotation = math.clamp(angle, 0, 180)
			end
			for _, cut in cuts.left do
				cut.Rotation = math.clamp(angle, 180, 360)
			end
			halves[1].Visible = v > 0
			halves[2].Visible = angle > 180
			local colour = rgb(ServeSequence.hue(v))
			local white, dark = Theme.Colour.white, Theme.Colour.ink
			for _, s in strokes do
				s.stroke.Color = if s.shade > 0 then colour:Lerp(white, s.shade) elseif s.shade < 0 then colour:Lerp(dark, -s.shade) else colour
			end
			-- The bead rides the arc's end on the ring's middle line; a full ring needs none.
			bead.Visible = v > 0 and v < 100
			local turn = math.rad(angle)
			local reach = d / 2 - t / 2
			bead.Position = UDim2.fromOffset(d / 2 + math.sin(turn) * reach, d / 2 - math.cos(turn) * reach)
			bead.BackgroundColor3 = colour:Lerp(white, 0.3)
			beadEdge.Color = colour:Lerp(dark, 0.3)
			numeral.Text = string.format("%d%%", v)
			numeral.TextColor3 = rgb(ServeSequence.ink(v))
		end,
	}
	ring:set(0)
	return ring
end

return GradeRing
