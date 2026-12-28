--!strict
-- The restored bench in the Order room, for a save that owns it (Lawson, 28 Dec 2026: "show the
-- bench in the room where it fits, including on small phones"). It is the picture the restoration
-- ends on (bnc_hero, the approved model rendered), on the backdrop's own SurfaceGui, so guests stand
-- in front of it and the counter hides what is behind it. The model itself, seen in the room's flat
-- light, had pale blue legs and no outline beside the painted furniture (Studio, 28 Dec 2026).
--
-- It stands on the painted floor at the right: under the chalkboard, in front of the plant, clear of
-- the tables. The painting is laid out anew for every screen (OrderRoom.solve), so the bench keeps
-- its place on the picture, is held clear of the ticket rail, and never sinks more than its feet
-- behind the counter: where that is on this screen is BenchPlan.inRoom.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Art = require(ReplicatedStorage.Shared.Art)
local BenchPlan = require(script.Parent.BenchPlan)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)

local BenchStand = {}

BenchStand.PICTURES = { "bnc_hero", "fx_contact_shadow" }

-- In the viewport's px; `u`, `v` and `wide` are its feet and width as shares of the painting.
export type Spot = { x: number, foot: number, w: number, line: number, u: number, v: number, wide: number }
export type Stand = { place: (spot: Spot) -> (), destroy: () -> () }

-- A point of the painting (shares of it) in the world: the camera looks along +Z, so the painting's
-- right is -X.
function BenchStand.world(plane: BasePart, u: number, v: number): Vector3
	local at, size = plane.Position, plane.Size
	return Vector3.new(at.X + size.X * (0.5 - u), at.Y + size.Y * (0.5 - v), at.Z - size.Z / 2)
end

-- Its place for this screen, in the viewport's px: the painting as the camera shows it, the counter's
-- far top edge (`line`) and the rail's left edge.
function BenchStand.spot(camera: Camera, plane: BasePart, line: number, rail: number, compact: boolean): Spot
	local a = camera:WorldToViewportPoint(BenchStand.world(plane, 0, BenchPlan.ROOM.foot))
	local b = camera:WorldToViewportPoint(BenchStand.world(plane, 1, BenchPlan.ROOM.foot))
	local wide = b.X - a.X
	local x, foot, w = BenchPlan.inRoom(a.X, wide, a.Y, line, rail, compact)
	return { x = x, foot = foot, w = w, line = line, u = (x - a.X) / wide, v = BenchPlan.ROOM.foot + (foot - a.Y) / (wide * plane.Size.Y / plane.Size.X), wide = w / wide }
end

-- Whether it can be shown at all.
function BenchStand.has(): boolean
	return Art.has("bnc_hero")
end

-- `surface`: the backdrop's gui, `canvas` px large.
function BenchStand.new(surface: Instance, canvas: Vector2): Stand
	local P = BenchPlan.PICTURE
	local sheet = Ui.new("Frame", { Name = "Bench", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 2, Parent = surface })
	-- Its shadow on the painted floor: a soft one under all of it, a darker one at each pair of feet.
	local shades: { { gui: ImageLabel, at: number, wide: number, high: number } } = {}
	for _, s in { { 0, 1.45, 0.21, 0.2 }, { -0.38, 0.42, 0.12, 0.05 }, { 0.38, 0.42, 0.12, 0.05 } } do
		local gui = Ui.new("ImageLabel", { Name = "Shadow", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), ImageColor3 = Theme.Light.shadow, ImageTransparency = s[4], ZIndex = 2, Parent = sheet })
		Art.apply(gui, "fx_contact_shadow")
		table.insert(shades, { gui = gui, at = s[1], wide = s[2], high = s[3] })
	end
	local bench = Ui.new("ImageLabel", { Name = "Picture", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, P.foot), ImageColor3 = Theme.Light.world, ZIndex = 3, Parent = sheet })
	Art.apply(bench, "bnc_hero")
	return {
		place = function(spot)
			local w = spot.wide * canvas.X
			bench.Position = UDim2.fromScale(spot.u, spot.v)
			bench.Size = UDim2.fromOffset(w, w * P.aspect)
			for _, s in shades do
				s.gui.Position = UDim2.new(spot.u + s.at * spot.wide, 0, spot.v, -0.022 * w)
				s.gui.Size = UDim2.fromOffset(s.wide * w, s.high * w)
			end
		end,
		destroy = function()
			sheet:Destroy()
		end,
	}
end

return BenchStand
