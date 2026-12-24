--!strict
-- Ingredients, recipes and the starter cast. `art` names the sprite set (art/manifest.json:
-- topping_<art>_1..3 on the pizza, tray_<art> in the bin) and `size` is a piece's on-pizza
-- width as a fraction of the pizza's diameter. colour/shape remain for the bake and cut
-- stations' greybox pizza until their art exists.

export type Requirement = { ingredient: string, count: number, region: string }
export type Recipe = { id: string, name: string, toppings: { Requirement } }

local Recipes = {}

Recipes.Ingredients = {
	pepperoni = { name = "Pepperoni", plural = "pepperoni", art = "pepperoni", size = 0.16, colour = Color3.fromRGB(184, 58, 42), shape = "disc" },
	mushroom = { name = "Mushroom", plural = "mushrooms", art = "mushroom", size = 0.15, colour = Color3.fromRGB(222, 205, 176), shape = "cap" },
	basil = { name = "Basil", plural = "basil leaves", art = "basil", size = 0.14, colour = Color3.fromRGB(78, 150, 58), shape = "disc" },
	olive = { name = "Olive", plural = "olives", art = "olive", size = 0.095, colour = Color3.fromRGB(52, 44, 48), shape = "ring" },
	-- One ingredient with green and red looks; colour never affects counts or grading.
	pepper = {
		name = "Bell pepper",
		short = "Pepper",
		plural = "bell peppers",
		art = "pepper",
		tray = "tray_pepper_mixed",
		variants = { "topping_pepper_1", "topping_pepper_2", "topping_pepper_3", "topping_pepper_red_1", "topping_pepper_red_2", "topping_pepper_red_3" },
		size = 0.14,
		colour = Color3.fromRGB(78, 140, 62),
		shape = "ring",
	},
}

-- Tray order on the topping counter, left to right (matches the approved reference).
Recipes.IngredientOrder = { "pepperoni", "mushroom", "basil", "olive", "pepper" }

-- Requested doneness as players read it on a ticket (Astra, 2026-10-19). Each has a live
-- label and its own icon from Astra's oven/pizza icon family, which pairs a colour with a
-- visible progression: light teal, regular green, well-done amber. Red is kept for burnt or
-- error and never marks a request. Extra well-done (orange) is pending: it has no oven target
-- or grading yet (Config.Oven.targets), so it is never offered.
Recipes.Doneness = {
	light = { label = "Light bake", short = "Light", tone = "teal", icon = "icon_bake_light" },
	regular = { label = "Regular bake", short = "Regular", tone = "green", icon = "icon_bake_regular" },
	well = { label = "Well done", short = "Well done", tone = "amber", icon = "icon_bake_well_done" },
}
Recipes.DonenessOrder = { "light", "regular", "well" }

-- Regions: "whole", "left", "right". Left/right are halves split by the vertical axis. In the
-- order levels unlock them (Progression.Unlocks), so a menu's last recipe is its newest.
Recipes.List = {
	{ id = "cheese", name = "Cheese", toppings = {} },
	{ id = "pepperoni", name = "Pepperoni", toppings = { { ingredient = "pepperoni", count = 8, region = "whole" } } },
	{ id = "pepbasil", name = "Pepperoni Basil", toppings = {
		{ ingredient = "pepperoni", count = 6, region = "whole" },
		{ ingredient = "basil", count = 4, region = "whole" },
	} },
	-- Basil alone on sauce and cheese, given the moment basil unlocks (Lawson, 1 Dec). Five
	-- leaves is a proposal.
	{ id = "margherita", name = "Margherita", toppings = { { ingredient = "basil", count = 5, region = "whole" } } },
	-- Opens with mushroom at level 4, where nothing else would (roadmap version 2, 16 Dec).
	{ id = "mushpep", name = "Mushroom Pepperoni", toppings = {
		{ ingredient = "mushroom", count = 5, region = "whole" },
		{ ingredient = "pepperoni", count = 5, region = "whole" },
	} },
	{ id = "garden", name = "Garden", toppings = {
		{ ingredient = "mushroom", count = 6, region = "whole" },
		{ ingredient = "pepper", count = 6, region = "whole" },
	} },
	{ id = "halfolive", name = "Half & Half", toppings = {
		{ ingredient = "olive", count = 6, region = "left" },
		{ ingredient = "pepperoni", count = 4, region = "right" },
	} },
} :: { Recipe }

Recipes.ById = {} :: { [string]: Recipe }
for _, recipe in Recipes.List do
	Recipes.ById[recipe.id] = recipe
end

-- The scripted order list for this scene: recipe, doneness, slice count. An order keeps its
-- doneness and slices on every save; its recipe is used only while it is unlocked
-- (Recipes.menuOrder).
Recipes.ShiftOrders = {
	{ recipe = "pepperoni", bake = "regular", slices = 8 },
	{ recipe = "garden", bake = "light", slices = 6 },
	{ recipe = "halfolive", bake = "well", slices = 4 },
	{ recipe = "cheese", bake = "regular", slices = 8 },
	{ recipe = "pepbasil", bake = "regular", slices = 6 },
	{ recipe = "pepperoni", bake = "well", slices = 4 },
}

-- Recipes a new save starts with (Lawson, 2026-10-21: new players begin with cheese pizza).
-- Each save keeps its own unlocked list (SaveService); the progression system adds to it.
-- Orders and the topping trays follow that list, so nothing is asked for before it is
-- unlocked.
Recipes.Starting = { "cheese" }

-- Known recipe ids from a list, in Recipes.List order and without repeats.
function Recipes.known(ids: { any }): { string }
	local out = {}
	for _, recipe in Recipes.List do
		if table.find(ids, recipe.id) then
			table.insert(out, recipe.id)
		end
	end
	return out
end

-- Every recipe id, for the development setting that mixes all recipes into the orders.
function Recipes.all(): { string }
	local out = {}
	for _, recipe in Recipes.List do
		table.insert(out, recipe.id)
	end
	return out
end

-- The ingredients a set of recipes uses, in tray order.
function Recipes.ingredientsFor(recipeIds: { string }): { string }
	local used = {}
	for _, id in recipeIds do
		local recipe = Recipes.ById[id]
		if recipe then
			for _, req in recipe.toppings do
				used[req.ingredient] = true
			end
		end
	end
	local out = {}
	for _, ingredient in Recipes.IngredientOrder do
		if used[ingredient] then
			table.insert(out, ingredient)
		end
	end
	return out
end

-- The i-th order of a shift whose menu is `menu` (recipe ids). The order keeps its doneness
-- and slices from ShiftOrders, and its recipe while that is on the menu. A recipe that is not
-- on the menu is replaced by the newest menu recipe this shift has not asked for yet (the menu
-- is in Recipes.List order, so the newest unlocks are last), so a fresh unlock shows up in the
-- very next shift; once every menu recipe has been asked for, the menu's recipes take turns.
function Recipes.menuOrder(menu: { string }, i: number): { recipe: string, bake: string, slices: number }
	local used: { [string]: boolean } = {}
	local recipe = menu[1]
	for j = 1, i do
		local def = Recipes.ShiftOrders[((j - 1) % #Recipes.ShiftOrders) + 1]
		if table.find(menu, def.recipe) then
			recipe = def.recipe
		else
			recipe = menu[((j - 1) % #menu) + 1]
			for k = #menu, 1, -1 do
				if not used[menu[k]] then
					recipe = menu[k]
					break
				end
			end
		end
		used[recipe] = true
	end
	local def = Recipes.ShiftOrders[((i - 1) % #Recipes.ShiftOrders) + 1]
	return { recipe = recipe, bake = def.bake, slices = def.slices }
end

-- 1..n in an order fixed by `seed` (Park-Miller steps, exact in a double), the same on every
-- server and in the checks.
function Recipes.shuffled(n: number, seed: number): { number }
	local out = table.create(n)
	for k = 1, n do
		out[k] = k
	end
	local s = (seed * 7919 + 104729) % 2147483646 + 1
	for k = n, 2, -1 do
		s = s * 16807 % 2147483647
		local j = s % k + 1
		out[k], out[j] = out[j], out[k]
	end
	return out
end

-- A shift's own deal (1..999983) from its id. ShiftService hands it to dayOrder, so a day that
-- is played again asks its orders afresh (Lawson, 24 Dec 2026: "Make replayed-day orders random
-- each time, within that day's difficulty").
function Recipes.dealOf(id: string): number
	local h = 7
	for k = 1, #id do
		h = (h * 31 + string.byte(id, k)) % 999983
	end
	return h + 1
end

-- The seed of one of a day's shuffles; `at` tells them apart (the deck's rounds from 0, the bakes
-- from 32, the slices from 48). Without a deal it is the day's own, so the day asks the same
-- orders every time (the checks, and the game until 24 Dec 2026). With one, the deal multiplies
-- the day's seed instead of being added to it: seeds a fixed step apart give shuffles that move
-- together (by the day alone, the third order's bake settles its slices: light with 6, regular
-- with 8, well with 4), and a product keeps the bakes and the slices apart.
local function seedOf(day: number, at: number, deal: number?): number
	local own = day * 64 + at
	if deal == nil or deal <= 0 then
		return own
	end
	return (deal % 999983 + 1) * (own % 1000003 * 2 + 1) % 2147483647
end

-- The i-th order of day `day` once the menu has something to choose from (three recipes, level
-- 3): the menu is dealt like a deck, so no recipe comes back before the others have been asked
-- for, the newest one is always among the first three, and each three orders hold every bake and
-- every slice count once. That is the day's difficulty, and it holds for every deal. `deal` (a
-- shift's own, Recipes.dealOf) picks which such day is asked; left out, the day alone does, and
-- a day replayed is the same. Until three recipes the early days keep the written list's recipes
-- (menuOrder) with dealt bakes and slices.
Recipes.DEAL_FROM = 3
local BAKES, SLICES = { "light", "regular", "well" }, { 4, 6, 8 }
function Recipes.dayOrder(menu: { string }, day: number, i: number, deal: number?): { recipe: string, bake: string, slices: number }
	local n = #menu
	if n < Recipes.DEAL_FROM then
		-- A small menu (the first days: cheese alone, then two pizzas) has no deck to deal. Until
		-- 23 Dec 2026 its days all followed the written list, so every one of them asked the
		-- same bakes and slices in the same order (Lawson's playthrough: "The orders feel
		-- scripted and need more randomness/variety"; found here). The recipe is still the
		-- written list's, so a fresh unlock is asked for first; the bake and the slices are
		-- dealt, as below. The first day (the tutorial's order) stays as written, whatever the deal.
		local written = Recipes.menuOrder(menu, i)
		if day <= 1 then
			return written
		end
		local three, at = (i - 1) // 3, (i - 1) % 3 + 1
		return {
			recipe = written.recipe,
			bake = BAKES[Recipes.shuffled(3, seedOf(day, 32 + three, deal))[at]],
			slices = SLICES[Recipes.shuffled(3, seedOf(day, 48 + three, deal))[at]],
		}
	end
	local last, deck = nil :: string?, {} :: { string }
	for round = 0, (i - 1) // n do
		last = deck[n]
		deck = {}
		for k, at in Recipes.shuffled(n, seedOf(day, round, deal)) do
			deck[k] = menu[at]
		end
		if round == 0 then
			local at = table.find(deck, menu[n]) :: number
			if at > 3 then
				local to = (day + (deal or 0)) % 3 + 1
				deck[at], deck[to] = deck[to], deck[at]
			end
		elseif deck[1] == last then
			deck[1], deck[2] = deck[2], deck[1]
		end
	end
	local three, at = (i - 1) // 3, (i - 1) % 3 + 1
	return {
		recipe = deck[(i - 1) % n + 1],
		bake = BAKES[Recipes.shuffled(3, seedOf(day, 32 + three, deal))[at]],
		slices = SLICES[Recipes.shuffled(3, seedOf(day, 48 + three, deal))[at]],
	}
end

Recipes.Cast = {
	{ name = "Marta", colour = Color3.fromRGB(214, 120, 96) },
	{ name = "Bo", colour = Color3.fromRGB(96, 148, 186) },
	{ name = "Ines", colour = Color3.fromRGB(150, 118, 186) },
}

return Recipes
