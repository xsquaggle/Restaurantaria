--!strict
-- The cheese step's coaching words and supply cues (Lawson 2026-12-22: "It was very hard to tell
-- I was running out, and the instruction is very small", "Make the instruction readable and say
-- to move while holding"). Plain logic, no instances: the Make station draws what this says.
--
-- The coach line is the short, large line on the board itself, shown only while no cheese is
-- falling: before the first pour with the shaker in the hand, and during a held pour that has
-- stopped moving (the pour is distance-based, MakeCheese.pour, so holding still gives nothing).
-- It goes the moment cheese falls again. While it speaks the footer says nothing about the
-- same thing (one place for the words, as MakeGuide.channels does for flour).
--
-- The supply cue reads pinches left of the shaker's cap: "Cheese left", "Running low" from
-- Config.Cheese.lowAt, "Empty" at none. Presentation only: no grade, coins or XP read it.
-- Every line here is a proposal for Lawson.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local CheeseMap = require(Shared.CheeseMap)
local Config = require(Shared.Config)

local CheeseCoach = {}

CheeseCoach.START = "Hold and move to sprinkle"
CheeseCoach.MOVE = "Keep moving to sprinkle"
CheeseCoach.EMPTY = "Shaker empty"
-- The footer's longer first line, with the shaker in the hand and no cheese on yet.
CheeseCoach.FOOTER_START = "Hold and move over the pizza to sprinkle cheese"

-- Letting go (Lawson, 28 Dec 2026: "I'd like feedback such as "Great job" to pop up if I let go
-- at a lower amount while sprinkling cheese"). Until then only a step score of 95 (Praise's
-- "EXCELLENT!") said anything, so a tidy sprinkle let go a few pinches early met silence.
-- CHEERS: the word that pops up on the pizza when the hand lets go, by the step's own Cheese
-- score, so it never says more than the grade will; `party` is its size (Praise.cheer). 85 is
-- where the grade card says "GREAT!" and 70 where it says "GOOD!". Too much cheese is never
-- cheered. Each is said once a pizza, and only on the way up.
export type Cheer = { from: number, word: string, party: number }
CheeseCoach.CHEERS = {
	{ from = 85, word = "GREAT JOB!", party = 2 },
	{ from = 70, word = "NICE!", party = 1 },
} :: { Cheer }
-- What hops off the pizza round the word: the cheese's own shreds, as they lie on it.
CheeseCoach.BITS = { "cheese_raw_pinch_1", "cheese_raw_pinch_4", "cheese_raw_pinch_2", "cheese_raw_pinch_5" }
-- The footer's line after letting go with too little on.
CheeseCoach.MORE = "Nearly there: add a little more cheese"
CheeseCoach.KEEP = "Keep sprinkling: it needs more cheese"

-- The pinches on the edible area, as MakeCheese.score counts them (without the coverage map,
-- which takes about 16 ms: the footer asks every frame).
function CheeseCoach.inside(pinches: { { x: number, y: number } }): number
	local n = 0
	for _, p in pinches do
		if p.x * p.x + p.y * p.y <= CheeseMap.EDIBLE * CheeseMap.EDIBLE then
			n += 1
		end
	end
	return n
end

-- score, inside: the Cheese score as it stands and the pinches on the edible area.
function CheeseCoach.cheer(score: number, inside: number): Cheer?
	if inside > Config.Cheese.manyAbove then
		return nil
	end
	for _, tier in CheeseCoach.CHEERS do
		if score >= tier.from then
			return tier
		end
	end
	return nil
end

-- What the footer says between pours while the amount itself is short; nil once it is not
-- (CheeseAdvice then has the floor, about the spread).
function CheeseCoach.short(score: number, inside: number): string?
	if inside >= Config.Cheese.fewBelow then
		return nil
	end
	return if score >= CheeseCoach.CHEERS[#CheeseCoach.CHEERS].from then CheeseCoach.MORE else CheeseCoach.KEEP
end

CheeseCoach.LEFT = "Cheese left"
CheeseCoach.LOW = "Running low"
CheeseCoach.OUT = "Empty"

-- The coach line's text size: the phone heading floor (18) or larger on wide screens.
function CheeseCoach.textSize(compact: boolean): number
	return if compact then 18 else 28
end

export type State = {
	shakerOn: boolean, -- the shaker is in the hand
	held: boolean, -- a pour is being held (pressed on the board, not stopped)
	stillFor: number, -- s the hand has been still in this held pour (MakeCheese.pour's stillFor)
	count: number, -- pinches on the pizza, the held pour's unsent ones included
	room: number, -- pinches the shaker can still give
}

-- The line on the board, or nil for none.
function CheeseCoach.line(s: State): string?
	if not s.shakerOn then
		return nil
	end
	if s.held then
		if s.room <= 0 then
			return CheeseCoach.EMPTY
		end
		return if s.stillFor >= Config.Cheese.stillAfter then CheeseCoach.MOVE else nil
	end
	-- Between pours: only until the first cheese is on (after that the footer's coverage advice
	-- has the floor, and the player has learned the move).
	if s.count == 0 and s.room > 0 then
		return CheeseCoach.START
	end
	return nil
end

export type Supply = { state: "plenty" | "low" | "empty", word: string, share: number }

function CheeseCoach.supply(remaining: number, capacity: number): Supply
	local share = math.clamp(remaining / capacity, 0, 1)
	if remaining <= 0 then
		return { state = "empty", word = CheeseCoach.OUT, share = 0 }
	elseif remaining <= Config.Cheese.lowAt then
		return { state = "low", word = CheeseCoach.LOW, share = share }
	end
	return { state = "plenty", word = CheeseCoach.LEFT, share = share }
end

-- The bowl's picture for the cheese left (Lawson 2026-12-22: "The bowl itself could visibly get
-- emptier as cheese is dispensed"; AR-76), by quarters of the shaker as Astra's handoff of
-- 2026-12-23 gives it with the pictures: the full bowl above three quarters (37 to 48 left),
-- "75" above half (25 to 36), "50" above Config.Cheese.lowAt (13 to 24), "low" from lowAt (1 to
-- 12, the moment the word turns to "Running low"), and empty at none.
export type BowlLevel = "full" | "75" | "50" | "low" | "empty"

function CheeseCoach.bowlLevel(remaining: number, capacity: number): BowlLevel
	if remaining <= 0 then
		return "empty"
	elseif remaining <= Config.Cheese.lowAt then
		return "low"
	elseif remaining <= capacity / 2 then
		return "50"
	elseif remaining <= capacity * 3 / 4 then
		return "75"
	end
	return "full"
end

-- The art name for a level, upright or tilted. `has` says whether a picture exists (Art.has):
-- a level whose picture has not been made shows the full bowl, and a tilted one that is missing
-- shows the tilted full bowl, never a blank.
function CheeseCoach.bowlArt(level: BowlLevel, tilted: boolean, has: (string) -> boolean): string
	local base = if tilted then "tool_cheese_bowl_tilted" else "tool_cheese_bowl"
	if level ~= "full" then
		local name = base .. "_" .. level
		if has(name) then
			return name
		end
	end
	return base
end

CheeseCoach.BOWL_LEVELS = { "75", "50", "low", "empty" }

-- Whether cheese counts as falling this instant (the shaker's strands and shake): the hand
-- moved within FLOW_LINGER s. Held still, they stop. A hand moving at any speed above about a
-- tenth of the pizza's radius a second keeps them on without a break (2026-12-23: read from the
-- pinches they cut out between every two pinches of a slow stroke).
CheeseCoach.FLOW_LINGER = 0.3
function CheeseCoach.flowing(held: boolean, stillFor: number, room: number): boolean
	return held and room > 0 and stillFor < CheeseCoach.FLOW_LINGER
end

-- Nothing about the pour switches on or off in one frame: the strands' strength and the shake's
-- swing ease toward flowing or not over FLOW_EASE s, and the supply bars drain toward the true
-- share over SUPPLY_EASE s. ease() is the step for one frame of `dt` s.
CheeseCoach.FLOW_EASE = 0.07
CheeseCoach.SUPPLY_EASE = 0.12
function CheeseCoach.ease(value: number, target: number, dt: number, tau: number): number
	if dt <= 0 then
		return value
	end
	local next = value + (target - value) * (1 - math.exp(-dt / tau))
	return if math.abs(target - next) < 0.002 then target else next
end

-- The coach line leaves in COACH_LEAVE s (two thirds of its 0.22 s arrival, the house rule).
CheeseCoach.COACH_LEAVE = 0.14

return CheeseCoach
