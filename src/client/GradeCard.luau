--!strict
-- The grade card: what plays over the Order room once a served guest has reacted (Lawson,
-- 22 Dec 2026: the level-up's "burst and impact, expressive lettering, staged motion and
-- illustrated treatment" for the cut and grade card). GradePlan holds its words, its party and
-- its beats; this module builds the pieces once and `render(t)` places every one of them for a
-- moment of the card's own clock, as LevelUpCard does (a freeze is a still clock, a skip a
-- jump). The grade, its parts, the advice and the coins are the server's (ResultLines.model).
--
-- Since 28 Dec 2026 a cut that lost points says why on a line of its own under the advice, with
-- the cutter's picture, and the Cut chip nods as it comes (Lawson: "Could the cut result explain
-- what went wrong ... rather than only showing the score?"; ResultLines.said, CutAdvice).
--
-- Three beats: the gold badge flies from the guest to the middle, its ring fills and the number
-- lands; a word stamps across it and the parts are dealt as chips, the weakest wobbling with
-- its advice; the coins fly to the wallet in the top bar. Then it shrinks into "View receipt",
-- where the full receipt (ResultReceipt) can be read. A tap skips to the end, a second one
-- closes. Reduced motion keeps the order and the sound and drops the travel.
--
-- Art: ui_grade_badge (Astra's gold badge), lvl_pill (the chips), ui_hint_chip (the advice),
-- icon_coin, fx_ray_beam, fx_sparkle, fx_flour_puff_sheet, fx_contact_shadow where they are in
-- the place. The ring is GradeRing (plain UI, the receipt's own); every word is live text.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Art = require(Shared.Art)
local Assets = require(Shared.Assets)
local CutAdvice = require(script.Parent.CutAdvice)
local GradePlan = require(script.Parent.GradePlan)
local GradeRing = require(script.Parent.GradeRing)
local Motion = require(script.Parent.Motion)
local MotionPlan = require(script.Parent.MotionPlan)
local ResultLines = require(script.Parent.ResultLines)
local ScreenArea = require(script.Parent.ScreenArea)
local ServeSequence = require(script.Parent.ServeSequence)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)
local Widgets = require(script.Parent.Widgets)

local C = Theme.Colour
local LOOK = Theme.Lettering
local LIGHT = Theme.Light
local STAGE = GradePlan.STAGE
local FEEL = MotionPlan.FEEL
local SPRING = MotionPlan.SPRING

local BADGE = "ui_grade_badge"
local RAY = "fx_ray_beam"
local SPARKLE = "fx_sparkle"
local PUFF = "fx_flour_puff_sheet"
local NOTE = { C5 = 1, E5 = 5 / 4, G5 = 3 / 2, A5 = 5 / 3, C6 = 2, E6 = 5 / 2 }

local GradeCard = {}

-- Whether the card can be shown: its badge is in the place.
function GradeCard.available(): boolean
	return Art.has(BADGE)
end

-- Draws every picture of the card once, as a dot nobody sees, so that each is in memory when
-- the card plays (a picture that is hidden or fully transparent is not loaded until it is
-- first drawn, which would leave the badge and the burst a few tenths late).
function GradeCard.warm(layer: Instance)
	if layer:FindFirstChild("GradeWarm") then
		return
	end
	local dot = Ui.new("Frame", { Name = "GradeWarm", BackgroundTransparency = 1, Size = UDim2.fromOffset(2, 2), ZIndex = 0, Parent = layer })
	dot:SetAttribute("AuditSkip", true)
	for _, name in { BADGE, RAY, SPARKLE, PUFF, "lvl_pill", "ui_hint_chip", "icon_coin", CutAdvice.ICON } do
		if Art.has(name) then
			local image = Ui.new("ImageLabel", { Name = name, BackgroundTransparency = 1, ImageTransparency = 0.9, Size = UDim2.fromScale(1, 1), Parent = dot })
			Art.apply(image, name)
		end
	end
end

local function clamp01(x: number): number
	return if x < 0 then 0 elseif x > 1 then 1 else x
end
local function seg(t: number, a: number, d: number): number
	return clamp01((t - a) / d)
end
local function mix(a: number, b: number, p: number): number
	return a + (b - a) * p
end
local easeOut, easeIn, easeInOut, ring = MotionPlan.easeOut, MotionPlan.easeIn, MotionPlan.easeInOut, MotionPlan.ring
local function wob(t: number, f: number, k: number): number
	return if t <= 0 then 0 else math.exp(-k * t) * math.sin(2 * math.pi * f * t)
end

type Fader = { parts: Widgets.Parts, at: number }
local function fader(root: Instance): Fader
	return { parts = Widgets.parts(root), at = -1 }
end
local function light(f: Fader, level: number)
	level = clamp01(level)
	if math.abs(level - f.at) > 0.004 then
		f.at = level
		Widgets.setLevel(f.parts, level)
	end
end

export type View = { holder: GuiObject, destroy: (View) -> (), skip: (View) -> () }

-- What the card needs of the screen around it. from: where the guest is (screen px); centre:
-- the middle of the room and floor: the line it stays above (the layer's own px); wallet: the
-- top bar's coin pill; receipt: the "View receipt" button it shrinks into; landed(n, of): a
-- coin has reached the wallet; gone(): it has left.
export type Stage = {
	from: Vector2?,
	centre: Vector2?,
	floor: number?,
	wallet: GuiObject?,
	receipt: GuiObject?,
	landed: ((number, number) -> ())?,
	gone: (() -> ())?,
}

-- parent: a layer over the room; area: its size in its own units; model: ResultLines.model.
function GradeCard.show(parent: Instance, area: Vector2, compact: boolean, model: any, stage: Stage?): View
	local reduced = Motion.reduced()
	local grade: number = model.grade
	local band = GradePlan.band(grade)
	local party = band.party
	local rows = ServeSequence.rows(model)
	local flying = GradePlan.flying(model.coins or 0)
	local adviceText, cutText = ResultLines.said(model)
	local T = GradePlan.timeline(#rows, model.coins or 0, if reduced then 0 else party, cutText ~= "")
	if model.cut and cutText == "" then
		-- The cut's reason in the advice's place names more than the one-line advice did.
		T.leave += GradePlan.READ / 2
	end

	local holder = Ui.new("Frame", { Name = "GradeCard", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 45, Parent = parent })
	local scratch = Widgets.scratch(holder)
	local unit: number = scratch:GetAttribute("Unit") or 1
	local centre = if stage and stage.centre then stage.centre else Vector2.new(area.X / 2, area.Y * 0.44)
	-- The card sits between the top bar and the floor it was given.
	local floor = if stage and stage.floor then stage.floor else area.Y
	-- The room beside the tickets: what the chips and the advice may fill.
	local room = 2 * math.min(centre.X, area.X - centre.X) * 0.96
	-- What the card has to hold with a badge `d` px across: the chips' widths and rows (two rows
	-- where one does not fit the room) and the lines under them (two rows of text for one that
	-- does not fit).
	local pad = if compact then 12 else 16
	local function sayWidth(text: string, size: number, icon: number): (number, number)
		if text == "" then
			return 0, 0
		end
		local wide = Widgets.textWidth(scratch, text, Theme.Font.bodyBold, size) + icon + pad * 2 + 6
		if wide <= room then
			return wide, 1
		end
		return math.min(room, math.ceil(wide * 0.56) + icon + pad), 2
	end
	type Fit = { S: GradePlan.Stack, widths: { number }, lines: { { number } }, adviceW: number, note: number, cutW: number, cut: number }
	local function measure(d: number): Fit
		local at = GradePlan.stack(d, compact, band.size, 0, 0)
		local widths: { number } = {}
		for i, row in rows do
			local w = Widgets.textWidth(scratch, row.name, Theme.Font.bodyBold, at.name) + Widgets.textWidth(scratch, row.value, Theme.Font.display, at.score) + math.round(at.chipH * (if compact then 0.7 else 0.9))
			widths[i] = math.max(w, math.round(at.chipH * 2))
		end
		-- As many rows as that room needs, with the chips shared out evenly.
		local needed, used = 1, 0
		for _, w in widths do
			if used > 0 and used + at.gap + w > room then
				needed += 1
				used = 0
			end
			used += (if used > 0 then at.gap else 0) + w
		end
		local each = math.ceil(#widths / needed)
		local lines: { { number } } = {}
		for i in widths do
			if (i - 1) % each == 0 then
				table.insert(lines, {})
			end
			table.insert(lines[#lines], i)
		end
		local icon = GradePlan.iconSize(at.advice)
		local adviceW, note = sayWidth(adviceText, at.advice, if model.lead == "cut" then icon else 0)
		local cutW, cut = sayWidth(cutText, at.advice, icon)
		return { S = GradePlan.stack(d, compact, band.size, #lines, note, cut), widths = widths, lines = lines, adviceW = adviceW, note = note, cutW = cutW, cut = cut }
	end
	local D = GradePlan.badgeSize(area.Y)
	local fit = measure(D)
	do
		local fitted = GradePlan.fitBadge(area.Y, floor, compact, band.size, #fit.lines, fit.note, fit.cut)
		if fitted ~= D then
			D = fitted
			fit = measure(D)
		end
	end
	local S, widths, lines = fit.S, fit.widths, fit.lines
	local k = S.k -- against the largest badge
	local from: Vector2? = nil

	-- The room: a little warmer and softer, by the size of the party.
	local dim = Ui.new("Frame", { Name = "Warm", BackgroundColor3 = LIGHT.warmRoom, BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 1, Parent = holder })
	ScreenArea.coverSides(dim)
	local stale = Lighting:FindFirstChild("GradeBlur")
	if stale then
		stale:Destroy()
	end
	local blur = Instance.new("BlurEffect")
	blur.Name = "GradeBlur"
	blur.Size = 0
	blur.Parent = Lighting

	local world = Ui.new("Frame", { Name = "World", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(centre.X, centre.Y), Size = UDim2.fromOffset(0, 0), ZIndex = 2, Parent = holder })
	local worldScale = Ui.new("UIScale", { Name = "MotionScale", Scale = 1, Parent = world })

	-- Light behind the badge for a great grade: Astra's beams, turning.
	local beams: { ImageLabel } = {}
	local fan = Ui.new("Frame", { Name = "Rays", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(D * 4.6, D * 4.6), ZIndex = 1, Parent = world })
	if Art.has(RAY) and not reduced then
		local count = STAGE.beams[party + 1]
		for i = 1, count do
			local arm = Ui.new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), Rotation = (i - 1) * 360 / count, Parent = fan })
			local image = Ui.new("ImageLabel", { Name = "Beam", BackgroundTransparency = 1, ImageColor3 = LIGHT.ray, ImageTransparency = 1, ScaleType = Enum.ScaleType.Stretch, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(if i % 2 == 1 then 0.16 else 0.12, if i % 2 == 1 then 0.5 else 0.4), Parent = arm })
			Art.apply(image, RAY)
			table.insert(beams, image)
		end
	end

	-- The badge, its ring and the number.
	local badge = Ui.new("ImageLabel", { Name = "Badge", BackgroundTransparency = 1, ImageTransparency = 1, ScaleType = Enum.ScaleType.Stretch, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(D, D), ZIndex = 3, Parent = world })
	Art.apply(badge, BADGE)
	local badgeScale = Ui.new("UIScale", { Name = "MotionScale", Scale = 1, Parent = badge })
	local ringD = math.floor(D * STAGE.ringShare / 2) * 2
	local numberSize = math.max(math.round(D * STAGE.numberShare), 30)
	local gauge = GradeRing.new(ringD, math.max(6, math.round(ringD * 0.09)), numberSize, math.max(math.round(numberSize * 0.34), 14))
	gauge.frame.AnchorPoint = Vector2.new(0.5, 0.5)
	gauge.frame.Position = UDim2.fromScale(0.5, 0.5)
	gauge.frame.ZIndex = 4
	gauge.frame.Parent = badge
	gauge:set(0)
	local gaugeFade = fader(gauge.frame)
	light(gaugeFade, 0)
	local numberL = Widgets.lettering(scratch, model.gradeText or (tostring(grade) .. "%"), numberSize, if grade >= 60 then LOOK.number else LOOK.pale, "Grade")
	numberL.root.Position = UDim2.fromScale(0.5, 0.46)
	numberL.root.ZIndex = 6
	numberL.root.Parent = badge
	local numberScale = Ui.new("UIScale", { Name = "MotionScale", Scale = 1, Parent = numberL.root })
	local numberFade = fader(numberL.root)
	light(numberFade, 0)

	-- The word, across the badge's lower edge.
	-- In tiers (GradePlan.BANDS): PERFECT is gold and the largest, EXCELLENT a size up.
	local wordSize = S.word
	local wordLook = if band.style == "gold" then LOOK.number elseif band.style == "stamp" then LOOK.stamp else LOOK.word
	local wordL = Widgets.lettering(scratch, band.word, wordSize, wordLook, "Word")
	if wordL.w > area.X - 16 then
		wordL.root:Destroy()
		wordL = Widgets.lettering(scratch, band.word, math.max(24, math.floor(wordSize * (area.X - 16) / wordL.w)), wordLook, "Word")
	end
	wordL.root.Position = UDim2.fromOffset(0, D * 0.44)
	wordL.root.ZIndex = 7
	wordL.root.Parent = world
	local wordScale = Ui.new("UIScale", { Name = "MotionScale", Scale = 1, Parent = wordL.root })
	local wordFade = fader(wordL.root)
	light(wordFade, 0)

	-- The parts, dealt as chips under the badge (`lines` rows of them).
	local chipH, gap = S.chipH, S.gap
	local chips: { { root: Frame, scale: UIScale, fade: Fader, x: number, y: number, w: number } } = {}
	-- The chip that wobbles is the one the advice is about (GradePlan.advised), not simply the
	-- lowest score; with no such chip nothing wobbles.
	local kinds = {}
	for i, row in rows do
		kinds[i] = row.kind
	end
	local weakest = GradePlan.advised(kinds, model.lead)
	local cutChip = if cutText ~= "" then table.find(kinds, "cut") else nil
	do
		local y = S.chipsY
		for _, line in lines do
			local total = 0
			for _, i in line do
				total += widths[i]
			end
			total += gap * (#line - 1)
			local x = -total / 2
			for _, i in line do
				local w = widths[i]
				local root = Ui.new("Frame", { Name = "Part" .. i, BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(w, chipH), ZIndex = 5, Parent = world })
				if Art.has("lvl_pill") then
					Widgets.piece("Pill", "lvl_pill", Assets.Meta.levelPill, chipH / 50, { Size = UDim2.fromScale(1, 1), ZIndex = 1, Parent = root })
				end
				local pad = math.round(chipH * 0.3)
				Ui.text({ Name = "Name", Text = rows[i].name, FontFace = Theme.Font.bodyBold, TextSize = S.name, TextColor3 = LIGHT.onMint, TextWrapped = false, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(pad, 0), Size = UDim2.new(1, -pad * 2, 1, -2), ZIndex = 2, Parent = root })
				local score = Widgets.lettering(scratch, rows[i].value, S.score, LOOK.number, "Score")
				score.root.AnchorPoint = Vector2.new(1, 0.5)
				score.root.Position = UDim2.new(1, -pad + 6, 0.5, -1)
				score.root.ZIndex = 3
				score.root.Parent = root
				chips[i] = { root = root, scale = Ui.new("UIScale", { Name = "MotionScale", Scale = 1, Parent = root }), fade = fader(root), x = x + w / 2, y = y, w = w }
				light(chips[i].fade, 0)
				x += w + gap
			end
			y += chipH + gap
		end
	end
	-- The lines under the chips: the order's one advice, then the cut's own reason. The cutter
	-- rolls along that one from its start to its end, and the words are there where it has been.
	type Line = { root: ImageLabel, scale: UIScale, fade: Fader, at: number, roll: ((q: number) -> ())? }
	local said: { Line } = {}
	local function say(name: string, text: string, w: number, h: number, y: number, textRows: number, cutter: boolean, at: number)
		if text == "" then
			return
		end
		local meta = Assets.Meta.hintChip
		local chip = Ui.new("ImageLabel", { Name = name, BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Slice, SliceCenter = meta.slice, SliceScale = math.min(h, S.advice + 20) / meta.height, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(0, y), Size = UDim2.fromOffset(w, h), ZIndex = 5, Parent = world })
		Art.apply(chip, "ui_hint_chip")
		local icon = if cutter and Art.has(CutAdvice.ICON) then GradePlan.iconSize(S.advice) else 0
		local label = Ui.text({ Name = "Line", Text = text, FontFace = Theme.Font.bodyBold, TextSize = S.advice, TextColor3 = C.ink, TextWrapped = textRows > 1, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(pad, 0), Size = UDim2.new(1, -pad * 2 - icon, 1, 0), ZIndex = 6, Parent = chip })
		local roll: ((q: number) -> ())? = nil
		if icon > 0 then
			local picture = Ui.new("ImageLabel", { Name = "Cutter", BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(icon, icon), ZIndex = 7, Parent = chip })
			Art.apply(picture, CutAdvice.ICON)
			-- Light off the wheel as it stops.
			local glint: ImageLabel? = nil
			if not reduced and Art.has(SPARKLE) then
				local spark = Ui.new("ImageLabel", { Name = "Glint", BackgroundTransparency = 1, ImageTransparency = 1, ScaleType = Enum.ScaleType.Fit, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.8, 0.16), Size = UDim2.fromScale(0, 0), ZIndex = 8, Parent = picture })
				Art.apply(spark, SPARKLE)
				glint = spark
			end
			local bare = Ui.new("UIGradient", { Parent = label })
			local from, to = pad, w - pad - icon / 2 + 4
			roll = function(q: number)
				local e = if reduced then 1 else easeInOut(seg(q, 0.06, GradePlan.ROLL))
				picture.Position = UDim2.new(0, mix(from, to, e), 0.5, 0)
				-- It leans into the roll, and rocks to a stop.
				picture.Rotation = if reduced then 0 else 16 * math.sin(math.pi * e) + 12 * wob(q - 0.06 - GradePlan.ROLL * 0.9, 3.4, 6)
				if glint then
					local s, faint = MotionPlan.twinkle((q - 0.06 - GradePlan.ROLL * 0.85) / 0.5)
					glint.Size = UDim2.fromScale(1.5 * s, 1.5 * s)
					glint.Rotation = 90 * q
					glint.ImageTransparency = if s <= 0.01 then 1 else faint
				end
				-- The words' edge follows the wheel.
				local edge = clamp01((mix(from, to, e) - pad) / math.max(1, w - pad * 2 - icon))
				bare.Enabled = edge < 1
				if edge < 1 then
					local soft = math.min(1, edge + 0.04)
					bare.Transparency = if edge <= 0.001 then NumberSequence.new(1) elseif soft >= 1 then NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(edge, 0), NumberSequenceKeypoint.new(1, 1) }) else NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(edge, 0), NumberSequenceKeypoint.new(soft, 1), NumberSequenceKeypoint.new(1, 1) })
				end
			end
			(roll :: any)(0)
		end
		local line: Line = { root = chip, scale = Ui.new("UIScale", { Name = "MotionScale", Scale = 1, Parent = chip }), fade = fader(chip), at = at, roll = roll }
		light(line.fade, 0)
		table.insert(said, line)
	end
	say("Advice", adviceText, fit.adviceW, S.adviceH, S.adviceY, fit.note, model.lead == "cut", T.note)
	say("CutReason", cutText, fit.cutW, S.cutH, S.cutY, fit.cut, true, T.cut)

	-- A tap in the room skips; the tickets and the tabs beside and under it stay in reach (a
	-- press there is the player moving on, and Main closes the card).
	local tap = Ui.new("TextButton", { Name = "Tap", Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.fromOffset(if stage and stage.centre then math.min(area.X, stage.centre.X * 2) else area.X, floor), ZIndex = 1, Parent = holder })
	centre = Vector2.new(centre.X, math.max(D * 0.5 + GradePlan.MARGIN, math.min(centre.Y, floor - S.bottom - GradePlan.MARGIN)))
	world.Position = UDim2.fromOffset(centre.X, centre.Y)

	-- In front: the puff, sparkles, the coins that fly and what they pay.
	local front = Ui.new("Frame", { Name = "Front", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 3, Parent = holder })
	local puff: ImageLabel? = nil
	if Art.has(PUFF) and party >= 1 and not reduced then
		local m = Assets.Meta.fxPuff
		local w = D * 2
		local image = Ui.new("ImageLabel", { Name = "Puff", BackgroundTransparency = 1, ImageTransparency = 1, ScaleType = Enum.ScaleType.Stretch, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(0, D * 0.42 - (m.ground - 0.5) * w * 4 / 3), Size = UDim2.fromOffset(w, w * 4 / 3), ZIndex = 2, Parent = world })
		image.ImageRectSize = Vector2.new(m.width / m.cols, m.height / m.rows)
		Art.apply(image, PUFF)
		puff = image
	end
	local sparks: { ImageLabel } = {}
	local sparkK = if Art.has(SPARKLE) then 1 / Assets.Meta.fxSparkle.painted else 1
	if Art.has(SPARKLE) and not reduced then
		for i = 1, STAGE.sparks[party + 1] do
			local image = Ui.new("ImageLabel", { Name = "Spark", BackgroundTransparency = 1, ImageTransparency = 1, ImageColor3 = if i % 3 == 0 then LIGHT.spark else LIGHT.gold, ScaleType = Enum.ScaleType.Fit, AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 2, Parent = front })
			Art.apply(image, SPARKLE)
			sparks[i] = image
		end
	end
	-- PERFECT's crown: a ring of sparkles that leaves the word as it stamps.
	local crown: { ImageLabel } = {}
	if band.crown and Art.has(SPARKLE) and not reduced then
		for i = 1, STAGE.crown do
			local image = Ui.new("ImageLabel", { Name = "Crown", BackgroundTransparency = 1, ImageTransparency = 1, ImageColor3 = if i % 2 == 0 then LIGHT.spark else LIGHT.gold, ScaleType = Enum.ScaleType.Fit, AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 2, Parent = front })
			Art.apply(image, SPARKLE)
			crown[i] = image
		end
	end
	local bits: { { image: ImageLabel, vx: number, vy: number, size: number, spin: number } } = {}
	if Art.has(SPARKLE) and not reduced then
		local rnd = Random.new(11)
		for i = 1, STAGE.bits[party + 1] do
			local image = Ui.new("ImageLabel", { Name = "Bit", BackgroundTransparency = 1, ImageTransparency = 1, ImageColor3 = if i % 4 == 0 then LIGHT.spark else LIGHT.gold, ScaleType = Enum.ScaleType.Fit, AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 2, Parent = front })
			Art.apply(image, SPARKLE)
			table.insert(bits, { image = image, vx = (rnd:NextNumber() - 0.5) * 1700 * k, vy = (-300 - rnd:NextNumber() * 800) * k, size = 0.4 + rnd:NextNumber() * 0.7, spin = (rnd:NextNumber() - 0.5) * 900 })
		end
	end
	local flash = Ui.new("Frame", { Name = "Flash", BackgroundColor3 = LIGHT.flash, BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 4, Parent = holder })
	ScreenArea.coverSides(flash)
	local coins: { ImageLabel } = {}
	local coinPx = math.max(math.round(72 * k), 28)
	for i = 1, flying do
		local image = Ui.new("ImageLabel", { Name = "Coin", BackgroundTransparency = 1, ImageTransparency = 1, ScaleType = Enum.ScaleType.Stretch, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(coinPx, coinPx), ZIndex = 3, Parent = front })
		Art.apply(image, "icon_coin")
		coins[i] = image
	end
	local payL = Widgets.lettering(scratch, string.format("+%d", model.coins or 0), math.max(math.round(D * 0.17), 22), LOOK.number, "Pay")
	payL.root.Position = UDim2.fromOffset(D * 0.62, -D * 0.3)
	payL.root.ZIndex = 7
	payL.root.Parent = world
	local payScale = Ui.new("UIScale", { Name = "MotionScale", Scale = 1, Parent = payL.root })
	local payFade = fader(payL.root)
	light(payFade, 0)

	local function placeOf(target: GuiObject?): Vector2?
		if not target or not target.Parent then
			return nil
		end
		local at = target.AbsolutePosition + target.AbsoluteSize / 2 - holder.AbsolutePosition
		return Vector2.new(at.X / unit, at.Y / unit)
	end

	-- Sound, on the card's clock, in the level-up's scale.
	type Cue = { at: number, voice: string, pitch: number, gain: number }
	local cues: { Cue } = {}
	local function cue(at: number, voice: string, pitch: number, gain: number)
		table.insert(cues, { at = GradePlan.unwarp(T, at), voice = voice, pitch = pitch, gain = gain })
	end
	cue(T.fly, "whoosh", 1.3, 0.6)
	cue(T.ring, "tick", 1.4, 0.4)
	cue(T.hit, "thump", if party >= 2 then 0.9 else 1.2, if party >= 1 then 0.9 else 0.5)
	if party >= 1 then
		cue(T.hit + 0.04, "note", NOTE.C5, 0.6)
		cue(T.hit + 0.04, "note", NOTE.E5, 0.6)
	end
	if party >= 2 then
		cue(T.hit + 0.04, "note", NOTE.G5, 0.6)
	end
	if party >= 3 then
		cue(T.hit + 0.08, "bell", NOTE.C6, 0.5)
	end
	cue(T.stampHit, "thump", 1.3, 0.55)
	if party >= 1 then
		cue(T.stampHit + 0.03, "note", NOTE.G5, 0.6)
	end
	if band.crown then
		cue(T.stampHit + 0.07, "bell", NOTE.E6, 0.5)
	end
	for i = 1, #rows do
		cue(T.parts + (i - 1) * FEEL.cardGap, "tick", 1.2 + i * 0.05, 0.35)
	end

	local t0 = Motion.now()
	local now = -0.001 -- so the beats at the very start are played too
	local gone = false
	local landed = 0
	local leaveAt = T.leave
	local view: View
	local loopKey = {}

	local function render(t: number)
		local tt = if reduced then t else GradePlan.warp(T, t)
		local hq = tt - T.hit
		local out = if reduced then seg(t, leaveAt, 0.15) else easeIn(seg(t, leaveAt, T.leaveD))
		local ow = 1 - out
		-- The room.
		local warm = easeOut(seg(tt, T.fly, 0.3)) * ow
		dim.BackgroundTransparency = 1 - LIGHT.warmRoomStrength * STAGE.warm[party + 1] * warm
		blur.Size = STAGE.blur[party + 1] * warm
		-- The whole card: its punch at the landing, and its way into "View receipt" at the end.
		local punch = if hq >= 0 and not reduced then STAGE.punch[party + 1] * (1 - easeOut(seg(hq, 0, 0.4))) else 0
		local home = placeOf(if stage then stage.receipt else nil) or Vector2.new(area.X * 0.9, area.Y * 0.1)
		local shake = Vector2.zero
		if hq >= 0 and hq < FEEL.shakeDies and not reduced then
			local a = STAGE.shake[party + 1] * math.max(k, 0.5) * (1 - hq / FEEL.shakeDies)
			shake = Vector2.new(a * math.sin(2 * math.pi * 37 * hq), a * 0.75 * math.sin(2 * math.pi * 29 * hq + 1))
		end
		-- With reduced motion it fades where it stands.
		local away = if reduced then 0 else out
		world.Position = UDim2.fromOffset(mix(centre.X, home.X, away) + shake.X, mix(centre.Y, home.Y, away) + shake.Y)
		worldScale.Scale = (1 + punch) * mix(1, 0.12, away)
		-- The badge flies in from the guest.
		if not from then
			local guest = if stage then stage.from else nil
			from = if guest then (guest - holder.AbsolutePosition) / unit else Vector2.new(centre.X, centre.Y + D * 0.9)
		end
		local start = from :: Vector2
		local fp = if reduced then 1 else MotionPlan.sprung(tt - T.fly, SPRING.settle)
		local travel = if reduced then 1 else easeOut(seg(tt, T.fly, T.flyD))
		badge.Position = UDim2.fromOffset((start.X - centre.X) * (1 - travel), (start.Y - centre.Y) * (1 - travel) - D * 0.25 * math.sin(math.pi * travel) * (1 - travel))
		badgeScale.Scale = mix(STAGE.flyFrom, 1, fp) * (if hq >= 0 and not reduced then 1 - 0.05 * ring(hq, 3.4, 9) else 1)
		badge.ImageTransparency = 1 - seg(tt, T.fly, 0.06) * ow
		badge.Rotation = if reduced then 0 else (1 - travel) * -24
		for i, beam in beams do
			beam.ImageTransparency = 1 - (if i % 2 == 1 then 0.8 else 0.55) * STAGE.beamLight[party + 1] * easeOut(seg(hq, 0, 0.3)) * ow
		end
		fan.Rotation = 6 * t
		-- The ring fills and counts; the number lands on it.
		local rq = tt - T.ring
		light(gaugeFade, seg(rq, 0, 0.08) * ow)
		gauge:set(if hq >= 0 or reduced and rq >= 0 then grade else if rq < 0 then 0 else ServeSequence.shown(grade, rq, T.ringD))
		gauge.numeral.Visible = hq < 0 and not reduced
		local fq = tt - T.fall
		if hq < 0 and (fq < 0 or reduced) then
			light(numberFade, 0)
		elseif hq < 0 then
			local p = easeIn(fq / T.fallD)
			numberScale.Scale = mix(STAGE.fallScale, 1.1, p)
			numberL.root.Rotation = mix(STAGE.fallTurn, 4, p)
			numberL.root.Position = UDim2.new(0.5, 0, 0.46, -D * 0.5 * (1 - p))
			light(numberFade, seg(fq, 0, 0.03))
		else
			numberScale.Scale = if reduced then 1 else 1 - STAGE.landSqueeze * ring(hq, 3.6, 9)
			numberL.root.Rotation = STAGE.restTurn + (if reduced then 0 else 3 * ring(hq, 3, 7))
			numberL.root.Position = UDim2.fromScale(0.5, 0.46)
			light(numberFade, ow)
		end
		if puff then
			local m = Assets.Meta.fxPuff
			-- From the sheet's second picture: the first is hidden behind the badge.
			local frame = math.floor(hq / m.frame) + 1
			if hq >= 0 and frame < m.frames then
				puff.ImageRectOffset = Vector2.new((frame % m.cols) * m.width / m.cols, (frame // m.cols) * m.height / m.rows)
				puff.ImageTransparency = 0
			else
				puff.ImageTransparency = 1
			end
		end
		for i, image in sparks do
			if hq >= 0 and hq <= 0.6 then
				local ang = i / #sparks * 6.283 + (i % 2) * 0.3
				local d = (0.5 + (i * 53 % 40) / 100) * D * easeOut(hq / 0.55)
				local px = D * 0.2 * sparkK * (0.6 + (i % 4) * 0.22) * (1 - hq / 0.6)
				image.ImageTransparency = 0
				image.Position = UDim2.fromOffset(centre.X + math.cos(ang) * d * 1.2, centre.Y + math.sin(ang) * d * 0.85)
				image.Size = UDim2.fromOffset(px, px)
				image.Rotation = hq * 220
			else
				image.ImageTransparency = 1
			end
		end
		for _, bit in bits do
			if hq < 0 or hq > 0.9 then
				bit.image.ImageTransparency = 1
			else
				bit.image.ImageTransparency = 0
				bit.image.Position = UDim2.fromOffset(centre.X + bit.vx * hq * (1 - 0.4 * hq), centre.Y + bit.vy * hq + 1500 * k * hq * hq)
				local px = D * 0.13 * sparkK * bit.size * (1 - seg(hq, 0.5, 0.4))
				bit.image.Size = UDim2.fromOffset(px, px)
				bit.image.Rotation = bit.spin * hq
			end
		end
		flash.BackgroundTransparency = 1 - (if hq >= 0 and not reduced then STAGE.flash[party + 1] * (1 - easeOut(seg(hq, 0, 0.3))) * ow else 0)
		-- The word stamps down.
		local sq = tt - T.stamp
		if tt < T.stampHit and (sq < 0 or reduced) then
			light(wordFade, 0)
		elseif tt < T.stampHit then
			local p = easeIn(sq / T.stampD)
			wordScale.Scale = mix(STAGE.stampFrom * (if band.crown then STAGE.crownDrop else 1), 1.05, p)
			wordL.root.Rotation = mix(-STAGE.stampTurn, STAGE.stampRest, p)
			light(wordFade, seg(sq, 0, 0.05))
		else
			wordScale.Scale = if reduced then 1 else 1 - (if band.crown then STAGE.crownRing else 0.12) * ring(tt - T.stampHit, 4, 11)
			wordL.root.Rotation = STAGE.stampRest
			light(wordFade, ow)
		end
		-- PERFECT's crown leaves the word as it lands and is gone in two thirds of a second.
		local cq = tt - T.stampHit
		for i, image in crown do
			if cq >= 0 and cq <= 0.66 then
				local ang = i / #crown * 6.283
				local d = (0.3 + 0.7 * easeOut(cq / 0.6)) * D
				local px = D * 0.16 * sparkK * (0.7 + (i % 3) * 0.2) * (1 - cq / 0.66)
				image.ImageTransparency = 0
				image.Position = UDim2.fromOffset(centre.X + math.cos(ang) * d * 1.25, centre.Y + D * 0.44 + math.sin(ang) * d * 0.55)
				image.Size = UDim2.fromOffset(px, px)
				image.Rotation = cq * 260
			else
				image.ImageTransparency = 1
			end
		end
		-- The parts are dealt from the badge; the one the advice is about wobbles.
		for i, chip in chips do
			local q = tt - (T.parts + (i - 1) * FEEL.cardGap)
			if q < 0 then
				light(chip.fade, 0)
			else
				local sp = if reduced then 1 else MotionPlan.sprung(q, SPRING.pop)
				local far = 1 - STAGE.chipTravel * (1 - sp)
				chip.root.Position = UDim2.fromOffset(chip.x * far, chip.y * far)
				-- The Cut chip swells as its reason comes out under it.
				local nod = if reduced or i ~= cutChip then 0 else 0.14 * math.max(0, wob(tt - T.cut + 0.05, 1.6, 4))
				chip.scale.Scale = math.max(0.3 + 0.7 * sp, 0.05) + nod
				chip.root.Rotation = if reduced then 0 elseif i == cutChip then 5 * wob(tt - T.cut, 3.2, 3) elseif i == weakest then 5 * wob(tt - T.note, 3.2, 3) else 0
				light(chip.fade, seg(q, 0, 0.06) * ow)
			end
		end
		for _, line in said do
			local q = tt - line.at
			line.scale.Scale = if reduced then 1 else 0.6 + 0.4 * MotionPlan.spring(q, 3.6, 0.45)
			light(line.fade, seg(q, 0, 0.08) * ow)
			if line.roll then
				line.roll(q)
			end
		end
		-- The pay: its number pops, the coins fly to the wallet.
		local cq = tt - T.coins
		payScale.Scale = if reduced then 1 else 0.5 + 0.5 * MotionPlan.spring(cq, 3.6, 0.42)
		light(payFade, (if flying > 0 or (model.coins or 0) > 0 then seg(cq, 0, 0.06) else 0) * ow)
		local wallet = placeOf(if stage then stage.wallet else nil)
		local count = 0
		for i, image in coins do
			local q = cq - (i - 1) * GradePlan.COIN_GAP
			local p = seg(q, 0, GradePlan.COIN_FLY)
			if p >= 1 then
				count += 1
			end
			if q < 0 or p >= 1 or not wallet or reduced then
				image.ImageTransparency = 1
			else
				local e = easeInOut(p)
				local side = (if i % 2 == 0 then 1 else -1) * (0.3 + (i * 37 % 30) / 100) * D
				image.ImageTransparency = 0
				image.Position = UDim2.fromOffset((1 - e) * (1 - e) * centre.X + 2 * (1 - e) * e * (centre.X + side) + e * e * wallet.X, (1 - e) * (1 - e) * centre.Y + 2 * (1 - e) * e * (centre.Y - D * 0.7) + e * e * wallet.Y)
				image.Size = UDim2.fromOffset(coinPx * mix(1, 0.5, e) * math.max(0.1, math.abs(math.cos(q * 12 + i))), coinPx * mix(1, 0.5, e))
			end
		end
		if count > landed then
			for n = landed + 1, count do
				Motion.hook("clink", n, flying)
				if stage and stage.landed then
					stage.landed(n, flying)
				end
			end
			landed = count
		end
	end

	local function close()
		if gone then
			return
		end
		gone = true
		Motion.stop(loopKey, false)
		blur:Destroy()
		-- Coins still in the air are counted in, so the wallet never ends short.
		if stage and stage.landed and landed < flying then
			stage.landed(flying, flying)
		end
		holder:Destroy()
		if stage and stage.gone then
			stage.gone()
		end
	end

	local last = Motion.now()
	local function step(_p: number)
		if gone then
			return
		end
		local clock = Motion.now()
		local d = clock - last
		last = clock
		if d > 0.05 and d <= 0.5 then
			t0 += d - 0.05
		end
		local before = now
		now = clock - t0
		for _, c in cues do
			if c.at > before and c.at <= now then
				Motion.hook("cue", c.voice, c.pitch, c.gain)
			end
		end
		render(now)
		if now >= leaveAt + (if reduced then 0.15 else T.leaveD) then
			close()
		end
	end
	local function loop()
		if not gone then
			Motion.run(loopKey, 3600, step, loop)
		end
	end

	view = {
		holder = holder,
		destroy = function(_v: View)
			close()
		end,
		-- A tap: straight to everything shown; when everything is shown, it leaves.
		skip = function(_v: View)
			if gone then
				return
			end
			if now < T.ready then
				t0 = Motion.now() - T.ready
				now = T.ready
				leaveAt = T.ready + 1.2 + (if cutText ~= "" then GradePlan.READ else 0)
				-- The coins still to come are counted in at once, with one clink.
				if landed < flying then
					landed = flying
					Motion.hook("clink", flying, flying)
					if stage and stage.landed then
						stage.landed(flying, flying)
					end
				end
				Motion.trace("phase", "gradeSkip")
			elseif now < leaveAt then
				leaveAt = now
			end
		end,
	}
	tap.Activated:Connect(function()
		view:skip()
	end)
	holder.Destroying:Connect(function()
		if not gone then
			gone = true
			Motion.stop(loopKey, false)
			blur:Destroy()
		end
	end)
	Motion.trace("phase", "gradeCard")
	loop()
	return view
end

return GradeCard
