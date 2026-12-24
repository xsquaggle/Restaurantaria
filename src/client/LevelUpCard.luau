--!strict
-- The level-up: over the shift summary once the save has the shift's XP and a perk choice is
-- owed. It names the level, gives that level's unlock and asks the player to choose one of
-- the perks on offer; the server applies the choice from the next shift.
--
-- Look: Lawson's approved picture of 2026-12-20 (red framed cream panel, chef hat, chunky
-- "LEVEL n!", green unlock strip, three perk cards). Staging: his approved sequence of
-- 2026-12-21 (the audit and its moving sketch, preview.js): three acts with one hero each.
--   The number: the summary drops away, the room blurs and warms, L E V E L pop one by one with
--     the old number, which worries until the new one falls on it and knocks it off (a freeze,
--     a shake, the view punches in); the title marks flick out and the hat drops on.
--   The gift: the title settles onto a panel just big enough for it and the unlock strip; the
--     new topping drops onto the strip and rains behind the panel; "UNLOCKED!" stamps down.
--   The choice: the panel grows, the question pops and the cards are dealt, each picture with
--     its own move. Then they take turns hopping until one is picked.
-- The pick squeezes the card, freezes, springs it from its top edge and lands a check; the
-- others tip away; the question becomes the answer. Once the save has the choice the reward
-- goes home (the perk to the level pill, the topping to the Make tab), the level-up leaves as
-- one piece and the summary comes back.
--
-- How it is built: LevelUpPlan holds the layout, the words and the staging table; this module
-- builds the pieces once and `render(t)` places every one of them for a moment of the card's
-- clock, so a freeze is a still clock, a skip is a jump, and a test can hold any moment
-- (Motion's Studio clock). Lettering, thick pieces and fades are the house's (Widgets), colours
-- and light Theme's, springs MotionPlan's (STYLE.md).
--
-- Art: lvl_panel, lvl_card, lvl_banner, lvl_pill, lvl_hat, lvl_burst (Lawson, 21 Dec 2026);
-- icon_coin, ar68_day_rush, ar68_day_team (the perk pictures), ar66_fx_glint (sparkles),
-- ar66_fx_dust (the puff under the number), topping_<art>_1 (the unlock and its rain),
-- ar67_unlock_*, icon_save_check_mark. Every word is live text.
-- Astra's effect pictures (uploaded 22 Dec 2026): fx_ray_beam (the fans of light behind the
-- hero and the streak behind the falling number), fx_sparkle (the bursts, the dust in the
-- light, the sparkles that come and go), fx_flour_puff_sheet (the puff the number raises),
-- fx_contact_shadow (its shadow). Where one is missing (a fresh place) Shine's drawn rays and
-- shadow, ar66_fx_glint and ar66_fx_dust stand in.
-- Drawn stand-ins (Shine's, declared): the soft glow behind the hero, the gold light round a
-- card and the panel's edge glow (fx_panel_edge_glow_summary is the summary panel's outline:
-- its corners are much tighter than this panel's, so it is not used here).
-- Not built: the large blurred pieces close to the camera (no pre-blurred art), vibration.
--
-- Sound: every beat of the arrival is a cue (Motion.hooks.cue: a voice, a pitch, a gain), all
-- notes of one scale, climbing toward the landing (Sounds). The choice is named in the cue
-- sheet (SoundPlan "levelup.*"): the press, the pick and the refusal. The pick is a
-- celebration, so it sounds only once the save has the choice (Lawson, 24 Dec 2026: "Avoid
-- celebrating actions before server confirmation."). Reduced motion keeps the order and the
-- sound and drops the travel (and the air that goes with it), the shake and the freezes. A tap
-- skips the arrival, and a skip or the card being taken away ends what was sounding.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Art = require(Shared.Art)
local Assets = require(Shared.Assets)
local Progression = require(Shared.Progression)
local Recipes = require(Shared.Recipes)
local LevelUpPlan = require(script.Parent.LevelUpPlan)
local Motion = require(script.Parent.Motion)
local MotionPlan = require(script.Parent.MotionPlan)
local ScreenArea = require(script.Parent.ScreenArea)
local Shine = require(script.Parent.Shine)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)
local Widgets = require(script.Parent.Widgets)

local C = Theme.Colour
local LOOK = Theme.Lettering
local LIGHT = Theme.Light
local STAGE = LevelUpPlan.STAGE
local PICK = LevelUpPlan.PICK
local SPRING = MotionPlan.SPRING
local FEEL = MotionPlan.FEEL
local WHITE = C.white

local GLINT = "ar66_fx_glint"
local DUST = "ar66_fx_dust"
local CHECK = "icon_save_check_mark"
local RAY = "fx_ray_beam"
local SPARKLE = "fx_sparkle"
local PUFF = "fx_flour_puff_sheet"
local SHADOW = "fx_contact_shadow"

-- The notes of the scale every cue is played in, as playback speeds of one pitched sound.
local NOTE = { G4 = 3 / 4, C5 = 1, D5 = 9 / 8, E5 = 5 / 4, G5 = 3 / 2, A5 = 5 / 3, C6 = 2, D6 = 9 / 4, E6 = 5 / 2, G6 = 3 }
-- How each perk's picture moves when it is dealt, when its card hops and when it is picked.
local MOVES: { [string]: string } = { biggerTips = "flip", morePatience = "rattle", lunchRush = "hop" }
-- The pick's own sound by that move (the tiers of SoundPlan "levelup.pick.own"; any other: 3).
local PICK_SOUND: { [string]: number } = { flip = 1, rattle = 2 }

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

-- AR-67's pizza for the recipe a level opens (levels 4 to 6), by Recipes id.
local UNLOCK_PIZZA: { [string]: string } = {
	mushpep = "ar67_unlock_mushroom_pepperoni",
	garden = "ar67_unlock_garden",
	halfolive = "ar67_unlock_half_half",
}

-- The picture of the pizza a level opens, if it has one (not whether it is uploaded yet).
function LevelUpCard.unlockPicture(level: number): string?
	local u = Progression.Unlocks[level]
	if not u then
		return nil
	end
	for _, id in u.recipes do
		if UNLOCK_PIZZA[id] then
			return UNLOCK_PIZZA[id]
		end
	end
	return nil
end

-- Every picture the level-up can show, that the game holds.
local function pictures(): { string }
	local names = { "lvl_panel", "lvl_card", "lvl_banner", "lvl_pill", "lvl_hat", "lvl_burst", GLINT, DUST, CHECK, RAY, SPARKLE, PUFF, SHADOW }
	for _, art in UNLOCK_PIZZA do
		table.insert(names, art)
	end
	for _, picture in LevelUpPlan.Pictures do
		for _, piece in picture.pieces do
			table.insert(names, piece.art)
		end
	end
	for _, u in Progression.Unlocks do
		local ingredient = Recipes.Ingredients[u.topping]
		if ingredient then
			table.insert(names, "topping_" .. ingredient.art .. "_1")
		end
	end
	local have = {}
	for _, name in names do
		if Art.has(name) and not table.find(have, name) then
			table.insert(have, name)
		end
	end
	return have
end

-- Loads the card's art ahead of its first showing, so nothing arrives late into the motion.
local preloaded = false
function LevelUpCard.preload()
	if preloaded then
		return
	end
	preloaded = true
	Art.preload(pictures())
end

-- A picture is only ready to draw once it has been drawn, and one that is hidden or wholly
-- transparent is not (Studio play, 2026-12-22: the check's mark and the cards' faces came 0.3
-- to 0.4 s after their words). So every picture of the level-up is drawn once, as a faint dot
-- two px wide in the corner of `layer` (the summary layer), from the moment a level-up is owed.
function LevelUpCard.warm(layer: Instance)
	if layer:FindFirstChild("LevelUpWarm") then
		return
	end
	local dot = Ui.new("Frame", { Name = "LevelUpWarm", BackgroundTransparency = 1, Size = UDim2.fromOffset(2, 2), ZIndex = 0, Parent = layer })
	for _, name in pictures() do
		local image = Ui.new("ImageLabel", { Name = name, BackgroundTransparency = 1, ImageTransparency = 0.9, Size = UDim2.fromScale(1, 1), Parent = dot })
		Art.apply(image, name)
	end
end

-- Levels whose card has already arrived in this session: a rebuilt card does not arrive again.
-- Studio-only test hook: the LocalPlayer attribute RestaurantariaLevelUpFresh (true) makes every
-- card arrive, so the arrival can be captured more than once in one play.
local arrived: { [number]: boolean } = {}

local function alwaysFresh(): boolean
	local player = Players.LocalPlayer
	return RunService:IsStudio() and player ~= nil and player:GetAttribute("RestaurantariaLevelUpFresh") == true
end

------------------------------------------------------------------------------------------
-- Curves (the sketch's own; springs and rings are the house's)

local function clamp01(x: number): number
	return if x < 0 then 0 elseif x > 1 then 1 else x
end
local function seg(t: number, a: number, d: number): number
	return clamp01((t - a) / d)
end
local function mix(a: number, b: number, p: number): number
	return a + (b - a) * p
end
local function easeIn2(p: number): number
	return p * p
end
local easeOut, easeIn, easeInOut, ring = MotionPlan.easeOut, MotionPlan.easeIn, MotionPlan.easeInOut, MotionPlan.ring
-- A wobble that dies away, starting at 0.
local function wob(t: number, f: number, k: number): number
	return if t <= 0 then 0 else math.exp(-k * t) * math.sin(2 * math.pi * f * t)
end
local function bez(a: number, c: number, b: number, p: number): number
	return (1 - p) * (1 - p) * a + 2 * (1 - p) * p * c + p * p * b
end

-- A piece that fades as a whole, written only when its level changes.
type Fader = { parts: Widgets.Parts, at: number }
local function fader(root: Instance, skip: { Instance }?): Fader
	return { parts = Widgets.parts(root, skip), at = -1 }
end
local function light(f: Fader, level: number)
	level = clamp01(level)
	if math.abs(level - f.at) > 0.004 then
		f.at = level
		Widgets.setLevel(f.parts, level)
	end
end

------------------------------------------------------------------------------------------

export type View = {
	holder: GuiObject,
	level: number,
	-- Removes the card at once.
	destroy: (View) -> (),
	failed: (View, string?) -> (),
	-- True from the pick until the card has gone: it is leaving by itself.
	busy: (View) -> boolean,
	-- The save has the choice (the snapshot no longer asks for it): the reward may go home.
	confirm: (View) -> (),
}

-- What the level-up needs of the screen around it. pill: the level pill of the top bar, where
-- the perk flies; tab: the Make tab, where the topping flies; flip(level): the reward has
-- reached the pill, which may show that level now; landed(): the topping has reached the tab;
-- band: the scrim over the top bar where the bar is a layer of its own (it is warmed with the
-- room); bar: the summary's XP bar, full, which trembles and throws the spark that starts the
-- level-up.
export type Stage = {
	pill: GuiObject?,
	tab: GuiObject?,
	band: GuiObject?,
	bar: GuiObject?,
	flip: ((number) -> ())?,
	landed: (() -> ())?,
}

type Cue = { at: number, voice: string, pitch: number, gain: number }

type Card = {
	id: string,
	name: string,
	move: string,
	slot: Frame,
	float: Frame,
	body: Frame,
	scale: UIScale,
	surface: GuiObject,
	face: Frame,
	fade: Fader,
	glow: Shine.EdgeGlow,
	picture: Frame?,
	pictureScale: UIScale?,
	pictureFade: Fader?,
	pieces: { { holder: Frame, image: ImageLabel, piece: LevelUpPlan.Piece } },
	glints: { { image: ImageLabel, px: number, k: number, underCheck: boolean } },
	nameScale: UIScale,
	pill: GuiObject?,
	pillW: number,
	amountScale: UIScale?,
	check: Frame?,
	checkScale: UIScale?,
	checkFade: Fader?,
	hit: TextButton,
	hover: number,
	hoverTo: number,
	lean: number,
	down: number, -- how far a press has squeezed it, 0 to 1
	downTo: number,
	sheenAt: number,
}

-- parent: the summary layer; area: its size in its own units; choice:
-- snapshot.progress.perkChoice ({ level, offer }); onChoose(perkId, done) sends the choice and
-- calls done(ok) with the result; onGone: the level-up has left by itself after a saved choice;
-- stage: the screen around it (see Stage).
function LevelUpCard.show(parent: Instance, area: Vector2, compact: boolean, choice: any, onChoose: (string, (boolean) -> ()) -> (), onGone: (() -> ())?, stage: Stage?): View
	LevelUpCard.preload()
	LevelUpCard.warm(parent)
	local level: number = choice.level
	local reduced = Motion.reduced()
	local replay = arrived[level] == true and not alwaysFresh()
	arrived[level] = true
	local unlock = Progression.Unlocks[level]
	local T = LevelUpPlan.timeline(unlock ~= nil)
	local READY = LevelUpPlan.readyAt(T)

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
	local scratch = Widgets.scratch(holder)
	local unit: number = scratch:GetAttribute("Unit") or 1

	-- The perks on offer, turned round by the level so the first card is not always the same.
	local offer: { Progression.Perk } = {}
	for _, id in choice.offer do
		local perk = Progression.PerkById[id]
		if perk then
			table.insert(offer, perk)
		end
	end
	do
		local shown = {}
		for i, at in LevelUpPlan.order(#offer, level) do
			shown[i] = offer[at]
		end
		offer = shown
	end
	local n = #offer

	local L = LevelUpPlan.layout(area, compact, n, unlock ~= nil, function(size: number): number
		-- The widest benefit: its amount in gold lettering, then its words.
		local widest = 0
		for _, perk in offer do
			local lead, rest = LevelUpPlan.benefitParts(Progression.benefit(perk.effect))
			local w = Widgets.textWidth(scratch, rest, Theme.Font.bodyBold, size)
			if lead ~= "" then
				w += Widgets.textWidth(scratch, lead, Theme.Font.display, math.round(size * 1.5)) + math.ceil(size * 0.45)
			end
			widest = math.max(widest, w)
		end
		return widest
	end)
	local s = L.s
	local P = L.panel
	local cx0, cy0 = P.x + P.w / 2, P.y + P.h / 2
	local kx, ky = area.X / 1334, area.Y / 750
	local GROW = math.max(0, (P.h - L.small) / 2)
	local bigY = cy0 + (STAGE.heroY - 376) * s
	local fxS = math.max(s, 0.55) -- small effect pieces do not shrink as far as the layout

	------------------------------------------------------------------------------------
	-- The room behind: warmed (and, where it is the 3D room, blurred), never darkened.
	local dim = Ui.new("Frame", { Name = "Warm", BackgroundColor3 = LIGHT.warmRoom, BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 1, Parent = holder })
	ScreenArea.coverSides(dim)
	local stale = Lighting:FindFirstChild("LevelUpBlur")
	if stale then
		stale:Destroy()
	end
	local blur = Instance.new("BlurEffect")
	blur.Name = "LevelUpBlur"
	blur.Size = 0
	blur.Parent = Lighting
	local camera = workspace.CurrentCamera
	local fov0 = if camera then camera.FieldOfView else 70
	local fovSet = fov0
	-- The summary under this layer: its card drops away at the burst and comes back at the end.
	-- Looked up each time, since the summary may be rebuilt while the level-up is open.
	local sumRest: { [Instance]: UDim2 } = {}
	local scrimRest: { [Instance]: number } = {}
	local function summary(shown: boolean, drop: number, turn: number, scale: number)
		local card = parent:FindFirstChild("Card")
		if card and card:IsA("GuiObject") then
			local rest = sumRest[card]
			if not rest then
				rest = card.Position
				sumRest[card] = rest
			end
			card.Visible = shown
			card.Position = rest + UDim2.fromOffset(0, if shown then drop else 0)
			card.Rotation = if shown then turn else 0
			Motion.scale(card).Scale = if shown then scale else 1
		end
		for _, name in { "Rays", "EdgeGlow" } do
			local piece = parent:FindFirstChild(name)
			if piece and piece:IsA("GuiObject") then
				piece.Visible = shown
			end
		end
	end
	local function scrim(warm: number)
		local image = parent:FindFirstChild("Scrim")
		if image and image:IsA("ImageLabel") then
			local rest = scrimRest[image]
			if not rest then
				rest = image.ImageTransparency
				scrimRest[image] = rest
			end
			image.ImageTransparency = mix(rest, 1, warm)
		elseif image and image:IsA("Frame") then
			-- The summary's own warm, blurred room hands over to this one and takes it back:
			-- together they stay one room.
			local rest = scrimRest[image]
			if not rest then
				rest = image.BackgroundTransparency
				scrimRest[image] = rest
			end
			image.BackgroundTransparency = mix(rest, 1, warm)
			local under = Lighting:FindFirstChild("SummaryBlur")
			if under and under:IsA("BlurEffect") then
				under.Size = LIGHT.blur * (1 - warm)
			end
		end
		local band = if stage then stage.band else nil
		-- A band that is warm already (over the shift summary) is this room's own look: left alone.
		if band and band.Parent and band:IsA("ImageButton") and band:GetAttribute("Warm") ~= true then
			local rest = scrimRest[band]
			if not rest then
				rest = band.ImageTransparency
				scrimRest[band] = rest
			end
			band.ImageTransparency = mix(rest, 1, warm)
			band.BackgroundColor3 = LIGHT.warmRoom
			band.BackgroundTransparency = 1 - LIGHT.warmRoomStrength * warm
		end
	end

	------------------------------------------------------------------------------------
	-- The level-up itself: one group, so it can punch, dip and leave as one piece.
	local world = Ui.new("Frame", { Name = "World", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(area.X / 2, area.Y / 2), Size = UDim2.fromOffset(area.X, area.Y), ZIndex = 2, Parent = holder })
	local worldScale = Ui.new("UIScale", { Name = "MotionScale", Scale = 1, Parent = world })
	local worldRest = world.Position

	-- Light behind the hero: two fans of rays turning against each other, a soft glow, dust.
	-- A fan of light: Astra's beam once for each ray, its bright wide end at the middle; Shine's
	-- drawn rays where the beam is not in the place.
	local function fan(count: number, radius: number, bright: number): Shine.Rays
		if not Art.has(RAY) then
			return Shine.rays(world, { at = UDim2.fromOffset(cx0, bigY), radius = radius, count = count, colour = LIGHT.ray, opacity = 0.42 * bright, width = 0.11, z = 1 })
		end
		local root = Ui.new("Frame", { Name = "Rays", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(cx0, bigY), Size = UDim2.fromOffset(radius * 2, radius * 2), ZIndex = 1, Parent = world })
		local scale = Ui.new("UIScale", { Scale = 1, Parent = root })
		local beams: { { image: ImageLabel, light: number } } = {}
		for i = 1, count do
			local long = i % 2 == 1
			local arm = Ui.new("Frame", { Name = "Arm", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), Rotation = (i - 1) * 360 / count, Parent = root })
			local image = Ui.new("ImageLabel", { Name = "Beam", BackgroundTransparency = 1, ImageColor3 = LIGHT.ray, ImageTransparency = 1, ScaleType = Enum.ScaleType.Stretch, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(if long then 0.2 else 0.15, if long then 0.5 else 0.39), Parent = arm })
			Art.apply(image, RAY)
			table.insert(beams, { image = image, light = (if long then 0.5 else 0.34) * bright })
		end
		return {
			root = root,
			setLevel = function(o: number)
				for _, beam in beams do
					beam.image.ImageTransparency = 1 - clamp01(beam.light * o)
				end
			end,
			setTurn = function(degrees: number)
				root.Rotation = degrees
			end,
			setScale = function(k: number)
				scale.Scale = k
			end,
			setRadius = function(_r: number) end,
		}
	end
	local raysA = fan(16, math.round(640 * s), 1)
	local raysB = fan(10, math.round(900 * s), 0.62)
	raysA.setLevel(0)
	raysB.setLevel(0)
	local glow = Shine.glowShape(world, math.round(1000 * s), LIGHT.ray, 1)
	glow.set(1, 1)
	-- A sparkle: Astra's four-point twinkle in a light's colour (it fills SPARK of its square,
	-- so it is drawn that much larger to be the size asked for), or the gold glint.
	local sparkArt = if Art.has(SPARKLE) then SPARKLE else GLINT
	local SPARK = if sparkArt == SPARKLE then 1 / Assets.Meta.fxSparkle.painted else 1
	local function sparkle(px: number, colour: Color3, z: number, into: Instance): ImageLabel
		local image = Ui.new("ImageLabel", { Name = "Spark", BackgroundTransparency = 1, ImageTransparency = 1, ScaleType = Enum.ScaleType.Fit, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(px * SPARK, px * SPARK), ZIndex = z, Parent = into })
		if sparkArt == SPARKLE then
			image.ImageColor3 = colour
		end
		Art.apply(image, sparkArt)
		return image
	end
	local rnd = Random.new(3 + level)
	local motes: { { image: ImageLabel, x: number, y: number, phase: number, speed: number } } = {}
	for _ = 1, if compact then 8 else 12 do
		local px = math.round((10 + rnd:NextNumber() * 18) * fxS)
		table.insert(motes, { image = sparkle(px, LIGHT.spark, 1, world), x = (60 + rnd:NextNumber() * 1214) * kx, y = (90 + rnd:NextNumber() * 620) * ky, phase = rnd:NextNumber() * 6.28, speed = 10 + rnd:NextNumber() * 16 })
	end

	-- The level's own topping rains behind the panel: seen above and beside it, never over a word.
	local toppingArt: string? = nil
	if unlock then
		local ingredient = Recipes.Ingredients[unlock.topping]
		if ingredient and Art.has("topping_" .. ingredient.art .. "_1") then
			toppingArt = "topping_" .. ingredient.art .. "_1"
		end
	end
	local rainLayer = Ui.new("Frame", { Name = "Rain", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 2, Parent = world })
	local rain: { { image: ImageLabel, drop: LevelUpPlan.Drop, px: number } } = {}
	if toppingArt and not reduced then
		for _, drop in LevelUpPlan.rain(if compact then 20 else STAGE.rain, 1334, 7 + level) do
			local px = math.round(drop.size * fxS)
			local image = Ui.new("ImageLabel", { Name = "Drop", BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Stretch, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(px, px), ImageTransparency = 1, Parent = rainLayer })
			Art.apply(image, toppingArt)
			table.insert(rain, { image = image, drop = drop, px = px })
		end
	end

	-- The panel: solid from its first frame, never bigger than what is on it.
	local panelMeta = if Art.has("lvl_panel") then Assets.Meta.levelPanel else nil
	local panelCorner = if panelMeta then panelMeta.corner * s else 45 * math.min(P.w / Assets.Meta.panelSummary.width, P.h / Assets.Meta.panelSummary.height)
	local edge = Shine.edgeGlow(world, { colour = LIGHT.edge, opacity = 0.6, layers = if compact then 10 else 14, step = if compact then 2.5 else 3.5, z = 2 })
	edge.root.Position = UDim2.fromOffset(cx0, cy0)
	edge.root.Size = UDim2.fromOffset(P.w, P.h)
	edge.setCorner(panelCorner)
	edge.setLevel(0)
	local panel: ImageLabel
	if panelMeta then
		panel = Widgets.piece("Panel", "lvl_panel", panelMeta, s, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(cx0, cy0), Size = UDim2.fromOffset(P.w, P.h), ImageTransparency = 1, ZIndex = 3, Parent = world })
	else
		local meta = Assets.Meta.panelSummary
		panel = Ui.new("ImageLabel", { Name = "Panel", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(cx0, cy0), Size = UDim2.fromOffset(P.w, P.h), ScaleType = Enum.ScaleType.Slice, SliceCenter = meta.slice, SliceScale = math.min(P.w / meta.width, P.h / meta.height), ImageTransparency = 1, ZIndex = 3, Parent = world })
		Art.apply(panel, "ui_panel_summary")
	end
	-- Everything on the panel, in the panel's own place (its full size).
	local content = Ui.new("Frame", { Name = "Card", BackgroundTransparency = 1, Position = UDim2.fromOffset(P.x, P.y), Size = UDim2.fromOffset(P.w, P.h), ZIndex = 4, Parent = world })
	local inner = Ui.new("Frame", { Name = "Content", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = content })

	------------------------------------------------------------------------------------
	-- The unlock strip: the new topping, its name and "UNLOCKED!", centred as one group.
	local banner: Frame? = nil
	local bannerRest = Vector2.zero
	local plate: GuiObject? = nil
	local plateFade: Fader? = nil
	local topping: ImageLabel? = nil
	local toppingAt = Vector2.zero -- the topping's place at rest, in the world's own units
	local toppingPx = 0
	local unlockName: TextLabel? = nil
	local unlockNameScale: UIScale? = nil
	local stamp: Widgets.Lettering? = nil
	local stampScale: UIScale? = nil
	local stampFade: Fader? = nil
	local bannerExtras: Fader? = nil
	if unlock and L.banner then
		local B = L.banner
		local frame = Ui.new("Frame", { Name = "Unlock", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(B.x + B.w / 2, B.y + B.h / 2), Size = UDim2.fromOffset(B.w, B.h), ZIndex = 4, Parent = inner })
		banner = frame
		bannerRest = Vector2.new(B.x + B.w / 2, B.y + B.h / 2)
		local lip = 0
		if Art.has("lvl_banner") then
			plate = Widgets.piece("Plate", "lvl_banner", Assets.Meta.levelBanner, s, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), ZIndex = 1, Parent = frame })
			lip = Assets.Meta.levelBanner.lip * s
		else
			-- No strip art (a fresh place before upload): the plain strip the card had before.
			plate = Ui.new("Frame", { Name = "Plate", BackgroundColor3 = C.paper, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), ZIndex = 1, Parent = frame }, { Ui.corner(12), Ui.stroke(C.actionEdge, 2) })
		end
		plateFade = fader(plate :: GuiObject)
		local ingredient = Recipes.Ingredients[unlock.topping]
		local toppingName = if ingredient then ingredient.name else unlock.topping
		local pizzas = {}
		for _, id in unlock.recipes do
			local r = Recipes.ById[id]
			if r then
				table.insert(pizzas, r.name)
			end
		end
		local pizzaArt = LevelUpCard.unlockPicture(level)
		if pizzaArt and not Art.has(pizzaArt) then
			pizzaArt = nil
		end
		local twoLines = not compact
		local note = LevelUpPlan.pizzaNote(toppingName, pizzas, not twoLines)
		local faceH = B.h - lip
		local mainY = if note and twoLines then math.round(faceH * 0.38) else math.round(faceH / 2)
		local textSize = if note and twoLines then math.round(L.bannerText * 0.88) else L.bannerText
		local stampL = Widgets.lettering(scratch, LevelUpPlan.UNLOCKED, textSize, LOOK.stamp, "Stamp")
		stamp = stampL
		local nameW = Widgets.textWidth(scratch, toppingName, Theme.Font.display, textSize)
		local iconPx = math.min(L.bannerIcon, math.round(faceH * 0.72))
		local gap = math.round(textSize * 0.32)
		local noteW = if note and not twoLines then Widgets.textWidth(scratch, note, Theme.Font.bodyBold, L.bannerNote) else 0
		local total = iconPx + gap + nameW + gap + stampL.w + (if noteW > 0 then gap + noteW else 0)
		local bx = math.round((B.w - total) / 2)
		-- The topping is the gift's hero: it drops in front of everything on the panel.
		local icon = Ui.new("ImageLabel", { Name = "Topping", BackgroundTransparency = 1, ImageTransparency = 1, ScaleType = Enum.ScaleType.Stretch, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(iconPx, iconPx), ZIndex = 6, Parent = world })
		if ingredient then
			Art.apply(icon, "topping_" .. ingredient.art .. "_1")
		end
		topping = icon
		toppingAt = Vector2.new(P.x + B.x + bx + iconPx / 2, P.y + B.y + mainY)
		toppingPx = iconPx
		bx += iconPx + gap
		local nameLabel = Ui.text({ Name = "Name", Text = toppingName, FontFace = Theme.Font.display, TextSize = textSize, TextColor3 = LIGHT.onGreen, TextTransparency = 1, TextWrapped = false, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(bx + nameW / 2, mainY), Size = UDim2.fromOffset(nameW + 4, math.ceil(textSize * 1.3)), ZIndex = 3, Parent = frame })
		unlockName = nameLabel
		unlockNameScale = Ui.new("UIScale", { Name = "MotionScale", Scale = 1, Parent = nameLabel })
		bx += nameW + gap
		stampL.root.Position = UDim2.fromOffset(bx + stampL.w / 2, mainY - math.round(textSize * 0.02))
		stampL.root.Rotation = -3
		stampL.root.ZIndex = 4
		stampL.root.Parent = frame
		stampScale = Ui.new("UIScale", { Name = "MotionScale", Scale = 1, Parent = stampL.root })
		stampFade = fader(stampL.root)
		bx += stampL.w + gap
		local extras = Ui.new("Frame", { Name = "Extras", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 3, Parent = frame })
		if note then
			Ui.text({ Name = "Pizzas", Text = note, FontFace = Theme.Font.bodyBold, TextSize = L.bannerNote, TextColor3 = LIGHT.note, TextWrapped = false, TextXAlignment = if twoLines then Enum.TextXAlignment.Center else Enum.TextXAlignment.Left, AnchorPoint = Vector2.new(0, 0.5), Position = if twoLines then UDim2.fromOffset(0, math.round(faceH * 0.78)) else UDim2.fromOffset(bx, mainY), Size = if twoLines then UDim2.fromOffset(B.w, math.ceil(L.bannerNote * 1.3)) else UDim2.fromOffset(noteW, math.ceil(L.bannerNote * 1.3)), Parent = extras })
		end
		if pizzaArt then
			local px = math.round(faceH * 0.9)
			local pizza = Ui.new("ImageLabel", { Name = "Pizza", BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromOffset(B.w - math.round(14 * s) - 4, math.round(faceH / 2)), Size = UDim2.fromOffset(px, px), Parent = extras })
			Art.apply(pizza, pizzaArt)
		end
		bannerExtras = fader(extras)
	end

	------------------------------------------------------------------------------------
	-- "Choose 1 perk!" with its one in gold, its quiet note, and the answer that replaces it.
	local chooseFrame = Ui.new("Frame", { Name = "Choose", BackgroundTransparency = 1, Position = UDim2.fromOffset(L.choose.x, L.choose.y), Size = UDim2.fromOffset(L.choose.w, L.choose.h), ZIndex = 4, Parent = inner })
	local function line(name: string): (Frame, UIScale)
		local row = Ui.new("Frame", { Name = name, BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(0, L.choose.h), Parent = chooseFrame })
		return row, Ui.new("UIScale", { Name = "MotionScale", Scale = 1, Parent = row })
	end
	-- Lays pieces left to right on a row, centred on its middle.
	local function lay(row: Frame, pieces: { { gui: GuiObject, w: number, gap: number } })
		local total = 0
		for _, piece in pieces do
			total += piece.w + piece.gap
		end
		local x = -total / 2
		for _, piece in pieces do
			x += piece.gap
			piece.gui.AnchorPoint = Vector2.new(0.5, 0.5)
			piece.gui.Position = UDim2.new(0.5, x + piece.w / 2, 0.5, 0)
			piece.gui.Parent = row
			x += piece.w
		end
	end
	local function words(name: string, text: string, size: number, colour: Color3): (TextLabel, number)
		local w = Widgets.textWidth(scratch, text, Theme.Font.display, size)
		return Ui.text({ Name = name, Text = text, FontFace = Theme.Font.display, TextSize = size, TextColor3 = colour, TextWrapped = false, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromOffset(w + 4, math.ceil(size * 1.3)) }), w
	end
	local noteText = "•  " .. LevelUpPlan.CHOOSE_NOTE
	local noteGap = math.round(L.chooseText * 0.4)
	local askRow, askScale = line("Row")
	local before, amount, after = string.match(LevelUpPlan.CHOOSE, "^(.-)%s*(%d+)%s*(.*)$")
	local space = math.round(L.chooseText * 0.28)
	local askPieces = {}
	local one: Widgets.Lettering? = nil
	local oneRest = 0
	if amount then
		local a, aw = words("Words", before, L.chooseText, C.ink)
		table.insert(askPieces, { gui = a, w = aw, gap = 0 })
		local gold = Widgets.lettering(scratch, amount, math.round(L.chooseText * 1.15), LOOK.number, "One")
		one = gold
		table.insert(askPieces, { gui = gold.root, w = gold.glyph, gap = space })
		local b, bw = words("WordsAfter", after, L.chooseText, C.ink)
		table.insert(askPieces, { gui = b, w = bw, gap = space })
	else
		local a, aw = words("Words", LevelUpPlan.CHOOSE, L.chooseText, C.ink)
		table.insert(askPieces, { gui = a, w = aw, gap = 0 })
	end
	local askNote, askNoteW = words("When", noteText, L.chooseNote, C.mutedInk)
	table.insert(askPieces, { gui = askNote, w = askNoteW, gap = noteGap })
	lay(askRow, askPieces)
	if one then
		oneRest = one.root.Position.X.Offset
	end
	local askFade = fader(askRow, { askNote })
	local askNoteFade = fader(askNote)
	-- The answer: "<perk>!" and the same quiet note.
	local answerRow, answerScale = line("Picked")
	local answer = Ui.text({ Name = "Words", Text = "", FontFace = Theme.Font.display, TextSize = L.chooseText, TextColor3 = C.ink, TextWrapped = false, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromOffset(4, math.ceil(L.chooseText * 1.3)) })
	local answerNote = words("When", noteText, L.chooseNote, C.mutedInk)
	lay(answerRow, { { gui = answer, w = 0, gap = 0 }, { gui = answerNote, w = askNoteW, gap = noteGap } })
	local answerFade = fader(answerRow)
	light(answerFade, 0)
	local failNote = Ui.text({ Name = "Note", Text = LevelUpPlan.SAVE_FAILED, FontFace = Theme.Font.bodyBold, TextSize = math.max(L.chooseNote, Theme.Type.primary), TextColor3 = C.tomato, TextWrapped = false, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), Visible = false, Parent = chooseFrame })

	------------------------------------------------------------------------------------
	-- The card's clock and what the player has done.
	-- With the summary's bar at hand the level-up starts there: the bar trembles and throws a
	-- spark to the middle of the screen, which sets it off.
	local bar: GuiObject? = if stage and stage.bar and stage.bar.Parent and not reduced then stage.bar else nil
	local TREMBLE = 0.26
	local startAt = if replay then READY elseif bar then T.spark - TREMBLE else T.burst - 0.07
	local t0 = Motion.now() - startAt
	local now = startAt
	local armAt = if replay then READY else READY - 0.2
	local lastFired = -math.huge
	local chosen: { k: number, tc: number }? = nil
	local undo: { k: number, v0: number, at: number }? = nil
	local saved = false
	-- When the pick was heard to begin, less the press: the press itself when the save's yes
	-- came before the card sprang, later when it came late (the pick has its moment either way).
	local heardAt = -math.huge
	local homeAt: number? = nil
	local refusedAt = -math.huge
	local refusedCard = 0
	local flipped, landed = false, false
	local gone = false
	local choose: (number) -> ()
	local skip: () -> ()

	local function mayPress(): boolean
		return not gone and chosen == nil and now >= armAt
	end

	------------------------------------------------------------------------------------
	-- The perk cards.
	local perks = Ui.new("Frame", { Name = "Perks", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 6, Parent = inner })
	local cards: { Card } = {}
	local hasCard, hasPill = Art.has("lvl_card"), Art.has("lvl_pill")
	local everyPicture = Art.has(GLINT)
	for _, perk in offer do
		local picture = LevelUpPlan.Pictures[perk.id]
		if not picture then
			everyPicture = false
		else
			for _, piece in picture.pieces do
				everyPicture = everyPicture and Art.has(piece.art)
			end
		end
	end
	local cardCorner = Assets.Meta.levelCard.corner * s

	for i, perk in offer do
		local box = L.cards[i]
		local slot = Ui.new("Frame", { Name = perk.id, BackgroundTransparency = 1, Position = UDim2.fromOffset(box.x, box.y), Size = UDim2.fromOffset(box.w, box.h), ZIndex = i, Parent = perks })
		local float = Ui.new("Frame", { Name = "Float", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = slot })
		local body = Ui.new("Frame", { Name = "Body", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), ZIndex = 2, Parent = float })
		local scale = Ui.new("UIScale", { Name = "MotionScale", Scale = 1, Parent = body })
		-- A gold light round the card for a pointer over it and for the chosen one.
		local halo = Shine.edgeGlow(body, { colour = LIGHT.gold, opacity = 0.7, layers = if compact then 6 else 9, step = if compact then 2 else 3, z = 0 })
		halo.root.Position = UDim2.new(0.5, 0, 0.5, -L.lip / 2)
		halo.root.Size = UDim2.new(1, 0, 1, -L.lip)
		halo.setCorner(cardCorner)
		halo.setLevel(0)
		local surface: GuiObject
		if hasCard then
			surface = Widgets.piece("Surface", "lvl_card", Assets.Meta.levelCard, s, { Size = UDim2.fromScale(1, 1), ZIndex = 1, Parent = body })
		else
			local sm = Assets.Meta.buttonSecondary
			local image = Ui.new("ImageLabel", { Name = "Surface", BackgroundTransparency = 1, BackgroundColor3 = C.paper, Size = UDim2.fromScale(1, 1), ScaleType = Enum.ScaleType.Slice, SliceCenter = sm.slice, SliceScale = if compact then 0.35 else 0.5, ZIndex = 1, Parent = body })
			if not Art.apply(image, "ui_button_secondary_idle") then
				image.BackgroundTransparency = 0
				Ui.corner(14).Parent = image
				Ui.stroke(C.actionEdge, 2).Parent = image
			end
			surface = image
		end
		-- The card's face without its lip: sweeps of light are clipped to it.
		local face = Ui.new("Frame", { Name = "Face", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 1, -L.lip), ZIndex = 2, Parent = body })

		local pieces = {}
		local glints = {}
		local pictureFrame: Frame? = nil
		local pictureScale: UIScale? = nil
		if everyPicture then
			local def = LevelUpPlan.Pictures[perk.id]
			local pf = Ui.new("Frame", { Name = "Picture", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(L.picture.x + L.picture.w / 2, L.picture.y + L.picture.h / 2), Size = UDim2.fromOffset(L.picture.w, L.picture.h), ZIndex = 3, Parent = body })
			pictureFrame = pf
			pictureScale = Ui.new("UIScale", { Name = "MotionScale", Scale = 1, Parent = pf })
			for j, piece in def.pieces do
				local pieceHolder = Ui.new("Frame", { Name = "Piece" .. j, BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(piece.x, piece.y), Size = UDim2.fromScale(piece.size, piece.size), Rotation = piece.turn, ZIndex = j, Parent = pf })
				-- A coin flips by narrowing, so its picture is stretched inside its square holder.
				local image = Ui.new("ImageLabel", { Name = "Image", BackgroundTransparency = 1, ScaleType = if piece.art == "icon_coin" then Enum.ScaleType.Stretch else Enum.ScaleType.Fit, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), Parent = pieceHolder })
				Art.apply(image, piece.art)
				table.insert(pieces, { holder = pieceHolder, image = image, piece = piece })
			end
			for j, g in def.glints do
				local px = math.max(8, math.round(L.picture.w * g.size))
				local image = Ui.new("ImageLabel", { Name = "Glint" .. j, BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(g.x, g.y), Size = UDim2.fromOffset(px, px), ZIndex = 10 + j, Parent = pf })
				Art.apply(image, GLINT)
				table.insert(glints, { image = image, px = px, k = i + j * 0.5, underCheck = LevelUpPlan.checkCovers(L, i, g) })
			end
		end

		-- The name: as large as the plan asks, smaller only if the card is too narrow for it.
		local nameSize = L.nameSize
		local nameW = Widgets.textWidth(scratch, perk.name, Theme.Font.display, nameSize)
		if nameW > L.name.w - 8 then
			nameSize = math.max(if compact then Theme.Type.compactHeading else 20, math.floor(nameSize * (L.name.w - 8) / nameW))
		end
		local nameL = Widgets.lettering(scratch, perk.name, nameSize, LOOK.name, "Name")
		nameL.root.Position = UDim2.fromOffset(L.name.x + L.name.w / 2, L.name.y + L.name.h / 2)
		nameL.root.ZIndex = 4
		nameL.root.Parent = body
		local nameScale = Ui.new("UIScale", { Name = "MotionScale", Scale = 1, Parent = nameL.root })

		-- The benefit on its mint pill: the amount in gold lettering, one and a half times its
		-- words; the words on two lines where the plan gave the pill room for them.
		local pill: GuiObject? = nil
		if hasPill then
			pill = Widgets.piece("Pill", "lvl_pill", Assets.Meta.levelPill, s, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(L.pill.x + L.pill.w / 2, L.pill.y + L.pill.h / 2), Size = UDim2.fromOffset(L.pill.w, L.pill.h), ZIndex = 3, Parent = body })
		end
		local lead, rest = LevelUpPlan.benefitParts(Progression.benefit(perk.effect))
		rest = (string.gsub(rest, "^%s+", ""))
		local benefit = Ui.new("Frame", { Name = "Benefit", BackgroundTransparency = 1, Position = UDim2.fromOffset(L.pill.x, L.pill.y), Size = UDim2.fromOffset(L.pill.w, L.pill.h - math.round(2 * s)), ZIndex = 4, Parent = body })
		local padX = math.max(math.round(10 * s), 6)
		local room = L.pill.w - 2 * padX
		local amountScale: UIScale? = nil
		local amountW, gapW = 0, 0
		local amountL: Widgets.Lettering? = nil
		if lead ~= "" then
			amountL = Widgets.lettering(scratch, lead, L.amountSize, LOOK.number, "Amount")
			amountW, gapW = amountL.glyph, math.ceil(L.benefitSize * 0.45)
		end
		local wordsSize = L.benefitSize
		local wordsW = Widgets.textWidth(scratch, rest, Theme.Font.bodyBold, wordsSize)
		if L.benefitLines == 1 and amountW + gapW + wordsW > room then
			-- The words give way before anything else does (never under the text floor).
			wordsSize = math.max(if compact then Theme.Type.secondary else Theme.Type.primary, math.floor(wordsSize * (room - amountW - gapW) / wordsW))
			wordsW = math.min(Widgets.textWidth(scratch, rest, Theme.Font.bodyBold, wordsSize), room - amountW - gapW)
		elseif L.benefitLines > 1 then
			wordsW = math.min(wordsW, room - amountW - gapW)
		end
		local startX = (L.pill.w - (amountW + gapW + wordsW)) / 2
		if amountL then
			amountL.root.Position = UDim2.new(0, startX + amountW / 2, 0.5, 0)
			amountL.root.Parent = benefit
			amountScale = Ui.new("UIScale", { Name = "MotionScale", Scale = 1, Parent = amountL.root })
		end
		Ui.text({ Name = "Words", Text = rest, FontFace = Theme.Font.bodyBold, TextSize = wordsSize, TextColor3 = LIGHT.onMint, TextWrapped = L.benefitLines > 1, TextXAlignment = if L.benefitLines > 1 then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, startX + amountW + gapW - 2, 0.5, 0), Size = UDim2.new(0, wordsW + 4, 1, -4), Parent = benefit })

		-- The chosen card's check: the supplied ivory mark on a green disc (an interface mark),
		-- inside the corner where neither it nor the growing card reaches the line above
		-- (LevelUpPlan.checkClear).
		local check: Frame? = nil
		local checkScale: UIScale? = nil
		local checkFade: Fader? = nil
		if Art.has(CHECK) then
			local px, inset = LevelUpPlan.check(L)
			local disc = Ui.new("Frame", { Name = "Check", BackgroundColor3 = C.success, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -inset, 0, inset), Size = UDim2.fromOffset(px, px), ZIndex = 8, Parent = body }, {
				Ui.round(),
				Ui.new("UIStroke", { Color = WHITE, Thickness = math.max(2, math.round(px * 0.08)) }),
			})
			local image = Ui.new("ImageLabel", { Name = "Mark", BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.66, 0.66), Parent = disc })
			Art.apply(image, CHECK)
			check = disc
			checkScale = Ui.new("UIScale", { Name = "MotionScale", Scale = 1, Parent = disc })
			-- Unseen until a pick, not hidden: a hidden picture is only fetched when it shows.
			local unseen = fader(disc)
			light(unseen, 0)
			checkFade = unseen
		end

		-- The hit area never moves: it is the card's place on the panel.
		local button = Ui.new("Frame", { Name = (perk.name:gsub("%W", "")) .. "Button", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 3, Parent = slot })
		local hit = Ui.new("TextButton", { Name = "Hit", Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = button })

		local skipFade: { Instance } = { halo.root }
		if check then
			table.insert(skipFade, check)
		end
		if pictureFrame then
			table.insert(skipFade, pictureFrame)
		end
		local c: Card = {
			id = perk.id,
			name = perk.name,
			move = MOVES[perk.id] or "hop",
			slot = slot,
			float = float,
			body = body,
			scale = scale,
			surface = surface,
			face = face,
			fade = fader(body, skipFade),
			glow = halo,
			picture = pictureFrame,
			pictureScale = pictureScale,
			pictureFade = if pictureFrame then fader(pictureFrame) else nil,
			pieces = pieces,
			glints = glints,
			nameScale = nameScale,
			pill = pill,
			pillW = L.pill.w,
			amountScale = amountScale,
			check = check,
			checkScale = checkScale,
			checkFade = checkFade,
			hit = hit,
			hover = 0,
			hoverTo = 0,
			lean = 0,
			down = 0,
			downTo = 0,
			sheenAt = -math.huge,
		}
		cards[i] = c
		light(c.fade, 0)
		if c.pictureFade then
			light(c.pictureFade, 0)
		end

		hit.MouseEnter:Connect(function()
			if mayPress() then
				c.hoverTo = 1
			end
		end)
		hit.MouseMoved:Connect(function(x: number)
			local w = hit.AbsoluteSize.X
			if w > 0 then
				c.lean = math.clamp(((x - hit.AbsolutePosition.X) / w - 0.5) * 2, -1, 1)
			end
		end)
		hit.MouseLeave:Connect(function()
			c.hoverTo = 0
			if not chosen then
				c.downTo = 0
			end
		end)
		hit.MouseButton1Down:Connect(function()
			if mayPress() then
				Motion.sound("levelup.card.press")
				c.downTo = 1
			end
		end)
		hit.MouseButton1Up:Connect(function()
			if not chosen then
				c.downTo = 0
			end
		end)
		hit.Activated:Connect(function()
			if now < armAt then
				skip()
			elseif mayPress() and os.clock() - lastFired >= Theme.Motion.repeatGuard then
				lastFired = os.clock()
				choose(i)
			end
		end)
	end

	------------------------------------------------------------------------------------
	-- The title: [marks] hat L E V E L n! [marks], one group that is the hero until it settles
	-- on the panel. Its pieces lie round the group's own middle.
	local hero = Ui.new("Frame", { Name = "Title", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(0, 0), ZIndex = 5, Parent = world })
	local heroScale = Ui.new("UIScale", { Name = "MotionScale", Scale = 1, Parent = hero })
	local word, numberText = LevelUpPlan.titleWords(level)
	local size = L.titleSize
	local hasHat, hasBurst = Art.has("lvl_hat"), Art.has("lvl_burst")
	local hatW = if hasHat then math.round(L.hat * Assets.Meta.levelHat.aspect) else 0
	-- The gaps the title had as two pieces of lettering (each with its outline's room).
	local padWord = math.ceil(size * LOOK.word.stroke) + 2
	local padNumber = math.ceil(L.numberSize * LOOK.number.stroke) + 2
	local gapHat = (if hasHat then math.round(size * 0.06) else 0) + padWord
	local gapNumber = padWord + math.round(size * 0.1) + padNumber
	local letters: { { l: Widgets.Lettering, scale: UIScale, fade: Fader, x: number } } = {}
	local wordW = 0
	for ch in string.gmatch(word, ".") do
		local l = Widgets.lettering(scratch, ch, size, LOOK.word, "Letter")
		table.insert(letters, { l = l, scale = Ui.new("UIScale", { Name = "MotionScale", Scale = 1, Parent = l.root }), fade = fader(l.root), x = 0 })
		wordW += l.glyph
	end
	local newL = Widgets.lettering(scratch, numberText, L.numberSize, LOOK.number, "Number")
	local oldL = Widgets.lettering(scratch, tostring(level - 1), math.round(L.numberSize * 0.85), LOOK.pale, "Before")
	local groupW = hatW + gapHat + wordW + gapNumber + newL.glyph + padNumber
	local x = -groupW / 2
	local hatX = x + hatW / 2
	x += hatW + gapHat
	local wordLeft = x
	for _, letter in letters do
		letter.x = x + letter.l.glyph / 2
		x += letter.l.glyph
		letter.l.root.ZIndex = 3
		letter.l.root.Parent = hero
		light(letter.fade, 0)
	end
	x += gapNumber
	local NX = x + newL.glyph / 2
	-- Until the hat arrives the words alone are centred.
	local wordsMid = (wordLeft + NX + newL.glyph / 2) / 2
	local numberY = -math.round(size * 0.03)
	newL.root.ZIndex = 5
	newL.root.Parent = hero
	local newScale = Ui.new("UIScale", { Name = "MotionScale", Scale = 1, Parent = newL.root })
	local newFade = fader(newL.root)
	light(newFade, 0)
	oldL.root.ZIndex = 4
	oldL.root.Parent = hero
	-- The number that is knocked away is not part of the finished title: layout checks skip it.
	for _, d in oldL.root:GetDescendants() do
		if d:IsA("TextLabel") then
			d:SetAttribute("AuditSkip", true)
		end
	end
	local oldScale = Ui.new("UIScale", { Name = "MotionScale", Scale = 1, Parent = oldL.root })
	local oldFade = fader(oldL.root)
	light(oldFade, 0)
	local hat: ImageLabel? = nil
	local hatY = -math.round(size * 0.04)
	if hasHat then
		local image = Ui.new("ImageLabel", { Name = "Hat", BackgroundTransparency = 1, ImageTransparency = 1, ScaleType = Enum.ScaleType.Stretch, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(hatX, hatY), Size = UDim2.fromOffset(hatW, L.hat), ZIndex = 6, Parent = hero })
		Art.apply(image, "lvl_hat")
		hat = image
	end
	local marks: { { image: ImageLabel, x: number, dir: number } } = {}
	local markY = math.round(size * 0.06)
	if hasBurst then
		local burstW = math.round(L.burst * Assets.Meta.levelBurst.aspect)
		local gapBurst = math.round(size * 0.3 - burstW * Assets.Meta.levelBurst.side)
		for i, at in { -groupW / 2 - gapBurst - burstW / 2, groupW / 2 + gapBurst + burstW / 2 } do
			local mark = Ui.new("ImageLabel", { Name = if i == 1 then "MarkLeft" else "MarkRight", BackgroundTransparency = 1, ImageTransparency = 1, ScaleType = Enum.ScaleType.Stretch, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(at, markY), Size = UDim2.fromOffset(burstW, L.burst), ZIndex = 1, Parent = hero })
			Art.apply(mark, "lvl_burst")
			if i == 2 then
				-- The same piece, mirrored.
				local canvas = Assets.Meta.levelBurst.size
				local full = Art.size("lvl_burst") or Vector2.new(canvas, canvas)
				mark.ImageRectOffset = Vector2.new(full.X, 0)
				mark.ImageRectSize = Vector2.new(-full.X, full.Y)
			end
			table.insert(marks, { image = mark, x = at, dir = if i == 1 then 1 else -1 })
		end
	end
	-- Under the number: a shadow that grows as the new one comes down, and the puff it raises.
	-- shade(k, o): the shadow at k of its size and o of its darkness.
	local shade: (number, number) -> ()
	if Art.has(SHADOW) then
		local m = Assets.Meta.fxShadow
		local w = size * 1.9 / m.wide
		local image = Ui.new("ImageLabel", { Name = "Shadow", BackgroundTransparency = 1, ImageTransparency = 1, ScaleType = Enum.ScaleType.Stretch, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(NX, size * 0.56), Size = UDim2.fromOffset(w, w / m.aspect), ZIndex = 2, Parent = hero })
		Art.apply(image, SHADOW)
		shade = function(k: number, o: number)
			image.Size = UDim2.fromOffset(w * k, w / m.aspect * k)
			image.ImageTransparency = 1 - clamp01(o)
		end
	else
		local drawn = Shine.glowShape(hero, math.round(size * 1.5), LIGHT.shadow, 2)
		drawn.root.Position = UDim2.fromOffset(NX, size * 0.56)
		drawn.root.Size = UDim2.fromOffset(size * 1.7, size * 0.42)
		shade = function(k: number, o: number)
			drawn.set(k, 1 - 0.75 * o)
		end
	end
	shade(0.3, 0)
	-- The puff: Astra's eight frames, their ground at the number's foot, or the dust puff.
	local puffArt = if Art.has(PUFF) then PUFF else DUST
	local puffW = size * 2.6
	local puff = Ui.new("ImageLabel", { Name = "Puff", BackgroundTransparency = 1, ImageTransparency = 1, ScaleType = if puffArt == PUFF then Enum.ScaleType.Stretch else Enum.ScaleType.Fit, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(NX - size * 0.1, size * 0.3), Size = UDim2.fromOffset(size * 2.4, size * 2.4), ZIndex = 2, Parent = hero })
	Art.apply(puff, puffArt)
	if puffArt == PUFF then
		local m = Assets.Meta.fxPuff
		local cellW, cellH = m.width / m.cols, m.height / m.rows
		local puffH = puffW * cellH / cellW
		puff.ImageRectSize = Vector2.new(cellW, cellH)
		puff.Size = UDim2.fromOffset(puffW, puffH)
		puff.Position = UDim2.fromOffset(NX, size * 0.52 - (m.ground - 0.5) * puffH)
	end
	-- The streak of light the new number falls down, where the beam is in the place.
	local streak: ImageLabel? = nil
	if Art.has(RAY) then
		local image = Ui.new("ImageLabel", { Name = "Streak", BackgroundTransparency = 1, ImageColor3 = LIGHT.ray, ImageTransparency = 1, ScaleType = Enum.ScaleType.Stretch, AnchorPoint = Vector2.new(0.5, 1), Size = UDim2.fromOffset(size * 1.5, size * 4), ZIndex = 2, Parent = hero })
		Art.apply(image, RAY)
		streak = image
	end
	local heroRestY = P.y + math.round(L.title.h * LevelUpPlan.PICTURE.titleCentre / LevelUpPlan.PICTURE.titleRow)

	------------------------------------------------------------------------------------
	-- In front of everything, for moments only: sparkles, coins, the flash, the pieces that fly.
	local front = Ui.new("Frame", { Name = "Front", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 3, Parent = holder })
	local sparks: { ImageLabel } = {}
	for i = 1, 14 do
		sparks[i] = sparkle(math.round(46 * fxS), if i % 3 == 0 then LIGHT.spark else LIGHT.gold, 2, front)
	end
	local bits: { { image: ImageLabel, vx: number, vy: number, size: number, spin: number } } = {}
	rnd = Random.new(11)
	for i = 1, 12 do
		table.insert(bits, { image = sparkle(math.round(30 * fxS), if i % 4 == 0 then LIGHT.spark else LIGHT.gold, 2, front), vx = (rnd:NextNumber() - 0.5) * 1500, vy = -260 - rnd:NextNumber() * 760, size = 0.35 + rnd:NextNumber() * 0.75, spin = (rnd:NextNumber() - 0.5) * 900 })
	end
	local coins: { { image: ImageLabel, vx: number, vy: number, spin: number, phase: number } } = {}
	rnd = Random.new(21)
	for _ = 1, 8 do
		local px = math.round(54 * fxS)
		local image = Ui.new("ImageLabel", { Name = "Coin", BackgroundTransparency = 1, ImageTransparency = 1, ScaleType = Enum.ScaleType.Stretch, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(px, px), ZIndex = 2, Parent = front })
		Art.apply(image, "icon_coin")
		table.insert(coins, { image = image, vx = (rnd:NextNumber() - 0.5) * 640, vy = -520 - rnd:NextNumber() * 420, spin = 9 + rnd:NextNumber() * 9, phase = rnd:NextNumber() * 6 })
	end
	local pickFlare = Shine.glowShape(front, math.round(300 * s), LIGHT.gold, 1)
	pickFlare.set(1, 1)
	local flyPerk: Frame? = nil
	local flyTopping = Ui.new("ImageLabel", { Name = "FlyTopping", BackgroundTransparency = 1, ImageTransparency = 1, ScaleType = Enum.ScaleType.Fit, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(math.max(toppingPx, 20), math.max(toppingPx, 20)), ZIndex = 3, Parent = front })
	if toppingArt then
		Art.apply(flyTopping, toppingArt)
	end
	local flash = Ui.new("Frame", { Name = "Flash", BackgroundColor3 = LIGHT.flash, BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 4, Parent = holder })
	ScreenArea.coverSides(flash)
	local jump = sparkle(math.round(70 * fxS), LIGHT.gold, 3, front)
	-- Sparkles that come and go round the panel while the cards wait, and round the chosen card.
	local twinkles: { ImageLabel } = {}
	for i = 1, 6 do
		twinkles[i] = sparkle(math.round(34 * fxS), if i % 2 == 0 then LIGHT.spark else LIGHT.gold, 2, front)
	end

	-- Where a piece of another layer is, in this layer's units.
	local function placeOf(target: GuiObject?): Vector2?
		if not target or not target.Parent then
			return nil
		end
		local at = target.AbsolutePosition + target.AbsoluteSize / 2 - holder.AbsolutePosition
		return Vector2.new(at.X / unit, at.Y / unit)
	end

	------------------------------------------------------------------------------------
	-- Sound: each beat's cue, on the card's clock.
	local cues: { Cue } = {}
	local function cue(at: number, voice: string, pitch: number, gain: number, delay: number?)
		if at < math.huge then
			table.insert(cues, { at = LevelUpPlan.unwarp(T, at) + (delay or 0), voice = voice, pitch = pitch, gain = gain })
		end
	end
	if bar then
		cue(T.spark, "note", NOTE.G5, 0.5)
	end
	cue(T.burst, "whoosh", 0.9, 1)
	cue(T.burst, "thump", 1, 0.5)
	for i, note in { NOTE.C5, NOTE.D5, NOTE.E5, NOTE.G5, NOTE.A5 } do
		cue(T.letters + (i - 1) * FEEL.letterGap, "note", note, 0.8)
	end
	cue(T.old, "note", NOTE.G4, 0.7)
	for i = 0, 2 do
		cue(T.wobble, "tick", if i == 1 then 1.7 else 1.5, 0.5, i * 0.07)
	end
	cue(T.fall, "whoosh", 1.5, 0.5)
	cue(T.hit, "thump", 0.85, 1)
	for _, note in { NOTE.C5, NOTE.E5, NOTE.G5, NOTE.C6 } do
		cue(T.hit, "note", note, 0.65, 0.05)
	end
	cue(T.hit, "bell", NOTE.C6, 0.5, 0.08)
	cue(T.marks, "note", NOTE.E6, 0.35)
	cue(T.marks, "note", NOTE.G6, 0.35, 0.05)
	cue(T.hatL, "note", NOTE.G5, 0.5)
	cue(T.hatL, "note", NOTE.E5, 0.45, 0.09)
	cue(T.rise, "whoosh", 1, 0.5)
	cue(T.pep, "whoosh", 1.4, 0.35)
	cue(T.pepL, "thump", 1, 0.7)
	for i, delay in { 0.1, 0.19, 0.27, 0.36, 0.46 } do
		cue(T.pepL, "tick", 0.8 - i * 0.04, 0.35, delay)
	end
	cue(T.name, "note", NOTE.E5, 0.55)
	cue(T.stampHit, "thump", 1.1, 0.75)
	cue(T.stampHit, "note", NOTE.G5, 0.8, 0.03)
	cue(T.stampHit, "note", NOTE.C6, 0.8, 0.1)
	cue(T.open, "whoosh", 1.1, 0.55)
	cue(T.choose, "note", NOTE.E5, 0.55)
	cue(T.choose, "note", NOTE.G5, 0.55, 0.09)
	for i = 1, n do
		cue(LevelUpPlan.dealStart(T, i), "tick", 1.2, 0.4)
		cue(LevelUpPlan.dealStart(T, i), "note", ({ NOTE.C5, NOTE.E5, NOTE.G5 })[i] or NOTE.G5, 0.6, 0.05)
	end
	local late: { Cue } = {}
	local function fire(list: { Cue }, a: number, b: number)
		for _, c in list do
			if c.at > a and c.at <= b then
				Motion.hook("cue", c.voice, c.pitch, c.gain, "levelup")
			end
		end
	end
	local function lateCue(at: number, voice: string, pitch: number, gain: number)
		table.insert(late, { at = at, voice = voice, pitch = pitch, gain = gain })
	end

	------------------------------------------------------------------------------------
	-- One card at a moment. tt: the staging's clock; v: seconds since the chosen card sprang
	-- (under 0 while it is squeezed); v2: seconds since the reward set off home; ow: how much
	-- of the level-up is still there as it leaves.
	local function renderCard(i: number, t: number, tt: number, v: number, v2: number, ow: number, dt: number, glide: number)
		local c = cards[i]
		local box = L.cards[i]
		local q = tt - LevelUpPlan.dealStart(T, i)
		-- The pointer and the press, eased toward where they are.
		c.hover += (c.hoverTo - c.hover) * math.min(1, dt / FEEL.hoverIn * 2.2)
		c.down += (c.downTo - c.down) * math.min(1, dt / FEEL.pressIn * 2.2)
		if q < 0 then
			light(c.fade, 0)
			c.glow.setLevel(0)
			if c.pictureFade then
				light(c.pictureFade, 0)
			end
			return
		end
		local sp = if reduced then 1 else MotionPlan.sprung(q, SPRING.settle)
		local y = (1 - sp) * STAGE.dealTravel * s
		local r = if reduced then 0 else (1 - MotionPlan.sprung(q, SPRING.wobble)) * LevelUpPlan.dealTilt(i, n)
		local sc = 0.82 + 0.18 * sp
		local o = seg(q, 0, 0.07)
		local picS = if reduced then 1 else 0.2 + 0.8 * MotionPlan.spring(q - 0.12, 3.8, 0.4)
		local picO = seg(q, 0.12, 0.05)
		local bes = q - 0.2
		local turns = 1
		local halo, tint = 0, 0
		local amtS = 1 + (if q > 0.32 and not reduced then 0.55 * ring(q - 0.32, 3, 8) else 0)
		local checkOn = false
		local rock = 0
		local idle = t - READY
		local shaking = i == refusedCard and t - refusedAt < PICK.shake
		local x = 0
		if not chosen then
			if idle > 0 then
				if not reduced then
					-- Never quite at rest: a slow float and sway, each card out of step.
					local ramp = math.min(1, idle / 0.6) * (1 - c.hover)
					y += STAGE.floatPx * s * ramp * math.sin(2 * math.pi * (t / STAGE.floatEvery + i * 0.31))
					r += STAGE.swayDeg * ramp * math.sin(2 * math.pi * (t / STAGE.swayEvery + i * 0.23))
					rock = ramp
				end
				local start = 0.5 + (i - 1) * 0.16
				if idle > start and not reduced then
					-- They take turns: a hop with a wiggle, the picture's own move, the amount's pop.
					local ph = (idle - start) % STAGE.hopEvery
					if ph < 0.4 then
						y -= STAGE.hop * s * math.sin(math.pi * ph / 0.4)
						r += STAGE.hopWiggle * math.sin(2 * math.pi * ph / 0.4) * (1 - ph / 0.4)
					end
					if ph < 0.6 then
						bes = ph
					end
					if ph > 0.12 and ph < 0.7 then
						amtS = 1 + 0.2 * ring(ph - 0.12, 3, 8)
					end
				end
				local sh = (idle + 2.2 - (i - 1) * 0.25) % STAGE.sheenEvery
				if sh < 0.1 and t - c.sheenAt > 1 and not reduced then
					c.sheenAt = t
					Shine.sheen(nil, c.face, { life = 0.55, z = 7, peak = 0.5, inset = Vector2.new(3, 3), corner = UDim.new(0, math.max(math.round(cardCorner) - 3, 0)) })
				end
			end
			local h = c.hover
			y -= FEEL.hoverLift * s * h
			sc *= 1 + (FEEL.hoverGrow - 1) * h
			r += 2.2 * h * c.lean
			picS *= 1 + 0.08 * h
			halo = h
			-- Held down, before it is let go: the squeeze and its warmth show at once.
			sc *= mix(1, FEEL.cardPress, c.down)
			y += 4 * s * c.down
			tint = LIGHT.pressTintStrength * c.down
		elseif i == chosen.k then
			halo = 1
			if v < 0 then
				sc *= mix(1, FEEL.cardPress, c.down)
				y += 4 * s * c.down
				tint = LIGHT.pressTintStrength * c.down
			else
				local pop = PICK.chosenFrom + (PICK.chosenRest - PICK.chosenFrom) * (if reduced then 1 else MotionPlan.spring(v, 3.4, 0.36))
				sc *= pop
				-- It grows from its top edge, so the line above stays clear.
				y += math.max(0, pop - 1) * box.h / 2 - PICK.chosenLift * s * (if reduced then 1 else MotionPlan.spring(v, 3, 0.5))
				r += if reduced then 0 else 3 * wob(v, 3.2, 6)
				tint = LIGHT.pressTintStrength * (1 - seg(v, 0, 0.1))
				picS *= 1 + (if reduced then 0 else 0.3 * ring(v, 2.8, 7))
				bes = v
				turns = 2
				amtS = 1 + (if reduced then 0 else 0.7 * ring(v - 0.08, 3, 7))
				checkOn = v >= PICK.checkAt
				if v2 > 0 then
					picO = 0
				end
				-- With the others gone it takes the middle of the row.
				x = glide
			end
		elseif v >= 0 then
			-- Not picked: it drops, tips and is gone.
			local w = easeIn2(seg(v, 0.02, 0.4))
			y += PICK.othersDrop * s * w
			r += (if i < chosen.k then -PICK.othersTip else PICK.othersTip) * w
			sc *= 1 - (1 - PICK.othersTo) * w
			o *= 1 - seg(v, PICK.othersFadeAt, PICK.othersFade)
		end
		c.float.Position = UDim2.fromOffset(if shaking then LevelUpPlan.shake((t - refusedAt) / PICK.shake) * math.max(s, 0.6) else x, y)
		c.scale.Scale = sc
		c.body.Rotation = r
		light(c.fade, o * ow)
		c.glow.setLevel(halo * o * ow)
		if c.surface:IsA("ImageLabel") then
			c.surface.ImageColor3 = WHITE:Lerp(LIGHT.pressTint, tint)
		end
		-- The picture, with its perk's own move.
		if c.pictureScale and c.pictureFade then
			c.pictureScale.Scale = picS
			light(c.pictureFade, picO * o * ow)
			for j, piece in c.pieces do
				local turn, hop, narrow = piece.piece.turn, 0, 1
				if bes > 0 and not reduced then
					if c.move == "flip" then
						local f = easeInOut(seg(bes - (j - 1) * 0.07, 0, if turns == 2 then 0.6 else 0.34))
						narrow = math.max(0.06, math.abs(math.cos(2 * math.pi * turns * f)))
					elseif c.move == "rattle" then
						local amp, len = if turns == 2 then 17 else 13, if turns == 2 then 0.55 else 0.42
						turn += amp * math.sin(2 * math.pi * (if turns == 2 then 11 else 8) * bes) * (1 - seg(bes, 0, len))
					else
						local hops, len = if turns == 2 then 3 else 2, if turns == 2 then 0.6 else 0.4
						hop = (if turns == 2 then 16 else 12) * s * math.abs(math.sin(math.pi * hops * seg(bes, 0, len)))
					end
				end
				if rock > 0 and bes <= 0 or bes > 0.6 and rock > 0 then
					-- While the card waits its picture rocks a little, between its turns.
					local sway, bob = LevelUpPlan.life(piece.piece, t + i * 0.6, L.picture.w)
					turn += sway * rock
					hop -= bob * rock
				end
				piece.holder.Rotation = turn
				piece.holder.Position = UDim2.new(piece.piece.x, 0, piece.piece.y, -hop)
				piece.image.Size = UDim2.fromScale(narrow, 1)
			end
			for _, g in c.glints do
				local k = if g.underCheck and checkOn then 0 else LevelUpPlan.twinkle(t, g.k)
				g.image.Size = UDim2.fromOffset(g.px * k, g.px * k)
				g.image.Rotation = t * 40
			end
		end
		c.nameScale.Scale = if reduced then 1 else 0.5 + 0.5 * MotionPlan.spring(q - 0.16, 3.8, 0.45)
		if c.pill then
			local grow = if reduced then 1 else 0.5 + 0.5 * MotionPlan.spring(q - 0.22, 3.6, 0.5)
			c.pill.Size = UDim2.fromOffset(c.pillW * grow, L.pill.h)
		end
		if c.amountScale then
			c.amountScale.Scale = amtS
		end
		-- The check lands as one piece, inside the card's corner.
		if c.check and c.checkScale and c.checkFade then
			light(c.checkFade, if checkOn then ow else 0)
			if checkOn then
				local cq = v - PICK.checkAt
				if cq < PICK.checkIn and not reduced then
					local cp = easeIn(cq / PICK.checkIn)
					c.checkScale.Scale = mix(PICK.checkPeak, 1, cp)
					c.check.Rotation = mix(-PICK.checkTurn, 0, cp)
				else
					c.checkScale.Scale = if reduced then 1 else 1 - 0.14 * ring(cq - PICK.checkIn, 4, 11)
					c.check.Rotation = 0
				end
			end
		end
	end

	------------------------------------------------------------------------------------
	-- Every piece for one moment of the card's clock.
	local function render(t: number, dt: number)
		local tt = if reduced then t else LevelUpPlan.warp(T, t)
		local v = -1
		if chosen then
			if undo then
				-- A refused save runs the pick backwards into the press.
				v = undo.v0 * (1 - clamp01((t - undo.at) / PICK.restore))
			else
				v = t - chosen.tc - (if reduced then 0 else PICK.press)
			end
		end
		local picked = chosen ~= nil and v >= 0
		local v2 = if homeAt then t - homeAt else -1
		local leaving = v2 > 0
		local hq = tt - T.hit
		-- The level-up leaves as one piece: it sinks a little, shrinks and is gone.
		local wout = if leaving then easeIn2(seg(v2, PICK.leaveAt, PICK.leave)) else 0
		local ow = if leaving then 1 - seg(v2, PICK.fadeAt, PICK.fade) else 1

		-- The room: warmed and blurred; the view creeps in while the old number worries and
		-- punches in on the landing.
		local warm = easeOut(seg(tt, T.burst, 0.35))
		if leaving then
			warm *= 1 - easeInOut(seg(v2, 0.3, 0.4))
		end
		local creep, punch = 0, 0
		if not reduced then
			creep = easeInOut(seg(tt, T.wobble, T.hit - T.wobble)) * (if hq < 0 then 1 else 1 - easeOut(seg(hq, 0, 0.5)))
			punch = if hq >= 0 then 1 - easeOut(seg(hq, 0, STAGE.punchBack)) else 0
		end
		dim.BackgroundTransparency = 1 - LIGHT.warmRoomStrength * warm
		blur.Size = LIGHT.blur * warm
		if camera then
			-- Someone else set the view (the room re-solved): that is the view to come back to.
			if math.abs(camera.FieldOfView - fovSet) > 0.01 then
				fov0 = camera.FieldOfView
			end
			fovSet = fov0 * (1 - STAGE.creep * creep - STAGE.punchRoom * punch)
			camera.FieldOfView = fovSet
			fovSet = camera.FieldOfView
		end
		scrim(warm)

		-- The summary: gone before the first letter shows, back when the level-up has left.
		local back = if leaving then v2 - PICK.back else -1
		if back >= 0 then
			local sp = if reduced then 1 else MotionPlan.sprung(back, SPRING.settle)
			summary(true, (1 - sp) * 60 * s, 0, 0.92 + 0.08 * sp)
		else
			local p = if reduced then 1 else easeIn2(seg(tt, T.burst - 0.07, 0.14))
			if p >= 1 then
				summary(false, 0, 0, 1)
			else
				summary(true, area.Y * 0.9 * p, 5 * p, 1 - 0.07 * p)
			end
		end

		-- Before the burst: the summary's bar, full, trembles; a spark jumps from its end to the
		-- middle of the screen.
		if bar and bar.Parent then
			if tt < T.burst then
				local a = seg(tt, T.spark - TREMBLE, TREMBLE)
				bar.Rotation = 1.3 * a * math.sin(2 * math.pi * 21 * t)
				local f = seg(tt, T.spark, T.sparkD)
				local from = placeOf(bar)
				if f > 0 and from then
					local fx = from.X + bar.AbsoluteSize.X / 2 / unit
					local e = easeIn2(f)
					jump.ImageTransparency = 0
					jump.Position = UDim2.fromOffset(bez(fx, (fx + cx0) / 2, cx0, e), bez(from.Y, math.min(from.Y, bigY) - 90 * s, bigY, e))
					local px = 70 * fxS * SPARK * (0.5 + 1.1 * f)
					jump.Size = UDim2.fromOffset(px, px)
					jump.Rotation = 240 * f
				else
					jump.ImageTransparency = 1
				end
			else
				bar.Rotation = 0
				jump.ImageTransparency = 1
			end
		end

		-- The flash.
		local fl = 0
		if tt >= T.burst then
			fl = math.max(fl, 0.6 * (1 - easeOut(seg(tt, T.burst, 0.32))))
		end
		if hq >= 0 then
			fl = math.max(fl, 0.34 * (1 - seg(tt, T.hit, 0.2)))
		end
		if tt >= T.pepL then
			fl = math.max(fl, 0.13 * (1 - seg(tt, T.pepL, 0.16)))
		end
		if picked then
			fl = math.max(fl, 0.16 * (1 - seg(v, 0, 0.18)))
		end
		flash.BackgroundTransparency = 1 - (if reduced then fl * 0.5 else fl)

		-- The group: it dips under the topping and the stamp, and punches in.
		local bump = if reduced then 0 else STAGE.dip * s * wob(tt - T.pepL, 4.2, 9) + 4 * s * wob(tt - T.stampHit, 5, 12)
		local cam = 1 + STAGE.punchCard * punch + (if picked and not reduced then 0.018 * ring(v, 3, 9) else 0)
		world.Position = worldRest + UDim2.fromOffset(0, 26 * wout * s + bump)
		worldScale.Scale = (1 - 0.1 * wout) * cam

		local riseP = if reduced then (if tt >= T.rise then 1 else 0) else easeInOut(seg(tt, T.rise, T.riseD))
		local openP = if reduced then (if tt >= T.open then 1 else 0) else math.max(0, MotionPlan.sprung(tt - T.open, SPRING.unfold))
		local yo = GROW * (1 - openP)
		local big = if hq < 0 then STAGE.heroBig else mix(STAGE.heroBig, STAGE.heroAfter, easeOut(seg(hq, 0.02, 0.4)))
		if reduced then
			big = STAGE.heroAfter
		end
		local hs = mix(big, 1, riseP)
		local hy = mix(bigY, heroRestY + yo, riseP)
		local hatP = if reduced then 1 else easeInOut(seg(tt, T.hat - 0.12, 0.32))
		local hcx = cx0 - wordsMid * hs * (1 - hatP)
		local dx, dy = 0, 0
		if hq >= 0 and hq < STAGE.shakeDies and not reduced then
			local k = 1 - hq / STAGE.shakeDies
			dx = STAGE.shakeX * s * k * math.sin(2 * math.pi * 37 * hq)
			dy = STAGE.shakeY * s * k * math.sin(2 * math.pi * 29 * hq + 1)
		end
		hero.Position = UDim2.fromOffset(hcx + dx, hy + dy)
		heroScale.Scale = hs

		-- Light behind the hero.
		local ro = easeOut(seg(tt, T.burst + 0.03, 0.4)) * (1 - wout) * ow
		local rsc = 0.55 + 0.45 * (if reduced then 1 else MotionPlan.spring(tt - T.burst, 2.4, 0.6))
		if hq >= 0 and not reduced then
			rsc += 0.16 * (1 - easeOut(seg(hq, 0, 0.5)))
		end
		local ry = mix(bigY, cy0, riseP)
		local kick = if hq >= 0 and not reduced then 1 - math.exp(-4 * hq) else 0
		local spin = if reduced then 0 else t
		raysA.root.Position = UDim2.fromOffset(cx0, ry)
		raysA.setScale(rsc)
		raysA.setTurn(5 * spin + 26 * kick)
		raysA.setLevel(ro)
		raysB.root.Position = UDim2.fromOffset(cx0, ry)
		raysB.setScale(rsc * 1.05)
		raysB.setTurn(11 - 3.5 * spin - 14 * kick)
		raysB.setLevel(ro)
		glow.root.Position = UDim2.fromOffset(cx0, ry)
		glow.set(rsc * (1 + 0.03 * math.sin(2 * math.pi * t / 2.4)), 1 - (0.5 + (if hq >= 0 then 0.3 * (1 - seg(hq, 0, 0.4)) else 0)) * ro)
		for _, m in motes do
			local fr = ((t * m.speed) / 90 + m.phase) % 1
			m.image.Position = UDim2.fromOffset(m.x + 9 * math.sin(t * 0.7 + m.phase), m.y - 90 * ky * fr)
			m.image.Rotation = 30 * t
			m.image.ImageTransparency = if reduced then 1 else 1 - 0.6 * ro * math.sin(math.pi * fr)
		end

		-- L E V E L, one by one; they hop in a wave when the number lands.
		for i, letter in letters do
			local q = tt - (T.letters + (i - 1) * FEEL.letterGap)
			if q < 0 then
				light(letter.fade, 0)
				continue
			end
			local sp = if reduced then 1 else MotionPlan.sprung(q, SPRING.pop)
			local ly = (1 - sp) * STAGE.letterRise / 100 * size
			local lr = (1 - sp) * (if i % 2 == 0 then STAGE.letterTurn else -STAGE.letterTurn)
			local k = hq - (#letters - i) * 0.034
			if k > 0 and not reduced then
				ly -= STAGE.letterHop / 100 * size * math.exp(-5.5 * k) * math.abs(math.sin(math.pi * k / 0.21))
				lr += 6 * wob(k, 3.2, 6) * (if i % 2 == 0 then 1 else -1)
			end
			letter.l.root.Position = UDim2.fromOffset(letter.x, ly)
			letter.l.root.Rotation = lr
			letter.scale.Scale = math.max(0.25 + 0.75 * sp, 0.05)
			light(letter.fade, seg(q, 0, 0.05) * ow)
		end
		-- The old number: pops, worries, and is knocked off.
		local q = tt - T.old
		if q < 0 or (reduced and hq >= 0) then
			light(oldFade, 0)
		else
			local ox, oy, orr = NX - 0.12 * size, numberY, 0
			local osc = 0.25 + 0.75 * (if reduced then 1 else MotionPlan.sprung(q, SPRING.pop))
			local oo = seg(q, 0, 0.05)
			if hq < 0 then
				local wq = tt - T.wobble
				if wq > 0 and not reduced then
					orr += 10 * math.min(1, wq / 0.08) * math.sin(2 * math.pi * 9 * wq)
					oy += 0.02 * size * math.sin(2 * math.pi * 18 * wq)
				end
				local duck = easeOut(seg(tt, T.shadow, 0.14))
				osc *= 1 - 0.08 * duck
				oy += 0.06 * size * duck
			else
				ox += STAGE.knockX / 100 * size * hq
				oy += (-STAGE.knockY * hq + STAGE.knockFall * hq * hq) / 100 * size
				orr += STAGE.knockSpin * hq
				osc *= 1 - 0.2 * clamp01(hq / 0.5)
				oo = 1 - seg(hq, STAGE.knockGone - 0.12, 0.12)
			end
			oldL.root.Position = UDim2.fromOffset(ox, oy)
			oldL.root.Rotation = orr
			oldScale.Scale = math.max(osc, 0.05)
			light(oldFade, oo)
		end
		-- The new number: falls, lands squeezed, rings back and breathes.
		q = tt - T.fall
		if hq < 0 and (q < 0 or reduced) then
			light(newFade, 0)
		elseif hq < 0 then
			local p = easeIn(seg(tt, T.fall, T.fallD))
			newL.root.Position = UDim2.fromOffset(NX, mix(numberY - STAGE.fallFrom / 100 * size, numberY, p))
			newL.root.Rotation = mix(STAGE.fallTurn, STAGE.landTurn, p)
			newScale.Scale = mix(STAGE.fallScale, STAGE.landScale, p)
			light(newFade, seg(q, 0, 0.03))
		else
			newL.root.Position = UDim2.fromOffset(NX, numberY)
			newL.root.Rotation = STAGE.restTurn + (if reduced then 0 else 3 * ring(hq, 3, 7))
			newScale.Scale = if reduced then 1 else (1 - STAGE.landSqueeze * ring(hq, 3.6, 9)) * (1 + 0.014 * math.sin(2 * math.pi * t / 2.2))
			light(newFade, (if reduced then seg(hq, 0, 0.08) else 1) * ow)
		end
		-- Its shadow, and the puff it raises.
		if tt < T.shadow or reduced then
			shade(0.3, 0)
		else
			local p = easeIn2(seg(tt, T.shadow, T.hit - T.shadow))
			shade(0.3 + 0.7 * p, p * (1 - seg(tt, T.rise - 0.1, 0.2)))
		end
		if puffArt == PUFF then
			local m = Assets.Meta.fxPuff
			local frame = math.floor(hq / m.frame)
			if hq >= 0 and frame < m.frames and not reduced then
				puff.ImageRectOffset = Vector2.new((frame % m.cols) * m.width / m.cols, (frame // m.cols) * m.height / m.rows)
				puff.ImageTransparency = 0
			else
				puff.ImageTransparency = 1
			end
		elseif hq >= 0 and hq < 0.44 and not reduced then
			local p = hq / 0.44
			local px = size * (1.2 + 1.6 * easeOut(p))
			puff.Size = UDim2.fromOffset(px, px)
			puff.ImageTransparency = 0.15 + 0.85 * p
		else
			puff.ImageTransparency = 1
		end
		if streak then
			if q >= 0 and hq < 0.12 and not reduced then
				local p = seg(tt, T.fall, T.fallD)
				streak.Position = UDim2.fromOffset(NX, mix(numberY - STAGE.fallFrom / 100 * size, numberY, easeIn(p)) + size * 0.35)
				streak.Size = UDim2.fromOffset(size * 1.5, size * (1.6 + 2.6 * p))
				streak.ImageTransparency = 1 - 0.85 * p * (if hq < 0 then 1 else 1 - hq / 0.12)
			else
				streak.ImageTransparency = 1
			end
		end
		-- The title marks flick out; the hat drops on, squashes and bounces.
		q = tt - T.marks
		for _, mark in marks do
			if q < 0 then
				mark.image.ImageTransparency = 1
			else
				local ms = if reduced then 1 else MotionPlan.spring(q, 4, 0.4)
				local idleFor = t - READY - 0.9
				if idleFor > 0 and not chosen and not reduced then
					-- They flick again every few seconds while the cards wait.
					ms = 1 + 0.22 * ring(idleFor % STAGE.marksEvery, 4, 9)
				end
				local w = mark.image.Size.Y.Offset * Assets.Meta.levelBurst.aspect
				mark.image.Position = UDim2.fromOffset(mark.x + mark.dir * (1 - ms) * 0.2 * size, markY)
				mark.image.Size = UDim2.fromOffset(w * math.max(ms, 0.05), L.burst)
				mark.image.ImageTransparency = 1 - seg(q, 0, 0.04) * ow
			end
		end
		if hat then
			q = tt - T.hat
			if q < 0 then
				hat.ImageTransparency = 1
			elseif tt < T.hatL and not reduced then
				local p = easeIn(q / T.hatD)
				hat.Position = UDim2.fromOffset(hatX, mix(hatY - STAGE.hatFrom / 100 * size, hatY, p))
				hat.Rotation = mix(-STAGE.hatTurn, 0, p)
				hat.Size = UDim2.fromOffset(hatW, L.hat)
				hat.ImageTransparency = 1 - seg(q, 0, 0.03)
			else
				local k = tt - T.hatL
				local hr = if reduced then 0 else 10 * wob(k, 3.4, 6)
				local idle = t - READY
				if idle > 0 and not chosen and not reduced then
					local ph = (idle + 1.4) % STAGE.hatEvery
					if ph < 0.5 then
						hr += 7 * math.sin(2 * math.pi * ph / 0.25) * (1 - ph / 0.5)
					end
				end
				local squash = if reduced then 0 else ring(k, 4, 11)
				hat.Position = UDim2.fromOffset(hatX, hatY - (if reduced then 0 else 0.18 * size * math.exp(-6 * k) * math.abs(math.sin(math.pi * k / 0.2))))
				hat.Rotation = hr
				hat.Size = UDim2.fromOffset(hatW * (1 + 0.14 * squash), L.hat * (1 - STAGE.hatSquash * squash))
				hat.ImageTransparency = 1 - (if reduced then seg(q, 0, 0.08) else 1) * ow
			end
		end

		-- The panel unfolds under the title, solid from its first frame, and grows for the choice.
		q = tt - T.rise
		if q < 0 then
			panel.ImageTransparency = 1
			edge.setLevel(0)
		else
			local pw = if reduced then P.w else mix(STAGE.panelFromW * s, P.w, MotionPlan.spring(q, 2.9, 0.58))
			local ph = (if reduced then P.h - 2 * GROW else mix(STAGE.panelFromH * s, P.h - 2 * GROW, MotionPlan.spring(q - 0.02, 2.9, 0.62))) + 2 * GROW * openP
			panel.Size = UDim2.fromOffset(math.max(pw, 8), math.max(ph, 8))
			panel.Position = UDim2.fromOffset(cx0, mix(bigY, cy0, riseP))
			panel.ImageTransparency = 1 - ow
			edge.root.Size = panel.Size
			edge.root.Position = panel.Position
			edge.setLevel(0.8 * seg(tt, T.open + 0.12, 0.3) * (0.8 + 0.2 * math.sin(2 * math.pi * t / 2.4)) * (1 - wout) * ow)
		end

		-- The gift: the strip wipes open, the topping drops onto it and squashes, its name
		-- pops, "UNLOCKED!" stamps down.
		if banner and plate and plateFade and topping and unlockName and unlockNameScale and stamp and stampScale and stampFade then
			local B = L.banner :: LevelUpPlan.Box
			local jolt = if reduced then 0 else (6 * wob(tt - T.pepL, 5, 12) + 5 * wob(tt - T.stampHit, 5, 13)) * s
			banner.Position = UDim2.fromOffset(bannerRest.X, bannerRest.Y + yo + jolt)
			q = tt - T.banner
			if q < 0 then
				light(plateFade, 0)
			else
				plate.Size = UDim2.new(0, if reduced then B.w else mix(150 * s, B.w, easeOut(seg(q, 0, T.bannerD))), 1, 0)
				light(plateFade, seg(q, 0, 0.05) * ow)
			end
			local tx, ty = toppingAt.X, toppingAt.Y + yo + jolt
			q = tt - T.pep
			if q < 0 or (leaving and v2 > PICK.toppingAt - 0.1 and stage ~= nil and stage.tab ~= nil and not reduced) then
				topping.ImageTransparency = 1
			elseif tt < T.pepL and not reduced then
				local p = easeIn2(q / T.pepD)
				local k = mix(STAGE.dropFrom, STAGE.dropTo, p)
				topping.Position = UDim2.fromOffset(mix(tx + 69 * s, tx, p), mix(ty - 406 * s, ty, p))
				topping.Rotation = mix(-230, 0, p)
				topping.Size = UDim2.fromOffset(toppingPx * k, toppingPx * k)
				topping.ImageTransparency = 0
			else
				local k = tt - T.pepL
				local ps = if reduced then 1 else mix(STAGE.dropTo, 1, MotionPlan.spring(k - 0.08, 3.4, 0.5))
				local squash = if reduced then 0 else STAGE.dropSquash * ring(k, 4.2, 10)
				local turnBy = 0
				local idleFor = t - READY - 2
				if idleFor > 0 and not chosen and not reduced then
					-- A little hop and turn every few seconds while the cards wait.
					local ph = idleFor % STAGE.toppingEvery
					if ph < 0.5 then
						ty -= 0.22 * toppingPx * math.sin(math.pi * ph / 0.5)
						turnBy = 360 * easeInOut(ph / 0.5)
					end
				end
				topping.Position = UDim2.fromOffset(tx, ty)
				topping.Rotation = turnBy
				topping.Size = UDim2.fromOffset(toppingPx * ps * (1 + squash), toppingPx * ps * (1 - squash))
				topping.ImageTransparency = 1 - (if reduced then seg(k, 0, 0.1) else 1) * ow
			end
			q = tt - T.name
			unlockName.TextTransparency = 1 - seg(q, 0, 0.05) * ow
			unlockNameScale.Scale = if reduced then 1 else 0.5 + 0.5 * MotionPlan.spring(q, 3.8, 0.45)
			if bannerExtras then
				light(bannerExtras, seg(q, 0.08, 0.2) * ow)
			end
			q = tt - T.stamp
			if tt < T.stampHit and (q < 0 or reduced) then
				light(stampFade, 0)
			elseif tt < T.stampHit then
				local p = easeIn(q / T.stampD)
				stampScale.Scale = mix(STAGE.stampFrom, 1.05, p)
				stamp.root.Rotation = mix(-STAGE.stampTurn, -3, p)
				light(stampFade, seg(q, 0, 0.05))
			else
				stampScale.Scale = if reduced then 1 else 1 - 0.12 * ring(tt - T.stampHit, 4, 11)
				stamp.root.Rotation = -3
				light(stampFade, (if reduced then seg(tt, T.stampHit, 0.08) else 1) * ow)
			end
		end
		-- Its rain, behind the panel.
		local rq = tt - T.pepL
		for _, piece in rain do
			local a = rq - piece.drop.delay
			local y = if a < 0 then math.huge else (piece.drop.y0 + piece.drop.vy * a + STAGE.rainFall * a * a) * ky
			if a < 0 or y > area.Y + 70 or leaving then
				piece.image.ImageTransparency = 1
			else
				piece.image.ImageTransparency = 0
				piece.image.Position = UDim2.fromOffset(piece.drop.x0 * kx + piece.drop.vx * a * s, y)
				piece.image.Rotation = piece.drop.spin * a
				piece.image.Size = UDim2.fromOffset(piece.px, piece.px * (0.75 + 0.25 * math.cos(a * 9 + piece.drop.sway)))
			end
		end

		-- The question; the answer that takes its place.
		q = tt - T.choose
		if q < 0 then
			light(askFade, 0)
			light(askNoteFade, 0)
		else
			local away = if picked then easeIn2(seg(v, 0, 0.09)) else 0
			askScale.Scale = (if reduced then 1 else 0.6 + 0.4 * MotionPlan.spring(q, 3.6, 0.45)) * (1 - 0.4 * away)
			light(askFade, seg(q, 0, 0.06) * (1 - away))
			light(askNoteFade, seg(q, 0.18, 0.2) * (1 - away))
			if one then
				local k = q - 0.1
				local idleFor = t - READY - 1.2
				if idleFor > 0 and not chosen then
					-- It hops again every few seconds while the cards wait.
					k = idleFor % STAGE.oneEvery
				end
				one.root.Position = UDim2.new(0.5, oneRest, 0.5, if k > 0 and not reduced then -0.32 * L.chooseText * math.exp(-7 * k) * math.abs(math.sin(math.pi * k / 0.18)) else 0)
			end
		end
		if chosen and v >= 0.1 then
			answerScale.Scale = if reduced then 1 else 0.6 + 0.4 * MotionPlan.spring(v - 0.1, 3.6, 0.42)
			light(answerFade, seg(v, 0.1, 0.05) * ow)
		else
			light(answerFade, 0)
		end

		-- The chosen card's way to the middle of the row, once the others have gone.
		local glide = 0
		if chosen and picked and not reduced then
			local box = L.cards[chosen.k]
			glide = (P.w / 2 - (box.x + box.w / 2)) * MotionPlan.spring(v - PICK.centreAt, 2.4, 0.72)
		elseif chosen and picked then
			local box = L.cards[chosen.k]
			glide = (P.w / 2 - (box.x + box.w / 2)) * seg(v, PICK.centreAt, 0.2)
		end
		for i = 1, n do
			renderCard(i, t, tt, v, v2, ow, dt, glide)
		end

		-- While the cards wait: sparkles come and go round the panel, the gold one of the
		-- question hops, the title marks flick and the topping does a little turn. After a pick
		-- the sparkles keep the chosen card company.
		local waiting = t - READY
		for i, image in twinkles do
			local k, tx, ty = 0, 0, 0
			if not reduced and waiting > 0.4 and not leaving then
				local ph = (waiting + i * STAGE.twinkleEvery / #twinkles * 1.37) % STAGE.twinkleEvery
				if ph < STAGE.twinkle then
					k = math.sin(math.pi * ph / STAGE.twinkle)
					local turnOf = math.floor((waiting + i * 0.61) / STAGE.twinkleEvery)
					if chosen and picked and v > 0.5 then
						-- Round the chosen card: outside its corners.
						local box = L.cards[chosen.k]
						local corner = (i + turnOf) % 4
						tx = P.x + box.x + glide + (if corner % 2 == 0 then -0.04 else 1.04) * box.w
						ty = P.y + box.y + (if corner < 2 then 0.02 else 0.9) * box.h
					elseif not chosen then
						-- Round the panel: beside the title and at the ends of the question's row.
						local spot = (i + turnOf) % 6
						local sx = ({ 0.075, 0.925, 0.1, 0.9, 0.15, 0.85 })[spot + 1]
						local row = if spot < 2 then L.title.y + L.title.h * 0.3 elseif spot < 4 then L.choose.y + L.choose.h * 0.5 else L.title.y + L.title.h * 0.78
						tx, ty = P.x + P.w * sx, P.y + row
					else
						k = 0
					end
				end
			end
			if k <= 0 then
				image.ImageTransparency = 1
			else
				image.ImageTransparency = 0
				image.Position = UDim2.fromOffset(tx, ty)
				image.Size = UDim2.fromOffset(34 * fxS * SPARK * k, 34 * fxS * SPARK * k)
				image.Rotation = 90 * k
			end
		end

		-- Sparkles: from the number as it lands, from the topping as it lands, from the pick.
		local ncx, ncy = hcx + NX * hs, hy + numberY * hs
		local lq = tt - T.pepL
		local pickAt: Vector2? = nil
		if picked and chosen and v < 0.6 and not undo then
			local box = L.cards[chosen.k]
			pickAt = Vector2.new(P.x + box.x + box.w / 2, P.y + box.y + L.picture.y + L.picture.h / 2)
		end
		-- Where the reward goes home to, in this layer's units.
		local pillAt: Vector2? = nil
		local tabAt: Vector2? = nil
		if leaving and not reduced and stage then
			pillAt = placeOf(stage.pill)
			tabAt = if toppingArt and banner then placeOf(stage.tab) else nil
		end
		for i, image in sparks do
			local sx, sy, k, turn = 0, 0, 0, 0
			if reduced then
				k = 0
			elseif hq >= 0 and hq <= 0.6 then
				local ang = i / 14 * 6.283 + (i % 2) * 0.3
				local d = (120 + (i * 53 % 110)) * s * easeOut(hq / 0.55) * hs / STAGE.heroAfter
				sx, sy, k, turn = ncx + math.cos(ang) * d * 1.25, ncy + math.sin(ang) * d * 0.8, (0.6 + (i % 4) * 0.22) * (1 - hq / 0.6), hq * 220
			elseif lq >= 0 and lq <= 0.5 and i <= 9 and banner then
				local ang = i / 9 * 6.283 + 0.3
				local d = (80 + (i * 41 % 60)) * s * easeOut(lq / 0.45)
				sx, sy, k, turn = toppingAt.X + math.cos(ang) * d * 1.3, toppingAt.Y + yo + math.sin(ang) * d * 0.8, (0.55 + (i % 3) * 0.22) * (1 - lq / 0.5), lq * 220
			elseif pickAt and i <= 12 then
				local ang = i / 12 * 6.283 + 0.2
				local d = (150 + (i * 37 % 90)) * s * easeOut(v / 0.55)
				sx, sy, k, turn = pickAt.X + math.cos(ang) * d * 1.15, pickAt.Y + math.sin(ang) * d * 0.85, (0.6 + (i % 3) * 0.25) * (1 - v / 0.6), v * 220
			elseif pillAt and i <= 7 and v2 >= PICK.flip and v2 <= PICK.flip + 0.45 then
				-- The reward lands on the level pill.
				local a = v2 - PICK.flip
				local ang = i / 7 * 6.283
				local d = (30 + (i * 13 % 22)) * fxS * easeOut(a / 0.4)
				sx, sy, k, turn = pillAt.X + math.cos(ang) * d * 1.5, pillAt.Y + math.sin(ang) * d * 0.8, (0.4 + (i % 3) * 0.16) * (1 - a / 0.45), a * 220
			elseif tabAt and i > 7 and v2 >= PICK.dot and v2 <= PICK.dot + 0.45 then
				-- The topping lands on the Make tab.
				local a = v2 - PICK.dot
				local ang = i / 7 * 6.283 + 0.4
				local d = (30 + (i * 13 % 22)) * fxS * easeOut(a / 0.4)
				sx, sy, k, turn = tabAt.X + math.cos(ang) * d * 1.3, tabAt.Y + math.sin(ang) * d * 0.9, (0.4 + (i % 3) * 0.16) * (1 - a / 0.45), a * 220
			end
			if k <= 0 then
				image.ImageTransparency = 1
			else
				image.ImageTransparency = 0
				image.Position = UDim2.fromOffset(sx, sy)
				image.Size = UDim2.fromOffset(46 * fxS * SPARK * k, 46 * fxS * SPARK * k)
				image.Rotation = turn
			end
		end
		for _, bit in bits do
			if hq < 0 or hq > 0.9 or reduced then
				bit.image.ImageTransparency = 1
			else
				bit.image.ImageTransparency = 0
				bit.image.Position = UDim2.fromOffset(ncx + bit.vx * s * hq * (1 - 0.4 * hq), ncy + (30 + bit.vy * hq + 1500 * hq * hq) * s)
				local px = 30 * fxS * SPARK * bit.size * (1 - seg(hq, 0.5, 0.4))
				bit.image.Size = UDim2.fromOffset(px, px)
				bit.image.Rotation = bit.spin * hq
			end
		end
		-- The pick: a warm flare behind the picture, and the perk's own burst.
		if pickAt and v < 0.45 and not reduced then
			pickFlare.root.Position = UDim2.fromOffset(pickAt.X, pickAt.Y)
			pickFlare.set(mix(0.7, 1.9, easeOut(v / 0.45)), 0.35 + 0.65 * (v / 0.45))
		else
			pickFlare.set(1, 1)
		end
		local fountain = picked and chosen ~= nil and not undo and not reduced and v <= 0.8 and cards[chosen.k].move == "flip"
		for _, coin in coins do
			if not fountain or not chosen then
				coin.image.ImageTransparency = 1
			else
				local box = L.cards[chosen.k]
				coin.image.ImageTransparency = seg(v, 0.62, 0.18)
				coin.image.Position = UDim2.fromOffset(P.x + box.x + box.w / 2 + coin.vx * s * v, P.y + box.y + L.picture.y + (coin.vy * v + 1500 * v * v) * s)
				local px = 54 * fxS
				coin.image.Size = UDim2.fromOffset(px * math.max(0.08, math.abs(math.cos(coin.phase + coin.spin * v))), px)
			end
		end

		-- The reward goes home: the perk's picture to the level pill, the topping to the Make tab.
		if leaving and chosen then
			local box = L.cards[chosen.k]
			local from = Vector2.new(P.x + box.x + glide + L.picture.x + L.picture.w / 2, P.y + box.y + L.picture.y + L.picture.h / 2)
			if flyPerk then
				if pillAt then
					local a1, f1 = seg(v2, 0, PICK.pull), easeInOut(seg(v2, PICK.pull, PICK.fly))
					flyPerk.Visible = f1 < 1
					flyPerk.Position = UDim2.fromOffset(bez(from.X, from.X - 60 * s, pillAt.X, f1) + 10 * s * math.sin(math.pi * a1) * (1 - f1), bez(from.Y, from.Y - 300 * s, pillAt.Y, f1) + 12 * s * math.sin(math.pi * a1) * (1 - f1))
					flyPerk.Rotation = -160 * f1
					local k = mix(mix(1, 1.18, a1), 0.24, f1)
					flyPerk.Size = UDim2.fromOffset(L.picture.w * k, L.picture.h * k)
				else
					flyPerk.Visible = false
				end
			end
			if tabAt then
				local start = Vector2.new(toppingAt.X, toppingAt.Y)
				local a2, f2 = seg(v2, PICK.toppingAt - 0.1, 0.1), easeInOut(seg(v2, PICK.toppingAt, PICK.fly))
				flyTopping.ImageTransparency = if v2 > PICK.toppingAt - 0.1 and f2 < 1 then 0 else 1
				flyTopping.Position = UDim2.fromOffset(bez(start.X, start.X - 160 * s, tabAt.X, f2), bez(start.Y, start.Y + 270 * s, tabAt.Y, f2) - 12 * s * math.sin(math.pi * a2) * (1 - f2))
				flyTopping.Rotation = 300 * f2
				local k = mix(mix(1, 1.2, a2), 0.5, f2)
				flyTopping.Size = UDim2.fromOffset(toppingPx * k, toppingPx * k)
			end
			if not flipped and v2 >= (if reduced then 0.05 else PICK.flip) then
				flipped = true
				if stage and stage.flip then
					stage.flip(level)
				end
			end
			if not landed and v2 >= (if reduced then 0.05 else PICK.dot) then
				landed = true
				if stage and stage.landed and toppingArt then
					stage.landed()
				end
			end
		else
			flyTopping.ImageTransparency = 1
		end
	end

	------------------------------------------------------------------------------------
	-- The clock.
	local view: View
	local loopKey = {}
	-- True once the level-up has left by itself (its last notes ring out; taken away early,
	-- its sounds go with it).
	local left = false

	local function restore()
		-- The screen around the level-up, as it was.
		blur:Destroy()
		if camera and math.abs(camera.FieldOfView - fovSet) < 0.01 then
			camera.FieldOfView = fov0
		end
		local under = Lighting:FindFirstChild("SummaryBlur")
		if under and under:IsA("BlurEffect") then
			under.Size = LIGHT.blur
		end
		for image, rest in scrimRest do
			if image.Parent and image:IsA("Frame") then
				image.BackgroundTransparency = rest
			elseif image.Parent then
				(image :: any).ImageTransparency = rest
				if image:IsA("ImageButton") then
					image.BackgroundTransparency = 1
				end
			end
		end
		for card, rest in sumRest do
			if card.Parent and card:IsA("GuiObject") then
				card.Visible = true
				card.Position = rest
				card.Rotation = 0
				Motion.scale(card).Scale = 1
			end
		end
		for _, name in { "Rays", "EdgeGlow" } do
			local piece = parent:FindFirstChild(name)
			if piece and piece:IsA("GuiObject") then
				piece.Visible = true
			end
		end
		if bar and bar.Parent then
			bar.Rotation = 0
		end
		-- The pill may show this level now, whichever way the level-up went.
		if not flipped and saved and stage and stage.flip then
			flipped = true
			stage.flip(level)
		end
	end

	local function finish()
		if gone then
			return
		end
		left = true
		view:destroy()
		if onGone then
			onGone()
		end
	end

	local last = Motion.now()
	local function step(_p: number)
		if gone then
			return
		end
		local clock = Motion.now()
		local d = clock - last
		last = clock
		-- A hitch (the first frames lay the card out) does not skip beats: the card's clock
		-- waits for it. A longer gap is a test clock being set, and is taken as it is.
		if d > 0.05 and d <= 0.5 then
			t0 += d - 0.05
		end
		local dt = math.clamp(d, 0, 0.05)
		local before = now
		now = clock - t0
		fire(cues, before, now)
		fire(late, before, now)
		-- A refused save has run back into the press: the card shakes its head and the line
		-- says so.
		if undo and chosen and now - undo.at >= PICK.restore then
			local k = undo.k
			chosen = nil
			undo = nil
			cards[k].down, cards[k].downTo = 1, 0
			cards[k].slot.ZIndex = k
			refusedCard = k
			refusedAt = now
			Motion.sound("levelup.refused")
			armAt = now + 0.2
			askRow.Visible = false
			failNote.Visible = true
		end
		-- The reward goes home once the save has the choice and the pick has had its moment.
		if chosen and saved and not undo and not homeAt and now - math.max(chosen.tc, heardAt) >= (if reduced then 0.4 else PICK.hold) then
			homeAt = now
			Motion.trace("phase", "levelHome")
			if not reduced then
				lateCue(now + 0.12, "whoosh", 1.2, 0.5)
			end
			lateCue(now + PICK.flip, "bell", NOTE.E6, 0.55)
			lateCue(now + PICK.flip + 0.04, "note", NOTE.E6, 0.5)
			if toppingArt then
				lateCue(now + PICK.dot, "thump", 1.2, 0.5)
				lateCue(now + PICK.dot + 0.02, "note", NOTE.C5, 0.5)
			end
			for i, note in { NOTE.C5, NOTE.D5, NOTE.E5 } do
				lateCue(now + PICK.back + 0.1 + (i - 1) * 0.08, "note", note, 0.4)
			end
			-- The picture that flies is the chosen card's own, lifted out of it.
			local c = cards[chosen.k]
			if c.picture and not reduced and stage and stage.pill then
				local copy = c.picture:Clone()
				for _, child in copy:GetChildren() do
					if child:IsA("UIScale") or string.sub(child.Name, 1, 5) == "Glint" then
						child:Destroy()
					end
				end
				copy.Name = "FlyPerk"
				copy.ZIndex = 3
				copy.Visible = false
				copy.Parent = front
				flyPerk = copy
			end
		end
		render(now, dt)
		if homeAt and now - homeAt >= (if reduced then 0.3 else PICK.gone) then
			finish()
		end
	end
	local function loop()
		if not gone then
			Motion.run(loopKey, 3600, step, loop)
		end
	end

	skip = function()
		-- Straight to the cards, ready within FEEL.skipReady; the sounds skipped do not play.
		if now < armAt and not gone then
			t0 = Motion.now() - READY
			now = READY
			armAt = READY + FEEL.skipReady
			Motion.soundStop("levelup")
			Motion.trace("phase", "levelSkip")
		end
	end
	holder.Activated:Connect(function()
		skip()
	end)

	-- The save has the choice: now the pick may be heard. In step with the card when the yes
	-- came before it sprang; from this moment when it came later.
	local function accept()
		if saved or not chosen then
			return
		end
		saved = true
		local lead = if reduced then 0 else PICK.press
		local wait = math.max(0, chosen.tc + lead - now)
		heardAt = now + wait - lead
		Motion.soundSettle("perk", true)
		Motion.sound("levelup.pick", { at = wait })
		Motion.sound("levelup.pick.own", { at = wait, tier = PICK_SOUND[cards[chosen.k].move] or 3 })
		Motion.sound("levelup.pick.check", { at = wait + PICK.checkAt + PICK.checkIn })
	end

	choose = function(i: number)
		local c = cards[i]
		chosen = { k = i, tc = now }
		undo = nil
		saved = false
		heardAt = -math.huge
		homeAt = nil
		refusedCard = 0
		c.slot.ZIndex = 10
		for _, other in cards do
			other.hoverTo = 0
			other.downTo = if other == c then 1 else 0
		end
		failNote.Visible = false
		askRow.Visible = true
		-- The answer: the perk's name, then the same quiet note.
		local text = LevelUpPlan.picked(c.name)
		local w = Widgets.textWidth(scratch, text, Theme.Font.display, L.chooseText)
		answer.Text = text
		answer.Size = UDim2.fromOffset(w + 4, math.ceil(L.chooseText * 1.3))
		lay(answerRow, { { gui = answer, w = w, gap = 0 }, { gui = answerNote, w = askNoteW, gap = noteGap } })
		Motion.trace("phase", "levelChoose")
		-- The pick's sounds (five notes up and a bell, the perk's own sound, the check) wait for
		-- the save: nothing celebrates before the server has said yes.
		Motion.soundWait("perk")
		onChoose(c.id, function(ok: boolean)
			if gone or not chosen or chosen.k ~= i or undo then
				return
			end
			if ok then
				accept()
			else
				-- Refused: the pick runs back, then the card shakes its head (step), which is
				-- where the refusal sounds.
				Motion.soundSettle("perk", false)
				late = {}
				undo = { k = i, v0 = math.clamp(now - chosen.tc - PICK.press, 0, 0.9), at = now }
				Motion.trace("phase", "levelRefused")
			end
		end)
	end

	view = {
		holder = holder,
		level = level,
		destroy = function(v: View)
			if gone then
				return
			end
			gone = true
			Motion.stop(loopKey, false)
			if not left then
				-- Taken away before its time: it takes its sounds with it.
				Motion.soundStop("levelup")
			end
			restore()
			v.holder:Destroy()
		end,
		failed = function(_v: View, _reason: string?) end,
		busy = function(_v: View): boolean
			return chosen ~= nil
		end,
		confirm = function(_v: View)
			if chosen and not undo then
				accept()
			end
		end,
	}
	holder.Destroying:Connect(function()
		if not gone then
			gone = true
			Motion.stop(loopKey, false)
			Motion.soundStop("levelup")
			restore()
		end
	end)

	loop()
	return view
end

return LevelUpCard
