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

-- What a purchase or a perk does, per pizza served (coins), per guest (patience seconds) and per
-- shift (guests). The benefit line the player reads is written from these same numbers
-- (Progression.benefit), so the offer and the applied effect can never differ (Astra Reply 24).
export type Effect = { coins: number?, patience: number?, guests: number? }

function Progression.benefit(e: Effect): string
	if e.coins then
		return string.format("+%d coin%s per pizza", e.coins, if e.coins == 1 then "" else "s")
	elseif e.patience then
		return string.format("+%d seconds of patience", e.patience)
	elseif e.guests then
		return string.format("+%d guest%s per shift", e.guests, if e.guests == 1 then "" else "s")
	end
	return ""
end

-- The coin shop: three Order-room upgrades, each a separate piece in the room (model names in
-- OrderRoom.UPGRADE_MODELS) with a real benefit shown before purchase, in the shop's fixed
-- left-to-right order (Astra Reply 24). requires: another upgrade that must be owned first (none
-- in this cycle; the shop's locked state is built for it). art: the shop card's picture.
export type Upgrade = { id: string, name: string, price: number, effect: Effect, requires: string?, art: string }
Progression.Upgrades = {
	{ id = "tipJar", name = "Tip jar", price = 20, effect = { coins = 1 }, art = "shop_tip_jar" },
	{ id = "bench", name = "Waiting bench", price = 60, effect = { patience = 10 }, art = "shop_waiting_bench" },
	{ id = "awning", name = "Striped awning", price = 120, effect = { guests = 1 }, art = "shop_striped_awning" },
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
-- upgrades: ids bought; perks: one entry per level whose perk was chosen.
export type Business = { upgrades: { string }, perks: { { level: number, id: string } } }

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
export type Effects = { extraCoins: number, jarCoins: number, perkCoins: number, patience: number, guests: number }
function Progression.effects(b: Business?): Effects
	local out = { extraCoins = 0, jarCoins = 0, perkCoins = 0, patience = 0, guests = 0 }
	for _, u in Progression.Upgrades do
		if Progression.owns(b, u.id) then
			out.jarCoins += u.effect.coins or 0
			out.patience += u.effect.patience or 0
			out.guests += u.effect.guests or 0
		end
	end
	for _, p in Progression.Perks do
		local n = Progression.perkCount(b, p.id)
		out.perkCoins += n * (p.effect.coins or 0)
		out.patience += n * (p.effect.patience or 0)
		out.guests += n * (p.effect.guests or 0)
	end
	out.extraCoins = out.jarCoins + out.perkCoins
	return out
end

-- A shop card's state for a wallet of `coins` (Astra Reply 24, in her order of precedence):
-- "owned", then "locked" (its requirement not owned), then "short" (need = coins missing), else
-- "buy".
function Progression.shopState(b: Business?, coins: number, upgrade: Upgrade): (string, number)
	if Progression.owns(b, upgrade.id) then
		return "owned", 0
	elseif upgrade.requires and not Progression.owns(b, upgrade.requires) then
		return "locked", 0
	elseif coins < upgrade.price then
		return "short", upgrade.price - coins
	end
	return "buy", 0
end

return Progression
