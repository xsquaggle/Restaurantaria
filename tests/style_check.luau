-- Checks for the house style tokens (STYLE.md): the four springs overshoot by what the
-- standard says and come to rest on 1, exits are quicker than arrivals, the touch and staging
-- numbers keep the standard's limits, and every lettering style is complete with an outline
-- darker than its face. Numbers only: whether it looks and feels right needs Lawson's eyes.

local Client = game:GetService("StarterPlayer").StarterPlayerScripts.Client
local MotionPlan = require(Client.MotionPlan)
local Theme = require(Client.Theme)

local failures = {}
local passed = 0
local function ok(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		table.insert(failures, name)
	end
end

local WANT = { pop = 0.25, settle = 0.16, unfold = 0.10, wobble = 0.30 }
for name, want in WANT do
	local preset = MotionPlan.SPRING[name]
	ok(name .. " exists", preset ~= nil)
	local over = MotionPlan.overshoot(preset)
	ok(name .. " overshoot near " .. want, math.abs(over - want) < 0.012)
	-- The highest point of the curve is the stated overshoot, and it is found in the first cycle.
	local peak = 0
	for i = 0, 2000 do
		peak = math.max(peak, MotionPlan.sprung(i / 1000, preset))
	end
	ok(name .. " peak matches", math.abs(peak - 1 - over) < 0.002)
	local rest = MotionPlan.springRest(preset)
	ok(name .. " rests inside 0.6 s", rest < 0.6)
	local steady = true
	for i = 0, 400 do
		if math.abs(MotionPlan.sprung(rest + i / 200, preset) - 1) > 0.021 then
			steady = false
		end
	end
	ok(name .. " stays within 2% after rest", steady)
	ok(name .. " starts on 0", MotionPlan.sprung(0, preset) == 0 and MotionPlan.sprung(-1, preset) == 0)
end

ok("easeIn ends", MotionPlan.easeIn(0) == 0 and MotionPlan.easeIn(1) == 1 and MotionPlan.easeIn(2) == 1)
ok("easeIn starts slow", MotionPlan.easeIn(0.5) < 0.5)
ok("ring starts on 1", math.abs(MotionPlan.ring(1e-9, 4, 10) - 1) < 1e-6 and MotionPlan.ring(0, 4, 10) == 0)
ok("ring dies", math.abs(MotionPlan.ring(1, 4, 10)) < 0.001)

local F = MotionPlan.FEEL
ok("exits are quicker than arrivals", F.exitShare < 1 and F.exitShare > 0.5)
ok("letters closer together than cards", F.letterGap < F.cardGap)
ok("press answers within 70 ms", F.pressIn <= 0.07)
ok("hover answers within 140 ms", F.hoverIn <= 0.14)
ok("press matches the button kit", F.pressIn == MotionPlan.T.pressIn and F.buttonPress == MotionPlan.T.pressScale)
ok("a card squeezes more than a button", F.cardPress < F.buttonPress)
ok("freeze range", F.freezeMin > 0 and F.freezeMin < F.freezeMax and F.freezeMax <= 0.055)
ok("shake range", F.shakeMin < F.shakeMax and F.shakeMax <= 12 and F.shakeDies <= 0.3)
ok("first tap budgets", F.firstTap <= 2.5 and F.firstTapRare <= 4 and F.firstTap < F.firstTapRare)
ok("a screen leaves quickly", F.screenLeave <= 0.25)
ok("idle rhythm", F.idleMin >= 2 and F.idleMax <= 3)

local function luma(c: Color3): number
	return 0.2126 * c.R + 0.7152 * c.G + 0.0722 * c.B
end
for _, name in { "word", "number", "name", "stamp" } do
	local st = Theme.Lettering[name]
	ok(name .. " lettering exists", st ~= nil)
	ok(name .. " face lighter than its outline", luma(st.top) > luma(st.outline) + 0.5 and luma(st.bottom) > luma(st.outline) + 0.3)
	ok(name .. " side darker than its face", luma(st.side) < luma(st.bottom))
	ok(name .. " weights are shares of size", st.stroke > 0.03 and st.stroke < 0.1 and st.depth > 0.05 and st.depth < 0.15)
end
ok("press tint is warm", Theme.Light.pressTint.R > Theme.Light.pressTint.B + 0.3)
ok("type floors", Theme.Type.primary == 16 and Theme.Type.secondary == 14 and Theme.Type.compactHeading == 18)

if #failures > 0 then
	error(string.format("style_check: %d passed, %d FAILED\n  %s", passed, #failures, table.concat(failures, "\n  ")))
end
return string.format("style checks: %d passed, 0 failed", passed)
