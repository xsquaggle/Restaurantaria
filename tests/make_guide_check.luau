-- What Make says while flouring and placing the dough (MakeGuide; Astra's QA round 2, MAKE-01,
-- relayed by Lawson 2026-12-03): "Keep pouring" only while flour is landing and gone within
-- 100 ms of it stopping; "Pick up the scoop" at rest while more is needed, then "Place the
-- dough"; "Move over the board" with the scoop held off the board; "Flour the board first."
-- when the dough is pressed too early, with two pulses of the scoop, reused on a second press
-- and cleared by picking the scoop up. The meter and the footer read one line, so they agree
-- in every state. Guidance only: the grade and what the server accepts are checked unchanged.

local Shared = game:GetService("ReplicatedStorage").Shared
local Client = game:GetService("StarterPlayer").StarterPlayerScripts.Client
local Config = require(Shared.Config)
local MakeDough = require(Shared.MakeDough)
local MakeGuide = require(Client.MakeGuide)

local failures = {}
local passed = 0
local function check(name: string, got: any, want: any)
	if got == want then
		passed += 1
	else
		table.insert(failures, string.format("%s: got %s, want %s", name, tostring(got), tostring(want)))
	end
end

-- Her words, byte-exact.
check("words: early", MakeGuide.EARLY, "Flour the board first.")
check("words: pouring", MakeGuide.POUR, "Keep pouring")
check("words: at rest, more needed", MakeGuide.SCOOP, "Pick up the scoop")
check("words: at rest, enough", MakeGuide.DOUGH, "Place the dough")
check("words: held off the board", MakeGuide.OVER_BOARD, "Move over the board")

local ideal, plenty, full = Config.Make.flourIdeal, Config.Make.flourPlenty, Config.Make.flourMaxStamps
local function at(count: number, held: boolean, over: boolean, landedAgo: number?, early: boolean?)
	return MakeGuide.flour({ count = count, held = held, overBoard = over, landedAt = if landedAgo then 100 - landedAgo else nil, now = 100, early = early })
end

-- At rest (the scoop in its crock).
for count = 0, full do
	local l = at(count, false, false, nil)
	local name = "rest at " .. count
	check(name .. ": never Keep pouring", l.text ~= MakeGuide.POUR, true)
	check(name .. ": not landing", l.landing, false)
	if count < ideal then
		check(name .. ": pick up the scoop", l.text, "Pick up the scoop")
		check(name .. ": points at the scoop", l.target, "scoop")
	else
		check(name .. ": place the dough", l.text, "Place the dough")
		check(name .. ": points at the dough", l.target, "tub")
	end
	check(name .. ": warns only past the clump line", l.warn, count > plenty)
	-- A stamp that landed during an earlier hold says nothing once the scoop is down.
	check(name .. ": a stale landing changes nothing", at(count, false, true, 0).text, l.text)
end

-- Held, off the board: how to resume, whatever is on the board.
for _, count in { 0, 1, ideal - 1, ideal, plenty, plenty + 1, full } do
	local l = at(count, true, false, 0)
	check("held off board at " .. count, l.text, "Move over the board")
	check("held off board at " .. count .. ": not landing", l.landing, false)
	check("held off board at " .. count .. ": no pointer target", l.target, nil)
end

-- Held over the board.
for count = 0, full do
	local name = "held over board at " .. count
	local landing = at(count, true, true, 0)
	local still = at(count, true, true, 1)
	local never = at(count, true, true, nil)
	if count < ideal then
		check(name .. ": landing says Keep pouring", landing.text, "Keep pouring")
		check(name .. ": landing flag", landing.landing, true)
		check(name .. ": nothing landing, no Keep pouring", still.text ~= "Keep pouring", true)
		check(name .. ": nothing landed yet, no Keep pouring", never.text ~= "Keep pouring", true)
		check(name .. ": held still", still.state, "slide")
	else
		local words = MakeDough.flourGauge(count).text
		check(name .. ": stop words while landing", landing.text, words)
		check(name .. ": stop words held still", still.text, words)
		check(name .. ": never Keep pouring", landing.text ~= "Keep pouring", true)
	end
	check(name .. ": warn past the clump line", landing.warn, count > plenty)
end

-- "Keep pouring" is gone within 100 ms of the last stamp: at 30 frames a second the next two
-- frames are 33 and 67 ms on, and the second must already have dropped it.
check("landing hold under 100 ms less one 30 fps frame", MakeGuide.LANDING_HOLD <= 0.1 - 1 / 30, true)
check("still pouring 50 ms after a stamp", at(10, true, true, 0.05).text, "Keep pouring")
check("gone 67 ms after the last stamp", at(10, true, true, 0.067).text ~= "Keep pouring", true)
check("gone 100 ms after the last stamp", at(10, true, true, 0.1).text ~= "Keep pouring", true)
-- Release, cancel and leaving the station all put the scoop down: the rest line at once.
check("release mid-pour: rest line at once", at(10, false, false, 0).text, "Pick up the scoop")
check("release at the bracket: place the dough at once", at(ideal, false, false, 0).text, "Place the dough")

-- The short words for a narrow gauge card never change the meaning.
check("short: stop", at(ideal, true, true, 0).short, "Just right!")
check("short: too much", at(plenty + 1, true, true, 0).short, "Too much!")
check("short: pour unchanged", at(1, true, true, 0).short, "Keep pouring")
check("short: early cue on a narrow card", at(0, false, false, nil, true).short, "Flour first")
check("short: the footer keeps the full words", at(0, false, false, nil, true).text, "Flour the board first.")

-- The early-dough cue.
do
	check("early: words on an empty board", at(0, false, false, nil, true).text, "Flour the board first.")
	check("early: points at the scoop", at(0, false, false, nil, true).target, "scoop")
	check("early: gone once the scoop is in the hand", at(0, true, false, nil, true).text, "Move over the board")
	check("early: not on a floured board", at(1, false, false, nil, true).text, "Pick up the scoop")
	local cfg = MakeGuide.CUE
	check("two pulses", cfg.pulses, 2)
	local cue = MakeGuide.cue()
	check("idle: not showing", cue:showing(0), false)
	check("idle: scoop at rest", cue:scale(0, false), 1)
	cue:start(10)
	check("showing at once", cue:showing(10), true)
	-- Two swells, each up to the peak and back to rest, then still.
	local peaks, rising, last = 0, false, 1
	for i = 0, 200 do
		local t = 10 + i * (cfg.pulses * cfg.pulse) / 200
		local s = cue:scale(t, false)
		check("pulse within range at " .. i, s >= 1 and s <= cfg.peak + 1e-9, true)
		if s > last then
			rising = true
		elseif s < last and rising then
			peaks += 1
			rising = false
		end
		last = s
	end
	check("the scoop swells exactly twice", peaks, 2)
	check("at rest after the pulses", cue:scale(10 + cfg.pulses * cfg.pulse + 0.01, false), 1)
	check("words outlast the pulses", cfg.hold > cfg.pulses * cfg.pulse, true)
	check("reduced motion: no swell", cue:scale(10 + cfg.pulse / 2, true), 1)
	check("reduced motion: the words still show", cue:showing(10 + cfg.pulse / 2), true)
	-- Pressing again starts the same cue over (one cue, never two).
	cue:start(11)
	check("second press restarts the pulses", cue:scale(11 + cfg.pulse / 2, false) > 1.1, true)
	check("second press restarts the hold", cue:showing(11 + cfg.hold - 0.01), true)
	check("ends by itself", cue:showing(11 + cfg.hold + 0.001), false)
	check("stays ended", cue:showing(11 + cfg.hold + 5), false)
	-- Picking up the scoop clears it at once.
	cue:start(20)
	cue:clear()
	check("cleared by the scoop: not showing", cue:showing(20.01), false)
	check("cleared by the scoop: scoop at rest", cue:scale(20.01, false), 1)
end

-- Guidance only: placing the dough is allowed exactly as before (any flour at all), whatever
-- the line says, and the gauge's bands are the ones flour_gauge_check pins.
do
	local make = MakeDough.new()
	check("no flour: phase flour", MakeDough.phase(make), "flour")
	table.insert(make.flour, { { x = 0, y = 0 } })
	check("one stamp: the dough may be placed", MakeDough.phase(make), "dough")
	check("one stamp: the line still asks for the scoop", at(1, false, false, nil).text, "Pick up the scoop")
	check("bands unchanged: ideal", ideal, 36)
	check("bands unchanged: plenty", plenty, 64)
end

-- One instruction in one place (v49 audit, MAKE-01: "Flour the board first." in the cue's chip
-- and the footer at once; "Pick up the scoop" in the gauge card and the footer). For every
-- line, on a phone (bare meter, no words) and a wide screen (a gauge card with a line), the
-- words show in exactly one of the footer and the gauge, never both; the early cue's chip has
-- none of its own (Make draws only the arrow and the pulse).
do
	local cases = {}
	for count = 0, full do
		for _, held in { false, true } do
			for _, over in { false, true } do
				for _, ago in { 0, 0.05, 1, false } do
					for _, early in { false, true } do
						table.insert(cases, { count, held, over, if ago == false then nil else ago, early })
					end
				end
			end
		end
	end
	for _, cs in cases do
		local l = at(cs[1], cs[2], cs[3], cs[4], cs[5])
		for _, wide in { false, true } do
			for _, narrow in { false, true } do
				local ch = MakeGuide.channels(l, wide, narrow)
				local name = string.format("channels %s count %d held %s over %s %s", l.state, cs[1], tostring(cs[2]), tostring(cs[3]), if wide then "wide" else "phone")
				local inFooter = ch.footer ~= nil and ch.footer ~= ""
				local inGauge = ch.gauge ~= ""
				check(name .. ": said exactly once", (if inFooter then 1 else 0) + (if inGauge then 1 else 0), 1)
				if not wide then
					check(name .. ": the phone's bare meter has no words", ch.gauge, "")
					check(name .. ": the footer has the full line", ch.footer, l.text)
				elseif l.state == "pour" or l.state == "stop" then
					check(name .. ": the gauge card has the pour words", ch.gauge, if narrow then l.short else l.text)
					check(name .. ": the footer quiet while the card speaks", ch.footer, nil)
				else
					check(name .. ": at rest the gauge is quantity alone", ch.gauge, "")
					check(name .. ": the footer has the instruction", ch.footer, l.text)
				end
				-- "Keep pouring" (in either place) only while flour is landing.
				if ch.footer == MakeGuide.POUR or ch.gauge == MakeGuide.POUR then
					check(name .. ": Keep pouring only while landing", l.landing and cs[2] and cs[3], true)
				end
			end
		end
	end
	-- The early dough: one hint, in the footer, on a phone and a wide screen alike.
	for _, wide in { false, true } do
		local ch = MakeGuide.channels(at(0, false, false, nil, true), wide)
		check("early dough once" .. (if wide then " (wide)" else " (phone)"), ch.footer, "Flour the board first.")
		check("early dough not in the gauge" .. (if wide then " (wide)" else " (phone)"), ch.gauge, "")
	end
	-- The dough on the board: no flour line anywhere.
	local none = MakeGuide.channels(nil, true)
	check("no line: footer free for the step's own", none.footer, nil)
	check("no line: gauge empty", none.gauge, "")
end

local summary = string.format("make guide checks: %d passed, %d failed", passed, #failures)
if #failures > 0 then
	error(summary .. "\n" .. table.concat(failures, "\n"))
end
return summary
