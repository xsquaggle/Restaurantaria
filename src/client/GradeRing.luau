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
	-- A stroke is drawn outside its frame, so each circle is the ring's size less the stroke.
	local function circle(parent: Instance, x: number, colour: Color3, z: number): (Frame, UIStroke)
		local c = Ui.new("Frame", {
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(x + t, t),
			Size = UDim2.fromOffset(d - t * 2, d - t * 2),
			ZIndex = z,
			Parent = parent,
		}, {
			Ui.new("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		})
		local s = Ui.new("UIStroke", {
			Thickness = t,
			Color = colour,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Parent = c,
		})
		return c, s
	end
	circle(body, 0, Color3.fromRGB(table.unpack(ServeSequence.TRACK)), 1)
	local strokes: { UIStroke } = {}
	local cuts: { [string]: UIGradient } = {}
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
		local _, s = circle(clip, if side == "right" then -d / 2 else 0, Color3.new(1, 1, 1), 2)
		cuts[side] = Ui.new("UIGradient", { Transparency = HALF, Parent = s })
		table.insert(strokes, s)
		table.insert(halves, clip)
	end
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
			cuts.right.Rotation = math.clamp(angle, 0, 180)
			cuts.left.Rotation = math.clamp(angle, 180, 360)
			halves[1].Visible = v > 0
			halves[2].Visible = angle > 180
			local colour = rgb(ServeSequence.hue(v))
			for _, s in strokes do
				s.Color = colour
			end
			numeral.Text = string.format("%d%%", v)
			numeral.TextColor3 = rgb(ServeSequence.ink(v))
		end,
	}
	ring:set(0)
	return ring
end

return GradeRing
