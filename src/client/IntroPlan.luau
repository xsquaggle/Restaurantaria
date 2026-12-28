--!strict
-- The plan of Pete's letter, the way a new player comes into the game (PeteIntro): its timings,
-- where everything goes, how the envelope moves under a tap, how the note unrolls, where the
-- bubbles are. Pure: no instances and no engine calls, so every number here is checked offline
-- (tests/intro_plan_check.luau).
--
-- Lawson's direction (28 Dec 2026): "Pete's letter is the hero. The player should feel engaged by a
-- lively, moving introduction to the pizzeria before reading any number." Black cinematic bars are
-- there until the player presses Continue. And: "It would be cool if the intro started with an
-- envelope. The player taps it a couple of times to open it, with each tap giving a lively,
-- satisfying response and building anticipation. On the final tap, it bursts open with a pop of
-- confetti, revealing Pete's note as it rolls out and settles into place for the player to read."
--
-- Places are px of the whole screen, notch and all, from its top left.

local MotionPlan = require(script.Parent.MotionPlan)

local IntroPlan = {}

local function clamp01(x: number): number
	return if x < 0 then 0 elseif x > 1 then 1 else x
end

-- ---------------------------------------------------------------------------------- the pictures

IntroPlan.TITLE = "PIZZERIA UNLOCKED!"
-- What stands under the envelope: before the first tap, and after each.
IntroPlan.CALLS = { "TAP TO OPEN!", "AGAIN!", "ONE MORE!" }
IntroPlan.TAPS = 3

-- Astra's letter (AR-62), 1024 x 768, and the two pieces cut from it (tools/intro/split_letter.py).
IntroPlan.SHEET = { w = 1024, h = 768 }
IntroPlan.KEY = { x = 20, y = 35, w = 232, h = 192 }
IntroPlan.SIGN = { x = 799, y = 605, w = 206, h = 121 }
-- Where words may go on it, as shares of the sheet: clear of the key, the flour print, the curl
-- and the signature (PaperCard's LETTER, with the button below the words).
IntroPlan.WORDS = { title = { 0.285, 0.09, 0.875, 0.27 }, body = { 0.08, 0.29, 0.92, 0.77 } }

-- Every envelope picture is one 1024 px square, all in register: the body lies in this box, the
-- open flap stands above it.
IntroPlan.ENVELOPE = { size = 1024, left = 72, right = 952, top = 420, bottom = 990, fold = 418, seal = Vector2.new(512, 785), sealPx = 228, mouth = 560 }
IntroPlan.SEAL = { cell = 512 } -- int_seal: whole, left half, right half
IntroPlan.ROLL = { w = 1024, h = 140 }
IntroPlan.STAR = Vector2.new(0.245, 0.18) -- the star on int_emblem, as shares of it

-- ---------------------------------------------------------------------------------- timings

-- From black to the envelope waiting for its first tap (seconds). PROPOSALS until Lawson has
-- played it.
IntroPlan.T = {
	black = 0.12, -- held
	fade = 0.75, -- and gone
	bars = 1.1, -- the bars open to their rest
	pull = 2.4, -- the camera eases out of the room
	soft = 0.55, -- the room goes out of focus
	softFor = 0.6,
	bubbles = 0.5, -- the first ones well up from below
	drop = 0.7, -- the envelope falls into the picture
	call = 1.5, -- the words under it, letter by letter
	hand = 1.95, -- the glove shows what to do
	nudge = 2.1, -- left alone this long it hops by itself
	callGap = 0.03,
}

-- From the last tap: it winds up, bursts, and the note is there to read (seconds).
IntroPlan.REVEAL = {
	burst = 0.13, -- the pop: seal, flap, confetti, all on one frame
	roll = 0.15, -- the rolled note comes up out of it
	fall = 0.4, -- the empty envelope drops away
	card = 0.34, -- the card springs up behind
	arrive = 0.49, -- the frame it first has its size
	unroll = 0.62,
	unrollFor = 0.5,
	emblem = 0.7,
	star = 0.98,
	title = 0.8,
	letterGap = 0.026,
	land = 1.12, -- the note hangs open: the thump
	key = 1.16, -- the key, thrown up by the burst, comes down...
	clink = 1.42, -- ...into its corner
	sign = 1.52, -- Pete signs
	signFor = 0.4,
	button = 1.72,
	settle = 2.05, -- light to Continue
	total = 2.3,
}
-- The black waits this long at most for its pictures.
IntroPlan.PATIENCE = 5
-- And for the game's own screens under the black: until their pictures are there, or no more of
-- them come for `calm` (one that lies out of sight never does).
IntroPlan.ROOM = { least = 0.3, calm = 0.3, most = 2 }
-- With no envelope to open (its pictures are not in the game, or motion is reduced) the card
-- starts this long after the black.
IntroPlan.WITHOUT = 0.95

-- Continue: everything leaves the way it came, and the room is there to play in.
IntroPlan.LEAVE = {
	roll = 0.2, -- the note rolls up
	drop = 0.1, -- the card drops away
	dropFor = 0.3,
	room = 0.12, -- the room comes back into focus
	roomFor = 0.5,
	bars = 0.2, -- the bars open
	barsFor = 0.42,
	hud = 0.3, -- the game's own bars slide in behind them
	hand = 0.52, -- the first instruction may start
	total = 0.8,
}

-- ---------------------------------------------------------------------------------- the layout

export type Box = { x: number, y: number, w: number, h: number }
export type Layout = {
	compact: boolean,
	unit: number, -- 1 on a 1080 px screen
	w: number,
	h: number,
	x: number, -- the middle of everything
	bar: number, -- a black bar's height
	cardW: number,
	cardH: number,
	cardY: number, -- its middle
	noteW: number,
	noteH: number,
	noteY: number, -- its middle
	titlePx: number,
	titleY: number, -- from the card's top
	emblemPx: number, -- the pizza's width
	emblemY: number,
	buttonW: number,
	buttonH: number,
	buttonY: number,
	env: number, -- the envelope pictures' side
	envFoot: number, -- where the envelope's foot rests
	callPx: number,
	callY: number,
}

-- w, h: the whole screen.
function IntroPlan.layout(w: number, h: number): Layout
	local compact = h < 520
	-- Lawson: "The card fills about 80% of the screen height." It stands clear between the bars;
	-- only the emblem breaks over the upper one.
	local cardH = math.round(h * (if compact then 0.812 else 0.8))
	local unit = cardH / 875
	local emblemPx = math.round(cardH * (if compact then 0.21 else 0.19))
	local cardTop = h * (if compact then 0.115 else 0.118)
	local buttonH = math.max(48, math.round(if compact then 0 else 86 * unit))
	local buttonY = cardH - buttonH / 2 - (if compact then 6 else 22 * unit)
	local titlePx = math.round(if compact then cardH * 0.088 else 68 * unit)
	local titleY = emblemPx * 0.435 + titlePx * 0.62
	-- The note is the hero: from close under the title to behind Continue, and wide out of the card
	-- on both sides. Its foot is bare paper there, and the signature stands clear at the right.
	local noteTop = titleY + titlePx * 0.56
	local noteFoot = buttonY + buttonH * (if compact then 0.32 else 0.1)
	local noteH = math.min(noteFoot - noteTop, w * 0.62 * 0.75)
	local noteW = noteH * 4 / 3
	return {
		compact = compact,
		unit = unit,
		w = w,
		h = h,
		x = w / 2,
		bar = math.round(h * 0.068),
		cardW = math.round(noteW / 1.26),
		cardH = cardH,
		cardY = cardTop + cardH / 2,
		noteW = noteW,
		noteH = noteH,
		noteY = cardTop + (noteTop + noteFoot) / 2,
		titlePx = titlePx,
		titleY = titleY,
		emblemPx = emblemPx,
		emblemY = emblemPx * -0.045,
		buttonW = math.round(if compact then noteW * 0.45 else 390 * unit),
		buttonH = buttonH,
		buttonY = buttonY,
		env = math.min(h * 0.97, w * 0.64),
		envFoot = h * 0.785,
		callPx = math.round(math.clamp(h * 0.074, 24, 88)),
		callY = h * 0.866,
	}
end

-- A box of the sheet in px of a note `w` px wide.
function IntroPlan.onNote(b: Box, w: number): Box
	local k = w / IntroPlan.SHEET.w
	return { x = b.x * k, y = b.y * k, w = b.w * k, h = b.h * k }
end

-- ---------------------------------------------------------------------------------- the words

export type Word = { text: string, x: number, y: number, w: number }
export type Words = { px: number, lines: number, list: { Word } }
-- Sets `text` in the box (px, from the note's top left): every sentence starts a line of its own, a
-- sentence that needs more is broken where its lines come out most even, and the size is the
-- largest, `most` down to `least`, at which it all fits. `wide(text, px)` measures.
IntroPlan.LEADING = 1.02 -- of the font's own line
function IntroPlan.setWords(text: string, box: Box, most: number, least: number, wide: (string, number) -> number): Words
	local sentences: { { string } } = { {} }
	for word in string.gmatch(text, "%S+") do
		table.insert(sentences[#sentences], word)
		if string.match(word, "[%.!%?]$") then
			table.insert(sentences, {})
		end
	end
	if #sentences[#sentences] == 0 then
		table.remove(sentences)
	end
	local function broken(px: number): { { string } }
		local out: { { string } } = {}
		for _, words in sentences do
			local function wrap(limit: number): { { string } }
				local rows: { { string } } = { {} }
				for _, word in words do
					local row = rows[#rows]
					if #row > 0 and wide(table.concat(row, " ") .. " " .. word, px) > limit then
						row = {}
						table.insert(rows, row)
					end
					table.insert(row, word)
				end
				return rows
			end
			local rows = wrap(box.w)
			-- The narrowest limit that still takes no more rows: no word left on its own.
			local limit = box.w
			while #rows > 1 and limit > box.w * 0.4 do
				limit -= box.w * 0.02
				local tighter = wrap(limit)
				if #tighter > #rows then
					break
				end
				rows = tighter
			end
			table.move(rows, 1, #rows, #out + 1, out)
		end
		return out
	end
	local px, rows = most, broken(most)
	while px > least do
		local fits = #rows * px * IntroPlan.LEADING <= box.h
		for _, row in rows do
			fits = fits and wide(table.concat(row, " "), px) <= box.w
		end
		if fits then
			break
		end
		px -= 1
		rows = broken(px)
	end
	local list: { Word } = {}
	local tall = px * IntroPlan.LEADING
	local top = box.y + (box.h - #rows * tall) / 2
	for i, row in rows do
		local line = table.concat(row, " ")
		local left = box.x + (box.w - wide(line, px)) / 2
		local before = ""
		for _, word in row do
			-- Measured with what stands before it, so the gaps are the font's own.
			local x = if before == "" then 0 else wide(before .. " " .. word, px) - wide(word, px)
			table.insert(list, { text = word, x = left + x, y = top + (i - 0.5) * tall, w = wide(word, px) })
			before = if before == "" then word else before .. " " .. word
		end
	end
	return { px = px, lines = #rows, list = list }
end

-- ---------------------------------------------------------------------------------- the opening

-- The black over everything (1 all black) and a bar's height, t seconds in.
function IntroPlan.black(t: number): number
	local T = IntroPlan.T
	return 1 - MotionPlan.easeInOut(clamp01((t - T.black) / T.fade))
end
IntroPlan.BARS = { from = 2.6 } -- the bars start this many times their rest
function IntroPlan.bars(t: number): number
	local T = IntroPlan.T
	return 1 + (IntroPlan.BARS.from - 1) * (1 - MotionPlan.easeOut(clamp01((t - T.black) / T.bars)))
end
-- How far the camera is in (1 the room's own view): it eases back, and then only breathes.
IntroPlan.CAMERA = { from = 0.84, rest = 0.955, breath = 0.008, every = 9 }
function IntroPlan.lens(t: number): number
	local C = IntroPlan.CAMERA
	local q = MotionPlan.easeInOut(clamp01(t / IntroPlan.T.pull))
	return C.from + (C.rest - C.from) * q + C.breath * math.sin(2 * math.pi * t / C.every) * q
end

-- ---------------------------------------------------------------------------------- the envelope

-- It is a thing with weight: it falls, bounces and hops under its own gravity, gives where it lands
-- and swings back upright. Everything in screen heights and seconds.
IntroPlan.BODY = {
	fall = 5.4, -- gravity
	from = 0.98, -- how high it starts
	bounce = 0.34, -- the share of its speed it keeps on landing
	still = 0.16, -- slower than this it stays down
	give = { f = 3.4, z = 0.26 }, -- its squash
	swing = { f = 2.3, z = 0.2 }, -- its tilt
	most = 0.3, -- never flatter than this
	wide = 0.62, -- how much wider it gets for being flatter
}
export type Body = { y: number, vy: number, give: number, vgive: number, tilt: number, vtilt: number, down: boolean }
function IntroPlan.body(high: number): Body
	return { y = high, vy = 0, give = 0, vgive = 0, tilt = 0, vtilt = 0, down = high <= 0 }
end
-- One step of it. Returns the speed it hit the ground with, or 0.
function IntroPlan.move(b: Body, dt: number): number
	local P = IntroPlan.BODY
	local hit = 0
	local n = math.max(1, math.ceil(dt * 240))
	local h = dt / n
	for _ = 1, n do
		if not b.down then
			b.vy -= P.fall * h
			b.y += b.vy * h
			if b.y <= 0 and b.vy < 0 then
				local v = -b.vy
				hit = math.max(hit, v)
				b.y = 0
				b.vgive -= v * 3.1
				b.vy = v * P.bounce
				if b.vy < P.still then
					b.vy, b.down = 0, true
				end
			end
		end
		local w = 2 * math.pi * P.give.f
		b.vgive += (-w * w * b.give - 2 * P.give.z * w * b.vgive) * h
		b.give = math.clamp(b.give + b.vgive * h, -P.most, P.most)
		w = 2 * math.pi * P.swing.f
		b.vtilt += (-w * w * b.tilt - 2 * P.swing.z * w * b.vtilt) * h
		b.tilt += b.vtilt * h
	end
	return hit
end
-- A push: up to `high` screen heights, squashed first by `give`, turned at `tilt` degrees a second.
function IntroPlan.push(b: Body, high: number, give: number, tilt: number)
	b.vy = math.max(b.vy, math.sqrt(2 * IntroPlan.BODY.fall * high))
	b.down = false
	b.vgive += give
	b.vtilt += tilt
end
-- What each tap does to it: the next always more than the last.
IntroPlan.TAP = {
	{ high = 0.026, give = -4.2, tilt = 95, puff = 0.8, pulse = 0.5, light = 0.16, shake = 0 },
	{ high = 0.075, give = -5.4, tilt = 150, puff = 1.1, pulse = 0.9, light = 0.62, shake = 1 },
}
IntroPlan.NUDGE = { high = 0.014, give = -1.6, tilt = 42 }
-- Between the taps it is not still: it beats like a heart, quicker and stronger the closer it is
-- to bursting. One row per tap so far (0, 1, 2): seconds a beat, how much it swells and
-- how far the flap gives with it.
IntroPlan.BEAT = {
	{ every = 1.25, swell = 0.012, flap = 0 },
	{ every = 0.92, swell = 0.024, flap = 0 },
	{ every = 0.62, swell = 0.036, flap = 0.05 },
	rest = 0.3, -- after a touch it comes to rest first
}
-- How far a beat is up (0..1), t seconds after the last touch: a strong one and a soft one.
function IntroPlan.beat(t: number, taps: number): number
	local B = IntroPlan.BEAT[math.clamp(taps + 1, 1, #IntroPlan.BEAT)]
	t -= IntroPlan.BEAT.rest
	if t <= 0 then
		return 0
	end
	local x = t % B.every
	local function bump(from: number, life: number): number
		return math.sin(math.pi * clamp01((x - from) / life)) ^ 2
	end
	return math.max(bump(0, 0.2), 0.55 * bump(0.17, 0.24))
end
IntroPlan.PEEK = 0.16 -- how far the flap stands off after the second tap (0 shut, 1 wide open)
IntroPlan.CRACK = 0.05 -- how far the seal's halves are apart then, as a share of its size

-- A flap turning on its fold: `open` 0 lies shut on the envelope, 1 stands wide open above it.
-- Returns the height of its outside as it is seen (below the fold) and of its lining (above it), as
-- shares of their own, and how much of the light it has.
function IntroPlan.flap(open: number): (number, number, number)
	local c = math.cos(math.pi * open)
	return math.max(0, c), math.max(0, -c), 0.74 + 0.26 * math.abs(c)
end

-- ---------------------------------------------------------------------------------- the note

-- The roll on its way from the envelope's mouth to where the note hangs: how far along it is, how
-- much of its size it has, its tilt.
function IntroPlan.rise(t: number): (number, number, number)
	local q = MotionPlan.sprung(t, MotionPlan.SPRING.unfold)
	-- No wider than the envelope while it is in it; it takes its size once it is clear.
	return q, 0.6 + 0.4 * MotionPlan.sprung(t - 0.13, MotionPlan.SPRING.settle), -11 * (1 - q) * math.exp(-2 * t)
end
-- The note unrolls: how much of it hangs down (0..1), and how thick the roll still is (1 all of it).
function IntroPlan.unroll(p: number): (number, number)
	p = clamp01(p)
	-- It starts to roll slowly and runs down faster and faster, with a soft end.
	local q = if p < 0.8 then 0.82 * (p / 0.8) ^ 1.7 else 0.82 + 0.18 * MotionPlan.easeOut((p - 0.8) / 0.2)
	return q, math.sqrt(1 - q * 0.92)
end
IntroPlan.ROLLED = 0.18 -- the roll's thickness when all of the note is on it, as a share of its height

-- The key: thrown up out of the picture by the burst, then down into its corner. p over its fall.
-- Returns how far it still has to come (1..0, a little past), its turn in degrees and its size.
function IntroPlan.keyFall(p: number): (number, number, number)
	p = clamp01(p)
	return 1 - p * p, -420 * (1 - p), 1.7 - 0.7 * p
end
-- The key thrown: sideways and up, px of the screen's height, t seconds after the burst.
function IntroPlan.keyThrown(t: number): (number, number, number)
	local x, y = MotionPlan.arc(t, -0.42, -2.35, 1.6)
	return x, y, -900 * t
end

-- ---------------------------------------------------------------------------------- the bubbles

IntroPlan.BUBBLES = {
	count = 42,
	countCompact = 26,
	rush = 3.1, -- how fast the first rush dies (1/s)
	breathe = 3.1,
	depth = 0.05,
	pulse = 0.6,
	back = 1.2,
}
export type Bubble = { lane: number, level: number, near: number, kind: number, phase: number, r: number, speed: number }
-- A fixed scatter (golden ratio): most rise in the margins beside the card, a few behind it.
function IntroPlan.bubble(i: number, compact: boolean): Bubble
	local a, b, c = (i * 0.6180339) % 1, (i * 0.7548776 + 0.2) % 1, (i * 0.5698402 + 0.55) % 1
	local side = if i % 2 == 0 then 1 else -1
	local out = if i % 6 == 0 then 0.2 * a else 0.5 + 0.52 * a
	local near = c
	return {
		lane = side * out, -- of half the screen's width from its middle
		level = b,
		near = near,
		kind = math.floor((i * 0.7320508) % 1 * 4) + 1,
		phase = i * 2.4,
		r = (0.022 + 0.05 * near * near) * (if compact then 1.25 else 1), -- of the screen's height
		speed = 0.035 + 0.055 * near, -- heights a second
	}
end
-- Where it is `t` seconds after they set out: x from the middle in half widths, y in screen heights
-- from the top, and its size. `since` a beat ago of strength `by`; `off` 0..1: they leave upwards.
function IntroPlan.bubbleAt(b: Bubble, t: number, now: number, since: number, by: number, off: number): (number, number, number)
	local P = IntroPlan.BUBBLES
	local span = 1 + 4 * b.r
	-- They well up from under the screen, fast at first, the near ones ahead.
	local start = 1.25 * math.exp(-P.rush * (0.75 + 0.5 * b.near) * math.max(0, t - 0.25 * (1 - b.near)))
	local up = (b.level * span + t * b.speed) % span
	local y = 1 + 2 * b.r - up + start - off * (0.7 + 0.8 * b.near)
	local q = (since - 0.1 * math.abs(b.lane)) / P.pulse
	local beat = if q > 0 and q < 1 then by * math.sin(math.pi * q ^ 0.7) * (1 - q) else 0
	local breath = P.depth * math.sin(2 * math.pi * now / P.breathe + b.phase)
	local x = b.lane + 0.018 * math.sin(now * 0.75 + b.phase) + (if b.lane < 0 then -1 else 1) * 0.045 * beat
	return x, y - 0.03 * beat, 1 + breath + 0.3 * beat
end

-- ---------------------------------------------------------------------------------- the card

-- It springs out from behind the envelope, small and turned: how far along, its size, its tilt.
-- Nothing of it shows before the envelope drops away.
IntroPlan.CARD = { from = 0.42, rise = -0.05, tilt = 4.5 }
function IntroPlan.pop(t: number): (number, number, number)
	local q = MotionPlan.sprung(t, MotionPlan.SPRING.unfold)
	return q, IntroPlan.CARD.from + (1 - IntroPlan.CARD.from) * q, IntroPlan.CARD.tilt * (1 - q)
end
IntroPlan.TILT = -1.2 -- degrees the note hangs at
IntroPlan.GLORY = 0.75 -- the light behind the card at rest

-- ---------------------------------------------------------------------------------- the party

-- Lawson, 28 Dec: the end "more lively, vibrant and celebratory... a warm glow, sparkling accents,
-- and gently moving bubbles, while keeping the text and Continue button easy to read". It all
-- plays round the note and never over it: from the note hanging open until Continue.
IntroPlan.PARTY = {
	rise = 1.1, -- seconds until it is all there
	sun = 2.5, -- the glow behind the card, against the card's height
	sunLight = 0.8, -- how much of its light it has at rest
	beat = 3.1, -- light and bubbles breathe together
	rays = 2.3, -- the beams behind the card, against GLORY...
	reach = 1.45, -- ...and how much further they go
	edge = 1.35, -- the glow along the card's edge, against GLORY
	spark = 0.12, -- a sparkle every so many seconds
	sparkCompact = 0.17,
	lights = 16, -- soft gold lights among the bubbles
	lightsCompact = 9,
	bubbles = 16, -- more of them well up as the note opens
	bubblesCompact = 8,
	clear = 0.65, -- how much of the bubbles' see-through goes
	veil = 0.2, -- how much of the pale veil over the room goes: its colours come up
}
-- The light's slow breath, -1..1.
function IntroPlan.breath(now: number): number
	return math.sin(2 * math.pi * now / IntroPlan.PARTY.beat)
end
-- The i-th sparkle: where on the screen (px) and how big (px). Two in three sit on the outline of
-- the card and the note, a little outside it; the rest in the air beside them.
function IntroPlan.sparkle(i: number, L: Layout): (number, number, number)
	local a, b, c = (i * 0.6180339) % 1, (i * 0.7548776 + 0.31) % 1, (i * 0.5698402 + 0.13) % 1
	local side = if i % 2 == 0 then 1 else -1
	local top, foot = L.cardY - L.cardH / 2, L.cardY + L.cardH / 2
	local px = L.h * (0.055 + 0.07 * c * c) * (if L.compact then 1.3 else 1)
	if i % 3 == 0 then
		local from = L.noteW / 2 + L.h * 0.07
		return L.x + side * (from + (L.w / 2 - from) * b), L.bar + (L.h - 2 * L.bar) * a, px * 0.8
	elseif i % 7 == 1 then
		-- Along the card's top edge, clear of the emblem.
		return L.x + side * L.cardW * (0.2 + 0.28 * b), top, px * 0.85
	end
	local y = top + (foot - top) * a
	local onNote = math.abs(y - L.noteY) < L.noteH / 2
	return L.x + side * ((if onNote then L.noteW else L.cardW) / 2 + L.h * 0.028 * b), y, px
end
export type Light = { lane: number, level: number, r: number, phase: number, speed: number }
-- A soft light out of focus: like a bubble, slower, only in the air beside the note.
function IntroPlan.light(i: number): Light
	local a, b, c = (i * 0.7548776 + 0.4) % 1, (i * 0.6180339 + 0.1) % 1, (i * 0.5698402) % 1
	return { lane = (if i % 2 == 0 then 1 else -1) * (0.5 + 0.5 * a), level = b, r = 0.05 + 0.1 * c, phase = i * 1.9, speed = 0.018 + 0.02 * a }
end
-- Where it is: x from the middle in half widths, y in screen heights, and its light (0..1).
function IntroPlan.lightAt(l: Light, now: number): (number, number, number)
	local span = 1 + 2 * l.r
	local y = 1 + l.r - (l.level * span + now * l.speed) % span
	return l.lane + 0.02 * math.sin(now * 0.5 + l.phase), y, 0.35 + 0.65 * math.sin(now * 0.9 + l.phase) ^ 2
end

-- ---------------------------------------------------------------------------------- the sounds

IntroPlan.CUE = {
	open = { voice = "whoosh", pitch = 0.7, gain = 0.3 },
	land = { voice = "thump", pitch = 1.1, gain = 0.5 },
	bounce = { voice = "tick", pitch = 0.75, gain = 0.3 },
	call = { voice = "tick", pitch = 1.3, gain = 0.2 },
	tap = { voice = "thump", pitch = 1.35, gain = 0.5 },
	paper = { voice = "whoosh", pitch = 1.7, gain = 0.3 },
	crack = { voice = "tick", pitch = 0.6, gain = 0.6 },
	wind = { voice = "whoosh", pitch = 0.9, gain = 0.3 },
	burst = { voice = "thump", pitch = 0.8, gain = 0.75 },
	party = { voice = "whoosh", pitch = 1.2, gain = 0.4 },
	card = { voice = "thump", pitch = 0.9, gain = 0.5 },
	emblem = { voice = "note", pitch = 1, gain = 0.3 },
	star = { voice = "tick", pitch = 1.6, gain = 0.3 },
	unroll = { voice = "whoosh", pitch = 1.4, gain = 0.34 },
	hang = { voice = "thump", pitch = 1.2, gain = 0.45 },
	key = { voice = "clink", pitch = 1, gain = 0.7 },
	sign = { voice = "whoosh", pitch = 2.1, gain = 0.2 },
	button = { voice = "note", pitch = 1.5, gain = 0.4 },
	leave = { voice = "whoosh", pitch = 1.1, gain = 0.35 },
	ready = { voice = "tick", pitch = 1.2, gain = 0.3 },
} :: { [string]: { voice: string, pitch: number, gain: number } }

return IntroPlan
