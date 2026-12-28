--!strict
-- The counter restoration, as the player sees and does it: the camera settles on the worn
-- counter, the board comes off its two screws in the hand, and the rust goes where the sponge
-- goes. Local to this client and presentation only: buying the counter, owning it and the
-- +10% patience are the server's, and nothing here can change them. Whatever happens in here
-- (skip, an error, a missing piece) ends on the same counter.
--
-- In order: the board, the three cabinets, one wipe over what is left, and the celebration
-- (RestoreReveal). CounterMoment starts it from the purchase. On a device that cannot make the
-- pieces or the paint the counter is restored by the light alone; the celebration is the same.
--
-- What is supplied art and what is a stand-in:
--  * the counter, the board, the screws and every colour on them: the approved worn model and
--    the approved clean model, as uploaded. Cleaning mixes those two pictures and draws nothing.
--  * the sponge, the foam, the bubbles, the rust flakes and the wood chips: DECLARED STAND-INS,
--    plain rounded shapes in the house colours, until Astra supplies them.
--
-- The numbers live in RestorePlan; the look in Theme; the feel in MotionPlan.

local AssetService = game:GetService("AssetService")
local EncodingService = game:GetService("EncodingService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage.Shared
local Data = require(Shared.RestorePaintData)
local Motion = require(script.Parent.Motion)
local MotionPlan = require(script.Parent.MotionPlan)
local RestoreKit = require(script.Parent.RestoreKit)
local RestorePaint = require(script.Parent.RestorePaint)
local RestorePlan = require(script.Parent.RestorePlan)
local RestoreReveal = require(script.Parent.RestoreReveal)
local Shine = require(script.Parent.Shine)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)
local Widgets = require(script.Parent.Widgets)

local CounterRestore = {}

local T = RestorePlan.T
local SCRUB = RestorePlan.SCRUB
-- The restored front waits all but invisible, never at 1: Roblox fetches a SurfaceAppearance's maps
-- only once the part is drawn (PreloadAsync skips them), and shown cold it stood grey for 0.28 s
-- (Lawson, 28 Dec 2026). WARM is how long it must have been drawn before it may take over.
local FAINT = 0.98
local WARM = 1.0 -- s
-- The stand-ins' colours, all from the kit.
local LOOK = {
	foam = Theme.Colour.white,
	bubble = Theme.Colour.white,
	rust = Theme.Colour.tomato,
	chip = Theme.Colour.oven,
	spongeTop = Theme.Lettering.number.top,
	spongeEdge = Theme.Lettering.number.bottom,
	spongeLine = Theme.Lettering.number.outline,
	spongeBase = Theme.Lettering.stamp.outline,
	spongePore = Theme.Lettering.number.side,
}

export type Options = {
	counter: MeshPart, -- the worn counter standing in the room
	clean: MeshPart, -- the clean counter (its picture is read; it is not moved or changed)
	gui: Instance, -- where the restoration's own ScreenGui goes
	zones: { string }?, -- which cabinets are scrubbed ("left", "centre", "right"); all when absent
	studioMap: boolean?, -- read the paint map from the meshes in the place (RestoreKit.paintMap) even when the packed data is there
	hold: boolean?, -- make the scene out of sight and wait for session.show()
	plain: boolean?, -- leave out the hands-on part, as on a device without the mesh and image tools (for the checks)
	pictureLimit: number?, -- paint on a picture at most this many pixels a side (the uploaded worn picture is 2048)
	percent: number?, -- the patience bonus the ending card shows; 10 unless given
	onDone: ((skipped: boolean) -> ())?,
	stay: boolean?, -- keep the finished scene up after onDone (the proof), until destroy()
}

local function decode(): buffer
	local packed = EncodingService:Base64Decode(buffer.fromstring(Data.blob))
	return EncodingService:DecompressBuffer(packed, Enum.CompressionAlgorithm.Zstd)
end

local function pixelsOf(content: Content): (EditableImage?, buffer?, number)
	local ok, image = pcall(function()
		return AssetService:CreateEditableImageAsync(content)
	end)
	if not ok or not image then
		return nil, nil, 0
	end
	return image, image:ReadPixelsBuffer(Vector2.zero, image.Size), image.Size.X
end

function CounterRestore.start(o: Options): any
	local camera = workspace.CurrentCamera
	local counter = o.counter
	local cf = counter.CFrame
	local scale = counter.Size.X / counter.MeshSize.X -- studs for one metre of the model
	local self: any = { phase = "prepare", stats = {}, done = false }
	local cleanup: { () -> () } = {}
	local reduced = Motion.reduced()

	-- ------------------------------------------------------------------ the gui
	local gui = Ui.new("ScreenGui", { Name = "CounterRestore", ResetOnSpawn = false, DisplayOrder = 60, ClipToDeviceSafeArea = false, SafeAreaCompatibility = Enum.SafeAreaCompatibility.None, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = o.gui })
	local root = Ui.new("Frame", { Name = "Root", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = gui })
	-- Everything under the restoration is covered: no press reaches a button below it.
	local catcher = Ui.new("TextButton", { Name = "Catcher", Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 1, Parent = root })
	local fxLayer = Ui.new("Frame", { Name = "Fx", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 2, Parent = root })
	local toolLayer = Ui.new("Frame", { Name = "Tool", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 3, Parent = root })
	local wordLayer = Ui.new("Frame", { Name = "Words", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 4, Parent = root })
	local scratch = Widgets.scratch(wordLayer)
	RestoreReveal.warm(wordLayer)
	-- On this side of the counter the room has no floor: a warm band grounds the counter and carries the buttons.
	local floor = Ui.new("Frame", { Name = "Floor", BackgroundColor3 = Theme.Light.warmRoom, BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, -200, 1, 0), Size = UDim2.new(1, 400, 0, 0), ZIndex = 1, Parent = root })
	Ui.new("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.35, 0.3), NumberSequenceKeypoint.new(1, 0.12) }), Parent = floor })
	-- And on past the safe area to the screen's own edge (a phone's home bar).
	Ui.new("Frame", { Name = "FloorBelow", BackgroundColor3 = Theme.Light.warmRoom, BackgroundTransparency = 0.12, BorderSizePixel = 0, Position = UDim2.new(0, -200, 1, 0), Size = UDim2.new(1, 400, 0, 200), ZIndex = 1, Parent = root })

	-- ------------------------------------------------------------------ the counter in view
	local zFace = -0.46 * scale -- the cabinet fronts, in the counter's own space
	local zones: { RestorePlan.Zone } = {}
	for _, z in Data.zones do
		if not o.zones or table.find(o.zones, z.name) then
			table.insert(zones, z)
		end
	end
	local right: RestorePlan.Zone = Data.zones[#Data.zones]
	for _, z in Data.zones do
		if z.name == "right" then
			right = z
		end
	end

	local function local2(p: Vector3): Vector2
		local s = camera:WorldToScreenPoint(p)
		return Vector2.new(s.X, s.Y) - root.AbsolutePosition
	end
	local function screenOf(u: number, v: number, z: number?): Vector2
		return local2(cf * Vector3.new(-u * scale, v * scale, z or zFace))
	end
	local function faceOf(at: Vector2): (number, number)
		local ray = camera:ScreenPointToRay(at.X + root.AbsolutePosition.X, at.Y + root.AbsolutePosition.Y)
		local origin = cf:PointToObjectSpace(ray.Origin)
		local dir = cf:VectorToObjectSpace(ray.Direction)
		local t = (zFace - origin.Z) / dir.Z
		local p = origin + dir * t
		return -p.X / scale, p.Y / scale
	end

	-- The camera: from where the room has it to the counter's front.
	local cf0, fov0 = camera.CFrame, camera.FieldOfView
	local cf1, fov1 = cf0, fov0
	local perMetre = 100 -- screen px for a metre of the counter's front, once the camera has settled
	local crown = math.huge -- where the worktop's far edge is then, in the gui's own px
	local function aim()
		local size = counter.Size
		local view = camera.ViewportSize
		local eye = Vector3.new(cf.Position.X, cf0.Position.Y, cf0.Position.Z)
		local front = cf * Vector3.new(0, size.Y * (0.5 - RestorePlan.CAMERA.aimDown), -size.Z / 2)
		local back = (Vector3.new(front.X, 0, front.Z) - Vector3.new(eye.X, 0, eye.Z)).Magnitude
		cf1 = CFrame.lookAt(eye, front)
		fov1 = RestorePlan.fieldOfView(size.X, back, view.X / math.max(1, view.Y), RestorePlan.CAMERA.fill)
		perMetre = view.X * RestorePlan.CAMERA.fill / (size.X / scale)
		local function settled(p: Vector3): number
			local at = cf1:PointToObjectSpace(cf * p)
			return RestorePlan.screenY(-at.Y, -at.Z, view.Y, fov1)
		end
		-- The buttons stand under the counter, never on it.
		local buttons = if view.Y < 478 then 64 else 76
		cf1 *= CFrame.Angles(-RestorePlan.tilt(settled(Vector3.new(0, -size.Y / 2, -size.Z / 2)), view.Y - buttons, view.Y, fov1), 0, 0)
		crown = settled(Vector3.new(0, size.Y / 2, size.Z / 2)) - GuiService:GetGuiInset().Y
	end
	aim()

	-- ------------------------------------------------------------------ words
	local title: any = nil
	local hint = Ui.text({
		Name = "Hint",
		Text = "",
		FontFace = Theme.Font.bodyBold,
		TextColor3 = Theme.Colour.label,
		TextSize = Theme.Type.primary,
		TextXAlignment = Enum.TextXAlignment.Center,
		AnchorPoint = Vector2.new(0.5, 0),
		Size = UDim2.fromOffset(600, 24),
		Parent = wordLayer,
	})
	Widgets.outline(Theme.Colour.labelStroke, 0.12, Theme.Type.primary).Parent = hint
	-- The gui's own size once it has been laid out; the viewport's until then.
	local function viewSize(): Vector2
		local view = root.AbsoluteSize
		return if view.X > 0 and view.Y > 0 then view else camera.ViewportSize
	end
	-- still: put there again after a change of size, without its little jump.
	local said: { text: string, style: Theme.LetterStyle }? = nil
	local function say(text: string, style: Theme.LetterStyle, under: string, still: boolean?)
		said = { text = text, style = style }
		local view = viewSize()
		if title then
			title.root:Destroy()
		end
		local size = math.clamp(math.min(view.X * 0.062, view.Y * 0.085), 22, 88)
		local made = Widgets.lettering(scratch, text, math.round(size), style, "Title")
		local limit = view.X * 0.74
		if made.w > limit then
			made.root:Destroy()
			made = Widgets.lettering(scratch, text, math.max(18, math.floor(size * limit / made.w)), style, "Title")
		end
		-- The words and the pips under them stay clear of the worktop; on a low screen they go up
		-- beside the top bar (its own buttons are at the sides).
		local below = made.h / 2 + 26 + RestorePlan.pip(view.Y) * 1.2 + 6
		local y = math.max(made.h / 2 + 8, view.Y * 0.13)
		y = math.max(math.min(y, crown - below), made.h / 2 + 4 - GuiService:GetGuiInset().Y)
		made.root.Position = UDim2.fromOffset(view.X / 2, y)
		made.root.Rotation = -1.5
		made.root.Parent = wordLayer
		title = made
		hint.Text = under
		hint.TextSize = if view.Y < 420 then Theme.Type.primary else 20
		hint.Position = UDim2.fromOffset(view.X / 2, y + made.h / 2 + 2)
		local grow = Motion.scale(made.root)
		if reduced or still then
			grow.Scale = 1
		else
			local began = Motion.now()
			Motion.run(grow, 0.45, function(_p)
				grow.Scale = MotionPlan.sprung(Motion.now() - began, MotionPlan.SPRING.pop)
			end, function()
				grow.Scale = 1
			end)
		end
	end

	-- ------------------------------------------------------------------ the stand-in effects
	type Bit = { gui: Frame, born: number, life: number, x: number, y: number, dx: number, dy: number, r: number, kind: string, spin: number, pull: number }
	local bits: { Bit } = {}
	local spare: { [string]: { Frame } } = { foam = {}, bubble = {}, flake = {} }
	local rng = Random.new(7)
	local limit = if camera.ViewportSize.X < 900 then 70 else 150
	local function bit(kind: string): Frame
		local f = table.remove(spare[kind])
		if f then
			f.Visible = true
			return f
		end
		f = Ui.new("Frame", { Name = kind, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Parent = fxLayer })
		if kind == "flake" then
			Ui.corner(2).Parent = f
		else
			Ui.round().Parent = f
		end
		if kind == "bubble" then
			f.BackgroundColor3 = LOOK.bubble
			f.BackgroundTransparency = 0.72
			Ui.new("UIStroke", { Color = LOOK.bubble, Thickness = 1.5, Transparency = 0.1, Parent = f })
		elseif kind == "foam" then
			f.BackgroundColor3 = LOOK.foam
			f.BackgroundTransparency = 0.08
		end
		return f
	end
	local function emit(kind: string, x: number, y: number, dx: number, dy: number, r: number, life: number, pull: number, colour: Color3?)
		if #bits >= limit then
			return
		end
		local g = bit(kind)
		if colour then
			g.BackgroundColor3 = colour
			g.BackgroundTransparency = 0
		end
		table.insert(bits, { gui = g, born = Motion.now(), life = life, x = x, y = y, dx = dx, dy = dy, r = r, kind = kind, spin = rng:NextNumber(-420, 420), pull = pull })
	end
	-- Foam where the sponge is: mostly suds that sit and fade, a few bubbles that float up.
	local function lather(at: Vector2, n: number)
		local k = perMetre / 408 -- the preview's sizes were drawn for a counter 1600 px wide
		for _ = 1, if reduced then math.ceil(n / 2) else n do
			local bubble = rng:NextNumber() < 0.18
			local r = rng:NextNumber(4, 19) * k
			local x, y = at.X + rng:NextNumber(-1, 1) * 62 * k, at.Y + rng:NextNumber(-1, 1) * 42 * k
			if bubble then
				emit("bubble", x, y, rng:NextNumber(-26, 26) * k, rng:NextNumber(-160, -55) * k, math.max(3, r * 0.8), rng:NextNumber(0.6, 1.2), 0)
			else
				emit("foam", x, y, rng:NextNumber(-24, 24) * k, rng:NextNumber(-16, 22) * k, math.max(3, r), rng:NextNumber(0.35, 0.75), 0)
			end
		end
	end
	local function burst(at: Vector2, n: number, colour: Color3)
		if reduced then
			return
		end
		local k = perMetre / 408
		for _ = 1, n do
			emit("flake", at.X, at.Y, rng:NextNumber(-250, 250) * k, rng:NextNumber(-310, -70) * k, math.max(2, rng:NextNumber(2.8, 6.5) * k), rng:NextNumber(0.28, 0.56), 940 * k, colour)
		end
	end
	local function effects(now: number)
		local i = 1
		while i <= #bits do
			local b = bits[i]
			local age = now - b.born
			if age >= b.life then
				b.gui.Visible = false
				table.insert(spare[b.kind], b.gui)
				bits[i] = bits[#bits]
				bits[#bits] = nil
			else
				local q = age / b.life
				local x, y = b.x + b.dx * age, b.y + b.dy * age + b.pull * age * age
				if b.kind == "flake" then
					local r = b.r * (1 - 0.55 * q)
					b.gui.Size = UDim2.fromOffset(r * 2, r)
					b.gui.Rotation = b.spin * age
					b.gui.BackgroundTransparency = q * q * q
				else
					local r = b.r * (0.7 + 0.42 * math.sin(math.pi * q))
					b.gui.Size = UDim2.fromOffset(r * 2, r * 2)
					local fade = math.clamp((q - 0.5) / 0.5, 0, 1)
					b.gui.BackgroundTransparency = if b.kind == "bubble" then 0.72 + 0.28 * fade else 0.08 + 0.92 * fade
					local edge = b.gui:FindFirstChildOfClass("UIStroke")
					if edge then
						edge.Transparency = 0.1 + 0.9 * fade
					end
				end
				b.gui.Position = UDim2.fromOffset(x, y)
				i += 1
			end
		end
	end

	-- The sponge: a chunky yellow block on a dark green scrubbing side. A stand-in.
	local sponge = Ui.new("Frame", { Name = "Sponge", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Visible = false, Parent = toolLayer })
	local spongeScale = Motion.scale(sponge)
	do
		local base = Ui.new("Frame", { Name = "Scrub", BackgroundColor3 = LOOK.spongeBase, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 1), Size = UDim2.fromScale(0.98, 0.62), Parent = sponge })
		Ui.new("UICorner", { CornerRadius = UDim.new(0.3, 0), Parent = base })
		local top = Ui.new("Frame", { Name = "Body", BackgroundColor3 = LOOK.spongeTop, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0), Size = UDim2.fromScale(1, 0.78), Parent = sponge })
		Ui.new("UICorner", { CornerRadius = UDim.new(0.28, 0), Parent = top })
		Ui.new("UIStroke", { Color = LOOK.spongeLine, Thickness = 2.5, Parent = top })
		Ui.new("UIGradient", { Rotation = 90, Color = ColorSequence.new(LOOK.spongeTop, LOOK.spongeEdge), Parent = top })
		for i = 1, 11 do
			local r = 0.035 + (i % 4) * 0.014
			local pore = Ui.new("Frame", { Name = "Pore", BackgroundColor3 = LOOK.spongePore, BackgroundTransparency = 0.55, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.1 + ((i * 37) % 80) / 100, 0.2 + ((i * 53) % 60) / 100), Size = UDim2.fromScale(r, r * 1.45), Parent = top })
			Ui.round().Parent = pore
		end
	end
	local spongeAt = Vector2.zero
	local spongeTilt, spongePress = 0, 0
	local function spongeSize(): Vector2
		local w = math.max(64, SCRUB.outer * 1.85 * perMetre)
		return Vector2.new(w, w * 0.7)
	end

	-- ------------------------------------------------------------------ buttons
	local skip = Widgets.button("Skip", function()
		self.skip()
	end, "secondary")
	skip.frame.AnchorPoint = Vector2.new(1, 1)
	skip.frame.ZIndex = 6
	skip.frame.Parent = root
	local held = false -- hold-to-scrub
	local assist = Widgets.button("Hold to scrub", function() end, "primary")
	assist.frame.AnchorPoint = Vector2.new(0.5, 1)
	assist.frame.ZIndex = 6
	assist.frame.Visible = false
	assist.frame.Parent = root
	local function layout()
		local view = viewSize()
		local small = view.Y < 420
		skip.frame.Size = UDim2.fromOffset(if small then 96 else 132, if small then 48 else 56)
		skip.frame.Position = UDim2.new(1, -12, 1, -10)
		assist.frame.Size = UDim2.fromOffset(if small then 190 else 250, if small then 48 else 60)
		assist.frame.Position = UDim2.new(0.5, 0, 1, -10)
		local s = spongeSize()
		sponge.Size = UDim2.fromOffset(s.X, s.Y)
	end

	-- ------------------------------------------------------------------ the pieces
	local kit: RestoreKit.Kit? = nil
	local picture: EditableImage? = nil
	local lookImages: { EditableImage } = {}
	local front: MeshPart? = nil
	local frontMeshes: { EditableMesh } = {}
	local renewed = false
	local drawnFrom = math.huge -- when the clean front was first drawn (see FAINT)
	type Floater = { gui: Frame, edge: UIStroke, glint: Frame, x: number, y: number, r: number, born: number, life: number, sway: number, phase: number }
	local floaters: { Floater } = {}
	local floatAt, popAt, popRun = 0, 0, 0
	local jellyX, jellyV, rubSpeed = 0, 0, 0
	local leanAt, leanBy = -math.huge, 0
	local pips: { { at: UDim2, px: number, gui: Frame, edge: UIStroke, grow: UIScale } } = {}
	local pipsLit = 0
	local buzzes: { [string]: HapticEffect } = {}
	local reveal: RestoreReveal.Card? = nil
	local topAt: number? = nil
	local map: RestorePaint.Map? = nil
	local flushBuffer: buffer? = nil
	local rig: RestorePlan.Rig? = nil
	local cover = RestorePlan.cover(zones)
	local wipeLo, wipeHi = math.huge, -math.huge
	for _, z in zones do
		local from, to = RestorePlan.reach(z)
		wipeLo, wipeHi = math.min(wipeLo, from), math.max(wipeHi, to)
	end
	local boardRest, screwRest = CFrame.new(), {} :: { CFrame }
	local screwAt: { number? } = {}
	local shadowGoing: number? = nil
	local boardFade: number? = nil
	local faceA = { u = -Data.screws[1][1], v = Data.screws[1][2] }
	local faceB = { u = -Data.screws[2][1], v = Data.screws[2][2] }
	-- The lower screw lets go first; the board swings on the upper one.
	if faceA.v > faceB.v then
		faceA, faceB = faceB, faceA
	end
	local boardMid = { u = -Data.board.centre[1], v = Data.board.centre[2] }

	local function flush()
		if not map or not picture then
			return
		end
		local began = os.clock()
		local x, y, w, h, out = RestorePaint.take(map, flushBuffer)
		if x and y and w and h and out then
			flushBuffer = out
			picture:WritePixelsBuffer(Vector2.new(x, y), Vector2.new(w, h), out)
			self.stats.flushes = (self.stats.flushes or 0) + 1
			self.stats.flushPixelsMax = math.max(self.stats.flushPixelsMax or 0, w * h)
			self.stats.flushMsMax = math.max(self.stats.flushMsMax or 0, (os.clock() - began) * 1000)
		end
	end

	-- Making the scene is a second or two of work: it is done in slices, so whatever covers it
	-- keeps moving.
	local slice = os.clock()
	local function breathe()
		if os.clock() - slice > 0.02 then
			task.wait()
			slice = os.clock()
		end
	end

	local function prepare()
		if o.plain then
			return
		end
		local began = os.clock()
		local wornLook = counter:FindFirstChildOfClass("SurfaceAppearance")
		local cleanLook = o.clean:FindFirstChildOfClass("SurfaceAppearance")
		local image, wornPixels, size = pixelsOf(if wornLook then wornLook.ColorMapContent else counter.TextureContent)
		local cleanImage, cleanPixels, cleanSize = pixelsOf(if cleanLook then cleanLook.ColorMapContent else o.clean.TextureContent)
		if cleanImage then
			cleanImage:Destroy()
		end
		-- A client holds editable pictures no larger than 1024 a side (Studio allows more), and the paint
		-- map is made for that size.
		local limit = o.pictureLimit or 1024
		if image and limit and size > limit then
			-- A smaller copy to paint on: a quarter of the texels to find, mix and send each frame.
			local small = AssetService:CreateEditableImage({ Size = Vector2.new(limit, limit) })
			if small then
				small:DrawImageTransformed(Vector2.new(limit / 2, limit / 2), Vector2.new(limit / size, limit / size), 0, image, { CombineType = Enum.ImageCombineType.Overwrite })
				image:Destroy()
				image, size = small, limit
				wornPixels = small:ReadPixelsBuffer(Vector2.zero, small.Size)
			end
		end
		self.stats.picture = size
		if image and wornPixels and cleanPixels then
			local blob = if o.studioMap or Data.blob == "" then RestoreKit.paintMap(counter, o.clean, breathe) else nil
			local built = RestorePaint.build(blob or decode(), size, math.ceil(Data.texels * 1.12 * (size / Data.atlas) ^ 2) + 4096, breathe)
			RestorePaint.bind(built, wornPixels, cleanPixels, cleanSize)
			map, picture = built, image
			self.stats.texels = built.count
		elseif image then
			image:Destroy()
		end
		self.stats.paintSeconds = os.clock() - began
		local made = RestoreKit.split(counter, Data.parts)
		if made then
			kit = made
			for k, v in made.stats do
				self.stats["kit_" .. k] = v
			end
			if picture then
				local why, kept = RestoreKit.paintable(if made.top then { made.body, made.top } else { made.body }, counter, picture)
				lookImages = kept
				self.look = if why then "plain picture: " .. why else "with " .. tostring(#kept) .. " of its maps"
			end
			for _, piece in made.pieces do
				if not (picture and (piece == made.body or piece == made.top)) then
					RestoreKit.wear(piece, counter)
				end
				piece.Parent = counter.Parent
			end
			-- What the front becomes at the end: the approved clean counter's own faces, without its top.
			-- It is a flourish: without it the scrubbed front simply stays.
			local fronted, clean = pcall(RestoreKit.front, o.clean, counter, frontMeshes)
			front = if fronted then clean else nil
			if front then
				front.Transparency = FAINT
				front.Parent = counter.Parent
				drawnFrom = Motion.now()
			end
			self.stats.front = if front then 1 else 0
			if made.board then
				boardRest = cf:ToObjectSpace(made.board.CFrame)
			end
			for i, s in made.screws do
				screwRest[i] = cf:ToObjectSpace(s.CFrame)
			end
			-- The first screw is the lower one.
			if made.screws[1] and made.screws[2] and screwRest[1].Position.Y > screwRest[2].Position.Y then
				made.screws[1], made.screws[2] = made.screws[2], made.screws[1]
				screwRest[1], screwRest[2] = screwRest[2], screwRest[1]
			end
			counter.LocalTransparencyModifier = 1
			counter.Transparency = 1
		end
		if map then
			-- The paint under the board is already cleaner: the wood kept the weather off it.
			-- Kept a centimetre inside the board's own outline, so none of it shows before the board moves.
			local halfLength, halfWidth = Data.board.length / 2 - 0.01, Data.board.width / 2 - 0.01
			RestorePaint.shelter(map, RestorePaint.FRONT, -right.u1, right.v0, -right.u0, right.v1, function(a: number, b: number): number
				return RestorePlan.underBoard(faceA, faceB, halfLength, halfWidth, -a, b) * SCRUB.underBoard
			end)
			flush()
		end
		rig = RestorePlan.rig(faceA, faceB, boardMid)
		self.stats.prepareSeconds = os.clock() - began
		self.localized = map ~= nil
		self.split = kit ~= nil and kit.board ~= nil
	end

	local function pose()
		if not kit or not rig or not kit.board then
			return
		end
		local p = RestorePlan.rigPose(rig)
		local zb = boardRest.Position.Z
		local at0 = Vector3.new(-p.ou * scale, p.ov * scale, zb)
		local at = at0 + Vector3.new(-p.tu * scale, p.tv * scale, p.tz * scale)
		kit.board.CFrame = cf * CFrame.new(at) * CFrame.Angles(p.tiltX, p.tiltY, -p.angle) * CFrame.new(-at0) * boardRest
	end

	local function cue(name: string)
		local c = RestorePlan.CUE[name]
		if c then
			Motion.hook("cue", c.voice, c.pitch, c.gain)
		end
	end
	-- A light tick in the hand, on a phone or a gamepad.
	local function buzz(kind: string)
		if UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse then
			return
		end
		local effect = buzzes[kind]
		if not effect then
			local ok, made = pcall(function()
				local keys = {}
				for _, k in RestorePlan.BUZZ[kind] do
					table.insert(keys, FloatCurveKey.new(k[1], k[2], Enum.KeyInterpolationMode.Linear))
				end
				local e = Instance.new("HapticEffect")
				e.Type = Enum.HapticEffectType.Custom
				e:SetWaveformKeys(keys)
				e.Parent = workspace
				return e
			end)
			if not ok or not made then
				return
			end
			effect = made
			buzzes[kind] = made
		end
		pcall(function()
			effect:Play()
		end)
	end
	-- The camera leans in a touch.
	local function nudge(amount: number)
		if not reduced then
			leanAt, leanBy = Motion.now(), amount
		end
	end
	-- A big slow bubble floats up from where the sponge is (a stand-in drawn here, like the suds).
	local function floatUp(at: Vector2)
		local P = RestorePlan.POP
		local most = if viewSize().X < 900 then P.most // 2 else P.most
		if reduced or #floaters >= most then
			return
		end
		local k = perMetre / 408
		local r = math.max(13, rng:NextNumber(15, 24) * k)
		local g = Ui.new("Frame", { Name = "Floater", BackgroundColor3 = LOOK.bubble, BackgroundTransparency = 0.8, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(r * 2, r * 2), ZIndex = 2, Parent = fxLayer })
		Ui.round().Parent = g
		local edge = Ui.new("UIStroke", { Color = LOOK.bubble, Thickness = 1.5, Transparency = 0.15, Parent = g })
		local glint = Ui.new("Frame", { Name = "Glint", BackgroundColor3 = LOOK.bubble, BackgroundTransparency = 0.25, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.3, 0.28), Size = UDim2.fromScale(0.24, 0.18), Rotation = -30, ZIndex = 2, Parent = g })
		Ui.round().Parent = glint
		table.insert(floaters, { gui = g, edge = edge, glint = glint, x = at.X + rng:NextNumber(-50, 50) * k, y = at.Y - rng:NextNumber(8, 36) * k, r = r, born = Motion.now(), life = P.life * rng:NextNumber(0.8, 1.1), sway = P.sway * k * rng:NextNumber(0.6, 1.2), phase = rng:NextNumber(0, 6.28) })
	end
	local function floaterAt(f: Floater, now: number): (number, number)
		local age = now - f.born
		return f.x + f.sway * math.sin(f.phase + age * 2.1), f.y - RestorePlan.POP.rise * (perMetre / 408) * age
	end
	local function pop(i: number, now: number)
		local f = floaters[i]
		floaters[i] = floaters[#floaters]
		floaters[#floaters] = nil
		local x, y = floaterAt(f, now)
		f.gui:Destroy()
		popRun = if now - popAt > RestorePlan.POP.quiet then 1 else popRun + 1
		popAt = now
		local c = RestorePlan.CUE.pop
		Motion.hook("cue", c.voice, c.pitch * RestorePlan.popPitch(popRun), c.gain)
		buzz("tick")
		self.stats.pops = (self.stats.pops or 0) + 1
		local at = UDim2.fromOffset(x, y)
		Shine.ring(nil, fxLayer, { at = at, from = f.r * 1.2, to = f.r * 3.2, life = 0.28, colour = LOOK.bubble, peak = 0.3, z = 4 })
		Shine.twinkle(nil, fxLayer, { at = at, size = f.r * 1.7, colour = LOOK.foam, halo = Shine.MINT, z = 4, life = 0.4 })
		for _ = 1, 4 do
			emit("foam", x, y, rng:NextNumber(-90, 90), rng:NextNumber(-90, 60), math.max(2, f.r * 0.22), rng:NextNumber(0.25, 0.45), 240)
		end
	end
	-- Pops every bubble a pointer touched on its way from `a` to `b`.
	local function popAlong(a: Vector2, b: Vector2)
		local now = Motion.now()
		for i = #floaters, 1, -1 do
			local f = floaters[i]
			local x, y = floaterAt(f, now)
			if RestorePlan.pops(a.X, a.Y, b.X, b.Y, x, y, f.r) then
				pop(i, now)
			end
		end
	end
	local function floats(now: number)
		local i = 1
		while i <= #floaters do
			local f = floaters[i]
			local age = now - f.born
			if age >= f.life then
				f.gui:Destroy()
				floaters[i] = floaters[#floaters]
				floaters[#floaters] = nil
			else
				local x, y = floaterAt(f, now)
				local s = (if age < 0.45 then MotionPlan.sprung(age, MotionPlan.SPRING.pop) else 1) * (1 + 0.04 * math.sin(age * 5 + f.phase))
				local fade = math.clamp((age - (f.life - 0.5)) / 0.5, 0, 1)
				f.gui.Position = UDim2.fromOffset(x, y)
				f.gui.Size = UDim2.fromOffset(f.r * 2 * s, f.r * 2 * s)
				f.gui.BackgroundTransparency = 0.8 + 0.2 * fade
				f.edge.Transparency = 0.15 + 0.85 * fade
				f.glint.BackgroundTransparency = 0.25 + 0.75 * fade
				i += 1
			end
		end
	end
	-- A pip over the counter for each cabinet (a stand-in drawn here, until a star is supplied).
	local function placePips()
		local view = viewSize()
		local px = RestorePlan.pip(view.Y)
		local y = hint.Position.Y.Offset + 24 + px * 0.7
		for i, pip in pips do
			pip.at = UDim2.fromOffset(view.X / 2 + (i - (#pips + 1) / 2) * px * (1 + RestorePlan.PIPS.gap), y)
			pip.px = px
			pip.gui.Position = pip.at
			pip.gui.Size = UDim2.fromOffset(px, px)
		end
	end
	local function showPips()
		if #pips > 0 then
			return
		end
		for _ = 1, #zones do
			local g = Ui.new("Frame", { Name = "Pip", BackgroundColor3 = Theme.Colour.labelStroke, BackgroundTransparency = 0.6, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 4, Parent = wordLayer })
			Ui.round().Parent = g
			local edge = Ui.new("UIStroke", { Color = Theme.Colour.label, Thickness = 2, Transparency = 0.2, Parent = g })
			table.insert(pips, { at = UDim2.new(), px = 0, gui = g, edge = edge, grow = Motion.scale(g) })
		end
		placePips()
	end
	local function lightPip()
		pipsLit += 1
		local pip = pips[pipsLit]
		if not pip then
			return
		end
		pip.gui.BackgroundColor3 = Shine.GOLD
		pip.gui.BackgroundTransparency = 0
		pip.edge.Color = LOOK.spongeLine
		pip.edge.Transparency = 0
		if reduced then
			return
		end
		local began = Motion.now()
		Motion.run(pip.grow, 0.45, function(_p)
			pip.grow.Scale = MotionPlan.sprung(Motion.now() - began, MotionPlan.SPRING.pop)
		end, function()
			pip.grow.Scale = 1
		end)
		Shine.ring(nil, wordLayer, { at = pip.at, from = pip.px * 0.8, to = pip.px * 2.6, life = 0.4, colour = Shine.GOLD, peak = 0.2, z = 4 })
		Shine.twinkle(nil, wordLayer, { at = pip.at, size = pip.px * 1.5, colour = LOOK.foam, z = 5, life = 0.6 })
	end

	-- ------------------------------------------------------------------ phases
	local phaseAt = Motion.now()
	local lastTouch = Motion.now()
	local nudgeAt = Motion.now()
	local ready = false
	local sweepFrom, sweepAt = 0, 0
	local assistAlong, assistZone = 0, 1
	local lastU: number?, lastV: number? = nil, nil
	local cabinetDone: { boolean } = {}
	local wiping: { [number]: { at: number, from: number } } = {}
	local glintAt = 0
	local pointer: { kind: string, object: InputObject?, from: Vector2, at: Vector2, began: number, far: number, moved: number }? = nil

	-- Light over a patch of the counter's front (a cabinet, or all of it), on the kit's own sheen.
	-- A patch of the screen over part of the counter's front (a cabinet, or all of it), for light.
	local function patchOf(u0: number, v0: number, u1: number, v1: number): Frame
		local a, b = screenOf(u0, v1), screenOf(u1, v0)
		return Ui.new("Frame", { Name = "Gleam", BackgroundTransparency = 1, Position = UDim2.fromOffset(a.X, a.Y), Size = UDim2.fromOffset(b.X - a.X, b.Y - a.Y), ZIndex = 3, Parent = fxLayer })
	end
	local function gleam(host: Frame, life: number, delay: number)
		Shine.sheen(nil, host, { life = life, delay = delay, z = 3, peak = 0.42, corner = UDim.new(0, 8), angle = 20 })
	end
	-- The front becomes the approved clean counter itself, with its own faces and maps; the worn wooden
	-- top stays. The crooked door, its hinges and the shelf's plank go with the old front.
	local function renew()
		if renewed or not front then
			return
		end
		if kit and Motion.now() - drawnFrom < WARM then
			return -- its maps may not be in yet (a very quick Skip): the scrubbed front stays
		end
		renewed = true
		front.Transparency = 0
		if not kit then
			counter.Transparency = 1
			return
		end
		kit.body.Transparency = 1
		if kit.details then
			kit.details.Transparency = 1
		end
	end
	-- A cabinet is done: a ring, twinkles, a sheen and a note that climbs with each one.
	local function cheer(i: number)
		local z = zones[i]
		local done = 0
		for k in zones do
			if cabinetDone[k] then
				done += 1
			end
		end
		local c = RestorePlan.CUE.clean
		Motion.hook("cue", c.voice, c.pitch * (1 + 0.125 * (done - 1)), c.gain)
		buzz("done")
		nudge(RestorePlan.LEAN.cabinet)
		lightPip()
		local left = #zones - done
		if left > 0 then
			hint.Text = if left == 1 then "One more to go!" else tostring(left) .. " more to go!"
		end
		if reduced then
			return
		end
		local mid = screenOf((z.u0 + z.u1) / 2, (z.v0 + z.v1) / 2)
		local wide = (z.u1 - z.u0) * perMetre
		local at = UDim2.fromOffset(mid.X, mid.Y)
		Shine.ring(nil, fxLayer, { at = at, from = wide * 0.35, to = wide * 1.15, life = 0.5, colour = Shine.MINT, peak = 0.15, z = 4 })
		Shine.burst(nil, fxLayer, { at = at, count = 9, from = wide * 0.12, to = wide * 0.5, size = math.max(14, wide * 0.085), colours = { LOOK.foam, Shine.MINT, Shine.GOLD }, z = 4, seed = 40 + i, life = 0.7, stagger = 0.18 })
		gleam(patchOf(z.u0, z.v0, z.u1, z.v1), 0.5, T.cabinet * 0.6)
	end
	-- The room's own counter, shown or hidden: the celebration's picture takes its place.
	local function showWorld(shown: boolean)
		local gone = if shown then 0 else 1
		if front then
			front.LocalTransparencyModifier = gone
		end
		if kit then
			for _, piece in kit.pieces do
				(piece :: BasePart).LocalTransparencyModifier = gone
			end
		end
	end
	-- The board and what held it, gone at once; the hinges and other hardware stay as they are.
	local function dropBoard()
		if kit then
			for _, piece in { kit.board, kit.shadow, kit.screws[1], kit.screws[2] } do
				(piece :: BasePart).Transparency = 1
			end
		end
	end
	local function clearWords()
		skip.frame.Visible = false
		hint.Text = ""
		if title then
			title.root:Destroy()
			title = nil
		end
		for _, pip in pips do
			pip.gui.Visible = false
		end
	end
	local function enter(phase: string)
		self.phase = phase
		phaseAt = Motion.now()
		lastTouch = phaseAt
		if phase == "board" then
			say("PULL OFF THE BOARD!", Theme.Lettering.word, "Drag it off, or just tap it")
			if not self.split then
				-- No separate board to move: go straight to the scrubbing.
				enter("scrub")
			end
		elseif phase == "scrub" then
			say("SCRUB THE RUST!", Theme.Lettering.word, "Rub it away, or hold the button")
			showPips()
			local mid = screenOf((right.u0 + right.u1) / 2, (right.v0 + right.v1) / 2)
			spongeAt = mid
			sponge.Visible = true
			assist.frame.Visible = true
			if not reduced then
				local began = Motion.now()
				Motion.run(spongeScale, 0.4, function(_p)
					spongeScale.Scale = MotionPlan.sprung(Motion.now() - began, MotionPlan.SPRING.pop)
				end, function()
					spongeScale.Scale = 1
				end)
			end
		elseif phase == "finish" then
			sweepAt = Motion.now()
			assist.frame.Visible = false
			sponge.Visible = false
			pointer = nil
			held = false
			if not map then
				dropBoard()
			end
			renew()
			clearWords()
			buzz("done")
			nudge(RestorePlan.LEAN.finish)
			-- The celebration runs on one clock from here (RestorePlan.REVEAL).
			reveal = RestoreReveal.show({
				parent = root,
				scratch = scratch,
				clean = o.clean,
				percent = o.percent or 10,
				reduced = reduced,
				world = showWorld,
				spot = function(): RestoreReveal.Spot
					local edge = -0.476 * scale
					return { left = screenOf(-1.96, 0.406, edge), right = screenOf(1.96, 0.406, edge), base = screenOf(0, -0.406).Y }
				end,
				cue = function(name: string, step: number?)
					local c = RestorePlan.CUE[name]
					if c then
						Motion.hook("cue", c.voice, c.pitch * (step or 1), c.gain)
					end
				end,
				buzz = buzz,
				onClose = function()
					if reveal then
						reveal.destroy()
						reveal = nil
					end
					enter("done")
				end,
			})
		elseif phase == "reveal" then
			-- The light crosses the counter: the wooden top comes clean under it.
			topAt = Motion.now()
		elseif phase == "done" then
			sponge.Visible = false
			skip.frame.Visible = false
			hint.Text = ""
			if not self.done then
				self.done = true
				if o.onDone then
					task.spawn(o.onDone, self.skipped == true)
				end
				if not o.stay then
					task.defer(self.destroy)
				end
			end
		end
	end

	local function event(name: string)
		if name == "popA" or name == "popB" then
			local i = if name == "popA" then 1 else 2
			screwAt[i] = Motion.now()
			local at = if i == 1 then faceA else faceB
			burst(screenOf(at.u, at.v), if i == 1 then 6 else 9, LOOK.chip)
			if i == 1 then
				shadowGoing = Motion.now()
			end
			if i == 2 and reduced then
				boardFade = Motion.now()
			end
			cue(name)
			buzz("tick")
		elseif name == "clack" then
			cue("clack")
		elseif name == "gone" then
			if kit and kit.board then
				kit.board.Transparency = 1
			end
			enter("scrub")
		end
	end

	-- How far along the counter a cabinet's cleaning reaches: a little past its frame, and for an
	-- end cabinet to the counter's own end, so no rusty end piece is left beside a clean cabinet.
	local function clampFace(u: number, v: number): (number, number)
		local lo, hi = math.huge, -math.huge
		for _, z in zones do
			lo, hi = math.min(lo, z.v0), math.max(hi, z.v1)
		end
		return math.clamp(u, -1.96, 1.96), math.clamp(v, lo - 0.03, hi + 0.03)
	end

	local function rub(at: Vector2, first: boolean)
		local u, v = clampFace(faceOf(at))
		local fromU, fromV = lastU or u, lastV or v
		if first then
			fromU, fromV = u, v
		end
		local travelled = math.sqrt((u - fromU) ^ 2 + (v - fromV) ^ 2)
		if not first and travelled < 0.002 then
			return
		end
		local began = os.clock()
		if map then
			RestorePaint.stroke(map, RestorePaint.FRONT, -fromU, fromV, -u, v, SCRUB.inner, SCRUB.outer)
		end
		local fresh = RestorePlan.scrub(cover, fromU, fromV, u, v)
		for i, z in zones do
			if not cabinetDone[i] and RestorePlan.share(cover, i) >= SCRUB.needEach then
				-- Mostly scrubbed: the cabinet finishes itself from where the sponge is, and is cheered.
				cabinetDone[i] = true
				RestorePlan.fill(cover, i)
				wiping[i] = { at = Motion.now(), from = math.clamp(u, z.u0, z.u1) }
				cheer(i)
			end
		end
		self.stats.strokeMsMax = math.max(self.stats.strokeMsMax or 0, (os.clock() - began) * 1000)
		lastU, lastV = u, v
		local here = screenOf(u, v)
		lather(here, if first then 5 else math.clamp(math.ceil(travelled * perMetre / 24), 1, 4) + 1)
		if fresh > 0 and Motion.now() - floatAt > RestorePlan.POP.every then
			floatAt = Motion.now()
			floatUp(here)
		end
		if fresh > 0 and rng:NextNumber() < 0.42 then
			burst(here + Vector2.new(0, spongeSize().Y * 0.3), 2, LOOK.rust)
		end
		-- A glint now and then on what has just come clean.
		if fresh > 0 and not reduced and Motion.now() - glintAt > 0.3 then
			glintAt = Motion.now()
			local k = perMetre / 408
			Shine.twinkle(nil, fxLayer, {
				at = UDim2.fromOffset(here.X + rng:NextNumber(-70, 70) * k, here.Y + rng:NextNumber(-48, 48) * k),
				size = math.max(12, rng:NextNumber(16, 26) * k),
				colour = LOOK.foam,
				halo = Shine.MINT,
				z = 3,
				life = 0.5,
			})
		end
	end

	-- Where the sponge is drawn for a pointer: on the pointer for a mouse, a little above a finger.
	local function contact(p: { kind: string, at: Vector2 }): Vector2
		if p.kind == "touch" then
			-- Less on a small phone, where the cabinet is only as tall as two fingers (seen in play at 667 x 375).
			return p.at - Vector2.new(0, math.clamp(spongeSize().Y * 0.45, 18, SCRUB.spongeLift))
		end
		return p.at
	end

	local function press(kind: string, object: InputObject?, at: Vector2)
		if pointer or self.phase == "finish" or self.phase == "done" then
			return -- a second finger changes nothing
		end
		lastTouch = Motion.now()
		if self.phase == "board" and rig then
			local u, v = faceOf(at)
			local near = u > right.u0 - 0.15 and u < right.u1 + 0.15 and v > right.v0 - 0.2 and v < right.v1 + 0.25
			if not near then
				RestorePlan.rigNudge(rig)
				return
			end
			pointer = { kind = kind, object = object, from = at, at = at, began = Motion.now(), far = 0, moved = Motion.now() }
			RestorePlan.rigPress(rig, u, v)
			cue("grab")
		elseif self.phase == "scrub" and not held then
			pointer = { kind = kind, object = object, from = at, at = at, began = Motion.now(), far = 0, moved = Motion.now() }
			spongeAt = contact(pointer)
			jellyV += RestorePlan.SPONGE.press
			popAlong(at, at)
			popAlong(spongeAt, spongeAt)
			cue("press")
			rub(spongeAt, true)
		end
	end

	local function move(at: Vector2)
		local p = pointer
		if not p then
			return
		end
		local now = Motion.now()
		local dt = math.max(1 / 240, now - p.moved)
		p.moved = now
		lastTouch = now
		local step = at - p.at
		p.at = at
		p.far = math.max(p.far, (at - p.from).Magnitude)
		if self.phase == "board" and rig then
			local u, v = faceOf(at)
			local full = RestorePlan.fullPull(perMetre * counter.Size.X / scale)
			for _, e in RestorePlan.rigMove(rig, u, v, p.far / full, dt) do
				event(e)
			end
			if rig.stage == "free" then
				pointer = nil
			end
		elseif self.phase == "scrub" then
			local was = spongeAt
			spongeAt = contact(p)
			spongeTilt = math.clamp(step.X / math.max(40, spongeSize().X * 0.6), -1, 1) * 19
			rubSpeed = math.max(rubSpeed, step.Magnitude / dt / perMetre)
			popAlong(was, spongeAt)
			if p.kind == "touch" then
				popAlong(at - step, at)
			end
			rub(spongeAt, false)
		end
	end

	local function release(cancelled: boolean)
		local p = pointer
		if not p then
			return
		end
		pointer = nil
		if self.phase == "board" and rig then
			local tap = not cancelled and p.far < RestorePlan.PULL.tapPx and Motion.now() - p.began < RestorePlan.PULL.tapTime
			for _, e in RestorePlan.rigRelease(rig, tap) do
				event(e)
			end
		elseif self.phase == "scrub" then
			jellyV += RestorePlan.SPONGE.lift
		end
	end

	local function local1(input: InputObject): Vector2
		return Vector2.new(input.Position.X, input.Position.Y) - root.AbsolutePosition
	end
	local function connect(signal: RBXScriptSignal, f: (...any) -> ())
		local c = signal:Connect(f)
		table.insert(cleanup, function()
			c:Disconnect()
		end)
	end
	connect(catcher.InputBegan, function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			press("mouse", nil, local1(input))
		elseif input.UserInputType == Enum.UserInputType.Touch then
			press("touch", input, local1(input))
		end
	end)
	connect(UserInputService.InputChanged, function(input: InputObject)
		local p = pointer
		if not p then
			return
		end
		if (p.kind == "mouse" and input.UserInputType == Enum.UserInputType.MouseMovement) or (p.kind == "touch" and input == p.object) then
			move(local1(input))
		end
	end)
	connect(UserInputService.InputEnded, function(input: InputObject)
		local p = pointer
		if p and ((p.kind == "mouse" and input.UserInputType == Enum.UserInputType.MouseButton1) or (p.kind == "touch" and input == p.object)) then
			release(input.UserInputState == Enum.UserInputState.Cancel)
		end
		if input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.Return or input.KeyCode == Enum.KeyCode.ButtonA then
			held = false
		end
	end)
	connect(UserInputService.WindowFocusReleased, function()
		release(true)
		held = false
	end)
	-- Keys and a controller: one press takes the board off, holding scrubs.
	connect(UserInputService.InputBegan, function(input: InputObject, typing: boolean)
		if typing then
			return
		end
		local key = input.KeyCode
		if key == Enum.KeyCode.Space or key == Enum.KeyCode.Return or key == Enum.KeyCode.ButtonA then
			lastTouch = Motion.now()
			if self.phase == "board" and rig and not pointer then
				for _, e in RestorePlan.rigTap(rig) do
					event(e)
				end
			elseif self.phase == "scrub" and not pointer then
				held = true
			elseif reveal and not GuiService.SelectedObject then
				reveal.go()
			end
		elseif key == Enum.KeyCode.Escape or key == Enum.KeyCode.ButtonB then
			self.skip()
		end
	end)
	connect(assist.hit.InputBegan, function(input: InputObject)
		if (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) and self.phase == "scrub" and not pointer then
			held = true
			lastTouch = Motion.now()
			cue("press")
		end
	end)
	connect(assist.hit.InputEnded, function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			held = false
		end
	end)
	connect(camera:GetPropertyChangedSignal("ViewportSize"), function()
		aim()
		layout()
	end)
	-- The gui learns its new size a moment after the camera does: buttons, words and pips follow it.
	connect(root:GetPropertyChangedSignal("AbsoluteSize"), function()
		aim()
		layout()
		if title and said then
			say(said.text, said.style, hint.Text, true)
			placePips()
		end
	end)

	-- ------------------------------------------------------------------ every frame
	local wasHeld = false
	local waiting = o.hold == true
	local last = Motion.now()
	local function frame()
		local now = Motion.now()
		local raw = now - last
		local dt = math.clamp(raw, 0, 0.1)
		last = now
		if not self.prepared or waiting then
			return -- nothing moves until the pieces are ready and the scene is on screen
		end
		self.stats.frames = (self.stats.frames or 0) + 1
		self.stats.dtMax = math.max(self.stats.dtMax or 0, dt)
		-- The longest frame of each phase, unclamped (a frame's length is known one frame later).
		local spent = "dt_" .. (self.framePhase or "enter")
		self.stats[spent] = math.max(self.stats[spent] or 0, raw)

		-- The camera settles; with reduced motion it is simply there.
		local e = if reduced then 1 else MotionPlan.easeInOut(math.clamp((now - self.began) / T.enter, 0, 1))
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = cf0:Lerp(cf1, e)
		camera.FieldOfView = (fov0 + (fov1 - fov0) * e) * (1 - RestorePlan.lean(now - leanAt, leanBy))
		floor.Size = UDim2.new(1, 400, 0, math.max(0, viewSize().Y - local2(cf * Vector3.new(0, -counter.Size.Y / 2, -counter.Size.Z / 2)).Y + 18))

		if self.phase == "enter" and now - phaseAt >= T.enter + T.look and self.prepared then
			-- Without the paint there is nothing to scrub: the light restores the counter by itself,
			-- and the celebration is the same.
			enter(if map then "board" else "finish")
		elseif self.phase == "board" and rig then
			for _, name in RestorePlan.rigStep(rig, dt) do
				event(name)
			end
			if boardFade and kit and kit.board then
				kit.board.Transparency = math.clamp((now - boardFade) / 0.15, 0, 1)
			else
				pose()
			end
			if not pointer and now - lastTouch > T.hint and now - nudgeAt > 2.4 then
				nudgeAt = now
				RestorePlan.rigNudge(rig)
			end
		elseif self.phase == "scrub" then
			-- A cabinet that is mostly done finishes itself, spreading from where the sponge was. Its
			-- edge fades on the upright beside it, so there is no hard line against a rusty neighbour.
			local busy = false
			for i, w in wiping do
				local q = math.clamp((now - w.at) / T.cabinet, 0, 1)
				local lo, hi = RestorePlan.reach(zones[i])
				local spread = math.max(w.from - lo, hi - w.from) * MotionPlan.easeOut(q)
				if map then
					RestorePaint.wipe(map, RestorePaint.FRONT, -math.min(hi, w.from + spread), -math.max(lo, w.from - spread), 1, SCRUB.edge)
				end
				if q >= 1 then
					wiping[i] = nil
				else
					busy = true
				end
			end
			-- The last cabinet has finished: straight on, whether or not a finger is still down.
			if not ready and not busy and RestorePlan.ready(cover) then
				ready = true
				cue("squeaky")
				sweepFrom = lastU or (right.u0 + right.u1) / 2
				enter("finish")
			end
			if held and not ready then
				local nextZone = RestorePlan.dirtiest(cover)
				local fresh = not wasHeld or (cabinetDone[assistZone] and not cabinetDone[nextZone])
				if fresh then
					assistZone = nextZone
					assistAlong = 0
				end
				assistAlong += SCRUB.assist * dt
				local z = zones[assistZone]
				local u, v, over = RestorePlan.assistPath(z, assistAlong)
				local was = spongeAt
				spongeAt = screenOf(u, v)
				rubSpeed = math.max(rubSpeed, SCRUB.assist)
				if not fresh then
					popAlong(was, spongeAt)
				end
				rub(spongeAt, fresh)
				if over and not ready then
					assistZone = RestorePlan.dirtiest(cover)
					assistAlong = 0
					lastU, lastV = nil, nil
				end
			end
			wasHeld = held
			if not pointer and not held and lastU == nil and not reduced then
				-- Before the first touch the sponge idles over the cabinet, showing where to rub.
				local t = now - phaseAt
				spongeAt = screenOf((right.u0 + right.u1) / 2 + math.sin(t * 3.7) * 0.17, (right.v0 + right.v1) / 2 + math.cos(t * 3.7) * 0.04)
			end
		elseif self.phase == "finish" then
			-- What the sponge left goes in one wipe outward from where it stopped.
			local q = math.clamp((now - sweepAt) / T.sweep, 0, 1)
			local lo, hi = wipeLo, wipeHi
			local spread = math.max(sweepFrom - lo, hi - sweepFrom) * MotionPlan.easeOut(q)
			local a, b = math.max(lo, sweepFrom - spread), math.min(hi, sweepFrom + spread)
			if map then
				RestorePaint.wipe(map, RestorePaint.FRONT, -b, -a, 1, if q < 1 then T.wipeSoft else 0)
			end
			if not reduced then
				-- The last suds go ahead of it, and the bubbles still up pop as it passes.
				for _, edge in { a, b } do
					if q < 0.9 and edge > -1.9 and edge < 1.9 then
						local at = screenOf(edge, rng:NextNumber(-0.3, 0.2))
						local k = perMetre / 408
						emit("foam", at.X, at.Y, (if edge == a then -1 else 1) * rng:NextNumber(60, 190) * k, rng:NextNumber(-50, 20) * k, math.max(3, rng:NextNumber(7, 20) * k), rng:NextNumber(0.2, 0.34), 0)
					end
				end
				for i = #floaters, 1, -1 do
					if q >= 1 or floaters[i].x / math.max(1, viewSize().X) < q then
						pop(i, now)
						break -- one a frame, so each is heard
					end
				end
			end
			if now - sweepAt >= RestorePlan.REVEAL.shine then
				enter("reveal")
			end
		end

		-- The pieces that follow the clock.
		if self.phase == "reveal" then
			if topAt and map then
				local q = math.clamp((now - topAt) / (if reduced then 0.01 else RestorePlan.REVEAL.shineFor), 0, 1)
				local along = -SCRUB.past + 2 * SCRUB.past * MotionPlan.easeInOut(q)
				RestorePaint.wipe(map, RestorePaint.TOP, -along, SCRUB.past, 1, if q < 1 then T.wipeSoft else 0)
				if q >= 1 then
					topAt = nil
				end
			end
		end
		if reveal then
			reveal.step(now)
		end
		if kit then
			for i, s in kit.screws do
				local began = screwAt[i]
				if began then
					local t = now - began
					if t >= T.screw then
						s.Transparency = 1
					else
						local du, dv, dz, spin = RestorePlan.screwFlight(i, t)
						s.CFrame = cf * (screwRest[i] + Vector3.new(-du * scale, dv * scale, dz * scale)) * CFrame.Angles(0, 0, spin)
						s.Transparency = math.clamp((t - (T.screw - 0.15)) / 0.15, 0, 1)
					end
				end
			end
			if shadowGoing and kit.shadow then
				kit.shadow.Transparency = math.clamp((now - shadowGoing) / 0.18, 0, 1)
			end
		end

		-- The sponge: at once where the hand is, squeezed while it is pressed, leaning as it moves.
		if sponge.Visible then
			local down = pointer ~= nil or held
			spongePress += ((if down then 1 else 0) - spongePress) * math.min(1, dt * 24)
			spongeTilt *= 0.11 ^ dt
			local s = spongeSize()
			sponge.Position = UDim2.fromOffset(spongeAt.X, spongeAt.Y)
			-- Soft where the board is rigid: it stretches along a fast rub and wobbles when pressed or let go.
			jellyX, jellyV = RestorePlan.jelly(jellyX, jellyV, dt)
			rubSpeed *= 0.02 ^ dt
			local S = RestorePlan.SPONGE
			local fast = if reduced then 0 else math.clamp(rubSpeed / S.fast, 0, 1)
			local wob = if reduced then 0 else S.wobble * jellyX
			sponge.Size = UDim2.fromOffset(s.X * (1 + 0.065 * spongePress + S.stretch * fast - wob), s.Y * (1 - 0.13 * spongePress - S.thin * fast + wob))
			sponge.Rotation = -7 + spongeTilt + (if down or reduced then 0 else 5 * math.sin((now - phaseAt) * 3))
		end

		flush()
		effects(now)
		floats(now)
		self.framePhase = self.phase
	end

	-- ------------------------------------------------------------------ ends
	local destroyed = false
	function self.destroy()
		if destroyed then
			return
		end
		destroyed = true
		RunService:UnbindFromRenderStep("CounterRestore")
		for _, f in cleanup do
			f()
		end
		Motion.stop(spongeScale)
		gui:Destroy()
		if kit then
			kit:destroy()
		end
		if picture then
			picture:Destroy()
		end
		for _, image in lookImages do
			image:Destroy()
		end
		if front then
			front:Destroy()
		end
		for _, mesh in frontMeshes do
			mesh:Destroy()
		end
		for _, effect in buzzes do
			effect:Destroy()
		end
		if reveal then
			reveal.destroy()
			reveal = nil
		end
		counter.LocalTransparencyModifier = 0
		counter.Transparency = 0
		if not waiting then
			camera.FieldOfView = fov0
			camera.CFrame = cf0
		end
	end

	-- Skip: the same ending at once, from any point. Nothing about owning the counter depends
	-- on how the restoration ended.
	function self.skip()
		if self.done or destroyed then
			return
		end
		if reveal then
			-- The scrub is done: leaving the celebration is not skipping.
			reveal.destroy()
			reveal = nil
			showWorld(true)
			if map then
				RestorePaint.wipe(map, RestorePaint.FRONT, -wipeHi, -wipeLo, 1)
				RestorePaint.wipe(map, RestorePaint.TOP, -SCRUB.past, SCRUB.past, 1)
				flush()
			end
			enter("done")
			return
		end
		self.skipped = true
		pointer = nil
		held = false
		dropBoard()
		renew()
		if map then
			RestorePaint.wipe(map, RestorePaint.FRONT, -wipeHi, -wipeLo, 1)
			RestorePaint.wipe(map, RestorePaint.TOP, -SCRUB.past, SCRUB.past, 1)
			flush()
		end
		table.clear(bits)
		table.clear(floaters)
		for _, pip in pips do
			pip.gui:Destroy()
		end
		table.clear(pips)
		fxLayer:ClearAllChildren()
		table.clear(spare.foam)
		table.clear(spare.bubble)
		table.clear(spare.flake)
		if title then
			title.root:Destroy()
			title = nil
		end
		enter("done")
	end

	-- Brings a held scene on screen: its clock starts here, from wherever the camera is now.
	function self.show()
		if not waiting then
			return
		end
		waiting = false
		cf0, fov0 = camera.CFrame, camera.FieldOfView
		aim()
		root.Visible = true
		layout()
		self.began = Motion.now()
		phaseAt = self.began
		last = self.began
	end

	root.Visible = not waiting
	self.began = Motion.now()
	self.phase = "enter"
	phaseAt = self.began
	layout()
	RunService:BindToRenderStep("CounterRestore", Enum.RenderPriority.Camera.Value + 2, function()
		local ok, err = pcall(frame)
		if not ok then
			-- A fault in the show must never trap the player: end on the finished counter.
			warn("[CounterRestore] " .. tostring(err))
			self.fault = tostring(err)
			self.skip()
		end
	end)
	task.spawn(function()
		local ok, err = pcall(prepare)
		if not ok then
			warn("[CounterRestore] prepare: " .. tostring(err))
			self.fault = tostring(err)
		end
		if not kit and not front then
			-- No pieces to work with: the restored counter itself takes the worn one's place at the end.
			local whole = o.clean:Clone()
			whole.Name = "RestoredCounter"
			whole.Anchored, whole.CanCollide = true, false
			whole.CFrame = counter.CFrame
			whole.Transparency = FAINT
			whole.Parent = counter.Parent
			front = whole
		end
		if destroyed then
			-- Given up on while it was being made: nothing of it stays.
			destroyed = false
			self.destroy()
			return
		end
		-- The show starts now: the pieces were made before anything moved.
		self.began = Motion.now()
		phaseAt = self.began
		last = self.began
		self.prepared = true
	end)
	self.cover = cover
	return self
end

return CounterRestore
