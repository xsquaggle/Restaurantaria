--!strict
-- The Make tab's cheese step (Lawson, 2026-10-26): hold and drag over the sauce to sprinkle
-- shredded cheese, one pinch at the press and one every PrepFood.PINCH_STEP of travel
-- (PrepFood.sampler; nothing falls while the pointer is held still, 2026-12-22). The pinch
-- model, its footprint and its score are PrepFood's (cooking plan rev 6, 3.3); this module adds
-- the server's batch check and the step's grade. Positions are dough-local, so the cheese
-- follows the dough the player rolled.
--
-- Stored on a pizza as make.cheese = { strokes }: each held sprinkle is one stroke, a list of
-- pinches in placement order. A stroke arrives in batches (Config.Cheese.batchSize at most);
-- `newStroke` on a batch starts the next stroke. Undo removes the whole last stroke.

local Config = require(script.Parent.Config)
local PrepFood = require(script.Parent.PrepFood)
local MakeSauce = require(script.Parent.MakeSauce)
local CheeseMap = require(script.Parent.CheeseMap)

local MakeCheese = {}

export type Vec = { x: number, y: number }
export type Cheese = { strokes: { { Vec } } }
export type Grade = { score: number, notes: { string }, detail: any? }

local CRUST = 0.95

function MakeCheese.count(cheese: Cheese): number
	local n = 0
	for _, s in cheese.strokes do
		n += #s
	end
	return n
end

function MakeCheese.pinches(cheese: Cheese): { Vec }
	local out = {}
	for _, s in cheese.strokes do
		for _, p in s do
			table.insert(out, p)
		end
	end
	return out
end

-- Checks one batch before anything is stored. points must be a true array of 1..batchSize
-- points (exactly #points keys, counted no further than one past the length, so a list stuffed
-- with extra keys costs nothing and is refused); then PrepFood.validateCheeseBatch (finite, in
-- reach, the pizza's cap, the spacing within the stroke, across the join with the stroke's last
-- pinch). A first batch always starts a stroke. Returns the clean copy to store and whether it
-- starts a stroke.
function MakeCheese.validate(cheese: Cheese, args: any): ({ Vec }?, boolean, string?)
	local points = args.points
	if type(points) ~= "table" then
		return nil, false, "bad cheese"
	end
	local n = #points
	if n < 1 then
		return nil, false, "no cheese"
	elseif n > Config.Cheese.batchSize then
		return nil, false, "too many pinches at once"
	end
	local keys = 0
	for _ in next, points do
		keys += 1
		if keys > n then
			return nil, false, "bad cheese"
		end
	end
	local clean = table.create(n)
	for i = 1, n do
		local p = points[i]
		if type(p) ~= "table" then
			return nil, false, "bad cheese"
		end
		clean[i] = { x = p.x, y = p.y }
	end
	if args.newStroke ~= nil and type(args.newStroke) ~= "boolean" then
		return nil, false, "bad cheese"
	end
	local newStroke = args.newStroke == true or #cheese.strokes == 0
	local ok, why = PrepFood.validateCheeseBatch(cheese.strokes, clean, newStroke)
	if not ok then
		local words = { cap = "too much cheese", spacing = "pinches too far apart", bounds = "cheese out of reach", finite = "bad cheese", type = "bad cheese", empty = "no cheese" }
		return nil, false, words[why :: string] or "bad cheese"
	end
	return clean, newStroke, nil
end

-- Commits a batch that validate() accepted.
function MakeCheese.add(cheese: Cheese, points: { Vec }, newStroke: boolean)
	if newStroke then
		table.insert(cheese.strokes, {})
	end
	local stroke = cheese.strokes[#cheese.strokes]
	for _, p in points do
		table.insert(stroke, p)
	end
end

-- One held pour of the shaker (Lawson 2026-10-28: the cheese poured over the table as soon as
-- the drag left the bowl; Astra r19 R19-03). Choosing the shaker pours nothing; the client calls
-- press() only for a fresh press made with the shaker already chosen.
--
-- Distance-based since 2026-12-22 (Lawson: "Make cheese dispensing primarily distance-based,
-- with a small initial sprinkle and no continuous dispensing while stationary. Slow and fast
-- gestures following the same path should produce comparable amounts."): the press drops one
-- pinch, and after it cheese falls only with the pointer's travel, one pinch every PINCH_STEP
-- (PrepFood.sampler, which interpolates along the path, so the amount does not depend on how
-- many pointer samples a stroke had or how long it took). Held still, nothing more falls,
-- however long. A hand that only trembles is still: travel counts once the pointer is
-- Config.Cheese.moveSlack from where it last counted, so jitter never adds up to a pinch.
-- Only while the pointer is over the board: a press off it pours nothing, and leaving it ends
-- the pour, so coming back needs a fresh press. Every call returns the pinches it placed
-- (dough-local); consecutive pinches are at most PINCH_STEP apart, as the server checks.
-- stillFor(now) is how long the hand has been still: the time since its travel last counted
-- (a press, or a move past the slack). The station's "keep moving" line and the shaker's
-- falling strands read it; it never dispenses. It is NOT the time since the last pinch
-- (2026-12-23): a slow hand is moving for all of the 0.25 between two pinches, and when the
-- strands and the line followed the pinches they flickered and nagged at a hand that moved.
export type Pour = {
	stopped: boolean,
	press: (q: Vec, onBoard: boolean, now: number) -> { Vec },
	move: (q: Vec, onBoard: boolean, now: number) -> { Vec },
	stillFor: (now: number) -> number,
}

function MakeCheese.pour(): Pour
	local sampler = PrepFood.sampler()
	local anchor: Vec? = nil -- the last pointer position whose travel was counted
	local lastMove = 0 -- when travel last counted
	local pour = {} :: Pour
	pour.stopped = false
	function pour.press(q: Vec, onBoard: boolean, now: number): { Vec }
		if pour.stopped or anchor then
			return {}
		end
		if not onBoard then
			pour.stopped = true
			return {}
		end
		anchor, lastMove = { x = q.x, y = q.y }, now
		return sampler.feed(q)
	end
	function pour.move(q: Vec, onBoard: boolean, now: number): { Vec }
		local from = anchor
		if pour.stopped or not from then
			return {}
		end
		if not onBoard then
			pour.stopped = true
			return {}
		end
		local dx, dy = q.x - from.x, q.y - from.y
		local slack = Config.Cheese.moveSlack
		if dx * dx + dy * dy < slack * slack then
			return {}
		end
		anchor, lastMove = { x = q.x, y = q.y }, now
		return sampler.feed(q)
	end
	function pour.stillFor(now: number): number
		if pour.stopped or not anchor then
			return 0
		end
		return math.max(0, now - lastMove)
	end
	return pour
end

-- The step's minimum: at least one pinch.
function MakeCheese.canFinish(cheese: Cheese): boolean
	return MakeCheese.count(cheese) > 0
end

-- The Cheese score since slice 8a (Lawson 2026-10-29 13:45: graded on how much of the pizza the
-- cheese really covers, from the one map the picture reads). The plan's weights are unchanged:
-- 0.6 x count on the edible area against 24, 0.4 x coverage, minus 0.5 x crust pinches / 24. The
-- coverage is CheeseMap's real share of the edible area under the pinch footprints, in place of
-- the old per-cell "spread" (full credit for a cell a quarter covered). No new weights.
-- Returns score, pinches inside the edible area, coverage, crust pinches, and the map.
-- Coverage credit (Config.Cheese.coverageFull; 1 = the plan's weights, credit = coverage).
function MakeCheese.credit(coverage: number): number
	return math.min(1, coverage / Config.Cheese.coverageFull)
end

function MakeCheese.score(pinches: { Vec }): (number, number, number, number, CheeseMap.Map)
	local inside, crust = 0, 0
	for _, p in pinches do
		local r = math.sqrt(p.x * p.x + p.y * p.y)
		if r <= CheeseMap.EDIBLE then
			inside += 1
		elseif r <= CRUST then
			crust += 1
		end
	end
	local map = CheeseMap.build(pinches)
	local coverage = CheeseMap.measure(map).coverage
	local count = math.clamp(1 - math.abs(inside - PrepFood.TARGET_PINCHES) / PrepFood.TARGET_PINCHES, 0, 1)
	local score = math.floor(100 * math.clamp(0.6 * count + 0.4 * MakeCheese.credit(coverage) - 0.5 * crust / PrepFood.TARGET_PINCHES, 0, 1) + 0.5)
	return score, inside, coverage, crust, map
end

-- The Cheese grade: MakeCheese.score with the plan's notes and the severe-coverage ceiling on
-- the coverage credit (the same ramp as the sauce's). detail.spread is kept as the same coverage
-- (the name earlier checks and the debug line read).
function MakeCheese.grade(cheese: Cheese): Grade
	local cfg = Config.Cheese
	local pinches = MakeCheese.pinches(cheese)
	local score, inside, coverage, crust, map = MakeCheese.score(pinches)
	local m = CheeseMap.measure(map)
	local off = 0
	for _, p in pinches do
		if p.x * p.x + p.y * p.y > CRUST * CRUST + 1e-9 then
			off += 1
		end
	end
	local notes = {}
	if #pinches == 0 then
		table.insert(notes, "No cheese")
	elseif inside < cfg.fewBelow then
		table.insert(notes, "Not enough cheese")
	elseif inside > cfg.manyAbove then
		table.insert(notes, "Too much cheese")
	end
	if #pinches > 0 and coverage < cfg.bunchedBelow then
		table.insert(notes, "Cheese patchy, with bare parts")
	end
	if crust > 0 then
		table.insert(notes, "Cheese on the crust")
	end
	if off > 0 then
		-- Only a pizza stored before slice 8a can hold one (pinches past the edge are refused).
		table.insert(notes, "Cheese fell off the dough")
	end
	return {
		score = score,
		notes = notes,
		detail = {
			pinches = #pinches,
			inside = inside,
			coverage = coverage,
			spread = coverage,
			amount = m.amount,
			piled = m.piled,
			evenness = m.evenness,
			largestMiss = m.largestMiss,
			crust = crust,
			off = off,
			credit = MakeCheese.credit(coverage),
			ceiling = MakeSauce.ceiling(MakeCheese.credit(coverage)),
		},
	}
end

return MakeCheese
