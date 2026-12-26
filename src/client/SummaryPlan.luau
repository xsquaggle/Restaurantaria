--!strict
-- The Shift complete card's sizes for the room it gets, and how tall it comes out with them.
-- Pure: no instances, so the offline checks can measure any screen. SummaryCard lays its rows
-- out from these numbers.
--
-- Five layouts, largest first:
--   full   a wide screen (520 px high or more) with room for every row at full size
--   snug   a wide screen without that room: on a 960 x 600 tablet the full rows are about 90 px
--          too tall, so the body scrolled and the XP bar was cut off (the sweep of 24 Dec 2026).
--          Same rows in the same order, each a size down, every text over the floors.
--   phone  a tall phone or a low window
--   short  a phone held sideways: the hat beside the title, the guests beside the coins
--   tight  under TIGHT px (Astra r17 R17-08): no emblem art, no guests and no bar caption
-- Whatever still does not fit scrolls inside the card, with the footer fixed below it.

local Theme = require(script.Parent.Theme)

local SummaryPlan = {}

SummaryPlan.TIGHT = 292
SummaryPlan.SHORT = 430
SummaryPlan.EDGE = 24 -- px of the area the card leaves free, above and below together

export type Sizes = {
	padY: number,
	gap: number, -- between rows
	title: number, -- text sizes
	subtitle: number,
	earnedLabel: number,
	coins: number,
	bonus: number,
	xp: number,
	caption: number,
	status: number,
	guestGrade: number,
	headExtra: number, -- the header row over its two lines
	hat: number, -- the hat on the panel's top edge (0: none there)
	face: number, -- a guest's face
	earnedH: number, -- row heights
	xpRowH: number,
	xpPad: number,
	trackH: number,
	buttonH: number,
}

local FULL: Sizes = {
	padY = 24, gap = 12,
	title = 46, subtitle = 20, earnedLabel = 18, coins = 44, bonus = 22, xp = 22, caption = 18, status = 20, guestGrade = 18,
	headExtra = 8, hat = 124, face = 64, earnedH = 86,
	xpRowH = 30, xpPad = 4, trackH = 36, buttonH = 72,
}
local SNUG: Sizes = {
	padY = 16, gap = 8,
	title = 36, subtitle = 18, earnedLabel = 16, coins = 34, bonus = 20, xp = 20, caption = 16, status = 18, guestGrade = 16,
	headExtra = 4, hat = 88, face = 48, earnedH = 68,
	xpRowH = 28, xpPad = 3, trackH = 30, buttonH = 60,
}
local PHONE: Sizes = {
	padY = 12, gap = 4,
	title = 30, subtitle = 16, earnedLabel = 14, coins = 30, bonus = 16, xp = 18, caption = 14, status = 16, guestGrade = Theme.Type.secondary,
	headExtra = 8, hat = 76, face = 44, earnedH = 58,
	xpRowH = 24, xpPad = 2, trackH = 26, buttonH = 56,
}
local SHORT: Sizes = table.clone(PHONE)
SHORT.title, SHORT.coins, SHORT.headExtra, SHORT.hat, SHORT.face, SHORT.earnedH = 24, 28, 2, 0, 38, 54
local TIGHT: Sizes = table.clone(SHORT)
TIGHT.padY, TIGHT.gap, TIGHT.title, TIGHT.coins, TIGHT.earnedH = 8, 2, 22, 26, 52

SummaryPlan.SIZES = { full = FULL, snug = SNUG, phone = PHONE, short = SHORT, tight = TIGHT } :: { [string]: Sizes }

-- What a card holds besides its header, coins and buttons.
export type Rows = { guests: boolean, bonus: boolean, bar: boolean }

-- The header's lettered title, and the whole header row.
function SummaryPlan.titleHeight(s: Sizes): number
	return math.ceil(s.title * 1.3) + math.max(1, math.round(s.title * Theme.Lettering.word.depth))
end
function SummaryPlan.headHeight(s: Sizes): number
	return SummaryPlan.titleHeight(s) + s.subtitle + s.headExtra
end

-- The room kept inside the panel for the part of the hat that hangs into it.
function SummaryPlan.hatRoom(s: Sizes): number
	return math.round(s.hat * 0.36)
end

-- A guest's place: the grade badge's size, where its middle sits on the face's lower right
-- corner, and the side of the whole place.
function SummaryPlan.guest(s: Sizes): (number, number, number)
	local badge = math.round(s.face * 0.72)
	local corner = math.round(s.face * 0.86)
	return badge, corner, corner + math.ceil(badge / 2)
end

-- The XP block: the award and level, the bar, and its caption.
function SummaryPlan.xpHeight(s: Sizes, bar: boolean, caption: boolean): number
	return s.xpRowH + (if bar then s.xpPad + s.trackH + (if caption then s.xpPad + s.caption + 4 else 0) else 0)
end

-- A line of plain text is as tall as the engine makes it; a fifth over its size is the long side.
local function textRow(size: number): number
	return math.ceil(size * 1.2)
end

-- The height of the rows that scroll when they must, and of the card that shows them all.
function SummaryPlan.bodyHeight(kind: string, rows: Rows): number
	local s = SummaryPlan.SIZES[kind]
	local heights = { SummaryPlan.headHeight(s), s.earnedH, SummaryPlan.xpHeight(s, rows.bar, kind ~= "tight") }
	if s.hat > 0 then
		table.insert(heights, SummaryPlan.hatRoom(s))
	end
	if rows.guests and (kind == "full" or kind == "snug" or kind == "phone") then
		local _, _, side = SummaryPlan.guest(s)
		table.insert(heights, side)
	end
	if rows.bonus then
		table.insert(heights, textRow(s.bonus))
	end
	local h = s.gap * (#heights - 1)
	for _, row in heights do
		h += row
	end
	return h
end
function SummaryPlan.cardHeight(kind: string, rows: Rows): number
	local s = SummaryPlan.SIZES[kind]
	return s.padY * 2 + SummaryPlan.bodyHeight(kind, rows) + s.gap + textRow(s.status) + s.gap + s.buttonH
end

-- The layout for an area `height` px high. Phones go by their height alone; a wide screen keeps
-- the full card wherever it fits.
function SummaryPlan.pick(height: number, compact: boolean, rows: Rows): string
	if height < SummaryPlan.TIGHT then
		return "tight"
	elseif height < SummaryPlan.SHORT then
		return "short"
	elseif compact then
		return "phone"
	end
	return if SummaryPlan.cardHeight("full", rows) <= height - SummaryPlan.EDGE then "full" else "snug"
end

return SummaryPlan
