-- Tip Jar Acquired (Lawson, 28 Dec 2026: "the freshly cleaned tip jar is the hero. The player
-- should feel pride and delight before reading any number"). Counter Restored and Shift Complete
-- are its design system: the same cream panel, chocolate lettering set letter by letter, gold
-- number, red button, warm blurred room, rays, confetti and glints.
--
-- One clock, from the end of the swipe (TipJarPlan.REVEAL). A light crosses the clean glass, the
-- jar gathers itself and goes off: its own shape in light runs out through the room and coins fly
-- past. While it is still up in the air the panel springs in behind it, then the coin emblem and the
-- title; the jar comes down on the panel with its weight, four coins drop into it one by one, each a
-- note higher, and one jumps out again to stand beside the +1. The light goes to Continue, and
-- Continue sends the jar to its place at the end of the counter. Continue answers from the moment the
-- panel lands; a tap anywhere else goes straight to the resting frame.
--
-- Art: tja_* is the game's own tip jar (prop3d_tip_jar) rendered in Blender: the glass in two layers
-- with its coins between them, the same jar grimy, its light and its blurred shape, and its coins.
-- rst_bubble and pizza_bake_regular are Astra's. Nothing here is drawn in code to stand in for them:
-- without the jar's pictures the moment is not played at all (TipJarReveal.available).

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Art = require(ReplicatedStorage.Shared.Art)
local Assets = require(ReplicatedStorage.Shared.Assets)
local Motion = require(script.Parent.Motion)
local MotionPlan = require(script.Parent.MotionPlan)
local RestorePlan = require(script.Parent.RestorePlan)
local Shine = require(script.Parent.Shine)
local Theme = require(script.Parent.Theme)
local TipJarPlan = require(script.Parent.TipJarPlan)
local Ui = require(script.Parent.Ui)
local Widgets = require(script.Parent.Widgets)

local TipJarReveal = {}

local TITLE = "TIP JAR ACQUIRED!"
local BENEFIT = "per pizza"
local NEEDS = { "tja_jar_front", "tja_jar_back", "tja_jar_dirty", "tja_jar_polish", "tja_jar_glow", "tja_coin_sheet", "tja_emblem_coin" }
local MORE = { "rst_bubble", "rst_emblem_sponge", "pizza_bake_regular", "ui_tutorial_hand", "ui_panel_summary", "fx_flour_puff_sheet", "fx_oven_glow", "fx_sparkle", "fx_select_ring", "fx_contact_shadow", "ui_button_primary_idle", "ui_button_primary_pressed", "ui_button_secondary_idle" }
local WHITE = Theme.Colour.white
local HALF = UDim2.fromScale(0.5, 0.5)
local MIDDLE = Vector2.new(0.5, 0.5)
local SHEET = TipJarPlan.SHEET
local CELL = Vector2.new(SHEET.cell, SHEET.cell)

-- Where the jar stands: the middle of its foot on screen (in the parent's space) and the side of
-- its picture.
export type Place = { foot: Vector2, side: number }
export type Options = {
	parent: GuiObject, -- a layer that fills the screen
	scratch: TextLabel,
	jar: Jar, -- already on screen, clean
	coins: number, -- what the jar pays per pizza
	reduced: boolean,
	from: Place, -- where the jar is as this starts
	home: () -> Place, -- where the room's own jar stands
	world: (shown: boolean) -> (), -- shows or hides the room's own jar
	soft: (n: number) -> (), -- the room: 0 as it is, 1 soft and warm
	punch: (n: number) -> (), -- the view lunges by a share and comes back
	cue: (name: string, pitch: number?) -> (),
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

function TipJarReveal.available(): boolean
	for _, name in NEEDS do
		if not Art.has(name) then
			return false
		end
	end
	return true
end

-- A picture that is not drawn is not loaded, so each is rested as a faint dot from the start.
-- Returns whether the jar's own have arrived.
function TipJarReveal.warm(parent: Instance): () -> boolean
	local mine: { ImageLabel } = {}
	for i, name in table.move(MORE, 1, #MORE, #NEEDS + 1, table.clone(NEEDS)) do
		if Art.has(name) then
			local dot = image(name, parent, 1, { AnchorPoint = Vector2.zero, Position = UDim2.fromOffset(i * 3, 2), Size = UDim2.fromOffset(2, 2), ImageTransparency = 0.98 })
			if i <= #NEEDS then
				table.insert(mine, dot)
			end
		end
	end
	return function()
		for _, dot in mine do
			if dot.Image ~= "" and not dot.IsLoaded then
				return false
			end
		end
		return true
	end
end

-- ------------------------------------------------------------------------------------ the jar

export type Jar = {
	root: Frame,
	pose: (foot: Vector2, side: number, wide: number, tall: number, turn: number) -> (), -- wide and tall: its stretch about the foot
	at: (x: number, y: number) -> Vector2, -- a point of the picture (shares) on screen, as posed
	grime: (clean: number, dir: number) -> (), -- how much is wiped, from the side the sponge came from
	dark: (n: number) -> (), -- 1 a black shape, 0 the grimy jar itself
	light: (at: number, strength: number) -> (), -- a band of light at a share of its width
	flash: (n: number) -> (),
	halo: (n: number) -> (),
	shade: (n: number) -> (),
	polish: (q: number) -> (), -- the light on the glass at a share of its way across
	fall: (i: number, p: number, turns: number) -> (), -- coin i of the plan on its way in
	rest: (i: number, hop: number) -> (), -- in its place; hop: how far above it (shares)
	flip: (i: number, hop: number, turns: number) -> (), -- turning in the air over its place
	empty: () -> (),
	fade: (n: number) -> (), -- 0 all there, 1 gone
}

local BAND = NumberSequence.new({ kp(0, 1), kp(0.36, 1), kp(0.5, 0), kp(0.64, 1), kp(1, 1) })
local GLINT = NumberSequence.new({ kp(0, 1), kp(0.3, 1), kp(0.44, 0.05), kp(0.56, 0), kp(0.7, 1), kp(1, 1) })

function TipJarReveal.jar(parent: Instance, z: number): Jar
	local P = TipJarPlan.HERO
	local root = Ui.new("Frame", { Name = "Jar", BackgroundTransparency = 1, AnchorPoint = MIDDLE, ZIndex = z, Parent = parent })
	local function gradient(host: Instance, sequence: NumberSequence, turn: number): UIGradient
		return Ui.new("UIGradient", { Rotation = turn, Transparency = sequence, Offset = Vector2.new(-1, 0), Parent = host })
	end
	local HALFSHEET = Vector2.new(512, 512)
	local wide = UDim2.fromScale(P.glowScale, P.glowScale)
	local function shape(name: string, layer: number, colour: Color3, props: { [string]: any }): ImageLabel
		props.Name, props.ImageColor3, props.ImageRectSize = name, colour, HALFSHEET
		props.Size = props.Size or wide
		return image("tja_jar_glow", root, layer, props)
	end
	-- Both are cut out where the glass is, so neither dims nor stains what is seen through it.
	local shade = shape("Shade", 1, Theme.Light.shadow, { ImageRectOffset = Vector2.new(512, 0), Position = UDim2.fromScale(0.5, 0.5 + P.shadeDrop), ImageTransparency = 1 })
	local halo = shape("Halo", 2, Theme.Light.gold, { ImageRectOffset = Vector2.new(512, 0), ImageTransparency = 1 })
	local back = image("tja_jar_back", root, 3, { Name = "Back" })
	local inside = Ui.new("Frame", { Name = "Coins", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 4, Parent = root })
	local front = image("tja_jar_front", root, 5, { Name = "Front" })
	local dirty = image("tja_jar_dirty", root, 6, { Name = "Grime", Visible = false })
	local edge = gradient(dirty, NumberSequence.new(0), 0)
	local polish = image("tja_jar_polish", root, 7, { Name = "Polish", Visible = false })
	local glint = gradient(polish, GLINT, 16)
	local band = shape("Band", 8, Theme.Light.spark, { Visible = false })
	local lit = gradient(band, BAND, 14)
	local white = shape("Flash", 9, Theme.Light.flash, { Visible = false, ImageTransparency = 1 })

	local lying: { ImageLabel } = {}
	local falling: { ImageLabel } = {}
	for i, coin in TipJarPlan.COINS do
		local x, y = TipJarPlan.cell(coin.cell)
		lying[i] = image("tja_coin_sheet", inside, i, { Name = "Coin" .. i, Position = UDim2.fromScale(coin.x, coin.y), Size = UDim2.fromScale(coin.size, coin.size), ImageRectSize = CELL, ImageRectOffset = Vector2.new(x, y), Visible = false })
		local px = coin.wide / SHEET.coin
		falling[i] = image("tja_coin_sheet", inside, i, { Name = "Fall" .. i, Size = UDim2.fromScale(px, px), ImageRectSize = CELL, Visible = false })
	end

	local S = TipJarPlan.SWIPE
	local now = { centre = Vector2.zero, size = Vector2.zero, cos = 1, sin = 0 }
	return {
		root = root,
		pose = function(foot, side, stretch, tall, turn)
			local a = math.rad(turn)
			now.cos, now.sin = math.cos(a), math.sin(a)
			now.size = Vector2.new(side * stretch, side * tall)
			-- It turns and stretches about its foot.
			local up = (P.base - 0.5) * now.size.Y
			now.centre = foot + Vector2.new(now.sin * up, -now.cos * up)
			root.Position = UDim2.fromOffset(now.centre.X, now.centre.Y)
			root.Size = UDim2.fromOffset(now.size.X, now.size.Y)
			root.Rotation = turn
		end,
		at = function(x, y)
			local dx, dy = (x - 0.5) * now.size.X, (y - 0.5) * now.size.Y
			return now.centre + Vector2.new(dx * now.cos - dy * now.sin, dx * now.sin + dy * now.cos)
		end,
		grime = function(clean, dir)
			dirty.Visible = clean < 1
			edge.Enabled = clean > 0
			if clean <= 0 or clean >= 1 then
				return
			end
			-- Clear behind the sponge, grimy ahead of it.
			local at = P.left - S.soft + (P.right - P.left + 2 * S.soft) * clean
			at = math.clamp(if dir >= 0 then at else 1 - at, S.soft + 0.001, 1 - S.soft - 0.001)
			local near, far = if dir >= 0 then 1 else 0, if dir >= 0 then 0 else 1
			edge.Offset = Vector2.zero
			edge.Transparency = NumberSequence.new({ kp(0, near), kp(at - S.soft, near), kp(at + S.soft, far), kp(1, far) })
		end,
		dark = function(n)
			dirty.ImageColor3 = WHITE:Lerp(Theme.Light.shadow, n)
		end,
		light = function(at, strength)
			band.Visible = strength > 0
			band.ImageTransparency = 1 - strength
			lit.Offset = Vector2.new(-0.6 + 1.2 * at, 0)
		end,
		flash = function(n)
			white.Visible = n > 0
			white.ImageTransparency = 1 - math.clamp(n, 0, 1)
		end,
		halo = function(n)
			halo.ImageTransparency = 1 - math.clamp(n, 0, 1)
		end,
		shade = function(n)
			shade.ImageTransparency = 1 - math.clamp(n, 0, 1)
		end,
		polish = function(q)
			polish.Visible = q > 0 and q < 1
			glint.Offset = Vector2.new(-0.8 + 1.6 * q, 0)
		end,
		fall = function(i, p, turns)
			local coin = falling[i]
			local x, y = TipJarPlan.fall(TipJarPlan.COINS[i], p)
			lying[i].Visible = false
			coin.Visible = true
			coin.Position = UDim2.fromScale(x, y)
			coin.ImageRectOffset = Vector2.new(TipJarPlan.cell(TipJarPlan.frame(turns)))
		end,
		rest = function(i, hop)
			local coin = TipJarPlan.COINS[i]
			falling[i].Visible = false
			lying[i].Visible = true
			lying[i].Position = UDim2.fromScale(coin.x, coin.y - hop)
		end,
		flip = function(i, hop, turns)
			local coin = TipJarPlan.COINS[i]
			lying[i].Visible = false
			falling[i].Visible = true
			falling[i].Position = UDim2.fromScale(coin.x, coin.y - hop)
			falling[i].ImageRectOffset = Vector2.new(TipJarPlan.cell(TipJarPlan.frame(turns)))
		end,
		empty = function()
			for i in lying do
				lying[i].Visible, falling[i].Visible = false, false
			end
		end,
		fade = function(n)
			for _, layer in { back, front } do
				layer.ImageTransparency = n
			end
			for _, coin in lying do
				coin.ImageTransparency = n
			end
		end,
	}
end

-- ------------------------------------------------------------------------------------ the card

function TipJarReveal.show(o: Options): Card
	local T = TipJarPlan.REVEAL
	local M = MotionPlan.T
	local P = TipJarPlan.HERO
	local jar = o.jar
	local reduced = o.reduced
	local view = o.parent.AbsoluteSize
	local inset = GuiService:GetGuiInset().Y
	local L = TipJarPlan.layout(view.X, view.Y, inset)
	local S = L.unit

	local hushed = false -- while a tap jumps to the rest, its beats make no sound of their own
	local function cue(name: string, pitch: number?)
		if not hushed then
			o.cue(name, pitch)
		end
	end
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
	local function after(seconds: number, f: () -> ())
		run({}, seconds, function(_p) end, f)
	end
	local function pop(scale: UIScale, from: number, peak: number, life: number)
		run(scale, life, function(p)
			scale.Scale = MotionPlan.pop(p, from, peak)
		end)
	end
	local function settleAll()
		for key in table.clone(keys) do
			Motion.stop(key, true)
		end
	end

	local root = Ui.new("Frame", { Name = "Reveal", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 7, Parent = o.parent })
	-- Takes every press; the room's own warmth is the moment's (o.soft).
	local veil = Ui.new("TextButton", { Name = "Veil", Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Position = UDim2.fromOffset(-200, -200), Size = UDim2.new(1, 400, 1, 400), ZIndex = 1, Parent = root })
	local middle = UDim2.fromOffset(L.x, L.jarY)
	local rays = Shine.rays(root, { at = middle, radius = L.cardH * 0.92, count = 16, colour = Theme.Light.ray, opacity = 0.42, width = 0.11, z = 2 })
	rays.setLevel(0)
	local drift = Ui.new("Frame", { Name = "Bubbles", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 3, Parent = root })

	-- The panel, behind the jar; the emblem and the headline ride on their own sheet in front of it.
	local holder = Ui.new("Frame", { Name = "Card", BackgroundTransparency = 1, AnchorPoint = MIDDLE, Position = UDim2.fromOffset(L.x, L.cardY), Size = UDim2.fromOffset(L.cardW, L.cardH), Visible = false, ZIndex = 5, Parent = root })
	local cardGrow = Motion.scale(holder)
	local top = Ui.new("Frame", { Name = "Top", BackgroundTransparency = 1, AnchorPoint = MIDDLE, Position = holder.Position, Size = holder.Size, Visible = false, ZIndex = 8, Parent = root })
	local topGrow = Motion.scale(top)
	local sag = 0 -- px the panel gives under the jar
	local lift = 0 -- px it still has to come up by
	local meta = Assets.Meta.panelSummary
	local slice = math.min(L.cardW / meta.width, L.cardH / meta.height) * 1.35
	local edge = Shine.edgeGlow(holder, { colour = Theme.Light.edge, opacity = 0.62, layers = if L.compact then 8 else 14, step = if L.compact then 2.5 else 4, z = 1 })
	edge.root.Size = UDim2.fromScale(1, 1)
	edge.setCorner(45 * slice)
	edge.setLevel(0)
	local paper = image("ui_panel_summary", holder, 2, { Name = "Paper", ScaleType = Enum.ScaleType.Slice, SliceCenter = meta.slice, SliceScale = slice })
	-- A soft light behind the panel, and how strong all the light there is: the pulse rides on it
	-- (step), so nothing that sets the level has to know of it.
	local bloomPx = L.cardH * 1.5
	local bloom = Shine.glowShape(root, math.round(bloomPx), Theme.Light.ray, 2, "fx_oven_glow")
	bloom.root.Position = UDim2.fromOffset(L.x, L.cardY)
	bloom.set(1, 1)
	local raysAt, edgeAt = 0, 0
	local function glory(n: number)
		raysAt, edgeAt = n, n
	end

	-- The title: one piece of house lettering per letter, as on its two sisters.
	local letters: { UIScale } = {}
	local titlePx = L.titlePx
	local titleW = Widgets.textWidth(o.scratch, TITLE, Theme.Font.display, titlePx)
	if titleW > L.titleMost then
		titlePx = math.max(18, math.floor(titlePx * L.titleMost / titleW))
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

	-- The benefit: a pizza, the gold +1, the coin that lands beside it, and what it is for.
	local reward = Ui.new("Frame", { Name = "Reward", BackgroundTransparency = 1, AnchorPoint = MIDDLE, Position = UDim2.fromOffset(L.cardW / 2, L.rewardY), Size = UDim2.fromOffset(L.cardW, L.rewardH), ZIndex = 4, Parent = holder })
	local number = Widgets.lettering(o.scratch, "+" .. o.coins, L.numberPx, Theme.Lettering.number, "Bonus")
	local labelW = Widgets.textWidth(o.scratch, BENEFIT, Theme.Font.display, L.labelPx)
	local coinPx = math.round(L.numberPx * 0.98) -- the cell; the coin fills most of it
	local gap = math.round(L.iconPx * 0.14)
	local wordsW = math.max(number.w + coinPx * 1.02, labelW)
	local left = (L.cardW - (L.iconPx + gap + wordsW)) / 2
	local iconAt = UDim2.fromOffset(left + L.iconPx / 2, L.rewardH / 2)
	local icon = Ui.new("Frame", { Name = "Icon", BackgroundTransparency = 1, AnchorPoint = MIDDLE, Position = iconAt, Size = UDim2.fromOffset(L.iconPx, L.iconPx), Visible = false, ZIndex = 3, Parent = reward })
	image("pizza_bake_regular", icon, 3, { ScaleType = Enum.ScaleType.Fit })
	local iconGrow = Motion.scale(icon)
	local iconGlow = Shine.glowShape(reward, math.round(L.iconPx * 1.9), WHITE, 1, "fx_oven_glow")
	iconGlow.root.Position = iconAt
	iconGlow.set(1, 1)
	local wordsX = left + L.iconPx + gap + math.max(0, (wordsW - number.w - coinPx * 1.02) / 2)
	local lineY = L.rewardH / 2 - L.labelPx * 0.62
	local numberAt = UDim2.fromOffset(wordsX + number.w / 2, lineY)
	number.root.Position = numberAt
	number.root.Visible = false
	number.root.ZIndex = 4
	number.root.Parent = reward
	local numberGrow = Motion.scale(number.root)
	local purse = Vector2.new(wordsX + number.w + coinPx * 0.48, lineY + L.numberPx * 0.05)
	local paid = image("tja_coin_sheet", reward, 5, { Name = "Paid", ImageRectSize = CELL, Position = UDim2.fromOffset(purse.X, purse.Y), Size = UDim2.fromOffset(coinPx, coinPx), Visible = false })
	local paidGrow = Motion.scale(paid)
	local label = Ui.text({ Name = "What", Text = BENEFIT, FontFace = Theme.Font.display, TextSize = L.labelPx, TextWrapped = false, TextTransparency = 1, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = MIDDLE, Position = UDim2.fromOffset(left + L.iconPx + gap + wordsW / 2, L.rewardH / 2 + L.numberPx * 0.49), Size = UDim2.fromOffset(labelW + 8, L.labelPx * 1.3), ZIndex = 4, Parent = reward })

	-- The coin emblem on the panel's top edge.
	local emblemAt = UDim2.fromOffset(L.cardW / 2, L.emblemY)
	local emblem = Ui.new("Frame", { Name = "Emblem", BackgroundTransparency = 1, AnchorPoint = MIDDLE, Position = emblemAt, Size = UDim2.fromOffset(L.emblemPx, L.emblemPx), Visible = false, ZIndex = 6, Parent = top })
	local crest = image("tja_emblem_coin", emblem, 6)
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
	-- Its word in the house lettering, at the size of a headline action (as on Counter Restored).
	button:setLabel("")
	local word = Widgets.lettering(o.scratch, "Continue", math.max(20, math.round(L.buttonH * 0.44)), Theme.Lettering.name, "Word")
	word.root.AnchorPoint = MIDDLE
	word.root.Position = UDim2.fromScale(0.5, 0.485)
	word.root.ZIndex = 3
	word.root.Parent = button.body

	-- The jar: from where it stands to its place across the panel.
	local restFoot = Vector2.new(L.x, L.jarY + (P.base - 0.5) * L.jar)
	local contact = image("fx_contact_shadow", root, 6, { Name = "Contact", ImageColor3 = Theme.Light.shadow, ImageTransparency = 1, Size = UDim2.fromOffset(L.jarW * 0.94, L.jarW * 0.12), Position = UDim2.fromOffset(L.x, restFoot.Y - L.jarW * 0.012) })
	local front = Ui.new("Frame", { Name = "Front", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 9, Parent = root })
	jar.root.ZIndex = 7
	jar.root.Parent = root
	local start, goal = o.from, { foot = restFoot, side = L.jar } :: Place
	local up, rise, big, squash, turn = 0, 0, 1, 0, 0 -- 0 where it stood, 1 at its place; px above it; scale; 1 flat; degrees
	local function place()
		local foot = start.foot:Lerp(goal.foot, up) + Vector2.new(0, (if leaving then 0 else sag) - rise)
		local side = (start.side + (goal.side - start.side) * up) * big
		jar.pose(foot, side, 1 + squash * 0.8, 1 - squash, turn)
	end
	place()
	local function point(at: { number }): UDim2
		local p = jar.at(at[1], at[2])
		return UDim2.fromOffset(p.X, p.Y)
	end

	-- A glint: the kit's star with a small answering one.
	local function glint(at: UDim2, px: number, delay: number)
		if reduced or hushed then
			return
		end
		Shine.twinkle(nil, front, { at = at, size = px, colour = Shine.WARM, halo = Shine.GOLD, z = 9, delay = delay, life = 0.6 })
		Shine.twinkle(nil, front, { at = at + UDim2.fromOffset(px * 0.42, -px * 0.36), size = px * 0.42, colour = WHITE, halo = Shine.GOLD, z = 9, delay = delay + 0.1, life = 0.45, spin = -40 })
	end
	-- The jar gives, and rings out: how flat, how far over.
	local function wobble(flat: number, over: number, life: number)
		local at = Motion.now()
		run("wobble", life, function(p)
			local t = Motion.now() - at
			squash = flat * MotionPlan.ring(t, 3.4, 6.5) * (1 - p)
			turn = over * MotionPlan.ring(t + 0.07, 3.1, 5.5) * (1 - p)
		end, function()
			squash, turn = 0, 0
		end)
	end

	-- The burst: the jar's own shape in light, three times over, out through the room.
	local function echo(delay: number, colour: Color3, to: number, peak: number, life: number)
		local side = L.jar * P.glowScale
		local shape = image("tja_jar_glow", root, 4, { Name = "Echo", ImageRectSize = Vector2.new(512, 512), ImageColor3 = colour, ImageTransparency = 1 })
		run(shape, delay + life, function(p)
			local q = math.clamp((p * (delay + life) - delay) / life, 0, 1)
			local s = side * (1 + (to - 1) * MotionPlan.easeOut(q))
			local at = jar.at(0.5, 0.5)
			shape.Position = UDim2.fromOffset(at.X, at.Y)
			shape.Size = UDim2.fromOffset(s, s)
			shape.Rotation = turn
			shape.ImageTransparency = if q <= 0 then 1 else 1 - (1 - peak) * (1 - q) ^ 1.5
		end, function()
			shape:Destroy()
		end)
	end
	-- Coins thrown out of it: they turn end over end on their arcs; a few come at the player.
	local function spray(at: Vector2, count: number, reach: number, px: number, seed: number, near: number)
		if reduced or hushed then
			return
		end
		local rng = Random.new(seed)
		for i = 1, count do
			local close = i <= near
			local a = math.rad(-90 + (i - 0.5 - count / 2) * (250 / count) + rng:NextNumber(-10, 10))
			local far = reach * rng:NextNumber(0.75, 1.15) * (if close then 1.5 else 1)
			local life = rng:NextNumber(0.85, 1.15)
			local spin, phase = rng:NextNumber(1.4, 2.6) * (if rng:NextNumber() < 0.5 then -1 else 1), rng:NextNumber()
			local size = px * rng:NextNumber(0.75, 1.1)
			local coin = image("tja_coin_sheet", if close then front else root, if close then 9 else 4, { Name = "Spray", ImageRectSize = CELL, Rotation = rng:NextNumber(-40, 40) })
			run(coin, life, function(q)
				local e = MotionPlan.easeOut(q)
				local s = size * (0.4 + 0.6 * math.min(1, q * 6)) * (if close then 1 + 1.3 * q else 1 - 0.15 * q)
				coin.Position = UDim2.fromOffset(at.X + math.cos(a) * far * e, at.Y + math.sin(a) * far * e + reach * 0.95 * q * q)
				coin.Size = UDim2.fromOffset(s, s)
				coin.ImageRectOffset = Vector2.new(TipJarPlan.cell(TipJarPlan.frame(phase + spin * q)))
				coin.ImageTransparency = math.clamp((q - 0.72) / 0.28, 0, 1)
			end, function()
				coin:Destroy()
			end)
		end
	end
	-- A puff off the panel where the jar comes down (the kitchen's own flour).
	local function puff(at: UDim2, wide: number, flip: boolean)
		if reduced or hushed or not Art.has("fx_flour_puff_sheet") then
			return
		end
		local m = Assets.Meta.fxPuff
		local cell = Vector2.new(m.width / m.cols, m.height / m.rows)
		local tall = wide * cell.Y / cell.X
		local cloud = image("fx_flour_puff_sheet", root, 6, { Name = "Puff", Position = at - UDim2.fromOffset(0, (m.ground - 0.5) * tall), Size = UDim2.fromOffset(wide, tall), ImageRectSize = if flip then Vector2.new(-cell.X, cell.Y) else cell })
		run(cloud, m.frame * m.frames, function(p)
			local n = math.min(m.frames - 1, math.floor(p * m.frames))
			cloud.ImageRectOffset = Vector2.new((n % m.cols + (if flip then 1 else 0)) * cell.X, (n // m.cols) * cell.Y)
			cloud.ImageTransparency = 0.12 + 0.88 * math.clamp((p - 0.6) / 0.4, 0, 1)
		end, function()
			cloud:Destroy()
		end)
	end

	-- The air behind the panel is full of the wipe's soap bubbles, near and far, a coin in every
	-- third. The panel's arrival throws them out from behind it; then they rise, sway and swell on
	-- one slow pulse for as long as it is up. Under a finger one pops and pays a clink, each a note
	-- higher (as the counter's do).
	local C = TipJarPlan.CARD
	type Drift = { gui: Frame, scale: UIScale, coin: ImageLabel?, px: number, lane: number, level: number, near: number, speed: number, phase: number, popped: number, x: number, y: number, shown: boolean }
	local drifts: { Drift } = {}
	local thrown = math.huge -- when the panel's arrival threw them
	for i = 1, if reduced or not Art.has("rst_bubble") then 0 elseif L.compact then 15 else 24 do
		local lane, level, near, rich = TipJarPlan.bubble(i)
		local px = math.max(if rich then 40 else 18, ((if rich then 80 else 44) + 70 * near * near) * math.max(0.62, S * 1.05))
		local g = Ui.new("Frame", { Name = "Bubble", BackgroundTransparency = 1, AnchorPoint = MIDDLE, Size = UDim2.fromOffset(px, px), Visible = false, ZIndex = if near > 0.5 then 3 else 2, Parent = drift })
		local coin = if rich then image("tja_coin_sheet", g, 1, { Name = "Coin", Size = UDim2.fromScale(0.62, 0.62), ImageRectSize = CELL }) else nil
		image("rst_bubble", g, 2, { ImageTransparency = if rich then 0 else 0.5 - 0.45 * near })
		table.insert(drifts, { gui = g, scale = Motion.scale(g), coin = coin, px = px, lane = lane, level = level, near = near, speed = (20 + 34 * near) * math.max(0.5, S), phase = i * 1.7, popped = -1, x = 0, y = 0, shown = false })
	end
	local popRun, popAt = 0, 0
	-- How far up its lap a bubble is at `now`, and which lap that is.
	local function lapOf(b: Drift, now: number): (number, number)
		local span = view.Y + b.px * 2
		local gone = b.level * span + (now - thrown) * b.speed
		return gone % span, math.floor(gone / span)
	end
	local function floatUp(now: number)
		local age = now - thrown
		for _, b in drifts do
			local gone, lap = lapOf(b, now)
			b.shown = age > 0 and lap ~= b.popped
			b.gui.Visible = b.shown
			if b.shown then
				local x = b.lane * view.X + math.sin(b.phase + now * 0.8) * (6 + 12 * b.near) * S
				local y = view.Y + b.px - gone
				-- Out from behind the panel first, the near ones a little later.
				local p = math.clamp((age - 0.12 * b.near) / C.thrown, 0, 1)
				local out = 1 - (1 - p) ^ 3
				b.x, b.y = L.x + (x - L.x) * out, L.cardY + (y - L.cardY) * out
				b.gui.Position = UDim2.fromOffset(b.x, b.y)
				local away = (Vector2.new(b.x, b.y) - Vector2.new(L.x, L.cardY)).Magnitude / S
				b.scale.Scale = (0.3 + 0.7 * MotionPlan.sprung(math.max(0, age - 0.12 * b.near), MotionPlan.SPRING.settle)) * (1 + C.swell * TipJarPlan.pulse(now, away))
				if b.coin then
					b.coin.ImageRectOffset = Vector2.new(TipJarPlan.cell(TipJarPlan.frame(b.phase + now * 0.16)))
				end
			end
		end
	end
	local function popBubble(at: Vector2): boolean
		local now = Motion.now()
		for _, b in drifts do
			if b.shown and (Vector2.new(b.x, b.y) - at).Magnitude <= b.px / 2 + RestorePlan.POP.reach + 4 then
				b.popped = select(2, lapOf(b, now))
				b.shown = false
				b.gui.Visible = false
				popRun = if now - popAt > RestorePlan.POP.quiet then 1 else popRun + 1
				popAt = now
				cue("clink", RestorePlan.popPitch(popRun))
				o.buzz("tick")
				local where = UDim2.fromOffset(b.x, b.y)
				Shine.ring(nil, drift, { at = where, from = b.px * 0.7, to = b.px * 1.5, life = 0.28, colour = WHITE, peak = 0.3, z = 4 })
				Shine.twinkle(nil, drift, { at = where, size = b.px * 0.9, colour = Shine.WARM, halo = Shine.GOLD, z = 5, life = 0.4 })
				if b.coin then
					spray(Vector2.new(b.x, b.y), 1, 70 * S, b.px * 0.62, popRun, 0)
				end
				return true
			end
		end
		return false
	end
	local restGlory = M.gloryRest

	-- One of the jar's four coins: out from behind the emblem, end over end, through the mouth.
	local function drop(i: number, instant: boolean)
		local coin = TipJarPlan.COINS[i]
		if instant or reduced then
			jar.rest(i, 0)
			return
		end
		local last = coin.order == #TipJarPlan.COINS
		-- The emblem gives it: a small hop as each one leaves from behind it.
		pop(emblemGrow, 1, 1.09, 0.26)
		run("coin" .. i, T.coinFall, function(p)
			-- It arrives showing the face it will rest on.
			jar.fall(i, p, 1.5 * (1 - p))
		end, function()
			jar.rest(i, 0)
			if hushed then
				return
			end
			cue("clink", TipJarPlan.CLINK[coin.order])
			o.buzz(if last then "done" else "tick")
			wobble(if last then 0.055 else 0.03, (if coin.x < 0.5 then -1 else 1) * (if last then 0 else 1.5), 0.6)
			run("hop" .. i, 0.26, function(p)
				jar.rest(i, 0.035 * math.sin(math.pi * p) * (1 - p))
			end)
			local px = if last then 120 * S else 72 * S
			Shine.burst(nil, front, { at = point({ coin.x, coin.y }), count = if last then 9 else 4, from = 16 * S, to = (if last then 190 else 110) * S, size = math.max(14, px * 0.5), colours = { Shine.GOLD, Shine.WARM }, halo = Shine.GOLD, z = 9, seed = 60 + i, life = 0.5, stagger = 0.04 })
			if last then
				run("flash", 0.2, function(p)
					jar.flash(0.22 * (1 - p) ^ 2)
				end)
				run("surge", 0.6, function(p)
					glory(1 + 0.35 * (1 - p))
				end)
				glint(point({ coin.x + 0.06, coin.y - 0.07 }), math.max(26, 110 * S), 0.04)
			end
		end)
	end

	-- ------------------------------------------------------------------------------ the beats
	-- Each runs once at its time. `instant`: a tap asked for the resting frame, so the beat only
	-- sets how things end.
	type Beat = { at: number, run: (instant: boolean) -> () }
	local beats: { Beat } = {
		-- The light crosses the clean glass.
		{ at = T.shine, run = function(instant)
			if instant or reduced then
				return
			end
			cue("shine")
			run("shine", T.shineFor, function(p)
				jar.light(MotionPlan.easeInOut(p), 0.8 * math.sin(math.pi * math.clamp(p, 0.02, 0.98)) ^ 0.6)
			end, function()
				jar.light(1, 0)
			end)
			for i, spot in { P.rimL, P.windowL, P.windowR } do
				glint(point(spot), math.max(24, 96 * S), T.shineFor * (0.1 + 0.7 * spot[1]) + (i - 1) * 0.01)
			end
		end },
		{ at = T.room, run = function(instant)
			run("room", if instant then 0 else T.roomFor, function(p)
				o.soft(MotionPlan.easeInOut(p))
			end)
		end },
		-- It gathers itself: low and trembling, the light running into it.
		{ at = T.crouch, run = function(instant)
			if instant or reduced then
				return
			end
			cue("crouch")
			local reach = jar.root.AbsoluteSize.X
			Shine.burst(nil, front, { at = point({ 0.5, 0.55 }), count = if L.compact then 8 else 12, from = reach * 0.95, to = reach * 0.16, size = math.max(16, 54 * S), colours = { Shine.GOLD, Shine.WARM }, halo = Shine.GOLD, z = 9, seed = 12, life = (T.burst - T.crouch) * 1.15, stagger = 0.03 })
			run("gather", T.burst - T.crouch, function(p)
				squash = 0.16 * MotionPlan.easeOut(p)
				turn = 2.2 * p * math.sin(p * 34)
				jar.halo(0.5 + 0.5 * p)
			end)
		end },
		-- And goes off.
		{ at = T.burst, run = function(instant)
			jar.halo(0.95)
			if instant or reduced then
				return
			end
			cue("burst")
			cue("boom")
			o.buzz("done")
			o.punch(1)
			local here = jar.at(0.5, 0.55)
			local side = jar.root.AbsoluteSize.X
			run("flash", 0.42, function(p)
				jar.flash((1 - p) ^ 1.6)
			end)
			echo(0, Theme.Light.flash, 2.1, 0.05, 0.5)
			echo(0.07, Theme.Light.gold, 2.7, 0.1, 0.62)
			echo(0.15, Theme.Light.ray, 3.4, 0.25, 0.72)
			Shine.flare(nil, root, { at = UDim2.fromOffset(here.X, here.Y), size = side * 1.5, from = 0.5, to = 2.6, life = 0.8, art = "fx_oven_glow", peak = 0.05, z = 3 })
			Shine.ring(nil, root, { at = UDim2.fromOffset(here.X, here.Y), from = side * 0.7, to = side * 3.2, life = 0.6, colour = Shine.GOLD, peak = 0.05, z = 4 })
			Shine.burst(nil, front, { at = UDim2.fromOffset(here.X, here.Y), count = if L.compact then 8 else 12, from = side * 0.35, to = side * 1.15, size = math.max(20, 84 * S), colours = { Shine.WARM, Shine.GOLD }, halo = Shine.GOLD, z = 9, seed = 5, life = 0.7, stagger = 0.08 })
			spray(here, if L.compact then 9 else 14, side * 1.05, 118 * S, 21, if L.compact then 2 else 3)
			run("glory", 0.3, function(p)
				raysAt = 1.5 * MotionPlan.easeOut(p)
			end)
			-- Up it goes, right at the player, and hangs there while the panel comes in behind it.
			local at = Motion.now()
			run("air", T.land - T.burst, function(p)
				local t = Motion.now() - at
				up = MotionPlan.spring(t, 1.5, 0.75)
				local away = math.clamp(p / 0.2, 0, 1)
				local fall = math.clamp((p - 0.8) / 0.2, 0, 1)
				rise = 34 * S * (MotionPlan.easeOut(away) + 0.1 * math.sin(t * 7)) * (1 - fall * fall)
				-- At the player first, then back over the panel, a little small: the title has its
				-- room while the jar hangs, and the landing comes forward.
				local lunge = math.exp(-((p - 0.17) / 0.12) ^ 2)
				big = 1 + 0.2 * lunge - 0.11 * math.clamp((p - 0.3) / 0.25, 0, 1) * (1 - fall * fall)
				squash = 0.16 * MotionPlan.ring(t, 2.6, 7) - 0.05 * fall
				turn = -6 * MotionPlan.ring(t + 0.1, 1.5, 3.2) * (1 - fall)
			end, function()
				up, rise, big, squash, turn = 1, 0, 1, 0, 0
			end)
		end },
		-- The panel springs in behind.
		{ at = T.card, run = function(instant)
			holder.Visible, top.Visible = true, true
			if instant or reduced then
				up, rise, big, squash, turn = 1, 0, 1, 0, 0
				jar.shade(P.shade)
				contact.ImageTransparency = 1 - P.contact
				glory(restGlory)
				return
			end
			local at = Motion.now()
			run(cardGrow, 1.05, function(_p)
				local t = Motion.now() - at
				local grown = MotionPlan.sprung(t, MotionPlan.SPRING.settle)
				cardGrow.Scale = C.from + (1 - C.from) * grown
				topGrow.Scale = cardGrow.Scale
				lift = C.rise * S * (1 - grown)
				holder.Rotation = C.tilt * (1 - MotionPlan.sprung(t, MotionPlan.SPRING.wobble))
				top.Rotation = holder.Rotation
			end, function()
				cardGrow.Scale, topGrow.Scale, holder.Rotation, top.Rotation, lift = 1, 1, 0, 0, 0
			end)
			run(paper, M.panelFade, function(p)
				paper.ImageTransparency = 1 - p
			end)
			run("shade", 0.4, function(p)
				jar.shade(P.shade * p)
			end)
			run("glory", M.gloryIn, function(p)
				raysAt = 1.5 - 0.5 * p
				edgeAt = MotionPlan.easeOut(p)
			end)
			Shine.sheen(nil, holder, { delay = 0.3, life = 0.75, peak = 0.5, inset = Vector2.new(6 * slice, 6 * slice), corner = UDim.new(0, math.round(40 * slice)), colour = WHITE, z = 3, angle = 24 })
		end },
		-- It is here: its sound, the confetti and the bubbles, all on the beat its spring fills out.
		{ at = T.arrive, run = function(instant)
			thrown = if instant then Motion.now() - 2 else Motion.now()
			if instant or reduced then
				return
			end
			cue("card")
			cue("cheer")
			o.buzz("done")
			o.punch(0.3)
			-- Out over the room on both sides of a narrow panel, so its throw goes by the screen.
			local k = view.X / 1104
			local line = L.cardY - L.cardH * 0.28
			Shine.confetti(nil, root, { at = UDim2.fromOffset(L.x, line), width = L.cardW, count = if L.compact then 40 else 60, speed = M.confettiSpeed * k * 1.5, drag = M.confettiDrag, fall = M.confettiFall * math.max(0.55, S * 1.15), size = math.max(13, M.confettiSize * S * 1.95), life = M.confettiLife * C.confetti, back = 4, front = 8, frontShare = 0.2, seed = 23, room = line + inset - 8 })
			Shine.ring(nil, root, { at = UDim2.fromOffset(L.x, L.cardY), from = L.cardW * 0.9, to = L.cardH * 1.7, life = 0.6, colour = Shine.WARM, peak = 0.25, z = 3 })
		end },
		-- The coin emblem spins in.
		{ at = T.emblem, run = function(instant)
			emblem.Visible = true
			if instant or reduced then
				return
			end
			cue("pop")
			local px = L.emblemPx
			pop(emblemGrow, M.emblemFrom, M.emblemPeak, M.emblemStamp)
			run("spin", 0.7, function(p)
				local width, shade = MotionPlan.flip(p, 2)
				crest.Size = UDim2.fromScale(width, 1)
				crest.ImageColor3 = WHITE:Lerp(Theme.Lettering.number.side, shade)
			end, function()
				crest.Size = UDim2.fromScale(1, 1)
				crest.ImageColor3 = WHITE
			end)
			Shine.ring(nil, holder, { at = emblemAt, from = px * 0.8, to = px * 1.9, life = 0.5, colour = Shine.GOLD, peak = 0.1, z = 3, delay = 0.12 })
			Shine.flare(nil, holder, { at = emblemAt, size = px * 1.9, from = 0.5, to = 1.7, life = M.flare, art = "fx_oven_glow", peak = 0.12, z = 3, delay = 0.08 })
			glint(UDim2.fromOffset(L.x + px * 0.26, L.cardY - L.cardH / 2 + L.emblemY - px * 0.28), math.max(22, px * 0.55), 0.42)
		end },
		{ at = T.title, run = function(instant)
			for i, grow in letters do
				local letter = grow.Parent :: Frame
				if instant or reduced then
					letter.Visible = true
					grow.Scale = 1
				else
					run(Motion.keyOf(letter, "arrive"), (i - 1) * T.letterGap, function(_p) end, function()
						letter.Visible = true
						pop(grow, 0.4, 1.3, 0.26)
					end)
				end
			end
		end },
		-- The jar comes down on the panel, with its weight.
		{ at = T.land, run = function(instant)
			up, rise, big = 1, 0, 1
			contact.ImageTransparency = 1 - P.contact
			if instant or reduced then
				return
			end
			cue("land")
			o.buzz("done")
			o.punch(0.35)
			wobble(0.17, 2.4, 0.95)
			local at = Motion.now()
			run("sag", 0.6, function(p)
				sag = 13 * S * MotionPlan.ring(Motion.now() - at + 0.03, 3, 6) * (1 - p)
			end, function()
				sag = 0
			end)
			run("flash", 0.24, function(p)
				jar.flash(0.3 * (1 - p) ^ 2)
			end)
			run("surge", 0.8, function(p)
				glory(1 + 0.45 * math.sin(math.pi * math.min(1, p * 1.2)) * (1 - p))
			end)
			local wide = L.jarW * 0.42
			puff(UDim2.fromOffset(L.x - L.jarW * 0.47, restFoot.Y + 4 * S), wide, false)
			puff(UDim2.fromOffset(L.x + L.jarW * 0.47, restFoot.Y + 4 * S), wide, true)
			for i, spot in { P.rimL, P.rimR } do
				Shine.burst(nil, front, { at = point(spot), count = 5, from = 20 * S, to = 150 * S, size = math.max(16, 58 * S), colours = { Shine.GOLD, Shine.WARM }, halo = Shine.GOLD, z = 9, seed = 40 + i, life = 0.6, stagger = 0.08, angle = if i == 1 then -150 else -30 })
			end
		end },
		-- The coins drop in, then the benefit; their beats are put in their places below.
		{ at = T.reward, run = function(instant)
			icon.Visible = true
			number.root.Visible = true
			label.TextTransparency = 0
			if instant or reduced then
				return
			end
			cue("reward")
			pop(iconGrow, 0.3, 1.2, 0.42)
			run(icon, 0.42, function(p)
				icon.Rotation = MotionPlan.tilt(p, 40)
			end)
			number.root.Visible = false
			after(0.12, function()
				number.root.Visible = true
				pop(numberGrow, 0.4, 1.2, 0.3)
			end)
			run(label, 0.34, function(p)
				label.TextTransparency = 1 - math.clamp(p * 1.6 - 0.6, 0, 1)
			end)
			run("glow", 0.3, function(p)
				iconGlow.set(1, 1 - 0.45 * p)
			end)
		end },
		-- One coin jumps out of the jar for it...
		{ at = T.hop, run = function(instant)
			if instant or reduced then
				return
			end
			cue("hop")
			wobble(-0.045, 0, 0.5)
			local from = jar.at(P.mouth[1], P.mouth[2] + 0.02)
			local to = Vector2.new(L.x - L.cardW / 2 + purse.X, L.cardY - L.cardH / 2 + L.rewardY - L.rewardH / 2 + purse.Y)
			local big0 = L.jar * TipJarPlan.COINS[4].wide / SHEET.coin
			local big1 = coinPx
			local coin = image("tja_coin_sheet", front, 8, { Name = "Hop", ImageRectSize = CELL })
			run("hopper", T.hopFor, function(p)
				local x = from.X + (to.X - from.X) * MotionPlan.easeInOut(p) + L.jarW * 0.34 * math.sin(math.pi * p)
				local y = from.Y - 0.3 * L.jar * math.sin(math.pi * math.min(1, p * 2.4)) * (if p < 0.417 then 1 else 0) + (to.Y - from.Y) * math.clamp((p - 0.2) / 0.8, 0, 1) ^ 2
				local s = big0 + (big1 - big0) * p
				coin.Position = UDim2.fromOffset(x, y)
				coin.Size = UDim2.fromOffset(s, s)
				coin.ImageRectOffset = Vector2.new(TipJarPlan.cell(TipJarPlan.frame(2 * (1 - p))))
			end, function()
				coin:Destroy()
			end)
		end },
		-- ...and lands beside the +1.
		{ at = T.payoff, run = function(instant)
			paid.Visible = true
			cue("payoff")
			if instant or reduced then
				iconGlow.set(1, 0.6)
				return
			end
			o.buzz("done")
			local px = L.numberPx
			pop(paidGrow, 1.35, 0.9, 0.34)
			pop(numberGrow, 1.02, 1.3, 0.46)
			pop(iconGrow, 1, 1.12, 0.4)
			local at = UDim2.fromOffset(purse.X, purse.Y)
			Shine.flare(nil, reward, { at = at, size = px * 2.4, from = 0.6, to = 1.9, life = 0.7, art = "fx_oven_glow", peak = 0.08, z = 1 })
			Shine.ring(nil, reward, { at = at, from = px * 0.9, to = px * 3, life = 0.5, colour = Shine.GOLD, peak = 0.05, z = 2 })
			Shine.burst(nil, reward, { at = at, count = 10, from = px * 0.5, to = px * 1.7, size = math.max(16, px * 0.52), colours = { Shine.GOLD, Shine.WARM, Shine.GOLD }, halo = Shine.GOLD, z = 7, seed = 7, life = 0.55, stagger = 0.06 })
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
				jar.halo(0.95 - 0.3 * p)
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
	for i, coin in TipJarPlan.COINS do
		table.insert(beats, { at = TipJarPlan.dropAt(coin.order), run = function(instant)
			drop(i, instant)
		end })
	end
	table.sort(beats, function(a, b)
		return a.at < b.at
	end)

	-- At rest: something small now and then, never all at once.
	local idle = {
		{ first = 1.4, every = 3.8, run = function()
			Motion.pop(button.press, 1, 1.04, 0.3)
			Shine.sheen(nil, button.body, { life = 0.6, peak = 0.35, inset = Vector2.new(L.buttonH * 0.1, L.buttonH * 0.12), corner = UDim.new(0.5, 0), colour = Shine.WARM, z = 2, angle = 24 })
		end },
		{ first = 2.2, every = 6.2, run = function()
			run("polish", 1, function(p)
				jar.polish(math.clamp(MotionPlan.easeInOut(p), 0.001, 0.999))
			end, function()
				jar.polish(0)
			end)
			glint(point(P.windowL), math.max(24, 78 * S), 0.3)
			glint(point(P.rimR), math.max(24, 78 * S), 0.62)
		end },
		-- The big coin flips in the jar.
		{ first = 4, every = 7.4, run = function()
			run("flip", 0.62, function(p)
				jar.flip(4, 0.17 * math.sin(math.pi * p), p)
			end, function()
				jar.rest(4, 0)
				if not hushed and not leaving then
					cue("clink", 1)
					wobble(0.028, 1.2, 0.5)
					glint(point({ TipJarPlan.COINS[4].x + 0.06, TipJarPlan.COINS[4].y - 0.07 }), math.max(24, 70 * S), 0)
				end
			end)
		end },
		{ first = 5.6, every = 8.2, run = function()
			Motion.pop(emblemGrow, 1, 1.07, 0.36)
			run("spin", 0.8, function(p)
				local width, shade = MotionPlan.flip(p, 1)
				crest.Size = UDim2.fromScale(width, 1)
				crest.ImageColor3 = WHITE:Lerp(Theme.Lettering.number.side, shade)
			end)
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
		holder.Position = UDim2.fromOffset(L.x, L.cardY + sag + lift)
		top.Position = holder.Position
		contact.Position = UDim2.fromOffset(L.x, restFoot.Y - L.jarW * 0.012 + sag)
		place()
		local beat = 1 + C.glow * TipJarPlan.pulse(now, 0)
		rays.setLevel(raysAt * beat)
		edge.setLevel(edgeAt * beat)
		bloom.set(1 + 0.6 * (beat - 1), 1 - 0.5 * math.min(1, edgeAt) * beat)
		rays.setTurn(MotionPlan.raysTurn(now, if t > T.burst then t - T.burst else math.huge) % 360)
		floatUp(now)
	end

	-- A tap: straight to the resting frame.
	local function skip()
		if rested or leaving or closed or Motion.now() - began < T.card then
			return
		end
		hushed = true
		settleAll()
		while fired < #beats do
			fired += 1
			beats[fired].run(true)
		end
		settleAll()
		cardGrow.Scale, topGrow.Scale = 1, 1
		up, rise, big, squash, turn, sag, lift = 1, 0, 1, 0, 0, 0, 0
		jar.light(1, 0)
		jar.flash(0)
		hushed = false
		cue("payoff")
	end

	-- Continue: the panel goes, and the jar flies to its own place at the end of the counter.
	function leave()
		if leaving or closed then
			return
		end
		settleAll()
		leaving = true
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
		cue("home")
		Motion.fader(holder):out(0.2)
		Motion.fader(top):out(0.2)
		jar.polish(0)
		contact.ImageTransparency = 1
		run(cardGrow, 0.24, function(p)
			cardGrow.Scale = 1 - 0.12 * p * p
			topGrow.Scale = cardGrow.Scale
		end, function()
			holder.Visible, top.Visible = false, false
		end)
		run("glory", 0.24, function(p)
			glory(restGlory * (1 - p))
			jar.halo(0.65 * (1 - p))
		end)
		start, goal, up = { foot = restFoot, side = L.jar }, o.home(), 0
		run("flight", T.home, function(p)
			goal = o.home()
			up = MotionPlan.easeInOut(p)
			-- Over in an arc, leaning into it, and down on its foot.
			rise = 0.14 * view.Y * math.sin(math.pi * math.min(1, p * 1.02))
			squash = -0.08 * math.sin(math.pi * p)
			turn = 15 * math.sin(math.pi * p)
			jar.shade(P.shade * (1 - p))
			o.soft(1 - math.clamp((p - 0.15) / 0.75, 0, 1))
			for _, b in drifts do
				for _, part in b.gui:GetChildren() do
					if part:IsA("ImageLabel") then
						part.ImageTransparency = p
					end
				end
			end
		end, function()
			-- The room's own jar is under the picture, which thins away over it.
			up, rise, squash, turn = 1, 0, 0, 0
			o.world(true)
			cue("set")
			o.buzz("tick")
			local at = goal.foot
			local wide = goal.side
			puff(UDim2.fromOffset(at.X - wide * 0.34, at.Y), wide * 0.6, false)
			puff(UDim2.fromOffset(at.X + wide * 0.34, at.Y), wide * 0.6, true)
			Shine.ring(nil, front, { at = UDim2.fromOffset(at.X, at.Y - wide * 0.4), from = wide * 0.7, to = wide * 1.8, life = 0.45, colour = Shine.GOLD, peak = 0.15, z = 8 })
			Shine.burst(nil, front, { at = UDim2.fromOffset(at.X, at.Y - wide * 0.45), count = 7, from = wide * 0.4, to = wide * 0.95, size = math.max(18, 56 * S), colours = { Shine.GOLD, Shine.WARM }, halo = Shine.GOLD, z = 9, seed = 71, life = 0.6, stagger = 0.08 })
			local when = Motion.now()
			run("set", T.homeHold, function(p)
				squash = 0.13 * MotionPlan.ring(Motion.now() - when, 3.4, 9)
				jar.fade(math.clamp((p - 0.45) / 0.35, 0, 1))
			end, done)
		end)
	end

	local press = veil.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			if not popBubble(Vector2.new(input.Position.X, input.Position.Y) - root.AbsolutePosition) then
				skip()
			end
		end
	end)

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
			press:Disconnect()
			for key in table.clone(keys) do
				Motion.stop(key)
			end
			root:Destroy()
		end,
	}
end

return TipJarReveal
