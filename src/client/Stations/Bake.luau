--!strict
-- Bake station: both ovens side by side as in 02-bake. Each oven is the generated oven
-- unit; the pizza sits on its rack (scaled flat for the oven's perspective), the gauge
-- needle sweeps from cold through the target zone toward burnt, and Take out sits on the
-- oven's lower panel. Numbers and the gauge reading are live text on the oven's blank plates.
-- The second oven starts broken (Config.Oven.startWorking) until the coin shop's repair, saying
-- so on its plate and its button. Its look is Astra's AR-59 art (ar59_oven_broken: dark glass
-- and a tilted wrench tag, same canvas and crop as prop_oven) while it is broken, and only then;
-- without that art it falls back to the old stand-in (prop_oven tinted, its window dark). The
-- last step of the repair is the player's: in the visit that bought it, the oven waits for its
-- switch, then warms up in front of them. Which of these an oven is comes from
-- HudPlan.ovenSlot, the same function the HUD pill reads (v49 OVEN-01).
--
-- Each occupied oven carries its pizza's ticket number ("#01", as the rail writes it) in the
-- top left of its window, from the snapshot's slot and that pizza's ticketId (v49 OVEN-02).
--
-- The ovens stand on the backdrop's worktop (v49 ART-01): their opaque base is put on the
-- worktop line of bg_bake, wherever the cover-scaled backdrop puts it on this screen, with a
-- soft contact shadow under it. The numbers to tune are just below.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage.Shared
local Art = require(Shared.Art)
local Assets = require(Shared.Assets)
local Config = require(Shared.Config)
local Recipes = require(Shared.Recipes)
local Parent = script.Parent.Parent
local HudPlan = require(Parent.HudPlan)
local Motion = require(Parent.Motion)
local MotionPlan = require(Parent.MotionPlan)
local ScreenArea = require(Parent.ScreenArea)
local Shine = require(Parent.Shine)
local StationLayout = require(Parent.StationLayout)
local Theme = require(Parent.Theme)
local Ui = require(Parent.Ui)
local Widgets = require(Parent.Widgets)

local C = Theme.Colour
local Bake = {}

------------------------------------------------------------------------------------------
-- Grounding (ART-01): tune these in Studio.
-- The worktop's front edge on bg_bake (where the terracotta wall tiles meet the pale
-- worktop), as a share of the backdrop's height. Measured on capture 40 (iPad, the backdrop
-- exactly as tall as the screen): about 602 of 800 px. Raise it if wall shows under the ovens.
local WORKTOP_Y = 0.752
-- How far the oven's opaque base sinks past that line, as a share of the oven's height, so a
-- rounding pixel never shows wall under it.
local BASE_SINK = 0.012
-- Where the oven art's opaque footprint ends, as a share of the oven frame's height (from the
-- top). prop_oven is a trimmed export (Assets.Meta.oven, cropped about 0.35% top and bottom by
-- ScaleType.Crop) and ar59_oven_broken's alpha box runs to its bottom edge, so both are 1.
local OVEN_FOOT = 1
-- The contact shadow: its height as a share of the oven's height (the ticket allows 2 to 4%),
-- its width as a share of the oven's, and its transparency where it is darkest. Its centre
-- line sits on the base, so half of it shows on the worktop in front.
local SHADOW_H = 0.03
local SHADOW_W = 0.98
local SHADOW_DARKEST = 0.55
-- The ovens never grow above the station's top edge; they shrink to stand on the worktop.
-- On a wide screen they also leave the wall and its shelf in view above them (Lawson, 22 Dec
-- 2026: "unsure about the bake screen and how the oven fits"; at 1920 x 1080 their gauges
-- reached the top bar and hid the kitchen): no taller than this share of the way up from the
-- worktop to the station's top. A phone keeps every pixel of height.
local HEADROOM = 0.8
------------------------------------------------------------------------------------------

local OVEN = Assets.Meta.oven
local NEEDLE = Assets.Meta.needle
local NEEDLE_EASE = TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local BROKEN_TINT = Color3.fromRGB(146, 142, 138)
local BROKEN_ART = "ar59_oven_broken"
local OVEN_ART = "prop_oven"
local WARM_UP = 0.9 -- seconds the switched-on oven takes to come back to colour
local BROKEN_MUTE = Color3.fromRGB(196, 204, 210) -- a broken oven's picture, a little dimmer and cooler
local ARRIVE = 0.3 -- seconds a pizza takes to slide onto the rack
local ARRIVE_WITHIN = 2.5 -- only a pizza this fresh slides in (the player has just sent it)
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

-- The lettering of the plate's word in each state that has one (see slot.say).
local WORD_STYLE: { [string]: Theme.LetterStyle } = { ready = Theme.Lettering.stamp, overdone = Theme.Lettering.number, burnt = Theme.Lettering.fault }
local WORD = { ready = "Ready", overdone = "Overdone", burnt = "Burnt" }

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

-- The station's top edge below the core UI area's top: Main's ctx.stationTop when it gives
-- one, otherwise Main's own rule (the HUD sits in Roblox's top bar row when there is one,
-- else in a 44 px strip above the stations).
local function stationTop(ctx: any): number
	if type(ctx.stationTop) == "number" then
		return ctx.stationTop
	end
	local inset = GuiService.TopbarInset
	return if inset.Height >= 32 and inset.Width >= 300 then 0 else 44
end

-- Where the backdrop's worktop line falls, in px from the station's top, or nil before the
-- screen is measured. The backdrop (Main's `background`) covers the full screen, ScreenInsets
-- None, scaled by the larger of the two ratios and aligned by its meta (default: left, centred
-- vertically); the stations sit in the gui with the core UI insets, `stationTop` below its top.
local function worktopLine(ctx: any): number?
	local meta = Assets.Meta.backgrounds[Bake.background]
	local area = ScreenArea.current
	local full, core = area.full, area.core
	local screenW, screenH = full.x1 - full.x0, full.y1 - full.y0
	if not meta or screenW <= 0 or screenH <= 0 then
		return nil
	end
	local k = math.max(screenW / meta.width, screenH / meta.height) * ((meta :: any).zoom or 1)
	local bgH = math.ceil(meta.height * k)
	local alignY = if meta.align then meta.align.Y else 0.5
	local bgTop = full.y0 + alignY * screenH - alignY * bgH
	return bgTop + WORKTOP_Y * bgH - (core.y0 + stationTop(ctx))
end

-- On a short, wide screen (a phone) the backdrop's worktop line falls below the station's bottom
-- edge, under the hint strip. Standing on it there, the ovens' Take out buttons lay under the
-- strip's chip (Studio, 19 Dec: 874 x 402 and 800 x 360). So the backdrop is laid for the
-- ovens instead: slid down in its crop, and where that is not enough drawn a little larger (at
-- most ZOOM_MAX), until its worktop line lies FOOT_INSIDE px inside the station's bottom edge.
-- The ovens then stand on the worktop and clear of the strip. Main calls this before it lays the
-- backdrops out; the place is kept in the backdrop's own metadata (align, zoom), which Main, the
-- screen veil and worktopLine above all read. A screen whose line is already inside the station
-- (a tablet, a desktop) keeps the centred backdrop at its own size.
local FOOT_INSIDE = 3
local ZOOM_MAX = 1.3
function Bake.alignBackdrop(ctx: any)
	local meta = Assets.Meta.backgrounds[Bake.background] :: any
	local area = ScreenArea.current
	local full, core = area.full, area.core
	local screenW, screenH = full.x1 - full.x0, full.y1 - full.y0
	if not meta or screenW <= 0 or screenH <= 0 then
		return
	end
	meta.align, meta.zoom = nil, nil
	local k = math.max(screenW / meta.width, screenH / meta.height)
	local bgH = math.ceil(meta.height * k)
	-- Where the line is wanted, from the screen's top, and where the centred backdrop puts it.
	local want = core.y0 + stationTop(ctx) + (ctx.stationSize :: Vector2).Y - FOOT_INSIDE
	local centred = full.y0 + 0.5 * (screenH - bgH) + WORKTOP_Y * bgH
	if centred <= want then
		return
	end
	-- Bottom-aligned, the line stands (1 - WORKTOP_Y) of the backdrop's height above the screen's
	-- bottom edge: the backdrop grows until that reaches the wanted line.
	local zoom = math.clamp((full.y1 - want) / (1 - WORKTOP_Y) / bgH, 1, ZOOM_MAX)
	bgH = math.ceil(meta.height * k * zoom)
	if bgH - screenH < 1 then
		return
	end
	local a = (want - full.y0 - WORKTOP_Y * bgH) / (screenH - bgH)
	meta.align = Vector2.new(0, math.clamp(a, 0, 1))
	meta.zoom = if zoom > 1.001 then zoom else nil
end

function Bake.new(ctx: any, container: Frame)
	local frame = Ui.new("Frame", { Name = "Bake", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = container })
	local area = ctx.stationSize :: Vector2
	local pad = if ctx.compact then 6 else 16
	local slotW = (area.X - pad * 3) / 2
	-- Before ART-01 the ovens were centred in the station (as large as its height and their
	-- slot allowed), which left them hanging over the wall tiles. Now their opaque base stands
	-- on the worktop line: they keep their slot's width limit, shrink if the line is too high
	-- for their height, and their base goes no lower than the station's bottom edge plus what
	-- Main lets it hang past (ctx.stationOverhang, 0 when not given: the station clips).
	local ovenH = math.min(area.Y - pad * 2, slotW / OVEN.aspect)
	local baseY = area.Y / 2 + ovenH / 2 -- the footprint's bottom, px from the station's top
	local worktop = worktopLine(ctx)
	if worktop then
		local floor = area.Y + (if type(ctx.stationOverhang) == "number" then ctx.stationOverhang else 0)
		local grounded = math.min(slotW / OVEN.aspect, (worktop - pad) / (OVEN_FOOT - BASE_SINK), (floor - pad) / OVEN_FOOT)
		if not ctx.compact then
			grounded = math.min(grounded, worktop * HEADROOM)
		end
		-- A worktop far up the screen would leave a toy oven: keep the old centring then.
		if grounded >= ovenH * 0.6 then
			ovenH = grounded
			baseY = math.min(worktop + BASE_SINK * ovenH, floor)
		end
	end
	local ovenW = ovenH * OVEN.aspect
	-- The frame's bottom edge, from where its opaque footprint has to end.
	local frameBottom = baseY + (1 - OVEN_FOOT) * ovenH
	local slots = {}

	for i = 1, Config.Oven.slots do
		local centreX = pad + (i - 1) * (slotW + pad) + slotW / 2
		-- Contact shadow under the base, behind the oven (made first, so drawn under it): a soft
		-- dark band whose ends fade out, centred on the base line.
		Ui.new("Frame", {
			Name = "Shadow" .. i,
			BackgroundColor3 = C.ink,
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(centreX, baseY),
			Size = UDim2.fromOffset(ovenW * SHADOW_W, math.max(2, math.round(ovenH * SHADOW_H))),
			Parent = frame,
		}, {
			Ui.round(),
			Ui.new("UIGradient", {
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(0.12, SHADOW_DARKEST),
					NumberSequenceKeypoint.new(0.88, SHADOW_DARKEST),
					NumberSequenceKeypoint.new(1, 1),
				}),
			}),
		})
		local oven = Ui.new("ImageLabel", {
			Name = "Oven" .. i,
			BackgroundTransparency = 1,
			ScaleType = Enum.ScaleType.Crop,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromOffset(centreX, frameBottom),
			Size = UDim2.fromOffset(ovenW, ovenH),
			Parent = frame,
		})
		Art.apply(oven, OVEN_ART)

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
		-- The pizza's ticket number (OVEN-02): live text on a cream tag in the window's top left,
		-- well below the gauge and its needle and clear of the slot number and the vents.
		local ticketSize = math.clamp(math.round(ovenH * 0.06), 16, 28)
		local ticketTag = Ui.text({
			Name = "Ticket",
			Text = "",
			FontFace = Theme.Font.display,
			TextSize = ticketSize,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextWrapped = false,
			BackgroundColor3 = C.paper,
			BackgroundTransparency = 0.08,
			AutomaticSize = Enum.AutomaticSize.X,
			Position = UDim2.fromOffset(math.round(ovenW * 0.02), math.round(ovenH * 0.015)),
			Size = UDim2.fromOffset(0, math.round(ticketSize * 1.35)),
			Visible = false,
			ZIndex = 6,
			Parent = window,
		})
		Ui.corner(math.round(ticketSize * 0.5)).Parent = ticketTag
		Ui.stroke(C.ink, if ctx.compact then 1 else 2).Parent = ticketTag
		Ui.new("UIPadding", { PaddingLeft = UDim.new(0, math.round(ticketSize * 0.4)), PaddingRight = UDim.new(0, math.round(ticketSize * 0.4)), Parent = ticketTag })
		local slot: any = { pizza = nil, window = window, oven = oven, cold = cold, ticket = ticketTag, state = "working", art = OVEN_ART }
		local button = Widgets.button("Take out", function()
			if slot.state == "switch" then
				slot.switchOn()
				return
			end
			local pizza = slot.pizza
			if pizza and not ctx.pending[pizza.id] then
				ctx.pending[pizza.id] = true
				-- The door: the oven gives a little under the press at once; the rush of air waits
				-- for the server's yes (no sound claims a take-out that can still be refused), and
				-- a no has a dry knock of its own.
				Motion.soundWait("takeOut")
				if not Motion.reduced() then
					Motion.pop(Motion.scale(slot.oven), 1, 1.025, 0.22)
				end
				ctx.refresh()
				ctx.send("takeOut", { pizzaId = pizza.id }, function(ok)
					ctx.pending[pizza.id] = nil
					Motion.soundSettle("takeOut", ok == true)
					Motion.sound(if ok then "oven.out" else "ui.refused")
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
		-- An empty oven's Take out, and a broken or mended oven's line, wear the waiting skin
		-- (Astra's handoff of 23 Dec 2026): nothing to do here yet is not a fault.
		button:setWaiting(true)

		slot.view, slot.button, slot.glow, slot.pivot, slot.reading, slot.number, slot.goal = view, button, glow, pivot, reading, number, goal
		-- The plate's word in its state's own lettering (Lawson, 23 Dec 2026: the oven timer's
		-- design "felt pretty subpar and could use an overhaul"): Ready in the kit's green stamp,
		-- Overdone in its gold, Burnt in the fault's red, each built the first time it shows and
		-- kept; "Cooking 10s", Empty and a broken oven's words stay the plain live text. The
		-- words themselves are the binding list's. The mark on the dial breathes while the
		-- pizza is exactly right (goalScale).
		slot.words = {} :: { [string]: Frame }
		slot.goalScale = Ui.new("UIScale", { Parent = goal })
		slot.say = function(state: string, text: string)
			reading.Text = text
			slot.said = state
			local style = WORD_STYLE[state]
			reading.TextTransparency = if style then 1 else 0
			if style and not slot.words[state] then
				local scratch = Widgets.scratch(oven)
				local size = reading.TextSize
				local room = if ctx.compact then math.huge else ovenW * OVEN.plate.w * 0.94
				local letters = Widgets.lettering(scratch, text, size, style, "Word")
				while letters.w > room and size > 14 do
					letters.root:Destroy()
					size -= 1
					letters = Widgets.lettering(scratch, text, size, style, "Word")
				end
				scratch:Destroy()
				letters.root.Position = reading.Position
				letters.root.ZIndex = 5
				letters.root.Parent = oven
				slot.words[state] = letters.root
			end
			for name, root in slot.words do
				root.Visible = name == state
			end
		end
		slots[i] = slot
	end

	local station = { frame = frame }

	-- How an oven looks in each state (HudPlan.ovenState): "working", "broken", "fixed" (paid for,
	-- works from the next shift) or "switch" (paid for, waiting for the player to switch it on).
	-- amount runs from 0 (cold) to 1 (its own colours) as it warms up. AR-59's broken art is
	-- already dark, so it is drawn untinted and without the Cold overlay: never darkened twice.
	local function paint(slot: any, amount: number)
		if slot.art == BROKEN_ART then
			-- Muted a little more than its own picture (Lawson, 23 Dec 2026: a broken oven keeps
			-- its slot and size "but mute it and label it clearly as broken"): a light cool tint,
			-- so the working oven beside it is the one that glows.
			slot.oven.ImageColor3 = BROKEN_MUTE
			slot.cold.Visible = false
			return
		end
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
		-- AR-59 only while broken; fixed, switch and working are the normal oven.
		local art = if state == "broken" and Art.has(BROKEN_ART) then BROKEN_ART else OVEN_ART
		if slot.art ~= art then
			slot.art = art
			Art.apply(slot.oven, art)
		end
		paint(slot, if state == "working" then 1 else 0)
		slot.button:setHighlighted(state == "switch")
		-- BROKEN across the window's foot, in the pale house lettering (live text), built the
		-- first time an oven is broken and shown only while it is.
		if state == "broken" and not slot.brokenLabel then
			local scratch = Widgets.scratch(slot.window)
			local size = math.clamp(math.round(slot.window.AbsoluteSize.Y * 0.2), 18, 64)
			local made = Widgets.lettering(scratch, "BROKEN", size, Theme.Lettering.pale, "BrokenLabel")
			local room = slot.oven.Size.X.Offset * OVEN.window.w * 0.9
			if made.w > room and size > 18 then
				made.root:Destroy()
				made = Widgets.lettering(scratch, "BROKEN", math.max(18, math.floor(size * room / made.w)), Theme.Lettering.pale, "BrokenLabel")
			end
			scratch:Destroy()
			made.root.Position = UDim2.fromScale(0.5, 0.84)
			made.root.ZIndex = 7
			made.root.Parent = slot.window
			slot.brokenLabel = made.root
		end
		if slot.brokenLabel then
			slot.brokenLabel.Visible = state == "broken"
		end
	end
	for _, slot in slots do
		function slot.switchOn()
			ctx.freshOven = false
			slot.state = "working"
			slot.button:setHighlighted(false)
			Motion.sound("oven.on")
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

	-- One oven's pizza as it is at `now`: its place on the rack, its look, the plate's reading
	-- and needle, and the glow.
	local function bake(slot: any, pizza: any, snap: any, now: number)
		local customer = ctx.customer(snap, pizza.ticketId)
		local seconds = now - pizza.bakeStart
		local status = ctx.ovenStatus(customer.order.bake, seconds)
		-- A pizza just sent over slides onto the rack from the Make side and the door shuts
		-- with a knock (only while the station is looking, and only in its first moments).
		if slot.arrived ~= pizza.id then
			slot.arrived = pizza.id
			if seconds < ARRIVE_WITHIN and Motion.reduced() then
				-- Nothing slides, but the oven still says it has the pizza.
				Motion.sound("oven.in")
			elseif seconds < ARRIVE_WITHIN then
				local rack = slot.view.frame
				Motion.run(rack, ARRIVE, function(p: number)
					rack.Position = UDim2.fromScale(0.5 - 1.2 * (1 - MotionPlan.easeOut(p)), StationLayout.OVEN.centreY)
				end, function()
					rack.Position = UDim2.fromScale(0.5, StationLayout.OVEN.centreY)
					Motion.sound("oven.in")
					Motion.pop(Motion.scale(slot.oven), 1, 1.02, 0.2)
				end)
			end
		end
		-- Phone plates are about 60 px wide: the word only; the HUD pill above adds the time.
		slot.say(status.state, if ctx.compact then status.word else status.text)
		-- Exactly right: the dial's mark breathes, so "take it out now" shows on the timer too.
		slot.goalScale.Scale = if status.state == "ready" and not Motion.reduced() then 1 + 0.07 * (0.5 + 0.5 * math.sin(os.clock() * math.pi * 2 / 0.9)) else 1
		slot.pivot.Rotation = needleAngle(seconds)
		slot.view:set(pizza, Widgets.doneness(seconds), status.burnt)
		slot.drawn = pizza.id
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

	function station.refresh(snap: any)
		for i, slot in slots do
			local pizzaId = snap.ovens[i]
			-- The one shared reading (HudPlan.ovenSlot, as the HUD pill): broken, fixed, waiting
			-- for its switch, or working. Repaired on an earlier visit, or a pizza already in it,
			-- reads as simply on.
			local standing = HudPlan.ovenSlot(snap, i, ctx.freshOven, Config.Oven.startWorking)
			if standing.consumesFresh then
				ctx.freshOven = false -- A pizza went in before the switch was pressed: it is on.
			end
			setState(slot, standing.state)
			slot.pizza = nil
			if pizzaId then
				for _, p in snap.pizzas do
					if p.id == pizzaId then
						slot.pizza = p
					end
				end
			end
			local pizza = slot.pizza
			-- The picture in the window is the pizza in the oven from the step that shows it:
			-- the rack keeps its last drawing, and left to the next frame's tick, the pizza
			-- before this one (a burnt one, say) showed in the window for a moment before the
			-- new one slid in (Lawson's playthrough of 23 Dec; measured: two frames). Looking
			-- at the ovens, it is brought fully up to date, its slide in included; from another
			-- screen only the picture is, once per pizza.
			if pizza and pizza.bakeStart then
				local now = workspace:GetServerTimeNow()
				if ctx.station == "Bake" then
					bake(slot, pizza, snap, now)
				elseif slot.drawn ~= pizza.id then
					local customer = ctx.customer(snap, pizza.ticketId)
					local seconds = now - pizza.bakeStart
					slot.view:set(pizza, Widgets.doneness(seconds), ctx.ovenStatus(customer.order.bake, seconds).burnt)
					slot.drawn = pizza.id
				end
			end
			slot.view.frame.Visible = pizza ~= nil
			-- The number of the ticket whose pizza is in this slot, from the snapshot alone, so it
			-- follows the pizza and not the selected ticket.
			slot.ticket.Visible = pizza ~= nil
			slot.ticket.Text = if pizza then HudPlan.ticketText(pizza.ticketId) else ""
			local customer = if pizza then ctx.customer(snap, pizza.ticketId) else nil
			slot.goal.Visible = customer ~= nil
			if customer then
				slot.goal.Rotation = needleAngle(T[customer.order.bake])
			end
			slot.button:setLabel(standing.button)
			if slot.state == "working" then
				slot.button:setEnabled(pizza ~= nil and not ctx.pending[pizza.id])
			else
				slot.button:setEnabled(standing.enabled)
			end
			if not pizza then
				slot.arrived = nil
				slot.drawn = nil
				slot.say("idle", standing.word)
				slot.goalScale.Scale = 1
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
			if slot.pizza then
				bake(slot, slot.pizza, ctx.snapshot, now)
			end
		end
	end

	-- An oven has called out (Main, HudPlan.ovenCall: the bell and the top bar's pill are
	-- Main's): its plate pops, Take out hops when it is ready, and a burnt one flinches.
	function station.called(i: number, call: string)
		local slot = slots[i]
		if not slot or Motion.reduced() then
			return
		end
		-- The word of the state it calls (built now if this is its first frame), or the one showing.
		if WORD[call] and slot.pizza then
			slot.say(call, WORD[call])
		end
		local word = slot.words[call] or slot.words[slot.said] or slot.reading
		Motion.pop(Motion.scale(word), 1, if call == "ready" then 1.3 else 1.18, 0.32)
		if call == "ready" then
			-- Ready lands like a small stamp: a ring of light and a few sparkles off the plate.
			local h = slot.reading.TextSize
			Shine.ring(nil, slot.oven, { at = slot.reading.Position, from = h * 1.5, to = h * 6, life = 0.4, colour = Shine.MINT, z = 5 })
			Shine.burst(nil, slot.oven, { at = slot.reading.Position, count = 8, from = h * 1.2, to = h * 3.4, size = math.max(8, h * 0.55), colours = { Shine.MINT, Shine.WARM, Shine.GOLD }, z = 6, seed = 3, life = 0.5 })
			Motion.pop(slot.button.press, 1, 1.1, 0.3)
		elseif call == "burnt" then
			Motion.pop(Motion.scale(slot.oven), 1, 0.97, 0.26)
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
					return { target = slot.button.frame, text = if status.burnIn then "About to burn! Take it out now" elseif status.over then "Past the ticket's bake: take it out now" else "Ready! Tap Take out", from = "left" }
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
