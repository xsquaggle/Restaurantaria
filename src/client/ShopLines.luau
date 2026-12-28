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

-- The panel and its cards in px for an area `areaX` x `areaY` (the layer's own units). A phone
-- keeps 44 px at the sides, 12 at the top and 22 at the bottom (Astra's Reply 24); a wide screen
-- is at most 1534 x 956. The picture well is what is left of a card above its words and footer.
-- On a phone whose area is under SHORT px high (360 px high screens, 375 with a notch) that was
-- 25 to 48 px (the sweep of 24 Dec 2026), so there the panel comes nearer the screen's edges and
-- the rows close up; every text and button keeps its size.
ShopLines.SHORT = 310
export type Layout = {
	w: number,
	h: number,
	top: number, -- the panel's top edge in the area
	pad: number,
	headH: number,
	gap: number, -- between cards
	rowTop: number,
	rowH: number,
	cardW: number,
	inner: number, -- the width of a card's well and footer
	footerH: number,
	footerUp: number, -- the footer's distance from the card's foot
	textMain: number,
	textSub: number,
	textStatus: number,
	wellTop: number,
	wellH: number,
	nameY: number, -- the rows under the well, from the card's top, and their heights
	nameH: number,
	benefitY: number,
	benefitH: number,
	statusY: number,
	statusH: number,
}
function ShopLines.layout(areaX: number, areaY: number, compact: boolean): Layout
	local short = compact and areaY < ShopLines.SHORT
	local top = if short then 8 else 12
	local w = if compact then areaX - 88 else math.min(1534, areaX - 120)
	local h = if short then areaY - 18 elseif compact then areaY - 34 else math.min(956, areaY - 80)
	local pad = if short then 12 elseif compact then 14 else 40
	local headH = if compact then 48 else 84
	local gap = if compact then 8 else 24
	local rowTop = pad + headH + (if short then 6 elseif compact then 8 else 24)
	local rowH = h - rowTop - pad
	local cardW = math.floor((w - pad * 2 - gap * 2) / 3)
	local textMain, textSub = if compact then 18 else 32, if compact then 16 else 24
	local lead = if short then 3 else 6 -- a text row over its text
	local footerH = if compact then 48 else 72
	local statusH = if short then 16 elseif compact then 18 else 32
	local nameH, benefitH = textMain + lead, textSub + lead
	local wellTop = if short then 5 elseif compact then 6 else 12
	local wellGap = if short then 3 elseif compact then 4 else 12 -- under the well
	local statusGap = if short then 0 elseif compact then 2 else 8 -- over the status
	local footerUp = if short then 5 elseif compact then 6 else 14
	-- What a card keeps free between its status and its footer.
	local spare = if short then 0 elseif compact then 6 else 10
	local wellH = rowH - wellTop - wellGap - nameH - benefitH - statusGap - statusH - spare - footerH - footerUp
	local nameY = wellTop + wellH + wellGap
	local benefitY = nameY + nameH
	return {
		w = w,
		h = h,
		top = if compact then top else (areaY - h) / 2,
		pad = pad,
		headH = headH,
		gap = gap,
		rowTop = rowTop,
		rowH = rowH,
		cardW = cardW,
		inner = cardW - (if compact then 12 else 24),
		footerH = footerH,
		footerUp = footerUp,
		textMain = textMain,
		textSub = textSub,
		textStatus = if compact then 14 else 22,
		wellTop = wellTop,
		wellH = wellH,
		nameY = nameY,
		nameH = nameH,
		benefitY = benefitY,
		benefitH = benefitH,
		statusY = benefitY + benefitH + statusGap,
		statusH = statusH,
	}
end

-- Where the OWNED! stamp sits, as a share of the well's height: across the lower part of the
-- picture. A picture much wider than it is tall (its height over its width, here) fills only the
-- middle of the well, so the stamp comes up onto it.
ShopLines.FLAT = { rst_hero_counter = 0.3 } :: { [string]: number }
function ShopLines.stampAt(picture: string?, wellW: number, wellH: number): number
	local flat = if picture then ShopLines.FLAT[picture] else nil
	if not flat then
		return 0.74
	end
	return math.min(0.74, 0.5 + 0.27 * wellW * flat / wellH)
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

-- The first purchase: after a save's first shift, saved with the coins for it (Lawson, 28 Dec
-- 2026: "the tutorial points them to the menu to go buy it"), the glove points at Shop and then
-- at this upgrade's Buy, until it is owned or the next day starts. nil: nothing to point at.
ShopLines.FIRST = "tipJar"
function ShopLines.firstBuy(snap: any): string?
	local coins, b = ShopLines.fromSnapshot(snap)
	local first = Progression.UpgradeById[ShopLines.FIRST]
	if snap.finished ~= true or snap.recorded ~= true or (snap.profile or {}).shiftsCompleted ~= 1 then
		return nil
	end
	return if coins >= first.price and not table.find(b.upgrades, first.id) then first.id else nil
end

return ShopLines
