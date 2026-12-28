-- The XP bar's fill (Lawson, 28 Dec 2026: the fill's end "just looks off" once the star has gone;
-- XpBarPlan): a whole pill whose right end stands truly at the player's share, never squeezed
-- shorter than its two round ends, a bead that grows out of the well's left end under that, and
-- never outside the well. Pure geometry; how it looks is judged in the recordings.

local Client = game:GetService("StarterPlayer").StarterPlayerScripts.Client
local Assets = require(game:GetService("ReplicatedStorage").Shared.Assets)
local XpBarPlan = require(Client.XpBarPlan)

local failures = {}
local passed = 0
local function check(name: string, got: any, want: any)
	if got == want then
		passed += 1
	else
		table.insert(failures, string.format("%s: got %s, want %s", name, tostring(got), tostring(want)))
	end
end
local function near(a: number, b: number): boolean
	return math.abs(a - b) < 1e-6
end

check("no XP: nothing drawn", XpBarPlan.at(0, 500, 22), nil)
check("no width yet: nothing drawn", XpBarPlan.at(0.5, 0, 22), nil)

local meta = Assets.Meta.xpFill
-- The card's bar on a desktop and a phone, and the top bar's.
for _, well in { { 516, 22 }, { 420, 24 }, { 250, 16 }, { 86, 8 }, { 60, 8 } } do
	local w, h = well[1], well[2]
	local label = string.format("%dx%d", w, h)
	local margin = meta.margin * h / meta.height
	local full = XpBarPlan.at(1, w, h) :: XpBarPlan.Plan
	check(label .. ": full is the whole well", near(full.x, 0) and near(full.y, 0) and near(full.w, w) and near(full.h, h), true)
	check(label .. ": past full stays full", near((XpBarPlan.at(1.4, w, h) :: XpBarPlan.Plan).w, w), true)
	local lastTip, lastH = 0, 0
	for i = 1, 600 do
		local share = i / 600
		local p = XpBarPlan.at(share, w, h) :: XpBarPlan.Plan
		local where = string.format("%s at %.4f", label, share)
		local ends = (meta.slice.Min.X + meta.width - meta.slice.Max.X) * p.h / meta.height
		local ok = p.x >= -1e-6
			and p.y >= -1e-6
			and p.x + p.w <= w + 1e-6
			and p.y + p.h <= h + 1e-6
			and p.w >= ends - 1e-6
			and p.tip >= lastTip - 1e-6
			and p.h >= lastH - 1e-6
			and near(p.y * 2 + p.h, h)
			and near(p.bodyX, margin)
			and near(p.bodyX + p.bodyW, p.tip)
		if not ok then
			check(where, "out of place", "in place")
			break
		end
		-- True to the XP, but for the first speck of a level.
		local wanted = margin + (w - 2 * margin) * share
		if (w - 2 * margin) * share > (h - 2 * margin) * XpBarPlan.SPECK and not near(p.tip, wanted) then
			check(where .. ": its end", p.tip, wanted)
			break
		end
		lastTip, lastH = p.tip, p.h
		passed += 1
	end
end

local summary = string.format("xp bar checks: %d passed, %d failed", passed, #failures)
if #failures > 0 then
	error(summary .. "\n" .. table.concat(failures, "\n"))
end
return summary
