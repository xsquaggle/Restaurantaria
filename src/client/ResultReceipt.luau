--!strict
-- The order receipt that plays after a serve (Lawson 2026-12-02; Astra's design revision 2,
-- receipt-42.png, refined). Supplied art: ui_result_card_panel (cream receipt, coral header,
-- round socket), the HUD pill and coin for the payout chip, the station icons and the
-- service icon on the specs, ui_hint_chip and the check for the Done stamp (a declared
-- stand-in until a stamp frame is drawn: AR-38). Live: the customer's avatar face
-- (AvatarFace), the grade ring (GradeRing, plain UI), the served pizza, every word.
--
-- Layout in shares of the panel image (1536 x 1024, drawn whole so its socket stays round):
-- coral header 0.085..0.255 of the height with the face, "Order served", the name and the
-- payout; the socket centred (0.186, 0.527) holds the ring; the specs in one column to its
-- right; a footer with the served pizza, one note and the stamp. Sizes are for a 224 px
-- receipt on a 667 x 375 phone (title 17, specs and note 16, name and "Grade" 14), scaled
-- up on larger screens; text never drops below the 16 / 14 px floors.
--
-- build() draws the finished receipt; play() runs ServeSequence's timeline on it (reveal,
-- hold, exit) and settle() shows the finished receipt at once (reopened, or skipped).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Art = require(ReplicatedStorage.Shared.Art)
local Assets = require(ReplicatedStorage.Shared.Assets)
local AvatarFace = require(script.Parent.AvatarFace)
local GradeRing = require(script.Parent.GradeRing)
local Motion = require(script.Parent.Motion)
local MotionPlan = require(script.Parent.MotionPlan)
local ResultLines = require(script.Parent.ResultLines)
local ServeSequence = require(script.Parent.ServeSequence)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)

local ResultReceipt = {}

ResultReceipt.ART = "ui_result_card_panel"
ResultReceipt.ASPECT = 1536 / 1024
ResultReceipt.PHONE_H = 224
ResultReceipt.MIN_H = 192 -- below this the plain card is used (a 360 px high Android gives about 198)
ResultReceipt.MAX_K = 1.5 -- text and details grow at most this much on large screens
ResultReceipt.TITLE = "Order served"
ResultReceipt.DONE = "Done"

local ESPRESSO = Color3.fromHex("#452F28")
local MUTED = Color3.fromHex("#674D3A")
-- The stamp's green: the deep basil of the "Excellent" chip (about 6.3:1 on the cream).
local STAMP = Color3.fromHex("#176744")
local CHECK = "icon_save_check_mark"
-- The specs' icons: each station's own tab icon, the service bell, the sauce ladle.
local ICON = {
	make = "icon_nav_topping_idle",
	bake = "icon_nav_bake_idle",
	cut = "icon_nav_cut_idle",
	service = "icon_service_small",
	bonus = "tool_ladle_empty",
	day = "icon_coin",
	tip = "icon_coin",
}

export type Built = {
	frame: Frame,
	coin: ImageLabel,
	-- Runs the timeline; calls gone() once the receipt has left (nil: it stays).
	play: (Built, ServeSequence.Timeline, (() -> ())?) -> Motion.Presentation,
	-- Everything at its final value, still (a reopened receipt, or a skip).
	settle: (Built) -> (),
	-- Leaves now (slides up and fades), then calls gone().
	leave: (Built, (() -> ())?) -> (),
}

-- The avatar headshot for a friend's look (kept for callers of the earlier receipt).
ResultReceipt.avatar = AvatarFace.headshot

-- The receipt's size for a box `maxW` x `maxH` (px); nil when it would be too small to read.
function ResultReceipt.fit(maxW: number, maxH: number, compact: boolean): Vector2?
	local h = math.min(if compact then ResultReceipt.PHONE_H else math.clamp(maxH * 0.6, ResultReceipt.PHONE_H, 400), maxH)
	local w = h * ResultReceipt.ASPECT
	if w > maxW then
		w = maxW
		h = w / ResultReceipt.ASPECT
	end
	if h < ResultReceipt.MIN_H then
		return nil
	end
	return Vector2.new(math.floor(w), math.floor(h))
end

-- model: ResultLines.model. look: the customer's look key; avatar: the avatar model the room
-- showed (or their look's template), for the face. thumb(parent, size) draws the served pizza.
function ResultReceipt.build(parent: Instance, size: Vector2, model: any, look: string?, thumb: ((Instance, number) -> ())?, avatar: Model?): Built
	local w, h = size.X, size.Y
	local k = math.clamp(h / ResultReceipt.PHONE_H, 1, ResultReceipt.MAX_K)
	local function px(n: number): number
		return math.floor(n * k + 0.5)
	end
	local nameSize, titleSize, valueSize, smallSize = px(18), px(14), px(16), px(14)
	local frame = Ui.new("Frame", {
		Name = "Receipt",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(w, h),
		ZIndex = 9,
		Parent = parent,
	})
	local panel = Ui.new("ImageLabel", {
		Name = "Panel",
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Stretch,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 9,
		Parent = frame,
	})
	Art.apply(panel, ResultReceipt.ART)
	local left, right = math.floor(0.065 * w), math.floor(0.935 * w)

	-- Header: the face, "Order served" over the name, and the payout chip on the right.
	local bandTop, bandBottom = 0.085 * h, 0.255 * h
	local bandMid = (bandTop + bandBottom) / 2
	local faceSize = math.floor((bandBottom - bandTop) * 0.9)
	local face = Ui.new("Frame", {
		Name = "Avatar",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(left, math.floor(bandMid - faceSize / 2)),
		Size = UDim2.fromOffset(faceSize, faceSize),
		ZIndex = 10,
		Parent = frame,
	})
	-- A cream rim keeps the face apart from the coral band.
	local rim = Ui.new("Frame", {
		Name = "Rim",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 11,
		Parent = face,
	}, {
		Ui.new("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		Ui.new("UIStroke", { Color = Color3.fromHex("#FFF8E8"), Thickness = math.max(1, px(2)), ApplyStrokeMode = Enum.ApplyStrokeMode.Border }),
	})
	if not AvatarFace.fill(face, faceSize, look, avatar) then
		-- No avatar at all: the name's first letter on a cream disc.
		Ui.new("Frame", {
			Name = "Disc",
			BackgroundColor3 = Color3.fromHex("#FBF4E8"),
			BorderSizePixel = 0,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 10,
			Parent = face,
		}, {
			Ui.new("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		})
		Ui.text({
			Name = "Initial",
			Text = string.upper(string.sub(model.name, 1, 1)),
			FontFace = Theme.Font.display,
			TextSize = math.floor(faceSize * 0.55),
			TextColor3 = MUTED,
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 11,
			Parent = face,
		})
	end
	-- Who it was first (the name, which a long friend's name shortens), "Order served" under
	-- it; both stop short of the payout chip (its width estimated from its widest count).
	local textX = left + faceSize + px(7)
	local chipW = px(7 + 19 + 4 + 10) + math.ceil(valueSize * 0.56 * #ServeSequence.coinText(model.coins or 0))
	local words = Ui.new("Frame", {
		Name = "Who",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(textX, math.floor(bandMid - (nameSize + titleSize) / 2)),
		Size = UDim2.fromOffset(math.max(right - chipW - px(6) - textX, 40), nameSize + titleSize),
		ZIndex = 10,
		Parent = frame,
	})
	Ui.text({
		Name = "Name",
		Text = model.name,
		FontFace = Theme.Font.display,
		TextSize = nameSize,
		TextColor3 = ESPRESSO,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Size = UDim2.new(1, 0, 0, nameSize),
		ZIndex = 10,
		Parent = words,
	})
	Ui.text({
		Name = "Title",
		Text = ResultReceipt.TITLE,
		FontFace = Theme.Font.bodyBold,
		TextSize = titleSize,
		TextColor3 = MUTED,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(0, nameSize),
		Size = UDim2.new(1, 0, 0, titleSize),
		ZIndex = 10,
		Parent = words,
	})
	-- The payout chip: Astra's cream HUD pill, the coin and the count. It pops in on the first
	-- clink, so it is its own group (scale and fade as one).
	local pillH = math.floor((bandBottom - bandTop) * 0.78)
	local pill = Assets.Meta.hudPill
	local chip = Ui.new("CanvasGroup", {
		Name = "Payout",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromOffset(right, math.floor(bandMid)),
		Size = UDim2.fromOffset(0, pillH),
		AutomaticSize = Enum.AutomaticSize.X,
		ZIndex = 12,
		Parent = frame,
	})
	local chipBack = Ui.new("ImageLabel", {
		Name = "Pill",
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = pill.slice,
		SliceScale = pillH / pill.height,
		Size = UDim2.fromOffset(0, pillH),
		AutomaticSize = Enum.AutomaticSize.X,
		ZIndex = 12,
		Parent = chip,
	}, {
		Ui.new("UIPadding", { PaddingLeft = UDim.new(0, px(7)), PaddingRight = UDim.new(0, px(10)) }),
		Ui.new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, px(4)),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	Art.apply(chipBack, "ui_hud_pill")
	local coinSlot = Ui.new("Frame", {
		Name = "CoinSlot",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(px(19), px(19)),
		LayoutOrder = 1,
		ZIndex = 12,
		Parent = chipBack,
	})
	local coin = Ui.new("ImageLabel", {
		Name = "Coin",
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Fit,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		ZIndex = 12,
		Parent = coinSlot,
	})
	Art.apply(coin, "icon_coin")
	local coinText = Ui.text({
		Name = "Coins",
		Text = ServeSequence.coinText(model.coins or 0),
		FontFace = Theme.Font.bodyBold,
		TextSize = valueSize,
		TextColor3 = ESPRESSO,
		TextWrapped = false,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, valueSize + 4),
		LayoutOrder = 2,
		ZIndex = 12,
		Parent = chipBack,
	})

	-- Body: the ring in the socket.
	local footTop, footBottom = 0.765 * h, 0.92 * h
	local ringD = math.floor(0.2 * w / 2) * 2
	local ring = GradeRing.new(ringD, math.max(5, math.floor(0.018 * w + 0.5)), px(18), smallSize)
	ring.frame.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.frame.Position = UDim2.fromOffset(math.floor(0.186 * w), math.floor(0.527 * h))
	ring.frame.ZIndex = 10
	ring.frame.Parent = frame
	local grade = model.grade :: number

	-- The specs, one row each, values in one right-aligned column.
	local rowsData = ServeSequence.rows(model)
	local colX = math.floor(0.335 * w)
	local colTop, colBottom = math.floor(0.285 * h), math.floor(footTop - 0.012 * h)
	local rowH = math.min(px(24), math.floor((colBottom - colTop) / math.max(#rowsData, 1)))
	local iconW = px(16)
	local rowFrames: { Frame } = {}
	for i, row in rowsData do
		local good = row.kind == "bonus" or row.kind == "day" or row.kind == "tip"
		local colour = if good then Theme.Colour.success else MUTED
		local r = Ui.new("Frame", {
			Name = "Row" .. i,
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(colX, colTop + (i - 1) * rowH),
			Size = UDim2.fromOffset(right - colX, rowH),
			ZIndex = 10,
			Parent = frame,
		})
		local iconName = ICON[row.kind]
		if iconName and Art.has(iconName) then
			local icon = Ui.new("ImageLabel", {
				Name = "Icon",
				BackgroundTransparency = 1,
				ScaleType = Enum.ScaleType.Fit,
				Position = UDim2.fromOffset(0, math.floor((rowH - iconW) / 2)),
				Size = UDim2.fromOffset(iconW, iconW),
				ZIndex = 10,
				Parent = r,
			})
			Art.apply(icon, iconName)
		end
		Ui.text({
			Name = "Name",
			Text = row.name,
			FontFace = Theme.Font.bodyBold,
			TextSize = valueSize,
			TextColor3 = if good then colour else ESPRESSO,
			TextWrapped = false,
			Position = UDim2.fromOffset(iconW + px(6), 0),
			Size = UDim2.new(1, -(iconW + px(6)), 1, 0),
			ZIndex = 10,
			Parent = r,
		})
		Ui.text({
			Name = "Value",
			Text = row.value,
			FontFace = Theme.Font.bodyBold,
			TextSize = valueSize,
			TextColor3 = if good then colour else ESPRESSO,
			TextXAlignment = Enum.TextXAlignment.Right,
			TextWrapped = false,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 10,
			Parent = r,
		})
		if row.kind == "cut" and model.cutTag then
			-- What cost the cut its points, beside its score (Lawson, 28 Dec 2026).
			local before = iconW + px(6) + math.ceil(valueSize * 0.56 * #row.name) + px(8)
			Ui.text({
				Name = "Reason",
				Text = model.cutTag,
				FontFace = Theme.Font.body,
				TextSize = smallSize,
				TextColor3 = MUTED,
				TextWrapped = false,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Position = UDim2.fromOffset(before, 0),
				Size = UDim2.new(1, -(before + math.ceil(valueSize * 0.6 * #row.value) + px(6)), 1, 0),
				ZIndex = 10,
				Parent = r,
			})
		end
		if i < #rowsData then
			Ui.new("Frame", {
				Name = "Rule",
				BackgroundColor3 = MUTED,
				BackgroundTransparency = 0.82,
				BorderSizePixel = 0,
				Position = UDim2.new(0, 0, 1, 0),
				Size = UDim2.new(1, 0, 0, 1),
				ZIndex = 10,
				Parent = r,
			})
		end
		table.insert(rowFrames, r)
	end

	-- Footer: the served pizza and one actionable note (two lines when it is long), then the
	-- Done stamp on the right.
	local footH = footBottom - footTop
	local foot = Ui.new("Frame", {
		Name = "Note",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(left, math.floor(footTop)),
		Size = UDim2.fromOffset(right - left, math.floor(footH)),
		ZIndex = 10,
		Parent = frame,
	})
	local stampH = math.floor(math.min(footH * 0.86, px(28)))
	local stampW = math.floor(stampH * 2.9)
	local thumbSide = math.floor(math.min(footH * 0.8, px(26)))
	local noteX = 0
	if thumb then
		local slot = Ui.new("Frame", {
			Name = "Served",
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(0, math.floor((footH - thumbSide) / 2)),
			Size = UDim2.fromOffset(thumbSide, thumbSide),
			ZIndex = 10,
			Parent = foot,
		})
		thumb(slot, thumbSide)
		noteX = thumbSide + px(6)
	end
	-- Two lines must fit: on the smallest receipt (a 360 px high phone) they take the 14 px
	-- floor and a pixel or two of the cream above and below.
	local advice = ResultLines.said(model)
	local noteSize = if footH >= valueSize * 2.4 then valueSize else smallSize
	Ui.text({
		Name = "Text",
		Text = if advice ~= "" then advice else "Perfect!",
		FontFace = Theme.Font.bodyBold,
		TextSize = noteSize,
		TextColor3 = ESPRESSO,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, noteX, 0.5, 0),
		Size = UDim2.new(1, -(noteX + stampW + px(6)), 0, math.max(math.floor(footH), math.ceil(noteSize * 2.5))),
		ZIndex = 10,
		Parent = foot,
	})

	-- The Done stamp: the cream chip with the check and the word in deep basil, one group so
	-- it stamps in (scale, tilt and fade) as one.
	local hint = Assets.Meta.hintChip
	local stamp = Ui.new("CanvasGroup", {
		Name = "Stamp",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(math.floor(right - stampW / 2), math.floor(footTop + footH / 2)),
		Size = UDim2.fromOffset(stampW, stampH),
		Rotation = ServeSequence.T.stampRest,
		ZIndex = 13,
		Parent = frame,
	})
	local stampBack = Ui.new("ImageLabel", {
		Name = "Back",
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = hint.slice,
		SliceScale = stampH / hint.height,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 13,
		Parent = stamp,
	}, {
		Ui.new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, px(4)),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	Art.apply(stampBack, "ui_hint_chip")
	if Art.has(CHECK) then
		local check = Ui.new("ImageLabel", {
			Name = "Check",
			BackgroundTransparency = 1,
			ScaleType = Enum.ScaleType.Fit,
			Size = UDim2.fromOffset(valueSize, valueSize),
			LayoutOrder = 1,
			ZIndex = 14,
			Parent = stampBack,
		})
		Art.apply(check, CHECK)
		-- The r19 check is white: tinted to the word's green, as on the "Excellent" chip.
		check.ImageColor3 = STAMP
	end
	Ui.text({
		Name = "Word",
		Text = ResultReceipt.DONE,
		FontFace = Theme.Font.bodyBold,
		TextSize = valueSize,
		TextColor3 = STAMP,
		TextWrapped = false,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, stampH),
		LayoutOrder = 2,
		ZIndex = 14,
		Parent = stampBack,
	})

	------------------------------------------------------------------------------------------
	-- Motion. Every part is drawn finished above; play() hides what reveals later and brings
	-- it in on the timeline, settle() puts everything back on its finished look.

	local T = ServeSequence.T
	local finalCoins = model.coins or 0
	local rowFaders = {}
	for i, r in rowFrames do
		rowFaders[i] = Motion.fader(r)
	end
	local noteFader = Motion.fader(foot)
	local skip: { Instance } = { chip, stamp, foot }
	for _, r in rowFrames do
		table.insert(skip, r)
	end
	local entryFader = Motion.fader(frame, skip)
	local ringScale = Motion.scale(ring.body)
	local chipScale = Motion.scale(chip)
	local coinScale = Motion.scale(coin)
	local stampScale = Motion.scale(stamp)
	local rest: UDim2? = nil
	local slideKey = Motion.keyOf(frame, "slide")
	local pr: Motion.Presentation? = nil
	local gone = false

	local function finished()
		ring:set(grade)
		ringScale.Scale = 1
		for i, r in rowFrames do
			rowFaders[i]:rest()
			Motion.rest(r)
		end
		noteFader:rest()
		Motion.rest(foot)
		chip.GroupTransparency = 0
		chipScale.Scale = 1
		coinScale.Scale = 1
		coinText.Text = ServeSequence.coinText(finalCoins)
		stamp.GroupTransparency = 0
		stampScale.Scale = 1
		stamp.Rotation = T.stampRest
		entryFader:rest()
		Motion.stop(slideKey, false)
		-- A reopened receipt's settle-in, if it is still running, ends where it rests.
		Motion.rest(frame)
		if rest then
			frame.Position = rest
		end
	end

	local built: Built
	built = {
		frame = frame,
		coin = coin,
		settle = function(_b: Built)
			if pr then
				pr:finish()
			end
			finished()
		end,
		leave = function(_b: Built, done: (() -> ())?)
			if gone then
				return
			end
			gone = true
			if pr then
				pr:finish()
			end
			finished()
			local fader = Motion.fader(frame)
			local from = frame.Position
			local reduced = Motion.reduced()
			local duration = if reduced then T.reducedFade else T.exit
			local rise = px(T.exitRise)
			Motion.run(slideKey, duration, function(p)
				if not reduced then
					-- Eases in: it lifts off slowly, then goes.
					local e = p * p
					frame.Position = from + UDim2.fromOffset(0, -rise * e)
				end
			end)
			fader:out(duration, function()
				if frame.Parent then
					frame:Destroy()
				end
				if done then
					done()
				end
			end)
		end,
		play = function(b: Built, tl: ServeSequence.Timeline, onGone: (() -> ())?): Motion.Presentation
			local p = Motion.presentation()
			pr = p
			rest = frame.Position
			local reduced = tl.reduced
			-- Hidden at the start: the ring at 0, the specs, payout, note and stamp.
			entryFader:hide()
			ring:set(0)
			for i in rowFrames do
				rowFaders[i]:hide()
			end
			noteFader:hide()
			chip.GroupTransparency = 1
			stamp.GroupTransparency = 1
			coinText.Text = ServeSequence.coinText(0)
			local function none() end
			-- One final for the whole receipt; the other motions only need stopping.
			p:own(slideKey, finished)
			p:at(tl.enter, function()
				if reduced then
					-- Finished at once, faded in as one.
					finished()
					local all = Motion.fader(frame)
					all:hide()
					all:show(T.reducedFade)
					if #tl.beats > 0 then
						Motion.hook("clink", 1, #tl.beats)
					end
					return
				end
				local slide = px(T.enterSlide)
				Motion.run(slideKey, T.enter, function(q)
					frame.Position = (rest :: UDim2) + UDim2.fromOffset(math.floor(slide * (1 - MotionPlan.easeOut(q))), 0)
				end)
				entryFader:show(T.enter)
			end)
			if not reduced then
				-- The grade counts up, drawing and tinting the ring, then lands with a pop.
				local ringKey = Motion.keyOf(ring.body, "count")
				p:own(ringKey, none)
				p:at(tl.ringAt, function()
					local duration = tl.ringEnd - tl.ringAt
					Motion.run(ringKey, duration, function(q)
						ring:set(ServeSequence.shown(grade, q * duration, duration))
					end, function()
						ring:set(grade)
						Motion.pop(ringScale, 1, T.landPeak, T.land)
					end)
				end)
				p:own(ringScale, none)
				-- The specs, one by one.
				for i, r in rowFrames do
					p:at(tl.rows[i], function()
						rowFaders[i]:show(T.rowIn)
						Motion.settle(r, px(T.rowRise), T.rowIn)
					end)
				end
				-- The payout chip pops in; each beat counts on and clinks.
				p:own(chipScale, none)
				p:own(coinScale, none)
				p:at(tl.coinShow, function()
					chip.GroupTransparency = 0
					Motion.pop(chipScale, 0.6, 1.1, T.coinPop)
				end)
				for i, at in tl.beats do
					p:at(at, function()
						coinText.Text = ServeSequence.coinText(tl.beatShown[i])
						if i > 1 or at > tl.coinShow then
							Motion.pop(coinScale, 1, T.coinBump, 0.16)
						end
						Motion.hook("clink", i, #tl.beats)
					end)
				end
				-- The note, then the stamp comes down.
				p:at(tl.note, function()
					noteFader:show(T.rowIn)
					Motion.settle(foot, px(T.rowRise), T.rowIn)
				end)
				local stampKey = Motion.keyOf(stamp, "stamp")
				p:own(stampKey, none)
				p:at(tl.stamp, function()
					Motion.run(stampKey, T.stamp, function(q)
						-- Down fast and big, one small overshoot below its size, then still.
						stampScale.Scale = MotionPlan.pop(q, T.stampFrom, 0.94)
						stamp.Rotation = T.stampTilt + (T.stampRest - T.stampTilt) * MotionPlan.easeOut(q)
						stamp.GroupTransparency = 1 - math.min(1, q / 0.35)
					end)
					Motion.hook("stamp")
				end)
			else
				for i, at in tl.rows do
					p:at(at, function()
						rowFaders[i]:rest()
					end)
				end
			end
			-- Holds, then leaves on its own.
			if onGone then
				p:at(tl.exit, function()
					b:leave(onGone)
				end)
			end
			return p
		end,
	}
	return built
end

return ResultReceipt
