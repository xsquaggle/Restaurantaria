-- The ending card of the counter restoration (Lawson, 24 Dec 2026, on the first finish: "It is
-- not nearly rewarding enough. Playful, bubbly, dopamine inducing ending vfx card is what I
-- need. I need it even better than seen in then reference"). His reference ends on light rays,
-- a sprung title with two stars, and a plate where "+10% customer patience" counts up beside a
-- meter that fills past its end. This card keeps all of that and stages more around it:
--
--   the card slams in over turning rays while bubbles rise across the whole screen (they pop
--   under a finger, each pop a note higher); three badges land on its top edge one by one; the
--   title pops; a before-and-after of the two real counter models is swept by a sparkling line
--   that then follows a drag; the bonus counts up beside its meter, whose extra part fills in
--   gold and bursts; confetti, a glowing edge, and a button with a glint that keeps coming back.
--
-- Beats and their times are RestorePlan.REVEAL. A tap anywhere but on a bubble jumps to the end
-- of the staging; nothing here is ever required, and the card's button hands on.
--
-- Stand-ins (declared, not supplied art): the three badges (a gold disc with the kit's twinkle,
-- until a star is drawn), the bubbles, the meter and the line's knob are drawn here from the
-- theme's colours; rays, rings, twinkles, the edge glow and confetti are the kit's own (Shine).
-- The before-and-after shows the approved models themselves. Every label is live text.

local UserInputService = game:GetService("UserInputService")

local Motion = require(script.Parent.Motion)
local MotionPlan = require(script.Parent.MotionPlan)
local RestorePlan = require(script.Parent.RestorePlan)
local Shine = require(script.Parent.Shine)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)
local Widgets = require(script.Parent.Widgets)

local RestoreReveal = {}

export type Options = {
	parent: GuiObject, -- a layer that fills the screen
	scratch: TextLabel,
	worn: MeshPart,
	clean: MeshPart,
	percent: number,
	reduced: boolean,
	cue: (name: string, step: number?) -> (),
	buzz: (kind: string) -> (),
	onClose: () -> (),
}
export type Card = { step: (now: number) -> (), skip: () -> (), destroy: () -> () }

-- One of the two counters, seen from the front, in a picture of its own.
local function picture(model: MeshPart, parent: Instance, name: string, size: Vector2): ViewportFrame
	local frame = Ui.new("ViewportFrame", {
		Name = name,
		BackgroundColor3 = Theme.Light.warmRoom,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(size.X, size.Y),
		LightDirection = Vector3.new(0.3, -0.7, 1),
		ZIndex = 1,
		Parent = parent,
	})
	local copy = model:Clone()
	copy.Name = "Shown"
	copy.Anchored = true
	copy.Transparency = 0
	copy.LocalTransparencyModifier = 0
	copy.CFrame = CFrame.new()
	-- Where a picture like this does not draw a surface look, the plain colour picture still shows.
	local look = copy:FindFirstChildOfClass("SurfaceAppearance")
	if look then
		pcall(function()
			copy.TextureContent = look.ColorMapContent
		end)
	end
	copy.Parent = frame
	local fov = 12
	local half = math.tan(math.rad(fov / 2))
	local back = math.max(copy.Size.X / 2 * 1.04 / (half * size.X / size.Y), copy.Size.Y / 2 * 1.12 / half) + copy.Size.Z / 2
	local camera = Instance.new("Camera")
	camera.FieldOfView = fov
	camera.CFrame = CFrame.lookAt(Vector3.new(0, copy.Size.Y * 0.05, -back), Vector3.new(0, copy.Size.Y * 0.02, 0))
	camera.Parent = frame
	frame.CurrentCamera = camera
	return frame
end

function RestoreReveal.show(o: Options): Card
	local T = RestorePlan.REVEAL
	local view = o.parent.AbsoluteSize
	local compact = view.Y < 420
	local W = math.clamp(math.round(view.X * 0.5), 380, 760)
	local u = W / 760
	local k = view.Y / 1080
	local pad = math.max(10, math.round(22 * u))
	local gap = math.max(6, math.round(14 * u))
	local corner = math.max(10, math.round(26 * u))
	local starPx = math.clamp(math.round(76 * u), 30, 80)
	local top = math.round(starPx * 0.42)
	local titleSize = math.clamp(math.round(52 * u), 22, 58)
	local titleH = math.round(titleSize * 1.25)
	local stripH = math.round(W * (if compact then 0.2 else 0.25))
	local numberSize = math.clamp(math.round(60 * u), 28, 64)
	local labelSize = math.max(Theme.Type.primary, math.round(24 * u))
	local meterH = math.max(10, math.round(16 * u))
	local buttonH = math.max(48, math.round(62 * u))
	local inner = W - pad * 2
	local stripY = pad + top + titleH + gap
	local rewardY = stripY + stripH + gap
	local meterY = rewardY + numberSize + math.round(gap * 0.5)
	local buttonY = meterY + meterH + gap
	local H = buttonY + buttonH + pad
	local cy = math.max(H / 2 + starPx * 0.62 + 4, view.Y * 0.47)
	local centre = UDim2.fromOffset(view.X / 2, cy)

	local cleanup: { () -> () } = {}
	local closed = false
	local began = Motion.now()
	local fired = 0
	local settled = false

	local root = Ui.new("Frame", { Name = "Reveal", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 7, Parent = o.parent })
	-- The veil runs past the screen's safe area, so no strip of the room is left undimmed at the top.
	local veil = Ui.new("TextButton", { Name = "Veil", Text = "", AutoButtonColor = false, BackgroundColor3 = Theme.Colour.ink, BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(0, -200), Size = UDim2.new(1, 0, 1, 400), ZIndex = 1, Parent = root })
	local rays = Shine.rays(root, { at = centre, radius = math.max(view.X, view.Y) * 0.62, count = 14, colour = Shine.WARM, opacity = 0.34, z = 2 })
	rays.setLevel(0)
	local bubbleLayer = Ui.new("Frame", { Name = "Bubbles", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 3, Parent = root })
	local holder = Ui.new("Frame", { Name = "Card", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = centre, Size = UDim2.fromOffset(W, H), Visible = false, ZIndex = 5, Parent = root })
	local grow = Motion.scale(holder)
	local glow = Shine.edgeGlow(holder, { colour = Shine.GOLD, opacity = 0.5, layers = 6, step = math.max(2, math.round(4 * u)), z = 1 })
	glow.root.Size = UDim2.fromScale(1, 1)
	glow.setCorner(corner)
	glow.setLevel(0)
	local paper = Ui.new("Frame", { Name = "Paper", BackgroundColor3 = Theme.Colour.paper, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 2, Parent = holder }, {
		Ui.corner(corner),
		Ui.stroke(Theme.Colour.tomato, math.max(2, math.round(5 * u))),
	})

	-- The three badges on the card's top edge.
	local stars: { { gui: Frame, grow: UIScale, px: number, at: UDim2 } } = {}
	for i = 1, 3 do
		local px = if i == 2 then starPx else math.round(starPx * 0.82)
		local at = UDim2.fromOffset(W / 2 + (i - 2) * starPx * 1.12, if i == 2 then -starPx * 0.12 else starPx * 0.06)
		local g = Ui.new("Frame", { Name = "Badge", BackgroundColor3 = Shine.GOLD, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = at, Size = UDim2.fromOffset(px, px), Rotation = (i - 2) * 12, Visible = false, ZIndex = 4, Parent = holder }, {
			Ui.round(),
			Ui.stroke(Theme.Colour.labelStroke, math.max(2, math.round(4 * u))),
		})
		local spark = Shine.twinkleShape(g, math.round(px * 0.8), Theme.Colour.white, 5, nil)
		spark.root.Position = UDim2.fromScale(0.5, 0.5)
		spark.set(1, 0, 0)
		table.insert(stars, { gui = g, grow = Motion.scale(g), px = px, at = at })
	end

	local title = Widgets.lettering(o.scratch, "COUNTER RESTORED!", titleSize, Theme.Lettering.stamp, "Title")
	if title.w > inner then
		title.root:Destroy()
		title = Widgets.lettering(o.scratch, "COUNTER RESTORED!", math.max(16, math.floor(titleSize * inner / title.w)), Theme.Lettering.stamp, "Title")
	end
	title.root.Position = UDim2.fromOffset(W / 2, pad + top + titleH / 2)
	title.root.Visible = false
	title.root.ZIndex = 3
	title.root.Parent = paper
	local titleGrow = Motion.scale(title.root)

	-- Before and after: the worn counter lies over the clean one and is cut away from the left.
	local strip = Ui.new("Frame", { Name = "Strip", BackgroundColor3 = Theme.Colour.ink, BorderSizePixel = 0, ClipsDescendants = true, Position = UDim2.fromOffset(pad, stripY), Size = UDim2.fromOffset(inner, stripH), Visible = false, ZIndex = 3, Parent = paper })
	local stripGrow = Motion.scale(strip)
	local size = Vector2.new(inner, stripH)
	picture(o.clean, strip, "After", size)
	local clip = Ui.new("Frame", { Name = "BeforeClip", BackgroundTransparency = 1, ClipsDescendants = true, Size = UDim2.fromOffset(inner, stripH), ZIndex = 2, Parent = strip })
	local before = picture(o.worn, clip, "Before", size)
	-- A small label in a corner of the picture; the function it gives back sets how much of it shows.
	local function tag(text: string, right: boolean): (number) -> ()
		local label = Ui.text({ Name = text, Text = text, FontFace = Theme.Font.bodyBold, TextSize = Theme.Type.secondary, TextColor3 = Theme.Colour.label, TextXAlignment = if right then Enum.TextXAlignment.Right else Enum.TextXAlignment.Left, AnchorPoint = Vector2.new(if right then 1 else 0, 0), Position = UDim2.new(if right then 1 else 0, if right then -8 else 8, 0, 5), Size = UDim2.fromOffset(120, 18), ZIndex = 3, Parent = strip })
		local edge = Widgets.outline(Theme.Colour.labelStroke, 0.14, Theme.Type.secondary)
		edge.Parent = label
		return function(see: number)
			label.TextTransparency = 1 - see
			edge.Transparency = 1 - see
		end
	end
	local afterTag, beforeTag = tag("AFTER", false), tag("BEFORE", true)
	local knob = math.max(22, math.round(30 * u))
	-- The line and its knob sit over the picture, not inside it, so the knob is whole at either end.
	local over = Ui.new("Frame", { Name = "Over", BackgroundTransparency = 1, Position = UDim2.fromOffset(pad, stripY), Size = UDim2.fromOffset(inner, stripH), Visible = false, ZIndex = 4, Parent = paper })
	local line = Ui.new("Frame", { Name = "Line", BackgroundColor3 = Theme.Colour.white, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(math.max(3, math.round(4 * u)), stripH), ZIndex = 4, Parent = over })
	Ui.new("Frame", { Name = "Knob", BackgroundColor3 = Shine.GOLD, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(knob, knob), ZIndex = 4, Parent = line }, {
		Ui.round(),
		Ui.stroke(Theme.Colour.labelStroke, 2),
	})
	local grab = Ui.new("TextButton", { Name = "Drag", Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 5, Parent = strip })
	local wipe = 0
	local function setWipe(w: number)
		wipe = math.clamp(w, 0, 1)
		local x = math.round(inner * wipe)
		clip.Position = UDim2.fromOffset(x, 0)
		clip.Size = UDim2.fromOffset(inner - x, stripH)
		before.Position = UDim2.fromOffset(-x, 0)
		line.Position = UDim2.fromOffset(x, stripH / 2)
		afterTag(math.clamp((wipe - 0.12) / 0.15, 0, 1))
		beforeTag(math.clamp((0.88 - wipe) / 0.15, 0, 1))
	end
	setWipe(0)

	-- The reward: the bonus counts up beside its label, over a meter whose extra part fills in gold.
	local numberW = math.round(inner * 0.36)
	local number = Ui.text({ Name = "Bonus", Text = "+0%", FontFace = Theme.Font.bodyBold, TextSize = numberSize, TextColor3 = Shine.GOLD, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromOffset(pad + numberW, rewardY + numberSize / 2), Size = UDim2.fromOffset(numberW, numberSize), Visible = false, ZIndex = 3, Parent = paper })
	Widgets.outline(Theme.Colour.labelStroke, 0.1, numberSize).Parent = number
	local numberGrow = Motion.scale(number)
	local label = Ui.text({ Name = "What", Text = "customer patience", FontFace = Theme.Font.bodyBold, TextSize = labelSize, TextColor3 = Theme.Colour.ink, TextXAlignment = Enum.TextXAlignment.Left, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromOffset(pad + numberW + gap, rewardY + numberSize / 2), Size = UDim2.fromOffset(inner - numberW - gap, numberSize), Visible = false, ZIndex = 3, Parent = paper })
	local meterW = math.round(inner * 0.86)
	local baseW = math.round(meterW * 100 / (100 + o.percent))
	local track = Ui.new("Frame", { Name = "Meter", BackgroundColor3 = Theme.Colour.dough, BorderSizePixel = 0, ClipsDescendants = true, Position = UDim2.fromOffset((W - meterW) / 2, meterY), Size = UDim2.fromOffset(meterW, meterH), Visible = false, ZIndex = 3, Parent = paper }, { Ui.round() })
	Ui.new("Frame", { Name = "Was", BackgroundColor3 = Theme.Colour.praise, BorderSizePixel = 0, Size = UDim2.fromOffset(baseW, meterH), ZIndex = 3, Parent = track })
	local extra = Ui.new("Frame", { Name = "More", BackgroundColor3 = Shine.GOLD, BorderSizePixel = 0, Position = UDim2.fromOffset(baseW, 0), Size = UDim2.fromOffset(0, meterH), ZIndex = 3, Parent = track })

	local function close()
		if closed then
			return
		end
		closed = true
		o.onClose()
	end
	local button = Widgets.button("Continue", close, "primary")
	button.frame.AnchorPoint = Vector2.new(0.5, 0)
	button.frame.Position = UDim2.fromOffset(W / 2, buttonY)
	button.frame.Size = UDim2.fromOffset(math.max(170, math.round(300 * u)), buttonH)
	button.frame.Visible = false
	button.frame.ZIndex = 3
	button.frame.Parent = paper
	local buttonGrow = Motion.scale(button.frame)

	-- Bubbles rise across the whole screen, behind the card; a finger pops them.
	type Bubble = { gui: Frame, edge: UIStroke, r: number, lane: number, speed: number, phase: number, born: number, popped: number, x: number, y: number, shown: boolean }
	local bubbles: { Bubble } = {}
	local popRun, popAt = 0, 0
	for i = 1, if o.reduced then 0 elseif compact then 7 else 14 do
		local r = (12 + (i * 7) % 16) * math.max(0.7, u)
		local g = Ui.new("Frame", { Name = "Bubble", BackgroundColor3 = Theme.Colour.white, BackgroundTransparency = 0.8, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(r * 2, r * 2), Visible = false, ZIndex = 3, Parent = bubbleLayer }, { Ui.round() })
		local edge = Ui.new("UIStroke", { Color = Theme.Colour.white, Thickness = 1.5, Transparency = 0.15, Parent = g })
		local glint = Ui.new("Frame", { Name = "Glint", BackgroundColor3 = Theme.Colour.white, BackgroundTransparency = 0.25, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.3, 0.28), Size = UDim2.fromScale(0.24, 0.18), Rotation = -30, ZIndex = 3, Parent = g })
		Ui.round().Parent = glint
		table.insert(bubbles, { gui = g, edge = edge, r = r, lane = (i * 0.618) % 1, speed = (60 + (i * 13) % 50) * math.max(0.5, k), phase = i * 1.7, born = began + T.card + (i % 7) * 0.16, popped = -1, x = 0, y = 0, shown = false })
	end
	local function floatBubbles(now: number)
		for _, b in bubbles do
			local age = now - b.born
			local span = view.Y + b.r * 3
			local lap = math.floor(age * b.speed / span)
			b.shown = age > 0 and lap ~= b.popped
			b.gui.Visible = b.shown
			if b.shown then
				b.x = b.lane * view.X + math.sin(b.phase + now * 1.3) * 14
				b.y = view.Y + b.r - (age * b.speed) % span
				b.gui.Position = UDim2.fromOffset(b.x, b.y)
			end
		end
	end
	local function popBubble(at: Vector2): boolean
		local now = Motion.now()
		for _, b in bubbles do
			if b.shown and (Vector2.new(b.x, b.y) - at).Magnitude <= b.r + RestorePlan.POP.reach + 4 then
				b.popped = math.floor((now - b.born) * b.speed / (view.Y + b.r * 3))
				b.shown = false
				b.gui.Visible = false
				popRun = if now - popAt > RestorePlan.POP.quiet then 1 else popRun + 1
				popAt = now
				o.cue("pop", RestorePlan.popPitch(popRun))
				o.buzz("tick")
				local where = UDim2.fromOffset(b.x, b.y)
				Shine.ring(nil, bubbleLayer, { at = where, from = b.r * 1.2, to = b.r * 3.2, life = 0.28, colour = Theme.Colour.white, peak = 0.3, z = 4 })
				Shine.twinkle(nil, bubbleLayer, { at = where, size = b.r * 1.7, colour = Theme.Colour.white, halo = Shine.MINT, z = 4, life = 0.4 })
				return true
			end
		end
		return false
	end

	-- A spring from `from` times its size to its size: above one it slams in, below one it pops up.
	local function spring(scale: UIScale, from: number, life: number)
		if o.reduced then
			scale.Scale = 1
			return
		end
		local at = Motion.now()
		Motion.run(scale, life, function(_p)
			scale.Scale = from + (1 - from) * MotionPlan.sprung(Motion.now() - at, MotionPlan.SPRING.pop)
		end, function()
			scale.Scale = 1
		end)
	end
	local function sparkle(at: UDim2, reach: number, seed: number, count: number)
		if not o.reduced then
			Shine.burst(nil, holder, { at = at, count = count, from = reach * 0.3, to = reach, size = math.max(14, reach * 0.34), colours = { Theme.Colour.white, Shine.GOLD, Shine.MINT }, z = 6, seed = seed, life = 0.7, stagger = 0.12 })
		end
	end

	local shown = -1
	local function count(n: number)
		if n == shown then
			return
		end
		local first = shown < 0
		shown = n
		number.Text = "+" .. tostring(n) .. "%"
		extra.Size = UDim2.fromOffset(math.round((meterW - baseW) * n / math.max(1, o.percent)), meterH)
		if not first and n > 0 then
			o.cue("count", 1 + 0.5 * n / math.max(1, o.percent))
			if not o.reduced and n < o.percent then
				numberGrow.Scale = 1.12
			end
		end
	end

	-- The beats, in order; each runs once, when its time has come (all at once on a skip).
	local beats: { { at: number, run: () -> () } } = {
		{ at = T.card, run = function()
			holder.Visible = true
			spring(grow, 1.9, 0.55)
			o.cue("card")
			o.buzz("done")
		end },
	}
	for i, star in stars do
		table.insert(beats, { at = T.stars + (i - 1) * T.starGap, run = function()
			star.gui.Visible = true
			spring(star.grow, 2.4, 0.5)
			o.cue("star", ({ 1, 5 / 4, 3 / 2 })[i])
			o.buzz("tick")
			if not o.reduced then
				Shine.ring(nil, holder, { at = star.at, from = star.px * 0.9, to = star.px * 2.6, life = 0.4, colour = Shine.GOLD, peak = 0.15, z = 6 })
			end
			sparkle(star.at, star.px * 1.3, 50 + i, 5)
		end })
	end
	table.insert(beats, { at = T.title, run = function()
		title.root.Visible = true
		spring(titleGrow, 0.2, 0.5)
	end })
	table.insert(beats, { at = T.strip, run = function()
		strip.Visible = true
		over.Visible = true
		spring(stripGrow, 0.6, 0.45)
	end })
	table.insert(beats, { at = T.sweep, run = function()
		o.cue("swish")
	end })
	table.insert(beats, { at = T.reward, run = function()
		number.Visible = true
		label.Visible = true
		track.Visible = true
		spring(numberGrow, 0.2, 0.45)
		count(0)
	end })
	table.insert(beats, { at = T.payoff, run = function()
		count(o.percent)
		spring(numberGrow, 1.5, 0.55)
		o.cue("reward")
		o.buzz("done")
		if o.reduced then
			return
		end
		local tip = UDim2.fromOffset((W - meterW) / 2 + meterW, meterY + meterH / 2)
		Shine.ring(nil, holder, { at = tip, from = meterH * 1.5, to = meterH * 7, life = 0.45, colour = Shine.GOLD, peak = 0.1, z = 6 })
		sparkle(tip, meterH * 5, 61, 7)
		sparkle(UDim2.fromOffset(pad + numberW * 0.6, rewardY + numberSize / 2), numberSize * 1.3, 62, 8)
		Shine.confetti(nil, root, { at = UDim2.fromOffset(view.X / 2, cy - H / 2), width = W * 0.9, count = if compact then 30 else 52, speed = 1040 * k, drag = 3.1, fall = 250 * k, size = math.max(9, 20 * k), life = 2.5, back = 4, front = 6, frontShare = 0.35, seed = 31, room = math.max(0, cy - H / 2 - 8) })
	end })
	table.insert(beats, { at = T.button, run = function()
		button.frame.Visible = true
		spring(buttonGrow, 0.3, 0.45)
	end })

	local dragging: InputObject? = nil
	local dragged = false
	local glintAt = math.huge
	local surge = -math.huge
	local stepLast: number? = nil

	local function step(now: number)
		if closed then
			return
		end
		local t = now - began
		while fired < #beats and t >= beats[fired + 1].at do
			fired += 1
			beats[fired].run()
			if beats[fired].at == T.payoff then
				surge = now
			end
			if beats[fired].at == T.button then
				glintAt = now + 0.6
			end
		end
		settled = fired == #beats
		veil.BackgroundTransparency = 1 - 0.45 * math.clamp(t / 0.3, 0, 1)
		-- The light behind the card rises with it, turns slowly and surges at the payoff.
		local up = if o.reduced then 0 else math.clamp((t - T.card) / 0.5, 0, 1)
		local more = math.max(0, 1 - (now - surge) / 0.7)
		rays.setLevel(up * (1 + 0.8 * more))
		rays.setTurn(now * 7)
		glow.setLevel(up * (0.55 + 0.25 * math.sin(now * 2.4) + 0.8 * more))
		if not o.reduced then
			holder.Position = centre + UDim2.fromOffset(0, math.sin(now * 1.7) * 2.5 * math.max(0.6, u))
			for i, star in stars do
				if star.gui.Visible and not Motion.isRunning(star.grow) then
					star.grow.Scale = 1 + 0.04 * math.sin(now * 3.1 + i * 1.4)
				end
			end
			if not Motion.isRunning(numberGrow) and numberGrow.Scale > 1 then
				numberGrow.Scale = math.max(1, numberGrow.Scale - (now - (stepLast or now)) * 1.2)
			end
		end
		-- The line sweeps across by itself, with a little overshoot, until a finger takes it.
		if not dragged and t >= T.sweep then
			local q = math.clamp((t - T.sweep) / T.sweepFor, 0, 1)
			setWipe(if o.reduced then 1 else MotionPlan.easeInOut(q) + 0.05 * math.sin(math.pi * q) * (1 - q))
		end
		if shown >= 0 and shown < o.percent and t >= T.count then
			count(math.min(o.percent - 1, math.floor(o.percent * MotionPlan.easeOut(math.clamp((t - T.count) / T.countFor, 0, 1)))))
		end
		if now >= glintAt and not o.reduced then
			glintAt = now + T.glint
			Shine.sheen(nil, button.frame, { life = 0.55, z = 7, peak = 0.4, corner = UDim.new(0.5, 0) })
		end
		floatBubbles(now)
		stepLast = now
	end

	local function skip()
		if not settled then
			began = Motion.now() - T.total
		end
	end

	local function connect(signal: RBXScriptSignal, f: (...any) -> ())
		local c = signal:Connect(f)
		table.insert(cleanup, function()
			c:Disconnect()
		end)
	end
	local function pressed(input: InputObject): boolean
		return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
	end
	connect(veil.InputBegan, function(input: InputObject)
		if pressed(input) and not popBubble(Vector2.new(input.Position.X, input.Position.Y) - root.AbsolutePosition) then
			skip()
		end
	end)
	local function follow(input: InputObject)
		dragged = true
		setWipe((input.Position.X - strip.AbsolutePosition.X) / inner)
	end
	connect(grab.InputBegan, function(input: InputObject)
		if pressed(input) and settled then
			dragging = input
			follow(input)
		elseif pressed(input) then
			skip()
		end
	end)
	connect(UserInputService.InputChanged, function(input: InputObject)
		if dragging and (input == dragging or (dragging.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseMovement)) then
			follow(input)
		end
	end)
	connect(UserInputService.InputEnded, function(input: InputObject)
		if dragging and (input == dragging or input.UserInputType == dragging.UserInputType) then
			dragging = nil
		end
	end)

	return {
		step = step,
		skip = skip,
		destroy = function()
			closed = true
			for _, f in cleanup do
				f()
			end
			for _, scale in { grow, titleGrow, stripGrow, numberGrow, buttonGrow } do
				Motion.stop(scale)
			end
			root:Destroy()
		end,
	}
end

return RestoreReveal
