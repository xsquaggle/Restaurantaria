--!strict
-- The "Excellent" moment (Lawson 2026-12-01: "when jobs are done well like this, it could pop
-- up on the screen in green text saying 'Excellent' with a little bit of confetti"), as Astra
-- Reply 23 section 4 lays it out: the cream ui_hint_chip with live "Excellent" in deep basil
-- #176744 (about 6.3:1 on the cream), a check and six small flecks, in Make's feedback slot
-- under the step strip, never over the board. Presentation only: it reads the step's own
-- grade on the client and changes nothing. Input-transparent; the next step stays playable.
--
-- Supplied art: ui_hint_chip (uploaded), the r19 check icon_save_check_mark (shown once
-- uploaded; until then the chip has the word alone), and the r19 confetti atlas pieces when
-- uploaded. Code-drawn UI marks BY ASTRA'S DIRECTION ("draw six simple rounded flecks"): the
-- six flecks while the atlas is not uploaded. Declared for Lawson.
--
-- Timing (Astra's proposal): scale 0.94 to 1 over 0.12 s, hold 0.80 s, fade over 0.18 s;
-- flecks travel at most 24 px and are gone by 0.35 s. Reduced motion: no scale, no flecks.

local Art = require(game:GetService("ReplicatedStorage").Shared.Art)
local Assets = require(game:GetService("ReplicatedStorage").Shared.Assets)
local Motion = require(script.Parent.Motion)
local MotionPlan = require(script.Parent.MotionPlan)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)

local Praise = {}

-- A step graded at least this counts as excellent (proposal; trigger kept from the first
-- pass: saving sauce, or a dough, sauce or cheese step score of 95+).
Praise.STEP_AT = 95
Praise.WORD = "Excellent"
Praise.COLOUR = Color3.fromHex("#176744")

Praise.ENTER = 0.12
Praise.HOLD = 0.80
Praise.EXIT = 0.18
Praise.FROM = 0.94
Praise.FLECKS = 6
Praise.FLECK_LIFE = 0.35
Praise.FLECK_REACH = 24

local CHECK = "icon_save_check_mark"
local CONFETTI = "fx_confetti_atlas"
local CELL_PX = 128
-- Fleck colours from the game's family: coral, mint, gold.
local FLECK_COLOURS = { Color3.fromHex("#F08A6C"), Color3.fromHex("#7CCFB0"), Color3.fromHex("#F2C14E") }

-- Whether a finished step earns the moment: saving sauce always, or a step score of STEP_AT.
function Praise.worthy(score: number, saved: boolean?): boolean
	return saved == true or score >= Praise.STEP_AT
end

local seq = 0

-- Shows the chip centred at `at` (px in `host`), at phone size (144 x 38, 22 px) or a little
-- larger on wide screens. `_line` is no longer drawn (Astra's chip is the word alone; the
-- result card says "Saved sauce +2").
function Praise.show(host: GuiObject, at: Vector2, compact: boolean, _line: string?)
	seq += 1
	local key = "Praise" .. seq
	local old = host:FindFirstChild("Praise")
	if old then
		old:Destroy()
	end
	local k = if compact then 1 else 1.25
	local h = math.floor(38 * k)
	local minW = math.floor(144 * k)
	local textSize = math.floor(22 * k)
	local meta = Assets.Meta.hintChip
	local holder = Ui.new("Frame", {
		Name = "Praise",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(at.X, at.Y),
		Size = UDim2.fromOffset(minW, h),
		ZIndex = 40,
		Parent = host,
	})
	local group = Ui.new("CanvasGroup", {
		Name = "Chip",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(minW, h),
		AutomaticSize = Enum.AutomaticSize.X,
		ZIndex = 42,
		Parent = holder,
	})
	local chip = Ui.new("ImageLabel", {
		Name = "Back",
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = meta.slice,
		SliceScale = h / meta.height,
		Size = UDim2.fromOffset(minW, h),
		AutomaticSize = Enum.AutomaticSize.X,
		ZIndex = 42,
		Parent = group,
	}, {
		Ui.new("UIPadding", { PaddingLeft = UDim.new(0, math.floor(14 * k)), PaddingRight = UDim.new(0, math.floor(14 * k)) }),
		Ui.new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, math.floor(6 * k)),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	Art.apply(chip, "ui_hint_chip")
	if Art.has(CHECK) then
		local check = Ui.new("ImageLabel", {
			Name = "Check",
			BackgroundTransparency = 1,
			ScaleType = Enum.ScaleType.Fit,
			Size = UDim2.fromOffset(textSize, textSize),
			LayoutOrder = 1,
			ZIndex = 43,
			Parent = chip,
		})
		Art.apply(check, CHECK)
		-- The r19 check is white and vanished on the cream chip (Studio sync): tinted to the
		-- word's basil, as Astra's chip has it.
		check.ImageColor3 = Praise.COLOUR
	end
	Ui.text({
		Name = "Text",
		Text = Praise.WORD,
		FontFace = Theme.Font.bodyBold,
		TextSize = textSize,
		TextColor3 = Praise.COLOUR,
		TextWrapped = false,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, h),
		LayoutOrder = 2,
		ZIndex = 43,
		Parent = chip,
	})
	-- The holder follows the chip's width so the flecks spread from its real edges.
	group:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		holder.Size = UDim2.fromOffset(math.max(minW, group.AbsoluteSize.X), h)
	end)
	local scale = Motion.scale(group)
	local function gone()
		if holder.Parent then
			holder:Destroy()
		end
	end
	local reduced = Motion.reduced()
	if not reduced then
		scale.Scale = Praise.FROM
	end
	group.GroupTransparency = 1
	Motion.run(key .. "in", Praise.ENTER, function(p)
		local e = MotionPlan.easeOut(p)
		group.GroupTransparency = 1 - e
		if not reduced then
			scale.Scale = Praise.FROM + (1 - Praise.FROM) * e
		end
	end)
	Motion.after(key, Praise.ENTER + Praise.HOLD, function()
		if not holder.Parent then
			return
		end
		Motion.run(key, Praise.EXIT, function(p)
			group.GroupTransparency = p
		end, gone)
	end)
	if reduced then
		return
	end
	-- Six flecks from behind the chip's edges, outward at most FLECK_REACH px, gone by
	-- FLECK_LIFE. The confetti atlas's own pieces once it is uploaded; else drawn flecks.
	local rng = Random.new()
	local atlas = Art.has(CONFETTI)
	for i = 1, Praise.FLECKS do
		local side = rng:NextInteger(3, 6)
		local fleck: GuiObject
		if atlas then
			local img = Ui.new("ImageLabel", {
				BackgroundTransparency = 1,
				ImageRectSize = Vector2.new(CELL_PX, CELL_PX),
				ImageRectOffset = Vector2.new(((i - 1) % 4) * CELL_PX, ((i - 1) // 4) * CELL_PX),
			})
			Art.apply(img, CONFETTI)
			fleck = img
		else
			fleck = Ui.new("Frame", {
				BackgroundColor3 = FLECK_COLOURS[(i - 1) % #FLECK_COLOURS + 1],
				BorderSizePixel = 0,
			}, {
				Ui.new("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			})
		end
		fleck.Name = "Fleck"
		fleck.AnchorPoint = Vector2.new(0.5, 0.5)
		fleck.Size = UDim2.fromOffset(side, side)
		fleck.ZIndex = 41
		fleck.Parent = holder
		-- Three above the chip, three below, spread along it; each from the chip's edge outward.
		local along = ((i - 1) % 3 + 0.5) / 3 + rng:NextNumber(-0.12, 0.12)
		local up = i <= 3
		local x0 = along
		local dx = rng:NextNumber(-8, 8)
		local dy = (if up then -1 else 1) * rng:NextNumber(Praise.FLECK_REACH * 0.5, Praise.FLECK_REACH)
		Motion.run(key .. "f" .. i, Praise.FLECK_LIFE, function(p)
			local e = MotionPlan.easeOut(p)
			fleck.Position = UDim2.new(x0, dx * e, if up then 0 else 1, dy * e)
			local fade = math.clamp((p - 0.5) / 0.5, 0, 1)
			if fleck:IsA("ImageLabel") then
				fleck.ImageTransparency = fade
			else
				fleck.BackgroundTransparency = fade
			end
		end, function()
			fleck:Destroy()
		end)
	end
end

return Praise
