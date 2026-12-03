--!strict
-- What the coin shop's cards say, worked out from the snapshot alone (no UI), so the checks can
-- run it: each card's state in Astra Reply 24's order of precedence (owned, locked, short, buy),
-- its status words and whether its control can buy.

local Progression = require(game:GetService("ReplicatedStorage").Shared.Progression)

local ShopLines = {}

-- What a card shows for a wallet of `coins`: its state, the footer words and whether its
-- control can buy. Pure, for the checks.
export type CardView = { state: string, need: number, status: string?, price: string, canBuy: boolean }
function ShopLines.cardView(b: Progression.Business?, coins: number, upgrade: Progression.Upgrade): CardView
	local state, need = Progression.shopState(b, coins, upgrade)
	local status: string? = nil
	if state == "short" then
		status = string.format("Need %d more", need)
	elseif state == "locked" then
		local req = Progression.UpgradeById[upgrade.requires :: string]
		status = "Get " .. string.lower(if req then req.name else tostring(upgrade.requires)) .. " first"
	end
	return { state = state, need = need, status = status, price = tostring(upgrade.price), canBuy = state == "buy" }
end

-- The live progress the shop reads from a snapshot: the save's coins and the upgrades owned.
function ShopLines.fromSnapshot(snap: any): (number, Progression.Business)
	local coins = (snap.profile or {}).tips or 0
	local owned = (snap.progress or {}).upgrades or {}
	local b: Progression.Business = { upgrades = {}, perks = {} }
	for _, u in Progression.Upgrades do
		if owned[u.id] then
			table.insert(b.upgrades, u.id)
		end
	end
	return coins, b
end

return ShopLines
