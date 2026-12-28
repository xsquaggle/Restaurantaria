--!strict
-- The serve payoff (Lawson 2026-12-02): after a serve the game takes the player back to the
-- Order room, and the order's receipt plays there: the grade pops up as a ring that fills
-- clockwise while its number counts, the coins pop in and count up on a clink, the specs
-- (Make, Bake, Cut, Service, then Saved sauce) pop up one by one in order, a green Done stamp
-- lands, and the receipt slides up and fades away, "all within just a second or two". It
-- stays one tap away under "View receipt", where it reads still until closed.
--
-- Astra's design revision 2 (serve-ticket-v2) is the reference, refined rather than copied
-- (Lawson: her mockups are "a good rough prototype"): her reveal runs to 1.75 s and holds to
-- 4.2 s; this one has landed by about 1.2 s and is gone by about 2.8 s, because the receipt
-- can be reopened. Every time below is a proposal for Lawson to judge in play.
--
-- Pure: times, shown values and colours only (no instances), so the offline checks drive it
-- (tests/serve_sequence_check). Nothing here grades or pays: every number is the server's.

local ServeSequence = {}

ServeSequence.T = {
	-- The receipt slides in from the right edge while it fades in.
	enter = 0.18,
	enterSlide = 28, -- px at phone size
	-- The grade: one value counts from 0 to the grade, drawing the ring clockwise and tinting
	-- it, then lands with one pop.
	ringAt = 0.15,
	ringFor = 0.7,
	land = 0.24,
	landPeak = 1.12,
	-- The specs, one by one in order: each fades in while it rises a few px.
	rowAt = 0.3,
	rowGap = 0.1,
	rowIn = 0.18,
	rowRise = 6,
	-- Coins: the chip pops in on the first beat and counts up on each clink, at most four
	-- beats however large the payout (Astra; never a sound per coin).
	coinAt = 0.4,
	coinGap = 0.15,
	maxBeats = 4,
	coinPop = 0.22,
	coinBump = 1.14, -- the coin's little jump on each beat
	-- The note after the last spec, then the Done stamp: it lands big and tilted, one
	-- overshoot, and rests slightly tilted like a real stamp.
	noteAfter = 0.1,
	stampAfter = 0.1,
	stamp = 0.26,
	stampFrom = 1.6,
	stampTilt = -14, -- degrees as it comes down
	stampRest = -5, -- degrees once landed
	-- The finished receipt holds still, then slides up and fades out.
	hold = 1.2,
	exit = 0.35,
	exitRise = 22, -- px at phone size
	-- Reduced motion: final values at once, fades only.
	reducedFade = 0.12,
	-- Take order ignores a press for this long after the automatic return to Order: Serve and
	-- Take order sit in the same place on the rail, so a second tap on Serve must not take
	-- the next order (the same settle as ServeGate.SETTLE).
	takeGuard = 0.6,
}

-- A reopened receipt (View receipt) shows final values and stays until the player closes it.
ServeSequence.REOPENED_STAYS = true

-- The ring's colour along the grade (Astra, grade-rings.png): brick red at 0 through burnt
-- orange, ochre and olive-gold to leaf green. Presentation only: the arc's length and the
-- number carry the grade on their own.
ServeSequence.HUE = {
	{ at = 0, rgb = { 0xA0, 0x37, 0x30 } },
	{ at = 48, rgb = { 0xB9, 0x4B, 0x29 } },
	{ at = 65, rgb = { 0xB9, 0x76, 0x1D } },
	{ at = 78, rgb = { 0x96, 0x84, 0x25 } },
	{ at = 90, rgb = { 0x2C, 0x82, 0x48 } },
	{ at = 100, rgb = { 0x22, 0x76, 0x43 } },
}
-- The empty ring under the arc, and the light centre the number sits on (the receipt
-- panel's socket, sampled from the delivered ui_result_card_panel).
ServeSequence.TRACK = { 0xF5, 0xEC, 0xDA }
ServeSequence.CENTRE = { 0xFB, 0xF4, 0xE8 }
-- The number is a darker shade of the ring's colour, at least this contrast on the centre
-- (4.5:1 asked; a little margin).
ServeSequence.INK_CONTRAST = 4.6

export type RGB = { number } -- 0..255 each

local function clamp01(x: number): number
	return if x < 0 then 0 elseif x > 1 then 1 else x
end

local function easeOut(p: number): number
	local q = 1 - clamp01(p)
	return 1 - q * q * q
end

-- Degrees of arc for a shown grade: 3.6 a point, from twelve o'clock clockwise.
function ServeSequence.angle(shown: number): number
	return math.clamp(shown, 0, 100) * 3.6
end

-- The ring's colour for a shown grade, 0..255 each.
function ServeSequence.hue(shown: number): RGB
	local v = math.clamp(shown, 0, 100)
	local stops = ServeSequence.HUE
	for i = 2, #stops do
		local a, b = stops[i - 1], stops[i]
		if v <= b.at then
			local t = (v - a.at) / (b.at - a.at)
			return {
				a.rgb[1] + (b.rgb[1] - a.rgb[1]) * t,
				a.rgb[2] + (b.rgb[2] - a.rgb[2]) * t,
				a.rgb[3] + (b.rgb[3] - a.rgb[3]) * t,
			}
		end
	end
	local last = stops[#stops].rgb
	return { last[1], last[2], last[3] }
end

local function linear(c: number): number
	local s = c / 255
	return if s <= 0.04045 then s / 12.92 else ((s + 0.055) / 1.055) ^ 2.4
end

-- WCAG relative luminance and contrast ratio.
function ServeSequence.luminance(c: RGB): number
	return 0.2126 * linear(c[1]) + 0.7152 * linear(c[2]) + 0.0722 * linear(c[3])
end

function ServeSequence.contrast(a: RGB, b: RGB): number
	local la, lb = ServeSequence.luminance(a), ServeSequence.luminance(b)
	return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05)
end

-- The number's colour: the ring's colour, darkened only as far as it needs to read on the
-- centre.
function ServeSequence.ink(shown: number): RGB
	local h = ServeSequence.hue(shown)
	local f = 1
	local c = h
	while ServeSequence.contrast(c, ServeSequence.CENTRE) < ServeSequence.INK_CONTRAST and f > 0 do
		f -= 0.02
		c = { h[1] * f, h[2] * f, h[3] * f }
	end
	return c
end

-- The grade shown `elapsed` seconds into the ring's count: a whole number rising on the
-- slowing curve, exactly the grade once the count is over. The arc, its colour and the number
-- all use this one value.
function ServeSequence.shown(grade: number, elapsed: number, duration: number): number
	if duration <= 0 or elapsed >= duration then
		return grade
	end
	if elapsed <= 0 then
		return 0
	end
	return math.floor(grade * easeOut(elapsed / duration))
end

-- "+4 coins", "+1 coin", "+0 coins".
function ServeSequence.coinText(n: number): string
	return string.format("+%d coin%s", n, if n == 1 then "" else "s")
end

-- The specs in order, from ResultLines.model: the grade's parts (Make, Bake, Cut; the older
-- average join had Wait first), Service where it moves the coins only, then Saved sauce only
-- when it was awarded, the customer's tip when one was left and the day card's coins when it paid any. Zero scores are shown like any other.
export type Row = { name: string, value: string, kind: string }

function ServeSequence.rows(model: any): { Row }
	local rows: { Row } = {}
	for _, part in model.parts do
		table.insert(rows, { name = part.name, value = tostring(part.score), kind = string.lower(part.name) })
	end
	if model.service then
		table.insert(rows, { name = "Service", value = tostring(model.service), kind = "service" })
	end
	if model.bonus then
		local name, value = string.match(model.bonus, "^(.-)%s*(%+%d+)$")
		table.insert(rows, { name = name or model.bonus, value = value or "", kind = "bonus" })
	end
	if model.tip then
		table.insert(rows, { name = "Tip", value = string.format("+%d", model.tip), kind = "tip" })
	end
	if model.day then
		table.insert(rows, { name = model.day.name, value = string.format("+%d", model.day.coins), kind = "day" })
	end
	return rows
end

export type Timeline = {
	lead: number,
	reduced: boolean,
	enter: number, -- the receipt starts to come in
	ringAt: number,
	ringEnd: number, -- the grade has counted to its value
	rows: { number }, -- when each spec starts to show
	beats: { number }, -- coin clinks
	beatShown: { number }, -- the count shown from each beat on
	coinShow: number, -- the coin chip pops in
	note: number,
	stamp: number, -- the stamp starts to come down
	stamped: number, -- everything is on the receipt
	exit: number, -- it starts to leave
	gone: number, -- it has left ("View receipt" takes over)
}

-- The receipt's timeline for `rows` specs and a payout of `coins`, starting `lead` seconds
-- after the serve (the customer's reaction can go first). Reduced motion: everything shows at
-- once after a short fade, one clink for a payout, and it leaves at the same moment.
function ServeSequence.timeline(rows: number, coins: number, reduced: boolean, lead: number?): Timeline
	local T = ServeSequence.T
	local t0 = lead or 0
	local tl: Timeline = {
		lead = t0,
		reduced = reduced,
		enter = t0,
		ringAt = t0,
		ringEnd = t0,
		rows = {},
		beats = {},
		beatShown = {},
		coinShow = t0,
		note = t0,
		stamp = t0,
		stamped = t0,
		exit = 0,
		gone = 0,
	}
	if reduced then
		for _ = 1, rows do
			table.insert(tl.rows, t0)
		end
		if coins > 0 then
			tl.beats = { t0 }
			tl.beatShown = { coins }
		end
		tl.stamped = t0 + T.reducedFade
		-- The same overall time as the moving version, so it is as long to read.
		local moving = ServeSequence.timeline(rows, coins, false, t0)
		tl.exit = moving.exit
		tl.gone = tl.exit + T.reducedFade
		return tl
	end
	tl.ringAt = t0 + T.ringAt
	tl.ringEnd = tl.ringAt + T.ringFor
	for i = 1, rows do
		table.insert(tl.rows, t0 + T.rowAt + (i - 1) * T.rowGap)
	end
	local n = math.min(coins, T.maxBeats)
	tl.coinShow = t0 + T.coinAt
	for i = 1, n do
		table.insert(tl.beats, t0 + T.coinAt + (i - 1) * T.coinGap)
		table.insert(tl.beatShown, math.floor(coins * i / n + 0.5))
	end
	local lastRow = if rows > 0 then tl.rows[rows] else t0 + T.rowAt
	tl.note = lastRow + T.noteAfter
	-- The stamp comes once the grade, the last clink and the note are in.
	local landed = math.max(tl.ringEnd, tl.note, if n > 0 then tl.beats[n] else tl.coinShow)
	tl.stamp = landed + T.stampAfter
	tl.stamped = tl.stamp + T.stamp
	tl.exit = tl.stamped + T.hold
	tl.gone = tl.exit + T.exit
	return tl
end

-- The coin count shown at time `t` (before the chip shows: 0).
function ServeSequence.coinsAt(tl: Timeline, t: number): number
	local shown = 0
	for i, at in tl.beats do
		if t >= at then
			shown = tl.beatShown[i]
		end
	end
	return shown
end

-- MOT-03 (version 49 review): the receipt kept clear of the customers' faces. w0, h0: the
-- receipt's size as ResultReceipt.fit gives it; right, top: its anchored top right corner;
-- heads: the customers' head boxes (x0, y0, x1, y1) in the same px; margin: px kept clear
-- around each head; aspect: width over height; floorH: the smallest height it may take (the
-- phone receipt's, so its text floors and Done stay as on a phone). Returns the largest size,
-- from h0 down in 2 px steps, whose box meets no head, and true; when none does, w0, h0
-- unchanged and false (the customers sidestep instead: OrderCrowd.reserve). Same anchor, same
-- content: only the scale changes.
type Box = { x0: number, y0: number, x1: number, y1: number }
function ServeSequence.clearSize(w0: number, h0: number, right: number, top: number, heads: { Box }, margin: number, aspect: number, floorH: number): (number, number, boolean)
	local function meets(w: number, h: number): boolean
		for _, b in heads do
			if b.x1 + margin > right - w and b.x0 - margin < right and b.y1 + margin > top and b.y0 - margin < top + h then
				return true
			end
		end
		return false
	end
	if not meets(w0, h0) then
		return w0, h0, true
	end
	local h = h0 - 2
	while h >= floorH do
		local w = math.floor(h * aspect)
		if not meets(w, h) then
			return w, h, true
		end
		h -= 2
	end
	return w0, h0, false
end

return ServeSequence
