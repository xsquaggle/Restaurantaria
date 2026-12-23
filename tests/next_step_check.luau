-- The Order strip's line when nobody is left to take an order from (version 49 review, PROG-05)
-- and the question an unfinished pizza asks before it is served (CUT-01). Pure modules only: run
-- it with tests/offline/run.py or inside Studio.

local Client = game:GetService("StarterPlayer").StarterPlayerScripts.Client
local NextStep = require(Client.NextStep)
local ServeGate = require(Client.ServeGate)

local failures = {}
local passed = 0
local function check(name: string, got: any, want: any)
	if got == want then
		passed += 1
	else
		table.insert(failures, string.format("%s: got %s, want %s", name, tostring(got), tostring(want)))
	end
end

local function room(over: any): any
	local r = { waiting = 0, full = false, arriving = false, ovens = {}, cutting = {}, making = {} }
	for k, v in over do
		r[k] = v
	end
	return r
end

-- Someone to take an order from: Take order speaks for itself.
check("one waiting", NextStep.line(room({ waiting = 1 })), nil)
check("three waiting", NextStep.line(room({ waiting = 3, making = { 1 } })), nil)
check("waiting, rail full", NextStep.line(room({ waiting = 1, full = true })), "Rail full: serve a pizza to free a ticket")
-- Nobody at the counter and nothing open.
check("empty room", NextStep.line(room({})), "No one waiting.")
check("next arrival", NextStep.line(room({ arriving = true })), "Next customer on the way.")
-- Three tickets taken (the recorded case): never "No one waiting".
check("three to make", NextStep.line(room({ making = { 1, 2, 3 } })), "Make the pizza for #01.")
check("one to make, more due", NextStep.line(room({ making = { 3 }, arriving = true })), "Make the pizza for #03.")
check("cut before make", NextStep.line(room({ making = { 3 }, cutting = { 2 } })), "Cut and serve #02.")
check("baking only", NextStep.line(room({ ovens = { { ticket = 1, state = "cooking" } } })), "#01 is baking. Watch the oven.")
check("make before watching", NextStep.line(room({ ovens = { { ticket = 1, state = "cooking" } }, making = { 2 } })), "Make the pizza for #02.")
-- An oven that needs emptying comes first.
check("ready oven first", NextStep.line(room({ ovens = { { ticket = 1, state = "ready" } }, making = { 2 }, cutting = { 3 } })), "#01 is ready. Take it out of the oven.")
check("overdone before ready", NextStep.line(room({ ovens = { { ticket = 1, state = "ready" }, { ticket = 2, state = "overdone" } } })), "#02 is overdone. Take it out now.")
check("about to burn before overdone", NextStep.line(room({ ovens = { { ticket = 1, state = "overdone" }, { ticket = 2, state = "burning" } } })), "#02 is about to burn! Take it out now.")
check("ready before burnt", NextStep.line(room({ ovens = { { ticket = 1, state = "burnt" }, { ticket = 2, state = "ready" } } })), "#02 is ready. Take it out of the oven.")
check("burnt alone", NextStep.line(room({ ovens = { { ticket = 4, state = "burnt" } }, arriving = true })), "#04 has burnt. Take it out of the oven.")
check("cooking beside ready", NextStep.line(room({ ovens = { { ticket = 1, state = "cooking" }, { ticket = 2, state = "ready" } } })), "#02 is ready. Take it out of the oven.")

-- CUT-01: fewer cuts than ordered asks; the question is about one pizza at one count.
check("0 of 2 asks", ServeGate.unfinished(0, 2), true)
check("1 of 2 asks", ServeGate.unfinished(1, 2), true)
check("2 of 2 serves", ServeGate.unfinished(2, 2), false)
check("3 of 2 serves", ServeGate.unfinished(3, 2), false)
check("0 of 4 asks", ServeGate.unfinished(0, 4), true)
local ask = { pizza = 81, ticket = 80, cuts = 1, needed = 2 }
check("stands", ServeGate.stands(ask, 81, 1), true)
check("another pizza ends it", ServeGate.stands(ask, 83, 1), false)
check("a cut ends it", ServeGate.stands(ask, 81, 2), false)
check("an undo ends it", ServeGate.stands(ask, 81, 0), false)
check("nothing on the board ends it", ServeGate.stands(ask, nil, 0), false)
check("no question", ServeGate.stands(nil, 81, 1), false)

local summary = string.format("next step and serve question checks: %d passed, %d failed", passed, #failures)
if #failures > 0 then
	error(summary .. "\n" .. table.concat(failures, "\n"))
end
print("  " .. summary)
