--!strict
-- From buying the waiting bench to owning it: what links the shop to the hands-on scene
-- (BenchRestore) and back, the way CounterMoment does for the counter. The purchase is already
-- saved when this starts, so nothing here can lose or grant anything: however it ends (finished,
-- skipped, a fault), the room gets its bench and the player gets the shop back at the page they
-- left.
--
-- In order: the shop plays its own thanks under a cover that takes every press; a warm wash takes
-- the shop away and thins to the room, soft, with the bench's emblem and a line; the room pulls
-- into focus and the camera goes to the bench's place; afterwards the room's own bench stands there
-- before the game's screens come back.

local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")

local Art = require(game:GetService("ReplicatedStorage").Shared.Art)
local BenchBody = require(script.Parent.BenchBody)
local BenchPlan = require(script.Parent.BenchPlan)
local BenchRestore = require(script.Parent.BenchRestore)
local BenchReveal = require(script.Parent.BenchReveal)
local BenchStand = require(script.Parent.BenchStand)
local Motion = require(script.Parent.Motion)
local MotionPlan = require(script.Parent.MotionPlan)
local RestoreParty = require(script.Parent.RestoreParty)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)
local Widgets = require(script.Parent.Widgets)

local BenchMoment = {}

-- Seconds, as CounterMoment.T: the shop's own thanks; the wash over the shop; from the wash to the
-- soft room; the least the line stays, to be read; into focus.
BenchMoment.T = { stamp = 1.0, close = 0.22, thin = 0.3, least = 1.15, open = 0.45 }
BenchMoment.VEIL = 0.5 -- how clear the wash is over the soft room
BenchMoment.LINE = "LET'S FIX IT UP!"
-- Screens that stay as they are: this one, the scene's own, and the turn-your-device note.
local KEEP = { BenchCurtain = true, BenchRestore = true, RestaurantariaLandscapeOnly = true }
local BLUR = "BenchMomentBlur"
local CAMERA = "BenchMomentCamera"

export type Options = {
	gui: Instance, -- the PlayerGui
	room: any, -- the Order room (OrderRoom), which need not be on screen yet
	stage: () -> (), -- brings the Order room on screen; called once the shop is covered
	seconds: number, -- the benefit, for the celebration's card
	done: () -> (), -- the game's screens are back; always called, once
}

-- Whether the moment can be played: its pictures are uploaded, and the room has a floor for it.
function BenchMoment.ready(room: any): boolean
	for _, list in { BenchBody.PICTURES, { "bnc_brush", "awn_leaves" } } do
		for _, name in list do
			if not Art.has(name) then
				return false
			end
		end
	end
	return room ~= nil and room.floor ~= nil and room.floor() ~= nil
end

-- Everything the moment shows, fetched in the background: called when the shop that sells the bench
-- opens, so its pictures are there the first time they are looked at.
local function pictures(): { string }
	local names = { "bnc_emblem_old", "bnc_brush", "awn_leaves", "ar66_fx_dust" }
	for _, list in { BenchBody.PICTURES, BenchReveal.PICTURES, RestoreParty.PICTURES } do
		table.move(list, 1, #list, #names + 1, names)
	end
	return names
end
function BenchMoment.preload()
	Art.preload(pictures())
end

local function curtain(parent: Instance, reduced: boolean): any
	local gui = Ui.new("ScreenGui", { Name = "BenchCurtain", ResetOnSpawn = false, DisplayOrder = 70, ScreenInsets = Enum.ScreenInsets.None, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = parent })
	-- Clear at first, and already taking every press meant for the shop.
	local veil = Ui.new("TextButton", { Name = "Veil", Text = "", AutoButtonColor = false, Modal = true, BackgroundColor3 = Theme.Light.warmRoom, BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), Parent = gui })
	local middle = Ui.new("Frame", { Name = "Middle", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), Visible = false, ZIndex = 2, Parent = gui })
	local view = gui.AbsoluteSize
	if view.Y < 1 then
		view = workspace.CurrentCamera.ViewportSize
	end
	local emblem = Ui.new("ImageLabel", { Name = "Emblem", BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 0.53), Size = UDim2.fromOffset(view.Y * 0.3, view.Y * 0.3), ZIndex = 2, Parent = middle })
	Art.apply(emblem, if Art.has("bnc_emblem_old") then "bnc_emblem_old" else "bnc_emblem")
	local size = math.clamp(math.round(math.min(view.X * 0.062, view.Y * 0.1)), 26, 96)
	local line = Widgets.lettering(Widgets.scratch(middle), BenchMoment.LINE, size, Theme.Lettering.word, "Line")
	line.root.Position = UDim2.fromScale(0.5, 0.62)
	line.root.ZIndex = 2
	line.root.Parent = middle
	local grow = Motion.scale(middle)
	-- A picture that is not drawn is not loaded: each rests as a faint dot under the clear veil,
	-- from the moment the bench is bought.
	for i, name in pictures() do
		if Art.has(name) then
			Art.apply(Ui.new("ImageLabel", { Name = "Warm", BackgroundTransparency = 1, Position = UDim2.fromOffset(i * 3, 2), Size = UDim2.fromOffset(2, 2), ImageTransparency = 0.98, Parent = gui }), name)
		end
	end
	-- Leaves come down around it and settle on it: what is about to be brushed off.
	local leaves: { { gui: ImageLabel, x: number, wait: number, rate: number, phase: number } } = {}
	if not reduced then
		local rng = Random.new(8)
		local cell, cols = BenchPlan.LEAVES.cell, BenchPlan.LEAVES.cols
		for i = 1, 12 do
			local px = view.Y * rng:NextNumber(0.05, 0.09)
			local kind = i % BenchPlan.LEAVES.leaf
			local leaf = Ui.new("ImageLabel", { Name = "Leaf", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(2, 0.5), Size = UDim2.fromOffset(px, px), ImageRectSize = Vector2.new(cell, cell), ImageRectOffset = Vector2.new(kind % cols * cell, kind // cols * cell), Parent = middle })
			Art.apply(leaf, "awn_leaves")
			leaves[i] = { gui = leaf, x = 0.5 + ((i * 0.618) % 1 - 0.5) * 0.86, wait = (i * 0.37) % 1, rate = rng:NextNumber(0.42, 0.6), phase = rng:NextNumber(0, 6.28) }
		end
	end
	local self: any = {}

	function self.close()
		Motion.run(veil, BenchMoment.T.close, function(p)
			veil.BackgroundTransparency = 1 - p
		end)
		task.wait(BenchMoment.T.close)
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
		-- The old bench rocks on its short leg.
		local life = 15
		Motion.run(emblem, life, function(p)
			local t = p * life
			local beat = t * 2.2 % 1
			emblem.Rotation = 7 * (if t * 2.2 % 2 < 1 then 1 else -1) * math.sin(math.pi * beat) ^ 0.8
			emblem.Position = UDim2.new(0.5, 0, 0.53, -view.Y * 0.018 * math.sin(math.pi * beat))
			for _, b in leaves do
				local on = (b.wait + t * b.rate) % 1
				b.gui.Position = UDim2.new(b.x, view.Y * 0.05 * math.sin(on * 7 + b.phase), -0.08 + 1.16 * on, 0)
				b.gui.Rotation = 50 * math.sin(on * 7 + b.phase + 0.9)
				b.gui.ImageTransparency = 1 - math.min(1, on * 9, (1 - on) * 9)
			end
		end)
	end

	-- The shop is gone behind the wash: it thins to the room, out of focus.
	function self.thin()
		Motion.run(veil, BenchMoment.T.thin, function(p)
			veil.BackgroundTransparency = BenchMoment.VEIL * p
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
		Motion.run(veil, BenchMoment.T.open, function(p)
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
BenchMoment.curtain = curtain -- for the film

-- The camera between the room's own view (0) and the bench's place, close up (1), and where the
-- bench stands on the screen as it moves. The painting never moves, the camera does: at 1 the part
-- of it in BenchPlan.VIEW fills the screen's width.
function BenchMoment.director(floor: any, counterBack: Vector3, origin: () -> Vector2, jar: Instance?): any
	local camera = workspace.CurrentCamera
	local plane: BasePart = floor.plane
	local spot: BenchStand.Spot = floor.spot
	local fixed: CFrame = floor.view
	local tilt = math.asin(fixed.LookVector.Y) -- how far the room's camera looks up (negative: down)
	local half = math.tan(math.rad(floor.fov) / 2)
	local V = BenchPlan.VIEW
	local middle = BenchStand.world(plane, V.x, V.y)
	local seen = fixed:PointToObjectSpace(middle)
	-- The bench's feet on the painting itself, and its width there.
	local view0 = camera.ViewportSize
	local k0 = view0.Y / 2 / half
	local way = fixed:VectorToWorldSpace(Vector3.new((spot.x - view0.X / 2) / k0, (view0.Y / 2 - spot.foot) / k0, -1))
	local feet = fixed.Position + way * ((plane.Position.Z - plane.Size.Z / 2 - fixed.Position.Z) / way.Z)
	local wide = spot.w * -fixed:PointToObjectSpace(feet).Z / k0

	-- The camera flies over the counter's right end, where the tip jar stands: it makes way.
	local glass: { BasePart } = {}
	for _, part in if jar then jar:GetDescendants() else {} do
		if part:IsA("BasePart") then
			table.insert(glass, part)
		end
	end

	local self: any = { e = 0 }
	function self.apply()
		local e = self.e
		if e <= 0 then
			camera.CFrame = fixed
			return
		end
		local view = camera.ViewportSize
		local k = view.Y / 2 / half -- px a stud covers at one stud's distance
		local far0 = -seen.Z
		local s0 = k / far0
		local s1 = view.X / (V.w * plane.Size.X)
		-- The picture grows by equal shares, so the zoom keeps one speed.
		local s = s0 * (s1 / s0) ^ e
		local q = if math.abs(s1 - s0) < 1e-3 then e else (s - s0) / (s1 - s0)
		local x0, y0 = seen.X * s0, -seen.Y * s0 -- from the screen's middle
		local x, y = x0 * (1 - q), y0 * (1 - q)
		local turn = CFrame.Angles(0, math.pi, 0) * CFrame.Angles(tilt * (1 - e), 0, 0)
		camera.CFrame = CFrame.new(middle - turn:VectorToWorldSpace(Vector3.new(x / s, -y / s, -k / s))) * turn
	end
	function self.look(e: number)
		self.e = math.clamp(e, 0, 1)
		for _, part in glass do
			part.LocalTransparencyModifier = math.clamp((self.e - 0.08) / 0.2, 0, 1)
		end
		self.apply()
	end
	function self.home(): (number, number, number, number?)
		local at = origin()
		local p = camera:WorldToViewportPoint(feet)
		local edge = camera:WorldToViewportPoint(counterBack)
		local w = wide * camera.ViewportSize.Y / 2 / half / math.max(p.Z, 0.1)
		-- The counter hides its feet only once the camera is back behind the counter.
		return p.X - at.X, p.Y - at.Y, w, if edge.Z > 1 then edge.Y - at.Y else nil
	end
	return self
end

function BenchMoment.play(o: Options)
	local reduced = Motion.reduced()
	local cover = curtain(o.gui, reduced)
	local hidden: { Instance } = {}
	local room = o.room
	local session: any = nil
	local filming = false
	local filmed: any = nil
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
		task.wait(BenchMoment.T.stamp)
		cover.close()
		o.stage()
		hide()
		focus()
		cover.thin()
		local down = os.clock()
		local finished = false
		local floor = room.floor()
		if not floor then
			return
		end
		local director = BenchMoment.director(floor, room.origin + Vector3.new(0, room.size.Y, room.size.Z / 2), function()
			local gui = o.gui:FindFirstChild("BenchRestore")
			local root = gui and gui:FindFirstChild("Root")
			return (if root then (root :: GuiObject).AbsolutePosition else Vector2.zero) + GuiService:GetGuiInset()
		end, room.folder:FindFirstChild("prop3d_tip_jar"))
		filmed = director
		session = BenchRestore.start({
			gui = o.gui,
			seconds = o.seconds,
			look = director.look,
			home = director.home,
			soften = function(px: number)
				scenes = px
				focus()
			end,
			hold = true,
			stay = true,
			-- The room's own bench is there under the picture, which then fades off it.
			arrived = function(): boolean
				room.seat()
				return true
			end,
			onDone = function(_skipped: boolean)
				finished = true
			end,
		})
		-- The room puts its camera back every frame; the scene's view goes over it.
		filming = true
		RunService:BindToRenderStep(CAMERA, Enum.RenderPriority.Camera.Value + 3, director.apply)
		task.wait(math.max(0, BenchMoment.T.least - (os.clock() - down)))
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
			warn("[BenchMoment] " .. tostring(err))
		end
		if filming then
			RunService:UnbindFromRenderStep(CAMERA)
		end
		if filmed then
			filmed.look(0)
		end
		-- The room's own bench stands there before the scene's goes.
		pcall(room.seat)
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
	end)
end

return BenchMoment
