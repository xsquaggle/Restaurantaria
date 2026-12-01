-- Cut leniency (Lawson 2026-12-01: "Let's also give a little bit of leniency/aim assist or
-- autocorrection on the pizza cuttings"; this reverses his 2026-10-29 "assist off"). Two gentle
-- parts, all proposals, both truthful (the groove shown is the path graded):
--  * the cutting assist (CutStroke.filter) on for every shift, at Astra's tested strength 0.10
--    (share of the wobble and near-centre miss corrected), with its centre pull reaching lines
--    within 0.20 (was 0.10) of the centre. It still never aims at an angle and switches itself
--    off for a deliberate bend or a backtrack. A stronger assist (0.15, 0.20) was tried and
--    dropped: it let a deliberate chevron gain and cost some single strokes up to 4 points.
--  * the grade's tolerances: a cut may pass 0.20 (was 0.16) dough units from the centre before
--    the centre ramp starts, and slice angles within 8 (was 5) degrees of even score full marks.
-- Prints before / after Cut grades for the same strokes. Nothing else in the order changes.

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local CutStroke = require(Shared.CutStroke)
local Scoring = require(Shared.Scoring)

local failures = {}
local passed = 0
local report = {}
local function check(name: string, got: any, want: any)
	if got == want then
		passed += 1
	else
		table.insert(failures, string.format("%s: got %s, want %s", name, tostring(got), tostring(want)))
	end
end

local cfg = Config.Cut
check("proposal: assist on", cfg.assist.on, true)
check("proposal: assist strength 0.10 (unchanged)", cfg.assist.strength, 0.10)
check("proposal: assist centre pull 0.20", cfg.assist.centre, 0.20)
check("proposal: centre tolerance 0.20", cfg.centreTolerance, 0.20)
check("proposal: even within 8 degrees", cfg.perfectDegrees, 8)
check("unchanged: zero at 30 degrees", cfg.zeroDegrees, 30)
check("unchanged: tremor 0.15", cfg.tremor, 0.15)

local AFTER = {
	on = cfg.assist.on,
	strength = cfg.assist.strength,
	centre = cfg.assist.centre,
	centreTolerance = cfg.centreTolerance,
	perfectDegrees = cfg.perfectDegrees,
}
local BEFORE = { on = false, strength = 0.10, centre = 0.10, centreTolerance = 0.16, perfectDegrees = 5 }
local function use(v: any)
	cfg.assist.on, cfg.assist.strength, cfg.assist.centre = v.on, v.strength, v.centre
	cfg.centreTolerance, cfg.perfectDegrees = v.centreTolerance, v.perfectDegrees
end

-- A drag across the round pizza at `deg`, `offset` cut units off the centre, with a sideways
-- wobble of `wobble` cut units (`waves` across the stroke), sampled every 0.07 as CutStroke does.
local function stroke(deg: number, offset: number, wobble: number, waves: number): { any }
	local a = math.rad(deg)
	local ux, uy = math.cos(a), math.sin(a)
	local nx, ny = -uy, ux
	local pts = {}
	local n = 32
	for i = 0, n - 1 do
		local t = -1.1 + 2.2 * i / (n - 1)
		local w = offset + wobble * math.sin(waves * math.pi * (i / (n - 1)))
		table.insert(pts, { x = CutStroke.quantize(t * ux + w * nx), y = CutStroke.quantize(t * uy + w * ny) })
	end
	return pts
end

local S = Scoring.ROUND
local function gradeOf(slices: number, strokes: { { any } }): number
	local cuts = {}
	for _, raw in strokes do
		local c = CutStroke.grade(raw, S, cfg.assist.on)
		if c then
			table.insert(cuts, c)
		end
	end
	return CutStroke.pizzaGrade(slices, cuts, S).score
end

local cases = {
	{ "4 slices, clean", 4, { stroke(0, 0, 0, 1), stroke(90, 0, 0, 1) } },
	{ "4 slices, second cut 7 degrees off", 4, { stroke(0, 0, 0, 1), stroke(97, 0, 0, 1) } },
	{ "4 slices, second cut 10 degrees off", 4, { stroke(0, 0, 0, 1), stroke(100, 0, 0, 1) } },
	{ "4 slices, second cut 15 degrees off", 4, { stroke(0, 0, 0, 1), stroke(105, 0, 0, 1) } },
	{ "4 slices, second cut 25 degrees off", 4, { stroke(0, 0, 0, 1), stroke(115, 0, 0, 1) } },
	{ "4 slices, one cut 0.18 off centre", 4, { stroke(0, 0.18, 0, 1), stroke(90, 0, 0, 1) } },
	{ "4 slices, one cut 0.22 off centre", 4, { stroke(0, 0.22, 0, 1), stroke(90, 0, 0, 1) } },
	{ "4 slices, one cut 0.30 off centre", 4, { stroke(0, 0.30, 0, 1), stroke(90, 0, 0, 1) } },
	{ "4 slices, both cuts 0.20 off centre", 4, { stroke(0, 0.2, 0, 1), stroke(90, 0.2, 0, 1) } },
	{ "4 slices, gentle wobble (0.03)", 4, { stroke(0, 0, 0.03, 3), stroke(90, 0, 0.03, 3) } },
	{ "4 slices, shaky (0.06)", 4, { stroke(0, 0, 0.06, 4), stroke(90, 0, 0.06, 4) } },
	{ "4 slices, bowed (0.10, one bend)", 4, { stroke(0, 0, 0.10, 1), stroke(90, 0, 0, 1) } },
	{ "6 slices, clean", 6, { stroke(0, 0, 0, 1), stroke(60, 0, 0, 1), stroke(120, 0, 0, 1) } },
	{ "6 slices, 7 degrees uneven", 6, { stroke(0, 0, 0, 1), stroke(67, 0, 0, 1), stroke(120, 0, 0, 1) } },
	{ "6 slices, 0.2 off centre and shaky", 6, { stroke(0, 0.2, 0.05, 3), stroke(60, 0, 0.05, 3), stroke(120, 0, 0.05, 3) } },
	{ "4 slices, only one cut", 4, { stroke(0, 0, 0, 1) } },
}

table.insert(report, "| Strokes | Cut before | Cut after | Order points (Cut is 20%) |")
table.insert(report, "|---|---|---|---|")
local saved = { on = cfg.assist.on, strength = cfg.assist.strength, centre = cfg.assist.centre, centreTolerance = cfg.centreTolerance, perfectDegrees = cfg.perfectDegrees }
for _, c in cases do
	use(BEFORE)
	local before = gradeOf(c[2], c[3])
	use(AFTER)
	local after = gradeOf(c[2], c[3])
	check(c[1] .. ": never lower", after >= before, true)
	table.insert(report, string.format("| %s | %d | %d | %+.1f |", c[1], before, after, 0.2 * (after - before)))
end
use(saved)
-- Leniency, not a free pass: a far-off or missing cut still costs.
use(AFTER)
check("0.30 off centre still costs", gradeOf(4, cases[8][3]) < 100, true)
check("25 degrees off still costs", gradeOf(4, cases[5][3]) < 100, true)
check("one cut of two still costs", gradeOf(4, cases[16][3]) < 100, true)
use(saved)

for _, l in report do
	print("  " .. l)
end
local summary = string.format("cut leniency checks: %d passed, %d failed", passed, #failures)
if #failures > 0 then
	error(summary .. "\n" .. table.concat(failures, "\n"))
end
return summary
