-- The cheese step's coach line and supply cue (CheeseCoach; Lawson 2026-12-22: the instruction
-- readable and saying to move while holding; running out easy to see). Plain logic only: what
-- the Make station is told to show. How it looks on screen is for Studio.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Client = game:GetService("StarterPlayer").StarterPlayerScripts.Client
local CheeseCoach = require(Client.CheeseCoach)
local Config = require(Shared.Config)
local MakeCheese = require(Shared.MakeCheese)
local PrepFood = require(Shared.PrepFood)

local failures = {}
local passed = 0
local function check(name: string, got: any, want: any)
	if got == want then
		passed += 1
	else
		table.insert(failures, string.format("%s: got %s, want %s", name, tostring(got), tostring(want)))
	end
end

local CAP = PrepFood.MAX_PINCHES
local function line(shakerOn: boolean, held: boolean, stillFor: number, count: number): string?
	return CheeseCoach.line({ shakerOn = shakerOn, held = held, stillFor = stillFor, count = count, room = CAP - count })
end

-- The words say to move while holding, and are short enough for a phone board (212 px mat).
check("the start line says to hold and move", CheeseCoach.START:find("Hold") ~= nil and CheeseCoach.START:find("move") ~= nil, true)
check("the still line says to keep moving", CheeseCoach.MOVE:find("moving") ~= nil, true)
check("the footer's line says to hold and move", CheeseCoach.FOOTER_START:find("Hold and move") ~= nil, true)
for _, words in { CheeseCoach.START, CheeseCoach.MOVE, CheeseCoach.EMPTY } do
	check("short line: " .. words, #words <= 26, true)
end
check("text size: the phone heading floor", CheeseCoach.textSize(true), 18)
check("text size: larger on wide screens", CheeseCoach.textSize(false) >= 24, true)

-- When it speaks.
check("no shaker in the hand: nothing on the board", line(false, false, 0, 0), nil)
check("shaker in the hand, no cheese yet: the start line", line(true, false, 0, 0), CheeseCoach.START)
check("pressed, cheese just fell: quiet", line(true, true, 0, 1), nil)
check("held still, just under the wait: quiet", line(true, true, Config.Cheese.stillAfter - 0.01, 1), nil)
check("held still past the wait: keep moving", line(true, true, Config.Cheese.stillAfter, 1), CheeseCoach.MOVE)
check("held still for long: keep moving", line(true, true, 8, 5), CheeseCoach.MOVE)
check("moving again (cheese fell): quiet", line(true, true, 0.02, 6), nil)
check("between pours with cheese on: quiet (the footer's advice has the floor)", line(true, false, 0, 6), nil)
check("held with the shaker empty: says so, not 'keep moving'", line(true, true, 5, CAP), CheeseCoach.EMPTY)
check("empty and not held: quiet (the footer names Next and Undo)", line(true, false, 0, CAP), nil)

-- With the real pour: press, hold still, move, hold still again.
do
	local pour = MakeCheese.pour()
	local count = #pour.press({ x = 0, y = 0 }, true, 0)
	check("real pour: quiet at the press", line(true, true, pour.stillFor(0.1), count), nil)
	check("real pour: keep moving after a still half second", line(true, true, pour.stillFor(0.5), count), CheeseCoach.MOVE)
	count += #pour.move({ x = 0.5, y = 0 }, true, 0.6)
	check("real pour: cheese fell on the move", count, 3)
	check("real pour: quiet again", line(true, true, pour.stillFor(0.62), count), nil)
	check("real pour: keep moving once it stops again", line(true, true, pour.stillFor(1.2), count), CheeseCoach.MOVE)
end

-- Falling strands and shake only while cheese falls.
check("flowing right after a pinch", CheeseCoach.flowing(true, 0.05, 10), true)
check("not flowing held still", CheeseCoach.flowing(true, 0.5, 10), false)
check("not flowing when empty", CheeseCoach.flowing(true, 0, 0), false)
check("not flowing when not held", CheeseCoach.flowing(false, 0, 10), false)

-- Supply: plenty, low from a quarter, empty; the bar's share is the true share.
check("full: Cheese left", CheeseCoach.supply(CAP, CAP).word, CheeseCoach.LEFT)
check("one above low: Cheese left", CheeseCoach.supply(Config.Cheese.lowAt + 1, CAP).state, "plenty")
check("at low: Running low", CheeseCoach.supply(Config.Cheese.lowAt, CAP).word, CheeseCoach.LOW)
check("one left: Running low", CheeseCoach.supply(1, CAP).state, "low")
check("none: Empty", CheeseCoach.supply(0, CAP).word, CheeseCoach.OUT)
check("low is a quarter of the shaker", Config.Cheese.lowAt, CAP / 4)
check("share is remaining / capacity", CheeseCoach.supply(12, CAP).share, 0.25)
check("share is clamped", CheeseCoach.supply(-3, CAP).share * 10 + CheeseCoach.supply(99, CAP).share, 1)
-- A well-covered pizza (the target, 24 pinches) is never "low": the warning is for overuse.
check("the target amount leaves the shaker above low", CheeseCoach.supply(CAP - PrepFood.TARGET_PINCHES, CAP).state, "plenty")

local summary = string.format("cheese coach checks: %d passed, %d failed", passed, #failures)
if #failures > 0 then
	error(summary .. "\n" .. table.concat(failures, "\n"))
end
return summary
