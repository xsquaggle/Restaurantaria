--!strict
-- The level-up card: over the shift summary once the save has the shift's XP and a perk choice
-- is owed. It names the level, shows that level's free unlock and asks the player to choose one
-- of the perks on offer; the server applies the choice from the next shift.
--
-- Look: Lawson's approved direction of 2026-12-20 (Level-2-approved-direction.png): a red
-- framed cream panel, a chef hat and chunky "LEVEL n!" lettering, a green unlock banner, and
-- three perk cards, each a picture, a name and its benefit in a mint pill. Where everything
-- lies and how it moves is LevelUpPlan (pure, checked offline); this module builds and plays it.
-- The perks, their names and what they do are the game's own (Progression): the picture's perk
-- names were illustrative.
--
-- Supplied art, already in the game: icon_coin (Bigger tips), ar68_day_rush and ar68_day_team
-- (Astra's AR-68 stopwatch and guests: More patience and Lunch rush; the approved picture uses
-- the same two), ar66_fx_glint (the gold sparkles), topping_<art>_1 (the new topping),
-- ar67_unlock_* (the pizza levels 4 to 6 open), icon_save_check_mark (the chosen card's check),
-- ui_scrim, fx_select_ring (through Shine).
-- Lawson's final pieces of 21 Dec 2026 (AR-69 to AR-73): lvl_panel, lvl_card, lvl_banner,
-- lvl_pill, lvl_hat, lvl_burst. Where one is missing (a fresh place before upload) the card
-- uses the art it had before (ui_panel_summary, ui_button_secondary_idle, a plain strip) and
-- shows no hat and no title marks.
-- Every word is live text. The chunky lettering is live text too: a tinted face with a dark
-- outline standing on a darker side, so it reads the same for every level and name.
-- Light (rays, the edge glow, twinkle bursts, confetti) is Shine's, with its declared
-- stand-ins.
--
-- Motion (LevelUpPlan.T): the panel lands, the hat drops in, "LEVEL" pops and the number slams
-- down; the banner opens and "UNLOCKED!" stamps; the cards are dealt up one by one. While it
-- waits the cards float, their pictures sway and their sparkles twinkle. A press sinks a card
-- into its lip; a choice pops it, lands a check on it and steps the others back; once the save
-- has it, the card leaves. A tap anywhere skips the arrival. Reduced motion: short fades only.
-- A card rebuilt for the same level (the layout changed) comes back at rest, without replaying
-- its arrival or its sounds.
--
-- Sound slots (Motion.hooks, filled by Sounds): rank (the number lands), unlock (the stamp
-- lands), deal (each card lands), perkChosen (the choice).

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Art = require(Shared.Art)
local Assets = require(Shared.Assets)
local Progression = require(Shared.Progression)
local Recipes = require(Shared.Recipes)
local LevelUpPlan = require(script.Parent.LevelUpPlan)
local Motion = require(script.Parent.Motion)
local MotionPlan = require(script.Parent.MotionPlan)
local ScreenArea = require(script.Parent.ScreenArea)
local Shine = require(script.Parent.Shine)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)

local C = Theme.Colour
local T = LevelUpPlan.T
local WHITE = Color3.new(1, 1, 1)

local LevelUpCard = {}

-- Colours read from the approved picture.
local INK = {
	outline = Color3.fromHex("#482011"),
	side = Color3.fromHex("#8A4320"),
	wordTop = Color3.fromHex("#FFFDF4"),
	wordBottom = Color3.fromHex("#F4BE84"),
	numberTop = Color3.fromHex("#FFEA5A"),
	numberBottom = Color3.fromHex("#F5981B"),
	numberSide = Color3.fromHex("#9A4A12"),
	nameTop = Color3.fromHex("#FFFEFA"),
	nameBottom = Color3.fromHex("#FFEBC4"),
	topping = Color3.fromHex("#234930"),
	stampTop = Color3.fromHex("#CBFD84"),
	stampBottom = Color3.fromHex("#7CF25C"),
	stampOutline = Color3.fromHex("#104824"),
	stampSide = Color3.fromHex("#0B3518"),
	benefit = Color3.fromHex("#154E4B"),
	gold = "#FFCB3A",
	goldEdge = "#522810",
	note = Color3.fromHex("#3F6B45"),
	pressed = Color3.fromRGB(240, 228, 212),
	coinEdge = Color3.fromRGB(196, 120, 20),
}
local RAY_LIGHT = Color3.fromRGB(255, 232, 168)
local EDGE_LIGHT = Color3.fromRGB(255, 212, 120)
local GLINT = "ar66_fx_glint"
local CHECK = "icon_save_check_mark"

-- The words for a level's unlock: the topping's name and the pizzas it opens.
function LevelUpCard.unlockLines(level: number): (string?, string?)
	local u = Progression.Unlocks[level]
	if not u then
		return nil, nil
	end
	local ingredient = Recipes.Ingredients[u.topping]
	local names = {}
	for _, id in u.recipes do
		local r = Recipes.ById[id]
		if r then
			table.insert(names, r.name)
		end
	end
	local topping = "New topping: " .. (if ingredient then ingredient.name else u.topping)
	local pizzas = if #names > 0 then (if #names == 1 then "New pizza: " else "New pizzas: ") .. table.concat(names, ", ") else nil
	return topping, pizzas
end

-- AR-67's pizza for the recipe a level opens (levels 4 to 6), by Recipes id, so it follows the
-- recipe if the unlock order changes.
local UNLOCK_PIZZA: { [string]: string } = {
	mushpep = "ar67_unlock_mushroom_pepperoni",
	garden = "ar67_unlock_garden",
	halfolive = "ar67_unlock_half_half",
}

-- The picture of the pizza a level opens, if it has one (not whether it is uploaded yet).
function LevelUpCard.unlockPicture(level: number): string?
	local u = Progression.Unlocks[level]
	if not u then
		return nil
	end
	for _, id in u.recipes do
		if UNLOCK_PIZZA[id] then
			return UNLOCK_PIZZA[id]
		end
	end
	return nil
end

-- Loads the card's art ahead of its first showing, so nothing arrives late into the motion.
local preloaded = false
function LevelUpCard.preload()
	if preloaded then
		return
	end
	preloaded = true
	local names = { "lvl_panel", "lvl_card", "lvl_banner", "lvl_pill", "lvl_hat", "lvl_burst", GLINT, CHECK, "ui_scrim" }
	for _, art in UNLOCK_PIZZA do
		table.insert(names, art)
	end
	for _, picture in LevelUpPlan.Pictures do
		for _, piece in picture.pieces do
			table.insert(names, piece.art)
		end
	end
	local have = {}
	for _, name in names do
		if Art.has(name) and not table.find(have, name) then
			table.insert(have, name)
		end
	end
	Art.preload(have)
end

-- Levels whose card has already arrived in this session: a rebuilt card does not arrive again.
-- Studio-only test hook: the LocalPlayer attribute RestaurantariaLevelUpFresh (true) makes every
-- card arrive, so the arrival can be captured more than once in one play.
local arrived: { [number]: boolean } = {}

local function alwaysFresh(): boolean
	local player = Players.LocalPlayer
	return RunService:IsStudio() and player ~= nil and player:GetAttribute("RestaurantariaLevelUpFresh") == true
end

------------------------------------------------------------------------------------------
-- Small pieces

-- Everything under `root` that can fade, with the transparency it rests at. `apply`: a part
-- that fades itself (a label whose words carry an outline of their own, see `gilded`).
type Parts = { { inst: Instance, prop: string, rest: number, apply: ((number) -> ())? } }

-- Labels with an amount drawn in gold: their words are rich text, and a rich-text outline does
-- not follow the label's own transparency, so each such label has a function that writes its
-- words again for a level of light (1 at rest, 0 gone).
local gildedLabels: { [Instance]: (number) -> () } = setmetatable({}, { __mode = "k" }) :: any

local function collect(root: Instance, skip: { Instance }?): Parts
	local parts: Parts = {}
	local skipped: { [Instance]: boolean } = {}
	for _, inst in skip or {} do
		skipped[inst] = true
	end
	local function walk(inst: Instance)
		if skipped[inst] then
			return
		end
		if inst:IsA("GuiObject") and inst.BackgroundTransparency < 1 then
			table.insert(parts, { inst = inst, prop = "BackgroundTransparency", rest = inst.BackgroundTransparency })
		end
		if inst:IsA("ImageLabel") then
			table.insert(parts, { inst = inst, prop = "ImageTransparency", rest = inst.ImageTransparency })
		elseif inst:IsA("TextLabel") then
			table.insert(parts, { inst = inst, prop = "TextTransparency", rest = inst.TextTransparency })
			if gildedLabels[inst] then
				table.insert(parts, { inst = inst, prop = "", rest = 0, apply = gildedLabels[inst] })
			end
		elseif inst:IsA("UIStroke") then
			table.insert(parts, { inst = inst, prop = "Transparency", rest = inst.Transparency })
		end
		for _, child in inst:GetChildren() do
			walk(child)
		end
	end
	walk(root)
	return parts
end

-- e: 1 at rest, 0 gone.
local function setLevel(parts: Parts, e: number)
	for _, part in parts do
		if part.apply then
			part.apply(e)
		else
			(part.inst :: any)[part.prop] = 1 + (part.rest - 1) * e
		end
	end
end

-- Writes `label`'s words with `amount` in gold, outlined (`edge` px), and the rest plain, and
-- keeps the outline fading with the label.
local function gilded(label: TextLabel, before: string, amount: string, after: string, gold: string, goldEdge: string, edge: number)
	local shown = -1
	local function write(e: number)
		local t = math.floor((1 - math.clamp(e, 0, 1)) * 20 + 0.5) / 20
		if t == shown then
			return
		end
		shown = t
		label.Text = if amount == ""
			then before .. after
			else string.format('%s<font color="%s"><stroke color="%s" thickness="%d" joins="round" transparency="%.2f">%s</stroke></font>%s', before, gold, goldEdge, edge, t, amount, after)
	end
	label.RichText = true
	gildedLabels[label] = write
	write(1)
end

-- A text outline as a share of the text's size, so it keeps its weight on every screen and under
-- the card layer's scale.
local function outline(colour: Color3, share: number, size: number): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = colour
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	local scaled = pcall(function()
		(stroke :: any).StrokeSizingMode = (Enum :: any).StrokeSizingMode.ScaledSize
	end)
	stroke.Thickness = if scaled then share else math.max(1, share * size)
	return stroke
end

-- A line's width at a size, in the layer's own units, from the engine when it has measured it.
-- The engine measures in screen px: the scratch label's Unit attribute is how many of those one
-- unit of the layer is (the summary layer is drawn larger on tall screens).
local function widthOf(scratch: TextLabel, text: string, font: Font, size: number): number
	scratch.FontFace = font
	scratch.TextSize = size
	scratch.Text = text
	local w = scratch.TextBounds.X / (scratch:GetAttribute("Unit") or 1)
	if w <= 0 then
		w = LevelUpPlan.textWidth(text, size) * 1.15
	end
	return math.ceil(w)
end

-- Chunky lettering in live text: the face (tinted top to bottom, outlined) stands on a darker
-- side `depth` below it, itself outlined, as the approved picture's letters do.
type Lettering = { root: Frame, w: number, h: number }
type LetterStyle = { top: Color3, bottom: Color3, outline: Color3, side: Color3, stroke: number, depth: number }

local function lettering(scratch: TextLabel, text: string, size: number, style: LetterStyle, name: string): Lettering
	local font = Theme.Font.display
	local pad = math.ceil(size * style.stroke) + 2
	local depth = math.max(1, math.round(size * style.depth))
	local w = widthOf(scratch, text, font, size) + 2 * pad
	local h = math.ceil(size * 1.3) + depth
	local root = Ui.new("Frame", { Name = name, BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(w, h) })
	local function layer(layerName: string, colour: Color3, dy: number, z: number): TextLabel
		return Ui.text({
			Name = layerName,
			Text = text,
			FontFace = font,
			TextSize = size,
			TextColor3 = colour,
			TextWrapped = false,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextYAlignment = Enum.TextYAlignment.Center,
			Position = UDim2.fromOffset(0, dy),
			Size = UDim2.new(1, 0, 1, -depth),
			ZIndex = z,
			Parent = root,
		})
	end
	local under = layer("Under", style.outline, depth, 1)
	outline(style.outline, style.stroke, size).Parent = under
	local side = layer("Side", style.side, depth, 2)
	local face = layer("Face", WHITE, 0, 3)
	outline(style.outline, style.stroke, size).Parent = face
	Ui.new("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, style.top),
			ColorSequenceKeypoint.new(0.5, style.top),
			ColorSequenceKeypoint.new(1, style.bottom),
		}),
		Parent = face,
	})
	-- Layout checks read the face only: the layers under it are the same word.
	under:SetAttribute("AuditSkip", true)
	side:SetAttribute("AuditSkip", true)
	return { root = root, w = w, h = h }
end

-- A nine-sliced stand-in piece, scaled with the card.
local function sliced(name: string, art: string, meta: any, s: number, props: { [string]: any }): ImageLabel
	props.Name = name
	props.BackgroundTransparency = 1
	props.ScaleType = Enum.ScaleType.Slice
	props.SliceCenter = meta.slice
	props.SliceScale = s / meta.scale
	local image = Ui.new("ImageLabel", props)
	Art.apply(image, art)
	return image
end

------------------------------------------------------------------------------------------

export type View = {
	holder: GuiObject,
	level: number,
	-- Removes the card at once.
	destroy: (View) -> (),
	failed: (View, string?) -> (),
	-- True from the choice until the card has gone: it is leaving by itself.
	busy: (View) -> boolean,
	-- The save has the choice (the snapshot no longer asks for it): the card may leave.
	confirm: (View) -> (),
}

type Card = {
	id: string,
	name: string,
	index: number,
	height: number, -- the card's own height, px
	pin: number, -- 1: it grows from its top edge (the chosen card)
	away: number, -- the side it tips to when another card is chosen: -1 left, 1 right
	slot: Frame,
	float: Frame,
	body: Frame,
	scale: UIScale,
	surface: GuiObject,
	face: Frame,
	picture: Frame?,
	pictureScale: UIScale?,
	pieces: { { holder: Frame, image: ImageLabel, piece: LevelUpPlan.Piece } },
	glints: { { image: ImageLabel, px: number, k: number, underCheck: boolean } },
	pill: GuiObject?,
	check: Frame?,
	glow: Shine.EdgeGlow,
	parts: Parts,
	hit: TextButton,
	-- What the card's place and size are made of; `place` turns them into properties.
	rise: number,
	pop: number,
	tilt: number,
	lift: number,
	sink: number,
	chosen: number,
	dim: number,
	shake: number,
	floats: boolean,
}

-- parent: the summary layer; area: its size in its own units; choice:
-- snapshot.progress.perkChoice ({ level, offer }); onChoose(perkId, done) sends the choice and
-- calls done(ok) with the result; onGone: the card has left by itself after a saved choice.
function LevelUpCard.show(parent: Instance, area: Vector2, compact: boolean, choice: any, onChoose: (string, (boolean) -> ()) -> (), onGone: (() -> ())?): View
	LevelUpCard.preload()
	local level: number = choice.level
	local reduced = Motion.reduced()
	local replay = arrived[level] == true and not alwaysFresh()
	arrived[level] = true

	-- Takes all input over the summary: the shift goes on only once a perk is chosen.
	local holder = Ui.new("TextButton", {
		Name = "LevelUp",
		Text = "",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 40,
		Parent = parent,
	})
	local scratch = Ui.text({ Name = "Measure", Visible = false, TextWrapped = false, Size = UDim2.fromOffset(4000, 200), Parent = holder })
	scratch:SetAttribute("AuditSkip", true)
	local unit = 1
	local above: Instance? = parent
	while above and not above:IsA("LayerCollector") do
		local layerScale = above:FindFirstChildOfClass("UIScale")
		if layerScale then
			unit *= layerScale.Scale
		end
		above = above.Parent
	end
	scratch:SetAttribute("Unit", unit)

	-- The same depth as the summary's scrim: drawn solid it blacked out the whole shop up to the
	-- top bar (device pass 2026-12-18).
	local scrim = Ui.new("ImageLabel", { Name = "Scrim", BackgroundTransparency = 1, ImageTransparency = Motion.T.scrim, ScaleType = Enum.ScaleType.Stretch, ZIndex = 1, Parent = holder })
	ScreenArea.coverSides(scrim)
	Art.apply(scrim, "ui_scrim")

	-- The perks on offer and the words of their benefits.
	local offer: { Progression.Perk } = {}
	for _, id in choice.offer do
		local perk = Progression.PerkById[id]
		if perk then
			table.insert(offer, perk)
		end
	end
	do
		local shown = {}
		for i, at in LevelUpPlan.order(#offer, level) do
			shown[i] = offer[at]
		end
		offer = shown
	end
	local unlock = Progression.Unlocks[level]
	local L = LevelUpPlan.layout(area, compact, #offer, unlock ~= nil, function(size: number): number
		local widest = 0
		for _, perk in offer do
			-- A little over the plain line: its amount is outlined.
			widest = math.max(widest, widthOf(scratch, Progression.benefit(perk.effect), Theme.Font.bodyBold, size) + 6)
		end
		return widest
	end)
	local s = L.s
	-- Px amounts in the motion table are the approved picture's; they shrink with the card, to
	-- no less than half.
	local k = math.max(s, 0.5)
	local P = L.panel

	------------------------------------------------------------------------------------
	-- Light behind the panel.
	local centre = UDim2.fromOffset(P.x + P.w / 2, P.y + P.h / 2)
	local rays = Shine.rays(holder, { at = centre, radius = P.w * 0.64, count = 16, colour = RAY_LIGHT, opacity = 0.42, width = 0.11, z = 2 })
	rays.setLevel(0)
	local edge = Shine.edgeGlow(holder, { colour = EDGE_LIGHT, opacity = 0.6, layers = if compact then 10 else 14, step = if compact then 2.5 else 3.5, z = 2 })
	edge.root.Position = centre
	edge.root.Size = UDim2.fromOffset(P.w, P.h)
	edge.setLevel(0)

	------------------------------------------------------------------------------------
	-- The panel.
	local card = Ui.new("Frame", {
		Name = "Card",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = centre,
		Size = UDim2.fromOffset(P.w, P.h),
		ZIndex = 3,
		Parent = holder,
	})
	local panel: ImageLabel
	local panelCorner: number
	if Art.has("lvl_panel") then
		panel = sliced("Panel", "lvl_panel", Assets.Meta.levelPanel, s, { Size = UDim2.fromScale(1, 1), ZIndex = 1, Parent = card })
		panelCorner = Assets.Meta.levelPanel.corner * s
	else
		local meta = Assets.Meta.panelSummary
		panel = Ui.new("ImageLabel", {
			Name = "Panel",
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			ScaleType = Enum.ScaleType.Slice,
			SliceCenter = meta.slice,
			SliceScale = math.min(P.w / meta.width, P.h / meta.height),
			ZIndex = 1,
			Parent = card,
		})
		Art.apply(panel, "ui_panel_summary")
		panelCorner = 45 * panel.SliceScale
	end
	edge.setCorner(panelCorner)
	local content = Ui.new("Frame", { Name = "Content", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 2, Parent = card })

	------------------------------------------------------------------------------------
	-- The title: [marks] hat LEVEL n! [marks], centred as one group on the panel's top band.
	local word, number = LevelUpPlan.titleWords(level)
	local wordStyle: LetterStyle = { top = INK.wordTop, bottom = INK.wordBottom, outline = INK.outline, side = INK.side, stroke = 0.055, depth = 0.1 }
	local numberStyle: LetterStyle = { top = INK.numberTop, bottom = INK.numberBottom, outline = INK.outline, side = INK.numberSide, stroke = 0.055, depth = 0.1 }
	local titleFrame = Ui.new("Frame", { Name = "Title", BackgroundTransparency = 1, Position = UDim2.fromOffset(L.title.x, L.title.y), Size = UDim2.fromOffset(L.title.w, L.title.h), ZIndex = 5, Parent = content })
	local wordL = lettering(scratch, word, L.titleSize, wordStyle, "Word")
	local numberL = lettering(scratch, number, L.numberSize, numberStyle, "Number")
	local hasHat, hasBurst = Art.has("lvl_hat"), Art.has("lvl_burst")
	local hatW = if hasHat then math.round(L.hat * Assets.Meta.levelHat.aspect) else 0
	local burstW = if hasBurst then math.round(L.burst * Assets.Meta.levelBurst.aspect) else 0
	local gapHat = if hasHat then math.round(L.titleSize * 0.06) else 0
	local gapNumber = math.round(L.titleSize * 0.1)
	-- The marks' canvas has clear space at its sides: the gap is measured to the drawing.
	local gapBurst = if hasBurst then math.round(L.titleSize * 0.3 - burstW * Assets.Meta.levelBurst.side) else 0
	local groupW = hatW + gapHat + wordL.w + gapNumber + numberL.w
	local titleY = math.round(L.title.h * LevelUpPlan.PICTURE.titleCentre / LevelUpPlan.PICTURE.titleRow)
	local x = math.round((L.title.w - groupW) / 2)
	local hat: ImageLabel? = nil
	if hasHat then
		local image = Ui.new("ImageLabel", {
			Name = "Hat",
			BackgroundTransparency = 1,
			ScaleType = Enum.ScaleType.Fit,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(x + hatW / 2, titleY - math.round(L.titleSize * 0.04)),
			Size = UDim2.fromOffset(hatW, L.hat),
			ZIndex = 3,
			Parent = titleFrame,
		})
		Art.apply(image, "lvl_hat")
		hat = image
	end
	x += hatW + gapHat
	wordL.root.Position = UDim2.fromOffset(x + wordL.w / 2, titleY)
	wordL.root.Rotation = -2
	wordL.root.ZIndex = 2
	wordL.root.Parent = titleFrame
	x += wordL.w + gapNumber
	-- The number breathes in its own frame, so its slam and its breath never share a scale.
	local numberBreath = Ui.new("Frame", {
		Name = "NumberBreath",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(x + numberL.w / 2, titleY - math.round(L.titleSize * 0.03)),
		Size = UDim2.fromOffset(numberL.w, numberL.h),
		ZIndex = 4,
		Parent = titleFrame,
	})
	local breath = Ui.new("UIScale", { Name = "Breath", Scale = 1, Parent = numberBreath })
	numberL.root.Position = UDim2.fromScale(0.5, 0.5)
	numberL.root.Rotation = 5
	numberL.root.Parent = numberBreath
	local marks: { ImageLabel } = {}
	if hasBurst then
		local left = math.round((L.title.w - groupW) / 2) - gapBurst - burstW / 2
		local right = math.round((L.title.w + groupW) / 2) + gapBurst + burstW / 2
		for i, at in { left, right } do
			local mark = Ui.new("ImageLabel", {
				Name = if i == 1 then "MarkLeft" else "MarkRight",
				BackgroundTransparency = 1,
				ScaleType = Enum.ScaleType.Stretch,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromOffset(at, titleY + math.round(L.titleSize * 0.06)),
				Size = UDim2.fromOffset(burstW, L.burst),
				ZIndex = 1,
				Parent = titleFrame,
			})
			Art.apply(mark, "lvl_burst")
			if i == 2 then
				-- The same piece, mirrored.
				local canvas = Assets.Meta.levelBurst.size
				local size = Art.size("lvl_burst") or Vector2.new(canvas, canvas)
				mark.ImageRectOffset = Vector2.new(size.X, 0)
				mark.ImageRectSize = Vector2.new(-size.X, size.Y)
			end
			table.insert(marks, mark)
		end
	end

	------------------------------------------------------------------------------------
	-- The unlock banner: the new topping, its name and "UNLOCKED!", centred as one group.
	local banner: Frame? = nil
	local bannerIcon: ImageLabel? = nil
	local stamp: Lettering? = nil
	if unlock and L.banner then
		local B = L.banner
		local frame = Ui.new("Frame", { Name = "Unlock", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(B.x + B.w / 2, B.y + B.h / 2), Size = UDim2.fromOffset(B.w, B.h), ZIndex = 4, Parent = content })
		banner = frame
		local lip = 0
		if Art.has("lvl_banner") then
			sliced("Plate", "lvl_banner", Assets.Meta.levelBanner, s, { Size = UDim2.fromScale(1, 1), ZIndex = 1, Parent = frame })
			lip = Assets.Meta.levelBanner.lip * s
		else
			-- No banner art yet: the plain strip the card had before.
			Ui.new("Frame", { Name = "Plate", BackgroundColor3 = C.paper, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 1, Parent = frame }, { Ui.corner(12), Ui.stroke(C.actionEdge, 2) })
		end
		local ingredient = Recipes.Ingredients[unlock.topping]
		local toppingName = if ingredient then ingredient.name else unlock.topping
		local pizzas = {}
		for _, id in unlock.recipes do
			local r = Recipes.ById[id]
			if r then
				table.insert(pizzas, r.name)
			end
		end
		-- The pizza the level opens stands at the banner's right end, once uploaded.
		local pizzaArt = LevelUpCard.unlockPicture(level)
		if pizzaArt and not Art.has(pizzaArt) then
			pizzaArt = nil
		end
		local twoLines = not compact
		local note = LevelUpPlan.pizzaNote(toppingName, pizzas, not twoLines)
		local faceH = B.h - lip
		local mainY = if note and twoLines then math.round(faceH * 0.38) else math.round(faceH / 2)
		local textSize = if note and twoLines then math.round(L.bannerText * 0.88) else L.bannerText
		local stampL = lettering(scratch, LevelUpPlan.UNLOCKED, textSize, { top = INK.stampTop, bottom = INK.stampBottom, outline = INK.stampOutline, side = INK.stampSide, stroke = 0.07, depth = 0.09 }, "Stamp")
		stamp = stampL
		local nameW = widthOf(scratch, toppingName, Theme.Font.display, textSize)
		local iconPx = math.min(L.bannerIcon, math.round(faceH * 0.72))
		local gap = math.round(textSize * 0.32)
		local noteW = if note and not twoLines then widthOf(scratch, note, Theme.Font.bodyBold, L.bannerNote) else 0
		local total = iconPx + gap + nameW + gap + stampL.w + (if noteW > 0 then gap + noteW else 0)
		local bx = math.round((B.w - total) / 2)
		local icon = Ui.new("ImageLabel", {
			Name = "Topping",
			BackgroundTransparency = 1,
			ScaleType = Enum.ScaleType.Fit,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(bx + iconPx / 2, mainY),
			Size = UDim2.fromOffset(iconPx, iconPx),
			ZIndex = 3,
			Parent = frame,
		})
		if ingredient then
			Art.apply(icon, "topping_" .. ingredient.art .. "_1")
		end
		bannerIcon = icon
		bx += iconPx + gap
		Ui.text({
			Name = "Name",
			Text = toppingName,
			FontFace = Theme.Font.display,
			TextSize = textSize,
			TextColor3 = INK.topping,
			TextWrapped = false,
			TextXAlignment = Enum.TextXAlignment.Center,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.fromOffset(bx, mainY),
			Size = UDim2.fromOffset(nameW + 4, math.ceil(textSize * 1.3)),
			ZIndex = 3,
			Parent = frame,
		})
		bx += nameW + gap
		stampL.root.Position = UDim2.fromOffset(bx + stampL.w / 2, mainY - math.round(textSize * 0.02))
		stampL.root.Rotation = -2
		stampL.root.ZIndex = 4
		stampL.root.Parent = frame
		bx += stampL.w + gap
		if note then
			Ui.text({
				Name = "Pizzas",
				Text = note,
				FontFace = Theme.Font.bodyBold,
				TextSize = L.bannerNote,
				TextColor3 = INK.note,
				TextWrapped = false,
				TextXAlignment = if twoLines then Enum.TextXAlignment.Center else Enum.TextXAlignment.Left,
				AnchorPoint = Vector2.new(0, 0.5),
				Position = if twoLines then UDim2.fromOffset(0, math.round(faceH * 0.78)) else UDim2.fromOffset(bx, mainY),
				Size = if twoLines then UDim2.fromOffset(B.w, math.ceil(L.bannerNote * 1.3)) else UDim2.fromOffset(noteW, math.ceil(L.bannerNote * 1.3)),
				ZIndex = 3,
				Parent = frame,
			})
		end
		if pizzaArt then
			local px = math.round(faceH * 0.9)
			local pizza = Ui.new("ImageLabel", {
				Name = "Pizza",
				BackgroundTransparency = 1,
				ScaleType = Enum.ScaleType.Fit,
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.fromOffset(B.w - math.round(14 * s) - 4, math.round(faceH / 2)),
				Size = UDim2.fromOffset(px, px),
				ZIndex = 3,
				Parent = frame,
			})
			Art.apply(pizza, pizzaArt)
		end
	end

	------------------------------------------------------------------------------------
	-- "Choose 1 perk!" and its quiet note; a refused save puts its line here instead.
	local chooseFrame = Ui.new("Frame", { Name = "Choose", BackgroundTransparency = 1, Position = UDim2.fromOffset(L.choose.x, L.choose.y), Size = UDim2.fromOffset(L.choose.w, L.choose.h), ZIndex = 4, Parent = content })
	local chooseRow = Ui.new("Frame", { Name = "Row", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = chooseFrame }, {
		Ui.new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, math.round(L.chooseText * 0.4)),
		}),
	})
	local chooseBefore, chooseAmount, chooseAfter = string.match(LevelUpPlan.CHOOSE, "^(.-)(%d+)(.*)$")
	local chooseWords = Ui.text({ Name = "Words", LayoutOrder = 1, Text = LevelUpPlan.CHOOSE, FontFace = Theme.Font.display, TextSize = L.chooseText, TextWrapped = false, AutomaticSize = Enum.AutomaticSize.XY, Size = UDim2.fromOffset(0, 0), Parent = chooseRow })
	if chooseAmount then
		gilded(chooseWords, chooseBefore, chooseAmount, chooseAfter, INK.gold, INK.goldEdge, math.max(1, math.round(L.chooseText * 0.07)))
	end
	-- The answer that takes the question's place once a perk is picked.
	local pickedWords = Ui.text({ Name = "Picked", LayoutOrder = 1, Text = "", FontFace = Theme.Font.display, TextSize = L.chooseText, TextWrapped = false, AutomaticSize = Enum.AutomaticSize.XY, Size = UDim2.fromOffset(0, 0), Visible = false, Parent = chooseRow })
	local pickedScale = Ui.new("UIScale", { Name = "MotionScale", Scale = 1, Parent = pickedWords })
	Ui.text({ Name = "Dot", LayoutOrder = 2, Text = "•", FontFace = Theme.Font.display, TextSize = L.chooseNote, TextColor3 = C.mutedInk, TextWrapped = false, AutomaticSize = Enum.AutomaticSize.XY, Size = UDim2.fromOffset(0, 0), Parent = chooseRow })
	Ui.text({ Name = "When", LayoutOrder = 3, Text = LevelUpPlan.CHOOSE_NOTE, FontFace = Theme.Font.display, TextSize = L.chooseNote, TextColor3 = C.mutedInk, TextWrapped = false, AutomaticSize = Enum.AutomaticSize.XY, Size = UDim2.fromOffset(0, 0), Parent = chooseRow })
	local failNote = Ui.text({
		Name = "Note",
		Text = LevelUpPlan.SAVE_FAILED,
		FontFace = Theme.Font.bodyBold,
		TextSize = math.max(L.chooseNote, 16),
		TextColor3 = C.tomato,
		TextWrapped = false,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		Parent = chooseFrame,
	})

	------------------------------------------------------------------------------------
	-- The perk cards.
	local perks = Ui.new("Frame", { Name = "Perks", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 6, Parent = content })
	local nameStyle: LetterStyle = { top = INK.nameTop, bottom = INK.nameBottom, outline = INK.outline, side = INK.side, stroke = 0.075, depth = 0.1 }
	local cards: { Card } = {}
	local hasCard, hasPill = Art.has("lvl_card"), Art.has("lvl_pill")
	local everyPicture = Art.has(GLINT)
	for _, perk in offer do
		local picture = LevelUpPlan.Pictures[perk.id]
		if not picture then
			everyPicture = false
		else
			for _, piece in picture.pieces do
				everyPicture = everyPicture and Art.has(piece.art)
			end
		end
	end

	local state = "entering" -- entering, idle, saving, saved, leaving, gone
	local armAt = math.huge
	local lastFired = -math.huge
	local chosenCard: Card? = nil
	local chosenAt = 0
	local idling = false
	local keys: { any } = {}
	local function own(key: any): any
		table.insert(keys, key)
		return key
	end

	-- One place writes a card's position, size, turn and light, from what it is doing.
	local function place(c: Card, clock: number?)
		local bob = if idling and c.floats and clock then LevelUpPlan.bob(clock, c.index) * k else 0
		local y = c.rise + bob - T.hoverLift * k * c.lift + T.pressSink * k * c.sink - T.chosenLift * k * c.chosen + T.othersDrop * k * c.dim
		-- The chosen card grows from its top edge: its body scales about its middle, so it is
		-- moved down by half of what it gained.
		y += (c.pop - 1) * c.height / 2 * c.pin
		c.float.Position = UDim2.fromOffset(c.shake, y)
		c.scale.Scale = c.pop * (1 + (T.hoverScale - 1) * c.lift) * (1 - (1 - T.pressScale) * c.sink) * (1 - (1 - T.othersTo) * c.dim)
		c.body.Rotation = c.tilt + T.othersTip * c.away * c.dim
		c.glow.setLevel(math.max(c.lift * 0.75, c.chosen))
		if c.surface:IsA("ImageLabel") then
			c.surface.ImageColor3 = WHITE:Lerp(Theme.Light.pressTint, Theme.Light.pressTintStrength * c.sink)
		end
	end

	local function mayPress(): boolean
		return state == "idle" and Motion.now() >= armAt
	end

	local choose: (Card) -> ()
	local skip: () -> ()

	for i, perk in offer do
		local box = L.cards[i]
		local slot = Ui.new("Frame", { Name = perk.id, BackgroundTransparency = 1, Position = UDim2.fromOffset(box.x, box.y), Size = UDim2.fromOffset(box.w, box.h), ZIndex = i, Parent = perks })
		local float = Ui.new("Frame", { Name = "Float", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = slot })
		-- A gold light round the card for a pointer over it and for the chosen one.
		local glow = Shine.edgeGlow(float, { colour = Shine.GOLD, opacity = 0.7, layers = if compact then 6 else 9, step = if compact then 2 else 3, z = 1 })
		glow.root.Position = UDim2.new(0.5, 0, 0.5, -L.lip / 2)
		glow.root.Size = UDim2.new(1, 0, 1, -L.lip)
		glow.setCorner(Assets.Meta.levelCard.corner * s)
		glow.setLevel(0)
		local body = Ui.new("Frame", { Name = "Body", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), ZIndex = 2, Parent = float })
		local scale = Ui.new("UIScale", { Name = "MotionScale", Scale = 1, Parent = body })
		local surface: GuiObject
		if hasCard then
			surface = sliced("Surface", "lvl_card", Assets.Meta.levelCard, s, { Size = UDim2.fromScale(1, 1), ZIndex = 1, Parent = body })
		else
			local sm = Assets.Meta.buttonSecondary
			local image = Ui.new("ImageLabel", {
				Name = "Surface",
				BackgroundTransparency = 1,
				BackgroundColor3 = C.paper,
				Size = UDim2.fromScale(1, 1),
				ScaleType = Enum.ScaleType.Slice,
				SliceCenter = sm.slice,
				SliceScale = if compact then 0.35 else 0.5,
				ZIndex = 1,
				Parent = body,
			})
			if not Art.apply(image, "ui_button_secondary_idle") then
				-- Art not there (a fresh place before upload): a plain cream tile with a teal edge.
				image.BackgroundTransparency = 0
				Ui.corner(14).Parent = image
				Ui.stroke(C.actionEdge, 2).Parent = image
			end
			surface = image
		end
		-- The card's face without its lip: sweeps of light are clipped to it.
		local face = Ui.new("Frame", { Name = "Face", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 1, -L.lip), ZIndex = 2, Parent = body })

		local pieces = {}
		local glints = {}
		local pictureFrame: Frame? = nil
		local pictureScale: UIScale? = nil
		if everyPicture then
			local def = LevelUpPlan.Pictures[perk.id]
			local pf = Ui.new("Frame", { Name = "Picture", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(L.picture.x + L.picture.w / 2, L.picture.y + L.picture.h / 2), Size = UDim2.fromOffset(L.picture.w, L.picture.h), ZIndex = 3, Parent = body })
			pictureFrame = pf
			pictureScale = Ui.new("UIScale", { Name = "MotionScale", Scale = 1, Parent = pf })
			for j, piece in def.pieces do
				local pieceHolder = Ui.new("Frame", { Name = "Piece" .. j, BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(piece.x, piece.y), Size = UDim2.fromScale(piece.size, piece.size), Rotation = piece.turn, ZIndex = j, Parent = pf })
				local image = Ui.new("ImageLabel", { Name = "Image", BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), Parent = pieceHolder })
				Art.apply(image, piece.art)
				-- A coin flips by narrowing: a square picture is stretched in its square holder,
				-- or the narrowing would shrink it evenly instead.
				local artSize = Art.size(piece.art)
				if piece.art == "icon_coin" and artSize and artSize.X == artSize.Y then
					image.ScaleType = Enum.ScaleType.Stretch
				end
				table.insert(pieces, { holder = pieceHolder, image = image, piece = piece })
			end
			for j, g in def.glints do
				local px = math.max(8, math.round(L.picture.w * g.size))
				local image = Ui.new("ImageLabel", { Name = "Glint" .. j, BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(g.x, g.y), Size = UDim2.fromOffset(px, px), ZIndex = 10 + j, Parent = pf })
				Art.apply(image, GLINT)
				table.insert(glints, { image = image, px = px, k = i * 2 + j, underCheck = LevelUpPlan.checkCovers(L, i, g) })
			end
		end

		-- The name: as large as the plan asks, smaller only if the card is too narrow for it.
		local nameSize = L.nameSize
		local nameW = widthOf(scratch, perk.name, Theme.Font.display, nameSize)
		local floor = if compact then 18 else 20
		if nameW > L.name.w - 8 then
			nameSize = math.max(floor, math.floor(nameSize * (L.name.w - 8) / nameW))
		end
		local nameL = lettering(scratch, perk.name, nameSize, nameStyle, "Name")
		nameL.root.Position = UDim2.fromOffset(L.name.x + L.name.w / 2, L.name.y + L.name.h / 2)
		nameL.root.ZIndex = 4
		nameL.root.Parent = body

		local pill: GuiObject? = nil
		if hasPill then
			pill = sliced("Pill", "lvl_pill", Assets.Meta.levelPill, s, { Position = UDim2.fromOffset(L.pill.x, L.pill.y), Size = UDim2.fromOffset(L.pill.w, L.pill.h), ZIndex = 3, Parent = body })
		end
		local lead, rest = LevelUpPlan.benefitParts(Progression.benefit(perk.effect))
		-- One line, a little smaller if it must be (never under the floor); two lines when the plan
		-- gave the pill room for them.
		local padX = math.max(math.round(10 * s), 6)
		local room = L.pill.w - 2 * padX
		local benefitSize = L.benefitSize
		local benefitW = widthOf(scratch, lead .. rest, Theme.Font.bodyBold, benefitSize) + 6
		if L.benefitLines == 1 and benefitW > room then
			benefitSize = math.max(if compact then 14 else 16, math.floor(benefitSize * room / benefitW))
		end
		local benefit = Ui.text({
			Name = "Benefit",
			Text = lead .. rest,
			FontFace = Theme.Font.bodyBold,
			TextSize = benefitSize,
			TextColor3 = INK.benefit,
			TextWrapped = L.benefitLines > 1,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextYAlignment = Enum.TextYAlignment.Center,
			Position = UDim2.fromOffset(L.pill.x + padX - 4, L.pill.y + 2),
			Size = UDim2.fromOffset(room + 8, L.pill.h - 4 - math.round(2 * s)),
			ZIndex = 4,
			Parent = body,
		})
		gilded(benefit, "", lead, rest, INK.gold, INK.goldEdge, math.max(1, math.round(benefitSize * 0.08)))

		-- The chosen card's check, on its upper right corner; hidden until a choice. The supplied
		-- check is ivory, so it stands on a green disc (an interface mark).
		local check: Frame? = nil
		if Art.has(CHECK) then
			-- Inside the corner, where neither it nor the growing card reaches the line above
			-- (LevelUpPlan.checkClear).
			local px, inset = LevelUpPlan.check(L)
			local disc = Ui.new("Frame", { Name = "Check", BackgroundColor3 = C.success, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -inset, 0, inset), Size = UDim2.fromOffset(px, px), Visible = false, ZIndex = 8, Parent = body }, {
				Ui.round(),
				Ui.new("UIStroke", { Color = WHITE, Thickness = math.max(2, math.round(px * 0.08)) }),
			})
			local image = Ui.new("ImageLabel", { Name = "Mark", BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.66, 0.66), Parent = disc })
			Art.apply(image, CHECK)
			check = disc
		end

		-- The hit area never moves: it is the card's place on the panel.
		local button = Ui.new("Frame", { Name = (perk.name:gsub("%W", "")) .. "Button", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 3, Parent = slot })
		local hit = Ui.new("TextButton", { Name = "Hit", Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = button })

		local c: Card = {
			id = perk.id,
			name = perk.name,
			index = i,
			height = box.h,
			pin = 0,
			away = 0,
			slot = slot,
			float = float,
			body = body,
			scale = scale,
			surface = surface,
			face = face,
			picture = pictureFrame,
			pictureScale = pictureScale,
			pieces = pieces,
			glints = glints,
			pill = pill,
			check = check,
			glow = glow,
			parts = collect(body, if check then { check } else nil),
			hit = hit,
			rise = 0,
			pop = 1,
			tilt = 0,
			lift = 0,
			sink = 0,
			chosen = 0,
			dim = 0,
			shake = 0,
			floats = true,
		}
		cards[i] = c

		local liftKey, sinkKey = own({}), own({})
		local function liftTo(to: number)
			local from = c.lift
			Motion.run(liftKey, if reduced then 0 else T.hover, function(p)
				c.lift = from + (to - from) * MotionPlan.easeOut(p)
				place(c, Motion.now())
			end)
		end
		local function sinkTo(to: number)
			local from = c.sink
			Motion.run(sinkKey, if reduced then 0 elseif to > from then T.pressIn else T.pressOut, function(p)
				c.sink = from + (to - from) * MotionPlan.easeOut(p)
				place(c, Motion.now())
			end)
		end
		hit.MouseEnter:Connect(function()
			if mayPress() then
				liftTo(1)
			end
		end)
		hit.MouseLeave:Connect(function()
			liftTo(0)
			sinkTo(0)
		end)
		hit.MouseButton1Down:Connect(function()
			if mayPress() then
				Motion.hook("press")
				sinkTo(1)
			end
		end)
		hit.MouseButton1Up:Connect(function()
			sinkTo(0)
		end)
		hit.Activated:Connect(function()
			sinkTo(0)
			if state == "entering" then
				skip()
			elseif mayPress() and os.clock() - lastFired >= Theme.Motion.repeatGuard then
				lastFired = os.clock()
				choose(c)
			end
		end)
	end

	------------------------------------------------------------------------------------
	-- Everything at rest: where the arrival ends, and where a rebuilt card starts.
	local cardScale = Ui.new("UIScale", { Name = "MotionScale", Scale = 1, Parent = card })
	local cardRest = card.Position
	local panelParts = collect(panel)
	local scrimParts = collect(scrim)
	local hatScale = if hat then Ui.new("UIScale", { Name = "MotionScale", Scale = 1, Parent = hat }) else nil
	local hatRest = if hat then hat.Position else nil
	local hatParts = if hat then collect(hat) else {}
	local wordScale = Ui.new("UIScale", { Name = "MotionScale", Scale = 1, Parent = wordL.root })
	local wordParts = collect(wordL.root)
	local numberScale = Ui.new("UIScale", { Name = "MotionScale", Scale = 1, Parent = numberL.root })
	local numberParts = collect(numberL.root)
	local markParts: { Parts } = {}
	local markRest: { UDim2 } = {}
	for i, mark in marks do
		markParts[i] = collect(mark)
		markRest[i] = mark.Position
	end
	local bannerScale = if banner then Ui.new("UIScale", { Name = "MotionScale", Scale = 1, Parent = banner }) else nil
	local iconScale = if bannerIcon then Ui.new("UIScale", { Name = "MotionScale", Scale = 1, Parent = bannerIcon }) else nil
	local stampScale = if stamp then Ui.new("UIScale", { Name = "MotionScale", Scale = 1, Parent = stamp.root }) else nil
	local stampParts = if stamp then collect(stamp.root) else {}
	local iconParts = if bannerIcon then collect(bannerIcon) else {}
	local bannerSkip: { Instance } = {}
	if stamp then
		table.insert(bannerSkip, stamp.root)
	end
	if bannerIcon then
		table.insert(bannerSkip, bannerIcon)
	end
	local bannerParts = if banner then collect(banner, bannerSkip) else {}
	local chooseParts = collect(chooseFrame, { failNote })
	local chooseRest = chooseFrame.Position

	local function restAll()
		cardScale.Scale = 1
		card.Position = cardRest
		card.Rotation = 0
		setLevel(panelParts, 1)
		setLevel(scrimParts, 1)
		if hat and hatScale and hatRest then
			hatScale.Scale = 1
			hat.Position = hatRest
			hat.Rotation = 0
			setLevel(hatParts, 1)
		end
		wordScale.Scale = 1
		setLevel(wordParts, 1)
		numberScale.Scale = 1
		setLevel(numberParts, 1)
		for i, mark in marks do
			mark.Position = markRest[i]
			setLevel(markParts[i], 1)
		end
		if bannerScale then
			bannerScale.Scale = 1
			setLevel(bannerParts, 1)
		end
		if bannerIcon and iconScale then
			iconScale.Scale = 1
			bannerIcon.Rotation = 0
			setLevel(iconParts, 1)
		end
		if stampScale then
			stampScale.Scale = 1
			setLevel(stampParts, 1)
		end
		chooseFrame.Position = chooseRest
		setLevel(chooseParts, 1)
		for _, c in cards do
			c.rise, c.pop, c.tilt = 0, 1, 0
			setLevel(c.parts, 1)
			if c.pictureScale then
				c.pictureScale.Scale = 1
			end
			place(c, Motion.now())
		end
		rays.setLevel(T.raysLevel)
		edge.setLevel(T.edgeLevel)
	end

	------------------------------------------------------------------------------------
	-- While the card waits: the cards float, the pictures sway, the sparkles twinkle, a glint
	-- crosses one card after another, the number breathes and the rays turn.
	local idleKey = own({})
	local nextGlint = math.huge
	local glintTurn = 0
	local function tick()
		local clock = Motion.now()
		rays.setTurn(T.raysSpin * clock)
		breath.Scale = 1 + (T.breatheTo - 1) * (0.5 - 0.5 * math.cos(clock / T.breathe * 2 * math.pi))
		for _, c in cards do
			if c.floats then
				place(c, clock)
				for _, piece in c.pieces do
					local sway, hop = LevelUpPlan.life(piece.piece, clock + c.index * 0.4, L.picture.w)
					piece.holder.Rotation = piece.piece.turn + sway
					piece.holder.Position = UDim2.new(piece.piece.x, 0, piece.piece.y, hop)
				end
				for _, g in c.glints do
					local size, transparency = LevelUpPlan.twinkle(clock, g.k)
					g.image.Size = UDim2.fromOffset(g.px * size, g.px * size)
					g.image.ImageTransparency = transparency
					g.image.Rotation = math.sin(clock * 0.9 + g.k) * 8
				end
			end
		end
		if state == "idle" and clock >= nextGlint and #cards > 0 then
			nextGlint = clock + T.glintEvery
			glintTurn = glintTurn % #cards + 1
			local c = cards[glintTurn]
			if c.floats and c.lift < 0.5 then
				Shine.sheen(nil, c.face, { life = T.glint, z = 7, peak = 0.45, inset = Vector2.new(3, 3), corner = UDim.new(0, math.round(Assets.Meta.levelCard.corner * s) - 3) })
			end
		end
	end
	local function idle()
		if reduced or idling then
			return
		end
		idling = true
		nextGlint = Motion.now() + T.glintEvery * 0.6
		local function turn()
			Motion.run(idleKey, 3600, function()
				tick()
			end, turn)
		end
		turn()
	end

	local function arm(after: number)
		state = "idle"
		armAt = Motion.now() + after
		idle()
	end

	------------------------------------------------------------------------------------
	-- The arrival.
	local fx = Motion.presentation() -- light that outlives the arrival: gone with the card
	local pr = Motion.presentation()
	pr:own({}, restAll)
	pr.onFinished = function()
		if state == "entering" then
			arm(T.arm)
		end
	end
	skip = function()
		if pr.alive then
			pr:finish()
		end
	end
	holder.Activated:Connect(function()
		if state == "entering" then
			skip()
		end
	end)
	-- One motion of the arrival: stopped by a skip, which then puts everything at rest.
	local function anim(duration: number, step: (number) -> ())
		local key = {}
		pr:own(key, function() end)
		Motion.run(key, duration, step)
	end

	local function confetti()
		local screen = holder:FindFirstAncestorWhichIsA("ScreenGui")
		local top = if screen and not screen.IgnoreGuiInset then GuiService:GetGuiInset().Y else 0
		local kk = P.w / 760
		local size = Motion.T.confettiSize * math.max(kk, 0.7)
		local lineY = P.y + P.h * 0.08
		Shine.confetti(fx, holder, {
			at = UDim2.fromOffset(P.x + P.w / 2, lineY),
			width = P.w * 0.8,
			count = if compact then T.confettiCompact else T.confetti,
			speed = Motion.T.confettiSpeed * math.max(kk, 0.7),
			drag = Motion.T.confettiDrag,
			fall = Motion.T.confettiFall * math.max(kk, 0.7),
			size = size,
			life = Motion.T.confettiLife,
			back = 2,
			front = 4,
			frontShare = Motion.T.confettiFront,
			seed = 41 + level,
			room = holder.AbsolutePosition.Y + lineY + top - size,
		})
	end

	local function arrive()
		-- Everything starts out of sight.
		setLevel(panelParts, 0)
		setLevel(scrimParts, 0)
		setLevel(hatParts, 0)
		setLevel(wordParts, 0)
		setLevel(numberParts, 0)
		for i in marks do
			setLevel(markParts[i], 0)
		end
		setLevel(bannerParts, 0)
		setLevel(iconParts, 0)
		setLevel(stampParts, 0)
		setLevel(chooseParts, 0)
		for _, c in cards do
			setLevel(c.parts, 0)
		end
		rays.setLevel(0)
		edge.setLevel(0)

		anim(T.scrimIn, function(p)
			setLevel(scrimParts, MotionPlan.easeOut(p))
		end)
		pr:at(T.panelAt, function()
			Motion.trace("phase", "levelPanel")
			anim(T.panelEnter, function(p)
				cardScale.Scale = MotionPlan.pop(p, T.panelFrom, T.panelPeak)
				card.Position = cardRest + UDim2.fromOffset(0, T.panelRise * k * (1 - MotionPlan.easeOut(p)))
			end)
			anim(T.panelFade, function(p)
				setLevel(panelParts, MotionPlan.easeOut(p))
			end)
			anim(T.raysIn, function(p)
				rays.setLevel(T.raysLevel * MotionPlan.easeOut(p))
				edge.setLevel(T.edgeLevel * MotionPlan.easeOut(p))
			end)
			Shine.sheen(pr, card, { life = 0.9, z = 9, delay = 0.2, peak = 0.55, inset = Vector2.new(6, 6), corner = UDim.new(0, math.round(panelCorner) - 6) })
		end)
		pr:at(T.confettiAt, confetti)
		if hat and hatScale and hatRest then
			pr:at(T.hatAt, function()
				anim(T.hatStamp, function(p)
					hatScale.Scale = MotionPlan.pop(p, T.hatFrom, T.hatPeak)
					hat.Rotation = MotionPlan.tilt(p, T.hatTilt)
					hat.Position = hatRest + UDim2.fromOffset(0, -T.hatDrop * k * (1 - MotionPlan.easeOut(math.min(p * 2, 1))))
				end)
				anim(0.1, function(p)
					setLevel(hatParts, p)
				end)
			end)
		end
		pr:at(T.wordAt, function()
			anim(T.wordPop, function(p)
				wordScale.Scale = MotionPlan.pop(p, T.wordFrom, T.wordPeak)
			end)
			anim(0.1, function(p)
				setLevel(wordParts, p)
			end)
		end)
		pr:at(T.numberAt, function()
			Motion.trace("phase", "levelNumber")
			anim(T.numberSlam, function(p)
				numberScale.Scale = MotionPlan.pop(p, T.numberFrom, T.numberPeak)
			end)
			anim(0.08, function(p)
				setLevel(numberParts, p)
			end)
		end)
		pr:at(T.numberAt + T.numberLand, function()
			-- The slam lands: its sound, a ring and sparkles from the number, the marks flick out
			-- and the panel takes the knock.
			Motion.hook("rank")
			local at = UDim2.fromScale(0.5, 0.5)
			Shine.ring(pr, numberBreath, { at = at, from = numberL.h * 0.7, to = numberL.h * 2.6, life = 0.55, colour = Shine.GOLD, peak = 0, z = 0 })
			Shine.burst(pr, numberBreath, { at = at, count = 9, from = numberL.h * 0.4, to = numberL.h * 1.5, size = math.max(10, numberL.h * 0.3), colours = { Shine.GOLD, Shine.WARM }, z = 6, seed = 7 + level, life = 0.6, stagger = 0.08 })
			anim(0.22, function(p)
				cardScale.Scale = 1 + 0.012 * math.sin(math.pi * p)
			end)
			for i, mark in marks do
				local dir = if i == 1 then 1 else -1
				anim(T.markFlick, function(p)
					setLevel(markParts[i], math.min(p * 3, 1))
					mark.Position = markRest[i] + UDim2.fromOffset(dir * L.burst * 0.6 * (1 - MotionPlan.pop(p, 0, 1.25)), 0)
				end)
			end
		end)
		if banner and bannerScale then
			pr:at(T.bannerAt, function()
				Motion.trace("phase", "levelBanner")
				anim(T.bannerPop, function(p)
					bannerScale.Scale = MotionPlan.pop(p, T.bannerFrom, T.bannerPeak)
				end)
				anim(T.bannerFade, function(p)
					setLevel(bannerParts, MotionPlan.easeOut(p))
				end)
			end)
			if bannerIcon and iconScale then
				pr:at(T.bannerAt + T.iconAt, function()
					anim(T.iconSpin, function(p)
						iconScale.Scale = MotionPlan.pop(p, T.iconFrom, T.iconPeak)
						bannerIcon.Rotation = T.iconTurn * (1 - MotionPlan.easeOut(p))
					end)
					anim(0.1, function(p)
						setLevel(iconParts, p)
					end)
				end)
			end
			if stamp and stampScale then
				pr:at(T.bannerAt + T.stampAt, function()
					anim(T.stamp, function(p)
						stampScale.Scale = MotionPlan.pop(p, T.stampFrom, T.stampPeak)
					end)
					anim(0.08, function(p)
						setLevel(stampParts, p)
					end)
				end)
				pr:at(T.bannerAt + T.stampAt + T.stampLand, function()
					Motion.hook("unlock")
					Shine.flash(pr, banner, { life = 0.4, z = 2, peak = 0.35, corner = UDim.new(0, math.round(Assets.Meta.levelBanner.corner * s)) })
					Shine.burst(pr, stamp.root, { at = UDim2.fromScale(0.5, 0.5), count = 7, from = stamp.h * 0.5, to = stamp.h * 1.8, size = math.max(9, stamp.h * 0.4), colours = { Shine.WARM, Shine.MINT }, z = 6, seed = 19 + level, life = 0.55, stagger = 0.06 })
				end)
			end
		end
		pr:at(T.chooseAt, function()
			anim(T.chooseIn, function(p)
				local e = MotionPlan.easeOut(p)
				setLevel(chooseParts, e)
				chooseFrame.Position = chooseRest + UDim2.fromOffset(0, T.chooseRise * k * (1 - e))
			end)
		end)
		local mid = (#cards + 1) / 2
		for i, c in cards do
			local tilt = (i - mid) * T.dealTilt
			pr:at(LevelUpPlan.dealStart(i), function()
				Motion.trace("phase", "levelDeal" .. i)
				anim(T.deal, function(p)
					local e = MotionPlan.easeOut(p)
					c.rise = T.dealRise * k * (1 - e)
					c.pop = MotionPlan.pop(p, T.dealFrom, T.dealPeak)
					c.tilt = tilt * (1 - e)
					place(c)
				end)
				anim(T.dealFade, function(p)
					setLevel(c.parts, MotionPlan.easeOut(p))
				end)
			end)
			pr:at(LevelUpPlan.dealStart(i) + T.dealLand, function()
				Motion.hook("deal", i, #cards)
			end)
			local ps = c.pictureScale
			if ps then
				ps.Scale = T.pictureFrom
				pr:at(LevelUpPlan.dealStart(i) + T.pictureAt, function()
					anim(T.picturePop, function(p)
						ps.Scale = MotionPlan.pop(p, T.pictureFrom, T.picturePeak)
					end)
				end)
			end
		end
		pr:at(LevelUpPlan.arrival(#cards), function()
			pr:finish()
		end)
	end

	------------------------------------------------------------------------------------
	-- The choice.
	local view: View
	local leaving = false

	local function leave()
		if leaving or state == "gone" then
			return
		end
		leaving = true
		state = "leaving"
		local function gone()
			if state == "gone" then
				return
			end
			view:destroy()
			if onGone then
				onGone()
			end
		end
		if reduced then
			Motion.run(own({}), T.reducedFade, function(p)
				setLevel(panelParts, 1 - p)
				setLevel(scrimParts, 1 - p)
				content.Visible = p < 0.5
			end, gone)
			return
		end
		idling = false
		Motion.stop(idleKey, false)
		rays.setLevel(0)
		-- The others fall away first.
		for _, c in cards do
			if c ~= chosenCard then
				local from = 1 - T.othersDim
				Motion.run(own({}), T.leaveOthers, function(p)
					local e = MotionPlan.easeOut(p)
					c.rise = T.leaveDrop * k * e
					setLevel(c.parts, from * (1 - e))
					place(c)
				end)
			end
		end
		-- Then the whole panel lifts off and fades with the backdrop.
		local others: { Instance } = {}
		for _, c in cards do
			if c ~= chosenCard then
				table.insert(others, c.slot)
			end
		end
		local everything = collect(card, others)
		Motion.after(own({}), T.leaveAt, function()
			-- The parts' present look is where they fade from.
			for _, part in everything do
				if not part.apply then
					part.rest = (part.inst :: any)[part.prop]
				end
			end
			local edgeFrom = T.edgeLevel
			Motion.run(own({}), T.leave, function(p)
				local e = MotionPlan.easeOut(p)
				cardScale.Scale = 1 + (T.leaveTo - 1) * e
				card.Position = cardRest + UDim2.fromOffset(0, -T.leaveRise * k * e)
				setLevel(everything, 1 - e)
				setLevel(scrimParts, 1 - e)
				edge.setLevel(edgeFrom * (1 - e))
				for _, c in cards do
					c.glow.setLevel(c.chosen * (1 - e))
				end
			end, gone)
		end)
	end

	local function confirm()
		if state ~= "saving" then
			return
		end
		state = "saved"
		local wait = math.max(0, chosenAt + (if reduced then 0.25 else T.hold) - Motion.now())
		Motion.after(own({}), wait, leave)
	end

	local function refuse()
		if state ~= "saving" then
			return
		end
		local c = chosenCard
		chosenCard = nil
		chooseWords.Visible = true
		pickedWords.Visible = false
		if c then
			for _, g in c.glints do
				g.image.Visible = true
			end
		end
		chooseRow.Visible = false
		failNote.Visible = true
		for _, other in cards do
			local dimFrom, chosenFrom, popFrom = other.dim, other.chosen, other.pop
			other.floats = true
			if other.check then
				other.check.Visible = false
			end
			Motion.run(own({}), if reduced then 0 else T.restore, function(p)
				local e = MotionPlan.easeOut(p)
				other.dim = dimFrom * (1 - e)
				other.chosen = chosenFrom * (1 - e)
				other.pop = popFrom + (1 - popFrom) * e
				setLevel(other.parts, 1 - T.othersDim * other.dim)
				place(other, Motion.now())
			end)
		end
		if c and not reduced then
			Motion.run(own({}), T.shake, function(p)
				c.shake = LevelUpPlan.shake(p) * k
				place(c, Motion.now())
			end)
		end
		arm(0.2)
	end

	choose = function(c: Card)
		state = "saving"
		chosenCard = c
		chosenAt = Motion.now()
		c.slot.ZIndex = 10
		chooseRow.Visible = true
		failNote.Visible = false
		-- The question becomes the answer.
		pickedWords.Text = LevelUpPlan.picked(c.name)
		chooseWords.Visible = false
		pickedWords.Visible = true
		if not reduced then
			Motion.run(own({}), T.wordPop, function(p)
				pickedScale.Scale = MotionPlan.pop(p, 0.7, 1.12)
			end)
		end
		for _, each in cards do
			each.pin = if each == c then 1 else 0
			each.away = if each.index < c.index then -1 elseif each.index > c.index then 1 else 0
		end
		Motion.trace("phase", "levelChoose")
		Motion.hook("perkChosen")
		for _, other in cards do
			if other ~= c then
				other.floats = false
				local liftFrom = other.lift
				Motion.run(own({}), if reduced then 0 else T.others, function(p)
					local e = MotionPlan.easeOut(p)
					other.dim = e
					other.lift = liftFrom * (1 - e)
					setLevel(other.parts, 1 - T.othersDim * e)
					place(other)
				end)
			end
		end
		if reduced then
			c.chosen = 1
			place(c)
			if c.check then
				c.check.Visible = true
			end
			for _, g in c.glints do
				if g.underCheck then
					g.image.Visible = false
				end
			end
		else
			Motion.run(own({}), T.chosenPop, function(p)
				c.chosen = MotionPlan.easeOut(math.min(p * 2, 1))
				c.pop = if p < MotionPlan.POP_SPLIT
					then 1 + (T.chosenPeak - 1) * MotionPlan.easeOut(p / MotionPlan.POP_SPLIT)
					else T.chosenPeak + (T.chosenRest - T.chosenPeak) * MotionPlan.easeInOut((p - MotionPlan.POP_SPLIT) / (1 - MotionPlan.POP_SPLIT))
				place(c, Motion.now())
			end)
			-- Light from the picture, a sweep over the card, the pill lights up.
			local host: GuiObject = c.picture or c.face
			local px = if c.picture then L.picture.w else L.cards[c.index].w * 0.4
			Shine.ring(fx, host, { at = UDim2.fromScale(0.5, 0.5), from = px * 0.7, to = px * 2.3, life = T.ringLife, colour = Shine.GOLD, peak = 0, z = 0 })
			Shine.burst(fx, host, { at = UDim2.fromScale(0.5, 0.5), count = 10, from = px * 0.35, to = px * 1.15, size = math.max(10, px * 0.22), colours = { Shine.GOLD, Shine.WARM }, z = 12, seed = 3 + c.index, life = 0.65, stagger = 0.1 })
			Shine.sheen(fx, c.face, { life = 0.6, z = 7, peak = 0.35, inset = Vector2.new(3, 3), corner = UDim.new(0, math.round(Assets.Meta.levelCard.corner * s) - 3) })
			if c.pill then
				Shine.flash(fx, c.pill, { life = 0.5, z = 2, peak = 0.3, corner = UDim.new(0, math.round(Assets.Meta.levelPill.corner * s)) })
			end
			local ps = c.pictureScale
			if ps then
				Motion.run(own({}), T.chosenPop, function(p)
					ps.Scale = MotionPlan.pop(p, 1, 1.22)
				end)
			end
			for _, piece in c.pieces do
				if piece.piece.art == "icon_coin" then
					Shine.spin(fx, piece.image, { turns = 2, life = 0.75, edge = INK.coinEdge })
				end
			end
			local check = c.check
			if check then
				local checkScale = check:FindFirstChildOfClass("UIScale") or Ui.new("UIScale", { Parent = check })
				Motion.after(own({}), T.checkAt, function()
					check.Visible = true
					for _, g in c.glints do
						if g.underCheck then
							g.image.Visible = false
						end
					end
					Motion.run(own({}), T.check, function(p)
						checkScale.Scale = MotionPlan.pop(p, T.checkFrom, T.checkPeak)
						check.Rotation = MotionPlan.tilt(p, T.checkTilt)
					end)
				end)
			end
		end
		onChoose(c.id, function(ok: boolean)
			if state ~= "saving" or not holder.Parent then
				return
			end
			if ok then
				confirm()
			else
				refuse()
			end
		end)
	end

	view = {
		holder = holder,
		level = level,
		destroy = function(v: View)
			if state == "gone" then
				return
			end
			state = "gone"
			pr.alive = false
			for _, key in pr.keys do
				Motion.stop(key, false)
			end
			fx:finish()
			for _, key in keys do
				Motion.stop(key, false)
			end
			v.holder:Destroy()
		end,
		failed = function(_v: View, _reason: string?) end,
		busy = function(_v: View): boolean
			return state == "saving" or state == "saved" or state == "leaving"
		end,
		confirm = function(_v: View)
			confirm()
		end,
	}

	if replay or reduced then
		-- At rest at once (a short fade): a rebuilt card, or reduced motion.
		pr.alive = false
		restAll()
		local all = collect(card)
		setLevel(all, 0)
		Motion.run(own({}), T.reducedFade, function(p)
			setLevel(all, p)
		end)
		if not replay then
			Motion.hook("rank")
		end
		arm(T.arm)
	else
		arrive()
	end
	return view
end

return LevelUpCard
