--!strict
-- Reusable interface pieces drawn with supplied art (src/shared/Art.luau). When a piece's art
-- is missing it stays empty apart from its live text; hitboxes and anchors never change.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage.Shared
local Art = require(Shared.Art)
local Assets = require(Shared.Assets)
local Config = require(Shared.Config)
local MakeCheese = require(Shared.MakeCheese)
local MakeDough = require(Shared.MakeDough)
local MakeSauce = require(Shared.MakeSauce)
local Recipes = require(Shared.Recipes)
local Scoring = require(Shared.Scoring)
local CutStroke = require(Shared.CutStroke)
local MakeLayers = require(script.Parent.MakeLayers)
local Motion = require(script.Parent.Motion)
local MotionPlan = require(script.Parent.MotionPlan)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)
local PizzaArt = require(script.Parent.PizzaArt)

local C = Theme.Colour
local Widgets = {}

------------------------------------------------------------------------------------------
-- Action button: one fixed hitbox and label anchor across idle/pressed/disabled/highlighted.
-- Primary actions use Astra's coral V2 button and secondary actions her cream one; each
-- family's states share one body outline, so only the image changes between states.
-- Primary buttons also have a mint standby state for an automatic wait (the action becomes
-- possible by itself, as when the next customer is on the way): it keeps its label in dark
-- text and never responds to a press. An action the player can make possible stays disabled.
-- A primary button may wear Astra's waiting skin while it is unavailable (setWaiting; her
-- handoff of 23 Dec 2026: Take order, Take out, Fix it in the shop): the same outline in a calm
-- tan with a cocoa label, never dimmed, so "nothing to do here yet" does not read as broken.

export type Button = {
	frame: Frame,
	-- The art and label move together inside the body; `press` is its press scale, which an
	-- accent (a call-to-action pop) may also use, so a real press always takes over.
	body: Frame,
	press: UIScale,
	hit: TextButton,
	label: TextLabel,
	setEnabled: (Button, boolean) -> (),
	setHighlighted: (Button, boolean) -> (),
	setLabel: (Button, string) -> (),
	setIcon: (Button, string?) -> (),
	setStandby: (Button, boolean) -> (),
	setWaiting: (Button, boolean) -> (),
	forgive: (Button) -> (),
	rest: (Button) -> (),
	enabled: boolean,
	highlighted: boolean,
	standby: boolean,
	waiting: boolean,
}

local BUTTON_STATES = { "idle", "pressed", "disabled", "highlighted" }
local preloaded = false

function Widgets.button(text: string, onActivated: () -> (), kind: ("primary" | "secondary")?): Button
	local primary = kind ~= "secondary"
	local artPrefix = if primary then "ui_button_primary_" else "ui_button_secondary_"
	local meta = if primary then Assets.Meta.buttonPrimary else Assets.Meta.buttonSecondary
	if not preloaded then
		preloaded = true
		local names = {}
		for _, state in BUTTON_STATES do
			table.insert(names, "ui_button_primary_" .. state)
			if state ~= "highlighted" then
				table.insert(names, "ui_button_secondary_" .. state)
			end
		end
		table.insert(names, "ui_button_primary_standby")
		table.insert(names, "ui_button_primary_waiting")
		Art.preload(names)
	end
	local frame = Ui.new("Frame", { Name = (text:gsub("%W", "")) .. "Button", BackgroundTransparency = 1, Size = UDim2.fromOffset(220, 70) })
	-- Art and label share one body, so the press motion moves them together.
	local body = Ui.new("Frame", {
		Name = "Body",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		Parent = frame,
	})
	local press = Ui.new("UIScale", { Scale = 1, Parent = body })
	local art = Ui.new("ImageLabel", {
		Name = "Art",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = meta.slice,
		Parent = body,
	})
	-- The look being left, over the art while a state change cross-fades; hidden otherwise.
	local fade = Ui.new("ImageLabel", {
		Name = "ArtFade",
		BackgroundTransparency = 1,
		ImageTransparency = 1,
		Visible = false,
		Size = UDim2.fromScale(1, 1),
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = meta.slice,
		ZIndex = 2,
		Parent = body,
	})
	local label = Ui.text({
		Name = "Label",
		Text = text,
		FontFace = Theme.Font.display,
		TextColor3 = if primary then C.label else C.ink,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		TextScaled = true,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		ZIndex = 3,
		Parent = body,
	})
	local sizeLimit = Ui.new("UITextSizeConstraint", { MinTextSize = 16, MaxTextSize = 30, Parent = label })
	-- Optional supplied icon left of the label (icon_undo, icon_oven_white). When the button
	-- is too narrow for both, the label stands alone; the icon stands alone only where the
	-- label would not fit either.
	local icon = Ui.new("ImageLabel", { Name = "Icon", BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, AnchorPoint = Vector2.new(0, 0.5), Visible = false, ZIndex = 3, Parent = body })
	local iconName: string? = nil
	-- Ivory on coral needs its outline to read (Astra's README).
	local stroke = Ui.new("UIStroke", { Color = C.labelStroke, Thickness = 1, Enabled = primary, Parent = label })
	local hit = Ui.new("TextButton", {
		Name = "Hit",
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 4,
		Parent = frame,
	})

	local self: Button
	local pressed = false
	-- The cream family has no highlighted state; it stays idle.
	local function artName(state: string): string
		return artPrefix .. (if not primary and state == "highlighted" then "idle" else state)
	end
	local function ink(state: string): Color3
		if primary then
			return if state == "disabled" then C.labelDisabled elseif state == "standby" then C.labelStandby elseif state == "waiting" then C.ink else C.label
		end
		return if state == "disabled" then C.mutedInk else C.ink
	end
	local function outlined(state: string): boolean
		return primary and state ~= "disabled" and state ~= "standby" and state ~= "waiting"
	end
	local shown: string? = nil
	local fadeKey = {}
	local function render()
		local state = if self.standby and primary then "standby"
			elseif not self.enabled then (if self.waiting and primary then "waiting" else "disabled")
			elseif pressed then "pressed"
			elseif self.highlighted then "highlighted"
			else "idle"
		local was = shown
		if state == was then
			return
		end
		shown = state
		Art.apply(art, artName(state))
		-- A press and its release answer the finger at once. Any other change (switching off
		-- when there is nothing left to act on, back on, highlighted, standby) cross-fades from
		-- the look being left, so the button never snaps to grey.
		local tactile = state == "pressed" or (was == "pressed" and (state == "idle" or state == "highlighted"))
		local from = was or state
		local fromInk, toInk = ink(from), ink(state)
		local fromLine, toLine = outlined(from), outlined(state)
		local same = artName(from) == artName(state) and fromInk == toInk and fromLine == toLine
		if same or tactile or Motion.reduced() then
			Motion.stop(fadeKey)
			fade.Visible = false
			label.TextColor3 = toInk
			stroke.Enabled = toLine
			stroke.Transparency = 0
			return
		end
		Art.apply(fade, artName(from))
		fade.Visible = artName(from) ~= artName(state)
		stroke.Enabled = fromLine or toLine
		Motion.run(fadeKey, MotionPlan.T.stateFade, function(p: number)
			local e = MotionPlan.easeInOut(p)
			fade.ImageTransparency = e
			label.TextColor3 = fromInk:Lerp(toInk, e)
			stroke.Transparency = if fromLine == toLine then 0 elseif toLine then 1 - e else e
		end, function()
			fade.Visible = false
			stroke.Enabled = toLine
			stroke.Transparency = 0
		end)
	end
	local function layout()
		local w, h = frame.AbsoluteSize.X, frame.AbsoluteSize.Y
		if h <= 0 then
			return
		end
		-- Astra's live-content insets: 32/24 px at 420x110 and 14/10 px at 168x48, i.e. a
		-- fixed share of the height. Text keeps the 16 px floor and grows to 32 px.
		local insetX, insetY = math.round(h * 0.29), math.round(h * 0.215)
		art.SliceScale = math.max(h / meta.height, 0.05)
		fade.SliceScale = art.SliceScale
		local innerW, innerH = math.max(w - insetX * 2, 0), math.max(h - insetY * 2, 0)
		sizeLimit.MaxTextSize = math.clamp(math.round(h * 0.29), 16, 32)
		label.Position = UDim2.fromScale(0.5, 0.5)
		label.Size = UDim2.fromOffset(innerW, innerH)
		label.Visible = true
		-- Astra's A22 icons are ivory for the coral button and barely show on the mint
		-- standby art, so in standby the words stand alone. The same on the tan waiting skin.
		local shownIcon = if primary and (self.standby or (self.waiting and not self.enabled)) then nil else iconName
		icon.Visible = shownIcon ~= nil
		if shownIcon then
			local iconSize = math.round(math.min(innerH * 1.1, h * 0.5))
			local gap = math.round(iconSize * 0.25)
			-- The label's width at its smallest allowed size (display font, about 0.55 em a glyph).
			local need = #label.Text * 16 * 0.55
			-- Too narrow for both: the words carry the meaning, so the icon gives way, unless
			-- the words would not fit either (the small square Undo).
			if innerW < iconSize + gap + need and innerW >= need then
				icon.Visible = false
			elseif innerW < iconSize + gap + need then
				label.Visible = false
				icon.AnchorPoint = Vector2.new(0.5, 0.5)
				icon.Position = UDim2.fromScale(0.5, 0.5)
			else
				label.Size = UDim2.fromOffset(innerW - iconSize - gap, innerH)
				label.Position = UDim2.new(0.5, (iconSize + gap) / 2, 0.5, 0)
				local textW = math.min(label.TextBounds.X, innerW - iconSize - gap)
				icon.AnchorPoint = Vector2.new(0, 0.5)
				icon.Position = UDim2.new(0.5, -(textW + iconSize + gap) / 2 + 0, 0.5, 0)
			end
			icon.Size = UDim2.fromOffset(iconSize, iconSize)
		end
		stroke.Thickness = if h < 64 then 1 else 2
	end

	-- A second activation inside the repeat window is a double tap, not a new intent.
	local lastFired, firedBefore = -math.huge, -math.huge
	self = {
		frame = frame,
		body = body,
		press = press,
		hit = hit,
		label = label,
		enabled = true,
		highlighted = false,
		standby = false,
		waiting = false,
		setEnabled = function(b: Button, on: boolean)
			local was = b.enabled
			b.enabled = on
			render()
			if b.waiting and was ~= on then
				layout()
			end
		end,
		setHighlighted = function(b: Button, on: boolean)
			b.highlighted = on
			render()
		end,
		setLabel = function(_b: Button, t: string)
			label.Text = t
		end,
		setIcon = function(_b: Button, name: string?)
			iconName = name
			if name then
				Art.apply(icon, name)
			end
			layout()
		end,
		-- Standby also disables the action, so a press does nothing until it ends.
		setStandby = function(b: Button, on: boolean)
			if b.standby ~= on then
				b.standby = on
				render()
				layout()
			end
		end,
		-- Whether this button wears the waiting skin whenever it is unavailable (set once, where
		-- the button is made).
		setWaiting = function(b: Button, on: boolean)
			if b.waiting ~= on then
				b.waiting = on
				render()
				layout()
			end
		end,
		-- Called by the action when it ignored this activation (Serve inside its settle): that
		-- was no intent, so it does not start the repeat window and the next press counts.
		forgive = function(_b: Button)
			lastFired = firedBefore
		end,
		-- Ends a running look change on its new look, for a presentation that fades the whole
		-- button in by itself (the summary card) and so owns its look from the start.
		rest = function(_b: Button)
			Motion.stop(fadeKey, true)
		end,
	}
	hit.MouseButton1Down:Connect(function()
		if self.enabled and not self.standby then
			pressed = true
			render()
			-- The shared press (Motion): 0.97 in 70 ms; the hit target stays still.
			Motion.press(press)
		end
	end)
	local function release()
		if pressed then
			pressed = false
			render()
			Motion.release(press)
		end
	end
	hit.MouseButton1Up:Connect(release)
	hit.MouseLeave:Connect(release)
	hit.Activated:Connect(function()
		release()
		if self.enabled and not self.standby and os.clock() - lastFired >= Theme.Motion.repeatGuard then
			firedBefore, lastFired = lastFired, os.clock()
			onActivated()
		end
	end)
	frame:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	label:GetPropertyChangedSignal("TextBounds"):Connect(function()
		if iconName and label.Visible then
			layout()
		end
	end)
	layout()
	render()
	return self
end

------------------------------------------------------------------------------------------
-- Oven status (HUD): Astra's cream pill with the oven's badge at its left end, a progress
-- ring round the badge and the live status word. The ring is her full-circle sprite shown
-- through two half-clips whose gradients reveal it clockwise; nothing is drawn in code.

-- setOven is the HUD's whole update for one oven: its standing comes from HudPlan.ovenSlot, the
-- function Bake reads too (OVEN-01), and `baking` (ctx.ovenStatus, or nil when it is empty) only
-- shows on a working oven. It returns that standing (HudPlan.OvenState).
export type OvenStatus = {
	frame: Frame,
	set: (OvenStatus, number, string, string, string) -> (),
	setOven: (OvenStatus, any, number, boolean, number, any?) -> any,
	setFolded: (OvenStatus, boolean) -> (),
	setWidth: (OvenStatus, number) -> (),
}

local HALF = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0),
	NumberSequenceKeypoint.new(0.5, 0),
	NumberSequenceKeypoint.new(0.5001, 1),
	NumberSequenceKeypoint.new(1, 1),
})
-- Overdone (past the ticket's bake, before Burnt) has its own warning-orange badge and ring,
-- the same shapes as Ready's; the live word always names the state.
local OVEN_STATES = { "idle", "cooking", "ready", "overdone", "burnt" }

function Widgets.ovenStatus(width: number, height: number, compact: boolean): OvenStatus
	-- Required here, not at the top, so this change stays inside the oven pill.
	local HudPlan = require(script.Parent.HudPlan)
	local names = {}
	for _, state in OVEN_STATES do
		table.insert(names, "ui_oven_badge_" .. state)
		if state ~= "idle" then
			table.insert(names, "ui_ring_fill_" .. state)
		end
	end
	Art.preload(names)
	local frame = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(width, height) })
	local pm = Assets.Meta.ovenPill
	-- The pill sits a little inside the ring's height so the ring reads as mounted on its end.
	local pillH = math.round(height * 0.8)
	local pill = Ui.new("ImageLabel", {
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = pm.slice,
		SliceScale = pillH / pm.height,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, height * 0.5, 0.5, 0),
		Size = UDim2.fromOffset(width - height * 0.5, pillH),
		Parent = frame,
	})
	Art.apply(pill, "ui_oven_pill")
	local disc = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(height, height), ZIndex = 2, Parent = frame })
	local badge = Ui.new("ImageLabel", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.74, 0.74),
		ZIndex = 2,
		Parent = disc,
	})
	local rings: { ImageLabel } = {}
	local gradients: { [string]: UIGradient } = {}
	for _, side in { "right", "left" } do
		local clip = Ui.new("Frame", {
			BackgroundTransparency = 1,
			ClipsDescendants = true,
			Size = UDim2.fromScale(0.5, 1),
			Position = UDim2.fromScale(if side == "right" then 0.5 else 0, 0),
			ZIndex = 3,
			Parent = disc,
		})
		local img = Ui.new("ImageLabel", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(height, height),
			Position = UDim2.fromOffset(if side == "right" then -height / 2 else 0, 0),
			ZIndex = 3,
			Parent = clip,
		})
		gradients[side] = Ui.new("UIGradient", { Transparency = HALF, Parent = img })
		table.insert(rings, img)
	end
	local number = Ui.text({
		FontFace = Theme.Font.display,
		TextSize = math.max(16, math.floor(height * 0.4)),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.6, 0.6),
		ZIndex = 4,
		Parent = disc,
	})
	local status = Ui.text({
		FontFace = Theme.Font.display,
		TextSize = HudPlan.ovenTextSize(height, compact),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		Position = UDim2.fromOffset(height + 2, 0),
		Size = UDim2.new(1, -(height + 2) - math.round(pillH * 0.2), 1, 0),
		ZIndex = 2,
		Parent = frame,
	})
	local shown = nil
	local folded = false
	local o: OvenStatus = {
		frame = frame,
		set = function(_o: OvenStatus, progress: number, state: string, slotText: string, statusText: string)
			if state ~= shown then
				shown = state
				Art.apply(badge, "ui_oven_badge_" .. state)
				for _, img in rings do
					if state ~= "idle" then
						Art.apply(img, "ui_ring_fill_" .. state)
					end
				end
			end
			local angle = math.clamp(progress, 0, 1) * 360
			gradients.right.Rotation = math.clamp(angle, 0, 180)
			gradients.left.Rotation = math.clamp(angle, 180, 360)
			for _, img in rings do
				img.Visible = state ~= "idle" and progress > 0
			end
			number.Text = slotText
			status.Text = statusText
		end,
		setOven = function(self: OvenStatus, snap: any, slot: number, fresh: boolean, base: number, baking: any?): any
			local standing = HudPlan.ovenSlot(snap, slot, fresh, base)
			if baking and standing.state == "working" then
				self:set(baking.progress, baking.state, tostring(slot), if compact then baking.word else baking.text)
			else
				self:set(0, "idle", tostring(slot), standing.word)
			end
			return standing
		end,
		-- Folded to the ring alone (badge, number and ring fill) when the HUD row is short.
		setFolded = function(_o: OvenStatus, on: boolean)
			folded = on
			pill.Visible = not on
			status.Visible = not on
			frame.Size = UDim2.fromOffset(if on then height else width, height)
		end,
		-- The pill's width when the HUD row narrows it to its word (HudPlan.fit).
		setWidth = function(_o: OvenStatus, w: number)
			width = w
			pill.Size = UDim2.fromOffset(w - height * 0.5, pillH)
			frame.Size = UDim2.fromOffset(if folded then height else w, height)
		end,
	}
	o:set(0, "idle", "", "")
	return o
end

------------------------------------------------------------------------------------------
-- Patience meter: Astra's face for the band, then her track with the band's fill laid over
-- it at full size and revealed through a clipping frame, so the fill art never squashes.

-- The face. Astra's four faces, each on its own label and all of them kept drawn, so a change
-- of mood never waits on a picture (measured 23 Dec 2026: swapped on one label, the face
-- stood empty for 0.26 to 0.36 s the first time each was shown; Lawson: it "briefly
-- disappeared between them"). A face not showing rests on an empty corner of its own picture
-- (a hidden or fully clear picture is not loaded until it shows). The change is a small
-- event of its own (his "more intentional and lively"): the new face comes up through the
-- old one with a pop and a wobble. `throb` makes it the larger double beat of the order card,
-- noticed from the corner of the eye while cooking (his idea for the Make screen). `frame`
-- is the layout box a caller sizes and places; the faces turn and grow about its middle.
export type MoodFace = { frame: Frame, scale: UIScale, set: (MoodFace, string) -> (), settle: (MoodFace) -> (), busy: (MoodFace) -> boolean }

local MOODS = { "happy", "neutral", "impatient", "grumpy" }
local MOOD_REST = Vector2.new(2, 2)
-- Seconds of the change (a tag's pop, the order card's throb), the share of it over which the
-- old face goes, and the beat of the red pulse when patience is nearly out. Proposals.
Widgets.MOOD = { pop = 0.34, throb = 0.72, fade = 0.35, pulse = 1.2 }

function Widgets.moodFace(throb: boolean?): MoodFace
	local frame = Ui.new("Frame", { Name = "Face", BackgroundTransparency = 1 })
	local pivot = Ui.new("Frame", {
		Name = "Pivot",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		Parent = frame,
	})
	local scale = Ui.new("UIScale", { Parent = pivot })
	local labels: { [string]: ImageLabel } = {}
	for _, mood in MOODS do
		local img = Ui.new("ImageLabel", {
			Name = mood,
			BackgroundTransparency = 1,
			ScaleType = Enum.ScaleType.Fit,
			ImageRectSize = MOOD_REST,
			Size = UDim2.fromScale(1, 1),
			Parent = pivot,
		})
		Art.apply(img, "ui_patience_" .. mood)
		labels[mood] = img
	end
	local shown: string? = nil
	local key = {}
	local function rest(img: ImageLabel)
		img.ImageRectSize = MOOD_REST
		img.ImageTransparency = 0
		img.ZIndex = 1
	end
	local face: MoodFace
	face = {
		frame = frame,
		scale = scale,
		set = function(_f: MoodFace, mood: string)
			local new = labels[mood]
			if mood == shown or not new then
				return
			end
			local old = if shown then labels[shown] else nil
			shown = mood
			Motion.stop(key)
			for _, img in labels do
				if img ~= new and img ~= old then
					rest(img)
				end
			end
			new.ImageRectSize = Vector2.zero
			new.ImageTransparency = 0
			new.ZIndex = 1
			scale.Scale, pivot.Rotation = 1, 0
			if not old then
				return
			end
			if Motion.reduced() then
				rest(old)
				return
			end
			-- The old face stays on top and clears while the new one swells under it.
			old.ZIndex = 2
			Motion.run(key, if throb then Widgets.MOOD.throb else Widgets.MOOD.pop, function(p: number)
				old.ImageTransparency = math.clamp(p / Widgets.MOOD.fade, 0, 1)
				if throb then
					-- Two beats, the second smaller.
					scale.Scale = 1 + 0.55 * math.abs(math.sin(p * math.pi * 2)) * (1 - p)
				else
					scale.Scale = MotionPlan.pop(p, 0.8, 1.28)
				end
				pivot.Rotation = math.sin(p * math.pi * 3) * 9 * (1 - p)
			end, function()
				rest(old)
				scale.Scale, pivot.Rotation = 1, 0
			end)
		end,
		-- The next face is shown as it is, with no change played (another customer's meter).
		settle = function(_f: MoodFace)
			shown = nil
		end,
		busy = function(_f: MoodFace): boolean
			return Motion.isRunning(key)
		end,
	}
	return face
end

-- face and track are exposed so a caller can lay them out itself (the Order name tags).
export type Patience = { frame: Frame, face: Frame, track: ImageLabel, set: (Patience, number, string) -> (), settle: (Patience) -> () }

local BAND_FILL = { happy = "green", neutral = "green", impatient = "amber", grumpy = "red" }

function Widgets.patience(throb: boolean?): Patience
	local frame = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(264, 64) })
	Ui.new("UIAspectRatioConstraint", { AspectRatio = 4, Parent = frame })
	local mood = Widgets.moodFace(throb)
	local face = mood.frame
	face.Size = UDim2.fromScale(0.25, 1)
	face.ZIndex = 2
	face.Parent = frame
	local mm = Assets.Meta.meter
	local track = Ui.new("ImageLabel", {
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = mm.slice,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0.25, 2, 0.5, 0),
		Size = UDim2.new(0.75, -2, 0.42, 0),
		Parent = frame,
	})
	Art.apply(track, "ui_patience_track")
	-- Nearly out of patience (the last band): a gentle red pulse around the bar (Lawson, 23 Dec
	-- 2026: "A gentle red pulse on the patience indicator when nearly empty could communicate
	-- urgency"). The glow is fx_oven_glow in the fault's red, behind the fill; the face
	-- breathes with it. Under reduced motion it stands still at half strength.
	local urgent = Ui.new("ImageLabel", {
		Name = "Urgent",
		BackgroundTransparency = 1,
		ImageTransparency = 1,
		ImageColor3 = Theme.Colour.fault,
		ScaleType = Enum.ScaleType.Stretch,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1.2, 2.8),
		ZIndex = 1,
		Parent = track,
	})
	Art.apply(urgent, "fx_oven_glow")
	local clip = Ui.new("Frame", { BackgroundTransparency = 1, ClipsDescendants = true, ZIndex = 2, Parent = track })
	local fill = Ui.new("ImageLabel", {
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = mm.slice,
		ZIndex = 2,
		Parent = clip,
	})
	local shownFill = nil
	local fraction = 1
	local function layout()
		local w, h = track.AbsoluteSize.X, track.AbsoluteSize.Y
		if h <= 0 then
			return
		end
		local k = h / mm.height
		track.SliceScale = k
		fill.SliceScale = k
		fill.Size = UDim2.fromOffset(w, h)
		-- The fill's drawn body runs from fillLeft to fillRight of the 512 px canvas; the
		-- slice margins keep their scaled size, so the right end sits that far in from w.
		local left, right = mm.fillLeft * k, w - (mm.width - mm.fillRight) * k
		clip.Size = UDim2.fromOffset(left + (right - left) * fraction, h)
		clip.Visible = fraction > 0.005
	end
	track:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	local p: Patience = {
		frame = frame,
		face = face,
		track = track,
		set = function(_p: Patience, f: number, band: string)
			fraction = math.clamp(f, 0, 1)
			mood:set(band)
			local fillName = BAND_FILL[band]
			if fillName ~= shownFill then
				shownFill = fillName
				Art.apply(fill, "ui_patience_fill_" .. fillName)
			end
			if band == "grumpy" then
				local still = Motion.reduced()
				local beat = if still then 0.5 else 0.5 + 0.5 * math.sin(os.clock() * math.pi * 2 / Widgets.MOOD.pulse)
				urgent.ImageTransparency = 1 - 0.6 * beat
				if not still and not mood:busy() then
					mood.scale.Scale = 1 + 0.06 * beat
				end
			elseif urgent.ImageTransparency < 1 then
				urgent.ImageTransparency = 1
				if not mood:busy() then
					mood.scale.Scale = 1
				end
			end
			layout()
		end,
		settle = function(_p: Patience)
			mood:settle()
		end,
	}
	p:set(1, "happy")
	return p
end

------------------------------------------------------------------------------------------
-- Ticket detail: blank ticket proof with live order text.

local REGION_TEXT = { whole = "all over", left = "left half", right = "right half" }

function Widgets.orderLines(order: any): { string }
	local recipe = Recipes.ById[order.recipe]
	local lines = {}
	if #recipe.toppings == 0 then
		table.insert(lines, "No toppings")
	end
	for _, req in recipe.toppings do
		local info = Recipes.Ingredients[req.ingredient]
		table.insert(lines, string.format("%d %s, %s", req.count, info.plural, REGION_TEXT[req.region]))
	end
	return lines
end

function Widgets.ticket(customerName: string, order: any, compact: boolean): Frame
	local frame = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(200, 300) })
	Ui.new("UIAspectRatioConstraint", { AspectRatio = Assets.Meta.ticketAspect, Parent = frame })
	Art.apply(Ui.new("ImageLabel", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = frame }), "ui_orderTicket_blank")
	local body = Ui.new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromScale(0.1, 0.07),
		Size = UDim2.fromScale(0.8, 0.84),
		Parent = frame,
	}, {
		Ui.new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	local base = if compact then 16 else 20
	local function line(text: string, font: Font, sizeBoost: number, colour: Color3?, order_: number)
		local l = Ui.text({
			Text = text,
			FontFace = font,
			TextSize = base + sizeBoost,
			TextColor3 = colour or C.ink,
			AutomaticSize = Enum.AutomaticSize.Y,
			Size = UDim2.fromScale(1, 0),
			LayoutOrder = order_,
			Parent = body,
		})
		return l
	end
	local recipe = Recipes.ById[order.recipe]
	line(customerName, Theme.Font.display, 4, nil, 1)
	line(recipe.name, Theme.Font.bodyBold, 2, C.tomato, 2)
	for i, text in Widgets.orderLines(order) do
		line(text, Theme.Font.body, 0, nil, 2 + i)
	end
	line(Recipes.Doneness[order.bake].label, Theme.Font.bodySemi, 0, nil, 20)
	line(order.slices .. " slices", Theme.Font.bodySemi, 0, nil, 21)
	return frame
end

------------------------------------------------------------------------------------------
-- Rail ticket: the order being worked on, as in the approved references: ticket number and
-- patience on top, then one line per requirement with its picture.

export type RailTicket = {
	frame: Frame,
	customer: any,
	set: (RailTicket, any) -> (),
	setPatience: (RailTicket, number, string) -> (),
}

-- Every line is a picture plus live text. Phone tickets use the short ingredient name and
-- put a half-pizza region on a second, smaller line, so nothing drops under 16/14 px. The
-- bake and slice pictures come from Astra's icon family; until they arrive their space stays
-- reserved and empty.
local function requirementLines(order: any, compact: boolean): { { icon: string?, title: string, sub: string? } }
	local recipe = Recipes.ById[order.recipe]
	local lines = {}
	if #recipe.toppings == 0 then
		table.insert(lines, { icon = "pizza_raw", title = "Cheese only", sub = if compact then nil else "No toppings" })
	end
	for _, req in recipe.toppings do
		local info = Recipes.Ingredients[req.ingredient]
		local icon = "topping_" .. info.art .. "_1"
		if compact then
			local sub = if req.region ~= "whole" then REGION_TEXT[req.region] else nil
			table.insert(lines, { icon = icon, title = string.format("%s x%d", info.short or info.name, req.count), sub = sub })
		else
			local where = if req.region ~= "whole" then ", " .. REGION_TEXT[req.region] else ""
			local sub = string.format("%d piece%s", req.count, if req.count == 1 then "" else "s") .. where
			table.insert(lines, { icon = icon, title = info.name, sub = sub })
		end
	end
	local doneness = Recipes.Doneness[order.bake]
	table.insert(lines, { icon = doneness.icon, title = doneness.label })
	-- The slice picture shows the pizza cut into exactly this many slices.
	table.insert(lines, { icon = string.format("icon_slices_%d", order.slices), title = order.slices .. " slices" })
	return lines
end

-- Astra's three-part ticket: the caps keep their drawn proportions for the width (96 px at
-- the 840 px master: 48 px at 420, 19 px at 168) and only the middle stretches. The parts
-- abut with no overlap.
-- Returns a function that re-fits the three parts to a new height.
function Widgets.ticketBody(parent: GuiObject, w: number, h: number): (number) -> ()
	local cap = math.round(w * Assets.Meta.ticket.cap / Assets.Meta.ticket.width)
	local function part(name: string, y: number, height: number): ImageLabel
		local label = Ui.new("ImageLabel", {
			Name = name,
			BackgroundTransparency = 1,
			ScaleType = Enum.ScaleType.Stretch,
			Position = UDim2.fromOffset(0, y),
			Size = UDim2.fromOffset(w, height),
			Parent = parent,
		})
		Art.apply(label, name)
		return label
	end
	part("ui_ticket_top", 0, cap)
	local mid = part("ui_ticket_mid", cap, h - cap * 2)
	local bottom = part("ui_ticket_bottom", h - cap, cap)
	return function(newH: number)
		mid.Size = UDim2.fromOffset(w, newH - cap * 2)
		bottom.Position = UDim2.fromOffset(0, newH - cap)
	end
end

function Widgets.railTicket(size: Vector2, compact: boolean): RailTicket
	local frame = Ui.new("Frame", { Name = "Ticket", BackgroundTransparency = 1, Size = UDim2.fromOffset(size.X, size.Y) })
	local fitBody = Widgets.ticketBody(frame, size.X, size.Y)
	-- Astra's content insets: 12/14 px on the 168 px phone ticket, 28/32 px at 420 px.
	local padX = if compact then 12 else math.round(size.X * 28 / 420)
	-- The shortest phones (device pass 2026-12-18: a 360 px high Android left 138 px, and the
	-- longest order's lines lay over each other): number and name share one line, the margins
	-- and icons tighten, and the rows get what that frees.
	local short = compact and size.Y < 165
	local padTop = if short then 10 elseif compact then 14 else math.round(size.X * 32 / 420)
	local padBottom = if short then 8 else padTop
	local inner = Vector2.new(size.X - padX * 2, size.Y - padTop - padBottom)
	-- On a large screen the ticket is read at the level-up's sizes (Lawson, 22 Dec 2026: the
	-- order ticket "feels small"): the header may reach 84 px (a 60 px number), a row 96 px
	-- (36 px lines, 28 px second lines, 75 px pictures). A shorter rail keeps what its height
	-- gives, as before; a phone's sizes do not change.
	local headerH = if short then 20 else math.clamp(math.round(inner.Y * 0.2), 28, 84)
	local numberSize = if short then 18 else math.floor(headerH * 0.72)
	local meterW = inner.X * (if short then 0.4 else 0.5)
	local number = Ui.text({
		FontFace = Theme.Font.display,
		TextSize = numberSize,
		TextWrapped = false,
		Position = UDim2.fromOffset(padX, padTop),
		Size = UDim2.fromOffset(inner.X * 0.5, if short then headerH else headerH * 0.72),
		Parent = frame,
	})
	local nameSize = math.max(16, math.floor(headerH * 0.34))
	local name = Ui.text({
		FontFace = Theme.Font.display,
		TextSize = nameSize,
		TextColor3 = C.ink,
		TextWrapped = false,
		TextTruncate = if short then Enum.TextTruncate.AtEnd else Enum.TextTruncate.None,
		Position = if short then UDim2.fromOffset(padX + 36, padTop) else UDim2.fromOffset(padX, padTop + headerH * 0.72),
		Size = if short then UDim2.fromOffset(inner.X - 36 - meterW - 4, headerH) else UDim2.fromOffset(inner.X * 0.5, nameSize),
		Parent = frame,
	})
	local meter = Widgets.patience(true)
	meter.frame.AnchorPoint = Vector2.new(1, 0)
	meter.frame.Position = UDim2.fromOffset(padX + inner.X, padTop + headerH * 0.1)
	meter.frame.Size = UDim2.fromOffset(meterW, headerH * 0.8)
	-- A chunkier bar than the meter's own (Lawson, 3 Dec 2026: the ticket's happiness bar is
	-- thin): 0.62 of the meter's height instead of 0.42, the name tag's weight.
	meter.track.Size = UDim2.new(0.75, -2, 0.62, 0)
	meter.frame.Parent = frame
	local body = Ui.new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(padX, padTop + headerH + 4),
		Size = UDim2.fromOffset(inner.X, inner.Y - headerH - 4),
		Parent = frame,
	})

	local key = nil
	local ticket: RailTicket
	ticket = {
		frame = frame,
		customer = nil,
		set = function(t: RailTicket, customer: any)
			t.customer = customer
			local k = if customer then string.format("%d|%s|%s|%d|%s", customer.id, customer.order.recipe, customer.order.bake, customer.order.slices, customer.label) else nil
			if k == key then
				return
			end
			-- Another customer's card: their face is simply shown, not played as a change of mood.
			meter:settle()
			key = k
			Ui.clear(body)
			if not customer then
				return
			end
			number.Text = string.format("#%02d", customer.id)
			name.Text = customer.label
			local lines = requirementLines(customer.order, compact)
			-- On phones a line with a second row gets a little more height than the others.
			local weights, total = {}, 0
			for i, line in lines do
				weights[i] = if compact and line.sub then 1.3 else 1
				total += weights[i]
			end
			local unit = math.min(body.Size.Y.Offset / math.max(total, 3), if compact then 40 else 96)
			local icon = if short then math.clamp(math.floor(unit * 0.95), 20, 30) elseif compact then math.clamp(math.floor(unit * 0.8), 24, 30) else math.floor(unit * 0.78)
			local y = 0
			for i, line in lines do
				local rowH = unit * weights[i]
				local row = Ui.new("Frame", {
					BackgroundTransparency = 1,
					Position = UDim2.fromOffset(0, y),
					Size = UDim2.new(1, 0, 0, rowH),
					Parent = body,
				})
				y += rowH
				if line.icon then
					local img = Ui.new("ImageLabel", {
						BackgroundTransparency = 1,
						AnchorPoint = Vector2.new(0, 0.5),
						Position = UDim2.fromScale(0, 0.5),
						Size = UDim2.fromOffset(icon, icon),
						Parent = row,
					})
					Art.apply(img, line.icon)
				end
				local textX = icon + math.floor(rowH * 0.2)
				-- Style guide floor: 16 px for ordinary text, 14 for secondary.
				local titleSize = math.clamp(math.floor(rowH * (if line.sub then 0.4 elseif compact then 0.56 else 0.44)), 16, if compact then 28 else 36)
				local title = Ui.text({
					Text = line.title,
					FontFace = Theme.Font.display,
					TextScaled = true,
					TextWrapped = false,
					AnchorPoint = Vector2.new(0, if line.sub then 1 else 0.5),
					Position = UDim2.new(0, textX, if line.sub then 0.56 else 0.5, 0),
					Size = UDim2.new(1, -textX, 0, titleSize + 2),
					Parent = row,
				})
				-- Long titles shrink to fit, but never under the 16 px floor.
				Ui.new("UITextSizeConstraint", { MaxTextSize = titleSize, MinTextSize = 16, Parent = title })
				if line.sub then
					local subSize = math.clamp(math.floor(rowH * 0.32), 14, if compact then 24 else 28)
					Ui.text({
						Text = line.sub,
						FontFace = Theme.Font.bodySemi,
						TextSize = subSize,
						TextColor3 = C.mutedInk,
						TextWrapped = false,
						TextTruncate = Enum.TextTruncate.AtEnd,
						Position = UDim2.new(0, textX, 0.56, 0),
						Size = UDim2.new(1, -textX, 0, subSize + 2),
						Parent = row,
					})
				end
			end
			-- Wide screens: the paper ends a row's height below the last requirement instead of
			-- leaving blank paper (the rail's waiting tabs follow the ticket's bottom edge).
			if not compact then
				local h = math.min(size.Y, math.round(padTop + headerH + 4 + y + unit * 0.4 + padBottom))
				frame.Size = UDim2.fromOffset(size.X, h)
				fitBody(h)
			end
		end,
		setPatience = function(_t: RailTicket, fraction: number, band: string)
			meter:set(fraction, band)
		end,
	}
	return ticket
end

-- Empty-rail note (QA-006): Astra's three-part cream ticket as a short note holding the
-- ticket pictogram, an optional heading and one line of live text. Its height follows the
-- text (at least minHeight), so the copy reflows at the type floors instead of shrinking.

export type RailNote = { frame: Frame, set: (RailNote, string?, string) -> () }

function Widgets.railNote(width: number, compact: boolean, minHeight: number): RailNote
	local cap = math.round(width * Assets.Meta.ticket.cap / Assets.Meta.ticket.width)
	local frame = Ui.new("Frame", { Name = "Note", BackgroundTransparency = 1, Size = UDim2.fromOffset(width, minHeight) })
	local function part(name: string, props: { [string]: any }): ImageLabel
		props.Name = name
		props.BackgroundTransparency = 1
		props.ScaleType = Enum.ScaleType.Stretch
		props.Parent = frame
		local label = Ui.new("ImageLabel", props)
		Art.apply(label, name)
		return label
	end
	part("ui_ticket_top", { Size = UDim2.new(1, 0, 0, cap) })
	-- The middle piece (840x746) is plain paper top to bottom, so only a band of it is shown,
	-- at the same scale as the width. Squeezing all 746 rows into a short note made the engine
	-- sample a small mip level, which blurred the side outlines into a pale grey edge (the
	-- "narrow gray edge" in Astra's r7 empty-rail note).
	local mid = part("ui_ticket_mid", { Position = UDim2.fromOffset(0, cap), Size = UDim2.new(1, 0, 1, -cap * 2) })
	local function band()
		local rows = math.clamp(math.round((frame.Size.Y.Offset - cap * 2) * Assets.Meta.ticket.width / width), 1, Assets.Meta.ticket.midHeight)
		mid.ImageRectOffset = Vector2.new(0, math.floor((Assets.Meta.ticket.midHeight - rows) / 2))
		mid.ImageRectSize = Vector2.new(Assets.Meta.ticket.width, rows)
	end
	frame:GetPropertyChangedSignal("Size"):Connect(band)
	band()
	part("ui_ticket_bottom", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, cap) })
	local padX = if compact then 10 else math.round(width * 28 / 420)
	local padY = math.max(10, math.round(cap * 0.75))
	local content = Ui.new("Frame", {
		Name = "Content",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.new(1, -padX * 2, 0, 0),
		Parent = frame,
	}, {
		Ui.new("UIListLayout", {
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			Padding = UDim.new(0, if compact then 4 else 8),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	local iconSize = if compact then 32 else 56
	local icon = Ui.new("ImageLabel", {
		Name = "Icon",
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Fit,
		Size = UDim2.fromOffset(iconSize, iconSize),
		LayoutOrder = 1,
		Parent = content,
	})
	Art.apply(icon, "icon_nav_order_idle")
	-- One family (Fredoka One) for both lines; heading 18 / line 16 px on phones.
	local function line(name: string, size: number, order: number): TextLabel
		return Ui.text({
			Name = name,
			FontFace = Theme.Font.display,
			TextSize = size,
			TextColor3 = C.ink,
			TextXAlignment = Enum.TextXAlignment.Center,
			AutomaticSize = Enum.AutomaticSize.Y,
			Size = UDim2.new(1, 0, 0, 0),
			LayoutOrder = order,
			Parent = content,
		})
	end
	local heading = line("Heading", if compact then 18 else 28, 2)
	local body = line("Line", if compact then 16 else 22, 3)
	content:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		frame.Size = UDim2.fromOffset(width, math.max(minHeight, math.ceil(content.AbsoluteSize.Y) + padY * 2))
	end)
	-- A line that wraps is narrowed to the least width that keeps its line count, so the lines
	-- come out even instead of leaving one word alone ("Tap the button / below.").
	local avail = width - padX * 2
	local function tallness(text: string, w: number): number
		local params = Instance.new("GetTextBoundsParams")
		params.Text = text
		params.Font = body.FontFace
		params.Size = body.TextSize
		params.Width = w
		local ok, bounds = pcall(TextService.GetTextBoundsAsync, TextService, params)
		return if ok then bounds.Y else 0
	end
	local function balance(text: string)
		local tall = tallness(text, avail)
		local lo, hi = math.floor(avail / 2), avail
		while hi - lo > 1 do
			local mid = (lo + hi) // 2
			if tallness(text, mid) > tall then
				lo = mid
			else
				hi = mid
			end
		end
		if body.Text == text then
			body.Size = UDim2.fromOffset(math.min(avail, hi + 4), 0)
		end
	end
	local note: RailNote
	note = {
		frame = frame,
		set = function(_n: RailNote, headingText: string?, lineText: string)
			heading.Text = headingText or ""
			heading.Visible = headingText ~= nil
			if body.Text ~= lineText then
				body.Size = UDim2.new(1, 0, 0, 0)
				body.Text = lineText
				task.spawn(balance, lineText)
			end
		end,
	}
	return note
end

-- Rail tab: a waiting ticket in one line (patience face, number, toppings with counts).

export type RailTab = { button: TextButton, customer: any, setPatience: (RailTab, number, string) -> () }

-- Compact tabs sit two to a row on two lines: the face and number, then the toppings side
-- by side, so waiting orders tell apart by number as well as by their pictures.
function Widgets.railTab(customer: any, height: number, compact: boolean?, width: number?): RailTab
	local button = Ui.new("TextButton", {
		Name = "Tab" .. customer.id,
		Text = "",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Size = if compact then UDim2.new(0.5, -2, 0, height) else UDim2.new(1, 0, 0, height),
	})
	local rm = Assets.Meta.railTab
	local plate = Ui.new("ImageLabel", {
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = rm.slice,
		SliceScale = math.min(height / rm.height, 0.5),
		Size = UDim2.fromScale(1, 1),
		Parent = button,
	})
	Art.apply(plate, "ui_ticket_tab_idle")
	-- Pressed shows Astra's selected waiting tab; the frame size never changes.
	button.MouseButton1Down:Connect(function()
		Art.apply(plate, "ui_ticket_tab_selected")
	end)
	for _, signal in { button.MouseButton1Up, button.MouseLeave } do
		signal:Connect(function()
			Art.apply(plate, "ui_ticket_tab_idle")
		end)
	end
	local faceSize = if compact then 28 else math.floor(height * 0.72)
	local faceX = if compact then 4 else 6
	-- The one-line phone tab (under 56 px): the face and the number; the ticket itself is a tap
	-- away for its toppings.
	local oneLine = compact and height < 56
	local mood = Widgets.moodFace()
	local face = mood.frame
	face.AnchorPoint = Vector2.new(0, 0.5)
	face.Position = if compact and not oneLine then UDim2.fromOffset(faceX, 4 + faceSize / 2) else UDim2.new(0, faceX, 0.5, 0)
	face.Size = UDim2.fromOffset(faceSize, faceSize)
	face.Parent = button
	local recipe = Recipes.ById[customer.order.recipe]
	local textSize = math.clamp(math.floor(height * 0.46), 16, 30)
	if compact then
		Ui.text({
			Text = string.format("#%02d", customer.id),
			FontFace = Theme.Font.display,
			TextSize = 16,
			TextWrapped = false,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = if oneLine then UDim2.new(0, faceX + faceSize + 6, 0.5, 0) else UDim2.fromOffset(faceX + faceSize + 4, 4 + faceSize / 2),
			Size = UDim2.fromOffset(40, faceSize),
			Parent = button,
		})
		local icon = 20
		local list = if oneLine then {} elseif #recipe.toppings > 0 then recipe.toppings else { { ingredient = "" } }
		for i, req in list do
			local img = Ui.new("ImageLabel", {
				BackgroundTransparency = 1,
				Position = UDim2.fromOffset(faceX + (i - 1) * (icon + 4), height - icon - 6),
				Size = UDim2.fromOffset(icon, icon),
				Parent = button,
			})
			-- Cheese only: the plain pizza is the picture.
			Art.apply(img, if req.ingredient ~= "" then "topping_" .. Recipes.Ingredients[req.ingredient].art .. "_1" else "pizza_raw")
		end
	else
		Ui.text({
			Text = string.format("#%02d", customer.id),
			FontFace = Theme.Font.display,
			TextSize = textSize,
			TextWrapped = false,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, faceSize + 12, 0.5, 0),
			Size = UDim2.fromOffset(textSize * 2.2, height),
			Parent = button,
		})
		local x = faceSize + 12 + textSize * 2.4
		local icon = math.floor(height * 0.62)
		for _, req in recipe.toppings do
			local info = Recipes.Ingredients[req.ingredient]
			local img = Ui.new("ImageLabel", {
				BackgroundTransparency = 1,
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.new(0, x, 0.5, 0),
				Size = UDim2.fromOffset(icon, icon),
				Parent = button,
			})
			Art.apply(img, "topping_" .. info.art .. "_1")
			Ui.text({
				Text = "x" .. req.count,
				FontFace = Theme.Font.display,
				TextSize = math.floor(textSize * 0.8),
				TextWrapped = false,
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.new(0, x + icon + 2, 0.5, 0),
				Size = UDim2.fromOffset(textSize * 1.6, height),
				Parent = button,
			})
			x += icon + textSize * 1.9
		end
		if #recipe.toppings == 0 then
			Ui.text({
				Text = "Cheese",
				FontFace = Theme.Font.display,
				TextSize = math.floor(textSize * 0.8),
				TextWrapped = false,
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.new(0, x, 0.5, 0),
				Size = UDim2.fromOffset(textSize * 4, height),
				Parent = button,
			})
		end
	end
	local tab: RailTab = {
		button = button,
		customer = customer,
		setPatience = function(_t: RailTab, _fraction: number, b: string)
			mood:set(b)
		end,
	}
	return tab
end

------------------------------------------------------------------------------------------
-- The pizza after the topping station: the same generated base and topping sprites the
-- Topping station uses (PizzaArt), so one pizza travels through every station. The crust
-- and cheese crossfade through the drawn bake states (raw, light, regular, well done,
-- burnt; G6) by how long the pizza has baked. Toppings only darken lightly as a tint until
-- their baked drawings exist (G7), so ingredients stay recognizable (per Astra's
-- correction). Contact shadows keep their own tint.

-- Seconds of baking at which each drawn state is fully shown; the last is the burnt look.
local BAKE_STATES = {
	{ art = "pizza_raw", at = 0 },
	{ art = "pizza_bake_light", at = Config.Oven.targets.light },
	{ art = "pizza_bake_regular", at = Config.Oven.targets.regular },
	{ art = "pizza_bake_well", at = Config.Oven.targets.well },
	{ art = "pizza_bake_burnt", at = Config.Oven.burntAt },
}

local RAW, TOPPING_GOLDEN, TOPPING_BURNT = Color3.new(1, 1, 1), Color3.fromRGB(236, 218, 198), Color3.fromRGB(116, 80, 60)

local function toppingTint(seconds: number): Color3
	local regular = Config.Oven.targets.regular
	if seconds <= regular then
		return RAW:Lerp(TOPPING_GOLDEN, math.max(seconds, 0) / regular)
	end
	return TOPPING_GOLDEN:Lerp(TOPPING_BURNT, math.clamp((seconds - regular) / (BAKE_STATES[#BAKE_STATES].at - regular), 0, 1))
end

-- The two neighbouring drawn states and how far the pizza is from the first to the second.
local function bakeBlend(seconds: number): (number, number)
	for i = 1, #BAKE_STATES - 1 do
		if seconds < BAKE_STATES[i + 1].at then
			return i, math.clamp((seconds - BAKE_STATES[i].at) / (BAKE_STATES[i + 1].at - BAKE_STATES[i].at), 0, 1)
		end
	end
	return #BAKE_STATES - 1, 1
end

function Widgets.doneness(seconds: number): number
	return seconds / Config.Oven.targets.regular
end

export type PizzaView = { frame: Frame, cutLayer: Frame, set: (PizzaView, any, number, boolean?) -> () }

-- A pizza the player made on the Make tab (rolled dough, sauce, cheese): drawn from its own
-- record instead of the generated pre-sauced art.
local function madeBy(pizza: any): any?
	local m = pizza and pizza.make
	return if m and m.placed then m else nil
end

function Widgets.pizza(): PizzaView
	local art = PizzaArt.new()
	local frame = art.frame
	Ui.new("UIAspectRatioConstraint", { AspectRatio = 1, Parent = frame })
	-- The drawn bake states replace PizzaArt's raw base: the lower one is fully shown and
	-- the upper one fades in over it.
	local base = frame:FindFirstChild("Base") :: ImageLabel
	base.ImageTransparency = 1
	local lower = Ui.new("ImageLabel", { Name = "BakeLower", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = frame })
	local upper = Ui.new("ImageLabel", { Name = "BakeUpper", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = frame })
	local shownState = 0
	-- Inside the pizza's frame, so cut lines move with its wobble.
	local cutLayer = Ui.new("Frame", { Name = "Cuts", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 3, Parent = frame })

	-- The player's own pizza (MakeLayers): its rolled dough as the bare crust of its bake state,
	-- its sauce and cheese in their cooked states. Positions are in px of this frame, so it is
	-- placed again whenever the frame's size changes (the oven draws it flattened: the frame's
	-- height over its width).
	local food = MakeLayers.new(frame, 1)
	local toppings = frame:FindFirstChild("Toppings") :: Frame
	local last: { any }? = nil

	local cutKey = ""
	local view: PizzaView
	view = {
		frame = frame,
		cutLayer = cutLayer,
		set = function(_v: PizzaView, pizza: any, doneness: number, burnt: boolean?)
			last = { pizza, doneness, burnt }
			art:set(pizza, false)
			local seconds = doneness * Config.Oven.targets.regular
			if burnt then
				seconds = math.max(seconds, BAKE_STATES[#BAKE_STATES].at)
			end
			local m = madeBy(pizza)
			local S = if m then MakeDough.shape(m) else nil
			lower.Visible = m == nil
			upper.Visible = m == nil
			food.frame.Visible = m ~= nil
			if m then
				local size = frame.AbsoluteSize
				if size.X > 0 and size.Y > 0 then
					food:place(size.X / 2, size.Y / 2, size.X, S, size.Y / size.X)
					food:dough(true, seconds)
					food:bake(seconds)
					food:sauce((MakeSauce.replay(m.sauce)), m.sauce.actions)
					food:cheese(MakeCheese.pinches(m.cheese))
				end
			else
				local i, t = bakeBlend(seconds)
				if i ~= shownState then
					shownState = i
					Art.apply(lower, BAKE_STATES[i].art)
					Art.apply(upper, BAKE_STATES[i + 1].art)
				end
				upper.ImageTransparency = 1 - t
			end
			-- Each piece keeps its own drawing and turn; its baked drawing (same piece, G7 v2)
			-- fades in over it between the light and regular bakes, and both darken toward
			-- burnt.
			local tint = toppingTint(seconds)
			local baked = math.clamp((seconds - Config.Oven.targets.light * 0.5) / (Config.Oven.targets.regular - Config.Oven.targets.light * 0.5), 0, 1)
			for _, d in toppings:GetDescendants() do
				if d:IsA("ImageLabel") and d.Name == "Sprite" then
					local sprite = d :: ImageLabel
					local look = sprite:GetAttribute("Look") :: string?
					local over = sprite.Parent and sprite.Parent:FindFirstChild("Baked") :: ImageLabel?
					if look and baked > 0 and not over then
						over = sprite:Clone()
						local o = over :: ImageLabel
						o.Name = "Baked"
						o:SetAttribute("Look", nil)
						o.ZIndex = 3
						o.Parent = sprite.Parent
						Art.apply(o, look .. "_baked")
					end
					if over then
						over.Rotation = sprite.Rotation
						over.ImageTransparency = 1 - baked
						over.ImageColor3 = if seconds > Config.Oven.targets.regular then tint else RAW
					end
					sprite.ImageColor3 = tint
				end
			end
			local parts = { tostring(pizza.id) }
			for _, line in pizza.cuts or {} do
				table.insert(parts, string.format("%.3f%.3f%.3f%.3f/%d", line.x1, line.y1, line.x2, line.y2, if line.path then #line.path else 0))
			end
			if S then
				table.insert(parts, string.format("S%.4f%.4f%.4f%.4f", S.a, S.b, S.c, S.d))
			end
			local key = table.concat(parts, ",")
			if key ~= cutKey then
				cutKey = key
				Ui.clear(cutLayer)
				for _, line in pizza.cuts or {} do
					Widgets.drawCut(cutLayer, line, nil, S)
				end
			end
		end,
	}
	frame:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if last and frame.Parent then
			view:set(last[1], last[2], last[3])
		end
	end)
	return view
end

-- A cut: the generated cut crevice (G9 v3: a dark slit with shadowed, lifted edges and no
-- food drawn inside it), so the pizza underneath stays the food. A freehand cut (`line.path`,
-- the committed path or the live stroke) is drawn along its path, one stretched groove per
-- straight run, clipped to the dough. A plain line (x1..y2, no path) is drawn as the chord of
-- the infinite line through its two points, clipped to the dough. The clip is the grade's own
-- (Scoring.clipToDough on the made pizza's footprint), so the groove shows exactly the part the
-- server grades. `transparency` fades it (the live stroke).

-- The groove art is 1024 x 21 px with tapered ends (opaque from column 10 to 1011).
local GROOVE_W, GROOVE_H = 1024, 21
-- The groove is 0.03 of the frame high, 0.06 cut units. Where a full-width end would cross the
-- crust, it narrows in steps to the edge instead (CutStroke.groovePieces), so no corner leaves the
-- dough.
local GROOVE_HALF = 0.03
-- Slice 3 (Astra r15 3.4): the generated groove's pale lips read as a raised tan strip. Tinting
-- the art darker turns the lips into shadowed walls, so the cut reads as an incision. A code
-- tint stand-in on Astra's art (G9 v3), not new art.
local GROOVE_TINT = Color3.fromRGB(150, 112, 88)

-- One straight groove from a to b. `whole` stretches the whole art along it (tapered ends, for
-- a full chord); otherwise it shows a middle section of the art cut to the run's own
-- proportions, so a short run is not squashed (squashing 1024 px into a few dozen blurs the
-- slit into a pale smear) and joins along a freehand path carry no tapered ends.
local function groovePiece(layer: Frame, ax: number, ay: number, bx: number, by: number, half: number, transparency: number?, whole: boolean?, tint: Color3?)
	local dx, dy = bx - ax, by - ay
	local len = math.sqrt(dx * dx + dy * dy)
	if len < 1e-3 then
		return
	end
	local w, h = len / 2, half
	local groove = Ui.new("ImageLabel", {
		BackgroundTransparency = 1,
		ImageTransparency = transparency or 0,
		ImageColor3 = tint or GROOVE_TINT,
		ScaleType = Enum.ScaleType.Stretch,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5 + (ax + bx) * 0.25, 0.5 + (ay + by) * 0.25),
		Size = UDim2.fromScale(w, h),
		Rotation = math.deg(math.atan2(dy, dx)),
		ZIndex = 3,
		Parent = layer,
	})
	Art.apply(groove, "fx_cut_groove_c")
	if not whole then
		local rectW = math.clamp(math.round(GROOVE_H * w / h), 8, 960)
		groove.ImageRectOffset = Vector2.new(math.round((GROOVE_W - rectW) / 2), 0)
		groove.ImageRectSize = Vector2.new(rectW, GROOVE_H)
	end
end

-- `dough` is the made pizza's outline S (Scoring.footprint); omitted, the full round crust.
-- `tint` recolours the groove (the red flash of a cut that did not go all the way through).
function Widgets.drawCut(layer: Frame, line: any, transparency: number?, dough: any?, tint: Color3?)
	-- Nearly straight samples merge into one groove (CutStroke.runs, within 0.008 of the drawn
	-- line), so a steady stroke stays one groove; the groove art squashed into many short pieces
	-- reads as pale smears. The runs only grow forward, so the live groove never redraws earlier
	-- runs differently and the committed groove is the live one.
	for _, p in CutStroke.groovePieces(line, dough or Scoring.ROUND, GROOVE_HALF) do
		groovePiece(layer, p.ax, p.ay, p.bx, p.by, p.half, transparency, p.whole, tint)
	end
end

-- Reserved hint strip between the work surface and the tab bar: live text and, optionally, a
-- row of key icons with live labels. It never takes input and never sits over food, trays,
-- ovens, tickets or controls, because the layout gives it its own band. Text too long for the
-- band wraps to a second line before it would shrink; the chip then grows upward from the
-- band's foot.
-- The instruction banner (Lawson, 22 Dec 2026: the station instructions "feel small compared
-- with the level-up screen"; the UI plan's "mint banner with the step's picture"): the line
-- stands on the house kit's green strip (lvl_banner, the level-up's "UNLOCKED!" strip) with
-- the step's or the station's picture before it. Supplied art only; where the strip is not in
-- the place the line keeps Astra's hint chip (A21). The picture gives way before the line
-- would wrap.
export type HintStrip = { frame: Frame, set: (HintStrip, string?, { { icon: string, text: string } }?, string?) -> () }

-- Text bounds by font, size, wrap width and text; hint lines repeat, so each is measured once.
local textBounds: { [string]: Vector2 } = {}
local function measure(text: string, font: Font, size: number, width: number): Vector2
	local key = string.format("%s|%s|%d|%d|%s", font.Family, font.Weight.Name, size, width, text)
	local b = textBounds[key]
	if b == nil then
		local params = Instance.new("GetTextBoundsParams")
		params.Text = text
		params.Font = font
		params.Size = size
		params.Width = width
		local ok, bounds = pcall(TextService.GetTextBoundsAsync, TextService, params)
		if not ok then
			return Vector2.zero
		end
		b = bounds
		textBounds[key] = bounds
	end
	return b :: Vector2
end

function Widgets.hintStrip(width: number, height: number, compact: boolean): HintStrip
	local kit = Art.has("lvl_banner")
	local meta = if kit then Assets.Meta.levelBanner else Assets.Meta.hintChip
	local chipArt = if kit then "lvl_banner" else "ui_hint_chip"
	local ink = if kit then Theme.Light.onGreen else C.ink
	Art.preload({ chipArt })
	local frame = Ui.new("Frame", { Name = "Hints", BackgroundTransparency = 1, Size = UDim2.fromOffset(width, height) })
	-- Side padding is the manifest's (16 / 24 px). Its 12 / 18 px top and bottom do not fit
	-- the reserved band (31 px on phones), so a single line is centred in the band instead.
	local padX = if compact then 16 else 24
	-- The line is the station's instruction, so on a wide screen it is as large as the band
	-- holds (Lawson, 22 Dec 2026: the instructions "feel small"): 27 px in the 54 px band of a
	-- 1920 x 1080 screen, never under 18, and no larger than keeps a long line on one row (an
	-- iPad's narrower station stays at 18). A phone's 31 px band holds the 16 px floor.
	local textSize = if compact then 16 else math.clamp(math.round(math.min(height * 0.5, width / 52)), 18, 28)
	-- A phone's line is tried at 18 px first and keeps it wherever it still stands on one row
	-- (Lawson, 23 Dec 2026: "check phone legibility"); a longer line falls back to the 16 px
	-- floor, so nothing wraps that did not wrap before. The 31 px band holds either.
	local sizes = if compact then { 18, textSize } else { textSize }
	local keyTextSize = if compact then 16 else math.clamp(textSize - 6, 16, 20)
	local iconSize = if compact then 24 else math.clamp(math.round(height * 0.7), 32, 40)
	local pictureSize = if compact then 22 else math.clamp(math.round(height * 0.74), 30, 44)
	local gap = if compact then 6 else 10
	local keyGap = 3
	local oneLineH = height - 4
	-- The kit strip is as thick as its height allows; its lip (the darker foot) is left under
	-- the line, so the words sit in the middle of the strip's face.
	local function sliceScale(w: number, h: number): number
		local s = math.min(w / meta.width, h / meta.height)
		return math.max(if kit then math.min(s, 1 / meta.scale) else s, 0.01)
	end
	local lip = if kit then math.round(meta.lip * meta.scale * sliceScale(width, oneLineH)) else 0
	local chip = Ui.new("ImageLabel", {
		Name = "Chip",
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = meta.slice,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -2),
		Size = UDim2.fromOffset(0, oneLineH),
		Visible = false,
		Parent = frame,
	}, {
		Ui.new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, gap),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Ui.new("UIPadding", { PaddingBottom = UDim.new(0, lip) }),
	})
	Art.apply(chip, chipArt)
	local picture = Ui.new("ImageLabel", {
		Name = "Picture",
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Fit,
		Size = UDim2.fromOffset(pictureSize, pictureSize),
		LayoutOrder = -1,
		Visible = false,
		Parent = chip,
	})
	local label = Ui.text({
		FontFace = Theme.Font.display,
		TextSize = textSize,
		TextWrapped = true,
		TextColor3 = ink,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromOffset(0, oneLineH),
		LayoutOrder = 0,
		Parent = chip,
	})
	local keys: { Frame } = {}
	local shown = ""
	local popped = ""
	local pictured = ""
	local function showKeys(entries: { { icon: string, text: string } })
		for i, e in entries do
			local key = keys[i]
			if not key then
				key = Ui.new("Frame", { BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, iconSize), LayoutOrder = i, Parent = chip }, {
					Ui.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, keyGap), SortOrder = Enum.SortOrder.LayoutOrder }),
					Ui.new("ImageLabel", { Name = "Icon", BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, Size = UDim2.fromOffset(iconSize, iconSize), LayoutOrder = 1 }),
					Ui.text({ Name = "Text", FontFace = Theme.Font.bodyBold, TextSize = keyTextSize, TextColor3 = ink, TextWrapped = false, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, iconSize), LayoutOrder = 2 }),
				})
				keys[i] = key
			end
			key.Visible = true
			if key:GetAttribute("Icon") ~= e.icon then
				key:SetAttribute("Icon", e.icon)
				Art.apply(key:FindFirstChild("Icon") :: ImageLabel, e.icon)
			end
			(key:FindFirstChild("Text") :: TextLabel).Text = e.text
		end
		for i = #entries + 1, #keys do
			keys[i].Visible = false
		end
	end
	-- Measures the line and keys (measuring can yield), then shows them on a chip sized to fit.
	local function fit(signature: string, text: string, entries: { { icon: string, text: string } }, art: string?)
		local items = #entries + (if text ~= "" then 1 else 0)
		local contentW = math.max(items - 1, 0) * gap
		for _, e in entries do
			contentW += iconSize + keyGap + math.ceil(measure(e.text, Theme.Font.bodyBold, keyTextSize, 100000).X)
		end
		local textW, textH, lineH = 0, 0, 0
		local size = textSize
		local one = Vector2.zero
		if text ~= "" then
			for _, s in sizes do
				size = s
				one = measure(text, Theme.Font.display, s, 100000)
				if contentW + one.X <= width - 8 - padX * 2 then
					break
				end
			end
		end
		-- The picture, where the line and the keys still stand on one row beside it.
		local withPicture = art ~= nil and Art.has(art) and contentW + one.X + pictureSize + gap <= width - 8 - padX * 2
		if withPicture then
			contentW += pictureSize + gap
		end
		if text ~= "" then
			lineH = math.ceil(one.Y)
			local room = math.floor(width - 8 - padX * 2 - contentW)
			if one.X <= room then
				textW, textH = math.ceil(one.X), lineH
			else
				textW, textH = room, math.ceil(measure(text, Theme.Font.display, size, room).Y)
			end
		end
		if signature ~= shown then
			return
		end
		label.Text = text
		label.TextSize = size
		label.Visible = text ~= ""
		label.Size = UDim2.fromOffset(textW, textH)
		picture.Visible = withPicture
		if withPicture and art and art ~= pictured then
			pictured = art
			Art.apply(picture, art)
		end
		showKeys(entries)
		local w = contentW + textW + padX * 2
		local h = math.max(oneLineH, textH + (oneLineH - lineH))
		chip.Size = UDim2.fromOffset(w, h)
		chip.SliceScale = sliceScale(w, h)
		-- A new line pops once, so the eye finds it (never under reduced motion).
		if text ~= "" and text ~= popped and not Motion.reduced() then
			Motion.pop(Motion.scale(chip), 0.9, 1.06, 0.26)
		end
		popped = text
		chip.Visible = true
	end
	local strip: HintStrip
	strip = {
		frame = frame,
		set = function(_s: HintStrip, text: string?, legend: { { icon: string, text: string } }?, art: string?)
			local entries = legend or {}
			local line = text or ""
			local parts = { line, art or "" }
			for _, e in entries do
				table.insert(parts, e.icon .. "=" .. e.text)
			end
			local signature = table.concat(parts, "|")
			if signature == shown then
				return
			end
			shown = signature
			if line == "" and #entries == 0 then
				chip.Visible = false
				popped = ""
			else
				task.spawn(fit, signature, line, entries, art)
			end
		end,
	}
	return strip
end

------------------------------------------------------------------------------------------
-- Dialogue bubble (A23): Astra's bubble body, nine-sliced, with her tail as a separate image
-- in front of it, so stretching the body never stretches the tail. The tail scales with the
-- body, overlaps its lower border by 26 source px (its open cream top covers the border),
-- points down and stays on the straight part of the bottom edge. Nothing here clips, and the
-- container has no fill. Live text wraps at the width given and the body grows to fit it.
-- opts: icon, an art name shown before the line (a customer's mood face); textSize, the
-- line's size (16 by default, the phone's floor).

export type SpeechBubble = {
	frame: Frame,
	set: (SpeechBubble, string, number?) -> (),
	tip: (SpeechBubble) -> Vector2,
}
export type SpeechOptions = { icon: string?, textSize: number? }

local function speechMetrics(compact: boolean, opts: SpeechOptions?): (number, number, number, number, number)
	local o = opts or {}
	-- Manifest's recommended content padding (phone 16 / 12, desktop 24 / 18).
	local padX, padY = if compact then 16 else 24, if compact then 12 else 18
	local textSize = o.textSize or 16
	local iconSize = if o.icon then (if compact then 24 else 32) else 0
	local iconGap = if o.icon then (if compact then 6 else 10) else 0
	return padX, padY, textSize, iconSize, iconGap
end

-- A bubble's likely height for `lines` lines at `width`, and how close to its sides the tail's
-- point can come (for placing it before its line is measured).
function Widgets.speechBubbleEstimate(width: number, lines: number, compact: boolean, opts: SpeechOptions?): (number, number)
	local bm, tm = Assets.Meta.speechBubble, Assets.Meta.speechTail
	local _, padY, textSize, iconSize = speechMetrics(compact, opts)
	local h = math.max(lines * math.ceil(textSize * 1.4), iconSize) + padY * 2
	local sc = math.min(width / bm.width, h / bm.height)
	return math.ceil(h - tm.overlap * sc + tm.height * sc), bm.slice.Min.X * sc + (tm.width / 2 - 8) * sc
end

function Widgets.speechBubble(maxWidth: number, compact: boolean, opts: SpeechOptions?): SpeechBubble
	local bm, tm = Assets.Meta.speechBubble, Assets.Meta.speechTail
	Art.preload({ "ui_speech_bubble", "ui_speech_tail" })
	local padX, padY, textSize, iconSize, iconGap = speechMetrics(compact, opts)
	local lead = iconSize + iconGap
	local frame = Ui.new("Frame", { Name = "Speech", BackgroundTransparency = 1, Size = UDim2.fromOffset(maxWidth, 0) })
	local body = Ui.new("ImageLabel", {
		Name = "Body",
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = bm.slice,
		ZIndex = 1,
		Parent = frame,
	})
	Art.apply(body, "ui_speech_bubble")
	local tail = Ui.new("ImageLabel", {
		Name = "Tail",
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Fit,
		AnchorPoint = Vector2.new(0.5, 0),
		ZIndex = 2,
		Parent = frame,
	})
	Art.apply(tail, "ui_speech_tail")
	local label = Ui.text({
		FontFace = Theme.Font.bodySemi,
		TextSize = textSize,
		TextWrapped = true,
		TextColor3 = C.ink,
		TextXAlignment = if lead > 0 then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(padX + lead, padY),
		ZIndex = 3,
		Parent = body,
	})
	local icon: ImageLabel? = nil
	if opts and opts.icon then
		icon = Ui.new("ImageLabel", {
			Name = "Icon",
			BackgroundTransparency = 1,
			ScaleType = Enum.ScaleType.Fit,
			Size = UDim2.fromOffset(iconSize, iconSize),
			Position = UDim2.fromOffset(padX, padY),
			ZIndex = 3,
			Parent = body,
		})
		Art.apply(icon :: ImageLabel, opts.icon)
	end
	local tipAt = Vector2.zero
	local shown = ""
	local bubble: SpeechBubble
	-- along: the tail's place on the bottom edge, 0 (left) to 1 (right); default the middle.
	local function fit(text: string, along: number)
		local key = text .. "|" .. along
		local bounds = measure(text, Theme.Font.bodySemi, textSize, maxWidth - padX * 2 - lead)
		if key ~= shown then
			return
		end
		label.Text = text
		local tw, th = math.ceil(bounds.X), math.ceil(bounds.Y)
		local inner = math.max(th, iconSize)
		local w, h = tw + lead + padX * 2, inner + padY * 2
		-- The line and the face both centred on the body's height.
		label.Position = UDim2.fromOffset(padX + lead, padY + math.floor((inner - th) / 2))
		if icon then
			icon.Position = UDim2.fromOffset(padX, padY + math.floor((inner - iconSize) / 2))
		end
		local sc = math.min(w / bm.width, h / bm.height)
		body.Size = UDim2.fromOffset(w, h)
		body.SliceScale = sc
		label.Size = UDim2.fromOffset(tw, th)
		-- The straight run of the bottom edge lies inside the slice's side margins; the tail's
		-- drawn width (8-120 of its 128 px) stays within it.
		local half = (tm.width / 2 - 8) * sc
		local lo, hi = bm.slice.Min.X * sc + half, w - (bm.width - bm.slice.Max.X) * sc - half
		local x = if hi > lo then lo + (hi - lo) * math.clamp(along, 0, 1) else w / 2
		local top = h - tm.overlap * sc
		tail.Size = UDim2.fromOffset(tm.width * sc, tm.height * sc)
		tail.Position = UDim2.fromOffset(x, top)
		-- The tail's point is the bottom of its drawn body (row 48 of 64).
		tipAt = Vector2.new(x, top + 48 * sc)
		frame.Size = UDim2.fromOffset(w, math.ceil(top + tm.height * sc))
	end
	bubble = {
		frame = frame,
		set = function(_b: SpeechBubble, text: string, along: number?)
			local a = along or 0.5
			shown = text .. "|" .. a
			task.spawn(fit, text, a)
		end,
		-- Where the tail points, from the frame's top left, for placing it over a speaker.
		tip = function(_b: SpeechBubble): Vector2
			return tipAt
		end,
	}
	return bubble
end

------------------------------------------------------------------------------------------
-- The house pieces (STYLE.md): chunky lettering, thick nine-sliced pieces and the fading of a
-- whole piece. First used by the level-up card; every screen builds its titles, stamps and
-- panels with these.

-- A line's width at a size, in the layer's own units, from the engine when it has measured it.
-- The engine measures in screen px: the scratch label's Unit attribute is how many of those one
-- unit of the layer is (a layer may be drawn larger on tall screens). `guess` is used when the
-- engine has no answer yet.
function Widgets.textWidth(scratch: TextLabel, text: string, font: Font, size: number, guess: number?): number
	scratch.FontFace = font
	scratch.TextSize = size
	scratch.Text = text
	local w = scratch.TextBounds.X / (scratch:GetAttribute("Unit") or 1)
	if w <= 0 then
		w = guess or (#text * size * 0.6)
	end
	return math.ceil(w)
end

-- Waits for the house faces, `most` seconds at the longest. Until a face has come its lines are
-- measured in the engine's own, and lettering set by those widths stays wrong for good: on a
-- player's first visit the letter's title read "PIZZERIAUNLOCKED!".
function Widgets.loadFonts(most: number)
	local left = 0
	for _, face in Theme.Font :: { [string]: Font } do
		left += 1
		task.spawn(function()
			pcall(function()
				local params = Instance.new("GetTextBoundsParams")
				params.Text, params.Font, params.Size, params.Width = "Pete", face, 40, 1000
				TextService:GetTextBoundsAsync(params)
			end)
			left -= 1
		end)
	end
	local from = os.clock()
	repeat
		task.wait()
	until left == 0 or os.clock() - from >= most
end

-- A hidden label to measure with, on `layer`; its Unit is the product of the scales above it.
function Widgets.scratch(layer: GuiObject): TextLabel
	local label = Ui.text({ Name = "Measure", Visible = false, TextWrapped = false, Size = UDim2.fromOffset(4000, 200), Parent = layer })
	label:SetAttribute("AuditSkip", true)
	local unit = 1
	local above: Instance? = layer.Parent
	while above and not above:IsA("LayerCollector") do
		local scale = above:FindFirstChildOfClass("UIScale")
		if scale then
			unit *= scale.Scale
		end
		above = above.Parent
	end
	label:SetAttribute("Unit", unit)
	return label
end

-- A text outline as a share of the text's size, so it keeps its weight on every screen and
-- under a layer's scale.
function Widgets.outline(colour: Color3, share: number, size: number): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = colour
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	local scaled = pcall(function()
		(stroke :: any).StrokeSizingMode = (Enum :: any).StrokeSizingMode.ScaledSize
	end)
	stroke.Thickness = if scaled then share else math.max(1, share * size)
	return stroke
end

-- Chunky lettering in live text (Theme.Lettering): the face (tinted top to bottom, outlined)
-- stands on a darker side `depth` below it, itself outlined. Anchored on its middle; w and h
-- are its size in the layer's units. Text scales and turns; it never squashes.
export type Lettering = { root: Frame, w: number, h: number, glyph: number }

function Widgets.lettering(scratch: TextLabel, text: string, size: number, style: Theme.LetterStyle, name: string): Lettering
	local font = Theme.Font.display
	local pad = math.ceil(size * style.stroke) + 2
	local depth = math.max(1, math.round(size * style.depth))
	local glyph = Widgets.textWidth(scratch, text, font, size)
	local w = glyph + 2 * pad
	local h = math.ceil(size * 1.3) + depth
	local root = Ui.new("Frame", { Name = name, BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(w, h) })
	local function layer(layerName: string, colour: Color3, dy: number, z: number): TextLabel
		return Ui.text({
			Name = layerName,
			Text = text,
			FontFace = font,
			TextSize = size,
			TextColor3 = colour,
			TextWrapped = false,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextYAlignment = Enum.TextYAlignment.Center,
			Position = UDim2.fromOffset(0, dy),
			Size = UDim2.new(1, 0, 1, -depth),
			ZIndex = z,
			Parent = root,
		})
	end
	local under = layer("Under", style.outline, depth, 1)
	Widgets.outline(style.outline, style.stroke, size).Parent = under
	local side = layer("Side", style.side, depth, 2)
	local face = layer("Face", C.white, 0, 3)
	Widgets.outline(style.outline, style.stroke, size).Parent = face
	Ui.new("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, style.top),
			ColorSequenceKeypoint.new(0.5, style.top),
			ColorSequenceKeypoint.new(1, style.bottom),
		}),
		Parent = face,
	})
	-- Layout checks read the face only: the layers under it are the same word.
	under:SetAttribute("AuditSkip", true)
	side:SetAttribute("AuditSkip", true)
	return { root = root, w = w, h = h, glyph = glyph }
end

-- A thick nine-sliced piece (panel, card, strip, pill): `meta` is its entry in Assets.Meta
-- (slice in the file's px, scale = file px per px of the approved picture), `s` the screen's
-- scale against the picture.
function Widgets.piece(name: string, art: string, meta: any, s: number, props: { [string]: any }): ImageLabel
	props.Name = name
	props.BackgroundTransparency = 1
	props.ScaleType = Enum.ScaleType.Slice
	props.SliceCenter = meta.slice
	props.SliceScale = s / meta.scale
	local image = Ui.new("ImageLabel", props)
	Art.apply(image, art)
	return image
end

-- Everything under `root` that can fade, with the transparency it rests at, so a whole piece
-- can be shown at a level of light: Widgets.setLevel(parts, 1) at rest, 0 gone.
export type Parts = { { inst: Instance, prop: string, rest: number } }

function Widgets.parts(root: Instance, skip: { Instance }?): Parts
	local parts: Parts = {}
	local skipped: { [Instance]: boolean } = {}
	for _, inst in skip or {} do
		skipped[inst] = true
	end
	local function walk(inst: Instance)
		if skipped[inst] then
			return
		end
		if inst:IsA("GuiObject") and inst.BackgroundTransparency < 1 then
			table.insert(parts, { inst = inst, prop = "BackgroundTransparency", rest = inst.BackgroundTransparency })
		end
		if inst:IsA("ImageLabel") then
			table.insert(parts, { inst = inst, prop = "ImageTransparency", rest = inst.ImageTransparency })
		elseif inst:IsA("TextLabel") then
			table.insert(parts, { inst = inst, prop = "TextTransparency", rest = inst.TextTransparency })
		elseif inst:IsA("UIStroke") then
			table.insert(parts, { inst = inst, prop = "Transparency", rest = inst.Transparency })
		end
		for _, child in inst:GetChildren() do
			walk(child)
		end
	end
	walk(root)
	return parts
end

function Widgets.setLevel(parts: Parts, e: number)
	for _, part in parts do
		(part.inst :: any)[part.prop] = 1 + (part.rest - 1) * e
	end
end

function Widgets.tweenIn(frame: GuiObject, offsetX: number)
	-- Visual only: the frame is fully interactive from the first frame of the slide.
	local target = frame.Position
	frame.Position = target + UDim2.fromOffset(offsetX, 0)
	TweenService:Create(frame, TweenInfo.new(Theme.Motion.station, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = target }):Play()
end

return Widgets
