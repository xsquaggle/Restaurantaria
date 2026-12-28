--!strict
-- Client bootstrap: builds the station layout for the current viewport, keeps the newest
-- server snapshot, and drives the per-frame timers (oven rings, patience) from server time.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage.Shared
local Art = require(Shared.Art)
local Assets = require(Shared.Assets)
local Config = require(Shared.Config)
local Goals = require(Shared.Goals)
local MakeCheese = require(Shared.MakeCheese)
local Progression = require(Shared.Progression)
local Scoring = require(Shared.Scoring)
local AvatarFace = require(script.Parent.AvatarFace)
local CheeseAdvice = require(script.Parent.CheeseAdvice)
local LevelUpCard = require(script.Parent.LevelUpCard)
local Remote = require(script.Parent.Remote)
local Motion = require(script.Parent.Motion)
local NavPlan = require(script.Parent.NavPlan)
local ResultLines = require(script.Parent.ResultLines)
local ResultReceipt = require(script.Parent.ResultReceipt)
local ScreenArea = require(script.Parent.ScreenArea)
local ScreenChange = require(script.Parent.ScreenChange)
local ScreenVeil = require(script.Parent.ScreenVeil)
local ServeReaction = require(script.Parent.ServeReaction)
local ServeSequence = require(script.Parent.ServeSequence)
local Shop = require(script.Parent.Shop)
local ShopLines = require(script.Parent.ShopLines)
local Sounds = require(script.Parent.Sounds)
local StationLayout = require(script.Parent.StationLayout)
local SummaryCard = require(script.Parent.SummaryCard)
local SummaryLines = require(script.Parent.SummaryLines)
local ChefPill = require(script.Parent.ChefPill)
local PaperCard = require(script.Parent.PaperCard)
local HudPlan = require(script.Parent.HudPlan)
local TabFx = require(script.Parent.TabFx)
local GradeCard = require(script.Parent.GradeCard)
local GradePlan = require(script.Parent.GradePlan)
local Shine = require(script.Parent.Shine)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)
local Widgets = require(script.Parent.Widgets)
local Tutorial = require(script.Parent.Tutorial)
local Stations = {
	Order = require(script.Parent.Stations.Order),
	-- The Make tab keeps the station key "Topping" in code; players read "Make" (STATION_LABEL).
	Topping = require(script.Parent.Stations.Make),
	Bake = require(script.Parent.Stations.Bake),
	Cut = require(script.Parent.Stations.Cut),
}
local STATION_ORDER = { "Order", "Topping", "Bake", "Cut" }
-- What an oven sounds like when it calls out: voice, pitch, gain (Sounds' cue voices).
local OVEN_CUE: { [string]: { any } } = { ready = { "bell", 1.5, 0.55 }, overdone = { "note", 0.75, 0.5 }, burnt = { "thump", 0.8, 0.6 } }
-- Tab labels players read, where they differ from the station key.
local STATION_LABEL = { Topping = "Make" }

local C = Theme.Colour
local NAV_SLIDE = TweenInfo.new(Theme.Motion.station, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
-- The pill's travel while the between-screens prototype is on: with the screens (NavPlan).
local NAV_TRAVEL = TweenInfo.new(NavPlan.T.pill, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out)
-- The empty rail's note away from Order (QA-006 copy).
local RAIL_NOTE = {
	Topping = "Go to Order to start a pizza",
	Bake = "Make a pizza, then send it to an oven",
	Cut = "Take a pizza from the oven to cut",
}
local player = Players.LocalPlayer

-- A prototype's switch: its value in the code, or in Studio the LocalPlayer attribute of that
-- name when one is set (true or false), so it can be flipped during play to compare.
local function prototype(attribute: string, default: boolean): boolean
	if RunService:IsStudio() then
		local forced = player:GetAttribute(attribute)
		if type(forced) == "boolean" then
			return forced
		end
	end
	return default
end

pcall(function()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
	-- Solo prototype: the chat window covered the ticket rail.
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Chat, false)
end)

-- The stations are laid out for landscape only.
player:WaitForChild("PlayerGui").ScreenOrientation = Enum.ScreenOrientation.LandscapeSensor

local gui = Ui.new("ScreenGui", {
	Name = "Restaurantaria",
	ResetOnSpawn = false,
	IgnoreGuiInset = false,
	-- Scrims and the rail's plate run on under a notch or home bar (ScreenArea); nothing that
	-- takes a tap or carries a word does.
	ClipToDeviceSafeArea = false,
	SafeAreaCompatibility = Enum.SafeAreaCompatibility.None,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	Parent = player:WaitForChild("PlayerGui"),
})
-- Full-screen layer behind everything: station background art, or a plain fill for stations
-- whose art doesn't exist yet, so the 3D world never shows behind the game.
local backdrop = Ui.new("ScreenGui", {
	Name = "RestaurantariaBackdrop",
	ResetOnSpawn = false,
	ScreenInsets = Enum.ScreenInsets.None,
	DisplayOrder = -1,
	Parent = player.PlayerGui,
}, { Ui.new("Frame", { Name = "Fill", BackgroundColor3 = Color3.fromRGB(140, 98, 66), BorderSizePixel = 0, Size = UDim2.fromScale(1, 1) }) })
-- The HUD lives in the top bar row beside Roblox's buttons, which would otherwise be dead
-- space, so the stations keep their height.
local topGui = Ui.new("ScreenGui", {
	Name = "RestaurantariaTop",
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	ClipToDeviceSafeArea = false,
	SafeAreaCompatibility = Enum.SafeAreaCompatibility.None,
	DisplayOrder = 1,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	Parent = player.PlayerGui,
})
-- The whole screen, notch and all, as a frame that is always there to be measured: the backdrop
-- above is switched off on Order, and a switched-off gui keeps stale sizes.
local fullScreen = Ui.new("Frame", {
	Name = "FullScreen",
	BackgroundTransparency = 1,
	Size = UDim2.fromScale(1, 1),
	Parent = Ui.new("ScreenGui", {
		Name = "RestaurantariaFull",
		ResetOnSpawn = false,
		ScreenInsets = Enum.ScreenInsets.None,
		DisplayOrder = -2,
		Parent = player.PlayerGui,
	}),
})

-- Landscape only (Astra r18 QA18-08). The orientation request above holds on phones that honour
-- it; where the screen is still taller than wide (Studio's device simulator can force it, and a
-- tall desktop window), the game says so over everything instead of showing a squeezed layout,
-- and the note takes the input. Plain text on a scrim: a stand-in until a turn-your-device
-- picture is supplied. The copy is a proposal.
local landscapeNote = Ui.text({
	Name = "Note",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.new(1, -48, 0, 96),
	FontFace = Theme.Font.display,
	TextSize = 24,
	TextColor3 = C.label,
	TextXAlignment = Enum.TextXAlignment.Center,
})
local landscapeOnly = Ui.new("ScreenGui", {
	Name = "RestaurantariaLandscapeOnly",
	ResetOnSpawn = false,
	ScreenInsets = Enum.ScreenInsets.None,
	DisplayOrder = 100,
	Enabled = false,
	Parent = player.PlayerGui,
}, {
	Ui.new("TextButton", {
		Name = "Scrim",
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = C.ink,
		BackgroundTransparency = 0.06,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
	}, { landscapeNote }),
})
local function checkLandscape()
	local size = gui.AbsoluteSize
	local tall = size.Y > size.X
	landscapeOnly.Enabled = tall
	if tall then
		landscapeNote.Text = if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
			then "Turn your device sideways to play"
			else "Make the window wider to play"
	end
end

------------------------------------------------------------------------------------------
-- Shared client state and helpers handed to every station.

local ctx: any = {
	snapshot = nil,
	selectedTicket = nil,
	station = "Order",
	pending = {},
	optimistic = {},
	compact = false,
	stationSize = Vector2.zero,
	connections = {},
	-- Stations whose first-shift pointer is done (see Tutorial).
	learned = {},
	-- Summary presentation per shift (SummaryLines.presentation); outlives layout rebuilds.
	presented = {},
	-- The summary card's running reward presentation (SummaryCard.show) and what it was
	-- built for; outlives layout rebuilds so a rebuild can end it first.
	summaryShow = nil :: any,
	-- The shift whose XP has landed on the top bar's pill (the summary has shown it).
	xpLanded = nil :: any,
	summaryShape = nil :: string?,
	summarySnap = nil :: any,
	-- The result card that has the rail's ticket area to itself while it shows (showResult).
	resultCover = nil :: Instance?,
	-- How the receipt on screen was opened: "played" after a serve, "reopened" from View
	-- receipt (a reopened one is never replaced by a newly served one).
	resultMode = nil :: string?,
	-- The newest served order of this shift: View receipt reopens its receipt.
	lastServed = nil :: number?,
	-- Serves sent and not answered yet: the shift summary waits for their receipts.
	serving = 0,
	-- When the game last took the player back to Order by itself (after a serve).
	autoReturnAt = -math.huge,
	-- When a Make step last moved on by itself (an Excellent step, after its wait).
	stepMovedAt = -math.huge,
	-- The coin shop's entry, set by the shop once it exists: the shift summary then offers
	-- Shop beside Next Day. Nil until then, so the summary never shows a Shop that leads
	-- nowhere (no dead buttons).
	openShop = nil :: (() -> ())?,
	-- The level-up card on screen (LevelUpCard), if any.
	levelCard = nil :: any,
	-- The grade card playing over the Order room after a serve (GradeCard), or waiting for the
	-- guest's reaction to pass; nil when none. The shift summary and "View receipt" wait for it.
	gradeCard = nil :: any,
	-- Coins of that order still on their way to the wallet: the top bar counts them in as they
	-- land, so it shows the total less these.
	coinsOwed = 0,
	-- The last level a level-up handed to the top bar's level pill (its reward reached it).
	levelShown = nil :: number?,
	-- The coin shop on screen (Shop), if any.
	shop = nil :: any,
	-- The card over everything (PaperCard) and what it is: "note" (Pete's, on a save's first day),
	-- "day" (the day's card) or "goals"; fresh when a star has just been earned; after: what its button goes on to. A
	-- rebuilt layout shows the same one again.
	paper = nil :: any,
	paperAs = nil :: { kind: string, fresh: boolean?, after: (() -> ())? }?,
	noteSeen = false,
	-- The shift whose day card has been shown.
	dayCardShift = nil :: string?,
	-- Stars earned when last looked at; more of them shows the goals card between the summary
	-- and the next day.
	starsSeen = nil :: number?,
	-- The second oven was bought in this visit and not switched on yet (the last step is the
	-- player's: roadmap version 2, "you finish each fix yourself").
	freshOven = false,
	-- Upgrades bought in this visit whose arrival in the room has not been met yet (the tip
	-- jar's first coin, Order). Cosmetic only: nothing the server decides waits on it.
	fresh = {} :: { [string]: boolean },
	-- Those whose welcome was met in this visit, so a later snapshot does not bring it back.
	met = {} :: { [string]: boolean },
	-- When the save was last told of each (ctx.meet), so a refused or lost write is sent again.
	meetAt = {} :: { [string]: number },
	-- The counter has been paid for and is about to be, or is being, restored by hand; and that
	-- scene is on screen, with a layout rebuild it is holding back.
	restoreDue = nil :: boolean?,
	restoring = nil :: boolean?,
	rebuildDue = nil :: boolean?,
}

-- The welcome of a newly bought upgrade was met (the tip jar's first coin, tapped): not again
-- in this visit, and the save is told, so not after a reopen either.
function ctx.meet(id: string)
	ctx.fresh[id] = nil
	ctx.met[id] = true
	ctx.meetAt[id] = os.clock()
	Remote.send("meetUpgrade", { id = id })
end

function ctx.send(action: string, args: any, done: any)
	local lesson = Tutorial.Lesson[action]
	if lesson then
		ctx.learned[lesson] = true
	end
	if action == "serve" then
		-- The reply's snapshot can end the shift before the receipt is built, so the summary
		-- waits for every serve in flight (refreshSummary); the receipt holds it from then on.
		ctx.serving += 1
		local inner = done
		done = function(ok: boolean, reason: string?)
			if inner then
				inner(ok, reason)
			end
			ctx.serving -= 1
			ctx.refresh()
		end
	end
	Remote.send(action, args, done)
end

-- True just after the game brought the player back to Order by itself: Serve and Take order sit
-- in the same place on the rail, so a press this soon was meant for Serve.
function ctx.justReturned(): boolean
	return os.clock() - ctx.autoReturnAt < ServeSequence.T.takeGuard
end

-- True just after a Make step moved on by itself: the next step's button stands in the same
-- place on the rail, so a press this soon was meant for the step before (Lawson, 23 Dec 2026:
-- "the automatic step change can coincide with a click on Next").
function ctx.justMoved(): boolean
	return os.clock() - ctx.stepMovedAt < ServeSequence.T.takeGuard
end

function ctx.connect(signal: RBXScriptSignal, fn: (...any) -> ())
	table.insert(ctx.connections, signal:Connect(fn))
end

function ctx.customer(snap: any, id: number): any
	for _, c in snap.customers do
		if c.id == id then
			return c
		end
	end
	return nil
end

-- Ovens that work this shift (the second starts broken); the rest show as broken.
function ctx.workingOvens(snap: any): number
	return snap.ovenSlots or Config.Oven.slots
end

function ctx.freeOvenSlot(snap: any): boolean
	for i = 1, ctx.workingOvens(snap) do
		if snap.ovens[i] == false then
			return true
		end
	end
	return false
end

function ctx.focusPizza(snap: any, stage: string): any
	local fallback = nil
	for _, p in snap.pizzas do
		if p.stage == stage then
			if p.ticketId == ctx.selectedTicket then
				return p
			end
			fallback = fallback or p
		end
	end
	return fallback
end

-- The ticket the visible station is working on, so the rail highlights what's on screen.
local STATION_STAGE = { Topping = "topping", Cut = "cutting" }
function ctx.activeTicket(snap: any): number?
	local stage = STATION_STAGE[ctx.station]
	if stage then
		local p = ctx.focusPizza(snap, stage)
		return if p then p.ticketId else ctx.selectedTicket
	end
	return ctx.selectedTicket
end

function ctx.toLocal(frame: GuiObject, position: Vector3): (number, number)
	local rel = (Vector2.new(position.X, position.Y) - frame.AbsolutePosition) / frame.AbsoluteSize
	return math.clamp(rel.X * 2 - 1, -1.6, 1.6), math.clamp(rel.Y * 2 - 1, -1.6, 1.6)
end

function ctx.addOptimistic(pizzaId: number, piece: any)
	ctx.optimistic[pizzaId] = ctx.optimistic[pizzaId] or {}
	table.insert(ctx.optimistic[pizzaId], piece)
	ctx.refresh()
end

function ctx.removeOptimistic(pizzaId: number, piece: any)
	local list = ctx.optimistic[pizzaId]
	if list then
		local i = table.find(list, piece)
		if i then
			table.remove(list, i)
		end
	end
	ctx.refresh()
end

function ctx.withOptimistic(pizza: any): any
	local list = ctx.optimistic[pizza.id]
	if not list or #list == 0 then
		return pizza
	end
	local copy = table.clone(pizza)
	copy.toppings = table.clone(pizza.toppings)
	for _, piece in list do
		table.insert(copy.toppings, piece)
	end
	return copy
end

-- One status word per oven, the same on the HUD pill and the oven's plate, judged against
-- the ticket's requested bake: Cooking with the seconds until it is ready, Ready inside the
-- bake's perfect window, Overdone once past it, Burnt past the gauge's red line. There is no
-- unexplained "+N s": time is only ever shown as the wait until Ready.
function ctx.ovenStatus(bakeId: string, seconds: number): any
	local target = Config.Oven.targets[bakeId]
	local state = Scoring.bakeState(target, seconds)
	local progress = math.clamp(seconds / target, 0, 1)
	if state == "under" then
		local wait = math.max(1, math.ceil(target - Config.Oven.perfectWindow - seconds))
		return { progress = progress, state = "cooking", word = "Cooking", text = string.format("Cooking %ds", wait), ready = false, alert = false }
	elseif state == "perfect" then
		return { progress = progress, state = "ready", word = "Ready", text = "Ready", ready = true, alert = true }
	elseif state == "over" then
		-- Astra's warning-orange ring and badge; the word carries the meaning. In the last
		-- seconds before it burns (from Config.Oven.scorchFrom, where the grade begins to be
		-- held) burnIn counts them down for the warning (Lawson, 2026-12-20: "Ensure there's a
		-- clear warning before burning begins").
		local burnIn = if seconds > Config.Oven.scorchFrom then math.max(1, math.ceil(Config.Oven.burntAt - seconds)) else nil
		return { progress = 1, state = "overdone", word = "Overdone", text = "Overdone", ready = true, alert = true, over = true, burnIn = burnIn }
	end
	-- Red is kept for burnt (and errors) only.
	return { progress = 1, state = "burnt", word = "Burnt", text = "Burnt", ready = true, alert = true, burnt = true }
end

------------------------------------------------------------------------------------------
-- Layout
--
-- Composition follows the approved screen references (art/reference/screens-v2): the HUD
-- (day, coins, ovens) sits in Roblox's top bar row, the ticket rail is a right-hand column
-- with the station's main action at its foot, the four tabs run along the bottom, and the
-- station's work surface fills the rest. A station's background art covers the whole screen
-- behind all of it.

local ui: any = nil

-- While the shop is up, the summary's own card and the glow round it wait out of sight (its hat
-- stood above the shop's panel); Back brings them back as the shop fades. Only what this hid
-- is shown again: the level-up hides the same card for its own reasons.
-- True while a card covers the stations: the summary (with its level-up and shop) or a paper.
-- A station that takes presses from the whole screen (Cut) asks before it starts a stroke.
function ctx.covered(): boolean
	return ui ~= nil and (ui.summary.Visible or ui.root:FindFirstChild("PaperLayer") ~= nil)
end
function ctx.underShop()
	if not ui then
		return
	end
	local open = ctx.shop ~= nil and ctx.shop.root.Parent ~= nil and ctx.shop.root:GetAttribute("Closing") ~= true
	for _, name in { "Card", "EdgeGlow" } do
		local piece = ui.summary:FindFirstChild(name)
		if piece and piece:IsA("GuiObject") then
			if open and piece.Visible then
				piece.Visible = false
				piece:SetAttribute("UnderShop", true)
			elseif not open and piece:GetAttribute("UnderShop") then
				piece:SetAttribute("UnderShop", nil)
				piece.Visible = true
			end
		end
	end
end

-- The summary's Shop: opens the coin shop over the settled summary (Astra Reply 24). Back
-- returns to that same summary; only Next Day starts the next shift.
ctx.openShop = function(page: number?)
	local snap = ctx.snapshot
	if not ui or not snap or not snap.finished or (ctx.shop and ctx.shop.root.Parent) then
		return
	end
	if not table.find((snap.progress or {}).upgrades or {}, "awning") then
		require(script.Parent.AwningMoment).preload()
		require(script.Parent.BenchMoment).preload()
	end
	local k = ui.cardScale
	ctx.shop = Shop.open(ui.summary, ui.root.AbsoluteSize - Vector2.new(0, ui.cardTop), ctx.compact, snap, function(id: string, done: (boolean) -> ())
		-- The counter is restored by hand (CounterMoment): until that is over the room keeps the
		-- worn one. Only a purchase starts it; a save that already owns it just has it.
		local byHand = id == "counter"
			or (id == "awning" and ui ~= nil and require(script.Parent.AwningMoment).ready(ui.stations.Order.room))
			or (id == "bench" and ui ~= nil and require(script.Parent.BenchMoment).ready(ui.stations.Order.room))
		if byHand then
			ctx.restoreDue = true
		end
		ctx.send("buyUpgrade", { id = id }, function(ok: boolean)
			if ok and id == "secondOven" then
				ctx.freshOven = true
			end
			if ok then
				ctx.fresh[id] = true
			end
			done(ok)
			if byHand then
				ctx.restoreByHand(id, ok)
			elseif id == "tipJar" and ok then
				ctx.acquireTipJar()
			end
		end)
	end, function()
		ctx.shop = nil
		ctx.underShop()
	end, page)
	-- The summary layer draws its cards larger on a tall screen; the shop already fills one.
	if k ~= 1 then
		local root = ctx.shop.root
		Ui.new("UIScale", { Scale = 1 / k, Parent = root })
		root.Size = UDim2.new(root.Size.X.Scale * k, root.Size.X.Offset, root.Size.Y.Scale * k, root.Size.Y.Offset)
	end
	ctx.shop.root:GetAttributeChangedSignal("Closing"):Connect(ctx.underShop)
	ctx.underShop()
end

-- The pieces of the screen that come in from its edges once Pete's letter is gone.
local function hudPieces(): { any }
	local out = {}
	local function add(parent: Instance, name: string, from: UDim2)
		local piece = parent:FindFirstChild(name)
		if piece and piece:IsA("GuiObject") then
			table.insert(out, { gui = piece, from = from })
		end
	end
	for _, parent in { topGui, ui.root } do
		add(parent, "Strip", UDim2.fromOffset(0, -120))
		add(parent, "Hud", UDim2.fromOffset(0, -120))
	end
	add(ui.root, "Rail", UDim2.fromOffset(ui.root.Rail.AbsoluteSize.X + 80, 0))
	add(ui.root, "Nav", UDim2.fromOffset(0, ui.root.Nav.AbsoluteSize.Y + 60))
	return out
end

-- Pete's letter as a new player gets it: over the whole screen, outside this layout, so a rebuilt
-- one only takes up again (IntroMoment). What stands in ctx.paper holds back what waits for any
-- card: the pointer, the day's card. False when the game has no picture of the letter.
local function showLetter(): boolean
	local IntroMoment = require(script.Parent.IntroMoment)
	if not IntroMoment.ready() then
		return false
	end
	local layer = Ui.new("Frame", { Name = "PaperLayer", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 60, Parent = ui.root })
	ctx.paperAs = { kind = "note" }
	ctx.paper = { root = Ui.new("Frame", { Name = "Letter", BackgroundTransparency = 1, Parent = layer }) }
	if ctx.intro then
		return true
	end
	ctx.intro = IntroMoment.play({
		gui = player.PlayerGui,
		note = PaperCard.NOTE,
		room = function()
			return ui and ui.stations.Order.room
		end,
		stage = function()
			if ctx.station ~= "Order" then
				ctx.switchTo("Order", true)
			end
		end,
		hud = hudPieces,
		left = function()
			if ctx.paper then
				ctx.paper.root.Parent:Destroy()
			end
			ctx.paper, ctx.paperAs = nil, nil
			ctx.noteSeen = true
			ctx.pointerWaits = true
			ctx.refresh()
		end,
		hand = function(at: Vector2)
			ctx.pointerWaits = nil
			ui.tutorial.from(at)
		end,
		done = function()
			ctx.pointerWaits = nil
			ctx.intro = nil
		end,
	})
	ctx.refresh()
	return true
end

-- The card over everything. Built in a layer of its own that draws larger on a tall screen, as
-- the summary's does.
local function showPaper(kind: string, fresh: boolean?, after: (() -> ())?)
	local snap = ctx.snapshot
	if not ui or not snap then
		return
	end
	if ctx.paper then
		ctx.paper.root.Parent:Destroy()
	end
	if kind == "note" and showLetter() then
		return
	end
	local k = ui.cardScale
	local layer = Ui.new("Frame", { Name = "PaperLayer", BackgroundTransparency = 1, Position = UDim2.fromOffset(0, ui.cardTop), Size = UDim2.new(1 / k, 0, 1 / k, -ui.cardTop / k), ZIndex = 60, Parent = ui.root }, { Ui.new("UIScale", { Scale = k }) })
	local spec = if kind == "note" then PaperCard.NOTE elseif kind == "day" then PaperCard.day(snap) else nil
	ctx.paperAs = { kind = kind, fresh = fresh, after = after }
	ctx.paper = PaperCard.show(layer, ui.cardArea, ctx.compact, spec or PaperCard.goals(snap, fresh), function()
		layer:Destroy()
		ctx.paper, ctx.paperAs = nil, nil
		if kind == "note" then
			ctx.noteSeen = true
		elseif kind == "day" then
			ctx.send("openUp", {})
		end
		ctx.refresh()
		if after then
			after()
		end
	end)
	ctx.refresh()
end

-- The chef pill opens the goals, whenever nothing else is asking for an answer.
function ctx.openGoals()
	if ctx.paper or ctx.levelCard or ctx.shop then
		return
	end
	showPaper("goals")
end
local backdropFill = backdrop:FindFirstChild("Fill") :: Frame

local function destroyLayout()
	-- A grade card on a layout that is about to go ends first, so its coins are counted and its
	-- blur is gone (a resize mid-card left both to an unseen card).
	if ctx.dropGrade then
		ctx.dropGrade()
	end
	if ui then
		-- A change between screens cut short by a rebuild still happens: the new layout opens
		-- on the screen it was heading to. The tab pictures' animations stop with their tabs.
		local heading = ui.screenChange.cancel()
		if heading then
			ctx.station = heading
		end
		for _, t in ui.tabs do
			t.fx.clear()
		end
	end
	for _, conn in ctx.connections do
		conn:Disconnect()
	end
	ctx.connections = {}
	Ui.clear(gui)
	Ui.clear(topGui)
	for _, child in backdrop:GetChildren() do
		if child ~= backdropFill then
			child:Destroy()
		end
	end
	ui = nil
end

-- A count's colour (Astra's handoff of 23 Dec 2026; Lawson: "gold or teal for Ready, and reserve
-- red for Burnt"): gold for work waiting and for an oven at Ready or Overdone, with cocoa
-- digits; teal while baking and red for a burnt pizza, with white digits. Supplied art, all three.
local function toneBadge(b: ImageLabel, tone: string)
	if b:GetAttribute("Tone") == tone then
		return
	end
	b:SetAttribute("Tone", tone)
	Art.apply(b, if tone == "gold" then "ui_badge_gold" elseif tone == "red" then "ui_badge_alert" else "ui_badge_info")
	local count = b:FindFirstChild("Count")
	if count and count:IsA("TextLabel") then
		count.TextColor3 = if tone == "gold" then C.ink else C.white
	end
end

-- One count badge per tab: Astra's badge art with the live number centred on it, hidden at
-- zero. It starts gold (work waiting); the Bake tab's follows its ovens (toneBadge).
local function badge(parent: GuiObject, size: number): ImageLabel
	local b = Ui.new("ImageLabel", {
		Name = "Badge",
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Fit,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(size, size),
		ZIndex = 6,
		Visible = false,
		Parent = parent,
	})
	Ui.text({
		Name = "Count",
		Text = "",
		FontFace = Theme.Font.display,
		TextColor3 = C.white,
		TextSize = math.max(14, math.floor(size * 0.56)),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 7,
		Parent = b,
	})
	toneBadge(b, "gold")
	return b
end

-- Full-screen background art cut into tiles (Assets.Meta.backgrounds), scaled uniformly to
-- cover the screen. Wide screens lose a little top and bottom; narrow ones lose the right
-- edge, so the props on the left stay in view, unless the background sets its own alignment.
-- A background in one piece is applied under its own name.
local function background(name: string): Frame
	local meta = Assets.Meta.backgrounds[name]
	-- The backdrop covers the whole screen, under a notch too. Its own AbsoluteSize is stale
	-- after a resize while it is disabled (Order shows the 3D room), which left the art short of
	-- the screen edges over the brown fill (QA-004), so the size comes from the engine's insets
	-- (the camera's ViewportSize stops at the safe area).
	local full = ScreenArea.current.full
	local screen = Vector2.new(full.x1 - full.x0, full.y1 - full.y0)
	-- zoom: a backdrop drawn larger than the cover (Bake on a short phone, so its worktop meets
	-- the ovens' feet; Stations/Bake.alignBackdrop).
	local k = math.max(screen.X / meta.width, screen.Y / meta.height) * ((meta :: any).zoom or 1)
	local align = meta.align or Vector2.new(0, 0.5)
	local holder = Ui.new("Frame", {
		Name = name,
		BackgroundTransparency = 1,
		AnchorPoint = align,
		Position = UDim2.fromScale(align.X, align.Y),
		Size = UDim2.fromOffset(math.ceil(meta.width * k), math.ceil(meta.height * k)),
		Visible = false,
		Parent = backdrop,
	})
	for r = 0, meta.rows - 1 do
		for c = 0, meta.cols - 1 do
			local tile = Ui.new("ImageLabel", {
				BackgroundTransparency = 1,
				Position = UDim2.fromScale(c / meta.cols, r / meta.rows),
				-- One extra pixel hides seams between tiles at fractional scales.
				Size = UDim2.new(1 / meta.cols, 1, 1 / meta.rows, 1),
				Parent = holder,
			})
			-- Tiles get their art only while the station shows (see switchTo): four
			-- full-screen backgrounds at once overrun Studio's dev-art memory budget.
			tile:SetAttribute("Art", if meta.cols * meta.rows == 1 then name else string.format("%s_%d", name, r * meta.cols + c + 1))
		end
	end
	return holder
end

local function buildLayout()
	if ctx.restoring then
		-- The counter in this room is being restored: the new layout follows when that is over.
		ctx.rebuildDue = true
		return
	end
	local shop = ctx.shop
	local shopPage = if shop and shop.root.Parent and not shop.root:GetAttribute("Closing") then shop.page() else nil
	destroyLayout()
	ScreenArea.current = ScreenArea.read()
	local bleed = ScreenArea.current.bleed
	local past = ScreenArea.past
	local size = gui.AbsoluteSize
	local compact = size.Y < 520
	ctx.compact = compact
	local inset = GuiService.TopbarInset
	-- The HUD uses the free part of Roblox's top bar row; without one it takes a strip of
	-- the main area instead.
	local hudInTopbar = inset.Height >= 32 and inset.Width >= 300
	-- On a tall wide screen the row is taller than Roblox's own (HudPlan.rowHeight): the part
	-- below Roblox's row comes off the stations, as the whole row does without a top bar.
	local hudH = if hudInTopbar then HudPlan.rowHeight(inset.Height, size.Y, compact) else 44
	local top = if hudInTopbar then hudH - inset.Height else hudH
	-- The drawn bar fills 136 of its 144 px, so phones need a 74 px row (68 px bar) for the
	-- visible bar to meet the 64 px nav floor.
	local navH = if compact then 74 else math.clamp(math.round(size.Y * 0.11), 74, 120)
	-- Rail widths land on Astra's ticket proofs: 168 px tickets on a phone, 420 px at 1920.
	local railW = if compact then math.max(math.round(size.X * 0.27), 180) else math.clamp(math.round(size.X * 0.24), 280, 460)
	-- A reserved hint strip runs between the work surface and the tab bar, so tutorial
	-- instructions and status reasons never cover food, ovens, trays or controls.
	local stripH = StationLayout.hintStripHeight(compact, size.Y)
	local stationH = size.Y - top - navH - stripH
	-- Phones run the rail down beside the tab bar (which centres under the station) so the
	-- ticket has room for its requirement icons; wide screens keep the full-width tab row.
	local railH = if compact then size.Y - top else stationH + stripH
	ctx.stationSize = Vector2.new(size.X - railW, stationH)
	-- Where the work surface starts below the screen's top, and how far below its bottom edge a
	-- station may draw (the hint strip's band): Bake stands its ovens on the backdrop's worktop,
	-- which on a phone lies a few pixels under the strip (version 49 review, ART-01).
	ctx.stationTop = top
	ctx.stationOverhang = stripH
	-- A station may set its backdrop's place for this screen before the backdrops are laid out
	-- (Bake: its worktop under the ovens' feet).
	for _, name in STATION_ORDER do
		local align = (Stations[name] :: any).alignBackdrop
		if align then
			align(ctx)
		end
	end

	local root = Ui.new("Frame", { Name = "Root", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = gui })

	local backgrounds = {}
	for _, name in STATION_ORDER do
		local art = Stations[name].background
		if art then
			backgrounds[name] = background(art)
		end
	end

	-- HUD: day and coins on the left, the two ovens on the right. Tapping an oven opens Bake.
	local hud = Ui.new("Frame", {
		Name = "Hud",
		BackgroundTransparency = 1,
		Position = if hudInTopbar then UDim2.fromOffset(inset.Min.X, inset.Min.Y) else UDim2.fromOffset(0, 0),
		Size = if hudInTopbar then UDim2.fromOffset(inset.Width, hudH) else UDim2.new(1, 0, 0, hudH),
		Parent = if hudInTopbar then topGui else root,
	})
	-- Astra's coral HUD strip runs the full width of the top row, behind Roblox's buttons too,
	-- and on to the glass where the screen has a notch (its ends and top leave the screen).
	local stripTop = (if hudInTopbar then inset.Min.Y else 0) - past(bleed.top)
	local stripBarH = hudH + past(bleed.top)
	local strip = Ui.new("ImageLabel", {
		Name = "Strip",
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = Assets.Meta.hudBar.slice,
		SliceScale = hudH / Assets.Meta.hudBar.height,
		Position = UDim2.fromOffset(-past(bleed.left), stripTop),
		Size = UDim2.new(1, past(bleed.left) + past(bleed.right), 0, stripBarH),
		ZIndex = 0,
		Parent = if hudInTopbar then topGui else root,
	})
	Art.apply(strip, "ui_hud_bar")
	-- Left group: day and coins in Astra's HUD pills, then the save warning when there is one.
	-- Each pill is one row (icon, 8-10 px gap, value) padded 12-16 px inside the pill and
	-- sized from its text, so icon and value read as one object (QA-009).
	local pillH = HudPlan.pillHeight(hudH, compact)
	local pillScale = pillH / Assets.Meta.hudPill.height
	local pillText = HudPlan.textSize(pillH, compact)
	local pillIcon = if compact then 28 else math.round(32 * pillH / 44)
	local left = Ui.new("Frame", { Name = "Left", BackgroundTransparency = 1, Position = UDim2.fromOffset(8, 0), Size = UDim2.fromScale(0, 1), AutomaticSize = Enum.AutomaticSize.X, Parent = hud })
	Ui.new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, if compact then 8 else 12),
		Parent = left,
	})
	local function pill(name: string, order: number): ImageLabel
		local holder = Ui.new("ImageLabel", {
			Name = name,
			BackgroundTransparency = 1,
			ScaleType = Enum.ScaleType.Slice,
			SliceCenter = Assets.Meta.hudPill.slice,
			SliceScale = pillScale,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, pillH),
			LayoutOrder = order,
			Parent = left,
		}, {
			Ui.new("UIPadding", { Name = "Pad", PaddingLeft = UDim.new(0, if compact then 12 else 16), PaddingRight = UDim.new(0, if compact then 12 else 16) }),
			Ui.new("UIListLayout", {
				Name = "Row",
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, if compact then 8 else 10),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		})
		Art.apply(holder, "ui_hud_pill")
		return holder
	end
	local function pillIconImage(holder: ImageLabel, iconName: string): ImageLabel
		local icon = Ui.new("ImageLabel", {
			Name = "Icon",
			BackgroundTransparency = 1,
			ScaleType = Enum.ScaleType.Fit,
			Size = UDim2.fromOffset(pillIcon, pillIcon),
			LayoutOrder = 1,
			Parent = holder,
		}, { Ui.new("UIAspectRatioConstraint", { AspectRatio = 1 }) })
		Art.apply(icon, iconName)
		return icon
	end
	local function pillValue(holder: ImageLabel): TextLabel
		return Ui.text({
			Name = "Text",
			FontFace = Theme.Font.display,
			TextSize = pillText,
			TextColor3 = C.labelStroke,
			TextWrapped = false,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, pillH),
			LayoutOrder = 2,
			Parent = holder,
		})
	end
	-- Astra's sun and coin icons lead each pill; the values stay live text.
	local dayPill = pill("Day", 1)
	pillIconImage(dayPill, "icon_day")
	local day = pillValue(dayPill)
	day.Text = "Day 1"
	local coinPill = pill("Coins", 2)
	pillIconImage(coinPill, "icon_coin")
	local coins = pillValue(coinPill)
	coins.Text = if compact then "0" else "0 coins"
	-- A real save failure, in plain words, in the same pill with the alert badge (QA-012).
	-- The chef profile (HUD-01): the player's headshot, level and XP bar, after the wallet.
	local chef = ChefPill.new(left, pillH, compact, 3)
	-- Tapping it opens the goals card: the whole row's height, so the target is 48 px or more.
	local goalsHit = Ui.new("TextButton", {
		Name = "Goals",
		Text = "",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, 0, 0, hudH),
		ZIndex = 6,
		Parent = chef.frame,
	})
	goalsHit.Activated:Connect(function()
		ctx.openGoals()
	end)
	local banner = pill("SaveBanner", 4)
	banner.Visible = false
	local alert = pillIconImage(banner, "ui_badge_alert")
	Ui.text({
		Name = "Mark",
		Text = "!",
		FontFace = Theme.Font.display,
		TextColor3 = C.white,
		TextSize = math.floor(pillIcon * 0.64),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		Size = UDim2.fromScale(1, 1),
		Parent = alert,
	})
	local bannerText = pillValue(banner)
	-- A phone's oven badge is smaller (HudPlan.ovenRing) so both written oven states fit beside
	-- the chef pill; the whole oven group is still one target the row's full height.
	local ringSize = HudPlan.ovenRing(hudH, compact)
	-- Each oven is a pill with its badge and ring at the left end and the live status word.
	-- On phones the pill shows the status word alone ("Cooking", the longest) at the 16 px
	-- floor; desktop pills fit "Cooking 12s" at their 22 px cap.
	local ovenPillW = ringSize + (if compact then 82 else 124)
	local ovenGap = 8
	local ovenPanel = Ui.new("TextButton", {
		Name = "Ovens",
		Text = "",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -4, 0, 0),
		Size = UDim2.new(0, 2 * ovenPillW + ovenGap, 1, 0),
		Parent = hud,
	})
	local ovenRings = {}
	for i = 1, Config.Oven.slots do
		local oven = Widgets.ovenStatus(ovenPillW, ringSize, compact)
		oven.frame.AnchorPoint = Vector2.new(0, 0.5)
		oven.frame.Position = UDim2.new(0, (i - 1) * (ovenPillW + ovenGap), 0.5, 0)
		oven.frame.Parent = ovenPanel
		ovenRings[i] = oven
	end
	-- When the left group needs the room (a long day or coin value, or the save warning on a
	-- phone), the oven pills fold to their rings: badge, number and ring fill still show each
	-- oven, and Bake shows the words. If even that is short, the save warning keeps its badge
	-- and drops its words, so nothing in the row overlaps.
	local hudW = if hudInTopbar then inset.Width else size.X
	local leftList = left:FindFirstChildOfClass("UIListLayout") :: UIListLayout
	-- Every width below comes from the live texts (never from the row's own laid-out size), so
	-- giving way never feeds back into its own measurement. HudPlan.fit decides the order: day
	-- and wallet tighten first, then the oven pills narrow to their word, then the chef pill
	-- shortens, and only then do the ovens fold to their rings.
	local function widthOf(label: TextLabel, text: string?): number
		local t = text or label.Text
		local bounds = label.TextBounds.X
		return if text == nil and bounds > 0 then math.ceil(bounds) else HudPlan.textWidth(t, label.TextSize)
	end
	local chefShown: HudPlan.Chef = HudPlan.chef(0, Progression.curve)
	local function fitHud()
		-- A build that has been torn down still has calls on their way to it (the deferred first
		-- fit below, and TextBounds signals queued before the rebuild destroyed its labels): the
		-- Studio check of 5298f46 logged "index nil with PaddingLeft" 12 times at start-up, six
		-- per early rebuild (five TextBounds signals and the deferred call). A destroyed row has
		-- no parent and its pills have lost their children; it is left alone.
		if hud.Parent == nil or left.Parent == nil then
			return
		end
		local plan = HudPlan.fit({
			width = hudW,
			hudH = hudH,
			compact = compact,
			dayW = widthOf(day),
			coinW = widthOf(coins),
			levelW = widthOf(chef.level, chefShown.levelText),
			shortLevelW = widthOf(chef.level, chefShown.shortText),
			fractionW = widthOf(chef.fraction, chefShown.fraction),
			ovenWordW = HudPlan.ovenWordWidth(compact, HudPlan.ovenTextSize(ringSize, compact)),
			bannerW = if banner.Visible then widthOf(bannerText) else nil,
		})
		-- All three pills or none (HudPlan.stylePills): a pill missing a part means the row is
		-- gone, and nothing else is touched.
		if not HudPlan.stylePills({ dayPill, coinPill, banner }, plan.style) then
			return
		end
		leftList.Padding = UDim.new(0, plan.groupGap)
		chef:layout(plan.chef)
		local w = plan.ovenW
		for i, oven in ovenRings do
			oven:setWidth(w)
			oven:setFolded(plan.fold)
			oven.frame.Position = UDim2.new(0, (i - 1) * (w + plan.ovenGap), 0.5, 0)
		end
		ovenPanel.Size = UDim2.new(0, 2 * w + plan.ovenGap, 1, 0)
		if bannerText.Visible ~= plan.bannerWords then
			bannerText.Visible = plan.bannerWords
		end
	end
	-- Through ctx.connect, so a rebuild disconnects them before it destroys the row.
	for _, label in { day, coins, bannerText, chef.level, chef.fraction } do
		ctx.connect(label:GetPropertyChangedSignal("TextBounds"), fitHud)
	end
	ctx.connect(banner:GetPropertyChangedSignal("Visible"), fitHud)
	-- `land`: XP just won lands on the pill (never on the first value after a rebuild). A first
	-- value of no XP is a value too: a new player's first shift fills the bar from empty.
	local chefSet = false
	local function setChef(c: HudPlan.Chef, land: boolean?)
		if c.level == chefShown.level and c.into == chefShown.into and c.span == chefShown.span then
			chefSet = true
			return
		end
		local grew = c.level > chefShown.level or (c.level == chefShown.level and c.into > chefShown.into)
		chefShown = c
		chef:set(c, land == true and grew and chefSet)
		chefSet = true
		fitHud()
	end
	chef:set(chefShown)
	fitHud()
	task.defer(fitHud)
	ovenPanel.Activated:Connect(function()
		ctx.switchTo("Bake")
	end)

	-- Stations: each fills the work surface left of the rail. The clip runs on under the hint
	-- strip's band, so what stands on a backdrop's worktop (Bake's ovens) can reach it there;
	-- each station's own frame keeps the work surface's height.
	local stationArea = Ui.new("Frame", {
		Name = "Stations",
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Position = UDim2.fromOffset(0, top),
		Size = UDim2.fromOffset(ctx.stationSize.X, stationH + stripH),
		Parent = root,
	})

	-- Between screens (ScreenChange, prototype): a screen's backdrop picture fades in and out
	-- here, over the stations and the backdrop behind them and under everything made after it
	-- (the hint strip, the rail, the tab bar). It never takes input. The probe fills a
	-- ScreenGui set up like the backdrop's, so the picture can be laid exactly on the backdrop.
	-- The pictures themselves are added once the stations are built (see `pictures` below).
	local veil = Ui.new("Frame", {
		Name = "ScreenVeil",
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Position = UDim2.fromOffset(-bleed.left, top),
		Size = UDim2.new(1, bleed.left + bleed.right, 1, bleed.bottom - top),
		Parent = root,
	})
	local screenVeil = ScreenVeil.new(veil, fullScreen)
	local screenChange = ScreenChange.new(screenVeil.stage)

	local hintStrip = Widgets.hintStrip(ctx.stationSize.X, stripH, compact)
	hintStrip.frame.Position = UDim2.fromOffset(0, top + stationH)
	hintStrip.frame.Parent = root

	-- Rail: active ticket, the other open tickets as tabs, then the station's main action.
	local rail = Ui.new("Frame", {
		Name = "Rail",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, top),
		Size = UDim2.fromOffset(railW, railH),
		Parent = root,
	})
	local panel = Ui.new("ImageLabel", {
		Name = "Panel",
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = Assets.Meta.railPanel.slice,
		SliceScale = railW / Assets.Meta.railPanel.width,
		-- The plate alone runs on past a notch or home bar; the ticket and action stay inside.
		Size = UDim2.new(1, past(bleed.right), 1, if compact then past(bleed.bottom) else 0),
		Parent = rail,
	})
	Art.apply(panel, "ui_rail_panel")
	local pad = if compact then 6 else math.clamp(math.round(railW * 0.045), 12, 20)
	local gap = if compact then 4 else 8
	-- Phones keep the 48 px touch floor by putting the waiting tabs side by side.
	-- 56 px on phones keeps the drawn button (its art, without the shadow margin) at 48 px or more.
	local actionH = if compact then 56 else math.clamp(math.round(railH * 0.121), 56, 110)
	-- Phone tabs are two lines (face and number, then the toppings), still two to a row. The
	-- shortest phones (360 px high with a home bar: a 281 px rail) take the one-line tab, so the
	-- active ticket keeps room for its longest order at the type floors.
	local tabH = if compact then (if railH < 300 then 48 else 60) else math.clamp(math.round(railH * 0.085), 48, 72)
	local tabsN = Config.Shift.maxActiveTickets - 1
	local tabRows = if compact then math.ceil(tabsN / 2) else tabsN
	-- Astra's mounting rail grips the active ticket's top edge. The ticket hangs a little
	-- below the rail's centre so the torn top edge of ui_ticket_top shows under the clips.
	local clipW = railW - pad * 2 + (if compact then 4 else 10)
	local clipH = math.round(clipW / Assets.Meta.clipRail.aspect)
	local drop = math.round(clipH * 0.4)
	local ticketH = railH - pad * 2 - drop - actionH - gap - tabRows * (tabH + gap)
	-- Wide screens: the ticket is only as tall as its content needs (header plus up to
	-- five requirement rows at their largest), in Astra's 420x600 proportion at most; the
	-- spare rail height goes under the waiting tabs instead of into blank paper.
	if not compact then
		ticketH = math.min(ticketH, math.round((railW - pad * 2) * 600 / 420))
	end
	local ticket = Widgets.railTicket(Vector2.new(railW - pad * 2, ticketH), compact)
	-- Hung by the middle of its top edge, so its settle (ctx.ticketFlight) swings from the clips.
	ticket.frame.AnchorPoint = Vector2.new(0.5, 0)
	ticket.frame.Position = UDim2.fromOffset(railW / 2, pad + drop)
	ticket.frame.Parent = rail
	local clipRail = Ui.new("ImageLabel", {
		Name = "ClipRail",
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Fit,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(railW / 2, pad - 2),
		Size = UDim2.fromOffset(clipW, clipH),
		ZIndex = 3,
		Parent = rail,
	})
	Art.apply(clipRail, "ui_ticket_clip_rail")
	-- With no open ticket, one cream note says what happens next (QA-006, V25-05). It hangs
	-- where the active ticket hangs, in the clip rail at the top, the ticket's full width, so
	-- the rail keeps its footprint and the action stays below.
	local railNote = Widgets.railNote(railW - pad * 2, compact, if compact then 104 else 160)
	railNote.frame.Position = UDim2.fromOffset(pad, pad + drop)
	railNote.frame.Visible = false
	railNote.frame.Parent = rail
	local tabList = Ui.new("Frame", {
		Name = "Tabs",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(pad, pad + ticketH + gap),
		Size = UDim2.fromOffset(railW - pad * 2, tabRows * (tabH + gap)),
		Parent = rail,
	}, {
		if compact
			then Ui.new("UIGridLayout", { CellPadding = UDim2.fromOffset(gap, gap), CellSize = UDim2.new(0.5, -gap / 2, 0, tabH), SortOrder = Enum.SortOrder.LayoutOrder })
			else Ui.new("UIListLayout", { Padding = UDim.new(0, gap), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	-- The tabs hang under the active ticket, whose height follows its content on desktop.
	ticket.frame:GetPropertyChangedSignal("Size"):Connect(function()
		tabList.Position = UDim2.fromOffset(pad, pad + drop + ticket.frame.Size.Y.Offset + gap)
	end)
	local actionArea = Ui.new("Frame", {
		Name = "Action",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, pad, 1, -pad),
		Size = UDim2.new(1, -pad * 2, 0, actionH),
		Parent = rail,
	})
	local actions = {}
	function ctx.actionHost(name: string): Frame
		if not actions[name] then
			actions[name] = Ui.new("Frame", { Name = name, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false, Parent = actionArea })
		end
		return actions[name]
	end

	local stations = {}
	for _, name in STATION_ORDER do
		local holder = Ui.new("Frame", { Name = name, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, stationH), Visible = false, Parent = stationArea })
		stations[name] = Stations[name].new(ctx, holder)
		stations[name].holder = holder
	end
	-- The screens whose backdrop is a flat picture, which the change between screens can fade
	-- (NavPlan.picture). Not one that shows the 3D room: the room is what is behind it, and its
	-- flat painting over the room was two rooms at once (Studio check 2026-12-03).
	local pictures: { [string]: boolean } = {}
	for _, name in STATION_ORDER do
		local art = Stations[name].background
		if art and not stations[name].world3D then
			pictures[name] = screenVeil.add(name, art)
		end
	end
	-- View receipt (Order only): brings back the newest served order's receipt, still, to read
	-- until it is closed. Bottom left over the counter front: clear of the customers' heads and
	-- tags, the rail and the hint strip. Shown only while there is one to open.
	local viewH = if compact then 48 else math.clamp(math.round(stationH * 0.075), 52, 68)
	local viewReceipt = Widgets.button("View receipt", function()
		if ctx.lastServed then
			ctx.showResult(ctx.lastServed, true)
		end
	end, "secondary")
	viewReceipt.frame.Name = "ViewReceipt"
	viewReceipt.frame.AnchorPoint = Vector2.new(0, 1)
	viewReceipt.frame.Position = UDim2.new(0, 8, 1, -8)
	viewReceipt.frame.Size = UDim2.fromOffset(math.round(viewH * 3.3), viewH)
	viewReceipt.frame.Visible = false
	viewReceipt.frame.ZIndex = 6
	viewReceipt.frame.Parent = stations.Order.holder

	-- Navigation: Astra's continuous ivory bar, one coral pill that slides to the selected
	-- tab, an icon and live label per tab and a single count badge.
	local nav = Ui.new("Frame", {
		Name = "Nav",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = if compact then UDim2.fromOffset(ctx.stationSize.X, navH) else UDim2.new(1, 0, 0, navH),
		Parent = root,
	})
	local barH = navH - (if compact then 6 else 10)
	local barW = math.min((if compact then ctx.stationSize.X else size.X) - (if compact then 8 else 24), if compact then 99999 else barH * 14)
	local bar = Ui.new("ImageLabel", {
		Name = "Frame",
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = Assets.Meta.navBar.slice,
		SliceScale = barH / Assets.Meta.navBar.height,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(barW, barH),
		Parent = nav,
	})
	Art.apply(bar, "ui_nav_bar")
	local edge = math.round(barH * 0.12)
	local tabW = (barW - edge * 2) / 4
	local selH = math.round(barH * 0.78)
	local selected = Ui.new("ImageLabel", {
		Name = "Selected",
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = Assets.Meta.navSelected.slice,
		SliceScale = selH / Assets.Meta.navSelected.height,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(tabW - edge, selH),
		ZIndex = 2,
		Parent = bar,
	})
	Art.apply(selected, "ui_nav_tab_selected")
	local iconNames = {}
	for _, name in STATION_ORDER do
		for _, chosen in { false, true } do
			local picture = NavPlan.tabPicture(name, chosen)
			if not table.find(iconNames, picture) then
				table.insert(iconNames, picture)
			end
		end
	end
	Art.preload(iconNames)
	TabFx.preload()
	local tabs = {}
	local labelSize = if compact then 16 else math.clamp(math.floor(barH * 0.3), 18, 30)
	local iconSize = math.round(barH * (if compact then 0.5 else 0.56))
	local badgeSize = if compact then 22 else math.clamp(math.round(barH * 0.32), 24, 36)
	for i, name in STATION_ORDER do
		local centreX = edge + tabW * (i - 0.5)
		local hit = Ui.new("TextButton", {
			Name = name .. "Tab",
			Text = "",
			AutoButtonColor = false,
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(edge + tabW * (i - 1), 0),
			Size = UDim2.new(0, tabW, 1, 0),
			ZIndex = 5,
			Parent = bar,
		})
		local content = Ui.new("Frame", {
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(centreX, barH / 2),
			Size = UDim2.fromOffset(tabW, barH),
			ZIndex = 3,
			Parent = bar,
		}, {
			Ui.new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, if compact then 4 else 10),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		})
		local pop = Ui.new("UIScale", { Scale = 1, Parent = content })
		local icon = Ui.new("ImageLabel", {
			BackgroundTransparency = 1,
			ScaleType = Enum.ScaleType.Fit,
			Size = UDim2.fromOffset(iconSize, iconSize),
			LayoutOrder = 1,
			ZIndex = 3,
			Parent = content,
		})
		local label = Ui.text({
			Text = STATION_LABEL[name] or name,
			FontFace = Theme.Font.display,
			TextSize = labelSize,
			TextWrapped = false,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, labelSize + 4),
			LayoutOrder = 2,
			ZIndex = 3,
			Parent = content,
		})
		local stroke = Ui.new("UIStroke", { Color = C.labelStroke, Thickness = if compact then 1 else 2, Enabled = false, Parent = label })
		-- The badge sits at the tab's top right, over the bar's upper edge.
		local b = badge(bar, badgeSize)
		b.Position = UDim2.fromOffset(edge + tabW * i - badgeSize * 0.7, badgeSize * 0.42)
		-- The station press cue (Motion.press): the tab's icon and label dip at once on touch
		-- or click and settle back on release; the hit area never moves.
		hit.MouseButton1Down:Connect(function()
			Motion.press(pop)
		end)
		hit.MouseButton1Up:Connect(function()
			Motion.release(pop)
		end)
		hit.MouseLeave:Connect(function()
			if pop.Scale < 1 then
				Motion.release(pop)
			end
		end)
		hit.Activated:Connect(function()
			Motion.release(pop)
			ctx.switchTo(name)
		end)
		-- What plays on the picture when the tab is chosen (TabFx).
		local fx = TabFx.new(name, icon, iconSize)
		tabs[name] = { label = label, icon = icon, stroke = stroke, badge = b, pop = pop, x = centreX, fx = fx }
	end
	local navSelected = selected

	-- Results hang in the rail where the served ticket hung, over the next ticket for a few
	-- seconds, never over the work surface: the next pizza, its slice counter and the ovens
	-- stay in view (Astra r14, phone capture 14). They never take input.
	local toastHolder = Ui.new("Frame", {
		Name = "Results",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(size.X - railW + pad, top + pad + drop),
		Size = UDim2.fromOffset(railW - pad * 2, 0),
		ZIndex = 9,
		Parent = root,
	})
	-- End-of-shift modal: an invisible button takes the input; Astra's scrim image dims the
	-- game behind the summary panel.
	local summary = Ui.new("TextButton", {
		Name = "Summary",
		Text = "",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		ZIndex = 20,
		Parent = root,
	})
	-- A tall screen draws the summary and level-up cards larger. The scale sits on the layer, so
	-- everything the cards measure and move is in the same units (ui.cardArea).
	-- Where the top bar's row reaches into the root (a tall screen, HudPlan.rowHeight) the card
	-- layers start under it, so a card is centred in the room it can be seen in.
	local cardTop = if hudInTopbar then top else 0
	local cardScale = if compact then 1 else ScreenArea.cardScale(size.Y - cardTop)
	summary.Position = UDim2.fromOffset(0, cardTop)
	summary.Size = UDim2.new(1 / cardScale, 0, 1 / cardScale, -cardTop / cardScale)
	if cardScale ~= 1 then
		Ui.new("UIScale", { Name = "CardScale", Scale = cardScale, Parent = summary })
	end
	-- A tap anywhere on the summary skips its reward motion to the final values (Astra r15
	-- motion brief 6); it never presses the action or touches the save.
	summary.Activated:Connect(function()
		if ctx.summaryShow and SummaryCard.playing(ctx.summaryShow) then
			SummaryCard.finish(ctx.summaryShow)
		end
	end)

	-- The shift summary dims and blocks the HUD too, so the modal covers the whole screen.
	-- Only needed when the HUD lives in the top bar's own ScreenGui, which draws above the
	-- root; there it covers the HUD band alone so the summary card below stays undimmed. In
	-- the root, the summary's own scrim already covers the HUD.
	local hudScrim = Ui.new("ImageButton", {
		Name = "HudScrim",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Stretch,
		ImageTransparency = Motion.T.scrim,
		Position = UDim2.fromOffset(-bleed.left, -bleed.top),
		Size = UDim2.new(1, bleed.left + bleed.right, 0, if hudInTopbar then inset.Min.Y + hudH + bleed.top else 0),
		Visible = false,
		ZIndex = 50,
		Parent = if hudInTopbar then topGui else nil,
	})
	Art.apply(hudScrim, "ui_scrim")

	local tutorial = Tutorial.new(root, compact, bar)
	-- The same glove over the summary and the shop, where there is no tab bar to keep clear of.
	local shopGuide = Tutorial.new(root, compact)

	ui = {
		tutorial = tutorial,
		shopGuide = shopGuide,
		hintStrip = hintStrip,
		hudScrim = hudScrim,
		root = root,
		day = day,
		coins = coins,
		setChef = setChef,
		chefFrame = chef.frame,
		ticket = ticket,
		clipRail = clipRail,
		railNote = railNote,
		tabList = tabList,
		tabH = tabH,
		tabW = if compact then (railW - pad * 2 - gap) / 2 else railW - pad * 2,
		railTabs = {},
		actions = actions,
		backgrounds = backgrounds,
		ovenRings = ovenRings,
		stations = stations,
		tabs = tabs,
		navSelected = navSelected,
		navBarH = barH,
		screenChange = screenChange,
		pictures = pictures,
		banner = banner,
		bannerText = bannerText,
		toastHolder = toastHolder,
		viewReceipt = viewReceipt,
		-- Where the nav band starts (the receipt stops just above it).
		navTop = size.Y - navH,
		summary = summary,
		cardScale = cardScale,
		cardTop = cardTop,
		-- The summary layer's size in its own units.
		cardArea = Vector2.new(size.X, size.Y - cardTop) / cardScale,
		summaryShift = nil,
	}
	-- The card that was up before the rebuild comes back (its old layer went with the old root).
	-- Pete's note may have opened itself again in the first refresh.
	ctx.paper = nil
	ctx.switchTo(ctx.station, true)
	local paperAs = ctx.paperAs
	if paperAs and not ctx.paper then
		showPaper(paperAs.kind, paperAs.fresh, paperAs.after)
	end
	-- So does the shop, at the page it was on (a phone turned round, a window resized).
	if shopPage then
		ctx.openShop(shopPage)
	end
end

------------------------------------------------------------------------------------------
-- Behaviour

-- The tab row answers a tap at once: the pill, each tab's picture and label, and the chosen
-- tab's animation (TabFx, on top of the transition and never delaying the screen).
local function showTabs(name: string, instant: boolean, changed: boolean, travel: TweenInfo)
	local animated = prototype("RestaurantariaTabFx", NavPlan.TAB_FX)
	for n, t in ui.tabs do
		local on = n == name
		-- A chosen tab keeps its colours (NavPlan.tabPicture).
		Art.apply(t.icon, NavPlan.tabPicture(n, on))
		t.label.TextColor3 = if on then C.label else C.ink
		t.stroke.Enabled = on
		if on then
			local target = UDim2.fromOffset(t.x, ui.navBarH / 2)
			if instant or not changed then
				ui.navSelected.Position = target
			else
				TweenService:Create(ui.navSelected, travel, { Position = target }):Play()
			end
		end
		if not on or not animated then
			t.fx.clear()
		elseif changed or instant then
			-- A layout built with the tab already chosen shows its resting state; a tab
			-- tapped while it is chosen keeps what it shows.
			local moving = changed and not instant
			t.fx.select(moving)
			if moving and not Motion.reduced() then
				Motion.pop(t.pop, NavPlan.T.popFrom, NavPlan.T.popPeak, NavPlan.T.pop)
			end
		end
	end
end

-- Makes `name` the screen that shows: its work surface, backdrop and main action.
local function showStation(name: string)
	for n, s in ui.stations do
		s.holder.Visible = n == name
		if s.setActive then
			s.setActive(n == name)
		end
	end
	-- A station that shows the 3D world (the hybrid Order counter) needs the backdrop gone.
	backdrop.Enabled = not ui.stations[name].world3D
	-- Studio dev art: images freed while this station was hidden come back now.
	Art.restore(ui.stations[name].holder)
	for n, f in ui.backgrounds do
		f.Visible = n == name
		if n ~= name then
			for _, tile in f:GetChildren() do
				Art.release(tile :: ImageLabel)
			end
		end
	end
	local shownBackground = ui.backgrounds[name]
	if shownBackground then
		for _, tile in shownBackground:GetChildren() do
			Art.apply(tile :: ImageLabel, tile:GetAttribute("Art") :: string)
		end
	end
	for n, f in ui.actions do
		f.Visible = n == name
	end
end

-- `how`: nothing for a tap (a tab, an oven pill); true for at once with nothing moving (a
-- layout rebuild); "now" when the game moves the player itself and what follows needs the new
-- screen in place before this returns (the return to Order after a serve).
function ctx.switchTo(name: string, how: (boolean | string)?)
	if not ui then
		return
	end
	local instant = how == true
	-- A change between screens still on its way lands first, so this one starts from a
	-- settled screen (and ctx.station is the screen that shows).
	ui.screenChange.finish()
	local from = ctx.station
	local changed = from ~= name
	local moving = changed and not instant
	-- PROTOTYPE (Lawson 2026-12-03, "will be cut if i deem it too much"): the dissolve, slide
	-- and sounds between screens. Off, everything below the next block is skipped and a
	-- switch is what it was before.
	local between = moving and prototype("RestaurantariaScreenChange", NavPlan.SCREEN_CHANGE)
	if changed and ctx.dropGrade then
		ctx.dropGrade()
	end
	showTabs(name, instant, changed, if between then NAV_TRAVEL else NAV_SLIDE)
	if not between then
		ctx.station = name
		-- Moving to another station is moving on: the order result closes (Astra Reply 23).
		if changed and ctx.closeResult then
			ctx.closeResult()
		end
		showStation(name)
		if moving then
			Widgets.tweenIn(ui.stations[name].holder, 24)
		end
		ctx.refresh()
		return
	end
	if ctx.closeResult then
		ctx.closeResult()
	end
	if how ~= "now" then
		-- One click per accepted press and one swish per change; none when the game moves the
		-- player itself (the serve's own sounds play then).
		Motion.hook("tab")
		Motion.hook("screen")
	end
	local leaving = ui.stations[from]
	ui.screenChange.play({
		to = name,
		picture = NavPlan.picture(from, name, ui.pictures),
		mode = if Motion.reduced() then "reduced" elseif how == "now" then "reveal" else "full",
		dir = NavPlan.direction(STATION_ORDER, from, name),
		slide = NavPlan.slide(ctx.stationSize.X),
		-- A station that shows the 3D room keeps its frame still: its name tags follow the
		-- customers' heads.
		leaving = if leaving and not leaving.world3D then leaving.holder else nil,
		entering = function(): GuiObject?
			local s = ui and ui.stations[name]
			return if s and not s.world3D then s.holder else nil
		end,
		swap = function()
			ctx.station = name
			showStation(name)
			ctx.refresh()
		end,
	})
end

-- A hands-on purchase moment is over: the game's own screens are back, and a new layout that was
-- held back meanwhile is made now.
local function momentDone()
	local rebuild = ctx.rebuildDue
	ctx.restoring, ctx.restoreDue, ctx.rebuildDue = nil, nil, nil
	if rebuild then
		buildLayout()
	else
		ctx.refresh()
	end
end

-- The tip jar was bought: its own moment in the Order room, over the shop, which is there again
-- afterwards at the same page. Without its pictures or its model the shop's own thanks is all.
function ctx.acquireTipJar()
	local room = ui and ui.stations.Order.room
	local moment = require(script.Parent.TipJarMoment)
	if ctx.restoring or not moment.available(room) then
		return
	end
	ctx.restoring = true
	moment.play({
		gui = player.PlayerGui,
		room = room,
		stage = function()
			if ctx.station ~= "Order" then
				ctx.switchTo("Order", true)
			end
		end,
		done = momentDone,
	})
end

-- The counter, the awning or the bench was bought (ok) or refused. Bought: it is restored by hand in the
-- Order room, over the shop, which is there again afterwards at the same page.
function ctx.restoreByHand(id: string, ok: boolean)
	if not ok or not ui or not ui.stations.Order.room or ctx.restoring then
		ctx.restoreDue = nil
		ctx.refresh()
		return
	end
	ctx.restoring = true
	local effect = (Progression.UpgradeById :: any)[id].effect
	local moment: any = require(if id == "awning" then script.Parent.AwningMoment elseif id == "bench" then script.Parent.BenchMoment else script.Parent.CounterMoment)
	moment.play({
		gui = player.PlayerGui,
		percent = Progression.percent(effect.patienceShare or 0),
		guests = effect.guests or 0,
		seconds = effect.patience or 0,
		room = ui.stations.Order.room,
		stage = function()
			if ctx.station ~= "Order" then
				ctx.switchTo("Order", true)
			end
		end,
		done = momentDone,
	})
end

-- Results of an action never move the player: the destination tab flashes instead, so a
-- second tap can't land on whatever control sits in the same spot on the next station.
function ctx.nudge(name: string)
	if ui and ctx.station ~= name then
		-- The destination tab's icon and label pop once.
		-- Through Motion, which owns the same scale as the tab's press cue.
		Motion.pop(ui.tabs[name].pop, 1.18, 0.98, Theme.Motion.nudge)
	end
end

function ctx.selectTicket(id: number?)
	ctx.selectedTicket = id
	ctx.refresh()
end

-- An order just taken: its ticket flies from the guest to the rail (the UI plan: the ticket
-- "flies from the guest to the rail when the order is taken"). A small paper with the order's
-- number leaves the guest's head, grows along a low arc and lands where the ticket hangs; the
-- ticket then settles on its clips with a soft knock. With no guest on screen the ticket only
-- settles; with reduced motion it simply appears, as before. Supplied art: the ticket's paper.
function ctx.ticketFlight(id: number, from: Vector2?)
	if not ui then
		return
	end
	if Motion.reduced() then
		-- Nothing moves, but the order still has its sound (the standard keeps cues).
		Motion.hook("cue", "thump", 1.5, 0.3)
		return
	end
	local FLIGHT = 0.34
	local ticket = ui.ticket.frame
	if not ticket.Visible then
		return
	end
	local hang = Motion.scale(ticket)
	local function settle()
		if ticket.Parent then
			Motion.hook("cue", "thump", 1.5, 0.3)
			Motion.pop(hang, 0.9, 1.04, 0.24)
		end
	end
	if not from then
		settle()
		return
	end
	local root = ui.root
	local rootAt = root.AbsolutePosition
	local size = ticket.AbsoluteSize
	local w = size.X
	local h = math.round(w * 0.62)
	local start = from - rootAt
	local to = ticket.AbsolutePosition - rootAt + Vector2.new(w / 2, h / 2)
	local paper = Ui.new("Frame", {
		Name = "TicketFlight",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(start.X, start.Y),
		Size = UDim2.fromOffset(w, h),
		ZIndex = 15,
		Parent = root,
	})
	Widgets.ticketBody(paper, w, h)
	Ui.text({
		Name = "Number",
		Text = HudPlan.ticketText(id),
		FontFace = Theme.Font.display,
		TextSize = math.round(h * 0.36),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 2,
		Parent = paper,
	})
	local grow = Ui.new("UIScale", { Scale = 0.16, Parent = paper })
	-- The ticket itself waits out of sight until the paper lands on it.
	hang.Scale = 0.001
	Motion.hook("cue", "whoosh", 1.3, 0.35)
	local lift = math.max(36, math.abs(to.X - start.X) * 0.12)
	Motion.run(paper, FLIGHT, function(p: number)
		local e = p * p * (3 - 2 * p) -- ease in and out
		local at = start:Lerp(to, e)
		paper.Position = UDim2.fromOffset(at.X, at.Y - lift * math.sin(math.pi * p))
		grow.Scale = 0.16 + 0.84 * e
		paper.Rotation = -10 * (1 - e)
	end, function()
		paper:Destroy()
		hang.Scale = 1
		settle()
	end)
end

local function refreshRail(snap: any)
	-- The big ticket is whatever the visible station is working on (or the selected ticket);
	-- every other open ticket is a tab underneath it.
	local active = ctx.activeTicket(snap)
	local open = {}
	for _, customer in snap.customers do
		if customer.status == "ordered" then
			table.insert(open, customer)
		end
	end
	table.sort(open, function(a, b)
		return a.id < b.id
	end)
	local shown = nil
	for _, c in open do
		if c.id == active then
			shown = c
		end
	end
	shown = shown or open[1]
	ui.ticket:set(shown)
	-- While a result card hangs here it has the ticket area to itself (Astra 2026-11-30: the
	-- next ticket's rows peeked out under it).
	local covered = ctx.resultCover ~= nil and ctx.resultCover.Parent ~= nil
	ui.ticket.frame.Visible = shown ~= nil and not covered
	-- The other open tickets' tabs too: under the shorter receipt the next one ("#04 Cheese")
	-- peeked out below its edge (Studio sync 2026-12-01, still 10; Astra Reply 23 acceptance:
	-- no ticket shows through).
	ui.tabList.Visible = not covered
	-- The clip rail holds the ticket, or the empty-state note in its place.
	ui.clipRail.Visible = true
	-- The empty rail's note: on Order, who is ready to order (or why nobody is); elsewhere,
	-- what comes first. Exactly one instruction shows, so the hint strip stays empty
	-- meanwhile. Wording is a proposal (open "empty-state wording" item).
	ctx.railEmpty = shown == nil
	ui.railNote.frame.Visible = ctx.railEmpty and not covered
	if ctx.railEmpty then
		local waiting = {}
		for _, customer in snap.customers do
			if customer.status == "waiting" then
				table.insert(waiting, customer)
			end
		end
		if snap.finished then
			-- A shift ends once every customer is served; the summary sits over the rail.
			ui.railNote:set("Shift complete", "All customers served")
		elseif ctx.station == "Order" then
			if #waiting == 1 then
				ui.railNote:set("Ready to order", string.format("%s is waiting", waiting[1].label or waiting[1].name or "A customer"))
			elseif #waiting > 1 then
				ui.railNote:set("Ready to order", string.format("%d customers are waiting", #waiting))
			elseif #snap.customers < snap.customerCount then
				ui.railNote:set("No one waiting", "Next customer on the way")
			else
				ui.railNote:set("No one waiting", "Check your pizzas")
			end
		else
			ui.railNote:set(nil, RAIL_NOTE[ctx.station] or "")
		end
	end
	local seen = {}
	for _, customer in open do
		if customer ~= shown then
			seen[customer.id] = true
			local tab = ui.railTabs[customer.id]
			if not tab then
				tab = Widgets.railTab(customer, ui.tabH, ctx.compact, ui.tabW)
				tab.button.LayoutOrder = customer.id
				tab.button.Parent = ui.tabList
				tab.button.Activated:Connect(function()
					ctx.selectTicket(customer.id)
				end)
				ui.railTabs[customer.id] = tab
			end
			tab.customer = customer
		end
	end
	for id, tab in ui.railTabs do
		if not seen[id] then
			tab.button:Destroy()
			ui.railTabs[id] = nil
		end
	end
end

-- A level changes at its level-up (Lawson's approved sequence, 2026-12-21). hold: the level
-- whose level-up is still to come (owed, or up and not yet handed over); the top bar's pill and
-- the summary's bar stay on the level before it until then. shown: the last level handed over.
-- A shift whose XP the save does not have yet is taken to bring its level-up with it.
local function levelStage(snap: any): SummaryLines.Stage
	local owed = snap.progress and snap.progress.perkChoice
	local card = ctx.levelCard
	local hold: number? = nil
	if card and ctx.levelShown ~= card.level then
		hold = card.level
	elseif owed and ctx.levelShown ~= owed.level then
		hold = owed.level
	elseif snap.finished == true and snap.recorded ~= true and snap.profile and type(snap.profile.xp) == "number" then
		hold = Progression.levelAt(snap.profile.xp) + 1
	end
	return { hold = hold, shown = ctx.levelShown }
end

local function refreshHud(snap: any, land: boolean?)
	local profile = snap.profile or {}
	-- While the summary is open the HUD keeps the day just completed (QA-013): the save
	-- counting the shift must not move it to the next day before the next shift starts.
	local day = if snap.finished and snap.day then snap.day else (profile.shiftsCompleted or 0) + 1
	ui.day.Text = HudPlan.dayText(day, ctx.compact)
	-- The tutorial bonus is counted with the shift's coins until the save records both.
	local total = (profile.tips or 0) + (if snap.recorded then 0 else snap.tips + (snap.tutorialBonus or 0))
	ui.coins.Text = HudPlan.coinText(math.max(total - ctx.coinsOwed, 0), ctx.compact)
	-- The chef pill reads the saved XP alone, on the curve the shift summary uses: the shift's
	-- own XP joins it when the save has counted the shift, as the summary's solid bar does.
	-- A level changes at its level-up: while one is owed, or up and not yet handed over, the pill
	-- keeps the level before it (full of XP), so the bar never names a level the player has not
	-- been given yet.
	local xp = profile.xp
	-- The shift's own XP lands on the pill once the summary has shown it (its sequence over or
	-- skipped): until then the pill keeps the XP the shift began with.
	local landed = ctx.xpLanded == snap.shiftId
	if snap.finished == true and snap.recorded == true and not landed and type(xp) == "number" then
		xp = math.max(xp - (snap.xp or 0), 0)
	end
	local hold = levelStage(snap).hold
	if hold and type(xp) == "number" then
		xp = math.min(xp, Progression.levelStart(hold) - 1)
	end
	ui.setChef(HudPlan.chef(xp, Progression.curve), land == true or (snap.finished == true and landed))
end

local function refreshBadges(snap: any)
	local counts = { Order = 0, Topping = 0, Bake = 0, Cut = 0 }
	for _, c in snap.customers do
		if c.status == "waiting" then
			counts.Order += 1
		end
	end
	for _, p in snap.pizzas do
		if p.stage == "topping" then
			counts.Topping += 1
		elseif p.stage == "oven" then
			counts.Bake += 1
		elseif p.stage == "cutting" then
			counts.Cut += 1
		end
	end
	for name, t in ui.tabs do
		t.badge.Visible = counts[name] > 0
		(t.badge:FindFirstChild("Count") :: TextLabel).Text = tostring(counts[name])
	end
end

-- View receipt shows while the newest served order's receipt is filed (not on screen).
local function refreshViewReceipt(snap: any)
	local b = ui.viewReceipt
	GradeCard.warm(ui.root)
	local customer = if ctx.lastServed then ctx.customer(snap, ctx.lastServed) else nil
	local open = ctx.gradeCard ~= nil or (ctx.resultCard ~= nil and ctx.resultCard.Parent ~= nil)
	-- Not while a serve is in flight either: its receipt is about to play.
	local show = customer ~= nil and customer.result ~= nil and not open and not snap.finished and ctx.serving == 0
	if show ~= b.frame.Visible then
		b.frame.Visible = show
		-- It arrives as the receipt leaves: one small pop, so the eye follows it there.
		if show and not Motion.reduced() then
			Motion.pop(b.press, 0.86, 1.05, 0.24)
		end
	end
end

local function refreshSummary(snap: any)
	local summary = ui.summary
	-- The last order's result stays in front until it is closed, then the summary shows
	-- (Astra Reply 23); closing it refreshes, which lands here again.
	local waiting = snap.finished == true and (ctx.serving > 0 or ctx.gradeCard ~= nil or (ctx.resultCard ~= nil and ctx.resultCard.Parent ~= nil))
	summary.Visible = snap.finished == true and not waiting
	-- The rail's own "Shift complete" note would show round the card's edge (cut off by it on a
	-- phone); the card says it.
	if summary.Visible then
		ui.railNote.frame.Visible = false
	end
	ui.hudScrim.Visible = (snap.finished == true and not waiting) or ctx.paper ~= nil
	-- Over the summary or a paper card the top bar is warmed like the room behind the card,
	-- never darkened.
	local band = ui.hudScrim
	local warmBand = summary.Visible or ctx.paper ~= nil
	if warmBand ~= (band:GetAttribute("Warm") == true) then
		band:SetAttribute("Warm", warmBand)
		band.ImageTransparency = if warmBand then 1 else Motion.T.scrim
		band.BackgroundColor3 = Theme.Light.warmRoom
		band.BackgroundTransparency = if warmBand then 1 - Theme.Light.warmRoomStrength else 1
	end
	if waiting then
		return
	end
	-- Refreshed when the save result arrives (which can be after the shift ends) and when a
	-- newer snapshot changes any shown amount, even with the same save wording (Astra r17
	-- R17-06); the play-once cue below keeps a refresh from replaying anything.
	local key = if snap.finished then SummaryLines.receiptKey(snap) else nil
	if not snap.finished then
		-- The shift moved on: the old card's motion and resting glints end with it.
		if ctx.summaryShow then
			SummaryCard.close(ctx.summaryShow)
			ctx.summaryShow = nil
		end
		return
	end
	if ui.summaryShift == key then
		return
	end
	ui.summaryShift = key
	local area = ui.cardArea
	-- Why this card is being built (play-once presentation state, kept in ctx outside the UI
	-- that buildLayout rebuilds, keyed by shift): only the first showing of a shift fades the
	-- scrim in, reveals its earnings and counts its XP into the bar (as a labelled projection
	-- while the save runs); the save's acceptance locks it in once without replaying it; a
	-- resize, correction or late notification shows the final state at once. The save line's
	-- landing ("Saved!") plays once too, timed on the motion clock.
	local cue = SummaryLines.presentation(ctx.presented, snap, Progression.curve, Motion.now())
	-- Values from SummaryLines, layout from SummaryCard (V25-01..03); the XP bar uses the
	-- server's own per-rank threshold (Astra r12 rule), never a number of the UI's own.
	local model = SummaryLines.model(snap, Progression.curve, SummaryLines.upNext, levelStage(snap))
	-- A save result or a corrected amount for the card already on screen updates it in place,
	-- so a count or fill in progress carries on; anything that changes the card's rows or
	-- size rebuilds it (on final values, never replayed).
	local shape = string.format("%s|%dx%d|%s|%s|%s", tostring(snap.shiftId), area.X, area.Y, tostring(ctx.compact), tostring(model.bar ~= nil), tostring(model.bonus > 0))
	local card = summary:FindFirstChild("Card")
	if ctx.summaryShow and ctx.summaryShape == shape and card and ctx.summaryShow.view.card == card then
		SummaryCard.update(ctx.summaryShow, model, cue)
		ctx.summarySnap = snap
		return
	end
	if ctx.summaryShow then
		SummaryCard.close(ctx.summaryShow)
		ctx.summaryShow = nil
	end
	Ui.clear(summary)
	-- The room behind is warmed and blurred, never darkened (Lawson, 22 Dec 2026: the level-up's
	-- look for this screen). A blur only reaches the 3D room, so over a 2D station the warmth
	-- is stronger. The level-up fades this room into its own and back (LevelUpCard).
	local Lighting = game:GetService("Lighting")
	local scrim = Ui.new("Frame", { Name = "Scrim", BackgroundColor3 = Theme.Light.warmRoom, BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 20, Parent = summary })
	ScreenArea.coverSides(scrim)
	local stale = Lighting:FindFirstChild("SummaryBlur")
	if stale then
		stale:Destroy()
	end
	local blur = Instance.new("BlurEffect")
	blur.Name = "SummaryBlur"
	blur.Size = 0
	blur.Enabled = summary.Visible
	blur.Parent = Lighting
	local shown = summary:GetPropertyChangedSignal("Visible"):Connect(function()
		blur.Enabled = summary.Visible
	end)
	scrim.Destroying:Connect(function()
		shown:Disconnect()
		blur:Destroy()
	end)
	local warmth = if ctx.station == "Order" then Theme.Light.warmRoomStrength else 0.55
	local function room(p: number)
		scrim.BackgroundTransparency = 1 - warmth * p
		blur.Size = Theme.Light.blur * p
		if band:GetAttribute("Warm") == true then
			band.BackgroundTransparency = 1 - Theme.Light.warmRoomStrength * p
		end
	end
	if cue.revealEarnings and not Motion.reduced() then
		-- On the motion clock with the panel's entry.
		Motion.run(Motion.keyOf(scrim, "fade"), Motion.T.panelEnter, room)
	else
		room(1)
	end
	ctx.summarySnap = snap
	local view = SummaryCard.build(summary, area, ctx.compact, model, function()
		-- The press completes the presentation and continues once (motion brief 6).
		if ctx.summaryShow then
			SummaryCard.finish(ctx.summaryShow)
		end
		-- The server starts the next shift only once this one's rewards are settled; the
		-- button is a standby while the save runs and "Retry save" after a failed one. The
		-- latest snapshot decides, since the card may have been updated in place.
		local latest = ctx.summarySnap
		if latest.settlement == "retry" then
			ctx.send("retrySave", {})
		elseif SummaryLines.settled(latest) and not ctx.paper then
			local progress = ctx.snapshot.progress
			if progress and progress.perkChoice then
				return -- The press ended the reward motion: the level-up card comes up now.
			end
			local function nextDay()
				ctx.send("newShift", {})
			end
			-- A star earned by this day or by what was bought after it is shown on the way out, so
			-- it never covers the summary; its button starts the next day.
			-- The newest snapshot: the summary's own is not renewed by a purchase.
			local stars = Goals.progress(Goals.fromSnapshot(ctx.snapshot)).stars
			if ctx.starsSeen ~= nil and stars > ctx.starsSeen then
				ctx.starsSeen = stars
				showPaper("goals", true, nextDay)
			else
				nextDay()
			end
		end
	end, function()
		-- A tap on the scrolling rows skips like a tap anywhere else; a scroll never does.
		if ctx.summaryShow and SummaryCard.playing(ctx.summaryShow) then
			SummaryCard.finish(ctx.summaryShow)
		end
	end, if ctx.openShop
		then function()
			-- Shop (Astra's hand-off r24): settles the reveal and opens the shop once, with the
			-- payout recorded; the summary stays behind it with settled totals.
			if ctx.summaryShow then
				SummaryCard.finish(ctx.summaryShow)
			end
			if SummaryLines.settled(ctx.summarySnap) and ctx.openShop then
				ctx.openShop()
			end
		end
		else nil, function(slot: GuiObject, px: number, guest: any): boolean
		-- A guest's face on the card: the avatar the room showed for them (or their look's own).
		local order = ui.stations.Order
		return AvatarFace.fill(slot, px, guest.look, if order.avatarOf then order.avatarOf(guest) else nil)
	end)
	ctx.summaryShape = shape
	ctx.summaryShow = SummaryCard.show(view, model, cue, function()
		-- The card has shown the shift's XP: it lands on the top bar's pill.
		if ctx.xpLanded ~= snap.shiftId then
			ctx.xpLanded = snap.shiftId
			local latest = ctx.snapshot
			refreshHud(if latest and latest.shiftId == snap.shiftId then latest else snap, true)
		end
	end)
end

-- The level-up card: over the summary once the shift's XP is saved and a perk choice is owed,
-- after the summary's reward motion has played (or been skipped). It leaves by itself once the
-- choice is saved; a second owed level (a save that jumped two) gets its own card next.
local function refreshLevelUp(snap: any)
	local choice = snap.progress and snap.progress.perkChoice
	if choice and snap.finished == true and ui.summary.Visible then
		-- The level-up's pictures are drawn ready while the summary still counts.
		LevelUpCard.warm(ui.summary)
	end
	local want = snap.finished == true
		and choice ~= nil
		and ui.summary.Visible
		and SummaryLines.settled(snap)
		and not (ctx.summaryShow and SummaryCard.playing(ctx.summaryShow))
	local card = ctx.levelCard
	if card and (not want or card.level ~= choice.level or card.holder.Parent ~= ui.summary) then
		-- A card whose choice is with the save leaves by itself, once the save no longer asks
		-- for that level: the next card, if another level is owed, comes up after it has gone.
		if card:busy() and card.holder.Parent == ui.summary and ui.summary.Visible and snap.finished == true then
			card:confirm()
			return
		end
		card:destroy()
		ctx.levelCard = nil
		card = nil
	end
	if want and not card then
		local shown: any
		shown = LevelUpCard.show(ui.summary, ui.cardArea, ctx.compact, choice, function(id: string, done: (boolean) -> ())
			ctx.send("choosePerk", { id = id, level = choice.level }, function(ok: boolean)
				done(ok)
			end)
		end, function()
			if ctx.levelCard == shown then
				ctx.levelCard = nil
			end
		end, {
			-- The reward goes home: the perk to the level pill, which shows the level from then
			-- on, and the new topping to the Make tab, which pops.
			pill = ui.chefFrame,
			tab = ui.tabs.Topping.icon,
			band = ui.hudScrim,
			bar = if ctx.summaryShow then ctx.summaryShow.view.track else nil,
			flip = function(level: number)
				ctx.levelShown = level
				refreshHud(ctx.snapshot, true)
				Shine.sheen(nil, ui.chefFrame, { life = 0.5, z = 6, peak = 0.35, corner = UDim.new(1, 0) })
				-- The summary's bar starts the new level and fills to where the XP stands. From the
				-- newest snapshot: the summary's own is not renewed by a perk choice.
				if ctx.summaryShow and ctx.snapshot.finished == true then
					SummaryCard.refill(ctx.summaryShow, SummaryLines.model(ctx.snapshot, Progression.curve, SummaryLines.upNext, levelStage(ctx.snapshot)))
				end
			end,
			landed = function()
				Motion.pop(ui.tabs.Topping.pop, 1.18, 0.98, Theme.Motion.nudge)
			end,
		})
		ctx.levelCard = shown
	end
end

-- Pete's note before a save's first order, and the day's card before a day's first guest. (A new
-- star's card: the summary's button.)
-- A save that failed to load stands in as a new one, so nothing is decided from it.
local function refreshPaper(snap: any)
	if not snap.profile or snap.profile.status == "failed" then
		return
	end
	if ctx.starsSeen == nil then
		ctx.starsSeen = Goals.progress(Goals.fromSnapshot(snap)).stars
	end
	if ctx.paper then
		return
	end
	local profile = snap.profile
	if profile and (profile.shiftsCompleted or 0) == 0 and not snap.finished and not ctx.noteSeen then
		for _, customer in snap.customers do
			if customer.status ~= "waiting" then
				ctx.noteSeen = true
				return
			end
		end
		showPaper("note")
	elseif snap.card and not snap.finished and ctx.dayCardShift ~= snap.shiftId then
		ctx.dayCardShift = snap.shiftId
		showPaper("day")
	end
end

-- The grade card leaves at once (the player moved to another station, or served again): coins
-- still in the air are counted in.
function ctx.dropGrade()
	local card = ctx.gradeCard
	ctx.gradeCard = nil
	if card then
		card:destroy()
	end
	if ctx.coinsOwed ~= 0 then
		ctx.coinsOwed = 0
		if ui and ctx.snapshot then
			refreshHud(ctx.snapshot)
		end
	end
end

function ctx.showResult(ticketId: number, reopen: boolean?)
	local snap = ctx.snapshot
	local customer = snap and ctx.customer(snap, ticketId)
	if not ui or not customer or not customer.result then
		return
	end
	if not reopen then
		ctx.lastServed = ticketId
		-- A receipt the player opened to read stays put; this one waits under View receipt.
		if ctx.resultMode == "reopened" and ctx.resultCard ~= nil and ctx.resultCard.Parent ~= nil then
			ctx.refresh()
			return
		end
		-- Lawson 2026-12-02: "Once you serve a pizza, it should take you back to the main
		-- lobby." The receipt plays over the Order room. Only from Cut, where Serve is: a player
		-- who moved on while the reply was on its way (to Make for the next pizza, say) stays
		-- where they went, so the return never drops a tool from their hand; the receipt then
		-- plays there without the room's reaction.
		if ctx.station == "Cut" then
			ctx.autoReturnAt = os.clock()
			-- "now": the receipt and the customer's reaction below need the room in place.
			ctx.switchTo("Order", "now")
		end
	end
	-- Wording from ResultLines (offline-checked); the layout below draws it. The cheese line
	-- follows what the served pizza shows (CheeseAdvice, Astra 2026-12-01): the bare-spot line
	-- only for a visible miss.
	local cheeseSay = nil
	for _, p in snap.pizzas do
		if p.ticketId == ticketId and p.make and p.make.cheese then
			cheeseSay = CheeseAdvice.resultLine(CheeseAdvice.look(MakeCheese.pinches(p.make.cheese)))
		end
	end
	local model = ResultLines.model(customer.result, customer.label, cheeseSay)
	-- A card replacing one that already covers the ticket area covers it at once (no flash
	-- of the ticket between two cards).
	local wasCovered = ctx.resultCover ~= nil and ctx.resultCover.Parent ~= nil
	Ui.clear(ui.toastHolder)
	local compact = ctx.compact
	local width = ui.toastHolder.Size.X.Offset
	local served = nil
	for _, p in snap.pizzas do
		if p.ticketId == ticketId then
			served = p
		end
	end
	-- The receipt (ResultReceipt) once its panel is uploaded; until then, and where the screen
	-- is too small for it, the plain card below.
	local holderPos = ui.toastHolder.AbsolutePosition - ui.root.AbsolutePosition
	local receiptSize = if Art.has(ResultReceipt.ART)
		then ResultReceipt.fit(ui.root.AbsoluteSize.X - 34, ui.navTop + 6 - holderPos.Y, compact)
		else nil
	-- MOT-03 (version 49 review): over the Order room the receipt keeps 8 px clear of every
	-- customer's head (where they stand at the counter or a pace back; an empty spot counts as
	-- if someone stood there). Same anchor (top right), same content: first at its usual
	-- size, else as large as clears, never below the phone receipt's height. While it shows, a
	-- customer who would still come under it sidesteps (OrderCrowd.reserve) and steps back once
	-- it has gone. Boxes in Order station px.
	local OrderCrowd = require(script.Parent.OrderCrowd)
	OrderCrowd.release()
	local orderFrame = ui.stations.Order.frame
	local keepClear: { x0: number, y0: number, x1: number, y1: number }? = nil
	if receiptSize and ctx.station == "Order" and orderFrame then
		local at = orderFrame.AbsolutePosition
		local right = ui.root.AbsolutePosition.X + ui.root.AbsoluteSize.X - 17 - at.X
		local top = ui.toastHolder.AbsolutePosition.Y - at.Y
		local w, h, clear = ServeSequence.clearSize(receiptSize.X, receiptSize.Y, right, top, OrderCrowd.zones(), OrderCrowd.MARGIN, ResultReceipt.ASPECT, math.min(receiptSize.Y, ResultReceipt.PHONE_H))
		receiptSize = Vector2.new(w, h)
		-- Where no size clears (a phone: the receipt takes two thirds of the room), the customers
		-- stay where they stand, as before. Moved aside there, three do not fit in what is left:
		-- the next one slid over the customer being served (Studio, 19 Dec, 667 x 375).
		if clear then
			keepClear = { x0 = right - w, y0 = top, x1 = right, y1 = top + h }
		end
	end
	local toast: any
	local coin: any
	local receipt: ResultReceipt.Built? = nil
	if receiptSize then
		-- The face is the avatar the room showed for this customer (or their look's own).
		local order = ui.stations.Order
		local avatar = if order.avatarOf then order.avatarOf(customer) else nil
		receipt = ResultReceipt.build(ui.toastHolder, receiptSize, model, customer.look, if served
			then function(slot: Instance, side: number)
				-- Its own group, as on the plain card, so the fade covers the layers as one.
				local margin = 2
				local group = Ui.new("CanvasGroup", {
					Name = "ThumbnailGroup",
					BackgroundTransparency = 1,
					Position = UDim2.fromOffset(-margin, -margin),
					Size = UDim2.fromOffset(side + margin * 2, side + margin * 2),
					ZIndex = 10,
					Parent = slot,
				})
				local pic = Widgets.pizza()
				pic.frame.Name = "Thumbnail"
				pic.frame.Position = UDim2.fromOffset(margin, margin)
				pic.frame.Size = UDim2.fromOffset(side, side)
				pic.frame.ZIndex = 10
				pic.frame.Parent = group
				local seconds = served.bakeSeconds or 0
				pic:set(served, Widgets.doneness(seconds), ctx.ovenStatus(customer.order.bake, seconds).burnt)
			end
			else nil, avatar)
		local built = receipt :: ResultReceipt.Built
		toast = built.frame
		coin = built.coin
		-- Inset from the screen's right edge as in Astra's reference; it reaches in over the
		-- worktop so the text keeps its size, and has the ticket area to itself (cover below).
		toast.AnchorPoint = Vector2.new(1, 0)
		toast.Position = UDim2.new(0, ui.root.AbsoluteSize.X - 17 - holderPos.X, 0, 0)
		if keepClear then
			-- From now (during the customer's reaction, before the receipt comes in) until the
			-- receipt is gone: removed, filed, closed or replaced.
			OrderCrowd.reserve(keepClear, toast)
			toast.Destroying:Connect(function()
				OrderCrowd.release(toast)
			end)
		end
	else
		local padX, padY = if compact then 10 else 16, if compact then 8 else 12
		local titleSize = if compact then 18 else 24
		local partSize = if compact then 16 else 18
		local noteSize = if compact then 14 else 16
		local thumb = if compact then 56 else 72
		toast = Ui.new("ImageLabel", {
			Name = "Result",
			BackgroundTransparency = 1,
			ScaleType = Enum.ScaleType.Slice,
			SliceCenter = Assets.Meta.card.slice,
			SliceScale = if compact then 0.5 else 0.7,
			-- Centred on the rail's top edge (the same resting place), so the entry pop grows
			-- from the card's middle.
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0),
			Size = UDim2.fromOffset(width, thumb + padY * 2),
			ZIndex = 9,
			Parent = ui.toastHolder,
		})
		Art.apply(toast, "ui_card_result")
		local content = Ui.new("Frame", {
			Name = "Content",
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(padX, padY),
			Size = UDim2.fromOffset(width - padX * 2, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			ZIndex = 10,
			Parent = toast,
		}, {
			Ui.new("UIListLayout", { Padding = UDim.new(0, if compact then 4 else 6), SortOrder = Enum.SortOrder.LayoutOrder }),
		})
		-- Title across the card, then the grade's parts as short rows beside the served pizza (56
		-- px on phones, 72 px on wide screens; Astra r13's result view).
		-- The grade has its own label, so a long name is shortened and the grade never is.
		local title = Ui.new("Frame", { Name = "Title", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, titleSize + 4), LayoutOrder = 0, ZIndex = 10, Parent = content })
		local grade = Ui.text({
			Name = "Grade",
			Text = model.gradeText,
			FontFace = Theme.Font.display,
			TextSize = titleSize,
			TextWrapped = false,
			TextXAlignment = Enum.TextXAlignment.Right,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.fromScale(1, 0),
			Size = UDim2.fromScale(0, 1),
			AutomaticSize = Enum.AutomaticSize.X,
			ZIndex = 10,
			Parent = title,
		})
		local name = Ui.text({
			Name = "Name",
			Text = model.name,
			FontFace = Theme.Font.display,
			TextSize = titleSize,
			TextTruncate = Enum.TextTruncate.AtEnd,
			TextWrapped = false,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 10,
			Parent = title,
		})
		local function fitName()
			name.Size = UDim2.new(1, -(math.ceil(grade.AbsoluteSize.X) + 4), 1, 0)
		end
		grade:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitName)
		fitName()
		local head = Ui.new("Frame", { Name = "Head", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, thumb), LayoutOrder = 1, ZIndex = 10, Parent = content })
		local inset = 0
		if served then
			inset = thumb + 8
			-- The served pizza redraws its layers whenever its size changes (the card's entry pop
			-- changes it every frame), so it sits in its own group and the card's fade covers it
			-- as one. A few px of margin so nothing at the pizza's edge is clipped.
			local margin = 4
			local group = Ui.new("CanvasGroup", {
				Name = "ThumbnailGroup",
				BackgroundTransparency = 1,
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, margin, 0, -margin),
				Size = UDim2.fromOffset(thumb + margin * 2, thumb + margin * 2),
				ZIndex = 10,
				Parent = head,
			})
			local pic = Widgets.pizza()
			pic.frame.Name = "Thumbnail"
			pic.frame.Position = UDim2.fromOffset(margin, margin)
			pic.frame.Size = UDim2.fromOffset(thumb, thumb)
			pic.frame.ZIndex = 10
			pic.frame.Parent = group
			local seconds = served.bakeSeconds or 0
			pic:set(served, Widgets.doneness(seconds), ctx.ovenStatus(customer.order.bake, seconds).burnt)
		end
		local parts = Ui.new("Frame", {
			Name = "Parts",
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -inset, 1, 0),
			ZIndex = 10,
			Parent = head,
		}, {
			Ui.new("UIListLayout", { VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }),
		})
		-- Four parts (the earlier average join, with Wait) share the thumbnail's height.
		local rowH = math.min(partSize + 4, math.floor(thumb / #model.parts))
		for i, part in model.parts do
			Ui.text({
				Name = part.name,
				Text = string.format("%s %d", part.name, part.score),
				FontFace = Theme.Font.bodySemi,
				TextSize = math.min(partSize, rowH),
				TextWrapped = false,
				Size = UDim2.new(1, 0, 0, rowH),
				LayoutOrder = i,
				ZIndex = 10,
				Parent = parts,
			})
		end
		-- Pay: what the order earned, apart from the grade (Astra r14 QA 6).
		-- A narrow (phone) card puts coins and Service on two lines.
		local payText = if compact then table.concat(model.payLines, "\n") else model.pay
		local payLines = if compact then #model.payLines else 1
		local pay = Ui.new("Frame", { Name = "Pay", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, payLines * (partSize + 4) + 4), LayoutOrder = 2, ZIndex = 10, Parent = content })
		Ui.new("Frame", { Name = "Rule", BackgroundColor3 = C.mutedInk, BackgroundTransparency = 0.6, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 1), ZIndex = 10, Parent = pay })
		-- Anchored on its centre so its landing pop grows from the middle of the icon.
		local coinSize = partSize + 2
		coin = Ui.new("ImageLabel", {
			Name = "Coin",
			BackgroundTransparency = 1,
			ScaleType = Enum.ScaleType.Fit,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(coinSize / 2, 5 + coinSize / 2),
			Size = UDim2.fromOffset(coinSize, coinSize),
			ZIndex = 10,
			Parent = pay,
		})
		Art.apply(coin, "icon_coin")
		Ui.text({
			Name = "Text",
			Text = payText,
			FontFace = Theme.Font.bodySemi,
			TextSize = partSize,
			TextWrapped = false,
			TextYAlignment = Enum.TextYAlignment.Top,
			Position = UDim2.fromOffset(partSize + 8, 4),
			Size = UDim2.new(1, -(partSize + 8), 0, payLines * (partSize + 4)),
			ZIndex = 10,
			Parent = pay,
		})
		if model.bonus then
			-- A bonus in the grade (saving sauce): its own line above the notes, in the success
			-- green. Proposal; the card's look is being redesigned separately.
			Ui.text({
				Name = "Bonus",
				Text = model.bonus,
				FontFace = Theme.Font.bodySemi,
				TextSize = noteSize,
				TextColor3 = Theme.Colour.success,
				Size = UDim2.new(1, 0, 0, noteSize + 2),
				LayoutOrder = 3,
				ZIndex = 10,
				Parent = content,
			})
		end
		Ui.text({
			Name = "Notes",
			Text = if #model.notes > 0 then table.concat(model.notes, "\n") else "Perfect!",
			FontFace = Theme.Font.body,
			TextSize = noteSize,
			TextYAlignment = Enum.TextYAlignment.Top,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 4,
			ZIndex = 10,
			Parent = content,
		})
		-- The card grows with its content (a long note wraps to more lines), so no line is cut off.
		local function fit()
			toast.Size = UDim2.fromOffset(width, math.ceil(content.AbsoluteSize.Y) + padY * 2 + (if compact then 4 else 6))
		end
		content:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
		fit()
	end
	ctx.resultCard = toast
	ctx.resultMode = if reopen then "reopened" else "played"
	local T = Motion.T
	local reduced = Motion.reduced()
	local fader = if receipt then nil else Motion.fader(toast)
	-- Lawson 2026-12-02: "The customer should have a reaction on their face, with the dialogue
	-- that pops up over their head with their reaction". A fresh serve: the customer reacts in
	-- the room first; the receipt follows shortly, or once the line has been read where the
	-- receipt would cover it (ServeReaction's lead). A reopened receipt replays nothing, and
	-- nor does a serve whose player is elsewhere: the customer leaves after a moment
	-- (OrderCrowd's servedWait) and the receipt plays at once.
	local lead = 0
	if not reopen and ctx.station == "Order" then
		local order = ui.stations.Order
		if order.react then
			local rect: Rect
			if GradeCard.available() then
				-- The grade card will land in the middle of the room: the guest's words keep
				-- clear of its badge, or are read first where they cannot (ServeReaction's own
				-- wait). Before, the bubble avoided the old receipt's place on the right and the
				-- badge covered it (the handoff review of 23 Dec 2026).
				local rootAt, rootSize = ui.root.AbsolutePosition, ui.root.AbsoluteSize
				local railX = ui.toastHolder.AbsolutePosition.X - rootAt.X
				local x0, y0, x1, y1 = GradePlan.badgeBox(Vector2.new(math.max(railX, rootSize.X * 0.5) / 2, ui.navTop * 0.42), rootSize.Y)
				rect = Rect.new(rootAt.X + x0, rootAt.Y + y0, rootAt.X + x1, rootAt.Y + y1)
			elseif receipt and receiptSize then
				local right = ui.root.AbsolutePosition.X + ui.root.AbsoluteSize.X - 17
				local top = ui.toastHolder.AbsolutePosition.Y
				rect = Rect.new(right - receiptSize.X, top, right, top + receiptSize.Y)
			else
				rect = Rect.new(toast.AbsolutePosition, toast.AbsolutePosition + toast.AbsoluteSize)
			end
			local reaction = ServeReaction.pick(customer.result, model, customer.cast, customer.id)
			lead = order.react(customer, reaction, rect, reduced)
			-- What they left in the jar goes in first; the grade comes down after it.
			if model.tip then
				lead = math.max(lead, order.tip(customer.id, model.tip, reduced))
			end
		end
	end
	-- Until its entry the card is not there to tap, cover the tickets or be filed.
	local entered = lead <= 0
	-- The card takes the ticket area once it has faded in (so the rail never shows bare
	-- behind a half-faded card) and gives it back as its exit starts, so the ticket shows
	-- through the leaving card instead of popping in after it.
	local function cover(on: boolean)
		if on then
			ctx.resultCover = toast
		elseif ctx.resultCover == toast then
			ctx.resultCover = nil
		end
		ctx.refresh()
	end
	if wasCovered or reopen or (reduced and lead <= 0) then
		cover(true)
	else
		Motion.after(Motion.keyOf(toast, "cover"), lead + (if reduced then 0 else T.cardEnter * 0.6), function()
			if toast.Parent then
				cover(true)
			end
		end)
	end
	if not entered then
		Motion.after(Motion.keyOf(toast, "entered"), lead, function()
			entered = true
		end)
	end
	-- Played after a serve, it files itself once it has held (ServeSequence: proposals); a
	-- reopened one stays until the player closes it. A tap on it, a station switch or the next
	-- serve closes either.
	local tl = ServeSequence.timeline(#ServeSequence.rows(model), model.coins, reduced, lead)
	local leaving = false
	local function leave()
		if leaving or not toast.Parent then
			return
		end
		leaving = true
		if ctx.resultCard == toast then
			ctx.resultCard = nil
			ctx.resultMode = nil
		end
		cover(false)
		if not entered then
			-- Closed before it came in (a station switch during the reaction): it just goes.
			toast:Destroy()
			return
		end
		if receipt then
			receipt:leave()
			return
		end
		if Motion.reduced() then
			toast:Destroy()
			return
		end
		(fader :: Motion.Fader):out(T.cardExit, function()
			if toast.Parent then
				toast:Destroy()
			end
		end)
	end
	if receipt then
		if reopen then
			-- Still, at its final values; it fades in while it settles up a few px.
			receipt:settle()
			local f = Motion.fader(toast)
			f:hide()
			f:show(ServeSequence.T.reducedFade + 0.04)
			if not Motion.reduced() then
				Motion.settle(toast, 6, ServeSequence.T.reducedFade + 0.04)
			end
		elseif ctx.station == "Order" and GradeCard.available() then
			-- Lawson, 22 Dec 2026: the grade gets the level-up's burst, impact and lettering.
			-- It plays in the middle of the room once the guest has reacted; the receipt is
			-- filed at once and waits behind "View receipt". A new serve replaces it.
			toast.Visible = false
			leave()
			ctx.dropGrade()
			local pending = { destroy = function() end }
			local paid: number = model.coins or 0
			ctx.gradeCard = pending
			ctx.coinsOwed = paid
			refreshHud(ctx.snapshot)
			Motion.after(Motion.keyOf(ui.root, "grade"), lead, function()
				if ctx.gradeCard ~= pending then
					return
				end
				local rootAt, rootSize = ui.root.AbsolutePosition, ui.root.AbsoluteSize
				local railX = ui.toastHolder.AbsolutePosition.X - rootAt.X
				local pill = ui.coins.Parent :: GuiObject
				local shown: any
				shown = GradeCard.show(ui.root, rootSize, compact, model, {
					from = ui.stations.Order.headPoint(customer.id),
					centre = Vector2.new(math.max(railX, rootSize.X * 0.5) / 2, ui.navTop * 0.42),
					floor = ui.navTop,
					wallet = pill,
					receipt = ui.viewReceipt.frame,
					landed = function(n: number, of: number)
						ctx.coinsOwed = paid - GradePlan.counted(0, paid, n, of)
						refreshHud(ctx.snapshot)
						if not Motion.reduced() then
							Motion.pop(Motion.scale(pill), 1, 1.16, 0.16)
						end
					end,
					gone = function()
						if ctx.gradeCard == shown then
							ctx.gradeCard = nil
							ctx.coinsOwed = 0
							ctx.refresh()
						end
					end,
				})
				ctx.gradeCard = shown
			end)
		else
			receipt:play(tl)
		end
	else
		-- The plain card: settles in with one small overshoot, then the coin lands.
		local f = fader :: Motion.Fader
		local function enter()
			if reduced then
				f:rest()
				return
			end
			local cardScale = Motion.scale(toast)
			Motion.pop(cardScale, T.cardFrom, T.cardPeak, T.cardEnter)
			Motion.settle(toast, T.cardRise, T.cardEnter)
			f:hide()
			f:show(T.cardEnter * 0.6)
			local coinScale = Motion.scale(coin)
			coinScale.Scale = T.payFrom
			Motion.after(Motion.keyOf(coin, "land"), T.payDelay, function()
				if toast.Parent then
					Motion.pop(coinScale, T.payFrom, T.payPeak, T.payPop)
					Motion.hook("clink", 1, 1)
				end
			end)
		end
		if lead > 0 then
			f:hide()
			Motion.after(Motion.keyOf(toast, "lead"), lead, function()
				if toast.Parent then
					enter()
				end
			end)
		else
			enter()
		end
	end
	if not reopen then
		Motion.after(Motion.keyOf(toast, "file"), tl.exit, leave)
	end
	local dismiss = Ui.new("TextButton", {
		Name = "Dismiss",
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 20,
		Parent = toast,
	})
	dismiss.Activated:Connect(leave)
	if not entered then
		dismiss.Visible = false
		Motion.after(Motion.keyOf(dismiss, "entered"), lead, function()
			dismiss.Visible = true
		end)
	end
	ctx.closeResult = leave
end

-- Studio-only developer overlay for save diagnostics (QA-012): outside the HUD layout, so the
-- player HUD looks exactly as it does in a published session.
local diagnostic: TextLabel? = nil
local lastDiagnostic: string? = nil
local function showDiagnostic(message: string?)
	if message ~= lastDiagnostic then
		lastDiagnostic = message
		if message then
			warn("[Save] " .. message)
		end
	end
	if not RunService:IsStudio() then
		return
	end
	if not diagnostic then
		local gui = Instance.new("ScreenGui")
		gui.Name = "RestaurantariaDevDiagnostics"
		gui.DisplayOrder = 100
		gui.ResetOnSpawn = false
		gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
		local label = Instance.new("TextLabel")
		label.Name = "Save"
		label.AnchorPoint = Vector2.new(0, 1)
		label.Position = UDim2.new(0, 8, 1, -8)
		label.AutomaticSize = Enum.AutomaticSize.XY
		label.BackgroundColor3 = Color3.new(0, 0, 0)
		label.BackgroundTransparency = 0.4
		label.TextColor3 = Color3.new(1, 1, 1)
		label.TextSize = 12
		label.Font = Enum.Font.Code
		label.Parent = gui
		diagnostic = label
	end
	local label = diagnostic :: TextLabel
	label.Visible = message ~= nil
	label.Text = if message then " DEV (Studio only): " .. message .. " " else ""
end

function ctx.refresh()
	local snap = ctx.snapshot
	if not ui or not snap then
		return
	end
	refreshRail(snap)
	refreshHud(snap)
	refreshBadges(snap)
	for _, s in ui.stations do
		s.refresh(snap)
	end
	local profile = snap.profile
	-- Players only hear about a real load failure, in plain words. "unavailable" means the
	-- place has no data store (unpublished, or Studio without API access): a developer
	-- condition, shown in the Studio-only diagnostics overlay instead of the HUD.
	ui.banner.Visible = profile ~= nil and profile.status == "failed"
	if ui.banner.Visible then
		ui.bannerText.Text = if ctx.compact then "Can't save" else "Progress can't save right now"
	end
	showDiagnostic(if profile and profile.status ~= "ok" then profile.message else nil)
	refreshViewReceipt(snap)
	refreshSummary(snap)
	refreshLevelUp(snap)
	refreshPaper(snap)
	-- The shop follows the save: wallet, owned and what can be bought. It goes with the
	-- summary it was opened from (a rebuilt layout or the next shift).
	if ctx.shop then
		if ctx.shop.root.Parent ~= ui.summary or not snap.finished then
			ctx.shop:close()
			ctx.shop = nil
		else
			ctx.shop:refresh(snap)
		end
	end
	ctx.underShop()
end

Remote.onSnapshot = function(snap: any)
	if ctx.snapshot and snap.version <= ctx.snapshot.version then
		return
	end
	local newShift = ctx.snapshot == nil or ctx.snapshot.shiftId ~= snap.shiftId
	ctx.snapshot = snap
	-- An upgrade bought since the last finished shift is still new to the room after a reopen
	-- (the save says so: progress.fresh), unless its welcome was met in this visit.
	local newly = snap.progress and snap.progress.fresh
	if type(newly) == "table" then
		for id in newly do
			if not ctx.met[id] then
				ctx.fresh[id] = true
			elseif os.clock() - (ctx.meetAt[id] or 0) > 8 then
				-- Met here, but the save has not heard (a refused or lost write): told again.
				ctx.meet(id)
			end
		end
	end
	if newShift then
		ctx.optimistic = {}
		ctx.pending = {}
		ctx.selectedTicket = nil
		ctx.lastServed = nil
		ctx.resultMode = nil
		if ui then
			buildLayout()
			return
		end
	end
	ctx.refresh()
end

-- Skip the summary's reward motion from a keyboard or gamepad (Astra r18 M18-03): Space or the
-- gamepad's X while it plays. Never the action: Enter and the gamepad's A stay with whatever
-- control is selected, and a skip only completes the motion.
local SKIP_KEYS = { [Enum.KeyCode.Space] = true, [Enum.KeyCode.ButtonX] = true }
UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
	if processed or not SKIP_KEYS[input.KeyCode] then
		return
	end
	if ui and ui.summary.Visible and ctx.summaryShow and SummaryCard.playing(ctx.summaryShow) then
		SummaryCard.finish(ctx.summaryShow)
	end
end)

Remote.onRejected = function(action: string, reason: string)
	-- Rejections are expected for races (e.g. a double tap); log for testing.
	print(string.format("[Restaurantaria] %s rejected: %s", action, reason))
end

RunService.RenderStepped:Connect(function()
	local snap = ctx.snapshot
	if not ui or not snap then
		return
	end
	local now = workspace:GetServerTimeNow()
	local shown = ui.ticket.customer
	if shown then
		local f = Scoring.patienceFraction(shown.arrivedAt, now, shown.patience)
		ui.ticket:setPatience(f, Scoring.patienceBand(f))
	end
	for _, tab in ui.railTabs do
		local f = Scoring.patienceFraction(tab.customer.arrivedAt, now, tab.customer.patience)
		tab:setPatience(f, Scoring.patienceBand(f))
	end
	local alert = false
	local bakeTone = "teal" -- the most urgent occupied oven decides: burnt, then ready or overdone
	for i, slot in ui.ovenRings do
		local pizzaId = snap.ovens[i]
		local pizza = nil
		if pizzaId then
			for _, p in snap.pizzas do
				if p.id == pizzaId then
					pizza = p
				end
			end
		end
		-- The pill reads the oven's standing from the function Bake reads (HudPlan.ovenSlot,
		-- version 49 review OVEN-01: the pill said Broken after a paid repair, then Empty while
		-- Bake said Fixed). A pizza that went in before the switch was pressed means it is on.
		local baking = nil
		if pizza then
			local customer = ctx.customer(snap, pizza.ticketId)
			baking = ctx.ovenStatus(customer.order.bake, now - pizza.bakeStart)
			alert = alert or baking.burnt == true
			if baking.burnt then
				bakeTone = "red"
			elseif baking.ready and bakeTone ~= "red" then
				bakeTone = "gold"
			end
		end
		if slot:setOven(snap, i, ctx.freshOven, Config.Oven.startWorking, baking).consumesFresh then
			ctx.freshOven = false
		end
		-- The warning before burning: a double tick each second of the oven's last seconds,
		-- stepping up, wherever the player is, with the pill, the Bake count and the oven's
		-- own plate giving a start each time. The ticks play under reduced motion too.
		ctx.ovenWarn = ctx.ovenWarn or {}
		ctx.ovenWarnKey = ctx.ovenWarnKey or {}
		ctx.ovenWarnKey[i] = ctx.ovenWarnKey[i] or {}
		local burnIn = baking and baking.burnIn
		if burnIn ~= ctx.ovenWarn[i] then
			ctx.ovenWarn[i] = burnIn
			if burnIn and not snap.finished then
				local pitch = 1 + math.max(0, 4 - burnIn) * 0.12
				Motion.hook("cue", "tick", pitch, 1)
				Motion.after(ctx.ovenWarnKey[i], 0.09, function()
					Motion.hook("cue", "tick", pitch, 1)
				end)
				if not Motion.reduced() then
					Motion.pop(Motion.scale(slot.frame), 1, 1.12, 0.22)
					Motion.pop(Motion.scale(ui.tabs.Bake.badge), 1, 1.25, 0.22)
				end
				local station = ui.stations.Bake
				if station and station.called then
					station.called(i, "warn")
				end
			end
		end
		-- An oven that reaches Ready, Overdone or Burnt calls out wherever the player is
		-- (HudPlan.ovenCall, once per state): its pill pops and it rings, a bell for Ready, a
		-- low note past it, a knock when burnt; the Bake station answers with its own plate.
		ctx.ovenSaid = ctx.ovenSaid or {}
		local said, call = HudPlan.ovenCall(ctx.ovenSaid[i], pizza and pizza.id, baking and baking.state)
		ctx.ovenSaid[i] = said
		if call and not snap.finished then
			local cue = OVEN_CUE[call]
			if cue then
				Motion.hook("cue", cue[1], cue[2], cue[3])
			end
			if not Motion.reduced() then
				Motion.pop(Motion.scale(slot.frame), 1, if call == "ready" then 1.16 else 1.1, 0.3)
			end
			local bake = ui.stations.Bake
			if bake and bake.called then
				bake.called(i, call)
			end
			-- The Bake tab answers too: its count hops, and the tab itself when the player is
			-- somewhere else and a pizza is ready.
			if not Motion.reduced() then
				Motion.pop(Motion.scale(ui.tabs.Bake.badge), 1, 1.3, 0.3)
			end
			if call == "ready" then
				ctx.nudge("Bake")
			end
		end
	end
	-- Bake's count is teal while pizzas bake, gold once one is ready or overdone, red only when
	-- one is burnt (the most urgent oven decides).
	ui.bakeAlert = alert
	toneBadge(ui.tabs.Bake.badge, bakeTone)
	local current = ui.stations[ctx.station]
	if current then
		current.tick(now)
	end
	-- The pointer runs on the first shift only, until each station's action has been done.
	-- (Studio captures can hide it with the HideTutorial attribute on the screen gui.)
	local firstShift = ((snap.profile or {}).shiftsCompleted or 0) == 0 and not gui:GetAttribute("HideTutorial")
	local hint = nil
	-- Not under a card that is waiting for its own button (Pete's letter): one instruction at a time.
	if firstShift and not snap.finished and current and current.hint and not ctx.learned[ctx.station] and not ctx.paper and not ctx.pointerWaits then
		hint = current.hint(snap, now)
	end
	ui.tutorial.show(hint, now)
	-- The first shift is paid: the glove points at Shop, then at the first upgrade's Buy
	-- (ShopLines.firstBuy). It never blocks anything: Next Day and Back work as always.
	local guide: Tutorial.Hint? = nil
	local first = if ui.summary.Visible and not ctx.paper and not ctx.levelCard and not ctx.restoring and not gui:GetAttribute("HideTutorial") then ShopLines.firstBuy(snap) else nil
	if first then
		local show = ctx.summaryShow
		if ctx.shop and ctx.shop.root.Parent then
			local target = if ctx.shop.root:GetAttribute("Closing") == true then nil else ctx.shop.buyButton(first)
			guide = if target then { target = target, text = "" } else nil
		elseif show and show.view.shop and not SummaryCard.playing(show) and SummaryLines.settled(snap) then
			guide = { target = show.view.shop.frame, text = "", from = "left", clear = { show.view.button.frame } }
		end
	end
	ui.shopGuide.show(guide, now)
	-- The strip carries the tutorial line while there is one, otherwise the station's status
	-- reason (why its action is unavailable and what to do next).
	local status = if current and current.status and not snap.finished then current.status(snap, now) else nil
	local line = if hint and hint.text ~= "" then hint else status
	-- Not under the grade card either: its chips and advice lie over the strip while it plays.
	if ctx.railEmpty or (ctx.gradeCard and ctx.gradeCard.holder) then
		line = nil
	end
	-- The picture before the line: the step's own where the station names one (Make), else the
	-- station's tab picture.
	local picture: string? = nil
	if line and current then
		picture = line.icon or (if current.picture then current.picture(snap) else nil) or NavPlan.tabPicture(ctx.station, false)
	end
	ui.hintStrip:set(line and line.text, line and line.legend, picture)
	-- Anything shown again (the strip, the summary, a station) gets back art freed while hidden.
	Art.restore(Players.LocalPlayer.PlayerGui)
	ui.stations.Order.tick(now)
	-- The level-up card waits for the summary's reward motion to end.
	if snap.finished then
		refreshLevelUp(snap)
	end
end)

gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
	checkLandscape()
	if ui then
		buildLayout()
	end
end)
GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(function()
	if ui then
		buildLayout()
	end
end)
-- Turning a phone over moves the notch to the other end and can leave every size as it was: the
-- layout is built again only when the screen's edges really moved.
for _, property in { "AbsolutePosition", "AbsoluteSize" } do
	fullScreen:GetPropertyChangedSignal(property):Connect(function()
		if ui and not ScreenArea.same(ScreenArea.current, ScreenArea.read()) then
			buildLayout()
		end
	end)
end

-- The serve payoff's sound slots (silent until a sound is chosen in Studio).
Sounds.install()
LevelUpCard.preload()

-- The interface's own pictures (plates, icons, medallions, trays, toppings) are fetched at once, in
-- the background: over a phone's connection a ticket or a hint showed its words before its plate.
do
	local names = {}
	for name, id in Assets :: any do
		if type(id) == "string" and (string.find(name, "^ui_") or string.find(name, "^icon_") or string.find(name, "^tray_") or string.find(name, "^topping_")) then
			table.insert(names, name)
		end
	end
	Art.preload(names)
end

Widgets.loadFonts(2)
checkLandscape()
buildLayout()
