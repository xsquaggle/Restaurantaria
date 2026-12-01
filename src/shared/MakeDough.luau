--!strict
-- The Make tab's dough steps (Lawson, 2026-10-26): flour the board, pull the dough onto it and
-- roll it. Pure functions shared by the server (authoritative), the client (the live preview
-- while a stroke is held) and the tests. Constants are Config.Make's proposals.
--
-- Stored on a pizza as make = { step, flour, placed, strokes, sauce, cheese }:
--   step     "dough" while flouring, placing and rolling; then "sauce", "cheese" and
--            "toppings" (the last step on every ticket, with or without toppings)
--   flour    the committed flour strokes, each a list of pizza-local dust stamps
--   placed   the dough ball is on the board (it always lands in the centre)
--   strokes  the committed rolls, { x1, y1, x2, y2 } pizza-local press and release points
--   sauce    MakeSauce's record, { actions }
--   cheese   MakeCheese's record, { strokes }
-- The dough's shape comes from the strokes alone (MakeDough.shape), so the grade and every
-- drawing of the dough read the same oval.

local Config = require(script.Parent.Config)
local G = require(script.Parent.PrepGeometry)

local MakeDough = {}

export type Vec = { x: number, y: number }
export type Line = { x1: number, y1: number, x2: number, y2: number }
export type Make = {
	step: string,
	flour: { { Vec } },
	placed: boolean,
	strokes: { Line },
	sauce: { actions: { any } },
	cheese: { strokes: { { Vec } } },
}
export type Grade = { score: number, notes: { string }, detail: any? }

local function finite(v: any, limit: number): boolean
	return type(v) == "number" and v == v and v >= -limit and v <= limit
end

-- The board's edge in pizza-local units (the mat is the pizza frame / 0.9).
MakeDough.BOARD_EDGE = 1 / 0.9
-- Slack on the flour reach, shared by the client's filter and the server's check, so a stamp
-- pulled back exactly onto the reach is never refused for float error.
MakeDough.REACH_SLACK = 1e-6

-- A dust stamp centre the server accepts: within the flour reach (plus the slack).
function MakeDough.onBoard(p: Vec): boolean
	local r = Config.Make.flourReach + MakeDough.REACH_SLACK
	return p.x * p.x + p.y * p.y <= r * r
end

function MakeDough.new(): Make
	return { step = "dough", flour = {}, placed = false, strokes = {}, sauce = { actions = {} }, cheese = { strokes = {} } }
end

function MakeDough.stampCount(make: Make): number
	local n = 0
	for _, stroke in make.flour do
		n += #stroke
	end
	return n
end

-- The flour amount gauge (Astra Reply 23 section 1): the bar's fill (stamps over the most
-- the board takes), the ideal band's ends as shares of the bar, and the state with its line.
-- Guidance only: no grade reads it.
MakeDough.FLOUR_WORDS = { low = "Keep pouring", ideal = "Just right! Stop pouring", over = "Too much! Stop pouring" }
export type FlourGauge = { count: number, share: number, from: number, to: number, state: string, text: string }
function MakeDough.flourGauge(count: number): FlourGauge
	local cfg = Config.Make
	local full = cfg.flourMaxStamps
	local state = if count > cfg.flourPlenty then "over" elseif count >= cfg.flourIdeal then "ideal" else "low"
	return {
		count = count,
		share = math.clamp(count / full, 0, 1),
		from = cfg.flourIdeal / full,
		to = cfg.flourPlenty / full,
		state = state,
		text = MakeDough.FLOUR_WORDS[state],
	}
end

-- Ready: full marks for size and roundness (the band the first shift's pointer calls "Round and
-- full size").
function MakeDough.ready(S: G.Mat2): boolean
	local cfg = Config.Make
	local e = G.axes(S)
	local mean = (e.major + e.minor) / 2
	return mean >= cfg.sizeFullLow and mean <= cfg.sizeFullHigh and e.minor / e.major >= cfg.roundFull
end

-- One pass of the pin over dough S, or nil when it misses the dough. Option B (Lawson
-- 2026-10-29): passes after the dough is ready do no harm. A ready dough keeps its shape (the
-- pass is kept, the dough does not change), and no pass rolls a semi-axis past the full-size
-- band's top, so a pass that reaches full size cannot overshoot it. Stopping too early still
-- leaves the dough small, and the flour under it is still graded.
function MakeDough.rollOnce(S: G.Mat2, p1: Vec, p2: Vec): G.Mat2?
	local after = G.roll(S, p1, p2, Config.Make.sizeFullHigh)
	if after and MakeDough.ready(S) then
		return S
	end
	return after
end

-- The dough's current outline matrix (the ball until a roll lands).
function MakeDough.shape(make: Make): G.Mat2
	local S = G.ball()
	for _, l in make.strokes do
		S = MakeDough.rollOnce(S, { x = l.x1, y = l.y1 }, { x = l.x2, y = l.y2 }) or S
	end
	return S
end

-- The open pass of a held roll as the server would keep it: at least minStroke long, under
-- maxStrokes, crossing the dough. Anything shorter is not shown (Open 11: a 0.12 to 0.3 push
-- used to show growth that snapped back when the pass was refused). Returns the line or nil.
function MakeDough.keptPass(make: Make, line: Line?): Line?
	if not line then
		return nil
	end
	if (line.x2 - line.x1) ^ 2 + (line.y2 - line.y1) ^ 2 < Config.Make.minStroke ^ 2 then
		return nil
	end
	if not MakeDough.validateRoll(make, line) then
		return nil
	end
	return line
end

-- The dough as it shows while a pass is held: the committed rolls plus the open pass when the
-- server would keep it (MakeDough.keptPass). Releasing then commits exactly what was shown.
function MakeDough.preview(make: Make, open: Line?): G.Mat2
	local S = MakeDough.shape(make)
	local line = MakeDough.keptPass(make, open)
	if line then
		S = MakeDough.rollOnce(S, { x = line.x1, y = line.y1 }, { x = line.x2, y = line.y2 }) or S
	end
	return S
end

-- Which part of the dough step the player is on: "flour" (nothing on the board yet), "dough"
-- (floured, the ball not pulled yet), "roll" (the ball is on the board) or "done".
function MakeDough.phase(make: Make): string
	if make.step ~= "dough" then
		return "done"
	elseif make.placed then
		return "roll"
	elseif #make.flour > 0 then
		return "dough"
	end
	return "flour"
end

------------------------------------------------------------------------------------------
-- Flour

-- Dust stamps along a held drag: one at the press point, then one at every exact flourStep of
-- travel along the straight segments between pointer samples, so equal physical drags give
-- equal stamps whatever the event rate. feed(p) takes the next pointer sample (pizza-local)
-- and returns the stamps it placed.
export type Sampler = { feed: (Vec) -> { Vec } }

function MakeDough.flourSampler(): Sampler
	local step = Config.Make.flourStep
	local last: Vec? = nil
	local carried = 0 -- travel since the last stamp
	local function feed(p: Vec): { Vec }
		local out = {}
		local from = last
		if not from then
			last = { x = p.x, y = p.y }
			table.insert(out, { x = p.x, y = p.y })
			return out
		end
		local dx, dy = p.x - from.x, p.y - from.y
		local len = math.sqrt(dx * dx + dy * dy)
		local walked = 0
		while carried + (len - walked) >= step - 1e-9 do
			walked += step - carried
			carried = 0
			local t = walked / len
			table.insert(out, { x = from.x + dx * t, y = from.y + dy * t })
		end
		carried += len - walked
		last = { x = p.x, y = p.y }
		return out
	end
	return { feed = feed }
end

-- Checks one flour stroke before anything is stored: 1 to flourMaxPerStroke finite stamps on
-- the board, consecutive stamps at most flourStep apart (a chord is never longer than the arc
-- the sampler walked), and the pizza's stamp cap. Returns the clean copy to store.
function MakeDough.validateFlour(make: Make, points: any): ({ Vec }?, string?)
	local cfg = Config.Make
	if make.step ~= "dough" then
		return nil, "dough is done"
	end
	if make.placed then
		return nil, "the dough is already on the board"
	end
	if type(points) ~= "table" or #points < 1 or #points > cfg.flourMaxPerStroke then
		return nil, "bad flour stroke"
	end
	local clean = {}
	for i = 1, #points do
		local p = points[i]
		local limit = cfg.flourReach + MakeDough.REACH_SLACK
		if type(p) ~= "table" or not finite(p.x, limit) or not finite(p.y, limit) or not MakeDough.onBoard(p) then
			return nil, "flour off the board"
		end
		local prev = clean[#clean]
		if prev and (p.x - prev.x) ^ 2 + (p.y - prev.y) ^ 2 > (cfg.flourStep + 1e-6) ^ 2 then
			return nil, "flour stamps too far apart"
		end
		table.insert(clean, { x = p.x, y = p.y })
	end
	if MakeDough.stampCount(make) + #clean > cfg.flourMaxStamps then
		return nil, "too much flour"
	end
	return clean, nil
end

-- One held flour drag, split into the batches the client sends. move(p, room) takes the next
-- pointer sample (pizza-local) and the stamps the pizza has room for, not counting the open
-- batch; it returns the batches it closed. Past the board's edge the scoop drops nothing: the
-- open batch closes, and the dusting starts afresh where the drag comes back. Between the
-- reach and the edge the pointer is pulled back onto the reach. A batch closes at
-- flourMaxPerStroke and the sampler carries on, so the next batch continues the same line
-- (each batch's first stamp has no predecessor to be checked against). close() ends the drag
-- and returns the open batch, if any. points is the open batch, drawn while the drag is held.
export type FlourDrag = {
	points: { Vec },
	move: (p: Vec, room: number) -> { { Vec } },
	close: () -> { Vec }?,
}

function MakeDough.flourDrag(): FlourDrag
	local cfg = Config.Make
	local sampler: Sampler? = nil
	local drag = {} :: FlourDrag
	drag.points = {}
	local function close(): { Vec }?
		if #drag.points == 0 then
			return nil
		end
		local batch = drag.points
		drag.points = {}
		return batch
	end
	function drag.move(p: Vec, room: number): { { Vec } }
		local closed = {}
		local r = math.sqrt(p.x * p.x + p.y * p.y)
		if r ~= r or r > MakeDough.BOARD_EDGE then
			local batch = close()
			if batch then
				table.insert(closed, batch)
			end
			sampler = nil
			return closed
		end
		if r > cfg.flourReach then
			p = { x = p.x * cfg.flourReach / r, y = p.y * cfg.flourReach / r }
		end
		local s = sampler or MakeDough.flourSampler()
		sampler = s
		local left = room - #drag.points
		for _, stamp in s.feed(p) do
			if left <= 0 then
				break
			end
			if MakeDough.onBoard(stamp) then
				table.insert(drag.points, stamp)
				left -= 1
				if #drag.points >= cfg.flourMaxPerStroke then
					table.insert(closed, close() :: { Vec })
				end
			end
		end
		return closed
	end
	drag.close = close
	return drag
end

-- Frozen sample of the unit disc: the centre and rings of 6, 12, 18 and 24 points at the radii
-- that give each point an equal share of the area (sqrt((before + n / 2) / 61)), each ring
-- turned half a step from the last. 61 points.
MakeDough.SAMPLE = {} :: { Vec }
do
	table.insert(MakeDough.SAMPLE, { x = 0, y = 0 })
	local before = 1
	for ring, n in { 6, 12, 18, 24 } do
		local r = math.sqrt((before + n / 2) / 61)
		local turn = (ring % 2) * math.pi / n
		for k = 0, n - 1 do
			local a = turn + k * 2 * math.pi / n
			table.insert(MakeDough.SAMPLE, { x = r * math.cos(a), y = r * math.sin(a) })
		end
		before += n
	end
end

-- Share of the dough's area (shape S) that lies on flour: each sample point of the unit disc,
-- mapped onto the dough's outline, counts when a stamp's disc covers it.
function MakeDough.flourCoverage(make: Make, S: G.Mat2): number
	local r2 = Config.Make.flourRadius ^ 2
	local covered = 0
	for _, u in MakeDough.SAMPLE do
		local p = G.apply(S, u)
		local hit = false
		for _, stroke in make.flour do
			for _, s in stroke do
				if (p.x - s.x) ^ 2 + (p.y - s.y) ^ 2 <= r2 then
					hit = true
					break
				end
			end
			if hit then
				break
			end
		end
		if hit then
			covered += 1
		end
	end
	return covered / #MakeDough.SAMPLE
end

------------------------------------------------------------------------------------------
-- Dough

-- One held roll drag, split into passes the way a pin is pushed and pulled (Lawson 2026-10-28:
-- rolling back and forth in one hold spun the dough and pin and left it unrolled, because the
-- old drag was one press-to-release line whose direction came from the press point). A pass
-- starts where the drag began or where the last pass ended. It has no direction until the
-- pointer has gone rollLock from its start; its direction is then fixed, and the pass is the
-- line from its start along that direction to the furthest the pointer has gone along it, so it
-- only ever grows (and the dough with it). It ends when the pointer, going no further, is
-- rollTurn from where it went furthest (it turned back, or off to the side); the next pass
-- starts where the pointer turned. Jitter shorter than that never ends a pass.
-- move(p) takes the next pointer sample (pizza-local) and returns the pass it ended, if any;
-- line() is the open pass as it stands (nil before it has a direction); close() ends the drag and
-- returns the open pass. axis is the open pass's direction (nil before it has one). The server
-- judges each pass on its own, as one stroke.
export type RollDrag = {
	axis: Vec?,
	move: (p: Vec) -> Line?,
	line: () -> Line?,
	close: () -> Line?,
}

function MakeDough.rollDrag(start: Vec): RollDrag
	local cfg = Config.Make
	local drag = {} :: RollDrag
	local from: Vec = { x = start.x, y = start.y }
	local turnAt: Vec? = nil -- the pointer where it went furthest along the pass
	local reach = 0
	local function lineOf(): Line?
		local axis = drag.axis
		if not axis then
			return nil
		end
		return { x1 = from.x, y1 = from.y, x2 = from.x + axis.x * reach, y2 = from.y + axis.y * reach }
	end
	function drag.move(p: Vec): Line?
		local dx, dy = p.x - from.x, p.y - from.y
		local axis = drag.axis
		if not axis then
			local len = math.sqrt(dx * dx + dy * dy)
			if len >= cfg.rollLock then
				drag.axis = { x = dx / len, y = dy / len }
				reach = len
				turnAt = { x = p.x, y = p.y }
			end
			return nil
		end
		local along = dx * axis.x + dy * axis.y
		if along > reach then
			reach = along
			turnAt = { x = p.x, y = p.y }
			return nil
		end
		local t = turnAt :: Vec
		if (p.x - t.x) ^ 2 + (p.y - t.y) ^ 2 >= cfg.rollTurn * cfg.rollTurn then
			-- Turned without going further: the pass ends, and the next starts where the pointer
			-- turned (not at the line's end, which a hand's drift can leave to one side).
			local ended = lineOf() :: Line
			from = t
			drag.axis, turnAt, reach = nil, nil, 0
			drag.move(p)
			return ended
		end
		return nil
	end
	drag.line = lineOf
	function drag.close(): Line?
		local ended = lineOf()
		drag.axis, turnAt, reach = nil, nil, 0
		return ended
	end
	return drag
end

-- The rolling pin's drawn Rotation (degrees) for a pass along `axis`: the pin lies across the
-- pass (its art is level at 0). Turned half way round it lies across the same pass, so of those
-- turns take the one nearest `current`: a pass rolled back the other way never turns the pin.
-- Turns stay within PIN_LIMIT of level, so the art's light never ends up underneath.
MakeDough.PIN_LIMIT = 135

function MakeDough.pinTurn(axis: Vec, current: number): number
	local across = math.deg(math.atan2(axis.y, axis.x)) + 90
	local best = across
	local bestGap = math.huge
	for k = -3, 3 do
		local t = across + 180 * k
		if math.abs(t) <= MakeDough.PIN_LIMIT and math.abs(t - current) < bestGap then
			best, bestGap = t, math.abs(t - current)
		end
	end
	return best
end

function MakeDough.validateRoll(make: Make, args: any): (Line?, string?)
	local cfg = Config.Make
	if make.step ~= "dough" then
		return nil, "dough is done"
	end
	if not make.placed then
		return nil, "no dough on the board"
	end
	if #make.strokes >= cfg.maxStrokes then
		return nil, "too many rolls"
	end
	-- Option B: a pass on a ready dough changes nothing, so it is not stored (no stroke spent on
	-- it, and Undo still takes back the last roll that counted). The pin still rolls.
	if MakeDough.ready(MakeDough.shape(make)) then
		return nil, "the dough is ready"
	end
	for _, k in { "x1", "y1", "x2", "y2" } do
		if not finite(args[k], cfg.strokeReach) then
			return nil, "roll out of range"
		end
	end
	local line = { x1 = args.x1, y1 = args.y1, x2 = args.x2, y2 = args.y2 }
	if (line.x2 - line.x1) ^ 2 + (line.y2 - line.y1) ^ 2 < cfg.minStroke ^ 2 then
		return nil, "roll too short"
	end
	if not MakeDough.rollOnce(MakeDough.shape(make), { x = line.x1, y = line.y1 }, { x = line.x2, y = line.y2 }) then
		return nil, "roll missed the dough"
	end
	return line, nil
end

-- Ready for the next step: the dough is on the board and rolled at least once. A minimum only;
-- it says nothing about quality.
function MakeDough.canFinish(make: Make): boolean
	return make.step == "dough" and make.placed and #make.strokes > 0
end

-- What the first shift's pointer says once the dough is rolled, checked in this order:
-- "uneven" when the long side is already full size and the dough is not round enough (roll
-- along the short side), "small" (keep rolling), "big" (past full size: Undo; no longer
-- reachable under option B, kept for the grade's own check), "uneven" for any other oval, else "ready" (full marks
-- for size and roundness). nil before the first roll.
-- S (optional) is the dough as shown, open pass included (MakeDough.preview), so the pointer
-- says "ready" the moment the dough shows ready, not after the release (Open 12).
function MakeDough.rollAdvice(make: Make, S: G.Mat2?): string?
	local cfg = Config.Make
	if not MakeDough.canFinish(make) and not S then
		return nil
	end
	local e = G.axes(S or MakeDough.shape(make))
	local mean = (e.major + e.minor) / 2
	local round = e.minor / e.major >= cfg.roundFull
	if not round and e.major >= cfg.sizeFullLow then
		return "uneven"
	elseif mean < cfg.sizeFullLow then
		return "small"
	elseif mean > cfg.sizeFullHigh then
		return "big"
	elseif not round then
		return "uneven"
	end
	return "ready"
end

local function ramp(v: number, zero: number, full: number): number
	return math.clamp((v - zero) / (full - zero), 0, 1)
end

-- The Dough score: roll (half size, half roundness) and flour under the finished dough, weighed
-- by flourWeight. detail keeps every part for feedback.
function MakeDough.grade(make: Make): Grade
	local cfg = Config.Make
	local notes = {}
	if not make.placed then
		return { score = 0, notes = { "No dough on the board" }, detail = { roll = 0, flour = 0 } }
	end
	local S = MakeDough.shape(make)
	local e = G.axes(S)
	local mean = (e.major + e.minor) / 2
	local size = if mean < cfg.sizeFullLow then ramp(mean, cfg.sizeZeroLow, cfg.sizeFullLow)
		elseif mean > cfg.sizeFullHigh then 1 - ramp(mean, cfg.sizeFullHigh, cfg.sizeZeroHigh)
		else 1
	local roundness = e.minor / e.major
	local round = ramp(roundness, cfg.roundZero, cfg.roundFull)
	local roll = 100 * (0.5 * size + 0.5 * round)
	local coverage = MakeDough.flourCoverage(make, S)
	local flour = 100 * ramp(coverage, cfg.flourCoverZero, cfg.flourCoverFull)
	local score = math.floor((1 - cfg.flourWeight) * roll + cfg.flourWeight * flour + 0.5 + 1e-9)
	if mean < cfg.sizeFullLow then
		table.insert(notes, "Dough too small")
	elseif mean > cfg.sizeFullHigh then
		table.insert(notes, "Dough too big and thin")
	end
	if roundness < cfg.roundFull then
		table.insert(notes, "Dough uneven")
	end
	if coverage < cfg.flourCoverFull then
		table.insert(notes, "Flour the whole board first")
	end
	return {
		score = score,
		notes = notes,
		detail = {
			roll = roll,
			flour = flour,
			size = size,
			round = round,
			coverage = coverage,
			stamps = MakeDough.stampCount(make),
			strokes = #make.strokes,
			major = e.major,
			minor = e.minor,
			meanRadius = mean,
			-- The oval's area over the full-size circle's (plan rev 6, 5.3c), kept for the final
			-- grade step; no ceiling is applied here.
			completeness = e.major * e.minor / (G.CRUST * G.CRUST),
		},
	}
end

return MakeDough
