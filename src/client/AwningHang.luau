--!strict
-- The restored awning over the painted window of the Order room, for a save that owns it (Lawson,
-- 28 Dec 2026: "please show the restored awning over the window in the Order room once it's owned,
-- and make sure it's visible on small phones too"). It is the same cloth as in the restoration
-- (AwningCloth), on the backdrop's own SurfaceGui, so guests stand in front of it. It hangs still
-- and every few seconds a breath of wind runs through it.

local AwningCloth = require(script.Parent.AwningCloth)
local AwningPlan = require(script.Parent.AwningPlan)
local Motion = require(script.Parent.Motion)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)

local AwningHang = {}

local COLUMNS = 40
local EVERY, FOR, STRONG = 8.5, 1.7, 0.62 -- seconds between breaths, how long one lasts, its strength

export type Hang = { place: (box: AwningPlan.Box, under: number) -> (), step: () -> (), destroy: () -> () }

-- `surface`: the backdrop's gui; the box is the window's, in its px (AwningPlan.inRoom), and `under`
-- the top bar's lower edge there.
function AwningHang.new(surface: Instance): Hang
	local sheet = Ui.new("Frame", { Name = "Awning", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 3, Parent = surface })
	-- Between the top bar and the awning's own, wall: the painting's faded awning showed there.
	local wall = Ui.new("Frame", { Name = "Wall", BackgroundColor3 = Theme.Colour.wallShade, BorderSizePixel = 0, Parent = sheet })
	local cloth = AwningCloth.new(sheet, COLUMNS, 3, false)
	cloth.shadow(0.3)
	local P = AwningPlan.PICTURE
	local still = false
	local function draw(now: number, wind: number)
		cloth.draw(function(u: number): (number, number, number)
			local rise = AwningPlan.wave(now, u, wind)
			local slope = (AwningPlan.wave(now, u + 0.012, wind) - rise) / (0.012 * (P.right - P.left))
			return 1 + rise / P.open, 1 + AwningPlan.wave(now - 0.09, u, wind) / P.valance * 0.9, AwningPlan.shade(slope)
		end)
	end
	return {
		place = function(box, under)
			local x, y, w = AwningPlan.onWindow(box)
			local k = w / P.w
			local gap = y + (AwningPlan.PARTS.barTop - P.h / 2) * k - under
			wall.Visible = gap < 0.1 * box.h
			wall.Position = UDim2.fromOffset(x + (P.left - P.w / 2) * k, under - 0.02 * box.h)
			wall.Size = UDim2.fromOffset((P.right - P.left) * k, gap + 0.02 * box.h + 40 * k)
			cloth.place(x, y, w)
			draw(0, 0)
			still = true
		end,
		step = function()
			local now = Motion.now()
			local wind = if Motion.reduced() then 0 else STRONG * AwningPlan.gust(now % EVERY / FOR)
			if wind > 0 then
				still = false
				draw(now, wind)
			elseif not still then
				still = true
				draw(now, 0)
			end
		end,
		destroy = function()
			sheet:Destroy()
		end,
	}
end

return AwningHang
