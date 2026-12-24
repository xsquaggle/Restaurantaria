--!strict
-- One cream card over everything, for words the game shows up front (slice 2): Pete's handover
-- note on a save's first day, the goals card (the star being worked on, its goals with their
-- counts and the stars earned) and the day's card (DayCards). Laid out from what it has to hold, so it is as tall as its
-- content and never taller than the screen; the rows tighten on the shortest phones and every
-- word keeps the type floors. Takes all input until its button closes it.
--
-- Supplied art: ui_panel_summary (the card), ui_button_primary_* (the button),
-- icon_xp_star (the stars), icon_save_check_mark (a met goal). The open ring of an unmet goal
-- is an interface mark.
-- The house look (Lawson, 22 Dec 2026: the level-up's look for every screen; the UI plan's
-- "one house panel, title and button" for these cards): the room behind is warmed and blurred,
-- never darkened; the plain card's title is the house lettering; and a star just earned lands
-- on its plaque with a burst and a bell after the ones before it have popped in.
-- Astra's v49 art, each used only once it is in the game (Art.has), so a missing upload leaves
-- today's look: ar62_pete_letter (NOTE-01: the note drawn on her letter sheet, which carries the
-- key and Pete's one signature, so the card's written "Pete" is left off), ar63_plaque_base and
-- ar63_plaque_star (the goals card's star row), ar68_day_<id> (the day card's picture). Every
-- word stays live text over the art.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Art = require(Shared.Art)
local Assets = require(Shared.Assets)
local DayCards = require(Shared.DayCards)
local Goals = require(Shared.Goals)
local Motion = require(script.Parent.Motion)
local ScreenArea = require(script.Parent.ScreenArea)
local Shine = require(script.Parent.Shine)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)
local Widgets = require(script.Parent.Widgets)

local C = Theme.Colour

local PaperCard = {}

-- Pete's note (NOTE-01, the copy in Astra's v49 ART-MAP). The button only puts the note away
-- (to the Order screen): "Open the shop" read like the coin shop. sign: shown only on the plain
-- card; the letter sheet has Pete's signature drawn on it.
-- How warm the room behind a card is (a share of Theme.Light.warmRoom).
PaperCard.WARM = 0.45
-- A star just earned: the stars pop onto the plaque this far apart, after the card has landed.
PaperCard.STAR_LEAD = 0.3
PaperCard.STAR_GAP = 0.12

PaperCard.NOTE = {
	title = "The keys are yours",
	lines = { "One oven's broken, but the dough is good. Make your first pizza. We'll fix this place together." },
	sign = "Pete",
	button = "Let's open!",
	letter = "ar62_pete_letter",
}

export type Spec = {
	title: string,
	lines: { string }?,
	centred: boolean?, -- the lines under the middle of the title (a single short one)
	sign: string?,
	stars: number?, -- the star row: how many are earned
	fresh: boolean?, -- the last of them has just been earned (it lands with its moment)
	goals: { Goals.Line }?,
	foot: string?, -- one quiet line under the goals
	button: string,
	letter: string?, -- art of a letter sheet to write the title, lines and button on (Pete's note)
	picture: string?, -- art shown beside the title, the lines beside it too (the day card)
	-- A second, quieter button left of the main one (the goals card's "Sound", the sound card's
	-- "Mute"). onPress gets the button, and so does made, once, when it is built, so its word
	-- can follow what it does. It never closes the card by itself.
	side: { text: string, onPress: (Widgets.Button) -> (), made: ((Widgets.Button) -> ())? }?,
	-- Rows of the caller's own between the words and the buttons (the sound card's slider):
	-- body(content, innerW, compact) parents them into `content`, LayoutOrder 20 to 29.
	body: ((GuiObject, number, boolean) -> ())?,
}
export type View = { root: GuiObject, close: (View) -> () }

------------------------------------------------------------------------------------------
-- Pete's letter (AR-62): a 1024 x 768 sheet, always drawn at 4:3. Where words may go, as
-- shares of the sheet, from Astra's notes: they keep clear of the key (top left), the flour
-- print (top right), the curl (bottom left) and the signature (bottom right).

local LETTER = {
	title = { 0.28, 0.12, 0.86, 0.28 },
	body = { 0.09, 0.32, 0.91, 0.70 },
	button = { 0.22, 0.74, 0.74, 0.93 },
	-- With the button below the sheet, the body may run down to just above the signature
	-- (its top is at about 0.78).
	bodyLong = { 0.09, 0.32, 0.91, 0.76 },
}

export type Box = { x: number, y: number, w: number, h: number }
-- Everything in px of the layer, from the top left of a holder that is the sheet plus, when
-- `below`, a band under it for the button. w, h: the holder's size.
export type LetterLayout = {
	w: number,
	h: number,
	sheet: Box,
	title: Box,
	body: Box,
	button: Box,
	below: boolean,
	titleSize: number,
	textSize: number,
}

-- Lines a paragraph of `chars` characters needs at `size` px in `width` px: about 0.55 em a
-- character, and a tenth of each line lost where words wrap. An estimate on the long side;
-- the live label still shrinks to fit (never under the 16 px floor).
local function linesFor(chars: number, size: number, width: number): number
	return math.max(1, math.ceil(chars * size * 0.55 / (width * 0.9)))
end

-- area: the layer's size in its own px; chars: the body's length. The sheet is as tall as the
-- area allows (8 px each side) up to 600 px wide on phones and 760 elsewhere. The button sits
-- on the sheet in its band; where that band is too small for the 54 px (72 px) button, or the
-- body would not fit its band at 16 px (26 px), the sheet shrinks and the button goes under it.
function PaperCard.letterLayout(area: Vector2, compact: boolean, chars: number): LetterLayout
	local textSize = if compact then 16 else 26
	local titleSize = if compact then 24 else 40
	local btnW, btnH = if compact then 220 else 300, if compact then 54 else 72
	-- Astra's smallest primary button is 168 x 48; narrower than that, the button goes below.
	local minW = 168
	local gap = if compact then 6 else 12
	local maxW = if compact then 600 else 760
	local availW, availH = area.X - 32, area.Y - 16
	local function sheetFor(height: number): (number, number)
		local h = math.floor(math.min(height, math.min(availW, maxW) * 3 / 4))
		return math.floor(h * 4 / 3), h
	end
	local function box(w: number, h: number, r: { number }): Box
		return { x = math.round(w * r[1]), y = math.round(h * r[2]), w = math.round(w * (r[3] - r[1])), h = math.round(h * (r[4] - r[2])) }
	end
	local function fits(b: Box): boolean
		return linesFor(chars, textSize, b.w) * textSize * 1.25 <= b.h
	end
	local w, h = sheetFor(availH)
	local band = box(w, h, LETTER.button)
	local below = band.h < btnH or band.w < minW or not fits(box(w, h, LETTER.body))
	local button: Box
	if below then
		w, h = sheetFor(availH - btnH - gap)
		local bw = math.min(btnW, w)
		button = { x = math.round((w - bw) / 2), y = h + gap, w = bw, h = btnH }
	else
		local bw = math.min(btnW, band.w)
		button = { x = band.x + math.round((band.w - bw) / 2), y = band.y + math.round((band.h - btnH) / 2), w = bw, h = btnH }
	end
	return {
		w = w,
		h = if below then h + gap + btnH else h,
		sheet = { x = 0, y = 0, w = w, h = h },
		title = box(w, h, LETTER.title),
		body = box(w, h, if below then LETTER.bodyLong else LETTER.body),
		button = button,
		below = below,
		titleSize = titleSize,
		textSize = textSize,
	}
end

local function letter(root: GuiObject, area: Vector2, compact: boolean, spec: Spec, onButton: () -> ())
	local text = table.concat(spec.lines or {}, "\n")
	local L = PaperCard.letterLayout(area, compact, #text)
	-- Sheet and button pop together, so they share one holder.
	local holder = Ui.new("Frame", {
		Name = "Letter",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(L.w, L.h),
		ZIndex = 61,
		Parent = root,
	})
	local sheet = Ui.new("ImageLabel", {
		Name = "Sheet",
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Stretch,
		Position = UDim2.fromOffset(L.sheet.x, L.sheet.y),
		Size = UDim2.fromOffset(L.sheet.w, L.sheet.h),
		ZIndex = 61,
		Parent = holder,
	})
	Art.apply(sheet, spec.letter :: string)
	-- Both labels shrink to their band rather than spill out of it, never under the floors
	-- (18 px for a heading, 16 for the body); the title may take two lines.
	local title = Ui.text({
		Name = "Title",
		Text = spec.title,
		FontFace = Theme.Font.display,
		TextScaled = true,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(L.title.x, L.title.y),
		Size = UDim2.fromOffset(L.title.w, L.title.h),
		ZIndex = 62,
		Parent = holder,
	})
	Ui.new("UITextSizeConstraint", { MinTextSize = 18, MaxTextSize = L.titleSize, Parent = title })
	local body = Ui.text({
		Name = "Body",
		Text = text,
		FontFace = Theme.Font.bodySemi,
		TextScaled = true,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		Position = UDim2.fromOffset(L.body.x, L.body.y),
		Size = UDim2.fromOffset(L.body.w, L.body.h),
		ZIndex = 62,
		Parent = holder,
	})
	Ui.new("UITextSizeConstraint", { MinTextSize = 16, MaxTextSize = L.textSize, Parent = body })
	local button = Widgets.button(spec.button, onButton)
	button.frame.Name = "CloseButton"
	button.frame.ZIndex = 62
	button.frame.Position = UDim2.fromOffset(L.button.x, L.button.y)
	button.frame.Size = UDim2.fromOffset(L.button.w, L.button.h)
	button.frame.Parent = holder
	if not Motion.reduced() then
		Motion.pop(Motion.scale(holder), 0.92, 1.02, 0.22)
	end
end

------------------------------------------------------------------------------------------
-- The star plaque (AR-63): a 4:1 base with five recesses, and one earned star (its side 174/1024
-- of the plaque's width, centred on its recess) in each of the first `stars` recesses, left to
-- right. Nothing on it moves, so it reads the same with reduced motion.

PaperCard.PLAQUE = {
	x = { 163 / 1024, 339 / 1024, 512 / 1024, 688 / 1024, 862 / 1024 },
	y = 126 / 256,
	star = 174 / 1024,
}

local function plaque(parent: GuiObject, width: number, stars: number): (ImageLabel, { ImageLabel })
	local made: { ImageLabel } = {}
	local base = Ui.new("ImageLabel", {
		Name = "Plaque",
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Stretch,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(width, width / 4),
		ZIndex = 62,
		Parent = parent,
	})
	Art.apply(base, "ar63_plaque_base")
	local P = PaperCard.PLAQUE
	for i = 1, math.clamp(stars, 0, #P.x) do
		local star = Ui.new("ImageLabel", {
			Name = "Star" .. i,
			BackgroundTransparency = 1,
			ScaleType = Enum.ScaleType.Fit,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(P.x[i], P.y),
			-- Square: the base's height is a quarter of its width.
			Size = UDim2.fromScale(P.star, P.star * 4),
			ZIndex = 63,
			Parent = base,
		})
		Art.apply(star, "ar63_plaque_star")
		table.insert(made, star)
	end
	return base, made
end

-- A star just earned: the stars already there pop onto the plaque one after another, each a
-- note higher; the new one lands last and larger, with a gold burst and a sound of its own
-- (SoundPlan "star.earned": no longer the oven's Ready bell). Nothing moves with reduced
-- motion (the stars are simply there).
local function starMoment(stars: { ImageLabel }, px: number)
	if #stars == 0 then
		return
	end
	if Motion.reduced() then
		-- The stars are simply there; the new one still has its sound.
		Motion.sound("star.earned")
		return
	end
	for i, star in stars do
		local scale = Motion.scale(star)
		scale.Scale = 0.001
		local last = i == #stars
		Motion.after(star, PaperCard.STAR_LEAD + (i - 1) * PaperCard.STAR_GAP + (if last then 0.1 else 0), function()
			if not star.Parent then
				return
			end
			if last then
				Motion.sound("star.earned")
				Motion.pop(scale, 0.4, 1.35, 0.36)
				Shine.burst(nil, star, {
					at = UDim2.fromScale(0.5, 0.5),
					count = 8,
					from = px * 0.3,
					to = px * 1.1,
					size = px * 0.34,
					colours = { Shine.GOLD, Shine.WARM },
					z = 64,
					seed = 7,
				})
			else
				Motion.sound("star.note", { step = i + 1 })
				Motion.pop(scale, 0.5, 1.18, 0.24)
			end
		end)
	end
end

-- The day card's picture: 56 px on a phone under 400 px high, 72 on a taller phone, 112 elsewhere.
function PaperCard.pictureSize(area: Vector2, compact: boolean): number
	return if not compact then 112 elseif area.Y < 400 then 56 else 72
end

-- parent: a layer that fills the game's area; area: its size in its own px.
function PaperCard.show(parent: Instance, area: Vector2, compact: boolean, spec: Spec, onClose: () -> ()): View
	local root = Ui.new("TextButton", { Name = "Paper", Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 60, Parent = parent })
	-- The room behind: warmed and (the 3D room) blurred, never darkened. The blur is the game's
	-- own while it runs; a layout check in Studio's edit mode leaves Lighting alone.
	local scrim = Ui.new("Frame", { Name = "Scrim", BackgroundColor3 = Theme.Light.warmRoom, BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 60, Parent = root })
	ScreenArea.coverSides(scrim)
	local blur: BlurEffect? = nil
	if game:GetService("RunService"):IsRunning() then
		local Lighting = game:GetService("Lighting")
		local stale = Lighting:FindFirstChild("PaperBlur")
		if stale then
			stale:Destroy()
		end
		local made = Instance.new("BlurEffect")
		made.Name = "PaperBlur"
		made.Size = 0
		made.Parent = Lighting
		blur = made
		root.Destroying:Connect(function()
			made:Destroy()
		end)
	end
	local function room(p: number)
		scrim.BackgroundTransparency = 1 - PaperCard.WARM * p
		if blur then
			blur.Size = Theme.Light.blur * p
		end
	end
	if Motion.reduced() then
		room(1)
	else
		Motion.run(scrim, 0.2, room)
	end

	local closed = false
	local view: View = {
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
	if spec.letter and Art.has(spec.letter) then
		letter(root, area, compact, spec, function()
			view:close()
		end)
		return view
	end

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

	-- Headings keep 18 px on phones (the compact floor) and the card's usual 16 elsewhere.
	local titleMin = if compact then 18 else 16
	-- The title in the house lettering, as large as its room holds; nil where even the floor
	-- size is too wide for one row (the caller then writes it as plain wrapping text).
	local scratch = Widgets.scratch(panel)
	local function lettered(parent: GuiObject, roomW: number, centred: boolean): number?
		local size = titleSize
		local made = Widgets.lettering(scratch, spec.title, size, Theme.Lettering.word, "Title")
		if made.w > roomW then
			made.root:Destroy()
			size = math.floor(size * roomW / made.w)
			if size < titleMin then
				return nil
			end
			made = Widgets.lettering(scratch, spec.title, size, Theme.Lettering.word, "Title")
			if made.w > roomW then
				made.root:Destroy()
				return nil
			end
		end
		made.root.Position = if centred then UDim2.fromScale(0.5, 0.5) else UDim2.new(0, made.w / 2, 0.5, 0)
		made.root.ZIndex = 62
		made.root.Parent = parent
		return made.h
	end
	local letterH = math.ceil(titleSize * 1.3) + 4
	-- The day card with its picture: the picture at the left, the title and lines beside it.
	-- Both are top-aligned so neither follows the other's measured height.
	local picture = if spec.picture and Art.has(spec.picture) then spec.picture else nil
	if picture then
		local side = PaperCard.pictureSize(area, compact)
		local gapX = if compact then 12 else 16
		-- At least the picture's height; taller when the words need it.
		local lead = Ui.new("Frame", { Name = "Lead", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, side), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 1, ZIndex = 62, Parent = content })
		local img = Ui.new("ImageLabel", { Name = "Picture", BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, Size = UDim2.fromOffset(side, side), ZIndex = 62, Parent = lead })
		Art.apply(img, picture)
		local words = Ui.new("Frame", {
			Name = "Words",
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(side + gapX, 0),
			Size = UDim2.new(1, -(side + gapX), 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			ZIndex = 62,
			Parent = lead,
		}, {
			Ui.new("UIListLayout", { Padding = UDim.new(0, gap), SortOrder = Enum.SortOrder.LayoutOrder }),
		})
		local titleRow = Ui.new("Frame", { Name = "TitleRow", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, letterH), LayoutOrder = 1, ZIndex = 62, Parent = words })
		if not lettered(titleRow, innerW - side - gapX, false) then
			titleRow.Size = UDim2.new(1, 0, 0, titleSize + 6)
			local title = Ui.text({
				Name = "Title",
				Text = spec.title,
				FontFace = Theme.Font.display,
				TextScaled = true,
				TextWrapped = false,
				Size = UDim2.fromScale(1, 1),
				ZIndex = 62,
				Parent = titleRow,
			})
			Ui.new("UITextSizeConstraint", { MinTextSize = titleMin, MaxTextSize = titleSize, Parent = title })
		end
		for i, line in spec.lines or {} do
			Ui.text({ Name = "Line" .. i, Text = line, FontFace = Theme.Font.bodySemi, TextSize = textSize, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 0), LayoutOrder = 1 + i, ZIndex = 62, Parent = words })
		end
	end

	-- The title, with the star row at its right when there is one: Astra's plaque when it is
	-- in the game (a two-line title beside it if need be), else the XP stars.
	local starSize = if compact then 24 else 34
	local plaqueW = if short then 160 elseif compact then 176 else 256
	local usePlaque = spec.stars ~= nil and Art.has("ar63_plaque_base") and Art.has("ar63_plaque_star")
	local headH = math.max(letterH, if usePlaque then plaqueW / 4 else 0)
	local head = if picture then nil else Ui.new("Frame", { Name = "Head", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, headH), LayoutOrder = 1, ZIndex = 62, Parent = content })
	if head then
		local starsW = if usePlaque then plaqueW + 8 elseif spec.stars then Goals.MAX * (starSize + 2) + 8 else 0
		local titleBox = Ui.new("Frame", { Name = "TitleRow", BackgroundTransparency = 1, Size = UDim2.new(1, -starsW, 1, 0), ZIndex = 62, Parent = head })
		if not lettered(titleBox, innerW - starsW, spec.stars == nil) then
			local title = Ui.text({
				Name = "Title",
				Text = spec.title,
				FontFace = Theme.Font.display,
				TextSize = titleSize,
				TextScaled = true,
				TextWrapped = usePlaque,
				TextXAlignment = if spec.stars then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center,
				Size = UDim2.fromScale(1, 1),
				ZIndex = 62,
				Parent = titleBox,
			})
			Ui.new("UITextSizeConstraint", { MinTextSize = titleMin, MaxTextSize = titleSize, Parent = title })
		end
	end
	if head and usePlaque then
		local _, earned = plaque(head, plaqueW, spec.stars :: number)
		if spec.fresh then
			starMoment(earned, plaqueW * PaperCard.PLAQUE.star)
		end
	elseif head and spec.stars then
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

	-- With a picture the lines are already beside it.
	local lines = if picture then nil else spec.lines
	for i, line in lines or {} do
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

	if spec.body then
		spec.body(content, innerW, compact)
	end

	local buttonW, buttonH = if compact then 220 else 300, if compact then 54 else 72
	local button = Widgets.button(spec.button, function()
		view:close()
	end)
	button.frame.Name = "CloseButton"
	button.frame.ZIndex = 62
	local side = spec.side
	if side then
		-- Both in one row, so the card is no taller for it. On a narrow card the side button
		-- keeps at least 96 px and the main one gives way.
		local gapX = if compact then 10 else 16
		local sideW = math.clamp(innerW - buttonW - gapX, 96, if compact then 150 else 200)
		local mainW = math.min(buttonW, innerW - gapX - sideW)
		local row = Ui.new("Frame", { Name = "Buttons", BackgroundTransparency = 1, Size = UDim2.fromOffset(sideW + gapX + mainW, buttonH), LayoutOrder = 40, ZIndex = 62, Parent = content })
		local second: Widgets.Button
		second = Widgets.button(side.text, function()
			side.onPress(second)
		end, "secondary")
		second.frame.Name = "SideButton"
		second.frame.ZIndex = 62
		second.frame.Size = UDim2.fromOffset(sideW, buttonH)
		second.frame.Parent = row
		button.frame.Position = UDim2.fromOffset(sideW + gapX, 0)
		button.frame.Size = UDim2.fromOffset(mainW, buttonH)
		button.frame.Parent = row
		if side.made then
			side.made(second)
		end
	else
		button.frame.LayoutOrder = 40
		button.frame.Size = UDim2.fromOffset(buttonW, buttonH)
		button.frame.Parent = content
	end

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
	return view
end

-- The day card's words, or nil on a plain day, with Astra's picture for it (AR-68, one per day
-- id; words only until it is in the game).
function PaperCard.day(snap: any): Spec?
	local card = if snap.card then DayCards.ById[snap.card] else nil
	return if card then { title = string.format("Day %d: %s", snap.day, card.name), lines = { card.line }, centred = true, button = "Open up", picture = "ar68_day_" .. card.id } else nil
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
			fresh = true,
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
