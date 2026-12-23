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

-- A slow hand is a moving hand (Lawson 2026-12-23, after playing it: "not polished"). The
-- strands, the shake and the "keep moving" line follow the hand's movement. When they followed
-- the pinches, a stroke slower than 1.25 of the pizza's radius a second (about 430 px a second
-- at 1080p) switched the strands and the shake off and on between every two pinches, and one
-- slower than 0.56 (about 190 px a second) was told to keep moving while it moved.
do
	local DT = 1 / 60
	-- A straight stroke at `speed` (radius per second) for `seconds`, then held still for
	-- `rest` s. Returns per-frame records by the rule in the game and by the old rule.
	local function stroke(speed: number, seconds: number, rest: number)
		local pour = MakeCheese.pour()
		local x0 = -0.8
		local count = #pour.press({ x = x0, y = 0 }, true, 0)
		local lastPinch = 0
		local out = { offFrames = 0, nagFrames = 0, oldOff = 0, oldToggles = 0, oldNag = 0, restOffAt = nil :: number?, restNagAt = nil :: number?, weakest = 1 }
		local flow, oldOn = 0, true
		local frames = math.floor(seconds / DT + 0.5)
		for i = 1, frames + math.floor(rest / DT + 0.5) do
			local now = i * DT
			local moving = i <= frames
			local x = x0 + speed * math.min(i, frames) * DT
			local placed = #pour.move({ x = x, y = 0 }, true, now)
			count += placed
			if placed > 0 then
				lastPinch = now
			end
			local on = CheeseCoach.flowing(true, pour.stillFor(now), CAP - count)
			local nag = line(true, true, pour.stillFor(now), count) == CheeseCoach.MOVE
			flow = CheeseCoach.ease(flow, if on then 1 else 0, DT, CheeseCoach.FLOW_EASE)
			if moving then
				if not on then
					out.offFrames += 1
				end
				if nag then
					out.nagFrames += 1
				end
				if now > 0.4 then
					out.weakest = math.min(out.weakest, flow)
				end
				-- The old rule: the time since the last pinch, 0.2 s linger.
				local was = now - lastPinch < 0.2
				if not was then
					out.oldOff += 1
				end
				if was ~= oldOn then
					out.oldToggles += 1
					oldOn = was
				end
				if now - lastPinch >= Config.Cheese.stillAfter then
					out.oldNag += 1
				end
			else
				local since = now - frames * DT
				if not on and not out.restOffAt then
					out.restOffAt = since
				end
				if nag and not out.restNagAt then
					out.restNagAt = since
				end
			end
		end
		return out
	end
	for _, speed in { 0.15, 0.3, 0.6, 1.0 } do
		local r = stroke(speed, 1.5, 0)
		check(string.format("stroke at %.2f radius/s: the strands never cut out", speed), r.offFrames, 0)
		check(string.format("stroke at %.2f radius/s: never told to keep moving", speed), r.nagFrames, 0)
		check(string.format("stroke at %.2f radius/s: the stream stays at full strength", speed), r.weakest > 0.99, true)
	end
	-- The fault these replace, shown by the old rule on the same strokes.
	local slow, careful = stroke(0.3, 1.5, 0), stroke(0.6, 1.5, 0)
	check("before: a careful stroke (0.6) cut the strands out again and again", careful.oldToggles >= 4, true)
	check("before: a slow stroke (0.3) was told to keep moving while it moved", slow.oldNag > 0, true)
	print(string.format("  careful stroke 0.6 radius/s, 1.5 s: old rule strands off %d of 90 frames in %d switches; now off 0", careful.oldOff, careful.oldToggles))
	print(string.format("  slow stroke 0.3 radius/s, 1.5 s: old rule said 'keep moving' on %d of 90 frames; now 0", slow.oldNag))
	-- Stopping: the strands die away after the linger, the line comes after the wait.
	local stop = stroke(0.6, 1.0, 1.0)
	check("stopped: the strands stop within the linger and one frame", stop.restOffAt ~= nil and stop.restOffAt >= CheeseCoach.FLOW_LINGER - DT and stop.restOffAt <= CheeseCoach.FLOW_LINGER + 4 * DT, true)
	check("stopped: 'keep moving' comes after the wait", stop.restNagAt ~= nil and stop.restNagAt >= Config.Cheese.stillAfter - DT and stop.restNagAt <= Config.Cheese.stillAfter + 4 * DT, true)
	check("the strands stop before the line speaks", CheeseCoach.FLOW_LINGER < Config.Cheese.stillAfter, true)
end

-- Easing: toward the target, never past it, the same over a span whatever the frame rate.
do
	local function run(fps: number, seconds: number, tau: number): number
		local v = 0
		for _ = 1, math.floor(seconds * fps + 0.5) do
			v = CheeseCoach.ease(v, 1, 1 / fps, tau)
		end
		return v
	end
	local a, b = run(30, 0.1, CheeseCoach.FLOW_EASE), run(120, 0.1, CheeseCoach.FLOW_EASE)
	check("ease: 30 and 120 frames a second agree", math.abs(a - b) < 0.01, true)
	check("ease: most of the way in 0.1 s", a > 0.7 and a < 1, true)
	check("ease: there within 0.5 s", run(60, 0.5, CheeseCoach.FLOW_EASE), 1)
	check("ease: never past the target", CheeseCoach.ease(0.2, 1, 5, 0.07), 1)
	check("ease: downward too", CheeseCoach.ease(1, 0, 1 / 60, 0.07) < 1, true)
	check("ease: no time, no change", CheeseCoach.ease(0.4, 1, 0, 0.07), 0.4)
	check("ease: the bar drains in about a third of a second", run(60, 0.36, CheeseCoach.SUPPLY_EASE) > 0.94, true)
	check("the line leaves quicker than it comes", CheeseCoach.COACH_LEAVE < 0.22, true)
end

-- Falling strands and shake only while cheese falls.
check("flowing while the hand moves", CheeseCoach.flowing(true, 0.05, 10), true)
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

-- The bowl's picture for the cheese left (AR-76): five levels, the low one exactly when the
-- word turns to "Running low"; a picture that is not uploaded falls back to the full bowl.
do
	local Assets = require(Shared.Assets)
	local function level(left: number): string
		return CheeseCoach.bowlLevel(left, CAP)
	end
	-- Astra's table (handoff of 23 Dec): 37-48 full, 25-36 "75", 13-24 "50", 1-12 low, 0 empty.
	check("bowl: full at 48", level(48), "full")
	check("bowl: full down to 37", level(37), "full")
	check("bowl: three quarters from 36", level(36), "75")
	check("bowl: three quarters down to 25", level(25), "75")
	check("bowl: half from 24", level(24), "50")
	check("bowl: half at the target amount used", level(CAP - PrepFood.TARGET_PINCHES), "50")
	check("bowl: half down to one above low", level(Config.Cheese.lowAt + 1), "50")
	check("bowl: low exactly at Running low", level(Config.Cheese.lowAt), "low")
	check("bowl: low at one left", level(1), "low")
	check("bowl: empty at none", level(0), "empty")
	-- The level never rises as cheese is used.
	local order = { full = 5, ["75"] = 4, ["50"] = 3, low = 2, empty = 1 }
	local falling = true
	for left = CAP - 1, 0, -1 do
		if order[level(left)] > order[level(left + 1)] then
			falling = false
		end
	end
	check("bowl: the level only goes down as cheese is used", falling, true)
	for left = 0, CAP do
		local s = CheeseCoach.supply(left, CAP)
		check("bowl low and the word low agree at " .. left, (level(left) == "low") == (s.state == "low"), true)
	end

	local all = function(_name: string): boolean
		return true
	end
	local none = function(_name: string): boolean
		return false
	end
	check("art: full upright is the existing bowl", CheeseCoach.bowlArt("full", false, all), "tool_cheese_bowl")
	check("art: full tilted is the existing tilted bowl", CheeseCoach.bowlArt("full", true, all), "tool_cheese_bowl_tilted")
	check("art: half upright", CheeseCoach.bowlArt("50", false, all), "tool_cheese_bowl_50")
	check("art: low tilted", CheeseCoach.bowlArt("low", true, all), "tool_cheese_bowl_tilted_low")
	check("art: empty tilted", CheeseCoach.bowlArt("empty", true, all), "tool_cheese_bowl_tilted_empty")
	check("art: a missing picture shows the full bowl", CheeseCoach.bowlArt("low", false, none), "tool_cheese_bowl")
	check("art: a missing tilted picture shows the tilted full bowl", CheeseCoach.bowlArt("empty", true, none), "tool_cheese_bowl_tilted")
	-- Every slot is declared in Assets (uploaded 23 Dec; an empty id would show the full bowl).
	for _, lv in CheeseCoach.BOWL_LEVELS do
		for _, tilted in { false, true } do
			local name = CheeseCoach.bowlArt(lv :: any, tilted, all)
			check("slot declared: " .. name, type((Assets :: any)[name]), "string")
			local shownAs = CheeseCoach.bowlArt(lv :: any, tilted, function(n: string): boolean
				return Assets.get(n) ~= nil
			end)
			-- Until the picture is uploaded the full bowl stands in; once it is, its own name.
			check("slot resolves: " .. name, shownAs == name or shownAs == (if tilted then "tool_cheese_bowl_tilted" else "tool_cheese_bowl"), true)
		end
	end
end

local summary = string.format("cheese coach checks: %d passed, %d failed", passed, #failures)
if #failures > 0 then
	error(summary .. "\n" .. table.concat(failures, "\n"))
end
return summary
