--!strict
-- The Order station's 3D room: the imported counter behind a fixed camera, inside the
-- Blender-built lobby shell when it is switched on (OrderLobby.luau), otherwise with the existing
-- Order background art on a plane behind it. Customers are native avatars standing behind
-- the counter (OrderCrowd.luau), so the counter hides their lower bodies for real. The room
-- also reports the counter line for the 2D fallback and projects world points onto the
-- station's frame for the customers' name tags.
--
-- Everything here is local to this client.

local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Art = require(Shared.Art)
local Assets = require(Shared.Assets)
local Model3D = require(Shared.Model3D)
local AwningHang = require(script.Parent.AwningHang)
local AwningPlan = require(script.Parent.AwningPlan)
local BenchStand = require(script.Parent.BenchStand)
local OrderLobby = require(script.Parent.OrderLobby)
local ScreenArea = require(script.Parent.ScreenArea)
local Theme = require(script.Parent.Theme)

local OrderRoom = {}

local COUNTER = "prop3d_order_counter"
-- The inherited counter: the same size with a worn finish. It stands in the room until the save
-- owns the "counter" upgrade (Progression.Upgrades), then the clean, restored one does. In
-- Studio, ReplicatedStorage's "CounterState" attribute ("worn" or "clean") shows either.
local WORN_COUNTER = "prop3d_order_counter_worn"
-- The coin shop's room upgrades (Progression.Upgrades), each its own piece so each purchase
-- shows on its own (roadmap 2026-12-01, section 7). Each is a MeshPart in Models3D, built in
-- Blender from Lawson's references (roadmap/progression-references-v1), with a "RoomOffset"
-- attribute (Vector3, studs from the middle of the counter's top) set in Studio when it is
-- imported. Not built yet: until a model is there, an owned upgrade has no piece in the room
-- (its benefit still works); nothing is drawn in its place.
OrderRoom.UPGRADE_MODELS = { tipJar = "prop3d_tip_jar", bench = "prop3d_bench", awning = "prop3d_awning" }
-- Where each one stands (version 49 review, ART-03: a paid jar left the counter bare): the
-- bottom centre of the piece, in studs from the middle of the counter's top. The camera looks
-- along +Z, so screen right is -X and +Z is into the room. A model's own "RoomOffset" attribute
-- (a Vector3 in the same frame, set in Studio) wins over these.
--  * tipJar: on the counter's right end, beside the last guest and in front of nobody. Seen and
--    measured in Studio with the stand-in card. Moved half a stud further right on 23 Dec 2026
--    (the clean run of 20 Dec: "The jar stands behind the third guest on the small phone";
--    measured there at 667 x 375: the guest's box reached 16 px into the jar's, and the glass
--    all but vanished against the shirt). -6.3 is as far as the whole jar stays in view: the
--    ticket rail covers the counter's last quarter stud.
--  * bench, awning: FIRST GUESSES, for models that are not used: both restored pieces are on the
--    painting itself (BenchStand, AwningHang).
-- `card` is a DECLARED STAND-IN for a model that is not imported yet: the shop card's own
-- picture of it, cut from its ground, on a flat panel that faces the camera, at the model's
-- measured width (Roblox import notes: the jar is 1.21 studs wide). Nothing else stands in:
-- an owned upgrade with neither model nor card has no piece in the room.
-- `glass`: its see-through parts get a second coat (thicken, below).
type Spot = { foot: Vector3, card: { art: string, width: number }?, glass: boolean? }
OrderRoom.UPGRADE_SPOTS = {
	tipJar = { foot = Vector3.new(-6.3, 0, 0.2), card = { art = "room_tip_jar_card", width = 1.21 }, glass = true },
	bench = { foot = Vector3.new(9, -2.9, 12) },
	awning = { foot = Vector3.new(-2, 5.6, 13.6) },
} :: { [string]: Spot }

-- The jar's glass is thin (its model's own alpha): against the painted room it all but vanished,
-- so the jar the player had just won was gone the moment it stood on the counter (seen on the
-- recording of 28 Dec 2026). A second coat of the same shell, both in the house teal, makes it
-- the green glass of its picture; what is inside still shows through.
local GLASS = Theme.Colour.actionEdge:Lerp(Theme.Colour.white, 0.25)
local function thicken(piece: Instance)
	for _, part in piece:GetDescendants() do
		if part:IsA("MeshPart") and part.Transparency > 0 then
			part.Color, part.Transparency = GLASS, 0.02
			local coat = part:Clone()
			coat.Name, coat.Size, coat.CastShadow = "Coat", part.Size * 1.004, false
			coat.Parent = part.Parent
		end
	end
end

-- Far from the baseplate and spawn so nothing else is in shot.
local ORIGIN = Vector3.new(0, 400, 0)
-- Camera height above the counter top and distance in front of its staff-side edge, in
-- studs; the field of view and aim are solved from the screen layout.
local EYE_RISE = 1.6
local EYE_BACK = 22
-- Share of the work surface's height above the counter's far top edge (the drawn
-- counter's COUNTER_TOP).
local LINE = 0.72
-- The counter runs a little past both sides of the work surface, as the drawn one did.
local BLEED = 1.04
-- Gap between the counter's customer side and the background plane, in studs.
local BACKDROP_GAP = 14

-- A relayout builds the new room before the old one is torn down, so two rooms can overlap.
-- The Lighting values saved from before any room took over, and the room that holds them now,
-- are shared so the old room's teardown neither restores them under the new room nor
-- removes its camera binding.
local owner: any = nil
local saved: { [string]: any } = {}
local bindings = 0

function OrderRoom.available(): boolean
	return Model3D.has(COUNTER)
end

local function counterName(owned: boolean): string
	local forced = ReplicatedStorage:GetAttribute("CounterState")
	local worn = if forced == "worn" then true elseif forced == "clean" then false else not owned
	return if worn and Model3D.has(WORN_COUNTER) then WORN_COUNTER else COUNTER
end

-- ctx: the station context; container: the station's frame (its absolute rect is the work
-- surface). Returns nil when the model is missing.
function OrderRoom.new(ctx: any, container: GuiObject): any
	local owned = ctx.snapshot and ctx.snapshot.progress and ctx.snapshot.progress.upgrades or {}
	local name = counterName(owned.counter == true)
	local size = Model3D.size(name) :: Vector3
	local folder = Instance.new("Folder")
	folder.Name = "OrderRoom"
	local counter = Model3D.build(name)
	if not counter then
		return nil
	end
	counter.CFrame = CFrame.new(ORIGIN + Vector3.new(0, size.Y / 2, 0)) * counter.CFrame.Rotation
	counter.Parent = folder
	local top = ORIGIN.Y + size.Y
	local front = ORIGIN.Z - size.Z / 2
	local back = ORIGIN.Z + size.Z / 2

	-- The upgrades this save owns, each exactly once, at its place: the imported model, or its
	-- declared stand-in card while the model is missing. pieces: what stands where (centre and
	-- size in world studs), for the station's own use (the tip jar's first coin).
	local pieces: { [string]: { centre: Vector3, size: Vector3, standIn: boolean, model: PVInstance } } = {}
	local cards: { ImageLabel } = {}
	local function standPiece(id: string)
		local spot = OrderRoom.UPGRADE_SPOTS[id]
		local modelName = OrderRoom.UPGRADE_MODELS[id]
		if not spot or not modelName or pieces[id] then
			return
		end
		local source = ReplicatedStorage:FindFirstChild("Models3D")
		local template = source and source:FindFirstChild(modelName)
		local offset = template and template:GetAttribute("RoomOffset")
		local foot = ORIGIN + Vector3.new(0, size.Y, 0) + (if typeof(offset) == "Vector3" then offset else spot.foot)
		local piece, box = Model3D.stand(modelName, foot)
		if piece and box then
			piece.Name = modelName
			if spot.glass then
				thicken(piece)
			end
			piece.Parent = folder
			pieces[id] = { centre = foot + Vector3.new(0, box.Y / 2, 0), size = box, standIn = false, model = piece }
		elseif spot.card and Art.has(spot.card.art) then
			local meta = Assets.Meta.roomJarCard
			local w = spot.card.width
			local h = w / meta.aspect
			-- The glass ends above the picture's painted shadow: that line stands on the top.
			local panel = Instance.new("Part")
			panel.Name = modelName .. "_card"
			panel.Anchored = true
			panel.CanCollide = false
			panel.CanQuery = false
			panel.CanTouch = false
			panel.CastShadow = false
			panel.Transparency = 1
			panel.Size = Vector3.new(w, h, 0.05)
			panel.CFrame = CFrame.new(foot + Vector3.new(0, h * (meta.foot - 0.5), 0))
			local face = Instance.new("SurfaceGui")
			face.Face = Enum.NormalId.Front
			face.LightInfluence = 0
			face.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
			face.CanvasSize = Vector2.new(407, 342)
			face.Adornee = panel
			face.Parent = panel
			local picture = Instance.new("ImageLabel")
			picture.Name = "Picture"
			picture.BackgroundTransparency = 1
			picture.Size = UDim2.fromScale(1, 1)
			picture:SetAttribute("Art", spot.card.art)
			picture.Parent = face
			table.insert(cards, picture)
			panel.Parent = folder
			pieces[id] = { centre = panel.Position, size = Vector3.new(w, h, w), standIn = true, model = panel }
		end
	end
	for id in OrderRoom.UPGRADE_MODELS do
		if owned[id] then
			standPiece(id)
		end
	end

	-- Warm key light from the upper left, the direction the painted stations are lit from
	-- (the camera looks along +Z, so screen left is +X). The sun comes from the same side.
	local lamp = Instance.new("Part")
	lamp.Name = "Lamp"
	lamp.Anchored = true
	lamp.CanCollide = false
	lamp.Transparency = 1
	lamp.Size = Vector3.one
	lamp.Position = ORIGIN + Vector3.new(size.X * 0.4, size.Y + 8, -6)
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 236, 205)
	light.Brightness = 0.6
	light.Range = 28
	light.Shadows = true
	light.Parent = lamp
	lamp.Parent = folder

	-- The lobby shell, when switched on, replaces the painted background.
	local lobby = OrderLobby.build(ORIGIN)
	if lobby then
		lobby.Parent = folder
	end

	-- Background plane: the existing Order background tiles, unlit so they keep their colours.
	-- Without the shell it is shown; with it, the plane is still solved but never parented.
	local meta = Assets.Meta.backgrounds.bg_order
	local plane = Instance.new("Part")
	plane.Name = "Backdrop"
	plane.Anchored = true
	plane.CanCollide = false
	plane.Transparency = 1
	plane.CastShadow = false
	local planeW = size.X * 4
	local planeH = planeW * meta.height / meta.width
	plane.Size = Vector3.new(planeW, planeH, 0.1)
	plane.CFrame = CFrame.new(ORIGIN + Vector3.new(0, planeH * 0.3, size.Z / 2 + BACKDROP_GAP))
	plane.Parent = if lobby then nil else folder
	local surface = Instance.new("SurfaceGui")
	surface.Face = Enum.NormalId.Front
	surface.LightInfluence = 0
	surface.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	surface.CanvasSize = Vector2.new(meta.width, meta.height)
	surface.Adornee = plane
	surface.Parent = plane
	local tiles = {}
	local rows = if lobby then 0 else meta.rows
	for r = 0, rows - 1 do
		for c = 0, meta.cols - 1 do
			local tile = Instance.new("ImageLabel")
			tile.BackgroundTransparency = 1
			tile.Position = UDim2.fromScale(c / meta.cols, r / meta.rows)
			tile.Size = UDim2.new(1 / meta.cols, 1, 1 / meta.rows, 1)
			tile:SetAttribute("Art", string.format("bg_order_%d", r * meta.cols + c + 1))
			tile.Parent = surface
			table.insert(tiles, tile)
		end
	end

	folder.Parent = workspace

	local camera = workspace.CurrentCamera
	-- counter: the one standing in the room; worn: it is the inherited one.
	local room = { line = 0, folder = folder, origin = ORIGIN, size = size, pieces = pieces, counter = counter, worn = name == WORN_COUNTER }

	-- The restored counter takes the worn one's place, in the same spot.
	function room.restore()
		if not room.worn then
			return
		end
		local clean = Model3D.build(COUNTER)
		if not clean then
			return
		end
		local old = room.counter
		clean.CFrame = CFrame.new(old.Position) * clean.CFrame.Rotation
		clean.Parent = folder
		room.counter, room.worn = clean, false
		old:Destroy()
	end

	-- The restored awning over the painted window: on the backdrop itself, so guests stand in front
	-- of it. A model of it (prop3d_awning), the 3D lobby or missing pictures leave it out.
	local hung: AwningHang.Hang? = nil
	local hangAt: AwningPlan.Box? = nil -- its window's box on the picture, px (solve)
	local hangUnder = 0 -- the top bar's lower edge there
	function room.hang()
		if hung or lobby or pieces.awning or not hangAt or not Art.has("awn_cloth") then
			return
		end
		local made = AwningHang.new(surface)
		made.place(hangAt, hangUnder)
		hung = made
	end

	-- The restored bench at its place on the painting, by the awning's rules.
	local bench: BenchStand.Stand? = nil
	local benchAt: BenchStand.Spot? = nil -- (solve)
	function room.seat()
		if bench or not room.floor() then
			return
		end
		local made = BenchStand.new(surface, surface.CanvasSize)
		made.place(benchAt :: BenchStand.Spot)
		bench = made
	end

	-- A piece bought while this room stands (TipJarMoment): the imported model at its place, now
	-- instead of at the next layout. Returns it, or nil while the model is not imported.
	function room.place(id: string): any
		standPiece(id)
		local piece = pieces[id]
		return if piece and not piece.standIn then piece else nil
	end

	-- Solve the camera so the counter spans the work surface (plus bleed) and its far top
	-- edge lands on LINE of the work surface's height.
	local fixedFov: number? = nil
	local function solve(): CFrame
		local inset = GuiService:GetGuiInset()
		local rectPos = container.AbsolutePosition + inset
		local rectSize = container.AbsoluteSize
		local wantSpan = rectSize.X * BLEED
		local wantMidX = rectPos.X + rectSize.X / 2
		local wantLine = rectPos.Y + rectSize.Y * LINE
		local eyeY = top + EYE_RISE
		local eyeZ = front - EYE_BACK
		local x, pitch, fov = 0, math.rad(-8), 40
		local left = Vector3.new(ORIGIN.X - size.X / 2, top, front)
		local right = Vector3.new(ORIGIN.X + size.X / 2, top, front)
		local far = Vector3.new(ORIGIN.X, top, back)
		local cf = CFrame.new()
		for _ = 1, 6 do
			cf = CFrame.new(x, eyeY, eyeZ) * CFrame.Angles(0, math.pi, 0) * CFrame.Angles(pitch, 0, 0)
			camera.CFrame = cf
			camera.FieldOfView = fov
			local l = camera:WorldToViewportPoint(left)
			local r = camera:WorldToViewportPoint(right)
			local f = camera:WorldToViewportPoint(far)
			local span = math.abs(r.X - l.X)
			-- Wider span wants a narrower view: scale tan(fov / 2).
			local t = math.tan(math.rad(fov) / 2) * span / wantSpan
			fov = math.clamp(math.deg(2 * math.atan(t)), 8, 90)
			-- Studs per pixel at the counter front, to move the eye sideways (looking along +Z,
			-- screen right is world -X).
			local perPx = size.X / math.max(span, 1)
			x += (wantMidX - (l.X + r.X) / 2) * perPx
			-- Radians per pixel vertically: tilting down lifts the scene on screen.
			local radPerPx = math.rad(fov) / camera.ViewportSize.Y
			pitch -= (f.Y - wantLine) * radPerPx
		end
		cf = CFrame.new(x, eyeY, eyeZ) * CFrame.Angles(0, math.pi, 0) * CFrame.Angles(pitch, 0, 0)
		camera.CFrame = cf
		camera.FieldOfView = fov
		fixedFov = fov
		local f = camera:WorldToViewportPoint(far)
		room.line = f.Y - rectPos.Y
		-- The background plane fills the whole screen at its depth, past the safe area too (the
		-- camera's own viewport stops at it, and the sky showed beside a notch), with the painted
		-- room running on to the rail (ScreenArea.paintRoom). Screen points are cast onto the
		-- plane; `u` there runs to the screen's right, world -X, and `v` down, world -Y.
		local face = plane.Position.Z - plane.Size.Z / 2
		local function cast(x: number, y: number): (number, number)
			local ray = camera:ViewportPointToRay(x, y)
			local at = ray.Origin + ray.Direction * ((face - ray.Origin.Z) / ray.Direction.Z)
			return -at.X, -at.Y
		end
		local full = ScreenArea.current.full
		local x0, y0, x1, y1 = full.x0 + inset.X, full.y0 + inset.Y, full.x1 + inset.X, full.y1 + inset.Y
		local cover: ScreenArea.Box = { x0 = math.huge, y0 = math.huge, x1 = -math.huge, y1 = -math.huge }
		for _, corner in { { x0, y0 }, { x1, y0 }, { x0, y1 }, { x1, y1 } } do
			local u, v = cast(corner[1], corner[2])
			cover.x0, cover.x1 = math.min(cover.x0, u), math.max(cover.x1, u)
			cover.y0, cover.y1 = math.min(cover.y0, v), math.max(cover.y1, v)
		end
		local railX = rectPos.X + rectSize.X
		local roomTo = math.max((cast(railX, y0)), (cast(railX, y1)))
		local u, v, w, h = ScreenArea.paintRoom(cover, roomTo, meta.width, meta.height, 1.01)
		plane.Size = Vector3.new(w, h, 0.1)
		plane.CFrame = CFrame.new(-(u + w / 2), -(v + h / 2), plane.Position.Z)
		-- The awning keeps clear of the top bar and inside the room's part of the screen.
		local k = meta.width / w
		local _, bar = cast(wantMidX, rectPos.Y)
		hangUnder = (bar - v) * k
		hangAt = AwningPlan.inRoom(AwningPlan.painted(meta.width, meta.height), hangUnder, ((cast(rectPos.X, rectPos.Y)) - u) * k, (roomTo - u) * k)
		if hung then
			hung.place(hangAt :: AwningPlan.Box, hangUnder)
		end
		benchAt = BenchStand.spot(camera, plane, wantLine, railX, ctx.compact == true)
		if bench then
			bench.place(benchAt :: BenchStand.Spot)
		end
		return cf
	end

	local active = false
	local fixed: CFrame? = nil
	-- For Pete's letter (IntroMoment): the camera closer in, 1 its own view and less a part of it. In
	-- is safe anywhere: the picture's edges only move out.
	function room.lens(share: number)
		if fixed and fixedFov then
			camera.FieldOfView = math.deg(2 * math.atan(math.tan(math.rad(fixedFov) / 2) * math.min(1, share)))
		end
	end
	-- For the awning's restoration (AwningMoment): the backdrop, the room's camera, where the awning
	-- hangs on the picture and where the window is painted.
	function room.window(): any
		if lobby or not fixed or not hangAt then
			return nil
		end
		return { plane = plane, view = fixed, fov = camera.FieldOfView, canvas = Vector2.new(meta.width, meta.height), hang = hangAt, painted = AwningPlan.painted(meta.width, meta.height) }
	end
	-- For the bench's restoration (BenchMoment): the backdrop, the room's camera, the bench's place.
	function room.floor(): any
		if lobby or pieces.bench or not fixed or not benchAt or not BenchStand.has() then
			return nil
		end
		return { plane = plane, view = fixed, fov = camera.FieldOfView, spot = benchAt }
	end
	bindings += 1
	local binding = "OrderRoomCamera" .. bindings

	function room.setActive(on: boolean)
		if on == active then
			return
		end
		active = on
		if on then
			for _, tile in tiles do
				Art.apply(tile, tile:GetAttribute("Art") :: string)
			end
			for _, picture in cards do
				Art.apply(picture, picture:GetAttribute("Art") :: string)
			end
			if owner == nil then
				saved = {
					Ambient = Lighting.Ambient,
					OutdoorAmbient = Lighting.OutdoorAmbient,
					Brightness = Lighting.Brightness,
					ExposureCompensation = Lighting.ExposureCompensation,
					ClockTime = Lighting.ClockTime,
				}
			end
			owner = room
			Lighting.Ambient = Color3.fromRGB(150, 132, 118)
			Lighting.OutdoorAmbient = Color3.fromRGB(160, 145, 130)
			-- Brightness 1.2 pushed the wood top past full red into yellow (QA-001); 0.5 keeps
			-- its highlight to a thin band. ClockTime 10.5 puts the sun at the upper left.
			Lighting.Brightness = 0.5
			Lighting.ExposureCompensation = 0
			Lighting.ClockTime = 10.5
			camera.CameraType = Enum.CameraType.Scriptable
			fixed = solve()
			RunService:BindToRenderStep(binding, Enum.RenderPriority.Camera.Value + 1, function()
				camera.CameraType = Enum.CameraType.Scriptable
				camera.CFrame = fixed :: CFrame
				if hung then
					hung.step()
				end
			end)
		else
			RunService:UnbindFromRenderStep(binding)
			for _, tile in tiles do
				Art.release(tile)
			end
			for _, picture in cards do
				Art.release(picture)
			end
			if owner == room then
				owner = nil
				for k, v in saved do
					(Lighting :: any)[k] = v
				end
			end
		end
	end

	-- Work-surface y (pixels from its top) of the counter's far top edge, for clipping the
	-- customers. Valid after the first solve; computed now so layout can use it.
	camera.CameraType = Enum.CameraType.Scriptable
	fixed = solve()

	-- A world point on the station's frame: x, y in pixels from its top left, z the depth.
	function room.project(p: Vector3): Vector3
		local v = camera:WorldToViewportPoint(p)
		local at = container.AbsolutePosition + GuiService:GetGuiInset()
		return Vector3.new(v.X - at.X, v.Y - at.Y, v.Z)
	end

	function room.destroy()
		room.setActive(false)
		folder:Destroy()
	end

	return room
end

return OrderRoom
