--!strict
-- The flour scoop when nobody holds it (Lawson, 28 Dec 2026: "The flour step says to pick up a
-- scoop, but there isn't a scoop visible until I click the flour ... could the scoop be visible
-- beforehand"). It lies in the crock's flour with its handle over the rim, true to size: the one
-- picture the hand carries (tool_flour_scoop), so what "Pick up the scoop" names is there to be
-- picked up. Taken, it swings up into the hand; let go, it glides back and settles in the flour.
-- While it is what the step waits for, it lifts and rocks now and then. Presentation only: the
-- crock is still the button, and the flour, its drag and its grade are untouched. Reduced
-- motion: it is simply in one place or the other.
--
-- Supplied art: tool_flour_scoop, fx_contact_shadow (its shadows), fx_flour_puff_sheet (the puff
-- as it leaves the flour and settles back in it).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Art = require(ReplicatedStorage.Shared.Art)
local Assets = require(ReplicatedStorage.Shared.Assets)
local Motion = require(script.Parent.Motion)
local MotionPlan = require(script.Parent.MotionPlan)
local StationLayout = require(script.Parent.StationLayout)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)

local ScoopRest = {}

local SCOOP = "tool_flour_scoop"
local SHADOW = "fx_contact_shadow"
local PUFF = "fx_flour_puff_sheet"

-- Seconds and shares; proposals, tuned by eye.
ScoopRest.T = {
	pick = 0.16, -- into the hand
	home = 0.32, -- back to the crock
	arc = 0.3, -- how high it swings on the way back, of its picture
	settle = 0.42, -- sinking in and coming to rest
	wait = 1.1, -- the first nudge comes this long after the step starts waiting for it
	every = 3.2,
	nudge = 0.9,
	rise = 0.15, -- a nudge's lift, of its picture
	rock = 13, -- and its wag, degrees
	swell = 0.1,
}

export type Scoop = {
	hold: (Scoop, x: number, y: number) -> (),
	letGo: (Scoop, glide: boolean) -> (),
	sync: (Scoop, shown: boolean, transparency: number) -> (),
	tick: (Scoop, now: number, wanted: boolean) -> (),
	holder: Frame,
	give: number, -- the crock's scale as the scoop drops into it (1 at rest); its owner applies it
}

-- crock: the crock's button, `side` its picture's drawn side; at: its middle in the layer the
-- hand's scoop is placed in; scoop: the hand's picture, `canvas` px square.
function ScoopRest.new(o: { crock: GuiObject, side: number, at: Vector2, scoop: ImageLabel, canvas: number }): Scoop
	local T = ScoopRest.T
	local canvas, scoop = o.canvas, o.scoop
	local R = StationLayout.scoopRest(o.side, canvas)
	local contact = StationLayout.SCOOP_CONTACT
	local function middle(x: number, y: number, tilt: number): (number, number)
		return StationLayout.toolCentre(x, y, canvas, canvas, contact.x, contact.y, tilt)
	end

	-- The resting scoop is the crock's own, so it swells with the crock's cue and comes in with it.
	local holder = Ui.new("Frame", { Name = "ScoopRest", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(0, 0), ZIndex = 2, Parent = o.crock })
	local shades: { { image: ImageLabel, x: number, y: number, dark: number } } = {}
	-- A soft shadow `long` by `wide` px whose middle is `down` its canvas, thrown down and right.
	local function shade(down: number, long: number, wide: number, dark: number)
		if not Art.has(SHADOW) then
			return
		end
		local m = Assets.Meta.fxShadow
		local dx, dy = 0, (down - 0.5) * canvas
		local a = math.rad(R.tilt)
		local cx, cy = middle(R.x, R.y, R.tilt)
		local x, y = cx - dy * math.sin(a) + dx, cy + dy * math.cos(a)
		local image = Ui.new("ImageLabel", { Name = "Shade", BackgroundTransparency = 1, ImageColor3 = Theme.Light.shadow, ImageTransparency = 1 - dark, ScaleType = Enum.ScaleType.Stretch, AnchorPoint = Vector2.new(0.5, 0.5), Rotation = 90 + R.tilt, Size = UDim2.fromOffset(long / m.wide, wide / m.tall), ZIndex = 1, Parent = holder })
		Art.apply(image, SHADOW)
		table.insert(shades, { image = image, x = x, y = y, dark = dark })
	end
	shade(0.36, canvas * 0.62, canvas * 0.6, 0.34)
	shade(0.76, canvas * 0.42, canvas * 0.24, 0.42)
	local rest = Ui.new("ImageLabel", { Name = "Scoop", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(canvas, canvas), Rotation = R.tilt, ZIndex = 3, Parent = holder })
	Art.apply(rest, SCOOP)
	local restScale, handScale = Motion.scale(rest), Motion.scale(scoop)
	local puff: ImageLabel? = nil
	if Art.has(PUFF) then
		local m = Assets.Meta.fxPuff
		-- Behind the scoop, wide enough to burst out all round its bowl and low enough to stay
		-- clear of the gauge's card above the crock.
		local w = canvas * 1.28
		local image = Ui.new("ImageLabel", { Name = "Puff", BackgroundTransparency = 1, ImageColor3 = Theme.Colour.paper:Lerp(Theme.Colour.white, 0.6), ImageTransparency = 1, ScaleType = Enum.ScaleType.Stretch, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(R.x, R.y - (m.ground - 0.62) * w * 4 / 3), Size = UDim2.fromOffset(w, w * 4 / 3), ZIndex = 2, Parent = holder })
		image.ImageRectSize = Vector2.new(m.width / m.cols, m.height / m.rows)
		Art.apply(image, PUFF)
		puff = image
	end

	local mode = "rest" -- "rest", "hand", "home"
	local moveKey, nudgeKey, puffKey = {}, {}, {}
	local px, py = 0, 0 -- the pointer, in the hand's layer
	-- Where the hand's scoop is drawn (its bowl) and how far it has turned to the hand's tilt;
	-- and the same as it was when it was last picked up.
	local atX, atY, atE = 0, 0, 0
	local fromX, fromY, fromE = 0, 0, 0
	local eased = 1
	local shown = true
	local waiting: number? = nil

	-- The resting scoop lifted by `up` (0 on the flour, 1 at the top of a nudge), rocked by `turn`.
	local function lay(up: number, turn: number)
		local tilt = R.tilt + turn
		local x, y = middle(R.x, R.y, tilt)
		rest.Position = UDim2.fromOffset(x, y - T.rise * canvas * up)
		rest.Rotation = tilt
		restScale.Scale = 1 + T.swell * up
		for _, s in shades do
			local off = canvas * (0.03 + 0.05 * up)
			s.image.Position = UDim2.fromOffset(s.x + off * 0.5, s.y + off)
			s.image.ImageTransparency = 1 - s.dark * (1 - 0.35 * up)
		end
	end
	lay(0, 0)

	local function dust()
		local image = puff
		if not image or Motion.reduced() then
			return
		end
		local m = Assets.Meta.fxPuff
		image.ImageTransparency = 0.15
		Motion.run(puffKey, m.frame * (m.frames - 1), function(p: number)
			local frame = math.min(m.frames - 1, math.floor(p * (m.frames - 1)) + 1)
			image.ImageRectOffset = Vector2.new((frame % m.cols) * m.width / m.cols, (frame // m.cols) * m.height / m.rows)
		end, function()
			image.ImageTransparency = 1
		end)
	end

	-- The parts at rest are the scoop and its shadows; the puff stays with the crock. `near`: how
	-- close a scoop on its way home is (its shadow gathers under it as it comes down).
	local function restVisible(on: boolean, near: number?)
		rest.Visible = on
		for _, s in shades do
			s.image.Visible = on or near ~= nil
			if near then
				local off = canvas * (0.03 + 0.12 * (1 - near))
				s.image.Position = UDim2.fromOffset(s.x + off * 0.5, s.y + off)
				s.image.ImageTransparency = 1 - s.dark * near * near
			end
		end
	end

	-- The hand's scoop with its bowl at (x, y), `e` of the way from its rest's turn to the hand's.
	local function draw(x: number, y: number, e: number)
		local tilt = R.tilt + (StationLayout.SCOOP_TILT - R.tilt) * e
		local cx, cy = middle(x, y, tilt)
		scoop.Position = UDim2.fromOffset(cx, cy)
		scoop.Rotation = tilt
		atX, atY, atE = x, y, e
	end
	-- In the hand: all the way to the pointer once the pick-up has played.
	local function carry()
		draw(fromX + (px - fromX) * eased, fromY + (py - fromY) * eased, fromE + (1 - fromE) * eased)
	end

	local self = {} :: Scoop
	self.holder = holder
	self.give = 1
	local function settled(land: boolean)
		mode = "rest"
		waiting = nil
		scoop.Visible = false
		handScale.Scale = 1
		restVisible(true)
		lay(0, 0)
		if land then
			-- It sinks into the flour, comes back up a little and is still.
			-- The crock gives under it.
			Motion.run(restScale, T.settle, function(p: number)
				local dip = math.sin(2.5 * math.pi * p) * (1 - p) ^ 2
				restScale.Scale = 1 - 0.13 * dip
				self.give = 1 - 0.05 * dip
			end)
			dust()
		end
	end

	function self.hold(_s: Scoop, x: number, y: number)
		px, py = x, y
		if mode ~= "hand" then
			-- From wherever it is: its place in the crock, or on its way back there.
			if mode == "home" then
				fromX, fromY, fromE = atX, atY, atE
			else
				fromX, fromY, fromE = o.at.X + R.x, o.at.Y + R.y, 0
			end
			Motion.stop(moveKey, false)
			Motion.stop(nudgeKey, false)
			Motion.stop(restScale, false)
			self.give = 1
			mode = "hand"
			restVisible(false)
			lay(0, 0)
			if Motion.reduced() then
				eased = 1
			else
				eased = 0
				Motion.pop(handScale, 1, 1.16, 0.28)
				dust()
				Motion.run(moveKey, T.pick, function(p: number)
					eased = MotionPlan.easeOut(p)
					carry()
				end)
			end
		end
		scoop.Visible = true
		carry()
	end
	function self.letGo(_s: Scoop, glide: boolean)
		if mode ~= "hand" then
			return
		end
		Motion.stop(moveKey, false)
		Motion.stop(handScale, false)
		handScale.Scale = 1
		if not glide or not shown or Motion.reduced() then
			settled(false)
			return
		end
		mode = "home"
		local ax, ay, ae = atX, atY, atE
		local bx, by = o.at.X + R.x, o.at.Y + R.y
		Motion.run(moveKey, T.home, function(p: number)
			local e = MotionPlan.easeInOut(p)
			handScale.Scale = 1 + 0.14 * math.sin(math.pi * p)
			restVisible(false, e)
			draw(ax + (bx - ax) * e, ay + (by - ay) * e - T.arc * canvas * math.sin(math.pi * p), ae * (1 - e))
		end, function()
			settled(true)
		end)
	end
	function self.sync(_s: Scoop, on: boolean, transparency: number)
		shown = on
		if not on and mode == "home" then
			Motion.stop(moveKey, false)
			settled(false)
		end
		rest.ImageTransparency = transparency
	end
	-- `wanted`: the step is waiting for the scoop to be picked up.
	function self.tick(_s: Scoop, now: number, wanted: boolean)
		if not wanted or mode ~= "rest" or not shown or Motion.reduced() then
			waiting = nil
			return
		end
		local due = waiting
		if not due then
			waiting = now + T.wait
		elseif now >= due then
			waiting = now + T.every
			Motion.run(nudgeKey, T.nudge, function(p: number)
				-- Up quickly, a wag either way while it is up, down softly.
				local up = math.sin(math.pi * p ^ 0.7)
				lay(up, T.rock * math.sin(p * 4 * math.pi) * up)
			end, function()
				lay(0, 0)
			end)
		end
	end
	return self
end

return ScoopRest
