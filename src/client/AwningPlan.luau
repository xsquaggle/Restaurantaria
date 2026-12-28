--!strict
-- The awning restoration's plan: its timings, how the cloth moves, what counts as swept, how far
-- the cord has to be pulled, and where everything goes. Pure: no instances and no engine calls,
-- so every number here is checked offline (tests/awning_plan_check.luau). The presentation is
-- AwningCloth (the cloth), AwningRestore (the hands-on scene) and AwningReveal (the card);
-- ownership and the guest it brings are the server's (Progression) and are not touched from here.
--
-- Lawson's direction (28 Dec 2026): "Start with leaves and debris on the awning. Let the player
-- swipe them away, with the leaves moving in the direction of the swipe and the clean fabric
-- showing underneath. Then let them pull the cord so the fresh striped awning unfurls and bounces
-- into place." and "the freshly restored awning is the hero".
--
-- Places on the awning are in the px of its picture, PICTURE.w x PICTURE.h (tools/awning renders
-- it from the approved model). `u` runs along the cloth, 0 at its left edge and 1 at its right,
-- where the cord hangs. `ext` is how far the cloth is out: 0 rolled up at the bar, 1 fully open.

local MotionPlan = require(script.Parent.MotionPlan)

local AwningPlan = {}

-- ------------------------------------------------------------------------------ the pictures

AwningPlan.PICTURE = {
	w = 2048,
	h = 640,
	left = 130, -- the cloth's own edges
	right = 1918,
	middle = 1024, -- its two halves lie one under the other on the sheet and meet here
	wall = 129, -- the top of the canvas picture (the bar covers the first 46 px of it)
	open = 300, -- from there to the front edge, fully open
	canvas = 330, -- the height of the canvas picture (30 px run on behind the valance)
	valance = 156,
	-- What is seen of it, for the layouts: past the bar's ends and the arms' knobs.
	seenL = 58,
	seenR = 1990,
	seenT = 54,
	seenB = 571,
}

export type Box = { x: number, y: number, w: number, h: number }
-- Where each piece is on its sheet. awn_cloth, awn_dust and awn_light share one layout.
AwningPlan.CLOTH = {
	canvas = { { x = 0, y = 0, w = 898, h = 330 }, { x = 0, y = 334, w = 898, h = 330 } },
	valance = { { x = 0, y = 668, w = 898, h = 156 }, { x = 0, y = 828, w = 898, h = 156 } },
	from = { 130, 1020 }, -- the picture's x at each half's left edge
} :: { canvas: { Box }, valance: { Box }, from: { number } }
AwningPlan.PARTS = {
	-- The halves meet without a lap: where they lay over each other their soft edge showed as a notch.
	bar = { { x = 0, y = 0, w = 918, h = 121 }, { x = 4, y = 125, w = 918, h = 121 } },
	barAt = { 106, 1024 },
	barTop = 54,
	arm = { { x = 0, y = 250, w = 135, h = 222 }, { x = 141, y = 250, w = 135, h = 222 } },
	armAt = { 59, 1854 },
	armTop = 277,
	armKnob = 112, -- the arm picture's last px: the round knob, which never stretches
	knob = { x = 282, y = 250, w = 126, h = 153 },
	rope = { x = 968, y = 250, w = 56, h = 772 },
	glow = { x = 0, y = 480, w = 880, h = 348 },
	glowPad = 140, -- px of the picture the soft silhouette runs past it on every side
} :: { [string]: any }
-- awn_leaves: four across, two down.
AwningPlan.LEAVES = { cols = 4, rows = 2, w = 1024, h = 512, count = 8 }

-- ---------------------------------------------------------------------------------- timings

-- The hands-on part. PROPOSALS until Lawson has played them.
AwningPlan.T = {
	enter = 0.8, -- the camera goes in to the window
	look = 0.4, -- a beat to see the state it is in before the first instruction
	hint = 1.8, -- idle this long: the wind shows what to do
	stripe = 0.34, -- a stripe that is mostly swept finishes itself in this long
	cheer = 0.42, -- the last stripe's gleam before the cord comes down
	drop = 0.5, -- the cord swings in
	auto = 0.2, -- a tap on the cord: it is pulled for the player in this long
	home = 0.36, -- after Continue: the awning goes back over the window
	hang = 0.8, -- and is seen there, in its breeze, before the shop comes back
}

-- The celebration, from the moment the cord lets go (Lawson's beats; seconds).
AwningPlan.REVEAL = {
	curl = 0.24, -- 0.00-0.30: the catch lets go, the cloth springs up to the bar
	fall = 0.30, -- 0.30-0.70: it unfurls, from the cord's side across
	sweepIn = 0.09, -- how much later the far side falls
	drop = 0.50, -- it snaps open: the thump
	shine = 0.72, -- 0.70-1.05: light sweeps over the cloth, loose leaves scatter as it passes
	shineFor = 0.42,
	room = 0.86, -- the room behind goes soft and warm
	roomFor = 0.70, -- (and its camera goes back out behind the card)
	burst = 1.05, -- 1.05-1.40: the burst...
	card = 1.12, -- ...and the card springs out behind the awning
	arrive = 1.27, -- the frame it first reaches its size: thump, confetti and bubbles, all at once
	emblem = 1.34,
	title = 1.42, -- 1.40-1.85: letter by letter
	letterGap = 0.031,
	gust = 1.86, -- 1.85-2.40: a gust runs through the cloth and it settles
	gustFor = 0.62,
	land = 2.22, -- the cloth comes to rest on the card
	reward = 2.40, -- 2.40-3.00: the benefit
	payoff = 2.66,
	settle = 2.80, -- the light goes to Continue
	total = 3.05,
}

-- --------------------------------------------------------------------------------- the cloth

AwningPlan.HANG = {
	ext = 0.47, -- half shut, as it was left
	sag = 0.10, -- hanging in its middle under the leaves
	droop = 0.05, -- and lower on the cord's side
	curl = 0.20, -- how far out it stays when it has sprung up
	pull = 0.13, -- a full pull drags its corner down this much
}
-- The unfurl: a springy bounce, looser than the house settle so the cloth reads as cloth.
AwningPlan.UNFURL = { f = 2.45, z = 0.36 }

local function clamp01(x: number): number
	return if x < 0 then 0 elseif x > 1 then 1 else x
end

-- The cloth as it hangs before the cord is pulled. pull: 0..1 of a full pull.
function AwningPlan.hang(u: number, pull: number): number
	local H = AwningPlan.HANG
	return H.ext + H.sag * math.max(0, math.sin(math.pi * u)) ^ 1.4 + H.droop * u * u + H.pull * pull * u ^ 3
end

-- How far out the cloth is, t seconds after the cord let go.
function AwningPlan.unfurl(t: number, u: number, pull: number): number
	local H, R = AwningPlan.HANG, AwningPlan.REVEAL
	local late = (1 - u) * R.sweepIn
	local from = AwningPlan.hang(u, pull)
	if t < R.fall + late then
		local q = clamp01((t - late * 0.6) / R.curl)
		-- Up quickly, a little past its roll and back.
		return from + (H.curl - from) * MotionPlan.pop(q, 0, 1.12)
	end
	return H.curl + (1 - H.curl) * MotionPlan.spring(t - R.fall - late, AwningPlan.UNFURL.f, AwningPlan.UNFURL.z)
end

-- The valance hangs loose from the front edge, so it answers a moment later: blown up while the
-- cloth falls, thrown down when it stops. 1 is its own length.
function AwningPlan.swing(t: number, u: number): number
	local R = AwningPlan.REVEAL
	local s = t - R.fall - (1 - u) * R.sweepIn
	if s <= 0 then
		return 1 - 0.22 * clamp01(t / R.curl) * (if t < 0 then 0 else 1)
	end
	return 0.78 + 0.22 * clamp01(s / 0.12) + 0.42 * math.exp(-4.6 * s) * math.sin(2 * math.pi * 2.6 * s - 1.35) * clamp01(s / 0.08)
end

-- Wind in the cloth: a wave that travels from the cord's side to the far one. Returns the rise
-- (px of the picture) at u; `strength` 1 is the gust, about 0.16 the breeze at rest.
function AwningPlan.wave(t: number, u: number, strength: number): number
	local along = 1 - u
	return strength * (13 * math.sin(2 * math.pi * (1.35 * along - 1.75 * t)) + 5.5 * math.sin(2 * math.pi * (2.6 * along - 2.3 * t) + 1.1))
end

-- The gust's strength over its life q (0..1): in quickly, out slowly.
function AwningPlan.gust(q: number): number
	if q <= 0 or q >= 1 then
		return 0
	end
	return math.sin(math.pi * q ^ 0.62) ^ 1.3
end

-- Folds: a slope toward the light is bright, away from it dim. `slope` in px of rise per px along.
function AwningPlan.shade(slope: number): number
	-- Level at both ends, so no fold has a hard edge.
	local q = clamp01((slope + 0.01) / 0.15)
	return 1 - 0.15 * q * q * (3 - 2 * q)
end

-- How bright the travelling light is at u when its middle is at `at`.
function AwningPlan.band(u: number, at: number, wide: number): number
	local d = (u - at) / wide
	return math.exp(-d * d)
end

-- Columns for a cloth this wide on screen: narrow enough that a wave has no steps in it.
function AwningPlan.columns(px: number): number
	return 2 * math.clamp(math.round(px / 7 / 2), 18, 84)
end

-- -------------------------------------------------------------------------------- the sweep

AwningPlan.STRIPES = 5
AwningPlan.SWEEP = {
	enough = 0.62, -- a stripe this clean, with its leaves gone, finishes itself
	soft = 0.6, -- the brush's edge, as a share of its reach
	near = 1.7, -- leaves within this many reaches are rustled
	speed = 1.05, -- how much of the hand's speed a leaf takes
	least = 0.85, -- widths of the awning a second: the slowest a swept leaf leaves
	most = 2.1,
	lift = 0.34, -- thrown up a little as well
	assist = 0.62, -- hold the button: awning widths a second
}

export type Leaf = {
	u: number, -- along the cloth
	v: number, -- 0 at the bar, 1 at the valance's edge
	kind: number, -- 1..LEAVES.count
	size: number, -- px of the picture
	turn: number, -- degrees
	stripe: number,
}

function AwningPlan.stripeOf(u: number): number
	return math.clamp(math.floor(u * AwningPlan.STRIPES) + 1, 1, AwningPlan.STRIPES)
end

-- The leaves on the awning: the same every time, some on each stripe, heaped where the cloth sags.
-- `small`: a phone gets fewer and larger ones.
function AwningPlan.leaves(small: boolean): { Leaf }
	local out: { Leaf } = {}
	local each = if small then 3 else 4
	-- A fixed scatter: numbers from the golden ratio, so no two lie alike.
	local n = 0
	for s = 1, AwningPlan.STRIPES do
		for i = 1, each do
			n += 1
			local a = (n * 0.6180339) % 1
			local b = (n * 0.7548776 + 0.3) % 1
			local u = (s - 1 + (i - 0.5 + (a - 0.5) * 0.7) / each) / AwningPlan.STRIPES
			local big = if (n * 5) % 7 < 3 then 1.18 else 0.94
			table.insert(out, {
				u = math.clamp(u, 0.03, 0.97),
				v = 0.30 + 0.55 * ((i % 2) * 0.5 + b * 0.5),
				kind = (n * 3) % AwningPlan.LEAVES.count + 1,
				size = (if small then 142 else 114) * big,
				turn = a * 360,
				stripe = s,
			})
		end
	end
	return out
end

-- The dust: one number per column, 1 dusty to 0 clean.
export type Field = { n: number, dust: { number }, left: { number }, done: { boolean }, count: number }

function AwningPlan.field(n: number, leaves: { Leaf }): Field
	local field: Field = { n = n, dust = table.create(n, 1), left = table.create(AwningPlan.STRIPES, 0), done = table.create(AwningPlan.STRIPES, false), count = 0 }
	for _, leaf in leaves do
		field.left[leaf.stripe] += 1
	end
	return field
end

function AwningPlan.columnAt(field: Field, i: number): number
	return (i - 0.5) / field.n
end

-- The hand went over the cloth from u0 to u1 (reach: its half width). Returns how much came off.
function AwningPlan.brush(field: Field, u0: number, u1: number, reach: number): number
	local lo, hi = math.min(u0, u1), math.max(u0, u1)
	local soft = reach * AwningPlan.SWEEP.soft
	local off = 0
	for i = 1, field.n do
		local u = AwningPlan.columnAt(field, i)
		local past = math.max(lo - u, u - hi, 0)
		if past < reach then
			local left = clamp01((past - (reach - soft)) / soft)
			if left < field.dust[i] then
				off += field.dust[i] - left
				field.dust[i] = left
			end
		end
	end
	return off / field.n
end

-- A leaf left the cloth.
function AwningPlan.gone(field: Field, stripe: number)
	field.left[stripe] = math.max(0, field.left[stripe] - 1)
end

function AwningPlan.clean(field: Field, stripe: number): number
	local sum, n = 0, 0
	for i = 1, field.n do
		if AwningPlan.stripeOf(AwningPlan.columnAt(field, i)) == stripe then
			sum += 1 - field.dust[i]
			n += 1
		end
	end
	return if n > 0 then sum / n else 1
end

-- The stripes that are clean enough now and were not before.
function AwningPlan.finished(field: Field): { number }
	local out = {}
	for s = 1, AwningPlan.STRIPES do
		if not field.done[s] and field.left[s] == 0 and AwningPlan.clean(field, s) >= AwningPlan.SWEEP.enough then
			field.done[s] = true
			field.count += 1
			table.insert(out, s)
		end
	end
	return out
end

-- What a finished stripe has left goes over `dt` seconds.
function AwningPlan.tidy(field: Field, dt: number)
	local k = dt / AwningPlan.T.stripe
	for i = 1, field.n do
		if field.dust[i] > 0 and field.done[AwningPlan.stripeOf(AwningPlan.columnAt(field, i))] then
			field.dust[i] = math.max(0, field.dust[i] - k)
		end
	end
end

-- How a swept leaf leaves: the way the hand was going (dx, dy: a step of the swipe; speed in
-- awning widths a second), thrown up a little. Returns its velocity in widths a second.
function AwningPlan.launch(dx: number, dy: number, speed: number, jitter: number): (number, number)
	local S = AwningPlan.SWEEP
	local d = math.sqrt(dx * dx + dy * dy)
	local ux, uy = 0, -1
	if d > 1e-4 then
		ux, uy = dx / d, dy / d
	end
	local v = math.clamp(speed * S.speed, S.least, S.most) * (1 + 0.3 * jitter)
	return ux * v + 0.12 * jitter, uy * v - S.lift * (0.8 + 0.4 * math.abs(jitter))
end

-- Where it is s seconds later (widths), slowed by the air and falling as leaves do, side to side.
AwningPlan.AIR = { drag = 2.4, fall = 0.62, sway = 0.024, rate = 7 }
function AwningPlan.drift(s: number, vx: number, vy: number, phase: number): (number, number)
	local A = AwningPlan.AIR
	local slow = 1 - math.exp(-A.drag * s)
	local x = vx / A.drag * slow
	local y = vy / A.drag * slow + A.fall * (s - slow / A.drag)
	return x + A.sway * math.sin(A.rate * s + phase) * slow, y
end

-- Hold to sweep: a path along the awning, up and down as it goes. along: widths travelled.
function AwningPlan.assistAt(along: number): (number, number)
	local lap = along % 2
	local u = if lap <= 1 then lap else 2 - lap
	return u, 0.55 + 0.22 * math.sin(along * 26)
end

-- ---------------------------------------------------------------------------------- the cord

AwningPlan.CORD = {
	u = 0.88, -- where it hangs
	rest = 118, -- px of the picture between the valance's edge and the knob
	full = 0.115, -- a full pull, as a share of the awning's width...
	min = 56, -- ...in screen px between these
	max = 128,
	keep = 0.45, -- let go past this and it comes
	tapPx = 12,
	tapTime = 0.4,
	reach = 52, -- px round the knob that count as on it
}

function AwningPlan.fullPull(px: number): number
	return math.clamp(px * AwningPlan.CORD.full, AwningPlan.CORD.min, AwningPlan.CORD.max)
end

-- The cord gives easily at first and stiffens: what the knob moves for a hand `drag` px down.
function AwningPlan.stretch(drag: number, full: number): number
	if drag <= 0 then
		return -8 * (1 - math.exp(drag / 24))
	end
	return full * 1.08 * (1 - math.exp(-1.35 * drag / full))
end

-- After it lets go the knob flies up and swings: px of the picture it is below its rest, and
-- degrees it hangs from straight.
function AwningPlan.whip(t: number, pull: number): (number, number)
	local up = -190 * MotionPlan.easeOut(clamp01(t / 0.2)) + 40 * pull * math.exp(-t * 14)
	return up, 26 * math.exp(-3.2 * t) * math.sin(2 * math.pi * 2.6 * t)
end

-- --------------------------------------------------------------------------------- the light

AwningPlan.CUE = {
	touch = { voice = "tick", pitch = 0.7, gain = 0.32 },
	swish = { voice = "whoosh", pitch = 1.5, gain = 0.16 },
	leaf = { voice = "tick", pitch = 1.35, gain = 0.3 },
	stripe = { voice = "note", pitch = 1, gain = 0.42 },
	cheer = { voice = "bell", pitch = 1, gain = 0.3 },
	cord = { voice = "tick", pitch = 0.9, gain = 0.4 },
	creak = { voice = "tick", pitch = 0.62, gain = 0.26 },
	catch = { voice = "thump", pitch = 1.7, gain = 0.4 },
	fall = { voice = "whoosh", pitch = 0.9, gain = 0.42 },
	open = { voice = "thump", pitch = 0.95, gain = 0.55 },
	shine = { voice = "whoosh", pitch = 1.8, gain = 0.2 },
	star = { voice = "note", pitch = 3 / 2, gain = 0.3 },
	card = { voice = "thump", pitch = 0.9, gain = 0.5 },
	party = { voice = "bell", pitch = 1.5, gain = 0.26 },
	pop = { voice = "note", pitch = 2, gain = 0.28 },
	gust = { voice = "whoosh", pitch = 1.2, gain = 0.22 },
	land = { voice = "thump", pitch = 1.2, gain = 0.32 },
	reward = { voice = "note", pitch = 2, gain = 0.5 },
	home = { voice = "tick", pitch = 1.25, gain = 0.4 },
} :: { [string]: { voice: string, pitch: number, gain: number } }

-- How much of the way out to the room's own view the camera goes behind the card: as far as the
-- painting still fills the screen. All the way out, the parts the rail and the tabs cover showed bare.
AwningPlan.AWAY = 0.55

-- The stripes' notes: a major scale up to the octave's fifth step, so five make a little tune.
AwningPlan.SCALE = { 1, 9 / 8, 5 / 4, 3 / 2, 2 }

-- --------------------------------------------------------------------------------- layouts

-- The hands-on scene in a view under a top bar of `inset` px: the awning's picture (its middle and
-- its width) and the window it hangs on, which the camera brings to that place.
export type SceneLayout = { compact: boolean, x: number, y: number, w: number, k: number, titlePx: number, titleY: number, window: Box }
-- The window behind an awning: its width against the picture's, and where the awning's bar is on it.
AwningPlan.WINDOW = { share = 0.80, bar = 0.035, aspect = 0.70 }
function AwningPlan.sceneLayout(viewX: number, viewY: number, inset: number): SceneLayout
	local P = AwningPlan.PICTURE
	local compact = viewY + inset < 520
	local w = math.round(math.min(viewX * (if compact then 0.80 else 0.82), viewY * (if compact then 1.95 else 1.52)))
	local k = w / P.w
	local titlePx = math.round(math.clamp(math.min(viewX * 0.062, viewY * 0.085), 22, 88))
	-- The title, its hint and the pips go over it, the cord and the buttons under it.
	local titleY = math.max(titlePx * 0.72 + 4 - math.max(0, inset - 12), viewY * (if compact then 0.055 else 0.095))
	local top = titleY + titlePx * 0.75 + (if compact then 46 else 70)
	local window = P.right - P.left
	local windowW = window * k * AwningPlan.WINDOW.share / 0.873
	local y = top + (P.h / 2 - P.seenT) * k
	return {
		compact = compact,
		x = viewX / 2,
		y = y,
		w = w,
		k = k,
		titlePx = titlePx,
		titleY = titleY,
		window = { x = viewX / 2 - windowW / 2, y = top + 14 * k, w = windowW, h = windowW * AwningPlan.WINDOW.aspect },
	}
end

-- The window painted on the Order room's backdrop, as shares of the picture (bg_order, measured on
-- a capture at 1920 x 1080).
AwningPlan.PAINTED = { x = 0.0971, y = 0.046, w = 0.301, h = 0.326 }
function AwningPlan.painted(w: number, h: number): Box
	local s = AwningPlan.PAINTED
	return { x = s.x * w, y = s.y * h, w = s.w * w, h = s.h * h }
end
-- Where the restored awning hangs in the room, as a window's box: on the painted window, but its bar
-- no higher than `under` (the top bar's lower edge, so a phone shows all of it) and its ends inside
-- `left`..`right` (what the screen shows of the picture beside the rail). Any units.
function AwningPlan.inRoom(window: Box, under: number, left: number, right: number): Box
	local P = AwningPlan.PICTURE
	local _, y, w = AwningPlan.onWindow(window)
	local k = w / P.w
	local clear = 0.015 * window.h
	local wide = (P.seenR - P.seenL) * k
	local x = window.x + window.w / 2
	x = math.max(left + clear + wide / 2, math.min(x, right - clear - wide / 2))
	local down = under + clear - (y - (P.h / 2 - P.seenT) * k)
	-- A sliver of window between the two bars is closed: the painting's own faded awning showed in it.
	if down < -0.12 * window.h then
		down = 0
	end
	return { x = x - window.w / 2, y = window.y + down, w = window.w, h = window.h }
end

-- How much closer the camera goes so the painting reaches both sides of the screen: `left` and
-- `right` px of screen beside the window's middle, of which the picture covers `hasL` and `hasR`.
function AwningPlan.closer(left: number, hasL: number, right: number, hasR: number): number
	return math.max(1, left * 1.012 / hasL, right * 1.012 / hasR)
end

-- The awning's picture over a window at `box`: the middle and the width.
function AwningPlan.onWindow(box: Box): (number, number, number)
	local P = AwningPlan.PICTURE
	local w = box.w * 0.873 / AwningPlan.WINDOW.share * P.w / (P.right - P.left)
	local k = w / P.w
	return box.x + box.w / 2, box.y - 14 * k + (P.h / 2 - P.seenT) * k, w
end

-- The card, by the counter's own measures (RestorePlan.revealLayout): about four fifths of the
-- screen high, the awning as wide as three quarters of the screen and past both its edges.
export type CardLayout = { unit: number, compact: boolean, x: number, cardW: number, cardH: number, cardY: number, heroW: number, heroY: number, emblemPx: number, emblemY: number, titlePx: number, titleY: number, rewardH: number, rewardY: number, iconPx: number, numberPx: number, labelPx: number, buttonW: number, buttonH: number, buttonY: number }
function AwningPlan.cardLayout(viewX: number, viewY: number, inset: number): CardLayout
	local P = AwningPlan.PICTURE
	local tall = viewY + inset
	local compact = tall < 520
	local cardH = math.round(tall * (if compact then 0.84 else 0.82))
	local unit = cardH / 850
	local heroW = math.round(math.min(viewX * (if compact then 0.76 else 0.78), tall * (if compact then 1.42 else 1.56)))
	local k = heroW / P.w
	local cardW = math.round(math.min(if compact then viewX * 0.62 else 830 * unit, (P.seenR - P.seenL) * k / 1.13))
	local emblemPx = math.round(if compact then cardH * 0.235 else 206 * unit)
	local over = emblemPx * (if compact then 0.52 else 0.46)
	local cardTop = (tall - cardH - over) / 2 + over - inset
	local titlePx = math.round(if compact then cardH * 0.108 else 80 * unit)
	local iconPx = math.round(if compact then cardH * 0.158 else 134 * unit)
	local buttonH = math.max(48, math.round((if compact then 0 else 88) * unit))
	local seen = (P.seenB - P.seenT) * k
	local inside = emblemPx - over
	local gap = (cardH - (inside + titlePx + seen + iconPx + buttonH)) / 5.1
	local titleY = inside + gap * 0.5 + titlePx / 2
	local heroTop = titleY + titlePx / 2 + gap * 0.95
	local rewardY = heroTop + seen + gap * 1.4 + iconPx / 2 -- the guests stand clear of the cloth
	local buttonY = rewardY + iconPx / 2 + gap * 0.85 + buttonH / 2
	return {
		unit = unit,
		compact = compact,
		x = viewX / 2,
		cardW = cardW,
		cardH = cardH,
		cardY = cardTop + cardH / 2,
		heroW = heroW,
		heroY = cardTop + heroTop + (P.h / 2 - P.seenT) * k,
		emblemPx = emblemPx,
		emblemY = emblemPx / 2 - over,
		titlePx = titlePx,
		titleY = titleY,
		rewardH = iconPx,
		rewardY = rewardY,
		iconPx = iconPx,
		numberPx = math.round(if compact then cardH * 0.135 else 122 * unit),
		labelPx = math.max(16, math.round(if compact then cardH * 0.074 else 52 * unit)),
		buttonW = math.round(if compact then cardW * 0.5 else 420 * unit),
		buttonH = buttonH,
		buttonY = buttonY,
	}
end

-- ---------------------------------------------------------------- the party behind the card

-- The card's own spring, from this share of its size. It first crosses its full size
-- REVEAL.arrive - REVEAL.card seconds after it sets out (awning_plan_check holds the two together).
AwningPlan.POP = { from = 0.3, tilt = -3.4 }
-- Returns how far along it is (0 behind the awning, 1 in its place), its size and its tilt.
function AwningPlan.pop(t: number): (number, number, number)
	local q = MotionPlan.sprung(t, MotionPlan.SPRING.unfold)
	return q, AwningPlan.POP.from + (1 - AwningPlan.POP.from) * q, AwningPlan.POP.tilt * (1 - q)
end

AwningPlan.BUBBLES = { cols = 2, cell = 512 } -- fx_party_bubbles: four colours, 2 by 2
AwningPlan.PARTY = {
	clear = 0.16, -- how see-through a bubble is
	breathe = 2.8, -- seconds a breath of the bubbles takes
	depth = 0.05, -- and how much they grow with it
	pulse = 0.55, -- seconds a beat's swell takes to pass through one
	back = 1.4, -- seconds until a popped bubble comes back
	cell = 128, -- px of a piece on fx_confetti_atlas (4 by 4)
	pieces = 96,
	piecesCompact = 54,
	drag = 4.4, -- how fast the air slows the paper (1/s)
	fall = 0.17, -- of the screen's height a second it drifts down at
	life = 4.6,
	front = 0.3, -- share of the pieces that fall in front of the awning's ends, beside the card
	seed = 2028,
}
-- The atlas's pieces, by how often each is thrown: mostly paper, a few stars and curls, and here
-- and there a slice of pepperoni or a leaf of basil.
local PIECES = { 1, 2, 3, 4, 5, 6, 7, 1, 2, 3, 4, 8, 9, 5, 7, 14, 15, 16, 15, 16, 3, 2, 10, 12 }
-- In front of the awning's ends: only what reads as paper on both of its colours (red on red was a
-- stain on the clean cloth).
local FRONTS = { 2, 15, 8, 14, 3, 2, 15, 5, 4 }

export type Bubble = { x: number, y: number, r: number, kind: number, far: number, dx: number, dy: number, phase: number }
-- The bubbles: how far out each sits in the margin beside the card (0 at its edge, 1 at the
-- screen's), its height (-1 the card's top, 1 its bottom), its size as a share of the card's
-- height and its colour. The right side is the left one turned over, not mirrored.
local SPOTS = {
	{ 0.02, -0.80, 0.150, 1 },
	{ 0.40, -0.98, 0.085, 2 },
	{ 0.70, -0.62, 0.120, 3 },
	{ 0.97, -0.92, 0.100, 4 },
	{ 0.95, -0.12, 0.080, 2 },
	{ 0.14, 0.62, 0.165, 3 },
	{ 0.52, 0.44, 0.078, 1 },
	{ 0.80, 0.70, 0.140, 4 },
	{ 0.42, 1.02, 0.105, 2 },
	{ 1.00, 1.05, 0.085, 1 },
}
function AwningPlan.bubbles(L: CardLayout, viewX: number, viewY: number, _inset: number): { Bubble }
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
function AwningPlan.grow(t: number): number
	return math.max(0, MotionPlan.sprung(t, MotionPlan.SPRING.settle))
end
-- A bubble t seconds after the burst: its size (1 its own) and its middle. It springs out from
-- behind the card, bobs, and breathes; the breath runs outward, and so does a beat (`since`
-- seconds ago, `by` strong).
function AwningPlan.bubbleAt(b: Bubble, t: number, now: number, since: number, by: number, L: CardLayout): (number, number, number)
	local P = AwningPlan.PARTY
	local out = AwningPlan.grow(t - 0.1 * b.far)
	local q = (since - 0.13 * b.far) / P.pulse
	local beat = if q > 0 and q < 1 then by * math.sin(math.pi * q ^ 0.7) * (1 - q) else 0
	local breath = P.depth * math.sin(2 * math.pi * (now / P.breathe - 0.45 * b.far))
	local size = out * (1 + breath + 0.24 * beat)
	local bob = L.cardH * 0.017
	local push = L.cardH * (0.05 * beat + 0.012 * breath / P.depth)
	-- It starts tucked in behind the card's edge.
	local x = b.x - b.dx * L.cardW * 0.22 * (1 - out) + bob * math.sin(now * 0.83 + b.phase) + b.dx * push
	local y = b.y - b.dy * L.cardH * 0.22 * (1 - out) + bob * 1.3 * math.sin(now * 1.07 + b.phase * 1.7) + b.dy * push
	return size, x, y
end

-- The same throws every time: a small number generator, so the plan needs nothing of the engine's.
local function dice(seed: number): (number, number) -> number
	local n = seed
	return function(a: number, b: number): number
		n = (n * 16807) % 2147483647
		return a + (b - a) * n / 2147483647
	end
end

export type Paper = { x: number, y: number, vx: number, vy: number, drag: number, fall: number, size: number, piece: number, front: boolean, delay: number, life: number, sway: number, rate: number, phase: number, spin: number, turn: number, tumble: number }
-- The burst: an even fan over the card's upper half (a little below level at the sides), each piece
-- leaving from the card's own edge so it comes out from behind it.
function AwningPlan.confetti(L: CardLayout, viewX: number, viewY: number, inset: number): { Paper }
	local P = AwningPlan.PARTY
	local roll = dice(P.seed)
	local n = if L.compact then P.piecesCompact else P.pieces
	local out: { Paper } = {}
	local tall = viewY + inset
	-- As fast as takes the furthest to the screen's sides, and just past its top.
	local reachX, reachY = viewX * 0.53, (L.cardY + inset) * 1.12
	local halfW, halfH = L.cardW / 2, L.cardH / 2
	local fronts, sofar = math.round(n * P.front), 0
	for i = 1, n do
		local drag = P.drag * roll(0.9, 1.12)
		local x, y, toX, toY
		-- Spread evenly over the pieces, in the order they are drawn.
		local front = math.floor(i * fronts / n) > sofar
		if front then
			-- Out to its own side, high or low by turns: over the card's top edge, or off its side.
			-- None of these can cross the words.
			sofar += 1
			local side = if sofar % 2 == 0 then 1 else -1
			local out_, up = (sofar * 0.6180339) % 1, (sofar * 0.7548776) % 1
			toX = L.x + side * (halfW + tall * 0.08 + (reachX - halfW - tall * 0.08) * out_)
			if sofar % 5 < 3 then
				x, y = L.x + side * halfW * roll(0.3, 1), L.cardY - halfH * 1.05
				toY = L.cardY - halfH * (1.12 + 0.28 * up)
			else
				x, y = L.x + side * halfW * 1.05, L.cardY - halfH * roll(0.35, 0.95)
				toY = L.cardY - halfH * (0.1 + 0.9 * up)
			end
		else
			local a = math.rad(-196 + 212 * (i - 0.5) / n + roll(-3, 3))
			local far = 0.4 + 0.6 * ((i * 0.6180339) % 1) ^ 0.8
			local c, s = math.cos(a), math.sin(a)
			-- Where that way leaves the card.
			local edge = 0.86 * math.min(halfW / math.max(1e-3, math.abs(c)), halfH / math.max(1e-3, math.abs(s)))
			x, y = L.x + c * edge, L.cardY + s * edge
			toX, toY = L.x + c * reachX * far, L.cardY + s * reachY * far
			if (toX - x) * c < 0 then
				toX = x + c * viewX * 0.08
			end
			if (toY - y) * s < 0 then
				toY = y + s * tall * 0.08
			end
		end
		local fall = P.fall * tall * roll(0.72, 1.2)
		out[i] = {
			x = x,
			y = y,
			vx = (toX - x) * drag,
			vy = (toY - y) * drag,
			drag = drag,
			fall = fall,
			size = math.max(14, L.cardH * 0.074 * roll(0.78, 1.18) * (if front then 1.2 else 1)),
			piece = if front then FRONTS[math.floor(roll(1, #FRONTS + 0.999))] else PIECES[math.floor(roll(1, #PIECES + 0.999))],
			front = front,
			delay = roll(0, 0.045),
			life = P.life * roll(0.78, 1.08),
			sway = tall * roll(0.012, 0.034),
			rate = roll(1.9, 3.3),
			phase = roll(0, 6.28),
			spin = roll(40, 150) * (if roll(0, 1) < 0.5 then -1 else 1),
			turn = roll(0, 360),
			tumble = roll(2.4, 6),
		}
	end
	return out
end
-- One piece t seconds after the burst, or nil when it is over. The gust that runs through the cloth
-- (REVEAL.gust) carries the paper along with it.
function AwningPlan.paperAt(p: Paper, t: number, L: CardLayout): { x: number, y: number, turn: number, face: number, scale: number, fade: number }?
	local s = t - p.delay
	if s >= p.life then
		return nil
	end
	s = math.max(0, s)
	local slow = 1 - math.exp(-p.drag * s)
	local x = p.x + p.vx / p.drag * slow
	local y = p.y + p.vy / p.drag * slow + p.fall * (s - slow / p.drag)
	local R = AwningPlan.REVEAL
	local wind = clamp01((t - (R.gust - R.arrive)) / 1.1)
	x += p.sway * math.sin(p.rate * s + p.phase) * slow - L.cardH * 0.07 * wind * wind * (3 - 2 * wind)
	return {
		x = x,
		y = y,
		turn = p.turn + p.spin * (0.55 * s + 1.5 * slow),
		face = math.max(0.16, math.abs(math.cos(p.tumble * s + p.phase))),
		scale = 0.45 + 0.55 * MotionPlan.easeOut(math.min(1, s / 0.12)),
		fade = clamp01((s / p.life - 0.8) / 0.2),
	}
end

return AwningPlan
