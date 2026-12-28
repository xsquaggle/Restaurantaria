--!strict
-- The tip jar's moment, as numbers: when each beat happens, how far a swipe has to go, where
-- everything stands on every screen, and where the pieces lie on the pictures. Pure: no instances
-- and no engine calls, so all of it can be checked offline (tests/tip_jar_plan_check.luau). The
-- presentation is TipJarReveal and TipJarMoment; owning the jar and the tips it lets customers
-- leave are the server's (Progression) and are not touched from here.
--
-- Lawson's brief (28 Dec 2026): "the freshly cleaned tip jar is the hero. The player should feel
-- pride and delight before reading any number"; the jar "breaking out of the card", the card
-- "about 80% of the screen height"; seven beats, "Times are targets. Change them after watching
-- it move." The jar "starts as a black silhouette, then bursts into view in a really legendary
-- animation": one swipe takes the grime off, and there is nothing to fail.

local TipJarPlan = {}

-- Before the swipe.
TipJarPlan.T = {
	stamp = 1.0, -- the shop's own thanks for the purchase
	close = 0.22, -- a warm wash over the shop
	open = 0.34, -- and off the room again
	drop = 0.12, -- the dark jar comes down on the counter this long after the wash starts to thin
	fall = 0.3,
	ready = 0.62, -- a swipe counts from here
	hint = 1.5, -- idle this long: a hand shows the swipe
	hintEvery = 1.9,
	rattle = 2.3, -- the dark jar rattles this often
	auto = 0.46, -- a tap or a key: the sponge crosses by itself in this long
	finish = 0.16, -- the rest of a swipe that went far enough
}

-- One swipe across. `done` is a share of the jar's width on screen.
TipJarPlan.SWIPE = {
	decide = 6, -- px of travel before a press counts as a swipe
	done = 0.9, -- wiped this far: the rest goes by itself
	soft = 0.032, -- how soft the edge of the clean part is
	light = 0.16, -- the light on the glass follows the sponge this far behind, on the clean side
	lean = 7, -- degrees the jar is pushed over by the sponge
	chase = 26, -- how closely the clean edge follows the sponge (1/s)
}

-- From the end of the swipe, in seconds. Continue answers from `card` on, and a tap anywhere
-- goes to the resting frame.
TipJarPlan.REVEAL = {
	shine = 0.06, -- the light crosses the clean glass
	shineFor = 0.36,
	room = 0.06, -- the room behind goes soft and warm
	roomFor = 0.36,
	crouch = 0.24, -- the jar gathers itself...
	burst = 0.44, -- ...and goes off: its own silhouette in light, out through the room
	card = 0.68, -- the panel springs in behind; the jar is up in the air
	arrive = 0.79, -- its spring reaches full size: the confetti, the bubbles and its sound, all on this beat
	emblem = 0.96,
	title = 1.02, -- letter by letter
	letterGap = 0.034,
	land = 1.44, -- the jar comes down on the card: the big landing
	coins = 1.78, -- the first coin leaves the emblem
	coinFall = 0.36,
	coinGap = 0.17,
	reward = 2.34, -- what it is for: the first words, and two happy customers roll out a banner...
	roll = 0.46, -- ...that long, uncovering the words on it as they go
	toss = { 2.7, 2.88 }, -- each hops and tosses a coin
	hop = 0.13, -- seconds into the hop the coin leaves
	tossFor = 0.6, -- and that long until it is in the jar
	settle = 3.64, -- the light goes to Continue
	total = 4,
	home = 0.46, -- after Continue: the jar flies to its place on the counter
	homeHold = 0.42, -- and is seen standing there
}

-- The panel's arrival and the air behind it (Lawson, 28 Dec 2026: "a smooth, springy pop, with a
-- burst of colorful confetti synced to its arrival. Let the confetti fan out and drift down while a
-- bubbly background gently moves and pulses behind the card"). One slow pulse runs through
-- everything behind the panel: its glow, the rays and the bubbles, the near ones a moment first.
TipJarPlan.CARD = {
	from = 0.5, -- of its size, as it springs in
	rise = 46, -- px (design units) it comes up by
	tilt = 4, -- degrees it swings upright from
	pulse = 1.9, -- seconds
	swell = 0.075, -- of a bubble's size
	glow = 0.09, -- of the light's strength
	travel = 1100, -- px (design units) a second the pulse runs outward at
	thrown = 0.85, -- seconds the bubbles take from behind the panel to their places
	confetti = 1.25, -- the house burst's life, times this: it drifts down for longer
}

-- The room's camera for the moment: the counter's middle comes to the screen's middle and its ends
-- to the screen's sides (the ticket rail is away, and beside the painted room there is only plain
-- wall), with the counter's top at `line` of the screen's height.
TipJarPlan.VIEW = { fill = 1.04, most = 1.6, line = 0.71 }

-- That view from the room's own: which point of the screen to look at (px) and how many times
-- nearer, for a counter from x0 to x1 whose top is at `y`, on a screen of viewX by viewY.
function TipJarPlan.lookAt(x0: number, x1: number, y: number, viewX: number, viewY: number): (number, number, number)
	local V = TipJarPlan.VIEW
	-- Beside the painted room there is nothing at all, so no more is shown on either side of the
	-- middle than the counter covers or the room's own view did.
	local middle = (x0 + x1) / 2
	local wide = math.min(x1 - x0, 2 * middle, 2 * (viewX - middle))
	local near = math.clamp(viewX * V.fill / math.max(1, wide), 1, V.most)
	return middle, y - (V.line - 0.5) * viewY / near, near
end

-- Bubble n of the air behind the panel, as shares of the view: where across, where up to begin
-- with; how near it is (0 far, 1 near) and whether a coin is in it. Spread evenly, never in rows.
function TipJarPlan.bubble(n: number): (number, number, number, boolean)
	local across = (n * 0.7548777 + 0.5) % 1
	local near = (n * 0.37 + 0.2) % 1
	return 0.02 + 0.96 * across, (n * 0.5698403 + 0.5) % 1, near, n % 3 == 0
end

-- Where a bubble rises, px, `across` 0 to 1: only in the air at the two sides, `keep` px clear of
-- the panel's middle, so none stands behind the title's ends and muddies them.
function TipJarPlan.lane(across: number, viewX: number, keep: number): number
	local open = math.max(viewX * 0.06, viewX / 2 - keep)
	local at = across * 2 * open
	return if at <= open then at else viewX - 2 * open + at
end

-- The pulse `away` px (design units) from the panel's middle, -1 to 1.
function TipJarPlan.pulse(now: number, away: number): number
	local C = TipJarPlan.CARD
	return math.sin((now - away / C.travel) * 2 * math.pi / C.pulse)
end

-- The jar's pictures (tja_jar_*): one square canvas, the real model (prop3d_tip_jar) rendered in
-- Blender. Places are shares of the canvas.
TipJarPlan.HERO = {
	left = 0.085,
	right = 0.915,
	top = 0.123,
	base = 0.915,
	mouth = { 0.5, 0.185 }, -- the middle of its opening
	mouthHalf = 0.2, -- how far a coin may be from the middle there
	rimL = { 0.2, 0.2 },
	rimR = { 0.8, 0.2 },
	windowL = { 0.31, 0.46 }, -- the bright window on the glass
	windowR = { 0.755, 0.475 },
	baseL = { 0.2, 0.9 },
	baseR = { 0.8, 0.9 },
	glowScale = 1.4, -- tja_jar_glow's canvas over the jar's
	shade = 0.5,
	shadeDrop = 0.03,
	contact = 0.55,
}

-- The four coins of the model, back to front: where each one's cell of the coin sheet lies on the
-- jar's canvas (its middle and size, shares), how wide the coin itself is there, and in which order
-- they drop. The big one that faces the player comes last.
export type Coin = { cell: number, x: number, y: number, size: number, wide: number, order: number }
TipJarPlan.COINS = {
	{ cell = 13, x = 0.3594, y = 0.7222, size = 0.2907, wide = 0.235, order = 1 },
	{ cell = 14, x = 0.3604, y = 0.6909, size = 0.2907, wide = 0.224, order = 3 },
	{ cell = 15, x = 0.6431, y = 0.7236, size = 0.2907, wide = 0.238, order = 2 },
	{ cell = 16, x = 0.5049, y = 0.6455, size = 0.2907, wide = 0.286, order = 4 },
} :: { Coin }
-- The coin sheet: 4 x 4 cells of 256 px. Cells 1 to 12: one half turn of a coin end over end (it
-- has a star on both faces, so the half turn repeats). 13 to 16: the four coins as they lie.
TipJarPlan.SHEET = { cell = 256, across = 4, frames = 12, coin = 0.84 } -- coin: its width in a spin cell

function TipJarPlan.cell(n: number): (number, number)
	local S = TipJarPlan.SHEET
	return (n - 1) % S.across * S.cell, (n - 1) // S.across * S.cell
end

-- The spin cell shown after `turns` turns (any sign).
function TipJarPlan.frame(turns: number): number
	local n = TipJarPlan.SHEET.frames
	return math.floor(turns * 2 * n + 0.5) % n + 1
end

-- A falling coin at share p of its fall into the jar, on the jar's canvas: x, y, and whether it is
-- past the rim. It starts behind the emblem, funnels to the opening and then drops to its place.
function TipJarPlan.fall(coin: Coin, p: number): (number, number, boolean)
	local H = TipJarPlan.HERO
	local from = -0.12
	local y = from + (coin.y - from) * p * p
	local gate = H.mouth[1] + (coin.x - H.mouth[1]) * 0.55
	local inside = math.clamp((y - H.mouth[2]) / (coin.y - H.mouth[2]), 0, 1)
	local start = H.mouth[1] + (coin.x - H.mouth[1]) * 0.2
	local out = math.clamp((y - from) / (H.mouth[2] - from), 0, 1)
	local x = if inside > 0 then gate + (coin.x - gate) * inside else start + (gate - start) * out
	return x, y, inside > 0
end

-- A coin a customer tosses in, at share p of its flight: x and y in px, and whether it has reached
-- the jar's opening (from there on it is seen through the glass). It leaves `from`, goes up as high
-- as `top`, and comes down through `mouth` to `rest`: one throw, under one gravity.
function TipJarPlan.tossed(p: number, from: Vector2, top: number, mouth: Vector2, rest: Vector2): (number, number, boolean)
	local up = math.sqrt(math.max(0, from.Y - top))
	local gate, down = math.sqrt(math.max(0, mouth.Y - top)), math.sqrt(math.max(0, rest.Y - top))
	local at = p * (up + down) - up
	local y = top + at * at
	if at < gate then
		return from.X + (mouth.X - from.X) * (at + up) / (gate + up), y, false
	end
	return mouth.X + (rest.X - mouth.X) * (at - gate) / math.max(1e-3, down - gate), y, true
end
-- Where each of the two comes from (-1 the left, 1 the right) and lands in the pile (shares of the
-- canvas), behind the coin that faces the player; the note it lands on, above the four's.
TipJarPlan.TIPS = {
	{ side = -1, x = 0.42, y = 0.7, clink = 5 / 3 },
	{ side = 1, x = 0.6, y = 0.7, clink = 2 },
}
TipJarPlan.TIP = { wide = 0.21, top = 0.01 } -- a tossed coin's width, and how high it goes, on the canvas

-- Notes each coin lands on: up the house scale, the last one highest.
TipJarPlan.CLINK = { 1, 9 / 8, 5 / 4, 3 / 2 }
function TipJarPlan.dropAt(order: number): number
	local T = TipJarPlan.REVEAL
	-- The last one, the coin that faces the player, waits a breath longer.
	return T.coins + (order - 1) * T.coinGap - (if order > 1 then 0.02 * (order - 1) else 0) + (if order == 4 then 0.07 else 0)
end

-- Where everything goes, in px, for a view under a top bar of `inset` px. The panel is about four
-- fifths of the whole screen high, like the counter's and Shift Complete's; it is a narrow one,
-- because the jar is nearly square: that is what lets the jar and the title stand out past both
-- its sides at any size.
export type Layout = {
	unit: number,
	compact: boolean,
	x: number,
	cardW: number,
	cardH: number,
	cardY: number,
	jar: number, -- the side of the jar's canvas
	jarY: number, -- its middle
	jarW: number, -- the glass itself
	emblemPx: number,
	emblemY: number,
	titlePx: number,
	titleMost: number,
	titleY: number,
	rewardH: number,
	rewardY: number,
	linePx: number, -- the first words
	boastPx: number, -- the ones on the banner
	bannerH: number,
	facePx: number, -- the customers at its ends; they stand out past it
	buttonW: number,
	buttonH: number,
	buttonY: number,
}
function TipJarPlan.layout(viewX: number, viewY: number, inset: number): Layout
	local H = TipJarPlan.HERO
	local tall = viewY + inset
	local compact = tall < 520
	local cardH = math.round(tall * (if compact then 0.86 else 0.83))
	local unit = cardH / 850
	local emblemPx = math.round(if compact then cardH * 0.2 else 180 * unit)
	local over = emblemPx * (if compact then 0.7 else 0.8) -- of the emblem above the panel's edge
	local cardTop = math.max((tall - cardH - over) / 2 + over - inset, over + 4 - inset)
	local titlePx = math.max(20, math.round((if compact then 0.075 else 0.08) * cardH))
	local linePx = math.max(16, math.round(42 * unit))
	local bannerH = math.max(34, math.round(80 * unit))
	local rewardH = math.round(linePx * 1.12) + bannerH
	local buttonH = math.max(48, math.round(80 * unit))
	local edge = math.max(9, 30 * unit) -- under the button
	local gap = math.max(3, 12 * unit)
	local inside = emblemPx - over
	-- Everything but the jar has its size; the jar takes what is left, about three fifths of the panel.
	local titleY = inside - gap * 0.2 + titlePx / 2
	local jarTop = titleY + titlePx * 0.56 + gap * 0.35
	local buttonY = cardH - edge - buttonH / 2
	local rewardY = buttonY - buttonH / 2 - gap - rewardH / 2
	local seen = rewardY - rewardH / 2 - gap * 0.7 - jarTop
	local jar = seen / (H.base - H.top)
	local jarW = jar * (H.right - H.left)
	local cardW = math.round(math.max(jarW / (if compact then 1.08 else 1.16), if compact then 118 else 380 * unit))
	return {
		unit = unit,
		compact = compact,
		x = viewX / 2,
		cardW = cardW,
		cardH = cardH,
		cardY = cardTop + cardH / 2,
		jar = jar,
		jarY = cardTop + jarTop + (0.5 - H.top) * jar,
		jarW = jarW,
		emblemPx = emblemPx,
		emblemY = emblemPx / 2 - over,
		titlePx = titlePx,
		titleMost = math.max(jarW, cardW) * 1.14,
		titleY = titleY,
		rewardH = rewardH,
		rewardY = rewardY,
		linePx = linePx,
		boastPx = math.max(26, math.round(68 * unit)),
		bannerH = bannerH,
		facePx = math.max(42, math.round(104 * unit)),
		buttonW = math.round(cardW * (if compact then 0.84 else 0.76)),
		buttonH = buttonH,
		buttonY = buttonY,
	}
end

-- The dark jar on the counter before the swipe: the side of its canvas and its middle, for a
-- counter whose top's front edge is at `line` px, under words that end at `words` px.
function TipJarPlan.stand(viewX: number, viewY: number, line: number, words: number): (number, number)
	local H = TipJarPlan.HERO
	local foot = line + viewY * 0.012
	local seen = math.min(foot - words, viewY * 0.5, viewX * 0.42)
	local jar = seen / (H.base - H.top)
	return jar, foot - (H.base - 0.5) * jar
end

-- How much of the jar is clean: from the side the swipe came from to the sponge. Shares of the
-- jar's width: `at` the pointer, `dir` 1 to the right, -1 to the left.
function TipJarPlan.cleaned(at: number, dir: number): number
	return math.clamp(if dir >= 0 then at else 1 - at, 0, 1)
end

-- Where the light stands on the glass while it is wiped, for TipJarReveal's jar.light (0 before
-- the glass, 1 past it): just behind the sponge, so it never lies on the grime (it made it chrome).
function TipJarPlan.lightAt(clean: number, dir: number): number
	local H = TipJarPlan.HERO
	local edge = H.left + (H.right - H.left) * clean - TipJarPlan.SWIPE.light
	if dir < 0 then
		edge = 1 - edge
	end
	-- jar.light's band crosses the glow's wider canvas, 1.2 of it from end to end.
	return ((edge - 0.5) / H.glowScale + 0.6) / 1.2
end

-- Sound: each cue with its voice, pitch and gain; the voices are the game's own (Sounds.luau).
-- PROPOSALS, unheard, as the counter's are: at or under the level of a button press.
TipJarPlan.CUE = {
	drop = { voice = "thump", pitch = 0.8, gain = 0.45 },
	rattle = { voice = "tick", pitch = 0.6, gain = 0.4 },
	grab = { voice = "tick", pitch = 0.7, gain = 0.5 },
	wipe = { voice = "whoosh", pitch = 1.5, gain = 0.7 },
	clean = { voice = "note", pitch = 1, gain = 0.4 },
	shine = { voice = "note", pitch = 3 / 2, gain = 0.3 },
	crouch = { voice = "tick", pitch = 0.5, gain = 0.3 },
	burst = { voice = "bell", pitch = 1, gain = 0.9 },
	boom = { voice = "thump", pitch = 0.75, gain = 0.7 },
	card = { voice = "thump", pitch = 0.9, gain = 0.4 },
	cheer = { voice = "bell", pitch = 5 / 4, gain = 0.55 },
	pop = { voice = "note", pitch = 2, gain = 0.28 },
	land = { voice = "thump", pitch = 1.1, gain = 0.55 },
	clink = { voice = "clink", pitch = 1, gain = 0.8 },
	reward = { voice = "note", pitch = 2, gain = 0.5 },
	roll = { voice = "whoosh", pitch = 1.3, gain = 0.5 },
	toss = { voice = "whoosh", pitch = 1.8, gain = 0.45 },
	payoff = { voice = "bell", pitch = 3 / 2, gain = 0.6 },
	home = { voice = "whoosh", pitch = 1.2, gain = 0.6 },
	set = { voice = "thump", pitch = 1.4, gain = 0.45 },
} :: { [string]: { voice: string, pitch: number, gain: number } }

return TipJarPlan
