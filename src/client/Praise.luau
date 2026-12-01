--!strict
-- The "Excellent" moment (Lawson 2026-12-01: "when jobs are done well like this, it could pop
-- up on the screen in green text saying 'Excellent' with a little bit of confetti"). A short
-- green word over the station when a Make step is finished well (Praise.worthy), with an
-- optional small line under it ("Saved sauce"). Presentation only: it reads the step's own
-- grade on the client and changes nothing.
--
-- The word is live text (Theme.Colour.praise with an ink outline). The confetti is Astra's
-- r19 A4 atlas (fx_confetti_atlas, 4 x 4 cells of 128 px), thrown up from behind the word on
-- MotionPlan.confetti's curve. That atlas is supplied art but not yet uploaded to the place:
-- until it is (Art.has), no confetti is drawn at all, never a drawn stand-in.
--
-- Timings and the threshold are proposals: in 0.22 s (the default transition) with one small
-- overshoot, held HOLD s, out over 0.22 s while it rises a little.

local Art = require(game:GetService("ReplicatedStorage").Shared.Art)
local Motion = require(script.Parent.Motion)
local MotionPlan = require(script.Parent.MotionPlan)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)

local Praise = {}

-- A step graded at least this counts as excellent (proposal).
Praise.STEP_AT = 95
Praise.WORD = "Excellent!"

local ENTER = 0.22
local HOLD = 0.9
local EXIT = 0.22
local RISE = 14 -- px the word rises as it leaves
local CONFETTI = "fx_confetti_atlas"
local CELLS = 4
local CELL_PX = 128
local PIECES = 14
local LIFE = 1.1

-- Whether a finished step earns the moment: saving sauce always, or a step score of STEP_AT.
function Praise.worthy(score: number, saved: boolean?): boolean
	return saved == true or score >= Praise.STEP_AT
end

local seq = 0

-- Shows the word centred at `at` (px in `host`), sized for a compact (phone) layout or not.
function Praise.show(host: GuiObject, at: Vector2, compact: boolean, line: string?)
	seq += 1
	local key = "Praise" .. seq
	local old = host:FindFirstChild("Praise")
	if old then
		old:Destroy()
	end
	local size = if compact then 30 else 44
	local lineSize = if compact then 16 else 20
	local holder = Ui.new("Frame", {
		Name = "Praise",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(at.X, at.Y),
		Size = UDim2.fromOffset(10, 10),
		ZIndex = 40,
		Parent = host,
	})
	local group = Ui.new("CanvasGroup", {
		Name = "Word",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(size * 7, size + 12 + (if line then lineSize + 4 else 0)),
		ZIndex = 42,
		Parent = holder,
	})
	local word = Ui.text({
		Name = "Text",
		Text = Praise.WORD,
		FontFace = Theme.Font.display,
		TextSize = size,
		TextColor3 = Theme.Colour.praise,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		Size = UDim2.new(1, 0, 0, size + 8),
		ZIndex = 42,
		Parent = group,
	})
	Ui.stroke(Theme.Colour.ink, if compact then 2 else 3).Parent = word
	if line then
		local sub = Ui.text({
			Name = "Line",
			Text = line,
			FontFace = Theme.Font.bodyBold,
			TextSize = lineSize,
			TextColor3 = Theme.Colour.white,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextWrapped = false,
			Position = UDim2.fromOffset(0, size + 6),
			Size = UDim2.new(1, 0, 0, lineSize + 4),
			ZIndex = 42,
			Parent = group,
		})
		Ui.stroke(Theme.Colour.ink, 2).Parent = sub
	end
	local scale = Motion.scale(group)
	local function gone()
		if holder.Parent then
			holder:Destroy()
		end
	end
	if Motion.reduced() then
		Motion.after(key, ENTER + HOLD + EXIT, gone)
		return
	end
	Motion.pop(scale, 0.6, 1.12, ENTER)
	group.GroupTransparency = 1
	Motion.run(key .. "in", ENTER * 0.6, function(p)
		group.GroupTransparency = 1 - p
	end)
	Motion.after(key, ENTER + HOLD, function()
		if not holder.Parent then
			return
		end
		Motion.run(key, EXIT, function(p)
			group.GroupTransparency = p
			group.Position = UDim2.new(0.5, 0, 0.5, -RISE * p)
		end, gone)
	end)
	-- The confetti: supplied art only.
	if not Art.has(CONFETTI) then
		return
	end
	local rng = Random.new()
	local piece = if compact then 14 else 20
	local speed = if compact then 260 else 380
	local drag, fall = 3.2, if compact then 260 else 380
	for i = 1, PIECES do
		local img = Ui.new("ImageLabel", {
			Name = "Confetti",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(piece, piece),
			ImageRectSize = Vector2.new(CELL_PX, CELL_PX),
			ImageRectOffset = Vector2.new(((i - 1) % CELLS) * CELL_PX, (((i - 1) // CELLS) % CELLS) * CELL_PX),
			ZIndex = 41,
			Parent = holder,
		})
		Art.apply(img, CONFETTI)
		-- Up and outward, a little to each side of straight up.
		local a = math.rad(rng:NextNumber(-70, 70))
		local v = speed * rng:NextNumber(0.6, 1)
		local vx, vy = v * math.sin(a), -v * math.cos(a)
		local spin = rng:NextNumber(-360, 360)
		local d = drag * rng:NextNumber(0.85, 1.2)
		Motion.run(key .. "c" .. i, LIFE, function(p)
			local t = p * LIFE
			local x, y = MotionPlan.confetti(t, vx, vy, d, fall * d)
			img.Position = UDim2.fromOffset(5 + x, 5 + y)
			img.Rotation = spin * t
			img.ImageTransparency = math.clamp((p - 0.7) / 0.3, 0, 1)
		end)
	end
end

return Praise
