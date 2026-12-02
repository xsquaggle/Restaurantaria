-- Checks for the serve payoff's timeline and values (ServeSequence, Lawson 2026-12-02): the
-- receipt's grade ring (one value for the arc, its colour and the number; Astra's angles and
-- colour stops; the number's contrast), the specs in order with Saved sauce only when awarded,
-- the coin beats (at most four, ending on the exact payout), the reveal order and the hold,
-- and reduced motion. Run offline with tests/offline/run.py or from the Studio command bar
-- after a sync. Numbers only: the motion itself is for Lawson to judge in play.

local Client = game:GetService("StarterPlayer").StarterPlayerScripts.Client
local ServeSequence = require(Client.ServeSequence)
local ResultLines = require(Client.ResultLines)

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
	local ok = math.abs(got - want) <= (tol or 1e-6)
	check(name, ok, true)
	if not ok then
		table.insert(failures, string.format("  (%s: %.6f vs %.6f)", name, got, want))
	end
end
local function hex(c: { number }): string
	return string.format("#%02X%02X%02X", math.round(c[1]), math.round(c[2]), math.round(c[3]))
end

------------------------------------------------------------------------------------------
-- The ring: Astra's angles, colour stops and the number's contrast.

near("42% stops at 151.2 degrees", ServeSequence.angle(42), 151.2)
near("78% stops at 280.8 degrees", ServeSequence.angle(78), 280.8)
near("100% closes the ring", ServeSequence.angle(100), 360)
near("0% shows no arc", ServeSequence.angle(0), 0)
near("past 100 stays closed", ServeSequence.angle(120), 360)
check("hue at 0: brick red", hex(ServeSequence.hue(0)), "#A03730")
check("hue at 48: burnt orange", hex(ServeSequence.hue(48)), "#B94B29")
check("hue at 65: ochre", hex(ServeSequence.hue(65)), "#B9761D")
check("hue at 78: olive-gold", hex(ServeSequence.hue(78)), "#968425")
check("hue at 90: leaf green", hex(ServeSequence.hue(90)), "#2C8248")
check("hue at 100: finishing green", hex(ServeSequence.hue(100)), "#227643")
-- Between stops the colour moves smoothly (no jump of more than a few levels a point).
local worst = 0
for v = 1, 100 do
	local a, b = ServeSequence.hue(v - 1), ServeSequence.hue(v)
	for i = 1, 3 do
		worst = math.max(worst, math.abs(a[i] - b[i]))
	end
end
check("hue changes smoothly point to point", worst < 10, true)
-- The number reads on the ring's light centre at every grade (4.5:1 asked).
local lowest = math.huge
for v = 0, 100 do
	lowest = math.min(lowest, ServeSequence.contrast(ServeSequence.ink(v), ServeSequence.CENTRE))
end
check("number contrast >= 4.5:1 at every grade", lowest >= 4.5, true)
-- ...and stays the ring's own colour where that already reads (brick red at 0).
check("ink at 0 is the hue itself", hex(ServeSequence.ink(0)), hex(ServeSequence.hue(0)))
-- The contrast measure itself: black on white is 21:1.
near("contrast black/white", ServeSequence.contrast({ 0, 0, 0 }, { 255, 255, 255 }), 21, 1e-3)

-- One value: the count rises from 0 to exactly the grade, whole numbers, never down.
for _, grade in { 0, 1, 42, 78, 100 } do
	local last, steady = -1, true
	for i = 0, 70 do
		local v = ServeSequence.shown(grade, i * 0.01, 0.7)
		if v < last or v ~= math.floor(v) or v > grade then
			steady = false
		end
		last = v
	end
	check(string.format("count to %d rises in whole numbers", grade), steady, true)
	check(string.format("count to %d ends on the grade", grade), ServeSequence.shown(grade, 0.7, 0.7), grade)
	check(string.format("count to %d starts at 0", grade), ServeSequence.shown(grade, 0, 0.7), 0)
end
check("count slows down (half the grade before half the time)", ServeSequence.shown(100, 0.35, 0.7) > 50, true)

------------------------------------------------------------------------------------------
-- The specs: Make, Bake, Cut, Service, then Saved sauce only when awarded.

local function part(score: number, notes: { string }?): any
	return { score = score, notes = notes or {} }
end
local function result(over: { [string]: any }): any
	local r = { join = "split", overall = 42, tip = 4, wait = part(40), make = part(80), bake = part(0), cut = part(0) }
	for k, v in over do
		r[k] = v
	end
	return r
end
-- Astra's recorded example: Marta 42%, +4 coins, Make 80, Bake 0, Cut 0, Service 40, Saved sauce +2.
local marta = ResultLines.model(result({ bonus = 2, bonusLine = "Saved sauce +2" }), "Marta")
local rows = ServeSequence.rows(marta)
local names = {}
for _, r in rows do
	table.insert(names, r.name .. " " .. r.value)
end
check("Marta's specs in order", table.concat(names, " | "), "Make 80 | Bake 0 | Cut 0 | Service 40 | Saved sauce +2")
check("saved sauce is the bonus row", rows[5].kind, "bonus")
check("zero scores shown", rows[2].value, "0")
local plain = ServeSequence.rows(ResultLines.model(result({}), "Bo"))
check("no saved sauce without the award", #plain, 4)
check("last row is Service without the award", plain[4].name, "Service")
local older = ServeSequence.rows(ResultLines.model(result({ join = "average" }), "Cy"))
check("average join: Wait first, no Service row", older[1].name .. "/" .. older[#older].name, "Wait/Cut")
check("coin wording", ServeSequence.coinText(4) .. "," .. ServeSequence.coinText(1) .. "," .. ServeSequence.coinText(0), "+4 coins,+1 coin,+0 coins")

------------------------------------------------------------------------------------------
-- The timeline: order of the reveal, the beats, the hold, the exit.

local T = ServeSequence.T
local tl = ServeSequence.timeline(5, 4, false, 0)
check("receipt comes in first", tl.enter, 0)
check("ring starts after the entry has begun", tl.ringAt > tl.enter and tl.ringAt < T.enter + 0.01, true)
local inOrder = true
for i = 2, #tl.rows do
	if tl.rows[i] <= tl.rows[i - 1] then
		inOrder = false
	end
end
check("five specs, one by one in order", #tl.rows == 5 and inOrder, true)
check("specs start while the grade counts", tl.rows[1] > tl.ringAt and tl.rows[1] < tl.ringEnd, true)
check("four coins: four clinks", #tl.beats, 4)
check("four coins: one more each beat", table.concat(tl.beatShown, ","), "1,2,3,4")
check("coins end on the payout", ServeSequence.coinsAt(tl, tl.gone), 4)
check("no coins before the first clink", ServeSequence.coinsAt(tl, tl.beats[1] - 0.01), 0)
local big = ServeSequence.timeline(5, 33, false, 0)
check("a large payout still clinks at most four times", #big.beats, T.maxBeats)
check("a large payout ends on the exact amount", big.beatShown[#big.beatShown], 33)
local rising = true
for i = 2, #big.beatShown do
	if big.beatShown[i] <= big.beatShown[i - 1] then
		rising = false
	end
end
check("each clink shows more coins", rising, true)
local none = ServeSequence.timeline(4, 0, false, 0)
check("no coins: no clink", #none.beats, 0)
check("no coins: the chip still shows +0", ServeSequence.coinsAt(none, none.gone), 0)
check("one coin: one clink", #ServeSequence.timeline(4, 1, false, 0).beats, 1)
check("note after the last spec", tl.note > tl.rows[#tl.rows], true)
check("stamp after the grade lands", tl.stamp >= tl.ringEnd, true)
check("stamp after the last clink", tl.stamp >= tl.beats[#tl.beats], true)
check("stamp after the note", tl.stamp >= tl.note, true)
-- Lawson: "all within just a second or two". Everything is on the receipt by about 1.3 s,
-- it holds still at least a second, and it has gone by 3 s.
check("everything landed by 1.3 s", tl.stamped <= 1.3, true)
check("holds still at least 1 s", tl.exit - tl.stamped >= 1, true)
check("gone by 3 s", tl.gone <= 3, true)
near("exit is a short slide", tl.gone - tl.exit, T.exit)
-- A lead (the customer's reaction first) shifts everything, nothing else.
local led = ServeSequence.timeline(5, 4, false, 0.5)
near("lead shifts the entry", led.enter, 0.5)
near("lead shifts the stamp", led.stamp - tl.stamp, 0.5)
near("lead shifts the exit", led.gone - tl.gone, 0.5)
-- Reduced motion: final values at once, one clink, gone at the same moment as the moving one.
local still = ServeSequence.timeline(5, 4, true, 0)
check("reduced: specs all at once", still.rows[1] == 0 and still.rows[5] == 0, true)
check("reduced: one clink", #still.beats, 1)
check("reduced: shows the full payout", still.beatShown[1], 4)
near("reduced: leaves when the moving one does", still.exit, tl.exit)
check("reduced: nothing counts", still.ringEnd, still.ringAt)
check("reduced, no coins: silent", #ServeSequence.timeline(5, 0, true, 0).beats, 0)

-- The settle for Take order after the automatic return matches Serve's own.
check("take guard as long as Serve's settle", T.takeGuard, require(Client.ServeGate).SETTLE)
check("reopened receipt stays", ServeSequence.REOPENED_STAYS, true)

local report = string.format("serve sequence checks: %d passed, %d failed", passed, #failures)
if #failures > 0 then
	error(report .. "\n" .. table.concat(failures, "\n"))
end
return report
