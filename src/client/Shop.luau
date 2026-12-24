--!strict
-- The coin shop (Astra Reply 24, 2 Dec 2026): opened from the shift summary's Shop once the
-- shift's coins are saved. One panel (ui_panel_summary) with Back at upper left, the title, the
-- wallet at upper right, and one row of three cards in a fixed order (Tip jar, Waiting bench,
-- Striped awning): picture well, name, one benefit line written from the configured effect,
-- and a footer whose state is, in her order of precedence, Owned (check), locked (lock and the
-- named requirement), short ("Need N more" over a neutral price) or Buy (coral, coin, price).
-- The server decides every purchase (ShiftService buyUpgrade); this screen only shows the
-- snapshot. Back returns to the same summary; it never starts the next day. Since the list
-- outgrew one row (18 Dec 2026) the cards come three to a page, with an arrow at each side of the
-- title and the page number in it; a card that opens at a later level says which.
--
-- Supplied art: ui_panel_summary, ui_scrim, ui_hud_pill, icon_coin, ui_button_primary_* (Buy),
-- ui_button_secondary_* (Back), ui_button_primary_waiting (the unavailable price),
-- icon_save_check_mark (Owned).
-- Card pictures: shop_tip_jar, shop_waiting_bench and shop_striped_awning (crops of Lawson's
-- prop sheets); the second oven shows ar64_repair_oven and the portion cups ar65_tool_cups
-- (audit v49 AR-64/65, ShopLines.PICTURES), falling back to the delivered oven and tray art
-- until those are uploaded, and to the well's cream fill when neither is. The lock is a live
-- glyph.
-- The house look (Lawson, 22 Dec 2026: the level-up's look for every screen; the UI plan's
-- "the shop's deal, the coins flying from the wallet, an OWNED! stamp"): the room behind is
-- warmed, never darkened; the title is the house lettering; the panel pops in and the page's
-- cards are dealt one after another; a purchase the server has accepted sends coins from the
-- wallet to the card and stamps OWNED! across its picture in the kit's green lettering, where
-- it stays. Every owned card carries the stamp. Reduced motion shows the states alone.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage.Shared
local Art = require(Shared.Art)
local Assets = require(Shared.Assets)
local Progression = require(Shared.Progression)
local Motion = require(script.Parent.Motion)
local ScreenArea = require(script.Parent.ScreenArea)
local Shine = require(script.Parent.Shine)
local ShopLines = require(script.Parent.ShopLines)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)
local Widgets = require(script.Parent.Widgets)

local C = Theme.Colour
local FADE = TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
-- Owned text: the success green on cream (Theme.Colour.success).
local OWNED = C.success
-- How warm the room behind the shop is (a share of Theme.Light.warmRoom).
local WARM = 0.45
-- The cards are dealt this far apart; a purchase's coins leave the wallet this far apart and
-- take this long to reach the card.
local DEAL_GAP = 0.07
local COINS = 6
local COIN_GAP = 0.05
local COIN_FLIGHT = 0.36

local Shop = {}

export type View = {
	root: GuiObject,
	refresh: (View, any) -> (),
	close: (View) -> (),
	page: () -> number,
}

-- parent: the summary layer; area: its size; snap: the current snapshot; send(id, done) asks the
-- server to buy; onBack: called after the shop has faded out; startPage: the page to open at.
function Shop.open(parent: Instance, area: Vector2, compact: boolean, snap: any, send: (string, (boolean) -> ()) -> (), onBack: () -> (), startPage: number?): View
	local root = Ui.new("CanvasGroup", {
		Name = "Shop",
		BackgroundTransparency = 1,
		GroupTransparency = 1,
		ZIndex = 45,
		Parent = parent,
	})
	-- The group clips to itself, so it is the group that reaches past a notch, for the scrim; the
	-- panel is centred on the game's own area.
	ScreenArea.coverSides(root)
	local bleed = ScreenArea.current.bleed
	-- Takes every input meant for the summary behind it.
	Ui.new("TextButton", { Name = "Block", Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = root })
	-- The room behind the panel is warmed, never darkened (the summary under it is already
	-- blurred with its room).
	Ui.new("Frame", { Name = "Scrim", BackgroundColor3 = Theme.Light.warmRoom, BackgroundTransparency = 1 - WARM, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), Parent = root })

	-- Panel: phone keeps 44 px at the sides, 12 at the top and 22 at the bottom (Reply 24);
	-- desktop is at most 1534 x 956.
	local w = if compact then area.X - 88 else math.min(1534, area.X - 120)
	local h = if compact then area.Y - 34 else math.min(956, area.Y - 80)
	local meta = Assets.Meta.panelSummary
	local panel = Ui.new("ImageLabel", {
		Name = "Panel",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromOffset(bleed.left + area.X / 2, if compact then 12 else (area.Y - h) / 2),
		Size = UDim2.fromOffset(w, h),
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = meta.slice,
		SliceScale = math.min(w / meta.width, h / meta.height, 1),
		Parent = root,
	})
	Art.apply(panel, "ui_panel_summary")

	local pad = if compact then 14 else 40
	local headH = if compact then 48 else 84
	local textMain = if compact then 18 else 32
	local textSub = if compact then 16 else 24
	local textStatus = if compact then 14 else 22

	-- Header: Back (secondary), title, wallet pill.
	local back = Widgets.button("Back", function()
		root:SetAttribute("Closing", true)
		if Motion.reduced() then
			root:Destroy()
			onBack()
			return
		end
		local t = TweenService:Create(root, FADE, { GroupTransparency = 1 })
		t.Completed:Connect(function()
			root:Destroy()
			onBack()
		end)
		t:Play()
	end, "secondary")
	back.frame.Size = UDim2.fromOffset(if compact then 93 else 180, headH)
	back.frame.Position = UDim2.fromOffset(pad, pad)
	back.frame.Parent = panel
	back:setLabel("< Back")

	-- The title stands midway between Back and the wallet, which are not the same width.
	local backW, walletW = if compact then 93 else 180, if compact then 132 else 260
	local pages, page = ShopLines.pages(), 1
	local midX = (pad + backW + (w - pad - walletW)) / 2
	-- The title and its arrows share what Back and the wallet leave (least on an iPad).
	local arrowGap = if compact then 4 else 10
	local span = w - pad * 2 - backW - walletW
	local titleW = math.min(if compact then 116 else 270, if pages > 1 then span - 2 * (headH + 2 * arrowGap) else span)
	-- The title in the house lettering, as large as its room holds (never under 18 px).
	local titleH = if pages > 1 then math.floor(headH * 0.62) else headH
	local titleBox = Ui.new("Frame", { Name = "Title", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(midX, pad), Size = UDim2.fromOffset(titleW, titleH), Parent = panel })
	do
		local scratch = Widgets.scratch(panel)
		local size = math.min(if compact then 24 else 48, math.floor(titleH / 1.4))
		local made = Widgets.lettering(scratch, "Coin shop", size, Theme.Lettering.word, "Word")
		if made.w > titleW and size > 18 then
			made.root:Destroy()
			size = math.max(18, math.floor(size * titleW / made.w))
			made = Widgets.lettering(scratch, "Coin shop", size, Theme.Lettering.word, "Word")
		end
		made.root.Position = UDim2.fromScale(0.5, 0.5)
		made.root.Parent = titleBox
		scratch:Destroy()
	end
	local pageText = Ui.text({
		Name = "Page",
		Text = "",
		FontFace = Theme.Font.bodySemi,
		TextSize = if compact then 14 else 22,
		TextColor3 = C.ink,
		TextWrapped = false,
		TextXAlignment = Enum.TextXAlignment.Center,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromOffset(midX, pad + math.floor(headH * 0.62)),
		Size = UDim2.fromOffset(titleW, math.ceil(headH * 0.36)),
		Visible = pages > 1,
		Parent = panel,
	})
	local showPage: (number) -> ()
	local arrows = {}
	for _, step in { -1, 1 } do
		local arrow = Widgets.button(if step < 0 then "<" else ">", function()
			showPage(page + step)
		end, "secondary")
		arrow.frame.Name = if step < 0 then "PrevPage" else "NextPage"
		arrow.frame.AnchorPoint = Vector2.new(0.5, 0)
		arrow.frame.Position = UDim2.fromOffset(midX + step * (titleW / 2 + headH / 2 + arrowGap), pad)
		arrow.frame.Size = UDim2.fromOffset(headH, headH)
		arrow.frame.Visible = pages > 1
		arrow.frame.Parent = panel
		arrows[step] = arrow
	end

	local pillMeta = Assets.Meta.hudPill
	local wallet = Ui.new("ImageLabel", {
		Name = "Wallet",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -pad, 0, pad),
		Size = UDim2.fromOffset(if compact then 132 else 260, headH),
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = pillMeta.slice,
		SliceScale = headH / pillMeta.height,
		Parent = panel,
	}, {
		Ui.new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 6),
		}),
	})
	Art.apply(wallet, "ui_hud_pill")
	Ui.text({ Name = "Label", LayoutOrder = 1, Text = "Wallet", TextSize = textStatus, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, headH), TextWrapped = false, Parent = wallet })
	local walletIcon = Ui.new("ImageLabel", { Name = "Coin", LayoutOrder = 2, BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, Size = UDim2.fromOffset(headH * 0.5, headH * 0.5), Parent = wallet })
	Art.apply(walletIcon, "icon_coin")
	local walletValue = Ui.text({ Name = "Value", LayoutOrder = 3, Text = "0", FontFace = Theme.Font.display, TextSize = textMain, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, headH), TextWrapped = false, Parent = wallet })

	-- The row of cards.
	local gap = if compact then 8 else 24
	local rowTop = pad + headH + (if compact then 8 else 24)
	local rowH = h - rowTop - pad
	local cardW = math.floor((w - pad * 2 - gap * 2) / 3)
	local footerH = if compact then 48 else 72
	local statusH = if compact then 18 else 32

	type Card = { frame: Frame, buy: Widgets.Button, price: Widgets.Button, status: TextLabel, owned: Frame, well: ImageLabel, picture: ImageLabel, pending: boolean, stamp: Frame? }
	local cards: { [string]: Card } = {}
	-- What each card was the last time the shop was drawn: nil before the first drawing, so a
	-- card owned on arrival is stamped quietly and only a purchase made here gets its moment.
	local wasOwned: { [string]: boolean } = {}

	-- OWNED! across the lower part of a card's picture, in the kit's green lettering (live text).
	local function stamp(entry: Card): (Frame, UIScale)
		local scratch = Widgets.scratch(panel)
		local wellW, wellH = entry.well.Size.X.Offset, entry.well.Size.Y.Offset
		local size = math.clamp(math.floor(math.min(wellW / 5.2, wellH / 3)), 18, 56)
		local made = Widgets.lettering(scratch, "OWNED!", size, Theme.Lettering.stamp, "OwnedStamp")
		scratch:Destroy()
		made.root.Position = UDim2.fromScale(0.5, 0.74)
		made.root.Rotation = -7
		made.root.ZIndex = 4
		made.root.Parent = entry.well
		entry.stamp = made.root
		return made.root, Motion.scale(made.root)
	end

	-- A purchase the server has accepted: coins leave the wallet for the card, a few of them
	-- sounding, and the stamp comes down on the last with the purchase's own sound (SoundPlan
	-- "shop.bought": no longer the oven's Ready bell). Reduced motion: the stamp alone, at
	-- rest. This runs only when the snapshot shows the upgrade owned, which is the server's
	-- yes: that is what opens the sound's gate.
	local function bought(entry: Card)
		local mark, markScale = stamp(entry)
		Motion.soundSettle("purchase", true)
		if Motion.reduced() then
			-- The stamp is simply there; the purchase still has its sound.
			Motion.sound("shop.bought")
			return
		end
		markScale.Scale = 0.001
		local unit = if panel.AbsoluteSize.X > 0 then panel.AbsoluteSize.X / w else 1
		local function inPanel(o: GuiObject): Vector2
			return (o.AbsolutePosition + o.AbsoluteSize / 2 - panel.AbsolutePosition) / unit
		end
		local from, to = inPanel(walletIcon), inPanel(entry.well)
		local px = math.round(footerH * 0.5)
		Motion.pop(Motion.scale(wallet), 1, 1.1, 0.24)
		for i = 1, COINS do
			local coin = Ui.new("ImageLabel", { Name = "FlyingCoin", BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(from.X, from.Y), Size = UDim2.fromOffset(px, px), Visible = false, ZIndex = 20, Parent = panel })
			Art.apply(coin, "icon_coin")
			local lift = 40 + 14 * (i % 3)
			Motion.after(coin, (i - 1) * COIN_GAP, function()
				if not coin.Parent then
					return
				end
				coin.Visible = true
				Motion.run(coin, COIN_FLIGHT, function(p: number)
					local e = p * p * (3 - 2 * p)
					local at = from:Lerp(to, e)
					coin.Position = UDim2.fromOffset(at.X, at.Y - lift * math.sin(math.pi * p))
				end, function()
					coin:Destroy()
					Motion.sound("shop.coin", { step = i, of = COINS })
					if i == COINS and mark.Parent then
						Motion.sound("shop.bought")
						Motion.pop(markScale, 1.9, 0.92, 0.28)
						Motion.pop(Motion.scale(entry.frame), 1, 1.03, 0.26)
						Shine.burst(nil, entry.well, {
							at = UDim2.fromScale(0.5, 0.74),
							count = 10,
							from = px * 0.6,
							to = px * 2.4,
							size = px * 0.5,
							colours = { Shine.GOLD, Shine.WARM },
							z = 5,
							seed = 11,
						})
					end
				end)
			end)
		end
	end

	-- Coin and price inside a button's body, beside an optional word ("Buy").
	local function priceContent(button: Widgets.Button, word: string?, ink: Color3, price: string)
		button:setLabel("")
		local row = Ui.new("Frame", { Name = "Price", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 5, Parent = button.body }, {
			Ui.new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 8),
			}),
		})
		if word then
			Ui.text({ Name = "Word", LayoutOrder = 1, Text = word, FontFace = Theme.Font.display, TextSize = textMain, TextColor3 = ink, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromScale(0, 1), TextWrapped = false, ZIndex = 5, Parent = row })
		end
		local coin = Ui.new("ImageLabel", { Name = "Coin", LayoutOrder = 2, BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, Size = UDim2.fromOffset(footerH * 0.5, footerH * 0.5), ZIndex = 5, Parent = row })
		Art.apply(coin, "icon_coin")
		Ui.text({ Name = "Amount", LayoutOrder = 3, Text = price, FontFace = Theme.Font.display, TextSize = textMain, TextColor3 = ink, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromScale(0, 1), TextWrapped = false, ZIndex = 5, Parent = row })
	end

	for i, upgrade in Progression.Upgrades do
		local card = Ui.new("Frame", {
			Name = upgrade.id,
			BackgroundColor3 = C.paper,
			BorderSizePixel = 0,
			-- Held by its middle, so it is dealt and pops about its own centre.
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(pad + (ShopLines.place(i) - 1) * (cardW + gap) + cardW / 2, rowTop + rowH / 2),
			Visible = i <= ShopLines.PER_PAGE,
			Size = UDim2.fromOffset(cardW, rowH),
			Parent = panel,
		}, { Ui.corner(if compact then 10 else 18), Ui.stroke(C.dough, 2) })
		local inner = cardW - (if compact then 12 else 24)
		-- Picture well: what is left of the card above the name, benefit, status and footer.
		local wellH = rowH - footerH - statusH - (textMain + 6) - (textSub + 6) - (if compact then 24 else 56)
		local well = Ui.new("ImageLabel", {
			Name = "Well",
			BackgroundColor3 = Color3.fromRGB(253, 245, 230),
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, if compact then 6 else 12),
			Size = UDim2.fromOffset(inner, wellH),
			Image = "",
			Parent = card,
		}, { Ui.corner(if compact then 8 else 14) })
		local picture = Ui.new("ImageLabel", { Name = "Picture", BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, Size = UDim2.fromScale(1, 1), Parent = well })
		local pictureName = ShopLines.picture(upgrade, Art.has)
		if pictureName then
			Art.apply(picture, pictureName)
		end
		local y = (if compact then 6 else 12) + wellH + (if compact then 4 else 12)
		Ui.text({ Name = "Name", Text = upgrade.name, FontFace = Theme.Font.display, TextSize = textMain, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, y), Size = UDim2.new(1, 0, 0, textMain + 6), Parent = card })
		y += textMain + 6
		Ui.text({ Name = "Benefit", Text = Progression.benefit(upgrade.effect), TextSize = textSub, TextColor3 = C.action, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, y), Size = UDim2.new(1, 0, 0, textSub + 6), Parent = card })
		y += textSub + 6 + (if compact then 2 else 8)
		local status = Ui.text({ Name = "Status", Text = "", TextSize = textStatus, TextColor3 = C.ink, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, y), Size = UDim2.new(1, 0, 0, statusH), Parent = card })

		local footer = Ui.new("Frame", {
			Name = "Footer",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, if compact then -6 else -14),
			Size = UDim2.fromOffset(inner, footerH),
			Parent = card,
		})
		local entry: Card
		local buy = Widgets.button("Buy", function()
			if entry.pending or not entry.buy.enabled then
				return
			end
			-- Reserved against a second activation while the server decides (Reply 24).
			entry.pending = true
			entry.buy:setEnabled(false)
			send(upgrade.id, function(ok: boolean)
				entry.pending = false
				-- The reply's snapshot has already refreshed the shop (owned, or the wallet as it
				-- really is); a refused purchase gets its Buy back, and says so with a dry knock
				-- (the yes has its own moment: `bought`).
				if not ok then
					Motion.sound("ui.refused")
				end
				if root.Parent then
					entry.buy:setEnabled(true)
				end
			end)
		end, "primary")
		buy.frame.Size = UDim2.fromScale(1, 1)
		buy.frame.Parent = footer
		priceContent(buy, "Buy", C.label, tostring(upgrade.price))
		-- A price that can't be paid yet (short or locked) wears the primary button's waiting
		-- skin (Astra's handoff of 23 Dec 2026; the cream secondary control until then), with
		-- its coin and full-ink price.
		local price = Widgets.button("", function() end)
		price.frame.Size = UDim2.fromScale(1, 1)
		price.frame.Parent = footer
		price:setWaiting(true)
		price:setEnabled(false)
		-- Full ink on the quiet button: the muted price was hard to read (Astra response 27).
		priceContent(price, nil, C.ink, tostring(upgrade.price))
		local owned = Ui.new("Frame", { Name = "Owned", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = footer }, {
			Ui.new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 8),
			}),
		})
		local check = Ui.new("ImageLabel", { Name = "Check", LayoutOrder = 1, BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, ImageColor3 = OWNED, Size = UDim2.fromOffset(footerH * 0.6, footerH * 0.6), Parent = owned })
		Art.apply(check, "icon_save_check_mark")
		Ui.text({ Name = "Word", LayoutOrder = 2, Text = "Owned", FontFace = Theme.Font.display, TextSize = textMain, TextColor3 = OWNED, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromScale(0, 1), TextWrapped = false, Parent = owned })
		entry = { frame = card, buy = buy, price = price, status = status, owned = owned, well = well, picture = picture, pending = false }
		cards[upgrade.id] = entry
	end

	-- The page's cards are dealt left to right, a note apart (not with reduced motion).
	local function deal(lead: number)
		if Motion.reduced() then
			return
		end
		local n = 0
		for i, upgrade in Progression.Upgrades do
			local entry = cards[upgrade.id]
			if math.ceil(i / ShopLines.PER_PAGE) == page then
				n += 1
				local order = n
				local scale = Motion.scale(entry.frame)
				scale.Scale = 0.001
				Motion.after(entry.frame, lead + (order - 1) * DEAL_GAP, function()
					if entry.frame.Parent then
						Motion.sound("shop.deal", { step = order + 1 })
						Motion.pop(scale, 0.8, 1.05, 0.24)
					end
				end)
			end
		end
	end
	local dealt = false
	function showPage(n: number)
		local turned = dealt and math.clamp(n, 1, pages) ~= page
		page = math.clamp(n, 1, pages)
		for i, upgrade in Progression.Upgrades do
			cards[upgrade.id].frame.Visible = math.ceil(i / ShopLines.PER_PAGE) == page
		end
		if turned then
			deal(0)
		end
		pageText.Text = string.format("%d of %d", page, pages)
		arrows[-1]:setEnabled(page > 1)
		arrows[1]:setEnabled(page < pages)
	end
	showPage(startPage or 1)

	local view: View
	view = {
		root = root,
		refresh = function(_v: View, s: any)
			local coins, b, level = ShopLines.fromSnapshot(s)
			walletValue.Text = tostring(coins)
			for _, upgrade in Progression.Upgrades do
				local entry = cards[upgrade.id]
				local cv = ShopLines.cardView(b, coins, upgrade, level)
				entry.buy.frame.Visible = cv.state == "buy"
				if not entry.pending then
					entry.buy:setEnabled(cv.canBuy and not ((s.progress or {}).writing == true))
				end
				entry.price.frame.Visible = cv.state == "short" or cv.state == "locked" or cv.state == "level"
				entry.owned.Visible = cv.state == "owned"
				-- The stamp: quietly on a card owned on arrival, with its moment on one bought here.
				local isOwned = cv.state == "owned"
				if isOwned and not entry.stamp then
					if wasOwned[upgrade.id] == false then
						bought(entry)
					else
						stamp(entry)
					end
				end
				wasOwned[upgrade.id] = isOwned
				entry.status.Text = if cv.state == "locked" then "Locked: " .. (cv.status or "") else (cv.status or "")
				-- Locked items are modestly subdued; everything else stays full colour.
				entry.picture.ImageTransparency = if cv.state == "locked" or cv.state == "level" then 0.45 else 0
			end
		end,
		close = function(v: View)
			v.root:Destroy()
		end,
		page = function(): number
			return page
		end,
	}
	view:refresh(snap)
	if Motion.reduced() then
		root.GroupTransparency = 0
		-- Air: the sheet drops it under reduced motion.
		Motion.sound("shop.open")
	else
		TweenService:Create(root, FADE, { GroupTransparency = 0 }):Play()
		-- The panel lands and its cards are dealt onto it.
		Motion.sound("shop.open")
		Motion.pop(Motion.scale(panel), 0.94, 1.02, 0.26)
		deal(0.12)
	end
	dealt = true
	return view
end

return Shop
