--!strict
-- The awning restoration's celebration (Lawson, 28 Dec 2026: "the freshly restored awning is the
-- hero. The player should feel pride and delight before reading any number"). The sister of
-- RestoreReveal: the same cream panel, chocolate lettering set letter by letter, gold number, red
-- button, warm blurred room, rays and confetti, on one clock.
--
-- That clock starts when the cord lets go (AwningPlan.REVEAL, his beats): the cloth springs up to
-- the bar, falls open from the cord's side with a bounce, light sweeps over it and the last leaves
-- scatter from under the light; the burst, and the card lands behind it; the title letter by
-- letter; a gust runs through the cloth and it settles on the card; the benefit; the light goes to
-- Continue. Continue hangs the awning back over the window. Continue answers from the moment the
-- card lands; a tap anywhere else goes straight to the resting frame.
--
-- Art: the cloth is AwningCloth's (the approved model, rendered); awn_emblem and awn_leaves are
-- Astra's. Until the emblem is uploaded the shop's own awning picture stands in its place.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Art = require(ReplicatedStorage.Shared.Art)
local Assets = require(ReplicatedStorage.Shared.Assets)
local AwningCloth = require(script.Parent.AwningCloth)
local AwningParty = require(script.Parent.AwningParty)
local AwningPlan = require(script.Parent.AwningPlan)
local Motion = require(script.Parent.Motion)
local MotionPlan = require(script.Parent.MotionPlan)
local Shine = require(script.Parent.Shine)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)
local Widgets = require(script.Parent.Widgets)

local AwningReveal = {}

local TITLE = "AWNING RESTORED!"
local WHITE = Theme.Colour.white
local HALF = UDim2.fromScale(0.5, 0.5)
local MIDDLE = Vector2.new(0.5, 0.5)
AwningReveal.PICTURES = { "rst_bubble", "fx_party_bubbles", "fx_confetti_atlas", "awn_emblem", "awn_leaves", "ar68_day_team", "ar66_fx_dust", "ui_panel_summary", "fx_oven_glow", "fx_sparkle", "fx_select_ring", "fx_contact_shadow", "ui_button_primary_idle", "ui_button_primary_pressed" }

export type Options = {
	parent: GuiObject, -- a layer that fills the screen
	scratch: TextLabel,
	cloth: AwningCloth.Cloth, -- the awning on screen; it is lifted from where it hangs
	cord: AwningCloth.Cord,
	cordAt: (t: number) -> (), -- the scene keeps the cord on its corner
	pull: number, -- how far the cord was down when it let go
	guests: number,
	reduced: boolean,
	home: () -> (number, number, number), -- where it hangs over the window: middle and width
	soften: (n: number) -> (), -- the room behind: 0 as the scene has it, 1 soft for the card, its camera back out
	puff: (at: Vector2, dx: number, dy: number, px: number, life: number, z: number?) -> (),
	cue: (name: string, step: number?) -> (),
	buzz: (kind: string) -> (),
	onClose: () -> (),
}
export type Card = { step: (now: number) -> (), skip: () -> (), go: () -> (), destroy: () -> (), rested: () -> boolean, t: () -> number }

local function image(name: string, parent: Instance, z: number, props: { [string]: any }?): ImageLabel
	local made = Ui.new("ImageLabel", { Name = name, BackgroundTransparency = 1, AnchorPoint = MIDDLE, Position = HALF, Size = UDim2.fromScale(1, 1), ZIndex = z, Parent = parent })
	for k, v in props or {} do
		made[k] = v
	end
	Art.apply(made, name)
	return made
end

function AwningReveal.show(o: Options): Card
	local T = AwningPlan.REVEAL
	local M = MotionPlan.T
	local P = AwningPlan.PICTURE
	local cloth = o.cloth
	local reduced = o.reduced
	local view = o.parent.AbsoluteSize
	local inset = GuiService:GetGuiInset().Y
	local L = AwningPlan.cardLayout(view.X, view.Y, inset)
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
	-- The room: warmed, never darkened, and out of focus. The veil runs past the safe area.
	local veil = Ui.new("TextButton", { Name = "Veil", Text = "", AutoButtonColor = false, BackgroundColor3 = Theme.Light.warmRoom, BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(-200, -200), Size = UDim2.new(1, 400, 1, 400), ZIndex = 1, Parent = root })
	local function room(n: number)
		o.soften(n)
		veil.BackgroundTransparency = 1 - (Theme.Light.warmRoomStrength + 0.12) * n
	end

	local heroRest = UDim2.fromOffset(L.x, L.heroY)
	local rays = Shine.rays(root, { at = heroRest, radius = L.cardH * 0.9, count = 16, colour = Theme.Light.ray, opacity = 0.42, width = 0.11, z = 2 })
	rays.setLevel(0)
	local party = AwningParty.new(root, L, view, inset, reduced)

	-- The panel, behind the awning.
	local holder = Ui.new("Frame", { Name = "Card", BackgroundTransparency = 1, AnchorPoint = MIDDLE, Position = UDim2.fromOffset(L.x, L.cardY), Size = UDim2.fromOffset(L.cardW, L.cardH), Visible = false, ZIndex = 5, Parent = root })
	local cardGrow = Motion.scale(holder)
	-- The emblem and the headline ride on their own sheet over the awning's gold light.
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

	-- The title: one piece of house lettering per letter.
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

	-- The reward: the guests, the gold number and what it is, over the awning's gold light, which
	-- lay on the guests' faces. The shop's own words for it.
	local benefit = if o.guests == 1 then "Guest per Shift" else "Guests per Shift"
	local reward = Ui.new("Frame", { Name = "Reward", BackgroundTransparency = 1, AnchorPoint = MIDDLE, Position = UDim2.fromOffset(L.cardW / 2, L.rewardY), Size = UDim2.fromOffset(L.cardW, L.rewardH), ZIndex = 4, Parent = top })
	-- Its light stays on the card, behind the awning: in front it washed out the hem and Continue.
	local lit = Ui.new("Frame", { Name = "RewardLight", BackgroundTransparency = 1, AnchorPoint = MIDDLE, Position = reward.Position, Size = reward.Size, ZIndex = 3, Parent = holder })
	local number = Widgets.lettering(o.scratch, "+" .. o.guests, L.numberPx, Theme.Lettering.number, "Bonus")
	local labelW = Widgets.textWidth(o.scratch, benefit, Theme.Font.display, L.labelPx)
	local gap = math.round(L.rewardH * 0.14)
	local iconW = math.round(L.iconPx * 1.2)
	local left = (L.cardW - (iconW + gap + number.w + gap * 0.6 + labelW)) / 2
	local iconAt = UDim2.fromOffset(left + iconW / 2, L.rewardH / 2)
	local icon = Ui.new("Frame", { Name = "Icon", BackgroundTransparency = 1, AnchorPoint = MIDDLE, Position = iconAt, Size = UDim2.fromOffset(iconW, iconW), Visible = false, ZIndex = 3, Parent = reward })
	image("ar68_day_team", icon, 3, { ScaleType = Enum.ScaleType.Fit })
	local iconGrow = Motion.scale(icon)
	local iconGlow = Shine.glowShape(reward, math.round(L.iconPx * 2), WHITE, 1, "fx_oven_glow")
	iconGlow.root.Position = iconAt
	iconGlow.set(1, 1)
	local numberAt = UDim2.fromOffset(left + iconW + gap + number.w / 2, L.rewardH / 2)
	number.root.Position = numberAt
	number.root.Visible = false
	number.root.ZIndex = 4
	number.root.Parent = reward
	local numberGrow = Motion.scale(number.root)
	local label = Ui.text({ Name = "What", Text = benefit, FontFace = Theme.Font.display, TextSize = L.labelPx, TextWrapped = false, TextTransparency = 1, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromOffset(left + iconW + gap + number.w + gap * 0.6, L.rewardH / 2 + 1), Size = UDim2.fromOffset(labelW + 4, L.labelPx * 1.3), ZIndex = 4, Parent = reward })

	-- The emblem on the panel's top edge.
	local emblem = Ui.new("Frame", { Name = "Emblem", BackgroundTransparency = 1, AnchorPoint = MIDDLE, Position = UDim2.fromOffset(L.cardW / 2, L.emblemY), Size = UDim2.fromOffset(L.emblemPx, L.emblemPx), Visible = false, ZIndex = 6, Parent = top })
	local crest = image(if Art.has("awn_emblem") then "awn_emblem" else "shop_striped_awning", emblem, 6, { ScaleType = Enum.ScaleType.Fit })
	local emblemGrow = Motion.scale(emblem)

	local leave: () -> ()
	local button = Widgets.button("Continue", function()
		leave()
	end, "primary")
	button.frame.AnchorPoint = MIDDLE
	button.frame.Position = UDim2.fromOffset(L.cardW / 2, L.buttonY)
	button.frame.Size = UDim2.fromOffset(L.buttonW, L.buttonH)
	button.frame.ZIndex = 4
	button.frame.Visible = false -- until the card has its size: tiny words peeped out under the hem
	button.frame.Parent = holder
	button:setLabel("")
	local word = Widgets.lettering(o.scratch, "Continue", math.max(20, math.round(L.buttonH * 0.44)), Theme.Lettering.name, "Word")
	word.root.Position = UDim2.fromScale(0.5, 0.485)
	word.root.ZIndex = 3
	word.root.Parent = button.body

	-- The awning comes along: the same one, over the panel.
	cloth.root.Parent = root
	cloth.root.ZIndex = 7
	local front = Ui.new("Frame", { Name = "Front", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 9, Parent = root })
	local lifted, sunk, swell = 0, 0, 1 -- 0 over the window, 1 on the card; px it hangs under its place
	local gustAt, gustBy = -10, 0
	local breeze = 0
	local calm = false -- the cloth is simply open (a tap, or reduced motion)
	local function look(now: number): AwningCloth.Look
		local t = now - began
		local q = (now - gustAt) / T.gustFor
		local wind = if reduced then 0 else breeze + gustBy * AwningPlan.gust(q)
		return function(u: number): (number, number, number)
			local function out(at: number): number
				return (if calm then 1 else AwningPlan.unfurl(t, at, o.pull)) + AwningPlan.wave(now, at, wind) / P.open
			end
			local e = out(u)
			local slope = (out(u + 0.012) - e) * P.open / (0.012 * (P.right - P.left))
			local swing = (if calm then 1 else AwningPlan.swing(t, u)) + AwningPlan.wave(now - 0.09, u, wind) / P.valance * 0.9
			return math.max(0.04, e), swing, AwningPlan.shade(slope)
		end
	end
	local function place(now: number)
		local x, y, w = o.home()
		x += (L.x - x) * lifted
		y += (L.heroY - y) * lifted + sunk
		w += (L.heroW - w) * math.clamp(lifted, 0, 1.06)
		cloth.place(x, y, w * swell)
		cloth.draw(look(now))
	end
	-- A point of the awning's picture on screen, once it is on the card.
	local function point(px: number, py: number): UDim2
		local k = L.heroW / P.w
		return UDim2.fromOffset(L.x + (px - P.w / 2) * k, L.heroY + (py - P.h / 2) * k)
	end
	local function here(px: number, py: number): UDim2
		local at = cloth.at(px, py)
		return UDim2.fromOffset(at.X, at.Y)
	end

	local function glint(at: UDim2, px: number, delay: number)
		if reduced or hushed then
			return
		end
		Shine.twinkle(nil, front, { at = at, size = px, colour = Shine.WARM, halo = Shine.GOLD, z = 9, delay = delay, life = 0.6 })
		Shine.twinkle(nil, front, { at = at + UDim2.fromOffset(px * 0.42, -px * 0.36), size = px * 0.42, colour = WHITE, halo = Shine.GOLD, z = 9, delay = delay + 0.1, life = 0.45, spin = -40 })
	end

	-- A leaf thrown from a point: it slows in the air, then falls from side to side.
	local rng = Random.new(28)
	local function leaf(parent: Instance, at: Vector2, vx: number, vy: number, px: number, z: number, life: number)
		if reduced or hushed or not Art.has("awn_leaves") then
			return
		end
		local wide = L.heroW
		local g = AwningCloth.leaf(parent, rng:NextInteger(1, 6), px, z)
		local turn, spin, phase = rng:NextNumber(0, 360), rng:NextNumber(90, 320) * (if vx < 0 then -1 else 1), rng:NextNumber(0, 6)
		run(g, life, function(p)
			local s = p * life
			local dx, dy = AwningPlan.drift(s, vx, vy, phase)
			g.Position = UDim2.fromOffset(at.X + dx * wide, at.Y + dy * wide)
			g.Rotation = turn + spin * (1 - math.exp(-1.6 * s)) + 14 * math.sin(6 * s + phase)
			g.ImageTransparency = math.clamp((p - 0.7) / 0.3, 0, 1)
		end, function()
			g:Destroy()
		end)
	end

	local restGlory = M.gloryRest
	local shineAt = -10
	local shineFor = T.shineFor
	local function sweep(now: number)
		local q = (now - shineAt) / shineFor
		if q < 0 or q > 1.02 then
			cloth.light(function()
				return 0
			end)
			return
		end
		local at = -0.2 + 1.4 * MotionPlan.easeInOut(q)
		cloth.light(function(u)
			return 0.8 * AwningPlan.band(u, at, 0.085) + 0.32 * AwningPlan.band(u, at - 0.2, 0.03)
		end)
	end

	-- ------------------------------------------------------------------------------ the beats
	-- Each runs once at its time. `instant` is true when a tap asked for the resting frame.
	local beats: { { at: number, run: (instant: boolean) -> () } } = {
		-- The catch lets go: the cloth springs up to the bar and the cord flies.
		{ at = 0, run = function(instant)
			if instant or reduced then
				calm = true
				o.cord.show(false)
				return
			end
			cue("catch")
			o.buzz("done")
			for i = 1, 5 do
				local at = cloth.at(P.left + (P.right - P.left) * (i - 0.5) / 5, P.wall + 90)
				o.puff(at, rng:NextNumber(-60, 60), rng:NextNumber(-20, 50), 90 * cloth.k * 2, 0.5)
			end
			run("hop", 0.3, function(p)
				sunk = -16 * S * math.sin(math.pi * p)
			end)
		end },
		-- It falls open, from the cord's side across.
		{ at = T.fall, run = function(instant)
			if instant or reduced then
				return
			end
			cue("fall")
		end },
		-- It snaps to its full length.
		{ at = T.drop, run = function(instant)
			if instant or reduced then
				return
			end
			cue("open")
			o.buzz("done")
			local at = Motion.now()
			run("give", 0.6, function(_p)
				local s = Motion.now() - at
				sunk = 15 * S * math.exp(-6 * s) * math.sin(2 * math.pi * 3.1 * s)
			end, function()
				sunk = 0
			end)
			run("flash", 0.26, function(p)
				cloth.flash(0.2 * (1 - p) ^ 2)
			end)
			-- Dust and the leaves that were caught in the roll are thrown off its edge.
			for i = 1, if L.compact then 6 else 9 do
				local u = (i - 0.5) / (if L.compact then 6 else 9)
				local from = Vector2.new(cloth.at(P.left + (P.right - P.left) * u, 0).X, cloth.hem(u))
				o.puff(from, (u - 0.5) * 420 * S + rng:NextNumber(-40, 40), rng:NextNumber(60, 150) * S, rng:NextNumber(90, 150) * S, rng:NextNumber(0.4, 0.65), 6)
				if i % 2 == 1 then
					leaf(front, from, (u - 0.5) * 2.4, -0.55 - 0.3 * rng:NextNumber(), 70 * math.max(0.6, S), 9, 0.75)
				end
			end
		end },
		-- Light over the cloth; the last leaves scatter from under it.
		{ at = T.shine, run = function(instant)
			if instant or reduced then
				return
			end
			cue("shine")
			shineAt = Motion.now()
			local n = if L.compact then 6 else 9
			for i = 1, n do
				local u = (i - 0.5) / n
				local key = {}
				run(key, T.shineFor * (0.08 + 0.5 * u), function(_p) end, function()
					local y = P.wall + 60 + 250 * ((i * 0.618) % 1)
					local from = cloth.at(P.left + (P.right - P.left) * u, y)
					leaf(front, from, (if u < 0.5 then -1 else 1) * rng:NextNumber(1.7, 2.6), -0.9 - 0.7 * rng:NextNumber(), rng:NextNumber(58, 86) * math.max(0.6, S), 9, rng:NextNumber(0.5, 0.62))
				end)
			end
			-- It catches the bolts and the bar as it goes.
			for i, spot in { { 143, 126 }, { P.middle, 80 }, { 1902, 126 } } do
				glint(here(spot[1], spot[2]), math.max(28, 96 * S), T.shineFor * (0.1 + 0.4 * (i - 1)))
				local key = {}
				run(key, T.shineFor * (0.1 + 0.4 * (i - 1)), function(_p) end, function()
					cue("star", ({ 1, 5 / 4, 3 / 2 })[i])
				end)
			end
		end },
		{ at = T.room, run = function(instant)
			run("room", if instant then 0 else T.roomFor, function(p)
				room(MotionPlan.easeInOut(p))
			end)
		end },
		-- The burst: gold light from behind it.
		{ at = T.burst, run = function(instant)
			run("halo", if instant then 0 else 0.3, function(p)
				cloth.halo(0.95 * MotionPlan.easeOut(p))
			end)
			if instant or reduced then
				return
			end
			local at = cloth.at(P.w / 2, 330)
			Shine.flare(nil, root, { at = UDim2.fromOffset(at.X, at.Y), size = cloth.w * 0.62, from = 0.5, to = 2.2, life = 0.75, art = "fx_oven_glow", peak = 0.06, z = 4 })
			run("swell", T.card - T.burst, function(p)
				swell = 1 - 0.022 * math.sin(math.pi * 0.5 * p)
			end)
		end },
		-- The card lands behind; the awning comes to its place across it.
		{ at = T.card, run = function(instant)
			holder.Visible, top.Visible = true, true
			lifted, swell = 1, 1
			if instant or reduced then
				cloth.shadow(0.42)
				glory(restGlory)
				return
			end
			-- One spring carries the card out and the awning to its place, so they land together.
			-- It starts small behind the cloth, wherever that hangs, so it comes from somewhere.
			local rest = UDim2.fromOffset(L.x, L.cardY)
			local from = here(P.w / 2, P.wall + 170)
			local out = Motion.now()
			run(cardGrow, 0.85, function(_p)
				local q, size, tilt = AwningPlan.pop(Motion.now() - out)
				cardGrow.Scale, topGrow.Scale = size, size
				holder.Rotation, top.Rotation = tilt, tilt
				holder.Position = from:Lerp(rest, q)
				top.Position = holder.Position
				lifted = q
				cloth.shadow(0.42 * math.clamp(q, 0, 1))
			end, function()
				cardGrow.Scale, topGrow.Scale = 1, 1
				holder.Rotation, top.Rotation = 0, 0
				holder.Position, top.Position = rest, rest
				lifted = 1
			end)
			run("swell", 0.5, function(p)
				swell = MotionPlan.pop(p, 0.978, 1.035)
			end)
			run("glory", M.gloryIn, function(p)
				glory(MotionPlan.easeOut(p))
			end)
		end },
		-- The frame the card reaches its size: the thump, the paper and the bubbles, all on it.
		{ at = T.arrive, run = function(instant)
			button.frame.Visible = true
			party.burst()
			if instant or reduced then
				return
			end
			cue("card")
			cue("party")
			o.buzz("done")
			party.pulse(0.5)
			local wide = math.max(L.cardW, L.cardH)
			Shine.flare(nil, root, { at = UDim2.fromOffset(L.x, L.cardY), size = wide * 1.25, from = 0.7, to = 1.7, life = 0.6, colour = Shine.WARM, art = "fx_oven_glow", peak = 0.15, z = 4 })
			-- The card's wind lifts the cloth as it arrives.
			gustAt, gustBy = Motion.now(), 0.55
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
				crest.Rotation = MotionPlan.tilt(p, M.emblemTilt)
			end)
			Shine.ring(nil, holder, { at = emblem.Position, from = px * 0.8, to = px * 1.9, life = 0.5, colour = Shine.GOLD, peak = 0.1, z = 3, delay = 0.12 })
			Shine.flare(nil, holder, { at = emblem.Position, size = px * 1.9, from = 0.5, to = 1.7, life = M.flare, art = "fx_oven_glow", peak = 0.12, z = 3, delay = 0.08 })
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
		-- The gust: a wave runs through the cloth from the cord's side, and leaves ride past on it.
		{ at = T.gust, run = function(instant)
			breeze = 0.17
			if instant or reduced then
				return
			end
			cue("gust")
			gustAt, gustBy = Motion.now(), 1.5
			breeze = 0
			run("breeze", 1.2, function(p)
				breeze = 0.17 * p
			end)
			-- Behind the card, so nothing crosses the words.
			for i = 1, 3 do
				leaf(root, Vector2.new(L.x + L.heroW * (0.5 + 0.05 * (i % 3)), L.heroY + L.heroW * (-0.2 + 0.11 * i)), -1.35 - 0.16 * (i % 4), -0.42 - 0.07 * (i % 3), 64 * math.max(0.6, S), 4, 1.05)
			end
		end },
		-- And it comes to rest: the card gives a little under it.
		{ at = T.land, run = function(instant)
			if instant or reduced then
				return
			end
			cue("land")
			o.buzz("tick")
			party.pulse(0.45)
			run(cardGrow, 0.4, function(p)
				cardGrow.Scale = 1 - 0.016 * math.sin(math.pi * p) * (1 - p)
				topGrow.Scale = cardGrow.Scale
			end)
			run("swell", 0.5, function(p)
				swell = 1 + 0.022 * math.sin(math.pi * math.min(1, p * 1.4)) * (1 - p)
			end)
			run("surge", 0.8, function(p)
				glory(1 + 0.45 * math.sin(math.pi * math.min(1, p * 1.2)) * (1 - p))
			end)
			for i, px in { 104, 1944 } do
				Shine.burst(nil, front, { at = point(px, 452), count = 5, from = 20 * S, to = 130 * S, size = math.max(16, 54 * S), colours = { Shine.GOLD, Shine.WARM }, halo = Shine.GOLD, z = 9, seed = 40 + i, life = 0.6, stagger = 0.08, angle = if i == 1 then -150 else -30 })
			end
		end },
		-- The benefit: the guests hop in, then the number is stamped down.
		{ at = T.reward, run = function(instant)
			icon.Visible = true
			label.TextTransparency = 0
			if instant or reduced then
				number.root.Visible = true
				return
			end
			cue("pop", 1.25)
			pop(iconGrow, 0.3, 1.14, 0.42)
			run(icon, 0.42, function(p)
				icon.Rotation = MotionPlan.tilt(p, 14)
				icon.Position = iconAt - UDim2.fromOffset(0, L.iconPx * 0.2 * math.sin(math.pi * p) * (1 - p))
			end)
			run(label, 0.22, function(p)
				label.TextTransparency = 1 - p
				label.Position = UDim2.fromOffset(left + iconW + gap + number.w + gap * 0.6 + 14 * S * (1 - MotionPlan.easeOut(p)), L.rewardH / 2 + 1)
			end)
			run("glow", 0.3, function(p)
				iconGlow.set(1, 1 - 0.45 * p)
			end)
			local key = {}
			run(key, 0.1, function(_p) end, function()
				number.root.Visible = true
				-- From above, down onto the card.
				run(numberGrow, T.payoff - T.reward - 0.1, function(p)
					numberGrow.Scale = 1.55 - 0.55 * p * p
				end)
			end)
		end },
		{ at = T.payoff, run = function(instant)
			number.root.Visible = true
			numberGrow.Scale = 1
			cue("reward")
			if instant or reduced then
				iconGlow.set(1, 0.6)
				return
			end
			o.buzz("done")
			party.pulse(1)
			local px = L.numberPx
			pop(numberGrow, 0.84, 1.2, 0.46)
			pop(iconGrow, 1, 1.12, 0.4)
			Shine.flare(nil, lit, { at = numberAt, size = px * 2.6, from = 0.6, to = 1.9, life = 0.7, art = "fx_oven_glow", peak = 0.08, z = 1 })
			Shine.ring(nil, lit, { at = numberAt, from = px * 1.1, to = px * 3.6, life = 0.5, colour = Shine.GOLD, peak = 0.05, z = 2 })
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
				cloth.halo(0.95 - 0.35 * p)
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

	-- At rest: something small now and then, never all at once. The breeze never stops.
	local idle = {
		{ first = 1.6, every = 3.8, run = function()
			Motion.pop(button.press, 1, 1.04, 0.3)
			Shine.sheen(nil, button.body, { life = 0.6, peak = 0.35, inset = Vector2.new(L.buttonH * 0.1, L.buttonH * 0.12), corner = UDim.new(0.5, 0), colour = Shine.WARM, z = 2, angle = 24 })
		end },
		{ first = 2.6, every = 6.4, run = function()
			gustAt, gustBy = Motion.now(), 0.8
			shineAt, shineFor = Motion.now() + 0.1, 0.9
			glint(point(143, 126), math.max(24, 78 * S), 0.2)
			glint(point(1902, 126), math.max(24, 78 * S), 0.85)
			party.pulse(0.4)
			leaf(root, Vector2.new(L.x + L.heroW * 0.52, L.heroY - L.heroW * 0.1), -1.6, -0.42, 60 * math.max(0.6, S), 4, 1.25)
		end },
		{ first = 4.4, every = 7.4, run = function()
			Motion.pop(emblemGrow, 1, 1.07, 0.36)
		end },
	}
	local due: { number } = {}

	local function step(now: number)
		if closed then
			return
		end
		local t = now - began
		if not leaving then
			-- With reduced motion there is nothing to wait for: the card arrives complete.
			while fired < #beats and (t >= beats[fired + 1].at or reduced) do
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
		place(now)
		sweep(now)
		o.cordAt(t)
		rays.setTurn(MotionPlan.raysTurn(now, if t > T.card then t - T.card else math.huge) % 360)
		party.step(now)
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
		cardGrow.Scale, topGrow.Scale, lifted, sunk, swell = 1, 1, 1, 0, 1
		holder.Rotation, top.Rotation = 0, 0
		icon.Position, icon.Rotation = iconAt, 0
		cloth.flash(0)
		hushed = false
		cue("reward")
	end

	-- Continue: the card goes, and the awning is hung back over its window.
	function leave()
		if leaving or closed then
			return
		end
		leaving = true
		for key in table.clone(keys) do
			Motion.stop(key, true)
		end
		shineAt = -10
		local function done()
			if not closed then
				closed = true
				o.onClose()
			end
		end
		calm = true
		if reduced then
			lifted = 0
			cloth.shadow(0)
			cloth.halo(0)
			room(0)
			place(Motion.now())
			done()
			return
		end
		cue("swish")
		local fader = Motion.fader(holder)
		fader:out(0.2)
		Motion.fader(top):out(0.2)
		run(cardGrow, 0.24, function(p)
			cardGrow.Scale = 1 - 0.12 * p * p
			topGrow.Scale = cardGrow.Scale
		end, function()
			holder.Visible, top.Visible = false, false
		end)
		run("glory", 0.24, function(p)
			glory(restGlory * (1 - p))
			cloth.halo(0.6 * (1 - p))
		end)
		run("lift", AwningPlan.T.home, function(p)
			local q = MotionPlan.easeInOut(p)
			lifted = 1 - q
			-- A little arc on the way, as if it were carried there.
			sunk = -46 * S * math.sin(math.pi * q)
			cloth.shadow(0.42 * (1 - q))
			room(1 - math.clamp((p - 0.25) / 0.75, 0, 1))
			party.fade(math.min(1, p * 1.6))
		end, function()
			cue("home")
			o.buzz("tick")
			done()
		end)
	end

	table.insert(cleanup, (function()
		local c = veil.InputBegan:Connect(function(input: InputObject)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				if party.pop(Vector2.new(input.Position.X, input.Position.Y) - root.AbsolutePosition) then
					cue("pop", 1.1)
					o.buzz("tick")
				else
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
		t = function()
			return Motion.now() - began
		end,
		destroy = function()
			closed = true
			for _, f in cleanup do
				f()
			end
			for key in table.clone(keys) do
				Motion.stop(key)
			end
			cloth.root.Parent = o.parent
			cloth.root.ZIndex = 2
			root:Destroy()
		end,
	}
end

return AwningReveal
