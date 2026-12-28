--!strict
-- The bench on screen: its five pieces and six rivets, each its own picture, and the finished bench
-- as one picture with its light and its glow. All of them live in one frame the size of the bench's
-- canvas, so the whole bench is moved, squashed and tilted about its feet by a single `stand`.
--
-- Art: rendered from the approved model (Astra's bench) by tools/bench. Nothing here is drawn in code.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Art = require(ReplicatedStorage.Shared.Art)
local BenchPlan = require(script.Parent.BenchPlan)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)

local BenchBody = {}

BenchBody.PICTURES = { "bnc_hero", "bnc_polish", "bnc_light", "bnc_glow", "bnc_rivet", "fx_contact_shadow" }
for _, part in BenchPlan.PARTS do
	table.insert(BenchBody.PICTURES, part.art)
	table.insert(BenchBody.PICTURES, part.art .. "_dirty")
end

local MIDDLE = Vector2.new(0.5, 0.5)
local P = BenchPlan.PICTURE

export type Piece = {
	plan: BenchPlan.Part,
	gui: Frame,
	-- Where it is on the bench's canvas (shares of its width and height), its size against its own,
	-- its tilt and how much taller it is than it should be.
	put: (x: number, y: number, size: number, tilt: number, stretch: number?) -> (),
	dirt: (cells: { number }?) -> (), -- 1 dirty to 0 clean along its length; nil takes the dirt away
	shadow: (n: number, drop: number) -> (), -- a loose piece's shadow on the floor: how dark, how far below
}
export type Body = {
	root: Frame, -- fills the screen
	x: number, -- where it stands: its middle, its feet and its canvas's width
	foot: number,
	w: number,
	pieces: { [string]: Piece },
	rivets: { ImageLabel },
	rivet: (i: number, x: number, y: number, size: number, turn: number, clear: number) -> (),
	stand: (x: number, foot: number, w: number, pose: BenchPlan.Pose) -> (),
	at: (x: number, y: number) -> Vector2, -- a point of the canvas on screen, as it stands
	whole: (on: boolean) -> (), -- the finished picture instead of the pieces
	light: (at: number?, rest: number) -> (), -- a band of light at `at` along it, and what stays lit
	halo: (n: number) -> (),
	shadow: (n: number) -> (),
	cover: (y: number?) -> (), -- nothing of it is drawn below this line: it stands behind something
}

-- A picture that fills its parent.
local function image(name: string, parent: Instance, z: number): ImageLabel
	local made = Ui.new("ImageLabel", { Name = name, BackgroundTransparency = 1, AnchorPoint = MIDDLE, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), ZIndex = z, Parent = parent })
	Art.apply(made, name)
	return made
end

-- A band of light along the picture, over what it has already lit.
local function band(at: number, rest: number): NumberSequence
	local keys = {}
	local last = -1
	local function key(t: number, light: number)
		t = math.clamp(t, 0, 1)
		if t > last + 0.001 then
			table.insert(keys, NumberSequenceKeypoint.new(t, math.clamp(1 - light, 0, 1)))
			last = t
		end
	end
	local function lit(t: number): number
		local d = t - at
		local core = math.max(0, 1 - math.abs(d) / 0.10)
		local tail = if d < 0 then rest else 0
		return math.max(core, tail)
	end
	key(0, lit(0))
	for _, d in { -0.10, -0.05, 0, 0.05, 0.10 } do
		if at + d > 0.002 and at + d < 0.998 then
			key(at + d, lit(at + d))
		end
	end
	if last < 0.999 then
		last = 0.9
		key(1, lit(1))
	end
	return NumberSequence.new(keys)
end

function BenchBody.new(parent: Instance, z: number): Body
	local root = Ui.new("Frame", { Name = "Bench", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = z, Parent = parent })
	-- Its light on the wall behind and its shadow on the floor stay put while it hops.
	local floor = Ui.new("Frame", { Name = "Floor", BackgroundTransparency = 1, AnchorPoint = MIDDLE, ZIndex = 1, Parent = root })
	local shades: { ImageLabel } = {}
	for i, spot in { { 0.105, 0.30, 0.075 }, { 0.895, 0.30, 0.075 }, { 0.5, 1.0, 0.07 } } do
		local s = image("fx_contact_shadow", floor, 1)
		s.Name = "Shadow" .. i
		s.Position = UDim2.fromScale(spot[1], P.foot - 0.004)
		s.Size = UDim2.fromScale(spot[2], spot[3] / P.aspect * 1.6)
		s.ImageColor3 = Theme.Light.shadow
		s.ImageTransparency = 1
		shades[i] = s
	end
	local frame = Ui.new("Frame", { Name = "Body", BackgroundTransparency = 1, AnchorPoint = MIDDLE, ZIndex = 2, Parent = root })
	local glow = image("bnc_glow", frame, 1)
	glow.Size = UDim2.fromScale(BenchPlan.GLOW.w, BenchPlan.GLOW.h)
	glow.ImageColor3 = Theme.Light.gold
	glow.ImageTransparency = 1

	local self = { root = root, x = 0, foot = 0, w = 1, pieces = {}, rivets = {} } :: any
	local loose = Ui.new("Frame", { Name = "Pieces", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 2, Parent = frame })
	for i, plan in BenchPlan.PARTS do
		local shade = image("fx_contact_shadow", loose, 1)
		shade.Name = "Under"
		shade.ImageColor3 = Theme.Light.shadow
		shade.ImageTransparency = 1
		local gui = Ui.new("Frame", { Name = plan.name, BackgroundTransparency = 1, AnchorPoint = MIDDLE, Position = UDim2.fromScale(plan.x, plan.y), Size = UDim2.fromScale(plan.w, plan.h), ZIndex = i + 1, Parent = loose })
		image(plan.art, gui, 1)
		local dirty = image(plan.art .. "_dirty", gui, 2)
		local mask = Ui.new("UIGradient", { Parent = dirty })
		local at = { x = plan.x, y = plan.y, size = 1, tilt = 0 }
		self.pieces[plan.name] = {
			plan = plan,
			gui = gui,
			put = function(x: number, y: number, size: number, tilt: number, stretch: number?)
				at.x, at.y, at.size, at.tilt = x, y, size, tilt
				gui.Position = UDim2.fromScale(x, y)
				gui.Size = UDim2.fromScale(plan.w * size * (1 - 0.5 * (stretch or 0)), plan.h * size * (1 + (stretch or 0)))
				gui.Rotation = tilt
			end,
			dirt = function(cells: { number }?)
				dirty.Visible = cells ~= nil
				if cells then
					local n = #cells
					local keys = { NumberSequenceKeypoint.new(0, 1 - math.clamp(cells[1], 0, 1)) }
					for k = 1, n do
						table.insert(keys, NumberSequenceKeypoint.new((k - 0.5) / n, 1 - math.clamp(cells[k], 0, 1)))
					end
					table.insert(keys, NumberSequenceKeypoint.new(1, 1 - math.clamp(cells[n], 0, 1)))
					mask.Transparency = NumberSequence.new(keys)
				end
			end,
			shadow = function(n: number, drop: number)
				shade.ImageTransparency = 1 - n
				shade.Position = UDim2.fromScale(at.x, at.y + plan.h * at.size * 0.42 + drop)
				shade.Size = UDim2.fromScale(plan.w * at.size * 1.12, 0.10 * at.size)
				shade.Rotation = at.tilt
			end,
		}
	end
	for i, r in BenchPlan.RIVETS do
		local g = image("bnc_rivet", loose, 9)
		g.ScaleType = Enum.ScaleType.Fit
		g.Position = UDim2.fromScale(r.x, r.y)
		self.rivets[i] = g
	end
	function self.rivet(i: number, x: number, y: number, size: number, turn: number, clear: number)
		local g = self.rivets[i]
		g.Position = UDim2.fromScale(x, y)
		g.Size = UDim2.fromScale(BenchPlan.RIVET * size, BenchPlan.RIVET * size / P.aspect)
		g.Rotation = turn
		-- Those through the frames go in from the side: only their outer half stays in sight.
		g.ZIndex = if i <= 4 and size < 1.6 and math.abs(x - BenchPlan.RIVETS[i].x) < 0.09 then 1 else 9
		g.ImageTransparency = clear
	end

	local hero = image("bnc_hero", frame, 3)
	hero.Visible = false
	local polish = image("bnc_polish", frame, 4)
	polish.Visible = false
	local lit = Ui.new("UIGradient", { Rotation = 14, Parent = polish })
	-- The light that travels over it: the bench's own shape, in warm white.
	local ray = image("bnc_light", frame, 5)
	ray.ImageColor3 = Theme.Light.spark
	ray.Visible = false
	local beam = Ui.new("UIGradient", { Rotation = 14, Parent = ray })

	local squash, tilt, up = 0, 0, 0
	function self.stand(x: number, foot: number, w: number, pose: BenchPlan.Pose)
		self.x, self.foot, self.w = x, foot, w
		squash, tilt, up = pose.squash, math.rad(pose.tilt), pose.y * w
		local wide, high = w * (1 - 0.55 * squash), w * P.aspect * (1 + squash)
		-- It turns and gives about its feet, so its middle moves.
		local rise = (P.foot - 0.5) * high
		frame.Size = UDim2.fromOffset(wide, high)
		frame.Rotation = pose.tilt
		frame.Position = UDim2.fromOffset(x + rise * math.sin(tilt), foot + up - rise * math.cos(tilt))
		floor.Size = UDim2.fromOffset(w, w * P.aspect)
		floor.Position = UDim2.fromOffset(x, BenchPlan.middleOf(foot, w))
		-- Off the floor its shadow draws in and pales.
		local off = math.clamp(-pose.y * 6, 0, 1)
		for i, s in shades do
			s.ImageTransparency = 1 - (1 - self.dark[i]) * (1 - 0.6 * off)
		end
	end
	self.dark = { 1, 1, 1 }
	function self.at(x: number, y: number): Vector2
		local wide, high = self.w * (1 - 0.55 * squash), self.w * P.aspect * (1 + squash)
		local dx, dy = (x - 0.5) * wide, (y - P.foot) * high
		return Vector2.new(self.x + dx * math.cos(tilt) - dy * math.sin(tilt), self.foot + up + dx * math.sin(tilt) + dy * math.cos(tilt))
	end
	function self.whole(on: boolean)
		hero.Visible = on
		loose.Visible = not on
	end
	function self.light(at: number?, rest: number)
		polish.Visible = at ~= nil or rest > 0
		ray.Visible = at ~= nil
		if at then
			beam.Transparency = band(at, 0)
			lit.Transparency = band(at, rest)
		else
			lit.Transparency = NumberSequence.new(1 - rest)
		end
	end
	function self.halo(n: number)
		glow.ImageTransparency = 1 - n
	end
	-- Under its feet, and (on a floor) along the ground between them.
	function self.shadow(n: number, between: number?)
		self.dark = { 1 - n, 1 - n, 1 - n * 0.55 * (between or 1) }
	end
	-- 0 as it is, 1 gone: the room's own bench is there instead.
	function self.fade(n: number)
		hero.ImageTransparency = n
		self.shadow(BenchPlan.ROOM.shade * (1 - n))
	end
	function self.cover(y: number?)
		-- Only what is not tilted is cut by the engine, so the caller sets it upright first.
		root.ClipsDescendants = y ~= nil
		root.Size = if y then UDim2.new(1, 0, 0, math.max(1, y)) else UDim2.fromScale(1, 1)
	end
	return self
end

return BenchBody
