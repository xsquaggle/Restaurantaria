--!strict
-- The level-up card (roadmap 2026-12-01, section 8): over the shift summary once the save has
-- the shift's XP and a perk choice is owed. It names the level, shows that level's free unlock
-- (the new topping and the pizzas it opens) and asks the player to choose one of the perks on
-- offer; the server applies the choice from the next shift. Layout follows Lawson's reference
-- 04-level-up-card.png (title, unlock strip, "Choose 1 perk", three equal choices), rebuilt in
-- live text. Functional pass: no motion or sound (deferred to the polish pass).
--
-- Supplied art: ui_panel_summary (the card), ui_button_secondary_* (the choices, through
-- Widgets.button), topping_<art>_1 (the new topping). Declared stand-ins until art arrives
-- (rundown/ART-REQUESTS-PENDING.md): no chef-hat badge by the title and no perk icons; the
-- choices are text only.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Art = require(Shared.Art)
local Assets = require(Shared.Assets)
local Progression = require(Shared.Progression)
local Recipes = require(Shared.Recipes)
local Motion = require(script.Parent.Motion)
local ScreenArea = require(script.Parent.ScreenArea)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)
local Widgets = require(script.Parent.Widgets)

local C = Theme.Colour

local LevelUpCard = {}

-- The words for a level's unlock: the topping's name and the pizzas it opens.
function LevelUpCard.unlockLines(level: number): (string?, string?)
	local u = Progression.Unlocks[level]
	if not u then
		return nil, nil
	end
	local ingredient = Recipes.Ingredients[u.topping]
	local names = {}
	for _, id in u.recipes do
		local r = Recipes.ById[id]
		if r then
			table.insert(names, r.name)
		end
	end
	local topping = "New topping: " .. (if ingredient then ingredient.name else u.topping)
	local pizzas = if #names > 0 then (if #names == 1 then "New pizza: " else "New pizzas: ") .. table.concat(names, ", ") else nil
	return topping, pizzas
end

export type View = { holder: GuiObject, level: number, destroy: (View) -> (), failed: (View, string?) -> () }

-- parent: the summary layer; area: its size; choice: snapshot.progress.perkChoice
-- ({ level, offer }); onChoose(perkId) sends the choice and calls back with the result.
function LevelUpCard.show(parent: Instance, area: Vector2, compact: boolean, choice: any, onChoose: (string, (boolean) -> ()) -> ()): View
	-- Takes all input over the summary: the shift goes on only once a perk is chosen.
	local holder = Ui.new("TextButton", {
		Name = "LevelUp",
		Text = "",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 40,
		Parent = parent,
	})
	-- The same depth as the summary's scrim: drawn solid it blacked out the whole shop up to the
	-- top bar (device pass 2026-12-18).
	local scrim = Ui.new("ImageLabel", { Name = "Scrim", BackgroundTransparency = 1, ImageTransparency = Motion.T.scrim, ScaleType = Enum.ScaleType.Stretch, ZIndex = 40, Parent = holder })
	ScreenArea.coverSides(scrim)
	Art.apply(scrim, "ui_scrim")

	local meta = Assets.Meta.panelSummary
	local w = math.min(area.X - 32, if compact then 600 else 760)
	-- At least as tall as the summary behind it, which must not peek out above or below.
	local h = math.min(area.Y - 14, if compact then 330 else 440)
	local card = Ui.new("ImageLabel", {
		Name = "Card",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(w, h),
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = meta.slice,
		SliceScale = math.min(w / meta.width, h / meta.height),
		ZIndex = 41,
		Parent = holder,
	})
	Art.apply(card, "ui_panel_summary")
	local list = Ui.new("Frame", {
		Name = "Content",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -48, 1, -40),
		ZIndex = 42,
		Parent = card,
	}, {
		Ui.new("UIListLayout", {
			FillDirection = Enum.FillDirection.Vertical,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, if compact then 6 else 12),
		}),
	})
	local titleSize = if compact then 26 else 36
	Ui.text({
		Name = "Title",
		LayoutOrder = 1,
		Text = string.format("Level up! Level %d", choice.level),
		FontFace = Theme.Font.display,
		TextSize = titleSize,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, titleSize + 6),
		ZIndex = 42,
		Parent = list,
	})

	-- The unlock strip: secondary, no button or price (the unlock is free, Lawson 00:48 2 Dec).
	local toppingLine, pizzaLine = LevelUpCard.unlockLines(choice.level)
	if toppingLine then
		local stripH = if compact then 44 else 60
		local strip = Ui.new("Frame", {
			Name = "Unlock",
			LayoutOrder = 2,
			BackgroundColor3 = C.paper,
			BorderSizePixel = 0,
			Size = UDim2.new(1, 0, 0, stripH),
			ZIndex = 42,
			Parent = list,
		}, { Ui.corner(12), Ui.stroke(C.actionEdge, 2) })
		local u = Progression.Unlocks[choice.level]
		local ingredient = Recipes.Ingredients[u.topping]
		local icon = Ui.new("ImageLabel", {
			Name = "Topping",
			BackgroundTransparency = 1,
			ScaleType = Enum.ScaleType.Fit,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 10, 0.5, 0),
			Size = UDim2.fromOffset(stripH - 10, stripH - 10),
			ZIndex = 43,
			Parent = strip,
		})
		if ingredient then
			Art.apply(icon, "topping_" .. ingredient.art .. "_1")
		end
		Ui.text({
			Name = "Lines",
			Text = toppingLine .. (if pizzaLine then "\n" .. pizzaLine else ""),
			TextSize = if compact then 16 else 20,
			FontFace = Theme.Font.bodySemi,
			Position = UDim2.fromOffset(stripH + 12, 0),
			Size = UDim2.new(1, -(stripH + 20), 1, 0),
			ZIndex = 43,
			Parent = strip,
		})
	end

	local subSize = if compact then 20 else 26
	Ui.text({
		Name = "Choose",
		LayoutOrder = 3,
		Text = "Choose 1 perk",
		FontFace = Theme.Font.display,
		TextSize = subSize,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, subSize + 4),
		ZIndex = 42,
		Parent = list,
	})

	local row = Ui.new("Frame", {
		Name = "Perks",
		LayoutOrder = 4,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, if compact then 92 else 120),
		ZIndex = 42,
		Parent = list,
	}, {
		Ui.new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 12),
		}),
	})
	local note = Ui.text({
		Name = "Note",
		LayoutOrder = 5,
		Text = "",
		TextSize = 16,
		TextColor3 = C.tomato,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 20),
		Visible = false,
		ZIndex = 42,
		Parent = list,
	})

	local busy = false
	local n = #choice.offer
	local colW = math.floor(((w - 48) - 12 * (n - 1)) / math.max(n, 1))
	for i, id in choice.offer do
		local perk = Progression.PerkById[id]
		if not perk then
			continue
		end
		local col = Ui.new("Frame", { Name = id, LayoutOrder = i, BackgroundTransparency = 1, Size = UDim2.new(0, colW, 1, 0), ZIndex = 42, Parent = row })
		-- An invisible guard while a choice is saving: every option stays as it looks.
		local button = Widgets.button(perk.name, function()
			if busy then
				return
			end
			busy = true
			note.Visible = false
			onChoose(id, function(ok: boolean)
				busy = false
				if not ok and holder.Parent then
					note.Text = "Couldn't save your choice. Try again."
					note.Visible = true
				end
			end)
		end, "secondary")
		button.frame.Size = UDim2.new(1, 0, 0, if compact then 52 else 66)
		button.frame.ZIndex = 43
		button.frame.Parent = col
		Ui.text({
			Name = "Benefit",
			Text = Progression.benefit(perk.effect),
			TextSize = if compact then 16 else 18,
			TextXAlignment = Enum.TextXAlignment.Center,
			Position = UDim2.new(0, 0, 0, (if compact then 52 else 66) + 4),
			Size = UDim2.new(1, 0, 1, -((if compact then 52 else 66) + 4)),
			TextYAlignment = Enum.TextYAlignment.Top,
			ZIndex = 43,
			Parent = col,
		})
	end

	local view: View
	view = {
		holder = holder,
		level = choice.level,
		destroy = function(v: View)
			v.holder:Destroy()
		end,
		failed = function(_v: View, _reason: string?) end,
	}
	return view
end

return LevelUpCard
