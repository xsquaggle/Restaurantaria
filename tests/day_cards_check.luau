-- Checks for the day cards (DayCards): the first week teaches, every Friday is Pizza Friday, the
-- other cards come from a deck, and each card changes a day only as it says. Pure. Run offline
-- with tests/offline/run.py, or in Studio after a sync.

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local DayCards = require(Shared.DayCards)
local Progression = require(Shared.Progression)
local Recipes = require(Shared.Recipes)

local failures = {}
local passed = 0
local function check(name: string, got: any, want: any)
	if got == want then
		passed += 1
	else
		table.insert(failures, string.format("%s: got %s, want %s", name, tostring(got), tostring(want)))
	end
end

local function idOf(day: number, recipes: number?): string
	local card = DayCards.forDay(day, recipes or 7)
	return if card then card.id else "-"
end

local week = {}
for day = 1, 7 do
	week[day] = idOf(day)
end
check("first week", table.concat(week, " "), "- - - rainy friday - -")
check("day 0 and before", idOf(0) .. idOf(-3), "--")

local drawn, fridays, weekends, same = {}, true, true, true
for day = 8, 7 * 40 do
	local weekday = (day - 1) % 7 + 1
	if weekday == DayCards.FRIDAY then
		fridays = fridays and idOf(day) == "friday"
	elseif weekday <= DayCards.DRAWN then
		table.insert(drawn, idOf(day))
	else
		weekends = weekends and idOf(day) == "-"
	end
	same = same and idOf(day) == idOf(day)
end
check("every Friday", fridays, true)
check("weekends plain for now", weekends, true)
check("a day again is the same", same, true)
local n, apart, known, dealt = #DayCards.Deck, true, true, true
for i, id in drawn do
	known = known and DayCards.ById[id] ~= nil and id ~= "friday"
	apart = apart and id ~= drawn[i - 1]
end
for from = 1, #drawn - n + 1, n do
	local seen = {}
	for i = from, from + n - 1 do
		dealt = dealt and not seen[drawn[i]]
		seen[drawn[i]] = true
	end
end
check("drawn cards are known", known, true)
check("no card two drawn days running", apart, true)
check("every card before any comes back", dealt, true)

-- With one pizza on the menu there is no newest one.
local lonely = true
for day = 8, 120 do
	lonely = lonely and idOf(day, 1) ~= "newest"
end
check("one recipe: never New on the menu", lonely, true)

-- Guests, patience, arrivals.
local C = DayCards.ById
local times = Config.Shift.arrivals
check("plain: guests", DayCards.guests(nil, 3, 6), 3)
check("Friday: one more", DayCards.guests(C.friday, 3, 6), 4)
check("Friday: never past the arrival list", DayCards.guests(C.friday, 6, 6), 6)
local most = Config.Shift.customerCount
for _, u in Progression.Upgrades do
	most += u.effect.guests or 0
end
for _, p in Progression.Perks do
	most += (p.effect.guests or 0) * p.cap
end
check("Friday: its extra guest comes at every upgrade", DayCards.guests(C.friday, most, #Config.Shift.arrivals), most + 1)
check("quiet: one fewer", DayCards.guests(C.quiet, 3, 6), 2)
check("quiet: never none", DayCards.guests(C.quiet, 1, 6), 1)
check("plain: patience", DayCards.patience(nil, 150), 150)
check("rainy: 20 s more", DayCards.patience(C.rainy, 150), 170)
check("heatwave: a fifth less", DayCards.patience(C.heat, 150), 120)
for id, card in C do
	local rising = true
	for i = 2, #times do
		rising = rising and DayCards.arrival(card, times, i) > DayCards.arrival(card, times, i - 1)
	end
	check(id .. ": guests arrive one after another", rising, true)
	check(id .. ": named, with a line", #card.name > 0 and #card.line > 0 and card.id == id, true)
end
check("rush: twice as fast", DayCards.arrival(C.rush, times, 3), times[3] / 2)
check("team: three within seconds", DayCards.arrival(C.team, times, 3) - DayCards.arrival(C.team, times, 1), 4)
check("team: the fourth as usual", DayCards.arrival(C.team, times, 4), times[4])

-- Orders.
local menu = Recipes.all()
local function plain(i: number): any
	return Recipes.dayOrder(menu, 12, i)
end
local function words(o: any): string
	return o.recipe .. "/" .. o.bake .. "/" .. o.slices
end
check("plain: the day's own order", words(DayCards.order(nil, menu, 2, plain)), words(plain(2)))
check("well-done: the bake only", words(DayCards.order(C.welldone, menu, 2, plain)), plain(2).recipe .. "/well/" .. plain(2).slices)
check("big slices", DayCards.order(C.big, menu, 3, plain).slices, 4)
check("party cut", DayCards.order(C.party, menu, 3, plain).slices, 8)
check("newest", DayCards.order(C.newest, menu, 1, plain).recipe, menu[#menu])
check("team: the same order for three", words(DayCards.order(C.team, menu, 3, plain)), words(plain(1)))
check("team: the fourth has their own", words(DayCards.order(C.team, menu, 4, plain)), words(plain(4)))

-- Pay: beside the order's own coins, never in place of them.
local function pay(card: any, tip: number, grade: number, xp: number): string
	local coins, gained = DayCards.pay(card, tip, grade, xp)
	return coins .. "/" .. gained
end
check("plain: nothing added", pay(nil, 11, 95, 9), "0/9")
check("Friday: 2 coins", pay(C.friday, 11, 40, 4), "2/4")
check("quiet: 90 doubles the order's coins", pay(C.quiet, 11, 90, 9), "11/9")
check("quiet: 89 does not", pay(C.quiet, 11, 89, 9), "0/9")
check("newest: half again the XP", pay(C.newest, 11, 95, 9), "0/14")

local report = string.format("day card checks: %d passed, %d failed", passed, #failures)
if #failures > 0 then
	error(report .. "\n" .. table.concat(failures, "\n"))
end
return report
