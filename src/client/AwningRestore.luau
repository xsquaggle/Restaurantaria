--!strict
-- Restoring the awning by hand (Lawson, 28 Dec 2026): it hangs half shut over the window, dusty
-- and heaped with leaves. The player sweeps the leaves off, each flying the way of the swipe with
-- the clean cloth showing where the hand went; then a cord drops down, and pulling it lets the
-- fresh awning fall open. From that moment on the celebration has the clock (AwningReveal).
-- Everything can be skipped, a tap does what a drag does, and holding one button does the sweeping.
--
-- The caller owns the room: `look` moves its camera toward the window and says where the window is
-- on screen, `soften` puts the room out of focus. Nothing here touches ownership or saving.
--
-- Art: AwningCloth (the approved model, rendered); ar66_fx_dust (Astra); awn_leaves (asked of
-- Astra). The numbers live in AwningPlan, the look in Theme, the feel in MotionPlan.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Art = require(ReplicatedStorage.Shared.Art)
local AwningCloth = require(script.Parent.AwningCloth)
local AwningPlan = require(script.Parent.AwningPlan)
local AwningReveal = require(script.Parent.AwningReveal)
local Motion = require(script.Parent.Motion)
local MotionPlan = require(script.Parent.MotionPlan)
local RestorePlan = require(script.Parent.RestorePlan)
local Shine = require(script.Parent.Shine)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)
local Widgets = require(script.Parent.Widgets)

local AwningRestore = {}

local T = AwningPlan.T
local P = AwningPlan.PICTURE
local S = AwningPlan.SWEEP
local CORD = AwningPlan.CORD
local MIDDLE = Vector2.new(0.5, 0.5)

export type Options = {
	gui: Instance, -- where the restoration's own ScreenGui goes
	guests: number, -- the benefit the card shows
	-- Moves the room's camera e (0..1) of the way from the room's own view to the one with the
	-- window at `rest`, and returns where the window is now and the top of the painted wall.
	look: (e: number, rest: AwningPlan.Box) -> (AwningPlan.Box, number),
	soften: (blur: number) -> (), -- px of blur on the room
	hold: boolean?, -- make the scene out of sight and wait for show()
	onDone: ((skipped: boolean) -> ())?,
	stay: boolean?, -- keep the finished scene up after onDone, until destroy()
}

function AwningRestore.start(o: Options): any
	local self: any = { phase = "enter", done = false, stats = {} }
	local cleanup: { () -> () } = {}
	local reduced = Motion.reduced()
	local now = Motion.now()

	-- ------------------------------------------------------------------ the gui
	local gui = Ui.new("ScreenGui", { Name = "AwningRestore", ResetOnSpawn = false, DisplayOrder = 60, ClipToDeviceSafeArea = false, SafeAreaCompatibility = Enum.SafeAreaCompatibility.None, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = o.gui })
	local root = Ui.new("Frame", { Name = "Root", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = gui })
	-- Everything under the restoration is covered: no press reaches a button below it.
	local catcher = Ui.new("TextButton", { Name = "Catcher", Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Position = UDim2.fromOffset(-200, -200), Size = UDim2.new(1, 400, 1, 400), ZIndex = 1, Parent = root })
	-- The painting ends above the window: the wall runs on up behind the words, and a warm band
	-- under the window carries the buttons.
	local wall = Ui.new("Frame", { Name = "Wall", BackgroundColor3 = Theme.Colour.wall, BorderSizePixel = 0, Position = UDim2.fromOffset(-200, -200), Size = UDim2.new(1, 400, 0, 0), ZIndex = 1, Parent = root })
	local fall = Ui.new("Frame", { Name = "WallFade", BackgroundColor3 = Theme.Colour.wall, BorderSizePixel = 0, Size = UDim2.new(1, 400, 0, 0), ZIndex = 1, Parent = root })
	Ui.new("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) }), Parent = fall })
	local floor = Ui.new("Frame", { Name = "Floor", BackgroundColor3 = Theme.Light.warmRoom, BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, -200, 1, 200), Size = UDim2.new(1, 400, 0, 0), ZIndex = 1, Parent = root })
	Ui.new("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.45), NumberSequenceKeypoint.new(1, 0.2) }), Parent = floor })
	local leafLayer = Ui.new("Frame", { Name = "Leaves", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 3, Parent = root })
	local fxLayer = Ui.new("Frame", { Name = "Fx", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 4, Parent = root })
	local wordLayer = Ui.new("Frame", { Name = "Words", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 5, Parent = root })
	local scratch = Widgets.scratch(wordLayer)
	-- A picture that is not drawn is not loaded: each rests as a faint dot from the start.
	for i, name in AwningReveal.PICTURES do
		if Art.has(name) then
			local dot = Ui.new("ImageLabel", { Name = "Warm", BackgroundTransparency = 1, Position = UDim2.fromOffset(i * 3, 2), Size = UDim2.fromOffset(2, 2), ImageTransparency = 0.98, Parent = wordLayer })
			Art.apply(dot, name)
		end
	end

	local function viewSize(): Vector2
		local view = root.AbsoluteSize
		return if view.X > 0 and view.Y > 0 then view else workspace.CurrentCamera.ViewportSize
	end
	local function layoutNow(): AwningPlan.SceneLayout
		local view = viewSize()
		return AwningPlan.sceneLayout(view.X, view.Y, GuiService:GetGuiInset().Y)
	end
	local L = layoutNow()
	local cloth = AwningCloth.new(root, AwningPlan.columns(L.w), 2, true)
	local cord = AwningCloth.cord(cloth.behind)
	cord.show(false)

	-- ------------------------------------------------------------------ sound and touch
	local function cue(name: string, step: number?)
		local c = AwningPlan.CUE[name]
		if c then
			Motion.hook("cue", c.voice, c.pitch * (step or 1), c.gain)
		end
	end
	local buzzes: { [string]: HapticEffect } = {}
	-- A light tick in the hand, on a phone or a gamepad.
	local function buzz(kind: string)
		if UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse then
			return
		end
		local effect = buzzes[kind]
		if not effect then
			local ok, made = pcall(function()
				local keys = {}
				for _, k in RestorePlan.BUZZ[kind] do
					table.insert(keys, FloatCurveKey.new(k[1], k[2], Enum.KeyInterpolationMode.Linear))
				end
				local e = Instance.new("HapticEffect")
				e.Type = Enum.HapticEffectType.Custom
				e:SetWaveformKeys(keys)
				e.Parent = workspace
				return e
			end)
			if not ok or not made then
				return
			end
			effect = made
			buzzes[kind] = made
		end
		pcall(function()
			effect:Play()
		end)
	end

	-- ------------------------------------------------------------------ the words
	local title: Widgets.Lettering? = nil
	local hint = Ui.text({ Name = "Hint", Text = "", FontFace = Theme.Font.bodyBold, TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false, AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.fromOffset(420, 26), ZIndex = 4, Parent = wordLayer })
	local pips: { { at: UDim2, gui: Frame, edge: UIStroke, grow: UIScale } } = {}
	local pipPx = 0
	local said: { text: string, under: string }? = nil
	local function placeWords()
		if title then
			title.root.Position = UDim2.fromOffset(L.x, L.titleY)
		end
		hint.TextSize = if L.compact then Theme.Type.primary else 20
		hint.Position = UDim2.fromOffset(L.x, L.titleY + L.titlePx * 0.68)
		-- One for each stripe, over the bar.
		local view = viewSize()
		pipPx = RestorePlan.pip(view.Y) * (if L.compact then 0.72 else 0.85)
		local y = L.y - (P.h / 2 - P.seenT) * L.k - pipPx * 0.72
		if L.compact then
			y = hint.Position.Y.Offset + 24 + pipPx * 0.45
		end
		for i, pip in pips do
			pip.at = UDim2.fromOffset(L.x + (i - (#pips + 1) / 2) * pipPx * (1 + RestorePlan.PIPS.gap), y)
			pip.gui.Position = pip.at
			pip.gui.Size = UDim2.fromOffset(pipPx, pipPx)
		end
	end
	local function say(text: string, under: string, still: boolean?)
		said = { text = text, under = under }
		if title then
			title.root:Destroy()
		end
		local made = Widgets.lettering(scratch, text, L.titlePx, Theme.Lettering.word, "Title")
		local most = viewSize().X * 0.74
		if made.w > most then
			made.root:Destroy()
			made = Widgets.lettering(scratch, text, math.max(18, math.floor(L.titlePx * most / made.w)), Theme.Lettering.word, "Title")
		end
		made.root.Rotation = -1.5
		made.root.Parent = wordLayer
		title = made
		hint.Text = under
		placeWords()
		local grow = Motion.scale(made.root)
		if reduced or still then
			grow.Scale = 1
			return
		end
		local began = Motion.now()
		Motion.run(grow, 0.45, function(_p)
			grow.Scale = MotionPlan.sprung(Motion.now() - began, MotionPlan.SPRING.pop)
		end, function()
			grow.Scale = 1
		end)
	end
	local function showPips()
		for i = 1, AwningPlan.STRIPES do
			local g = Ui.new("Frame", { Name = "Pip", BackgroundColor3 = Theme.Colour.labelStroke, BackgroundTransparency = 0.6, BorderSizePixel = 0, AnchorPoint = MIDDLE, ZIndex = 4, Parent = wordLayer })
			Ui.round().Parent = g
			local edge = Ui.new("UIStroke", { Color = Theme.Colour.label, Thickness = 2, Transparency = 0.2, Parent = g })
			local grow = Motion.scale(g)
			pips[i] = { at = UDim2.new(), gui = g, edge = edge, grow = grow }
			if not reduced then
				grow.Scale = 0.001
				local began = Motion.now() + i * RestorePlan.PIPS.stagger
				Motion.run(grow, 0.9, function(_p)
					grow.Scale = math.max(0.001, MotionPlan.sprung(Motion.now() - began, MotionPlan.SPRING.pop))
				end, function()
					grow.Scale = 1
				end)
			end
		end
		placeWords()
	end
	local function lightPip(i: number)
		local pip = pips[i]
		if not pip then
			return
		end
		pip.gui.BackgroundColor3 = Shine.GOLD
		pip.gui.BackgroundTransparency = 0
		pip.edge.Color = Theme.Lettering.number.outline
		pip.edge.Transparency = 0
		if reduced then
			return
		end
		local began = Motion.now()
		Motion.run(pip.grow, 0.45, function(_p)
			pip.grow.Scale = MotionPlan.sprung(Motion.now() - began, MotionPlan.SPRING.pop)
		end, function()
			pip.grow.Scale = 1
		end)
		Shine.ring(nil, wordLayer, { at = pip.at, from = pipPx * 0.8, to = pipPx * 2.6, life = 0.4, colour = Shine.GOLD, peak = 0.2, z = 4 })
		Shine.twinkle(nil, wordLayer, { at = pip.at, size = pipPx * 1.5, colour = Theme.Colour.white, z = 5, life = 0.6 })
	end
	local function clearWords()
		if title then
			local old = title.root
			title = nil
			said = nil
			Motion.fader(old):out(0.14, function()
				old:Destroy()
			end)
		end
		hint.Text = ""
		for _, pip in pips do
			Motion.fader(pip.gui):out(0.14, function()
				pip.gui:Destroy()
			end)
		end
		table.clear(pips)
	end

	local skipButton = Widgets.button("Skip", function()
		self.skip()
	end, "secondary")
	skipButton.frame.AnchorPoint = Vector2.new(1, 1)
	skipButton.frame.Parent = wordLayer
	local assist = Widgets.button("Hold to sweep", function() end, "primary")
	assist.frame.AnchorPoint = Vector2.new(0.5, 1)
	assist.frame.Visible = false
	assist.frame.Parent = wordLayer
	local function buttons()
		skipButton.frame.Size = UDim2.fromOffset(if L.compact then 96 else 132, if L.compact then 48 else 56)
		skipButton.frame.Position = UDim2.new(1, -12, 1, -10)
		assist.frame.Size = UDim2.fromOffset(if L.compact then 190 else 250, if L.compact then 48 else 60)
		assist.frame.Position = UDim2.new(0.5, 0, 1, -10)
	end

	-- ------------------------------------------------------------------ dust in the air
	local rng = Random.new(12)
	type Puff = { gui: ImageLabel, born: number, life: number, x: number, y: number, dx: number, dy: number, px: number, turn: number }
	local puffs: { Puff } = {}
	local spare: { ImageLabel } = {}
	local mostPuffs = if L.compact then 34 else 60
	local function puff(at: Vector2, dx: number, dy: number, px: number, life: number, _z: number?)
		if reduced or #puffs >= mostPuffs then
			return
		end
		local g = table.remove(spare)
		if not g then
			g = Ui.new("ImageLabel", { Name = "Puff", BackgroundTransparency = 1, AnchorPoint = MIDDLE, ScaleType = Enum.ScaleType.Fit, ImageColor3 = Theme.Colour.dough, Parent = fxLayer })
			Art.apply(g :: ImageLabel, "ar66_fx_dust")
		end
		local made = g :: ImageLabel
		made.Visible = true
		table.insert(puffs, { gui = made, born = Motion.now(), life = life, x = at.X, y = at.Y, dx = dx, dy = dy, px = px, turn = rng:NextNumber(0, 360) })
	end
	local function air(at: number)
		local i = 1
		while i <= #puffs do
			local b = puffs[i]
			local q = (at - b.born) / b.life
			if q >= 1 then
				b.gui.Visible = false
				table.insert(spare, b.gui)
				puffs[i] = puffs[#puffs]
				puffs[#puffs] = nil
			else
				local e = MotionPlan.easeOut(q)
				local px = b.px * (0.45 + 0.75 * e)
				b.gui.Position = UDim2.fromOffset(b.x + b.dx * e, b.y + b.dy * e - 14 * q * q)
				b.gui.Size = UDim2.fromOffset(px, px)
				b.gui.Rotation = b.turn + 40 * q
				b.gui.ImageTransparency = 0.32 + 0.68 * q ^ 1.4
				i += 1
			end
		end
	end

	-- The hand's own streak through the air: a few soft lengths that thin out behind it.
	type Streak = { gui: Frame, born: number, wide: number }
	local streaks: { Streak } = {}
	local function streak(a: Vector2, b: Vector2, wide: number)
		local d = b - a
		if reduced or d.Magnitude < 3 then
			return
		end
		local mid = (a + b) / 2
		local g = Ui.new("Frame", { Name = "Streak", BackgroundColor3 = Theme.Colour.white, BackgroundTransparency = 0.5, BorderSizePixel = 0, AnchorPoint = MIDDLE, Position = UDim2.fromOffset(mid.X, mid.Y), Size = UDim2.fromOffset(d.Magnitude + wide, wide), Rotation = math.deg(math.atan2(d.Y, d.X)), ZIndex = 2, Parent = fxLayer })
		Ui.round().Parent = g
		table.insert(streaks, { gui = g, born = Motion.now(), wide = wide })
	end
	local function trails(at: number)
		for i = #streaks, 1, -1 do
			local s = streaks[i]
			local q = (at - s.born) / 0.22
			if q >= 1 then
				s.gui:Destroy()
				table.remove(streaks, i)
			else
				s.gui.BackgroundTransparency = 0.5 + 0.5 * q
				s.gui.Size = UDim2.new(0, s.gui.Size.X.Offset, 0, s.wide * (1 - q))
			end
		end
	end

	-- ------------------------------------------------------------------ the leaves
	type Piece = { leaf: AwningPlan.Leaf, gui: ImageLabel, under: ImageLabel, on: boolean, turn: number, rx: number, ry: number, rt: number, born: number, fx: number, fy: number, vx: number, vy: number, spin: number, phase: number, gone: boolean }
	local pieces: { Piece } = {}
	local plan = AwningPlan.leaves(L.compact)
	local field = AwningPlan.field(cloth.n, plan)
	if Art.has("awn_leaves") then
		for i, leaf in plan do
			local under = AwningCloth.leaf(leafLayer, leaf.kind, 10, 1)
			under.ImageColor3 = Theme.Light.shadow
			under.ImageTransparency = 0.68
			table.insert(pieces, { leaf = leaf, gui = AwningCloth.leaf(leafLayer, leaf.kind, 10, 2 + i % 3), under = under, on = true, turn = leaf.turn, rx = 0, ry = 0, rt = 0, born = 0, fx = 0, fy = 0, vx = 0, vy = 0, spin = 0, phase = i * 1.3, gone = false })
		end
	else
		-- No picture of a leaf: the dust alone is swept.
		for s = 1, AwningPlan.STRIPES do
			field.left[s] = 0
		end
	end

	-- Where the cloth gives under the hand, and springs back.
	local dipU, dip, dipV = 0.5, 0, 0
	local pressed = false
	local pull, pullV = 0, 0 -- the cord, as a share of a full pull
	local breeze = 0.12
	local rustleAt = -10
	local function look(at: number): AwningCloth.Look
		local wind = if reduced then 0 else breeze + 0.75 * AwningPlan.gust((at - rustleAt) / 0.7)
		local p = math.clamp(pull, -0.1, 1.3)
		return function(u: number): (number, number, number)
			local function out(x: number): number
				return AwningPlan.hang(x, p) + AwningPlan.wave(at, x, wind) / P.open + dip * AwningPlan.band(x, dipU, 0.13)
			end
			local e = out(u)
			local slope = (out(u + 0.012) - e) * P.open / (0.012 * (P.right - P.left))
			return e, 1 + AwningPlan.wave(at - 0.1, u, wind) / P.valance * 0.8 - 0.5 * dipV * 0.02, AwningPlan.shade(slope * 0.8)
		end
	end

	local function leafAt(piece: Piece): Vector2
		local x = cloth.at(P.left + (P.right - P.left) * piece.leaf.u, 0).X
		local bar = cloth.at(0, P.wall + 20).Y
		return Vector2.new(x, bar + (cloth.hem(piece.leaf.u) - 26 * cloth.k - bar) * piece.leaf.v)
	end
	local function drawLeaves(at: number, dt: number)
		local k = cloth.k
		local ratio = (AwningPlan.LEAVES.w / AwningPlan.LEAVES.cols) / (AwningPlan.LEAVES.h / AwningPlan.LEAVES.rows)
		local rustle = if reduced then 0 else AwningPlan.gust((at - rustleAt) / 0.7)
		for _, piece in pieces do
			if piece.gone then
				continue
			end
			local px = piece.leaf.size * k
			local x, y, turn, clear = 0, 0, 0, 0
			local lift = 0
			if piece.on then
				piece.rx *= 0.002 ^ dt
				piece.ry *= 0.002 ^ dt
				piece.rt *= 0.004 ^ dt
				local rest = leafAt(piece)
				x, y = rest.X + piece.rx, rest.Y + piece.ry
				turn = piece.turn + piece.rt + rustle * 13 * math.sin(at * 21 + piece.phase)
				lift = rustle * 5 * math.abs(math.sin(at * 17 + piece.phase))
				y -= lift
			else
				local s = at - piece.born
				local dx, dy = AwningPlan.drift(s, piece.vx, piece.vy, piece.phase)
				x, y = piece.fx + dx * cloth.w, piece.fy + dy * cloth.w
				turn = piece.turn + piece.spin * (1 - math.exp(-1.7 * s)) + 16 * math.sin(6.5 * s + piece.phase)
				px *= 1 + 0.16 * math.min(1, s * 4)
				lift = 400 * s
				local life = if reduced then 0.25 else 1.25
				clear = math.clamp((s - life + 0.3) / 0.3, 0, 1)
				local view = viewSize()
				if s >= life or x < -px or x > view.X + px or y > view.Y + px then
					piece.gone = true
					piece.gui:Destroy()
					piece.under:Destroy()
					continue
				end
			end
			piece.gui.Position = UDim2.fromOffset(x, y)
			piece.gui.Size = UDim2.fromOffset(px * ratio, px)
			piece.gui.Rotation = turn
			piece.gui.ImageTransparency = clear
			piece.under.Visible = lift < 40
			piece.under.Position = UDim2.fromOffset(x + 5 * k, y + (13 + lift) * k)
			piece.under.Size = piece.gui.Size
			piece.under.Rotation = turn
		end
	end

	-- ------------------------------------------------------------------ phases
	local phaseAt = now
	local lastTouch = now
	local nudgeAt = now
	local began = now
	local held = false
	local along = 0
	local gleams: { { stripe: number, at: number } } = {}
	local reveal: AwningReveal.Card? = nil
	local pointer: { kind: string, object: InputObject?, from: Vector2, at: Vector2, began: number, far: number, moved: number, down: number }? = nil
	local swishAt, leafAtTime, run = 0, 0, 0
	local cordIn = 0 -- when the cord came down
	local turnV, turn = 0, 0 -- its swing, degrees
	local auto: number? = nil
	local back = 0 -- 1 with the card up: the camera stands back from the window (AwningPlan.AWAY)
	local glow = Shine.glowShape(cloth.behind, 100, Theme.Colour.white, 0, "fx_oven_glow")
	glow.set(1, 1)

	local enter: (phase: string) -> ()

	local function reachPx(): number
		return math.max(30, cloth.w * 0.062)
	end
	local function near(a: Vector2, b: Vector2, p: Vector2): number
		local d = b - a
		local n = d:Dot(d)
		local q = if n > 0 then math.clamp((p - a):Dot(d) / n, 0, 1) else 0
		return (a + d * q - p).Magnitude
	end
	-- The hand went from a to b over the awning, `speed` awning widths a second.
	local function sweep(a: Vector2, b: Vector2, speed: number, tap: boolean)
		local reach = reachPx()
		local high = cloth.at(0, P.seenT).Y - reach
		local span = (P.right - P.left) * cloth.k
		local u0, u1 = cloth.along(a.X), cloth.along(b.X)
		local low = cloth.hem(math.clamp(u1, 0, 1)) + reach
		if math.max(a.Y, b.Y) < high or math.min(a.Y, b.Y) > low then
			return
		end
		local at = Motion.now()
		local off = AwningPlan.brush(field, u0, u1, reach / span * (if tap then 0.8 else 1))
		if u1 > -0.05 and u1 < 1.05 then
			dipU = dipU + (math.clamp(u1, 0, 1) - dipU) * 0.6
		end
		local d = b - a
		if off > 0.002 then
			local side = if d.X < 0 then -1 else 1
			for _ = 1, math.clamp(math.floor(off * 90), 1, 4) do
				puff(Vector2.new(b.X + rng:NextNumber(-20, 20), math.clamp(b.Y, high + reach * 1.6, low - reach) + rng:NextNumber(-26, 26)), side * rng:NextNumber(24, 110), rng:NextNumber(-52, 12), rng:NextNumber(0.9, 1.7) * reach, rng:NextNumber(0.4, 0.75))
			end
		end
		for _, piece in pieces do
			if not piece.on then
				continue
			end
			local p = leafAt(piece)
			local px = piece.leaf.size * cloth.k
			local gap = near(a, b, p)
			if gap <= reach * 0.62 + px * 0.34 then
				local jitter = rng:NextNumber(-1, 1)
				piece.on = false
				piece.born, piece.fx, piece.fy = at, p.X + piece.rx, p.Y + piece.ry
				piece.turn += piece.rt
				piece.vx, piece.vy = AwningPlan.launch(d.X, d.Y, speed, jitter)
				if tap then
					-- A tap flicks it up and off to its own side.
					piece.vx = (if piece.leaf.u < 0.5 then -1 else 1) * rng:NextNumber(0.4, 0.9)
					piece.vy = -1.15
				end
				piece.spin = (if piece.vx < 0 then -1 else 1) * rng:NextNumber(200, 460)
				piece.gui.ZIndex = 6
				AwningPlan.gone(field, piece.leaf.stripe)
				dipV -= 0.55
				if at - leafAtTime > 0.045 then
					run = if at - leafAtTime > 0.7 then 0 else run + 1
					leafAtTime = at
					cue("leaf", 1 + 0.06 * math.min(run, 10))
					buzz("tick")
				end
			elseif gap <= reach * S.near + px * 0.4 then
				-- Its neighbours are pushed along.
				local way = if d.Magnitude > 1 then d.Unit else Vector2.new(0, -1)
				piece.rx += way.X * 5
				piece.ry += way.Y * 3
				piece.rt += (if way.X < 0 then -1 else 1) * 7
			end
		end
	end

	local function stripeDone(s: number)
		lightPip(field.count)
		cue("stripe", AwningPlan.SCALE[math.min(field.count, #AwningPlan.SCALE)])
		buzz("done")
		if reduced then
			return
		end
		table.insert(gleams, { stripe = s, at = Motion.now() })
		dipU = (s - 0.5) / AwningPlan.STRIPES
		dipV += 0.9
		for i = 1, 3 do
			local at = cloth.at(P.left + (P.right - P.left) * (s - 1 + 0.2 + 0.3 * (i - 1)) / AwningPlan.STRIPES, P.wall + 70 + 60 * ((i * 2) % 3))
			Shine.twinkle(nil, fxLayer, { at = UDim2.fromOffset(at.X, at.Y), size = math.max(20, 130 * cloth.k), colour = Shine.WARM, halo = Shine.GOLD, z = 6, delay = 0.06 * i, life = 0.55 })
		end
	end

	-- The light on the cloth: a stripe that has just come clean gleams from side to side.
	local function light(at: number)
		for i = #gleams, 1, -1 do
			if at - gleams[i].at > 0.5 then
				table.remove(gleams, i)
			end
		end
		cloth.light(function(u)
			local n = 0
			for _, g in gleams do
				if AwningPlan.stripeOf(u) == g.stripe then
					local q = (at - g.at) / 0.5
					local x = u * AwningPlan.STRIPES - (g.stripe - 1)
					n = math.max(n, 0.7 * AwningPlan.band(x, -0.3 + 1.6 * MotionPlan.easeInOut(q), 0.3))
				end
			end
			return n
		end)
	end

	-- ------------------------------------------------------------------ the cord
	local function cordK(): number
		return math.clamp(cloth.k * 1.45, 0.42, 1)
	end
	local cordTop = Vector2.zero
	local cordLong = 0
	local function full(): number
		return AwningPlan.fullPull(cloth.w)
	end
	local function hangCord(at: number)
		local x = cloth.at(P.left + (P.right - P.left) * CORD.u, 0).X
		local edge, hem = cloth.edge(CORD.u), cloth.hem(CORD.u)
		local s = at - cordIn
		local down = if reduced then 1 else math.max(0, MotionPlan.sprung(s, MotionPlan.SPRING.settle))
		cordTop = Vector2.new(x, edge - 6)
		cordLong = math.max(8, (hem - edge) + (CORD.rest * cloth.k + 14) * down - (1 - math.min(1, down)) * 60 * cloth.k + pull * full() * 0.72)
		cord.set(cordTop.X, cordTop.Y, cordLong, turn, cordK())
	end
	local function knobAt(): Vector2
		local a = math.rad(turn)
		local long = cordLong + AwningPlan.PARTS.knob.h * cordK() * 0.44
		return cordTop + Vector2.new(-math.sin(a) * long, math.cos(a) * long)
	end
	local function letGo()
		pointer = nil
		auto = nil
		enter("open")
	end

	function enter(phase: string)
		self.phase = phase
		phaseAt = Motion.now()
		lastTouch, nudgeAt = phaseAt, phaseAt
		if phase == "sweep" then
			say("SWEEP OFF THE LEAVES!", "Swipe them away, or hold the button")
			showPips()
			assist.frame.Visible = true
			if not reduced then
				Motion.pop(assist.press, 0.6, 1.08, 0.36)
			end
		elseif phase == "cheer" then
			assist.frame.Visible = false
			held = false
			pointer = nil
			cue("cheer")
			gleams = {}
			for s = 1, AwningPlan.STRIPES do
				table.insert(gleams, { stripe = s, at = phaseAt + (s - 1) * 0.05 })
			end
			dipU, dipV = 0.5, 1.1
		elseif phase == "cord" then
			say("PULL THE CORD!", "Drag it down, or just tap it")
			cordIn = phaseAt
			turn, turnV = 16, 0
			cord.show(true)
			cue("cord")
		elseif phase == "open" then
			clearWords()
			skipButton.frame.Visible = false
			glow.set(1, 1)
			local from = math.clamp(pull, 0, 1.1)
			local long = cordLong
			reveal = AwningReveal.show({
				parent = root,
				scratch = scratch,
				cloth = cloth,
				cord = cord,
				cordAt = function(t: number)
					local k = cordK()
					if t > 0.62 then
						cord.show(false)
						return
					end
					local up, swing = AwningPlan.whip(t, from)
					local x = cloth.at(P.left + (P.right - P.left) * CORD.u, 0).X
					cord.set(x, cloth.edge(CORD.u) - 6, math.max(6, long + up * cloth.k * 1.6), swing, k)
					cord.fade(math.clamp((t - 0.42) / 0.2, 0, 1))
				end,
				pull = from,
				guests = o.guests,
				reduced = reduced,
				home = function(): (number, number, number)
					return self.home()
				end,
				soften = function(n: number)
					-- The camera stands back behind the card, and is at the window again to hang it up.
					back = n
					o.soften(AwningRestore.SOFT + (Theme.Light.blur - AwningRestore.SOFT) * n)
				end,
				puff = puff,
				cue = cue,
				buzz = buzz,
				onClose = function()
					if reveal then
						reveal.destroy()
						reveal = nil
					end
					cloth.light(function()
						return 0
					end)
					enter("hang")
				end,
			})
		elseif phase == "hang" then
			if reduced then
				enter("done")
			else
				for i = 1, 3 do
					local at = cloth.at(P.left + (P.right - P.left) * (i - 0.5) / 3, P.wall + 40 + 160 * (i % 2))
					Shine.twinkle(nil, fxLayer, { at = UDim2.fromOffset(at.X, at.Y), size = math.max(20, 210 * cloth.k), colour = Shine.WARM, halo = Shine.GOLD, z = 6, delay = 0.09 * i, life = 0.5 })
				end
			end
		elseif phase == "done" then
			if not self.done then
				self.done = true
				if o.onDone then
					task.spawn(o.onDone, self.skipped == true)
				end
				if not o.stay then
					task.defer(self.destroy)
				end
			end
		end
	end

	-- ------------------------------------------------------------------ the hand
	local function press(kind: string, object: InputObject?, at: Vector2)
		if pointer or (self.phase ~= "sweep" and self.phase ~= "cord") then
			return
		end
		lastTouch = Motion.now()
		if self.phase == "sweep" then
			if held then
				return
			end
			pointer = { kind = kind, object = object, from = at, at = at, began = lastTouch, far = 0, moved = lastTouch, down = 0 }
			pressed = true
			dipU = math.clamp(cloth.along(at.X), 0, 1)
			cue("touch")
			return
		end
		if auto then
			return
		end
		local knob = knobAt()
		local onCord = math.abs(at.X - cordTop.X) < CORD.reach * 1.3 and at.Y > cloth.hem(CORD.u) - 30 and at.Y < knob.Y + CORD.reach * 1.6
		if onCord or (at - knob).Magnitude < CORD.reach * 1.6 then
			pointer = { kind = kind, object = object, from = at, at = at, began = lastTouch, far = 0, moved = lastTouch, down = 0 }
			cue("cord")
			buzz("tick")
		else
			-- Elsewhere: the cord swings, to say where it is.
			turnV += (if at.X < knob.X then 1 else -1) * 160
		end
	end
	local function move(at: Vector2)
		local p = pointer
		if not p then
			return
		end
		local t = Motion.now()
		local dt = math.max(1 / 240, t - p.moved)
		local step = at - p.at
		p.moved = t
		lastTouch = t
		p.far = math.max(p.far, (at - p.from).Magnitude)
		if self.phase == "sweep" then
			local speed = step.Magnitude / dt / cloth.w
			sweep(p.at, at, speed, false)
			streak(p.at, at, math.max(7, reachPx() * 0.34))
			if speed > 0.8 and t - swishAt > 0.22 then
				swishAt = t
				cue("swish", 0.9 + math.min(0.4, speed * 0.1))
			end
			p.at = at
		elseif self.phase == "cord" then
			p.at = at
			local want = AwningPlan.stretch(at.Y - p.from.Y, full()) / full()
			-- A creak each fifth of the way.
			if math.floor(want * 5) > math.floor(p.down * 5) then
				cue("creak", 1 + 0.12 * math.floor(want * 5))
				buzz("tick")
			end
			p.down = want
			if want >= 0.86 then
				pull = want
				letGo()
			end
		end
	end
	local function release(cancelled: boolean)
		local p = pointer
		if not p then
			return
		end
		pointer = nil
		pressed = false
		local tap = not cancelled and p.far < CORD.tapPx and Motion.now() - p.began < CORD.tapTime
		if self.phase == "sweep" then
			if tap then
				sweep(p.at, p.at, 0, true)
			end
		elseif self.phase == "cord" then
			if tap or (not cancelled and p.down >= CORD.keep) then
				auto = Motion.now()
			end
		end
	end

	local function local1(input: InputObject): Vector2
		return Vector2.new(input.Position.X, input.Position.Y) - root.AbsolutePosition
	end
	local function connect(signal: RBXScriptSignal, f: (...any) -> ())
		local c = signal:Connect(f)
		table.insert(cleanup, function()
			c:Disconnect()
		end)
	end
	connect(catcher.InputBegan, function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			press("mouse", nil, local1(input))
		elseif input.UserInputType == Enum.UserInputType.Touch then
			press("touch", input, local1(input))
		end
	end)
	connect(UserInputService.InputChanged, function(input: InputObject)
		local p = pointer
		if not p then
			return
		end
		if (p.kind == "mouse" and input.UserInputType == Enum.UserInputType.MouseMovement) or (p.kind == "touch" and input == p.object) then
			move(local1(input))
		end
	end)
	connect(UserInputService.InputEnded, function(input: InputObject)
		local p = pointer
		if p and ((p.kind == "mouse" and input.UserInputType == Enum.UserInputType.MouseButton1) or (p.kind == "touch" and input == p.object)) then
			release(input.UserInputState == Enum.UserInputState.Cancel)
		end
		if input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.Return or input.KeyCode == Enum.KeyCode.ButtonA then
			held = false
		end
	end)
	connect(UserInputService.WindowFocusReleased, function()
		release(true)
		held = false
	end)
	-- Keys and a controller: holding sweeps, one press pulls the cord.
	connect(UserInputService.InputBegan, function(input: InputObject, typing: boolean)
		if typing then
			return
		end
		local key = input.KeyCode
		if key == Enum.KeyCode.Space or key == Enum.KeyCode.Return or key == Enum.KeyCode.ButtonA then
			lastTouch = Motion.now()
			if self.phase == "sweep" and not pointer then
				held = true
			elseif self.phase == "cord" and not pointer and not auto then
				auto = Motion.now()
			elseif reveal and not GuiService.SelectedObject then
				reveal.go()
			end
		elseif key == Enum.KeyCode.Escape or key == Enum.KeyCode.ButtonB then
			self.skip()
		end
	end)
	connect(assist.hit.InputBegan, function(input: InputObject)
		if (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) and self.phase == "sweep" and not pointer then
			held = true
			lastTouch = Motion.now()
			cue("touch")
		end
	end)
	connect(assist.hit.InputEnded, function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			held = false
		end
	end)

	-- ------------------------------------------------------------------ every frame
	local waiting = o.hold == true
	local last = now
	local e = 0
	local box = { x = 0, y = 0, w = 1, h = 1 } :: AwningPlan.Box
	local assistAt: Vector2? = nil
	function self.home(): (number, number, number)
		return AwningPlan.onWindow(box)
	end
	local function relayout()
		L = layoutNow()
		buttons()
		if said then
			say(said.text, said.under, true)
		end
		placeWords()
	end
	connect(root:GetPropertyChangedSignal("AbsoluteSize"), relayout)

	local function frame()
		now = Motion.now()
		local raw = now - last
		local dt = math.clamp(raw, 0, 0.1)
		last = now
		if waiting then
			return
		end
		self.stats.frames = (self.stats.frames or 0) + 1
		self.stats["dt_" .. self.phase] = math.max(self.stats["dt_" .. self.phase] or 0, raw)

		-- The camera, and the wall over the painting's top edge.
		if self.phase == "enter" then
			e = if reduced then 1 else MotionPlan.easeInOut(math.clamp((now - began) / T.enter, 0, 1))
		else
			e = 1 - AwningPlan.AWAY * back
		end
		local top: number
		box, top = o.look(e, L.window)
		-- (The band starts on the wall: end to end, a hairline of the painting's edge showed.)
		local rim = math.floor(top) + 2
		wall.Size = UDim2.new(1, 400, 0, math.max(0, rim + 200))
		fall.Position = UDim2.fromOffset(-200, rim - 2)
		fall.Size = UDim2.new(1, 400, 0, math.max(0, 70 * cloth.k / 0.42) * e + 2)
		floor.Size = UDim2.new(1, 400, 0, (200 + viewSize().Y * 0.3) * e)
		if not reveal then
			o.soften(AwningRestore.SOFT * e)
		end

		if reveal then
			reveal.step(now)
			air(now)
			trails(now)
			drawLeaves(now, dt)
			return
		end

		local x, y, w = self.home()
		if self.phase == "hang" or self.phase == "done" then
			-- Back over its window: it swings once and hangs in the breeze.
			local t = now - phaseAt
			cloth.place(x, y, w)
			cloth.draw(function(u)
				local n = AwningPlan.wave(now, u, 0.17)
				local swing = if reduced then 0 else 0.09 * math.exp(-5 * t) * math.sin(2 * math.pi * 2.6 * t)
				return 1 + swing + n / P.open, 1 + swing * 1.6 + n / P.valance, 1
			end)
			air(now)
			if self.phase == "hang" and t >= T.hang then
				enter("done")
			end
			return
		end

		if self.phase == "enter" and now - began >= T.enter + T.look then
			enter("sweep")
		elseif self.phase == "sweep" then
			if held then
				if not assistAt then
					-- Begin at the first stripe that still needs it.
					for s = 1, AwningPlan.STRIPES do
						if not field.done[s] then
							along = (s - 1) / AwningPlan.STRIPES
							break
						end
					end
				end
				along += S.assist * dt
				local u, v = AwningPlan.assistAt(along)
				local ax = cloth.at(P.left + (P.right - P.left) * u, 0).X
				local ay = cloth.at(0, P.wall).Y
				local at = Vector2.new(ax, ay + (cloth.hem(u) - ay) * v)
				if assistAt then
					sweep(assistAt, at, 1.2, false)
					streak(assistAt, at, reachPx() * 0.34)
				end
				assistAt = at
				lastTouch = now
				if now - swishAt > 0.34 then
					swishAt = now
					cue("swish")
				end
			else
				assistAt = nil
			end
			for _, s in AwningPlan.finished(field) do
				stripeDone(s)
			end
			AwningPlan.tidy(field, dt)
			if field.count >= AwningPlan.STRIPES then
				local dirty = false
				for _, d in field.dust do
					dirty = dirty or d > 0
				end
				if not dirty then
					enter("cheer")
				end
			end
			-- Left alone, the wind stirs the leaves to show they are loose.
			if not pointer and not held and now - lastTouch > T.hint and now - nudgeAt > 2.6 then
				nudgeAt = now
				rustleAt = now
				cue("gust", 1.2)
			end
		elseif self.phase == "cheer" and now - phaseAt >= T.cheer then
			enter("cord")
		end

		-- The cloth gives under a hand and wobbles when a leaf or the hand leaves it.
		local want = if pressed or held then 0.05 else 0
		dipV += ((want - dip) * 260 - dipV * 13) * dt
		dip = math.clamp(dip + dipV * dt, -0.12, 0.16)
		if self.phase == "cord" then
			if auto then
				local q = math.clamp((now - auto) / T.auto, 0, 1)
				pull += (0.95 - pull) * math.min(1, dt * 18) + 0.3 * dt
				if q >= 1 then
					pull = 0.95
					letGo()
					return
				end
			elseif pointer then
				pull += (pointer.down - pull) * math.min(1, dt * 30)
				pullV = 0
				turnV += (math.clamp((cordTop.X - pointer.at.X) / 5, -20, 20) - turn) * 120 * dt
			else
				-- Now and then it bobs, to be noticed.
				local bob = if reduced or now - lastTouch < 0.9 then 0 else 0.11 * math.max(0, math.sin((now - lastTouch) * 3.4)) ^ 3
				pullV += ((bob - pull) * 240 - pullV * 13) * dt
				pull += pullV * dt
			end
			turnV += (-turn * 62 - turnV * 2.6) * dt
			turn += turnV * dt
		end
		cloth.place(x, y, w)
		cloth.draw(look(now))
		for i = 1, cloth.n do
			cloth.dust(i, field.dust[i])
		end
		light(now)
		if self.phase == "cord" then
			hangCord(now)
			local knob = knobAt()
			local px = AwningPlan.PARTS.knob.h * cordK()
			glow.root.Position = UDim2.fromOffset(knob.X, knob.Y)
			glow.set(px * 2.5 / 100 * (1 + 0.1 * math.sin(now * 5)), if pointer then 0.65 else 0.45 - 0.2 * math.sin(now * 5))
		end
		drawLeaves(now, dt)
		air(now)
		trails(now)
	end

	-- ------------------------------------------------------------------ ends
	local destroyed = false
	function self.destroy()
		if destroyed then
			return
		end
		destroyed = true
		RunService:UnbindFromRenderStep("AwningRestore")
		for _, f in cleanup do
			f()
		end
		if reveal then
			reveal.destroy()
			reveal = nil
		end
		gui:Destroy()
		for _, effect in buzzes do
			effect:Destroy()
		end
	end
	-- Skip: over at once, from any point. Nothing about owning the awning depends on it.
	function self.skip()
		if self.done or destroyed then
			return
		end
		if reveal then
			reveal.destroy()
			reveal = nil
		else
			self.skipped = true
		end
		pointer = nil
		held = false
		enter("done")
	end
	-- Brings a held scene on screen: its clock starts here.
	function self.show()
		if not waiting then
			return
		end
		waiting = false
		root.Visible = true
		relayout()
		began = Motion.now()
		phaseAt, last = began, began
	end
	self.field = field
	self.reveal = function()
		return reveal
	end
	self.knob = knobAt

	root.Visible = not waiting
	relayout()
	RunService:BindToRenderStep("AwningRestore", Enum.RenderPriority.Camera.Value + 2, function()
		local ok, err = pcall(frame)
		if not ok then
			-- A fault in the show must never trap the player: it ends, and the room has its awning.
			warn("[AwningRestore] " .. tostring(err))
			self.fault = tostring(err)
			self.skip()
		end
	end)
	self.prepared = true
	return self
end

-- px of blur on the room while the awning is worked on: it stands clear of the painting.
AwningRestore.SOFT = 5

return AwningRestore
