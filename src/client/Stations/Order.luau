--!strict
-- Order station: waiting customers stand at the counter. Tap one to select, then take the
-- order from the rail; the selected one stands out while the others wait. With the 3D
-- counter they are native avatars (OrderCrowd) that walk in and out, each with a name tag
-- over their head that grows a little when chosen; without it they are the generated
-- characters (G10), who step forward when chosen and whose expression follows their
-- patience band. A served customer reacts here (react(): Lawson 2026-12-02, "the dialogue
-- that pops up over their head with their reaction"): Astra's dialogue bubble over their
-- head, their mood face and their line (ServeReaction), clear of the receipt where it can be.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage.Shared
local Art = require(Shared.Art)
local Assets = require(Shared.Assets)
local Config = require(Shared.Config)
local Recipes = require(Shared.Recipes)
local Scoring = require(Shared.Scoring)
local Parent = script.Parent.Parent
local Theme = require(Parent.Theme)
local Ui = require(Parent.Ui)
local Widgets = require(Parent.Widgets)
local Motion = require(Parent.Motion)
local NextStep = require(Parent.NextStep)
local OrderRoom = require(Parent.OrderRoom)
local OrderCrowd = require(Parent.OrderCrowd)
local ServeReaction = require(Parent.ServeReaction)
local TipDrop = require(Parent.TipDrop)

local C = Theme.Colour
local Order = {}

-- Character frames are waist-up drawings, 0.68 (Marta) to 0.81 (Ines) as wide as they are
-- tall; each is fitted into a box of the widest shape so all stand at the same height.
local FIGURE_ASPECT = 0.81
-- Customers the counter is laid out for; more still fit, just closer together.
local ROOM_FOR = 4
local COUNTER_TOP = 0.72
local STEP = TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local POP = TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
-- Name tags over the 3D customers (QA-010; rebuilt 23 Dec 2026 after Lawson: "the customer
-- name/patience pills look unattractive... overhauled to meet at least the same quality bar as
-- the level-up animations"). The plate is the house kit's card (lvl_card, the level-up's perk
-- card, with its caramel rim and lip); the mood face is a medallion on its left end, larger
-- than the plate is tall and standing `over` px outside it on its own shadow
-- (fx_contact_shadow); the name stands over the patience track beside it, on every screen.
-- width: the whole tag, face included. lead: face to text. pad: the plate's right inside.
-- padY: above the name and below the track. track: the element's height (the drawn track is
-- 49/64 of it). plate: the kit piece's scale. The chosen customer's name gets the ticket
-- pictogram (marker) as well as the action colour. Sizes are proposals.
local TAG_GAP = 8
local TAG = {
	compact = { width = 122, face = 36, over = 14, lead = 3, pad = 7, padY = 3, text = 16, line = 17, nameGap = 0, track = 16, marker = 16, space = 4, chosen = 1.03, plate = 0.3 },
	wide = { width = 236, face = 60, over = 24, lead = 4, pad = 12, padY = 6, text = 26, line = 30, nameGap = 0, track = 20, marker = 24, space = 16, chosen = 1.06, plate = 0.5 },
}
-- The chosen customer's tag grows by tag.chosen; tags are narrowed until neighbours, one of
-- them chosen, keep at least tag.space px between them. Phones grow it less, so the three
-- tags keep the 72 px track at the iPhone 7's counter spacing.

-- The reaction's bubble: its widest, the line's size (the phone's 16 px floor; larger on wide
-- screens, like the tags' names), the gap between the head and the tail's point, and the
-- pop it comes in with. Proposals.
local BUBBLE = {
	compact = { width = 210, text = 16, gap = 4 },
	wide = { width = 340, text = 22, gap = 8 },
}
local BUBBLE_FROM, BUBBLE_PEAK = 0.6, 1.06

-- Full-screen art behind the station (Assets.Meta.backgrounds). The 3D counter view hides
-- it (Main turns the backdrop off for world3D stations) and hangs the same art in the world.
Order.background = "bg_order"
local room3D = OrderRoom.available()

function Order.new(ctx: any, container: Frame)
	local frame = Ui.new("Frame", { Name = "Order", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = container })
	local area = ctx.stationSize :: Vector2
	local room = if room3D then OrderRoom.new(ctx, container) else nil
	if not room then
		-- The generated counter front, its top edge on COUNTER_TOP, hides the customers' waists.
		local cm = Assets.Meta.orderCounter
		local counterW = area.X + 24
		local counterH = counterW / cm.aspect
		local counter = Ui.new("ImageLabel", {
			Name = "Counter",
			BackgroundTransparency = 1,
			ScaleType = Enum.ScaleType.Stretch,
			Position = UDim2.fromOffset(-12, area.Y * COUNTER_TOP - counterH * cm.top),
			Size = UDim2.fromOffset(counterW, counterH),
			ZIndex = 3,
			Parent = frame,
		})
		Art.apply(counter, "prop_order_counter")
	end
	-- Figures stand behind the counter, cut at the waist by its top edge.
	-- Room above each figure for the name and patience meter, and for the selected one to
	-- step forward without touching its neighbours.
	local labelH = if ctx.compact then 40 else 64
	local slotW = (area.X - 32) / ROOM_FOR
	local figureH = math.min(area.Y * COUNTER_TOP - labelH - 12, slotW * 0.9 / FIGURE_ASPECT)
	local figureW = figureH * FIGURE_ASPECT
	local row: Frame? = nil
	local crowd = nil
	if room then
		crowd = OrderCrowd.new(room)
	else
		row = Ui.new("Frame", {
			BackgroundTransparency = 1,
			Position = UDim2.new(0, 16, 0, 0),
			Size = UDim2.new(1, -32, COUNTER_TOP, figureH * 0.12),
			ZIndex = 2,
			Parent = frame,
		}, {
			Ui.new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				Padding = UDim.new(0, 0),
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Bottom,
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		})
	end
	local tag = if ctx.compact then TAG.compact else TAG.wide
	local bubbleSpec = if ctx.compact then BUBBLE.compact else BUBBLE.wide
	-- The plate holds the name and the track above its lip; the tag is as tall as the taller of
	-- the plate and the face.
	local plateH = tag.padY * 2 + tag.line + tag.nameGap + tag.track + math.round(Assets.Meta.levelCard.lip * tag.plate)
	local tagH = math.max(plateH, tag.face)
	-- What the strip's line is worked out from (NextStep): set by refresh, read every frame.
	local counter = { waiting = 0, full = false, arriving = false }
	local selected: number? = nil
	-- Where a guest's head is on the screen (px), or nil when that guest is not in the room.
	local function headAt(customerId: number): Vector2?
		if not crowd then
			return nil
		end
		local x0, y0, x1, y1 = crowd.head(customerId, true)
		if x0 == nil or y0 == nil or x1 == nil or y1 == nil then
			return nil
		end
		local unit = if area.X > 0 then frame.AbsoluteSize.X / area.X else 1
		return frame.AbsolutePosition + Vector2.new((x0 + x1) / 2, (y0 + y1) / 2) * unit
	end
	-- Take order is the rail's action, like Send to oven and Serve.
	local takeButton: Widgets.Button
	takeButton = Widgets.button("Take order", function()
		-- Just brought back here by a serve: Serve sat in this same place on the rail, so a
		-- press this soon was a second tap on Serve, not an order (invisible, like Serve's own
		-- settle). The next press counts.
		if ctx.justReturned and ctx.justReturned() then
			takeButton:forgive()
			return
		end
		if selected then
			local id = selected
			selected = nil
			ctx.send("takeOrder", { customerId = id }, function(ok)
				if ok then
					ctx.selectTicket(id)
					-- The ticket flies from the guest to the rail (Main's ctx.ticketFlight).
					if ctx.ticketFlight then
						ctx.ticketFlight(id, headAt(id))
					end
				end
			end)
		end
	end)
	takeButton:setIcon("icon_take_order_white")
	-- Nobody to take an order from (or a full rail): the calm waiting skin, not a greyed button.
	takeButton:setWaiting(true)
	takeButton.frame.Size = UDim2.fromScale(1, 1)
	takeButton.frame.Parent = ctx.actionHost("Order")

	local people: { [number]: any } = {}

	-- The tip jar's first coin (version 49 review, ART-03; Astra's AR-66 effects). In the visit
	-- that bought the jar, it stands on the counter from the next day on, and until it is tapped
	-- once a glint twinkles on it and the strip invites the tap. The tap is a flourish and nothing
	-- more: a coin arcs in (0 to 0.28 s), one glint answers at the jar's mouth (0.24 to 0.42 s),
	-- and both are cleared; the jar keeps the coins it is drawn with. The tips customers leave are
	-- the server's (and TipDrop's) and never wait for this. It can be left
	-- alone for good (it takes no other control's place), it is not offered again once tapped
	-- (the tap is saved: ctx.meet), and with reduced motion the tap simply ends it. Left alone,
	-- it is still offered after the game is reopened, until that day is finished.
	local jar = if room and ctx.fresh and ctx.fresh.tipJar then room.pieces.tipJar else nil
	local jarTap: TextButton? = nil
	local jarGlint: ImageLabel? = nil
	local jarPlaced = false
	local JAR_COIN, JAR_GLINT_AT, JAR_GLINT = 0.28, 0.24, 0.18
	if jar then
		local tap = Ui.new("TextButton", {
			Name = "JarFirstCoin",
			Text = "",
			AutoButtonColor = false,
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(56, 56),
			Visible = false,
			ZIndex = 4,
			Parent = frame,
		})
		local glint = Ui.new("ImageLabel", {
			Name = "Glint",
			BackgroundTransparency = 1,
			ScaleType = Enum.ScaleType.Fit,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.72, 0.2),
			Size = UDim2.fromScale(0.62, 0.62),
			ZIndex = 5,
			Parent = tap,
		})
		Art.apply(glint, "ar66_fx_glint")
		-- The coin waits here unseen from the start: made on the tap, its picture had not come
		-- up before most of its quarter second was over (Studio clips, 19 Dec). Astra's trail is
		-- turned a quarter turn, so its largest coin leads downwards, and drawn 2.2 times the tap
		-- target so it reads (at 1.5 it was a sliver).
		local JAR_SPAN = 2.2
		local coin = Ui.new("ImageLabel", {
			Name = "Coin",
			BackgroundTransparency = 1,
			ImageTransparency = 1,
			ScaleType = Enum.ScaleType.Fit,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Rotation = 90,
			Size = UDim2.fromScale(JAR_SPAN, JAR_SPAN),
			ZIndex = 7,
			Parent = tap,
		})
		Art.apply(coin, "ar66_fx_coin_trail")
		jarTap, jarGlint = tap, glint
		tap.Activated:Connect(function()
			if jarTap ~= tap then
				return
			end
			jarTap, jarGlint = nil, nil
			ctx.meet("tipJar")
			tap.Active = false
			local function clear()
				tap:Destroy()
			end
			if Motion.reduced() or not Art.has("ar66_fx_coin_trail") then
				clear()
				return
			end
			glint.Visible = false
			-- The coin comes down from the upper left into the jar's mouth. Its leading coin sits
			-- 0.3 of the picture right of and below its middle; it ends on the mouth (0.5, 0.2 of
			-- the tap target).
			local to = Vector2.new(0.5 - 0.3 * JAR_SPAN, 0.2 - 0.3 * JAR_SPAN)
			local from = to + Vector2.new(-0.75, -0.8)
			Motion.run(Motion.keyOf(tap, "coin"), JAR_COIN, function(p: number)
				local at = from:Lerp(to, p)
				-- A shallow arc: it rises a little before it falls.
				coin.Position = UDim2.fromScale(at.X, at.Y - 0.3 * math.sin(p * math.pi) * (1 - p))
				coin.ImageTransparency = if p > 0.8 then (p - 0.8) / 0.2 else 0
			end, function()
				coin:Destroy()
			end)
			Motion.after(Motion.keyOf(tap, "glintAt"), JAR_GLINT_AT, function()
				glint.Visible = true
				glint.Position = UDim2.fromScale(0.5, 0.18)
				local scale = Motion.scale(glint)
				Motion.run(Motion.keyOf(tap, "glint"), JAR_GLINT, function(p: number)
					scale.Scale = 0.6 + 0.9 * p
					glint.ImageTransparency = p
				end, clear)
			end)
		end)
	end

	-- 3D: the customer is a figure in the room; the station draws their tag (Astra's cream
	-- card holding the name and patience meter), and the tag and the body below it down to the
	-- counter line are the button that selects them.
	local function tagFor(customer: any)
		local slot = Ui.new("TextButton", {
			Name = "Customer" .. customer.id,
			Text = "",
			AutoButtonColor = false,
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(tag.width, tagH),
			Visible = false,
			ZIndex = 2,
			Parent = frame,
		})
		-- Anchored at its bottom centre, so the chosen customer's tag grows away from the head.
		local card = Ui.new("Frame", {
			Name = "Tag",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 0, tagH),
			Size = UDim2.fromOffset(tag.width, tagH),
			ZIndex = 2,
			Parent = slot,
		})
		local scale = Ui.new("UIScale", { Scale = 1, Parent = card })
		local plateTop = (tagH - plateH) / 2
		if Art.has("lvl_card") then
			Widgets.piece("Plate", "lvl_card", Assets.Meta.levelCard, tag.plate, {
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, 0, 0, plateTop),
				Size = UDim2.new(1, -tag.over, 0, plateH),
				ZIndex = 1,
				Parent = card,
			})
		else
			-- A place without the house kit: Astra's cream card, as the tags were.
			local plain = Ui.new("ImageLabel", {
				Name = "Plate",
				BackgroundTransparency = 1,
				ScaleType = Enum.ScaleType.Slice,
				SliceCenter = Assets.Meta.card.slice,
				SliceScale = math.min(0.5, plateH / (2 * Assets.Meta.card.corner)),
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, 0, 0, plateTop),
				Size = UDim2.new(1, -tag.over, 0, plateH),
				ZIndex = 1,
				Parent = card,
			})
			Art.apply(plain, "ui_card_result")
		end
		-- Face and track come out of the meter so the tag can place them (sizes above).
		local meter = Widgets.patience()
		local face, track = meter.face, meter.track
		local lead = tag.face + tag.lead
		local faceShadow = Ui.new("ImageLabel", {
			Name = "FaceShadow",
			BackgroundTransparency = 1,
			ImageTransparency = 0.45,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0, tag.face / 2, 0.5, tag.face * 0.44),
			Size = UDim2.fromOffset(tag.face * 0.95, tag.face * 0.28),
			ZIndex = 2,
			Parent = card,
		})
		Art.apply(faceShadow, "fx_contact_shadow")
		local nameRow = Ui.new("Frame", { Name = "NameRow", BackgroundTransparency = 1, ZIndex = 3, Parent = card }, {
			Ui.new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, if ctx.compact then 3 else 6),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		})
		-- [face] [name over track], the face centred on the tag's height.
		face.AnchorPoint = Vector2.new(0, 0.5)
		face.Position = UDim2.fromScale(0, 0.5)
		face.Size = UDim2.fromOffset(tag.face, tag.face)
		nameRow.Position = UDim2.fromOffset(lead, plateTop + tag.padY)
		nameRow.Size = UDim2.new(1, -lead - tag.pad, 0, tag.line)
		track.AnchorPoint = Vector2.new(0, 0)
		track.Position = UDim2.fromOffset(lead, plateTop + tag.padY + tag.line + tag.nameGap)
		track.Size = UDim2.new(1, -lead - tag.pad, 0, tag.track)
		for _, part in { face, track } do
			part.ZIndex = 3
			part.Parent = card
		end
		meter.frame:Destroy()
		local marker = Ui.new("ImageLabel", {
			Name = "Marker",
			BackgroundTransparency = 1,
			ScaleType = Enum.ScaleType.Fit,
			Size = UDim2.fromOffset(tag.marker, tag.marker),
			Visible = false,
			LayoutOrder = 1,
			ZIndex = 3,
			Parent = nameRow,
		})
		Art.apply(marker, "icon_nav_order_idle")
		local name = Ui.text({
			Name = "Name",
			Text = customer.label,
			FontFace = Theme.Font.display,
			TextSize = tag.text,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextWrapped = false,
			TextTruncate = Enum.TextTruncate.AtEnd,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, tag.line),
			LayoutOrder = 2,
			ZIndex = 3,
			Parent = nameRow,
		})
		local nameLimit = Ui.new("UISizeConstraint", { Parent = name })
		slot.Activated:Connect(function()
			selected = customer.id
			ctx.refresh()
		end)
		return { slot = slot, card = card, scale = scale, name = name, nameRow = nameRow, nameLimit = nameLimit, marker = marker, meter = meter, customer = customer, band = "", chosen = false, limit = -1, up = false }
	end

	local function personFor(customer: any)
		if room then
			return tagFor(customer)
		end
		local cast = Recipes.Cast[customer.cast]
		local slot = Ui.new("TextButton", {
			Text = "",
			AutoButtonColor = false,
			BackgroundTransparency = 1,
			Size = UDim2.new(0, slotW, 1, 0),
			LayoutOrder = customer.id,
			Parent = row,
		})
		local figure = Ui.new("ImageLabel", {
			Name = "Figure",
			BackgroundTransparency = 1,
			ScaleType = Enum.ScaleType.Fit,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 1),
			Size = UDim2.fromOffset(figureW, figureH),
			Parent = slot,
		})
		local scale = Ui.new("UIScale", { Scale = 1, Parent = figure })
		local name = Ui.text({
			Text = customer.label,
			FontFace = Theme.Font.display,
			TextSize = if ctx.compact then 18 else 28,
			TextXAlignment = Enum.TextXAlignment.Center,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -figureH * 1.06 - 4),
			Size = UDim2.new(1, 0, 0, if ctx.compact then 20 else 32),
			Parent = slot,
		})
		-- A cream outline keeps the name readable over the busy shop interior.
		Ui.new("UIStroke", { Color = C.label, Thickness = if ctx.compact then 2 else 3, Parent = name })
		local meter = Widgets.patience()
		local aspect = meter.frame:FindFirstChildOfClass("UIAspectRatioConstraint") :: UIAspectRatioConstraint
		aspect.DominantAxis = Enum.DominantAxis.Width
		meter.frame.AnchorPoint = Vector2.new(0.5, 1)
		meter.frame.Position = UDim2.new(0.5, 0, 1, -figureH * 1.06 - (if ctx.compact then 22 else 34))
		meter.frame.Size = UDim2.new(0, math.min(slotW * 0.9, if ctx.compact then 110 else 200), 0, 200)
		meter.frame.Parent = slot
		slot.Activated:Connect(function()
			selected = customer.id
			ctx.refresh()
		end)
		local person = { slot = slot, figure = figure, scale = scale, name = name, meter = meter, customer = customer, art = cast.name:lower(), band = "", phase = math.random() * math.pi * 2, chosen = false }
		return person
	end

	local function setBand(p: any, band: string)
		if p.band == band or room then
			return
		end
		local first = p.band == ""
		p.band = band
		-- With no figure art (the 2D portraits are not uploaded), the name and patience meter
		-- would float over an empty slot, so they hide with it.
		local shown = Art.apply(p.figure, string.format("chr_%s_%s", p.art, band))
		p.name.Visible = shown
		p.meter.frame.Visible = shown
		if not first then
			-- A small pop so the change of mood reads.
			p.scale.Scale = (if p.chosen then 1.06 else 1) * 1.05
			TweenService:Create(p.scale, POP, { Scale = if p.chosen then 1.06 else 1 }):Play()
		end
	end

	local station = {}
	-- Customers already waiting when the station is built stand in place; later ones walk in.
	local built = false

	-- The served customer's reaction showing now (one at a time), and where its tail points.
	local reaction: { id: number, bubble: Widgets.SpeechBubble, tipX: number, tipY: number, due: boolean }? = nil
	local function dropReaction()
		if reaction then
			reaction.bubble.frame:Destroy()
			reaction = nil
		end
	end

	function station.refresh(snap: any)
		-- Owned: the restored counter stands in the room, unless it is about to be restored by
		-- hand (Main's restoreByHand puts it there afterwards).
		if room and room.worn and not ctx.restoreDue and ((snap.progress or {}).upgrades or {}).counter == true then
			room.restore()
		end
		-- The awning the same way, over the window.
		if room and not ctx.restoreDue and ((snap.progress or {}).upgrades or {}).awning == true then
			room.hang()
		end
		-- And the bench, on the floor.
		if room and not ctx.restoreDue and ((snap.progress or {}).upgrades or {}).bench == true then
			room.seat()
		end
		local seen = {}
		local waiting: { any } = {}
		for _, customer in snap.customers do
			if customer.status == "waiting" then
				table.insert(waiting, customer)
				seen[customer.id] = true
				if not people[customer.id] then
					people[customer.id] = personFor(customer)
					setBand(people[customer.id], "happy")
				end
				local p = people[customer.id]
				p.customer = customer
				p.name.Text = customer.label
			end
		end
		for id, p in people do
			if not seen[id] then
				-- In 3D the figure walks out on its own (crowd.sync below); the tag goes now.
				p.slot:Destroy()
				people[id] = nil
				if selected == id then
					selected = nil
				end
			end
		end
		if selected == nil then
			-- Default to the longest-waiting customer so one tap is enough.
			local first = nil
			for id in people do
				if first == nil or id < first then
					first = id
				end
			end
			selected = first
		end
		for id, p in people do
			local chosen = id == selected
			if chosen ~= p.chosen then
				p.chosen = chosen
				TweenService:Create(p.scale, STEP, { Scale = if chosen then (if room then tag.chosen else 1.06) else 1 }):Play()
				if not room then
					TweenService:Create(p.figure, STEP, { ImageTransparency = if chosen then 0 else 0.12 }):Play()
				end
			end
			p.name.TextColor3 = if chosen then C.action else C.ink
			if p.marker then
				p.marker.Visible = chosen
			end
		end
		if crowd then
			-- Everyone with their status: waiting at the counter, waiting for their pizza a pace
			-- back, or served and about to react.
			crowd.sync(snap.customers, not built)
		end
		built = true
		local active = 0
		for _, customer in snap.customers do
			if customer.status == "ordered" then
				active += 1
			end
		end
		local full = active >= Config.Shift.maxActiveTickets
		-- Nobody at the counter while more customers are due is an automatic wait (standby);
		-- a full rail is the player's to fix, so the button stays disabled.
		local arriving = #waiting == 0 and not full and #snap.customers < snap.customerCount
		takeButton:setEnabled(selected ~= nil and not full)
		takeButton:setStandby(arriving)
		-- The action keeps its name; why it is unavailable, and what to do meanwhile, goes on
		-- the hint strip (status below).
		counter.waiting, counter.full, counter.arriving = #waiting, full, arriving
	end

	local lastTick: number? = nil
	function station.tick(now: number)
		local dt = if lastTick then math.min(now - lastTick, 0.1) else 0
		lastTick = now
		local tagW = tag.width
		if jar and jarTap and room then
			-- The tap target sits on the jar: at least 56 px, more where the jar is larger.
			if not jarPlaced then
				local c = room.project(jar.centre)
				local l = room.project(jar.centre - Vector3.new(jar.size.X / 2, 0, 0))
				local r = room.project(jar.centre + Vector3.new(jar.size.X / 2, 0, 0))
				local side = math.max(56, math.round(math.abs(r.X - l.X) * 1.25))
				jarTap.Position = UDim2.fromOffset(math.round(c.X), math.round(c.Y))
				jarTap.Size = UDim2.fromOffset(side, side)
				jarTap.Visible = true
				jarPlaced = true
			end
			if jarGlint then
				-- A slow twinkle; a steady glint with reduced motion.
				jarGlint.ImageTransparency = if Motion.reduced() then 0.15 else 0.25 + 0.45 * (0.5 + 0.5 * math.sin(now * 3.2))
			end
		end
		if crowd then
			crowd.tick(dt)
			tagW = math.min(tag.width, math.floor(crowd.spacing() / tag.chosen) - tag.space)
		end
		if reaction then
			-- The bubble's tail on the head's top centre, the bubble kept inside the station
			-- (its size is known once its line is measured).
			local b = reaction.bubble
			local box = b.frame.Size
			local w, h = box.X.Offset, box.Y.Offset
			if h > 0 then
				local tip = b:tip()
				local lo, hi = tip.X + 4, area.X - 4 - (w - tip.X)
				b.frame.AnchorPoint = Vector2.new(tip.X / w, tip.Y / h)
				b.frame.Position = UDim2.fromOffset(
					math.round(if hi >= lo then math.clamp(reaction.tipX, lo, hi) else lo),
					math.round(math.max(reaction.tipY, tip.Y + 4))
				)
			end
			-- Shown from its time on, once it has its size and place.
			b.frame.Visible = reaction.due and h > 0
		end
		for id, p in people do
			local f = Scoring.patienceFraction(p.customer.arrivedAt, now, p.customer.patience)
			local band = Scoring.patienceBand(f)
			p.meter:set(f, band)
			setBand(p, band)
			if crowd then
				-- The tag rides above the head (and any hat) while the customer stands at the
				-- counter; the button runs from it down to the counter line.
				local x0, y0, x1 = crowd.head(id)
				local shown = x0 ~= nil and crowd.standing(id)
				p.slot.Visible = shown
				if shown and not p.up and not Motion.reduced() then
					-- The tag comes up with its customer: a small pop to its size.
					p.scale.Scale = 0.6
					TweenService:Create(p.scale, STEP, { Scale = if p.chosen then tag.chosen else 1 }):Play()
				end
				p.up = shown
				if shown then
					local left = math.clamp(((x0 :: number) + (x1 :: number)) / 2 - tagW / 2, 4, area.X - tagW - 4)
					local top = math.max(4, (y0 :: number) - TAG_GAP - tagH)
					p.slot.Position = UDim2.fromOffset(math.round(left), math.round(top))
					p.slot.Size = UDim2.fromOffset(tagW, math.max(tagH, room.line - math.round(top)))
					p.card.Size = UDim2.fromOffset(tagW, tagH)
					-- Long names stop short of the row's edge (and of the marker) and end in "...".
					local rowW = tagW - tag.face - tag.lead - tag.pad
					local limit = rowW - (if p.chosen then tag.marker + (if ctx.compact then 3 else 6) else 0)
					if limit ~= p.limit then
						p.limit = limit
						p.nameLimit.MaxSize = Vector2.new(limit, math.huge)
					end
				end
			else
				-- Idle breathing: a slow, slight rise and fall, out of step between customers.
				local lift = math.sin(now * 2.2 + p.phase) * figureH * 0.006
				p.figure.Position = UDim2.new(0.5, 0, 1, lift)
			end
		end
	end

	function station.setActive(on: boolean)
		if room then
			room.setActive(on)
		end
	end
	station.world3D = room ~= nil
	station.room = room
	if room then
		-- Not ctx.connect: layout teardown drops those before it destroys the frames.
		frame.Destroying:Connect(function()
			if crowd then
				crowd.destroy()
			end
			room.destroy()
		end)
	end

	-- The served customer reacts (r: ServeReaction.pick). receipt: where the receipt will show,
	-- in screen px, so the bubble keeps clear of it or is read before it comes. Returns how long
	-- the receipt waits (ServeReaction.timeline's lead); 0 when nobody is there to react.
	-- Where a guest's head is on the screen (px), or nil when that guest is not in the room.
	function station.headPoint(customerId: number): Vector2?
		return headAt(customerId)
	end

	function station.react(customer: any, r: ServeReaction.Reaction, receipt: Rect?, reduced: boolean): number
		dropReaction()
		if not crowd then
			return 0
		end
		local x0, y0, x1, y1 = crowd.head(customer.id, true)
		if x0 == nil or y0 == nil or x1 == nil or y1 == nil then
			return 0
		end
		local head = { x0 = x0, y0 = y0, x1 = x1, y1 = y1 }
		local avoid: ServeReaction.Box? = nil
		if receipt then
			local at = frame.AbsolutePosition
			avoid = { x0 = receipt.Min.X - at.X, y0 = receipt.Min.Y - at.Y, x1 = receipt.Max.X - at.X, y1 = receipt.Max.Y - at.Y }
		end
		local opts = { icon = r.face, textSize = bubbleSpec.text }
		local w = bubbleSpec.width
		local h, inset = Widgets.speechBubbleEstimate(w, 2, ctx.compact, opts)
		local along, _, covered = ServeReaction.place(head, w, h, inset, area.X, bubbleSpec.gap, avoid)
		local tl = ServeReaction.timeline(covered, r.cheer, reduced)
		if not crowd.react(customer.id, r.mood, r.gesture, tl) then
			return 0
		end
		local bubble = Widgets.speechBubble(w, ctx.compact, opts)
		bubble.frame.Name = "Reaction"
		bubble.frame.ZIndex = 6
		bubble.frame.Visible = false
		bubble.frame.Parent = frame
		bubble:set(r.line, along)
		local mine = { id = customer.id, bubble = bubble, tipX = (x0 + x1) / 2, tipY = y0 - bubbleSpec.gap, due = false }
		reaction = mine
		local fader = Motion.fader(bubble.frame)
		local scale = Motion.scale(bubble.frame)
		local function gone()
			if reaction == mine then
				dropReaction()
			end
		end
		-- Pops in from its tail, holds, fades; the bubble never outstays the reaction.
		Motion.after(Motion.keyOf(bubble.frame, "in"), tl.bubbleAt, function()
			if reaction ~= mine then
				return
			end
			mine.due = true
			if tl.bubbleIn > 0 then
				Motion.pop(scale, BUBBLE_FROM, BUBBLE_PEAK, tl.bubbleIn)
			end
		end)
		Motion.after(Motion.keyOf(bubble.frame, "out"), tl.bubbleEnd, function()
			if reaction == mine then
				fader:out(tl.bubbleGone - tl.bubbleEnd, gone)
			end
		end)
		return tl.receiptLead
	end

	-- The served customer left a tip: it goes from them into the jar on the counter. Returns the
	-- seconds the grade waits for it; 0 without the jar or the customer in the room.
	function station.tip(customerId: number, coins: number, reduced: boolean): number
		local piece = if room then room.pieces.tipJar else nil
		local head = headAt(customerId)
		if not room or not piece or not head then
			return 0
		end
		local function at(side: number, up: number): Vector2
			local p = room.project(piece.centre + Vector3.new(side * piece.size.X, up * piece.size.Y, 0))
			return Vector2.new(p.X, p.Y)
		end
		return TipDrop.play(frame, { from = head - frame.AbsolutePosition, mouth = at(0, 0.45), foot = at(0, -0.5), width = math.abs(at(0.5, 0).X - at(-0.5, 0).X), coins = coins, reduced = reduced })
	end

	-- The avatar this customer was shown as, for their face on the order's receipt.
	function station.avatarOf(customer: any): Model?
		return if crowd then crowd.avatar(customer.id, customer.look) else nil
	end

	-- The strip's line: with nobody left to take an order from, the next useful thing (an oven
	-- to empty first), never "No one waiting" over a full counter (NextStep, PROG-05). Asked
	-- every frame, so an oven turning Ready shows at once.
	function station.status(snap: any, now: number?): any
		local at = now or workspace:GetServerTimeNow()
		local ovens: { NextStep.Oven } = {}
		local cutting: { number } = {}
		local making: { number } = {}
		for _, p in snap.pizzas do
			if p.stage == "cutting" then
				table.insert(cutting, p.ticketId)
			elseif p.stage == "topping" then
				table.insert(making, p.ticketId)
			end
		end
		table.sort(cutting)
		table.sort(making)
		for i = 1, #snap.ovens do
			local pizzaId = snap.ovens[i]
			if pizzaId then
				for _, p in snap.pizzas do
					local customer = if p.id == pizzaId then ctx.customer(snap, p.ticketId) else nil
					if customer and p.bakeStart then
						local status = ctx.ovenStatus(customer.order.bake, at - p.bakeStart)
						table.insert(ovens, { ticket = p.ticketId, state = if status.burnIn then "burning" else status.state })
					end
				end
			end
		end
		local text = NextStep.line({ waiting = counter.waiting, full = counter.full, arriving = counter.arriving, ovens = ovens, cutting = cutting, making = making })
		if not text and jarTap then
			-- Nothing more pressing to say: the new jar's first coin.
			text = "Tap your new tip jar to drop in its first coin"
		end
		return if text then { text = text } else nil
	end

	-- First-shift pointer: Take order, once someone is waiting and a ticket slot is free.
	function station.hint(snap: any): any
		if selected and takeButton.enabled then
			-- Phones: the rail note sits above the button and the tab bar beside it, so the glove
			-- comes in from the upper left, onto the button's corner, clear of both.
			return { target = takeButton.frame, text = "Tap Take order to start a ticket", from = if ctx.compact then "aboveLeft" else "left" }
		end
		return nil
	end

	station.frame = frame
	return station
end

return Order
