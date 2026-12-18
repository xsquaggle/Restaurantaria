--!strict
-- One cream card over everything, for words the game shows up front (slice 2): Pete's handover
-- note on a save's first day, the goals card (the star being worked on, its goals with their
-- counts and the stars earned) and the day's card (DayCards). Laid out from what it has to hold, so it is as tall as its
-- content and never taller than the screen; the rows tighten on the shortest phones and every
-- word keeps the type floors. Takes all input until its button closes it.
--
-- Supplied art: ui_panel_summary (the card), ui_scrim, ui_button_primary_* (the button),
-- icon_xp_star (the stars), icon_save_check_mark (a met goal). DECLARED STAND-INS until Astra's
-- PETE_HANDOVER_01 and STAR_PLAQUE_01 arrive (her response 27): the note is this plain card, and
-- the star row is the XP star, quiet where a star is not earned. The open ring of an unmet goal
-- is an interface mark.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Art = require(Shared.Art)
local Assets = require(Shared.Assets)
local DayCards = require(Shared.DayCards)
local Goals = require(Shared.Goals)
local Motion = require(script.Parent.Motion)
local ScreenArea = require(script.Parent.ScreenArea)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)
local Widgets = require(script.Parent.Widgets)

local C = Theme.Colour

local PaperCard = {}

-- Pete's note. Wording is Claude's (a proposal), from CONTENT.md's first postcard.
PaperCard.NOTE = {
	title = "The keys are yours",
	lines = {
		"My old pizzeria has seen better days. One oven is broken, and the neighbours have forgotten us.",
		"But the dough is good. Make them smile, fix her up a piece at a time, and she'll shine again.",
	},
	sign = "Pete",
	button = "Open the shop",
}

export type Spec = {
	title: string,
	lines: { string }?,
	centred: boolean?, -- the lines under the middle of the title (a single short one)
	sign: string?,
	stars: number?, -- the star row: how many are earned
	goals: { Goals.Line }?,
	foot: string?, -- one quiet line under the goals
	button: string,
}
export type View = { root: GuiObject, close: (View) -> () }

-- parent: a layer that fills the game's area; area: its size in its own px.
function PaperCard.show(parent: Instance, area: Vector2, compact: boolean, spec: Spec, onClose: () -> ()): View
	local root = Ui.new("TextButton", { Name = "Paper", Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 60, Parent = parent })
	local scrim = Ui.new("ImageLabel", { Name = "Scrim", BackgroundTransparency = 1, ImageTransparency = Motion.T.scrim, ScaleType = Enum.ScaleType.Stretch, ZIndex = 60, Parent = root })
	ScreenArea.coverSides(scrim)
	Art.apply(scrim, "ui_scrim")

	-- Short: a phone whose game area is under 300 px high.
	local short = compact and area.Y < 300
	local w = math.min(area.X - 32, if compact then 520 else 680)
	local padX, padY = if compact then 24 else 40, if short then 14 elseif compact then 18 else 34
	local gap = if short then 5 elseif compact then 8 else 16
	local innerW = w - padX * 2
	local titleSize = if compact then 24 else 34
	local textSize = if compact then 16 else 22

	local meta = Assets.Meta.panelSummary
	local panel = Ui.new("ImageLabel", {
		Name = "Card",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(w, 200),
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = meta.slice,
		ZIndex = 61,
		Parent = root,
	})
	Art.apply(panel, "ui_panel_summary")
	local content = Ui.new("Frame", {
		Name = "Content",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(innerW, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		ZIndex = 62,
		Parent = panel,
	}, {
		Ui.new("UIListLayout", { HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, gap), SortOrder = Enum.SortOrder.LayoutOrder }),
	})

	-- The title, with the star row at its right when there is one.
	local starSize = if compact then 24 else 34
	local head = Ui.new("Frame", { Name = "Head", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, titleSize + 6), LayoutOrder = 1, ZIndex = 62, Parent = content })
	local starsW = if spec.stars then Goals.MAX * (starSize + 2) + 8 else 0
	local title = Ui.text({
		Name = "Title",
		Text = spec.title,
		FontFace = Theme.Font.display,
		TextSize = titleSize,
		TextScaled = true,
		TextWrapped = false,
		TextXAlignment = if spec.stars then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center,
		Size = UDim2.new(1, -starsW, 1, 0),
		ZIndex = 62,
		Parent = head,
	})
	Ui.new("UITextSizeConstraint", { MinTextSize = 16, MaxTextSize = titleSize, Parent = title })
	if spec.stars then
		for i = 1, Goals.MAX do
			local earned = i <= spec.stars
			local star = Ui.new("ImageLabel", {
				Name = "Star" .. i,
				BackgroundTransparency = 1,
				ScaleType = Enum.ScaleType.Fit,
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -(Goals.MAX - i) * (starSize + 2), 0.5, 0),
				Size = UDim2.fromOffset(starSize, starSize),
				ImageColor3 = if earned then Color3.new(1, 1, 1) else C.mutedInk,
				ImageTransparency = if earned then 0 else 0.72,
				ZIndex = 62,
				Parent = head,
			})
			Art.apply(star, "icon_xp_star")
		end
	end

	for i, line in spec.lines or {} do
		Ui.text({
			Name = "Line" .. i,
			Text = line,
			FontFace = Theme.Font.bodySemi,
			TextSize = textSize,
			TextXAlignment = if spec.centred then Enum.TextXAlignment.Center else Enum.TextXAlignment.Left,
			AutomaticSize = Enum.AutomaticSize.Y,
			Size = UDim2.new(1, 0, 0, 0),
			LayoutOrder = 1 + i,
			ZIndex = 62,
			Parent = content,
		})
	end
	if spec.sign then
		Ui.text({ Name = "Sign", Text = spec.sign, FontFace = Theme.Font.display, TextSize = textSize + 4, TextColor3 = C.tomato, TextXAlignment = Enum.TextXAlignment.Right, Size = UDim2.new(1, 0, 0, textSize + 6), LayoutOrder = 10, ZIndex = 62, Parent = content })
	end

	local rowH = if short then 24 elseif compact then 28 else 40
	local mark = if compact then 20 else 28
	for i, goal in spec.goals or {} do
		local row = Ui.new("Frame", { Name = "Goal" .. i, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, rowH), LayoutOrder = 10 + i, ZIndex = 62, Parent = content })
		if goal.done then
			local check = Ui.new("ImageLabel", { Name = "Check", BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, ImageColor3 = C.success, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0, 0.5), Size = UDim2.fromOffset(mark, mark), ZIndex = 62, Parent = row })
			Art.apply(check, "icon_save_check_mark")
		else
			Ui.new("Frame", { Name = "Open", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 3, 0.5, 0), Size = UDim2.fromOffset(mark - 6, mark - 6), ZIndex = 62, Parent = row }, {
				Ui.round(),
				Ui.stroke(C.actionEdge, 2),
			})
		end
		Ui.text({ Name = "Text", Text = goal.text, FontFace = Theme.Font.bodySemi, TextSize = textSize, TextColor3 = if goal.done then C.success else C.ink, TextWrapped = false, Position = UDim2.fromOffset(mark + 10, 0), Size = UDim2.new(1, -(mark + 10) - 76, 1, 0), ZIndex = 62, Parent = row })
		Ui.text({ Name = "Count", Text = string.format("%d / %d", goal.have, goal.need), FontFace = Theme.Font.display, TextSize = textSize, TextColor3 = if goal.done then C.success else C.ink, TextWrapped = false, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0, 76, 1, 0), ZIndex = 62, Parent = row })
	end
	if spec.foot and not short then
		Ui.text({ Name = "Foot", Text = spec.foot, FontFace = Theme.Font.bodySemi, TextSize = textSize, TextColor3 = C.action, TextXAlignment = Enum.TextXAlignment.Center, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 0), LayoutOrder = 30, ZIndex = 62, Parent = content })
	end

	local closed = false
	local view: View
	local button = Widgets.button(spec.button, function()
		view:close()
	end)
	button.frame.Name = "CloseButton"
	button.frame.LayoutOrder = 40
	button.frame.ZIndex = 62
	button.frame.Size = UDim2.fromOffset(if compact then 220 else 300, if compact then 54 else 72)
	button.frame.Parent = content

	-- The card follows its content. Sizes are read without the scales above it (the layer's and
	-- the entry's pop), so neither feeds back into it.
	local function fit()
		local k = if panel.AbsoluteSize.X > 0 then panel.AbsoluteSize.X / w else 1
		local h = math.min(math.ceil(content.AbsoluteSize.Y / k) + padY * 2, area.Y - 12)
		if math.abs(panel.Size.Y.Offset - h) >= 1 then
			panel.Size = UDim2.fromOffset(w, h)
		end
		panel.SliceScale = math.min(w / meta.width, h / meta.height)
	end
	content:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()
	if not Motion.reduced() then
		Motion.pop(Motion.scale(panel), 0.92, 1.02, 0.22)
	end

	view = {
		root = root,
		close = function(_v: View)
			if closed then
				return
			end
			closed = true
			root:Destroy()
			onClose()
		end,
	}
	return view
end

-- The day card's words, or nil on a plain day. Art for each card is not drawn yet (asked for as
-- DAY_CARDS_01): words only.
function PaperCard.day(snap: any): Spec?
	local card = if snap.card then DayCards.ById[snap.card] else nil
	return if card then { title = string.format("Day %d: %s", snap.day, card.name), lines = { card.line }, centred = true, button = "Open up" } else nil
end

-- The goals card's words for a snapshot: the star being worked on, or the last one earned.
-- fresh: opened because a star has just been earned.
function PaperCard.goals(snap: any, fresh: boolean?): Spec
	local p = Goals.progress(Goals.fromSnapshot(snap))
	local nextStar = p.next
	if fresh and p.stars > 0 then
		return {
			title = string.format("Star %d: %s!", p.stars, Goals.Stars[p.stars].name),
			stars = p.stars,
			lines = { if nextStar then string.format("You earned a star. Next: %s.", nextStar.name) else "You earned a star. More are on the way." },
			goals = if nextStar then nextStar.lines else nil,
			button = "Great!",
		}
	elseif nextStar then
		return { title = string.format("Star %d: %s", nextStar.star, nextStar.name), stars = p.stars, goals = nextStar.lines, button = "Back to work" }
	end
	return { title = "Every star so far!", stars = p.stars, lines = { "More stars are on the way." }, button = "Back to work" }
end

return PaperCard
