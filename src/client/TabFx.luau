--!strict
-- The tab pictures' animations (Lawson 2026-12-03): what plays on a tab's icon when it is
-- chosen. Order: the white paper fills with its warm colours and a pencil comes in and
-- writes. Make: sauce, cheese and toppings fall onto the dough. Bake: smoke leaves the
-- chimney. Cut: the cutter rocks and its blade catches the light. NavPlan holds the timing;
-- this module only plays it, on the Motion driver (so the Studio test clock holds it).
--
-- An animation lives in a layer over the icon and never moves the icon's box, the label or
-- the tap target. It plays once when the tab is chosen; what belongs to the chosen state
-- (the pencil on the paper, the food on the dough) stays while the tab is chosen and goes
-- when another is. Reduced motion, and a tab shown already chosen (a layout rebuild), show
-- that resting state at once with nothing moving.
--
-- A chosen tab's icon is its picture in colour (NavPlan.tabPicture). The pale "selected"
-- pictures of the V2 pack, the same drawings in cream, are the light here:
--   Order   the pale paper lies over the warm one and is taken away from the bottom up.
--   Cut     the pale cutter, seen through a moving band, is the streak on the blade.
-- Art: delivered pictures only, moved, clipped and faded by code.
--   Make    sauce_pour_1, cheese_raw_pinch_1, topping_pepperoni_1, topping_basil_1.
-- Declared stand-ins, until the art named in TabFx.ART is supplied and uploaded:
--   the pencil is a live pencil glyph (text, like the shop's lock), not a drawing;
--   a puff of smoke is Shine's soft disc glow (the summary's cool-glow stand-in), used until
--   the eight delivered smoke frames are uploaded;
--   a twinkle is Shine's drawn twinkle (Shine.skin.sparkle swaps every twinkle to art).
-- Requests with prompts: restaurantaria/rundown/ART-REQUESTS-PENDING.md (AR-51 to AR-54).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Art = require(ReplicatedStorage.Shared.Art)
local Motion = require(script.Parent.Motion)
local NavPlan = require(script.Parent.NavPlan)
local Shine = require(script.Parent.Shine)
local Ui = require(script.Parent.Ui)

local TabFx = {}

-- Art slots: used as soon as the name resolves (Art.has), the stand-in until then.
TabFx.ART = {
	-- One pencil, point at the lower left (NavPlan.ORDER.tipX, tipY), transparent ground.
	pencil = "icon_nav_order_pencil",
	-- fx_smoke_puff_1 to fx_smoke_puff_8, cut from the delivered sheet.
	smoke = "fx_smoke_puff_",
}

-- The pencil stand-in: U+270F with the emoji selector.
local PENCIL_GLYPH = utf8.char(0x270F, 0xFE0F)
-- Smoke: a warm off-white, a little short of solid so the bar still reads through it.
local SMOKE = Color3.fromRGB(240, 236, 228)
local SMOKE_SOLID = 0.9
-- The band the streak on the blade is seen through: clear but for NavPlan.CUT.glintWide of
-- the picture's width around the middle.
local GLINT_HALF = NavPlan.CUT.glintWide / 2
local BAND = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.5 - GLINT_HALF, 1),
	NumberSequenceKeypoint.new(0.5, 0.1),
	NumberSequenceKeypoint.new(0.5 + GLINT_HALF, 1),
	NumberSequenceKeypoint.new(1, 1),
})

type Step = (t: number) -> ()
type Build = (layer: Frame, icon: ImageLabel, px: number, animate: boolean) -> Step

local BUILD: { [string]: Build } = {}

BUILD.Order = function(layer: Frame, _icon: ImageLabel, px: number, _animate: boolean): Step
	local o = NavPlan.ORDER
	-- The icon is the paper in its warm colours. The pale paper (the same drawing) lies over
	-- it in register, in a window hung from the top edge that closes as the colour rises
	-- from the bottom: at rest it is shut and only the warm paper shows.
	local window = Ui.new("Frame", {
		Name = "Unfilled",
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Size = UDim2.fromScale(1, 1),
		Parent = layer,
	})
	local pale = Ui.new("ImageLabel", {
		Name = "Pale",
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Fit,
		Size = UDim2.fromOffset(px, px),
		Parent = window,
	})
	Art.apply(pale, "icon_nav_order_selected")
	local size = math.round(px * o.pencilSize)
	local supplied = Art.has(TabFx.ART.pencil)
	local pencil: any
	if supplied then
		pencil = Ui.new("ImageLabel", {
			Name = "Pencil",
			BackgroundTransparency = 1,
			ScaleType = Enum.ScaleType.Fit,
			AnchorPoint = Vector2.new(o.tipX, o.tipY),
			Size = UDim2.fromOffset(size, size),
			ImageTransparency = 1,
			ZIndex = 2,
			Parent = layer,
		})
		Art.apply(pencil, TabFx.ART.pencil)
	else
		pencil = Ui.new("TextLabel", {
			Name = "Pencil",
			BackgroundTransparency = 1,
			Text = PENCIL_GLYPH,
			TextScaled = true,
			AnchorPoint = Vector2.new(o.tipX, o.tipY),
			Size = UDim2.fromOffset(size, size),
			TextTransparency = 1,
			ZIndex = 2,
			Parent = layer,
		})
	end
	return function(t: number)
		window.Size = UDim2.fromScale(1, 1 - NavPlan.orderFill(t))
		local x, y, turn, show = NavPlan.pencil(t)
		pencil.Position = UDim2.fromScale(x, y)
		pencil.Rotation = turn
		if supplied then
			pencil.ImageTransparency = 1 - show
		else
			pencil.TextTransparency = 1 - show
		end
	end
end

-- The Make tab keeps the station key "Topping" in code.
BUILD.Topping = function(layer: Frame, _icon: ImageLabel, px: number, _animate: boolean): Step
	local parts: { { image: ImageLabel, size: number, piece: NavPlan.Piece } } = {}
	for i, piece in NavPlan.MAKE.pieces do
		local image = Ui.new("ImageLabel", {
			Name = piece.art,
			BackgroundTransparency = 1,
			ScaleType = Enum.ScaleType.Fit,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Rotation = piece.turn,
			ImageTransparency = 1,
			ZIndex = i,
			Parent = layer,
		})
		Art.apply(image, piece.art)
		parts[i] = { image = image, size = px * piece.size, piece = piece }
	end
	return function(t: number)
		for _, part in parts do
			local up, wide, tall, solid = NavPlan.fall(t, part.piece.at)
			part.image.Position = UDim2.fromScale(part.piece.x, part.piece.y - up)
			part.image.Size = UDim2.fromOffset(part.size * wide, part.size * tall)
			part.image.ImageTransparency = 1 - solid
		end
	end
end

BUILD.Bake = function(layer: Frame, _icon: ImageLabel, px: number, animate: boolean): Step
	-- Smoke is only ever in motion: there is nothing to show at rest.
	if not animate then
		return function(_t: number) end
	end
	local b = NavPlan.BAKE
	local frames = Art.has(TabFx.ART.smoke .. "1")
	local puffs: { any } = {}
	for i = 1, #b.puffs do
		if frames then
			local size = math.round(px * b.frameSize)
			puffs[i] = {
				shown = 0,
				image = Ui.new("ImageLabel", {
					Name = "Smoke",
					BackgroundTransparency = 1,
					ScaleType = Enum.ScaleType.Fit,
					AnchorPoint = Vector2.new(0.5, 1),
					Size = UDim2.fromOffset(size, size),
					ImageColor3 = SMOKE,
					ImageTransparency = 1,
					Parent = layer,
				}),
			}
		else
			puffs[i] = { glow = Shine.glowShape(layer, math.round(px * b.to), SMOKE, 1) }
		end
	end
	return function(t: number)
		for i, puff in b.puffs do
			local p = puffs[i]
			local q = (t - puff.at) / b.life
			local rise, grown, solid, frame = NavPlan.puff(q)
			if q <= 0 or q >= 1 then
				solid = 0
			end
			if p.image then
				if p.shown ~= frame then
					p.shown = frame
					Art.apply(p.image, TabFx.ART.smoke .. tostring(frame))
				end
				-- The frame's foot sits just inside the chimney's mouth.
				p.image.Position = UDim2.fromScale(b.x + puff.drift * rise, b.y + 0.05 - b.frameRise * rise)
				p.image.ImageTransparency = 1 - solid * SMOKE_SOLID
			else
				p.glow.root.Position = UDim2.fromScale(b.x + puff.drift * rise, b.y - b.rise * rise)
				p.glow.set((b.from + (b.to - b.from) * grown) / b.to, 1 - solid * SMOKE_SOLID)
			end
		end
	end
end

BUILD.Cut = function(layer: Frame, icon: ImageLabel, px: number, animate: boolean): Step
	-- The glimmer is only ever in motion: there is nothing to show at rest.
	if not animate then
		return function(_t: number) end
	end
	local c = NavPlan.CUT
	-- The streak takes the blade's own shape: the pale cutter (the same drawing as the icon,
	-- in cream) seen through a band of a gradient that crosses the blade.
	local streak = Ui.new("ImageLabel", {
		Name = "Streak",
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Fit,
		Size = UDim2.fromScale(1, 1),
		ImageTransparency = 1,
		Parent = layer,
	})
	Art.apply(streak, "icon_nav_cut_selected")
	local gradient = Ui.new("UIGradient", { Rotation = 25, Transparency = BAND, Offset = Vector2.new(c.glintFrom - 0.5, 0), Parent = streak })
	for _, tw in c.twinkles do
		Shine.twinkle(nil, layer, {
			at = UDim2.fromScale(tw.x, tw.y),
			size = px * tw.size,
			colour = Shine.WARM,
			halo = Shine.GOLD,
			z = 2,
			delay = tw.at,
			life = tw.life,
		})
	end
	return function(t: number)
		icon.Rotation = NavPlan.rock(t)
		local at, solid = NavPlan.glint(t)
		gradient.Offset = Vector2.new(at - 0.5, 0)
		streak.ImageTransparency = 1 - solid
	end
end

export type Fx = {
	-- The tab has been chosen: plays the animation, or with `animate` false (and under reduced
	-- motion) shows its resting state at once.
	select: (animate: boolean) -> (),
	-- Another tab has been chosen: everything the animation added goes.
	clear: () -> (),
}

-- The animation of the tab `name` ("Order", "Topping", "Bake", "Cut") over its `icon`, a
-- square `px` across.
function TabFx.new(name: string, icon: ImageLabel, px: number): Fx
	local key = {}
	local layer: Frame? = nil
	local function clear()
		Motion.stop(key, false)
		if layer then
			layer:Destroy()
			layer = nil
		end
		icon.Rotation = 0
	end
	local build = BUILD[name]
	return {
		select = function(animate: boolean)
			clear()
			if not build then
				return
			end
			local made = Ui.new("Frame", { Name = "Fx", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = icon })
			layer = made
			local moving = animate and not Motion.reduced()
			local step = build(made, icon, px, moving)
			local length = NavPlan.length(name)
			if moving then
				Motion.run(key, length, function(p: number)
					step(p * length)
				end)
			else
				step(length)
			end
		end,
		clear = clear,
	}
end

-- Loads the pictures the animations use ahead of the first tap. Never yields.
function TabFx.preload()
	local names = { "icon_nav_order_selected", "icon_nav_cut_selected" }
	for _, piece in NavPlan.MAKE.pieces do
		table.insert(names, piece.art)
	end
	if Art.has(TabFx.ART.pencil) then
		table.insert(names, TabFx.ART.pencil)
	end
	if Art.has(TabFx.ART.smoke .. "1") then
		for i = 1, NavPlan.BAKE.frames do
			table.insert(names, TabFx.ART.smoke .. tostring(i))
		end
	end
	Art.preload(names)
end

return TabFx
