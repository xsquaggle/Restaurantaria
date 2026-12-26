-- The counter restoration's celebration (Lawson, 26 Dec 2026: "THE RESTORED COUNTER IS THE HERO.
-- The player should feel rewarded by seeing what they accomplished before they even read the
-- numerical benefit"). Shift Complete is its design system: the same cream panel, chocolate
-- lettering set letter by letter, gold number, red button, warm blurred room, rays, confetti.
--
-- One clock, from the last scrub (RestorePlan.REVEAL). A shine travels over the counter in the
-- room and leaves it finished behind it: from then on the counter on screen is the hero picture,
-- lying exactly where the room's counter stood, and the room's own is hidden, so there is only
-- ever one. The room softens, the panel springs in behind the counter, the counter lifts to its
-- place across the panel's edges, the emblem and the title land, the counter is set down with a
-- thump and polished, the bonus counts up, and the light goes to Continue. Continue sets the
-- counter back in the room. Continue answers from the moment the panel lands; a tap anywhere
-- else goes straight to the resting frame.
--
-- Art: rst_hero_* is the APPROVED clean counter model rendered in Blender (its own faces and
-- maps; a chocolate contour added), its polish light and its blurred silhouette. rst_emblem_sponge,
-- rst_icon_patience and rst_bubble are Astra's. Until a picture is uploaded the model itself is
-- shown in its place, the other pieces are left out or, for the icon, the game's happy face.

local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Art = require(ReplicatedStorage.Shared.Art)
local Assets = require(ReplicatedStorage.Shared.Assets)
local Motion = require(script.Parent.Motion)
local MotionPlan = require(script.Parent.MotionPlan)
local RestorePlan = require(script.Parent.RestorePlan)
local Shine = require(script.Parent.Shine)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)
local Widgets = require(script.Parent.Widgets)

local RestoreReveal = {}

local TITLE = "COUNTER RESTORED!"
local BENEFIT = "Customer Patience"
local PICTURES = { "rst_hero_counter", "rst_hero_polish", "rst_hero_glow", "rst_emblem_sponge", "rst_icon_patience", "rst_bubble", "ui_panel_summary", "fx_oven_glow", "fx_sparkle", "fx_contact_shadow", "ui_button_primary_idle", "ui_button_primary_pressed" }
local WHITE = Theme.Colour.white
local HALF = UDim2.fromScale(0.5, 0.5)
local MIDDLE = Vector2.new(0.5, 0.5)

-- Where the room's counter is on screen, in the parent's space: the two ends of its top's front
-- edge, and the height of its base.
export type Spot = { left: Vector2, right: Vector2, base: number }
export type Options = {
	parent: GuiObject, -- a layer that fills the screen
	scratch: TextLabel,
	clean: MeshPart,
	percent: number,
	reduced: boolean,
	spot: () -> Spot,
	world: (shown: boolean) -> (), -- shows or hides the room's own counter
	cue: (name: string, step: number?) -> (),
	buzz: (kind: string) -> (),
	onClose: () -> (),
}
export type Card = { step: (now: number) -> (), skip: () -> (), go: () -> (), destroy: () -> (), rested: () -> boolean }

local function kp(t: number, v: number): NumberSequenceKeypoint
	return NumberSequenceKeypoint.new(t, v)
end

local function image(name: string, parent: Instance, z: number, props: { [string]: any }?): ImageLabel
	local made = Ui.new("ImageLabel", { Name = name, BackgroundTransparency = 1, AnchorPoint = MIDDLE, Position = HALF, Size = UDim2.fromScale(1, 1), ZIndex = z, Parent = parent })
	for k, v in props or {} do
		made[k] = v
	end
	Art.apply(made, name)
	return made
end

-- A picture that is not drawn is not loaded, so each is rested as a faint dot from the scene's start.
function RestoreReveal.warm(parent: Instance)
	for i, name in PICTURES do
		if Art.has(name) then
			image(name, parent, 1, { AnchorPoint = Vector2.zero, Position = UDim2.fromOffset(i * 3, 2), Size = UDim2.fromOffset(2, 2), ImageTransparency = 0.98 })
		end
	end
end

-- ---------------------------------------------------------------------------------- the hero

type Hero = {
	root: Frame,
	grow: UIScale,
	wipe: (number) -> (), -- 0 none of it, 1 all of it, from the left
	light: (at: number, strength: number) -> (), -- a band of light at a share of its width
	flash: (number) -> (),
	polish: (number) -> (), -- the polish light at a share of its way across
	halo: (number) -> (),
	fade: (number) -> (), -- 0 all there, 1 gone
	shade: (number) -> (),
}

local EDGE = NumberSequence.new({ kp(0, 0), kp(0.47, 0), kp(0.53, 1), kp(1, 1) })
local BAND = NumberSequence.new({ kp(0, 1), kp(0.4, 1), kp(0.5, 0), kp(0.6, 1), kp(1, 1) })
local GLINT = NumberSequence.new({ kp(0, 1), kp(0.32, 1), kp(0.46, 0.1), kp(0.54, 0), kp(0.68, 1), kp(1, 1) })

local function buildHero(parent: Instance, clean: MeshPart): Hero
	local P = RestorePlan.HERO
	local root = Ui.new("Frame", { Name = "Hero", BackgroundTransparency = 1, AnchorPoint = MIDDLE, ZIndex = 7, Parent = parent })
	local grow = Motion.scale(root)
	local function gradient(host: Instance, sequence: NumberSequence): UIGradient
		return Ui.new("UIGradient", { Rotation = 14, Transparency = sequence, Offset = Vector2.new(-1, 0), Parent = host })
	end
	if not Art.has("rst_hero_counter") then
		-- The model itself, from the picture's own camera.
		local frame = Ui.new("ViewportFrame", { Name = "Model", BackgroundTransparency = 1, AnchorPoint = MIDDLE, Position = HALF, Size = UDim2.fromScale(1, 1), Ambient = Theme.Colour.disabled, LightColor = Theme.Light.flash, LightDirection = Vector3.new(0.5, -0.9, 1), ImageTransparency = 1, ZIndex = 3, Parent = root })
		local copy = clean:Clone()
		copy.Anchored, copy.Transparency, copy.LocalTransparencyModifier, copy.CFrame = true, 0, 0, CFrame.new()
		copy.Parent = frame
		local s = copy.Size.X / P.metres
		local camera = Instance.new("Camera")
		camera.FieldOfView = math.deg(2 * math.atan(math.tan(math.rad(P.fov / 2)) * P.aspect))
		local tilt = math.rad(P.tilt)
		camera.CFrame = CFrame.lookAt(Vector3.new(0, P.lift + math.sin(tilt) * P.back, -math.cos(tilt) * P.back) * s, Vector3.new(0, P.lift * s, 0))
		camera.Parent = frame
		frame.CurrentCamera = camera
		local none = function(_n: number) end
		return {
			root = root,
			grow = grow,
			wipe = function(q)
				frame.ImageTransparency = 1 - math.clamp(q * 1.6 - 0.3, 0, 1)
			end,
			light = function(_at, _strength) end,
			flash = none,
			polish = none,
			halo = none,
			fade = function(n)
				frame.ImageTransparency = n
			end,
			shade = none,
		}
	end
	local soft = UDim2.fromScale(P.glowWide, P.glowTall)
	local shade = image("rst_hero_glow", root, 1, { Name = "Shade", Size = soft, Position = UDim2.fromScale(0.5, 0.5 + P.shadeDrop), ImageColor3 = Theme.Light.shadow, ImageTransparency = 1 })
	local halo = image("rst_hero_glow", root, 2, { Name = "Halo", Size = UDim2.fromScale(P.glowWide * 1.025, P.glowTall * 1.1), ImageColor3 = Theme.Light.gold, ImageTransparency = 1 })
	local base = image("rst_hero_counter", root, 3, { Name = "Counter" })
	local edge = gradient(base, EDGE)
	local polish = image("rst_hero_polish", root, 4, { Name = "Polish", Visible = false })
	local glint = gradient(polish, GLINT)
	local band = image("rst_hero_glow", root, 5, { Name = "Band", Size = UDim2.fromScale(P.glowWide * 0.985, P.glowTall * 0.94), ImageColor3 = Theme.Light.spark, Visible = false })
	local lit = gradient(band, BAND)
	local white = image("rst_hero_glow", root, 6, { Name = "Flash", Size = band.Size, ImageColor3 = Theme.Light.flash, ImageTransparency = 1, Visible = false })
	return {
		root = root,
		grow = grow,
		wipe = function(q)
			edge.Enabled = q < 1
			base.Visible = q > 0
			edge.Offset = Vector2.new(-0.62 + 1.24 * q, 0)
		end,
		light = function(at, strength)
			band.Visible = strength > 0
			band.ImageTransparency = 1 - strength
			lit.Offset = Vector2.new(-0.62 + 1.24 * at, 0)
		end,
		flash = function(n)
			white.Visible = n > 0
			white.ImageTransparency = 1 - n
		end,
		polish = function(q)
			polish.Visible = q > 0 and q < 1
			glint.Offset = Vector2.new(-0.75 + 1.5 * q, 0)
		end,
		fade = function(n)
			base.ImageTransparency = n
		end,
		halo = function(n)
			halo.ImageTransparency = 1 - math.clamp(n, 0, 1)
		end,
		shade = function(n)
			shade.ImageTransparency = 1 - math.clamp(n, 0, 1)
		end,
	}
end

-- ---------------------------------------------------------------------------------- the card

function RestoreReveal.show(o: Options): Card
	local T = RestorePlan.REVEAL
	local M = MotionPlan.T
	local P = RestorePlan.HERO
	local reduced = o.reduced
	local view = o.parent.AbsoluteSize
	local inset = GuiService:GetGuiInset().Y
	local L = RestorePlan.revealLayout(view.X, view.Y, inset)
	local S = L.unit

	local hushed = false -- while a tap jumps to the rest, its beats make no sound of their own
	local function cue(name: string, step: number?)
		if not hushed then
			o.cue(name, step)
		end
	end
	local cleanup: { () -> () } = {}
	local names: { [string]: { string } } = {} -- this card's own keys on the shared clock
	local keys: { [any]: boolean } = {}
	local closed, leaving, rested = false, false, false
	local began = Motion.now()
	local fired = 0

	-- Motion on the house clock, remembered so a tap can bring everything to rest at once.
	local function named(key: any): any
		if type(key) ~= "string" then
			return key
		end
		names[key] = names[key] or { key }
		return names[key]
	end
	local function run(id: any, life: number, f: (number) -> (), done: (() -> ())?)
		local key = named(id)
		keys[key] = true
		Motion.run(key, if reduced then 0 else life, f, function()
			keys[key] = nil
			if done then
				done()
			end
		end)
	end
	local function pop(scale: UIScale, from: number, peak: number, life: number)
		run(scale, life, function(p)
			scale.Scale = MotionPlan.pop(p, from, peak)
		end)
	end

	local root = Ui.new("Frame", { Name = "Reveal", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 7, Parent = o.parent })
	-- The room: warmed, never darkened, and out of focus (Shift Complete's own light). The veil runs
	-- past the safe area, so no strip of the room is left out at the top.
	local veil = Ui.new("TextButton", { Name = "Veil", Text = "", AutoButtonColor = false, BackgroundColor3 = Theme.Light.warmRoom, BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(-200, -200), Size = UDim2.new(1, 400, 1, 400), ZIndex = 1, Parent = root })
	local blur = Instance.new("BlurEffect")
	blur.Name = "CounterBlur"
	blur.Size = 0
	blur.Parent = Lighting
	local function room(n: number)
		blur.Size = Theme.Light.blur * n
		veil.BackgroundTransparency = 1 - (Theme.Light.warmRoomStrength + 0.12) * n
	end

	local heroRest = UDim2.fromOffset(L.x, L.heroY)
	local rays = Shine.rays(root, { at = heroRest, radius = L.cardH * 0.86, count = 16, colour = Theme.Light.ray, opacity = 0.42, width = 0.11, z = 2 })
	rays.setLevel(0)
	local drift = Ui.new("Frame", { Name = "Bubbles", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 3, Parent = root })

	-- The panel, behind the counter.
	local holder = Ui.new("Frame", { Name = "Card", BackgroundTransparency = 1, AnchorPoint = MIDDLE, Position = UDim2.fromOffset(L.x, L.cardY), Size = UDim2.fromOffset(L.cardW, L.cardH), Visible = false, ZIndex = 5, Parent = root })
	local cardGrow = Motion.scale(holder)
	-- The emblem and the headline ride on their own sheet over the counter's gold light, which
	-- would otherwise fog the lettering. It moves with the panel.
	local top = Ui.new("Frame", { Name = "Top", BackgroundTransparency = 1, AnchorPoint = MIDDLE, Position = holder.Position, Size = holder.Size, Visible = false, ZIndex = 8, Parent = root })
	local topGrow = Motion.scale(top)
	local meta = Assets.Meta.panelSummary
	local slice = math.min(L.cardW / meta.width, L.cardH / meta.height)
	local edge = Shine.edgeGlow(holder, { colour = Theme.Light.edge, opacity = 0.62, layers = if L.compact then 8 else 14, step = if L.compact then 2.5 else 4, z = 1 })
	edge.root.Size = UDim2.fromScale(1, 1)
	edge.setCorner(45 * slice)
	edge.setLevel(0)
	local paper = image("ui_panel_summary", holder, 2, { Name = "Paper", ScaleType = Enum.ScaleType.Slice, SliceCenter = meta.slice, SliceScale = slice })
	local function glory(n: number)
		rays.setLevel(n)
		edge.setLevel(n)
	end

	-- The title: one piece of house lettering per letter, as on Shift Complete.
	local letters: { UIScale } = {}
	local titlePx = L.titlePx
	local titleW = Widgets.textWidth(o.scratch, TITLE, Theme.Font.display, titlePx)
	local most = L.cardW * 0.9
	if titleW > most then
		titlePx = math.floor(titlePx * most / titleW)
		titleW = Widgets.textWidth(o.scratch, TITLE, Theme.Font.display, titlePx)
	end
	local titleRow = Ui.new("Frame", { Name = "Title", BackgroundTransparency = 1, AnchorPoint = MIDDLE, Position = UDim2.fromOffset(L.cardW / 2, L.titleY), Size = UDim2.fromOffset(titleW, titlePx * 1.4), ZIndex = 4, Parent = top })
	for i = 1, #TITLE do
		local ch = string.sub(TITLE, i, i)
		if ch ~= " " then
			local ends = Widgets.textWidth(o.scratch, string.sub(TITLE, 1, i), Theme.Font.display, titlePx)
			local wide = Widgets.textWidth(o.scratch, ch, Theme.Font.display, titlePx)
			local letter = Widgets.lettering(o.scratch, ch, titlePx, Theme.Lettering.word, "Letter" .. i)
			letter.root.Position = UDim2.new(0, ends - wide / 2, 0.5, 0)
			letter.root.Visible = false
			letter.root.Parent = titleRow
			table.insert(letters, Motion.scale(letter.root))
		end
	end

	-- The reward: the icon, the gold number and what it is.
	local reward = Ui.new("Frame", { Name = "Reward", BackgroundTransparency = 1, AnchorPoint = MIDDLE, Position = UDim2.fromOffset(L.cardW / 2, L.rewardY), Size = UDim2.fromOffset(L.cardW, L.rewardH), ZIndex = 4, Parent = holder })
	local number = Widgets.lettering(o.scratch, "+" .. o.percent .. "%", L.numberPx, Theme.Lettering.number, "Bonus")
	local labelW = Widgets.textWidth(o.scratch, BENEFIT, Theme.Font.display, L.labelPx)
	local gap = math.round(L.rewardH * (if L.stacked then 0.14 else 0.16))
	local wordsW = if L.stacked then math.max(number.w, labelW) else number.w + gap * 0.7 + labelW
	local left = (L.cardW - (L.iconPx + gap + wordsW)) / 2
	local iconAt = UDim2.fromOffset(left + L.iconPx / 2, L.rewardH / 2)
	local icon = Ui.new("Frame", { Name = "Icon", BackgroundTransparency = 1, AnchorPoint = MIDDLE, Position = iconAt, Size = UDim2.fromOffset(L.iconPx, L.iconPx), Visible = false, ZIndex = 3, Parent = reward })
	image(if Art.has("rst_icon_patience") then "rst_icon_patience" else "ui_patience_happy", icon, 3, { ScaleType = Enum.ScaleType.Fit })
	local iconGrow = Motion.scale(icon)
	local iconGlow = Shine.glowShape(reward, math.round(L.iconPx * 2), WHITE, 1, "fx_oven_glow")
	iconGlow.root.Position = iconAt
	iconGlow.set(1, 1)
	local wordsX = left + L.iconPx + gap
	local numberAt = UDim2.fromOffset(wordsX + number.w / 2, if L.stacked then L.rewardH / 2 - L.labelPx * 0.62 else L.rewardH / 2)
	number.root.Position = numberAt
	number.root.Visible = false
	number.root.ZIndex = 4
	number.root.Parent = reward
	local numberGrow = Motion.scale(number.root)
	local faces: { TextLabel } = {}
	for _, layer in number.root:GetChildren() do
		if layer:IsA("TextLabel") then
			layer.TextXAlignment = Enum.TextXAlignment.Left
			layer.Position = UDim2.fromOffset((number.w - number.glyph) / 2, layer.Position.Y.Offset)
			table.insert(faces, layer)
		end
	end
	local label = Ui.text({ Name = "What", Text = BENEFIT, FontFace = Theme.Font.display, TextSize = L.labelPx, TextWrapped = false, TextTransparency = 1, AnchorPoint = Vector2.new(0, 0.5), Position = if L.stacked then UDim2.fromOffset(wordsX + (number.w - number.glyph) / 2, L.rewardH / 2 + L.numberPx * 0.47) else UDim2.fromOffset(wordsX + number.w + gap * 0.7, L.rewardH / 2 + 1), Size = UDim2.fromOffset(labelW + 4, L.labelPx * 1.3), ZIndex = 4, Parent = reward })

	-- The emblem on the panel's top edge.
	local emblem = Ui.new("Frame", { Name = "Emblem", BackgroundTransparency = 1, AnchorPoint = MIDDLE, Position = UDim2.fromOffset(L.cardW / 2, L.emblemY), Size = UDim2.fromOffset(L.emblemPx, L.emblemPx), Visible = false, ZIndex = 6, Parent = top })
	local crest: ImageLabel? = if Art.has("rst_emblem_sponge") then image("rst_emblem_sponge", emblem, 6) else nil
	local emblemGrow = Motion.scale(emblem)

	local leave: () -> ()
	local button = Widgets.button("Continue", function()
		leave()
	end, "primary")
	button.frame.AnchorPoint = MIDDLE
	button.frame.Position = UDim2.fromOffset(L.cardW / 2, L.buttonY)
	button.frame.Size = UDim2.fromOffset(L.buttonW, L.buttonH)
	button.frame.ZIndex = 4
	button.frame.Parent = holder
	-- Its word in the house lettering, at the size of a headline action: the shared button holds
	-- its own label near 30% of its height.
	button:setLabel("")
	local word = Widgets.lettering(o.scratch, "Continue", math.max(20, math.round(L.buttonH * 0.44)), Theme.Lettering.name, "Word")
	word.root.AnchorPoint = MIDDLE
	word.root.Position = UDim2.fromScale(0.5, 0.485)
	word.root.ZIndex = 3
	word.root.Parent = button.body

	-- The counter: first where the room has it, later at its place across the panel.
	local hero = buildHero(root, o.clean)
	local contact = image("fx_contact_shadow", root, 6, { Name = "Contact", ImageColor3 = Theme.Light.shadow, ImageTransparency = 1, Size = UDim2.fromOffset(L.heroW * 0.98, L.heroW * 0.05), Position = UDim2.fromOffset(L.x, L.heroY + (P.base - 0.5) * L.heroW * P.aspect) })
	local front = Ui.new("Frame", { Name = "Front", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 9, Parent = root })
	local function inRoom(): (Vector2, Vector2)
		local at = o.spot()
		local w = (at.right.X - at.left.X) / (P.right - P.left)
		local top = (at.left.Y + at.right.Y) / 2
		local h = (at.base - top) / (P.base - P.top)
		return Vector2.new((at.left.X + at.right.X) / 2, top + (0.5 - P.top) * h), Vector2.new(w, h)
	end
	local atRest = Vector2.new(L.x, L.heroY)
	local sizeRest = Vector2.new(L.heroW, L.heroW * P.aspect)
	local lifted, sunk = 0, 0 -- 0 in the room, 1 at its place; px it hangs under its place
	local function place()
		local at, size = inRoom()
		at = at:Lerp(atRest, lifted)
		size = size:Lerp(sizeRest, math.clamp(lifted, 0, 1.06))
		hero.root.Position = UDim2.fromOffset(at.X, at.Y + sunk)
		hero.root.Size = UDim2.fromOffset(size.X, size.Y)
	end
	-- A point of the hero picture (shares of it) on screen, once it is at its place.
	local function point(at: { number }): UDim2
		return UDim2.fromOffset(L.x + (at[1] - 0.5) * sizeRest.X, L.heroY + (at[2] - 0.5) * sizeRest.Y)
	end
	hero.wipe(0)
	place()

	-- A glint: the kit's star with a small answering one.
	local function glint(at: UDim2, px: number, delay: number)
		if reduced or hushed then
			return
		end
		Shine.twinkle(nil, front, { at = at, size = px, colour = Shine.WARM, halo = Shine.GOLD, z = 9, delay = delay, life = 0.6 })
		Shine.twinkle(nil, front, { at = at + UDim2.fromOffset(px * 0.42, -px * 0.36), size = px * 0.42, colour = WHITE, halo = Shine.GOLD, z = 9, delay = delay + 0.1, life = 0.45, spin = -40 })
	end

	-- Bubbles: a few that scatter from a point, and a few that drift up for as long as the card is up.
	local function bubble(parent: Instance, px: number, z: number): GuiObject
		if Art.has("rst_bubble") then
			return image("rst_bubble", parent, z, { Name = "Bubble", Size = UDim2.fromOffset(px, px) })
		end
		return Ui.new("Frame", { Name = "Bubble", BackgroundColor3 = WHITE, BackgroundTransparency = 0.78, BorderSizePixel = 0, AnchorPoint = MIDDLE, Size = UDim2.fromOffset(px, px), ZIndex = z, Parent = parent }, { Ui.round(), Ui.new("UIStroke", { Color = WHITE, Thickness = 1.5, Transparency = 0.2 }) })
	end
	local function clear(gui: GuiObject, n: number)
		if gui:IsA("ImageLabel") then
			gui.ImageTransparency = n
		else
			gui.BackgroundTransparency = 0.78 + 0.22 * n
			local line = gui:FindFirstChildOfClass("UIStroke")
			if line then
				line.Transparency = 0.2 + 0.8 * n
			end
		end
	end
	local function scatter(parent: Instance, at: UDim2, count: number, reach: number, px: number, seed: number, fan: number)
		if reduced then
			return
		end
		local rng = Random.new(seed)
		for i = 1, count do
			local a = math.rad(-90 + fan * ((i - 0.5) / count - 0.5) + rng:NextNumber(-8, 8))
			local far = reach * rng:NextNumber(0.65, 1.1)
			local size = px * rng:NextNumber(0.5, 1.15)
			local life = rng:NextNumber(0.7, 1.15)
			local g = bubble(parent, size, 9)
			g.Position = at
			run(g, life, function(q)
				local e = MotionPlan.easeOut(q)
				g.Position = at + UDim2.fromOffset(math.cos(a) * far * e + math.sin(q * 6 + i) * px * 0.12, math.sin(a) * far * e - px * 0.7 * q * q)
				local r = size * (0.55 + 0.45 * math.min(1, q * 5)) * (if q > 0.92 then 1.25 else 1)
				g.Size = UDim2.fromOffset(r, r)
				clear(g, math.clamp((q - 0.86) / 0.14, 0, 1))
			end, function()
				g:Destroy()
			end)
		end
	end
	type Drift = { gui: GuiObject, px: number, lane: number, speed: number, phase: number, born: number, popped: number, x: number, y: number, shown: boolean }
	local drifts: { Drift } = {}
	for i = 1, if reduced then 0 elseif L.compact then 4 else 7 do
		-- Up the sides of the screen, clear of the panel and of the counter's middle.
		local side = if i % 2 == 0 then 0.04 + (i * 0.031) % 0.17 else 0.96 - (i * 0.037) % 0.17
		local px = (34 + (i * 17) % 40) * math.max(0.55, S)
		local g = bubble(drift, px, 3)
		g.Visible = false
		table.insert(drifts, { gui = g, px = px, lane = side, speed = (34 + (i * 13) % 24) * math.max(0.5, S), phase = i * 1.7, born = began + T.card + i * 0.42, popped = -1, x = 0, y = 0, shown = false })
	end
	local popRun, popAt = 0, 0
	local function floatUp(now: number)
		for _, b in drifts do
			local age = now - b.born
			local span = view.Y + b.px * 2
			local lap = math.floor(age * b.speed / span)
			b.shown = age > 0 and lap ~= b.popped
			b.gui.Visible = b.shown
			if b.shown then
				b.x = b.lane * view.X + math.sin(b.phase + now * 0.9) * 12 * S
				b.y = view.Y + b.px - (age * b.speed) % span
				b.gui.Position = UDim2.fromOffset(b.x, b.y)
			end
		end
	end
	-- Under a finger they pop, each a note higher (the scrub's own bubbles do the same).
	local function popBubble(at: Vector2): boolean
		local now = Motion.now()
		for _, b in drifts do
			if b.shown and (Vector2.new(b.x, b.y) - at).Magnitude <= b.px / 2 + RestorePlan.POP.reach + 4 then
				b.popped = math.floor((now - b.born) * b.speed / (view.Y + b.px * 2))
				b.shown = false
				b.gui.Visible = false
				popRun = if now - popAt > RestorePlan.POP.quiet then 1 else popRun + 1
				popAt = now
				cue("pop", RestorePlan.popPitch(popRun))
				o.buzz("tick")
				local where = UDim2.fromOffset(b.x, b.y)
				Shine.ring(nil, drift, { at = where, from = b.px * 0.7, to = b.px * 1.5, life = 0.28, colour = WHITE, peak = 0.3, z = 4 })
				Shine.twinkle(nil, drift, { at = where, size = b.px * 0.9, colour = WHITE, halo = Shine.MINT, z = 4, life = 0.4 })
				return true
			end
		end
		return false
	end

	local shown = -1
	local function count(n: number)
		if n ~= shown then
			shown = n
			for _, face in faces do
				face.Text = "+" .. n .. "%"
			end
			if n > 0 and n < o.percent then
				cue("count", 1 + 0.5 * n / o.percent)
			end
		end
	end
	local restGlory = M.gloryRest

	-- ------------------------------------------------------------------------------ the beats
	-- Each runs once at its time. `now` is true when a tap asked for the resting frame: the beat
	-- then only sets how things end.
	local beats: { { at: number, run: (instant: boolean) -> () } } = {
		-- The shine crosses the counter where it stands and leaves it finished.
		{ at = T.shine, run = function(instant)
			local function finished()
				hero.wipe(1)
				hero.light(1, 0)
				o.world(false)
			end
			if instant or reduced then
				finished()
				return
			end
			cue("swish")
			run("shine", T.shineFor, function(p)
				local q = MotionPlan.easeInOut(p)
				hero.wipe(math.min(q, 0.999))
				hero.light(q, 0.85 * math.sin(math.pi * math.clamp(p, 0.02, 0.98)) ^ 0.6)
			end, finished)
			-- It catches the handles and the wood as it passes.
			local at, size = inRoom()
			for i, spot in { P.handleL, P.wood, P.handleR } do
				glint(UDim2.fromOffset(at.X + (spot[1] - 0.5) * size.X, at.Y + (spot[2] - 0.5) * size.Y), math.max(26, 84 * S), T.shineFor * (0.16 + 0.68 * spot[1]) + (i - 1) * 0.01)
			end
		end },
		-- The room goes soft and warm.
		{ at = T.room, run = function(instant)
			run("room", if instant then 0 else T.roomFor, function(p)
				room(MotionPlan.easeInOut(p))
			end)
		end },
		-- Gold light from behind the counter.
		{ at = T.burst, run = function(instant)
			run("halo", if instant then 0 else 0.3, function(p)
				hero.halo(0.95 * MotionPlan.easeOut(p))
			end)
			if instant or reduced then
				return
			end
			local at, size = inRoom()
			Shine.flare(nil, root, { at = UDim2.fromOffset(at.X, at.Y), size = size.X * 0.62, from = 0.5, to = 2.1, life = 0.75, art = "fx_oven_glow", peak = 0.08, z = 4 })
			-- A small gathering before the lift.
			run(hero.grow, T.card - T.burst, function(p)
				hero.grow.Scale = 1 - 0.028 * math.sin(math.pi * 0.5 * p)
			end)
		end },
		-- The panel springs in behind; the counter lifts to its place in front of it.
		{ at = T.card, run = function(instant)
			holder.Visible, top.Visible = true, true
			lifted = 1
			hero.grow.Scale = 1
			if instant or reduced then
				hero.shade(P.shade)
				contact.ImageTransparency = 1 - P.contact
				glory(restGlory)
				return
			end
			cue("card")
			o.buzz("done")
			pop(cardGrow, 0.72, 1.045, 0.42)
			run(paper, M.panelFade, function(p)
				paper.ImageTransparency = 1 - p
			end)
			lifted = 0
			local at = Motion.now()
			run("lift", 0.75, function(_p)
				lifted = MotionPlan.sprung(Motion.now() - at, MotionPlan.SPRING.settle)
				hero.shade(P.shade * math.clamp(lifted, 0, 1))
			end, function()
				lifted = 1
			end)
			pop(hero.grow, 0.972, 1.03, 0.5)
			run("glory", M.gloryIn, function(p)
				glory(MotionPlan.easeOut(p))
			end)
			Shine.sheen(nil, holder, { delay = 0.3, life = 0.75, peak = 0.5, inset = Vector2.new(6 * slice, 6 * slice), corner = UDim.new(0, math.round(40 * slice)), colour = WHITE, z = 3, angle = 24 })
		end },
		{ at = T.emblem, run = function(instant)
			emblem.Visible = true
			if instant or reduced then
				return
			end
			cue("pop")
			local px = L.emblemPx
			pop(emblemGrow, M.emblemFrom, M.emblemPeak, M.emblemStamp)
			run("tilt", M.emblemStamp, function(p)
				if crest then
					crest.Rotation = MotionPlan.tilt(p, M.emblemTilt)
				end
			end)
			Shine.ring(nil, holder, { at = emblem.Position, from = px * 0.8, to = px * 1.9, life = 0.5, colour = Shine.GOLD, peak = 0.1, z = 3, delay = 0.12 })
			Shine.flare(nil, holder, { at = emblem.Position, size = px * 1.9, from = 0.5, to = 1.7, life = M.flare, art = "fx_oven_glow", peak = 0.12, z = 3, delay = 0.08 })
			scatter(emblem, HALF, 6, px * 0.95, px * 0.24, 11, 230)
		end },
		-- The house confetti, off the panel's top edge.
		{ at = T.confetti, run = function(instant)
			if instant or reduced then
				return
			end
			local k = L.cardW / 560
			local line = L.cardY - L.cardH / 2 + L.cardH * 0.08
			Shine.confetti(nil, root, { at = UDim2.fromOffset(L.x, line), width = L.cardW * 0.85, count = if L.compact then M.confettiCompact else M.confetti, speed = M.confettiSpeed * k, drag = M.confettiDrag, fall = M.confettiFall * k, size = math.max(9, M.confettiSize * k * 1.1), life = M.confettiLife, back = 4, front = 8, frontShare = 0.25, seed = 23, room = line + inset - 8 })
		end },
		{ at = T.title, run = function(instant)
			for i, grow in letters do
				local letter = grow.Parent :: Frame
				if instant or reduced then
					letter.Visible = true
					grow.Scale = 1
				else
					local key = Motion.keyOf(letter, "arrive")
					run(key, (i - 1) * T.letterGap, function(_p) end, function()
						letter.Visible = true
						pop(grow, 0.4, 1.3, 0.26)
					end)
				end
			end
		end },
		-- The hero moment: the counter hops and is set down on the panel, and the panel gives.
		{ at = T.hop, run = function(instant)
			if instant or reduced then
				return
			end
			run("hop", T.land - T.hop, function(p)
				sunk = -26 * S * math.sin(math.pi * (0.5 * p) ^ 0.8) * (1 - p ^ 4)
				contact.ImageTransparency = 1 - P.contact * 0.35 * (1 - p)
			end, function()
				sunk = 0
			end)
		end },
		{ at = T.land, run = function(instant)
			if instant or reduced then
				contact.ImageTransparency = 1 - P.contact
				return
			end
			cue("land")
			o.buzz("done")
			local at = Motion.now()
			run(hero.grow, 0.7, function(_p)
				local w = MotionPlan.spring(Motion.now() - at, 3.2, 0.34)
				hero.grow.Scale = 1.065 + (1 - 1.065) * w
			end, function()
				hero.grow.Scale = 1
			end)
			run(cardGrow, 0.4, function(p)
				cardGrow.Scale = 1 - 0.018 * math.sin(math.pi * p) * (1 - p)
				topGrow.Scale = cardGrow.Scale
			end)
			run("contact", 0.16, function(p)
				contact.ImageTransparency = 1 - P.contact * (0.35 + 0.65 * p)
			end)
			run("flash", 0.24, function(p)
				hero.flash(0.22 * (1 - p) ^ 2)
			end)
			run("surge", 0.8, function(p)
				glory(1 + 0.45 * math.sin(math.pi * math.min(1, p * 1.2)) * (1 - p))
			end)
			-- Suds jump from both ends of its base, stars from the top's corners.
			scatter(root, point(P.baseL), 4, 150 * S, 46 * S, 31, 110)
			scatter(root, point(P.baseR), 4, 150 * S, 46 * S, 32, 110)
			for i, spot in { P.cornerL, P.cornerR } do
				Shine.burst(nil, front, { at = point(spot), count = 5, from = 20 * S, to = 130 * S, size = math.max(16, 54 * S), colours = { Shine.GOLD, Shine.WARM }, halo = Shine.GOLD, z = 9, seed = 40 + i, life = 0.6, stagger = 0.08, angle = if i == 1 then -150 else -30 })
			end
		end },
		{ at = T.polish, run = function(instant)
			if instant or reduced then
				return
			end
			run("polish", T.polishFor, function(p)
				hero.polish(math.clamp(MotionPlan.easeInOut(p), 0.001, 0.999))
			end, function()
				hero.polish(0)
			end)
			for i, spot in { P.handleL, P.shelf, P.handleR } do
				local key = {}
				run(key, 0.1 + (i - 1) * T.glintGap, function(_p) end, function()
					cue("star", ({ 1, 5 / 4, 3 / 2 })[i])
					glint(point(spot), math.max(30, 118 * S), 0)
				end)
			end
		end },
		-- The benefit.
		{ at = T.reward, run = function(instant)
			icon.Visible = true
			number.root.Visible = true
			label.TextTransparency = 0
			if instant or reduced then
				return
			end
			cue("pop", 1.25)
			count(0)
			pop(iconGrow, 0.3, if L.stacked then 1.22 else 1.12, 0.42)
			run(icon, 0.42, function(p)
				icon.Rotation = MotionPlan.tilt(p, 14)
			end)
			pop(numberGrow, 0.4, 1.12, 0.3)
			run(label, 0.22, function(p)
				label.TextTransparency = 1 - p
			end)
			run("glow", 0.3, function(p)
				iconGlow.set(1, 1 - 0.45 * p)
			end)
			run("count", T.payoff - T.reward, function(p)
				count(math.min(o.percent - 1, math.floor(o.percent * MotionPlan.easeOut(math.clamp((p - 0.22) / 0.78, 0, 1)))))
			end)
		end },
		{ at = T.payoff, run = function(instant)
			Motion.stop(named("count"))
			count(o.percent)
			cue("reward")
			if instant or reduced then
				iconGlow.set(1, 0.6)
				return
			end
			o.buzz("done")
			local px = L.numberPx
			pop(numberGrow, 1.02, if L.stacked then 1.3 else 1.16, 0.46)
			pop(iconGrow, 1, 1.12, 0.4)
			Shine.flare(nil, reward, { at = numberAt, size = px * 2.6, from = 0.6, to = 1.9, life = 0.7, art = "fx_oven_glow", peak = 0.08, z = 1 })
			Shine.ring(nil, reward, { at = numberAt, from = px * 1.1, to = px * 3.6, life = 0.5, colour = Shine.GOLD, peak = 0.05, z = 2 })
			Shine.burst(nil, reward, { at = numberAt, count = 10, from = px * 0.7, to = px * 2, size = math.max(16, px * 0.52), colours = { Shine.GOLD, Shine.WARM, Shine.GOLD }, halo = Shine.GOLD, z = 7, seed = 7, life = 0.55, stagger = 0.06 })
			run("glow", 0.6, function(p)
				iconGlow.set(1.3 - 0.3 * MotionPlan.easeOut(p), 0.3 + 0.35 * MotionPlan.easeOut(p))
			end)
			run("surge", 0.6, function(p)
				glory(1 + 0.3 * (1 - p))
			end)
		end },
		-- The light goes to Continue, and everything comes to rest.
		{ at = T.settle, run = function(instant)
			run("glory", if instant then 0 else M.gloryRestIn, function(p)
				glory(1 + (restGlory - 1) * MotionPlan.easeInOut(p))
				hero.halo(0.95 - 0.35 * p)
			end)
			if not (instant or reduced) then
				Motion.pop(button.press, 1, 1.09, 0.4)
				Shine.sheen(nil, button.body, { life = 0.6, peak = 0.25, inset = Vector2.new(L.buttonH * 0.1, L.buttonH * 0.12), corner = UDim.new(0.5, 0), colour = Shine.WARM, z = 2, angle = 24 })
			end
		end },
		{ at = T.total, run = function(_instant)
			rested = true
		end },
	}

	-- At rest: something small now and then, never all at once.
	local idle = {
		{ first = 1.6, every = 3.8, run = function()
			Motion.pop(button.press, 1, 1.04, 0.3)
			Shine.sheen(nil, button.body, { life = 0.6, peak = 0.35, inset = Vector2.new(L.buttonH * 0.1, L.buttonH * 0.12), corner = UDim.new(0.5, 0), colour = Shine.WARM, z = 2, angle = 24 })
		end },
		{ first = 2.4, every = 6.2, run = function()
			run("polish", 1, function(p)
				hero.polish(math.clamp(MotionPlan.easeInOut(p), 0.001, 0.999))
			end, function()
				hero.polish(0)
			end)
			glint(point(P.handleL), math.max(24, 78 * S), 0.25)
			glint(point(P.handleR), math.max(24, 78 * S), 0.62)
		end },
		{ first = 4, every = 7.4, run = function()
			Motion.pop(emblemGrow, 1, 1.07, 0.36)
			scatter(emblem, HALF, 2, L.emblemPx * 0.8, L.emblemPx * 0.18, math.floor(Motion.now() * 10) % 97, 150)
		end },
	}
	local due: { number } = {}

	local function step(now: number)
		if closed then
			return
		end
		local t = now - began
		if not leaving then
			-- With reduced motion there is nothing to wait for: the panel arrives complete.
			while fired < #beats and (t >= beats[fired + 1].at or (reduced and t >= T.card)) do
				fired += 1
				beats[fired].run(false)
			end
			if rested and not reduced then
				for i, item in idle do
					due[i] = due[i] or now + item.first
					if now >= due[i] then
						due[i] = now + item.every
						item.run()
					end
				end
			end
		end
		place()
		rays.setTurn(MotionPlan.raysTurn(now, if t > T.card then t - T.card else math.huge) % 360)
		floatUp(now)
	end

	-- A tap: straight to the resting frame.
	local function skip()
		if rested or leaving or closed or Motion.now() - began < T.card then
			return
		end
		hushed = true
		for key in table.clone(keys) do
			Motion.stop(key, true)
		end
		while fired < #beats do
			fired += 1
			beats[fired].run(true)
		end
		for key in table.clone(keys) do
			Motion.stop(key, true)
		end
		hero.grow.Scale, cardGrow.Scale, topGrow.Scale, lifted, sunk = 1, 1, 1, 1, 0
		hero.light(1, 0)
		hero.flash(0)
		hushed = false
		cue("reward")
	end

	-- Continue: the panel goes, and the counter is set back where it belongs in the room.
	function leave()
		if leaving or closed then
			return
		end
		leaving = true
		for key in table.clone(keys) do
			Motion.stop(key, true)
		end
		local function done()
			if not closed then
				o.world(true)
				closed = true
				o.onClose()
			end
		end
		if reduced then
			done()
			return
		end
		cue("swish")
		local fader = Motion.fader(holder)
		fader:out(0.2)
		Motion.fader(top):out(0.2)
		hero.polish(0)
		contact.ImageTransparency = 1
		run(cardGrow, 0.24, function(p)
			cardGrow.Scale = 1 - 0.12 * p * p
			topGrow.Scale = cardGrow.Scale
		end, function()
			holder.Visible, top.Visible = false, false
		end)
		run("glory", 0.24, function(p)
			glory(restGlory * (1 - p))
			hero.halo(0.6 * (1 - p))
		end)
		run("lift", T.home, function(p)
			local q = MotionPlan.easeInOut(p)
			lifted = 1 - q
			hero.shade(P.shade * (1 - q))
			room(1 - math.clamp((p - 0.25) / 0.75, 0, 1))
			for _, b in drifts do
				clear(b.gui, p)
			end
		end, function()
			o.world(true)
			cue("clack")
			-- The room's counter is back under the picture, which thins away over it.
			hero.flash(0)
			hero.halo(0)
			run("home", 0.14, hero.fade, done)
		end)
	end

	table.insert(cleanup, (function()
		local c = veil.InputBegan:Connect(function(input: InputObject)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				if not popBubble(Vector2.new(input.Position.X, input.Position.Y) - root.AbsolutePosition) then
					skip()
				end
			end
		end)
		return function()
			c:Disconnect()
		end
	end)())

	return {
		step = step,
		skip = skip,
		-- A key or a controller's button: the resting frame first, then on.
		go = function()
			if rested then
				leave()
			else
				skip()
			end
		end,
		rested = function()
			return rested
		end,
		destroy = function()
			closed = true
			for _, f in cleanup do
				f()
			end
			for key in table.clone(keys) do
				Motion.stop(key)
			end
			blur:Destroy()
			root:Destroy()
		end,
	}
end

return RestoreReveal
