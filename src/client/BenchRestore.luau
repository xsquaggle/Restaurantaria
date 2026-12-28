--!strict
-- Restoring the bench by hand (Lawson, 28 Dec 2026): it lies in five loose pieces, dirty and under
-- leaves. The player pushes the leaves off with a hand brush: they heap up in front of it, tumble
-- off the end of the board and lie on the floor, and clean wood shows where the brush went. Then
-- the pieces and six rivets click together by themselves, quicker and quicker, and the finished
-- bench drops to the floor: from that moment on the celebration has the clock (BenchReveal).
-- Everything can be skipped, and holding one button does the brushing.
--
-- The caller owns the room: `look` moves its camera, `soften` puts it out of focus, `home` says
-- where the bench will stand. Nothing here touches ownership or saving.
--
-- Art: BenchBody (the approved model, rendered); awn_leaves and ar66_fx_dust (Astra); bnc_brush
-- (asked of Astra). The numbers live in BenchPlan, the look in Theme, the feel in MotionPlan.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Art = require(ReplicatedStorage.Shared.Art)
local BenchBody = require(script.Parent.BenchBody)
local BenchPlan = require(script.Parent.BenchPlan)
local BenchReveal = require(script.Parent.BenchReveal)
local Motion = require(script.Parent.Motion)
local MotionPlan = require(script.Parent.MotionPlan)
local RestoreParty = require(script.Parent.RestoreParty)
local RestorePlan = require(script.Parent.RestorePlan)
local Shine = require(script.Parent.Shine)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)
local Widgets = require(script.Parent.Widgets)

local BenchRestore = {}

local T = BenchPlan.T
local B = BenchPlan.BUILD
local P = BenchPlan.PICTURE
local S = BenchPlan.SWEEP
local MIDDLE = Vector2.new(0.5, 0.5)
local WHITE = Theme.Colour.white
-- A rivet that nobody has polished in years.
local DULL = Theme.Light.shadow:Lerp(Theme.Colour.white, 0.52)
local NONE = { y = 0, squash = 0, tilt = 0 }

BenchRestore.WORDS = { title = "BRUSH IT CLEAN!", hint = "Push the leaves off the ends, or hold the button" }
-- px of blur on the room while the bench is worked on: the pieces stand clear of the painting.
BenchRestore.SOFT = 7
-- How far the camera goes back out while the card is up: the room is behind it, not a wall.
BenchRestore.BACK = 0.8

export type Options = {
	gui: Instance, -- where the restoration's own ScreenGui goes
	seconds: number, -- the benefit the card shows
	look: (e: number) -> (), -- the room's camera: 0 its own view, 1 in to the bench's place
	soften: (blur: number) -> (), -- px of blur on the room
	-- Where the bench stands in the room on screen: middle, feet, width of its picture, and the
	-- line of what stands in front of it.
	home: () -> (number, number, number, number?),
	hold: boolean?, -- make the scene out of sight and wait for show()
	-- The picture has just come to its place: the room can show its own bench there. True when it
	-- does: the picture then fades off it.
	arrived: (() -> boolean?)?,
	onDone: ((skipped: boolean) -> ())?,
	stay: boolean?, -- keep the finished scene up after onDone, until destroy()
}

function BenchRestore.start(o: Options): any
	local self: any = { phase = "enter", done = false, stats = {} }
	local cleanup: { () -> () } = {}
	local reduced = Motion.reduced()
	local now = Motion.now()
	local rng = Random.new(12)
	local earRng = Random.new(5) -- the sounds' own, so what is heard never moves what is seen

	-- ------------------------------------------------------------------ the gui
	local gui = Ui.new("ScreenGui", { Name = "BenchRestore", ResetOnSpawn = false, DisplayOrder = 60, ClipToDeviceSafeArea = false, SafeAreaCompatibility = Enum.SafeAreaCompatibility.None, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = o.gui })
	local root = Ui.new("Frame", { Name = "Root", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = gui })
	-- Everything under the restoration is covered: no press reaches a button below it.
	local catcher = Ui.new("TextButton", { Name = "Catcher", Text = "", AutoButtonColor = false, BackgroundColor3 = Theme.Light.warmRoom, BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(-200, -200), Size = UDim2.new(1, 400, 1, 400), ZIndex = 1, Parent = root })
	local leafLayer = Ui.new("Frame", { Name = "Leaves", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 3, Parent = root })
	local toolLayer = Ui.new("Frame", { Name = "Tool", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 5, Parent = root })
	local fxLayer = Ui.new("Frame", { Name = "Fx", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 4, Parent = root })
	local wordLayer = Ui.new("Frame", { Name = "Words", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 6, Parent = root })
	local scratch = Widgets.scratch(wordLayer)
	-- A picture that is not drawn is not loaded: each rests as a faint dot from the start.
	local warmed = 0
	for _, list in { BenchReveal.PICTURES, BenchBody.PICTURES, RestoreParty.PICTURES } do
		for _, name in list do
			if Art.has(name) then
				warmed += 1
				local dot = Ui.new("ImageLabel", { Name = "Warm", BackgroundTransparency = 1, Position = UDim2.fromOffset(warmed * 3, 2), Size = UDim2.fromOffset(2, 2), ImageTransparency = 0.98, Parent = wordLayer })
				Art.apply(dot, name)
			end
		end
	end

	local function viewSize(): Vector2
		local view = root.AbsoluteSize
		return if view.X > 0 and view.Y > 0 then view else workspace.CurrentCamera.ViewportSize
	end
	local function layoutNow(): BenchPlan.SceneLayout
		local view = viewSize()
		return BenchPlan.sceneLayout(view.X, view.Y, GuiService:GetGuiInset().Y)
	end
	local L = layoutNow()
	local body = BenchBody.new(root, 2)
	body.shadow(0)

	-- The workbench's own units to the screen and back.
	local function toScreen(x: number, y: number): Vector2
		return Vector2.new(L.x + x * L.w, L.top + y * L.w)
	end
	local function toBench(at: Vector2): (number, number)
		return (at.X - L.x) / L.w, (at.Y - L.top) / L.w
	end
	-- A place on the workbench as a place on the finished bench's canvas, where the pieces live.
	local function toCanvas(x: number, y: number): (number, number)
		local at = toScreen(x, y)
		local high = L.benchW * P.aspect
		return (at.X - L.x) / L.benchW + 0.5, (at.Y - BenchPlan.middleOf(L.floor, L.benchW)) / high + 0.5
	end

	-- ------------------------------------------------------------------ sound and touch
	local lastTurn: { [string]: number } = {}
	local function cue(name: string, turn: number?)
		local c = BenchPlan.CUE[name]
		local n = turn or 1
		if c.mixed and c.files then
			-- Any of them but the last one, so a long stroke never beats the same sound twice.
			n = ((lastTurn[name] or 1) - 1 + earRng:NextInteger(1, c.files - 1)) % c.files + 1
			lastTurn[name] = n
		end
		local voice, gain = BenchPlan.voice(name, n)
		Motion.hook("cue", voice, 1, gain)
		if self.heard then
			self.heard(name, n)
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
	local hint = Ui.text({ Name = "Hint", Text = "", FontFace = Theme.Font.bodyBold, TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false, AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.fromOffset(560, 26), ZIndex = 4, Parent = wordLayer })
	Widgets.outline(Theme.Colour.label, 0.14, 20).Parent = hint
	local pips: { { at: UDim2, gui: Frame, edge: UIStroke, grow: UIScale } } = {}
	local said = false
	local function placeWords()
		if title then
			title.root.Position = UDim2.fromOffset(L.x, L.titleY)
		end
		hint.TextSize = if L.compact then Theme.Type.primary else 20
		hint.Position = UDim2.fromOffset(L.x, L.hintY)
		for i, pip in pips do
			pip.at = UDim2.fromOffset(L.x + (i - (#pips + 1) / 2) * L.pipPx * (1 + RestorePlan.PIPS.gap), L.pipY)
			pip.gui.Position = pip.at
			pip.gui.Size = UDim2.fromOffset(L.pipPx, L.pipPx)
		end
	end
	local function say(still: boolean?)
		said = true
		if title then
			title.root:Destroy()
		end
		local made = Widgets.lettering(scratch, BenchRestore.WORDS.title, L.titlePx, Theme.Lettering.word, "Title")
		made.root.Rotation = -1.5
		made.root.Parent = wordLayer
		title = made
		hint.Text = BenchRestore.WORDS.hint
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
		for i = 1, #S.boards do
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
		Shine.ring(nil, wordLayer, { at = pip.at, from = L.pipPx * 0.8, to = L.pipPx * 2.6, life = 0.4, colour = Shine.GOLD, peak = 0.2, z = 4 })
		Shine.twinkle(nil, wordLayer, { at = pip.at, size = L.pipPx * 1.5, colour = WHITE, z = 5, life = 0.6 })
	end
	local function clearWords()
		if title then
			local old = title.root
			title = nil
			Motion.fader(old):out(0.14, function()
				old:Destroy()
			end)
		end
		said = false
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
	local assist = Widgets.button("Hold to brush", function() end, "primary")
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
	type Puff = { gui: ImageLabel, born: number, life: number, x: number, y: number, dx: number, dy: number, px: number, turn: number }
	local puffs: { Puff } = {}
	local spare: { ImageLabel } = {}
	local mostPuffs = if L.compact then 34 else 60
	local function puff(at: Vector2, dx: number, dy: number, px: number, life: number)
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
	local function glint(at: Vector2, px: number, delay: number)
		if not reduced then
			Shine.twinkle(nil, fxLayer, { at = UDim2.fromOffset(at.X, at.Y), size = px, colour = Shine.WARM, halo = Shine.GOLD, z = 6, delay = delay, life = 0.55 })
		end
	end

	-- ------------------------------------------------------------------ the leaves
	local field = BenchPlan.field(L.compact)
	type Shown = { leaf: BenchPlan.Leaf, gui: ImageLabel, under: ImageLabel, born: number, blownAt: number?, bx: number, by: number }
	local shown: { Shown } = {}
	local leafArt = Art.has("awn_leaves")
	for i, l in field.leaves do
		local cell = BenchPlan.LEAVES.cell
		local function one(name: string, z: number): ImageLabel
			local g = Ui.new("ImageLabel", { Name = name, BackgroundTransparency = 1, AnchorPoint = MIDDLE, ImageRectSize = Vector2.new(cell, cell), ImageRectOffset = Vector2.new((l.kind - 1) % BenchPlan.LEAVES.cols * cell, (l.kind - 1) // BenchPlan.LEAVES.cols * cell), ZIndex = z, Visible = false, Parent = leafLayer })
			if leafArt then
				Art.apply(g, "awn_leaves")
			end
			return g
		end
		local under = one("Shade", 1)
		under.ImageColor3 = Theme.Light.shadow
		under.ImageTransparency = 0.72
		shown[i] = { leaf = l, gui = one("Leaf", 2), under = under, born = 0.16 + 0.34 * ((i * 0.6180339) % 1), blownAt = nil, bx = 0, by = 0 }
	end
	-- Boards give under the brush and hop when they are done: a small spring each.
	local dips: { { y: number, v: number, want: number, tilt: number } } = {}
	for i = 1, #S.boards do
		dips[i] = { y = 0, v = 0, want = 0, tilt = 0 }
	end
	local rustleAt, rustleX, rustleY = -10, 0, 0
	local function drawLeaves(at: number, dt: number, since: number)
		for _, s in shown do
			local l = s.leaf
			local g = s.gui
			if l.state == "gone" then
				continue
			end
			local px = l.r * 2 * L.w
			local turn = l.turn
			if s.blownAt then
				-- Thrown off the floor by the bench: up, out, and away on the air.
				local dx, dy, spin, fade = BenchPlan.scattered(l, math.max(0, at - s.blownAt))
				if not dx then
					l.state = "gone"
					g.Visible, s.under.Visible = false, false
					continue
				end
				local p = toScreen(s.bx + dx, s.by + dy)
				g.Position = UDim2.fromOffset(p.X, p.Y)
				g.Rotation = turn + spin
				g.ImageTransparency = fade * fade
				g.Size = UDim2.fromOffset(px * (1 - 0.65 * fade), px * (1 - 0.65 * fade))
				s.under.Visible = false
				continue
			end
			local x, y = l.x, l.y - l.lift
			if l.state == "on" then
				-- It rides its board.
				local d = dips[l.board]
				y += d.y
				if not reduced then
					-- It rocks a little in the air, more when the hint's brush goes by.
					turn += 2.2 * math.sin(at * 1.7 + l.phase)
					local near = 1 - math.sqrt((l.x - rustleX) ^ 2 + (l.y - rustleY) ^ 2) / 0.11
					if near > 0 and at - rustleAt < 0.12 then
						turn += 16 * near * math.sin(at * 34 + l.phase)
						y -= 0.006 * near
					end
				end
			end
			-- They come down on the pieces after the pieces do.
			local q = if reduced then 1 else math.clamp((since - s.born) / 0.42, 0, 1)
			if q <= 0 then
				g.Visible, s.under.Visible = false, false
				continue
			end
			g.Visible = true
			g.ImageTransparency = 0
			local fall = (1 - q) ^ 1.5
			local p = toScreen(x + 0.05 * fall * math.sin(5 * q + l.phase), y - 0.42 * fall)
			g.Position = UDim2.fromOffset(p.X, p.Y)
			g.Size = UDim2.fromOffset(px, px)
			g.Rotation = turn + 150 * fall * math.sin(l.phase)
			local ground = l.state ~= "fall" and q > 0.75
			s.under.Visible = ground
			if ground then
				local off = px * (0.05 + 0.5 * l.lift / math.max(l.r, 0.001) * 0.4)
				s.under.Position = UDim2.fromOffset(p.X + off * 0.4, p.Y + off)
				s.under.Size = g.Size
				s.under.Rotation = g.Rotation
			end
			-- What falls and what rides on the heap is in front.
			g.ZIndex = if l.state == "fall" then 5 elseif l.lift > l.r * 0.4 then 4 elseif l.awake then 3 else 2
		end
	end
	local function scatter()
		local at = Motion.now()
		for _, s in shown do
			local l = s.leaf
			if l.state ~= "gone" and not s.blownAt then
				if reduced then
					l.state = "gone"
					s.gui.Visible, s.under.Visible = false, false
				else
					s.blownAt = at + 0.05 * math.abs(math.sin(l.phase * 3))
					s.bx, s.by = l.x, l.y - l.lift
					s.gui.ZIndex = 5
				end
			end
		end
	end

	-- ------------------------------------------------------------------ the brush
	local brush = Ui.new("Frame", { Name = "Brush", BackgroundTransparency = 1, AnchorPoint = MIDDLE, Visible = false, ZIndex = 2, Parent = toolLayer })
	local brushShade = Ui.new("ImageLabel", { Name = "Shade", BackgroundTransparency = 1, AnchorPoint = MIDDLE, Position = UDim2.fromScale(0.515, 0.545), Size = UDim2.fromScale(1, 1), ImageColor3 = Theme.Light.shadow, ImageTransparency = 0.76, ZIndex = 1, Parent = brush })
	local brushArt = Ui.new("ImageLabel", { Name = "Picture", BackgroundTransparency = 1, AnchorPoint = MIDDLE, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), ZIndex = 2, Parent = brush })
	if Art.has("bnc_brush") then
		Art.apply(brushShade, "bnc_brush")
		Art.apply(brushArt, "bnc_brush")
	end
	local BRUSH_REST = Vector2.new(0.455, 0.015)
	-- Where its bristles are (the workbench's units), where they are wanted, how it leans.
	local tip = Vector2.new(0.70, -0.30)
	local lean, leanV, press01 = 0, 0, 0
	local brushGone: number? = nil
	local function drawBrush(at: number, dt: number, want: Vector2, down: boolean, quick: number)
		local was = tip
		tip = tip:Lerp(want, 1 - math.exp(-quick * dt))
		local vx = (tip.X - was.X) / math.max(dt, 1e-3) * L.w
		-- The bristles drag behind the hand.
		local to = math.clamp(vx * S.brushLean, -S.brushMost, S.brushMost) * (if down then 1 else 0.6)
		leanV += ((to - lean) * 420 - leanV * 26) * dt
		lean += leanV * dt
		press01 += ((if down then 1 else 0) - press01) * math.min(1, dt * 16)
		local p = toScreen(tip.X, tip.Y)
		local px = L.brushPx
		local bob = if down or reduced then 0 else 4 * math.sin(at * 3.1)
		brush.Visible = true
		brush.Size = UDim2.fromOffset(px * (1 + 0.04 * press01), px * (1 - 0.07 * press01))
		-- Its middle is above the bristles; off the wood it hangs a little higher.
		brush.Position = UDim2.fromOffset(p.X, p.Y - px * (0.20 + 0.10 * (1 - press01)) + bob)
		brush.Rotation = lean + (if down then 0 else -8 * (1 - press01))
		if brushGone then
			local q = math.clamp((at - brushGone) / 0.3, 0, 1)
			brush.Position += UDim2.fromOffset(L.w * 0.35 * q * q, -L.w * 0.42 * q * q)
			brush.Rotation += 70 * q
			if q >= 1 then
				brush.Visible = false
			end
		end
	end

	-- ------------------------------------------------------------------ the phases
	local began, phaseAt = now, now
	local lastTouch, hintAt = now, -10
	local swishAt, tumbleAt, puffAt = -10, -10, -10
	local fallen = 0 -- leaves heard landing so far
	local dirtOff = 0
	local held = false
	local along = 0 -- the button's own stroke, in boards
	local struck: { [string]: boolean } = {}
	local reveal: BenchReveal.Card? = nil
	local pointer: { kind: string, object: InputObject?, at: Vector2 }? = nil
	local hover: Vector2? = nil

	local function loosePieces(since: number)
		local scale = L.w / L.benchW
		for i, loose in BenchPlan.LOOSE do
			local piece = body.pieces[loose.name]
			local x, y = loose.x, loose.y
			local tilt = loose.tilt
			for k, name in S.boards do
				if name == loose.name then
					y += dips[k].y
					tilt += dips[k].tilt
				end
			end
			-- They drop in one after another, each with a small bounce.
			local q = if reduced then 1 else math.clamp((since - 0.05 * (i - 1)) / 0.24, 0, 1)
			local s = since - 0.05 * (i - 1) - 0.24
			local up = 0.55 * (1 - q * q) + (if s > 0 and not reduced then 0.018 * math.exp(-9 * s) * math.abs(math.sin(16 * s)) else 0)
			local cx, cy = toCanvas(x, y - up)
			piece.put(cx, cy, loose.size * scale, tilt + 14 * (1 - q) * (if i % 2 == 0 then 1 else -1))
			piece.shadow(0.40 * q * q, 0)
			piece.gui.ZIndex = loose.z + 1
		end
		for i, at in BenchPlan.LOOSE_RIVETS do
			local q = if reduced then 1 else math.clamp((since - 0.20 - 0.03 * i) / 0.22, 0, 1)
			local s = math.max(0, since - 0.42 - 0.03 * i)
			local cx, cy = toCanvas(at[1], at[2] - 0.5 * (1 - q * q) - (if reduced then 0 else 0.03 * math.exp(-8 * s) * math.abs(math.sin(13 * s))))
			body.rivet(i, cx, cy, scale * 1.05, 40 * i, 0)
			body.rivets[i].ImageColor3 = DULL
		end
	end

	local function strike(name: string, i: number)
		cue("clack", i)
		buzz("tick")
		local part = BenchPlan.partOf(name)
		local way = BenchPlan.STRIKE[name]
		-- Where it meets the rest: at its ends, or a frame's foot.
		local spots = if name == "frameL" or name == "frameR" then { { part.x, P.foot } } else { { P.legIn - 0.02, part.y }, { 1 - P.legIn + 0.02, part.y } }
		for _, spot in spots do
			local at = body.at(spot[1], spot[2])
			local side = if spot[1] < 0.5 then -1 else 1
			puff(at, side * L.benchW * 0.06, -8, L.benchW * 0.11, 0.38)
			puff(at, side * L.benchW * 0.02, way.y * -10 - 10, L.benchW * 0.08, 0.32)
			if not reduced then
				Shine.burst(nil, fxLayer, { at = UDim2.fromOffset(at.X, at.Y), count = 4, from = L.benchW * 0.02, to = L.benchW * 0.09, size = math.max(14, L.benchW * 0.05), colours = { Shine.WARM, Shine.GOLD }, halo = Shine.GOLD, z = 6, seed = 60 + i, life = 0.34, angle = if side < 0 then -160 else -20 })
			end
		end
	end
	local function drive(i: number)
		local r = BenchPlan.RIVETS[i]
		cue("rivet", i)
		buzz("tick")
		local at = body.at(r.x, r.y)
		if reduced then
			return
		end
		local px = L.benchW * BenchPlan.RIVET
		Shine.ring(nil, fxLayer, { at = UDim2.fromOffset(at.X, at.Y), from = px * 1.0, to = px * 3.6, life = 0.32, colour = Shine.GOLD, peak = 0.05, z = 6 })
		Shine.twinkle(nil, fxLayer, { at = UDim2.fromOffset(at.X, at.Y), size = px * 3.2, colour = Shine.WARM, halo = Shine.GOLD, z = 7, life = 0.4 })
	end

	-- The room behind the card and on the way home: how far the camera is in, how soft it is, how
	-- much of the scene's own warm light is left (the card brings its own).
	local carded, back, away = 0, 0, 0
	local handed = false -- the room's own bench stands under the picture
	local stoodAt: number? = nil -- when it landed in its place in the room
	local function focus()
		o.look((1 - BenchRestore.BACK * back) * (1 - away))
		o.soften((BenchRestore.SOFT + (Theme.Light.blur - BenchRestore.SOFT) * carded) * (1 - away))
		catcher.BackgroundTransparency = 1 - BenchRestore.WARM * (1 - carded) * (1 - away)
	end

	local enter: (phase: string) -> ()
	function enter(phase: string)
		self.phase = phase
		phaseAt = Motion.now()
		if phase == "sweep" then
			lastTouch = phaseAt
			say()
			showPips()
			assist.frame.Visible = true
			if not reduced then
				Motion.pop(Motion.scale(assist.frame), 0.6, 1.06, 0.3)
			end
		elseif phase == "cheer" then
			pointer = nil
			held = false
			assist.frame.Visible = false
			brushGone = phaseAt
			clearWords()
			-- The last dirt springs off the frames.
			for side = -1, 1, 2 do
				for k = 1, 3 do
					puff(toScreen(side * (0.40 + 0.03 * k), 0.10 + 0.08 * k), side * L.w * 0.05, -L.w * 0.02, L.w * 0.10, 0.42)
				end
				glint(toScreen(side * 0.425, 0.08), L.w * 0.07, 0.12)
				glint(toScreen(side * 0.45, 0.27), L.w * 0.05, 0.22)
			end
		elseif phase == "build" then
			for _, l in field.leaves do
				l.awake = false
			end
			for _, piece in body.pieces do
				piece.dirt(nil)
			end
			cue("lift")
		elseif phase == "open" then
			skipButton.frame.Visible = false
			body.whole(true)
			body.stand(L.x, L.floor, L.benchW * (if reduced then 1 else 1.05), NONE)
			reveal = BenchReveal.show({
				parent = root,
				scratch = scratch,
				body = body,
				seconds = o.seconds,
				reduced = reduced,
				home = o.home,
				soften = function(n)
					carded = n
					back = math.max(back, n)
					focus()
				end,
				leave = function(n)
					away = n
					focus()
				end,
				scatter = scatter,
				puff = puff,
				cue = cue,
				buzz = buzz,
				onClose = function()
					enter("stand")
				end,
			})
		elseif phase == "stand" then
			if reveal then
				reveal.destroy()
				reveal = nil
			end
			body.halo(0)
			body.light(nil, 0)
			stoodAt = now
			body.shadow(BenchPlan.ROOM.shade)
			if o.arrived then
				handed = o.arrived() == true
			end
			local x, foot, w = o.home()
			if not reduced then
				for side = -1, 1, 2 do
					Shine.twinkle(nil, fxLayer, { at = UDim2.fromOffset(x + side * w * 0.42, foot - w * 0.45), size = math.max(18, w * 0.16), colour = Shine.WARM, halo = Shine.GOLD, z = 6, life = 0.6, delay = 0.1 + 0.08 * side })
				end
			end
		elseif phase == "done" then
			self.done = true
			if o.onDone then
				o.onDone(self.skipped == true)
			end
			if not o.stay then
				self.destroy()
			end
		end
	end

	-- ------------------------------------------------------------------ the hand
	local function stroke(from: Vector2, to: Vector2, dt: number)
		if self.phase ~= "sweep" then
			return
		end
		local dirt, pushed = BenchPlan.brush(field, from.X, from.Y, to.X, to.Y, dt)
		dirtOff += dirt
		local far = (to - from).Magnitude
		if far > 0.002 and now - swishAt > 0.26 and (dirt > 0 or pushed > 0) then
			swishAt = now
			cue("brush")
		end
		if dirtOff > 0.55 and now - puffAt > 0.035 then
			dirtOff, puffAt = 0, now
			local at = toScreen(to.X, to.Y)
			local way = if to.X > from.X then 1 else -1
			puff(at + Vector2.new(rng:NextNumber(-0.02, 0.02) * L.w, rng:NextNumber(0, 0.02) * L.w), -way * L.w * rng:NextNumber(0.02, 0.06), -L.w * rng:NextNumber(0.03, 0.07), L.w * rng:NextNumber(0.08, 0.12), 0.45)
		end
		-- The board gives under the hand.
		for _, b in field.boards do
			local u, v = BenchPlan.onBoard(b, to.X, to.Y)
			if not b.done and math.abs(v) < b.deep + 0.03 and math.abs(u) < b.half then
				dips[b.index].want = 0.004
				dips[b.index].tilt += ((u / b.half) * 0.9 - dips[b.index].tilt) * math.min(1, dt * 10)
			end
		end
	end
	local function local1(input: InputObject): Vector2
		local p = Vector2.new(input.Position.X, input.Position.Y) - root.AbsolutePosition
		return Vector2.new(toBench(p))
	end
	local function connect(signal: any, f: (...any) -> ())
		local c = signal:Connect(f)
		table.insert(cleanup, function()
			c:Disconnect()
		end)
	end
	local function press(kind: string, object: InputObject?, at: Vector2)
		if self.phase ~= "sweep" or pointer or held then
			return
		end
		pointer = { kind = kind, object = object, at = at }
		-- The brush is where the finger is at once: a touch never waits for it.
		tip = at
		lastTouch = Motion.now()
		hintAt = -10
		cue("touch")
		stroke(at - Vector2.new(0.001, 0), at, 1 / 60)
	end
	connect(catcher.InputBegan, function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			press("mouse", nil, local1(input))
		elseif input.UserInputType == Enum.UserInputType.Touch then
			press("touch", input, local1(input))
		end
	end)
	connect(UserInputService.InputChanged, function(input: InputObject)
		local mouse = input.UserInputType == Enum.UserInputType.MouseMovement
		if mouse and self.phase == "sweep" then
			hover = local1(input)
		end
		local p = pointer
		if p and ((p.kind == "mouse" and mouse) or (p.kind == "touch" and input == p.object)) then
			p.at = local1(input)
			lastTouch = Motion.now()
		end
	end)
	connect(UserInputService.InputEnded, function(input: InputObject)
		local p = pointer
		if p and ((p.kind == "mouse" and input.UserInputType == Enum.UserInputType.MouseButton1) or (p.kind == "touch" and input == p.object)) then
			pointer = nil
		end
		if input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.Return or input.KeyCode == Enum.KeyCode.ButtonA then
			held = false
		end
	end)
	connect(UserInputService.WindowFocusReleased, function()
		pointer = nil
		held = false
	end)
	-- Keys and a controller: holding brushes.
	connect(UserInputService.InputBegan, function(input: InputObject, typing: boolean)
		if typing then
			return
		end
		local key = input.KeyCode
		if key == Enum.KeyCode.Space or key == Enum.KeyCode.Return or key == Enum.KeyCode.ButtonA then
			lastTouch = Motion.now()
			if self.phase == "sweep" and not pointer then
				held = true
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

	local function boardDone(b: BenchPlan.Board)
		BenchPlan.finish(field, b)
		cue("board", field.count)
		buzz("done")
		lightPip(field.count)
		dips[b.index].v = -0.55
		dips[b.index].tilt = 0
		if reduced then
			return
		end
		local piece = body.pieces[S.boards[b.index]]
		Shine.sheen(nil, piece.gui, { delay = 0.08, life = 0.5, peak = 0.15, inset = Vector2.new(4, 4), corner = UDim.new(0, 12), colour = Shine.WARM, z = 4, angle = 14 })
		for k = 1, 4 do
			local q = (k - 0.5) / 4 * 2 - 1
			glint(toScreen(b.x + q * b.half * 0.9 * math.cos(b.tilt), b.y + q * b.half * math.sin(b.tilt) + (if k % 2 == 0 then -0.3 else 0.3) * b.deep), L.w * 0.055, 0.06 + 0.08 * k)
		end
	end

	-- ------------------------------------------------------------------ every frame
	local waiting = o.hold == true
	local last = now
	local e = 0
	local function relayout()
		L = layoutNow()
		field.floor = (L.floor - L.top) / L.w
		-- The heaps lie clear of the bench and wholly on the screen.
		field.heapAt = math.clamp((viewSize().X / 2 - 14) / L.w - 0.14, 0.50, 0.60)
		buttons()
		if said then
			say(true)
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
		local since = now - began

		if reveal then
			reveal.step(now)
			drawLeaves(now, dt, since)
			air(now)
			return
		end
		if self.phase == "stand" or self.phase == "done" then
			-- In its place: it gives once as it lands, and the room's own bench takes over.
			local t = now - (stoodAt or phaseAt)
			local x, foot, w, front = o.home()
			body.cover(front)
			body.stand(x, foot, w, { y = 0, squash = if reduced then 0 else -0.10 * math.exp(-8 * t) * math.cos(2 * math.pi * 3.4 * t), tilt = 0 })
			if handed then
				body.fade(math.clamp((t - T.hand) / T.handFor, 0, 1))
			end
			air(now)
			if self.phase == "stand" and t >= T.stand then
				enter("done")
			end
			return
		end

		-- The camera goes in and the room goes soft and warm behind the pieces.
		e = if reduced or self.phase ~= "enter" then 1 else MotionPlan.easeInOut(math.clamp(since / T.enter, 0, 1))
		o.look(e)
		o.soften(BenchRestore.SOFT * e)
		catcher.BackgroundTransparency = 1 - BenchRestore.WARM * e

		if self.phase == "enter" and since >= T.enter + T.look then
			enter("sweep")
		end
		if self.phase == "sweep" then
			local want: Vector2? = nil
			local from = tip
			local down = false
			local quick = 16
			if pointer then
				want, down, quick = pointer.at, true, 70
			elseif held then
				-- From the first board that still needs it.
				if along >= #S.boards or (field.boards[math.floor(along) + 1] and field.boards[math.floor(along) + 1].done and along % 1 < 0.02) then
					along = math.floor(along)
					for i, b in field.boards do
						if not b.done then
							along = i - 1
							break
						end
					end
				end
				along = math.min(#S.boards - 0.0001, along + S.assist * dt)
				local x, y, i = BenchPlan.assistAt(field, along)
				if field.boards[i].done then
					along = i
				end
				want, down, quick = Vector2.new(x, y), true, 40
				lastTouch = now
			else
				along = math.floor(along)
				-- Left alone, the brush shows a stroke by itself over the first board that needs one.
				if now - lastTouch > T.hint and now - hintAt > T.hintEvery and not reduced then
					hintAt = now
				end
				local h = (now - hintAt) / T.hintFor
				if h >= 0 and h <= 1 then
					for i, b in field.boards do
						if not b.done then
							local x, y = BenchPlan.assistAt(field, i - 1 + math.clamp((h - 0.12) / 0.76, 0.0001, 0.9999))
							want, quick = Vector2.new(x, y - 0.012), 22
							rustleAt, rustleX, rustleY = now, tip.X, tip.Y
							break
						end
					end
				else
					want = if hover and UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse then hover else BRUSH_REST
				end
			end
			drawBrush(now, dt, want or BRUSH_REST, down, quick)
			if down then
				stroke(from, tip, dt)
			end
			for _, b in BenchPlan.ready(field) do
				boardDone(b)
			end
			if field.count >= #S.boards then
				enter("cheer")
			end
		elseif self.phase == "enter" then
			drawBrush(now, dt, if since > T.enter * 0.8 then BRUSH_REST else tip, false, 12)
			brush.Visible = since > T.enter * 0.8
		elseif brushGone and brush.Visible then
			drawBrush(now, dt, tip, false, 1)
		end
		for i, d in dips do
			d.v += ((d.want - d.y) * 300 - d.v * 15) * dt
			d.y += d.v * dt
			d.want = 0
			d.tilt *= math.exp(-5 * dt)
			local _ = i
		end
		BenchPlan.leavesOn(field, dt, function(l)
			if now - tumbleAt > 0.07 then
				tumbleAt = now
				fallen += 1
				cue("tumble", if l.kind == BenchPlan.LEAVES.count then 3 else 1 + fallen % 2) -- the acorn has its own
			end
			local at = toScreen(l.x, l.y + l.r * 0.3)
			puff(at, (if l.x < 0 then -1 else 1) * L.w * 0.02, -6, L.w * 0.07, 0.3)
		end)
		BenchPlan.tidy(field, dt)

		if self.phase == "enter" or self.phase == "sweep" or self.phase == "cheer" then
			loosePieces(since)
			for i, name in S.boards do
				body.pieces[name].dirt(field.boards[i].dust)
			end
			body.stand(L.x, L.floor, L.benchW, NONE)
			local frames = 1 - (if self.phase == "cheer" then math.clamp((now - phaseAt) / 0.25, 0, 1) else 0)
			for _, name in { "frameL", "frameR" } do
				body.pieces[name].dirt(if frames > 0 then { frames, frames } else nil)
			end
			if self.phase == "cheer" and now - phaseAt >= T.cheer then
				enter("build")
			end
		elseif self.phase == "build" then
			local t = if reduced then B.drop else now - phaseAt
			local jx, jy, squash = BenchPlan.jolt(t)
			local pose = BenchPlan.gather(t)
			if reduced then
				jx, jy, squash, pose = 0, 0, 0, NONE
			end
			-- The view leans in a little while it comes together.
			local near = 1 + 0.05 * MotionPlan.easeInOut(math.clamp(t / B.drop, 0, 1))
			body.stand(L.x + jx * L.benchW, L.floor, L.benchW * near, { y = pose.y + jy, squash = pose.squash - squash, tilt = pose.tilt })
			body.shadow(0.42 * math.clamp((t - B.parts.frameL) / 0.3, 0, 1))
			local scale = L.w / L.benchW
			for i, part in BenchPlan.PARTS do
				local piece = body.pieces[part.name]
				local loose = BenchPlan.looseOf(part.name)
				local apart = BenchPlan.APART[part.name]
				local at = B.parts[part.name]
				local lift = MotionPlan.sprung(math.max(0, t - 0.03 * (i - 1)), MotionPlan.SPRING.settle)
				if t - 0.03 * (i - 1) > 0.9 then
					lift = 1
				end
				local d = BenchPlan.flight(t, at, B.fly)
				local hover_ = 0.006 * math.sin(t * 9 + i * 1.9) * math.min(1, d)
				local hx, hy = part.x + apart.x * d, part.y + (apart.y + hover_) * d / P.aspect
				local lx, ly = toCanvas(loose.x, loose.y)
				local shiver = BenchPlan.shiver(t - at)
				piece.put(lx + (hx - lx) * lift, ly + (hy - ly) * lift, loose.size * scale + (1 - loose.size * scale) * lift, loose.tilt * (1 - lift) + apart.tilt * d * lift + 1.4 * shiver * (if i % 2 == 0 then 1 else -1), 0.05 * shiver)
				piece.shadow(0.40 * math.clamp(1 - lift * 1.4, 0, 1), 0)
				piece.gui.ZIndex = i + 1
				if t >= at and not struck[part.name] then
					struck[part.name] = true
					if not reduced then
						strike(part.name, i)
					end
				end
			end
			for i, r in BenchPlan.RIVETS do
				local far, size = BenchPlan.rivetAt(t, i)
				-- They shake off their dust and wait beside their holes until their turn.
				local up = t - 0.05 * i
				local lift = if up > 0.9 then 1 else MotionPlan.sprung(math.max(0, up), MotionPlan.SPRING.settle)
				local lx, ly = toCanvas(BenchPlan.LOOSE_RIVETS[i][1], BenchPlan.LOOSE_RIVETS[i][2])
				local wait = BenchPlan.RIVET_WAIT[i]
				local hx = r.x + wait[1] * far
				local hy = r.y + (wait[2] + 0.008 * math.sin(t * 7 + i * 2)) * far / P.aspect
				body.rivet(i, lx + (hx - lx) * lift, ly + (hy - ly) * lift, scale * 1.05 + (size - scale * 1.05) * lift, 40 * i * (1 - lift) + 260 * far * lift, 0)
				body.rivets[i].ImageColor3 = DULL:Lerp(WHITE, math.clamp(lift, 0, 1))
				if t >= B.rivets[i] and not struck["rivet" .. i] then
					struck["rivet" .. i] = true
					if not reduced then
						drive(i)
					end
				end
			end
			if t >= B.drop then
				enter("open")
			end
		end
		drawLeaves(now, dt, since)
		air(now)
	end

	-- ------------------------------------------------------------------ ends
	local destroyed = false
	function self.destroy()
		if destroyed then
			return
		end
		destroyed = true
		RunService:UnbindFromRenderStep("BenchRestore")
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
	-- Skip: over at once, from any point. Nothing about owning the bench depends on it.
	function self.skip()
		if self.done or destroyed then
			return
		end
		if reveal then
			reveal.destroy()
			reveal = nil
		else
			self.skipped = true
			-- The loose pieces are not carried into the room.
			body.root.Visible = false
			leafLayer.Visible, toolLayer.Visible, wordLayer.Visible = false, false, false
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
	-- For the checks and the film: the state of play, and a stroke as a hand would make it.
	self.field = field
	self.layout = function()
		return L
	end
	self.screen = toScreen
	self.reveal = function()
		return reveal
	end

	root.Visible = not waiting
	relayout()
	RunService:BindToRenderStep("BenchRestore", Enum.RenderPriority.Camera.Value + 2, function()
		local ok, err = pcall(frame)
		if not ok then
			-- A fault in the show must never trap the player: it ends, and the room has its bench.
			warn("[BenchRestore] " .. tostring(err))
			self.fault = tostring(err)
			self.skip()
		end
	end)
	self.prepared = true
	return self
end

-- How warm the soft room is behind the loose pieces.
BenchRestore.WARM = 0.20

return BenchRestore
