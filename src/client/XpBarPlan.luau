--!strict
-- Where the XP bar's fill lies in its well, for any share of the level (Lawson, 28 Dec 2026, of
-- the fill once its star has gone: "I don't like how rough it cuts off"). The fill used to be a
-- full-length bar cut off square at the player's XP. It is now the whole drawn pill at the
-- length the XP asks for, so it ends in its own round, glossy end wherever it stops.
--
-- The picture (ui_xp_fill, 1024x104) is a pill 8 px in from every side of its canvas, sliced so
-- its round ends keep their shape at any length. Two round ends are as short as it goes; under
-- that the whole pill is drawn smaller, a bead growing out of the well's left end until it is
-- as tall as the bar. Its right end is always truly at the player's share. No instances here.

local Assets = require(game:GetService("ReplicatedStorage").Shared.Assets)

local XpBarPlan = {}

-- The smallest bead's length, of the pill's height: the first XP of a level reads as a drop in the
-- well's end, not as a crumb (0.7 was one on the top bar's small bar).
XpBarPlan.SPECK = 1

export type Plan = {
	-- The picture, px from the well's top left; `scale` is 1 once it is as tall as the bar.
	x: number,
	y: number,
	w: number,
	h: number,
	scale: number,
	-- The pill inside the picture (its canvas has a margin): what light on the fill lies in.
	bodyX: number,
	bodyY: number,
	bodyW: number,
	bodyH: number,
	-- The pill's right end, px from the well's left: the player's XP.
	tip: number,
}

-- `share` 0..1 of a well `wellW` by `wellH` px. nil when there is nothing to show.
function XpBarPlan.at(share: number, wellW: number, wellH: number): Plan?
	if share <= 0 or wellW <= 0 or wellH <= 0 then
		return nil
	end
	local meta = Assets.Meta.xpFill
	local k = wellH / meta.height
	local margin = meta.margin * k
	local ends = (meta.slice.Min.X + meta.width - meta.slice.Max.X) * k
	local pillH = wellH - 2 * margin
	local pillW = math.max((wellW - 2 * margin) * math.min(share, 1), pillH * XpBarPlan.SPECK)
	local scale = math.min(pillW / (ends - 2 * margin), 1)
	local h = wellH * scale
	return {
		x = margin * (1 - scale),
		y = (wellH - h) / 2,
		w = pillW + 2 * margin * scale,
		h = h,
		scale = scale,
		bodyX = margin,
		bodyY = (wellH - pillH * scale) / 2,
		bodyW = pillW,
		bodyH = pillH * scale,
		tip = margin + pillW,
	}
end

return XpBarPlan
