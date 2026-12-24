--!strict
-- Cutting station: drag across the pizza to cut. Cuts are freehand: the groove follows the
-- dragged path, and the server keeps that path and grades how straight and complete it is.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Scoring = require(Shared.Scoring)
local CutStroke = require(Shared.CutStroke)
local PrepGeometry = require(Shared.PrepGeometry)
local Art = require(Shared.Art)
local Assets = require(Shared.Assets)
local Parent = script.Parent.Parent
local Motion = require(Parent.Motion)
local MotionPlan = require(Parent.MotionPlan)
local ServeGate = require(Parent.ServeGate)
local Shine = require(Parent.Shine)
local Theme = require(Parent.Theme)
local Ui = require(Parent.Ui)
local Widgets = require(Parent.Widgets)

local Cut = {}

-- Full-screen art behind the station (Assets.Meta.backgrounds): Astra's clean ivory cutting
-- worktop (r13). The old bg_cut had a plant and shakers baked in that the board covered.
-- Astra Reply 23: Cut takes its own counter once uploaded (bg_cut_station, batch 7: a top-down
-- seafoam satin counter, light from the upper left, a thin cream trim along the top edge);
-- until then the ivory sheet. Centred: a 16:9 screen crops the top and bottom 5.5%, which takes
-- the trim (the top 1.2%) off, and on a squarer screen it sits under the HUD bar. Board, wheel
-- and controls stay separate art over it.
Cut.background = if Art.has("bg_cut_station") then "bg_cut_station" else "bg_cut_clean_ivory"
-- Studio play tests only, through attributes on the local player (set from the Client command
-- bar): RestaurantariaCutTrace = "" records each stroke (begin, send, reply, cancel, refusals)
-- into that attribute; RestaurantariaCutButton2 = true lets a driver whose injected primary
-- button arrives as MouseButton2 (swapped buttons) make real-mouse strokes.
local IS_STUDIO = game:GetService("RunService"):IsStudio()
local LocalPlayer = game:GetService("Players").LocalPlayer

function Cut.new(ctx: any, container: Frame)
	local frame = Ui.new("Frame", { Name = "Cut", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = container })
	-- Composition follows 03-cut: the cutting board fills the work surface with the pizza
	-- left of centre and the cutter resting to its right; the hint sits top left, Undo
	-- bottom left, and Serve is the rail's action. The ticket is the rail's own, so the
	-- station does not repeat it.
	local pad = if ctx.compact then 8 else 16
	local area = ctx.stationSize :: Vector2
	local hintH = if ctx.compact then 40 else 64
	-- 56 px keeps the drawn button (its art, without the shadow margin) at 48 px or more.
	local undoH = if ctx.compact then 56 else math.clamp(math.round(area.Y * 0.08), 56, 64)
	local undoW = if ctx.compact then 112 else math.clamp(math.round(area.X * 0.16), 150, 220)
	local boardAspect = Assets.Meta.cutBoard.aspect
	local boardH = math.min(area.Y - pad * 2, (area.X - pad * 2) / boardAspect)
	local boardW = boardH * boardAspect
	local pizzaSize = boardH * 0.9
	-- The count and Undo stand in a column at the left. Where the station has the width, the
	-- board moves right to clear them (a phone: it lay under both); otherwise it stays centred.
	local boardX = math.min(math.max(area.X / 2, pad * 2 + undoW + boardW / 2), math.max(area.X / 2, area.X - pad - boardW / 2))
	-- Pizza centre in station pixels: left of the board's centre to leave the cutter room.
	local pizzaX, pizzaY = boardX - boardW * 0.06, area.Y / 2

	local board = Ui.new("ImageLabel", {
		Name = "Board",
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Crop,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(boardX, area.Y / 2),
		Size = UDim2.fromOffset(boardW, boardH),
		Parent = frame,
	})
	Art.apply(board, "board_cut")
	local view = Widgets.pizza()
	view.frame.Size = UDim2.fromOffset(pizzaSize, pizzaSize)
	view.frame.AnchorPoint = Vector2.new(0.5, 0.5)
	view.frame.Position = UDim2.fromOffset(pizzaX, pizzaY)
	view.frame.ZIndex = 2
	view.frame.Parent = frame
	local preview = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 4, Parent = view.frame })
	local current: any = nil

	-- Live cut count on Astra's hint chip (A21), so it reads over the busy backdrop. Same width
	-- as Undo, clear of the pizza. It holds two lines, and on a phone each fits only about ten
	-- characters, so every hint here is two short lines.
	local guideSize = if ctx.compact then 18 else 22
	local guidePad = if ctx.compact then 8 else 12
	local guideH = guideSize * 2 + guidePad * 2 + 4
	local chip = Assets.Meta.hintChip
	local guideCard = Ui.new("ImageLabel", {
		Name = "Guide",
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = chip.slice,
		SliceScale = math.min(undoW / chip.width, guideH / chip.height),
		Position = UDim2.fromOffset(pad, pad),
		Size = UDim2.fromOffset(undoW, guideH),
		Visible = false,
		ZIndex = 6,
		Parent = frame,
	})
	Art.apply(guideCard, "ui_hint_chip")
	local guide = Ui.text({
		Text = "",
		FontFace = Theme.Font.display,
		TextSize = guideSize,
		TextColor3 = Theme.Colour.ink,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		Position = UDim2.fromOffset(guidePad, guidePad),
		Size = UDim2.new(1, -guidePad * 2, 1, -guidePad * 2),
		ZIndex = 7,
		Parent = guideCard,
	})
	local undo = Widgets.button("Undo cut", function()
		if current then
			ctx.send("undoCut", { pizzaId = current.id })
		end
	end, "secondary")
	undo:setIcon("icon_undo")
	undo.frame.AnchorPoint = Vector2.new(0, 1)
	undo.frame.Position = UDim2.new(0, pad, 1, -pad)
	undo.frame.Size = UDim2.fromOffset(undoW, undoH)
	undo.frame.ZIndex = 6
	undo.frame.Parent = frame

	-- Serve serves the pizza the board shows (ServeGate, Astra r19 D1); onServe is set below.
	local gate = ServeGate.new()
	local onServe = function() end
	local serve = Widgets.button("Serve", function()
		onServe()
	end)
	serve:setIcon("icon_serve_white")
	serve.frame.Size = UDim2.fromScale(1, 1)
	serve.frame.Parent = ctx.actionHost("Cut")
	serve.hit.MouseButton1Down:Connect(function()
		ServeGate.press(gate, os.clock())
	end)

	-- The question an unfinished pizza asks before it is served (ServeGate.Ask, CUT-01): a
	-- cream card over the board with the count, Keep cutting first and Serve anyway second.
	-- It stands over the work surface, away from Serve on the rail, so a second or third tap
	-- aimed at Serve lands on neither answer. Both answers are 56 px tall or more.
	local ask: ServeGate.Ask? = nil
	local onServeAnyway = function() end
	local askPad = if ctx.compact then 12 else 18
	local askTitleSize = if ctx.compact then 18 else 24
	local askSubSize = if ctx.compact then 14 else 18
	local askButtonH = if ctx.compact then 56 else 68
	local askGap = if ctx.compact then 8 else 12
	local askW = math.min(area.X - pad * 2, if ctx.compact then 340 else 500)
	local askH = askPad * 2 + askTitleSize + 4 + askSubSize + askGap + askButtonH
	local askCard = Ui.new("ImageLabel", {
		Name = "ServeAsk",
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = Assets.Meta.card.slice,
		SliceScale = math.min(0.5, askH / (2 * Assets.Meta.card.corner)),
		AnchorPoint = Vector2.new(0.5, 0.5),
		-- Right of the count and Undo column where the station has the width for both (a phone:
		-- centred, it lay over Undo's corner); otherwise centred.
		Position = UDim2.fromOffset(math.clamp(math.max(area.X / 2, pad * 2 + undoW + askW / 2), askW / 2, math.max(askW / 2, area.X - pad - askW / 2)), area.Y / 2),
		Size = UDim2.fromOffset(askW, askH),
		Active = true,
		Visible = false,
		ZIndex = 8,
		Parent = frame,
	})
	Art.apply(askCard, "ui_card_result")
	-- On a tall screen it grows with the board (at 1080 px it was a small card on a large pizza).
	if not ctx.compact then
		Ui.new("UIScale", { Scale = math.clamp(area.Y / 620, 1, 1.5), Parent = askCard })
	end
	local askTitle = Ui.text({
		Name = "Count",
		Text = "",
		FontFace = Theme.Font.display,
		TextSize = askTitleSize,
		TextColor3 = Theme.Colour.ink,
		TextWrapped = false,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(askPad, askPad),
		Size = UDim2.new(1, -askPad * 2, 0, askTitleSize + 2),
		ZIndex = 9,
		Parent = askCard,
	})
	local askSub = Ui.text({
		Name = "Order",
		Text = "",
		FontFace = Theme.Font.bodySemi,
		TextSize = askSubSize,
		TextColor3 = Theme.Colour.ink,
		TextWrapped = false,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(askPad, askPad + askTitleSize + 4),
		Size = UDim2.new(1, -askPad * 2, 0, askSubSize + 2),
		ZIndex = 9,
		Parent = askCard,
	})
	local function closeAsk()
		ask = nil
		askCard.Visible = false
	end
	local keepCutting = Widgets.button("Keep cutting", function()
		closeAsk()
	end)
	keepCutting.frame.AnchorPoint = Vector2.new(0, 1)
	keepCutting.frame.Position = UDim2.new(0, askPad, 1, -askPad)
	keepCutting.frame.Size = UDim2.new(0.5, -askPad - askGap / 2, 0, askButtonH)
	keepCutting.frame.ZIndex = 9
	keepCutting.frame.Parent = askCard
	local serveAnyway = Widgets.button("Serve anyway", function()
		onServeAnyway()
	end, "secondary")
	serveAnyway.frame.AnchorPoint = Vector2.new(1, 1)
	serveAnyway.frame.Position = UDim2.new(1, -askPad, 1, -askPad)
	serveAnyway.frame.Size = UDim2.new(0.5, -askPad - askGap / 2, 0, askButtonH)
	serveAnyway.frame.ZIndex = 9
	serveAnyway.frame.Parent = askCard

	-- The cutter: the generated wheel on its handle, resting on the board right of the
	-- pizza. While cutting it follows the pointer, its handle trailing the stroke and the
	-- wheel spinning with the distance rolled, then it glides back to rest. When the stroke
	-- records nothing more (lift, below) it lifts off the pizza until the release.
	local wheelD = pizzaSize * 0.3
	local handleH = pizzaSize * 0.62
	local handle = Assets.Meta.cutterHandle
	-- The holder is the wheel's square, so turning it (GUI rotation is about the centre)
	-- turns the handle around the axle; the handle hangs outside it.
	local cutter = Ui.new("Frame", {
		Name = "Cutter",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(wheelD, wheelD),
		ZIndex = 6,
		Parent = frame,
	})
	local handleImg = Ui.new("ImageLabel", {
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Crop,
		AnchorPoint = Vector2.new(0.5, handle.axle),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(handleH * handle.aspect, handleH),
		ZIndex = 1,
		Parent = cutter,
	})
	Art.apply(handleImg, "prop_cutter_handle")
	local wheel = Ui.new("ImageLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 2,
		Parent = cutter,
	})
	Art.apply(wheel, "prop_cutter_wheel")
	local rest = UDim2.fromOffset(math.min(pizzaX + pizzaSize * 0.5 + wheelD * 0.45, boardX + boardW * 0.5 - wheelD * 0.6), pizzaY - pizzaSize * 0.14)
	local REST_ANGLE = -32
	cutter.Position = rest
	cutter.Rotation = REST_ANGLE
	-- While a stroke is held the handle turns see-through, so it never hides the groove it trails
	-- (open item fc-02); the wheel stays solid.
	local HANDLE_HELD = 0.55
	local GLIDE = TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	local PICK = TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local lastPoint: Vector2? = nil
	-- A stroke that records nothing more (CutStroke.stopped: the sample limit, or a jump back
	-- across the dough) lifts the cutter off the pizza (Astra r17, D2): it grows a little, its
	-- wheel turns see-through and stops rolling, and the hint asks to let go, so the groove
	-- visibly ends where the cut ends. Letting go places exactly that cut; another cut needs a
	-- new press. Scale, wheel transparency and time are proposals.
	local LIFT_SCALE = 1.1
	local LIFT_WHEEL = 0.4
	local LIFT_TIME = 0.14
	local cutterScale = Motion.scale(cutter)
	local liftKey = {}
	local lifted = false

	-- One instruction owner for the gesture (Astra r19 R19-02, r20 R20-07): the chip on the
	-- board and the hint strip (with the first shift's glove) read the same state, so they never
	-- disagree. A lifted stroke asks to let go on both; a refused stroke shows its correction on
	-- both for at least REFUSAL_HOLD s (a snapshot refresh does not replace it) or until the next
	-- press; otherwise the chip shows the cut count and the strip the drag instruction (first
	-- shift) or nothing. The chip holds two short lines, the strip one.
	local GESTURE = { lifted = "Let go\nto finish", refused = "Cut all the\nway across", full = "No cuts\nleft" }
	local REFUSAL_HOLD = 1.6
	local refusedUntil = 0
	local refusedWhy = "refused"
	local countText = ""
	local function gesture(now: number): string?
		if lifted then
			return GESTURE.lifted
		elseif now < refusedUntil then
			return GESTURE[refusedWhy]
		end
		return nil
	end
	-- With every cut the order needs, the chip says so in the kit's green lettering (the UI
	-- plan's "ALL CUT! on the last one"), live text built the first time it is needed. A
	-- refusal's words still take the chip for as long as they hold.
	local allCut = false
	local allCutMark: Frame? = nil
	local function allCutStamp(): Frame
		local made = allCutMark
		if not made then
			local scratch = Widgets.scratch(guideCard)
			-- As large as the chip holds: half its height, narrowed to its width.
			local size = math.floor(guideH / 2)
			local letters = Widgets.lettering(scratch, "ALL CUT!", size, Theme.Lettering.stamp, "AllCut")
			if letters.w > undoW - 6 then
				letters.root:Destroy()
				letters = Widgets.lettering(scratch, "ALL CUT!", math.max(16, math.floor(size * (undoW - 6) / letters.w)), Theme.Lettering.stamp, "AllCut")
			end
			scratch:Destroy()
			letters.root.Position = UDim2.fromScale(0.5, 0.5)
			letters.root.Rotation = -4
			letters.root.ZIndex = 8
			letters.root.Parent = guideCard
			made = letters.root
			allCutMark = made
		end
		return made
	end
	local function paintGuide()
		local words = gesture(os.clock())
		guide.Text = words or countText
		local stamped = allCut and words == nil
		guide.Visible = not stamped
		if stamped or allCutMark then
			allCutStamp().Visible = stamped
		end
	end
	-- A stroke that did not become a cut says so at once (Lawson, 22 Dec 2026: the cut input
	-- "seemed glitchy"; a stroke past the last cut the pizza can take was refused by the server
	-- with nothing shown, so its groove simply vanished): its correction on the chip and the
	-- strip, a wobble of the chip and a soft knock. `why`: "refused" (not a cut across the
	-- pizza) or "full" (the pizza has every cut it can take).
	local guideScale = Motion.scale(guideCard)
	local wobbleKey = {}
	-- A stroke too short to be a cut (Lawson, 23 Dec 2026: "Cuts shorter than half the pizza
	-- should show an 'Incomplete, redo' pop-up with a little error sound"): his words on the
	-- pizza itself, in the kit's lettering on Astra's cream chip, for as long as the chip and the
	-- strip say how to put it right. A new press takes it away at once.
	local redo: any = { key = {}, holder = nil }
	function redo.hide()
		local holder = redo.holder
		if holder then
			redo.holder = nil
			Motion.stop(redo.key)
			holder:Destroy()
		end
	end
	-- A few words in the fault's lettering on Astra's cream chip, centred on a point of the
	-- station and kept whole inside it: "Incomplete, redo", and the name of a cut's red flash.
	function redo.chip(name: string, words: string, at: Vector2, h: number): CanvasGroup
		local scratch = Widgets.scratch(frame)
		local letters = Widgets.lettering(scratch, words, math.max(16, math.floor(h * 0.5)), Theme.Lettering.fault, "Words")
		scratch:Destroy()
		local meta = Assets.Meta.hintChip
		local w = letters.w + 2 * math.floor(h * 0.4)
		local holder = Ui.new("CanvasGroup", {
			Name = name,
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(
				math.clamp(at.X, w / 2 + 2, math.max(w / 2 + 2, area.X - w / 2 - 2)),
				math.clamp(at.Y, h / 2 + 2, math.max(h / 2 + 2, area.Y - h / 2 - 2))
			),
			Size = UDim2.fromOffset(w, h),
			ZIndex = 6,
			Parent = frame,
		})
		local chip = Ui.new("ImageLabel", {
			Name = "Back",
			BackgroundTransparency = 1,
			ScaleType = Enum.ScaleType.Slice,
			SliceCenter = meta.slice,
			SliceScale = h / meta.height,
			Size = UDim2.fromScale(1, 1),
			Parent = holder,
		})
		Art.apply(chip, "ui_hint_chip")
		letters.root.Position = UDim2.fromScale(0.5, 0.5)
		letters.root.ZIndex = 2
		letters.root.Parent = holder
		return holder
	end
	function redo.show(pizzaAt: Vector2, pizzaPx: number)
		redo.hide()
		local holder = redo.chip("Incomplete", "Incomplete, redo", pizzaAt, math.clamp(math.floor(pizzaPx * 0.12), 38, 64))
		redo.holder = holder
		if not Motion.reduced() then
			Motion.pop(Motion.scale(holder), 0.9, 1.08, 0.22)
		end
		Motion.after(redo.key, REFUSAL_HOLD - 0.18, function()
			if redo.holder ~= holder then
				return
			end
			Motion.run(redo.key, 0.18, function(p: number)
				holder.GroupTransparency = p
			end, function()
				if redo.holder == holder then
					redo.hide()
				end
			end)
		end)
	end
	local function refuse(why: string)
		refusedWhy = why
		refusedUntil = os.clock() + REFUSAL_HOLD
		paintGuide()
		if why == "refused" then
			-- The little error sound: two soft notes stepping down (SoundPlan "cut.refused"; a
			-- proposal nobody has heard; it plays under reduced motion too).
			Motion.sound("cut.refused")
			redo.show(Vector2.new(pizzaX, pizzaY), pizzaSize)
		else
			Motion.sound("cut.full")
		end
		if not Motion.reduced() then
			Motion.run(wobbleKey, 0.36, function(p)
				guideCard.Rotation = math.sin(p * math.pi * 4) * 5 * (1 - p)
			end, function()
				guideCard.Rotation = 0
			end)
		end
	end
	-- A cut that landed: the count pops with a tick a step up the scale each time (the scale is
	-- the cue's own, SoundPlan "cut.made"); the last cut the order needs rings, and Serve hops.
	-- Several cuts landed by one drag sound this far apart, one contact each.
	local CUT_CONTACT_GAP = 0.09
	local seenPizza: number? = nil
	local seenCuts = 0

	local function toStation(position: Vector3): Vector2
		-- Keep the whole wheel inside the station so its edge never clips at the panel.
		local p = Vector2.new(position.X, position.Y) - frame.AbsolutePosition
		local inset = wheelD * 0.5
		return Vector2.new(math.clamp(p.X, inset, area.X - inset), math.clamp(p.Y, inset, area.Y - inset))
	end
	local function follow(point: Vector2)
		local prev = lastPoint
		lastPoint = point
		cutter.Position = UDim2.fromOffset(point.X, point.Y)
		if prev then
			local d = point - prev
			if d.Magnitude > 0.5 then
				-- Handle trails the stroke; turn toward it smoothly so jitter doesn't shake it.
				local target = math.deg(math.atan2(d.X, -d.Y))
				local delta = (target - cutter.Rotation + 180) % 360 - 180
				cutter.Rotation += delta * 0.35
				if not lifted then
					wheel.Rotation += math.deg(d.Magnitude / (wheelD / 2))
				end
			end
		end
	end

	-- Drag to cut. Drags may start anywhere on the work surface, so a stroke that begins just off the
	-- crust still counts. One stroke at a time: it belongs to the input that started it (the
	-- mouse, or that one finger) and to the pizza it started on; other fingers are ignored and
	-- a ticket or station change, or a resize of the pizza, cancels it without cutting. The drag
	-- is recorded as one append-only list of samples (CutStroke, slice 3): the live groove and
	-- the cutter show those samples' outputs (assisted when the shift has the assist on), the
	-- release sends exactly those samples, and the server rebuilds the same outputs from them.
	type Stroke = {
		input: InputObject,
		mouse: boolean,
		button: Enum.UserInputType,
		pizzaId: number,
		dough: any, -- the pizza's footprint (Scoring.footprint), fixed for the stroke
		assist: boolean, -- the shift's cutting assist when the stroke began
		stream: CutStroke.Stream,
		view: { Vector2 }, -- the pizza's screen position and size when the stroke began
		inverse: any, -- the dough's inverse: a pizza-frame point in the dough's own measure (edge 1)
		touched: boolean, -- the cutter has been on the dough in this stroke
		again: boolean, -- a later stroke of the same drag (cross, below)
		entry: Vector2?, -- where it came onto the dough, in the dough's measure
		depth: number, -- the furthest it has been from there while on the dough
	}
	local stroke: Stroke? = nil
	local assistOn = false

	-- Pizza-local point of a screen position, not clamped, through the view frozen at the press.
	local function rawLocal(position: Vector3, frozen: { Vector2 }?): Vector2
		local at, size = view.frame.AbsolutePosition, view.frame.AbsoluteSize
		if frozen then
			at, size = frozen[1], frozen[2]
		end
		local rel = (Vector2.new(position.X, position.Y) - at) / size
		return Vector2.new(rel.X * 2 - 1, rel.Y * 2 - 1)
	end
	local function trace(line: string)
		local log = IS_STUDIO and LocalPlayer:GetAttribute("RestaurantariaCutTrace")
		if type(log) == "string" and #log < 60000 then
			LocalPlayer:SetAttribute("RestaurantariaCutTrace", log .. string.format("%.3f %s\n", os.clock(), line))
		end
	end
	local function pathLength(path: { any }): number
		local total = 0
		for i = 2, #path do
			total += math.sqrt((path[i].x - path[i - 1].x) ^ 2 + (path[i].y - path[i - 1].y) ^ 2)
		end
		return total
	end
	-- The groove grows behind the cutter: the samples' outputs, clipped to the dough as the grade
	-- clips them. It is faint until the server's own grading of these samples would accept the
	-- cut (CutStroke.grade on the same footprint), so it never promises a cut the release would
	-- drop. Runs already drawn never change as the stroke grows (CutStroke.runs).
	local function drawGroove(st: Stroke)
		st.stream.dirty = false
		local strong = CutStroke.grade(st.stream.points, st.dough, st.assist) ~= nil
		Ui.clear(preview)
		Widgets.drawCut(preview, { path = st.stream.out }, if strong then 0.3 else 0.7, st.dough)
	end
	-- Where the wheel touches: the pointer moved by the newest sample's correction, so the wheel
	-- runs on the line the groove shows.
	local function contact(st: Stroke, point: Vector2): Vector2
		local c = CutStroke.lastCorrection(st.stream)
		local size = st.view[2]
		return point + Vector2.new(c.x * size.X / 2, c.y * size.Y / 2)
	end
	-- Scale and wheel transparency from where they are to (scale, wheel) over `duration`.
	local function liftTo(scale: number, wheelTransparency: number, duration: number)
		if Motion.reduced() then
			Motion.stop(liftKey)
			cutterScale.Scale, wheel.ImageTransparency = scale, wheelTransparency
			return
		end
		local fromScale, fromWheel = cutterScale.Scale, wheel.ImageTransparency
		Motion.run(liftKey, duration, function(t: number)
			local e = MotionPlan.easeOut(t)
			cutterScale.Scale = fromScale + (scale - fromScale) * e
			wheel.ImageTransparency = fromWheel + (wheelTransparency - fromWheel) * e
		end)
	end
	local function lift(st: Stroke)
		if lifted then
			return
		end
		lifted = true
		paintGuide()
		liftTo(LIFT_SCALE, LIFT_WHEEL, LIFT_TIME)
		trace(string.format("stopped %s points=%d", if st.stream.full then "full" else "closed", #st.stream.points))
	end
	-- Back down as it glides home.
	local function land()
		if not lifted then
			return
		end
		lifted = false
		paintGuide()
		liftTo(1, 0, GLIDE.Time)
	end
	local function endStroke()
		stroke, lastPoint = nil, nil
		Ui.clear(preview)
		handleImg.ImageTransparency = 0
		land()
		TweenService:Create(cutter, GLIDE, { Position = rest, Rotation = REST_ANGLE }):Play()
	end
	local function cancelStroke(reason: string)
		if stroke then
			trace("cancel " .. reason .. " pizza=" .. stroke.pizzaId)
			endStroke()
		end
	end
	-- A held stroke whose release never arrived (focus lost, window switched) would block every
	-- new press until a ticket or station change; a new press finds it stale and drops it. A
	-- mouse button can't be pressed again without being released, so a new press of the
	-- stroke's own button means its release was lost. (Asking whether the button is held can't
	-- tell: during the new press it is. Roblox may hand the new press the same InputObject, so
	-- the input's identity can't tell either.) A finger's stroke is stale once its touch ended.
	local function stale(st: Stroke, input: InputObject, isMouse: boolean): boolean
		if st.mouse then
			return isMouse and input.UserInputType == st.button
		end
		return st.input.UserInputState == Enum.UserInputState.End or st.input.UserInputState == Enum.UserInputState.Cancel
	end

	-- A finished stroke becomes a cut or says why not: at the release, and each time the held
	-- cutter leaves the far side of the pizza (cross, below). Exactly the recorded samples go
	-- out; the server's own grading of them on the same footprint runs first, so a refusal is
	-- explained instead of sent. `sending` counts the cuts on their way, so a pizza with every
	-- cut it can take refuses another here, in words, before the server does.
	local sending: { [number]: number } = {}
	local function judge(st: Stroke, input: InputObject)
		if not current or current.id ~= st.pizzaId then
			trace("dropped: pizza changed")
			return
		end
		local path = st.stream.points
		local id = st.pizzaId
		if #current.cuts + (sending[id] or 0) >= Config.Cut.maxLines then
			trace(string.format("refused locally: no cuts left (%d + %d on their way) points=%d", #current.cuts, sending[id] or 0, #path))
			refuse("full")
			return
		end
		local cut, reason = CutStroke.grade(path, st.dough, st.assist)
		-- Lawson's rule of 23 Dec 2026 is about how far the cut goes across the pizza ("Cuts
		-- shorter than half the pizza"). A stroke that goes in and comes back out the way it came
		-- has the path length of a cut and the reach of none: "Incomplete, redo" as well, not a
		-- cut that covers a third of its line.
		if cut and (cut.completeness :: number) < Config.Cut.minDragShare then
			cut, reason = nil, string.format("covers %.2f of its line", cut.completeness :: number)
		end
		if not cut then
			trace(string.format("refused locally: %s length=%.3f points=%d", tostring(reason), pathLength(path), #path))
			refuse("refused")
			return
		end
		local first, last = path[1], path[#path]
		trace(string.format("send %s screen=%.0f,%.0f points=%d from=%.4f,%.4f to=%.4f,%.4f length=%.3f angle=%.1f straight=%.3f dev=%.4f complete=%.3f assist=%s%s pizza=%d",
			input.UserInputType.Name, input.Position.X, input.Position.Y, #path, first.x, first.y, last.x, last.y, pathLength(path),
			math.deg(math.atan2(cut.y2 - cut.y1, cut.x2 - cut.x1)), cut.straightness :: number, cut.deviation, cut.completeness :: number,
			tostring(st.assist) .. (if st.assist and not cut.assisted then " kept-raw" else ""),
			if st.stream.filter.reason then " off:" .. st.stream.filter.reason else "", id))
		-- The sent samples themselves, so a recorded stroke can be replayed in the offline checks.
		local pts = table.create(#path)
		for i, q in path do
			pts[i] = string.format("%.4f,%.4f", q.x, q.y)
		end
		trace("path " .. table.concat(pts, " "))
		if st.assist then
			-- And their outputs, which the live groove showed and the server stores (unless the
			-- guard kept the raw path: "kept-raw" above).
			for i, q in st.stream.out do
				pts[i] = string.format("%.4f,%.4f", q.x, q.y)
			end
			trace("out " .. table.concat(pts, " "))
		end
		-- The groove stays where it was cut until the cut itself lands (the reply's snapshot
		-- draws it), so a drag that goes on to the next cut leaves no gap behind it.
		local landing = Ui.new("Frame", { Name = "Landing", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 4, Parent = view.frame })
		Widgets.drawCut(landing, { path = table.clone(st.stream.out) }, 0.3, st.dough)
		sending[id] = (sending[id] or 0) + 1
		ctx.send("cut", { pizzaId = id, path = path }, function(ok, why)
			sending[id] = math.max(0, (sending[id] or 1) - 1)
			landing:Destroy()
			trace(string.format("reply ok=%s %s", tostring(ok), tostring(why)))
			-- The server's own refusal is shown too (a cut sent while the one before was on
			-- its way can be one too many).
			if not ok then
				refuse(if type(why) == "string" and string.find(why, "already cut", 1, true) then "full" else "refused")
			end
		end)
	end

	-- One drag, many cuts (Lawson, 23 Dec 2026: "Please make completed cuts register without
	-- needing to let go between them"; two crossings in one drag had counted as one cut, and the
	-- stroke then ran out of samples and lifted the cutter in the middle of the pizza). Each
	-- time the held cutter leaves the dough after crossing it, the path so far is judged as a
	-- release there would be, and the drag goes on as a new stroke that begins where the cutter
	-- next comes onto the pizza. The server sees what it always saw: one cut, one path.
	-- EXIT: how far past the dough's edge the cutter must be before the crossing is over, in
	-- the dough's own measure (edge 1): about 14 px on a 1080p pizza, 3 px on a small phone's.
	-- SKIM: a dip onto the pizza that never gets this far from where it came on (a quarter of
	-- the way across), made while turning round, is not an attempt: dropped without a word.
	-- Both are proposals.
	local cross: any = { EXIT = 0.04, SKIM = 0.5 }
	function cross.reach(st: Stroke, p: Vector2): (number, number, number)
		local m = st.inverse
		local u, v = m.a * p.X + m.b * p.Y, m.c * p.X + m.d * p.Y
		return math.sqrt(u * u + v * v), u, v
	end
	-- Follows the pointer (a pizza-frame point) through the drag; returns the stroke that goes on.
	function cross.move(st: Stroke, input: InputObject, p: Vector2): Stroke
		local r, u, v = cross.reach(st, p)
		if not st.touched and r >= 1 and (st.again or CutStroke.stopped(st.stream)) then
			-- Off the pizza between cuts (or a first approach long enough to use the stroke up):
			-- the stroke starts over from here, so it begins where the cutter comes onto the pizza.
			st.stream = CutStroke.stream(st.dough, st.assist, { x = p.X, y = p.Y })
			return st
		end
		CutStroke.record(st.stream, { x = p.X, y = p.Y })
		if r < 1 then
			local here = Vector2.new(u, v)
			if not st.touched then
				st.touched, st.entry = true, here
				if st.again then
					-- As a new press does: the last stroke's correction gives way to this one.
					refusedUntil = 0
					redo.hide()
					paintGuide()
				end
			end
			st.depth = math.max(st.depth, (here - (st.entry :: Vector2)).Magnitude)
			return st
		end
		if not st.touched or r < 1 + cross.EXIT then
			return st
		end
		-- Off the far side: this crossing is over, and the path ends here as at a release.
		CutStroke.record(st.stream, { x = p.X, y = p.Y }, true)
		Ui.clear(preview)
		land()
		if st.depth >= cross.SKIM then
			trace(string.format("crossed depth=%.2f points=%d", st.depth, #st.stream.points))
			judge(st, input)
		else
			trace(string.format("skim dropped depth=%.2f points=%d", st.depth, #st.stream.points))
		end
		local nextStroke: Stroke = table.clone(st) :: any
		nextStroke.assist = assistOn
		nextStroke.stream = CutStroke.stream(st.dough, assistOn, { x = p.X, y = p.Y })
		nextStroke.touched, nextStroke.again, nextStroke.entry, nextStroke.depth = false, true, nil, 0
		stroke = nextStroke
		return nextStroke
	end

	-- A press anywhere on the work surface starts a stroke (slice 3): on a phone the board leaves
	-- only a few pixels around the crust, so a stroke may begin on the worktop beside the board
	-- and still reach across the pizza. Undo keeps its own presses.
	local function over(target: GuiObject, position: Vector3): boolean
		local at, size = target.AbsolutePosition, target.AbsoluteSize
		return position.X >= at.X and position.X <= at.X + size.X and position.Y >= at.Y and position.Y <= at.Y + size.Y
	end
	local function begin(input: InputObject)
		local isMouse = input.UserInputType == Enum.UserInputType.MouseButton1
			or (IS_STUDIO and LocalPlayer:GetAttribute("RestaurantariaCutButton2") == true and input.UserInputType == Enum.UserInputType.MouseButton2)
		if not isMouse and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		if over(undo.frame, input.Position) then
			return
		end
		-- The question keeps its own presses; a press anywhere else on the work surface is the
		-- answer "keep cutting", and the stroke it starts is a cut like any other.
		if ask then
			if over(askCard, input.Position) then
				return
			end
			closeAsk()
		end
		if stroke and stale(stroke, input, isMouse) then
			cancelStroke("stale (release lost)")
		end
		if stroke or not current or ctx.pending[current.id] then
			trace("ignored begin " .. input.UserInputType.Name .. (if stroke then " (stroke held)" else ""))
			return
		end
		local frozen = { view.frame.AbsolutePosition, view.frame.AbsoluteSize }
		local p = rawLocal(input.Position, frozen)
		local dough = Scoring.footprint(current.make)
		local st: Stroke = {
			input = input,
			mouse = isMouse,
			button = input.UserInputType,
			pizzaId = current.id,
			dough = dough,
			assist = assistOn,
			stream = CutStroke.stream(dough, assistOn, { x = p.X, y = p.Y }),
			view = frozen,
			inverse = PrepGeometry.inverse(dough),
			touched = false,
			again = false,
			entry = nil,
			depth = 0,
		}
		local r, u, v = cross.reach(st, p)
		if r < 1 then
			st.touched, st.entry = true, Vector2.new(u, v)
		end
		stroke = st
		-- A new attempt ends the refusal's correction.
		refusedUntil = 0
		redo.hide()
		paintGuide()
		local s = st.stream.points[1]
		local point = toStation(input.Position)
		lastPoint = point
		handleImg.ImageTransparency = HANDLE_HELD
		TweenService:Create(cutter, PICK, { Position = UDim2.fromOffset(point.X, point.Y) }):Play()
		trace(string.format("begin %s screen=%.0f,%.0f local=%.4f,%.4f pizza=%d ticket=%d assist=%s", input.UserInputType.Name, input.Position.X, input.Position.Y, s.x, s.y, current.id, current.ticketId, tostring(assistOn)))
	end
	frame.InputBegan:Connect(begin)
	-- A stroke may also begin off the work surface (Lawson, 23 Dec 2026: "some cuts weren't being
	-- counted"; reproduced: a stroke that began on the top bar, the hint strip, the tab band or
	-- the rail's edge was dropped with no answer, and "Cut all the way across" sends the hand
	-- out there, above and below the pizza most of all). Any press that no button took, while
	-- this station shows and no card covers it, is a stroke like one begun on the board.
	ctx.connect(UserInputService.InputBegan, function(input: InputObject, processed: boolean)
		if processed or ctx.station ~= "Cut" or over(frame, input.Position) or ctx.covered() then
			return
		end
		begin(input)
	end)
	ctx.connect(UserInputService.InputChanged, function(input: InputObject)
		local st = stroke
		if not st then
			return
		end
		if (st.mouse and input.UserInputType == Enum.UserInputType.MouseMovement) or (not st.mouse and input == st.input) then
			st = cross.move(st, input, rawLocal(input.Position, st.view))
			if CutStroke.stopped(st.stream) then
				lift(st)
			end
			follow(contact(st, toStation(input.Position)))
		end
	end)
	ctx.connect(UserInputService.InputEnded, function(input: InputObject)
		local st = stroke
		if not st then
			return
		end
		if (st.mouse and input.UserInputType ~= st.button) or (not st.mouse and input ~= st.input) then
			return
		end
		local p = rawLocal(input.Position, st.view)
		CutStroke.record(st.stream, { x = p.X, y = p.Y }, true)
		endStroke()
		-- Let go between cuts, or after no more than a dip back onto the pizza: nothing to judge.
		if st.again and (not st.touched or st.depth < cross.SKIM) then
			trace(string.format("released between cuts touched=%s depth=%.2f", tostring(st.touched), st.depth))
			return
		end
		judge(st, input)
	end)

	local sendServe: (number, number) -> ()
	onServe = function()
		local now = os.clock()
		local snap = ctx.snapshot
		local focus = if snap then ctx.focusPizza(snap, "cutting") else nil
		local id, ticketId, why = ServeGate.intent(gate, now, gate.shown ~= nil and ctx.pending[gate.shown] == true)
		-- Selected ticket, focused pizza, the board's pizza and its ticket, then what is sent.
		trace(string.format("serve press selected=%s focus=%s shown=%s ticket=%s -> %s", tostring(ctx.selectedTicket), tostring(focus and focus.id),
			tostring(gate.shown), tostring(gate.ticket), if id then string.format("send pizza=%d ticket=%d", id, ticketId :: number) else "none: " .. tostring(why)))
		if not id then
			-- Ignored, not an intent: the next press is not held back by the repeat guard.
			serve:forgive()
			return
		end
		local ticket = ticketId :: number
		-- Fewer cuts than the order wants: ask first, and serve only from the question's own
		-- answer. While it is open Serve does nothing more.
		local customer = if snap then ctx.customer(snap, ticket) else nil
		local cuts = if current and current.id == id then #current.cuts else 0
		local needed = if customer then customer.order.slices // 2 else 0
		if ServeGate.unfinished(cuts, needed) then
			if not ServeGate.stands(ask, id, cuts) then
				ask = { pizza = id, ticket = ticket, cuts = cuts, needed = needed }
				askTitle.Text = string.format("Cuts %d of %d", cuts, needed)
				askSub.Text = string.format("This order wants %d slices", (customer :: any).order.slices)
				askCard.Visible = true
				trace(string.format("serve asks pizza=%d cuts=%d/%d", id, cuts, needed))
			end
			serve:forgive()
			return
		end
		sendServe(id, ticket)
	end

	-- Serve anyway: the player's own choice to send it as it is. Only while the question still
	-- stands for the pizza on the board, and never while a serve of it is on its way.
	onServeAnyway = function()
		local a = ask
		closeAsk()
		if not a or not current or not ServeGate.stands(a, current.id, #current.cuts) or gate.shown ~= a.pizza or ctx.pending[a.pizza] then
			trace("serve anyway dropped: the board changed")
			return
		end
		trace(string.format("serve anyway pizza=%d ticket=%d cuts=%d/%d", a.pizza, a.ticket, a.cuts, a.needed))
		sendServe(a.pizza, a.ticket)
	end

	sendServe = function(id: number, ticket: number)
		ctx.pending[id] = true
		ctx.refresh()
		ctx.send("serve", { pizzaId = id, ticketId = ticket }, function(ok, reason)
			ctx.pending[id] = nil
			local result = nil
			local latest = ctx.snapshot
			if ok and latest then
				local c = ctx.customer(latest, ticket)
				result = c and c.status
			end
			trace(string.format("serve reply ok=%s %s pizza=%d ticket=%d ticketNow=%s", tostring(ok), tostring(reason), id, ticket, tostring(result)))
			if ok then
				ctx.showResult(ticket)
			end
			ctx.refresh()
		end)
	end

	-- Crumbs where the blade left the crust (Astra's handoff of 23 Dec 2026: one row of eight
	-- cells, played once, its first puff centred on the exit). Only for a cut that landed:
	-- never a refused stroke or an Undo, and not under reduced motion.
	local crumb: any = { key = {}, img = nil }
	if Art.has("fx_cut_crumb_puff_sheet") then
		-- Built with the station and kept drawn, so the first puff is not a blank: at rest it
		-- shows REST, a corner of the sheet with nothing on it (a picture that is hidden or
		-- fully clear is not loaded until it shows, and was still loading at the first cut).
		local m = Assets.Meta.fxCrumbs
		crumb.REST = Vector2.new(2, 2)
		local made = Ui.new("ImageLabel", {
			Name = "Crumbs",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(m.centre.X / (m.width / m.cols), m.centre.Y / m.height),
			ImageRectSize = crumb.REST,
			Size = UDim2.fromOffset(48, 48),
			ZIndex = 5,
			Parent = frame,
		})
		Art.apply(made, "fx_cut_crumb_puff_sheet")
		crumb.img = made
	end
	function crumb.puff(cut: any)
		local img = crumb.img
		if Motion.reduced() or not img or type(cut) ~= "table" or type(cut.x2) ~= "number" or type(cut.y2) ~= "number" then
			return
		end
		local m = Assets.Meta.fxCrumbs
		local cell = m.width / m.cols
		-- Astra's 48 to 64 px on a phone's pizza, the same share of a large one (the sheet's
		-- cells are 128 px, so no more than a quarter over their own size).
		local size = math.clamp(math.floor(pizzaSize * 0.3), 48, 160)
		img.Size = UDim2.fromOffset(size, size)
		img.Position = UDim2.fromOffset(pizzaX + cut.x2 * pizzaSize / 2, pizzaY + cut.y2 * pizzaSize / 2)
		img.ImageRectOffset = Vector2.zero
		img.ImageRectSize = Vector2.new(cell, m.height)
		Motion.run(crumb.key, m.frames * m.frame, function(p: number)
			img.ImageRectOffset = Vector2.new(math.min(m.frames - 1, math.floor(p * m.frames)) * cell, 0)
		end, function()
			img.ImageRectOffset = Vector2.zero
			img.ImageRectSize = crumb.REST
		end)
	end

	-- A cut that counts but did not go all the way through (Lawson, 23 Dec 2026: it "should
	-- count as a cut, but one of the cuts can flash red so the player sees the pizza wasn't
	-- fully cut through"): its own groove flashes red three times, in a red glow that runs its
	-- length (the groove art is too dark to turn red by itself; the glow is fx_oven_glow,
	-- tinted). The measure is the grade's: a cut flashes exactly when its length costs marks
	-- (below Config.Cut.completeFull).
	local short: any = { key = {}, tagKey = {}, tag = nil, sayUntil = 0, HOLD = 1.6 }
	short.layer = Ui.new("Frame", { Name = "ShortCut", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 5, Parent = view.frame })
	function short.clear()
		Motion.stop(short.tagKey)
		if short.tag then
			short.tag:Destroy()
			short.tag = nil
		end
		short.sayUntil = 0
	end
	-- The flash's name (Lawson, 23 Dec 2026: "The brief red flashes during Cut weren't clear to
	-- me"): "Not cut through" in the fault's lettering, on the stretch of its line the cutter
	-- did not reach, while the strip says how to put the next one right. It stays a little
	-- longer than the flash; the next one, an Undo or another pizza takes it away.
	function short.name(cut: any)
		short.clear()
		local ax, ay, bx, by = cut.x1, cut.y1, cut.x2, cut.y2
		if type(ax) ~= "number" or type(ay) ~= "number" or type(bx) ~= "number" or type(by) ~= "number" then
			return
		end
		local len = math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
		if len < 1e-3 then
			return
		end
		-- How much of its line, crust to crust, the path covered: from lo to hi along it.
		local ux, uy = (bx - ax) / len, (by - ay) / len
		local lo, hi = len, 0
		for _, q in if type(cut.path) == "table" then cut.path else {} do
			local t = math.clamp((q.x - ax) * ux + (q.y - ay) * uy, 0, len)
			lo, hi = math.min(lo, t), math.max(hi, t)
		end
		-- The middle of the longer stretch left uncut (of the whole line, with no path to read).
		local mid = if lo > hi then len / 2 elseif lo >= len - hi then lo / 2 else (hi + len) / 2
		local at = Vector2.new(pizzaX + (ax + ux * mid) * pizzaSize / 2, pizzaY + (ay + uy * mid) * pizzaSize / 2)
		local tag = redo.chip("NotCutThrough", "Not cut through", at, math.clamp(math.floor(pizzaSize * 0.085), 32, 48))
		short.tag = tag
		short.sayUntil = os.clock() + short.HOLD
		if not Motion.reduced() then
			Motion.pop(Motion.scale(tag), 0.9, 1.06, 0.2)
		end
		Motion.after(short.tagKey, short.HOLD - 0.18, function()
			if short.tag ~= tag then
				return
			end
			Motion.run(short.tagKey, 0.18, function(p: number)
				tag.GroupTransparency = p
			end, function()
				if short.tag == tag then
					short.clear()
				end
			end)
		end)
	end
	function short.flash(cut: any, dough: any)
		Ui.clear(short.layer)
		short.name(cut)
		-- From the groove's first end to its last, in the pizza frame's units (edge 1).
		local run = CutStroke.groovePieces(cut, dough, 0.03)
		local first, last = run[1], run[#run]
		if first and last then
			local dx, dy = last.bx - first.ax, last.by - first.ay
			local glow = Ui.new("ImageLabel", {
				Name = "Glow",
				BackgroundTransparency = 1,
				ImageTransparency = 1,
				ImageColor3 = Theme.Colour.fault,
				ScaleType = Enum.ScaleType.Stretch,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5 + (first.ax + last.bx) * 0.25, 0.5 + (first.ay + last.by) * 0.25),
				Size = UDim2.fromScale(math.sqrt(dx * dx + dy * dy) / 2 * 1.3, 0.2),
				Rotation = math.deg(math.atan2(dy, dx)),
				ZIndex = 1,
				Parent = short.layer,
			})
			Art.apply(glow, "fx_oven_glow")
		end
		Widgets.drawCut(short.layer, cut, 1, dough, Theme.Colour.fault)
		local pieces = short.layer:GetChildren()
		local function show(transparency: number)
			for _, piece in pieces do
				if piece:IsA("ImageLabel") then
					piece.ImageTransparency = transparency
				end
			end
		end
		if Motion.reduced() then
			-- No flashing: the red stands for the same time, then goes.
			show(0)
			Motion.after(short.key, 0.9, function()
				Ui.clear(short.layer)
			end)
			return
		end
		Motion.run(short.key, 0.9, function(p: number)
			show(1 - math.abs(math.sin(p * 3 * math.pi)))
		end, function()
			Ui.clear(short.layer)
		end)
	end

	local station = { frame = frame }

	function station.refresh(snap: any)
		assistOn = snap.cutAssist == true
		current = ctx.focusPizza(snap, "cutting")
		if stroke and (not current or current.id ~= stroke.pizzaId) then
			cancelStroke("ticket changed")
		end
		if ask and not ServeGate.stands(ask, if current then current.id else nil, if current then #current.cuts else 0) then
			closeAsk()
		end
		undo:setEnabled(current ~= nil and #current.cuts > 0)
		serve:setLabel(if current and ctx.pending[current.id] then "Serving..." else "Serve")
		local customer = if current then ctx.customer(snap, current.ticketId) else nil
		view.frame.Visible = current ~= nil and customer ~= nil
		if current and customer then
			local cuts = #current.cuts
			-- Cuts made against cuts needed: a freehand path need not make exactly 2 x cuts slices.
			countText = string.format("%d slices\nCuts %d / %d", customer.order.slices, cuts, customer.order.slices // 2)
			allCut = cuts == customer.order.slices // 2
			paintGuide()
			guideCard.Visible = true
			if seenPizza ~= current.id or cuts < seenCuts then
				-- Another pizza, or an Undo: the last flash's name no longer names anything.
				short.clear()
			end
			if seenPizza == current.id and cuts > seenCuts then
				-- One contact for every cut the server has credited: a drag that landed several
				-- plays each in turn, a moment apart, and the order's last cut ends on a sound of
				-- its own (SoundPlan "cut.made", "cut.done").
				local needed = customer.order.slices // 2
				for n = seenCuts + 1, cuts do
					local at = (n - seenCuts - 1) * CUT_CONTACT_GAP
					if n == needed then
						Motion.sound("cut.done", { at = at })
					else
						Motion.sound("cut.made", { step = n, at = at })
					end
				end
				-- Crumbs for a cut that went through the crust; the red flash for one that did not.
				local landed = current.cuts[cuts]
				if type(landed) == "table" and type(landed.completeness) == "number" and landed.completeness < Config.Cut.completeFull then
					short.flash(landed, Scoring.footprint(current.make))
				else
					crumb.puff(landed)
				end
				if not Motion.reduced() then
					Motion.pop(guideScale, 1, if done then 1.22 else 1.12, 0.24)
					if done then
						Motion.pop(serve.press, 1, 1.08, 0.3)
						-- The stamp comes down on the chip and throws a few sparks.
						Motion.pop(Motion.scale(allCutStamp()), 1.7, 0.94, 0.26)
						Shine.burst(nil, guideCard, {
							at = UDim2.fromScale(0.5, 0.5),
							count = 8,
							from = guideH * 0.3,
							to = guideH * 1.1,
							size = guideH * 0.3,
							colours = { Shine.MINT, Shine.WARM },
							z = 9,
							seed = 5,
						})
					end
				end
			end
			seenPizza, seenCuts = current.id, cuts
			view:set(current, Widgets.doneness(current.bakeSeconds or 0), ctx.ovenStatus(customer.order.bake, current.bakeSeconds or 0).burnt)
			serve:setHighlighted(cuts == customer.order.slices // 2)
			-- Bound to Serve only now that the board shows it.
			ServeGate.show(gate, current.id, current.ticketId, os.clock())
		else
			allCut = false
			guideCard.Visible = false
			ServeGate.show(gate, nil, nil, os.clock())
		end
		-- Serve keeps its look while settling or serving; ServeGate.intent ignores those presses.
		serve:setEnabled(ServeGate.enabled(gate))
	end

	local refusalShown = false
	function station.tick(_now: number)
		-- The refusal's correction ends on its own once held long enough.
		local refusing = os.clock() < refusedUntil
		if refusalShown and not refusing then
			paintGuide()
		end
		refusalShown = refusing
		local st = stroke
		if st then
			-- The view is frozen for the stroke: a resize or move of the pizza cancels it.
			if view.frame.AbsoluteSize ~= st.view[2] or view.frame.AbsolutePosition ~= st.view[1] then
				cancelStroke("view moved")
			elseif st.stream.dirty then
				drawGroove(st)
			end
		end
	end

	-- Leaving the station mid-stroke cancels the stroke.
	function station.setActive(active: boolean)
		if not active then
			cancelStroke("station changed")
			closeAsk()
		end
	end

	-- The strip's line on every shift: nothing to cut, or the gesture's instruction (the chip's
	-- own words on one line).
	local function gestureLine(): any
		local g = gesture(os.clock())
		if g then
			return { text = (g:gsub("\n", " ")) }
		end
		-- A cut that stopped short of the crust: how to put the next one right.
		if os.clock() < short.sayUntil then
			return { text = "Cut from crust to crust" }
		end
		return nil
	end
	function station.status(_snap: any): any
		if not current then
			return { text = "Take a pizza out of the oven to cut it" }
		end
		-- The question speaks for itself while it is open.
		if ask then
			return nil
		end
		return gestureLine()
	end

	-- First-shift pointer: drag across the pizza for the first cut. The gesture's instruction
	-- wins (no glove then), and the glove keeps off the pizza while a stroke is held.
	function station.hint(_snap: any): any
		-- No glove over the question (it pointed across the card's edge).
		if ask then
			return nil
		end
		local line = gestureLine()
		if line then
			return line
		end
		if current and #current.cuts == 0 then
			if stroke then
				return { text = "Drag across the pizza to cut" }
			end
			return { target = view.frame, text = "Drag across the pizza to cut", from = "left" }
		end
		return nil
	end

	return station
end

return Cut
