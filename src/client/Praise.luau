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
--
-- Since Astra's handoff of 23 Dec 2026 the word is a stamp: "EXCELLENT!" in the kit's green
-- lettering (Theme.Lettering.stamp, the dark green edge of ALL CUT!), resting at -4 degrees in
-- the same cream chip, landing from 1.16 to 1 in the same 0.12 s. The chip at its largest fits
-- the slot it is given (`maxW`): the check goes first when space is tight, then the word
-- shrinks, never under 16 px. Reduced motion shows the settled word.
--
-- Since Lawson's playthrough of 23 Dec 2026 ("'Excellent' is very small and doesn't feel
-- rewarding"; "the animated grade and sparkles are much more prominent than the tiny Excellent
-- badge") the chip is where the moment ends, not the moment: Praise.land brings the word down
-- on the work itself first (see there), and the chip then stands in its slot for as long as
-- the step waits before moving on (Praise.AUTO).

local Art = require(game:GetService("ReplicatedStorage").Shared.Art)
local Assets = require(game:GetService("ReplicatedStorage").Shared.Assets)
local Motion = require(script.Parent.Motion)
local MotionPlan = require(script.Parent.MotionPlan)
local Shine = require(script.Parent.Shine)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)
local Widgets = require(script.Parent.Widgets)

local Praise = {}

-- A step graded at least this counts as excellent (proposal; trigger kept from the first
-- pass: saving sauce, or a dough, sauce or cheese step score of 95+).
Praise.STEP_AT = 95
Praise.WORD = "Excellent"
Praise.STAMP = "EXCELLENT!"
Praise.TILT = -4
Praise.COLOUR = Color3.fromHex("#176744")

Praise.ENTER = 0.12
Praise.HOLD = 0.80
Praise.EXIT = 0.18
Praise.FROM = 1.16
Praise.FLECKS = 6
Praise.FLECK_LIFE = 0.35
Praise.FLECK_REACH = 24

-- The landing: seconds of the fall, the hold and the draw up to the slot; the letters' size as
-- a share of the work's width and its limits (px); its tilt; the scale it falls from.
Praise.LAND = { fall = 0.2, hold = 0.8, settle = 0.3, share = 0.115, min = 30, max = 96, tilt = -5, from = 1.9 }
-- Seconds from the landing until the step moves on by itself (Lawson, 23 Dec 2026: "giving the
-- player about three seconds to click Skip before moving on").
Praise.AUTO = 3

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

-- The chip's layout for a slot `maxW` wide (nil: no limit): the stamp's size, whether the check
-- shows, and the chip's width at rest, so that the chip at FROM times its size still fits the
-- slot. `measure(size)` is the stamp's width at that size. Pure, for the checks.
function Praise.fit(h: number, minW: number, padX: number, gap: number, checkW: number, maxW: number?, measure: (number) -> number): { size: number, check: boolean, w: number }
	local size = math.max(16, math.floor(h * 0.6))
	local room = if maxW then maxW / Praise.FROM else math.huge
	local word = measure(size)
	local check = checkW > 0 and word + checkW + gap + 2 * padX <= room
	local content = word + (if check then checkW + gap else 0)
	while size > 16 and content + 2 * padX > room do
		size -= 1
		word = measure(size)
		content = word
	end
	return { size = size, check = check, w = math.max(math.min(minW, room), content + 2 * padX) }
end

-- Takes away whatever Praise is showing on `host` (the landing, the chip, a cheer), at once;
-- `cheers`: only a cheer.
function Praise.clear(host: GuiObject, cheers: boolean?)
	for _, name in if cheers then { "PraiseCheer" } else { "PraiseLanding", "Praise", "PraiseCheer" } do
		local old = host:FindFirstChild(name)
		if old then
			old:Destroy()
		end
	end
end

-- Shows the chip centred at `at` (px in `host`), at phone size (144 x 38) or a little larger on
-- wide screens, fitted to a slot `maxW` wide.
-- `hold`: seconds it stands (Praise.HOLD unless given). `settled`: it takes the place of the
-- landed word, so it simply appears, with no fall and no flecks of its own.
function Praise.show(host: GuiObject, at: Vector2, compact: boolean, maxW: number?, hold: number?, settled: boolean?)
	seq += 1
	local key = "Praise" .. seq
	Praise.clear(host)
	local k = if compact then 1 else 1.25
	local h = math.floor(38 * k)
	local minW = math.floor(144 * k)
	local padX, gap = math.floor(14 * k), math.floor(6 * k)
	local checkW = if Art.has(CHECK) then math.floor(22 * k) else 0
	local meta = Assets.Meta.hintChip
	local scratch = Widgets.scratch(host)
	local style = Theme.Lettering.stamp
	local plan = Praise.fit(h, minW, padX, gap, checkW, maxW, function(size: number): number
		return Widgets.textWidth(scratch, Praise.STAMP, Theme.Font.display, size) + 2 * (math.ceil(size * style.stroke) + 2)
	end)
	local letters = Widgets.lettering(scratch, Praise.STAMP, plan.size, style, "Stamp")
	scratch:Destroy()
	local w = math.ceil(plan.w)
	local holder = Ui.new("Frame", {
		Name = "Praise",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(at.X, at.Y),
		Size = UDim2.fromOffset(w, h),
		ZIndex = 40,
		Parent = host,
	})
	-- The group is larger than the chip all round, so the tilted word's corners are not cut
	-- (a CanvasGroup clips to its own size).
	local spare = math.ceil(letters.w * math.sin(math.rad(math.abs(Praise.TILT))) / 2) + 4
	local group = Ui.new("CanvasGroup", {
		Name = "Chip",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(w + 2 * spare, h + 2 * spare),
		ZIndex = 42,
		Parent = holder,
	})
	local chip = Ui.new("ImageLabel", {
		Name = "Back",
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = meta.slice,
		SliceScale = h / meta.height,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(w, h),
		ZIndex = 42,
		Parent = group,
	})
	Art.apply(chip, "ui_hint_chip")
	-- The check and the word stand together in the chip's middle.
	local content = letters.w + (if plan.check then checkW + gap else 0)
	if plan.check then
		local check = Ui.new("ImageLabel", {
			Name = "Check",
			BackgroundTransparency = 1,
			ScaleType = Enum.ScaleType.Fit,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0.5, -content / 2, 0.5, 0),
			Size = UDim2.fromOffset(checkW, checkW),
			ZIndex = 43,
			Parent = group,
		})
		Art.apply(check, CHECK)
		-- The r19 check is white and vanished on the cream chip (Studio sync): tinted to the
		-- word's basil, as Astra's chip has it.
		check.ImageColor3 = Praise.COLOUR
	end
	letters.root.Position = UDim2.new(0.5, content / 2 - letters.w / 2, 0.5, 0)
	letters.root.Rotation = Praise.TILT
	letters.root.ZIndex = 43
	letters.root.Parent = group
	local scale = Motion.scale(group)
	local function gone()
		if holder.Parent then
			holder:Destroy()
		end
	end
	local reduced = Motion.reduced() or settled == true
	if not reduced then
		scale.Scale = Praise.FROM
	end
	group.GroupTransparency = 1
	-- It lands: large and already there by the middle of the fall, settling to its size.
	Motion.run(key .. "in", Praise.ENTER, function(p)
		local e = MotionPlan.easeOut(p)
		group.GroupTransparency = 1 - math.min(1, p * 2)
		if not reduced then
			scale.Scale = Praise.FROM + (1 - Praise.FROM) * e
		end
	end)
	Motion.after(key, Praise.ENTER + (hold or Praise.HOLD), function()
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

-- Draws every picture a cheer or a landing throws once, as a dot nobody sees, so that each is in
-- memory when it plays (a hidden or fully clear picture is not loaded until it is first drawn:
-- the first cheer's ring and glow came a third of a second late). `more`: the work's own.
function Praise.warm(layer: Instance, more: { string }?)
	if layer:FindFirstChild("PraiseWarm") then
		return
	end
	local dot = Ui.new("Frame", { Name = "PraiseWarm", BackgroundTransparency = 1, Size = UDim2.fromOffset(2, 2), ZIndex = 0, Parent = layer })
	dot:SetAttribute("AuditSkip", true)
	local names = { "fx_select_ring", "fx_oven_glow", "lvl_burst" }
	table.move(more or {}, 1, #(more or {}), #names + 1, names)
	for _, name in names do
		if Art.has(name) then
			local image = Ui.new("ImageLabel", { Name = name, BackgroundTransparency = 1, ImageTransparency = 0.9, Size = UDim2.fromScale(1, 1), Parent = dot })
			Art.apply(image, name)
		end
	end
end

-- The kit's burst marks either side of a word `w` x `h` px in `holder`, one each side (the right
-- one is the same piece, mirrored).
type Mark = { image: ImageLabel, dir: number, reach: number }
local function burstMarks(holder: GuiObject, w: number, h: number): { Mark }
	local marks: { Mark } = {}
	if not Art.has("lvl_burst") then
		return marks
	end
	local m = Assets.Meta.levelBurst
	local bh = math.floor(h * 0.95)
	local bw = math.floor(bh * m.aspect)
	for _, dir in { -1, 1 } do
		local mark = Ui.new("ImageLabel", {
			Name = "Mark",
			BackgroundTransparency = 1,
			ImageTransparency = 1,
			ScaleType = Enum.ScaleType.Stretch,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(bw, bh),
			ZIndex = 41,
			Parent = holder,
		})
		Art.apply(mark, "lvl_burst")
		if dir == 1 then
			local full = Art.size("lvl_burst") or Vector2.new(m.size, m.size)
			mark.ImageRectOffset = Vector2.new(full.X, 0)
			mark.ImageRectSize = Vector2.new(-full.X, full.Y)
		end
		table.insert(marks, { image = mark, dir = dir, reach = w / 2 + bw * 0.42 })
	end
	return marks
end

-- A cheer: a smaller word that pops up on the work when the hand lets go of something done well
-- but short of "EXCELLENT!" (Lawson, 28 Dec 2026: "I'd like feedback such as "Great job" to pop
-- up if I let go at a lower amount while sprinkling cheese"). The landing's own vocabulary a
-- size down: the word drops in with a glow, a ring of light, a few sparkles and `bits` of the
-- food itself hopping off the work, with the kit's burst marks at party 2, holds, then lifts
-- away. It takes no input, moves nothing on and waits for
-- nothing; a fresh press clears it (Praise.clear). Reduced motion: the word stands for as long
-- and goes. at, span: as the landing's.
Praise.CHEER = {
	fall = 0.2,
	hold = 0.75,
	leave = 0.2,
	from = 1.6,
	tilt = -4,
	min = 30,
	share = { 0.15, 0.125 }, -- the letters' size by party, of the work's width
	max = { 96, 88 },
	sparks = { 6, 10 },
	bits = { 6, 10 },
	sway = 5, -- degrees the word rocks as it lands
}
function Praise.cheer(host: GuiObject, o: { at: Vector2, span: number, word: string, party: number, bits: { string }? })
	Praise.clear(host)
	local K = Praise.CHEER
	local party = math.clamp(o.party, 1, #K.share)
	seq += 1
	local key = "Praise" .. seq
	local reduced = Motion.reduced()
	local function cues()
		Motion.hook("cue", "thump", 1.5, 0.3)
		Motion.hook("cue", "note", 5 / 4, 0.45)
		if party >= 2 then
			Motion.hook("cue", "note", 3 / 2, 0.45)
		end
	end
	local scratch = Widgets.scratch(host)
	local letters = Widgets.lettering(scratch, o.word, math.clamp(math.floor(o.span * K.share[party]), K.min, K.max[party]), Theme.Lettering.stamp, "Stamp")
	scratch:Destroy()
	local w, h = letters.w, letters.h
	local holder = Ui.new("Frame", {
		Name = "PraiseCheer",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(o.at.X, o.at.Y),
		Size = UDim2.fromOffset(w, h),
		ZIndex = 40,
		Parent = host,
	})
	local spare = math.ceil(w * math.sin(math.rad(math.abs(K.tilt) + K.sway)) / 2) + 6
	local group = Ui.new("CanvasGroup", {
		Name = "Word",
		BackgroundTransparency = 1,
		GroupTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(w + 2 * spare, h + 2 * spare),
		ZIndex = 42,
		Parent = holder,
	})
	letters.root.Position = UDim2.fromScale(0.5, 0.5)
	letters.root.Rotation = K.tilt
	letters.root.Parent = group
	-- A glint that runs across the letters while the word stands: the face again, lit, showing
	-- only in a band.
	local glint: UIGradient? = nil
	local face = letters.root:FindFirstChild("Face")
	if face and not reduced then
		local lit = face:Clone() :: TextLabel
		lit:ClearAllChildren()
		lit.Name = "Glint"
		lit.TextColor3 = Shine.WARM
		lit.ZIndex = 4
		lit:SetAttribute("AuditSkip", true)
		glint = Ui.new("UIGradient", {
			Rotation = 18,
			Offset = Vector2.new(-1, 0),
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.38, 1), NumberSequenceKeypoint.new(0.5, 0.05), NumberSequenceKeypoint.new(0.62, 1), NumberSequenceKeypoint.new(1, 1) }),
			Parent = lit,
		})
		lit.Parent = letters.root
	end
	local fall = Motion.scale(group)
	local marks = if party >= 2 and not reduced then burstMarks(holder, w, h) else {}
	local total = K.fall + K.hold + K.leave
	local hitAt = if reduced then 0 else K.fall * MotionPlan.POP_SPLIT
	local hit = false
	Motion.run(key, total, function(p: number)
		if not holder.Parent then
			return
		end
		local t = p * total
		local leaving = math.clamp((t - K.fall - K.hold) / K.leave, 0, 1)
		local faded = math.clamp((leaving - 0.55) / 0.4, 0, 1)
		if not hit and t >= hitAt then
			hit = true
			cues()
			if not reduced then
				local centre = UDim2.fromScale(0.5, 0.5)
				Shine.flare(nil, holder, { at = centre, size = math.max(w * 1.15, h * 2.4), from = 0.4, to = 1, life = 0.4, colour = Shine.GOLD, art = "fx_oven_glow", peak = 0.3, z = 40 })
				Shine.ring(nil, holder, { at = centre, from = h * 1.2, to = w * 1.45, life = 0.42, colour = Shine.MINT, z = 40 })
				if o.bits then
					-- They hop off the pizza and are gone before they would fall past its crust.
					Shine.toss(nil, holder, { at = centre, count = K.bits[party], size = o.span * 0.1, speed = o.span * 0.8, gravity = o.span * 2.1, spread = 116, edge = Shine.WARM, z = 41, seed = 3, life = 0.6, art = o.bits })
				end
				Shine.burst(nil, holder, {
					at = UDim2.fromScale(0.5, 0.5),
					count = K.sparks[party],
					from = h * 0.6,
					to = w * 0.62,
					size = math.max(9, h * 0.36),
					colours = { Shine.MINT, Shine.WARM, Shine.GOLD },
					z = 43,
					seed = 7,
					life = 0.5,
					stagger = 0.06,
				})
			end
		end
		if reduced then
			group.GroupTransparency = leaving
			return
		end
		if t < K.fall then
			local q = t / K.fall
			fall.Scale = MotionPlan.pop(q, K.from, 0.93)
			group.GroupTransparency = 1 - math.min(1, q * 3)
		else
			-- It pops away: a breath in, then up and small, still solid until the last of it (a slow
			-- fade turned the green muddy over the sauce).
			local e = MotionPlan.easeIn(leaving)
			fall.Scale = 1 + 0.18 * leaving * (1 - leaving) - 0.6 * e
			group.GroupTransparency = faded
			group.Visible = faded < 1
			holder.Position = UDim2.fromOffset(o.at.X, o.at.Y - h * 0.45 * e)
		end
		local since = t - hitAt
		if since >= 0 then
			if glint then
				glint.Offset = Vector2.new(MotionPlan.sweep(math.clamp((since - 0.26) / 0.42, 0, 1)), 0)
			end
			letters.root.Rotation = K.tilt + K.sway * math.exp(-6 * since) * math.sin(2 * math.pi * 3 * since)
			local out = MotionPlan.easeOut(math.clamp(since / 0.22, 0, 1))
			for _, mark in marks do
				mark.image.Position = UDim2.new(0.5, mark.dir * (mark.reach + h * 0.18 * out), 0.5, 0)
				mark.image.ImageTransparency = math.max(1 - math.min(1, since / 0.08), faded)
			end
		end
	end, function()
		if holder.Parent then
			holder:Destroy()
		end
	end)
end

-- The landing. The word comes down on the work itself (`at`, px in `host`; `span`: the work's
-- width) in the kit's green stamp lettering, with the level-up's vocabulary: it falls from
-- large and lands with a ring of light, sparkles, the kit's burst marks either side and a
-- knock with a note and a bell; rays turn behind it while it holds; then it draws up to its
-- slot (`rest`, `restW` wide), where the chip takes its place until `stay` seconds have passed
-- since the landing began. Nothing here takes input, and Praise.clear ends it (a press on the
-- work). Reduced motion: the sounds and the settled chip, for the whole of the wait.
function Praise.land(host: GuiObject, o: { at: Vector2, span: number, rest: Vector2, restW: number, compact: boolean, stay: number })
	Praise.clear(host)
	local L = Praise.LAND
	-- The grade card's stamp in the same chord, a step lighter. Proposals; unheard.
	local function cues()
		Motion.hook("cue", "thump", 1.3, 0.5)
		Motion.hook("cue", "note", 3 / 2, 0.55)
		Motion.hook("cue", "bell", 5 / 2, 0.45)
	end
	if Motion.reduced() then
		cues()
		Praise.show(host, o.rest, o.compact, o.restW, o.stay - Praise.ENTER)
		return
	end
	seq += 1
	local key = "Praise" .. seq
	local size = math.clamp(math.floor(o.span * L.share), L.min, L.max)
	local scratch = Widgets.scratch(host)
	local letters = Widgets.lettering(scratch, Praise.STAMP, size, Theme.Lettering.stamp, "Stamp")
	scratch:Destroy()
	local w, h = letters.w, letters.h
	local holder = Ui.new("Frame", {
		Name = "PraiseLanding",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(o.at.X, o.at.Y),
		Size = UDim2.fromOffset(w, h),
		ZIndex = 40,
		Parent = host,
	})
	local whole = Motion.scale(holder)
	local rays = Shine.rays(holder, { at = UDim2.fromScale(0.5, 0.5), radius = w * 0.62, count = 12, colour = Shine.WARM, opacity = 0.55, z = 40 })
	rays.setLevel(0)
	-- The group is larger than the word all round, so its tilted corners are not cut.
	local spare = math.ceil(w * math.sin(math.rad(math.abs(L.tilt))) / 2) + 6
	local group = Ui.new("CanvasGroup", {
		Name = "Word",
		BackgroundTransparency = 1,
		GroupTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(w + 2 * spare, h + 2 * spare),
		ZIndex = 42,
		Parent = holder,
	})
	letters.root.Position = UDim2.fromScale(0.5, 0.5)
	letters.root.Rotation = L.tilt
	letters.root.Parent = group
	local fall = Motion.scale(group)
	fall.Scale = L.from
	local marks = burstMarks(holder, w, h)
	local total = L.fall + L.hold + L.settle
	local hitAt = L.fall * MotionPlan.POP_SPLIT
	local restScale = math.clamp(o.restW * 0.9 / w, 0.12, 1)
	local hit = false
	Motion.run(key, total, function(p: number)
		if not holder.Parent then
			return
		end
		local t = p * total
		-- The fall: from large, a little past its size, and back.
		if t < L.fall then
			local q = t / L.fall
			fall.Scale = MotionPlan.pop(q, L.from, 0.93)
			group.GroupTransparency = 1 - math.min(1, q * 3)
		else
			fall.Scale = 1
			group.GroupTransparency = 0
		end
		if not hit and t >= hitAt then
			hit = true
			cues()
			Shine.ring(nil, holder, { at = UDim2.fromScale(0.5, 0.5), from = h * 1.2, to = w * 1.45, life = 0.45, colour = Shine.MINT, z = 40 })
			Shine.burst(nil, holder, {
				at = UDim2.fromScale(0.5, 0.5),
				count = 12,
				from = h * 0.6,
				to = w * 0.7,
				size = math.max(10, h * 0.4),
				colours = { Shine.MINT, Shine.WARM, Shine.GOLD },
				z = 43,
				seed = 11,
				life = 0.6,
				stagger = 0.08,
			})
		end
		-- After the hit: the marks jump out, the rays come up and turn.
		local since = t - hitAt
		local leaving = math.clamp((t - L.fall - L.hold) / L.settle, 0, 1)
		if since >= 0 then
			local out = MotionPlan.easeOut(math.clamp(since / 0.22, 0, 1))
			for _, mark in marks do
				mark.image.Position = UDim2.new(0.5, mark.dir * (mark.reach + h * 0.22 * out), 0.5, 0)
				mark.image.ImageTransparency = math.max(1 - math.min(1, since / 0.08), leaving)
			end
			rays.setLevel(math.clamp(since / 0.18, 0, 1) * (1 - leaving))
			rays.setTurn(since * 36)
		end
		-- The draw up to the slot, where the chip takes over.
		if leaving > 0 then
			local e = MotionPlan.easeInOut(leaving)
			holder.Position = UDim2.fromOffset(o.at.X + (o.rest.X - o.at.X) * e, o.at.Y + (o.rest.Y - o.at.Y) * e)
			whole.Scale = 1 + (restScale - 1) * e
			group.GroupTransparency = math.clamp((leaving - 0.75) / 0.25, 0, 1)
		end
	end, function()
		if not holder.Parent then
			return
		end
		holder:Destroy()
		Praise.show(host, o.rest, o.compact, o.restW, math.max(0.3, o.stay - total - Praise.ENTER), true)
	end)
end

return Praise
