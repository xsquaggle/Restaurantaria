-- Checks for the shift summary's save wording (SummaryLines): the lifetime shift count only
-- appears once the shift is settled, and a failed save asks for a retry instead of claiming
-- the rewards are kept. Run from the Studio command bar after a sync, or offline with
-- tests/offline/run.py. Text only: this does not check layout, wrapping or the button.

local SummaryLines = require(game:GetService("StarterPlayer").StarterPlayerScripts.Client.SummaryLines)

local failures = {}
local passed = 0
local function check(name: string, got: any, want: any)
	if got == want then
		passed += 1
	else
		table.insert(failures, string.format("%s: got %s, want %s", name, tostring(got), tostring(want)))
	end
end

local function lines(settlement: string?, shifts: number): { string }
	return SummaryLines.build({ xp = 3, settlement = settlement, profile = { rank = 1, shiftsCompleted = shifts } })
end

local l = lines("pending", 0)
check("pending: experience", l[1], "Experience: +3")
check("pending: no count", l[2], "Level 1")
check("pending: saving", l[3], "Saving...")
check("pending: not settled", SummaryLines.settled({ settlement = "pending" }), false)

l = lines("retry", 0)
check("retry: no count", l[2], "Level 1")
check("retry: wording", l[3], "Save not confirmed. Please retry.")
check("retry: not settled", SummaryLines.settled({ settlement = "retry" }), false)

l = lines("saved", 1)
check("saved: count", l[2], "Level 1 · 1 shift completed")
check("saved: wording", l[3], "Saved!")
check("saved: settled", SummaryLines.settled({ settlement = "saved" }), true)

l = lines("saved", 2)
check("saved: plural", l[2], "Level 1 · 2 shifts completed")

l = lines("session", 1)
check("session: count", l[2], "Level 1 · 1 shift completed")
check("session: wording", l[3], "Progress not saved")
check("session: settled", SummaryLines.settled({ settlement = "session" }), true)

for _, settlement in { "pending", "retry", "saved", "session" } do
	for _, line in lines(settlement, 0) do
		check(settlement .. ": never 'Rewards kept'", string.find(line, "Rewards kept", 1, true), nil)
	end
end

-- The summary model (SummaryLines.model): the XP bar runs on the real per-rank threshold;
-- before the save has the shift it shows the award as a labelled projection from the profile
-- as it stands (Astra r17 R17-06); the completed day comes from the receipt.
local function snap(settlement: string?, recorded: boolean, profileXp: number?, earned: number): any
	return {
		xp = earned,
		tips = 7,
		tutorialBonus = 0,
		settlement = settlement,
		recorded = recorded,
		day = 3,
		completedShiftDay = 3,
		customers = { { status = "served" }, { status = "served" }, { status = "waiting" } },
		profile = { rank = 1, shiftsCompleted = if recorded then 3 else 2, xp = profileXp },
	}
end

local m = SummaryLines.model(snap("pending", false, 40, 30), 100)
check("model pending: day from receipt", m.day, 3)
check("model pending: served", m.served, 2)
check("model pending: no results, no guests", #m.guests, 0)
do
	-- The day's guests: only served ones with a result, in the order they came, with their
	-- grade and everything they paid.
	local s2 = snap("saved", true, 70, 30)
	s2.customers = {
		{ id = 4, status = "served", look = "friend:12", name = "Ada", result = { overall = 93, tip = 11, jarCoins = 1, perkCoins = 2, dayCoins = 3 } },
		{ id = 5, status = "waiting", look = "pool:2", name = "Bo" },
		{ id = 6, status = "served", look = "pool:3", name = "Cy", result = { overall = 49.6, tip = 0 } },
		{ id = 7, status = "served", look = "pool:4", name = "Di" },
	}
	local g = SummaryLines.model(s2, 100).guests
	check("guests: served ones with a result", #g, 2)
	check("guests: served count is unchanged", SummaryLines.model(s2, 100).served, 3)
	check("guests: in the order they came", g[1].id == 4 and g[2].id == 6, true)
	check("guests: the look and the name", g[1].look == "friend:12" and g[1].name == "Ada", true)
	check("guests: the grade", g[1].grade, 93)
	check("guests: a part grade rounds", g[2].grade, 50)
	check("guests: everything paid", g[1].coins, 17)
	check("guests: nothing paid is nothing", g[2].coins, 0)
end
check("model pending: coins", m.coins, 7)
check("model pending: xp earned", m.xpEarned, 30)
check("model pending: bar not counted", m.bar and m.bar.counted, false)
check("model pending: bar projected", m.bar and m.bar.projected, true)
check("model pending: from saved xp", m.bar and m.bar.fromXp, 40)
check("model pending: to saved + earned", m.bar and m.bar.toXp, 70)
check("model pending: shows the projection", m.bar and m.bar.into, 70)
check("model pending: confirmed part solid", m.bar and m.bar.solidFraction, 0.4)
check("model pending: need = xpPerRank", m.bar and m.bar.need, 100)
check("model pending: caption says projected", m.xpCaption, "Projected: 70 / 100 XP to Level 2")
check("model pending: standby", m.action.mode, "standby")
check("model pending: standby says wait", m.action.label, "Please wait")
check("model pending: xp label pending", m.xpLabel, "+30 XP · save pending")
check("model pending: one status", m.status, "Saving...")
check("model pending: tone", m.tone, "pending")
check("model pending: no shop until the payout is recorded", m.shopOpen, false)

m = SummaryLines.model(snap("saved", true, 70, 30), 100)
check("model saved: bar counted", m.bar and m.bar.counted, true)
check("model saved: not a projection", m.bar and m.bar.projected, false)
check("model saved: all solid", m.bar and m.bar.solidFraction, 0.7)
check("model saved: into", m.bar and m.bar.into, 70)
check("model saved: fraction", m.bar and m.bar.fraction, 0.7)
check("model saved: from", m.bar and m.bar.fromXp, 40)
check("model saved: to", m.bar and m.bar.toXp, 70)
check("model saved: no rank up", m.bar and m.bar.rankUp, false)
check("model saved: caption", m.xpCaption, "70 / 100 XP to Level 2")
check("model saved: ready", m.action.mode, "ready")
check("model saved: label", m.action.label, "Next Day")
check("model saved: the shop can open", m.shopOpen, true)
check("model saved: xp label plain", m.xpLabel, "+30 XP")
check("model saved: tone", m.tone, "saved")

m = SummaryLines.model(snap("saved", true, 120, 30), 100)
check("model rank up: rank", m.rank, 2)
check("model rank up: flag", m.bar and m.bar.rankUp, true)
check("model rank up: into", m.bar and m.bar.into, 20)
check("model rank up: caption", m.xpCaption, "20 / 100 XP to Level 3")

m = SummaryLines.model(snap("saved", true, 70, 30), 50)
check("model threshold follows config: rank", m.rank, 2)
check("model threshold follows config: need", m.bar and m.bar.need, 50)

m = SummaryLines.model(snap("retry", false, 40, 30), 100)
check("model retry: action", m.action.mode, "retry")
check("model retry: label", m.action.label, "Retry save")
check("model retry: not counted", m.bar and m.bar.counted, false)
check("model retry: tone", m.tone, "warn")
check("model retry: xp label pending", m.xpLabel, "+30 XP · save pending")
check("model retry: still a projection", m.bar and m.bar.projected, true)
check("model retry: no shop", m.shopOpen, false)

m = SummaryLines.model(snap("session", true, 70, 30), 100)
check("model session: ready", m.action.mode, "ready")
check("model session: Next Day", m.action.label, "Next Day")
check("model session: the shop can open (the session wallet holds the payout)", m.shopOpen, true)
check("model session: tone", m.tone, "warn")
check("model session: status", m.status, "Progress not saved")
check("model session counted: xp label plain", m.xpLabel, "+30 XP")
m = SummaryLines.model(snap("session", false, 40, 30), 100)
check("model session uncounted: xp label", m.xpLabel, "+30 XP · not saved")

m = SummaryLines.model(snap("saved", true, 0, 0), 100)
check("model zero: fraction", m.bar and m.bar.fraction, 0)
check("model zero: caption", m.xpCaption, "0 / 100 XP to Level 2")

-- No profile XP or no threshold: text only, no bar and no invented denominator.
m = SummaryLines.model(snap("saved", true, nil, 30), 100)
check("model no xp: no bar", m.bar, nil)
check("model no xp: no caption", m.xpCaption, nil)
check("model no xp: rank from profile", m.rank, 1)
m = SummaryLines.model(snap("saved", true, 70, 30), nil)
check("model no threshold: no bar", m.bar, nil)

-- Older snapshots without a day: the save's count, which holds the shift once recorded.
local old = snap("pending", false, 40, 30)
old.day, old.completedShiftDay = nil, nil
check("model day fallback pending", SummaryLines.model(old, 100).day, 3)
old = snap("saved", true, 70, 30)
old.day, old.completedShiftDay = nil, nil
check("model day fallback saved", SummaryLines.model(old, 100).day, 3)

-- Zero XP earned: no qualifier while pending, nothing projected.
m = SummaryLines.model(snap("pending", false, 40, 0), 100)
check("model pending zero: xp label", m.xpLabel, "+0 XP")
check("model pending zero: no projection", m.bar and m.bar.projected, false)
check("model pending zero: plain caption", m.xpCaption, "40 / 100 XP to Level 2")

-- A pending award across a threshold: the projected rank is labelled, the confirmed part
-- belongs to the old rank (none of the new rank is confirmed), no "Level up!" before the save.
m = SummaryLines.model(snap("pending", false, 80, 50), 100)
check("projected rank-up: rank", m.bar and m.bar.rank, 2)
check("projected rank-up: base rank", m.bar and m.bar.baseRank, 1)
check("projected rank-up: flagged", m.bar and m.bar.rankUp, true)
check("projected rank-up: nothing solid in the new rank", m.bar and m.bar.solidFraction, 0)
check("projected rank-up: caption", m.xpCaption, "Projected: 30 / 100 XP to Level 3")
do
	local bar = m.bar :: any
	local text, small = SummaryLines.rankText(bar, 2, true, false)
	check("projected rank-up: rank words", text, "Projected Level 2")
	check("projected rank-up: qualifier style", small, true)
	text = SummaryLines.rankText(bar, 1, false, false)
	check("projected rank-up: before the threshold", text, "Level 1")
	text = SummaryLines.rankText(bar, 1, false, true)
	check("projected, tight layout: qualifier kept without a caption", text, "Projected Level 1")
	check("projected rank-up: never 'Level up!'", string.find(SummaryLines.rankText(bar, 2, true, true), "Level up", 1, true), nil)
end
m = SummaryLines.model(snap("saved", true, 130, 50), 100)
do
	local bar = m.bar :: any
	check("accepted rank-up: rank words final", (SummaryLines.rankText(bar, 2, true, false)), "Level 2 · Level up!")
	check("accepted rank-up: while filling", (SummaryLines.rankText(bar, 2, false, false)), "Level 2")
	check("accepted rank-up: tight unchanged", (SummaryLines.rankText(bar, 2, true, true)), "Level 2 · Level up!")
	check("caption at any point", SummaryLines.caption(bar, 1, 0.905), "90 / 100 XP to Level 2")
end

-- The refresh key: any shown amount changes it, even with the same save wording.
do
	local a = snap("pending", false, 40, 30)
	a.shiftId = "K"
	a.tutorialBonus = 25
	local b = table.clone(a)
	check("receipt key: same snapshot, same key", SummaryLines.receiptKey(a), SummaryLines.receiptKey(b))
	b.tutorialBonus = 0
	check("receipt key: corrected bonus, same status", SummaryLines.receiptKey(a) ~= SummaryLines.receiptKey(b), true)
	b = table.clone(a)
	b.xp = 25
	check("receipt key: corrected award", SummaryLines.receiptKey(a) ~= SummaryLines.receiptKey(b), true)
	b = table.clone(a)
	b.tips = 9
	check("receipt key: corrected coins", SummaryLines.receiptKey(a) ~= SummaryLines.receiptKey(b), true)
	b = table.clone(a)
	b.settlement = "saved"
	check("receipt key: save result", SummaryLines.receiptKey(a) ~= SummaryLines.receiptKey(b), true)
end

-- Play-once presentation cues (motion brief rule 1): keyed by shift, outside the UI.
local state = {}
local clock = 0
local function cue(settlement: string, recorded: boolean, id: string): any
	local sn = snap(settlement, recorded, if recorded then 70 else 40, 30)
	sn.shiftId = id
	clock += 1
	return SummaryLines.presentation(state, sn, 100, clock)
end
local c = cue("pending", false, "A")
check("cue first: reason", c.reason, "first")
check("cue first: reveal", c.revealEarnings, true)
check("cue first pending: xp moves as a projection", c.advanceXp, true)
check("cue first pending: nothing to confirm", c.confirmXp, false)
c = cue("pending", false, "A")
check("cue repeat pending: rebuild", c.reason, "rebuild")
check("cue repeat pending: no reveal", c.revealEarnings, false)
check("cue repeat pending: no fill", c.advanceXp, false)
c = cue("retry", false, "A")
check("cue retry: rebuild", c.reason, "rebuild")
c = cue("saved", true, "A")
check("cue saved: settled", c.reason, "settled")
check("cue saved: locks in once", c.confirmXp, true)
check("cue saved: no replayed fill", c.advanceXp, false)
check("cue saved: no second reveal", c.revealEarnings, false)
c = cue("saved", true, "A")
check("cue duplicate saved: rebuild", c.reason, "rebuild")
check("cue duplicate saved: no second lock-in", c.confirmXp, false)
c = cue("saved", true, "B")
check("cue new shift saved at once: first", c.reason, "first")
check("cue new shift saved at once: reveal", c.revealEarnings, true)
check("cue new shift saved at once: advance", c.advanceXp, true)
check("cue new shift saved at once: nothing to confirm later", c.confirmXp, false)
c = cue("saved", true, "B")
check("cue resize after: rebuild", c.reason, "rebuild")
check("cue resize after: no advance", c.advanceXp, false)

-- The save line's landing (Lawson 2026-10-28): once, when the save is first seen saved; a
-- rebuilt card keeps the moment it landed; a later wait or retry starts it over.
c = cue("pending", false, "C")
check("save cue pending: not landed", c.saveFresh, false)
check("save cue pending: no moment", c.savedAt, nil)
c = cue("saved", true, "C")
check("save cue lands: fresh", c.saveFresh, true)
local landedAt = c.savedAt
check("save cue lands: at the caller's clock", landedAt, clock)
c = cue("saved", true, "C")
check("save cue rebuild: not fresh again", c.saveFresh, false)
check("save cue rebuild: same moment", c.savedAt, landedAt)
c = cue("retry", false, "D")
check("save cue failed: not landed", c.saveFresh, false)
c = cue("pending", false, "D")
check("save cue retrying: not landed", c.savedAt, nil)
c = cue("saved", true, "D")
check("save cue after a retry: lands once", c.saveFresh, true)
c = cue("saved", true, "E")
check("save cue saved at once: first and fresh", c.reason == "first" and c.saveFresh, true)
c = cue("session", true, "F")
check("save cue session: never lands", c.saveFresh or c.savedAt ~= nil, false)

-- A correction mid-fill (Astra r18 M18-01): which changes move the fill's span.
local pend = SummaryLines.bar(0, 130, false, 100)
local corrected = SummaryLines.bar(0, 40, false, 100)
local accepted = SummaryLines.bar(130, 130, true, 100)
check("same fill: itself", SummaryLines.sameFill(pend, pend), true)
check("same fill: a downward correction across Level 2 moves it", SummaryLines.sameFill(pend, corrected), false)
check("same fill: the projection accepted at the same numbers does not", SummaryLines.sameFill(pend, accepted), true)
check("same fill: rank size changed", SummaryLines.sameFill(pend, SummaryLines.bar(0, 130, false, 120)), false)
check("same fill: bar gone", SummaryLines.sameFill(pend, nil), false)
check("same fill: no bar either side", SummaryLines.sameFill(nil, nil), true)
check("corrected: projected rank 1, no rank-up", string.format("%d %s", corrected.rank, tostring(corrected.rankUp)), "1 false")
check("before correction: projected rank 2", string.format("%d %s %s", pend.rank, tostring(pend.rankUp), tostring(pend.projected)), "2 true true")

-- A level changes at its level-up, not in the bar (2026-12-21): with a level-up to come the bar
-- stays on the level before it and fills to the brim; once the level is handed over the bar
-- starts it empty; a second owed level holds the bar at the next brim.
do
	local curve = { levelAt = function(xp: number): number
		return if xp >= 160 then 3 + (xp - 160) // 100 elseif xp >= 60 then 2 else 1
	end, start = function(level: number): number
		return if level <= 1 then 0 elseif level == 2 then 60 else 160 + (level - 3) * 100
	end, span = function(level: number): number
		return if level <= 1 then 60 elseif level == 2 then 100 else 100
	end }
	local held = SummaryLines.bar(77, 27, true, curve, { hold = 2 }) :: any
	check("held: stays on the level before", string.format("%d %s", held.rank, tostring(held.rankUp)), "1 false")
	check("held: full", string.format("%d/%d %.3f", held.into, held.need, held.fraction), "60/60 1.000")
	check("held: fills from where the shift began", held.fromXp, 50)
	check("held: caption reads the whole span", SummaryLines.caption(held, held.rank, held.fraction), "60 / 60 XP to Level 2")
	check("held: words name the old level", (SummaryLines.rankText(held, held.rank, true, false)), "Level 1")
	local after = SummaryLines.bar(77, 27, true, curve, { shown = 2 }) :: any
	check("handed over: the new level, from empty", string.format("%d %d %d %s", after.rank, after.fromXp, after.into, tostring(after.rankUp)), "2 60 17 false")
	check("handed over: words name the new level, without a level-up of the bar's own", (SummaryLines.rankText(after, after.rank, true, false)), "Level 2")
	local two = SummaryLines.bar(400, 377, true, curve, { hold = 3, shown = 2 }) :: any
	check("a second owed level: full on the level between", string.format("%d %d %d/%d", two.rank, two.fromXp, two.into, two.need), "2 60 100/100")
	local last = SummaryLines.bar(400, 377, true, curve, { shown = 5 }) :: any
	check("the last level handed over: from empty to where the XP stands", string.format("%d %d %d", last.rank, last.fromXp, last.into), "5 360 40")
	local early = SummaryLines.bar(30, 20, true, curve, { hold = 2 }) :: any
	check("a level not reached is not held", string.format("%d %d %d", early.rank, early.fromXp, early.into), "1 10 30")
	local plain = SummaryLines.bar(77, 27, true, curve) :: any
	check("without a stage the bar crosses as before", string.format("%d %s", plain.rank, tostring(plain.rankUp)), "2 true")
	local projected = SummaryLines.bar(50, 27, false, curve, { hold = 2 }) :: any
	check("a projection holds at the brim too", string.format("%d %d/%d %s", projected.rank, projected.into, projected.need, tostring(projected.projected)), "1 60/60 true")
end

local report = string.format("summary lines checks: %d passed, %d failed", passed, #failures)
if #failures > 0 then
	error(report .. "\n" .. table.concat(failures, "\n"))
end
return report
