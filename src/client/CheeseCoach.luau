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
local Config = require(Shared.Config)

local CheeseCoach = {}

CheeseCoach.START = "Hold and move to sprinkle"
CheeseCoach.MOVE = "Keep moving to sprinkle"
CheeseCoach.EMPTY = "Shaker empty"
-- The footer's longer first line, with the shaker in the hand and no cheese on yet.
CheeseCoach.FOOTER_START = "Hold and move over the pizza to sprinkle cheese"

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
	stillFor: number, -- s since cheese last fell in this held pour (MakeCheese.pour's stillFor)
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

-- Whether cheese counts as falling this instant (the shaker's strands and shake): a pinch
-- landed within `linger` s. Held still, they stop.
CheeseCoach.FLOW_LINGER = 0.2
function CheeseCoach.flowing(held: boolean, stillFor: number, room: number): boolean
	return held and room > 0 and stillFor < CheeseCoach.FLOW_LINGER
end

return CheeseCoach
