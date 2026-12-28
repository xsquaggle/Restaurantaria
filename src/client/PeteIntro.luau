--!strict
-- Pete's letter, as a new player gets it (IntroPlan has Lawson's words and every number). On one
-- clock, in a screen of its own that reaches past the notch:
--
-- Black, and the pizzeria comes out of it between two cinematic bars while the camera eases back.
-- The room goes soft, bubbles well up, and an envelope drops in with weight. Each tap answers more
-- than the last (a hop and flour; a higher one, the seal cracks and light leaks out); the third
-- bursts it: seal, flap and confetti on one frame, the rolled note comes up out of it, the card
-- springs up behind and the note rolls down open, its words appearing as the paper passes them. The
-- key the burst threw up lands in its corner, Pete signs, and Continue arrives. The bars stay until
-- Continue is pressed; then everything leaves and the game's own bars come in behind them.
--
-- The sister of RestoreReveal, AwningReveal and BenchReveal: the same panel, lettering, button,
-- light and springs. A tap once the envelope is open goes straight to the resting frame.
--
-- Art, all Astra's: her letter (AR-62) in three pieces, the envelope, its seal and the roll, the
-- emblem's pizza and hat, the bubbles, the glove. Without the envelope's pictures the note arrives
-- on its own; without the letter's pieces her whole letter is shown.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Art = require(ReplicatedStorage.Shared.Art)
local Assets = require(ReplicatedStorage.Shared.Assets)
local IntroPlan = require(script.Parent.IntroPlan)
local Motion = require(script.Parent.Motion)
local MotionPlan = require(script.Parent.MotionPlan)
local Shine = require(script.Parent.Shine)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)
local Widgets = require(script.Parent.Widgets)

local PeteIntro = {}

local WHITE = Theme.Colour.white
local HALF = UDim2.fromScale(0.5, 0.5)
local FULL = UDim2.fromScale(1, 1)
local MIDDLE = Vector2.new(0.5, 0.5)
-- Its layers, back to front.
local Z = { veil = 1, rays = 2, air = 3, bars = 4, behind = 5, card = 6, back = 7, note = 8, front = 9, top = 10, fx = 11, hand = 12, black = 13 }

PeteIntro.ENVELOPE = { "int_env_back", "int_env_front", "int_env_flap", "int_seal", "int_roll" }
PeteIntro.PIECES = { "int_letter_sheet", "int_key", "int_signature" }
PeteIntro.PICTURES = { "int_emblem", "fx_party_bubbles", "fx_confetti_atlas", "fx_flour_puff_sheet", "fx_contact_shadow", "fx_oven_glow", "fx_sparkle", "fx_select_ring", "ui_panel_summary", "ui_button_primary_idle", "ui_button_primary_pressed", "ui_tutorial_hand", "ui_tutorial_hand_pressed" }

local function all(names: { string }): boolean
	for _, name in names do
		if not Art.has(name) then
			return false
		end
	end
	return true
end
-- Every picture this can use that the game has.
function PeteIntro.pictures(): { string }
	local out = {}
	for _, list in { PeteIntro.PIECES, PeteIntro.ENVELOPE, PeteIntro.PICTURES } do
		for _, name in list do
			if Art.has(name) then
				table.insert(out, name)
			end
		end
	end
	return out
end

export type Note = { title: string, lines: { string }? }
-- Where it had got to, to take up again after the screen was built anew.
export type State = { since: number, taps: number, opened: boolean }
export type Options = {
	gui: Instance, -- where its screen goes
	buzz: (kind: string) -> (), -- a tick in the hand
	note: Note,
	reduced: boolean,
	from: State?,
	lens: (k: number) -> (), -- how much of its own view the room's camera shows
	soften: (n: number) -> (), -- the room: 0 sharp, 1 as soft as behind a card
	vivid: ((n: number) -> ())?, -- its colours: 0 as they are, 1 at their brightest, for the party
	ready: () -> boolean, -- what lies under the black is ready to be seen
	lift: () -> (), -- the black is about to lift
	leaving: () -> (), -- Continue: the game's own screens may come back, under this one
	hand: (at: Vector2) -> (), -- the first instruction may start; where the player's finger was (screen px)
	done: () -> (), -- all of it is gone
}
export type Card = {
	gui: ScreenGui,
	tap: (at: Vector2?) -> (),
	skip: () -> (),
	go: () -> (),
	state: () -> State,
	rested: () -> boolean,
	destroy: () -> (),
	heard: ((name: string, step: number) -> ())?,
}

-- A swing that starts from rest and dies away.
local function sway(t: number, f: number, dies: number): number
	return math.exp(-dies * t) * math.sin(2 * math.pi * f * t)
end
local function image(name: string, parent: Instance, z: number, props: { [string]: any }?): ImageLabel
	local made = Ui.new("ImageLabel", { Name = name, BackgroundTransparency = 1, AnchorPoint = MIDDLE, Position = HALF, Size = FULL, ZIndex = z, Parent = parent })
	for k, v in props or {} do
		made[k] = v
	end
	Art.apply(made, name)
	return made
end
local function layer(name: string, parent: Instance, z: number): Frame
	return Ui.new("Frame", { Name = name, BackgroundTransparency = 1, Size = FULL, ZIndex = z, Parent = parent })
end

function PeteIntro.show(o: Options): Card
	local T, R, G = IntroPlan.T, IntroPlan.REVEAL, IntroPlan.LEAVE
	local M = MotionPlan.T
	local reduced = o.reduced
	local gui = Ui.new("ScreenGui", { Name = "PeteIntro", ResetOnSpawn = false, DisplayOrder = 60, ScreenInsets = Enum.ScreenInsets.None, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = o.gui })
	local view = gui.AbsoluteSize
	if view.Y < 1 then
		view = workspace.CurrentCamera.ViewportSize
	end
	local L = IntroPlan.layout(view.X, view.Y)
	local S = L.unit
	local H = view.Y
	local sealed = not reduced and all(PeteIntro.ENVELOPE)
	local pieces = all(PeteIntro.PIECES)

	local card = {} :: any
	local hushed = false -- while a tap jumps to the rest, its beats make no sound of their own
	local function cue(name: string, step: number?)
		if card.heard then
			card.heard(name, step or 1)
		end
		local c = IntroPlan.CUE[name]
		if c and not hushed then
			Motion.hook("cue", c.voice, c.pitch * (step or 1), c.gain)
		end
	end

	local names: { [string]: { string } } = {} -- its own keys on the shared clock
	local keys: { [any]: boolean } = {}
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
	local function halt(id: any)
		local key = named(id)
		keys[key] = nil
		Motion.stop(key)
	end
	local function after(seconds: number, f: () -> ())
		run({}, seconds, function(_p) end, f)
	end
	local function pop(scale: UIScale, from: number, peak: number, life: number)
		run(scale, life, function(p)
			scale.Scale = MotionPlan.pop(p, from, peak)
		end)
	end

	local start = o.from
	local asked = Motion.now()
	local waiting = true -- black, until its pictures and the room are there
	-- Laid out again before it was opened, it starts over from the black; its taps still count.
	local before = if start and start.opened then start.since else 0
	local began, lit = asked - before, asked
	local taps = if start then start.taps else 0
	local openedAt: number? = nil -- the last tap
	local fired = 0
	local rested, leaving, closed = false, false, false

	local root = layer("Root", gui, 1)
	-- ------------------------------------------------------------------ the room, the bars, the air
	local veil = Ui.new("TextButton", { Name = "Veil", Text = "", AutoButtonColor = false, Modal = true, BackgroundColor3 = Theme.Light.warmRoom, BackgroundTransparency = 1, BorderSizePixel = 0, Size = FULL, ZIndex = Z.veil, Parent = root })
	local softness, party = 0, 0 -- how far the room is out of focus; how much of the party is on
	local function room(n: number)
		softness = n
		o.soften(n)
		veil.BackgroundTransparency = 1 - (Theme.Light.warmRoomStrength + 0.12 - IntroPlan.PARTY.veil * party) * n
	end
	-- The warm light behind everything, once the note hangs open.
	local sun = Shine.glowShape(root, L.cardH * IntroPlan.PARTY.sun, WHITE, Z.rays, "fx_oven_glow")
	sun.root.Position = UDim2.fromOffset(L.x, L.cardY)
	local rays = Shine.rays(root, { at = UDim2.fromOffset(L.x, L.cardY), radius = L.cardH * 0.86, count = 16, colour = Theme.Light.ray, opacity = 0.42, width = 0.11, z = Z.rays })
	rays.setLevel(0)
	local bars: { Frame } = {}
	for i, y in { 0, 1 } do
		bars[i] = Ui.new("Frame", { Name = "Bar", BackgroundColor3 = Theme.Light.cinema, BorderSizePixel = 0, AnchorPoint = Vector2.new(0, y), Position = UDim2.fromScale(0, y), Size = UDim2.new(1, 0, 0, L.bar), ZIndex = Z.bars, Parent = root })
	end
	local function setBars(n: number)
		for _, bar in bars do
			bar.Size = UDim2.new(1, 0, 0, L.bar * n)
			bar.Visible = n > 0.001
		end
	end
	local black = Ui.new("Frame", { Name = "Black", BackgroundColor3 = Theme.Light.cinema, BorderSizePixel = 0, Size = FULL, ZIndex = Z.black, Parent = root })
	-- A picture that is not drawn is not loaded: all of them as faint dots until they are.
	local dots: { ImageLabel } = {}
	for i, name in PeteIntro.pictures() do
		dots[i] = image(name, root, Z.black + 1, { Name = "Warm", Position = UDim2.fromOffset(4 + i * 3, 4), Size = UDim2.fromOffset(2, 2), ImageTransparency = 0.98 })
	end

	local function loaded(): boolean
		for _, dot in dots do
			if dot.Image ~= "" and not dot.IsLoaded then
				return false
			end
		end
		return true
	end

	local air = layer("Air", root, Z.air)
	local lights: { { l: IntroPlan.Light, glow: Shine.Glow } } = {}
	for i = 1, if L.compact then IntroPlan.PARTY.lightsCompact else IntroPlan.PARTY.lights do
		local l = IntroPlan.light(i)
		lights[i] = { l = l, glow = Shine.glowShape(air, l.r * 2 * H, Shine.GOLD, Z.air) }
	end
	type Bit = { b: IntroPlan.Bubble, gui: ImageLabel, px: number, rest: number, poppedAt: number, x: number, y: number, size: number, late: boolean }
	local bubbles: { Bit } = {}
	local early = if L.compact then IntroPlan.BUBBLES.countCompact else IntroPlan.BUBBLES.count
	for i = 1, early + (if L.compact then IntroPlan.PARTY.bubblesCompact else IntroPlan.PARTY.bubbles) do
		local b = IntroPlan.bubble(i, L.compact)
		local px = math.max(16, b.r * 2 * H)
		local rest = 0.3 - 0.26 * b.near
		local made = image("fx_party_bubbles", air, Z.air, { Name = "Bubble", Visible = false, Size = UDim2.fromOffset(px, px), ImageTransparency = rest, ImageRectSize = Vector2.new(512, 512), ImageRectOffset = Vector2.new((b.kind - 1) % 2 * 512, (b.kind - 1) // 2 * 512) })
		bubbles[i] = { b = b, gui = made, px = px, rest = rest, poppedAt = -10, x = 0, y = 0, size = 0, late = i > early }
	end
	local partyAt: number? = nil -- when the note hung open
	local pulseAt, pulseBy, off = -10, 0, 0
	local function pulse(strength: number)
		pulseAt, pulseBy = Motion.now(), strength
	end
	local function float(now: number)
		local first = now - began - T.bubbles
		for _, bit in bubbles do
			local t = if bit.late then (if partyAt then now - partyAt else -1) else first
			if t < 0 and not reduced then
				continue
			end
			local x, y, size = IntroPlan.bubbleAt(bit.b, if reduced then 99 else t, if reduced then 0 else now, now - pulseAt, if reduced then 0 else pulseBy, off)
			local since = now - bit.poppedAt - IntroPlan.BUBBLES.back
			if since < 0 then
				size = 0
			elseif since < 1 then
				size *= math.max(0, MotionPlan.sprung(since, MotionPlan.SPRING.settle))
			end
			bit.x, bit.y, bit.size = L.x + x * L.w / 2, y * H, size
			bit.gui.Visible = size > 0.02
			bit.gui.Position = UDim2.fromOffset(bit.x, bit.y)
			bit.gui.Size = UDim2.fromOffset(bit.px * size, bit.px * size)
			if not leaving then
				bit.gui.ImageTransparency = bit.rest * (1 - IntroPlan.PARTY.clear * party)
			end
		end
		for _, it in lights do
			local x, y, level = IntroPlan.lightAt(it.l, if reduced then 0 else now)
			it.glow.root.Position = UDim2.fromOffset(L.x + x * L.w / 2, y * H)
			it.glow.set(0.85 + 0.15 * level, 1 - 0.5 * level * party)
		end
	end
	local function burst(b: Bit)
		b.poppedAt = Motion.now()
		local where = UDim2.fromOffset(b.x, b.y)
		Shine.ring(nil, air, { at = where, from = b.px * 0.8, to = b.px * 1.5, life = 0.3, colour = WHITE, peak = 0.3, z = Z.air })
		Shine.twinkle(nil, air, { at = where, size = math.clamp(b.px * 0.7, 24, 90), colour = WHITE, halo = Shine.GOLD, z = Z.air, life = 0.4 })
	end
	-- A finger on a bubble.
	local function burstBubble(at: Vector2): boolean
		for i = #bubbles, 1, -1 do
			local b = bubbles[i]
			if b.size > 0.5 and (Vector2.new(b.x, b.y) - at).Magnitude <= math.max(24, b.px / 2) then
				burst(b)
				cue("call", 1.4)
				return true
			end
		end
		return false
	end

	local fx = layer("Fx", root, Z.fx)
	local behind = layer("Behind", root, Z.behind)
	-- The kitchen's flour, thrown off what lands. `flip`: to the left.
	local function puff(parent: Instance, at: UDim2, wide: number, flip: boolean, delay: number?)
		if reduced or hushed or not Art.has("fx_flour_puff_sheet") then
			return
		end
		local m = Assets.Meta.fxPuff
		local cell = Vector2.new(m.width / m.cols, m.height / m.rows)
		local tall = wide * cell.Y / cell.X
		local function go()
			local cloud = image("fx_flour_puff_sheet", parent, Z.fx, { Name = "Puff", Position = at - UDim2.fromOffset(0, (m.ground - 0.5) * tall), Size = UDim2.fromOffset(wide, tall), ImageRectSize = if flip then Vector2.new(-cell.X, cell.Y) else cell })
			run(cloud, m.frame * m.frames, function(p)
				local n = math.min(m.frames - 1, math.floor(p * m.frames))
				cloud.ImageRectOffset = Vector2.new((n % m.cols + (if flip then 1 else 0)) * cell.X, (n // m.cols) * cell.Y)
				cloud.ImageTransparency = 0.1 + 0.9 * math.clamp((p - 0.6) / 0.4, 0, 1)
			end, function()
				cloud:Destroy()
			end)
		end
		if delay then
			after(delay, go)
		else
			go()
		end
	end
	local function glint(parent: Instance, at: UDim2, px: number, delay: number?, z: number?)
		if reduced or hushed then
			return
		end
		Shine.twinkle(nil, parent, { at = at, size = px, colour = Shine.WARM, halo = Shine.GOLD, z = z or Z.fx, delay = delay, life = 0.6 })
		Shine.twinkle(nil, parent, { at = at + UDim2.fromOffset(px * 0.42, -px * 0.36), size = px * 0.42, colour = WHITE, halo = Shine.GOLD, z = z or Z.fx, delay = (delay or 0) + 0.1, life = 0.45, spin = -40 })
	end
	local scratch = Widgets.scratch(root)

	-- ------------------------------------------------------------------ the envelope
	local E = IntroPlan.ENVELOPE
	local k = L.env / E.size
	local foldAt = E.fold / E.size
	local shadow = image("fx_contact_shadow", root, Z.behind, { Name = "EnvelopeShadow", Visible = false, ImageColor3 = Theme.Light.shadow })
	local back = Ui.new("Frame", { Name = "EnvelopeBack", BackgroundTransparency = 1, AnchorPoint = MIDDLE, Visible = false, ZIndex = Z.back, Parent = root })
	local front = Ui.new("Frame", { Name = "EnvelopeFront", BackgroundTransparency = 1, AnchorPoint = MIDDLE, Visible = false, ZIndex = Z.front, Parent = root })
	local lining: ImageLabel, outside: ImageLabel, gap: ImageLabel, leak: Shine.Glow, beams: Shine.Rays
	local seal: Frame, inside: ImageLabel
	local halves: { ImageLabel } = {}
	local whole: ImageLabel
	local aura: Shine.EdgeGlow
	if sealed then
		local below = E.size - E.fold
		aura = Shine.edgeGlow(root, { colour = Theme.Light.edge, opacity = 0.62, layers = if L.compact then 8 else 14, step = if L.compact then 2.5 else 4, z = Z.air })
		aura.setCorner(60 * k)
		inside = image("int_env_back", back, 2, { Name = "Inside", AnchorPoint = Vector2.zero, Position = UDim2.fromScale(0, foldAt), Size = UDim2.fromScale(1, below / E.size), ImageRectOffset = Vector2.new(0, E.fold), ImageRectSize = Vector2.new(E.size, below) })
		lining = image("int_env_back", back, 1, { Name = "Lining", AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, foldAt), Size = UDim2.fromScale(1, 0), Visible = false, ImageRectSize = Vector2.new(E.size, E.fold) })
		image("int_env_front", front, 1, { Name = "Pocket" })
		-- The light in it, once the flap stands off: a glow and beams out from under the flap, and the
		-- flap's own shadow.
		leak = Shine.glowShape(front, math.round(L.env * 0.9), Shine.GOLD, 2, "fx_oven_glow")
		leak.root.Position = UDim2.fromScale(0.5, 0.62)
		beams = Shine.rays(front, { at = UDim2.fromScale(0.5, 0.56), radius = L.env * 0.52, count = 14, colour = Shine.GOLD, opacity = 0.7, width = 0.1, z = 2 })
		beams.setLevel(0)
		gap = image("int_env_flap", front, 2, { Name = "FlapShadow", AnchorPoint = Vector2.zero, Position = UDim2.fromScale(0, foldAt), Visible = false, ImageColor3 = Theme.Light.shadow, ImageTransparency = 0.5, ImageRectOffset = Vector2.new(0, E.fold), ImageRectSize = Vector2.new(E.size, below) })
		outside = image("int_env_flap", front, 3, { Name = "Flap", AnchorPoint = Vector2.zero, Position = UDim2.fromScale(0, foldAt), Size = UDim2.fromScale(1, below / E.size), ImageRectOffset = Vector2.new(0, E.fold), ImageRectSize = Vector2.new(E.size, below) })
		seal = Ui.new("Frame", { Name = "Seal", BackgroundTransparency = 1, AnchorPoint = MIDDLE, Position = UDim2.fromScale(E.seal.X / E.size, E.seal.Y / E.size), Size = UDim2.fromScale(E.sealPx / E.size, E.sealPx / E.size), ZIndex = 4, Parent = front })
		local cell = Vector2.new(IntroPlan.SEAL.cell, IntroPlan.SEAL.cell)
		whole = image("int_seal", seal, 4, { Name = "Whole", ImageRectSize = cell })
		halves[1] = image("int_seal", seal, 4, { Name = "Left", Visible = false, ImageRectSize = cell, ImageRectOffset = Vector2.new(cell.X, 0) })
		halves[2] = image("int_seal", seal, 4, { Name = "Right", Visible = false, ImageRectSize = cell, ImageRectOffset = Vector2.new(0, cell.Y) })
	end
	local sealGrow = if sealed then Motion.scale(seal) else nil
	local body = IntroPlan.body(IntroPlan.BODY.from)
	local shut = false -- the envelope is on screen
	local open, light, shake, crack = 0, 0, 0, 0 -- the flap; the light inside; the trembling; the seal's halves
	local swell, dropped, spun = 1, 0, 0 -- its size; px it has fallen away; degrees it has turned as it falls
	local quiet = 0 -- when it was last touched
	local windup: number? = nil
	-- A point of its pictures on screen.
	local at0, turn0, wide0, tall0 = Vector2.zero, 0, 1, 1
	local function onEnvelope(ex: number, ey: number): Vector2
		local x, y = (ex / E.size - 0.5) * wide0, (ey / E.size - 0.5) * tall0
		local a = math.rad(turn0)
		return at0 + Vector2.new(x * math.cos(a) - y * math.sin(a), x * math.sin(a) + y * math.cos(a))
	end
	local function drawEnvelope(now: number)
		back.Visible, front.Visible, shadow.Visible = shut, shut, shut
		if aura then
			aura.root.Visible = shut and not openedAt
		end
		if not shut then
			return
		end
		local tremble = shake * (0.55 * math.sin(now * 47) + 0.45 * math.sin(now * 31 + 1))
		local wide = 1 - body.give * IntroPlan.BODY.wide
		local beat = if openedAt then 0 else IntroPlan.beat(now - quiet, taps)
		local B = IntroPlan.BEAT[math.min(taps, IntroPlan.TAPS - 1) + 1]
		local size = L.env * swell * (1 + beat * B.swell)
		wide0, tall0 = size * wide, size * (1 + body.give)
		turn0 = body.tilt + tremble * 0.8 + spun
		local foot = Vector2.new(L.x + tremble * H * 0.0016, L.envFoot - body.y * H + dropped)
		local mid = foot - Vector2.new(0, (E.bottom - E.top) / 2 / E.size * tall0)
		local up = ((E.top + E.bottom) / 2 / E.size - 0.5) * tall0
		local a = math.rad(turn0)
		at0 = mid + Vector2.new(math.sin(a) * up, -math.cos(a) * up)
		for _, f in { back, front } do
			f.Position = UDim2.fromOffset(at0.X, at0.Y)
			f.Size = UDim2.fromOffset(wide0, tall0)
			f.Rotation = turn0
		end
		-- The flap on its fold, the lining once it is past upright, and the seal on the flap's point.
		-- It glows: a little before the first tap, more with every one.
		if not openedAt then
			local mid = onEnvelope(E.size / 2, (E.top + E.bottom) / 2)
			aura.root.Position, aura.root.Rotation = UDim2.fromOffset(mid.X, mid.Y), turn0
			aura.root.Size = UDim2.fromOffset((E.right - E.left) / E.size * wide0, (E.bottom - E.top) / E.size * tall0)
			aura.setLevel((0.5 + 0.7 * light + (0.15 + 0.35 * light) * beat) * (1 - math.clamp(body.y / 0.3, 0, 1)))
		end
		local down, over, lit = IntroPlan.flap(open + beat * B.flap)
		outside.Visible, lining.Visible = down > 0.01, over > 0.01
		-- The open envelope is square at the shoulder, the closed one round: not before it shows.
		inside.Visible = down < 0.6
		outside.Size = UDim2.fromScale(1, (1 - foldAt) * down)
		lining.Size = UDim2.fromScale(1, foldAt * over)
		local shade = WHITE:Lerp(Theme.Light.fold, (1 - lit) / 0.26)
		outside.ImageColor3, lining.ImageColor3 = shade, shade
		seal.Position = UDim2.fromScale(E.seal.X / E.size, foldAt + (E.seal.Y / E.size - foldAt) * math.max(down, 0.01))
		for i, half in halves do
			local side = if i == 1 then -1 else 1
			half.Position = UDim2.fromScale(0.5 + side * crack, 0.5 + side * crack * 0.25)
			half.Rotation = side * crack * 90
		end
		local lift = math.clamp((open + beat * B.flap) / IntroPlan.PEEK, 0, 1)
		gap.Visible = lift > 0.02 and down > 0.3
		gap.Size = UDim2.fromScale(1, (1 - foldAt) * (down + 0.1 * lift))
		local flicker = light * (0.8 + 0.1 * math.sin(now * 13) + 0.3 * beat)
		leak.set(0.86 + 0.05 * math.sin(now * 9), 1 - 0.75 * flicker)
		beams.setLevel(if down > 0.02 then flicker else 0)
		beams.setTurn(now * 14 % 360)
		-- What it stands over: smaller and fainter the higher it is.
		local high = math.clamp(body.y / 0.5, 0, 1)
		local w = L.env * 0.98 * (1 - 0.45 * high) * wide
		shadow.Position = UDim2.fromOffset(L.x, L.envFoot + H * 0.008)
		shadow.Size = UDim2.fromOffset(w / Assets.Meta.fxShadow.wide * 0.86, w / Assets.Meta.fxShadow.wide * 0.3)
		shadow.ImageTransparency = math.clamp(0.42 + 0.5 * high + math.clamp(dropped / (H * 0.2), 0, 1), 0, 1)
	end

	-- What stands under it, and the glove.
	local call: Frame? = nil
	local function say(n: number)
		local old = call
		if old then
			local gone = Motion.scale(old)
			run(gone, 0.12, function(p)
				gone.Scale = 1 - p
			end, function()
				old:Destroy()
			end)
		end
		call = nil
		local text = IntroPlan.CALLS[n]
		if not text then
			return
		end
		local px = L.callPx
		local width = Widgets.textWidth(scratch, text, Theme.Font.display, px)
		local row = Ui.new("Frame", { Name = "Call", BackgroundTransparency = 1, AnchorPoint = MIDDLE, Position = UDim2.fromOffset(L.x, L.callY), Size = UDim2.fromOffset(width, px * 1.4), ZIndex = Z.top, Parent = root })
		for i = 1, #text do
			local ch = string.sub(text, i, i)
			if ch ~= " " then
				local ends = Widgets.textWidth(scratch, string.sub(text, 1, i), Theme.Font.display, px)
				local wide = Widgets.textWidth(scratch, ch, Theme.Font.display, px)
				local letter = Widgets.lettering(scratch, ch, px, if n == 1 then Theme.Lettering.word else Theme.Lettering.number, "Letter" .. i)
				letter.root.Position = UDim2.new(0, ends - wide / 2, 0.5, 0)
				letter.root.Visible = false
				letter.root.Parent = row
				local grow = Motion.scale(letter.root)
				run(Motion.keyOf(letter.root, "arrive"), (if n == 1 then 0 else 0.08) + (i - 1) * T.callGap, function(_p) end, function()
					letter.root.Visible = true
					pop(grow, 0.4, 1.3, 0.26)
				end)
			end
		end
		call = row
		cue("call", 1 + 0.12 * n)
	end
	-- The words breathe while they wait.
	local function breathe(now: number)
		if call and not leaving then
			for _, letter in (call :: Frame):GetChildren() do
				if letter:IsA("Frame") then
					letter.Position = UDim2.new(0, letter.Position.X.Offset, 0.5, -L.callPx * 0.05 * math.max(0, math.sin(now * 4.2 - letter.Position.X.Offset / L.callPx * 0.55)))
				end
			end
		end
	end
	local handPx = math.round(math.clamp(H * 0.13, 56, 130))
	local hand = Ui.new("Frame", { Name = "Glove", BackgroundTransparency = 1, Size = UDim2.fromOffset(0, 0), Visible = false, Rotation = -28, ZIndex = Z.hand, Parent = root })
	local tip = Assets.Meta.tutorialHand.tip
	local gloves: { ImageLabel } = {}
	for i, name in { "ui_tutorial_hand", "ui_tutorial_hand_pressed" } do
		gloves[i] = image(name, hand, Z.hand, { AnchorPoint = Vector2.zero, Position = UDim2.fromOffset(-tip.X * handPx, -tip.Y * handPx), Size = UDim2.fromOffset(handPx, handPx), Visible = i == 1 })
	end
	local handAt: number? = nil
	local handOut: number? = nil
	-- It comes in from the lower right, taps the seal twice, and waits a moment.
	local function drawHand(now: number)
		local from = handAt
		if not from or not shut or openedAt then
			hand.Visible = false
			return
		end
		local t = now - from
		local inn = math.clamp(MotionPlan.sprung(t, MotionPlan.SPRING.settle), 0, 1.2)
		local out = if handOut then math.clamp((now - handOut) / 0.16, 0, 1) else 0
		if out >= 1 then
			handAt, handOut = nil, nil
			hand.Visible = false
			return
		end
		local lap = (t - 0.45) % 1.7
		local press = 0
		for _, beat in { 0.1, 0.5 } do
			local q = (lap - beat) / 0.26
			if t > 0.45 and q > 0 and q < 1 then
				press = math.sin(math.pi * q)
			end
		end
		local target = onEnvelope(E.seal.X + 56, E.seal.Y + 40)
		local away = Vector2.new(0.42, 0.62) * L.env * ((1 - inn) + 0.5 * out * out) + Vector2.new(0.35, 0.94) * handPx * 0.24 * (1 - press)
		hand.Visible = true
		hand.Position = UDim2.fromOffset(target.X + away.X, target.Y + away.Y)
		hand.Rotation = -28 - 5 * press
		local pressing = press > 0.72
		if pressing and gloves[1].Visible and sealGrow and not reduced then
			Shine.ring(nil, root, { at = UDim2.fromOffset(target.X, target.Y), from = handPx * 0.3, to = handPx * 1.1, life = 0.4, colour = WHITE, peak = 0.15, z = Z.top })
		end
		gloves[1].Visible, gloves[2].Visible = not pressing, pressing
	end

	-- ------------------------------------------------------------------ the card
	local holder = Ui.new("Frame", { Name = "Card", BackgroundTransparency = 1, AnchorPoint = MIDDLE, Position = UDim2.fromOffset(L.x, L.cardY), Size = UDim2.fromOffset(L.cardW, L.cardH), Visible = false, ZIndex = Z.card, Parent = root })
	local cardGrow = Motion.scale(holder)
	-- The emblem, the title and Continue ride on their own sheet, over the note.
	local top = Ui.new("Frame", { Name = "Top", BackgroundTransparency = 1, AnchorPoint = MIDDLE, Position = holder.Position, Size = holder.Size, Visible = false, ZIndex = Z.top, Parent = root })
	local topGrow = Motion.scale(top)
	local meta = Assets.Meta.panelSummary
	local slice = math.min(L.cardW / meta.width, L.cardH / meta.height)
	-- Its halo is light in the room: behind the bars.
	local halo = Ui.new("Frame", { Name = "Halo", BackgroundTransparency = 1, AnchorPoint = MIDDLE, Position = holder.Position, Size = holder.Size, Visible = false, ZIndex = Z.air, Parent = root })
	local haloGrow = Motion.scale(halo)
	-- Card, halo and what rides on the card move as one.
	local function put(at: UDim2, size: number, turn: number)
		for _, part in { holder, top, halo } do
			part.Position, part.Rotation = at, turn
		end
		cardGrow.Scale, topGrow.Scale, haloGrow.Scale = size, size, size
	end
	local cardRest = holder.Position
	local edge = Shine.edgeGlow(halo, { colour = Theme.Light.edge, opacity = 0.62, layers = if L.compact then 8 else 14, step = if L.compact then 2.5 else 4, z = 1 })
	edge.root.Size = FULL
	edge.setCorner(45 * slice)
	edge.setLevel(0)
	image("ui_panel_summary", holder, 2, { Name = "Paper", ScaleType = Enum.ScaleType.Slice, SliceCenter = meta.slice, SliceScale = slice })
	local function glory(n: number)
		rays.setLevel(n)
		edge.setLevel(n)
	end

	local TITLE = IntroPlan.TITLE
	local letters: { UIScale } = {}
	local titlePx = L.titlePx
	local titleW = Widgets.textWidth(scratch, TITLE, Theme.Font.display, titlePx)
	local most = L.cardW * 0.9
	if titleW > most then
		titlePx = math.floor(titlePx * most / titleW)
		titleW = Widgets.textWidth(scratch, TITLE, Theme.Font.display, titlePx)
	end
	local titleRow = Ui.new("Frame", { Name = "Title", BackgroundTransparency = 1, AnchorPoint = MIDDLE, Position = UDim2.fromOffset(L.cardW / 2, L.titleY), Size = UDim2.fromOffset(titleW, titlePx * 1.4), ZIndex = 4, Parent = top })
	for i = 1, #TITLE do
		local ch = string.sub(TITLE, i, i)
		if ch ~= " " then
			local ends = Widgets.textWidth(scratch, string.sub(TITLE, 1, i), Theme.Font.display, titlePx)
			local wide = Widgets.textWidth(scratch, ch, Theme.Font.display, titlePx)
			local letter = Widgets.lettering(scratch, ch, titlePx, Theme.Lettering.word, "Letter" .. i)
			letter.root.Position = UDim2.new(0, ends - wide / 2, 0.5, 0)
			letter.root.Visible = false
			letter.root.Parent = titleRow
			table.insert(letters, Motion.scale(letter.root))
		end
	end

	-- Pete's own emblem on the card's top edge, and the star on it.
	local px = L.emblemPx
	local emblem = Ui.new("Frame", { Name = "Emblem", BackgroundTransparency = 1, AnchorPoint = MIDDLE, Position = UDim2.fromOffset(L.cardW / 2, L.emblemY), Size = UDim2.fromOffset(px, px), Visible = false, ZIndex = 6, Parent = top })
	local emblemGrow = Motion.scale(emblem)
	local crest = image("int_emblem", emblem, 1, { Name = "Crest" })
	local function star(delay: number?)
		glint(emblem, UDim2.fromScale(IntroPlan.STAR.X, IntroPlan.STAR.Y), px * 0.3, delay, 3)
	end

	local leave: () -> ()
	local button = Widgets.button("Continue", function()
		leave()
	end, "primary")
	button.frame.AnchorPoint = MIDDLE
	button.frame.Position = UDim2.fromOffset(L.cardW / 2, L.buttonY)
	button.frame.Size = UDim2.fromOffset(L.buttonW, L.buttonH)
	button.frame.ZIndex = 7
	button.frame.Visible = false
	button.frame.Parent = top
	button:setLabel("")
	local word = Widgets.lettering(scratch, "Continue", math.max(20, math.round(L.buttonH * 0.44)), Theme.Lettering.name, "Word")
	word.root.Position = UDim2.fromScale(0.5, 0.485)
	word.root.ZIndex = 3
	word.root.Parent = button.body
	local buttonGrow = Motion.scale(button.frame)
	-- The gold light round the note itself: it is wider than the card, and hides the card's.
	local rim = Shine.edgeGlow(root, { colour = Theme.Light.edge, opacity = 0.8, layers = if L.compact then 9 else 15, step = if L.compact then 3 else 5, z = Z.rays })
	rim.root.Position, rim.root.Size, rim.root.Rotation = UDim2.fromOffset(L.x, L.noteY), UDim2.fromOffset(L.noteW * 0.97, L.noteH * 0.96), IntroPlan.TILT
	rim.setCorner(L.noteH * 0.05)
	rim.setLevel(0)
	-- A light under Continue.
	local invite = Shine.edgeGlow(top, { colour = Shine.GOLD, opacity = 0.75, layers = if L.compact then 6 else 9, step = if L.compact then 1.5 else 2.5, z = 6 })
	invite.root.Position, invite.root.Size = button.frame.Position, button.frame.Size
	invite.setCorner(L.buttonH / 2)
	invite.setLevel(0)
	local function sheen(peak: number)
		Shine.sheen(nil, button.body, { life = 0.6, peak = peak, inset = Vector2.new(L.buttonH * 0.1, L.buttonH * 0.12), corner = UDim.new(0.5, 0), colour = Shine.WARM, z = 2, angle = 24 })
	end

	-- ------------------------------------------------------------------ the note
	-- All of it hangs in one frame, turned as one. The sheet is cut from the top as it unrolls.
	local note = Ui.new("Frame", { Name = "Note", BackgroundTransparency = 1, AnchorPoint = MIDDLE, Position = UDim2.fromOffset(L.x, L.noteY), Size = UDim2.fromOffset(L.noteW, L.noteH), Rotation = IntroPlan.TILT, Visible = false, ZIndex = Z.note, Parent = root })
	local noteGrow = Motion.scale(note)
	local sheetName = if pieces then "int_letter_sheet" else "ar62_pete_letter"
	local cast = image(sheetName, note, 1, { Name = "Cast", AnchorPoint = Vector2.zero, ImageColor3 = Theme.Light.shadow, ImageTransparency = 0.68 })
	local sheet = image(sheetName, note, 2, { Name = "Sheet", AnchorPoint = Vector2.zero, Position = UDim2.fromScale(0, 0) })
	local castBy = UDim2.fromOffset(L.noteH * 0.006, L.noteH * 0.02)
	local rollFrom = L.noteH * IntroPlan.ROLLED
	local roll = if Art.has("int_roll") then image("int_roll", note, 6, { Name = "Roll", Visible = false }) else nil
	-- Its words, each its own, where the sheet leaves room for them.
	type Said = { gui: TextLabel, scale: UIScale, y: number, shown: boolean }
	local words: { Said } = {}
	local W = IntroPlan.WORDS
	local function set(text: string, share: { number }, font: Font, largest: number, least: number)
		local box = { x = L.noteW * share[1], y = L.noteH * share[2], w = L.noteW * (share[3] - share[1]), h = L.noteH * (share[4] - share[2]) }
		local made = IntroPlan.setWords(text, box, math.round(largest), least, function(s, size)
			return Widgets.textWidth(scratch, s, font, size)
		end)
		for _, one in made.list do
			local label = Ui.text({ Name = "Word", Text = one.text, FontFace = font, TextSize = made.px, TextWrapped = false, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = MIDDLE, Position = UDim2.fromOffset(one.x + one.w / 2, one.y), Size = UDim2.fromOffset(one.w + 6, made.px * 1.3), Visible = false, ZIndex = 4, Parent = note })
			table.insert(words, { gui = label, scale = Motion.scale(label), y = one.y + made.px * 0.5, shown = false })
		end
	end
	set(o.note.title, W.title, Theme.Font.display, L.noteH * 0.135, Theme.Type.compactHeading)
	set(table.concat(o.note.lines or {}, " "), W.body, Theme.Font.bodyBold, L.noteH * 0.115, Theme.Type.primary)
	local function box(at: IntroPlan.Box, art: string, z: number): ImageLabel
		local b = IntroPlan.onNote(at, L.noteW)
		return image(art, note, z, { Position = UDim2.fromOffset(b.x + b.w / 2, b.y + b.h / 2), Size = UDim2.fromOffset(b.w, b.h), Visible = false })
	end
	local key: ImageLabel?, keyCast: ImageLabel?, sign: ImageLabel? = nil, nil, nil
	local keyRest, pen = HALF, nil :: UIGradient?
	if pieces then
		keyCast = box(IntroPlan.KEY, "int_key", 4)
		keyCast.ImageColor3 = Theme.Light.shadow
		keyCast.ImageTransparency = 0.66
		key = box(IntroPlan.KEY, "int_key", 5)
		keyRest = key.Position
		sign = box(IntroPlan.SIGN, "int_signature", 4)
		pen = Ui.new("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.49, 0), NumberSequenceKeypoint.new(0.52, 1), NumberSequenceKeypoint.new(1, 1) }), Rotation = 12, Parent = sign })
	end
	local keyLift = 0
	local function putKey(dx: number, dy: number, turn: number, size: number)
		if key and keyCast then
			local b = IntroPlan.onNote(IntroPlan.KEY, L.noteW)
			key.Position = keyRest + UDim2.fromOffset(dx, dy)
			key.Rotation = turn
			key.Size = UDim2.fromOffset(b.w * size, b.h * size)
			-- Its shadow stays on the paper and comes to meet it.
			keyLift = math.clamp(-dy / L.noteH, 0, 1)
			keyCast.Position = keyRest + UDim2.fromOffset(dx + L.noteH * (0.012 + 0.03 * keyLift), L.noteH * (0.016 + 0.04 * keyLift))
			keyCast.Rotation, keyCast.Size = turn, key.Size
			keyCast.ImageTransparency = 0.66 + 0.34 * math.min(1, keyLift * 2.2)
		end
	end
	-- Light that passes over the paper now and then: under the words, on the paper only.
	local gloss = Ui.new("Frame", { Name = "Gloss", BackgroundColor3 = WHITE, BorderSizePixel = 0, Position = UDim2.fromScale(0.025, 0.035), Size = UDim2.fromScale(0.95, 0.93), Visible = false, ZIndex = 3, Parent = note }, { Ui.new("UICorner", { CornerRadius = UDim.new(0.05, 0) }) })
	local band = Ui.new("UIGradient", { Rotation = 20, Offset = Vector2.new(-1, 0), Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.4, 1), NumberSequenceKeypoint.new(0.5, 0.45), NumberSequenceKeypoint.new(0.6, 1), NumberSequenceKeypoint.new(1, 1) }), Parent = gloss })
	local function gleam(life: number)
		if reduced or hushed then
			return
		end
		gloss.Visible = true
		run("gloss", life, function(p)
			band.Offset = Vector2.new(-0.75 + 1.5 * MotionPlan.easeInOut(p), 0)
		end, function()
			gloss.Visible = false
		end)
	end
	-- How much of the sheet hangs down, and how thick the roll at its end is.
	local function hang(q: number, thick: number)
		for _, part in { sheet, cast } do
			part.Visible = q > 0.004
			part.Size = UDim2.fromScale(1, q)
			part.ImageRectSize = Vector2.new(IntroPlan.SHEET.w, IntroPlan.SHEET.h * q)
		end
		cast.Position = castBy
		if roll then
			roll.Visible = thick > 0.01
			roll.Position = UDim2.fromOffset(L.noteW / 2, L.noteH * q)
			roll.Size = UDim2.fromOffset(L.noteW * (1 + 0.012 * thick), rollFrom * thick)
		end
		for _, one in words do
			if not one.shown and L.noteH * q > one.y then
				one.shown = true
				one.gui.Visible = true
				if not (reduced or hushed) then
					pop(one.scale, 0.55, 1.1, 0.24)
				end
			end
		end
	end
	-- Where the note is on its way out of the envelope (or from below, without one).
	local noteFrom = Vector2.new(L.x, H * 1.1)
	local function carry(q: number, size: number, turn: number)
		local rest = L.noteY - L.noteH / 2
		local y = noteFrom.Y + (rest - noteFrom.Y) * q
		noteGrow.Scale = size
		note.Position = UDim2.fromOffset(noteFrom.X + (L.x - noteFrom.X) * q, y + L.noteH * size / 2)
		note.Rotation = IntroPlan.TILT + turn
	end
	local function give(by: number)
		run(cardGrow, 0.4, function(p)
			put(cardRest, 1 - by * math.sin(math.pi * p) * (1 - p), 0)
		end)
	end

	-- ------------------------------------------------------------------------------ the beats
	-- From the last tap. Each runs once at its time; `instant` when a tap asked for the resting frame.
	local restGlory = IntroPlan.GLORY
	local beats: { { at: number, run: (instant: boolean) -> () } } = {
		-- The pop. Everything on one frame.
		{ at = R.burst, run = function(instant)
			say(0)
			if instant or not sealed then
				return
			end
			cue("burst")
			cue("party")
			o.buzz("done")
			shake = 0
			local mouth = onEnvelope(E.size / 2, E.mouth)
			local at = UDim2.fromOffset(mouth.X, mouth.Y)
			noteFrom = Vector2.new(mouth.X, mouth.Y - rollFrom * 0.2)
			body.give, body.vgive = -0.2, 9
			IntroPlan.push(body, 0.012, 0, 40)
			-- What flies up out of it kicks it down.
			run("recoil", 0.3, function(p)
				dropped = H * 0.1 * MotionPlan.easeOut(p)
			end)
			pulse(1.5)
			local peek, since = open, Motion.now()
			run("flap", 0.7, function(_p)
				open = peek + (1 - peek) * MotionPlan.sprung(Motion.now() - since, MotionPlan.SPRING.pop)
			end)
			run("swell", 0.3, function(p)
				swell = 1 + 0.16 * math.sin(math.pi * math.min(1, p * 1.15)) * (1 - p)
			end)
			-- The seal's halves fly.
			seal.Visible = false
			local size = E.sealPx * k
			for i, half in halves do
				local side = if i == 1 then -1 else 1
				local from = onEnvelope(E.seal.X, E.seal.Y)
				local bit = image("int_seal", fx, Z.fx, { Name = "Broken", Size = UDim2.fromOffset(size, size), ImageRectSize = half.ImageRectSize, ImageRectOffset = half.ImageRectOffset })
				local life = 0.8
				run(bit, life, function(p)
					local x, y = MotionPlan.arc(p * life, side * H * 0.92, -H * 1.15, H * 4.4)
					bit.Position = UDim2.fromOffset(from.X + x, from.Y + y)
					bit.Rotation = side * 560 * p
				end, function()
					bit:Destroy()
				end)
			end
			local wide = L.env * E.right / E.size
			-- The light comes out of its mouth: behind the pocket and the note, over the lining.
			Shine.flare(nil, root, { at = at, size = L.env * 1.1, from = 0.5, to = 2.2, life = 0.6, colour = Shine.WARM, art = "fx_oven_glow", peak = 0.02, z = Z.air })
			Shine.flare(nil, back, { at = UDim2.fromScale(0.5, E.mouth / E.size), size = L.env * 0.9, from = 0.5, to = 1.5, life = 0.45, colour = Shine.WARM, art = "fx_oven_glow", peak = 0.05, z = 3 })
			Shine.flash(nil, root, { life = 0.24, z = Z.air, peak = 0.4, colour = Theme.Light.flash })
			Shine.ring(nil, root, { at = at, from = wide * 0.3, to = wide * 1.7, life = 0.5, colour = Shine.GOLD, peak = 0.05, z = Z.behind })
			-- Two pops of paper: a hard one up, a wide one that hangs and drifts down.
			for i, c in { { n = if L.compact then 40 else 66, speed = 3.9, life = 2.7, front = 0.5, width = 0.3 }, { n = if L.compact then 28 else 48, speed = 2.5, life = 3.4, front = 0.18, width = 0.5 } } do
				Shine.confetti(nil, root, { at = at, width = wide * c.width, count = c.n, speed = H * c.speed, drag = 3.4, fall = H * 0.2, size = math.max(18, H * 0.05), life = c.life, back = Z.behind, front = Z.fx, frontShare = c.front, seed = 80 + i, room = mouth.Y * 1.5, art = "fx_confetti_atlas" })
			end
			Shine.burst(nil, fx, { at = at, count = 10, from = L.env * 0.12, to = L.env * 0.62, size = math.max(20, H * 0.055), colours = { Shine.GOLD, Shine.WARM }, halo = Shine.GOLD, z = Z.fx, seed = 5, life = 0.6, stagger = 0.06 })
			for i, side in { -1, 1 } do
				puff(behind, at + UDim2.fromOffset(side * wide * 0.52, L.env * 0.1), L.env * 0.72, side < 0)
			end
			run("light", 0.16, function(p)
				light = 1 - p
			end)
			run("rays", 0.5, function(p)
				rays.setLevel(0.5 + 1.1 * math.sin(math.pi * math.min(1, p * 1.2)) * (1 - p) + 0.5 * p)
			end)
			-- The key goes up with it, out of the picture.
			if pieces then
				local b = IntroPlan.onNote(IntroPlan.KEY, L.noteW)
				local bit = image("int_key", root, Z.note, { Name = "Thrown", Visible = false })
				local late, life = 0.05, 0.66
				run(bit, late + life, function(p)
					local t = p * (late + life) - late
					bit.Visible = t >= 0
					local x, y, turn = IntroPlan.keyThrown(math.max(0, t))
					-- From inside the envelope: its front hides it at first.
					bit.ZIndex = if y < -0.12 then Z.fx else Z.note
					local size = 1.3 * MotionPlan.easeOut(math.clamp(0.45 + t * 5, 0, 1))
					bit.Size = UDim2.fromOffset(b.w * size, b.h * size)
					bit.Position = UDim2.fromOffset(mouth.X + x * H, mouth.Y + (0.06 + y) * H)
					bit.Rotation = turn
				end, function()
					bit:Destroy()
				end)
			end
		end },
		-- The rolled note comes up out of it.
		{ at = R.roll, run = function(instant)
			note.Visible = true
			if instant or reduced or not roll then
				return
			end
			hang(0, 1)
			local out = Motion.now()
			run("carry", 1.3, function(_p)
				carry(IntroPlan.rise(Motion.now() - out))
			end, function()
				carry(1, 1, 0)
			end)
		end },
		-- The card lands behind it.
		{ at = R.card, run = function(instant)
			holder.Visible, top.Visible, halo.Visible = true, true, true
			if instant or reduced then
				glory(restGlory)
				return
			end
			local out = Motion.now()
			run(cardGrow, 0.9, function(_p)
				local q, size, tilt = IntroPlan.pop(Motion.now() - out)
				put(cardRest + UDim2.fromOffset(0, H * IntroPlan.CARD.rise * (1 - q)), size, tilt)
			end, function()
				put(cardRest, 1, 0)
			end)
			halt("rays")
			run("glory", M.gloryIn, function(p)
				glory(0.5 + 0.5 * MotionPlan.easeOut(p))
			end)
		end },
		-- The empty envelope drops out of the picture.
		{ at = R.fall, run = function(instant)
			if instant or not sealed then
				shut = false
				return
			end
			halt("recoil")
			local kicked = dropped
			run("fall", 0.5, function(p)
				dropped = kicked + H * 1.15 * p * p
				spun = 16 * p
			end, function()
				shut = false
			end)
		end },
		{ at = R.arrive, run = function(instant)
			if instant or reduced then
				return
			end
			cue("card")
			o.buzz("done")
			pulse(0.8)
			Shine.flare(nil, root, { at = UDim2.fromOffset(L.x, L.cardY), size = L.cardH * 1.25, from = 0.7, to = 1.7, life = 0.6, colour = Shine.WARM, art = "fx_oven_glow", peak = 0.15, z = Z.air })
			Shine.sheen(nil, holder, { delay = 0.12, life = 0.7, peak = 0.5, inset = Vector2.new(6 * slice, 6 * slice), corner = UDim.new(0, math.round(40 * slice)), colour = WHITE, z = 3, angle = 24 })
		end },
		-- It rolls down open.
		{ at = R.unroll, run = function(instant)
			note.Visible = true
			if instant or reduced or not roll then
				hang(1, 0)
				if not (instant or reduced) then
					-- Astra's roll is not here: the note swings up whole.
					local out = Motion.now()
					run("carry", 1.3, function(_p)
						carry(IntroPlan.rise(Motion.now() - out))
					end, function()
						carry(1, 1, 0)
					end)
				end
				return
			end
			cue("unroll")
			run("unroll", R.unrollFor, function(p)
				hang(IntroPlan.unroll(p))
			end)
		end },
		{ at = R.emblem, run = function(instant)
			emblem.Visible = true
			if instant or reduced then
				return
			end
			cue("emblem")
			pop(emblemGrow, M.emblemFrom, M.emblemPeak, M.emblemStamp)
			run("crest", M.emblemStamp, function(p)
				crest.Rotation = MotionPlan.tilt(p, M.emblemTilt * 3)
			end)
			Shine.ring(nil, holder, { at = emblem.Position, from = px * 0.6, to = px * 1.45, life = 0.5, colour = Shine.GOLD, peak = 0.1, z = 3, delay = 0.12 })
			Shine.flare(nil, holder, { at = emblem.Position, size = px * 1.45, from = 0.5, to = 1.7, life = M.flare, art = "fx_oven_glow", peak = 0.12, z = 3, delay = 0.08 })
		end },
		{ at = R.title, run = function(instant)
			for i, grow in letters do
				local letter = grow.Parent :: Frame
				if instant or reduced then
					letter.Visible = true
					grow.Scale = 1
				else
					run(Motion.keyOf(letter, "arrive"), (i - 1) * R.letterGap, function(_p) end, function()
						letter.Visible = true
						pop(grow, 0.4, 1.3, 0.26)
					end)
				end
			end
		end },
		-- The emblem's star catches the light, and it jumps for joy.
		{ at = R.star, run = function(instant)
			if instant or reduced then
				return
			end
			cue("star")
			star()
			run("hop", 0.42, function(p)
				local high, tall = MotionPlan.hop(p)
				crest.Position = HALF - UDim2.fromScale(0, 0.14 * high)
				crest.Size = UDim2.fromScale(2 - tall, tall)
			end, function()
				crest.Position, crest.Size = HALF, FULL
			end)
		end },
		-- The note hangs open.
		{ at = R.land, run = function(instant)
			hang(1, 0)
			partyAt = Motion.now()
			if instant or reduced then
				return
			end
			cue("hang")
			o.buzz("done")
			pulse(0.7)
			give(0.03)
			if roll then
				roll.Visible = true
				run("curl", 0.14, function(p)
					roll.Size = UDim2.fromOffset(L.noteW, rollFrom * 0.28 * (1 - p))
					roll.Position = UDim2.fromOffset(L.noteW / 2, L.noteH * (1 - 0.02 * (1 - p)))
				end, function()
					roll.Visible = false
				end)
			end
			-- It gives at its foot and settles; its flour flies.
			run("settle", 0.6, function(p)
				local s = 0.05 * sway(p * 0.6, 3.4, 7)
				note.Size = UDim2.fromOffset(L.noteW * (1 - s * 0.35), L.noteH * (1 + s))
			end, function()
				note.Size = UDim2.fromOffset(L.noteW, L.noteH)
			end)
			for i, side in { -1, 1 } do
				puff(behind, UDim2.fromOffset(L.x + side * L.noteW * 0.5, L.noteY + L.noteH * 0.47), L.noteH * 0.62, side < 0)
			end
			gleam(0.7)
			run("surge", 0.8, function(p)
				glory(1 + 0.45 * math.sin(math.pi * math.min(1, p * 1.2)) * (1 - p))
			end)
		end },
		-- The key comes down...
		{ at = R.key, run = function(instant)
			if not key or not keyCast then
				return
			end
			key.Visible, keyCast.Visible = true, true
			if instant or reduced then
				putKey(0, 0, 0, 1)
				return
			end
			local far = L.noteY - L.noteH / 2 + L.noteH * 0.4
			run("key", R.clink - R.key, function(p)
				local left, turn, size = IntroPlan.keyFall(p)
				putKey(-L.noteW * 0.06 * left, -far * left, turn, size)
			end)
		end },
		-- ...into its corner.
		{ at = R.clink, run = function(instant)
			putKey(0, 0, 0, 1)
			if instant or reduced or not key then
				return
			end
			cue("key")
			o.buzz("tick")
			pulse(0.5)
			local b = IntroPlan.onNote(IntroPlan.KEY, L.noteW)
			run("key", 0.7, function(p)
				local s = p * 0.7
				putKey(0, -L.noteH * 0.05 * math.max(0, math.sin(math.pi * math.min(1, p * 2.6))) * (1 - p), 15 * sway(s, 4, 5.5), 1 - 0.14 * sway(s, 5, 8))
			end, function()
				putKey(0, 0, 0, 1)
			end)
			Shine.ring(nil, note, { at = keyRest, from = b.w * 0.5, to = b.w * 1.5, life = 0.42, colour = Shine.GOLD, peak = 0.1, z = 4 })
			Shine.burst(nil, note, { at = keyRest, count = 7, from = b.w * 0.25, to = b.w * 0.85, size = math.max(16, b.w * 0.26), colours = { Shine.GOLD, Shine.WARM }, halo = Shine.GOLD, z = 7, seed = 12, life = 0.6, stagger = 0.06 })
			run("tip", 0.5, function(p)
				note.Rotation = IntroPlan.TILT - 0.9 * math.sin(math.pi * 2 * p) * (1 - p)
			end)
		end },
		-- Pete signs.
		{ at = R.sign, run = function(instant)
			if not sign or not pen then
				return
			end
			sign.Visible = true
			if instant or reduced then
				pen.Offset = Vector2.new(0.6, 0)
				return
			end
			cue("sign")
			run("pen", R.signFor, function(p)
				-- Quick, slow at the loops, and a flourish.
				local q = p + 0.05 * math.sin(p * 4 * math.pi)
				pen.Offset = Vector2.new(-0.56 + 1.16 * q, 0)
			end, function()
				local b = IntroPlan.onNote(IntroPlan.SIGN, L.noteW)
				glint(note, UDim2.fromOffset(b.x + b.w * 0.98, b.y + b.h * 0.6), math.max(18, b.w * 0.24), 0, 7)
			end)
		end },
		{ at = R.button, run = function(instant)
			button.frame.Visible = true
			if instant or reduced then
				return
			end
			cue("button")
			pop(buttonGrow, 0.4, 1.12, 0.4)
			-- One more cheer, from both lower corners, behind the note.
			for i, side in { -1, 1 } do
				Shine.confetti(nil, root, { at = UDim2.fromOffset(L.x + side * L.w * 0.4, H * 1.02), width = L.w * 0.16, count = if L.compact then 16 else 26, speed = H * 4.4, drag = 3, fall = H * 0.17, size = math.max(18, H * 0.046), life = 4.2, back = Z.air, front = Z.air, frontShare = 0, seed = 90 + i, room = H * 0.95, art = "fx_confetti_atlas" })
			end
			pulse(0.9)
		end },
		-- The light goes to Continue, and everything comes to rest.
		{ at = R.settle, run = function(instant)
			run("glory", if instant then 0 else M.gloryRestIn, function(p)
				glory(1 + (restGlory - 1) * MotionPlan.easeInOut(p))
			end)
			if not (instant or reduced) then
				Motion.pop(button.press, 1, 1.09, 0.4)
				sheen(0.25)
			end
		end },
		{ at = R.total, run = function(_instant)
			rested = true
		end },
	}

	-- At rest: something small now and then, never all at once, and never the words.
	local sprinkled, cheered = 0, 0
	local idle = {
		{ first = 1.8, every = 3.9, run = function()
			Motion.pop(button.press, 1, 1.045, 0.3)
			sheen(0.35)
		end },
		{ first = 0.9, every = 5.3, run = function()
			if key then
				local b = IntroPlan.onNote(IntroPlan.KEY, L.noteW)
				run("key", 0.8, function(p)
					putKey(0, 0, 5 * math.sin(p * 4 * math.pi) * (1 - p), 1)
				end)
				glint(note, keyRest + UDim2.fromOffset(-b.w * 0.24, -b.h * 0.2), math.max(18, b.w * 0.26), 0.05, 7)
			end
			pulse(0.35)
		end },
		{ first = 3.2, every = 7.1, run = function()
			gleam(1.1)
			pulse(0.45)
		end },
		{ first = 4.6, every = 8.3, run = function()
			run("crest", 0.7, function(p)
				crest.Rotation = 7 * math.sin(p * 4 * math.pi) * (1 - p)
			end)
			star(0.1)
		end },
		-- The title hops along, letter by letter.
		{ first = 2.4, every = 6.1, run = function()
			for i, grow in letters do
				after((i - 1) * 0.035, function()
					Motion.pop(grow, 1, 1.16, 0.36)
				end)
			end
			for _, side in { -1, 1 } do
				glint(top, UDim2.fromOffset(L.cardW / 2 + side * (titleW / 2 + titlePx * 0.1), L.titleY - titlePx * 0.4), titlePx * 0.8, if side < 0 then 0 else #letters * 0.035, 5)
			end
		end },
		-- Paper goes on drifting down beside the note.
		{ first = 0.6, every = 2.3, run = function()
			sprinkled += 1
			for i, side in { -1, 1 } do
				Shine.confetti(nil, root, { at = UDim2.fromOffset(L.x + side * L.w * 0.36, H * 0.02), width = L.w * 0.24, count = if L.compact then 2 else 4, speed = H * 0.12, drag = 2, fall = H * 0.15, size = math.max(16, H * 0.04), life = 6.4, back = Z.air, front = Z.air, frontShare = 0, seed = 200 + sprinkled * 2 + i, art = "fx_confetti_atlas" })
			end
		end },
		-- A bubble bursts for joy, now and then.
		{ first = 2.9, every = 3.4, run = function()
			cheered += 1
			local b = bubbles[(cheered * 17) % #bubbles + 1]
			if b.size > 0.5 and b.b.near > 0.35 and b.y > L.bar and b.y < H - L.bar and math.abs(b.x - L.x) > L.noteW / 2 then
				burst(b)
			end
		end },
	}
	local due: { number } = {}

	-- ------------------------------------------------------------------------------ the taps
	local function openUp(instant: boolean)
		openedAt = Motion.now()
		handOut = Motion.now()
		if instant or not sealed then
			return
		end
		cue("wind")
		-- It gathers itself: down, dark and still for a breath.
		windup = Motion.now()
		body.y, body.vy, body.down = math.max(body.y, 0), 0, body.y <= 0
		local from, level = body.give, light
		run("wind", R.burst, function(p)
			body.give, body.vgive = from + (-0.24 - from) * MotionPlan.easeOut(p), 0
			light = level * (1 - 0.7 * p)
			crack = IntroPlan.CRACK * (1 + 0.8 * p)
			shake = 1.6
		end, function()
			windup = nil
		end)
		say(0)
	end
	local function tap(at: Vector2?)
		if leaving or closed or openedAt or not shut or Motion.now() - began < T.drop + 0.2 then
			return
		end
		local now = Motion.now()
		quiet = now
		taps += 1
		if handAt and not handOut then
			handOut = now
		end
		if taps >= IntroPlan.TAPS then
			openUp(false)
			return
		end
		local W2 = IntroPlan.TAP[taps]
		local side = if at and math.abs(at.X - L.x) > L.env * 0.04 then (if at.X < L.x then 1 else -1) else (if taps % 2 == 1 then 1 else -1)
		IntroPlan.push(body, W2.high, W2.give, W2.tilt * side)
		cue("tap", 1 + 0.12 * (taps - 1))
		cue("paper", 1 + 0.15 * (taps - 1))
		o.buzz("tick")
		pulse(W2.pulse)
		local spot = onEnvelope(E.seal.X, E.seal.Y)
		local where = UDim2.fromOffset(spot.X, spot.Y)
		local size = E.sealPx * k
		pop(sealGrow :: UIScale, 0.82, 1.22, 0.36)
		Shine.ring(nil, fx, { at = where, from = size * 0.8, to = size * 2.3, life = 0.42, colour = Shine.GOLD, peak = 0.08, z = Z.fx })
		for _, s in { -1, 1 } do
			local foot = onEnvelope(E.size / 2 + s * 400, E.bottom - 10)
			puff(root, UDim2.fromOffset(foot.X, foot.Y), L.env * 0.42 * W2.puff, s < 0)
		end
		local was = light
		run("light", 0.3, function(p)
			light = was + (W2.light - was) * MotionPlan.easeOut(p)
			rays.setLevel(light * 0.85)
		end)
		if taps == 2 then
			-- The seal cracks and the flap comes loose.
			cue("crack")
			o.buzz("done")
			whole.Visible, halves[1].Visible, halves[2].Visible = false, true, true
			run("crack", 0.3, function(p)
				crack = IntroPlan.CRACK * MotionPlan.pop(p, 0, 1.6)
			end)
			local since = now
			run("flap", 0.8, function(_p)
				open = IntroPlan.PEEK * math.max(0, MotionPlan.sprung(Motion.now() - since, MotionPlan.SPRING.wobble))
			end)
			Shine.burst(nil, fx, { at = where, count = 9, from = size * 0.35, to = size * 1.5, size = math.max(18, size * 0.36), colours = { Shine.GOLD, Shine.WARM }, halo = Shine.GOLD, z = Z.fx, seed = 21, life = 0.5, stagger = 0.04 })
			after(0.25, function()
				if not openedAt then
					shake = W2.shake * 0.7
				end
			end)
		else
			Shine.burst(nil, fx, { at = where, count = 6, from = size * 0.4, to = size * 1.2, size = math.max(16, size * 0.28), colours = { Shine.WARM, Shine.GOLD }, halo = Shine.GOLD, z = Z.fx, seed = 20, life = 0.45, stagger = 0.04 })
		end
		say(taps + 1)
	end

	-- ------------------------------------------------------------------------------ the party
	-- Round the open note until Continue: warm light that breathes, and sparkles along the edges.
	local sparkAt, sparks = 0, 0
	local function celebrate(now: number)
		local from = partyAt
		if not from or leaving then
			return
		end
		local P = IntroPlan.PARTY
		party = if reduced then 1 else MotionPlan.easeOut(math.clamp((now - from) / P.rise, 0, 1))
		local breath = if reduced then 0 else IntroPlan.breath(now)
		sun.set(1 + 0.05 * breath, 1 - (P.sunLight + 0.1 * breath) * party)
		if softness >= 1 then
			room(1)
		end
		if o.vivid then
			o.vivid(party)
		end
		if button.frame.Visible then
			invite.setLevel((0.7 + 0.3 * breath) * party)
		end
		rim.setLevel((0.85 + 0.15 * breath) * party)
		rays.setScale(1 + (P.reach - 1) * party)
		if rested then
			rays.setLevel(restGlory * (1 + (P.rays - 1) * party) * (1 + 0.14 * breath))
			edge.setLevel(restGlory * P.edge * (1 + 0.14 * breath))
		end
		if reduced or hushed or now < sparkAt then
			return
		end
		sparkAt = now + (if L.compact then P.sparkCompact else P.spark)
		sparks += 1
		local x, y, size = IntroPlan.sparkle(sparks, L)
		Shine.twinkle(nil, fx, { at = UDim2.fromOffset(x, y), size = size, colour = if sparks % 2 == 0 then WHITE else Shine.WARM, halo = Shine.GOLD, z = Z.fx, life = 0.9, spin = if sparks % 4 < 2 then 45 else -45 })
	end

	-- ------------------------------------------------------------------------------ the clock
	local last = Motion.now()
	local said = false
	local function step()
		local now = Motion.now()
		local dt = math.clamp(now - last, 0, 0.1)
		last = now
		if closed then
			return
		end
		if waiting then
			began, lit = now - before, now
			if (loaded() and o.ready()) or now - asked >= IntroPlan.PATIENCE then
				waiting = false
				o.lift()
			end
		end
		local t = now - began
		if not leaving then
			local dark = if waiting then 1 elseif reduced then 0 else IntroPlan.black(now - lit)
			black.BackgroundTransparency = 1 - dark
			black.Visible = dark > 0.002
			setBars(if reduced then 1 else IntroPlan.bars(t))
			o.lens(if reduced then 1 else IntroPlan.lens(t))
			if softness < 1 then
				room(if reduced then 1 else MotionPlan.easeInOut(math.clamp((t - T.soft) / T.softFor, 0, 1)))
			end
			if sealed and not openedAt then
				if not shut and t >= T.drop then
					shut = true
					quiet = now + 0.8
				end
				if t >= T.call and not said then
					said = true
					say(taps + 1)
				end
				if t >= T.hand and not handAt and not handOut and (taps == 0 or now - quiet > 2.4) then
					handAt = now
				end
				-- Left alone it hops by itself, harder the more it has been teased.
				if shut and t > T.call and now - quiet > T.nudge / (1 + 0.35 * taps) then
					quiet = now
					local N = IntroPlan.NUDGE
					local more = 1 + 0.8 * taps
					IntroPlan.push(body, N.high * more, N.give, N.tilt * (if math.floor(now * 3) % 2 == 0 then 1 else -1))
					local at = onEnvelope(E.seal.X - 40, E.seal.Y - 50)
					glint(fx, UDim2.fromOffset(at.X, at.Y), math.max(20, H * 0.045))
					pulse(0.25)
				end
			elseif not sealed and not openedAt and not waiting and (t >= IntroPlan.WITHOUT or reduced) then
				-- Nothing to open: straight to the card, its beats from where the burst would be.
				openedAt = now - R.roll
			end
			local opened = openedAt
			if opened then
				local since = now - opened
				while fired < #beats and (since >= beats[fired + 1].at or reduced) do
					fired += 1
					beats[fired].run(false)
				end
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
		if shut and not windup then
			local hit = IntroPlan.move(body, dt)
			if hit > 0.5 and not openedAt then
				local loud = math.clamp(hit / 3, 0.25, 1)
				cue(if hit > 1.6 then "land" else "bounce")
				if hit > 1.6 then
					o.buzz("done")
					pulse(0.8)
				end
				for _, s in { -1, 1 } do
					puff(root, UDim2.fromOffset(L.x + s * L.env * 0.4, L.envFoot), L.env * (0.2 + 0.42 * loud), s < 0)
				end
			end
		end
		drawEnvelope(now)
		drawHand(now)
		breathe(now)
		float(now)
		celebrate(now)
		if not reduced then
			rays.setTurn(MotionPlan.raysTurn(now, if openedAt and now - openedAt > R.card then now - openedAt - R.card else math.huge) % 360)
		end
	end

	-- Straight to the resting frame.
	local function skip()
		if rested or leaving or closed then
			return
		end
		if not openedAt then
			openUp(true)
		end
		hushed = true
		for id in table.clone(keys) do
			Motion.stop(id, true)
		end
		while fired < #beats do
			fired += 1
			beats[fired].run(true)
		end
		for id in table.clone(keys) do
			Motion.stop(id, true)
		end
		handAt, handOut, windup = nil, nil, nil
		shut = false
		say(0)
		for id in table.clone(keys) do
			Motion.stop(id, true)
		end
		carry(1, 1, 0)
		put(cardRest, 1, 0)
		emblemGrow.Scale, crest.Rotation = 1, 0
		note.Size = UDim2.fromOffset(L.noteW, L.noteH)
		for _, one in words do
			one.scale.Scale = 1
		end
		putKey(0, 0, 0, 1)
		hushed = false
		cue("button")
	end

	-- Continue: the note rolls up, the card drops away, and the game comes in behind the bars.
	local connections: { RBXScriptConnection } = {}
	local function destroy()
		if closed then
			return
		end
		closed = true
		for id in table.clone(keys) do
			Motion.stop(id)
		end
		for _, c in connections do
			c:Disconnect()
		end
		gui:Destroy()
	end
	function leave()
		if leaving or closed or not openedAt then
			return
		end
		skip()
		leaving = true
		for id in table.clone(keys) do
			Motion.stop(id, true)
		end
		local finger = button.frame.AbsolutePosition + button.frame.AbsoluteSize / 2
		o.leaving()
		veil.Modal, veil.Active, veil.Interactable = false, false, false
		if reduced then
			o.lens(1)
			o.soften(0)
			o.hand(finger)
			destroy()
			o.done()
			return
		end
		cue("leave")
		local soft, had = softness, party
		run("glory", 0.2, function(p)
			rays.setLevel(restGlory * IntroPlan.PARTY.rays * (1 - p))
			edge.setLevel(restGlory * IntroPlan.PARTY.edge * (1 - p))
			party = had * (1 - p)
			if o.vivid then
				o.vivid(party)
			end
			rim.setLevel(0.85 * party)
			sun.set(1, 1 - IntroPlan.PARTY.sunLight * party)
			invite.setLevel(0.7 * party)
		end)
		if roll then
			roll.Visible = true
			run("unroll", G.roll, function(p)
				local q = 1 - MotionPlan.easeInOut(p)
				hang(q, math.sqrt(1 - q * 0.92))
				local line = L.noteH * q
				for _, one in words do
					one.gui.Visible = line > one.y
				end
				if key and keyCast and sign then
					key.Visible, keyCast.Visible = line > keyRest.Y.Offset, line > keyRest.Y.Offset
					sign.Visible = line > sign.Position.Y.Offset
				end
			end)
		end
		after(G.drop, function()
			local by = note.Position
			run("drop", G.dropFor, function(p)
				local q = p * p
				local down = UDim2.fromOffset(0, H * (1.1 * q - 0.05 * math.sin(math.pi * math.min(1, p * 1.8))))
				put(cardRest + down, 1, 5 * q)
				note.Position = by + down
				note.Rotation = IntroPlan.TILT - 9 * q
			end, function()
				holder.Visible, top.Visible, halo.Visible, note.Visible = false, false, false, false
			end)
		end)
		local lens = IntroPlan.lens(Motion.now() - began)
		after(G.room, function()
			run("room", G.roomFor, function(p)
				local q = MotionPlan.easeInOut(p)
				room(soft * (1 - q))
				o.lens(lens + (1 - lens) * q)
				off = p * p * 1.4
				for _, b in bubbles do
					b.gui.ImageTransparency = 1 - (1 - b.rest * (1 - IntroPlan.PARTY.clear)) * (1 - math.clamp((p - 0.5) / 0.5, 0, 1))
				end
			end, function()
				air.Visible = false
			end)
		end)
		after(G.bars, function()
			run("bars", G.barsFor, function(p)
				setBars(1 - MotionPlan.easeInOut(p))
			end)
		end)
		after(G.hand, function()
			cue("ready")
			o.hand(finger)
		end)
		after(G.total, function()
			destroy()
			o.done()
		end)
	end

	card.gui = gui
	card.tap = tap
	card.skip = skip
	card.go = function()
		leave()
	end
	card.state = function()
		return { since = Motion.now() - began, taps = math.min(taps, IntroPlan.TAPS), opened = openedAt ~= nil }
	end
	card.rested = function()
		return rested
	end
	card.destroy = destroy
	table.insert(connections, veil.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			local at = Vector2.new(input.Position.X, input.Position.Y) - root.AbsolutePosition
			if not openedAt then
				tap(at)
			elseif not burstBubble(at) and openedAt and Motion.now() - openedAt > R.arrive then
				skip()
			end
		end
	end))
	table.insert(connections, UserInputService.InputBegan:Connect(function(input: InputObject)
		local code = input.KeyCode
		if code == Enum.KeyCode.Return or code == Enum.KeyCode.Space or code == Enum.KeyCode.ButtonA then
			if not openedAt then
				tap()
			elseif rested then
				leave()
			end
		end
	end))
	-- Taken up again after the screen was built anew.
	if start then
		if start.opened then
			openedAt = Motion.now()
			skip()
		elseif sealed and taps > 0 then
			said, shut = true, true
			body = IntroPlan.body(0)
			local n = taps
			if n >= 1 then
				light = IntroPlan.TAP[math.min(n, #IntroPlan.TAP)].light
			end
			if n >= 2 then
				whole.Visible, halves[1].Visible, halves[2].Visible = false, true, true
				open, crack = IntroPlan.PEEK, IntroPlan.CRACK
			end
			say(n + 1)
		end
	end
	step()
	table.insert(connections, RunService.Heartbeat:Connect(step))
	return card
end

return PeteIntro
