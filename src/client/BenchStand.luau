--!strict
-- The restored bench in the Order room, for a save that owns it (Lawson, 28 Dec 2026: "show the
-- bench in the room where it fits, including on small phones"). It is the approved model
-- (prop3d_bench), standing on the painted floor at the right: under the chalkboard, in front of the
-- plant, clear of the tables and of where two guests stand.
--
-- The painting is laid out anew for every screen (OrderRoom.solve, ScreenArea.paintRoom), so a
-- place in studs would fit one screen only. The bench keeps its place on the picture instead, is
-- held clear of the ticket rail, and never sinks more than its feet behind the counter: where that
-- is on this screen is BenchPlan.inRoom; here it is put there, just in front of the painting.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Model3D = require(ReplicatedStorage.Shared.Model3D)
local BenchPlan = require(script.Parent.BenchPlan)

local BenchStand = {}

local GAP = 0.15 -- studs between its back and the painting

export type Spot = { x: number, foot: number, w: number, line: number, compact: boolean }
export type Stand = {
	place: (camera: Camera, plane: BasePart, spot: Spot) -> (),
	show: (on: boolean) -> (),
}

-- A point of the picture (shares of it) in the world: the camera looks along +Z, so the picture's
-- right is -X.
function BenchStand.world(plane: BasePart, u: number, v: number): Vector3
	local at, size = plane.Position, plane.Size
	return Vector3.new(at.X + size.X * (0.5 - u), at.Y + size.Y * (0.5 - v), at.Z - size.Z / 2)
end

-- Its place for this screen, in the viewport's px: the picture as the camera shows it, the counter's
-- far top edge (`line`) and the rail's left edge.
function BenchStand.spot(camera: Camera, plane: BasePart, line: number, rail: number, compact: boolean): Spot
	local a = camera:WorldToViewportPoint(BenchStand.world(plane, 0, BenchPlan.ROOM.foot))
	local b = camera:WorldToViewportPoint(BenchStand.world(plane, 1, BenchPlan.ROOM.foot))
	local x, foot, w = BenchPlan.inRoom(a.X, b.X - a.X, a.Y, line, rail, compact)
	return { x = x, foot = foot, w = w, line = line, compact = compact }
end

-- `folder` holds the room's pieces; the bench may stand there already (OrderRoom puts an owned
-- upgrade in). Nil while the model is not in the place.
function BenchStand.new(folder: Instance, name: string): Stand?
	local home = Vector3.new(0, 0, 0)
	local made, box = Model3D.stand(name, home)
	if not made or not box then
		return nil
	end
	local old = folder:FindFirstChild(name)
	if old then
		old:Destroy()
	end
	local piece: PVInstance = made
	piece.Name = name
	local size: Vector3 = box
	local scale = 1
	local pivot = piece:GetPivot() -- as it stands on the origin, unscaled
	local shown = true

	local self: any = {}
	function self.place(camera: Camera, plane: BasePart, spot: Spot)
		local eye = camera.CFrame.Position
		local ray = camera:ViewportPointToRay(spot.x, spot.foot)
		local face = plane.Position.Z - plane.Size.Z / 2
		local half = math.tan(math.rad(camera.FieldOfView) / 2)
		local look = camera.CFrame.LookVector
		-- Its size decides how far in front of the painting its feet are, and the other way round.
		local at, want = eye, scale
		for _ = 1, 4 do
			local z = face - GAP - size.Z * want
			at = eye + ray.Direction * ((z - eye.Z) / ray.Direction.Z)
			local studs = (at - eye):Dot(look) * half * 2 / camera.ViewportSize.Y -- one px, there
			want = spot.w * (BenchPlan.PICTURE.right - BenchPlan.PICTURE.left) * studs / size.X
		end
		if piece:IsA("Model") then
			piece:ScaleTo(piece:GetScale() * want / scale)
		elseif piece:IsA("BasePart") then
			piece.Size *= want / scale
		end
		scale = want
		-- The front of its feet is on that ray, its middle half its depth behind.
		local foot = at + Vector3.new(0, 0, size.Z * want / 2)
		piece:PivotTo(CFrame.new(foot + pivot.Position * want) * pivot.Rotation)
	end
	function self.show(on: boolean)
		if on ~= shown then
			shown = on
			piece.Parent = if on then folder else nil
		end
	end
	piece.Parent = folder
	return self
end

return BenchStand
