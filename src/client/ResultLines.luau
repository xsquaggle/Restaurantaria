--!strict
-- What a served order's result card says, from the server's result alone: the grade, its
-- parts as short rows, pay apart from the grade, and up to three notes with the food problem
-- first, each defect said once (Astra 2026-11-30: the card explained one cheese deduction
-- three times; one actionable line instead, the grade itself shows the hold). Kept apart from the card's layout (Main's showResult) so the wording can be checked
-- without a client. Nothing here grades: every number is the server's.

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
}

-- A held grade's note reads "<problem>: grade held to N" (or "Make held to N"). Astra r14:
-- say the food problem first and the hold after it, never only a formula.
function ResultLines.splitHeld(note: string): (string, string?)
	local problem, what, value = string.match(note, "^(.-): (%a+) held to (%d+)$")
	if not problem or problem == "" then
		return note, nil
	end
	return problem, string.format("That held %s to %s", if what == "grade" then "the grade" else what, value)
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
	-- The tip jar and Bigger tips pay certain coins on top of the order's own (Progression);
	-- the line names them so the grade's coins stay readable.
	local extra = (r.jarCoins or 0) + (r.perkCoins or 0) + (r.dayCoins or 0)
	local paid = r.tip + extra
	local coins = string.format("+%d coin%s", paid, if paid == 1 then "" else "s")
	local named = {}
	if (r.jarCoins or 0) > 0 then
		table.insert(named, string.format("+%d tip jar", r.jarCoins))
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
				table.insert(raw, n)
				added = true
			end
		end
		if not added then
			break
		end
		round += 1
	end
	-- Priority while there are more notes than room (Astra r14 4.3; audit D-1, D-2):
	-- 1. the hold that set the grade, as its food problem (the grade shown is the held one, so
	--    the hold itself is not spelled out again; Astra 2026-11-30), or else the first note in
	--    turn;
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
	for i, n in raw do
		local problem, hold = ResultLines.splitHeld(n)
		if hold then
			table.remove(raw, i)
			add(problem)
			break
		end
	end
	if #notes == 0 and raw[1] then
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
		service = if split then r.wait.score else nil,
		coins = paid,
	}
end

return ResultLines
