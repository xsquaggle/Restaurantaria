--!strict
-- Bake station: both ovens side by side as in 02-bake. Each oven is the generated oven
-- unit; the pizza sits on its rack (scaled flat for the oven's perspective), the gauge
-- needle sweeps from cold through the target zone toward burnt, and Take out sits on the
-- oven's lower panel. Numbers and the gauge reading are live text on the oven's blank plates.
-- The second oven starts broken (Config.Oven.startWorking) until the coin shop's repair: cold,
-- greyed and shut, saying so on its plate and its button. DECLARED STAND-IN until Astra's
-- OVEN_BROKEN_02 arrives: the same oven art, tinted, with its window dark. The last step of the
-- repair is the player's: in the visit that bought it, the oven waits for its switch, then warms
-- up in front of them.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage.Shared
local Art = require(Shared.Art)
local Assets = require(Shared.Assets)
local Config = require(Shared.Config)
local Recipes = require(Shared.Recipes)
local Parent = script.Parent.Parent
local Motion = require(Parent.Motion)
local MotionPlan = require(Parent.MotionPlan)
local StationLayout = require(Parent.StationLayout)
local Theme = require(Parent.Theme)
local Ui = require(Parent.Ui)
local Widgets = require(Parent.Widgets)

local C = Theme.Colour
local Bake = {}

local OVEN = Assets.Meta.oven
local NEEDLE = Assets.Meta.needle
local NEEDLE_EASE = TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local BROKEN_TINT = Color3.fromRGB(146, 142, 138)
local WARM_UP = 0.9 -- seconds the switched-on oven takes to come back to colour
local GLOW_PULSE = TweenInfo.new(0.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)

-- The gauge reads absolute bake time, the same scale on every ticket. Its art (v3) has five
-- bands: cold (neutral), Light (teal), Regular (green), Well done (amber) and Burnt (red).
-- Band edges in seconds come from the grading: each bake's band runs halfway to its
-- neighbours' targets, so its whole perfect window (target +/- perfectWindow) sits inside
-- it, and red starts exactly at Config.Oven.burntAt. GAUGE.edges are the measured angles of
-- the art's band dividers (degrees from straight up); the needle moves linearly within each
-- band.
local T = Config.Oven.targets
local GAUGE = {
	seconds = { 0, T.light - Config.Oven.perfectWindow - 1, (T.light + T.regular) / 2, (T.regular + T.well) / 2, Config.Oven.burntAt, Config.Oven.burntAt + 8 },
	edges = OVEN.gaugeEdges,
}
local function needleAngle(seconds: number): number
	local s, e = GAUGE.seconds, GAUGE.edges
	if seconds <= 0 then
		return e[1]
	end
	for i = 1, #s - 1 do
		if seconds <= s[i + 1] then
			return e[i] + (e[i + 1] - e[i]) * (seconds - s[i]) / (s[i + 1] - s[i])
		end
	end
	return e[#e]
end
Bake.needleAngle = needleAngle
Bake.gaugeSeconds = GAUGE.seconds

local function rect(parent: GuiObject, r: any, props: { [string]: any }?): any
	local p = props or {}
	p.Position = UDim2.fromScale(r.x, r.y)
	p.Size = UDim2.fromScale(r.w, r.h)
	p.BackgroundTransparency = 1
	p.Parent = parent
	return p
end

-- Full-screen art behind the station (Assets.Meta.backgrounds).
Bake.background = "bg_bake"

function Bake.new(ctx: any, container: Frame)
	local frame = Ui.new("Frame", { Name = "Bake", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = container })
	local area = ctx.stationSize :: Vector2
	local pad = if ctx.compact then 6 else 16
	local slotW = (area.X - pad * 3) / 2
	local ovenH = math.min(area.Y - pad * 2, slotW / OVEN.aspect)
	local ovenW = ovenH * OVEN.aspect
	local slots = {}

	for i = 1, Config.Oven.slots do
		local oven = Ui.new("ImageLabel", {
			Name = "Oven" .. i,
			BackgroundTransparency = 1,
			ScaleType = Enum.ScaleType.Crop,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(pad + (i - 1) * (slotW + pad) + slotW / 2, area.Y / 2),
			Size = UDim2.fromOffset(ovenW, ovenH),
			Parent = frame,
		})
		Art.apply(oven, "prop_oven")

		local number = Ui.text({
			Text = tostring(i),
			FontFace = Theme.Font.display,
			TextSize = math.max(16, math.round(ovenW * OVEN.medallion.d * 0.7)),
			TextXAlignment = Enum.TextXAlignment.Center,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(OVEN.medallion.x, OVEN.medallion.y),
			Size = UDim2.fromOffset(ovenW * OVEN.medallion.d, ovenW * OVEN.medallion.d),
			ZIndex = 3,
			Parent = oven,
		})

		-- The needle turns about its hub, which sits on the dial centre.
		local dialR = ovenW * OVEN.dial.r
		local pivot = Ui.new("Frame", {
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(OVEN.dial.x, OVEN.dial.y),
			Size = UDim2.fromOffset(dialR * 2, dialR * 2),
			Rotation = GAUGE.edges[1],
			ZIndex = 3,
			Parent = oven,
		})
		-- The ticket's asked bake on the dial: a white mark at the middle of its band, under the
		-- needle (Astra response 27: "give the target zone a bold white marker"). An interface
		-- mark; it stands where the needle stands when the pizza is exactly done.
		local goal = Ui.new("Frame", {
			Name = "Goal",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(OVEN.dial.x, OVEN.dial.y),
			Size = UDim2.fromOffset(dialR * 2, dialR * 2),
			Visible = false,
			ZIndex = 3,
			Parent = oven,
		}, {
			Ui.new("Frame", {
				Name = "Mark",
				BackgroundColor3 = Color3.new(1, 1, 1),
				BorderSizePixel = 0,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.06),
				Size = UDim2.fromOffset(math.max(5, math.round(dialR * 0.16)), math.max(9, math.round(dialR * 0.42))),
				ZIndex = 3,
			}, { Ui.corner(3), Ui.stroke(C.ink, if ctx.compact then 1 else 2) }),
		})
		local needleH = dialR * 0.95 / NEEDLE.hub
		local needle = Ui.new("ImageLabel", {
			BackgroundTransparency = 1,
			ScaleType = Enum.ScaleType.Crop,
			AnchorPoint = Vector2.new(0.5, NEEDLE.hub),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(needleH * NEEDLE.aspect, needleH),
			ZIndex = 3,
			Parent = pivot,
		})
		Art.apply(needle, "prop_oven_needle")
		local reading = Ui.text(rect(oven, OVEN.plate, {
			Text = "",
			FontFace = Theme.Font.display,
			TextSize = math.max(16, math.round(ovenH * OVEN.plate.h * 0.75)),
			TextXAlignment = Enum.TextXAlignment.Center,
			TextWrapped = false,
			AnchorPoint = Vector2.new(0.5, 0.5),
			ZIndex = 4,
		}))
		-- On phones the drawn plate is narrower than "Cooking" or "Overdone" at the 14 px
		-- floor, so Astra's cream pill (9-slice) widens behind the word to fit it.
		if ctx.compact then
			local pm = Assets.Meta.hudPill
			local plateH = math.round(reading.TextSize * 1.45)
			-- The pill is taller than the drawn plate too, and centred on it covered the needle: it
			-- starts just under the needle's hub instead.
			reading.Position = UDim2.new(OVEN.plate.x, 0, 0, math.max(ovenH * OVEN.plate.y, ovenH * OVEN.dial.y + ovenW * 0.025 + plateH / 2))
			local plate = Ui.new("ImageLabel", {
				Name = "PlateWide",
				BackgroundTransparency = 1,
				ScaleType = Enum.ScaleType.Slice,
				SliceCenter = pm.slice,
				SliceScale = plateH / pm.height,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = reading.Position,
				Size = UDim2.fromOffset(0, plateH),
				Visible = false,
				ZIndex = 3,
				Parent = oven,
			})
			Art.apply(plate, "ui_hud_pill")
			local function fit()
				plate.Visible = reading.Text ~= ""
				plate.Size = UDim2.fromOffset(math.max(reading.TextBounds.X + plateH * 0.8, reading.AbsoluteSize.X), plateH)
			end
			reading:GetPropertyChangedSignal("TextBounds"):Connect(fit)
			reading:GetPropertyChangedSignal("Text"):Connect(fit)
		end

		local window = Ui.new("Frame", rect(oven, OVEN.window, { Name = "Window", ZIndex = 2, ClipsDescendants = true }))
		local glow = Ui.new("ImageLabel", {
			BackgroundTransparency = 1,
			ImageTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.6),
			Size = UDim2.fromScale(1.1, 1.3),
			ZIndex = 2,
			Parent = window,
		})
		Art.apply(glow, "fx_oven_glow")
		-- The pizza on the rack (StationLayout.OVEN, the same framing for every pizza): flattened
		-- for the oven's perspective, but less than before slice 4, so a thin oval stays readable
		-- as itself, and kept whole inside the window.
		local view = Widgets.pizza()
		local aspect = view.frame:FindFirstChildOfClass("UIAspectRatioConstraint") :: UIAspectRatioConstraint
		aspect.AspectRatio = 1 / StationLayout.OVEN.flatten
		local pizzaW, pizzaH = StationLayout.ovenPizza(ovenW * OVEN.window.w, ovenH * OVEN.window.h)
		view.frame.AnchorPoint = Vector2.new(0.5, 0.5)
		view.frame.Position = UDim2.fromScale(0.5, StationLayout.OVEN.centreY)
		view.frame.Size = UDim2.fromOffset(pizzaW, pizzaH)
		view.frame.ZIndex = 3
		view.frame.Parent = window
		-- Window glass over the pizza: reflections and a little steam, lighter than before so it
		-- does not wash out the food.
		local glass = Ui.new("ImageLabel", {
			BackgroundTransparency = 1,
			ImageTransparency = StationLayout.OVEN.glassTransparency,
			ScaleType = Enum.ScaleType.Stretch,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 4,
			Parent = window,
		})
		Art.apply(glass, "fx_oven_glass")

		-- A broken oven's window: dark, over the rack and the glass.
		local cold = Ui.new("Frame", {
			Name = "Cold",
			BackgroundColor3 = C.ink,
			BackgroundTransparency = 0.3,
			BorderSizePixel = 0,
			Size = UDim2.fromScale(1, 1),
			Visible = false,
			ZIndex = 5,
			Parent = window,
		})
		local slot: any = { pizza = nil, window = window, oven = oven, cold = cold, state = "working" }
		local button = Widgets.button("Take out", function()
			if slot.state == "switch" then
				slot.switchOn()
				return
			end
			local pizza = slot.pizza
			if pizza and not ctx.pending[pizza.id] then
				ctx.pending[pizza.id] = true
				ctx.refresh()
				ctx.send("takeOut", { pizzaId = pizza.id }, function(ok)
					ctx.pending[pizza.id] = nil
					if ok then
						ctx.selectTicket(pizza.ticketId)
						ctx.nudge("Cut")
					end
					ctx.refresh()
				end)
			end
		end)
		-- On the oven's lower panel; 56 px keeps the drawn button at 48 px or more on phones.
		local btnH = math.max(if ctx.compact then 56 else 56, ovenH * OVEN.panel.h * 0.72)
		button.frame.AnchorPoint = Vector2.new(0.5, 0.5)
		button.frame.Position = UDim2.new(0.5, 0, OVEN.panel.y + OVEN.panel.h / 2, 0)
		button.frame.Size = UDim2.new(OVEN.panel.w * 0.86, 0, 0, btnH)
		button.frame.ZIndex = 4
		button.frame.Parent = oven

		slot.view, slot.button, slot.glow, slot.pivot, slot.reading, slot.number, slot.goal = view, button, glow, pivot, reading, number, goal
		slots[i] = slot
	end

	local station = { frame = frame }

	-- How an oven looks in each state: "working", "broken", or "switch" (repaired, waiting for the
	-- player to switch it on). amount runs from 0 (cold) to 1 (its own colours) as it warms up.
	local function paint(slot: any, amount: number)
		slot.oven.ImageColor3 = BROKEN_TINT:Lerp(Color3.new(1, 1, 1), amount)
		slot.cold.BackgroundTransparency = 0.3 + 0.7 * amount
		slot.cold.Visible = amount < 1
	end
	local function setState(slot: any, state: string)
		if slot.state == state then
			return
		end
		slot.state = state
		Motion.stop(slot)
		paint(slot, if state == "working" then 1 else 0)
		slot.button:setHighlighted(state == "switch")
	end
	for _, slot in slots do
		function slot.switchOn()
			ctx.freshOven = false
			slot.state = "working"
			slot.button:setHighlighted(false)
			Motion.hook("impact", "rank")
			if Motion.reduced() then
				paint(slot, 1)
			else
				Motion.pop(Motion.scale(slot.oven), 0.97, 1.03, 0.3)
				Motion.run(slot, WARM_UP, function(p: number)
					paint(slot, MotionPlan.easeInOut(p))
					-- The lamps flare as it catches, then settle.
					slot.glow.ImageTransparency = 1 - 0.85 * math.sin(math.pi * p)
				end, function()
					paint(slot, 1)
				end)
			end
			ctx.refresh()
		end
	end

	function station.refresh(snap: any)
		for i, slot in slots do
			local pizzaId = snap.ovens[i]
			if pizzaId and i == Config.Oven.slots then
				ctx.freshOven = false -- A pizza went in before the switch was pressed: it is on.
			end
			if i > ctx.workingOvens(snap) then
				setState(slot, "broken")
			elseif i == Config.Oven.slots and ctx.freshOven and not pizzaId then
				setState(slot, "switch")
			elseif slot.state ~= "working" then
				-- Repaired on an earlier visit, or a pizza is already in it: simply on.
				setState(slot, "working")
			end
			slot.pizza = nil
			if pizzaId then
				for _, p in snap.pizzas do
					if p.id == pizzaId then
						slot.pizza = p
					end
				end
			end
			local pizza = slot.pizza
			slot.view.frame.Visible = pizza ~= nil
			local customer = if pizza then ctx.customer(snap, pizza.ticketId) else nil
			slot.goal.Visible = customer ~= nil
			if customer then
				slot.goal.Rotation = needleAngle(T[customer.order.bake])
			end
			if slot.state == "broken" then
				slot.button:setEnabled(false)
				slot.button:setLabel("Fix it in the shop")
			elseif slot.state == "switch" then
				slot.button:setEnabled(true)
				slot.button:setLabel("Switch it on")
			else
				slot.button:setEnabled(pizza ~= nil and not ctx.pending[pizza.id])
				slot.button:setLabel("Take out")
			end
			if not pizza then
				slot.reading.Text = if slot.state == "broken" then "Broken" elseif slot.state == "switch" then "Fixed!" else "Empty"
				TweenService:Create(slot.pivot, NEEDLE_EASE, { Rotation = GAUGE.edges[1] }):Play()
				if slot.pulse then
					slot.pulse:Cancel()
					slot.pulse = nil
				end
				if not Motion.isRunning(slot) then
					slot.glow.ImageTransparency = 1
				end
			end
		end
	end

	function station.tick(now: number)
		for _, slot in slots do
			local pizza = slot.pizza
			if pizza then
				local customer = ctx.customer(ctx.snapshot, pizza.ticketId)
				local seconds = now - pizza.bakeStart
				local status = ctx.ovenStatus(customer.order.bake, seconds)
				-- Phone plates are about 60 px wide: the word only; the HUD pill above adds the time.
				slot.reading.Text = if ctx.compact then status.word else status.text
				slot.pivot.Rotation = needleAngle(seconds)
				slot.view:set(pizza, Widgets.doneness(seconds), status.burnt)
				slot.button:setHighlighted(status.ready)
				-- The glow warms up while baking and pulses once the pizza is ready.
				if status.ready and not slot.pulse then
					slot.glow.ImageTransparency = 0.15
					slot.pulse = TweenService:Create(slot.glow, GLOW_PULSE, { ImageTransparency = 0.5 })
					slot.pulse:Play()
				elseif not status.ready then
					slot.glow.ImageTransparency = 1 - 0.45 * math.clamp(status.progress, 0, 1)
				end
			end
		end
	end

	-- First-shift pointer. A ready oven gets the glove on its Take out; otherwise the strip
	-- teaches the gauge: take out when the needle reaches the ticket's bake, with the arrow on
	-- the first baking oven's gauge (from the right, clear of the oven number and the plate).
	-- Phones key the bakes in the ovens (or the active ticket's) plus Burnt; wide screens key
	-- all of them.
	function station.hint(snap: any, now: number): any
		local wanted, seen = {}, {}
		local gauge: GuiObject? = nil
		for _, slot in slots do
			local pizza = slot.pizza
			if pizza then
				local customer = ctx.customer(ctx.snapshot, pizza.ticketId)
				local status = ctx.ovenStatus(customer.order.bake, now - pizza.bakeStart)
				if status.ready and not status.burnt then
					return { target = slot.button.frame, text = if status.over then "Past the ticket's bake: take it out now" else "Ready! Tap Take out", from = "left" }
				end
				gauge = gauge or slot.pivot
				if not seen[customer.order.bake] then
					seen[customer.order.bake] = true
					table.insert(wanted, customer.order.bake)
				end
			end
		end
		if #wanted == 0 then
			local id = ctx.activeTicket(snap)
			local customer = id and ctx.customer(snap, id)
			if customer then
				table.insert(wanted, customer.order.bake)
			end
		end
		local legend = {}
		for _, id in (if ctx.compact then wanted else Recipes.DonenessOrder) do
			local d = Recipes.Doneness[id]
			table.insert(legend, { icon = d.icon, text = d.short })
		end
		table.insert(legend, { icon = "ui_oven_badge_burnt", text = "Burnt" })
		return {
			target = gauge,
			from = "right",
			pointer = "arrow",
			text = if ctx.compact then "Take out at the ticket's bake:" else "Take it out when the needle reaches the ticket's bake:",
			legend = legend,
		}
	end

	return station
end

return Bake
