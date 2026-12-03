--!strict
-- The per-order receipt (Astra Reply 23 section 3 and result-card-reference.png; Lawson
-- 2026-12-01: the result "looks way too plain"). Supplied art: ui_result_card_panel (cream
-- receipt, coral header, round socket at left), ui_grade_badge, icon_service_small and the
-- coin. Live: the customer's avatar headshot in the socket (friend looks; a fallback customer
-- shows the name's first letter), the served pizza under the grade seal, every word.
--
-- Layout in shares of the panel image (1536 x 1024, drawn whole, so the frame keeps its 3:2
-- shape): card 0.03..0.97 wide, coral header 0.085..0.255 high, socket centred (0.186, 0.527)
-- with an inner radius of 0.115 of the width, body ending at 0.918. Measured on the delivered
-- PNG; check on screen once uploaded. Sizes are Astra's at 667 x 375 (receipt 292 px high:
-- grade 28, name 18, values and advice 16, secondary 14), scaled up on larger screens.
-- One note only (her "one short, actionable note"); the rest of ResultLines' notes stay on the
-- plain card, which is still used until the panel is uploaded.

local Art = require(game:GetService("ReplicatedStorage").Shared.Art)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)

local ResultReceipt = {}

ResultReceipt.ART = "ui_result_card_panel"
ResultReceipt.ASPECT = 1536 / 1024
ResultReceipt.PHONE_H = 292 -- Astra: 480 x 292 at 667 x 375
ResultReceipt.MIN_H = 220 -- below this the plain card is used
ResultReceipt.TITLE = "Order served"

local ESPRESSO = Color3.fromHex("#452F28")
local MUTED = Color3.fromHex("#674D3A")

export type Built = { frame: Frame, coin: ImageLabel }

-- The avatar for a customer look ("friend:<userId>" is a real avatar; anything else has none).
function ResultReceipt.avatar(look: string?): string?
	local id = look and string.match(look, "^friend:(%d+)$")
	if not id then
		return nil
	end
	return string.format("rbxthumb://type=AvatarHeadShot&id=%s&w=150&h=150", id)
end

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

-- model: ResultLines.model. thumb(parent, size) draws the served pizza (nil: none).
function ResultReceipt.build(parent: Instance, size: Vector2, model: any, look: string?, thumb: ((Instance, number) -> ())?): Built
	local w, h = size.X, size.Y
	local k = math.clamp(h / ResultReceipt.PHONE_H, 1, 1.35)
	local function px(n: number): number
		return math.floor(n * k + 0.5)
	end
	local gradeSize, nameSize, valueSize, smallSize, titleSize = px(28), px(18), px(16), px(14), px(24)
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
	local function box(name: string, x0: number, y0: number, x1: number, y1: number): Frame
		return Ui.new("Frame", {
			Name = name,
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(math.floor(x0 * w), math.floor(y0 * h)),
			Size = UDim2.fromOffset(math.floor((x1 - x0) * w), math.floor((y1 - y0) * h)),
			ZIndex = 10,
			Parent = frame,
		})
	end

	-- Header: the title left, the coins right (espresso on the light coral: about 6:1).
	local header = box("Header", 0.07, 0.085, 0.93, 0.255)
	Ui.text({
		Name = "Title",
		Text = ResultReceipt.TITLE,
		FontFace = Theme.Font.display,
		TextSize = titleSize,
		TextColor3 = ESPRESSO,
		TextWrapped = false,
		Size = UDim2.fromScale(0.6, 1),
		ZIndex = 10,
		Parent = header,
	})
	local pay = Ui.new("Frame", {
		Name = "Pay",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		ZIndex = 10,
		Parent = header,
	}, {
		Ui.new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 4),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	local coinHolder = Ui.new("Frame", {
		Name = "CoinSlot",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(valueSize + 6, valueSize + 6),
		LayoutOrder = 1,
		ZIndex = 10,
		Parent = pay,
	})
	local coin = Ui.new("ImageLabel", {
		Name = "Coin",
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Fit,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		ZIndex = 10,
		Parent = coinHolder,
	})
	Art.apply(coin, "icon_coin")
	Ui.text({
		Name = "Coins",
		Text = model.payLines[1],
		FontFace = Theme.Font.bodyBold,
		TextSize = valueSize + 2,
		TextColor3 = ESPRESSO,
		TextWrapped = false,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, valueSize + 6),
		LayoutOrder = 2,
		ZIndex = 10,
		Parent = pay,
	})

	-- Left: the customer in the socket, the name beneath.
	local r = 0.105 * w
	local cx, cy = 0.186 * w, 0.527 * h
	local face = Ui.new("ImageLabel", {
		Name = "Avatar",
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Crop,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(cx, cy),
		Size = UDim2.fromOffset(r * 2, r * 2),
		ZIndex = 10,
		Parent = frame,
	}, {
		Ui.new("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
	})
	local headshot = ResultReceipt.avatar(look)
	if headshot then
		face.Image = headshot
	else
		Ui.text({
			Name = "Initial",
			Text = string.upper(string.sub(model.name, 1, 1)),
			FontFace = Theme.Font.display,
			TextSize = math.floor(r),
			TextColor3 = MUTED,
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 10,
			Parent = face,
		})
	end
	Ui.text({
		Name = "Name",
		Text = model.name,
		FontFace = Theme.Font.bodyBold,
		TextSize = nameSize,
		TextColor3 = ESPRESSO,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(math.floor(0.05 * w), math.floor(cy + 0.122 * w + 2)),
		Size = UDim2.fromOffset(math.floor(0.27 * w), nameSize + 2),
		ZIndex = 10,
		Parent = frame,
	})

	-- Centre: the grade on the seal, the served pizza right under it.
	local seal = math.floor(0.34 * h)
	local mid = 0.465 * w
	local badge = Ui.new("ImageLabel", {
		Name = "Badge",
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Fit,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromOffset(mid, math.floor(0.275 * h)),
		Size = UDim2.fromOffset(seal, seal),
		ZIndex = 10,
		Parent = frame,
	})
	Art.apply(badge, "ui_grade_badge")
	Ui.text({
		Name = "Grade",
		Text = model.gradeText,
		FontFace = Theme.Font.display,
		TextSize = gradeSize,
		TextColor3 = ESPRESSO,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 11,
		Parent = badge,
	})
	if thumb then
		local p = math.floor(0.16 * h)
		local slot = Ui.new("Frame", {
			Name = "Served",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromOffset(mid, math.floor(0.275 * h) + seal + 2),
			Size = UDim2.fromOffset(p, p),
			ZIndex = 10,
			Parent = frame,
		})
		thumb(slot, p)
	end

	-- Right: the grade's parts and Service, values right-aligned in one column.
	local rows = {}
	for _, part in model.parts do
		table.insert(rows, { name = part.name, score = part.score })
	end
	if model.service then
		table.insert(rows, { name = "Service", score = model.service, icon = "icon_service_small" })
	end
	local col = box("Scores", 0.63, 0.285, 0.93, 0.77)
	local rowH = math.min(valueSize + 10, math.floor(col.Size.Y.Offset / (#rows + (if model.bonus then 1 else 0))))
	local iconW = valueSize + 4
	for i, row in rows do
		local y = (i - 1) * rowH
		if row.icon and Art.has(row.icon) then
			local icon = Ui.new("ImageLabel", {
				Name = row.name .. "Icon",
				BackgroundTransparency = 1,
				ScaleType = Enum.ScaleType.Fit,
				Position = UDim2.fromOffset(0, y + (rowH - iconW) / 2),
				Size = UDim2.fromOffset(iconW, iconW),
				ZIndex = 10,
				Parent = col,
			})
			Art.apply(icon, row.icon)
		end
		Ui.text({
			Name = row.name,
			Text = row.name,
			FontFace = Theme.Font.bodyBold,
			TextSize = valueSize,
			TextColor3 = MUTED,
			TextWrapped = false,
			Position = UDim2.fromOffset(iconW + 4, y),
			Size = UDim2.new(1, -(iconW + 4), 0, rowH),
			ZIndex = 10,
			Parent = col,
		})
		Ui.text({
			Name = row.name .. "Value",
			Text = tostring(row.score),
			FontFace = Theme.Font.bodyBold,
			TextSize = valueSize,
			TextColor3 = ESPRESSO,
			TextXAlignment = Enum.TextXAlignment.Right,
			TextWrapped = false,
			Position = UDim2.fromOffset(0, y),
			Size = UDim2.new(1, 0, 0, rowH),
			ZIndex = 10,
			Parent = col,
		})
	end
	if model.bonus then
		Ui.text({
			Name = "Bonus",
			Text = model.bonus,
			FontFace = Theme.Font.bodyBold,
			TextSize = smallSize,
			TextColor3 = Theme.Colour.success,
			TextXAlignment = Enum.TextXAlignment.Right,
			TextWrapped = false,
			Position = UDim2.fromOffset(0, #rows * rowH),
			Size = UDim2.new(1, 0, 0, rowH),
			ZIndex = 10,
			Parent = col,
		})
	end

	-- Bottom: one actionable note across the body (wraps to a second line when long).
	local foot = box("Note", 0.07, 0.785, 0.93, 0.915)
	Ui.text({
		Name = "Text",
		Text = model.notes[1] or "Perfect!",
		FontFace = Theme.Font.bodyBold,
		TextSize = valueSize,
		TextColor3 = ESPRESSO,
		TextYAlignment = Enum.TextYAlignment.Center,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 10,
		Parent = foot,
	})
	return { frame = frame, coin = coin }
end

return ResultReceipt
