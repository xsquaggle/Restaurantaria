--!strict
-- From buying the striped awning to owning it: what links the shop to the hands-on scene
-- (AwningRestore) and back, the way CounterMoment does for the counter. The purchase is already
-- saved when this starts, so nothing here can lose or grant anything: however it ends (finished,
-- skipped, a fault), the room gets its awning and the player gets the shop back at the page they
-- left.
--
-- In order: the shop plays its own thanks under a cover that takes every press; a warm wash takes
-- the shop away and thins to the room, soft, with the awning's emblem and a line; the room pulls
-- into focus and the camera goes to the window; afterwards the room's own awning hangs there
-- before the game's screens come back.
--
-- The camera moves, not a picture of the room: each frame the room's fixed camera is replaced by
-- one from which the painted window lands where the scene wants it.

local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")

local Art = require(game:GetService("ReplicatedStorage").Shared.Art)
local AwningCloth = require(script.Parent.AwningCloth)
local AwningPlan = require(script.Parent.AwningPlan)
local AwningRestore = require(script.Parent.AwningRestore)
local AwningReveal = require(script.Parent.AwningReveal)
local Motion = require(script.Parent.Motion)
local MotionPlan = require(script.Parent.MotionPlan)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)
local Widgets = require(script.Parent.Widgets)

local AwningMoment = {}

-- Seconds, as CounterMoment.T: the shop's own thanks; the wash over the shop; from the wash to the
-- soft room; the least the line stays, to be read, and the most, for pictures still on their way;
-- into focus; and at the end the wash over the window and off the shop again.
AwningMoment.T = { stamp = 1.0, close = 0.22, thin = 0.3, least = 1.15, most = 6, open = 0.45, over = 0.16, off = 0.28 }
AwningMoment.VEIL = 0.5 -- how clear the wash is over the soft room
AwningMoment.LINE = "LET'S FIX IT UP!"
-- Screens that stay as they are: this one, the scene's own, and the turn-your-device note.
local KEEP = { AwningCurtain = true, AwningRestore = true, RestaurantariaLandscapeOnly = true }
local BLUR = "AwningMomentBlur"

export type Options = {
	gui: Instance, -- the PlayerGui
	room: any, -- the Order room (OrderRoom), which need not be on screen yet
	stage: () -> (), -- brings the Order room on screen; called once the shop is covered
	guests: number, -- the benefit, for the celebration's card
	done: () -> (), -- the game's screens are back; always called, once
}

-- Whether the moment can be played: its pictures are uploaded and the room has its painted window.
function AwningMoment.ready(room: any): boolean
	for _, name in AwningCloth.PICTURES do
		if not Art.has(name) then
			return false
		end
	end
	return room ~= nil and room.window ~= nil and room.window() ~= nil
end

-- Fetches everything the moment shows, in the background: called when the shop that sells the
-- awning opens, so the cloth is there the first time its window is looked at.
function AwningMoment.preload()
	local names = table.clone(AwningCloth.PICTURES)
	table.move(AwningReveal.PICTURES, 1, #AwningReveal.PICTURES, #names + 1, names)
	Art.preload(names)
end

local function curtain(parent: Instance, reduced: boolean): any
	local gui = Ui.new("ScreenGui", { Name = "AwningCurtain", ResetOnSpawn = false, DisplayOrder = 70, ScreenInsets = Enum.ScreenInsets.None, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = parent })
	-- Clear at first, and already taking every press meant for the shop.
	local veil = Ui.new("TextButton", { Name = "Veil", Text = "", AutoButtonColor = false, Modal = true, BackgroundColor3 = Theme.Light.warmRoom, BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), Parent = gui })
	local middle = Ui.new("Frame", { Name = "Middle", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), Visible = false, ZIndex = 2, Parent = gui })
	local view = gui.AbsoluteSize
	if view.Y < 1 then
		view = workspace.CurrentCamera.ViewportSize
	end
	local emblem = Ui.new("ImageLabel", { Name = "Emblem", BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 0.53), Size = UDim2.fromOffset(view.Y * 0.3, view.Y * 0.3), ZIndex = 2, Parent = middle })
	Art.apply(emblem, if Art.has("awn_emblem") then "awn_emblem" else "shop_striped_awning")
	local size = math.clamp(math.round(math.min(view.X * 0.062, view.Y * 0.1)), 26, 96)
	local line = Widgets.lettering(Widgets.scratch(middle), AwningMoment.LINE, size, Theme.Lettering.word, "Line")
	line.root.Position = UDim2.fromScale(0.5, 0.62)
	line.root.ZIndex = 2
	line.root.Parent = middle
	local grow = Motion.scale(middle)
	-- A picture that is not drawn is not loaded: the cloth's rest as faint dots under the veil.
	local dots: { ImageLabel } = {}
	for i, name in { "awn_emblem", "awn_leaves", table.unpack(AwningCloth.PICTURES) } do
		if Art.has(name) then
			local dot = Ui.new("ImageLabel", { Name = "Warm", BackgroundTransparency = 1, Position = UDim2.fromOffset(i * 3, 2), Size = UDim2.fromOffset(2, 2), ImageTransparency = 0.98, Parent = gui })
			Art.apply(dot, name)
			table.insert(dots, dot)
		end
	end
	-- Leaves blowing past behind the emblem: what is about to be swept off.
	local leaves: { { gui: ImageLabel, y: number, px: number, speed: number, phase: number } } = {}
	if not reduced and Art.has("awn_leaves") then
		local rng = Random.new(5)
		for i = 1, 10 do
			local px = view.Y * rng:NextNumber(0.05, 0.095)
			local leaf = AwningCloth.leaf(middle, i % 6 + 1, px, 1)
			leaf.Position = UDim2.fromScale(2, 0.5)
			leaves[i] = { gui = leaf, y = 0.16 + (i * 0.618) % 1 * 0.62, px = px, speed = rng:NextNumber(0.3, 0.5), phase = (i * 0.37) % 1 }
		end
	end
	local self: any = {}

	-- The screen's left and right edges in the view's px: past the view's own beside a notch.
	local left, right = gui.AbsolutePosition.X, gui.AbsolutePosition.X + gui.AbsoluteSize.X
	function self.edges(): (number, number)
		if gui.Parent then
			left, right = gui.AbsolutePosition.X, gui.AbsolutePosition.X + gui.AbsoluteSize.X
		end
		return left, right
	end

	function self.loaded(): boolean
		for _, dot in dots do
			if dot.Image ~= "" and not dot.IsLoaded then
				return false
			end
		end
		return true
	end

	function self.close()
		Motion.run(veil, AwningMoment.T.close, function(p)
			veil.BackgroundTransparency = 1 - p
		end)
		task.wait(AwningMoment.T.close)
		veil.BackgroundTransparency = 0
		middle.Visible = true
		if reduced then
			return
		end
		Motion.hook("cue", "whoosh", 1, 0.35)
		local began = Motion.now()
		Motion.run(grow, 0.5, function(_p)
			grow.Scale = MotionPlan.sprung(Motion.now() - began, MotionPlan.SPRING.pop)
		end, function()
			grow.Scale = 1
		end)
		-- The awning flaps in the wind that brings the leaves.
		local life = 15
		Motion.run(emblem, life, function(p)
			local t = p * life
			emblem.Rotation = 5 * math.sin(t * 6) + 2 * math.sin(t * 9.4)
			emblem.Position = UDim2.new(0.5, 0, 0.53, -view.Y * 0.012 * math.abs(math.sin(t * 6)))
			for _, b in leaves do
				local on = (b.phase + t * b.speed) % 1
				b.gui.Position = UDim2.new(1.15 - on * 1.3, 0, b.y, view.Y * 0.05 * math.sin((on + b.phase) * 9))
				b.gui.Rotation = -300 * on + b.phase * 360
				b.gui.ImageTransparency = 1 - math.min(1, on * 8, (1 - on) * 8)
			end
		end)
	end

	-- The shop is gone behind the wash: it thins to the room, out of focus.
	function self.thin()
		Motion.run(veil, AwningMoment.T.thin, function(p)
			veil.BackgroundTransparency = AwningMoment.VEIL * p
		end)
	end

	function self.open(soften: (number) -> ())
		Motion.stop(grow)
		Motion.stop(emblem)
		middle.Visible = false
		-- From here the scene underneath takes the presses.
		veil.Active = false
		veil.Interactable = false
		veil.Modal = false
		local from = veil.BackgroundTransparency
		Motion.run(veil, AwningMoment.T.open, function(p)
			veil.BackgroundTransparency = from + (1 - from) * p
			soften(1 - p)
		end, function()
			soften(0)
			self.destroy()
		end)
	end

	function self.destroy()
		Motion.stop(grow)
		Motion.stop(emblem)
		Motion.stop(veil)
		gui:Destroy()
	end
	return self
end

-- The way back to the shop: the same warm wash over the window, and off what is shown under it.
local function wash(parent: Instance): () -> ()
	local T = AwningMoment.T
	local gui = Ui.new("ScreenGui", { Name = "AwningWash", ResetOnSpawn = false, DisplayOrder = 71, ScreenInsets = Enum.ScreenInsets.None, Parent = parent })
	local veil = Ui.new("Frame", { Name = "Veil", BackgroundColor3 = Theme.Light.warmRoom, BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), Parent = gui })
	Motion.run(veil, T.over, function(p)
		veil.BackgroundTransparency = 1 - p
	end)
	task.wait(T.over)
	veil.BackgroundTransparency = 0
	return function()
		Motion.run(veil, T.off, function(p)
			veil.BackgroundTransparency = MotionPlan.easeOut(p)
		end, function()
			gui:Destroy()
		end)
	end
end

-- The camera for a view of the room's window (OrderRoom's `window`): the painting's plane, the
-- room's own camera, where the awning hangs on the picture and where its window is painted. `edges`
-- are the screen's left and right, which a notch puts past the view's own.
local function director(window: any, origin: () -> Vector2, edges: () -> (number, number))
	local camera = workspace.CurrentCamera
	local plane: BasePart = window.plane
	local canvas: Vector2 = window.canvas
	local face = plane.Position.Z - plane.Size.Z / 2
	local studs = plane.Size.X / canvas.X
	-- A point of the picture (its px) in the world: the camera looks along +Z, so the picture's
	-- right is -X.
	local function world(px: number, py: number): Vector3
		return Vector3.new(plane.Position.X + plane.Size.X / 2 - px * studs, plane.Position.Y + plane.Size.Y / 2 - py * studs, face)
	end
	local fixed: CFrame = window.view
	local tilt0 = math.asin(fixed.LookVector.Y) -- how far the room's camera looks up (negative: down)
	local half = math.tan(math.rad(window.fov) / 2)

	return function(e: number, rest: AwningPlan.Box): (AwningPlan.Box, number)
		local view = camera.ViewportSize
		local k = view.Y / 2 / half -- px a stud covers at one stud's distance
		local at = origin()
		local hang: AwningPlan.Box, painted: AwningPlan.Box = window.hang, window.painted
		-- Where it hangs in the room and where the window is painted can differ (the top bar).
		local px = hang.x + hang.w / 2 + (painted.x + painted.w / 2 - hang.x - hang.w / 2) * e
		local py = hang.y + hang.h / 2 + (painted.y + painted.h / 2 - hang.y - hang.h / 2) * e
		local c = world(px, py)
		local wide = hang.w * studs
		-- Its middle and width on screen from the room's own camera...
		local seen = fixed:PointToObjectSpace(c)
		local x0, y0, w0 = view.X / 2 + seen.X / -seen.Z * k, view.Y / 2 - seen.Y / -seen.Z * k, wide / -seen.Z * k
		-- ...and where they are now. The width grows by equal shares, so the zoom keeps one speed.
		local w = w0 * (rest.w / w0) ^ e
		local q = if math.abs(rest.w - w0) < 1 then e else (w - w0) / (rest.w - w0)
		local x = x0 + (at.X + rest.x + rest.w / 2 - x0) * q
		local y = y0 + (at.Y + rest.y + rest.h / 2 - y0) * q
		local h = w * hang.h / hang.w
		local turn = CFrame.Angles(0, math.pi, 0) * CFrame.Angles(tilt0 * (1 - e), 0, 0)
		-- Closer still where the picture would end inside the screen, from the awning's bar.
		local left, right = edges()
		local close = AwningPlan.closer(x - left, px / hang.w * w, right - x, (canvas.X - px) / hang.w * w)
		local far = wide * k / w / close
		local down = view.Y / 2 - y - h / 2 * (close - 1)
		camera.CFrame = CFrame.new(c - turn:VectorToWorldSpace(Vector3.new((x - view.X / 2) * far / k, down * far / k, -far))) * turn
		local top = camera:WorldToViewportPoint(world(px, 0)).Y
		return { x = x - at.X - w / 2, y = y - at.Y - h / 2, w = w, h = h }, top - at.Y
	end
end
AwningMoment.director = director

function AwningMoment.play(o: Options)
	local reduced = Motion.reduced()
	local cover = curtain(o.gui, reduced)
	local hidden: { Instance } = {}
	local room = o.room
	local session: any = nil
	-- The room's softness: the curtain's while it opens, then the scene's own.
	local blur = Instance.new("BlurEffect")
	blur.Name = BLUR
	blur.Size = 0
	blur.Parent = Lighting
	local soft, scenes = 1, 0
	local function focus()
		blur.Size = math.max(Theme.Light.blur * soft, scenes)
	end

	-- The shop, the summary and the blur behind them wait out of sight, and only what was hidden
	-- here is shown again.
	local function hide()
		for _, g in o.gui:GetChildren() do
			if g:IsA("ScreenGui") and g.Enabled and not KEEP[g.Name] then
				g.Enabled = false
				table.insert(hidden, g)
			end
		end
		for _, b in Lighting:GetChildren() do
			if b:IsA("BlurEffect") and b.Enabled and b.Name ~= BLUR then
				b.Enabled = false
				table.insert(hidden, b)
			end
		end
	end

	local function scene()
		task.wait(AwningMoment.T.stamp)
		cover.close()
		o.stage()
		hide()
		focus()
		cover.thin()
		local down = os.clock()
		local finished = false
		local window = room.window()
		if not window then
			return
		end
		session = AwningRestore.start({
			gui = o.gui,
			guests = o.guests,
			look = director(window, function()
				local gui = o.gui:FindFirstChild("AwningRestore")
				local root = gui and gui:FindFirstChild("Root")
				return (if root then (root :: GuiObject).AbsolutePosition else Vector2.zero) + GuiService:GetGuiInset()
			end, cover.edges),
			soften = function(px: number)
				scenes = px
				focus()
			end,
			hold = true,
			stay = true,
			onDone = function(_skipped: boolean)
				finished = true
			end,
		})
		while os.clock() - down < AwningMoment.T.least or (not cover.loaded() and os.clock() - down < AwningMoment.T.most) do
			task.wait()
		end
		session.show()
		cover.open(function(n: number)
			soft = n
			focus()
		end)
		while not finished do
			task.wait()
		end
	end

	task.spawn(function()
		local ok, err = pcall(scene)
		if not ok then
			warn("[AwningMoment] " .. tostring(err))
		end
		local off = if ok and not reduced then wash(o.gui) else nil
		-- The room's own awning is up before the scene's goes.
		pcall(room.hang)
		if session then
			pcall(session.destroy)
		end
		for _, thing in hidden do
			if thing.Parent then
				(thing :: any).Enabled = true
			end
		end
		blur:Destroy()
		cover.destroy()
		o.done()
		if off then
			off()
		end
	end)
end

return AwningMoment
