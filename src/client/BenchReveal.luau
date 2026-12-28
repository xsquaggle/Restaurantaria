--!strict
-- The bench restoration's celebration (Lawson, 28 Dec 2026: "The freshly restored bench is the
-- hero. The player should feel pride and delight before reading any number"). The sister of
-- RestoreReveal: the same cream panel, chocolate lettering set letter by letter, gold number, red
-- button, warm blurred room, rays and confetti, on one clock.
--
-- That clock starts when the finished bench meets the floor (BenchPlan.REVEAL, his beats): it
-- settles with a creak and scatters the last leaves; light sweeps over the wood; the card springs
-- in behind it, confetti and bubbles on the same frame; the title letter by letter; the bench
-- leaps and lands; the benefit counts up; a light goes from the number to Continue. Continue sends
-- the bench to its place in the room, answers from the moment the card lands, and a tap anywhere
-- else goes straight to the resting frame.
--
-- A bench is far taller than a counter, so it stands astride the card: legs outside its edges, the
-- benefit and Continue under the seat. The words ride on a sheet of their own in front of it.
--
-- Art: the bench is BenchBody's (the approved model, rendered). bnc_emblem is asked of Astra.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Art = require(ReplicatedStorage.Shared.Art)
local Assets = require(ReplicatedStorage.Shared.Assets)
local BenchBody = require(script.Parent.BenchBody)
local BenchPlan = require(script.Parent.BenchPlan)
local Motion = require(script.Parent.Motion)
local MotionPlan = require(script.Parent.MotionPlan)
local RestoreParty = require(script.Parent.RestoreParty)
local Shine = require(script.Parent.Shine)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)
local Widgets = require(script.Parent.Widgets)

local BenchReveal = {}

local TITLE = "BENCH RESTORED!"
-- The benefit in Lawson's words: "+10 seconds of customer patience".
local UNIT = "seconds"
local WHAT = "of customer patience"
local WHITE = Theme.Colour.white
local MIDDLE = Vector2.new(0.5, 0.5)
local HALF = UDim2.fromScale(0.5, 0.5)
BenchReveal.PICTURES = { "bnc_emblem", "rst_icon_patience", "ui_panel_summary", "fx_oven_glow", "fx_sparkle", "fx_select_ring", "ui_button_primary_idle", "ui_button_primary_pressed" }

export type Options = {
	parent: GuiObject, -- a layer that fills the screen
	scratch: TextLabel,
	body: BenchBody.Body, -- the bench on screen; it is lifted from where it stands
	seconds: number, -- the benefit
	reduced: boolean,
	-- Where it stands in the room on screen: middle, feet, width of its picture, and the line of what
	-- stands in front of it there (the counter's top), if anything does.
	home: () -> (number, number, number, number?),
	soften: (n: number) -> (), -- the room behind: 0 as the scene has it, 1 soft for the card
	leave: (n: number) -> (), -- 0 the card is up, 1 the room is back as it is
	scatter: () -> (), -- the leaves on the floor fly
	puff: (at: Vector2, dx: number, dy: number, px: number, life: number) -> (),
	cue: (name: string, turn: number?) -> (),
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

function BenchReveal.show(o: Options): Card
	local T = BenchPlan.REVEAL
	local M = MotionPlan.T
	local P = BenchPlan.PICTURE
	local body = o.body
	local reduced = o.reduced
	local view = o.parent.AbsoluteSize
	local inset = GuiService:GetGuiInset().Y
	local L = BenchPlan.cardLayout(view.X, view.Y, inset)
	local S = L.unit

	local hushed = false -- while a tap jumps to the rest, its beats make no sound of their own
	local function cue(name: string, turn: number?)
		if not hushed then
			o.cue(name, turn)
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
	local function after(seconds: number, f: () -> ())
		run({}, seconds, function(_p) end, f)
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

	local rays = Shine.rays(root, { at = UDim2.fromOffset(L.x, L.heroY), radius = L.cardH * 0.9, count = 16, colour = Theme.Light.ray, opacity = 0.42, width = 0.11, z = 2 })
	rays.setLevel(0)
	local party = RestoreParty.new(root, { x = L.x, cardY = L.cardY, cardW = L.cardW, cardH = L.cardH, compact = L.compact, wide = L.heroW * 0.93 }, view, inset, L.heroW * 0.54, reduced)

	-- The panel, behind the bench; the emblem, the words and the button on a sheet over it. The two
	-- are always moved together.
	local holder = Ui.new("Frame", { Name = "Card", BackgroundTransparency = 1, AnchorPoint = MIDDLE, Position = UDim2.fromOffset(L.x, L.cardY), Size = UDim2.fromOffset(L.cardW, L.cardH), Visible = false, ZIndex = 5, Parent = root })
	local cardGrow = Motion.scale(holder)
	local front = Ui.new("Frame", { Name = "Words", BackgroundTransparency = 1, AnchorPoint = MIDDLE, Position = holder.Position, Size = holder.Size, Visible = false, ZIndex = 8, Parent = root })
	local frontGrow = Motion.scale(front)
	local function card(size: number, tilt: number, at: UDim2)
		cardGrow.Scale, frontGrow.Scale = size, size
		holder.Rotation, front.Rotation = tilt, tilt
		holder.Position, front.Position = at, at
	end
	local cardAt = holder.Position
	local meta = Assets.Meta.panelSummary
	local slice = math.min(L.cardW / meta.width, L.cardH / meta.height)
	local edge = Shine.edgeGlow(holder, { colour = Theme.Light.edge, opacity = 0.62, layers = if L.compact then 8 else 14, step = if L.compact then 2.5 else 4, z = 1 })
	edge.root.Size = UDim2.fromScale(1, 1)
	edge.setCorner(45 * slice)
	edge.setLevel(0)
	image("ui_panel_summary", holder, 2, { Name = "Paper", ScaleType = Enum.ScaleType.Slice, SliceCenter = meta.slice, SliceScale = slice })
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
	local titleRow = Ui.new("Frame", { Name = "Title", BackgroundTransparency = 1, AnchorPoint = MIDDLE, Position = UDim2.fromOffset(L.cardW / 2, L.titleY), Size = UDim2.fromOffset(titleW, titlePx * 1.4), ZIndex = 7, Parent = front })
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

	-- The benefit: the patient guest with a clock, the gold number, what it is.
	local reward = Ui.new("Frame", { Name = "Reward", BackgroundTransparency = 1, AnchorPoint = MIDDLE, Position = UDim2.fromOffset(L.cardW / 2, L.rewardY), Size = UDim2.fromOffset(L.cardW, L.rewardH), ZIndex = 4, Parent = front })
	local number = Widgets.lettering(o.scratch, "+" .. o.seconds, L.numberPx, Theme.Lettering.number, "Bonus")
	local faces: { TextLabel } = {}
	for _, layer in number.root:GetChildren() do
		if layer:IsA("TextLabel") then
			table.insert(faces, layer)
		end
	end
	local function showing(n: number)
		for _, face in faces do
			face.Text = "+" .. n
		end
	end
	-- "+10 seconds" in gold over "of customer patience", the clock beside both.
	local unit = Widgets.lettering(o.scratch, UNIT, math.round(L.numberPx * 0.62), Theme.Lettering.number, "Unit")
	local labelW = Widgets.textWidth(o.scratch, WHAT, Theme.Font.display, L.labelPx)
	local gap = math.round(L.rewardH * 0.14)
	local iconW = L.iconPx
	local join = math.round(L.numberPx * 0.02)
	local rowW = number.w + join + unit.w
	local wordsW = math.max(rowW, labelW)
	local left = (L.cardW - (iconW + gap + wordsW)) / 2
	local wordsX = left + iconW + gap
	local iconAt = UDim2.fromOffset(left + iconW / 2, L.rewardH / 2)
	local icon = Ui.new("Frame", { Name = "Icon", BackgroundTransparency = 1, AnchorPoint = MIDDLE, Position = iconAt, Size = UDim2.fromOffset(iconW, iconW), Visible = false, ZIndex = 3, Parent = reward })
	image("rst_icon_patience", icon, 3, { ScaleType = Enum.ScaleType.Fit })
	local iconGrow = Motion.scale(icon)
	local iconGlow = Shine.glowShape(reward, math.round(L.iconPx * 2), WHITE, 1, "fx_oven_glow")
	iconGlow.root.Position = iconAt
	iconGlow.set(1, 1)
	local rowY = L.rewardH / 2 - L.labelPx * 0.56
	local rowX = wordsX + (wordsW - rowW) / 2
	local numberAt = UDim2.fromOffset(rowX + number.w / 2, rowY)
	number.root.Position = numberAt
	number.root.Visible = false
	number.root.ZIndex = 4
	number.root.Parent = reward
	local numberGrow = Motion.scale(number.root)
	-- On the number's own foot line.
	local unitAt = UDim2.fromOffset(rowX + number.w + join + unit.w / 2, rowY + L.numberPx * 0.118)
	unit.root.Position = unitAt
	unit.root.Visible = false
	unit.root.ZIndex = 4
	unit.root.Parent = reward
	local unitGrow = Motion.scale(unit.root)
	local whatAt = UDim2.fromOffset(wordsX + wordsW / 2, rowY + L.numberPx * 0.44 + L.labelPx * 0.62)
	local what = Ui.text({ Name = "What", Text = WHAT, FontFace = Theme.Font.display, TextSize = L.labelPx, TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false, TextTransparency = 1, AnchorPoint = MIDDLE, Position = whatAt, Size = UDim2.fromOffset(labelW + 8, L.labelPx * 1.3), ZIndex = 4, Parent = reward })

	-- The emblem on the panel's top edge.
	local emblem = Ui.new("Frame", { Name = "Emblem", BackgroundTransparency = 1, AnchorPoint = MIDDLE, Position = UDim2.fromOffset(L.cardW / 2, L.emblemY), Size = UDim2.fromOffset(L.emblemPx, L.emblemPx), Visible = false, ZIndex = 6, Parent = front })
	local crest = image(if Art.has("bnc_emblem") then "bnc_emblem" else "shop_waiting_bench", emblem, 6, { ScaleType = Enum.ScaleType.Fit })
	local emblemGrow = Motion.scale(emblem)

	local leave: () -> ()
	local button = Widgets.button("Continue", function()
		leave()
	end, "primary")
	button.frame.AnchorPoint = MIDDLE
	button.frame.Position = UDim2.fromOffset(L.cardW / 2, L.buttonY)
	button.frame.Size = UDim2.fromOffset(L.buttonW, L.buttonH)
	button.frame.ZIndex = 4
	button.frame.Parent = front
	button:setLabel("")
	local word = Widgets.lettering(o.scratch, "Continue", math.max(20, math.round(L.buttonH * 0.44)), Theme.Lettering.name, "Word")
	word.root.Position = UDim2.fromScale(0.5, 0.485)
	word.root.ZIndex = 3
	word.root.Parent = button.body

	-- The bench comes along: the same one, over the panel.
	body.root.Parent = root
	body.root.ZIndex = 7
	local over = Ui.new("Frame", { Name = "Front", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 9, Parent = root })
	local fromX, fromFoot, fromW = body.x, body.foot, body.w
	local restFoot = BenchPlan.footOf(L.heroY, L.heroW)
	local lifted, sunk, swell = 0, 0, 1 -- 0 where it was built, 1 on the card; px under its place
	local calm = reduced -- it simply stands (a tap, or reduced motion)
	local breatheFrom = math.huge
	local still = { y = 0, squash = 0, tilt = 0 }
	-- How far the emblem can be lifted and still be all on the screen.
	local headroom = math.max(0, L.cardY - L.cardH / 2 + L.emblemY - L.emblemPx / 2 + inset - 4)
	local gone: number? = nil -- how far it is on its way to the room
	local function place(now: number)
		local t = now - began
		if gone then
			-- To its place in the room, on a low arc.
			-- It rises over what stands in front, smaller as it goes, and comes down behind it.
			local hx, hf, hw, front_ = o.home()
			local q = MotionPlan.easeInOut(gone)
			local z = MotionPlan.easeOut(gone)
			local w = L.heroW * (hw / L.heroW) ^ z
			local down = gone > 0.62
			local high = (hf - restFoot) * z - (view.Y * 0.16 + hw * 0.3) * math.sin(math.pi * gone ^ 0.8)
			body.cover(if down then front_ else nil)
			body.stand(L.heroX + (hx - L.heroX) * q, restFoot + high, w, { y = 0, squash = 0.06 * math.sin(math.pi * q), tilt = if down then 0 else -5 * math.sin(math.pi * gone / 0.62) })
			return
		end
		local pose = if calm then still else BenchPlan.pose(t)
		if now > breatheFrom then
			-- At rest it breathes a little, so the card is never a still.
			local s = now - breatheFrom
			pose = { y = pose.y, squash = pose.squash + 0.006 * math.sin(s * 2.1) * math.min(1, s), tilt = pose.tilt }
		end
		-- Its backrest lifts the words on the way up; they drop back with it.
		if t > T.crouch and t < T.land + 0.3 and not calm then
			local rise = math.max(0, -pose.y * L.heroW - 6 * S)
			titleRow.Position = UDim2.fromOffset(L.cardW / 2, L.titleY - rise * 0.94)
			emblem.Position = UDim2.fromOffset(L.cardW / 2, L.emblemY - math.min(rise * 0.72, headroom))
		end
		local w = fromW + (L.heroW - fromW) * lifted
		body.stand(fromX + (L.heroX - fromX) * lifted, fromFoot + (restFoot - fromFoot) * lifted + sunk, w * swell, pose)
	end
	local function spot(x: number, y: number): UDim2
		local at = body.at(x, y)
		return UDim2.fromOffset(at.X, at.Y)
	end

	local function glint(at: UDim2, px: number, delay: number)
		if reduced or hushed then
			return
		end
		Shine.twinkle(nil, over, { at = at, size = px, colour = Shine.WARM, halo = Shine.GOLD, z = 9, delay = delay, life = 0.6 })
		Shine.twinkle(nil, over, { at = at + UDim2.fromOffset(px * 0.42, -px * 0.36), size = px * 0.42, colour = WHITE, halo = Shine.GOLD, z = 9, delay = delay + 0.1, life = 0.45, spin = -40 })
	end

	-- The light on the wood: a band that leaves it a little brighter than it found it.
	local shineAt, shineFor = -10, T.shineFor
	local polished = 0
	local lightRest = 0.34
	local function light(now: number)
		local q = (now - shineAt) / shineFor
		if q >= 0 and q <= 1 then
			local at = -0.15 + 1.3 * MotionPlan.easeInOut(q)
			body.light(at, if polished > 0 then polished else lightRest)
		else
			if q > 1 and shineAt > 0 then
				polished = lightRest
			end
			body.light(nil, polished)
		end
	end

	local function dust(n: number, power: number)
		if reduced or hushed then
			return
		end
		for i = 1, n do
			for side = -1, 1, 2 do
				local at = body.at(if side < 0 then 0.10 else 0.90, P.foot)
				local out = side * (0.4 + 0.6 * i / n)
				o.puff(at, out * 190 * S * power, -28 * S * i / n, (95 + 40 * (i % 3)) * S, 0.42 + 0.12 * (i % 2))
			end
		end
	end

	local restGlory = M.gloryRest

	-- ------------------------------------------------------------------------------ the beats
	-- Each runs once at its time. `instant` is true when a tap asked for the resting frame.
	local beats: { { at: number, run: (instant: boolean) -> () } } = {
		-- It meets the floor: the leaves lying there jump and scatter.
		{ at = 0, run = function(instant)
			o.scatter()
			if instant or reduced then
				return
			end
			cue("drop")
			o.buzz("done")
			dust(if L.compact then 3 else 4, 1)
		end },
		-- And settles, one end and then the other.
		{ at = T.creak, run = function(instant)
			if instant or reduced then
				return
			end
			cue("creak")
			after(0.13, function()
				cue("creak", 2)
			end)
		end },
		-- Light over the wood; every rivet it passes answers.
		{ at = T.shine, run = function(instant)
			if instant or reduced then
				polished = lightRest
				return
			end
			cue("shine")
			shineAt, shineFor = Motion.now(), T.shineFor
			for i, k in { 1, 5, 6, 2 } do
				local r = BenchPlan.RIVETS[k]
				after(T.shineFor * (0.16 + 0.68 * r.x), function()
					glint(spot(r.x, r.y), math.max(26, 84 * S), 0)
					cue("star", i)
				end)
			end
			-- And the bench lights the room: rays open behind it, before there is any card.
			run("halo", 0.45, function(p)
				body.halo(0.8 * MotionPlan.easeOut(p))
				rays.setLevel(0.75 * MotionPlan.easeOut(p))
			end)
		end },
		{ at = T.room, run = function(instant)
			run("room", if instant then 0 else T.roomFor, function(p)
				room(MotionPlan.easeInOut(p))
			end)
			if not (instant or reduced) then
				-- It gathers itself before the card.
				run("swell", T.card - T.room, function(p)
					swell = 1 - 0.022 * math.sin(math.pi * 0.5 * p)
				end)
			end
		end },
		-- The card springs out from behind it, and the bench comes to its place astride it.
		{ at = T.card, run = function(instant)
			holder.Visible, front.Visible = true, true
			if instant or reduced then
				lifted, swell = 1, 1
				body.halo(0.8)
				body.shadow(0.4, 0)
				glory(restGlory)
				return
			end
			-- One spring carries both, so they land together.
			local from = spot(0.5, 0.52)
			local out = Motion.now()
			run("card", 0.85, function(_p)
				local q = MotionPlan.sprung(Motion.now() - out, MotionPlan.SPRING.unfold)
				card(0.44 + 0.56 * q, 3.2 * (1 - q), from:Lerp(cardAt, q))
				lifted = q
			end, function()
				card(1, 0, cardAt)
				lifted = 1
			end)
			run("swell", 0.5, function(p)
				swell = MotionPlan.pop(p, 0.978, 1.03)
			end)
			run("glory", M.gloryIn, function(p)
				rays.setLevel(0.75 + 0.25 * p)
				edge.setLevel(MotionPlan.easeOut(p))
			end)
		end },
		-- The frame it reaches its size: the thump, the paper and the bubbles, all on it.
		{ at = T.arrive, run = function(instant)
			party.burst()
			if instant or reduced then
				return
			end
			cue("card")
			cue("party")
			o.buzz("done")
			party.pulse(0.5)
			local wide = math.max(L.cardW, L.cardH)
			Shine.flare(nil, root, { at = cardAt, size = wide * 1.3, from = 0.7, to = 1.75, life = 0.6, colour = Shine.WARM, art = "fx_oven_glow", peak = 0.12, z = 4 })
			Shine.sheen(nil, holder, { delay = 0.16, life = 0.75, peak = 0.5, inset = Vector2.new(6 * slice, 6 * slice), corner = UDim.new(0, math.round(40 * slice)), colour = WHITE, z = 3, angle = 24 })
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
					run(Motion.keyOf(letter, "arrive"), (i - 1) * T.letterGap, function(_p) end, function()
						letter.Visible = true
						pop(grow, 0.4, 1.3, 0.26)
					end)
				end
			end
		end },
		-- The leap: BenchPlan.pose has its shape; this is what the rest of the screen feels.
		{ at = T.hop, run = function(instant)
			if instant or reduced then
				return
			end
			cue("hop")
			dust(2, 0.6)
		end },
		{ at = T.land, run = function(instant)
			if instant or reduced then
				return
			end
			cue("land")
			o.buzz("done")
			party.pulse(0.9)
			dust(if L.compact then 3 else 4, 1.25)
			run("give", 0.5, function(p)
				-- The card feels it: it is pushed down and comes back.
				local s = p * 0.5
				local d = 13 * S * math.exp(-8 * s) * math.sin(2 * math.pi * 3.4 * s)
				card(1 - 0.012 * math.sin(math.pi * p) * (1 - p), 0, cardAt + UDim2.fromOffset(0, d))
			end, function()
				card(1, 0, cardAt)
			end)
			-- The letters jump in a wave.
			for i, grow in letters do
				local letter = grow.Parent :: Frame
				local rest = letter.Position
				run(Motion.keyOf(letter, "wave"), 0.42 + i * 0.012, function(p)
					local q = math.clamp(p * 1.35 - i * 0.018, 0, 1)
					letter.Position = rest - UDim2.fromOffset(0, titlePx * 0.22 * math.sin(math.pi * q) * (1 - 0.4 * q))
				end, function()
					letter.Position = rest
				end)
			end
			run("surge", 0.8, function(p)
				glory(1 + 0.5 * math.sin(math.pi * math.min(1, p * 1.2)) * (1 - p))
			end)
			for i, x in { 0.05, 0.95 } do
				Shine.burst(nil, over, { at = spot(x, P.foot - 0.02), count = 6, from = 24 * S, to = 150 * S, size = math.max(16, 54 * S), colours = { Shine.GOLD, Shine.WARM }, halo = Shine.GOLD, z = 9, seed = 50 + i, life = 0.6, stagger = 0.08, angle = if i == 1 then -150 else -30 })
			end
		end },
		-- The benefit: the guest with the clock hops in, ticking...
		{ at = T.reward, run = function(instant)
			icon.Visible = true
			number.root.Visible = true
			if instant or reduced then
				unit.root.Visible = true
				showing(o.seconds)
				what.TextTransparency = 0
				return
			end
			showing(0)
			cue("pop", 2)
			pop(iconGrow, 0.3, 1.16, 0.42)
			run(icon, T.payoff - T.reward + 0.1, function(p)
				icon.Rotation = 9 * math.sin(p * math.pi * 7) * (1 - 0.5 * p)
				icon.Position = iconAt - UDim2.fromOffset(0, L.iconPx * 0.22 * math.sin(math.pi * math.min(1, p * 2)) * (1 - p))
			end, function()
				icon.Rotation = 0
				icon.Position = iconAt
			end)
			pop(numberGrow, 0.2, 1.1, 0.24)
			after(0.06, function()
				unit.root.Visible = true
				pop(unitGrow, 0.3, 1.14, 0.3)
			end)
			after(0.12, function()
				run(what, 0.2, function(p)
					what.TextTransparency = 1 - p
					what.Position = whatAt + UDim2.fromOffset(0, 12 * S * (1 - MotionPlan.easeOut(p)))
				end)
			end)
			run("glow", 0.3, function(p)
				iconGlow.set(1, 1 - 0.45 * p)
			end)
		end },
		-- ...the seconds count up...
		{ at = T.count, run = function(instant)
			if instant or reduced then
				return
			end
			local shown = 0
			run("count", T.payoff - T.count, function(p)
				local n = math.min(o.seconds - 1, math.floor(p * o.seconds))
				if n > shown then
					shown = n
					showing(n)
					cue("count", n)
					numberGrow.Scale = 1.09
				else
					numberGrow.Scale += (1 - numberGrow.Scale) * 0.3
				end
			end)
		end },
		-- ...and the last one lands.
		{ at = T.payoff, run = function(instant)
			-- On a slow device the count's last frame can come after this one: it must not write over it.
			Motion.stop(named("count"))
			showing(o.seconds)
			numberGrow.Scale = 1
			cue("reward")
			if instant or reduced then
				iconGlow.set(1, 0.6)
				return
			end
			o.buzz("done")
			party.pulse(1)
			local px = L.numberPx
			pop(numberGrow, 0.8, 1.2, 0.5)
			-- The word beside it is pushed aside and comes back.
			run(unit.root, 0.5, function(p)
				unit.root.Position = unitAt + UDim2.fromOffset(L.numberPx * 0.13 * math.sin(math.pi * math.min(1, p * 1.25)), 0)
			end)
			pop(iconGrow, 1, 1.12, 0.4)
			pop(unitGrow, 0.92, 1.12, 0.42)
			Shine.flare(nil, reward, { at = numberAt, size = px * 2.6, from = 0.6, to = 1.9, life = 0.7, art = "fx_oven_glow", peak = 0.08, z = 1 })
			Shine.ring(nil, reward, { at = numberAt, from = px * 1.1, to = px * 3.4, life = 0.5, colour = Shine.GOLD, peak = 0.05, z = 2 })
			Shine.burst(nil, reward, { at = numberAt, count = 10, from = px * 0.7, to = px * 1.9, size = math.max(16, px * 0.52), colours = { Shine.GOLD, Shine.WARM, Shine.GOLD }, halo = Shine.GOLD, z = 7, seed = 7, life = 0.55, stagger = 0.06 })
			run("glow", 0.6, function(p)
				iconGlow.set(1.3 - 0.3 * MotionPlan.easeOut(p), 0.3 + 0.35 * MotionPlan.easeOut(p))
			end)
			run("surge", 0.6, function(p)
				glory(1 + 0.3 * (1 - p))
			end)
		end },
		-- A light leaves the number and goes down to Continue.
		{ at = T.travel, run = function(instant)
			if instant or reduced then
				return
			end
			cue("travel")
			local a = Vector2.new(rowX + number.w / 2, L.rewardY - L.rewardH / 2 + rowY)
			local b = Vector2.new(L.cardW / 2 - L.buttonW * 0.34, L.buttonY)
			local spark = Shine.twinkleShape(front, math.round(math.max(30, L.buttonH * 0.95)), Shine.WARM, 7, Shine.GOLD)
			run("travel", T.settle - T.travel, function(p)
				local q = MotionPlan.easeInOut(p)
				local x = a.X + (b.X - a.X) * q - L.buttonW * 0.16 * math.sin(math.pi * q)
				local y = a.Y + (b.Y - a.Y) * q
				spark.root.Position = UDim2.fromOffset(x, y)
				spark.set(0.75 + 0.35 * math.sin(math.pi * p), 0.05, 220 * p)
				if p > 0.05 and p < 0.98 then
					Shine.mote(nil, front, { at = UDim2.fromOffset(x, y), drift = Vector2.new(0, 14 * S), size = math.max(5, 13 * S), life = 0.3, colour = Shine.GOLD, z = 6, peak = 0.15 })
				end
			end, function()
				spark.root:Destroy()
			end)
		end },
		-- It runs along the button, and everything comes to rest.
		{ at = T.settle, run = function(instant)
			run("glory", if instant then 0 else M.gloryRestIn, function(p)
				glory(1 + (restGlory - 1) * MotionPlan.easeInOut(p))
			end)
			if not (instant or reduced) then
				Motion.pop(button.press, 1, 1.1, 0.42)
				Shine.sheen(nil, button.body, { life = 0.6, peak = 0.2, inset = Vector2.new(L.buttonH * 0.1, L.buttonH * 0.12), corner = UDim.new(0.5, 0), colour = Shine.WARM, z = 2, angle = 24 })
				Shine.ring(nil, front, { at = button.frame.Position, from = L.buttonW * 0.7, to = L.buttonW * 1.35, life = 0.45, colour = Shine.GOLD, peak = 0.35, z = 2 })
			end
		end },
		{ at = T.total, run = function(_instant)
			rested = true
			breatheFrom = Motion.now()
		end },
	}

	-- At rest: something small now and then, never all at once. The bubbles never stop.
	local idle = {
		{ first = 1.6, every = 3.8, run = function()
			Motion.pop(button.press, 1, 1.04, 0.3)
			Shine.sheen(nil, button.body, { life = 0.6, peak = 0.35, inset = Vector2.new(L.buttonH * 0.1, L.buttonH * 0.12), corner = UDim.new(0.5, 0), colour = Shine.WARM, z = 2, angle = 24 })
		end },
		{ first = 2.6, every = 6.4, run = function()
			shineAt, shineFor = Motion.now(), 0.9
			for i, k in { 5, 6 } do
				local r = BenchPlan.RIVETS[k]
				glint(spot(r.x, r.y), math.max(24, 78 * S), 0.18 + 0.5 * (i - 1))
			end
			party.pulse(0.4)
		end },
		{ first = 4.4, every = 7.4, run = function()
			Motion.pop(emblemGrow, 1, 1.07, 0.36)
			run(icon, 0.5, function(p)
				icon.Rotation = 7 * math.sin(p * math.pi * 5) * (1 - p)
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
		light(now)
		-- Its shadow on the card fades in as it comes to stand there.
		if not leaving then
			body.shadow(0.42 + 0.06 * math.clamp(lifted, 0, 1), 1 - math.clamp(lifted, 0, 1))
		end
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
		card(1, 0, cardAt)
		lifted, sunk, swell, calm = 1, 0, 1, true
		polished = lightRest
		shineAt = -10
		icon.Position, icon.Rotation = iconAt, 0
		titleRow.Position = UDim2.fromOffset(L.cardW / 2, L.titleY)
		emblem.Position = UDim2.fromOffset(L.cardW / 2, L.emblemY)
		hushed = false
		cue("reward")
	end

	-- Continue: the card goes, and the bench is set down in the room.
	function leave()
		if leaving or closed then
			return
		end
		leaving = true
		for key in table.clone(keys) do
			Motion.stop(key, true)
		end
		shineAt = -10
		calm = true
		local function done()
			if not closed then
				closed = true
				o.onClose()
			end
		end
		if reduced then
			holder.Visible, front.Visible = false, false
			gone = 1
			body.halo(0)
			room(0)
			o.leave(1)
			place(Motion.now())
			done()
			return
		end
		over.Visible = false -- a glint still under way would stay where the bench was
		cue("swish")
		Motion.fader(holder):out(0.2)
		Motion.fader(front):out(0.16)
		run("card", 0.24, function(p)
			card(1 - 0.12 * p * p, 0, cardAt)
		end, function()
			holder.Visible, front.Visible = false, false
		end)
		run("glory", 0.24, function(p)
			glory(restGlory * (1 - p))
			body.halo(0.8 * (1 - p))
		end)
		gone = 0
		run("lift", BenchPlan.T.home, function(p)
			gone = p
			body.shadow(0.48 * (1 - math.sin(math.pi * p)), p)
			room(1 - math.clamp((p - 0.2) / 0.8, 0, 1))
			o.leave(MotionPlan.easeInOut(p))
			party.fade(math.min(1, p * 1.6))
			polished = lightRest * (1 - p)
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
					cue("pop", 2)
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
			body.root.Parent = o.parent
			body.root.ZIndex = 2
			root:Destroy()
		end,
	}
end

return BenchReveal
