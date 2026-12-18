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
local OrderLobby = require(script.Parent.OrderLobby)
local ScreenArea = require(script.Parent.ScreenArea)

local OrderRoom = {}

local COUNTER = "prop3d_order_counter"
-- The inherited counter: the same mesh and size with a worn finish. It is shown when
-- ReplicatedStorage's "CounterState" attribute is "worn" and the model is in Models3D;
-- otherwise the clean, restored counter is. Until restoration purchases exist the attribute
-- is set by hand in Studio.
local WORN_COUNTER = "prop3d_order_counter_worn"
-- The coin shop's room upgrades (Progression.Upgrades), each its own piece so each purchase
-- shows on its own (roadmap 2026-12-01, section 7). Each is a MeshPart in Models3D, built in
-- Blender from Lawson's references (roadmap/progression-references-v1), with a "RoomOffset"
-- attribute (Vector3, studs from the middle of the counter's top) set in Studio when it is
-- imported. Not built yet: until a model is there, an owned upgrade has no piece in the room
-- (its benefit still works); nothing is drawn in its place.
OrderRoom.UPGRADE_MODELS = { tipJar = "prop3d_tip_jar", bench = "prop3d_bench", awning = "prop3d_awning" }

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

local function counterName(): string
	if ReplicatedStorage:GetAttribute("CounterState") == "worn" and Model3D.has(WORN_COUNTER) then
		return WORN_COUNTER
	end
	return COUNTER
end

-- ctx: the station context; container: the station's frame (its absolute rect is the work
-- surface). Returns nil when the model is missing.
function OrderRoom.new(ctx: any, container: GuiObject): any
	local name = counterName()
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

	-- The upgrades this save owns, at their measured places.
	local owned = ctx.snapshot and ctx.snapshot.progress and ctx.snapshot.progress.upgrades or {}
	for id, modelName in OrderRoom.UPGRADE_MODELS do
		if owned[id] and Model3D.has(modelName) then
			local piece = Model3D.build(modelName)
			local source = ReplicatedStorage:FindFirstChild("Models3D")
			local template = source and source:FindFirstChild(modelName)
			local offset = template and template:GetAttribute("RoomOffset")
			if piece and typeof(offset) == "Vector3" then
				piece.Name = modelName
				piece.CFrame = CFrame.new(ORIGIN + Vector3.new(0, size.Y, 0) + offset) * piece.CFrame.Rotation
				piece.Parent = folder
			elseif piece then
				piece:Destroy()
				warn("[OrderRoom] " .. modelName .. " has no RoomOffset attribute; not placed")
			end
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
	local room = { line = 0, folder = folder, origin = ORIGIN, size = size }

	-- Solve the camera so the counter spans the work surface (plus bleed) and its far top
	-- edge lands on LINE of the work surface's height.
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
		return cf
	end

	local active = false
	local fixed: CFrame? = nil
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
			end)
		else
			RunService:UnbindFromRenderStep(binding)
			for _, tile in tiles do
				Art.release(tile)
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
