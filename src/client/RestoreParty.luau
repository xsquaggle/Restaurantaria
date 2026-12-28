--!strict
-- What celebrates behind a restored thing's card (Lawson, 28 Dec 2026: "a burst of colorful
-- confetti synced to its arrival. Let the confetti fan out and drift down while a bubbly background
-- gently moves and pulses behind the card"). One burst of paper from behind the card on the frame
-- it reaches its size, and round bubbles that spring out with it, bob in place and breathe: a slow
-- wave that runs outward from the card, and a stronger one whenever the card asks (`pulse`).
--
-- It knows nothing of what was restored: the caller gives the card's box. The awning's own copy
-- (AwningParty) has the same feel; whichever lands second can use this one.
--
-- Art: Astra's confetti atlas (fx_confetti_atlas) and, for the bubbles, fx_party_bubbles, asked of
-- Astra by the awning. Until it is uploaded they are her soap bubble (rst_bubble) over a soft
-- tinted glow.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Art = require(ReplicatedStorage.Shared.Art)
local Motion = require(script.Parent.Motion)
local MotionPlan = require(script.Parent.MotionPlan)
local Shine = require(script.Parent.Shine)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)

local RestoreParty = {}

RestoreParty.PICTURES = { "fx_confetti_atlas", "fx_party_bubbles", "rst_bubble", "fx_oven_glow", "fx_select_ring", "fx_sparkle" }
RestoreParty.SHEET = { cols = 2, cell = 512 } -- fx_party_bubbles: four colours, 2 by 2

-- The numbers. PROPOSALS until Lawson has seen them move.
RestoreParty.PLAN = {
	clear = 0.16, -- how see-through a bubble is
	breathe = 2.8, -- seconds a breath of the bubbles takes
	depth = 0.05, -- and how much they grow with it
	pulse = 0.55, -- seconds a beat's swell takes to pass through one
	back = 1.4, -- seconds until a popped bubble comes back
	cell = 128, -- px of a piece on fx_confetti_atlas (4 by 4)
	pieces = 112,
	piecesCompact = 62,
	drag = 4.4, -- how fast the air slows the paper (1/s)
	fall = 0.17, -- of the screen's height a second it drifts down at
	life = 4.6,
	front = 0.4, -- share of the pieces that fall in front, beside the card
	seed = 41,
}

-- `wide`: how wide the card and what stands on it are together, if that is more than the card.
export type Card = { x: number, cardY: number, cardW: number, cardH: number, compact: boolean, wide: number? }
export type Party = {
	burst: () -> (), -- the card has just reached its size: paper and bubbles come out from behind it
	pulse: (strength: number) -> (), -- a beat of the card, felt in the bubbles
	step: (now: number) -> (),
	pop: (at: Vector2) -> boolean, -- a finger on a bubble
	fade: (n: number) -> (), -- 0 as it is, 1 gone
}

local MIDDLE = Vector2.new(0.5, 0.5)
local WHITE = Theme.Colour.white

-- The atlas's pieces, by how often each is thrown: mostly paper, a few stars and curls, and here
-- and there a slice of pepperoni or a leaf of basil.
local PIECES = { 1, 2, 3, 4, 5, 6, 7, 1, 2, 3, 4, 8, 9, 5, 7, 14, 15, 16, 15, 16, 3, 2, 10, 12 }

-- ---------------------------------------------------------------------------------- the bubbles

export type Bubble = { x: number, y: number, r: number, kind: number, far: number, dx: number, dy: number, phase: number }
-- How far out each sits in the margin beside the card (0 at its edge, 1 at the screen's), its
-- height (-1 the card's top, 1 its bottom), its size as a share of the card's height, its colour.
-- The right side is the left one turned over, not mirrored.
local SPOTS = {
	{ 0.04, -0.86, 0.150, 1 },
	{ 0.42, -0.98, 0.085, 2 },
	{ 0.72, -0.58, 0.128, 3 },
	{ 0.97, -0.90, 0.100, 4 },
	{ 0.96, -0.08, 0.090, 2 },
	{ 0.30, 0.74, 0.150, 3 },
	{ 0.66, 0.36, 0.070, 1 },
	{ 0.84, 0.72, 0.140, 4 },
	{ 0.50, 1.04, 0.100, 2 },
	{ 1.00, 1.06, 0.085, 1 },
}
function RestoreParty.bubbles(L: Card, viewX: number): { Bubble }
	local out: { Bubble } = {}
	local margin = viewX / 2 - L.cardW / 2
	for side = -1, 1, 2 do
		for i, s in SPOTS do
			if not (L.compact and i % 5 == 0) then
				local v = if side < 0 then s[2] else -s[2] * 0.94 + 0.05
				local x = L.x + side * (L.cardW / 2 + margin * s[1])
				local y = L.cardY + v * L.cardH / 2
				local dx, dy = (x - L.x) / (viewX / 2), (y - L.cardY) / (L.cardH / 2)
				local len = math.max(0.01, math.sqrt(dx * dx + dy * dy))
				table.insert(out, {
					x = x,
					y = y,
					r = math.max(12, s[3] * L.cardH * 0.62),
					kind = if side < 0 then s[4] else (s[4] + 1) % 4 + 1,
					far = math.clamp(len, 0, 1.4),
					dx = dx / len,
					dy = dy / len,
					phase = i * 2.4 + side,
				})
			end
		end
	end
	return out
end
-- A bubble coming out: nothing to its size with the house pop.
function RestoreParty.grow(t: number): number
	return math.max(0, MotionPlan.sprung(t, MotionPlan.SPRING.settle))
end
-- A bubble t seconds after the burst: its size (1 its own) and its middle. It springs out from
-- behind the card, bobs, and breathes; the breath runs outward, and so does a beat (`since`
-- seconds ago, `by` strong).
function RestoreParty.bubbleAt(b: Bubble, t: number, now: number, since: number, by: number, L: Card): (number, number, number)
	local P = RestoreParty.PLAN
	local out = RestoreParty.grow(t - 0.1 * b.far)
	local q = (since - 0.13 * b.far) / P.pulse
	local beat = if q > 0 and q < 1 then by * math.sin(math.pi * q ^ 0.7) * (1 - q) else 0
	local breath = P.depth * math.sin(2 * math.pi * (now / P.breathe - 0.45 * b.far))
	local size = out * (1 + breath + 0.24 * beat)
	local bob = L.cardH * 0.017
	local push = L.cardH * (0.05 * beat + 0.012 * breath / P.depth)
	local x = b.x - b.dx * L.cardW * 0.22 * (1 - out) + bob * math.sin(now * 0.83 + b.phase) + b.dx * push
	local y = b.y - b.dy * L.cardH * 0.22 * (1 - out) + bob * 1.3 * math.sin(now * 1.07 + b.phase * 1.7) + b.dy * push
	return size, x, y
end

-- ------------------------------------------------------------------------------------ the paper

export type Paper = { x: number, y: number, vx: number, vy: number, drag: number, fall: number, size: number, piece: number, front: boolean, delay: number, life: number, sway: number, rate: number, phase: number, spin: number, turn: number, tumble: number }
-- Where they are thrown to is spread evenly over the screen round the card, down to a little below
-- its middle; each leaves the card's outline on the straight way there, from behind what hides it,
-- so there is paper to see on the very first frame. `clear` is how far to each side of the card's
-- middle nothing may fall in front (the words, and the thing itself).
function RestoreParty.confetti(L: Card, viewX: number, viewY: number, inset: number, clear: number): { Paper }
	local P = RestoreParty.PLAN
	local rng = Random.new(P.seed)
	local n = if L.compact then P.piecesCompact else P.pieces
	local out: { Paper } = {}
	local tall = viewY + inset
	local halfW, halfH = math.max(L.cardW, L.wide or 0) / 2, L.cardH / 2
	local lowest = L.cardY + halfH * 0.3
	local k = 0
	for i = 1, n do
		local drag = P.drag * rng:NextNumber(0.9, 1.12)
		-- The next place of an even scatter (the R2 sequence) that the card does not hide. The thing
		-- itself is wider than the card, but not up beside the title.
		local toX: number, toY: number, dx: number, dy: number
		repeat
			k += 1
			toX = viewX * (-0.02 + 1.04 * (k * 0.7548777 % 1))
			toY = -inset + (lowest + inset) * (-0.04 + 1.04 * (k * 0.5698403 % 1))
			dx, dy = toX - L.x, toY - L.cardY
		until k > 60 * n or math.abs(dy) > halfH or math.abs(dx) > (if dy < -halfH * 0.6 then L.cardW / 2 else halfW)
		-- Where the way there leaves the card.
		local edge = 0.97 * math.min(1, halfW / math.max(1, math.abs(dx)), halfH / math.max(1, math.abs(dy)))
		local x, y = L.x + dx * edge, L.cardY + dy * edge
		local front = math.abs(toX - L.x) > clear and rng:NextNumber() < P.front * 1.5
		if front then
			y = L.cardY - halfH * rng:NextNumber(0.55, 0.95)
			toY = math.min(toY, y - tall * 0.05)
		end
		out[i] = {
			x = x,
			y = y,
			vx = (toX - x) * drag,
			vy = (toY - y) * drag,
			drag = drag,
			fall = P.fall * tall * rng:NextNumber(0.72, 1.2),
			size = math.max(14, L.cardH * 0.074 * rng:NextNumber(0.78, 1.18) * (if front then 1.2 else 1)),
			piece = PIECES[rng:NextInteger(1, #PIECES)],
			front = front,
			delay = rng:NextNumber(0, 0.03),
			life = P.life * rng:NextNumber(0.78, 1.08),
			sway = tall * rng:NextNumber(0.012, 0.034),
			rate = rng:NextNumber(1.9, 3.3),
			phase = rng:NextNumber(0, 6.28),
			spin = rng:NextNumber(40, 150) * (if rng:NextNumber() < 0.5 then -1 else 1),
			turn = rng:NextNumber(0, 360),
			tumble = rng:NextNumber(2.4, 6),
		}
	end
	return out
end
-- One piece t seconds after the burst, or nil when it is over.
function RestoreParty.paperAt(p: Paper, t: number): { x: number, y: number, turn: number, face: number, scale: number, fade: number }?
	local s = t - p.delay
	if s >= p.life then
		return nil
	end
	s = math.max(0, s)
	local slow = 1 - math.exp(-p.drag * s)
	return {
		x = p.x + p.vx / p.drag * slow + p.sway * math.sin(p.rate * s + p.phase) * slow,
		y = p.y + p.vy / p.drag * slow + p.fall * (s - slow / p.drag),
		turn = p.turn + p.spin * (0.55 * s + 1.5 * slow),
		face = math.max(0.16, math.abs(math.cos(p.tumble * s + p.phase))),
		scale = 0.6 + 0.4 * MotionPlan.easeOut(math.min(1, s / 0.12)),
		fade = math.clamp((s / p.life - 0.8) / 0.2, 0, 1),
	}
end

-- ------------------------------------------------------------------------------------- on screen

-- `parent` fills the screen. ZIndex 3 to 4 is used behind the card and 10 in front of it.
function RestoreParty.new(parent: GuiObject, L: Card, view: Vector2, inset: number, clear: number, reduced: boolean): Party
	local P = RestoreParty.PLAN
	local gone = 0

	type Bit = { spot: Bubble, gui: GuiObject, scale: UIScale, parts: { { gui: ImageLabel, rest: number } }, poppedAt: number, x: number, y: number, size: number }
	local air = Ui.new("Frame", { Name = "Bubbles", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 3, Visible = false, Parent = parent })
	local sheet = Art.has("fx_party_bubbles")
	local bubbles: { Bit } = {}
	for i, spot in RestoreParty.bubbles(L, view.X) do
		local px = math.round(spot.r * 2)
		local gui = Ui.new("Frame", { Name = "Bubble", BackgroundTransparency = 1, AnchorPoint = MIDDLE, Position = UDim2.fromOffset(spot.x, spot.y), Size = UDim2.fromOffset(px, px), ZIndex = 3, Parent = air })
		local parts = {}
		local function part(name: string, share: number, colour: Color3, rest: number): ImageLabel
			local made = Ui.new("ImageLabel", { Name = name, BackgroundTransparency = 1, AnchorPoint = MIDDLE, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(share, share), ImageColor3 = colour, ImageTransparency = rest, ZIndex = 3, Parent = gui })
			Art.apply(made, name)
			table.insert(parts, { gui = made, rest = rest })
			return made
		end
		if sheet then
			local ball = part("fx_party_bubbles", 1, WHITE, P.clear + 0.1 * spot.far)
			local S = RestoreParty.SHEET
			ball.ImageRectSize = Vector2.new(S.cell, S.cell)
			ball.ImageRectOffset = Vector2.new((spot.kind - 1) % S.cols * S.cell, (spot.kind - 1) // S.cols * S.cell)
		else
			part("fx_oven_glow", 1.02, Theme.Party[spot.kind], 0.35)
			part("rst_bubble", 1, WHITE:Lerp(Theme.Party[spot.kind], 0.25), 0.15)
		end
		bubbles[i] = { spot = spot, gui = gui, scale = Motion.scale(gui), parts = parts, poppedAt = -10, x = spot.x, y = spot.y, size = 1 }
	end

	type Flying = { throw: Paper, gui: ImageLabel }
	local papers: { Flying } = {}
	local burstAt: number? = nil
	local pulseAt, pulseBy = -10, 0
	local function throw()
		if reduced or not Art.has("fx_confetti_atlas") then
			return
		end
		for _, t in RestoreParty.confetti(L, view.X, view.Y, inset, clear) do
			local gui = Ui.new("ImageLabel", { Name = "Paper", BackgroundTransparency = 1, AnchorPoint = MIDDLE, Size = UDim2.fromOffset(t.size, t.size), Visible = false, ZIndex = if t.front then 10 else 4, Parent = parent })
			Art.apply(gui, "fx_confetti_atlas")
			gui.ImageRectSize = Vector2.new(P.cell, P.cell)
			gui.ImageRectOffset = Vector2.new((t.piece - 1) % 4 * P.cell, (t.piece - 1) // 4 * P.cell)
			table.insert(papers, { throw = t, gui = gui })
		end
	end

	local function step(now: number)
		if not burstAt then
			return
		end
		local t = now - burstAt
		for _, b in bubbles do
			local s = b.spot
			local size, x, y
			if reduced then
				size, x, y = 1, s.x, s.y
			else
				size, x, y = RestoreParty.bubbleAt(s, t, now, now - pulseAt, pulseBy, L)
			end
			local since = now - b.poppedAt
			if since < P.back then
				size = 0
			elseif since < P.back + 1 then
				size *= RestoreParty.grow(since - P.back)
			end
			b.x, b.y, b.size = x, y, size
			b.gui.Visible = size > 0.02
			b.gui.Position = UDim2.fromOffset(x, y)
			b.scale.Scale = math.max(0.02, size)
		end
		for i = #papers, 1, -1 do
			local p = papers[i]
			local f = RestoreParty.paperAt(p.throw, t)
			if not f then
				p.gui:Destroy()
				table.remove(papers, i)
			else
				local g = p.gui
				g.Visible = true
				g.Position = UDim2.fromOffset(f.x, f.y)
				g.Rotation = f.turn
				-- End over end: it narrows, and darkens as it turns its edge.
				g.Size = UDim2.fromOffset(p.throw.size * f.scale * f.face, p.throw.size * f.scale)
				g.ImageColor3 = WHITE:Lerp(Theme.Light.shadow, (1 - f.face) * 0.28 + (if p.throw.front then 0 else 0.05))
				g.ImageTransparency = 1 - (1 - f.fade) * (1 - gone)
			end
		end
	end

	return {
		burst = function()
			if burstAt then
				return
			end
			burstAt = Motion.now()
			air.Visible = true
			throw()
			step(Motion.now())
		end,
		pulse = function(strength)
			pulseAt, pulseBy = Motion.now(), strength
		end,
		step = step,
		pop = function(at)
			if not burstAt or reduced then
				return false
			end
			for i = #bubbles, 1, -1 do
				local b = bubbles[i]
				if b.size > 0.5 and (Vector2.new(b.x, b.y) - at).Magnitude <= math.max(24, b.spot.r * b.size) then
					b.poppedAt = Motion.now()
					local where = UDim2.fromOffset(b.x, b.y)
					local px = b.spot.r * 2
					Shine.ring(nil, air, { at = where, from = px * 0.8, to = px * 1.5, life = 0.3, colour = WHITE, peak = 0.3, z = 4 })
					Shine.twinkle(nil, air, { at = where, size = math.clamp(px * 0.7, 24, 90), colour = WHITE, halo = Shine.GOLD, z = 4, life = 0.4 })
					return true
				end
			end
			return false
		end,
		fade = function(n)
			gone = n
			for _, b in bubbles do
				for _, p in b.parts do
					p.gui.ImageTransparency = 1 - (1 - p.rest) * (1 - n)
				end
			end
		end,
	}
end

return RestoreParty
