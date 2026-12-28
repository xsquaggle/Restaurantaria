--!strict
-- The XP bar's fill, drawn as one whole pill that ends in its own round end (XpBarPlan says
-- where). The Shift complete card and the top bar's level pill share it, so the same XP ends the
-- same way on both. Supplied art: ui_xp_fill. `body` is the drawn pill without its picture's
-- margin; it clips, so light put in it stays inside the fill.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Art = require(ReplicatedStorage.Shared.Art)
local Assets = require(ReplicatedStorage.Shared.Assets)
local Ui = require(script.Parent.Ui)
local XpBarPlan = require(script.Parent.XpBarPlan)

local XpBar = {}

-- A picture that is not drawn is not loaded, preloaded or not: a new player's first fill ran for half
-- a second as an empty bar, and its star came late. So each rests in `parent` as a dot too faint to see.
function XpBar.warm(parent: GuiObject, art: string, x: number, y: number)
	local dot = Ui.new("ImageLabel", {
		Name = "Warm",
		BackgroundTransparency = 1,
		ImageTransparency = 0.98,
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(2, 2),
		ZIndex = parent.ZIndex,
		Parent = parent,
	})
	Art.apply(dot, art)
end

export type Options = {
	x: number, -- the well's top left in `track`, and its size, px
	y: number,
	w: number,
	h: number,
	z: number,
	transparency: number?,
}

export type Fill = {
	root: ImageLabel,
	body: Frame,
	-- The pill's right end and its height, px from the track's left as last drawn.
	tip: number,
	height: number,
	set: (Fill, share: number) -> (),
	-- The end pushed out by a few px, for a beat (0 at rest): the XP it shows does not change.
	push: (Fill, px: number) -> (),
	resize: (Fill, w: number) -> (),
}

function XpBar.new(track: GuiObject, name: string, o: Options): Fill
	local root = Ui.new("ImageLabel", {
		Name = name,
		BackgroundTransparency = 1,
		ImageTransparency = o.transparency or 0,
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = Assets.Meta.xpFill.slice,
		Visible = false,
		ZIndex = o.z,
		Parent = track,
	})
	Art.apply(root, "ui_xp_fill")
	local body = Ui.new("Frame", {
		Name = name .. "Body",
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Visible = false,
		ZIndex = o.z,
		Parent = track,
	})
	local fill = { root = root, body = body, tip = o.x, height = 0 } :: Fill
	local wellW = o.w
	local shown, pushed = 0, 0
	local function draw()
		local p = XpBarPlan.at(shown, wellW, o.h)
		root.Visible = p ~= nil
		body.Visible = p ~= nil
		if not p then
			fill.tip, fill.height = o.x, 0
			return
		end
		-- Whole pixels, right end first, so the end never trembles as the bar settles. A push
		-- stops at the well's end.
		local give = math.min(pushed, wellW - p.x - p.w)
		local right = math.round(p.x + p.w + give)
		local left, top = math.round(p.x), math.round(p.y)
		root.Position = UDim2.fromOffset(o.x + left, o.y + top)
		root.Size = UDim2.fromOffset(right - left, o.h - 2 * top)
		root.SliceScale = (o.h - 2 * top) / Assets.Meta.xpFill.height
		local bodyLeft, bodyTop = math.round(p.bodyX), math.round(p.bodyY)
		local bodyRight = math.round(p.bodyX + p.bodyW + give)
		body.Position = UDim2.fromOffset(o.x + bodyLeft, o.y + bodyTop)
		body.Size = UDim2.fromOffset(math.max(bodyRight - bodyLeft, 1), math.max(o.h - 2 * bodyTop, 1))
		fill.tip, fill.height = o.x + p.tip, p.bodyH
	end
	function fill.set(_self: Fill, share: number)
		shown = math.clamp(share, 0, 1)
		draw()
	end
	function fill.push(_self: Fill, px: number)
		pushed = px
		draw()
	end
	function fill.resize(_self: Fill, w: number)
		wellW = w
		draw()
	end
	return fill
end

return XpBar
