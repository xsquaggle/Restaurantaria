--!strict
-- The player's own sound control (sound overhaul, Phase 1, 24 Dec 2026): one cream card with a
-- volume slider and a mute, on the house card (PaperCard), so it has the title, the button and
-- the warm room of every other card. This module only makes the card's spec: the slider's row
-- and what the two controls do. The rules are SoundPlan's (steps of 5, a mute that keeps the
-- volume it covers, a slider that lifts the mute), so the offline checks can read them.
--
-- Where it opens from is Main's business (today: the "Sound" button on the goals card, which
-- the chef pill opens; the phone's top bar has no room for a button of its own, HudPlan).
--
-- DECLARED STAND-INS, code-drawn interface marks: the slider's track, its fill and its knob
-- (no drawn slider exists; an art request if one is wanted). Every word is live text.

local UserInputService = game:GetService("UserInputService")

local Motion = require(script.Parent.Motion)
local SoundPlan = require(script.Parent.SoundPlan)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)

local C = Theme.Colour

local SoundCard = {}

-- The slider's row is one touch target, at least the 48 px floor; the knob stays inside it.
SoundCard.ROW = { compact = 48, wide = 56 }
SoundCard.KNOB = { compact = 30, wide = 36 }
SoundCard.TRACK = { compact = 12, wide = 14 }

-- The card for PaperCard.show. `control` is what the game has now; apply(control) is called
-- with every change, at once, so the player hears the game at the level they are setting.
function SoundCard.spec(control: SoundPlan.Control, apply: (SoundPlan.Control) -> ()): any
	local now: SoundPlan.Control = { volume = control.volume, muted = control.muted }
	local readout: TextLabel? = nil
	local place: ((number) -> ())? = nil
	local mute: any = nil

	local function show()
		if readout then
			readout.Text = SoundPlan.volumeText(now)
		end
		if place then
			place(now.volume / 100)
		end
		if mute then
			mute:setLabel(SoundPlan.muteText(now))
		end
	end
	-- `sample`: the change is finished (a release, a press), so the game plays its sample at
	-- the new level. While a finger is still sliding, nothing plays.
	local function set(next: SoundPlan.Control, sample: boolean)
		local changed = next.volume ~= now.volume or next.muted ~= now.muted
		now = next
		if changed then
			apply({ volume = now.volume, muted = now.muted })
		end
		show()
		if sample and not now.muted then
			Motion.sound("ui.volume")
		end
	end

	return {
		title = "Sound",
		button = "Done",
		side = {
			text = SoundPlan.muteText(now),
			made = function(button: any)
				mute = button
			end,
			onPress = function(_button: any)
				set(SoundPlan.muteToggled(now), true)
			end,
		},
		body = function(content: GuiObject, _innerW: number, compact: boolean)
			local size = if compact then "compact" else "wide"
			local textSize = if compact then Theme.Type.primary else 22
			local head = Ui.new("Frame", { Name = "VolumeHead", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, textSize + 6), LayoutOrder = 20, ZIndex = 62, Parent = content })
			Ui.text({ Name = "Label", Text = "Volume", FontFace = Theme.Font.bodySemi, TextSize = textSize, TextWrapped = false, Size = UDim2.fromScale(0.5, 1), ZIndex = 62, Parent = head })
			readout = Ui.text({
				Name = "Value",
				Text = SoundPlan.volumeText(now),
				FontFace = Theme.Font.display,
				TextSize = textSize,
				TextWrapped = false,
				TextXAlignment = Enum.TextXAlignment.Right,
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.fromScale(1, 0),
				Size = UDim2.fromScale(0.5, 1),
				ZIndex = 62,
				Parent = head,
			})

			local knobPx = (SoundCard.KNOB :: any)[size]
			-- The whole row takes the finger; the track runs between the knob's two end places,
			-- so the knob never leaves the row.
			local row = Ui.new("TextButton", { Name = "Slider", Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, (SoundCard.ROW :: any)[size]), LayoutOrder = 21, ZIndex = 62, Parent = content })
			local track = Ui.new("Frame", {
				Name = "Track",
				BackgroundColor3 = C.dough,
				BorderSizePixel = 0,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.new(1, -knobPx, 0, (SoundCard.TRACK :: any)[size]),
				ZIndex = 62,
				Parent = row,
			}, { Ui.round() })
			local fill = Ui.new("Frame", { Name = "Fill", BackgroundColor3 = C.action, BorderSizePixel = 0, Size = UDim2.fromScale(now.volume / 100, 1), ZIndex = 63, Parent = track }, { Ui.round() })
			local knob = Ui.new("Frame", {
				Name = "Knob",
				BackgroundColor3 = C.paper,
				BorderSizePixel = 0,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(now.volume / 100, 0.5),
				Size = UDim2.fromOffset(knobPx, knobPx),
				ZIndex = 64,
				Parent = track,
			}, { Ui.round(), Ui.stroke(C.action, 3) })
			local knobScale = Motion.scale(knob)
			place = function(share: number)
				fill.Size = UDim2.fromScale(share, 1)
				knob.Position = UDim2.fromScale(share, 0.5)
			end

			-- One finger or the mouse button holds the slider until it lets go, wherever it
			-- wanders meanwhile.
			local held: InputObject? = nil
			local function slideTo(x: number, sample: boolean)
				local width = track.AbsoluteSize.X
				if width > 0 then
					set(SoundPlan.slid(now, (x - track.AbsolutePosition.X) / width), sample)
				end
			end
			local function pointer(input: InputObject): boolean
				return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
			end
			row.InputBegan:Connect(function(input: InputObject)
				if held == nil and pointer(input) then
					held = input
					knobScale.Scale = 1.12
					slideTo(input.Position.X, false)
				end
			end)
			local moved = UserInputService.InputChanged:Connect(function(input: InputObject)
				local h = held
				if h == nil then
					return
				end
				local mine = input == h or (h.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseMovement)
				if mine then
					slideTo(input.Position.X, false)
				end
			end)
			local ended = UserInputService.InputEnded:Connect(function(input: InputObject)
				local h = held
				if h ~= nil and (input == h or (pointer(input) and input.UserInputType == h.UserInputType)) then
					held = nil
					knobScale.Scale = 1
					slideTo(input.Position.X, true)
				end
			end)
			row.Destroying:Connect(function()
				moved:Disconnect()
				ended:Disconnect()
			end)
		end,
	}
end

return SoundCard
