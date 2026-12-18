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
