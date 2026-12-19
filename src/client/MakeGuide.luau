--!strict
-- What the Make station tells the player while flouring and placing the dough (Astra's QA
-- round 2, MAKE-01, relayed by Lawson 2026-12-03: "Help me grab the right tool" and "Make
-- 'Keep pouring' appear only while flour is landing"). One function decides the line for the
-- flour meter and the footer together, so the two can never disagree, and MakeGuide.channels
-- decides which one of them shows it (v49 audit: never both at once); the station only feeds
-- it what is true right now. Pure: no drawing, no input, no grades. The flour itself, what the
-- server accepts and the Dough grade are untouched.
--
-- The lines (hers, byte-exact): "Flour the board first.", "Keep pouring", "Pick up the
-- scoop", "Place the dough", "Move over the board". The stop words are the gauge's own from
-- Reply 23 ("Just right! Stop pouring", "Too much! Stop pouring"). "Slide the scoop" (the
-- scoop held still over the board, where nothing lands) is Claude's wording, a proposal.
--
-- READING, stated for Lawson: "while more is needed" is read as "while the meter is short of
-- its Ideal bracket" (under Config.Make.flourIdeal stamps), so the line at rest is "Pick up
-- the scoop" until the bracket is reached and "Place the dough" from there. The dough can
-- still be placed on any amount of flour, exactly as before: the line is advice, never a lock.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MakeDough = require(ReplicatedStorage.Shared.MakeDough)

local MakeGuide = {}

MakeGuide.EARLY = "Flour the board first."
MakeGuide.POUR = "Keep pouring"
MakeGuide.SCOOP = "Pick up the scoop"
MakeGuide.DOUGH = "Place the dough"
MakeGuide.OVER_BOARD = "Move over the board"
MakeGuide.SLIDE = "Slide the scoop"
-- A narrow gauge card's shorter words.
MakeGuide.SHORT = {
	["Just right! Stop pouring"] = "Just right!",
	["Too much! Stop pouring"] = "Too much!",
	["Move over the board"] = "Over the board",
	["Flour the board first."] = "Flour first",
}

-- Flour counts as landing for this long after a stamp (seconds). The station asks every
-- frame, so "Keep pouring" is gone within 100 ms of the last stamp at 30 frames a second or
-- better; a release, a cancel, leaving the board or leaving the station clear it at once.
MakeGuide.LANDING_HOLD = 0.06

export type FlourInput = {
	count: number, -- flour stamps on the board, as drawn
	held: boolean, -- the scoop is in the hand
	overBoard: boolean, -- and over the board
	landedAt: number?, -- when the last stamp landed (clock seconds), nil for never in this hold
	now: number,
	early: boolean?, -- the early-dough cue is showing
}
export type Line = {
	text: string, -- the footer's words, and the gauge's
	short: string, -- for a narrow gauge card
	state: string, -- "early" | "pour" | "stop" | "slide" | "offBoard" | "scoop" | "dough"
	target: string?, -- "scoop" | "tub": what a pointer would point at, at rest
	warn: boolean, -- too much flour
	landing: boolean,
}

local function line(text: string, state: string, target: string?, warn: boolean, landing: boolean): Line
	return { text = text, short = MakeGuide.SHORT[text] or text, state = state, target = target, warn = warn, landing = landing }
end

function MakeGuide.landing(landedAt: number?, now: number): boolean
	return landedAt ~= nil and now - landedAt <= MakeGuide.LANDING_HOLD
end

function MakeGuide.flour(i: FlourInput): Line
	local g = MakeDough.flourGauge(i.count)
	local over = g.state == "over"
	if i.held then
		if not i.overBoard then
			return line(MakeGuide.OVER_BOARD, "offBoard", nil, false, false)
		end
		local landing = MakeGuide.landing(i.landedAt, i.now)
		if g.state ~= "low" then
			-- Enough, or too much: stop, whether or not more is landing this instant.
			return line(g.text, "stop", nil, over, landing)
		elseif landing then
			return line(MakeGuide.POUR, "pour", nil, false, true)
		end
		return line(MakeGuide.SLIDE, "slide", nil, false, false)
	end
	if i.early and i.count == 0 then
		return line(MakeGuide.EARLY, "early", "scoop", false, false)
	end
	if g.state == "low" then
		return line(MakeGuide.SCOOP, "scoop", "scoop", false, false)
	end
	return line(MakeGuide.DOUGH, "dough", "tub", over, false)
end

-- The early-dough cue: pressing (or trying to drag) the dough before any flour is on the
-- board. The dough stays where it is, the real scoop pulses twice and the words show beside
-- it. Pressing again starts the same cue over (never a second one); picking up the scoop ends
-- it at once.
MakeGuide.CUE = { pulses = 2, pulse = 0.38, peak = 1.14, hold = 2.6 }

export type Cue = { start: (Cue, number) -> (), clear: (Cue) -> (), showing: (Cue, number) -> boolean, scale: (Cue, number, boolean) -> number, startedAt: number? }

function MakeGuide.cue(): Cue
	local c = {} :: Cue
	c.startedAt = nil
	function c.start(self: Cue, now: number)
		self.startedAt = now
	end
	function c.clear(self: Cue)
		self.startedAt = nil
	end
	function c.showing(self: Cue, now: number): boolean
		local t0 = self.startedAt
		if t0 and now - t0 >= MakeGuide.CUE.hold then
			self.startedAt = nil
			return false
		end
		return t0 ~= nil
	end
	-- The scoop's size at `now`: two smooth swells, then rest. Reduced motion: no swell.
	function c.scale(self: Cue, now: number, reduced: boolean): number
		local t0 = self.startedAt
		local cfg = MakeGuide.CUE
		if not t0 or reduced then
			return 1
		end
		local t = now - t0
		if t < 0 or t >= cfg.pulses * cfg.pulse then
			return 1
		end
		local phase = (t % cfg.pulse) / cfg.pulse
		return 1 + (cfg.peak - 1) * math.sin(math.pi * phase)
	end
	return c
end

-- One instruction in one place (Astra's v49 audit, MAKE-01: "Flour the board first." showed in
-- the cue's chip and in the footer at once, and "Pick up the scoop" in the gauge card and the
-- footer). Who says what while flouring:
--   footer (the hint strip, fed by Make's status() and, on the first shift, the pointer's
--     hint() text): every instruction: "Flour the board first.", "Pick up the scoop", "Place
--     the dough", "Move over the board", "Slide the scoop". On a phone, whose meter is bare,
--     also the pour words below.
--   gauge card (wide screens only): quantity words while the scoop is over the board and
--     working: "Keep pouring" while flour is landing, then the stop words. At rest it is
--     quantity alone (no words); the footer is quiet while the card speaks.
--   early cue: the crock's two pulses and the arrow; its chip no longer carries words.
-- gaugeWords: the gauge card has a line of its own (false for the phone's bare meter).
export type Channels = { footer: string?, gauge: string }
function MakeGuide.channels(l: Line?, gaugeWords: boolean, narrow: boolean?): Channels
	if not l then
		return { footer = nil, gauge = "" }
	end
	if gaugeWords and (l.state == "pour" or l.state == "stop") then
		return { footer = nil, gauge = if narrow then l.short else l.text }
	end
	return { footer = l.text, gauge = "" }
end

-- The step row's five connected nodes (MAKE-01: "Roll and Sauce show only three of five
-- icons"). Applied to StationLayout.stepStrip's result: the connectors between the medallions
-- give way first, down to CONNECTOR_MIN, at full size; then the medallions shrink, down to a
-- 34 px current one (a 24 px icon) and 25 px others (icons of 15 px or more); only below that
-- does the row keep StationLayout's window of previous, current and next (the count keeps the
-- total). The label band (16 px verb, 14 px count at the least) is untouched. With the flour
-- meter in the row the active step stands alone beside it, as before.
-- Five nodes therefore fit when the plate's inner width (plate less its two pads) is at least
-- 34 + 4 * (25 + 4) = 150 px; six need 179 px.
MakeGuide.CONNECTOR_MIN = 4
MakeGuide.NODE_MIN = 34
MakeGuide.OTHER_SHARE = 0.76
function MakeGuide.rowFit(inner: number, rowH: number, n: number): (number?, number?)
	local d = math.floor(rowH)
	while d >= MakeGuide.NODE_MIN do
		local other = math.floor(d * MakeGuide.OTHER_SHARE)
		if d + (n - 1) * (other + MakeGuide.CONNECTOR_MIN) <= inner then
			return d, other
		end
		d -= 1
	end
	return nil, nil
end

function MakeGuide.stepRow(S: any, n: number, index: number): any
	if S.meter or n < 1 then
		return S
	end
	local inner = S.w - S.pad * 2
	local dCur, dOther = MakeGuide.rowFit(inner, S.rowH, n)
	if not dCur or not dOther then
		return S
	end
	local total = dCur + (n - 1) * dOther
	local gap = if n > 1 then (inner - total) / (n - 1) else 0
	local nodes: { any } = {}
	local x = S.pad
	for i = 1, n do
		local d = if i == index then dCur else dOther
		table.insert(nodes, {
			index = i,
			state = if i == index then "current" elseif i < index then "done" else "next",
			x = x + d / 2,
			d = d,
			-- StationLayout.stepStrip's icon shares, with its 24 and 14 px floors.
			icon = if i == index then math.max(math.floor(d * 0.72), math.min(24, math.floor(d * 0.84))) else math.max(math.floor(d * 0.62), math.min(14, math.floor(d * 0.72))),
		})
		x += d + gap
	end
	local out = table.clone(S)
	out.nodes = nodes
	out.windowed = false
	out.before = false
	out.after = false
	return out
end

return MakeGuide
