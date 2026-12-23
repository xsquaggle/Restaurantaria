--!strict
-- The grade card's plan: what an order's grade is called, how big its party is and when its
-- beats happen (Lawson, 22 Dec 2026: the cut and grade card should have the level-up's "burst
-- and impact, expressive lettering, staged motion and illustrated treatment"; the overhaul plan
-- of the same day, restaurantaria/audit-2026-12-22/UI-OVERHAUL-PLAN.md). Pure: no instances.
--
-- The grade, its parts and the coins are the server's and are never changed here: this module
-- only chooses a word and a size of celebration for them. Three beats, one hero each:
--   The grade: after the guest has reacted, the gold badge flies from the guest to the middle
--     of the room, its ring fills and the number lands (the card's one freeze and shake).
--   The verdict: a word stamps across the badge; the grade's parts are dealt from it as
--     chips, the weakest wobbles and brings its one line of advice.
--   The pay: the coins leave the badge for the wallet in the top bar, which counts them in.
-- Then the card shrinks into "View receipt". A tap skips to the end; reduced motion keeps the
-- order and the sound. Every number is a starting value, tuned by eye in Studio.

local MotionPlan = require(script.Parent.MotionPlan)

local GradePlan = {}

-- What a grade is called and how big its party is. party 3: beams, a burst of sparkles and
-- the full landing; 2: a burst and the landing; 1: the landing alone; 0: a plain landing, no
-- freeze and no shake (nothing is celebrated, nothing is mocked). The words are proposals:
-- "Excellent" is the game's own praise word (Praise.WORD, from 95).
-- The stamps are in tiers (Lawson, 23 Dec 2026: "make EXCELLENT bold and rewarding, but give
-- PERFECT the biggest flourish"): `size` is the word's size against the plain one, and the
-- `crown` is PERFECT's alone: the word in gold, falling from further, with a ring of sparkles
-- and a bell of its own as it stamps. Nothing takes longer for it, so a run of good pizzas
-- never slows the counter down.
export type Band = { from: number, word: string, party: number, style: string, size: number, crown: boolean }
GradePlan.BANDS = {
	{ from = 100, word = "PERFECT!", party = 3, style = "gold", size = 1.3, crown = true },
	{ from = 95, word = "EXCELLENT!", party = 3, style = "stamp", size = 1.12, crown = false },
	{ from = 85, word = "GREAT!", party = 2, style = "stamp", size = 1, crown = false },
	{ from = 70, word = "GOOD!", party = 1, style = "stamp", size = 1, crown = false },
	{ from = 50, word = "OKAY", party = 0, style = "word", size = 1, crown = false },
	{ from = 0, word = "OOPS!", party = 0, style = "word", size = 1, crown = false },
} :: { Band }

function GradePlan.band(grade: number): Band
	for _, band in GradePlan.BANDS do
		if grade >= band.from then
			return band
		end
	end
	return GradePlan.BANDS[#GradePlan.BANDS]
end

-- The part a player should look at first: the lowest score (the first of equals), or nil when
-- every part is at 100 or there is none.
function GradePlan.weakest(parts: { { name: string, score: number } }): number?
	local at: number? = nil
	local low = 100
	for i, part in parts do
		if part.score < low then
			low = part.score
			at = i
		end
	end
	return at
end

-- The chip the advice is about (the handoff review of 23 Dec 2026: the card wobbled the lowest
-- score, Cut 89, while its advice was about the cheese, which is Make). `kinds` are the chips'
-- kinds in order (ServeSequence.rows), `lead` the station ResultLines.lead took the advice
-- from. nil where the advice has no chip of its own (a held grade, no decisive mistake): then
-- no chip wobbles.
function GradePlan.advised(kinds: { string }, lead: string?): number?
	if lead == nil then
		return nil
	end
	for i, kind in kinds do
		if kind == lead or (lead == "wait" and kind == "service") then
			return i
		end
	end
	return nil
end

-- Where the badge and its word stand in a room `size` px, centred on `centre`: what a guest's
-- speech bubble should keep clear of (the badge is lifted on a short screen, so the box runs
-- from the room's top).
function GradePlan.badgeBox(centre: Vector2, height: number): (number, number, number, number)
	local d = GradePlan.badgeSize(height)
	return centre.X - d / 2, 0, centre.X + d / 2, centre.Y + d * 0.62
end

-- Seconds on the card's own clock (it starts once the guest has reacted).
export type Timeline = { [string]: number }
local BEATS: Timeline = {
	fly = 0.00, -- the badge leaves the guest
	flyD = 0.30,
	ring = 0.30, -- the ring fills, the number counts
	ringD = 0.55,
	fall = 0.76, -- the final number falls
	fallD = 0.12,
	hit = 0.88, -- it lands: freeze, shake, puff, sparkles
	stamp = 1.08, -- the word falls
	stampD = 0.12,
	stampHit = 1.20,
	parts = 1.32, -- the parts are dealt from the badge
	note = 1.92, -- the weakest part's advice
	coins = 2.05, -- the coins leave for the wallet
	ready = 2.90, -- everything is there
	leave = 3.60, -- it goes by itself
	leaveD = 0.26,
}
GradePlan.FREEZE = 0.04
GradePlan.COIN_GAP = 0.055
GradePlan.COIN_FLY = 0.45
GradePlan.MAX_COINS = 8 -- flying coins, however many the order paid

-- The beats for an order: `parts` chips, `coins` flying coins, and whether the landing freezes.
function GradePlan.timeline(parts: number, coins: number, party: number): Timeline
	local T = table.clone(BEATS)
	local dealt = T.parts + math.max(parts - 1, 0) * MotionPlan.FEEL.cardGap
	T.note = math.max(T.note, dealt + 0.3)
	T.coins = math.max(T.coins, T.note + 0.1)
	local flying = GradePlan.flying(coins)
	local landed = if flying > 0 then T.coins + (flying - 1) * GradePlan.COIN_GAP + GradePlan.COIN_FLY else T.coins
	T.ready = math.max(T.ready, landed + 0.25)
	T.leave = T.ready + 0.7
	T.freeze = if party > 0 then GradePlan.FREEZE else 0
	return T
end

-- How many coins fly for `coins` paid: one for one up to MAX_COINS.
function GradePlan.flying(coins: number): number
	return math.clamp(math.floor(coins), 0, GradePlan.MAX_COINS)
end

-- The wallet's number while the coins land: `before` plus the share of `coins` that has
-- landed after `landed` of `flying` coins (the last one brings the total exactly).
function GradePlan.counted(before: number, coins: number, landed: number, flying: number): number
	if flying <= 0 or landed >= flying then
		return before + coins
	end
	return before + math.floor(coins * landed / flying)
end

-- The card's clock with the landing's freeze taken out, and back (LevelUpPlan's way).
function GradePlan.warp(T: Timeline, t: number): number
	if t < T.hit then
		return t
	end
	return if t < T.hit + T.freeze then T.hit else t - T.freeze
end

function GradePlan.unwarp(T: Timeline, w: number): number
	return if w > T.hit then w + T.freeze else w
end

-- Sizes against the room's height: the badge's diameter, bounded so that it is a hero on a
-- phone and not a wall on a desktop.
GradePlan.STAGE = {
	badge = 0.46, -- of the room's height
	badgeMin = 150,
	badgeMax = 420,
	flyFrom = 0.2, -- its size as it leaves the guest
	ringShare = 0.56, -- the ring's diameter, of the badge picture's canvas
	numberShare = 0.26, -- the number's text size, of the badge
	fallScale = 1.7,
	fallTurn = 14,
	landSqueeze = 0.14,
	restTurn = -4,
	shake = { 0, 4, 8, 12 }, -- px at desktop size, by party
	punch = { 0, 0.02, 0.035, 0.045 }, -- the card's own punch in, by party
	stampFrom = 2.2,
	stampTurn = 16,
	stampRest = -6,
	crown = 16, -- sparkles that ring PERFECT's word as it stamps
	crownDrop = 1.3, -- how much further PERFECT's word falls (of stampFrom)
	crownRing = 0.18, -- its landing's squeeze (the others': 0.12)
	chipTravel = 0.5, -- a chip's way from the badge, of its final distance
	sparks = { 0, 8, 12, 14 }, -- sparkles round the landing, by party
	bits = { 0, 6, 12, 18 }, -- sparkles thrown up from it, by party
	flash = { 0, 0.1, 0.2, 0.32 }, -- the room's flash at the landing, by party
	beams = { 0, 0, 8, 12 }, -- beams of light behind the badge, by party
	beamLight = { 0, 0, 0.75, 1 },
	warm = { 0.35, 0.5, 0.85, 1.15 }, -- how warm the room turns, by party (of Theme.Light.warmRoomStrength)
	blur = { 4, 6, 9, 12 }, -- px of blur on the 3D room, by party
}

-- The badge's diameter for a room `height` px high.
function GradePlan.badgeSize(height: number): number
	local S = GradePlan.STAGE
	return math.clamp(math.floor(height * S.badge + 0.5), S.badgeMin, S.badgeMax)
end

return GradePlan
