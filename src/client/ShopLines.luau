--!strict
-- What the coin shop's cards say, worked out from the snapshot alone (no UI), so the checks can
-- run it: each card's state in Astra Reply 24's order of precedence (owned, locked, short, buy),
-- its status words and whether its control can buy.

local Progression = require(game:GetService("ReplicatedStorage").Shared.Progression)

local ShopLines = {}

-- What a card shows for a wallet of `coins`: its state, the footer words and whether its
-- control can buy. Pure, for the checks.
export type CardView = { state: string, need: number, status: string?, price: string, canBuy: boolean }
function ShopLines.cardView(b: Progression.Business?, coins: number, upgrade: Progression.Upgrade, level: number?): CardView
	local state, need = Progression.shopState(b, coins, upgrade, level)
	local status: string? = nil
	if state == "level" then
		status = string.format("Opens at level %d", need)
	elseif state == "short" then
		status = string.format("Need %d more", need)
	elseif state == "locked" then
		local req = Progression.UpgradeById[upgrade.requires :: string]
		status = "Get " .. string.lower(if req then req.name else tostring(upgrade.requires)) .. " first"
	end
	return { state = state, need = need, status = status, price = tostring(upgrade.price), canBuy = state == "buy" }
end

-- The card pictures that replace an upgrade's configured stand-in (Progression's art) once
-- uploaded: the second oven's repair (AR-64, restored oven) and the portion cups (AR-65). The
-- jar, bench and awning keep their own shop_* pictures. Only items that clearly are the thing
-- drawn are mapped; the other repairs and decor have no upgrade yet.
ShopLines.PICTURES = table.freeze({
	secondOven = "ar64_repair_oven",
	portionCups = "ar65_tool_cups",
}) :: { [string]: string }

-- The picture a card shows: the new art if it is there, else the configured one, else none
-- (the well's cream fill). has: whether a name has art (Art.has in the game). Pure, for the
-- checks.
function ShopLines.picture(upgrade: Progression.Upgrade, has: (string) -> boolean): string?
	local new = ShopLines.PICTURES[upgrade.id]
	if new and has(new) then
		return new
	elseif has(upgrade.art) then
		return upgrade.art
	end
	return nil
end

-- Cards to a page, and how many pages the list takes.
ShopLines.PER_PAGE = 3
function ShopLines.pages(): number
	return math.max(1, math.ceil(#Progression.Upgrades / ShopLines.PER_PAGE))
end

-- Where card i stands in its row, from 1 at the left; the last page's cards are centred when they
-- do not fill it (so a place can be a half).
function ShopLines.place(i: number): number
	local row = (i - 1) // ShopLines.PER_PAGE
	local onPage = math.min(ShopLines.PER_PAGE, #Progression.Upgrades - row * ShopLines.PER_PAGE)
	return (i - 1) % ShopLines.PER_PAGE + 1 + (ShopLines.PER_PAGE - onPage) / 2
end

-- The live progress the shop reads from a snapshot: the save's coins, the upgrades owned and the
-- player's level.
function ShopLines.fromSnapshot(snap: any): (number, Progression.Business, number)
	local coins = (snap.profile or {}).tips or 0
	local owned = (snap.progress or {}).upgrades or {}
	local b: Progression.Business = { upgrades = {}, perks = {} }
	for _, u in Progression.Upgrades do
		if owned[u.id] then
			table.insert(b.upgrades, u.id)
		end
	end
	return coins, b, (snap.progress or {}).level or 1
end

return ShopLines
