--!strict
-- Pete's letter over the real room (PeteIntro is the letter itself): while it plays the game's own
-- screens are out of sight, the room's camera eases back and its focus goes; at Continue the
-- screens come back under it, the bars of the game sliding in from their edges as the black ones
-- leave, and the first pointer sets out from where the player pressed.
--
-- It outlives a rebuilt layout (a turned phone, a resized window): it is laid out again for the new
-- screen where it had got to, and never plays twice.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Art = require(ReplicatedStorage.Shared.Art)
local IntroPlan = require(script.Parent.IntroPlan)
local Motion = require(script.Parent.Motion)
local MotionPlan = require(script.Parent.MotionPlan)
local PeteIntro = require(script.Parent.PeteIntro)
local RestorePlan = require(script.Parent.RestorePlan)
local Theme = require(script.Parent.Theme)

local IntroMoment = {}

-- Screens that stay as they are: its own, and the turn-your-device note.
local KEEP = { PeteIntro = true, RestaurantariaLandscapeOnly = true }
local BLUR = "PeteIntroBlur"

-- A piece of the game's own screen and the way it comes in from.
export type Piece = { gui: GuiObject, from: UDim2 }
export type Options = {
	gui: Instance, -- the PlayerGui
	note: PeteIntro.Note,
	room: () -> any, -- the Order room (OrderRoom) as it is now: a new layout builds a new one
	stage: () -> (), -- brings the Order room on screen
	hud: () -> { Piece }, -- asked once the player has pressed Continue
	left: () -> (), -- Continue: nothing waits for the letter any more
	hand: (at: Vector2) -> (), -- the first pointer may start, from there (screen px)
	done: () -> (),
}
export type Session = { destroy: () -> (), card: () -> PeteIntro.Card }

-- Whether there is a letter to show.
function IntroMoment.ready(): boolean
	return Art.has("int_letter_sheet") or Art.has("ar62_pete_letter")
end

-- A light tick in the hand, on a phone or a gamepad.
local function haptics(): ((string) -> (), () -> ())
	local made: { [string]: HapticEffect } = {}
	return function(kind: string)
		if UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse then
			return
		end
		pcall(function()
			local effect = made[kind]
			if not effect then
				local keys = {}
				for _, k in RestorePlan.BUZZ[kind] do
					table.insert(keys, FloatCurveKey.new(k[1], k[2], Enum.KeyInterpolationMode.Linear))
				end
				effect = Instance.new("HapticEffect")
				effect.Type = Enum.HapticEffectType.Custom
				effect:SetWaveformKeys(keys)
				effect.Parent = workspace
				made[kind] = effect
			end
			effect:Play()
		end)
	end, function()
		for _, effect in made do
			effect:Destroy()
		end
	end
end

function IntroMoment.play(o: Options): Session
	local reduced = Motion.reduced()
	local buzz, still = haptics()
	local blur = Instance.new("BlurEffect")
	blur.Name = BLUR
	blur.Size = 0
	blur.Parent = Lighting
	local colours = Instance.new("ColorCorrectionEffect")
	colours.Name = BLUR .. "Colours"
	colours.Parent = Lighting

	-- Only what was hidden here is shown again.
	local hidden: { Instance } = {}
	local function hide()
		for _, g in o.gui:GetChildren() do
			if g:IsA("ScreenGui") and g.Enabled and not KEEP[g.Name] then
				g.Enabled = false
				table.insert(hidden, g)
			end
		end
		for _, b in Lighting:GetChildren() do
			if b:IsA("BlurEffect") and b.Enabled and b.Name ~= BLUR then
				b.Enabled = false
				table.insert(hidden, b)
			end
		end
	end
	-- They lie laid out and drawn under its black before they go: a screen that is switched off
	-- keeps its old size, and a picture that was never drawn is not there when it comes back.
	local since, missing, calm = 0, -1, 0
	local function undrawn(parent: Instance): number
		local n = 0
		for _, child in parent:GetChildren() do
			if child:IsA("GuiObject") then
				if not child.Visible then
					continue
				end
				if (child:IsA("ImageLabel") or child:IsA("ImageButton")) and child.Image ~= "" and child.ImageTransparency < 1 and not child.IsLoaded then
					n += 1
				end
			end
			n += undrawn(child)
		end
		return n
	end
	local function ready(): boolean
		local now = Motion.now()
		if now - since < IntroPlan.ROOM.least then
			return false
		end
		if now - since >= IntroPlan.ROOM.most then
			return true
		end
		local n = 0
		for _, g in o.gui:GetChildren() do
			if g:IsA("ScreenGui") and g.Enabled and not KEEP[g.Name] then
				n += undrawn(g)
			end
		end
		if n ~= missing then
			missing, calm = n, now
		end
		return n == 0 or now - calm >= IntroPlan.ROOM.calm
	end
	local function unhide()
		for _, thing in hidden do
			if thing.Parent then
				(thing :: any).Enabled = true
			end
		end
		table.clear(hidden)
	end

	local card: PeteIntro.Card
	local leaving, over = false, false
	local watch: RBXScriptConnection? = nil
	local function lens(share: number)
		local room = o.room()
		if room and room.lens then
			room.lens(share)
		end
	end
	local function finish()
		if over then
			return
		end
		over = true
		if watch then
			watch:Disconnect()
		end
		lens(1)
		unhide()
		blur:Destroy()
		colours:Destroy()
		still()
	end

	-- The game's bars come in from their edges.
	local function enter()
		for i, piece in o.hud() do
			local rest = piece.gui.Position
			local late = IntroPlan.LEAVE.hud + (i - 1) * 0.06
			local life = 0.42
			piece.gui.Position = rest + piece.from
			Motion.run({}, late + life, function(p)
				local q = MotionPlan.easeOut(math.clamp((p * (late + life) - late) / life, 0, 1))
				piece.gui.Position = rest + UDim2.new(piece.from.X.Scale * (1 - q), piece.from.X.Offset * (1 - q), piece.from.Y.Scale * (1 - q), piece.from.Y.Offset * (1 - q))
			end, function()
				piece.gui.Position = rest
			end)
		end
	end

	local open: (from: PeteIntro.State?) -> ()
	function open(from: PeteIntro.State?)
		since, missing = Motion.now(), -1
		card = PeteIntro.show({
			gui = o.gui,
			note = o.note,
			reduced = reduced,
			buzz = buzz,
			from = from,
			lens = lens,
			ready = ready,
			lift = hide,
			soften = function(n: number)
				blur.Size = Theme.Light.blur * n
			end,
			vivid = function(n: number)
				colours.Saturation, colours.Contrast = 0.3 * n, 0.05 * n
			end,
			leaving = function()
				leaving = true
				o.left()
				unhide()
				if not reduced then
					enter()
				end
			end,
			hand = o.hand,
			done = function()
				finish()
				o.done()
			end,
		})
		local size = card.gui.AbsoluteSize
		watch = card.gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
			local now = card.gui.AbsoluteSize
			if leaving or over or now.X < 1 or now.Y < 1 or (now - size).Magnitude < 1 then
				return
			end
			if watch then
				watch:Disconnect()
			end
			local state = card.state()
			card.destroy()
			unhide()
			open(state)
		end)
	end
	o.stage()
	open(nil)
	return {
		card = function()
			return card
		end,
		destroy = function()
			if not over then
				card.destroy()
				finish()
			end
		end,
	}
end

return IntroMoment
