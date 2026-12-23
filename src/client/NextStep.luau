--!strict
-- What the Order screen's strip says when nobody is left to take an order from (version 49
-- review, PROG-05: three customers and three tickets stood under "No one waiting. Check your
-- pizzas."). With nobody at the counter the line names the next useful thing instead: an oven
-- that needs emptying first, then a pizza waiting to be cut, then one waiting to be made, then
-- one still baking, then the next arrival. "No one waiting" is kept for a room with no guest
-- and no open ticket. Pure, so the offline checks drive it (tests/next_step_check).

local NextStep = {}

export type Oven = {
	ticket: number,
	-- ctx.ovenStatus's state: "cooking", "ready", "overdone" or "burnt"; "burning" for an
	-- overdone one in its last seconds before it burns (the status's burnIn).
	state: string,
}

export type Room = {
	waiting: number, -- customers at the counter whose order is not taken yet
	full: boolean, -- the rail holds as many tickets as it can
	arriving: boolean, -- more customers are due this shift
	ovens: { Oven }, -- what each occupied oven holds, in slot order
	cutting: { number }, -- tickets whose pizza waits on the cutting board, oldest first
	making: { number }, -- tickets whose pizza waits at Make, oldest first
}

local function tag(ticket: number): string
	return string.format("#%02d", ticket)
end

-- The most pressing oven: one about to burn first, then one past its window before one inside
-- it, and a burnt one last (it is lost already; the others can still be saved).
local URGENCY = { burning = 0, overdone = 1, ready = 2, burnt = 3 }
local OVEN_LINE = {
	burning = "%s is about to burn! Take it out now.",
	overdone = "%s is overdone. Take it out now.",
	ready = "%s is ready. Take it out of the oven.",
	burnt = "%s has burnt. Take it out of the oven.",
}

function NextStep.line(room: Room): string?
	if room.waiting > 0 then
		-- Someone to take an order from: Take order says so itself, unless the rail is full.
		return if room.full then "Rail full: serve a pizza to free a ticket" else nil
	end
	local urgent: Oven? = nil
	for _, oven in room.ovens do
		local rank = URGENCY[oven.state]
		if rank and (urgent == nil or rank < URGENCY[urgent.state]) then
			urgent = oven
		end
	end
	if urgent then
		return string.format(OVEN_LINE[urgent.state], tag(urgent.ticket))
	end
	if room.cutting[1] then
		return string.format("Cut and serve %s.", tag(room.cutting[1]))
	end
	if room.making[1] then
		return string.format("Make the pizza for %s.", tag(room.making[1]))
	end
	if room.ovens[1] then
		return string.format("%s is baking. Watch the oven.", tag(room.ovens[1].ticket))
	end
	if room.arriving then
		return "Next customer on the way."
	end
	return "No one waiting."
end

return NextStep
