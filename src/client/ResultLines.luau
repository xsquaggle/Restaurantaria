--!strict
-- What a served order's result card says, from the server's result alone: the grade, its
-- parts as short rows, pay apart from the grade, and up to three notes with the food problem
-- first, each defect said once (Astra 2026-11-30: the card explained one cheese deduction
-- three times; one actionable line instead, the grade itself shows the hold). Kept apart from the card's layout (Main's showResult) so the wording can be checked
-- without a client. Nothing here grades: every number is the server's.
--
-- The first note is the one the receipt shows, and it names the decisive mistake (audit MOT-01,
-- v49: at Make 84, Bake 14, Cut 100 the card spoke of cheese while Bake cost 25.8 of the 34
-- points lost). ResultLines.lead picks it from the server's own scores and notes: a hold that
-- set the grade first, else the station whose score cost the grade most. Words only.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Recipes = require(Shared.Recipes)
local CutAdvice = require(script.Parent.CutAdvice)

local ResultLines = {}

ResultLines.MAX_NOTES = 3

-- The bake notes that name the food's state (Scoring's FOOD_WORDS); one of these always
-- stays on the card.
ResultLines.FOOD_STATES = { ["Still raw"] = true, Undercooked = true, ["Nearly burnt"] = true, Burnt = true }
local CRUST = "Sauce on the crust"

export type Part = { name: string, score: number }
export type Model = {
	title: string, -- "Bo · 100%"
	name: string, -- "Bo": the part a narrow card may shorten
	gradeText: string, -- "100%": always shown whole, no separator dot (it has its own label)
	grade: number,
	parts: { Part }, -- the grade's components, in order
	pay: string, -- coins, and Service when it moves the coins only (split join)
	payLines: { string }, -- the same as separate lines, for a narrow card
	notes: { string },
	-- A bonus in the grade ("Saved sauce +2"), shown apart from the notes; nil when none.
	bonus: string?,
	-- Service (the wait) when it moves the coins only (split join); nil when it is a grade part.
	service: number?,
	-- The coins the order paid (the server's), for the receipt's count.
	coins: number,
	-- What the customer left in the tip jar, inside `coins`; nil when nothing was.
	tip: number?,
	-- What the first note explains (ResultLines.lead): "held", "make", "bake", "cut" or
	-- "wait"; nil for a perfect pizza.
	lead: string?,
	-- Why the cut lost points, when it did (CutAdvice): shown beside the first note, or in its
	-- place when the cut is the decisive mistake (ResultLines.said).
	cut: string?,
	cutTag: string?, -- the costliest of them in two or three words, for the receipt's Cut row
}

-- A held grade's note reads "<problem>: grade held to N" (or "Make held to N"). Astra r14:
-- say the food problem first and the hold after it, never only a formula.
local function holdOf(note: string): (string, string?, string?)
	local problem, what, value = string.match(note, "^(.-): (%a+) held to (%d+)$")
	if not problem or problem == "" then
		return note, nil, nil
	end
	return problem, what, value
end
function ResultLines.splitHeld(note: string): (string, string?)
	local problem, what, value = holdOf(note)
	if not what then
		return note, nil
	end
	return problem, string.format("That held %s to %s", if what == "grade" then "the grade" else what, value)
end

-- The bake's lesson (MOT-01): its notes carry the ticket's doneness and which way the bake
-- missed it ("Baked 12s short of well"), so an early pull and a late one get opposite advice.
-- Burnt has no doneness in its note (it is one time for every order).
ResultLines.BAKE_EARLY = "Wait for %s before taking it out."
ResultLines.BAKE_LATE = "Take it out sooner, at %s."
ResultLines.BAKE_BURNT = "Burnt. Take it out at the ticket's bake."

-- "under", "over" or "burnt" and the ticket's doneness id, from one bake note; nil when the
-- note does not say.
function ResultLines.bakeTiming(note: string): (string?, string?)
	local id = string.match(note, "^Baked %d+s short of (%a+)$")
	if id then
		return "under", id
	end
	id = string.match(note, "^Baked %d+s past (%a+)$")
	if id then
		return "over", id
	end
	if note == "Burnt" then
		return "burnt", nil
	end
	return nil, nil
end

-- The receipt's advice for a bake note, by the doneness's own name ("Well done"); nil when the
-- note gives no direction ("Still raw" alone stays as it is).
function ResultLines.bakeLine(note: string): string?
	local state, id = ResultLines.bakeTiming(note)
	if state == "burnt" then
		return ResultLines.BAKE_BURNT
	elseif state and id then
		local doneness = (Recipes.Doneness :: any)[id]
		local name = if doneness then doneness.label else id
		return string.format(if state == "under" then ResultLines.BAKE_EARLY else ResultLines.BAKE_LATE, name)
	end
	return nil
end

-- The note that names a station's own cause: Bake's timing note when it has one (with the food
-- state on, "Undercooked" comes before it), else the station's first note, with any hold's
-- wording taken off.
local function causeOf(station: string, notes: { string }): string?
	if station == "bake" then
		for _, n in notes do
			if ResultLines.bakeTiming(n) then
				return n
			end
		end
	end
	local first = notes[1]
	return if first then (holdOf(first)) else nil
end

local STATIONS = { "make", "bake", "cut" }

-- The decisive mistake (MOT-01), from the server's result only: (what, note).
--  1. A hold that set the grade ("...: grade held to N"; the server adds it only when the hold
--     was below the weighted grade): "held" and the hold's problem.
--  2. Else the station with the largest weighted loss, (100 - score) x its weight in the grade
--     (Config.Grade.weights for the split join, equal parts for the average one), the earlier
--     station on a tie, with its own cause (causeOf). A station without a note is passed over
--     for the next.
--  3. Service (the wait) only when no station has a lesson: in the split join it moves the pay,
--     not the grade, and it never takes the cooking lesson's place.
-- nil, nil for a perfect pizza.
function ResultLines.lead(r: any): (string?, string?)
	for _, key in { "make", "bake", "cut", "wait" } do
		local part = r[key]
		for _, n in (if part then part.notes else {}) do
			local problem, what = holdOf(n)
			if what == "grade" then
				return "held", problem
			end
		end
	end
	local weights = if r.join == "split" then Config.Grade.weights else { make = 1, bake = 1, cut = 1 }
	local losses = {}
	for i, key in STATIONS do
		local loss = (100 - r[key].score) * ((weights :: any)[key] or 0)
		if loss > 0 then
			table.insert(losses, { key = key, loss = loss, i = i })
		end
	end
	table.sort(losses, function(a, b)
		if a.loss ~= b.loss then
			return a.loss > b.loss
		end
		return a.i < b.i
	end)
	for _, s in losses do
		local note = causeOf(s.key, r[s.key].notes)
		if note then
			return s.key, note
		end
	end
	local waited = r.wait and r.wait.notes[1]
	if waited then
		return "wait", waited
	end
	return nil, nil
end

local function has(list: { string }, text: string): boolean
	return table.find(list, text) ~= nil
end

-- Notes that name the same defect, said once. A group with `say` shows that actionable line
-- in place of its notes; one without keeps the first of its notes. Wording is a proposal
-- (looks only: the grade and its notes on the server are unchanged).
ResultLines.GROUPS = {
	{ notes = { "Cheese bunched or missing", "Cheese patchy, with bare parts" }, say = "Spread cheese over the bare spots" },
	{ notes = { "Most of the pizza has no sauce", "Bare spots in the sauce" }, say = "Spread sauce over the bare spots" },
	{ notes = { "Not enough cheese on the dough", "Not enough cheese" } },
	{ notes = { "Not enough sauce poured", "Not enough sauce" } },
	{ notes = { "Dough covers too little of the pan", "Dough too small" } },
}
local groupOf: { [string]: any } = {}
for _, g in ResultLines.GROUPS do
	for _, n in g.notes do
		groupOf[n] = g
	end
end
-- The cheese group's line can follow what the served pizza shows (Astra 2026-12-01): the
-- client passes CheeseAdvice.resultLine, so the bare-spot line is kept for a visible miss and a
-- pizza that looks fully covered gets a preparation line instead. Without it, `say` as before.
local CHEESE_GROUP = ResultLines.GROUPS[1]

-- One line per defect, in order: a grouped note is replaced by its group's line (or the
-- group's first note met), and later notes of the same group are dropped. cheeseSay, when
-- given, is the cheese group's line.
function ResultLines.condense(notes: { string }, cheeseSay: string?): { string }
	local out, used = {}, {}
	for _, n in notes do
		local g = groupOf[n]
		if g then
			if not used[g] then
				used[g] = true
				table.insert(out, if g == CHEESE_GROUP and cheeseSay then cheeseSay else g.say or n)
			end
		elseif not has(out, n) then
			table.insert(out, n)
		end
	end
	return out
end

-- How long the card stays. Lawson 2026-12-01: "The ticket feedback fades out way too quickly. I
-- didn't even have time to read it"; then 2026-12-02: the receipt plays and slides away "all
-- within just a second or two". Both hold: the receipt plays on the Order room and files
-- itself (ServeSequence), and "View receipt" brings it back to read, still, until the player
-- closes it (a tap, a station switch or the next serve). Proposal.
ResultLines.STAYS_UNTIL_DISMISSED = false
ResultLines.REOPENS = true

-- What the card and the receipt say, from the model: the order's one advice, and the cut's own
-- reason (Lawson, 28 Dec 2026: the cut result should "explain what went wrong ... rather than
-- only showing the score"). When the cut is the decisive mistake its reason is the advice, so
-- it is never said twice. "" for none.
function ResultLines.said(model: any): (string, string)
	if model.cut and model.lead == "cut" then
		return model.cut, ""
	end
	return if model.notes and model.notes[1] then model.notes[1] else "", model.cut or ""
end

-- cheeseSay: the cheese group's line for this pizza (see CHEESE_GROUP), or nil.
function ResultLines.model(result: any, label: string, cheeseSay: string?): Model
	local r = result
	local split = r.join == "split"
	local parts: { Part } = {}
	if not split then
		-- The earlier average join counts the wait in the grade, so it stays a grade part.
		table.insert(parts, { name = "Wait", score = r.wait.score })
	end
	table.insert(parts, { name = "Make", score = r.make.score })
	table.insert(parts, { name = "Bake", score = r.bake.score })
	table.insert(parts, { name = "Cut", score = r.cut.score })
	-- What the customer left in the tip jar, and Bigger tips' certain coins, are on top of the
	-- order's own (Progression); the line names them so the grade's coins stay readable.
	local extra = (r.jarCoins or 0) + (r.perkCoins or 0) + (r.dayCoins or 0)
	local paid = r.tip + extra
	local coins = string.format("+%d coin%s", paid, if paid == 1 then "" else "s")
	local named = {}
	if (r.jarCoins or 0) > 0 then
		table.insert(named, string.format("+%d tip", r.jarCoins))
	end
	if (r.perkCoins or 0) > 0 then
		table.insert(named, string.format("+%d bigger tips", r.perkCoins))
	end
	if (r.dayCoins or 0) > 0 then
		table.insert(named, string.format("+%d %s", r.dayCoins, r.dayName or "today"))
	end
	if #named > 0 then
		coins ..= " (" .. table.concat(named, ", ") .. ")"
	end

	-- One note at a time from each part (each part's first, then its second...), so a Make
	-- with several notes never hides "Burnt" or a cut note.
	local raw = {}
	local round = 1
	while true do
		local added = false
		for _, part in { r.make, r.bake, r.cut, r.wait } do
			local n = part.notes[round]
			if n then
				-- A hold's note as its food problem (the grade shown is the held one, so the
				-- hold itself is not spelled out again; Astra 2026-11-30).
				table.insert(raw, (holdOf(n)))
				added = true
			end
		end
		if not added then
			break
		end
		round += 1
	end
	-- Priority while there are more notes than room (Astra r14 4.3; audit D-1, D-2):
	-- 1. the decisive mistake (ResultLines.lead: the hold that set the grade, else the costliest
	--    station's cause, Service last), or else the first note in turn;
	-- 2. the food's state ("Burnt", "Still raw"...), which is never pushed off by a later note;
	-- 3. "Sauce on the crust" whenever the sauce step recorded it: at result size a crust spill
	--    cannot be seen on the thumbnail (Astra r14 QA 4);
	-- 4. the other notes in turn.
	local notes = {}
	local function add(n: string)
		if not has(notes, n) then
			table.insert(notes, n)
		end
	end
	local lead, leadNote = ResultLines.lead(r)
	if leadNote then
		add(leadNote)
	elseif raw[1] then
		add(raw[1])
	end
	for _, n in r.bake.notes do
		if ResultLines.FOOD_STATES[n] then
			add(n)
			break
		end
	end
	local sauce = r.make.detail and r.make.detail.sauce
	if sauce and sauce.notes and has(sauce.notes, CRUST) then
		add(CRUST)
	end
	for _, n in raw do
		add(n)
	end
	notes = ResultLines.condense(notes, cheeseSay)
	-- A bake that leads says what to do at the oven, early or late (MOT-01).
	if lead == "bake" and leadNote and notes[1] == leadNote then
		notes[1] = ResultLines.bakeLine(leadNote) or leadNote
	end
	while #notes > ResultLines.MAX_NOTES do
		table.remove(notes)
	end
	return {
		title = string.format("%s · %d%%", label, r.overall),
		name = label,
		gradeText = string.format("%d%%", r.overall),
		grade = r.overall,
		parts = parts,
		pay = if split then string.format("%s · Service %d", coins, r.wait.score) else coins,
		payLines = if split then { coins, string.format("Service %d", r.wait.score) } else { coins },
		notes = notes,
		bonus = if r.bonus and r.bonus > 0 then r.bonusLine else nil,
		-- The day card's coins, inside `coins`: a line of their own on the receipt.
		day = if (r.dayCoins or 0) > 0 then { name = r.dayName or "Today", coins = r.dayCoins } else nil,
		-- The customer's tip, inside `coins` too: only when one was left.
		tip = if (r.jarCoins or 0) > 0 then r.jarCoins else nil,
		service = if split then r.wait.score else nil,
		coins = paid,
		lead = lead,
		cut = CutAdvice.line(r.cut),
		cutTag = CutAdvice.tag(r.cut),
	}
end

return ResultLines
