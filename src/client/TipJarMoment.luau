-- From buying the tip jar to owning it (Lawson, 28 Dec 2026: "the tip jar starts as a black
-- silhouette, then bursts into view in a really legendary animation"). What links the shop to the
-- moment and back, and the one swipe that starts it. The purchase is already saved when this
-- begins, so nothing here can lose or grant anything: however it ends (watched, skipped, a fault,
-- missing pictures) the jar stands on the counter and the player gets the shop back at its page.
--
-- In order: the shop plays its own thanks under a cover that takes every press; a warm wash takes
-- the shop away and thins to the Order room, where something black drops onto the counter and
-- rattles; one swipe with the sponge, whichever way, takes the grime off (a tap or a key does it
-- too, and it cannot be done wrong); then the reveal (TipJarReveal). The numbers are TipJarPlan's.
--
-- Supplied art: rst_emblem_sponge, rst_bubble and ui_tutorial_hand (Astra); the jar's pictures are
-- the game's own model (see TipJarReveal). The words are live lettering and a proposal.

local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Art = require(ReplicatedStorage.Shared.Art)
local Motion = require(script.Parent.Motion)
local MotionPlan = require(script.Parent.MotionPlan)
local RestorePlan = require(script.Parent.RestorePlan)
local Shine = require(script.Parent.Shine)
local Theme = require(script.Parent.Theme)
local TipJarPlan = require(script.Parent.TipJarPlan)
local TipJarReveal = require(script.Parent.TipJarReveal)
local Ui = require(script.Parent.Ui)
local Widgets = require(script.Parent.Widgets)

local TipJarMoment = {}

local NAME = "TipJarMoment"
TipJarMoment.LINE = "WIPE IT CLEAN!"
-- Screens that stay as they are: this one, and the turn-your-device note.
local KEEP = { [NAME] = true, RestaurantariaLandscapeOnly = true }
local MOST = 6 -- s: pictures not here by then are not waited for
local STAGE = 0.3 -- how soft the room is behind the dark jar
local MIDDLE = Vector2.new(0.5, 0.5)
local PIECE = "tipJar"

export type Options = {
	gui: Instance, -- the PlayerGui
	room: any, -- the Order room (OrderRoom), which need not be on screen yet
	stage: () -> (), -- brings the Order room on screen; called once the shop is covered
	thanks: number?, -- seconds the shop has for its own thanks (TipJarPlan.T.stamp unless given)
	done: () -> (), -- the game's screens are back; always called, once
}

-- Whether it can be played: the jar's pictures and its model are in the place.
function TipJarMoment.available(room: any): boolean
	return room ~= nil and TipJarReveal.available() and room.place(PIECE) ~= nil
end

local function start(o: Options): any
	local T = TipJarPlan.T
	local SWIPE = TipJarPlan.SWIPE
	local P = TipJarPlan.HERO
	local camera = workspace.CurrentCamera
	local reduced = Motion.reduced()
	local room = o.room
	local self: any = { phase = "cover", finished = false }
	local cleanup: { () -> () } = {}

	local gui = Ui.new("ScreenGui", { Name = NAME, ResetOnSpawn = false, DisplayOrder = 70, ClipToDeviceSafeArea = false, SafeAreaCompatibility = Enum.SafeAreaCompatibility.None, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = o.gui })
	table.insert(cleanup, function()
		gui:Destroy()
	end)
	local root = Ui.new("Frame", { Name = "Root", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = gui })
	-- The room's warmth when it goes soft; past the safe area, so no strip is left out.
	local PAST = { Position = UDim2.fromOffset(-200, -200), Size = UDim2.new(1, 400, 1, 400) }
	local warmth = Ui.new("Frame", { Name = "Warmth", BackgroundColor3 = Theme.Light.warmRoom, BackgroundTransparency = 1, BorderSizePixel = 0, Position = PAST.Position, Size = PAST.Size, ZIndex = 1, Parent = root })
	-- Takes every press from the first moment, so nothing meant for the shop gets through.
	local catcher = Ui.new("TextButton", { Name = "Catcher", Text = "", AutoButtonColor = false, Modal = true, BackgroundTransparency = 1, Position = PAST.Position, Size = PAST.Size, ZIndex = 2, Parent = root })
	local behind = Ui.new("Frame", { Name = "Behind", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 3, Parent = root })
	local stage = Ui.new("Frame", { Name = "Stage", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 4, Parent = root })
	local fx = Ui.new("Frame", { Name = "Fx", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 5, Parent = root })
	local words = Ui.new("Frame", { Name = "Words", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 6, Parent = root })
	local wash = Ui.new("Frame", { Name = "Wash", BackgroundColor3 = Theme.Light.warmRoom, BackgroundTransparency = 1, BorderSizePixel = 0, Position = PAST.Position, Size = PAST.Size, ZIndex = 20, Parent = root })
	local scratch = Widgets.scratch(words)
	local loaded = TipJarReveal.warm(words)
	local blur = Instance.new("BlurEffect")
	blur.Name = "TipJarBlur"
	blur.Size = 0
	blur.Parent = Lighting
	table.insert(cleanup, function()
		blur:Destroy()
	end)

	local function cue(name: string, pitch: number?)
		local c = TipJarPlan.CUE[name]
		if c then
			Motion.hook("cue", c.voice, c.pitch * (pitch or 1), c.gain)
		end
	end
	-- A light tick in the hand, on a phone or a gamepad (the counter's own two).
	local buzzes: { [string]: HapticEffect } = {}
	local function buzz(kind: string)
		if UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse then
			return
		end
		pcall(function()
			local effect = buzzes[kind]
			if not effect then
				local curve = {}
				for _, k in RestorePlan.BUZZ[kind] do
					table.insert(curve, FloatCurveKey.new(k[1], k[2], Enum.KeyInterpolationMode.Linear))
				end
				effect = Instance.new("HapticEffect")
				effect.Type = Enum.HapticEffectType.Custom
				effect:SetWaveformKeys(curve)
				effect.Parent = workspace
				buzzes[kind] = effect
			end
			effect:Play()
		end)
	end
	table.insert(cleanup, function()
		for _, effect in buzzes do
			effect:Destroy()
		end
	end)

	local near = 1 -- the camera: 1 at the moment's own view, 0 where the room has it
	local function soft(n: number)
		local k = STAGE + (1 - STAGE) * n
		if self.phase == "home" then
			k, near = n, n
		end
		blur.Size = Theme.Light.blur * k
		warmth.BackgroundTransparency = 1 - (Theme.Light.warmRoomStrength + 0.12) * k
	end
	-- The view lunges in and comes back, on top of the room's own fixed camera.
	local punchAt, punchBy = -math.huge, 0
	local function punch(n: number)
		if not reduced then
			punchAt, punchBy = Motion.now(), n
		end
	end

	-- The room's own jar: there, but not seen until the reveal is over.
	local piece = room.place(PIECE)
	local function world(shown: boolean)
		for _, part in piece.model:GetDescendants() do
			if part:IsA("BasePart") then
				part.LocalTransparencyModifier = if shown then 0 else 1
			end
		end
		if piece.model:IsA("BasePart") then
			piece.model.LocalTransparencyModifier = if shown then 0 else 1
		end
	end
	self.world = world
	world(false)
	-- The moment's own view of the counter (TipJarPlan.lookAt): turned to its middle, and nearer.
	-- The room sets its camera again every frame and its field of view once, so that is given back.
	local eye, wide = camera.CFrame, camera.FieldOfView
	local eyeIn, wideIn = eye, wide
	local function aim()
		camera.CFrame, camera.FieldOfView = eye, wide
		local function seen(x: number, z: number): Vector3
			return camera:WorldToViewportPoint(room.origin + Vector3.new(room.size.X * x, room.size.Y, room.size.Z * z))
		end
		local a, b, view = seen(-0.5, -0.5).X, seen(0.5, -0.5).X, camera.ViewportSize
		local x, y, times = TipJarPlan.lookAt(math.min(a, b), math.max(a, b), seen(0, -0.1).Y, view.X, view.Y)
		eyeIn = CFrame.lookAlong(eye.Position, camera:ViewportPointToRay(x, y).Direction, eye.UpVector)
		wideIn = math.deg(2 * math.atan(math.tan(math.rad(wide) / 2) / times))
		camera.CFrame, camera.FieldOfView = eyeIn, wideIn
	end
	local function onScreen(p: Vector3): Vector2
		local s = camera:WorldToScreenPoint(p)
		return Vector2.new(s.X, s.Y) - root.AbsolutePosition
	end
	local function home(): TipJarReveal.Place
		local half = piece.size / 2
		local foot = onScreen(piece.centre - Vector3.new(0, half.Y, 0))
		local l, r = onScreen(piece.centre + Vector3.new(half.X, 0, 0)), onScreen(piece.centre - Vector3.new(half.X, 0, 0))
		return { foot = foot, side = math.abs(r.X - l.X) / (P.right - P.left) }
	end

	-- ------------------------------------------------------------------ the dark jar on the counter
	local jar: TipJarReveal.Jar = TipJarReveal.jar(stage, 2)
	jar.root.Visible = false
	jar.grime(0, 1)
	jar.dark(1)
	local contact = Ui.new("ImageLabel", { Name = "Contact", BackgroundTransparency = 1, ImageColor3 = Theme.Light.shadow, ImageTransparency = 1, AnchorPoint = MIDDLE, ZIndex = 1, Parent = stage })
	Art.apply(contact, "fx_contact_shadow")
	local at: TipJarReveal.Place = { foot = Vector2.zero, side = 100 }
	local rise, squash, turn, lean = 0, 0, 0, 0
	local rays: Shine.Rays? = nil
	local title: Widgets.Lettering? = nil
	local hint: ImageLabel? = nil
	local sponge = Ui.new("ImageLabel", { Name = "Sponge", BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, AnchorPoint = MIDDLE, Visible = false, ZIndex = 8, Parent = fx })
	Art.apply(sponge, "rst_emblem_sponge")
	local spongeGrow = Motion.scale(sponge)

	-- Where the jar stands and where the words go, for the screen as it is now.
	local function solve()
		aim()
		local view = root.AbsoluteSize
		local line = onScreen(room.origin + Vector3.new(0, room.size.Y, -room.size.Z * 0.1)).Y
		local size = math.clamp(math.round(math.min(view.X * 0.062, view.Y * 0.1)), 24, 96)
		if title then
			title.root:Destroy()
		end
		local made = Widgets.lettering(scratch, TipJarMoment.LINE, size, Theme.Lettering.word, "Title")
		local y = math.max(made.h / 2 + 8 - GuiService:GetGuiInset().Y * 0.5, view.Y * 0.11)
		made.root.Position = UDim2.fromOffset(view.X / 2, y)
		made.root.Rotation = -1.5
		made.root.Parent = words
		title = made
		local side, _ = TipJarPlan.stand(view.X, view.Y, line, y + made.h * 0.62)
		at = { foot = Vector2.new(view.X / 2, line + view.Y * 0.012), side = side }
		contact.Size = UDim2.fromOffset(side * 0.86, side * 0.13)
		sponge.Size = UDim2.fromOffset(side * 0.5, side * 0.5)
		if rays then
			rays.root:Destroy()
		end
		local made2 = Shine.rays(behind, { at = UDim2.fromOffset(at.foot.X, at.foot.Y - side * 0.4), radius = side * 1.5, count = 16, colour = Theme.Light.ray, opacity = 0.62, width = 0.13, z = 1 })
		made2.setLevel(0)
		rays = made2
	end

	local function bounds(): (number, number)
		local l, r = jar.at(P.left, 0.5).X, jar.at(P.right, 0.5).X
		return l, r
	end

	-- ------------------------------------------------------------------ the swipe
	local clean, want, dir = 0, 0, 1
	local pointer: { kind: string, object: InputObject?, from: Vector2, at: Vector2 }? = nil
	local swiping, finishing = false, false
	local shownAt, touched = math.huge, 0
	local card: TipJarReveal.Card? = nil
	local rng = Random.new(9)
	local lastSud = 0

	local function sud(where: Vector2, push: number)
		local px = at.side * rng:NextNumber(0.05, 0.15)
		local bubble = Ui.new("ImageLabel", { Name = "Sud", BackgroundTransparency = 1, AnchorPoint = MIDDLE, ZIndex = 7, Parent = fx })
		Art.apply(bubble, "rst_bubble")
		local x, y = where.X + rng:NextNumber(-0.12, 0.12) * at.side, where.Y + rng:NextNumber(-0.34, 0.34) * at.side
		local dx, dy = push * rng:NextNumber(0.05, 0.3) * at.side, -rng:NextNumber(0.08, 0.4) * at.side
		Motion.run(bubble, rng:NextNumber(0.5, 1), function(q)
			local e = MotionPlan.easeOut(q)
			local s = px * (0.4 + 0.6 * math.min(1, q * 6)) * (if q > 0.92 then 1.3 else 1)
			bubble.Position = UDim2.fromOffset(x + dx * e, y + dy * e)
			bubble.Size = UDim2.fromOffset(s, s)
			bubble.ImageTransparency = math.clamp((q - 0.85) / 0.15, 0, 1)
		end, function()
			bubble:Destroy()
		end)
	end
	-- Grime flicked off ahead of the sponge.
	local function fleck(where: Vector2, push: number)
		local px = at.side * rng:NextNumber(0.014, 0.034)
		local bit = Ui.new("Frame", { Name = "Fleck", BackgroundColor3 = Theme.Light.shadow, BorderSizePixel = 0, AnchorPoint = MIDDLE, Size = UDim2.fromOffset(px * 1.6, px), ZIndex = 6, Parent = fx }, { Ui.round() })
		local x, y = where.X + push * 0.1 * at.side, where.Y + rng:NextNumber(-0.35, 0.35) * at.side
		local vx, vy = push * rng:NextNumber(0.5, 1.6) * at.side, -rng:NextNumber(0.2, 1.3) * at.side
		local life, spin = rng:NextNumber(0.35, 0.6), rng:NextNumber(-500, 500)
		Motion.run(bit, life, function(q)
			local dx, dy = MotionPlan.arc(q * life, vx, vy, at.side * 5)
			bit.Position = UDim2.fromOffset(x + dx, y + dy)
			bit.Rotation = spin * q
			bit.BackgroundTransparency = q ^ 4
		end, function()
			bit:Destroy()
		end)
	end

	local function hideHint()
		if hint then
			hint.Visible = false
		end
	end
	local function begin(where: Vector2)
		if swiping then
			return
		end
		swiping = true
		self.phase = "wipe"
		hideHint()
		cue("wipe")
		buzz("tick")
		sponge.Visible = true
		sponge.Position = UDim2.fromOffset(where.X, where.Y)
		Motion.run(spongeGrow, 0.2, function(p)
			spongeGrow.Scale = MotionPlan.pop(p, 0.5, 1.12)
		end)
		if title then
			local gone = title.root
			local grow = Motion.scale(gone)
			Motion.run(grow, 0.16, function(p)
				grow.Scale = 1 - p * p
			end, function()
				gone.Visible = false
			end)
		end
	end
	-- The rest of the way by itself.
	local function finish(seconds: number)
		if finishing or not swiping then
			return
		end
		finishing = true
		local from = want
		Motion.run(self, seconds, function(p)
			want = from + (1.06 - from) * (if seconds > T.finish then MotionPlan.easeInOut(p) else p)
		end, function()
			want = 1.06
		end)
	end
	local function auto()
		if self.phase ~= "dark" or swiping then
			return
		end
		dir = 1
		local l = bounds()
		begin(Vector2.new(l, jar.at(0.5, 0.55).Y))
		finish(T.auto)
	end

	local function reveal()
		self.phase = "reveal"
		jar.grime(1, dir)
		cue("clean")
		buzz("done")
		Motion.run(spongeGrow, 0.16, function(p)
			spongeGrow.Scale = 1 - p * p
		end, function()
			sponge.Visible = false
		end)
		if self.skipButton then
			self.skipButton.Visible = false
		end
		Motion.run(contact, 0.2, function(p)
			contact.ImageTransparency = 0.35 + 0.65 * p
		end)
		local lit = rays
		if lit then
			Motion.run(lit, 0.45, function(p)
				lit.setLevel(0.6 * (1 - p))
			end)
		end
		lean, turn = 0, 0
		card = TipJarReveal.show({
			parent = root,
			scratch = scratch,
			jar = jar,
			reduced = reduced,
			from = at,
			home = function()
				self.phase = "home"
				return home()
			end,
			world = world,
			soft = soft,
			punch = punch,
			cue = cue,
			buzz = buzz,
			onClose = function()
				self.finished = true
			end,
		})
	end

	-- ------------------------------------------------------------------ input
	local function connect(signal: RBXScriptSignal, f: (...any) -> ())
		local c = signal:Connect(f)
		table.insert(cleanup, function()
			c:Disconnect()
		end)
	end
	local function spot(input: InputObject): Vector2
		return Vector2.new(input.Position.X, input.Position.Y) - root.AbsolutePosition
	end
	connect(catcher.InputBegan, function(input: InputObject)
		local mouse = input.UserInputType == Enum.UserInputType.MouseButton1
		if (mouse or input.UserInputType == Enum.UserInputType.Touch) and self.phase == "dark" and not pointer then
			local where = spot(input)
			pointer = { kind = if mouse then "mouse" else "touch", object = if mouse then nil else input, from = where, at = where }
			touched = Motion.now()
			cue("grab")
			hideHint()
		end
	end)
	connect(UserInputService.InputChanged, function(input: InputObject)
		local p = pointer
		if p and ((p.kind == "mouse" and input.UserInputType == Enum.UserInputType.MouseMovement) or input == p.object) then
			p.at = spot(input)
			local moved = p.at - p.from
			if not swiping and moved.Magnitude >= SWIPE.decide then
				if math.abs(moved.X) < math.abs(moved.Y) * 0.5 then
					-- Up or down: a wipe is a wipe.
					pointer = nil
					auto()
					return
				end
				dir = if moved.X >= 0 then 1 else -1
				begin(p.at)
			end
		end
	end)
	local function letGo()
		if pointer then
			pointer = nil
			if swiping then
				finish(T.finish + 0.2 * math.clamp(1 - want, 0, 1))
			else
				auto()
			end
		end
	end
	connect(UserInputService.InputEnded, function(input: InputObject)
		local p = pointer
		if p and ((p.kind == "mouse" and input.UserInputType == Enum.UserInputType.MouseButton1) or input == p.object) then
			letGo()
		end
	end)
	connect(UserInputService.WindowFocusReleased, letGo)
	connect(UserInputService.InputBegan, function(input: InputObject, typing: boolean)
		if typing then
			return
		end
		local key = input.KeyCode
		if key == Enum.KeyCode.Space or key == Enum.KeyCode.Return or key == Enum.KeyCode.ButtonA then
			if card then
				if not GuiService.SelectedObject then
					card.go()
				end
			else
				auto()
			end
		elseif key == Enum.KeyCode.Escape or key == Enum.KeyCode.ButtonB then
			self.skip()
		end
	end)

	-- Skip: from any point, the same jar on the same counter.
	function self.skip()
		if self.phase ~= "cover" then
			self.finished = true
		end
	end
	local skip = Widgets.button("Skip", self.skip, "secondary")
	skip.frame.AnchorPoint = Vector2.new(1, 1)
	skip.frame.ZIndex = 7
	skip.frame.Visible = false
	skip.frame.Parent = root
	self.skipButton = skip.frame

	-- ------------------------------------------------------------------ every frame
	local last = Motion.now()
	local rattleAt = 0
	local function frame()
		local now = Motion.now()
		local dt = math.clamp(now - last, 0, 0.1)
		last = now
		if self.phase == "cover" then
			return
		end
		-- The room's camera has just been set (OrderRoom binds one step earlier).
		camera.CFrame, camera.FieldOfView = eye:Lerp(eyeIn, near), wide + (wideIn - wide) * near
		local since = now - punchAt
		if since < 0.7 then
			local k = punchBy * MotionPlan.ring(since, 1.7, 5.5) * math.min(1, since * 14)
			camera.CFrame *= CFrame.new(0, 0, -1.5 * k) * CFrame.Angles(0, 0, math.rad(0.7) * k)
		end
		if card then
			card.step(now)
			return
		end
		local t = now - shownAt
		-- It rattles while it waits, as if something in there wants out.
		local shake = 0
		if not swiping and not reduced and t > T.ready + 0.5 then
			local q = (t - T.ready - 0.5) % T.rattle
			if q < rattleAt then
				cue("rattle")
				buzz("tick")
			end
			rattleAt = q
			shake = 3.4 * MotionPlan.ring(q, 9, 7.5)
		end
		if rays and self.phase ~= "reveal" then
			rays.setTurn((now * 9) % 360)
			rays.setLevel(math.clamp((t - T.drop) / 0.5, 0, 1) * (0.8 + 0.2 * math.sin(now * 2.6)) + 0.4 * clean)
			jar.halo(math.clamp((t - T.drop) / 0.5, 0, 1) * (0.86 + 0.14 * math.sin(now * 2.6)))
		end
		if swiping then
			local l, r = bounds()
			local p = pointer
			if p and not finishing then
				local x = math.clamp((p.at.X - l) / (r - l), -0.2, 1.2)
				want = math.clamp(math.max(want, TipJarPlan.cleaned(x, dir)), 0, 1)
				if want >= SWIPE.done then
					finish(T.finish)
				end
				sponge.Position = UDim2.fromOffset(p.at.X, p.at.Y)
			end
			local before = clean
			clean += (want - clean) * (1 - math.exp(-SWIPE.chase * dt))
			jar.grime(clean, dir)
			jar.dark(1 - 0.35 * clean)
			local x = l + (r - l) * (if dir > 0 then clean else 1 - clean)
			local y = if p then p.at.Y else sponge.Position.Y.Offset
			if finishing then
				y += (jar.at(0.5, 0.52).Y - y) * (1 - math.exp(-8 * dt)) + math.sin(now * 26) * at.side * 0.006
				sponge.Position = UDim2.fromOffset(x, y)
			end
			sponge.Rotation = dir * 12 + 7 * math.sin(now * 24)
			lean = dir * SWIPE.lean * math.sin(math.pi * math.clamp(clean, 0, 1))
			-- A line of light where the glass comes clean, suds behind it and grime ahead.
			jar.light(TipJarPlan.lightAt(clean, dir), if reduced then 0 else 0.75 * math.min(1, clean * 6, (1.02 - clean) * 6))
			if not reduced and clean > before and now - lastSud > 0.022 then
				lastSud = now
				sud(Vector2.new(x, jar.at(0.5, 0.55).Y), -dir)
				if rng:NextNumber() < 0.7 then
					fleck(Vector2.new(x, jar.at(0.5, 0.55).Y), dir)
				end
			end
			if clean >= 0.995 then
				jar.light(1, 0)
				reveal()
				return
			end
		else
			-- Idle: a hand shows the swipe.
			local h = hint
			if h then
				local wait = now - math.max(shownAt + T.drop + T.fall, touched)
				local q = (wait - T.hint) / T.hintEvery
				h.Visible = self.phase == "dark" and pointer == nil and q > 0
				if h.Visible then
					local u = q % 1
					local go = MotionPlan.easeInOut(math.clamp((u - 0.12) / 0.55, 0, 1))
					local l, r = bounds()
					h.Position = UDim2.fromOffset(l + (r - l) * (0.12 + 0.76 * go) + at.side * 0.1, at.foot.Y - at.side * 0.36 - math.sin(math.pi * go) * at.side * 0.06)
					h.ImageTransparency = 1 - math.clamp(math.min(u / 0.1, (0.86 - u) / 0.14), 0, 1)
				end
			end
		end
		jar.pose(at.foot - Vector2.new(0, rise), at.side, 1 + squash * 0.8, 1 - squash, turn + shake + lean)
	end

	-- ------------------------------------------------------------------ on and off
	self.loaded = loaded
	function self.close()
		Motion.run(wash, T.close, function(p)
			wash.BackgroundTransparency = 1 - p
		end)
	end
	function self.open()
		eye, wide = camera.CFrame, camera.FieldOfView
		table.insert(cleanup, function()
			camera.CFrame, camera.FieldOfView = eye, wide
		end)
		solve()
		soft(0)
		shownAt = Motion.now()
		last = shownAt
		self.phase = "drop"
		jar.root.Visible = true
		rise = root.AbsoluteSize.Y
		local small = root.AbsoluteSize.Y < 420
		skip.frame.Size = UDim2.fromOffset(if small then 96 else 132, if small then 48 else 56)
		skip.frame.Position = UDim2.new(1, -12, 1, -10)
		skip.frame.Visible = true
		if Art.has("ui_tutorial_hand") then
			local px = at.side * 0.34
			local made = Ui.new("ImageLabel", { Name = "Hint", BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, AnchorPoint = MIDDLE, Size = UDim2.fromOffset(px, px), Visible = false, ZIndex = 9, Parent = fx })
			Art.apply(made, "ui_tutorial_hand")
			hint = made
		end
		contact.Position = UDim2.fromOffset(at.foot.X, at.foot.Y - at.side * 0.015)
		Motion.run(wash, T.open, function(p)
			wash.BackgroundTransparency = p
		end)
		-- It drops onto the counter, black.
		local line = title :: Widgets.Lettering
		local grow = Motion.scale(line.root)
		grow.Scale = 0.001
		if reduced then
			rise = 0
			grow.Scale = 1
			contact.ImageTransparency = 0.35
			self.phase = "dark"
			return
		end
		local fall = {}
		Motion.run(fall, T.drop + T.fall, function(p)
			local q = math.clamp((p * (T.drop + T.fall) - T.drop) / T.fall, 0, 1)
			rise = root.AbsoluteSize.Y * 0.8 * (1 - q * q)
			squash = -0.06 * q
			contact.ImageTransparency = 1 - 0.65 * q ^ 3
		end, function()
			rise = 0
			cue("drop")
			buzz("done")
			punch(0.3)
			self.phase = "dark"
			local from = Motion.now()
			Motion.run(fall, 0.8, function(p)
				if swiping then
					squash, turn = squash * 0.8, turn * 0.8
					return
				end
				squash = 0.15 * MotionPlan.ring(Motion.now() - from, 3.4, 7) * (1 - p)
				turn = 3 * MotionPlan.ring(Motion.now() - from + 0.07, 3.1, 6) * (1 - p)
			end, function()
				squash, turn = 0, 0
			end)
			Motion.run(grow, 0.5, function(_p)
				if not swiping then
					grow.Scale = MotionPlan.sprung(Motion.now() - from, MotionPlan.SPRING.pop)
				end
			end, function()
				if not swiping then
					grow.Scale = 1
				end
			end)
		end)
		table.insert(cleanup, function()
			Motion.stop(fall)
			Motion.stop(grow)
		end)
	end
	-- A new size while the dark jar waits: everything is put in its place again.
	connect(root:GetPropertyChangedSignal("AbsoluteSize"), function()
		if self.phase == "dark" and not swiping then
			solve()
			contact.Position = UDim2.fromOffset(at.foot.X, at.foot.Y - at.side * 0.015)
		end
	end)

	RunService:BindToRenderStep(NAME, Enum.RenderPriority.Camera.Value + 2, function()
		local ok, err = pcall(frame)
		if not ok then
			-- A fault in the show must never trap the player.
			warn("[TipJarMoment] " .. tostring(err))
			self.fault = tostring(err)
			self.finished = true
		end
	end)
	table.insert(cleanup, function()
		RunService:UnbindFromRenderStep(NAME)
	end)

	function self.destroy()
		if card then
			card.destroy()
			card = nil
		end
		Motion.stop(self)
		Motion.stop(wash)
		Motion.stop(contact)
		Motion.stop(spongeGrow)
		for _, f in cleanup do
			f()
		end
		table.clear(cleanup)
	end
	return self
end

function TipJarMoment.play(o: Options)
	local hidden: { Instance } = {}
	local session: any = nil
	-- The shop, the summary and the blur behind them wait out of sight, and only what was hidden
	-- here is shown again.
	local function hide()
		for _, g in o.gui:GetChildren() do
			if g:IsA("ScreenGui") and g.Enabled and not KEEP[g.Name] then
				g.Enabled = false
				table.insert(hidden, g)
			end
		end
		for _, e in Lighting:GetChildren() do
			if e:IsA("BlurEffect") and e.Enabled and e.Name ~= "TipJarBlur" then
				e.Enabled = false
				table.insert(hidden, e)
			end
		end
	end
	local function scene()
		session = start(o)
		TipJarMoment.session = session
		task.wait(o.thanks or TipJarPlan.T.stamp)
		local waited = os.clock()
		while not session.loaded() and os.clock() - waited < MOST do
			task.wait()
		end
		session.close()
		task.wait(TipJarPlan.T.close)
		o.stage()
		hide()
		task.wait()
		session.open()
		while not session.finished do
			task.wait()
		end
	end
	task.spawn(function()
		local ok, err = pcall(scene)
		if not ok then
			warn("[TipJarMoment] " .. tostring(err))
		end
		if session then
			-- The room's own jar is there, whatever happened.
			pcall(session.world, true)
			pcall(session.destroy)
		end
		TipJarMoment.session = nil
		for _, thing in hidden do
			if thing.Parent then
				(thing :: any).Enabled = true
			end
		end
		o.done()
	end)
end

-- The moment on screen now, for the checks in Studio.
TipJarMoment.session = nil :: any

return TipJarMoment
