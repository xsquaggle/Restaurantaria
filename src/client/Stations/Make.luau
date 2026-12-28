--!strict
-- Make station (the tab once called Topping, then Prep; Lawson 2026-10-26): the whole manual
-- chain as ordered steps on one board. Flour the board, pull the dough onto it, roll it; pour and
-- spread the sauce; sprinkle the cheese; then the toppings (the Topping view, drawn on the
-- player's own dough, sauce and cheese) and Send to oven. Steps never reopen; Undo works inside
-- the current step.
--
-- The dough step draws Astra's response-13 kit at its measured registration: the clean board
-- (P1), flour crock, scoop and dust stamps (F1-F4), the dough tub and ball (P2, P3), the six
-- rolled appearance keys (P4, crossfaded by mean radius and stretched to the exact scored oval,
-- so the rim thins with the body) and the rolling pin (P5). The sauce step draws the pot and
-- ladle (P6), the sauce as soft stamps and dollops (P9, P7; MakeLayers); the cheese step the
-- bowl (P10) and the pinches (P11). Every input is drawn at once and sent to the server, which
-- checks and keeps it (MakeDough, MakeSauce, MakeCheese); a refusal snaps the view back.
--
-- Roll: a held drag is split into passes where the pointer turns (MakeDough.rollDrag), so rolling
-- back and forth in one hold is several passes, each sent as it ends; the open pass is previewed
-- and only grows. The pin lies across its pass and keeps its turn when the pass reverses; the
-- dough art turns as little as its outline allows (PrepGeometry.steadyEllipse).
--
-- Sauce: a press on the dough is a pour unless it moves Config.Sauce.tapPixels first, then it is
-- a spread (plan rev 6, D8); a drag from the pot pours where it is released. The live spread is
-- the server's own spread function applied to the path so far. Cheese: tap the bowl to pick up
-- the shaker (that pours nothing), then press and hold over the board and move to pour; a finger
-- may also drag straight from the bowl, and pours once it is over the board (MakeCheese.pour:
-- one pinch at the press, then by travel alone; held still nothing falls); pinches are drawn at once and sent in batches of up to
-- Config.Cheese.batchSize, one batch every Config.Cheese.batchGap s while held, the rest on
-- release.
-- Actions for one pizza go out one at a time, so a reply can never land on a later one.
--
-- Studio play tests only: RestaurantariaMakeButton2 = true on the local player (set from the
-- Client command bar) lets a driver whose injected primary button arrives as MouseButton2
-- (swapped buttons) make real-mouse drags, as Cut's RestaurantariaCutButton2 does.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage.Shared
local Art = require(Shared.Art)
local Assets = require(Shared.Assets)
local Config = require(Shared.Config)
local G = require(Shared.PrepGeometry)
local MakeCheese = require(Shared.MakeCheese)
local MakeDough = require(Shared.MakeDough)
local MakeSauce = require(Shared.MakeSauce)
local PrepFood = require(Shared.PrepFood)
local Recipes = require(Shared.Recipes)
local Parent = script.Parent.Parent
local CheeseAdvice = require(Parent.CheeseAdvice)
local CheeseCoach = require(Parent.CheeseCoach)
local MakeLayers = require(Parent.MakeLayers)
local Motion = require(Parent.Motion)
local MotionPlan = require(Parent.MotionPlan)
local FlourGauge = require(Parent.FlourGauge)
local MakeGuide = require(Parent.MakeGuide)
local Praise = require(Parent.Praise)
local ScoopRest = require(Parent.ScoopRest)
local StationLayout = require(Parent.StationLayout)
local Theme = require(Parent.Theme)
local Ui = require(Parent.Ui)
local Widgets = require(Parent.Widgets)
local Topping = require(script.Parent.Topping)

local C = Theme.Colour
local Make = {}

-- Astra Reply 23: Make takes its delivered backdrop (bg_make_station: warm wood worktop, a
-- narrow cream-and-mint tile band) once it is uploaded; until then the flat mint it shared with
-- Topping. Centred, so a 16:9 screen loses a little top and bottom; check on screen that the
-- tile band stays clear of the food area.
Make.background = if Art.has("bg_make_station") then "bg_make_station" else Topping.background

-- Measured registration of the kit's full-canvas bodies (asset-manifest.json, response 13):
-- alpha share of the canvas on each axis, body centre on the canvas centre.
local DOUGH_BODY = { alphaX = 0.94921875, alphaY = 0.94921875, centreX = 0, centreY = 0 }
local BOARD_SHARE = 0.87890625 -- surface_prep_board alpha width / canvas
local PIN_SHARE = 0.87890625 -- tool_rolling_pin alpha width / canvas
local DUST_SHARE = 0.8633 -- fx_flour_dust alpha width / canvas
local CLUMP_SHARE = 0.8789
local SCOOP_SHARE_Y = 0.877 -- tool_flour_scoop alpha height / canvas
local LADLE_SHARE_Y = 0.859375 -- tool_ladle_loaded / _empty alpha height / canvas
local ROLLS = { "food_dough_roll_01", "food_dough_roll_02", "food_dough_roll_03", "food_dough_roll_04", "food_dough_roll_05", "food_dough_roll_06" }
-- Proposals for how the tools sit (live layout, not balance): the pin's drawn length and the
-- scoop's drawn height as shares of the pizza frame F; the dust stamps' opacity.
-- True to size (Lawson 2026-12-02: "make it accurate to size. It can be half peeking in from the
-- side since it would have to be big"): a rolling pin with its handles is about 1.25 times a
-- 12-inch pizza across (proposal), so it rests half off the station's left edge.
local PIN_LENGTH = 1.25
local SCOOP_HEIGHT = 0.32
local LADLE_HEIGHT = 0.5
local DUST_OPACITY = 0.55
local DRAG_START = 6 -- pixels of travel before a press on the tub becomes a drag
local HANDOFF = TweenInfo.new(0.1, Enum.EasingStyle.Linear) -- ball out, rolled key in, same oval
-- Rolling motion (Lawson 2026-10-28, proposals): the dough art keeps its turn while its drawn
-- outline stays within ART_TOL px of the scored one (PrepGeometry.steadyEllipse); the pin eases
-- to its pass's turn with time constant PIN_EASE s, pops as it is picked up and glides back to
-- its rest over PIN_HOME s when let go.
local ART_TOL = 1
local PIN_EASE = 0.045
local PIN_HOME = 0.26
local PIN_REST_TURN = 0 -- lies level, peeking in from the left
local PIN_SLIDE = 0.22 -- s, the pin sliding in from the edge as the roll begins (220 ms system)
-- The drawn dough eases onto its shape with time constant DOUGH_EASE s while it grows (a held pass
-- shows only once the server would keep it, minStroke long, so it takes up its growth here
-- instead of jumping). Shrinking (Undo) and a new pizza snap. Proposal.
local DOUGH_EASE = 0.06
-- The cheese shaker: drawn size (share of F), and its shake while pouring (degrees, per second).
local SHAKER_SIZE = 0.3
local SHAKE_DEGREES = 7
local SHAKE_RATE = 30
local SNAP = TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local STEP_NAMES = { flour = "Flour", dough = "Dough", roll = "Roll", sauce = "Sauce", cheese = "Cheese", toppings = "Toppings" }

local IS_STUDIO = RunService:IsStudio()

local function isMouseButton(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseButton1
		or (IS_STUDIO and Players.LocalPlayer:GetAttribute("RestaurantariaMakeButton2") == true and input.UserInputType == Enum.UserInputType.MouseButton2)
end

local function isPress(input: InputObject): boolean
	return isMouseButton(input) or input.UserInputType == Enum.UserInputType.Touch
end

-- The steps this ticket goes through, in order: Toppings only when it asks for some.
local function stepsFor(recipe: Recipes.Recipe?): { string }
	local list = { "flour", "dough", "roll", "sauce", "cheese" }
	if recipe and #recipe.toppings > 0 then
		table.insert(list, "toppings")
	end
	return list
end

-- A copy of a pizza's make record, deep enough to apply local actions to.
local function copyMake(m: any): any
	local flour = table.create(#m.flour)
	for i, s in m.flour do
		flour[i] = s
	end
	local cheese = table.create(#m.cheese.strokes)
	for i, s in m.cheese.strokes do
		cheese[i] = table.clone(s)
	end
	return {
		step = m.step,
		flour = flour,
		placed = m.placed,
		strokes = table.clone(m.strokes),
		sauce = { actions = table.clone(m.sauce.actions) },
		cheese = { strokes = cheese },
	}
end

local function signature(m: any): string
	return string.format("%s|%d|%d|%s|%d|%d|%d|%d", m.step, #m.flour, MakeDough.stampCount(m), tostring(m.placed), #m.strokes, #m.sauce.actions, #m.cheese.strokes, MakeCheese.count(m.cheese))
end

-- What one action does to a make record (the server's rules, without the checks it makes).
local function applyOp(m: any, op: any)
	if op.action == "flour" then
		table.insert(m.flour, op.args.points)
	elseif op.action == "placeDough" then
		m.placed = true
	elseif op.action == "rollDough" then
		table.insert(m.strokes, { x1 = op.args.x1, y1 = op.args.y1, x2 = op.args.x2, y2 = op.args.y2 })
	elseif op.action == "undoDough" then
		if #m.strokes > 0 then
			table.remove(m.strokes)
		elseif m.placed then
			m.placed = false
		elseif #m.flour > 0 then
			table.remove(m.flour)
		end
	elseif op.action == "finishDough" then
		m.step = "sauce"
	elseif op.action == "pourSauce" then
		table.insert(m.sauce.actions, { kind = "pour", x = op.args.x, y = op.args.y })
	elseif op.action == "spreadSauce" then
		table.insert(m.sauce.actions, { kind = "spread", points = op.args.points })
	elseif op.action == "undoSauce" then
		table.remove(m.sauce.actions)
	elseif op.action == "finishSauce" then
		m.step = "cheese"
	elseif op.action == "addCheese" then
		MakeCheese.add(m.cheese, op.args.points, op.args.newStroke == true or #m.cheese.strokes == 0)
	elseif op.action == "undoCheese" then
		table.remove(m.cheese.strokes)
	elseif op.action == "finishCheese" then
		m.step = "toppings"
	end
end

-- The steps drawn on the board (the rest is the Topping view).
local ON_BOARD = { dough = true, sauce = true, cheese = true }

function Make.new(ctx: any, container: Frame)
	local frame = Ui.new("Frame", { Name = "Make", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = container })
	local toppingHolder = Ui.new("Frame", { Name = "ToppingStep", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = frame })
	local toppings = Topping.new(ctx, toppingHolder)
	local dough = Ui.new("Frame", { Name = "DoughStep", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false, Parent = frame })

	-- Layout: the tool column (two across, three rows) on the left, the board on the right, as
	-- the Topping station's side layout and the Prep proof. Row 1 holds the step list, row 2
	-- the flour crock and the dough tub, row 3 the resting pin and Undo.
	local area = ctx.stationSize :: Vector2
	local W, H = area.X, area.Y
	local compact = ctx.compact
	-- The numbers live in StationLayout (offline-checked): on a 667x375 phone the station is
	-- 212 px tall, so the board meets its top and bottom with the agreed 190 px pizza frame and
	-- a 212 px mat.
	local L = StationLayout.make(W, H, compact)
	local margin, gap, cellW, cellH, gridW = L.margin, L.gap, L.cellW, L.cellH, L.gridW
	local F, mat = L.F, L.mat
	local cx, cy = L.cx, L.cy
	local function cell(col: number, row: number): (number, number)
		return margin + col * (cellW + gap), margin + row * (cellH + gap)
	end

	-- Board (P1) and the layers on it, bottom up: flour dust, the dough, the live tool.
	local boardCanvas = mat / BOARD_SHARE
	local board = Ui.new("ImageLabel", {
		Name = "Board",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(cx, cy),
		Size = UDim2.fromOffset(boardCanvas, boardCanvas),
		ZIndex = 1,
		Parent = dough,
	})
	Art.apply(board, "surface_prep_board")
	-- The input area: the board's visible disc (radius 1 / 0.9 in pizza-local units).
	local pad = Ui.new("Frame", {
		Name = "Pad",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(cx, cy),
		Size = UDim2.fromOffset(mat, mat),
		ZIndex = 1,
		Parent = dough,
	})
	-- Rolling target (Astra r15): a faint band over the full-size range (Config.Make sizeFullLow
	-- to sizeFullHigh of the frame radius, the dough's mean semi-axis that Size grades) with a
	-- thin line at 1.00, behind the dough, shown only while rolling. A code-drawn stand-in
	-- until her P1 ring art arrives; it follows the scored numbers, so the hint can name its
	-- "inner guide edge". Not a perfect-dough mark: roundness and flour are graded apart.
	local guide = Ui.new("Frame", { Name = "RollGuide", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 2, Visible = false, Parent = dough })
	do
		local R = F / 2
		local low, high = Config.Make.sizeFullLow, Config.Make.sizeFullHigh
		local function ring(name: string, radius: number, thickness: number, transparency: number)
			-- A UIStroke grows outward from its frame's edge.
			Ui.new("Frame", {
				Name = name,
				BackgroundTransparency = 1,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromOffset(cx, cy),
				Size = UDim2.fromOffset(radius * 2, radius * 2),
				ZIndex = 2,
				Parent = guide,
			}, {
				Ui.new("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
				Ui.new("UIStroke", { Color = C.ink, Thickness = thickness, Transparency = transparency }),
			})
		end
		ring("Band", low * R, (high - low) * R, 0.72)
		local line = if compact then 1 else 2
		ring("Line", R - line / 2, line, 0.35)
	end
	local dustLayer = Ui.new("Frame", { Name = "Flour", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 2, Parent = dough })
	local ball = Ui.new("ImageLabel", { Name = "Ball", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 4, Visible = false, Parent = dough })
	Art.apply(ball, "food_dough_ball")
	local keys: { ImageLabel } = {}
	for i, name in ROLLS do
		local img = Ui.new("ImageLabel", { Name = "Roll" .. i, BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 3, Visible = false, Parent = dough })
		Art.apply(img, name)
		keys[i] = img
	end
	-- The dough step's pictures that first show mid-action (the rolled keys, the pin and scoop
	-- in the hand, the flour stamps) load with the station, so none is blank the first time.
	Art.preload({ "food_dough_ball", "tool_rolling_pin", "tool_flour_scoop", "fx_flour_dust", "fx_flour_clump", table.unpack(ROLLS) })
	local hand = Ui.new("Frame", { Name = "Hand", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 20, Parent = dough })
	local pinLen = F * PIN_LENGTH
	local pin = Ui.new("ImageLabel", {
		Name = "Pin",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(pinLen / PIN_SHARE, pinLen / PIN_SHARE),
		ZIndex = 21,
		Visible = false,
		Parent = hand,
	})
	Art.apply(pin, "tool_rolling_pin")
	local scoopCanvas = F * SCOOP_HEIGHT / SCOOP_SHARE_Y
	local scoop = Ui.new("ImageLabel", {
		Name = "Scoop",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(scoopCanvas, scoopCanvas),
		Rotation = StationLayout.SCOOP_TILT,
		ZIndex = 21,
		Visible = false,
		Parent = hand,
	})
	Art.apply(scoop, "tool_flour_scoop")
	local carried = Ui.new("ImageLabel", { Name = "CarriedBall", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 21, Visible = false, Parent = hand })
	Art.apply(carried, "food_dough_ball")
	-- The ladle in the hand: loaded (tipped) for a pour, empty for a spread; its bowl's centre
	-- on the pointer at either tilt (StationLayout.toolCentre).
	local ladleCanvas = F * LADLE_HEIGHT / LADLE_SHARE_Y
	local ladle = Ui.new("ImageLabel", {
		Name = "Ladle",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(ladleCanvas, ladleCanvas),
		ZIndex = 21,
		Visible = false,
		Parent = hand,
	})
	Art.apply(ladle, "tool_ladle_loaded")
	-- The cheese shaker in the hand, its base just above the pointer so the cheese lands in view.
	-- DECLARED PLACEHOLDER: the cheese bowl's art until Astra's shaker (512 px master) arrives.
	local shaker = Ui.new("ImageLabel", {
		Name = "Shaker",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Size = UDim2.fromOffset(F * SHAKER_SIZE, F * SHAKER_SIZE),
		ZIndex = 21,
		Visible = false,
		Parent = hand,
	})
	Art.apply(shaker, "tool_cheese_bowl")
	shaker:SetAttribute("BowlArt", "tool_cheese_bowl")
	local shakerScale = Motion.scale(shaker)
	-- While it pours: Lawson's Batch 1 tilted bowl and falling strands
	-- (tool_cheese_bowl_tilted, fx_cheese_falling_strands) once they are uploaded to the place;
	-- until then the bowl as it is and no strands (nothing drawn in their place).
	local strands = Ui.new("ImageLabel", {
		Name = "Strands",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.5, 0),
		Size = UDim2.new(0.5, 0, 0.5, 4),
		ZIndex = 20,
		Visible = false,
		Parent = shaker,
	})
	local tiltedArt = Art.has("tool_cheese_bowl_tilted")
	local strandsArt = Art.has("fx_cheese_falling_strands")
	if strandsArt then
		Art.apply(strands, "fx_cheese_falling_strands")
	end
	-- Tipped for as long as a pour is held with cheese left; the strands fall only while cheese
	-- is really falling (the pour is by movement: held still, the bowl stays tipped and the
	-- strands stop).
	-- The bowl's picture follows the cheese left (CheeseCoach.bowlLevel; AR-76's pictures, the
	-- full bowl for any that is not uploaded yet). Loaded with the station, so a swap in the
	-- hand is never blank.
	-- (One table for the cheese step's extra pieces: this function is near Luau's limit of 200
	-- locals.)
	local pourShown = false
	local cz: any = { bowlLevel = "full", gaugeState = "plenty", coachShown = nil }
	cz.tiltedEmptyArt = tiltedArt and Art.has("tool_cheese_bowl_tilted_empty")
	do
		local names = {}
		for _, level in CheeseCoach.BOWL_LEVELS do
			for _, base in { "tool_cheese_bowl_", "tool_cheese_bowl_tilted_" } do
				if Art.has(base .. level) then
					table.insert(names, base .. level)
				end
			end
		end
		if #names > 0 then
			Art.preload(names)
			-- And kept drawn, each as a clear corner of itself two pixels wide (Astra's review of
			-- 23 Dec 2026: a possible 0.3 s gap at a bowl picture's first use; measured: each
			-- reported not loaded for about 0.3 s at its first swap, preloaded or not, because a
			-- picture that is not on screen is let go). The tilted full bowl with them.
			if tiltedArt then
				table.insert(names, "tool_cheese_bowl_tilted")
			end
			local warm = Ui.new("Frame", { Name = "BowlWarm", BackgroundTransparency = 1, Size = UDim2.fromOffset(2, 2), Parent = frame })
			for _, name in names do
				local kept = Ui.new("ImageLabel", { Name = name, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ImageRectSize = Vector2.new(2, 2), Parent = warm })
				kept:SetAttribute("AuditSkip", true)
				Art.apply(kept, name)
			end
		end
	end
	-- The cheese in the bowl sinks instead of switching (Lawson, 23 Dec 2026: the bowl "does
	-- visibly drain and looks good, though the depletion animation could be smoother"): at a
	-- change of level the picture of the level before stays over the new one and clears in
	-- BOWL_SINK s. The pictures of one pose share their bounds exactly, so only the cheese is
	-- seen to change. Not across a change of pose (upright to tipped), on a dimmed bowl, or
	-- under reduced motion: there the picture simply changes.
	cz.BOWL_SINK = 0.35
	function cz.sink(image: ImageLabel, art: string, blend: boolean)
		local before = image:GetAttribute("BowlArt")
		if before == art then
			return
		end
		image:SetAttribute("BowlArt", art)
		local ghost = image:FindFirstChild("Before") :: ImageLabel?
		if blend and type(before) == "string" and image.ImageTransparency == 0 and not Motion.reduced() then
			local over = ghost
			if not over then
				over = Ui.new("ImageLabel", { Name = "Before", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ScaleType = image.ScaleType, ZIndex = image.ZIndex, Parent = image })
				over:SetAttribute("AuditSkip", true)
			end
			local old = over :: ImageLabel
			Art.apply(old, before)
			old.ImageTransparency = 0
			Motion.run(old, cz.BOWL_SINK, function(p: number)
				old.ImageTransparency = MotionPlan.easeInOut(p)
			end, function()
				old.ImageTransparency = 1
			end)
		elseif ghost then
			Motion.stop(ghost)
			ghost.ImageTransparency = 1
		end
		Art.apply(image, art)
	end
	-- `sinking`: the level changed (the pose did not), so the change is blended.
	function cz.shakerArt(sinking: boolean?)
		cz.sink(shaker, CheeseCoach.bowlArt(cz.bowlLevel, pourShown and tiltedArt, Art.has), sinking == true)
	end
	-- cz.flow, 0 to 1: how strongly cheese is falling this instant. The strands fade with it and
	-- the shake swings with it (the tick eases it, CheeseCoach.ease), so neither switches on or
	-- off in one frame while the bowl is tipped.
	cz.flow = 0
	function cz.showFlow(flow: number)
		cz.flow = flow
		strands.Visible = strandsArt and flow > 0.02
		strands.ImageTransparency = 1 - flow
	end
	local function pouring(on: boolean)
		if not on then
			cz.showFlow(0)
		end
		if on == pourShown then
			return
		end
		pourShown = on
		cz.shakerArt()
	end
	-- The supply on the shaker itself (Lawson 2026-12-22: "It was very hard to tell I was
	-- running out"): the same remaining-cheese track and fill as the tool column's gauge, small,
	-- riding just above the shaker in the hand, where the player is looking while pouring. Not
	-- a child of the shaker, so it stays level while the shaker shakes. Supplied art (Astra
	-- r21); the bowl's own picture emptying is asked for as AR-76.
	cz.handW = math.floor(math.max(44, F * SHAKER_SIZE * 0.8))
	do
		local handW = cz.handW
		local meta = Assets.Meta.cheeseGauge
		local k = handW / meta.width
		local h = handW * meta.height / meta.width
		local handGauge = Ui.new("Frame", {
			Name = "ShakerSupply",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 1),
			Size = UDim2.fromOffset(handW, h),
			ZIndex = 22,
			Visible = false,
			Parent = hand,
		})
		cz.handGauge = handGauge
		cz.handScale = Motion.scale(handGauge)
		local track = Ui.new("ImageLabel", { Name = "Track", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 22, Parent = handGauge })
		Art.apply(track, "ui_cheese_remaining_track")
		local handClip = Ui.new("Frame", {
			Name = "Clip",
			BackgroundTransparency = 1,
			ClipsDescendants = true,
			Position = UDim2.fromOffset(meta.clipX * k, meta.clipY * k),
			Size = UDim2.fromOffset(meta.clipW * k, meta.clipH * k),
			ZIndex = 23,
			Parent = track,
		})
		local handFill = Ui.new("ImageLabel", {
			Name = "Fill",
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(-meta.clipX * k, -meta.clipY * k),
			Size = UDim2.fromOffset(handW, h),
			ZIndex = 23,
			Parent = handClip,
		})
		Art.apply(handFill, "ui_cheese_remaining_fill")
		cz.handClip, cz.handFill = handClip, handFill
	end
	-- The coach line (CheeseCoach): a short, large line on the board's top edge, on the
	-- supplied hint chip, shown only while no cheese is falling (before the first pour, or a
	-- held pour that stopped moving). Live text.
	do
		local meta = Assets.Meta.hintChip
		local textSize = CheeseCoach.textSize(compact)
		local h = textSize + 14
		local coach = Ui.new("ImageLabel", {
			Name = "CheeseCoach",
			BackgroundTransparency = 1,
			ScaleType = Enum.ScaleType.Slice,
			SliceCenter = meta.slice,
			SliceScale = h / meta.height,
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromOffset(cx, cy - mat / 2 + (if compact then 2 else 8)),
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, h),
			ZIndex = 19,
			Visible = false,
			Parent = dough,
		}, {
			Ui.new("UIPadding", { PaddingLeft = UDim.new(0, if compact then 14 else 22), PaddingRight = UDim.new(0, if compact then 14 else 22) }),
		})
		Art.apply(coach, "ui_hint_chip")
		cz.coachLabel = Ui.text({
			Name = "Line",
			Text = "",
			FontFace = Theme.Font.display,
			TextSize = textSize,
			TextWrapped = false,
			TextXAlignment = Enum.TextXAlignment.Center,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, h),
			ZIndex = 19,
			Parent = coach,
		})
		cz.coach = coach
		cz.coachScale = Motion.scale(coach)
	end
	function cz.showCoach(line: string?)
		if line == cz.coachShown then
			return
		end
		cz.coachShown = line
		if line then
			cz.coachLabel.Text = line
			cz.coach.Visible = true
			cz.coach.ImageTransparency = 0
			cz.coachLabel.TextTransparency = 0
			if Motion.reduced() then
				Motion.stop(cz.coachScale)
				cz.coachScale.Scale = 1
			else
				Motion.pop(cz.coachScale, 0.9, 1.08, 0.22)
			end
		elseif Motion.reduced() or not cz.coach.Visible then
			Motion.stop(cz.coachScale)
			cz.coachScale.Scale = 1
			cz.coach.Visible = false
		else
			-- It leaves quicker than it came, speeding up as it goes (a new line takes the
			-- same key, so an arrival cuts a leaving short).
			Motion.run(cz.coachScale, CheeseCoach.COACH_LEAVE, function(p)
				local e = p * p
				cz.coachScale.Scale = 1 - 0.12 * e
				cz.coach.ImageTransparency = e
				cz.coachLabel.TextTransparency = e
			end, function()
				cz.coach.Visible = false
				cz.coachScale.Scale = 1
			end)
		end
	end
	-- The player's sauce and cheese, between the dough and the hand.
	local food = MakeLayers.new(dough, 5)

	-- Tool column.
	local function toolButton(name: string, art: string, col: number, row: number): ImageButton
		local x, y = cell(col, row)
		local b = Ui.new("ImageButton", {
			Name = name,
			BackgroundTransparency = 1,
			AutoButtonColor = false,
			ScaleType = Enum.ScaleType.Fit,
			Position = UDim2.fromOffset(x, y),
			Size = UDim2.fromOffset(cellW, cellH),
			ZIndex = 5,
			Parent = dough,
		})
		Art.apply(b, art)
		return b
	end
	local crock = toolButton("FlourCrock", "tool_flour_crock", 0, 1)
	do
		-- Held by its middle (same place, same size), so the early-dough cue's pulse swells
		-- about the crock's centre.
		local x, y = cell(0, 1)
		crock.AnchorPoint = Vector2.new(0.5, 0.5)
		crock.Position = UDim2.fromOffset(x + cellW / 2, y + cellH / 2)
	end
	local crockScale = Motion.scale(crock)
	-- The scoop itself, lying in the crock until it is picked up (ScoopRest).
	cz.scoop = ScoopRest.new({ crock = crock, side = math.min(cellW, cellH), at = Vector2.new(crock.Position.X.Offset, crock.Position.Y.Offset), scoop = scoop, canvas = scoopCanvas })
	Praise.warm(frame, { "fx_flour_puff_sheet", unpack(CheeseCoach.BITS) })
	local tub = toolButton("DoughTub", "tool_dough_tub", 1, 1)
	-- The ball waiting in the tub (a separate sprite on the tray, as the kit draws them).
	local tubBall = Ui.new("ImageLabel", {
		Name = "TubBall",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.45),
		-- True to size (Lawson 2026-12-02): the same size as the ball carried and set on the
		-- board (G.BALL), even where it fills the tub.
		Size = UDim2.fromOffset(G.BALL * F / DOUGH_BODY.alphaX, G.BALL * F / DOUGH_BODY.alphaX),
		ZIndex = 6,
		Parent = tub,
	})
	Art.apply(tubBall, "food_dough_ball")
	-- The sauce and cheese steps' tools take the same two cells.
	local pot = toolButton("SaucePot", "tool_sauce_pot", 0, 1)
	local bowl = toolButton("CheeseBowl", "tool_cheese_bowl", 1, 1)
	bowl:SetAttribute("BowlArt", "tool_cheese_bowl")
	-- The resting pin (Lawson 2026-12-02: click and grab it to pick it up, like every other tool;
	-- true to size). It appears once the dough is on the board, where the crock and tub were
	-- (row 1, which the roll no longer needs), lying level with its right end at the tool
	-- column's right edge and the rest off the station's left edge. It slides in from the edge
	-- (PIN_SLIDE). PinGrab is its hit area: the bar itself, at least 48 px tall.
	local pinRest: ImageLabel
	local pinGrab: TextButton
	local restX, restY
	do
		local x, y = cell(0, 1)
		restX, restY = x + gridW - pinLen / 2, y + cellH / 2
		local rest = Ui.new("ImageLabel", {
			Name = "PinRest",
			BackgroundTransparency = 1,
			ScaleType = Enum.ScaleType.Fit,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(restX, restY),
			Size = UDim2.fromOffset(pinLen / PIN_SHARE, pinLen / PIN_SHARE),
			Rotation = PIN_REST_TURN,
			ZIndex = 5,
			Visible = false,
			Parent = dough,
		})
		Art.apply(rest, "tool_rolling_pin")
		pinRest = rest
		pinGrab = Ui.new("TextButton", {
			Name = "PinGrab",
			BackgroundTransparency = 1,
			Text = "",
			AutoButtonColor = false,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(restX, restY),
			Size = UDim2.fromOffset(pinLen, math.max(48, pinLen * 0.18)),
			ZIndex = 6,
			Visible = false,
			Parent = dough,
		})
	end
	local pinShown = false -- the roll phase's pin is on show (it slid in)
	local pinSlideKey = {}

	-- Remaining cheese (Lawson 2026-10-29 15:53; Astra r21's track and fill): the shaker's
	-- supply for this pizza, remaining = the server's cap (PrepFood.MAX_PINCHES) less the
	-- pinches on the board (the pizza's stored pinches plus the held pour's unsent ones: the
	-- same pinches drawn), never a timer. Shown during the cheese step in the free tool cell
	-- under the sauce pot (the resting pin's cell in the dough step), level and still while the
	-- shaker tips, clear of the dough, Next and Undo. The fill shows through a clip that
	-- shrinks with the supply over the fixed-size fill image (her registration); a word label
	-- sits above the track, never inside it (no count since 2026-12-01). Empty: the dark channel and "Empty". A
	-- supply gauge only: not coverage, readiness or grade.
	local gauge: Frame
	local gaugeClip: Frame
	local gaugeFill: ImageLabel
	local gaugeLabel: TextLabel
	local gaugeW: number
	do
		local meta = Assets.Meta.cheeseGauge
		local x, y = cell(0, 2)
		-- Her proof canvases: 84 x 21 on a phone, 140 x 35 on desktop; on a phone the cell is
		-- narrower (about 78 px beside Undo), so the gauge keeps 2 px clear of it.
		-- On a wide screen it grows with the tool cell (Lawson 2026-12-22: "very hard to tell I was
		-- running out"): up to 220 px across, its word 18 to 24 px.
		gaugeW = math.floor(if compact then math.min(84, cellW - 2) else math.min(math.clamp(cellW * 0.62, 140, 220), cellW - 8))
		local gaugeH = gaugeW * meta.height / meta.width
		local textSize = if compact then 14 else math.clamp(math.round(gaugeW / 8), 18, 24)
		local blockH = textSize + 4 + gaugeH
		-- Where the cell has the room (not beside Undo on a phone) the word and the bar stand on
		-- the house kit's card, as the Order room's name tags do, and the word is in the display
		-- face (Lawson, 23 Dec 2026: the "Running low" text and yellow bar "feel plain and
		-- don't match the rest of the UI").
		local plated = not compact and Art.has("lvl_card")
		local plateX, plateY = if plated then 16 else 0, if plated then 10 else 0
		local plateLip = if plated then math.round(Assets.Meta.levelCard.lip * 0.5) else 0
		-- On the narrowest phones Undo is wider than its cell and covered the word's last letter.
		local aside = if compact and cellW < 70 then 4 else 0
		gauge = Ui.new("Frame", {
			Name = "CheeseLeft",
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(x + (cellW - gaugeW) / 2 - plateX - aside, y + (cellH - blockH) / 2 - plateY),
			Size = UDim2.fromOffset(gaugeW + 2 * plateX, blockH + 2 * plateY + plateLip),
			ZIndex = 5,
			Visible = false,
			Parent = dough,
		})
		if plated then
			Widgets.piece("Plate", "lvl_card", Assets.Meta.levelCard, 0.5, { Size = UDim2.fromScale(1, 1), ZIndex = 5, Parent = gauge })
		end
		gaugeLabel = Ui.text({
			Name = "Count",
			Text = "",
			FontFace = if plated then Theme.Font.display else Theme.Font.bodySemi,
			TextSize = textSize,
			TextColor3 = C.ink,
			TextXAlignment = Enum.TextXAlignment.Center,
			Position = UDim2.fromOffset(plateX, plateY),
			Size = UDim2.fromOffset(gaugeW, textSize + 2),
			ZIndex = 6,
			Parent = gauge,
		})
		local track = Ui.new("ImageLabel", {
			Name = "Track",
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(plateX, plateY + textSize + 4),
			Size = UDim2.fromOffset(gaugeW, gaugeH),
			ZIndex = 6,
			Parent = gauge,
		})
		Art.apply(track, "ui_cheese_remaining_track")
		-- Running low: a warm glow breathes round the bar (fx_oven_glow in its own colours, as
		-- the patience bar's red one says "nearly out"); it stops when the shaker is empty. It
		-- lies behind the track (over the track's dark channel it turned olive).
		cz.lowGlow = Ui.new("ImageLabel", {
			Name = "Low",
			BackgroundTransparency = 1,
			ImageTransparency = 1,
			ScaleType = Enum.ScaleType.Stretch,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(plateX + gaugeW / 2, plateY + textSize + 4 + gaugeH / 2),
			Size = UDim2.fromOffset(gaugeW * 1.16, gaugeH * 2.1),
			ZIndex = 5,
			Parent = gauge,
		})
		Art.apply(cz.lowGlow, "fx_oven_glow")
		local k = gaugeW / meta.width
		gaugeClip = Ui.new("Frame", {
			Name = "Clip",
			BackgroundTransparency = 1,
			ClipsDescendants = true,
			Position = UDim2.fromOffset(meta.clipX * k, meta.clipY * k),
			Size = UDim2.fromOffset(meta.clipW * k, meta.clipH * k),
			ZIndex = 7,
			Parent = track,
		})
		gaugeFill = Ui.new("ImageLabel", {
			Name = "Fill",
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(-meta.clipX * k, -meta.clipY * k),
			Size = UDim2.fromOffset(gaugeW, gaugeH),
			ZIndex = 7,
			Parent = gaugeClip,
		})
		Art.apply(gaugeFill, "ui_cheese_remaining_fill")
	end
	local gaugeShown = -1
	cz.gaugeScale = Motion.scale(gauge)
	-- Both supply bars at `share` of full. The bars drain smoothly: showGauge sets the share to
	-- reach and the tick eases the shown one toward it (CheeseCoach.SUPPLY_EASE).
	function cz.applyShare(share: number)
		cz.shareShown = share
		local meta = Assets.Meta.cheeseGauge
		local k = gaugeW / meta.width
		gaugeClip.Size = UDim2.fromOffset(meta.clipW * k * share, meta.clipH * k)
		gaugeFill.Visible = share > 0.004
		local hk = cz.handW / meta.width
		cz.handClip.Size = UDim2.fromOffset(meta.clipW * hk * share, meta.clipH * hk)
		cz.handFill.Visible = share > 0.004
	end
	local function showGauge(on: boolean, remaining: number)
		gauge.Visible = on
		if not on or remaining == gaugeShown then
			return
		end
		gaugeShown = remaining
		local supply = CheeseCoach.supply(remaining, Assets.Meta.cheeseGauge.capacity)
		-- The bar by the tools and the shaker's own small one show the same supply.
		cz.shareTarget = supply.share
		if cz.shareShown == nil or Motion.reduced() then
			cz.applyShare(supply.share)
		end
		-- No number (Lawson 2026-12-01: "48 left. 48 what, shreds of cheese?"): a plain label
		-- over the bar, which alone shows how much is left. From a quarter left the word says
		-- so (Lawson 2026-12-22), and both gauges pop once as it changes. Wording is a proposal.
		gaugeLabel.Text = supply.word
		if supply.state ~= cz.gaugeState then
			local worse = supply.state ~= "plenty" and cz.gaugeState ~= "empty"
			cz.gaugeState = supply.state
			if worse and not Motion.reduced() then
				Motion.pop(cz.gaugeScale, 1, 1.18, 0.26)
				Motion.pop(cz.handScale, 1, 1.25, 0.26)
			end
		end
	end

	-- The bowl itself, in the hand and at rest in its cell, for this pizza's cheese left (the
	-- full bowl again on a pizza with no cheese yet).
	function cz.showBowl(remaining: number)
		local level = CheeseCoach.bowlLevel(remaining, Assets.Meta.cheeseGauge.capacity)
		if level ~= cz.bowlLevel then
			cz.bowlLevel = level
			cz.shakerArt(true)
			cz.sink(bowl, CheeseCoach.bowlArt(level, false, Art.has), true)
		end
	end

	-- Step list: every step of this ticket in order. The current step sits on the nav's coral
	-- pill; done steps are muted. Phones show the current step alone with its number.
	local stepsX, stepsY = cell(0, 0)
	-- The flour amount gauge (FlourGauge; Astra Reply 23 section 1) shares the step strip's
	-- cell (StationLayout.makeStepCell, offline-checked from 667x375 up): on wide screens it
	-- sits under the strip, which always keeps at least MIN_STRIP px; on a phone (and only as a
	-- last resort on a very short wide screen) the gauge takes the cell while flouring and the
	-- strip steps aside for that step.
	local stepCell = StationLayout.makeStepCell(cellH, gridW, compact)
	local gaugeInline = stepCell.mode == "inline"
	local stripH = stepCell.stripH
	local flourGauge: FlourGauge.Gauge
	if gaugeInline then
		-- A phone: the bare meter stands beside Undo, in the cell the cheese's own bar takes at
		-- its step, and the strip keeps all its steps (Astra's reply 28, MAKE-01, 20 Dec 2026:
		-- "move the scoop tutorial outline clear of the progress row. Keep all five steps
		-- visible"; until 23 Dec the meter lay in the strip's node row and the other four
		-- steps gave way to it).
		local gx, gy = cell(0, 2)
		local meterW = math.floor(math.min(84, cellW - 2))
		flourGauge = FlourGauge.new(dough, meterW, true, true, true)
		flourGauge.frame.Position = UDim2.fromOffset(gx + (cellW - meterW) / 2, gy + math.max(0, (cellH - flourGauge.height) / 2))
	else
		flourGauge = FlourGauge.new(dough, stepCell.gaugeW, stepCell.short)
		flourGauge.frame.Position = UDim2.fromOffset(stepsX, stepsY + stepCell.gaugeY)
	end
	local stepsBox = Ui.new("Frame", { Name = "Steps", BackgroundTransparency = 1, Position = UDim2.fromOffset(stepsX, stepsY), Size = UDim2.fromOffset(gridW, stripH), ZIndex = 5, Parent = dough })
	-- The step strip, revision 3 (Astra's QA round 2, MAKE-01 and make-step-strip-design.png,
	-- relayed by Lawson 2026-12-03: "Make the connected Make strip bigger and more colorful";
	-- revision 2 was Lawson's 2026-12-02 "just doesn't look polished yet"). One connected teal
	-- plate with a cream label band across the top: the current verb in dark cocoa ("Roll
	-- dough") and the count in a teal capsule ("3/5"). Below, the steps as medallions on one
	-- gold connector. Current: the largest medallion, its full-colour illustration (24 px on a
	-- 667 x 375 phone) inside a coral disc and a gold ring. Done: the illustration with a mint
	-- check badge. Upcoming: a smaller, quieter single cream disc. Distinct without colour
	-- (ring, check badge, size). When every step would crowd the row, the previous, current and
	-- next are drawn and the count keeps the total. Read-only. All numbers:
	-- StationLayout.stepStrip (offline-checked).
	--
	-- Supplied art: ui_rail_panel (the plate, nine-sliced), ui_hud_pill (the cream label band),
	-- ui_step_node_current (coral disc), ui_step_node_next (cream face), ui_step_node_done (the
	-- green check badge's disc), icon_step_* (Dough: the dough ball) and the r19 check mark.
	-- DECLARED STAND-INS, code-drawn UI marks until a dedicated strip plate arrives (AR-57 in
	-- ART-REQUESTS-PENDING.md): the gold ring round the current medallion, the gold connector
	-- line and the count's teal capsule. On a step change the ring and verb change together and
	-- the current medallion settles over 0.14 s; the strip never changes during a drag.
	local STEP_ICON = { flour = "icon_step_flour", dough = "food_dough_ball", roll = "icon_step_roll", sauce = "icon_step_sauce", cheese = "icon_step_cheese", toppings = "icon_step_toppings" }
	local STEP_VERB = { flour = "Flour the board", dough = "Add the dough", roll = "Roll the dough", sauce = "Spread the sauce", cheese = "Add the cheese", toppings = "Add the toppings" }
	-- Where the full verb does not fit the label beside the count (StationLayout.stepStrip
	-- decides), the shorter words keep the type large; a phone's 161 px column holds them at 16 px.
	local STEP_VERB_SHORT = { flour = "Flour board", dough = "Add dough", roll = "Roll dough", sauce = "Add sauce", cheese = "Add cheese", toppings = "Toppings" }
	local CREAM = Color3.fromHex("#FFF6E3")
	local GOLD = Color3.fromHex("#F2B84B")
	local CAPSULE = Color3.fromHex("#1E4D4A")
	local STRIP_SETTLE = 0.14
	local stripStep: string? = nil
	Art.preload({ "ui_step_node_done", "ui_hud_pill" })
	local function nodeStrip(list: { string }, index: number, meter: boolean): boolean
		if not (Art.has("ui_rail_panel") and Art.has("ui_step_node_current") and Art.has("ui_step_node_next")) then
			return false
		end
		local n = #list
		local current = list[index]
		-- All the steps wherever the row holds them (MakeGuide.stepRow: the connectors shorten
		-- before the medallions shrink; MAKE-01), else StationLayout's previous, current and next.
		local S = MakeGuide.stepRow(StationLayout.stepStrip(gridW, stripH, n, index, meter, {
			full = STEP_VERB[current] or STEP_NAMES[current] or "",
			short = STEP_VERB_SHORT[current] or STEP_NAMES[current] or "",
		}), n, index)
		local w, h, k, pad = S.w, S.h, S.k, S.pad
		local plate = Ui.new("ImageLabel", {
			Name = "Strip",
			BackgroundTransparency = 1,
			ScaleType = Enum.ScaleType.Slice,
			SliceCenter = Assets.Meta.railPanel.slice,
			SliceScale = math.clamp(12 * k / 64, 0.05, 1),
			Size = UDim2.fromOffset(w, h),
			ZIndex = 6,
			Parent = stepsBox,
		})
		Art.apply(plate, "ui_rail_panel")
		-- The cream label band: the verb at the left, the count's capsule at the right.
		local band = Ui.new("ImageLabel", {
			Name = "Label",
			BackgroundTransparency = 1,
			ScaleType = Enum.ScaleType.Slice,
			SliceCenter = Assets.Meta.hudPill.slice,
			SliceScale = S.bandH / Assets.Meta.hudPill.height,
			Position = UDim2.fromOffset(pad, S.bandY),
			Size = UDim2.fromOffset(w - pad * 2, S.bandH),
			ZIndex = 7,
			Parent = plate,
		})
		Art.apply(band, "ui_hud_pill")
		local inset = math.max(6, math.floor(6 * k))
		local verb = Ui.text({
			Name = "Verb",
			-- The whole verb, chosen and sized to fit by StationLayout.stepStrip. Should the real
			-- face run wider than the guess, the label shrinks the type to fit (never under
			-- 16 px) rather than cut the verb off.
			Text = S.verbText,
			FontFace = Theme.Font.display,
			TextSize = S.verbSize,
			TextScaled = true,
			TextColor3 = C.ink,
			TextWrapped = false,
			Position = UDim2.fromOffset(inset, 0),
			Size = UDim2.new(0, S.verbW - inset, 1, 0),
			ZIndex = 8,
			Parent = band,
		})
		Ui.new("UITextSizeConstraint", { MinTextSize = 16, MaxTextSize = S.verbSize, Parent = verb })
		local capsuleH = S.bandH - math.max(4, math.floor(4 * k))
		local capsule = Ui.new("Frame", {
			Name = "CountPlate",
			BackgroundColor3 = CAPSULE,
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -math.max(2, math.floor(2 * k)), 0.5, 0),
			Size = UDim2.fromOffset(S.capsuleW, capsuleH),
			ZIndex = 8,
			Parent = band,
		}, { Ui.new("UICorner", { CornerRadius = UDim.new(0.5, 0) }) })
		Ui.text({
			Name = "Count",
			Text = if S.narrow then string.format("%d/%d", index, n) else string.format("%d of %d", index, n),
			FontFace = Theme.Font.display,
			TextSize = S.countSize,
			TextColor3 = CREAM,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextWrapped = false,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 9,
			Parent = capsule,
		})
		-- The connector through the medallions' centres, running on to the plate's edge where
		-- more steps lie beyond the ones drawn.
		local cy = S.cy
		local firstNode, lastNode = S.nodes[1], S.nodes[#S.nodes]
		-- With the meter in the row, a short link from the active medallion to the meter.
		local x0 = if S.before and not S.meter then pad * 0.5 else firstNode.x
		local x1 = if S.meter then S.meter.x elseif S.after then w - pad * 0.5 else lastNode.x
		if x1 > x0 then
			Ui.new("Frame", {
				Name = "Connector",
				BackgroundColor3 = GOLD,
				BorderSizePixel = 0,
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.fromOffset(x0, cy),
				Size = UDim2.fromOffset(x1 - x0, math.max(3, math.floor(3 * k))),
				ZIndex = 7,
				Parent = plate,
			})
		end
		local currentNode: GuiObject? = nil
		for _, node in S.nodes do
			local step = list[node.index]
			local state = node.state
			local slot = Ui.new("Frame", {
				Name = "Step_" .. step,
				BackgroundTransparency = 1,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromOffset(node.x, cy),
				Size = UDim2.fromOffset(node.d, node.d),
				ZIndex = 8,
				Parent = plate,
			})
			if state == "current" then
				-- The coral disc (supplied) inside a gold ring (a declared stand-in stroke).
				local ringW = math.max(2, math.floor(2 * k))
				local coral = Ui.new("ImageLabel", {
					Name = "Ring",
					BackgroundTransparency = 1,
					ScaleType = Enum.ScaleType.Fit,
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.5),
					Size = UDim2.fromOffset(node.d - ringW * 2, node.d - ringW * 2),
					ZIndex = 8,
					Parent = slot,
				}, {
					Ui.new("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
					Ui.new("UIStroke", { Name = "Gold", Color = GOLD, Thickness = ringW }),
				})
				Art.apply(coral, "ui_step_node_current")
				currentNode = slot
			end
			local faceShare = if state == "current" then 0.78 else 1
			local face = Ui.new("ImageLabel", {
				Name = "Face",
				BackgroundTransparency = 1,
				ScaleType = Enum.ScaleType.Fit,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(faceShare, faceShare),
				-- Upcoming steps sit quieter.
				ImageTransparency = if state == "next" then 0.15 else 0,
				ZIndex = 9,
				Parent = slot,
			})
			Art.apply(face, "ui_step_node_next")
			local icon = Ui.new("ImageLabel", {
				Name = "Icon",
				BackgroundTransparency = 1,
				ScaleType = Enum.ScaleType.Fit,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromOffset(node.icon, node.icon),
				ImageTransparency = if state == "next" then 0.4 else 0,
				ZIndex = 10,
				Parent = slot,
			})
			if Art.has(STEP_ICON[step]) then
				Art.apply(icon, STEP_ICON[step])
			end
			if state == "done" and Art.has("icon_save_check_mark") then
				-- The mint check badge: the green node disc with the cream check on it.
				local badge = Ui.new("ImageLabel", {
					Name = "Check",
					BackgroundTransparency = 1,
					ScaleType = Enum.ScaleType.Fit,
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.82, 0.82),
					Size = UDim2.fromScale(0.52, 0.52),
					ZIndex = 11,
					Parent = slot,
				})
				local disc = Art.has("ui_step_node_done") and Art.apply(badge, "ui_step_node_done")
				local mark = Ui.new("ImageLabel", {
					Name = "Mark",
					BackgroundTransparency = 1,
					ScaleType = Enum.ScaleType.Fit,
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.5),
					Size = UDim2.fromScale(if disc then 0.68 else 1, if disc then 0.68 else 1),
					ImageColor3 = if disc then CREAM else Color3.fromHex("#1E7A6E"),
					ZIndex = 12,
					Parent = badge,
				})
				Art.apply(mark, "icon_save_check_mark")
			end
		end
		-- An actual step change: the verb and the ring arrive together with one short settle.
		if stripStep and stripStep ~= current and currentNode and not Motion.reduced() then
			local sc = Motion.scale(currentNode)
			Motion.pop(sc, 0.86, 1.04, STRIP_SETTLE)
			verb.TextTransparency = 1
			Motion.run(verb, STRIP_SETTLE, function(t: number)
				verb.TextTransparency = 1 - MotionPlan.easeOut(t)
			end)
		end
		stripStep = current
		return true
	end
	local function renderSteps(list: { string }, currentStep: string)
		Ui.clear(stepsBox)
		local index = table.find(list, currentStep) or 1
		-- The strip keeps every step at every step (the phone's flour meter has its own cell
		-- since 23 Dec 2026).
		if nodeStrip(list, index, false) then
			return
		end
		if compact then
			Ui.text({
				Text = string.format("Step %d of %d", index, #list),
				FontFace = Theme.Font.bodySemi,
				TextSize = 14,
				TextColor3 = C.ink,
				TextXAlignment = Enum.TextXAlignment.Center,
				Size = UDim2.new(1, 0, 0, 18),
				ZIndex = 6,
				Parent = stepsBox,
			})
			local pill = Ui.new("ImageLabel", {
				BackgroundTransparency = 1,
				ScaleType = Enum.ScaleType.Slice,
				SliceCenter = Assets.Meta.navSelected.slice,
				SliceScale = 40 / Assets.Meta.navSelected.height,
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.new(0.5, 0, 0, 20),
				Size = UDim2.new(1, 0, 0, 40),
				ZIndex = 6,
				Parent = stepsBox,
			})
			Art.apply(pill, "ui_nav_tab_selected")
			local label = Ui.text({
				Text = STEP_NAMES[currentStep],
				FontFace = Theme.Font.display,
				TextSize = 18,
				TextColor3 = C.label,
				TextXAlignment = Enum.TextXAlignment.Center,
				TextWrapped = false,
				Size = UDim2.fromScale(1, 1),
				ZIndex = 7,
				Parent = pill,
			})
			Ui.new("UIStroke", { Color = C.labelStroke, Thickness = 1, Parent = label })
			return
		end
		-- A short strip (under the flour gauge on a short screen) puts the chips in one row.
		local cols = if stripH < 80 then #list else 3
		local rows = math.ceil(#list / cols)
		local chipW = (gridW - gap * (cols - 1)) / cols
		local chipH = math.min((stripH - gap * (rows - 1)) / rows, 72)
		local top = (stripH - (chipH * rows + gap * (rows - 1))) / 2
		local textSize = math.clamp(math.floor(chipH * 0.36), if cols > 3 then 14 else 18, 26)
		for i, step in list do
			local col, row = (i - 1) % cols, (i - 1) // cols
			local chip = Ui.new("Frame", {
				Name = "Step_" .. step,
				BackgroundTransparency = 1,
				Position = UDim2.fromOffset(col * (chipW + gap), top + row * (chipH + gap)),
				Size = UDim2.fromOffset(chipW, chipH),
				ZIndex = 6,
				Parent = stepsBox,
			})
			local on = i == index
			if on then
				local pill = Ui.new("ImageLabel", {
					BackgroundTransparency = 1,
					ScaleType = Enum.ScaleType.Slice,
					SliceCenter = Assets.Meta.navSelected.slice,
					SliceScale = chipH / Assets.Meta.navSelected.height,
					Size = UDim2.fromScale(1, 1),
					ZIndex = 6,
					Parent = chip,
				})
				Art.apply(pill, "ui_nav_tab_selected")
			end
			local label = Ui.text({
				Text = string.format("%d %s", i, STEP_NAMES[step]),
				FontFace = Theme.Font.display,
				TextSize = textSize,
				-- Finished steps at full ink (Astra Reply 23: the faded label was 2.8:1).
				TextColor3 = if on then C.label else C.ink,
				TextXAlignment = Enum.TextXAlignment.Center,
				TextWrapped = false,
				Size = UDim2.fromScale(1, 1),
				ZIndex = 7,
				Parent = chip,
			})
			if on then
				Ui.new("UIStroke", { Color = C.labelStroke, Thickness = 2, Parent = label })
			end
		end
	end

	------------------------------------------------------------------------------------------
	-- State: the server's make record for the focused pizza, plus this client's actions in
	-- order. One per pizza is in flight; the rest wait. While the server has not applied the
	-- in-flight action (its record still has the signature it had when the action went out),
	-- the view applies it locally.

	local current: any = nil
	local pinHome: (glide: boolean) -> ()
	local pinTick: () -> ()
	local readyPulse: () -> ()
	local autoExcellent: () -> ()
	local queues: { [number]: { inFlight: any?, waiting: { any } } } = {}
	local live: any = nil -- the held drag: { kind = "flour" | "roll" | "ball" | "ladle" | "pot" | "cheese", input, mouse, button, ... }
	local finishing: number? = nil -- the pizza whose Next is on its way
	local finishingFrom = "" -- and the step it leaves

	-- The early-dough cue (MakeGuide.cue; MAKE-01): an arrow up at the real scoop from the gap
	-- under the flour crock, the crock pulsing twice. Supplied art: ui_tutorial_arrow. Its words,
	-- "Flour the board first.", are the footer's alone (MakeGuide.channels; the v49 audit found
	-- them in a chip here and in the footer at once), so the cue itself carries none. It takes no
	-- input, and it stays in the crock's column, clear of Undo.
	local cue = MakeGuide.cue()
	local cueL = StationLayout.flourCue(L, compact)
	local cueArrow = Ui.new("ImageLabel", {
		Name = "FlourFirstArrow",
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Fit,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(cueL.arrowX, cueL.arrowY),
		Size = UDim2.fromOffset(cueL.arrow, cueL.arrow),
		ZIndex = 14,
		Visible = false,
		Parent = dough,
	})
	Art.apply(cueArrow, "ui_tutorial_arrow")
	-- The flour step's line (MakeGuide.flour), nil once the dough is on the board, and where it
	-- shows (MakeGuide.channels: the footer, or the gauge card's quantity words, never both).
	local guideLine: MakeGuide.Line? = nil
	local guideChannels: MakeGuide.Channels = MakeGuide.channels(nil, false)
	-- While "Excellent" is about to move the step on by itself (autoExcellent), the step's "tap
	-- Next" lines would be stale: the footer stays quiet until it has moved on or been cancelled.
	local autoPending: string? = nil
	local stripList: { string } = {}
	local stepsKey = ""

	local function queueOf(id: number)
		local q = queues[id]
		if not q then
			q = { inFlight = nil, waiting = {} }
			queues[id] = q
		end
		return q
	end

	local function shown(pizza: any): any
		local m = copyMake(pizza.make)
		local q = queues[pizza.id]
		if q then
			if q.inFlight and signature(pizza.make) == q.inFlight.before then
				applyOp(m, q.inFlight)
			end
			for _, op in q.waiting do
				applyOp(m, op)
			end
		end
		return m
	end

	local FINISH = { finishDough = true, finishSauce = true, finishCheese = true }

	-- An action that will never land: if it was Next, its button stops saying "Adding...".
	local function dropped(id: number, op: any)
		if FINISH[op.action] and finishing == id then
			finishing = nil
		end
	end
	local function dropWaiting(id: number, q: any)
		for _, op in q.waiting do
			dropped(id, op)
		end
		q.waiting = {}
	end

	local pump: (number) -> ()
	pump = function(id: number)
		local q = queueOf(id)
		if q.inFlight or #q.waiting == 0 then
			return
		end
		local pizza = nil
		for _, p in (ctx.snapshot and ctx.snapshot.pizzas) or {} do
			if p.id == id then
				pizza = p
			end
		end
		if not pizza or pizza.stage ~= "topping" then
			dropWaiting(id, q)
			return
		end
		local op = table.remove(q.waiting, 1)
		op.before = signature(pizza.make)
		q.inFlight = op
		ctx.send(op.action, op.args, function(ok)
			q.inFlight = nil
			if not ok then
				-- Everything queued after a refused action was built on it.
				dropped(id, op)
				dropWaiting(id, q)
			end
			pump(id)
			ctx.refresh()
		end)
	end

	local function push(action: string, args: any)
		if not current then
			return
		end
		local id = current.id
		args.pizzaId = id
		table.insert(queueOf(id).waiting, { action = action, args = args })
		pump(id)
		ctx.refresh()
	end

	------------------------------------------------------------------------------------------
	-- Drawing

	local function toScreen(p: any): Vector2
		return Vector2.new(cx + p.x * F / 2, cy + p.y * F / 2)
	end
	local function toLocal(position: Vector3): Vector2
		local o = dough.AbsolutePosition
		return Vector2.new((position.X - o.X - cx) / (F / 2), (position.Y - o.Y - cy) / (F / 2))
	end

	local dustDrawn = 0
	local dustKey = ""
	local function drawFlour(m: any, extra: { any }?)
		local key = signature(m) .. "|" .. tostring(extra and #extra or 0)
		if key == dustKey then
			return
		end
		dustKey = key
		Ui.clear(dustLayer)
		dustDrawn = 0
		local dustD = 2 * Config.Make.flourRadius * F / 2
		local function stamp(p: any)
			dustDrawn += 1
			local s = toScreen(p)
			local excess = dustDrawn > Config.Make.flourPlenty
			local img = Ui.new("ImageLabel", {
				BackgroundTransparency = 1,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromOffset(s.X, s.Y),
				Size = if excess then UDim2.fromOffset(dustD * 0.45 / CLUMP_SHARE, dustD * 0.45 / CLUMP_SHARE) else UDim2.fromOffset(dustD / DUST_SHARE, dustD / DUST_SHARE),
				Rotation = (dustDrawn * 137.5) % 360,
				ImageTransparency = if excess then 0 else 1 - DUST_OPACITY,
				ZIndex = 2,
				Parent = dustLayer,
			})
			-- Past the plenty mark the extra flour shows as clumps (looks only).
			Art.apply(img, if excess then "fx_flour_clump" else "fx_flour_dust")
		end
		for _, strokeP in m.flour do
			for _, p in strokeP do
				stamp(p)
			end
		end
		for _, p in extra or {} do
			stamp(p)
		end
	end

	local ballShown = true
	-- Uploaded art draws nothing until it has loaded, and a label that is not on screen does not
	-- start loading: in Studio play each rolled key first showed blank for a frame or more, so
	-- the dough flashed see-through as its picture changed (Lawson 2026-10-28, real mouse: "I
	-- could see gaps of the asset switching"). The keys load with the station (Art.preload,
	-- where they are made) and are drawn under the ball before the first roll; until the key
	-- that should cover the dough has loaded, the key that last did stays drawn under it, or
	-- the ball stays up.
	local coverKey: ImageLabel? = nil -- the last base key drawn once it had loaded
	local waitKey: ImageLabel? = nil -- a base key drawn before it loaded (the tick redraws on load)
	-- The dough art's last turn (radians) and the pizza it was drawn for: each drawing turns the
	-- art as little as the outline allows (PrepGeometry.steadyEllipse), so it never spins.
	local artTurn = 0
	local artFor: number? = nil
	local function drawDough(m: any, S: any, previewing: boolean)
		local id = if current then current.id else nil
		if not m.placed or id ~= artFor then
			artTurn, artFor = 0, id
		end
		local drawn = G.steadyEllipse(G.ellipseOf(G.viewMatrix(S, F)), artTurn, ART_TOL)
		artTurn = drawn.angle
		local pl = G.bodyPlacement(drawn, DOUGH_BODY)
		local function place(img: ImageLabel)
			img.Size = UDim2.fromOffset(pl.width, pl.height)
			img.Rotation = pl.rotation
			img.Position = UDim2.fromOffset(cx + pl.offset.x, cy + pl.offset.y)
		end
		local rolled = #m.strokes > 0 or previewing
		if not m.placed then
			-- Hardening (Astra r19, not reproduced live): a ticket reset must not leave the ball
			-- faded from an earlier hand-off.
			ball.ImageTransparency = 0
			ball.Visible = false
			for _, k in keys do
				k.Visible = false
			end
			ballShown, waitKey = true, nil
			return
		end
		-- The ball until the first roll; then the rolled keys either side of the mean radius,
		-- the upper one crossfaded in. The ball hands off over 0.1 s on the same oval once a
		-- loaded key is under it.
		place(ball)
		ball.Visible = true
		if not rolled then
			if not ballShown then
				ballShown = true
				ball.ImageTransparency = 0
			end
			-- Even preloaded, a key is ready a frame or more after it is first drawn (the fourth
			-- took 0.38 s in Studio play), so each key not ready yet is drawn as one pixel under
			-- the ball's centre: by the first roll every key is.
			for _, k in keys do
				k.Visible = not k.IsLoaded
				k.Size, k.Position, k.Rotation = UDim2.fromOffset(1, 1), ball.Position, 0
				k.ZIndex, k.ImageTransparency = 3, 0
			end
			waitKey = nil
			return
		end
		local i1, i2, w = G.stateBlend(G.meanRadius(S))
		local base = keys[i1]
		local under: ImageLabel? = nil
		if base.IsLoaded then
			coverKey, waitKey = base, nil
		else
			under, waitKey = coverKey, base
		end
		for i, k in keys do
			local top = i == i2 and i2 ~= i1
			local on = i == i1 or (top and w > 0) or k == under
			k.Visible = on
			if on then
				place(k)
				if k == under then
					k.ZIndex, k.ImageTransparency = 2, 0
				else
					k.ZIndex = if top then 4 else 3
					k.ImageTransparency = if top then 1 - w else 0
				end
			end
		end
		if ballShown and (base.IsLoaded or under ~= nil) then
			ballShown = false
			ball.ImageTransparency = 0
			TweenService:Create(ball, HANDOFF, { ImageTransparency = 1 }):Play()
		end
	end

	-- The sauce field of a record (MakeSauce's replay memo: a frame with no new action replays
	-- nothing). Shared: read it, never change it.
	local function sauceField(m: any): { number }
		return (MakeSauce.replay(m.sauce))
	end

	-- The dough as it shows: the committed rolls plus the open pass of a held roll once the server
	-- would keep it (MakeDough.preview). It only grows while a pass is held, and the release
	-- commits exactly what was shown, so nothing snaps back. Also true when that pass shows.
	local function shownShape(m: any): (any, boolean)
		local open = if live and live.kind == "roll" and live.drag then live.drag.line() else nil
		return MakeDough.preview(m, open), MakeDough.keptPass(m, open) ~= nil
	end

	-- The drawn dough, eased onto the shown shape while it grows (DOUGH_EASE).
	local easedS: any = nil
	local easedFor: number? = nil
	local easedClock: number? = nil
	local doughEasing = false
	local function easeDough(m: any, S: any): any
		local id = if current then current.id else nil
		local now = Motion.now()
		local dt = if easedClock then math.clamp(now - easedClock, 0, 0.1) else 0
		easedClock = now
		if not easedS or easedFor ~= id or not m.placed or Motion.reduced() or G.meanRadius(S) < G.meanRadius(easedS) - 1e-6 then
			easedS, easedFor, doughEasing = S, id, false
			return S
		end
		local k = 1 - math.exp(-dt / DOUGH_EASE)
		local E = easedS
		local next = G.mat(E.a + (S.a - E.a) * k, E.b + (S.b - E.b) * k, E.c + (S.c - E.c) * k, E.d + (S.d - E.d) * k)
		local gap = math.max(math.abs(S.a - next.a), math.abs(S.b - next.b), math.abs(S.c - next.c), math.abs(S.d - next.d))
		if gap < 1e-4 then
			next = S
		end
		easedS, doughEasing = next, gap >= 1e-4
		return next
	end

	-- The record to draw (server + this client's actions) and the live drag's preview.
	-- The flour on the board as drawn: the stored stamps and the held drag's unsent ones.
	local function flourCount(m: any): number
		return MakeDough.stampCount(m) + (if live and live.kind == "flour" then #live.drag.points else 0)
	end
	-- The strip's current step. Before the dough is on the board it follows the flour meter,
	-- as the footer does: "flour" while the meter is short of its Ideal bracket, "dough" from
	-- there (MakeGuide's reading; the dough can be placed either way).
	local function stepNameOf(m: any?): string
		if not m then
			return "flour"
		elseif m.step ~= "dough" then
			return m.step
		elseif m.placed then
			return "roll"
		end
		return if MakeDough.flourGauge(flourCount(m)).state == "low" then "flour" else "dough"
	end
	-- Draws the strip again when the ticket's steps or the current step changed; never during
	-- a held drag (the strip does not change under the hand), so a pour that reaches the
	-- bracket moves the strip on when the scoop is let go.
	local function syncStrip()
		if live or not current or #stripList == 0 then
			return
		end
		local name = stepNameOf(shown(current))
		local key = table.concat(stripList, ",") .. "|" .. name
		if key ~= stepsKey then
			stepsKey = key
			renderSteps(stripList, name)
		end
	end
	-- The flour meter, the early-dough cue and the line they share with the footer, from what
	-- is true this instant. Run on every redraw and every frame of the flour step.
	local function applyGuide()
		local m = if current then shown(current) else nil
		local flouring = m ~= nil and m.step == "dough" and not m.placed
		local now = os.clock()
		if not flouring then
			guideLine = nil
			cue:clear()
		else
			local st = live
			local held = st ~= nil and st.kind == "flour"
			local line = MakeGuide.flour({
				count = flourCount(m),
				held = held,
				overBoard = held and st.over == true,
				landedAt = if held then st.flowAt else nil,
				now = now,
				early = cue:showing(now),
			})
			guideLine = line
		end
		-- One place for the words: the gauge card speaks only while the scoop is over the board
		-- and working (the phone's bare meter never does), the footer at every other moment. An
		-- empty text, never nil: FlourGauge's own default for a short count is "Keep pouring".
		guideChannels = MakeGuide.channels(guideLine, not gaugeInline, flourGauge.narrow)
		if flouring and m then
			flourGauge:set(flourCount(m), guideChannels.gauge, guideLine ~= nil and guideLine.warn)
		end
		-- The arrow and the pulse follow the early line itself, whose words are in the footer.
		local early = flouring and cue:showing(now) and guideLine ~= nil and guideLine.state == "early"
		cueArrow.Visible = early
		crockScale.Scale = (if early then cue:scale(now, Motion.reduced()) else 1) * cz.scoop.give
		syncStrip()
		-- A phone's bare meter shows once there is flour to measure or the scoop is in the hand
		-- (before that the first shift's glove stands in its cell, pointing at the scoop).
		flourGauge.frame.Visible = flouring and (not gaugeInline or (m ~= nil and flourCount(m) > 0) or (live ~= nil and live.kind == "flour"))
	end

	local function redraw()
		if not current then
			return
		end
		local m = shown(current)
		local S, previewing = shownShape(m)
		drawFlour(m, if live and live.kind == "flour" then live.drag.points else nil)
		if m.step == "dough" then
			drawDough(m, easeDough(m, S), previewing)
		else
			easedS, doughEasing = nil, false
			drawDough(m, S, false)
		end
		tubBall.Visible = not m.placed and not (live and live.kind == "ball")
		-- The flour amount gauge: while the board can still take flour (until the dough is
		-- pulled on), counting the held drag's stamps too.
		applyGuide()
		guide.Visible = m.step == "dough" and m.placed
		-- Sauce and cheese, on the dough as it is now (its shape is fixed once rolled).
		if m.step == "dough" then
			food.frame.Visible = false
			showGauge(false, 0)
			cz.showBowl(PrepFood.MAX_PINCHES)
			return
		end
		food.frame.Visible = true
		food:place(cx, cy, F, S)
		local field = sauceField(m)
		if live and live.kind == "ladle" and live.moved then
			field = table.clone(field)
			MakeSauce.spread(field, live.preview)
		end
		food:sauce(field, m.sauce.actions)
		local pinches = MakeCheese.pinches(m.cheese)
		if live and live.kind == "cheese" then
			for _, p in live.pending do
				table.insert(pinches, p)
			end
		end
		food:cheese(pinches)
		showGauge(m.step == "cheese", math.clamp(PrepFood.MAX_PINCHES - #pinches, 0, PrepFood.MAX_PINCHES))
		cz.showBowl(math.clamp(PrepFood.MAX_PINCHES - #pinches, 0, PrepFood.MAX_PINCHES))
	end

	------------------------------------------------------------------------------------------
	-- Input

	local function phaseOf(): string
		return if current then MakeDough.phase(shown(current)) else "none"
	end

	local function flourAllowed(): boolean
		if not current or current.make.step ~= "dough" then
			return false
		end
		local m = shown(current)
		return not m.placed and MakeDough.stampCount(m) < Config.Make.flourMaxStamps
	end

	-- Flour: MakeDough.flourDrag turns the held drag into batches (it closes one when the drag
	-- leaves the board or a batch is full). Each batch is checked here as the server will check
	-- it, so a batch that would be refused is dropped instead of clearing the queue behind it.
	local function sendFlour(points: { any })
		if current and MakeDough.validateFlour(shown(current), points) then
			push("flour", { points = points })
		end
	end
	local function flourAt(p: Vector2)
		local st = live
		if not st or st.kind ~= "flour" or not current then
			return
		end
		local room = Config.Make.flourMaxStamps - MakeDough.stampCount(shown(current))
		local before = #st.drag.points
		local landed = -before
		for _, batch in st.drag.move({ x = p.X, y = p.Y }, room) do
			landed += #batch
			sendFlour(batch)
		end
		landed += #st.drag.points
		-- "Keep pouring" follows the flour actually landing (MakeGuide): a stamp marks the flow,
		-- and so does the scoop travelling on over the board between two stamps of one pour.
		-- Off the board, or with the board full, nothing lands and the flow ends.
		st.over = p.Magnitude <= MakeDough.BOARD_EDGE
		if not st.over or room - before <= 0 then
			st.poured = false
		elseif landed > 0 then
			st.poured = true
			st.flowAt = os.clock()
		elseif st.poured then
			st.flowAt = os.clock()
		end
	end

	local function showScoop(position: Vector3)
		-- Astra's contact anchor (the floury bowl) on the pointer, turned with the scoop.
		local o = dough.AbsolutePosition
		cz.scoop:hold(position.X - o.X, position.Y - o.Y)
	end

	local function hold(kind: string, input: InputObject): any
		-- A hand on the tools takes the work back: "Excellent" clears off it, and the step no
		-- longer moves on by itself (cz.pressed, set where the wait is kept).
		if cz.pressed then
			cz.pressed()
		end
		return { kind = kind, input = input, mouse = isMouseButton(input), button = input.UserInputType, began = os.clock() }
	end

	local function placeBall()
		if current and phaseOf() == "dough" then
			push("placeDough", {})
		end
	end

	-- One pass of the pin (MakeDough.rollDrag), sent if the server would keep it.
	local function commitPass(line: any)
		if not current then
			return
		end
		local args = { x1 = line.x1, y1 = line.y1, x2 = line.x2, y2 = line.y2 }
		if (args.x2 - args.x1) ^ 2 + (args.y2 - args.y1) ^ 2 >= Config.Make.minStroke ^ 2 and MakeDough.validateRoll(shown(current), args) then
			push("rollDough", args)
		end
	end

	-- The pin in the hand: picked up from its rest (it pops as it is lifted), eased onto each
	-- pass's turn by the tick, and glided back to the rest when let go. pinOut while it is away
	-- from the rest, so the resting pin is never drawn twice.
	local pinOut = false
	local pinAngle = PIN_REST_TURN -- drawn
	local pinTarget = PIN_REST_TURN
	local pinClock: number? = nil
	local pinKey = {}
	local pinScale = Motion.scale(pin)
	local function pinPickUp()
		Motion.stop(pinKey)
		pin.Size = UDim2.fromOffset(pinLen / PIN_SHARE, pinLen / PIN_SHARE)
		if not pinOut then
			pinOut = true
			pinRest.Visible = false
			pinGrab.Visible = false
			pinAngle, pinTarget = PIN_REST_TURN, PIN_REST_TURN
			if not Motion.reduced() then
				Motion.pop(pinScale, 0.9, 1.06, 0.22)
			end
		end
		pinTarget = pinAngle
		pin.Rotation = pinAngle
		pinClock = nil
	end
	local function pinAway()
		pin.Visible = false
		Motion.stop(pinScale)
		pinScale.Scale = 1
		pinOut = false
		local away = current ~= nil and MakeDough.phase(shown(current)) == "roll"
		pinRest.Visible = away
		pinGrab.Visible = away
	end
	function pinHome(glide: boolean)
		if not pinOut or (live and live.kind == "roll") then
			return
		end
		if not glide or not pin.Visible or Motion.reduced() then
			Motion.stop(pinKey)
			pinAway()
			return
		end
		-- Back to the rest along an ease-out, turning the short way to the rest's own turn.
		local fromPos, fromSize, fromTurn = pin.Position, pin.Size, pinAngle
		local toPos, toSize = pinRest.Position, pinRest.Size
		local toTurn = PIN_REST_TURN + 360 * math.floor((fromTurn - PIN_REST_TURN) / 360 + 0.5)
		Motion.run(pinKey, PIN_HOME, function(t: number)
			local e = MotionPlan.easeOut(t)
			pin.Position = fromPos:Lerp(toPos, e)
			pin.Size = fromSize:Lerp(toSize, e)
			pinAngle = fromTurn + (toTurn - fromTurn) * e
			pin.Rotation = pinAngle
		end, pinAway)
	end
	function pinTick()
		local st = live
		if not st or st.kind ~= "roll" then
			pinClock = nil
			return
		end
		local now = Motion.now()
		local dt = if pinClock then math.clamp(now - pinClock, 0, 0.1) else 0
		pinClock = now
		if Motion.reduced() then
			pinAngle = pinTarget
		else
			pinAngle += (pinTarget - pinAngle) * (1 - math.exp(-dt / PIN_EASE))
		end
		pin.Rotation = pinAngle
	end

	-- Sauce and cheese are stored dough-local: the screen position mapped through the dough as
	-- it is now.
	local function toDoughLocal(position: Vector3): any
		local p = toLocal(position)
		return G.toDough(MakeDough.shape(shown(current)), { x = p.X, y = p.Y })
	end

	-- The shaker: chosen by a tap (or a drag) on the cheese bowl and kept in the hand until it is
	-- tapped back, the step or ticket changes or the station is left. Choosing and carrying it
	-- pour nothing (MakeCheese.pour starts only on a fresh press on the board).
	local shakerOn = false
	local function showShaker(position: Vector3?)
		shaker.Visible = position ~= nil
		-- The shaker's small supply bar shows over the board only: while the shaker rests by
		-- the bowl the tool column's own bar is beside it (and on a small phone the small one
		-- touched the step strip there).
		cz.handGauge.Visible = position ~= nil and toLocal(position).Magnitude <= MakeDough.BOARD_EDGE
		if position then
			local o = dough.AbsolutePosition
			shaker.Position = UDim2.fromOffset(position.X - o.X, position.Y - o.Y - 4)
			cz.handGauge.Position = UDim2.fromOffset(position.X - o.X, position.Y - o.Y - 4 - F * SHAKER_SIZE * 0.92)
		end
	end
	local function putShakerBack()
		pouring(false)
		shakerOn = false
		shaker.Visible = false
		cz.handGauge.Visible = false
		cz.showCoach(nil)
		shaker.Rotation = 0
		Motion.stop(shakerScale)
		shakerScale.Scale = 1
	end
	local function overBoard(position: Vector3): boolean
		return toLocal(position).Magnitude <= MakeDough.BOARD_EDGE
	end

	local ladleArt = ""
	local function showLadle(position: Vector3?, loaded: boolean)
		ladle.Visible = position ~= nil
		if position then
			-- Tipped to pour; flat on its back to spread. The bowl stays on the pointer either way.
			local tilt = if loaded then StationLayout.LADLE_POUR else StationLayout.LADLE_SPREAD
			local o = dough.AbsolutePosition
			local a = StationLayout.LADLE_CONTACT
			local x, y = StationLayout.toolCentre(position.X - o.X, position.Y - o.Y, ladleCanvas, ladleCanvas, a.x, a.y, tilt)
			ladle.Position = UDim2.fromOffset(x, y)
			ladle.Rotation = tilt
			local art = if loaded then "tool_ladle_loaded" else "tool_ladle_empty"
			if art ~= ladleArt then
				ladleArt = art
				Art.apply(ladle, art)
			end
		end
	end

	local function pourAt(q: any)
		if not current then
			return
		end
		local m = shown(current)
		local args = { x = q.x, y = q.y }
		if m.step == "sauce" and MakeSauce.validatePour(m.sauce, args) then
			push("pourSauce", args)
		end
	end
	-- A spread is checked here as the server will check it (it must cross sauce), so one that
	-- would be refused is dropped instead of clearing the queue behind it.
	local function sendSpread(points: { any })
		if not current or #points < 2 then
			return
		end
		local m = shown(current)
		local args = { points = points }
		if m.step == "sauce" and MakeSauce.validateSpread(m.sauce, args) then
			push("spreadSauce", args)
		end
	end
	local RECORD = 0.05 -- dough-local travel between recorded spread points
	local function clampReach(q: any): any
		local r = Config.Sauce.strokeReach
		return { x = math.clamp(q.x, -r, r), y = math.clamp(q.y, -r, r) }
	end
	-- Adds a point to the held spread. A very long drag (maxPoints points or maxSpread of travel)
	-- goes out as one spread and carries on as the next from its last point.
	local function extendSpread(st: any, q: any)
		local last = st.path[#st.path]
		local seg = math.sqrt((q.x - last.x) ^ 2 + (q.y - last.y) ^ 2)
		if st.length + seg > Config.Sauce.maxSpread then
			sendSpread(st.path)
			st.path, st.length = { last }, 0
		end
		table.insert(st.path, q)
		st.length += seg
		if #st.path >= Config.Sauce.maxPoints then
			sendSpread(st.path)
			st.path, st.length = { q }, 0
		end
	end
	local function ladleAt(position: Vector3)
		local st = live
		if not st or st.kind ~= "ladle" or not current then
			return
		end
		if not st.moved and (Vector2.new(position.X, position.Y) - st.start).Magnitude >= Config.Sauce.tapPixels then
			st.moved = true
		end
		showLadle(position, not st.moved)
		if st.moved then
			local q = clampReach(toDoughLocal(position))
			local last = st.path[#st.path]
			if (q.x - last.x) ^ 2 + (q.y - last.y) ^ 2 >= RECORD * RECORD then
				extendSpread(st, q)
			end
			st.preview = table.clone(st.path)
			if st.preview[#st.preview] ~= q then
				table.insert(st.preview, q)
			end
			redraw()
		end
	end

	-- Cheese: pinches still allowed on this pizza (the server's cap), counting the unsent ones.
	local function cheeseRoom(st: any): number
		return PrepFood.MAX_PINCHES - MakeCheese.count(shown(current).cheese) - #st.pending
	end
	-- Sends the held sprinkle's unsent pinches: one batch if a batch gap has passed, or all of
	-- them (release, a break in the stroke). A batch that would be refused is dropped, and the
	-- next one starts a new stroke.
	local function flushCheese(st: any, all: boolean)
		while #st.pending > 0 and current do
			if not all and os.clock() - st.lastFlush < Config.Cheese.batchGap then
				return
			end
			local batch = {}
			while #batch < Config.Cheese.batchSize and #st.pending > 0 do
				table.insert(batch, table.remove(st.pending, 1))
			end
			local args = { newStroke = st.first, points = batch }
			if MakeCheese.validate(shown(current).cheese, args) then
				push("addCheese", args)
				st.first = false
			else
				st.first = true
			end
			st.lastFlush = os.clock()
			if not all then
				return
			end
		end
	end
	-- Queues a held pour's pinches: past the server's reach nothing lands, and the pinches after
	-- such a gap are a new stroke (the server checks the spacing within one). Returns how many.
	local function emitCheese(st: any, pinches: { any }): number
		local n = 0
		for _, p in pinches do
			if p.x * p.x + p.y * p.y > PrepFood.PINCH_REACH * PrepFood.PINCH_REACH then
				st.gap = true
			elseif cheeseRoom(st) > 0 then
				if st.gap and st.any then
					flushCheese(st, true)
					st.first = true
					st.any = false
				end
				st.gap = false
				st.any = true
				table.insert(st.pending, p)
				n += 1
			end
		end
		return n
	end
	local function cheeseAt(position: Vector3)
		local st = live
		if not st or st.kind ~= "cheese" or not current then
			return
		end
		showShaker(position)
		emitCheese(st, st.pour.move(toDoughLocal(position), overBoard(position), os.clock()))
		flushCheese(st, false)
		redraw()
	end

	local beginCheese: (InputObject) -> ()

	local function endLive(commit: boolean, input: InputObject?)
		local st = live
		if not st then
			return
		end
		live = nil
		-- Let go, the scoop goes back to its crock.
		cz.scoop:letGo(commit)
		if st.kind ~= "roll" then
			pin.Visible = false
		end
		carried.Visible = false
		ladle.Visible = false
		if st.kind == "flour" then
			local batch = st.drag.close()
			if commit and batch then
				sendFlour(batch)
			end
			-- Let go (or cancelled, or the station left): the pour words go at once, and the
			-- strip moves on if the pour reached the bracket.
			applyGuide()
		elseif st.kind == "roll" then
			-- A pin carried but never brought onto the dough rolled nothing.
			local last = if st.drag then st.drag.close() else nil
			if commit and last then
				commitPass(last)
			end
			pinHome(commit)
		elseif st.kind == "ball" then
			if commit and input then
				local p = toLocal(input.Position)
				-- A tap on the tub, or a drag released over the board, pulls the dough on.
				if not st.dragged or p.Magnitude <= 1 / 0.9 then
					placeBall()
				end
			end
		elseif st.kind == "ladle" then
			if commit and current then
				if not st.moved then
					-- A tap: one ladle where the press landed.
					pourAt(st.q0)
				else
					if input then
						local q = clampReach(toDoughLocal(input.Position))
						local last = st.path[#st.path]
						if q.x ~= last.x or q.y ~= last.y then
							extendSpread(st, q)
						end
					end
					sendSpread(st.path)
				end
			end
		elseif st.kind == "pot" then
			-- Dragged from the pot: pours where it is released, if that is on the dough.
			if commit and input and st.dragged and current then
				local q = toDoughLocal(input.Position)
				if q.x * q.x + q.y * q.y <= G.CRUST * G.CRUST then
					pourAt(q)
				end
			end
		elseif st.kind == "cheese" then
			-- Every pinch already drawn goes out; a ticket switch (commit false) drops them. The
			-- pour stops at once; the shaker stays in the hand.
			shaker.Rotation = 0
			pouring(false)
			food:drop(nil)
			if commit then
				flushCheese(st, true)
				if current then
					cz.cheerDue = { id = current.id, y = shaker.Position.Y.Offset }
				end
			end
		end
		redraw()
	end

	local function rollAt(position: Vector3)
		local st = live
		if not st or st.kind ~= "roll" then
			return
		end
		local p = toLocal(position)
		local o = dough.AbsolutePosition
		pin.Position = UDim2.fromOffset(position.X - o.X, position.Y - o.Y)
		pin.Visible = true
		if not st.drag then
			-- Carried from its rest: the first pass starts where it first comes over the board.
			if p.Magnitude > 1 / 0.9 then
				return
			end
			st.drag = MakeDough.rollDrag({ x = p.X, y = p.Y })
		end
		p = Vector2.new(math.clamp(p.X, -Config.Make.strokeReach, Config.Make.strokeReach), math.clamp(p.Y, -Config.Make.strokeReach, Config.Make.strokeReach))
		local ended = st.drag.move({ x = p.X, y = p.Y })
		if ended then
			-- A turn: the pass just rolled is kept, and the next one starts where it turned.
			commitPass(ended)
		end
		local axis = st.drag.axis
		if axis then
			-- The pin lies across the pass and rolls along it; a pass back the other way keeps
			-- its turn (MakeDough.pinTurn). The tick eases it there.
			pinTarget = MakeDough.pinTurn(axis, pinTarget)
		end
		redraw()
	end

	-- A held drag whose release never arrived (focus lost, window switched) would block every
	-- new press, Undo and Next until a ticket or station change. Cut's rule: a new press of the
	-- drag's own mouse button means its release was lost (the button can't be pressed again
	-- without being released, and Roblox may hand the new press the same InputObject, so its
	-- identity can't tell); a finger's drag is stale once its touch ended. With no input, a
	-- button was clicked: that click is a new press of mouse button 1. A stale flour drag keeps
	-- the dust it laid and a stale sprinkle its cheese; a stale roll, dough carry, pour or spread is
	-- dropped.
	local function stale(st: any, input: InputObject?): boolean
		if st.mouse then
			if input then
				return isMouseButton(input) and input.UserInputType == st.button
			end
			return st.button == Enum.UserInputType.MouseButton1
		end
		local state = st.input.UserInputState
		return state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel
	end
	local function dropStale(input: InputObject?)
		local st = live
		if st and stale(st, input) then
			endLive(st.kind == "flour" or st.kind == "cheese")
		end
	end
	-- Any new press, wherever it lands (a button, the tab bar), drops a stale drag before its
	-- release could be taken for the drag's own. A drag begun by this same press (its handler
	-- may run first) is under 0.1 s old; a mouse can't release and press again that fast.
	ctx.connect(UserInputService.InputBegan, function(input: InputObject)
		local st = live
		if st and isPress(input) and os.clock() - st.began > 0.1 then
			dropStale(input)
		end
	end)

	function beginCheese(input: InputObject)
		live = hold("cheese", input)
		live.pour = MakeCheese.pour()
		live.pending, live.first, live.any, live.gap, live.lastFlush = {}, true, false, false, -math.huge
		showShaker(input.Position)
		-- New pinches fall from the shaker's middle to where they land (MakeLayers' FALL).
		food:drop(Vector2.new(0, -(4 + F * SHAKER_SIZE * 0.5)))
		emitCheese(live, live.pour.press(toDoughLocal(input.Position), overBoard(input.Position), os.clock()))
		flushCheese(live, false)
		redraw()
	end

	pad.InputBegan:Connect(function(input: InputObject)
		if not isPress(input) or not current then
			return
		end
		dropStale(input)
		if live then
			return
		end
		local p = toLocal(input.Position)
		if p.Magnitude > 1 / 0.9 then
			return
		end
		-- Flour and the roll start from their tools (the crock, the resting pin), never from a
		-- press on the board (Lawson 2026-12-02: pick up every tool, then drag it over).
		if shown(current).step == "sauce" then
			-- Undecided until it moves tapPixels (a spread) or ends (a pour).
			live = hold("ladle", input)
			live.start = Vector2.new(input.Position.X, input.Position.Y)
			live.q0 = clampReach(toDoughLocal(input.Position))
			live.path, live.length, live.moved = { live.q0 }, 0, false
			showLadle(input.Position, true)
		elseif shown(current).step == "cheese" and shakerOn then
			-- A fresh press with the shaker in the hand pours while it is held.
			beginCheese(input)
		end
	end)
	pot.InputBegan:Connect(function(input: InputObject)
		if isPress(input) then
			dropStale(input)
		end
		if isPress(input) and not live and current and shown(current).step == "sauce" then
			live = hold("pot", input)
			live.start, live.dragged = Vector2.new(input.Position.X, input.Position.Y), false
			showLadle(input.Position, true)
		end
	end)
	bowl.InputBegan:Connect(function(input: InputObject)
		if isPress(input) then
			dropStale(input)
		end
		if isPress(input) and not live and current and shown(current).step == "sauce" and cz.goNext then
			-- The bowl is the next step's tool (Lawson, 23 Dec 2026: "clicking the visible cheese
			-- bowl during sauce could take the player straight to cheese instead of requiring
			-- Next: cheese"): with enough sauce on, a press on it moves on as Next would, and the
			-- same press picks the shaker up. Without, nothing happens: the bowl is still dim
			-- and the strip says what the sauce needs.
			if not cz.goNext() or shown(current).step ~= "cheese" then
				return
			end
		end
		if isPress(input) and not live and current and shown(current).step == "cheese" then
			if shakerOn then
				-- A second tap puts the shaker back.
				putShakerBack()
			else
				-- Picked up: it follows the pointer and pours nothing until a fresh press on the
				-- board.
				live = hold("carry", input)
				shakerOn = true
				showShaker(input.Position)
				if not Motion.reduced() then
					Motion.pop(shakerScale, 0.9, 1.08, 0.22)
				end
			end
		end
	end)
	crock.InputBegan:Connect(function(input: InputObject)
		if isPress(input) then
			dropStale(input)
		end
		if isPress(input) and not live and flourAllowed() then
			-- The scoop comes out of the crock; dust lands once it is over the board.
			live = hold("flour", input)
			live.drag = MakeDough.flourDrag()
			live.over, live.poured, live.flowAt = overBoard(input.Position), false, nil
			-- Picking up the scoop ends the early-dough cue at once.
			cue:clear()
			showScoop(input.Position)
			applyGuide()
		end
	end)
	pinGrab.InputBegan:Connect(function(input: InputObject)
		if isPress(input) then
			dropStale(input)
		end
		if isPress(input) and not live and phaseOf() == "roll" then
			-- Picked up: it follows the pointer and rolls once it is over the dough.
			live = hold("roll", input)
			pinPickUp()
			rollAt(input.Position)
		end
	end)
	tub.InputBegan:Connect(function(input: InputObject)
		if isPress(input) then
			dropStale(input)
		end
		if isPress(input) and not live and phaseOf() == "dough" then
			live = hold("ball", input)
			live.start, live.dragged = input.Position, false
		elseif isPress(input) and not live and phaseOf() == "flour" then
			-- Too early (a tap, or the start of a drag): the dough stays in its tub, the real
			-- scoop pulses twice and the cue says what comes first. Another press starts the
			-- same cue over.
			cue:start(os.clock())
			applyGuide()
		end
	end)

	local function ownsInput(input: InputObject): boolean
		local st = live
		if not st then
			return false
		end
		if st.mouse then
			return input.UserInputType == Enum.UserInputType.MouseMovement
		end
		return input == st.input
	end
	ctx.connect(UserInputService.InputChanged, function(input: InputObject)
		local st = live
		if not st and shakerOn and input.UserInputType == Enum.UserInputType.MouseMovement then
			-- The chosen shaker hovers with the mouse (a finger leaves it where it was let go).
			showShaker(input.Position)
			return
		end
		if not st or not ownsInput(input) then
			return
		end
		if st.kind == "ladle" then
			ladleAt(input.Position)
			return
		elseif st.kind == "pot" then
			if (Vector2.new(input.Position.X, input.Position.Y) - st.start).Magnitude >= Config.Sauce.tapPixels then
				st.dragged = true
			end
			showLadle(input.Position, true)
			return
		elseif st.kind == "cheese" then
			cheeseAt(input.Position)
			return
		elseif st.kind == "carry" then
			if not st.mouse and overBoard(input.Position) then
				-- A finger dragged from the bowl onto the pizza pours, as the flour and the sauce do
				-- from their tools; it used to carry the shaker across and pour nothing until it was
				-- lifted and pressed again (device pass 2026-12-18). A mouse keeps the two steps.
				beginCheese(input)
				return
			end
			showShaker(input.Position)
			return
		end
		if st.kind == "flour" then
			showScoop(input.Position)
			flourAt(toLocal(input.Position))
			redraw()
		elseif st.kind == "roll" then
			rollAt(input.Position)
		elseif st.kind == "ball" then
			local travel = (Vector2.new(input.Position.X, input.Position.Y) - Vector2.new(st.start.X, st.start.Y)).Magnitude
			if travel >= DRAG_START then
				st.dragged = true
				local d = G.BALL * F / DOUGH_BODY.alphaX
				carried.Size = UDim2.fromOffset(d, d)
				local o = dough.AbsolutePosition
				carried.Position = UDim2.fromOffset(input.Position.X - o.X, input.Position.Y - o.Y)
				carried.Visible = true
				redraw()
			end
		end
	end)
	ctx.connect(UserInputService.InputEnded, function(input: InputObject)
		local st = live
		if not st or not isPress(input) then
			return
		end
		if (st.mouse and input.UserInputType ~= st.button) or (not st.mouse and input ~= st.input) then
			return
		end
		endLive(true, input)
	end)
	-- The window losing focus stops a pour at once (the release may never arrive).
	ctx.connect(UserInputService.WindowFocusReleased, function()
		local st = live
		if st and (st.kind == "cheese" or st.kind == "flour") then
			endLive(true)
		end
	end)

	-- Undo, inside the current step: the dough step takes back the last roll, then the ball, then
	-- the last flour batch; the sauce step the last pour or spread; the cheese step the last
	-- sprinkle, all of it.
	local function canUndo(m: any): boolean
		if m.step == "dough" then
			return #m.flour > 0 or m.placed
		elseif m.step == "sauce" then
			return #m.sauce.actions > 0
		elseif m.step == "cheese" then
			return #m.cheese.strokes > 0
		end
		return false
	end
	local UNDO = { dough = "undoDough", sauce = "undoSauce", cheese = "undoCheese" }
	local function doUndo()
		dropStale()
		if live or not current then
			return
		end
		local m = shown(current)
		if canUndo(m) then
			push(UNDO[m.step], {})
		end
	end
	local undo = Widgets.button("Undo", doUndo, "secondary")
	undo:setIcon("icon_undo")
	do
		local x, y = cell(1, 2)
		local w = if compact then math.max(86, cellW) else cellW
		undo.frame.AnchorPoint = Vector2.new(0.5, 0.5)
		undo.frame.Position = UDim2.fromOffset(x + cellW / 2, y + cellH / 2)
		undo.frame.Size = UDim2.fromOffset(w, math.max(56, math.min(cellH * 0.6, 64)))
		undo.frame.ZIndex = 5
		undo.frame.Parent = dough
	end
	-- Rail action for the board's steps: on to the next step once this one's minimum is met.
	-- Shares the Make action slot with Topping's Send to oven.
	local function canFinish(m: any): boolean
		if m.step == "dough" then
			return MakeDough.canFinish(m)
		elseif m.step == "sauce" then
			return MakeSauce.canFinish(m.sauce)
		elseif m.step == "cheese" then
			return MakeCheese.canFinish(m.cheese)
		end
		return false
	end
	local NEXT = { dough = "finishDough", sauce = "finishSauce", cheese = "finishCheese" }
	-- A step finished well gets the "Excellent" chip (Praise; Lawson 2026-12-01, laid out by
	-- Astra Reply 23) in the feedback slot under the step strip: the board stays clear. A phone
	-- has no slot to spare, so it sits on the step cell for its 1.1 s. The step's own grade from
	-- the same record the server grades (memoised on the record's signature: the tick asks).
	local worthyMemo: { sig: string, worthy: boolean, score: number }? = nil
	local function stepWorthy(m: any): boolean
		local sig = m.step .. "|" .. signature(m)
		if worthyMemo and worthyMemo.sig == sig then
			return worthyMemo.worthy
		end
		local score, saved = 0, false
		if m.step == "dough" then
			score = MakeDough.grade(m).score
		elseif m.step == "sauce" then
			local g = MakeSauce.grade(m.sauce)
			score, saved = g.score, g.detail.saved == true
		elseif m.step == "cheese" then
			score = MakeCheese.grade(m.cheese).score
		end
		local w = Praise.worthy(score, saved)
		worthyMemo = { sig = sig, worthy = w, score = score }
		return w
	end
	-- The step's own score as it stands, from the same memo.
	function cz.score(m: any): number
		stepWorthy(m)
		return (worthyMemo :: any).score
	end
	-- `landing`: the word comes down on the pizza first (Praise.land) and its chip then waits in
	-- the slot until the step moves on; without it (a step left by Next, or praised again after
	-- the hand came back) the chip alone, for `stay` seconds when given.
	local function showPraise(landing: boolean?, stay: number?)
		local slotY = if gaugeInline then stepsY + cellH / 2 else stepsY + stripH + (cellH - stripH) / 2
		local rest = Vector2.new(stepsX + gridW / 2, slotY)
		if landing then
			Praise.land(frame, { at = Vector2.new(cx, cy), span = mat, rest = rest, restW = gridW, compact = compact, stay = stay or Praise.AUTO })
		else
			Praise.show(frame, rest, compact, gridW, stay)
		end
	end
	-- The step whose chip already showed by itself (pizza id | step), so Next never shows it twice.
	local praisedKey: string? = nil

	-- On to the next step: the rail's Next, or by itself once the step reaches "Excellent".
	local function goNext(): boolean
		dropStale()
		if live or not current or finishing == current.id then
			return false
		end
		local m = shown(current)
		if not NEXT[m.step] or not canFinish(m) then
			return false
		end
		finishing, finishingFrom = current.id, m.step
		push(NEXT[m.step], { from = m.step })
		if praisedKey ~= current.id .. "|" .. m.step and stepWorthy(m) then
			showPraise()
		end
		return true
	end
	cz.goNext = goNext
	-- "Send to oven" straight from the cheese step, for a pizza with no toppings to add (Lawson
	-- 2026-12-02 asked for the shortcut as a second option on hover; 2026-12-22: that option
	-- "doesn't fit very well and seems to pop up too quickly"). So there is one button in one
	-- place on every device: with an oven free, the slot's own button reads "Send to oven" on
	-- the cheese step, finishes the cheese and sends the pizza in one press, and hops once when
	-- the cheese is enough. With the ovens busy it stays Next, and the pizza waits on the
	-- toppings step as it always did.
	local ovenAfter: number? = nil -- the pizza whose finished cheese goes straight to the oven
	local direct = false -- the slot's button sends this pizza to the oven
	local directPulsed: number? = nil -- the pizza whose button has hopped
	local coverCheck = { id = nil :: number?, count = -1, value = false } -- the "cheese all over" answer and what it is for
	local nextButton = Widgets.button("Next: sauce", function()
		-- The step before this one moved on by itself a moment ago: a press this soon was meant
		-- for it (its Next stood here), so it is not this step's Next or Send. The next one counts.
		if ctx.justMoved and ctx.justMoved() and cz.nextButton then
			cz.nextButton:forgive()
			return
		end
		local id = if current then current.id else nil
		local toOven = direct
		if goNext() and toOven then
			ovenAfter = id
		end
	end)
	cz.nextButton = nextButton
	nextButton.frame.Size = UDim2.fromScale(1, 1)
	nextButton.frame.Visible = false
	nextButton.frame.Parent = ctx.actionHost("Topping")

	------------------------------------------------------------------------------------------

	local station = { frame = frame }
	local lastBoardStep: string? = nil

	function station.refresh(snap: any)
		toppings.refresh(snap)
		local focus = ctx.focusPizza(snap, "topping")
		if current and (not focus or focus.id ~= current.id) then
			-- Another ticket: a held drag stays with the pizza it started on, so drop it, and the
			-- shaker goes back.
			endLive(false)
			putShakerBack()
			cue:clear()
			Praise.clear(frame)
		end
		current = focus
		-- The board shows the dough, sauce and cheese steps; the toppings step is the Topping
		-- view. The server's step decides (a Next still on its way keeps the board).
		local onBoard = current ~= nil and ON_BOARD[current.make.step] == true
		if finishing and (not current or current.id ~= finishing or current.make.step ~= finishingFrom) then
			finishing = nil
		end
		-- A pizza sent from the cheese step goes on to the oven once its cheese is done.
		if ovenAfter then
			if not current or current.id ~= ovenAfter then
				ovenAfter = nil
			elseif current.make.step == "toppings" then
				ovenAfter = nil
				toppings.sendNow()
			elseif current.make.step == "cheese" and finishing == nil then
				ovenAfter = nil -- the finish was refused
			end
		end
		dough.Visible = onBoard
		toppingHolder.Visible = not onBoard
		nextButton.frame.Visible = onBoard
		if not onBoard and direct then
			direct = false
			nextButton:setIcon(nil)
		end
		toppings.sendButton.frame.Visible = not onBoard
		local customer = current and ctx.customer(snap, current.ticketId)
		local recipe = customer and Recipes.ById[customer.order.recipe]
		local m = if current then shown(current) else nil
		local step = if m then m.step else "dough"
		local phase = if m then MakeDough.phase(m) else "none"
		local cheerAt = if current then current.id .. "|" .. step else ""
		if cheerAt ~= cz.cheerAt then
			-- A cheer belongs to the step it was earned on.
			cz.cheerAt, cz.cheerDue = cheerAt, nil
			Praise.clear(frame, true)
		end
		stripList = if onBoard then stepsFor(recipe) else {}
		syncStrip()
		if shakerOn and not (onBoard and m and m.step == "cheese") then
			-- The cheese step is over (or not on screen): the shaker goes back.
			endLive(true)
			putShakerBack()
		end
		if onBoard and m then
			-- Each step's own tools in the two tool cells.
			local inDough = step == "dough"
			-- Once the dough is on the board the crock and tub make way for the pin.
			local rolling = inDough and phase == "roll"
			crock.Visible, tub.Visible = inDough and not rolling, inDough and not rolling
			-- The resting pin is away while it is in the hand or gliding back.
			pinRest.Visible = rolling and not pinOut
			pinGrab.Visible = rolling and not pinOut
			if rolling ~= pinShown then
				pinShown = rolling
				if rolling and not pinOut and not Motion.reduced() then
					-- In from the station's left edge, along the ease-out.
					Motion.run(pinSlideKey, PIN_SLIDE, function(t: number)
						local e = MotionPlan.easeOut(t)
						pinRest.Position = UDim2.fromOffset(restX - (restX + pinLen / 2) * (1 - e), restY)
					end)
				else
					Motion.stop(pinSlideKey)
					pinRest.Position = UDim2.fromOffset(restX, restY)
				end
			end
			pot.Visible, bowl.Visible = not inDough, not inDough
			-- A step change (Next, or Excellent moving on by itself) settles the step's own tools
			-- in: up 8 px over the default 0.22 s transition. Reduced motion: no movement.
			local boardStep = current.id .. "|" .. step
			if boardStep ~= lastBoardStep then
				local first = lastBoardStep == nil
				lastBoardStep = boardStep
				if not first and not Motion.reduced() then
					for _, tool in { crock, tub, pot, bowl } do
						if tool.Visible then
							Motion.settle(tool, 8, Motion.T.stateFade)
						end
					end
				end
			end
			undo:setEnabled(canUndo(m))
			local busy = finishing ~= nil
			nextButton:setEnabled(not busy and ON_BOARD[step] == true and canFinish(m))
			local nextLabel = if step == "dough" then "Next: sauce"
				elseif step == "sauce" then "Next: cheese"
				elseif recipe and #recipe.toppings > 0 then "Next: toppings"
				else "Next: finish"
			local toOven = step == "cheese" and not (recipe and #recipe.toppings > 0) and ctx.freeOvenSlot(snap) == true
			if toOven ~= direct then
				direct = toOven
				nextButton:setIcon(if direct then "icon_oven_white" else nil)
			end
			-- The label, and on it the count of the wait before an Excellent step moves on (cz.countNext).
			cz.nextBase = if busy then (if direct then "Sending..." else "Adding...") elseif direct then "Send to oven" elseif compact then "Next" else nextLabel
			cz.nextCount = nil
			if cz.countNext then
				cz.countNext()
			else
				nextButton:setLabel(cz.nextBase)
			end
			-- One hop when the cheese is all over, the tutorial's own check (enough pinches on the
			-- pizza, spread evenly, no bare-patch advice), looked at once per pinch count and
			-- never while a pour is held, so it answers the release. Once a pizza, never under
			-- reduced motion. (Until 23 Dec 2026 it hopped at the first pinch.)
			local covered = false
			if direct and not busy and directPulsed ~= current.id and not (live and live.kind == "cheese") then
				local pinches = MakeCheese.pinches(m.cheese)
				if coverCheck.id ~= current.id or coverCheck.count ~= #pinches then
					coverCheck.id, coverCheck.count = current.id, #pinches
					local _, inside, spread = MakeCheese.score(pinches)
					coverCheck.value = inside >= Config.Cheese.fewBelow and spread >= Config.Cheese.bunchedBelow and CheeseAdvice.makeLine(pinches, MakeDough.shape(m)) == nil
				end
				covered = coverCheck.value
			end
			if covered then
				directPulsed = current.id
				if not Motion.reduced() then
					Motion.pop(Motion.scale(nextButton.frame), 1, 1.1, 0.32)
				end
			end
			crock.ImageTransparency = if flourAllowed() then 0 else 0.45
			cz.scoop:sync(crock.Visible, crock.ImageTransparency)
			tub.ImageTransparency = if phase == "dough" then 0 else 0.45
			pot.ImageTransparency = if step == "sauce" then 0 else 0.45
			-- The bowl is lit on its own step, and on the sauce step once the sauce is enough:
			-- a press on it then moves on to the cheese (the bowl's handler).
			bowl.ImageTransparency = if step == "cheese" or (step == "sauce" and canFinish(m)) then 0 else 0.45
			redraw()
		end
	end

	-- One modest pulse of Next the moment the dough shows ready (Astra r19), on every shift; it
	-- never moves on by itself.
	local pulsed: { [number]: boolean } = {} -- pizzas whose ready pulse has played
	local nextScale = Motion.scale(nextButton.frame)
	function readyPulse()
		if not current or current.make.step ~= "dough" then
			return
		end
		local m = shown(current)
		local isReady = m.placed and MakeDough.ready((shownShape(m)))
		if isReady and not pulsed[current.id] and not Motion.reduced() then
			Motion.pop(nextScale, 1, 1.08, 0.32)
		end
		-- Undo below ready lets it pulse again when the dough is ready once more.
		pulsed[current.id] = isReady
	end

	-- "Excellent" moves on by itself (Lawson 2026-12-02: "once it reaches excellent, the
	-- excellent thing can pop up, and it can automatically then move you on to the next step in
	-- a smooth transition"). Once the hand is off the tools and the step's own grade is
	-- Excellent (Praise.worthy: saved sauce or a step score of 95+), the chip shows, and as it
	-- finishes its hold (Praise.ENTER + Praise.HOLD) the step moves on as Next would. A new
	-- press in that time, an Undo below Excellent, or another ticket cancels it.
	local autoKey = {}
	function autoExcellent()
		if live or not current or finishing then
			return
		end
		local m = shown(current)
		if not NEXT[m.step] or not canFinish(m) then
			return
		end
		local key = current.id .. "|" .. m.step
		if praisedKey == key or not stepWorthy(m) then
			return
		end
		praisedKey = key
		-- The word lands on the pizza the first time a step earns it; praised again after the
		-- hand came back, the chip alone says so. Either way the step waits Praise.AUTO
		-- seconds, counted on Next, before it moves on by itself.
		showPraise(cz.landed ~= key, Praise.AUTO)
		cz.landed = key
		autoPending = key
		cz.autoUntil = os.clock() + Praise.AUTO
		Motion.after(autoKey, Praise.AUTO, function()
			autoPending = nil
			local now = if current then shown(current) else nil
			if live or not now or current.id .. "|" .. now.step ~= key or not stepWorthy(now) or not canFinish(now) then
				-- Not this time: it may show again once the step is Excellent with the hand off.
				if praisedKey == key and not (now and current and current.id .. "|" .. now.step ~= key) then
					praisedKey = nil
				end
				return
			end
			ctx.stepMovedAt = os.clock()
			goNext()
		end)
	end
	-- A sprinkle let go short of "Excellent" is cheered where it is good for its amount
	-- (CheeseCoach.cheer): once for each word on a pizza, and only a better one after it. The word
	-- pops up on the half of the pizza the hand is not over. The next press clears it.
	cz.cheered = {}
	function cz.cheer()
		local due = cz.cheerDue
		if not due or live then
			return
		end
		cz.cheerDue = nil
		if not current or current.id ~= due.id or finishing then
			return
		end
		local m = shown(current)
		if m.step ~= "cheese" or stepWorthy(m) then
			return
		end
		local tier = CheeseCoach.cheer(cz.score(m), CheeseCoach.inside(MakeCheese.pinches(m.cheese)))
		if not tier or tier.from <= (cz.cheered[due.id] or 0) then
			return
		end
		cz.cheered[due.id] = tier.from
		Praise.cheer(frame, { at = Vector2.new(cx, cy + mat * (if due.y > cy then -0.2 else 0.2)), span = mat, word = tier.word, party = tier.party, bits = CheeseCoach.BITS })
	end
	-- A press on the tools while the step waits: the wait is over and the work is clear. Once
	-- the hand is off and the step is still Excellent, it is praised and waits again.
	function cz.pressed()
		Praise.clear(frame)
		if autoPending then
			Motion.stop(autoKey)
			autoPending = nil
			praisedKey = nil
		end
	end
	-- "Excellent" is showing and the step is about to move on by itself: no "tap Next" (or any
	-- other step line) under it. A fresh press, another ticket or the step moving on ends this.
	local function quietForExcellent(): boolean
		if not autoPending or live or not current then
			return false
		end
		return autoPending == current.id .. "|" .. shown(current).step
	end
	-- The wait counts down on the button that skips it: "Next: sauce  3", then 2, then 1, with
	-- a small hop on each count. Not on "Send to oven": nothing sends a pizza by itself.
	function cz.countNext()
		-- No label has been chosen yet: a layout just rebuilt with Make open and no pizza on a
		-- step that has a Next. The refresh that chooses one calls this again. (Found by the
		-- device sweep, 24 Dec 2026: setLabel(nil) raised an error once for each rebuild.)
		if cz.nextBase == nil then
			return
		end
		local left = 0
		if quietForExcellent() and not direct and cz.autoUntil then
			left = math.clamp(math.ceil(cz.autoUntil - os.clock()), 1, math.ceil(Praise.AUTO))
		end
		if left ~= cz.nextCount then
			local first = cz.nextCount == nil
			cz.nextCount = left
			nextButton:setLabel(if left > 0 then cz.nextBase .. "  " .. left else cz.nextBase)
			if left > 0 and not first and not Motion.reduced() then
				Motion.pop(nextScale, 1, 1.05, 0.2)
			end
		end
	end

	function station.tick(now: number)
		toppings.tick(now)
		pinTick()
		cz.scoop:tick(Motion.now(), live == nil and guideLine ~= nil and guideLine.state == "scoop")
		-- The drawn dough still easing onto its shape: draw the next step.
		if doughEasing then
			redraw()
		end
		readyPulse()
		autoExcellent()
		cz.cheer()
		cz.countNext()
		-- A base key drawn before its picture loaded: draw again once it has (drawDough).
		if waitKey and waitKey.IsLoaded then
			waitKey = nil
			redraw()
		end
		local st = live
		if st and st.kind == "flour" and not st.mouse and (st.input.UserInputState == Enum.UserInputState.Cancel or st.input.UserInputState == Enum.UserInputState.End) then
			-- A cancelled touch ends the pour at once; the flour already on the board stays.
			endLive(true)
			redraw()
		end
		-- The flour step's line follows the instant (flour landing or not, the cue's time).
		if current and current.make.step == "dough" then
			applyGuide()
		else
			syncStrip()
		end
		st = live
		local clock = os.clock()
		local dt = math.clamp(clock - (cz.tickAt or clock), 0, 0.1)
		cz.tickAt = clock
		if st and st.kind == "cheese" then
			if not st.mouse and (st.input.UserInputState == Enum.UserInputState.Cancel or st.input.UserInputState == Enum.UserInputState.End) then
				-- A cancelled touch stops the pour at once.
				endLive(true)
			else
				-- Held still, nothing falls (MakeCheese.pour is by movement): the bowl stays
				-- tipped while the strands and the shake die away, and they come back as the
				-- hand moves on. They follow the hand, not the pinches, and ease both ways, so a
				-- slow stroke pours in one unbroken stream. They stop for good off the board, or
				-- with no pinches left (the server's cap).
				local room = cheeseRoom(st)
				local held = not st.pour.stopped
				local falling = CheeseCoach.flowing(held, st.pour.stillFor(clock), room)
				-- With its picture, an emptied bowl stays tipped while held (nothing comes out).
				pouring(held and (room > 0 or cz.tiltedEmptyArt))
				if pourShown then
					cz.showFlow(CheeseCoach.ease(cz.flow, if falling then 1 else 0, dt, CheeseCoach.FLOW_EASE))
				end
				shaker.Rotation = if Motion.reduced() then 0 else SHAKE_DEGREES * cz.flow * math.sin(clock * SHAKE_RATE)
			end
		end
		-- The supply bars drain toward the true share.
		if cz.lowGlow then
			local low = cz.gaugeState == "low" and gauge.Visible
			cz.lowGlow.ImageTransparency = if not low then 1 elseif Motion.reduced() then 0.55 else 1 - 0.55 * (0.5 + 0.5 * math.sin(os.clock() * math.pi * 2 / Widgets.MOOD.pulse))
		end
		if cz.shareShown ~= nil and cz.shareTarget ~= nil and cz.shareShown ~= cz.shareTarget then
			cz.applyShare(CheeseCoach.ease(cz.shareShown, cz.shareTarget, dt, CheeseCoach.SUPPLY_EASE))
		end
		-- The coach line on the board follows the instant.
		local line: string? = nil
		if current and shakerOn and shown(current).step == "cheese" and not quietForExcellent() then
			local m = shown(current)
			st = live
			local pour = if st and st.kind == "cheese" then st.pour else nil
			local count = MakeCheese.count(m.cheese) + (if pour then #st.pending else 0)
			line = CheeseCoach.line({
				shakerOn = true,
				held = pour ~= nil and not pour.stopped,
				stillFor = if pour then pour.stillFor(clock) else 0,
				count = count,
				room = PrepFood.MAX_PINCHES - count,
			})
		end
		cz.showCoach(line)
	end

	function station.setActive(active: boolean)
		if not active then
			-- Leaving the station keeps the flour already poured (the held batch is sent, as a
			-- release would send it); any other held tool is dropped as before.
			endLive(live ~= nil and live.kind == "flour")
			cue:clear()
			applyGuide()
			pinHome(false)
			putShakerBack()
		end
	end

	-- A tool with nothing left to give (Astra r20, R20-05): the roll cap, the spread cap, the
	-- shaker's cap. Its line comes before any other advice in the pointer and in the strip, on
	-- every shift, so no line asks for a pass, spread or pinch the server would refuse. Each
	-- names the two ways on: Next, or Undo (which gives back the last roll, spread or sprinkle).
	local function exhaustedLine(m: any): string?
		if m.step == "dough" then
			-- A ready dough says so itself (and a pass on it is refused anyway, option B).
			if m.placed and #m.strokes >= Config.Make.maxStrokes and not MakeDough.ready(MakeDough.shape(m)) then
				return "No rolls left: tap Next, or Undo to roll again"
			end
		elseif m.step == "sauce" then
			local _, spreads = MakeSauce.counts(m.sauce)
			if spreads >= Config.Sauce.maxSpreads then
				return "No spreads left: tap Next, or Undo to spread again"
			end
		elseif m.step == "cheese" then
			if MakeCheese.count(m.cheese) >= PrepFood.MAX_PINCHES then
				return string.format("The shaker is empty: tap %s, or Undo to shake again", if direct then "Send to oven" else "Next")
			end
		end
		return nil
	end

	-- Why the rail's action is unavailable, on the hint strip.
	-- The cheese step's coverage guidance (CheeseAdvice, Astra 2026-12-01), worked out between
	-- pours only: a held pour adds pinches every batch, and the map takes about 16 ms.
	local function cheeseLine(m: any): string?
		if live and live.kind == "cheese" then
			return nil
		end
		return CheeseAdvice.makeLine(MakeCheese.pinches(m.cheese), MakeDough.shape(m))
	end

	function cz.shortLine(m: any): string?
		if live and live.kind == "cheese" then
			return nil
		end
		return CheeseCoach.short(cz.score(m), CheeseCoach.inside(MakeCheese.pinches(m.cheese)))
	end

	function station.status(snap: any): any
		if not current or not ON_BOARD[current.make.step] then
			return toppings.status(snap)
		end
		local m = shown(current)
		if quietForExcellent() then
			return nil
		end
		local spent = exhaustedLine(m)
		if spent then
			return { text = spent }
		end
		if m.step == "sauce" then
			local pours = MakeSauce.counts(m.sauce)
			if pours == 0 then
				return { text = "Tap the dough to pour a ladle of sauce" }
			elseif not MakeSauce.canFinish(m.sauce) then
				return { text = "Drag across the sauce to spread it" }
			end
			-- Every shift: one plain line about spill or crust sauce, Next still available.
			local advice = MakeSauce.advice(m.sauce)
			return if advice then { text = advice } else nil
		elseif m.step == "cheese" then
			if MakeCheese.count(m.cheese) == 0 then
				-- With the shaker in the hand the board's coach line has the words (CheeseCoach).
				return if shakerOn then nil else { text = "Tap the cheese to pick up the shaker" }
			end
			-- Every shift: specific coverage guidance while more cheese can still go on, and
			-- before there is enough to judge that, that it wants more.
			local line = cheeseLine(m) or cz.shortLine(m)
			return if line then { text = line } else nil
		end
		local phase = phaseOf()
		if guideLine then
			-- Flouring, until the dough is on the board: the flour line, unless the gauge card is
			-- saying it (MakeGuide.channels), when the footer stays quiet.
			local words = guideChannels.footer
			return if words then { text = words } else nil
		elseif phase == "roll" and #shown(current).strokes == 0 then
			return { text = "Pick up the rolling pin and roll it across the dough" }
		end
		return nil
	end

	-- The picture before the instruction line (Widgets.hintStrip): the step the pizza is on.
	function station.picture(_snap: any): string?
		if guideLine and guideLine.target == "scoop" then
			-- "Pick up the scoop": the scoop itself.
			return "tool_flour_scoop"
		end
		if current and STEP_ICON[current.make.step] then
			return STEP_ICON[current.make.step]
		end
		return nil
	end

	-- First-shift pointer, one lesson per part of the dough step, then Topping's own. The
	-- glove keeps clear of the tool column, the step label and Undo (Tutorial's hint.clear).
	local keepClear = { stepsBox, crock, tub, pot, bowl, pinGrab, undo.frame, gauge, flourGauge.frame, cueArrow }
	local hintFor: (any) -> any
	-- The pointer's text goes to the same footer as station.status (Main shows one or the
	-- other, never both), so each says only what the footer owns.
	function station.hint(snap: any): any
		if quietForExcellent() then
			return nil
		end
		local h = hintFor(snap)
		if h and current and current.make.step ~= "toppings" then
			h.clear = keepClear
		end
		return h
	end
	function hintFor(snap: any): any
		if not current then
			return nil
		end
		local side = if compact then "left" else "below"
		local toNext = if compact then "aboveLeft" else "left"
		-- An empty tool first, before what the step still needs (the strip shows the same line
		-- on later shifts, station.status).
		if ON_BOARD[current.make.step] then
			local spent = exhaustedLine(shown(current))
			if spent then
				-- Text only: Next and Undo are both fine ways on, so the glove points at neither.
				return { text = spent }
			end
		end
		if current.make.step == "sauce" or current.make.step == "cheese" then
			-- Until the step's first Next: what the sauce or cheese still needs, then Next.
			local m = shown(current)
			if m.step == "sauce" and not ctx.learned["Make.sauceNext"] then
				local field, pours, spreadMet = MakeSauce.replay(m.sauce)
				local saved, savedCoverage = MakeSauce.saved(field, pours)
				local coverage = if saved then savedCoverage :: number else MakeSauce.measure(field)
				if pours == 0 then
					return { target = pad, text = "Tap the dough to pour a ladle of sauce", from = side }
				elseif pours < Config.Sauce.targetPours and not (spreadMet and saved) then
					return { target = pad, text = string.format("Pour %d ladles in all, spread apart", Config.Sauce.targetPours), from = side }
				elseif not spreadMet then
					return { target = pad, text = "Drag across the sauce to spread it", from = side }
				elseif coverage < Config.Sauce.bareBelow then
					return { target = pad, text = "Spread it out to the crust, covering the bare spots", from = side }
				end
				-- Spill and crust sauce are advice, never a stop (Lawson 2026-10-28): no glove, no
				-- pointer at Undo, Next stays available; the grade's clean part already costs them.
				local advice = MakeSauce.advice(m.sauce)
				if advice then
					return { text = advice }
				end
				return { target = nextButton.frame, text = "Sauce spread evenly: tap Next", from = toNext }
			elseif m.step == "cheese" and not ctx.learned["Make.cheeseNext"] then
				local _, inside, spread = MakeCheese.score(MakeCheese.pinches(m.cheese))
				if inside < Config.Cheese.fewBelow then
					if not shakerOn then
						return { target = bowl, text = "Tap the cheese to pick up the shaker", from = if compact then "right" else "below", square = true }
					end
					-- Before the first cheese the board's coach line has the words, so the glove
					-- points without a line ("" as for the flour gauge); after it, the footer's.
					return { target = pad, text = if MakeCheese.count(m.cheese) == 0 then "" else CheeseCoach.FOOTER_START, from = side }
				end
				-- Where the coverage falls short, as the strip says on later shifts.
				local line = cheeseLine(m)
				if line then
					return { target = pad, text = line, from = side }
				elseif spread < Config.Cheese.bunchedBelow then
					return { target = pad, text = CheeseAdvice.EVEN_MAKE, from = side }
				end
				return { target = nextButton.frame, text = if direct then "Cheese all over: tap Send to oven" else "Cheese all over: tap Next", from = toNext }
			end
			return nil
		end
		if current.make.step ~= "dough" then
			if ctx.learned["Make.toppings"] then
				return nil
			end
			return toppings.hint(snap)
		end
		local phase = phaseOf()
		if guideLine and not ctx.learned["Make.dough"] then
			-- The first shift's pointer follows the same line as the meter and the footer: at the
			-- scoop until the meter reaches its bracket, then at the dough; while the scoop is in
			-- the hand the words alone (the glove does not chase the hand).
			local line = guideLine
			local target = if line.target == "scoop" then crock elseif line.target == "tub" then tub else nil
			-- While the gauge card has the pour words the footer is empty ("" points without a line).
			return { target = target, text = guideChannels.footer or "", from = if compact then "right" else "below", square = true }
		elseif phase == "roll" then
			local m = shown(current)
			if #m.strokes == 0 and not ctx.learned["Make.roll"] then
				return { target = pinGrab, text = "Pick up the rolling pin and roll it across the dough", from = "below" }
			end
			-- Next works from the first roll, so until the first Next the pointer says what the
			-- dough still needs and points at Next only when size and roundness get full marks.
			-- Read from the dough as it shows, so the pointer changes the moment a held pass makes
			-- it ready, not on the release (Open 12).
			local S, previewing = shownShape(m)
			local advice = if ctx.learned["Make.next"] then nil else MakeDough.rollAdvice(m, if previewing then S else nil)
			-- Astra r19's cue. "Roll along the short side" is gone: rolling alone cannot make the
			-- dough uneven (make_check section 4), so the pointer never said it.
			if advice == "ready" then
				return { target = nextButton.frame, text = "Ready \u{2014} next: sauce", from = toNext }
			elseif advice == "small" then
				return { target = pad, text = "Keep rolling until the dough reaches the inner guide edge", from = side }
			end
		end
		return nil
	end

	return station
end

return Make
