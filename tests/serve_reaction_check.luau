-- Checks for the served customer's reaction (ServeReaction, Lawson 2026-12-02: "The customer
-- should have a reaction on their face, with the dialogue that pops up over their head with
-- their reaction (in this case, being too much cheese)"): the line names the problem the
-- receipt leads with, never one the grading did not record and never one at 90 or above; the
-- mood follows the line (a complaint is never pleased; grumpy only after a long wait); the
-- personal pools; the beats against the receipt; the gestures return to rest; the bubble's
-- place. Run offline with tests/offline/run.py or from the Studio command bar after a sync.
-- Words and timings are proposals for Lawson; the look is for him to judge in play.

local Client = game:GetService("StarterPlayer").StarterPlayerScripts.Client
local ServeReaction = require(Client.ServeReaction)
local ResultLines = require(Client.ResultLines)
local ServeSequence = require(Client.ServeSequence)

local failures = {}
local passed = 0
local function check(name: string, got: any, want: any)
	if got == want then
		passed += 1
	else
		table.insert(failures, string.format("%s: got %s, want %s", name, tostring(got), tostring(want)))
	end
end
local function near(name: string, got: number, want: number, tol: number?)
	check(name .. string.format(" (%.4f vs %.4f)", got, want), math.abs(got - want) <= (tol or 1e-6), true)
end

local function part(score: number, notes: { string }?): any
	return { score = score, notes = notes or {} }
end
-- A served result (the server's shape): split join, Make/Bake/Cut with notes, the wait.
local function result(overall: number, over: { [string]: any }?): any
	local r = { join = "split", overall = overall, tip = 3, wait = part(80), make = part(overall), bake = part(100), cut = part(100) }
	for k, v in over or {} do
		r[k] = v
	end
	return r
end
local function react(r: any, cast: number?, seed: number?, cheeseSay: string?): ServeReaction.Reaction
	return ServeReaction.pick(r, ResultLines.model(r, "Test", cheeseSay), cast, seed or 1)
end
local function oneOf(line: string, lines: { string }): boolean
	return table.find(lines, line) ~= nil
end

------------------------------------------------------------------------------------------
-- Bands (dialogue plan rev 4).

for _, case in { { 100, "excellent" }, { 90, "excellent" }, { 89, "good" }, { 70, "good" }, { 69, "okay" }, { 50, "okay" }, { 49, "poor" }, { 0, "poor" } } do
	check(string.format("band at %d", case[1]), ServeReaction.band(case[1]), case[2])
end

------------------------------------------------------------------------------------------
-- Lawson's example: Marta, too much cheese.

local cheeseLines = (ServeReaction.problem("Too much cheese") :: ServeReaction.Problem).lines
local marta = result(42, { make = part(40, { "Too much cheese" }) })
local m = react(marta, 1)
check("too much cheese: Marta names it", oneOf(m.line, cheeseLines), true)
check("too much cheese: the receipt leads with the same note", ResultLines.model(marta, "Marta").notes[1], "Too much cheese")
check("too much cheese: the problem is cheese", m.problem, "cheese")
check("too much cheese at 42: let down", m.mood, "letDown")
check("let down: the shake", m.gesture, "shake")
check("let down: the impatient face", m.face, "ui_patience_impatient")
check("no cheer below 90", m.cheer, false)
-- Two customers with the same problem need not say the same words; one customer always does.
check("seed varies the words", react(marta, 1, 1).line ~= react(marta, 1, 2).line, true)
check("same seed, same words", react(marta, 1, 7).line, react(marta, 1, 7).line)
-- Waited too long as well: grumpy.
local waited = result(42, { make = part(40, { "Too much cheese" }), wait = part(20, { "Waited longer than they liked" }) })
local g = react(waited, 1)
check("let down after a long wait: grumpy", g.mood, "grumpy")
check("grumpy face", g.face, "ui_patience_grumpy")
check("grumpy still names the food first", g.problem, "cheese")
-- A complaint at a good grade: neutral, the tilt.
local mild = react(result(78, { make = part(70, { "Too much cheese" }), wait = part(20, { "Waited longer than they liked" }) }), 2)
check("complaint at 78: neutral", mild.mood, "neutral")
check("neutral: the tilt", mild.gesture, "tilt")
check("neutral is never grumpy, even after a wait", mild.mood ~= "grumpy", true)

------------------------------------------------------------------------------------------
-- No complaint: the speaker's own band line, else a shared one.

local top = react(result(96), 1)
check("excellent Marta: her own line", top.line, ServeReaction.POOLS[1].excellent)
check("excellent: pleased", top.mood, "pleased")
check("excellent: the nod", top.gesture, "nod")
check("excellent: the cheer (hop)", top.cheer, true)
check("excellent: happy face", top.face, "ui_patience_happy")
check("excellent: no problem named", top.problem, nil)
-- At 90 or above nothing is complained about, even with notes on the receipt.
local notedTop = react(result(92, { bake = part(88, { "Baked 3s past regular" }) }), 2)
check("92 with a bake note: no complaint", notedTop.problem, nil)
check("92 with a bake note: Bo's own excellent line", notedTop.line, ServeReaction.POOLS[2].excellent)
-- Ines's excellent line needs a bake of 90 or more.
check("Ines excellent, bake 100: her line", react(result(95, { bake = part(100) }), 3).line, ServeReaction.POOLS[3].excellent)
check("Ines excellent, bake 85: a shared line", oneOf(react(result(95, { bake = part(85) }), 3).line, ServeReaction.SHARED.excellent), true)
check("good, no notes: pleased", react(result(80), 2).mood, "pleased")
check("good Bo: his own line", react(result(80), 2).line, ServeReaction.POOLS[2].good)
check("okay, no notes: neutral", react(result(60), 1).mood, "neutral")
check("poor, no notes: let down", react(result(30), 3).mood, "letDown")
check("poor Ines: her own line", react(result(30), 3).line, ServeReaction.POOLS[3].poor)
check("no pool: a shared line", oneOf(react(result(80), nil).line, ServeReaction.SHARED.good), true)
check("unknown pool: a shared line", oneOf(react(result(80), 9).line, ServeReaction.SHARED.good), true)

------------------------------------------------------------------------------------------
-- Problems: the pool's own burnt line; the receipt's notes in order; preparation advice is
-- passed over.

local burnt = result(30, { bake = part(0, { "Burnt" }) })
check("burnt Marta: her burnt line", react(burnt, 1).line, ServeReaction.POOLS[1].burnt)
check("burnt Ines: her burnt line", react(burnt, 3).line, ServeReaction.POOLS[3].burnt)
check("burnt Bo (no line of his own): a shared burnt line", oneOf(react(burnt, 2).line, (ServeReaction.problem("Burnt") :: ServeReaction.Problem).lines), true)
check("burnt: problem burnt", react(burnt, 2).problem, "burnt")
-- A held grade names the problem the hold came from (ResultLines splits the hold off).
local held = result(72, { make = part(85, { "Cheese bunched or missing: grade held to 72" }) })
check("held, visible miss: the bare-spot line", react(held, 2, 1, "Spread cheese over the bare spots").line, "The cheese missed a few spots.")
check("held at 72: neutral", react(held, 2, 1, "Spread cheese over the bare spots").mood, "neutral")
-- A pizza that looks fully covered (the even-preparation advice): nothing about cheese.
local looksEven = react(held, 2, 1, "Next time, spread the raw cheese more evenly")
check("covered-looking pizza: no cheese complaint", looksEven.problem, nil)
check("covered-looking pizza at 72: Bo's good line", looksEven.line, ServeReaction.POOLS[2].good)
-- MOT-01: the customer names only what the receipt shows. The hold set the grade, so the card
-- leads with the cheese advice; a later bake note is not named in its place.
local evenThenBake = react(result(72, { make = part(85, { "Cheese bunched or missing: grade held to 72" }), bake = part(80, { "Baked 5s past regular" }) }), 2, 1, "Next time, spread the raw cheese more evenly")
check("advice leads: no other station named", evenThenBake.problem, nil)
check("advice leads: Bo's good line", evenThenBake.line, ServeReaction.POOLS[2].good)
-- Without a hold the costlier station leads both: Bake (loss 30 x 0.3) over Make (15 x 0.5).
local bakeFirst = result(80, { make = part(85, { "Cheese patchy, with bare parts" }), bake = part(70, { "Baked 5s short of well" }) })
check("bake leads: the receipt's advice", ResultLines.model(bakeFirst, "Bo", "Spread cheese over the bare spots").notes[1], "Wait for Well done before taking it out.")
check("bake leads: the customer says underdone", react(bakeFirst, 2, 1, "Spread cheese over the bare spots").line, "A little underdone for me.")
check("flour advice is passed over", react(result(60, { make = part(60, { "Flour the whole board first" }) }), 1).problem, nil)
-- Several notes: the receipt's first that can be named.
local several = result(55, { make = part(60, { "Too much sauce" }), cut = part(50, { "2 cuts missed the centre" }) })
check("several notes: the receipt's first", react(several, 2).problem, "sauce")
check("several notes: that line", react(several, 2).line, "That's a lot of sauce!")
-- Numbers in notes.
check("too few cuts", react(result(40, { cut = part(30, { "Made 2 cuts, the order needed 4" }) }), 2).line, "I asked for more slices than this!")
check("too many cuts", react(result(60, { cut = part(60, { "Made 6 cuts, the order needed 4" }) }), 2).line, "That's a lot of slices!")
check("one cut, needed two", react(result(40, { cut = part(30, { "Made 1 cut, the order needed 2" }) }), 2).line, "I asked for more slices than this!")
check("short of the bake", react(result(60, { bake = part(60, { "Baked 6s short of regular" }) }), 2).line, "A little underdone for me.")
check("missing toppings, named", react(result(40, { make = part(40, { "Needed 8 pepperoni on the whole pizza, placed 1" }) }), 2).line, "Hey, where are my toppings?")
check("wrong topping", react(result(60, { make = part(60, { "1 topping was not on the order" }) }), 2).line, "I didn't order that topping!")
check("not cut", react(result(40, { cut = part(0, { "The pizza wasn't cut" }) }), 2).line, "Um, it isn't cut!")
check("only the wait: the wait line", react(result(60, { wait = part(10, { "Waited longer than they liked" }) }), 2).line, "Finally! That took a while.")

-- Every problem: named below 90, never pleased, never named at 90.
local samples = {
	"Burnt", "Still raw", "Undercooked", "Nearly burnt", "Baked 4s short of light", "Baked 4s past well",
	"Too much cheese", "No cheese", "Not enough cheese", "Cheese patchy, with bare parts", "Cheese on the crust", "Cheese fell off the dough",
	"Too much sauce", "No sauce", "Not enough sauce", "Bare spots in the sauce", "Sauce on the crust", "Sauce spilled off the dough",
	"Dough too small", "Dough too big and thin", "Dough uneven", "Toppings missing", "Needed 3 basil on the left half, placed 0",
	"2 toppings were not on the order", "3 pepperoni landed outside the whole pizza", "Pepperoni were bunched instead of spread evenly",
	"The pizza wasn't cut", "Made 2 cuts, the order needed 4", "Made 5 cuts, the order needed 4", "Slices were uneven sizes",
	"2 cuts stopped short of the crust", "1 cut missed the centre", "3 cuts wobbled off a straight line", "Waited longer than they liked",
	"Wait for Well done before taking it out.", "Take it out sooner, at Regular bake.", "Burnt. Take it out at the ticket's bake.",
}
local named, neverPleased, quietTop = 0, true, true
for _, note in samples do
	local p = ServeReaction.problem(note)
	if p then
		named += 1
	end
	for _, grade in { 10, 49, 50, 69, 70, 89 } do
		local r = react(result(grade, { make = part(grade, { note }) }), 1)
		if r.mood == "pleased" or r.problem == nil then
			neverPleased = false
		end
	end
	if react(result(90, { make = part(90, { note }) }), 1).problem ~= nil then
		quietTop = false
	end
end
check("every recorded problem has words", named, #samples)
check("a complaint is never pleased", neverPleased, true)
check("never a complaint at 90", quietTop, true)
check("an unknown note is not named", ServeReaction.problem("Something else entirely"), nil)

-- Every line fits the bubble (two lines at the phone's width) and every mood has a face.
local longest, count = 0, 0
local function measure(line: any)
	if type(line) == "string" then
		count += 1
		longest = math.max(longest, #line)
	end
end
for _, pool in ServeReaction.POOLS do
	for _, line in pool do
		measure(line)
	end
end
for _, lines in ServeReaction.SHARED do
	for _, line in lines do
		measure(line)
	end
end
for _, p in ServeReaction.PROBLEMS do
	for _, line in p.lines do
		measure(line)
	end
end
check("every line at most 52 characters", longest <= 52, true)
check("lines counted", count > 50, true)
for _, mood in { "pleased", "neutral", "letDown", "grumpy" } do
	check("face for " .. mood, ServeReaction.FACE[mood] ~= nil, true)
	check("gesture for " .. mood, ServeReaction.GESTURE[mood] ~= nil, true)
end

------------------------------------------------------------------------------------------
-- Beats: the bubble before the receipt, or read first where the receipt would cover it.

local T = ServeReaction.T
local open = ServeReaction.timeline(false, true, false)
near("clear: the receipt follows shortly", open.receiptLead, T.receiptAfter)
check("clear: the bubble is up before the receipt comes", open.bubbleAt + open.bubbleIn <= open.receiptLead, true)
check("clear: the bubble shows in full at least 2 s", open.bubbleEnd - (open.bubbleAt + open.bubbleIn) >= 2, true)
near("clear: the customer leaves as the bubble goes", open.leaveAt, open.bubbleGone)
check("excellent: hops at the gesture", open.hopAt, open.gestureAt)
check("not excellent: no hop", ServeReaction.timeline(false, false, false).hopAt, nil)
local covered = ServeReaction.timeline(true, false, false)
near("covered: the receipt waits to be read first", covered.receiptLead, T.readFirst)
near("covered: the bubble is gone as the receipt comes", covered.bubbleGone, covered.receiptLead)
check("covered: the bubble shows in full at least 1.2 s", covered.bubbleEnd - (covered.bubbleAt + covered.bubbleIn) >= 1.2, true)
-- With the receipt's own beats (ServeSequence), the whole serve is over by 4.6 s at most.
local seq = ServeSequence.timeline(5, 4, false, covered.receiptLead)
check("covered: the receipt has gone by 4.6 s", seq.gone <= 4.6, true)
local seqOpen = ServeSequence.timeline(5, 4, false, open.receiptLead)
check("clear: the receipt has gone by 3.2 s", seqOpen.gone <= 3.2, true)
local still = ServeReaction.timeline(false, true, true)
check("reduced: the bubble at once", still.bubbleAt == 0 and still.bubbleIn == 0, true)
check("reduced: no gesture, no hop", still.gestureAt == nil and still.hopAt == nil, true)
check("reduced: holds as long", still.bubbleEnd - still.bubbleAt >= 2, true)
check("reduced, covered: the same read-first lead", ServeReaction.timeline(true, false, true).receiptLead, T.readFirst)

-- Gestures start and end at rest; the nod dips the face down; the shake goes both ways.
local rests = true
for _, kind in { "nod", "tilt", "shake" } do
	for _, p in { 0, 1 } do
		local x, y, z = ServeReaction.gesture(kind, p)
		if math.abs(x) + math.abs(y) + math.abs(z) > 1e-6 then
			rests = false
		end
	end
end
check("gestures start and end at rest", rests, true)
local dip = select(1, ServeReaction.gesture("nod", 0.25))
check("the nod tips the face down", dip < 0, true)
local left, right = false, false
local biggest = 0
for i = 0, 100 do
	local _, y = ServeReaction.gesture("shake", i / 100)
	left = left or y < -0.05
	right = right or y > 0.05
	biggest = math.max(biggest, math.abs(y))
end
check("the shake turns both ways", left and right, true)
check("the shake stays within its angle", biggest <= math.rad(ServeReaction.GESTURE_DEGREES.shake) + 1e-9, true)
local _, _, lean = ServeReaction.gesture("tilt", 0.5)
near("the tilt holds its lean", lean, math.rad(ServeReaction.GESTURE_DEGREES.tilt))
check("the hop lands", ServeReaction.hop(0) == 0 and ServeReaction.hop(1) == 0 and ServeReaction.hop(0.5) == 1, true)

------------------------------------------------------------------------------------------
-- The bubble's place: over the head, inside the station, leaning away from the receipt.

local head = { x0 = 140, y0 = 90, x1 = 180, y1 = 130 }
local along, box, hidden = ServeReaction.place(head, 200, 70, 36, 667, 8, nil)
check("no receipt: centred over the head", along, 0.5)
near("centred: the tail's point over the head's middle", (box.x0 + box.x1) / 2, 160)
near("the bubble's foot sits the gap above the head", box.y1, 90 - 8)
check("no receipt: nothing covered", hidden, false)
-- The receipt over the right of the station (phone: x 314 to 650).
local receipt = { x0 = 314, y0 = 14, x1 = 650, y1 = 238 }
along, box, hidden = ServeReaction.place(head, 200, 70, 36, 667, 8, receipt)
check("left customer, phone receipt: still centred and clear", along == 0.5 and not hidden, true)
local midHead = { x0 = 250, y0 = 80, x1 = 290, y1 = 120 }
along, box, hidden = ServeReaction.place(midHead, 200, 70, 36, 667, 8, receipt)
check("a head near the receipt: the bubble leans left to clear it", along == 1 and not hidden and box.x1 <= 314, true)
local rightHead = { x0 = 480, y0 = 80, x1 = 520, y1 = 120 }
along, box, hidden = ServeReaction.place(rightHead, 200, 70, 36, 667, 8, receipt)
check("a head under the receipt: covered", hidden, true)
check("covered: centred all the same", along, 0.5)
-- Near the station's left edge: leans right to stay inside.
along, box = ServeReaction.place({ x0 = 20, y0 = 90, x1 = 60, y1 = 130 }, 200, 70, 36, 667, 8, nil)
check("near the left edge: leans right, inside", along == 0 and box.x0 >= 4, true)
-- Never above the station's top.
along, box = ServeReaction.place({ x0 = 140, y0 = 20, x1 = 180, y1 = 60 }, 200, 70, 36, 667, 8, nil)
check("a tall hat near the top: the bubble stays inside", box.y0 >= 4, true)

local report = string.format("serve reaction checks: %d passed, %d failed", passed, #failures)
if #failures > 0 then
	error(report .. "\n" .. table.concat(failures, "\n"))
end
return report
