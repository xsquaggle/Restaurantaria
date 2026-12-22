--!strict
-- What the shift summary shows, worked out from the snapshot alone: the completed day, coins,
-- experience against the real rank threshold, the save state and the continuation action.
-- Kept apart from the layout (SummaryCard) so the values and wording can be checked without
-- a client.

local Shared = game:GetService("ReplicatedStorage").Shared
local DayCards = require(Shared.DayCards)
local Progression = require(Shared.Progression)
local Recipes = require(Shared.Recipes)

local SummaryLines = {}

-- True once this shift's rewards are settled: saved, or kept for this session by design.
function SummaryLines.settled(snap: any): boolean
	return snap.settlement == "saved" or snap.settlement == "session"
end

function SummaryLines.build(snap: any): { string }
	local profile = snap.profile or {}
	local count = profile.shiftsCompleted or 0
	return {
		string.format("Experience: +%d", snap.xp),
		-- The lifetime count comes from the save, which doesn't hold this shift until it
		-- settles, so it is left out while saving or after a failed save.
		if SummaryLines.settled(snap)
			then string.format("Level %d · %d shift%s completed", profile.rank or 1, count, if count == 1 then "" else "s")
			else string.format("Level %d", profile.rank or 1),
		-- Lawson 2026-10-28: the save line lands on "Saved!" (it fades away after a moment).
		if snap.settlement == "saved" then "Saved!"
			elseif snap.settlement == "retry" then "Save not confirmed. Please retry."
			elseif snap.settlement == "session" then "Progress not saved"
			else "Saving...",
	}
end

export type XpBar = {
	rank: number, -- rank at the shown endpoint (the server's rule: 1 + xp // xpPerRank)
	into: number, -- XP inside that rank
	need: number, -- XP from this level to the next (the server's curve), never a decorative number
	curve: Curve?, -- the uneven level curve the bar was worked out on (nil: even, `need` per level)
	fraction: number, -- into / need, 0..1
	-- counted: the save has this shift's XP (snap.recorded), so the profile already holds it.
	-- Before that the bar still shows where the award takes the player, as a labelled
	-- projection (projected), from the profile as it stands (Astra r15 brief, r17 R17-06):
	-- the confirmed part solid (solidFraction), the earned part lighter.
	counted: boolean,
	projected: boolean,
	fromXp: number, -- XP total before this shift
	toXp: number, -- XP total with this shift's award (accepted or projected)
	baseRank: number, -- rank at fromXp
	baseFraction: number, -- progress inside baseRank at fromXp
	solidFraction: number, -- the confirmed part of the shown fill
	rankUp: boolean, -- the award crosses a threshold (definitive only once counted)
}

export type Guest = { id: number?, look: string?, name: string?, grade: number, coins: number }

export type Model = {
	day: number?,
	-- The day's card by name ("Pizza Friday"); nil on a plain day.
	cardName: string?,
	served: number,
	-- The guests served, in the order they came, each with the grade they gave and what they
	-- paid (the order's coins and whatever was paid beside them). Only those with a result.
	guests: { Guest },
	coins: number,
	bonus: number,
	xpEarned: number,
	-- The earned-XP label: "+30 XP", or "+30 XP · save pending" while the save does not have
	-- the award yet (Astra r15 QA 3), "+30 XP · not saved" in session-only play.
	xpLabel: string,
	rank: number?,
	bar: XpBar?, -- nil: XP and rank show as text only (no threshold or profile XP to hand)
	xpCaption: string?,
	-- What the next level that opens something brings ("Next: Mushroom"); nil past the last one.
	upNext: string?,
	status: string,
	tone: string, -- "saved" | "pending" | "warn"
	action: { label: string, mode: string }, -- mode "ready" | "standby" | "retry"
	-- The coin shop can open: only with the shift's payout recorded (Astra's hand-off r24,
	-- "enter the shop with the shift payout already recorded").
	shopOpen: boolean,
}

-- A level curve: levelAt(xp), start(level) (total XP where it begins) and span(level) (XP to
-- the next). A number is the old even curve (one rank every that many XP); a table is a curve
-- (Progression.curve: L2 at 60 XP, L3 at 160, then every 100).
export type Curve = { levelAt: (number) -> number, start: (number) -> number, span: (number) -> number }
function SummaryLines.curveOf(x: any): Curve?
	if type(x) == "number" then
		if x <= 0 then
			return nil
		end
		return {
			levelAt = function(xp: number): number
				return 1 + xp // x
			end,
			start = function(level: number): number
				return (level - 1) * x
			end,
			span = function(_level: number): number
				return x
			end,
		}
	elseif type(x) == "table" then
		return x :: Curve
	end
	return nil
end

-- A level changes at its level-up, not in the bar (Lawson's approved sequence, 2026-12-21):
-- hold: a level-up for that level is still to come, so the bar stays on the level before it
-- and fills to the brim; shown: the level-up for that level has handed it over, so the bar
-- starts that level empty. Without a stage the bar crosses its thresholds as it always did.
export type Stage = { hold: number?, shown: number? }

-- The brim of a level, as an XP total: just under the next level's start, so the bar is full
-- and still on its own level (and the caption reads the whole span: "60 / 60 XP").
local BRIM = 1e-9

function SummaryLines.bar(xp: number?, earned: number, counted: boolean, xpPerRank: any, stage: Stage?): XpBar?
	local curve = SummaryLines.curveOf(xpPerRank)
	if type(xp) ~= "number" or not curve then
		return nil
	end
	local c = curve :: Curve
	local fromXp = if counted then math.max(0, xp - earned) else xp
	local toXp = if counted then xp else xp + math.max(earned, 0)
	local hold = if stage then stage.hold else nil
	if hold and hold > 1 and toXp >= c.start(hold) then
		toXp = c.start(hold) - BRIM
		fromXp = math.clamp(fromXp, c.start(hold - 1), toXp)
	elseif stage and stage.shown and stage.shown == c.levelAt(toXp) then
		fromXp = math.clamp(fromXp, c.start(stage.shown), toXp)
	end
	local rank = c.levelAt(toXp)
	local need = c.span(rank)
	local into = math.floor(toXp - c.start(rank) + 1e-6)
	local fraction = math.clamp((toXp - c.start(rank)) / need, 0, 1)
	local baseRank = c.levelAt(fromXp)
	local baseFraction = math.clamp((fromXp - c.start(baseRank)) / c.span(baseRank), 0, 1)
	local projected = not counted and toXp > fromXp
	return {
		rank = rank,
		into = into,
		need = need,
		curve = if type(xpPerRank) == "table" then c else nil,
		fraction = fraction,
		counted = counted,
		projected = projected,
		fromXp = fromXp,
		toXp = toXp,
		baseRank = baseRank,
		baseFraction = baseFraction,
		solidFraction = if not projected then fraction elseif rank == baseRank then baseFraction else 0,
		rankUp = rank > baseRank,
	}
end

-- Whether two bars fill over the same span: a correction that moves any end of it (or the
-- rank size) retargets a fill already running (Astra r18 M18-01). Accepting a projection
-- (projected -> counted at the same numbers) is not a change of span.
function SummaryLines.sameFill(a: XpBar?, b: XpBar?): boolean
	if a == nil or b == nil then
		return a == b
	end
	return a.fromXp == b.fromXp and a.toXp == b.toXp and a.need == b.need
end

-- "Next: Mushroom", or "Level 6: Olive" when it is more than one level away.
function SummaryLines.upNext(rank: number): string?
	local level, topping = Progression.nextUnlock(rank)
	if not level or not topping then
		return nil
	end
	local ingredient = Recipes.Ingredients[topping]
	local name = if ingredient then ingredient.name else topping
	return if level == rank + 1 then "Next: " .. name else string.format("Level %d: %s", level, name)
end

-- The bar's caption at `rank` and `fraction` (any point of its fill). The XP inside the rank
-- rounds down like the counting award label, so the two always add up. A projection says so.
function SummaryLines.caption(bar: XpBar, rank: number, fraction: number): string
	local need = if bar.curve then bar.curve.span(rank) else bar.need
	local text = string.format("%d / %d XP to Level %d", math.floor(fraction * need + 1e-6), need, rank + 1)
	return if bar.projected then "Projected: " .. text else text
end

-- The rank words beside the bar at `rank`, and whether they are the small qualifier style.
-- A projected rank above the confirmed one is labelled as projected; so is any projected
-- rank when the layout has no caption to say it (tight, Astra r17 R17-08). "Rank up!" only
-- for an accepted award, on the final value.
function SummaryLines.rankText(bar: XpBar, rank: number, final: boolean, tight: boolean): (string, boolean)
	if bar.projected and (rank > bar.baseRank or tight) then
		return string.format("Projected Level %d", rank), true
	end
	if final and bar.counted and bar.rankUp then
		return string.format("Level %d · Level up!", rank), false
	end
	return string.format("Level %d", rank), false
end

-- nextUnlock: the words for what comes after a level (Main passes SummaryLines.upNext).
function SummaryLines.model(snap: any, xpPerRank: any, nextUnlock: ((number) -> string?)?, stage: Stage?): Model
	local profile = snap.profile or {}
	local served = 0
	local guests: { Guest } = {}
	for _, c in snap.customers or {} do
		if c.status == "served" then
			served += 1
			local r = c.result
			if type(r) == "table" and type(r.overall) == "number" then
				table.insert(guests, {
					id = c.id,
					look = c.look,
					name = c.name,
					grade = math.floor(r.overall + 0.5),
					coins = math.max((r.tip or 0) + (r.jarCoins or 0) + (r.perkCoins or 0) + (r.dayCoins or 0), 0),
				})
			end
		end
	end
	local settled = SummaryLines.settled(snap)
	-- The completed day comes from the receipt; older snapshots fall back to the shift's day,
	-- then to the save's count (which already holds this shift once it is recorded).
	local day = snap.completedShiftDay or snap.day
	if not day and type(profile.shiftsCompleted) == "number" then
		day = profile.shiftsCompleted + (if snap.recorded then 0 else 1)
	end
	local earned = snap.xp or 0
	local bar = SummaryLines.bar(profile.xp, earned, snap.recorded == true, xpPerRank, stage)
	local caption = if bar then SummaryLines.caption(bar, bar.rank, bar.fraction) else nil
	local xpLabel = string.format("+%d XP", earned)
	if earned > 0 and not (bar and bar.counted) and snap.recorded ~= true then
		xpLabel ..= if snap.settlement == "session" then " · not saved" else " · save pending"
	end
	local tone = if snap.settlement == "saved" then "saved" elseif settled or snap.settlement == "retry" then "warn" else "pending"
	return {
		day = day,
		cardName = if snap.card and DayCards.ById[snap.card] then DayCards.ById[snap.card].name else nil,
		served = served,
		guests = guests,
		coins = snap.tips or 0,
		bonus = snap.tutorialBonus or 0,
		xpEarned = earned,
		xpLabel = xpLabel,
		rank = if bar then bar.rank else profile.rank,
		bar = bar,
		xpCaption = caption,
		upNext = if caption and nextUnlock then nextUnlock((bar :: XpBar).rank) else nil,
		status = SummaryLines.build(snap)[3],
		tone = tone,
		-- Astra's hand-off r24: "Next Day" (the card names the completed day), the coral primary.
		action = if snap.settlement == "retry" then { label = "Retry save", mode = "retry" }
			elseif settled then { label = "Next Day", mode = "ready" }
			-- Astra r15 QA 2: the standby says it is a wait while the status line says Saving.
			else { label = "Please wait", mode = "standby" },
		shopOpen = settled,
	}
end

-- Everything the card shows from a finished shift's snapshot. A newer snapshot that changes
-- any of it (a corrected bonus or award, a save result) refreshes the card, even when the
-- save wording stays the same (Astra r17 R17-06); SummaryLines.presentation decides on its
-- own whether anything moves, so a correction never replays a reward.
function SummaryLines.receiptKey(snap: any): string
	local profile = snap.profile or {}
	return table.concat({
		tostring(snap.shiftId),
		tostring(snap.settlement),
		tostring(snap.saveMessage),
		tostring(snap.recorded),
		tostring(snap.tips),
		tostring(snap.tutorialBonus),
		tostring(snap.xp),
		tostring(profile.xp),
		tostring(profile.rank),
		tostring(profile.shiftsCompleted),
		tostring(snap.completedShiftDay or snap.day),
	}, "|")
end

-- Play-once presentation state (Astra r15 motion brief, rule 1). Main keeps one `state`
-- table outside the rebuilt UI and asks here, on every summary build or refresh, why: "first"
-- (this shift's summary appears for the first time: the coins are revealed, then the earned
-- XP, whose bar moves now whether the save has accepted it or shows it as a projection;
-- neither waits for the save), "settled" (the save has just accepted XP shown earlier: it
-- locks in once and a real rank-up may now be celebrated; nothing counts again) or "rebuild"
-- (anything else: a resize, a correction, a repeated or late notification: final values).
-- Keyed by shift id, so a retry, reopen or duplicate never replays a reward.
-- The save line's landing plays once too: savedAt is when this shift's save was first seen
-- saved (on the caller's clock, `now`), saveFresh says this is that moment; a rebuilt card
-- uses savedAt to show "Saved!" for what is left of its time. A later wait or retry clears it.
export type Cue = {
	reason: string,
	revealEarnings: boolean,
	advanceXp: boolean,
	confirmXp: boolean,
	savedAt: number?,
	saveFresh: boolean,
}

function SummaryLines.presentation(state: { [string]: any }, snap: any, xpPerRank: any, now: number?): Cue
	local key = tostring(snap.shiftId)
	local seen = state[key]
	local bar = SummaryLines.bar((snap.profile or {}).xp, snap.xp or 0, snap.recorded == true, xpPerRank)
	local counted = bar ~= nil and bar.counted
	local cue: Cue
	if not seen then
		seen = { xpCounted = counted }
		state[key] = seen
		cue = { reason = "first", revealEarnings = true, advanceXp = bar ~= nil, confirmXp = false, saveFresh = false }
	elseif counted and not seen.xpCounted then
		seen.xpCounted = true
		cue = { reason = "settled", revealEarnings = false, advanceXp = false, confirmXp = true, saveFresh = false }
	else
		cue = { reason = "rebuild", revealEarnings = false, advanceXp = false, confirmXp = false, saveFresh = false }
	end
	if snap.settlement == "saved" then
		if seen.savedAt == nil then
			seen.savedAt = now or 0
			cue.saveFresh = true
		end
	else
		seen.savedAt = nil
	end
	cue.savedAt = seen.savedAt
	return cue
end

return SummaryLines
