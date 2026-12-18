--!strict
-- The day card (roadmap version 2, slice 4; CONTENT.md section 7): what makes a day different.
-- One card a day, worked out from the day's number alone, so nothing is stored, the server and
-- the checks agree and a day played again is the same. It is shown before the first guest and
-- changes only what it says on it: never a grade.
--
-- EVERY NUMBER IS A PLAYTEST PROPOSAL. Off switch: Config.Shift.dayCards = false ("PLAIN DAYS").
-- Built: the cards that need no art and no new system. Not built: Mr. Crumb's Sundays, Power
-- flicker, Friends' day, Chef's choice, Market day and Late night.

local Recipes = require(script.Parent.Recipes)

local DayCards = {}

-- line: what the player reads. patience: seconds added; hurry: patience multiplied by it.
-- guests: added to the day. coins: certain coins on every pizza, beside the order's own.
-- arrivals: the arrival times multiplied by it. team: the first three arrive together with one
-- order. bake, slices: every order's. newest: every order is the menu's newest pizza. xp: the
-- orders' XP multiplied by it. ninety: an order graded 90 or better pays its own coins this
-- many times.
export type Card = {
	id: string,
	name: string,
	line: string,
	coinWord: string, -- in the receipt's coin line: "+3 rush hour"
	patience: number?,
	hurry: number?,
	guests: number?,
	coins: number?,
	arrivals: number?,
	team: boolean?,
	bake: string?,
	slices: number?,
	newest: boolean?,
	xp: number?,
	ninety: number?,
}

DayCards.ById = {
	rainy = { id = "rainy", name = "Rainy day", line = "Nobody is in a hurry to leave. Guests wait 20 seconds longer.", coinWord = "rainy day", patience = 20 },
	friday = { id = "friday", name = "Pizza Friday", line = "One more guest today, and 2 more coins for every pizza.", coinWord = "Pizza Friday", guests = 1, coins = 2 },
	rush = { id = "rush", name = "Rush hour", line = "Guests arrive twice as fast. 3 more coins for every pizza.", coinWord = "rush hour", arrivals = 0.5, coins = 3 },
	welldone = { id = "welldone", name = "Well-done day", line = "Everyone wants it well done. 1 more coin for every pizza.", coinWord = "well-done day", bake = "well", coins = 1 },
	team = { id = "team", name = "Team night", line = "Three friends walk in together and order the same pizza.", coinWord = "team night", team = true },
	newest = { id = "newest", name = "New on the menu", line = "Everyone wants your newest pizza. Half again the XP.", coinWord = "new on the menu", newest = true, xp = 1.5 },
	big = { id = "big", name = "Big slices", line = "Every pizza is cut in 4.", coinWord = "big slices", slices = 4 },
	party = { id = "party", name = "Party cut", line = "Every pizza is cut in 8.", coinWord = "party cut", slices = 8 },
	quiet = { id = "quiet", name = "Quiet day", line = "One guest fewer. A pizza graded 90 or better pays double.", coinWord = "quiet day", guests = -1, ninety = 2 },
	heat = { id = "heat", name = "Heatwave", line = "Patience melts a little faster. 4 more coins for every pizza.", coinWord = "heatwave", hurry = 0.8, coins = 4 },
} :: { [string]: Card }

-- Dealt on the first four days of every week but the first; a deck, so none comes back until
-- the rest have been seen.
DayCards.Deck = { "rush", "big", "rainy", "welldone", "newest", "quiet", "team", "heat", "party" }
-- The first week teaches: the tutorial, two plain days, then one gentle card and one Friday.
DayCards.FirstWeek = { [4] = "rainy", [5] = "friday" } :: { [number]: string }
DayCards.DRAWN = 4
DayCards.FRIDAY = 5

-- The card of day `day` for a menu of `recipes` pizzas; nil on a plain day (weekends for now).
function DayCards.forDay(day: number, recipes: number): Card?
	local week, weekday = (day - 1) // 7, (day - 1) % 7 + 1
	local id: string? = nil
	if day < 1 then
		return nil
	elseif week == 0 then
		id = DayCards.FirstWeek[day]
	elseif weekday == DayCards.FRIDAY then
		id = "friday"
	elseif weekday <= DayCards.DRAWN then
		local n = #DayCards.Deck
		local at = (week - 1) * DayCards.DRAWN + weekday - 1
		local round = at // n
		local order = Recipes.shuffled(n, 5000 + round)
		if round > 0 and order[1] == Recipes.shuffled(n, 4999 + round)[n] then
			order[1], order[2] = order[2], order[1]
		end
		id = DayCards.Deck[order[at % n + 1]]
	end
	local card = if id then DayCards.ById[id] else nil
	-- The newest pizza is news only with something to compare it with.
	if card and card.newest and recipes < 2 then
		return nil
	end
	return card
end

-- The day's guests, patience and arrival times with the card's changes.
function DayCards.guests(card: Card?, count: number, most: number): number
	return math.clamp(count + (if card then card.guests or 0 else 0), 1, most)
end

function DayCards.patience(card: Card?, seconds: number): number
	return if card then seconds * (card.hurry or 1) + (card.patience or 0) else seconds
end

-- Guest i's arrival, in seconds after the day starts, from the plain times.
function DayCards.arrival(card: Card?, times: { number }, i: number): number
	if card and card.team and i <= 3 then
		return times[1] + (i - 1) * 2
	end
	return times[i] * (if card then card.arrivals or 1 else 1)
end

-- Order i as the card asks for it. order(i): the plain day's.
type Order = { recipe: string, bake: string, slices: number }
function DayCards.order(card: Card?, menu: { string }, i: number, order: (number) -> Order): Order
	local o = order(if card and card.team and i <= 3 then 1 else i)
	if not card then
		return o
	end
	return {
		recipe = if card.newest then menu[#menu] else o.recipe,
		bake = card.bake or o.bake,
		slices = card.slices or o.slices,
	}
end

-- The card's certain coins for one pizza, and its XP. tip: the order's own coins; grade: its
-- grade, which the card never changes.
function DayCards.pay(card: Card?, tip: number, grade: number, xp: number): (number, number)
	if not card then
		return 0, xp
	end
	local coins = card.coins or 0
	if card.ninety and grade >= 90 then
		coins += tip * (card.ninety - 1)
	end
	return coins, math.floor(xp * (card.xp or 1) + 0.5)
end

return DayCards
