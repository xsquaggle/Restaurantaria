--!strict
-- Topping view, the last step of the Make station (Stations/Make.luau), composed like the
-- approved reference: the pizza on its board is the
-- centre of the counter and the five ingredient trays sit in a row beneath it. Drag a piece
-- from a tray onto the pizza, or tap a tray and then tap the pizza where it should go.
-- The ticket and "Send to oven" live in the rail (Main.client.luau).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage.Shared
local Art = require(Shared.Art)
local Assets = require(Shared.Assets)
local Config = require(Shared.Config)
local MakeCheese = require(Shared.MakeCheese)
local MakeDough = require(Shared.MakeDough)
local MakeSauce = require(Shared.MakeSauce)
local PrepGeometry = require(Shared.PrepGeometry)
local Recipes = require(Shared.Recipes)
local Scoring = require(Shared.Scoring)
local Parent = script.Parent.Parent
local MakeLayers = require(Parent.MakeLayers)
local PizzaArt = require(Parent.PizzaArt)
local Theme = require(Parent.Theme)
local Ui = require(Parent.Ui)
local Widgets = require(Parent.Widgets)

local C = Theme.Colour
local Topping = {}

-- Full-screen art behind the station (Assets.Meta.backgrounds).
Topping.background = "bg_topping_clean_v2"

local PRESS = TweenInfo.new(Theme.Motion.press, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local RELEASE = TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local RETURN = TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
local SEND = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
local ARRIVE = TweenInfo.new(0.26, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local DRAG_START = 6 -- pixels of travel before a press on a tray becomes a drag

local function isPress(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

function Topping.new(ctx: any, container: Frame)
	local frame = Ui.new("Frame", { Name = "Topping", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = container })
	local area = ctx.stationSize :: Vector2
	local W, H = area.X, area.Y
	local margin = math.clamp(math.round(H * 0.03), 6, 24)

	-- Two ways to fit the counter; the one that gives the bigger pizza wins. Wide screens get
	-- the reference composition (trays in a row under the pizza); short phone screens stack
	-- the trays two across beside it, which leaves the pizza much more room.
	local trayAspect = Art.aspect("tray_pepperoni", Assets.Meta.trayAspect)
	local gap = math.max(4, math.round(W * 0.01))
	local count = #Recipes.IngredientOrder

	local trayW = (W - margin * 2 - gap * (count - 1)) / count
	local trayH = trayW / trayAspect
	if trayH > H * 0.3 then
		trayH = H * 0.3
		trayW = trayH * trayAspect
	end
	local boardTop = margin * 0.6
	-- The row tucks slightly over the board's lower edge.
	local boardD = math.min(H - margin - trayH * 0.84 - boardTop, W * 0.62)

	local cols, rows = 2, math.ceil((count + 1) / 2) -- one spare cell holds Undo
	local sideTrayH = (H - margin * 2 - gap * (rows - 1)) / rows
	local sideTrayW = sideTrayH * trayAspect
	local gridW = sideTrayW * cols + gap * (cols - 1)
	local sideBoardD = math.min(H - margin * 2, W - gridW - margin * 3)
	local side = sideBoardD > boardD * 1.08

	local cx: number, cy: number
	local homes: { UDim2 } = {}
	if side then
		trayW, trayH, boardD = sideTrayW, sideTrayH, sideBoardD
		local left = margin * 2 + gridW
		cx = left + (W - margin - left) / 2
		cy = H / 2
		for i = 1, count + 1 do
			local col, row = (i - 1) % cols, (i - 1) // cols
			homes[i] = UDim2.fromOffset(margin + col * (trayW + gap) + trayW / 2, margin + row * (trayH + gap) + trayH / 2)
		end
	else
		cx = math.clamp(W * 0.54, boardD / 2 + margin, W - boardD / 2 - margin)
		cy = boardTop + boardD / 2
		local rowW = trayW * count + gap * (count - 1)
		local rowX = (W - rowW) / 2
		for i = 1, count do
			homes[i] = UDim2.fromOffset(rowX + (i - 1) * (trayW + gap) + trayW / 2, H - margin - trayH / 2)
		end
	end
	local pizzaD = boardD / Assets.Meta.boardOverPizza

	local board = Ui.new("ImageLabel", {
		Name = "Board",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(cx, cy),
		Size = UDim2.fromOffset(boardD, boardD),
		Parent = frame,
	})
	Art.apply(board, "board_round")
	local view = PizzaArt.new()
	view.frame.AnchorPoint = Vector2.new(0.5, 0.5)
	view.frame.Position = UDim2.fromOffset(cx, cy)
	view.frame.Size = UDim2.fromOffset(pizzaD, pizzaD)
	view.frame.ZIndex = 2
	view.frame.Parent = frame
	-- The player's own rolled dough, sauce and cheese under the toppings, in place of the
	-- generated pre-sauced base. Toppings still sit at pizza-local positions (round), so on an
	-- oval dough they can land past its edge: the oval is not carried into toppings yet.
	view.base.Visible = false
	local food = MakeLayers.new(view.frame, 1)
	local foodKey = ""
	local empty = Ui.text({
		Text = "Take an order to start a pizza",
		FontFace = Theme.Font.display,
		TextSize = if ctx.compact then 15 else 24,
		TextXAlignment = Enum.TextXAlignment.Center,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(cx, cy),
		Size = UDim2.fromOffset(boardD * 0.7, boardD * 0.3),
		ZIndex = 3,
		Parent = frame,
	})
	Ui.new("UIStroke", { Color = C.paper, Thickness = 2, Parent = empty })

	-- Loose pieces (held or previewed) float above everything on the station.
	local overlay = Ui.new("Frame", { Name = "Hand", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 20, Parent = frame })

	local chosen = Recipes.IngredientOrder[1]
	local trays: { [string]: { button: ImageButton, scale: UIScale, home: UDim2, rim: Frame, left: ImageLabel } } = {}
	for i, id in Recipes.IngredientOrder do
		local home = homes[i]
		local button = Ui.new("ImageButton", {
			Name = "Tray_" .. id,
			BackgroundTransparency = 1,
			AutoButtonColor = false,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = home,
			Size = UDim2.fromOffset(trayW, trayH),
			ZIndex = 4,
			Parent = frame,
		})
		local info = Recipes.Ingredients[id]
		Art.apply(button, info.tray or "tray_" .. info.art)
		-- The chosen tray's gold rim (Astra response 27: "a gold selection rim"), an interface mark
		-- like the step strip's gold ring, just inside the drawn tray's edge.
		local rim = Ui.new("Frame", {
			Name = "Rim",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(1, -4, 1, -4),
			ZIndex = 5,
			Visible = false,
			Parent = button,
		}, {
			Ui.corner(math.floor(trayH * 0.12)),
			Ui.new("UIStroke", { Color = Color3.fromHex("#F2B84B"), Thickness = if ctx.compact then 3 else 4 }),
		})
		-- Portion cups (the coin shop): how many of this the ticket still needs, on the tray. The
		-- count badge the tabs use, and the check once there are enough.
		local badgeSize = if ctx.compact then 24 else math.clamp(math.round(trayH * 0.24), 28, 44)
		local left = Ui.new("ImageLabel", {
			Name = "Left",
			BackgroundTransparency = 1,
			ScaleType = Enum.ScaleType.Fit,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0, badgeSize * 0.6, 1, -badgeSize * 0.6),
			Size = UDim2.fromOffset(badgeSize, badgeSize),
			Visible = false,
			ZIndex = 7,
			Parent = button,
		})
		Ui.text({
			Name = "Count",
			Text = "",
			FontFace = Theme.Font.display,
			TextColor3 = C.white,
			TextSize = math.max(16, math.floor(badgeSize * 0.6)),
			TextXAlignment = Enum.TextXAlignment.Center,
			TextWrapped = false,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 8,
			Parent = left,
		})
		Art.apply(Ui.new("ImageLabel", {
			Name = "Check",
			BackgroundTransparency = 1,
			ScaleType = Enum.ScaleType.Fit,
			ImageColor3 = C.white,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.66, 0.66),
			Visible = false,
			ZIndex = 8,
			Parent = left,
		}), "icon_save_check_mark")
		trays[id] = { button = button, scale = Ui.new("UIScale", { Scale = 1, Parent = button }), home = home, rim = rim, left = left }
	end
	-- Trays shown: only the ingredients this shift's recipes use (none on a cheese-only start).
	-- The others keep their place in the row, hidden, until a recipe that needs them unlocks.
	local stocked: { [string]: boolean } = {}
	for _, id in Recipes.IngredientOrder do
		stocked[id] = true
	end

	local current: any = nil

	-- The look the next piece of an ingredient will land with on the current pizza.
	local function nextLook(ingredient: string): (string, number)
		return PizzaArt.nextLook(if current then ctx.withOptimistic(current) else nil, ingredient)
	end

	-- The chosen ingredient: its next piece floats above the tray with a lifted shadow and a
	-- slow bob, so the choice reads at a glance. Purely visual; it never takes input.
	local lift = if side then UDim2.fromOffset(trayW * 0.06, 0) else UDim2.fromOffset(0, -trayH * 0.14)
	-- It stays inside its own tray, on the side nearest the pizza: hung over the rim it lay in the
	-- next tray and read as that tray's food (Astra response 27). The gold rim below marks the tray.
	local pickRaise = if side then UDim2.fromOffset(trayW * 0.2, -trayH * 0.04) else UDim2.fromOffset(0, -trayH * 0.1)
	local function pickSize(): number
		return math.min(pizzaD * Recipes.Ingredients[chosen].size * 1.15, trayH * 0.62)
	end
	local pick = PizzaArt.loosePiece(nextLook(chosen), 0, pickSize(), true)
	pick.Name = "Pick"
	pick.ZIndex = 6
	pick.Position = trays[chosen].home + lift + pickRaise
	pick.Parent = frame
	local float = Ui.new("UIScale", { Scale = 1, Parent = pick })
	TweenService:Create(float, TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Scale = 1.06 }):Play()
	local pickArt = ""
	local function updatePick()
		local art, rotation = nextLook(chosen)
		if art ~= pickArt then
			pickArt = art
			PizzaArt.setLook(pick, art, rotation)
			local size = pickSize()
			pick.Size = UDim2.fromOffset(size, size)
		end
	end

	local function showChosen()
		for id, t in trays do
			local on = id == chosen
			-- The chosen tray sits a little larger and pulled toward the pizza.
			TweenService:Create(t.scale, RELEASE, { Scale = if on then 1.1 else 1 }):Play()
			TweenService:Create(t.button, RELEASE, { Position = if on then t.home + lift else t.home }):Play()
			t.button.ZIndex = if on then 5 else 4
			t.rim.Visible = on
		end
		updatePick()
		TweenService:Create(pick, RELEASE, { Position = trays[chosen].home + lift + pickRaise }):Play()
	end

	local undo = Widgets.button("Undo", function()
		local focus = ctx.focusPizza(ctx.snapshot, "topping")
		if focus and not ctx.pending[focus.id] then
			ctx.send("undoTopping", { pizzaId = focus.id })
		end
	end, "secondary")
	undo:setIcon("icon_undo")
	if side then
		-- The spare cell of the tray grid.
		undo.frame.AnchorPoint = Vector2.new(0.5, 0.5)
		undo.frame.Position = homes[count + 1]
		-- 54 px frame: the drawn button fills 90% of it, keeping the visible button at 48 px.
		undo.frame.Size = UDim2.fromOffset(trayW * 0.86, math.max(56, math.min(trayH * 0.6, 60)))
	else
		undo.frame.AnchorPoint = Vector2.new(1, 0)
		undo.frame.Position = UDim2.fromOffset(W - margin, margin)
		undo.frame.Size = if ctx.compact then UDim2.fromOffset(100, 56) else UDim2.fromOffset(math.clamp(W * 0.14, 120, 180), math.clamp(H * 0.08, 56, 64))
	end
	undo.frame.ZIndex = 5
	undo.frame.Parent = frame

	-- Optional peripheral props (Astra r13 art, each a separate image): placed only where they
	-- clear the board, the trays in use with their lifted pick, Undo and the station edge by a
	-- margin; any prop that cannot fit is hidden, and phones show none, so decor never shrinks
	-- the food or touch targets. Hidden trays (ingredients not unlocked yet) leave their cells
	-- to the props; placement reruns when the stocked trays change. Props sit under
	-- everything and never take input.
	local decor = Ui.new("Frame", { Name = "Decor", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 0, Parent = frame })
	type Rect = { x0: number, y0: number, x1: number, y1: number }
	-- Art, the visible body's share of the square canvas (manifest alpha bounds), and the
	-- corners to try, in order (fractions of the station).
	local PROPS = {
		-- No basil pot (Astra response 27): beside the trays it read as a second basil to pick from.
		{ art = "deco_shaker_pair", ax = 0.879, ay = 0.557, spots = { { 0, 0.5 }, { 1, 0 }, { 0, 0 }, { 1, 0.5 } } },
		{ art = "deco_gingham_cloth", ax = 0.879, ay = 0.879, spots = { { 0, 1 }, { 1, 1 }, { 0, 0.5 } } },
	}
	local function placeDecor(inUse: (string) -> boolean)
		Ui.clear(decor)
		if ctx.compact then
			return
		end
		local keep = margin * 1.5
		local blocked: { Rect } = {
			{ x0 = cx - boardD / 2, y0 = cy - boardD / 2, x1 = cx + boardD / 2, y1 = cy + boardD / 2 },
		}
		for i, id in Recipes.IngredientOrder do
			if inUse(id) then
				local h = homes[i]
				-- Chosen trays grow 10 % and lift toward the pizza, with the pick above them.
				local hx, hy = h.X.Offset, h.Y.Offset
				local w2, h2 = trayW * 0.55 + math.abs(lift.X.Offset), trayH * 0.55
				table.insert(blocked, {
					x0 = hx - w2,
					y0 = hy - h2 - math.abs(lift.Y.Offset) - math.abs(pickRaise.Y.Offset) - pizzaD * 0.12,
					x1 = hx + w2 + math.abs(pickRaise.X.Offset) + pizzaD * 0.12,
					y1 = hy + h2,
				})
			end
		end
		do
			local u = undo.frame
			local ux, uy = u.Position.X.Offset - u.AnchorPoint.X * u.Size.X.Offset, u.Position.Y.Offset - u.AnchorPoint.Y * u.Size.Y.Offset
			table.insert(blocked, { x0 = ux, y0 = uy, x1 = ux + u.Size.X.Offset, y1 = uy + u.Size.Y.Offset })
		end
		local function clear(r: Rect): boolean
			if r.x0 < margin or r.y0 < margin or r.x1 > W - margin or r.y1 > H - margin then
				return false
			end
			for _, bl in blocked do
				if r.x0 < bl.x1 + keep and r.x1 > bl.x0 - keep and r.y0 < bl.y1 + keep and r.y1 > bl.y0 - keep then
					return false
				end
			end
			return true
		end
		local biggest = math.min(H * 0.26, 220)
		local smallest = math.max(H * 0.12, 64)
		for _, prop in PROPS do
			local placed = false
			local size = biggest
			while not placed and size >= smallest do
				local bw, bh = size * prop.ax, size * prop.ay
				for _, spot in prop.spots do
					-- The body's top-left, pushed into the corner the spot names.
					local x = margin + spot[1] * (W - margin * 2 - bw)
					local y = margin + spot[2] * (H - margin * 2 - bh)
					local r = { x0 = x, y0 = y, x1 = x + bw, y1 = y + bh }
					if clear(r) then
						local img = Ui.new("ImageLabel", {
							Name = prop.art,
							BackgroundTransparency = 1,
							AnchorPoint = Vector2.new(0.5, 0.5),
							Position = UDim2.fromOffset(x + bw / 2, y + bh / 2),
							Size = UDim2.fromOffset(size, size),
							ZIndex = 0,
							Parent = decor,
						})
						Art.apply(img, prop.art)
						table.insert(blocked, r)
						placed = true
						break
					end
				end
				size *= 0.85
			end
		end
	end

	local sending: number? = nil

	-- Send to oven: the rail's action for this station.
	local function sendNow()
		if current and not ctx.pending[current.id] then
			local id = current.id
			ctx.pending[id] = true
			sending = id
			ctx.refresh()
			-- The pizza slides off toward the ovens; purely visual, nothing waits for it.
			TweenService:Create(view.frame, SEND, {
				Position = UDim2.fromOffset(cx + W * 0.3, cy - H * 0.05),
				Rotation = 12,
			}):Play()
			ctx.send("sendToOven", { pizzaId = id }, function(ok)
				ctx.pending[id] = nil
				if ok then
					ctx.nudge("Bake")
				end
				sending = nil
				ctx.refresh()
			end)
		end
	end
	local send: Widgets.Button
	send = Widgets.button("Send to oven", function()
		-- Brought here a moment ago by a step that moved on by itself: Next stood in this same
		-- place, so a press this soon was meant for it, not for the oven. The next one counts.
		if ctx.justMoved and ctx.justMoved() then
			send:forgive()
			return
		end
		sendNow()
	end)
	send:setIcon("icon_oven_white")
	send.frame.Size = UDim2.fromScale(1, 1)
	send.frame.Parent = ctx.actionHost("Topping")

	-- Where a screen position lands on the dough: dough-local (slice 1, 2026-10-27; the stored
	-- coordinate, PrepGeometry.toDough on the pizza's footprint), as the server validates it.
	local function doughPoint(position: Vector3): (number, number)
		local x, y = ctx.toLocal(view.frame, position)
		local q = PrepGeometry.toDough(Scoring.footprint(if current then current.make else nil), { x = x, y = y })
		return q.x, q.y
	end

	local function place(x: number, y: number)
		if not current or ctx.pending[current.id] or not stocked[chosen] then
			return
		end
		if x * x + y * y > Config.Topping.placeRadius ^ 2 then
			return
		end
		local piece = { ingredient = chosen, x = x, y = y, pending = true }
		local pizzaId = current.id
		ctx.addOptimistic(pizzaId, piece)
		ctx.send("placeTopping", { pizzaId = pizzaId, ingredient = chosen, x = x, y = y }, function()
			ctx.removeOptimistic(pizzaId, piece)
		end)
	end

	local function overlayPoint(position: Vector3): UDim2
		local p = Vector2.new(position.X, position.Y) - frame.AbsolutePosition
		return UDim2.fromOffset(p.X, p.Y)
	end

	local function pieceSize(ingredient: string): number
		return Recipes.Ingredients[ingredient].size * view.frame.AbsoluteSize.X
	end

	-- Tap the pizza: place the chosen ingredient where the finger lands.
	local dragging: any = nil
	view.frame.InputBegan:Connect(function(input: InputObject)
		if isPress(input) and not dragging then
			place(doughPoint(input.Position))
		end
	end)

	-- Press a tray: choose it. Keep moving and the press becomes a drag that carries a piece.
	for id, t in trays do
		t.button.InputBegan:Connect(function(input: InputObject)
			if not isPress(input) or dragging then
				return
			end
			chosen = id
			TweenService:Create(t.scale, PRESS, { Scale = 0.95 }):Play()
			task.delay(Theme.Motion.press, showChosen)
			dragging = { input = input, ingredient = id, start = input.Position, held = nil }
		end)
	end

	local hover: Frame? = nil
	local function clearHover()
		if hover then
			hover:Destroy()
			hover = nil
		end
	end

	ctx.connect(UserInputService.InputChanged, function(input: InputObject)
		local isMouse = input.UserInputType == Enum.UserInputType.MouseMovement
		if dragging and (input == dragging.input or (isMouse and dragging.input.UserInputType == Enum.UserInputType.MouseButton1)) then
			local travel = (Vector2.new(input.Position.X, input.Position.Y) - Vector2.new(dragging.start.X, dragging.start.Y)).Magnitude
			if not dragging.held and travel >= DRAG_START then
				clearHover()
				local art, rotation = nextLook(dragging.ingredient)
				local held = PizzaArt.loosePiece(art, rotation, pieceSize(dragging.ingredient), true)
				-- Picked up: a touch bigger than it will sit, so it reads as lifted.
				Ui.new("UIScale", { Scale = 1.2, Parent = held })
				held.Parent = overlay
				dragging.held = held
			end
			if dragging.held then
				dragging.held.Position = overlayPoint(input.Position)
			end
		elseif isMouse and not dragging and current and not ctx.pending[current.id] and stocked[chosen] then
			-- Mouse only: a faint preview of the next piece under the pointer.
			local x, y = doughPoint(input.Position)
			if x * x + y * y <= Config.Topping.placeRadius ^ 2 then
				local art, rotation = nextLook(chosen)
				if not hover or hover:GetAttribute("Art") ~= art then
					clearHover()
					hover = PizzaArt.loosePiece(art, rotation, pieceSize(chosen), false)
					local h = hover :: Frame
					h:SetAttribute("Art", art)
					PizzaArt.fade(h, nil, 0.55)
					h.Parent = overlay
				end
				(hover :: Frame).Position = overlayPoint(input.Position)
			else
				clearHover()
			end
		end
	end)

	ctx.connect(UserInputService.InputEnded, function(input: InputObject)
		if not dragging or not isPress(input) then
			return
		end
		if input ~= dragging.input and input.UserInputType ~= dragging.input.UserInputType then
			return
		end
		local d = dragging
		dragging = nil
		local held: Frame? = d.held
		if not held then
			return
		end
		local x, y = doughPoint(input.Position)
		if current and not ctx.pending[current.id] and x * x + y * y <= Config.Topping.placeRadius ^ 2 then
			held:Destroy()
			chosen = d.ingredient
			place(x, y)
		else
			-- Dropped off the pizza: the piece goes back to its tray.
			local tray = trays[d.ingredient].button
			local home = tray.AbsolutePosition + tray.AbsoluteSize / 2 - frame.AbsolutePosition
			local back = TweenService:Create(held, RETURN, { Position = UDim2.fromOffset(home.X, home.Y) })
			PizzaArt.fade(held, RETURN, 1)
			back.Completed:Connect(function()
				held:Destroy()
			end)
			back:Play()
		end
	end)

	local shownId: number? = nil
	local decorPlaced = false
	-- sendNow: Make's "Send to oven" shortcut sends the pizza the moment its cheese is done.
	local station = { frame = frame, sendButton = send, sendNow = sendNow }

	function station.refresh(snap: any)
		local list = snap.ingredients or Recipes.IngredientOrder
		local restock = false
		for id, t in trays do
			local on = table.find(list, id) ~= nil
			if stocked[id] ~= on then
				stocked[id] = on
				t.button.Visible = on
				restock = true
			end
		end
		if restock and not stocked[chosen] and list[1] then
			chosen = list[1]
			showChosen()
		end
		if restock or not decorPlaced then
			decorPlaced = true
			placeDecor(function(id)
				return stocked[id] == true
			end)
		end
		pick.Visible = stocked[chosen] == true
		current = ctx.focusPizza(snap, "topping")
		-- Only a pizza whose dough is done; before that, Make shows its dough step.
		if current and current.make and current.make.step ~= "toppings" then
			current = nil
		end
		local id = if current then current.id else nil
		local leavingNow = sending ~= nil and sending == id
		if id ~= shownId and not leavingNow then
			shownId = id
			-- A new pizza slides in from the left; the one that left is reset off-screen.
			view.frame.Rotation = 0
			if current then
				view.frame.Position = UDim2.fromOffset(cx - W * 0.35, cy)
				TweenService:Create(view.frame, ARRIVE, { Position = UDim2.fromOffset(cx, cy) }):Play()
			else
				view.frame.Position = UDim2.fromOffset(cx, cy)
			end
		end
		view.frame.Visible = current ~= nil
		-- With no ticket at all the rail's note gives the instruction instead (one at a time).
		empty.Visible = current == nil and not ctx.railEmpty
		if not current then
			clearHover()
		end
		local busy = current ~= nil and ctx.pending[current.id] == true
		send:setEnabled(current ~= nil and not busy and ctx.freeOvenSlot(snap))
		send:setLabel(if busy then "Sending..." else "Send to oven")
		undo:setEnabled(current ~= nil and not busy and #current.toppings > 0)
		view:set(if current then ctx.withOptimistic(current) else nil, true)
		if current then
			local m = current.make
			local k = string.format("%d|%d|%d|%d", current.id, #m.strokes, #m.sauce.actions, MakeCheese.count(m.cheese))
			if k ~= foodKey then
				foodKey = k
				food:place(pizzaD / 2, pizzaD / 2, pizzaD, MakeDough.shape(m))
				food:dough(true)
				food:sauce((MakeSauce.replay(m.sauce)), m.sauce.actions)
				food:cheese(MakeCheese.pinches(m.cheese))
			end
		end
		updatePick()
		local cups = ((snap.progress or {}).upgrades or {}).portionCups == true
		local customer = if current and cups then ctx.customer(snap, current.ticketId) else nil
		local pieces = if customer then ctx.withOptimistic(current).toppings else {}
		-- A half is judged where the piece is drawn, as the grade does (Scoring.toppings).
		local dough = if customer then Scoring.footprint((current :: any).make) else nil
		for id, t in trays do
			local need = nil
			for _, req in (if customer then Recipes.ById[customer.order.recipe].toppings else {}) do
				if req.ingredient == id then
					-- Only pieces on the asked part of the pizza count, as in the grade.
					local left = req.count
					for _, piece in pieces do
						if piece.ingredient == id and Scoring.inRegion(req.region, PrepGeometry.toPizza(dough, piece).x) then
							left -= 1
						end
					end
					need = (need or 0) + math.max(0, left)
				end
			end
			if need then
				Art.apply(t.left, if need > 0 then "ui_badge_info" else "ui_step_node_done")
				;(t.left:FindFirstChild("Count") :: TextLabel).Text = if need > 0 then tostring(need) else ""
				;(t.left:FindFirstChild("Check") :: ImageLabel).Visible = need == 0
			end
			t.left.Visible = need ~= nil
		end
		if not sending and current and view.frame.Rotation ~= 0 then
			-- The send was refused: bring the pizza back.
			TweenService:Create(view.frame, ARRIVE, { Position = UDim2.fromOffset(cx, cy), Rotation = 0 }):Play()
		end
	end

	function station.tick(_now: number) end

	-- Why Send to oven is unavailable, on the hint strip.
	function station.status(snap: any): any
		if current and not ctx.freeOvenSlot(snap) then
			return { text = if ctx.workingOvens(snap) > 1 then "Ovens full: take a pizza out on Bake" else "Oven full: take the pizza out on Bake" }
		end
		return nil
	end

	-- First-shift pointer: the tray of the first topping the ticket still needs, or Send to
	-- oven when it needs none (a cheese pizza).
	function station.hint(snap: any): any
		if not current then
			return nil
		end
		local customer = ctx.customer(snap, current.ticketId)
		if not customer then
			return nil
		end
		local toppings = Recipes.ById[customer.order.recipe].toppings
		for _, req in toppings do
			local have = 0
			for _, piece in current.toppings do
				if piece.ingredient == req.ingredient then
					have += 1
				end
			end
			if have < req.count and trays[req.ingredient] then
				return { target = trays[req.ingredient].button, text = "Drag " .. Recipes.Ingredients[req.ingredient].plural .. " onto the pizza", from = if ctx.compact then "right" else "below" }
			end
		end
		if #toppings == 0 and send.enabled then
			-- Same approach as Take order on the rail (Order.hint).
			return { target = send.frame, text = "No toppings: tap Send to oven", from = if ctx.compact then "aboveLeft" else "left" }
		end
		return nil
	end

	showChosen()
	return station
end

return Topping
