--!strict
-- What a served customer says and shows (Lawson 2026-12-02: "The customer should have a
-- reaction on their face, with the dialogue that pops up over their head with their reaction
-- (in this case, being too much cheese)"). From the server's result alone: the receipt's
-- first note, the one it shows (ResultLines.lead: the decisive mistake), picks the complaint
-- when it names something a customer can see or taste, so the customer and the card always
-- name the same station and cause (audit MOT-01: the card spoke of cheese while the customer
-- said underdone). Later notes are never named instead: preparation advice such as "Flour the
-- whole board first" leads to no complaint at all; with no problem to name, the grade's band
-- picks a line from the speaker's personality pool (dialogue plan rev 4: P01 Warm Regular, P02
-- Big Appetite, P03 Connoisseur), else a shared line. Never a problem the grading did not
-- record, and never one at 90 or above.
--
-- Every line is a PROPOSAL for Lawson: the band lines and the burnt ones are the dialogue
-- plan's (rev 4); the other problem lines are new, written to name what the receipt names.
--
-- The reaction (dialogue plan rev 4): pleased, neutral or let down from the line; grumpy only
-- when let down and the customer waited longer than they liked. A complaint is never pleased.
-- Pure: no instances, so the offline checks drive it (tests/serve_reaction_check).

local ServeReaction = {}

-- Grade bands (dialogue plan rev 4).
function ServeReaction.band(grade: number): string
	return if grade >= 90 then "excellent" elseif grade >= 70 then "good" elseif grade >= 50 then "okay" else "poor"
end

-- Personal served lines by pool (Recipes.Cast: 1 Marta = P01, 2 Bo = P02, 3 Ines = P03).
-- P03's excellent line needs a bake of 90 or more; otherwise a shared line.
export type Pool = { excellent: string, good: string, okay: string, poor: string, burnt: string?, excellentNeedsBake: number? }
ServeReaction.POOLS = {
	{
		excellent = "Oh, gorgeous. Everyone will be jealous.",
		good = "Lovely. You're getting good at this.",
		okay = "Not quite right, love. I'll still enjoy it.",
		poor = "Never mind, love. Tomorrow's a new pizza.",
		burnt = "A little toasty. I'll call it rustic.",
	},
	{
		excellent = "Best pizza I've had all week. No notes.",
		good = "Really good. I'm claiming the biggest slice.",
		okay = "Pretty good. I'm still eating all of it.",
		poor = "Not my favourite. I'll try again next time.",
	},
	{
		excellent = "That is a proper bake. Don't let it go to your head.",
		excellentNeedsBake = 90,
		good = "Acceptable. Very nearly good.",
		okay = "Edible. I expected a little more.",
		poor = "I shall assume today was unusual.",
		burnt = "I ordered pizza, not charcoal.",
	},
} :: { Pool }

-- Shared served lines (dialogue plan rev 4, S21 to S44).
ServeReaction.SHARED = {
	excellent = { "That's exactly what I wanted.", "Perfect. I'm telling everyone.", "You've got a gift for this.", "That's the one. Don't change a thing.", "Honestly? Best pizza in town.", "Every bite, just right. Thank you." },
	good = { "Really good. I'll be back.", "That hits the spot. Thank you.", "Nice work. Thank you.", "Very nice. Almost perfect.", "Good pizza, good mood. Thanks!", "I'd order that again." },
	okay = { "It'll do. Thanks anyway.", "Not bad. Not quite right, either.", "Hm. A few things were a bit off.", "Pretty good. Room to grow, though.", "It's fine. I'm hungry enough.", "Close enough. Thanks." },
	poor = { "Well... I'm sure you're still learning.", "This didn't quite hit the spot.", "I'll give it another chance next time.", "Hm. Maybe next time.", "That was... an experience.", "I'll eat it. Just this once." },
}

-- Problems the grading records, in the receipt's wording (the raw notes and ResultLines'
-- condensed lines and bake advice), with what the customer says about each. `kind` lets a
-- pool's own line take over (burnt). Only the receipt's first note is matched.
export type Problem = { kind: string, match: { string }?, pattern: string?, test: ((string) -> boolean)?, lines: { string } }

-- "Made 2 cuts, the order needed 4": the cuts made and needed.
local function cutCounts(note: string): (number, number)
	local made, needed = string.match(note, "^Made (%d+) cuts?, the order needed (%d+)$")
	return tonumber(made) or -1, tonumber(needed) or -1
end
ServeReaction.PROBLEMS = {
	-- The bake advice (ResultLines.BAKE_*) names the same miss as the note it comes from.
	{ kind = "burnt", match = { "Burnt", "Burnt. Take it out at the ticket's bake." }, lines = { "That's a little too toasty.", "I think the oven won this round.", "Smoky. Very smoky." } },
	{ kind = "raw", match = { "Still raw" }, lines = { "Hmm, the dough's still raw!" } },
	{ kind = "under", match = { "Undercooked" }, lines = { "Could've stayed in the oven a bit longer." } },
	{ kind = "dark", match = { "Nearly burnt" }, lines = { "A bit dark around the edges." } },
	{ kind = "under", pattern = "^Baked %d+s short of ", lines = { "A little underdone for me." } },
	{ kind = "under", pattern = "^Wait for .+ before taking it out%.$", lines = { "A little underdone for me." } },
	{ kind = "over", pattern = "^Baked %d+s past ", lines = { "A bit more done than I asked for." } },
	{ kind = "over", pattern = "^Take it out sooner, at .+%.$", lines = { "A bit more done than I asked for." } },
	{ kind = "cheese", match = { "Too much cheese" }, lines = { "Whoa, that's a lot of cheese!", "That's way too much cheese!" } },
	{ kind = "cheese", match = { "No cheese" }, lines = { "Um... where's the cheese?" } },
	{ kind = "cheese", match = { "Not enough cheese", "Not enough cheese on the dough" }, lines = { "Could use more cheese." } },
	{ kind = "cheese", match = { "Cheese patchy, with bare parts", "Cheese bunched or missing", "Spread cheese over the bare spots" }, lines = { "The cheese missed a few spots." } },
	{ kind = "cheese", match = { "Cheese on the crust", "Cheese fell off the dough" }, lines = { "There's cheese all over the crust!" } },
	{ kind = "sauce", match = { "Too much sauce" }, lines = { "That's a lot of sauce!" } },
	{ kind = "sauce", match = { "No sauce", "Most of the pizza has no sauce" }, lines = { "Where did the sauce go?" } },
	{ kind = "sauce", match = { "Not enough sauce", "Not enough sauce poured" }, lines = { "Could use more sauce." } },
	{ kind = "sauce", match = { "Bare spots in the sauce", "Spread sauce over the bare spots" }, lines = { "The sauce missed a few spots." } },
	{ kind = "sauce", match = { "Sauce on the crust", "Sauce spilled off the dough" }, lines = { "Sauce on the crust? Messy!" } },
	{ kind = "dough", match = { "Dough too small", "Dough covers too little of the pan" }, lines = { "This pizza's a little small." } },
	{ kind = "dough", match = { "Dough too big and thin" }, lines = { "So thin I can almost see through it!" } },
	{ kind = "dough", match = { "Dough uneven" }, lines = { "The crust's a bit lumpy." } },
	{ kind = "toppings", match = { "Toppings missing" }, pattern = "^Needed %d", lines = { "Hey, where are my toppings?" } },
	{ kind = "toppings", pattern = " not on the order$", lines = { "I didn't order that topping!" } },
	{ kind = "toppings", pattern = " landed outside ", lines = { "Some toppings ended up in the wrong spot." } },
	{ kind = "toppings", pattern = " were bunched instead of spread evenly$", lines = { "The toppings are all in one spot!" } },
	{ kind = "cut", match = { "The pizza wasn't cut" }, lines = { "Um, it isn't cut!" } },
	{ kind = "slices", test = function(n: string): boolean
		local made, needed = cutCounts(n)
		return made >= 0 and made < needed
	end, lines = { "I asked for more slices than this!" } },
	{ kind = "slices", test = function(n: string): boolean
		local made, needed = cutCounts(n)
		return made >= 0 and made > needed
	end, lines = { "That's a lot of slices!" } },
	{ kind = "slices", match = { "Slices were uneven sizes" }, lines = { "Some slices are way bigger!" } },
	{ kind = "cut", pattern = " stopped short of the crust$", lines = { "The slices are still stuck together!" } },
	{ kind = "cut", pattern = " missed the centre$", lines = { "These slices are a bit lopsided." } },
	{ kind = "cut", pattern = " wobbled off a straight line$", lines = { "The cuts are a little wobbly." } },
	{ kind = "wait", match = { "Waited longer than they liked" }, lines = { "Finally! That took a while." } },
} :: { Problem }

local WAIT_NOTE = "Waited longer than they liked"

-- The problem a note names, or nil.
function ServeReaction.problem(note: string): Problem?
	for _, p in ServeReaction.PROBLEMS do
		if p.match and table.find(p.match, note) then
			return p
		end
		if p.pattern and string.match(note, p.pattern) then
			return p
		end
		if p.test and p.test(note) then
			return p
		end
	end
	return nil
end

-- The reaction's look: the mood face beside the line (Astra's patience faces, reused), and
-- the body's gesture.
ServeReaction.FACE = { pleased = "ui_patience_happy", neutral = "ui_patience_neutral", letDown = "ui_patience_impatient", grumpy = "ui_patience_grumpy" }
ServeReaction.GESTURE = { pleased = "nod", neutral = "tilt", letDown = "shake", grumpy = "shake" }

export type Reaction = {
	mood: string, -- "pleased" | "neutral" | "letDown" | "grumpy"
	line: string,
	face: string,
	gesture: string, -- "nod" | "tilt" | "shake"
	cheer: boolean, -- an excellent grade: a little hop with the nod
	problem: string?, -- the problem's kind when the line names one
}

local function choose(lines: { string }, seed: number): string
	return lines[(math.abs(math.floor(seed)) % #lines) + 1]
end

-- result: the server's served result (overall, make/bake/cut/wait parts with notes); model:
-- ResultLines.model (its notes, in the receipt's order); cast: the customer's pool index;
-- seed: a whole number that varies by customer (their id), so two customers with the same
-- problem need not say the same words.
function ServeReaction.pick(result: any, model: any, cast: number?, seed: number): Reaction
	local grade = result.overall :: number
	local band = ServeReaction.band(grade)
	local pool = if cast then ServeReaction.POOLS[cast] else nil
	local waited = result.wait ~= nil and table.find(result.wait.notes or {}, WAIT_NOTE) ~= nil
	local mood: string
	local line: string
	local named: string? = nil
	local found: Problem? = nil
	-- Only the note the receipt shows, so the two never disagree (MOT-01).
	local shown = model.notes[1]
	if band ~= "excellent" and shown then
		found = ServeReaction.problem(shown)
	end
	if found then
		named = found.kind
		line = if pool and (pool :: any)[found.kind] then (pool :: any)[found.kind] else choose(found.lines, seed)
		mood = if grade >= 70 then "neutral" else "letDown"
	else
		local own = if pool then (pool :: any)[band] else nil
		local needs = if pool then pool.excellentNeedsBake else nil
		if own and band == "excellent" and needs and (result.bake.score :: number) < needs then
			own = nil
		end
		line = own or choose(ServeReaction.SHARED[band], seed)
		mood = if band == "excellent" or band == "good" then "pleased" elseif band == "okay" then "neutral" else "letDown"
	end
	if mood == "letDown" and waited then
		mood = "grumpy"
	end
	return {
		mood = mood,
		line = line,
		face = ServeReaction.FACE[mood],
		gesture = ServeReaction.GESTURE[mood],
		cheer = band == "excellent",
		problem = named,
	}
end

-- Timing (proposals). The customer steps up to the counter, the bubble pops over their head
-- and stays this long, then they turn and leave. The receipt comes in shortly after the
-- bubble, or, where it would cover the bubble (a phone's middle and right-hand customers),
-- once the bubble has been read; the bubble leaves as the receipt comes.
ServeReaction.T = {
	bubbleAt = 0.1, -- once the step up has begun
	bubbleIn = 0.2,
	bubbleFor = 2.4, -- seconds the bubble shows in full
	bubbleOut = 0.2,
	gestureAt = 0.3, -- once they stand at the counter
	gesture = 0.9, -- the nod, tilt or shake
	hop = 0.34, -- the little hop of an excellent grade
	hopHeight = 0.45, -- studs
	receiptAfter = 0.35, -- the receipt's lead when the bubble is clear of it
	readFirst = 1.8, -- its lead when it would cover the bubble
	servedWait = 1, -- a served customer with no reaction to play leaves after this
}

export type Timeline = {
	reduced: boolean,
	covered: boolean,
	bubbleAt: number, -- starts to pop in
	bubbleIn: number, -- how long the pop takes (0: at once)
	bubbleEnd: number, -- starts to fade
	bubbleGone: number,
	gestureAt: number?, -- nil: no gesture (reduced motion)
	hopAt: number?, -- nil: no hop
	leaveAt: number, -- the customer turns and leaves
	receiptLead: number, -- the receipt's entry waits this long (ServeSequence.timeline's lead)
}

-- The reaction's beats from the moment the room shows it. covered: the receipt would cover
-- the bubble; cheer: an excellent grade (the hop); reduced: reduced motion (the bubble and
-- face at once, no gesture or hop, the same hold).
function ServeReaction.timeline(covered: boolean, cheer: boolean, reduced: boolean): Timeline
	local T = ServeReaction.T
	local lead = if covered then T.readFirst else T.receiptAfter
	local at = if reduced then 0 else T.bubbleAt
	local pop = if reduced then 0 else T.bubbleIn
	local stop = if covered then lead - T.bubbleOut else at + pop + T.bubbleFor
	return {
		reduced = reduced,
		covered = covered,
		bubbleAt = at,
		bubbleIn = pop,
		bubbleEnd = stop,
		bubbleGone = stop + T.bubbleOut,
		gestureAt = if reduced then nil else T.gestureAt,
		hopAt = if reduced or not cheer then nil else T.gestureAt,
		leaveAt = stop + T.bubbleOut,
		receiptLead = lead,
	}
end

-- The head's turn at `p` (0 to 1) through a gesture, as (pitch, yaw, roll) in radians on the
-- neck: a nod dips twice (the second smaller), a tilt leans, holds and comes back, a shake
-- turns side to side and settles. Every gesture starts and ends at rest. Proposals.
ServeReaction.GESTURE_DEGREES = { nod = 14, tilt = 12, shake = 16 }
function ServeReaction.gesture(kind: string, p: number): (number, number, number)
	local q = math.clamp(p, 0, 1)
	local a = math.rad(ServeReaction.GESTURE_DEGREES[kind] or 0)
	if kind == "nod" then
		-- Negative pitch tips the face down.
		return -a * math.sin(2 * math.pi * q) ^ 2 * (1 - 0.35 * q), 0, 0
	elseif kind == "tilt" then
		local inn = math.clamp(q / 0.25, 0, 1)
		local out = math.clamp((1 - q) / 0.3, 0, 1)
		local e = math.min(inn, out)
		return 0, 0, a * e * e * (3 - 2 * e)
	elseif kind == "shake" then
		return 0, a * math.sin(5 * math.pi * q) * (1 - 0.5 * q), 0
	end
	return 0, 0, 0
end

-- The hop's lift (0 to 1 of hopHeight) at `p` through it.
function ServeReaction.hop(p: number): number
	local q = math.clamp(p, 0, 1)
	return 4 * q * (1 - q)
end

-- Where the bubble goes. head: the head's box in station px (x0, y0, x1, y1); w, h: the
-- bubble's size (its largest, before the line is measured); inset: how close to the bubble's
-- sides the tail's point can come; areaW: the station's width; gap: px between the head and
-- the tail's point; avoid: the receipt's box in station px, if one shows. The tail tries the
-- middle of the bottom edge first, then the right end (the bubble leans left, away from the
-- receipt), then the left end, keeping the bubble inside the station. Returns the tail's place
-- along the edge (0 to 1), the bubble's box, and covered: the receipt still meets it.
export type Box = { x0: number, y0: number, x1: number, y1: number }
ServeReaction.ALONG = { 0.5, 1, 0 }
local function meets(a: Box, b: Box): boolean
	return a.x0 < b.x1 and b.x0 < a.x1 and a.y0 < b.y1 and b.y0 < a.y1
end
function ServeReaction.place(head: Box, w: number, h: number, inset: number, areaW: number, gap: number, avoid: Box?): (number, Box, boolean)
	local tipX = (head.x0 + head.x1) / 2
	local top = math.max(4, head.y0 - gap - h)
	local first: { along: number, box: Box }? = nil
	for _, along in ServeReaction.ALONG do
		local left = tipX - (inset + (w - 2 * inset) * along)
		local box = { x0 = left, y0 = top, x1 = left + w, y1 = top + h }
		if box.x0 >= 4 and box.x1 <= areaW - 4 then
			if not avoid or not meets(box, avoid) then
				return along, box, false
			end
			if not first then
				first = { along = along, box = box }
			end
		end
	end
	if not first then
		-- Narrower than any choice: centred and kept inside.
		local left = math.clamp(tipX - w / 2, 4, math.max(4, areaW - 4 - w))
		first = { along = 0.5, box = { x0 = left, y0 = top, x1 = left + w, y1 = top + h } }
	end
	local f = first :: { along: number, box: Box }
	return f.along, f.box, avoid ~= nil and meets(f.box, avoid :: Box)
end

return ServeReaction
