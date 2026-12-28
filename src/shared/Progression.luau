--!strict
-- The first earn > buy > play-again cycle (roadmap 2026-12-01, section 8): levels from XP, the
-- guaranteed unlock each level gives, the pick-one-of-three perk, and the coin shop's three
-- Order-room upgrades. Pure data and rules, shared by the server (which decides) and the client
-- (which only shows). The save keeps the choices (SaveService, format v2); every effect is
-- worked out from them here, so nothing is stored twice.
--
-- EVERY NUMBER HERE IS A PLAYTEST PROPOSAL, not approved balance ("No upgrade boost should be
-- set in stone yet": Lawson, 1 Dec). Level thresholds and the free unlocks are Lawson's
-- (00:48 UTC 2 Dec); prices are Claude's; the boosts are Lawson's examples; the perk caps and
-- what levels past 3 give are Claude's.

local Progression = {}

-- Levels: L2 at 60 total XP, L3 at 160, then every LATER_STEP more (Lawson: "100 XP between
-- levels after that").
Progression.THRESHOLDS = { 0, 60, 160 }
Progression.LATER_STEP = 100

-- Total XP at which `level` begins (level 1 at 0).
function Progression.levelStart(level: number): number
	local t = Progression.THRESHOLDS
	if level <= 1 then
		return 0
	elseif level <= #t then
		return t[level]
	end
	return t[#t] + (level - #t) * Progression.LATER_STEP
end

function Progression.levelAt(xp: number): number
	if type(xp) ~= "number" or xp ~= xp or xp < 0 then
		return 1
	end
	local t = Progression.THRESHOLDS
	for level = #t, 2, -1 do
		if xp >= t[level] and level == #t then
			return level + (xp - t[#t]) // Progression.LATER_STEP
		elseif xp >= t[level] then
			return level
		end
	end
	return 1
end

-- XP from the start of `level` to the start of the next.
function Progression.levelSpan(level: number): number
	return Progression.levelStart(level + 1) - Progression.levelStart(level)
end

-- The curve in the shape the summary's XP bar reads (SummaryLines.curveOf).
Progression.curve = table.freeze({
	levelAt = Progression.levelAt,
	start = Progression.levelStart,
	span = Progression.levelSpan,
})

-- The guaranteed unlock of each level (Lawson, 00:48 UTC 2 Dec: free and usable at once).
-- recipes are Recipes ids; topping names the new tray.
Progression.Unlocks = {
	[2] = { topping = "pepperoni", recipes = { "pepperoni" } },
	[3] = { topping = "basil", recipes = { "margherita", "pepbasil" } },
	-- Levels 4 to 6 (roadmap version 2, CONTENT.md section 2): Lawson's 2 Dec topping order, all
	-- with delivered art.
	[4] = { topping = "mushroom", recipes = { "mushpep" } },
	[5] = { topping = "pepper", recipes = { "garden" } },
	[6] = { topping = "olive", recipes = { "halfolive" } },
} :: { [number]: { topping: string, recipes: { string } } }

-- Every recipe a save at `level` has from levels (on top of Recipes.Starting).
function Progression.recipesThrough(level: number): { string }
	local out = {}
	for l = 2, level do
		local u = Progression.Unlocks[l]
		if u then
			for _, id in u.recipes do
				table.insert(out, id)
			end
		end
	end
	return out
end

-- The next level above `level` that opens a topping, and that topping; nil past the last one.
function Progression.nextUnlock(level: number): (number?, string?)
	local at: number? = nil
	for l in Progression.Unlocks do
		if l > level and (at == nil or l < at) then
			at = l
		end
	end
	return at, if at then Progression.Unlocks[at].topping else nil
end

-- What a purchase or a perk does, per pizza served (coins), per guest (patience seconds) and per
-- shift (guests). The benefit line the player reads is written from these same numbers
-- (Progression.benefit), so the offer and the applied effect can never differ (Astra Reply 24).
-- ovens: broken ovens put back to work. counts: each tray shows how many pieces the ticket still
-- needs (a kitchen help; it changes no grade). patienceShare: a share more of a guest's whole
-- patience (0.1 is a tenth), put on last, over the seconds and the day's card. tipChance and
-- tipMost: customers may leave a tip in the jar (Progression.tip): the chance of one at a perfect
-- rating, and the largest as a share of what the customer paid.
export type Effect = { coins: number?, patience: number?, guests: number?, ovens: number?, counts: boolean?, patienceShare: number?, tipChance: number?, tipMost: number? }

-- A share as the whole percent the player reads (0.1 is 10).
function Progression.percent(share: number): number
	return math.floor(share * 100 + 0.5)
end

function Progression.benefit(e: Effect): string
	if e.coins then
		return string.format("+%d coin%s per pizza", e.coins, if e.coins == 1 then "" else "s")
	elseif e.patience then
		return string.format("+%d seconds of patience", e.patience)
	elseif e.patienceShare then
		return string.format("+%d%% customer patience", Progression.percent(e.patienceShare))
	elseif e.guests then
		return string.format("+%d guest%s per shift", e.guests, if e.guests == 1 then "" else "s")
	elseif e.ovens then
		return "Bake two pizzas at once"
	elseif e.counts then
		return "Trays show what's left"
	elseif e.tipChance then
		return "Customers can leave tips"
	end
	return ""
end

-- A share of whole coins, to the nearest one (Lawson, 28 Dec 2026: "Round to nearest 1"); an
-- exact half goes down, so a tip never passes its share by more than the rounding must.
local function nearest(n: number): number
	return math.ceil(n - 0.5)
end

-- The largest tip a customer who paid `paid` coins can leave.
function Progression.largestTip(most: number, paid: number): number
	return math.max(nearest(most * paid), 0)
end

-- The tip a customer leaves in the jar, in whole coins; 0 for none. Lawson, 28 Dec 2026: "Higher
-- ratings should increase the chance of a tip, capped at 50%. A tip can be up to 75% of what the
-- customer paid; larger tips should be progressively rarer."
--  * The chance rises evenly with the order's grade: `chance` at 100, half of it at 50, none at 0.
--  * Of the sizes from one coin to the largest, each is a step rarer than the one below it: with
--    nine sizes the smallest is nine times as likely as the largest.
-- The even rise and the even steps are proposals. luck and size: two rolls from 0 up to 1, made
-- by the server as it serves (ShiftService.roll), so this is the same answer for the same rolls.
function Progression.tip(chance: number, most: number, grade: number, paid: number, luck: number, size: number): number
	local largest = Progression.largestTip(most, paid)
	if largest < 1 or luck >= chance * math.clamp(grade, 0, 100) / 100 then
		return 0
	end
	local at = size * largest * (largest + 1) / 2
	for coins = 1, largest do
		at -= largest + 1 - coins
		if at < 0 then
			return coins
		end
	end
	return largest
end

-- The coin shop: three Order-room upgrades, each a separate piece in the room (model names in
-- OrderRoom.UPGRADE_MODELS) with a real benefit shown before purchase, in the shop's fixed
-- left-to-right order (Astra Reply 24), by price since the list outgrew one row of three
-- (18 Dec; three to a page). requires: another upgrade that must be owned first (none
-- in this cycle; the shop's locked state is built for it). level: opens at this level (1 when
-- left out). art: the shop card's picture.
-- The second oven and the portion cups (CONTENT.md section 4) need no new model: the one is the
-- Bake station's own oven, the other numbers on the trays. Their card pictures are DECLARED
-- STAND-INS, the delivered oven and tray art, until Astra's SHOP_REPAIRS_01 and
-- SHOP_DECOR_TOOLS_01 arrive. Portion cups open at level 3, not the plan's 6, while levels past
-- 3 unlock nothing else.
export type Upgrade = { id: string, name: string, price: number, effect: Effect, requires: string?, level: number?, art: string }
-- The tip jar costs the least a first shift ends with (Config.Rewards.tutorialGuarantee; Lawson,
-- 28 Dec 2026: "make the tip jar cost $5"). It lets customers leave tips; it paid a certain coin a
-- pizza until his word of the same day.
Progression.Upgrades = {
	{ id = "tipJar", name = "Tip jar", price = 5, effect = { tipChance = 0.5, tipMost = 0.75 }, art = "shop_tip_jar" },
	{ id = "bench", name = "Waiting bench", price = 60, effect = { patience = 10 }, art = "shop_waiting_bench" },
	{ id = "secondOven", name = "Second oven", price = 80, level = 2, effect = { ovens = 1 }, art = "prop_oven" },
	{ id = "awning", name = "Striped awning", price = 120, effect = { guests = 1 }, art = "shop_striped_awning" },
	{ id = "portionCups", name = "Portion cups", price = 160, level = 3, effect = { counts = true }, art = "tray_pepperoni" },
	-- The worn counter restored by hand (Lawson's brief, 24 and 26 Dec 2026: +10% patience, no
	-- coins). Price and level are proposals. The card shows the restored counter's own picture.
	{ id = "counter", name = "Restore counter", price = 180, level = 4, effect = { patienceShare = 0.1 }, art = "rst_hero_counter" },
} :: { Upgrade }

-- The perk choice on every level-up: one of three, applied from the next shift. A perk can
-- be taken again at a later level up to its cap; a capped perk is no longer offered.
export type Perk = { id: string, name: string, effect: Effect, cap: number }
Progression.Perks = {
	{ id = "biggerTips", name = "Bigger tips", effect = { coins = 1 }, cap = 3 },
	{ id = "morePatience", name = "More patience", effect = { patience = 10 }, cap = 3 },
	-- Capped at 2 so a shift never has more guests than Config.Shift.arrivals has times for
	-- (3 + awning + 2 = 6).
	{ id = "lunchRush", name = "Lunch rush", effect = { guests = 1 }, cap = 2 },
} :: { Perk }

Progression.UpgradeById = {} :: { [string]: Upgrade }
for _, u in Progression.Upgrades do
	Progression.UpgradeById[u.id] = u
end
Progression.PerkById = {} :: { [string]: Perk }
for _, p in Progression.Perks do
	Progression.PerkById[p.id] = p
end

-- The pizzeria's own progress as the save keeps it (SaveService format v2):
-- upgrades: ids bought; perks: one entry per level whose perk was chosen; served: pizzas served
-- in finished shifts (a goal counts them); bought (optional, since 23 Dec 2026): for an upgrade
-- bought since then, how many shifts were finished when it was bought. A save without it reads
-- as nothing newly bought. met (optional, since 23 Dec 2026): upgrades whose welcome in the room
-- was met (the tip jar's first coin, tapped), so it is never offered twice.
export type Business = { upgrades: { string }, perks: { { level: number, id: string } }, served: number?, bought: { [string]: number }?, met: { [string]: boolean }? }

-- An upgrade owned and bought since the last finished shift.
function Progression.justBought(b: Business?, upgradeId: string, shiftsCompleted: number): boolean
	return b ~= nil and b.bought ~= nil and b.bought[upgradeId] == shiftsCompleted and table.find(b.upgrades, upgradeId) ~= nil
end

-- An upgrade still new to the room: owned, bought since the last finished shift, and its
-- welcome not met yet. The same answer before and after the game is reopened.
function Progression.newToRoom(b: Business?, upgradeId: string, shiftsCompleted: number): boolean
	local met = if b then b.met else nil
	return Progression.justBought(b, upgradeId, shiftsCompleted) and not (met ~= nil and met[upgradeId] == true)
end

function Progression.owns(b: Business?, upgradeId: string): boolean
	return b ~= nil and table.find(b.upgrades, upgradeId) ~= nil
end

function Progression.perkCount(b: Business?, perkId: string): number
	local n = 0
	if b then
		for _, p in b.perks do
			if p.id == perkId then
				n += 1
			end
		end
	end
	return n
end

-- Perks still below their cap, in list order.
function Progression.perkOffer(b: Business?): { string }
	local out = {}
	for _, p in Progression.Perks do
		if Progression.perkCount(b, p.id) < p.cap then
			table.insert(out, p.id)
		end
	end
	return out
end

-- The lowest level from 2 up to `level` whose perk has not been chosen yet, while any perk is
-- still on offer; nil when nothing is owed.
function Progression.pendingPerkLevel(b: Business?, level: number): number?
	if #Progression.perkOffer(b) == 0 then
		return nil
	end
	for l = 2, level do
		local taken = false
		if b then
			for _, p in b.perks do
				if p.level == l then
					taken = true
					break
				end
			end
		end
		if not taken then
			return l
		end
	end
	return nil
end

-- What the upgrades and perks do to a shift. Coins are per pizza served; patience is seconds
-- added to every guest's patience; guests are added to a shift after the tutorial.
-- ovens: repaired ones, on top of Config.Oven.startWorking. patienceTimes: what a guest's
-- patience is multiplied by once everything else is in it (1 with no share owned). tipChance and
-- tipMost: the tip jar's (0 without it), for Progression.tip.
export type Effects = { perkCoins: number, patience: number, guests: number, ovens: number, patienceTimes: number, tipChance: number, tipMost: number }
function Progression.effects(b: Business?): Effects
	local out = { perkCoins = 0, patience = 0, guests = 0, ovens = 0, patienceTimes = 1, tipChance = 0, tipMost = 0 }
	for _, u in Progression.Upgrades do
		if Progression.owns(b, u.id) then
			out.tipChance = math.max(out.tipChance, u.effect.tipChance or 0)
			out.tipMost = math.max(out.tipMost, u.effect.tipMost or 0)
			out.patience += u.effect.patience or 0
			out.guests += u.effect.guests or 0
			out.ovens += u.effect.ovens or 0
			out.patienceTimes += u.effect.patienceShare or 0
		end
	end
	for _, p in Progression.Perks do
		local n = Progression.perkCount(b, p.id)
		out.perkCoins += n * (p.effect.coins or 0)
		out.patience += n * (p.effect.patience or 0)
		out.guests += n * (p.effect.guests or 0)
	end
	return out
end

-- A shop card's state for a wallet of `coins` (Astra Reply 24, in her order of precedence):
-- "owned", then "level" (it opens at a later level: need = that level), then "locked" (its
-- requirement not owned), then "short" (need = coins missing), else "buy". level: the player's;
-- left out, only the rest is judged.
function Progression.shopState(b: Business?, coins: number, upgrade: Upgrade, level: number?): (string, number)
	if Progression.owns(b, upgrade.id) then
		return "owned", 0
	elseif level and upgrade.level and level < upgrade.level then
		return "level", upgrade.level
	elseif upgrade.requires and not Progression.owns(b, upgrade.requires) then
		return "locked", 0
	elseif coins < upgrade.price then
		return "short", upgrade.price - coins
	end
	return "buy", 0
end

return Progression
