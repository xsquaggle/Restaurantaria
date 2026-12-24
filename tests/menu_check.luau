-- Checks for the unlocked-recipe menu in ReplicatedStorage.Shared.Recipes (orders and trays
-- follow a save's unlocked recipes). Run from the Studio command bar (or the Studio MCP in
-- Edit mode) after a sync; returns a report and errors if any case fails.

local Shared = game:GetService("ReplicatedStorage").Shared
local Recipes = require(Shared.Recipes)
local Config = require(Shared.Config)

local failures, lines = 0, {}
local function check(name: string, ok: boolean, detail: string?)
	if not ok then
		failures += 1
	end
	table.insert(lines, (if ok then "ok   " else "FAIL ") .. name .. (if detail then "  " .. detail else ""))
end

check("starting recipes are cheese only", #Recipes.Starting == 1 and Recipes.Starting[1] == "cheese")
check("mixed orders off by default", Config.Dev.mixedOrders == false)

-- A cheese-only menu: every order is cheese and keeps ShiftOrders' doneness and slices.
local all = true
local seen = {}
for i = 1, #Recipes.ShiftOrders * 2 do
	local o = Recipes.menuOrder(Recipes.Starting, i)
	local def = Recipes.ShiftOrders[((i - 1) % #Recipes.ShiftOrders) + 1]
	all = all and o.recipe == "cheese" and o.bake == def.bake and o.slices == def.slices
	table.insert(seen, string.format("%s/%s/%d", o.recipe, o.bake, o.slices))
end
check("cheese menu: cheese orders with the scripted doneness and slices", all, table.concat(seen, " ", 1, #Recipes.ShiftOrders))
check("cheese menu needs no trays", #Recipes.ingredientsFor(Recipes.Starting) == 0)

-- The full menu reproduces the scripted mixed shift exactly.
local same = true
for i, def in Recipes.ShiftOrders do
	local o = Recipes.menuOrder(Recipes.all(), i)
	same = same and o.recipe == def.recipe and o.bake == def.bake and o.slices == def.slices
end
check("full menu = scripted mixed orders", same)
check("full menu uses every tray", #Recipes.ingredientsFor(Recipes.all()) == #Recipes.IngredientOrder)

-- A later menu: locked recipes are replaced in turn by unlocked ones, nothing locked appears.
local menu = { "cheese", "pepperoni" }
local onlyMenu = true
for i = 1, 12 do
	onlyMenu = onlyMenu and table.find(menu, Recipes.menuOrder(menu, i).recipe) ~= nil
end
check("cheese + pepperoni menu stays on the menu", onlyMenu)
local trays = Recipes.ingredientsFor(menu)
check("cheese + pepperoni needs the pepperoni tray only", #trays == 1 and trays[1] == "pepperoni", table.concat(trays, ","))

check("known() drops unknown ids and repeats, keeps list order", table.concat(Recipes.known({ "garden", "nope", "cheese", "garden" }), ",") == "cheese,garden")

-- The dealt days (dayOrder), from three recipes up. A smaller menu keeps the written list's
-- recipes; its first day is the written list itself, and every later day deals the bakes and
-- the slices (each three orders hold every bake and every slice count once; days differ).
local early, firstDay, whole, varied = true, true, true, false
for _, small in { { "cheese" }, menu } do
	for i = 1, 6 do
		local a, b, c = Recipes.dayOrder(small, 9, i), Recipes.menuOrder(small, i), Recipes.dayOrder(small, 1, i)
		early = early and a.recipe == b.recipe
		firstDay = firstDay and c.recipe == b.recipe and c.bake == b.bake and c.slices == b.slices
	end
	for day = 2, 9 do
		for three = 0, 1 do
			local bakes, slices = {}, {}
			for at = 1, 3 do
				local o = Recipes.dayOrder(small, day, three * 3 + at)
				bakes[o.bake], slices[o.slices] = true, true
			end
			whole = whole and bakes.light and bakes.regular and bakes.well and slices[4] and slices[6] and slices[8]
		end
		local a, b = Recipes.dayOrder(small, day, 1), Recipes.dayOrder(small, day + 1, 1)
		varied = varied or a.bake ~= b.bake or a.slices ~= b.slices
		local again = Recipes.dayOrder(small, day, 1)
		whole = whole and again.bake == a.bake and again.slices == a.slices
	end
end
check("one or two recipes: the written list's recipes", early)
check("one or two recipes: the first day as written", firstDay)
check("one or two recipes: every three orders hold each bake and each slice count, and a day replays the same", whole == true)
check("one or two recipes: the days differ", varied)
for size = Recipes.DEAL_FROM, #Recipes.List do
	local big = {}
	for k = 1, size do
		big[k] = Recipes.List[k].id
	end
	local newest, threes, onMenu, apart, again, deal = true, true, true, true, true, true
	local kinds: { [string]: boolean } = {}
	for day = 2, 60 do
		local days, key = {}, {}
		for i = 1, 8 do
			days[i] = Recipes.dayOrder(big, day, i)
			key[i] = days[i].recipe .. days[i].bake .. days[i].slices
			onMenu = onMenu and table.find(big, days[i].recipe) ~= nil
			local twice = Recipes.dayOrder(big, day, i)
			again = again and twice.recipe == days[i].recipe and twice.bake == days[i].bake and twice.slices == days[i].slices
			apart = apart and (i == 1 or days[i].recipe ~= days[i - 1].recipe)
		end
		kinds[table.concat(key, " ", 1, 3)] = true
		newest = newest and (days[1].recipe == big[size] or days[2].recipe == big[size] or days[3].recipe == big[size])
		for _, from in { 1, 4 } do
			local bakes, cuts = {}, {}
			for i = from, from + 2 do
				bakes[days[i].bake], cuts[days[i].slices] = true, true
			end
			threes = threes and bakes.light and bakes.regular and bakes.well and cuts[4] and cuts[6] and cuts[8] or false
		end
		local seenOnce = {}
		for i = 1, math.min(size, 8) do
			deal = deal and not seenOnce[days[i].recipe]
			seenOnce[days[i].recipe] = true
		end
	end
	local n = 0
	for _ in kinds do
		n += 1
	end
	local name = size .. " recipes: "
	check(name .. "only the menu", onMenu)
	check(name .. "the newest within the first three", newest)
	check(name .. "every bake and slice count in each three", threes)
	check(name .. "no recipe back before the others", deal)
	check(name .. "never the same twice running", apart)
	check(name .. "a day replayed is the same", again)
	-- (No level gives exactly three: level 3 goes from two recipes to four.)
	check(name .. "days differ", n >= (if size == 3 then 12 else 45), n .. " different first three orders in 59 days")
end

-- A shift's own deal (Recipes.dealOf; Lawson, 24 Dec 2026: a replayed day's orders are random
-- each time, within that day's difficulty). For every deal the day keeps what makes its
-- difficulty: the written recipes on a small menu, the newest within the first three on a large
-- one, every bake and slice count in each three, no recipe back before the others. The first day
-- stays as written, one deal replays the same, and deals differ from each other.
local ids, inRange, apartIds = {}, true, 0
for k = 1, 40 do
	local d = Recipes.dealOf(string.format("00000000-0000-0000-0000-%012d", k))
	inRange = inRange and d >= 1 and d <= 999983 and d % 1 == 0
	if not ids[d] then
		ids[d] = true
		apartIds += 1
	end
end
check("deal: a whole number from 1 to 999983", inRange)
check("deal: ids apart, deals apart", apartIds >= 38, apartIds .. " of 40")
local DEALS = 60
local function dealAt(k: number): number
	return k * 7919 + 13
end
local function count(set: { [string]: boolean }): number
	local n = 0
	for _ in set do
		n += 1
	end
	return n
end
local sameRecipes, firstWritten, wholeDealt, replays = true, true, true, true
local firstThrees: { [string]: boolean }, thirds: { [string]: boolean } = {}, {}
for _, small in { { "cheese" }, menu } do
	for k = 1, DEALS do
		local deal = dealAt(k)
		local key = {}
		for i = 1, 6 do
			local o, w, first = Recipes.dayOrder(small, 4, i, deal), Recipes.menuOrder(small, i), Recipes.dayOrder(small, 1, i, deal)
			sameRecipes = sameRecipes and o.recipe == w.recipe
			firstWritten = firstWritten and first.recipe == w.recipe and first.bake == w.bake and first.slices == w.slices
			local twice = Recipes.dayOrder(small, 4, i, deal)
			replays = replays and twice.bake == o.bake and twice.slices == o.slices
			key[i] = o.bake .. o.slices
		end
		for three = 0, 1 do
			local bakes, slices = {}, {}
			for at = 1, 3 do
				local o = Recipes.dayOrder(small, 4, three * 3 + at, deal)
				bakes[o.bake], slices[o.slices] = true, true
			end
			wholeDealt = wholeDealt and (bakes.light and bakes.regular and bakes.well and slices[4] and slices[6] and slices[8]) == true
		end
		if #small == 1 then
			firstThrees[table.concat(key, " ", 1, 3)] = true
			thirds[key[3]] = true
		end
	end
end
check("deal, one or two recipes: the written list's recipes", sameRecipes)
check("deal, one or two recipes: the first day as written", firstWritten)
check("deal, one or two recipes: every three orders hold each bake and each slice count", wholeDealt)
check("deal, one or two recipes: one deal replays the same", replays)
check("deal, one or two recipes: deals differ", count(firstThrees) >= 18, count(firstThrees) .. " different first three orders in " .. DEALS .. " deals of day 4")
-- By the day alone the third order's bake settles its slices (three pairs); a deal keeps them apart.
check("deal, one or two recipes: the third order's bake does not settle its slices", count(thirds) >= 7, count(thirds) .. " of 9 pairs")
for size = Recipes.DEAL_FROM, #Recipes.List do
	local big = {}
	for k = 1, size do
		big[k] = Recipes.List[k].id
	end
	local newest, threes, onMenu, apart, again, noBack = true, true, true, true, true, true
	local kinds: { [string]: boolean } = {}
	for k = 1, DEALS do
		local deal = dealAt(k)
		local days, key = {}, {}
		for i = 1, 8 do
			days[i] = Recipes.dayOrder(big, 12, i, deal)
			key[i] = days[i].recipe .. days[i].bake .. days[i].slices
			onMenu = onMenu and table.find(big, days[i].recipe) ~= nil
			local twice = Recipes.dayOrder(big, 12, i, deal)
			again = again and twice.recipe == days[i].recipe and twice.bake == days[i].bake and twice.slices == days[i].slices
			apart = apart and (i == 1 or days[i].recipe ~= days[i - 1].recipe)
		end
		kinds[table.concat(key, " ", 1, 3)] = true
		newest = newest and (days[1].recipe == big[size] or days[2].recipe == big[size] or days[3].recipe == big[size])
		for _, from in { 1, 4 } do
			local bakes, cuts = {}, {}
			for i = from, from + 2 do
				bakes[days[i].bake], cuts[days[i].slices] = true, true
			end
			threes = threes and (bakes.light and bakes.regular and bakes.well and cuts[4] and cuts[6] and cuts[8]) == true
		end
		local seenOnce = {}
		for i = 1, math.min(size, 8) do
			noBack = noBack and not seenOnce[days[i].recipe]
			seenOnce[days[i].recipe] = true
		end
	end
	local name = "deal, " .. size .. " recipes: "
	check(name .. "only the menu", onMenu)
	check(name .. "the newest within the first three", newest)
	check(name .. "every bake and slice count in each three", threes)
	check(name .. "no recipe back before the others", noBack)
	check(name .. "never the same twice running", apart)
	check(name .. "one deal replays the same", again)
	check(name .. "deals differ", count(kinds) >= (if size == 3 then 12 else 45), count(kinds) .. " different first three orders in " .. DEALS .. " deals of day 12")
end

local report = string.format("%d checks, %d failed\n%s", #lines, failures, table.concat(lines, "\n"))
if failures > 0 then
	error(report)
end
return report
