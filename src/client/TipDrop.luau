--!strict
-- A customer leaves a tip (Lawson, 28 Dec 2026: "a chance for customers to leave a tip"): the coins
-- go from them, end over end, into the jar on the counter, and what they left stands over it for a
-- moment ("+3 tip!"). It plays in the Order room right after the pizza is handed over, while the
-- customer says what they think, and before the grade comes down. The server has already decided
-- the tip and paid it (ShiftService); with none left, nothing here is played.
--
-- The coins are the tip jar's own (tja_coin_sheet), thrown as they are on its card
-- (TipJarPlan.tossed). Times are proposals.

local Art = require(game:GetService("ReplicatedStorage").Shared.Art)
local Motion = require(script.Parent.Motion)
local MotionPlan = require(script.Parent.MotionPlan)
local Shine = require(script.Parent.Shine)
local Theme = require(script.Parent.Theme)
local TipJarPlan = require(script.Parent.TipJarPlan)
local Ui = require(script.Parent.Ui)
local Widgets = require(script.Parent.Widgets)

local TipDrop = {}

local SHEET = "tja_coin_sheet"
TipDrop.T = {
	wait = 0.3, -- once the customer has begun to speak
	fly = 0.56,
	gap = 0.13, -- from one coin to the next
	stand = 1.5, -- the number stands this long after the last coin
	gone = 0.24,
	read = 0.4, -- the grade waits this long after the last coin
}

-- Coins that fly for a tip of `coins`: one, two for a good one, three for a big one.
function TipDrop.flying(coins: number): number
	return if coins >= 6 then 3 elseif coins >= 3 then 2 else math.clamp(coins, 0, 1)
end

-- Seconds until the last coin is in, and until the grade may come down.
function TipDrop.lasts(coins: number, reduced: boolean): (number, number)
	local T = TipDrop.T
	local landed = if reduced then 0 else T.wait + T.fly + (TipDrop.flying(coins) - 1) * T.gap
	return landed, landed + T.read
end

export type Options = {
	from: Vector2, -- the customer's head, on the parent
	mouth: Vector2, -- the middle of the jar's opening
	foot: Vector2, -- and of its foot
	width: number, -- px: the jar on screen
	coins: number,
	reduced: boolean,
}

-- Returns the seconds the grade should wait.
function TipDrop.play(parent: GuiObject, o: Options): number
	local T = TipDrop.T
	local landed, lead = TipDrop.lasts(o.coins, o.reduced)
	local old = parent:FindFirstChild("TipDrop")
	if old then
		old:Destroy()
	end
	local host = Ui.new("Frame", { Name = "TipDrop", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 7, Parent = parent })
	local key = Motion.keyOf(host, "tip")
	-- What was left, over the jar and on the screen.
	local size = math.clamp(math.round(o.width * 0.44), 24, 52)
	local scratch = Widgets.scratch(host)
	local words = Widgets.lettering(scratch, string.format("+%d tip!", o.coins), size, Theme.Lettering.number, "Left")
	local x = math.clamp(o.mouth.X, words.w / 2 + 4, math.max(words.w / 2 + 4, parent.AbsoluteSize.X - words.w / 2 - 4))
	local at = UDim2.fromOffset(x, o.mouth.Y - size * 1.05)
	words.root.Position = at
	words.root.Rotation = -4
	words.root.ZIndex = 3
	words.root.Visible = false
	words.root.Parent = host
	local grow = Motion.scale(words.root)

	local count = TipDrop.flying(o.coins)
	local mouth = UDim2.fromOffset(o.mouth.X, o.mouth.Y)
	local function land(i: number)
		Motion.hook("clink", i, count)
		words.root.Visible = true
		if o.reduced then
			return
		end
		Motion.pop(grow, if i == 1 then 0.4 else 1, 1.18 + 0.06 * i, 0.3)
		Shine.ring(nil, host, { at = mouth, from = o.width * 0.5, to = o.width * 1.3, life = 0.4, colour = Shine.GOLD, peak = 0.2, z = 1 })
		Shine.burst(nil, host, { at = mouth, count = if i == count then 6 else 3, from = o.width * 0.2, to = o.width * 0.8, size = math.max(14, o.width * 0.3), colours = { Shine.GOLD, Shine.WARM }, halo = Shine.GOLD, z = 2, seed = i, life = 0.5, stagger = 0.05 })
	end
	if o.reduced or not Art.has(SHEET) then
		land(count)
	else
		local cell = Vector2.new(TipJarPlan.SHEET.cell, TipJarPlan.SHEET.cell)
		local px = math.max(22, o.width * 0.46) / TipJarPlan.SHEET.coin
		for i = 1, count do
			local coin = Ui.new("ImageLabel", { Name = "Coin" .. i, BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), ImageRectSize = cell, Visible = false, ZIndex = 2, Parent = host })
			Art.apply(coin, SHEET)
			local start = T.wait + (i - 1) * T.gap
			local from = o.from + Vector2.new((i - (count + 1) / 2) * px * 0.3, 0)
			local top = math.min(from.Y, o.mouth.Y) - o.width * (0.5 + 0.12 * i)
			local rest = o.mouth:Lerp(o.foot, 0.55)
			Motion.run(Motion.keyOf(coin, "fly"), start + T.fly, function(p: number)
				local q = (p * (start + T.fly) - start) / T.fly
				if q <= 0 then
					return
				end
				local cx, cy, inside = TipJarPlan.tossed(q, from, top, o.mouth, rest)
				coin.Visible = true
				coin.Position = UDim2.fromOffset(cx, cy)
				local s = px * (0.5 + 0.5 * math.min(1, q * 3))
				coin.Size = UDim2.fromOffset(s, s)
				coin.ImageRectOffset = Vector2.new(TipJarPlan.cell(TipJarPlan.frame(2.5 * (1 - q))))
				-- Down among the coins the jar is drawn with.
				coin.ImageTransparency = if inside then math.clamp((cy - o.mouth.Y) / math.max(1, rest.Y - o.mouth.Y), 0, 1) else 0
			end, function()
				coin:Destroy()
				land(i)
			end)
		end
	end
	Motion.after(key, landed + T.stand, function()
		Motion.fader(words.root):out(T.gone, function()
			host:Destroy()
		end)
		if not o.reduced then
			Motion.run(Motion.keyOf(words.root, "rise"), T.gone, function(p: number)
				words.root.Position = at - UDim2.fromOffset(0, size * 0.5 * MotionPlan.easeIn(p))
			end)
		end
	end)
	return lead
end

return TipDrop
