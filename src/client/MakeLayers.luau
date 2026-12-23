--!strict
-- Draws the player's own sauce and cheese on the dough they rolled, from the same records the
-- server grades (MakeSauce's thickness field, MakeCheese's pinches). Used by the Make station
-- (sauce and cheese steps), the Topping view (which also has it draw the rolled dough, P4, as
-- Make draws it) and the pizza views of Bake, Cut and the result, so no step shows a
-- preassembled pizza. Cosmetic only: it never takes input and never changes a record.
--
-- Sauce (slice 2, Astra r14; SauceCover): one thick marinara material through the coverage the
-- grade scores. Every field cell on the dough that carries sauce shows a disc of Astra's material
-- map (sauce_material_raw_v2), sampled at the disc's own dough-local place over the one canonical
-- -1..1 square, so neighbouring discs read as one continuous opaque material: covered patches
-- close up, their edges reach out as far as the edge cells' credit, and thin sauce shows as
-- sparse specks, never as a wash (SauceCover.disc). The discs sit in one CanvasGroup; the
-- cooked map (sauce_material_cooked_v2) is the same discs in a second group over it, its GroupTransparency the cooking share, so the colour moves from raw to cooked
-- under one unchanged mask (opaque wherever the sauce is). Cooking follows the food's own state
-- (SauceCover.cooked), not the ticket. Sauce spilled past the dough's edge shows only as the board
-- smear (sauce_board_spill_v2) at the recorded spill. A pour still mostly in place shows the
-- dollop (P7), which cooks and scorches with the sauce.
-- Slice 8a (Astra r21), Config.FoodArt.sauce = "surface", the default: the covered sauce is one
-- continuous surface of the same material (SauceCover.surface, drawn by FoodSurface: short
-- straight outline pieces where the smoothed credit crosses SOLID, clipped by the dough, on two
-- nodes per sauce cell, or every `stride`-th node for a small pizza), raw and cooked surfaces
-- with the cooked one fading in over the raw one, scorch as their colour, each square tinted by
-- its deep-red share; only the specks of thin sauce it does not reach stay discs. "material"
-- (the discs above) and "stamps" (the r13 soft stamps: one stamp on every second grid point, its
-- opacity from the thickness there) are kept for the same-input A/B.
-- Cheese: one pinch sprite per pinch, on the kit's shared canvas (footprint radius 0.17 dough-
-- local = 0.95 of the canvas), each with a fixed turn; the cooked family is Astra's r14 v2
-- exports on one shared alpha (or the r13 ones), the lower state in one group and the upper one
-- fading in as a second group over it.
-- Positions are dough-local and go through the one view map (PrepGeometry.screenOf), so sauce and
-- cheese stretch with the oval; every sprite is fitted to the local stretch (spriteFit).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Art = require(Shared.Art)
local Assets = require(Shared.Assets)
local Config = require(Shared.Config)
local G = require(Shared.PrepGeometry)
local MakeSauce = require(Shared.MakeSauce)
local PrepFood = require(Shared.PrepFood)
local SauceCover = require(Shared.SauceCover)
local CheeseMap = require(Shared.CheeseMap)
local SurfaceTiles = require(Shared.SurfaceTiles)
local Ui = require(script.Parent.Ui)
local Motion = require(script.Parent.Motion)
local FoodSurface = require(script.Parent.FoodSurface)

local MakeLayers = {}

-- Registration (asset-manifest.json, response 13). The stamp values are the r13 renderer's, kept
-- for the A/B.
local SAUCE_SHARE = 0.87890625 -- food_sauce_raw: full soft footprint / canvas
local DOLLOP_SHARE = 0.87890625 -- food_sauce_dollop alpha width / canvas
local CHEESE_SHARE = 0.95 -- food_cheese_raw: shared footprint canvas share
-- Proposals (looks, not grading): the drawn stamp's diameter (dough-local), the stamps that
-- overlap a point of an even layer (to split the wanted opacity between them), each stamp's fixed
-- jitter, the opacity of a layer at full credit, the deep-red tint of a thick layer, the dollop's
-- size.
local STAMP = 0.34
local OVERLAP = 6
local JITTER = 0.06 -- dough-local spread of each stamp's fixed offset
local FULL_OPACITY = 0.92
local BARE = 0.03 -- a cell under this share of full-credit thickness counts as unsauced for the stamp edge
local SIZE_STEP = 0.02 -- stamp diameters are rounded to this (fewer resizes)
local DEEP = Color3.fromRGB(190, 150, 150)
-- Slice 8a surface: the deep red of a thick layer as nested bands (SauceCover.layers), each a
-- flat deep red laid over the sauce so the layers up to a share k reach about DEEP_ALPHA * k
-- opacity; a flat colour C at opacity a over the material is close to the DEEP multiply above
-- for the material's own reds (raw mean 216, 33, 10 and cooked 172, 26, 11, measured in Studio
-- 2026-11-02, give C = 94, 3, 1 and 74, 2, 1 at a = 0.45). Proposals (looks only).
local DEEP_RAW = Color3.fromRGB(94, 3, 1)
local DEEP_COOKED = Color3.fromRGB(74, 2, 1)
local DEEP_ALPHA = 0.45
-- Each band's own opacity: the layers up to band j reach `alpha` times the middle of band j's
-- share range.
local function bandOpacities(alpha: number): { number }
	local out: { number } = {}
	local levels = SauceCover.DEEP_LEVELS
	local below = 0
	for j, level in levels do
		local top = levels[j + 1] or 1
		local reach = alpha * (level + top) / 2
		out[j] = 1 - (1 - reach) / (1 - below)
		below = reach
	end
	return out
end
local BAND_OPACITY = bandOpacities(DEEP_ALPHA)
-- Batch 1 (Config.FoodArt.batch1): the same nested bands show the authored thick sauce material
-- (sauce_material_thick_raw / _cooked, sampled like the regular maps) instead of a flat deep red,
-- reaching it fully at the thickest band. THICK_ALPHA is a proposal (looks only).
local THICK_ALPHA = 1
local THICK_OPACITY = bandOpacities(THICK_ALPHA)
local DOLLOP = 0.5 -- dough-local diameter of a fresh pour's dollop
-- Response 14 (asset-manifest.json): the material maps are 1024 px over the -1..1 square; the
-- board smear's alpha spans 41..470 of its 512 px canvas across, centred.
local MATERIAL_PX = 1024
local CLOSE_PX = 1.5 -- see drawDisc
local SPILL_SHARE = (470 - 41) / 512
-- The cooked dollop: P7 tinted to the cooked map's mean colour (measured: P7 alpha>=128 mean
-- 228,35,10; cooked map mean inside radius 0.95 168,21,8; per channel 0.74, 0.59, 0.81).
local COOK_TINT = Color3.fromRGB(188, 151, 207)
-- Half widths (dough-local) of the groups that hold the sauce discs and the cheese pinches.
local SAUCE_REACH = SauceCover.SPAN + 0.02
local CHEESE_REACH = PrepFood.PINCH_REACH + PrepFood.PINCH_RADIUS / CHEESE_SHARE + 0.02
local DOUGH_BODY = { alphaX = 0.94921875, alphaY = 0.94921875, centreX = 0, centreY = 0 }
-- Baked states (Bake, Cut and the result card): seconds in the oven at which each drawn state is
-- fully shown, the same timeline as the old pre-sauced bake art (Widgets) so the look follows
-- the real bake progress, never the ticket. Crust: the rolled raw dough (P4 keys), then the P13
-- bare crusts (same 0.949 body share, fitted to the scored oval, so the rim thins with it).
-- Cheese and sauce follow the food's own cooking state (cheeseStates, SauceCover). Timings are
-- proposals.
local CRUSTS = {
	{ art = nil, at = 0 },
	{ art = "food_crust_light", at = Config.Oven.targets.light },
	{ art = "food_crust_regular", at = Config.Oven.targets.regular },
	{ art = "food_crust_well", at = Config.Oven.targets.well },
	{ art = "food_crust_burnt", at = Config.Oven.burntAt },
}
-- Cheese (slice 2): raw until the food's raw state ends (rawUntil), melted once it is cooked
-- (cookedFrom), golden by the well bake, burnt at burntAt.
local function cheeseStates(family: string): { any }
	local v = if family == "v1" then "" else "_v2"
	return {
		{ art = "food_cheese_raw", at = Config.Oven.rawUntil },
		{ art = "food_cheese_melted" .. v, at = Config.Oven.cookedFrom },
		{ art = "food_cheese_golden" .. v, at = Config.Oven.targets.well },
		{ art = "food_cheese_burnt" .. v, at = Config.Oven.burntAt },
	}
end
-- Slice 8a cheese looks (Config.FoodArt.cheeseView). PLACEHOLDER colours, not art: each is the
-- mean colour of the opaque pixels of Astra's matching cheese export (raw r13, melted / golden /
-- burnt r14 v2). Now used by the strict comparison view, and by the base view only with
-- Config.FoodArt.batch1 off (the A/B); the authored bases (BASE_STATES) replace them. Piles: the
-- same colour, a little deeper (proposal).
local CHEESE_RAW = Color3.fromRGB(248, 227, 177)
local CHEESE_COLORS = {
	{ color = Color3.fromRGB(250, 232, 181), at = Config.Oven.cookedFrom },
	{ color = Color3.fromRGB(248, 193, 87), at = Config.Oven.targets.well },
	{ color = Color3.fromRGB(163, 78, 26), at = Config.Oven.burntAt },
}
local PILE_SHADE = Color3.new(0.94, 0.88, 0.8)
-- Batch 1 (Config.FoodArt.batch1, Lawson's art of 30 Nov - 1 Dec 2026): the authored finished
-- bases replace the flat colours above in the "base" view. One map per variant (CheeseMap.look)
-- and bake state, 1024 px over the dough-local -1..1 square, sampled through the base outline,
-- so misses stay bare and the crust rim shows (BASE_EDGE). The lower state is fully shown and
-- the upper one fades in over it on the bake timeline: melted once cooked, golden by the regular
-- bake (the art's own regular-bake master), well by the well bake, burnt at burntAt. Timings are
-- proposals.
local BASE_STATES = {
	{ state = "melted", at = Config.Oven.cookedFrom },
	{ state = "golden", at = Config.Oven.targets.regular },
	{ state = "well", at = Config.Oven.targets.well },
	{ state = "burnt", at = Config.Oven.burntAt },
}
local BASE_PX = 1024
local function baseArt(variant: string, state: string): string
	return "cheese_base_" .. variant .. "_" .. state
end
-- How a raw pinch is turned. It was the pinch's number times the golden angle, so a pile from a
-- still hold (many pinches on one point) fanned the same strands out all round into a star.
-- Now the turn comes from where the pinch is, with a little spread by its number (+-20 degrees),
-- so pinches on one spot read as a dense clump while scattered pinches still vary.
-- Presentation only: the footprint, the map and the grade are unchanged.
local function shredTurn(p: any, n: number): number
	local h = math.floor(math.abs(p.x * 7919 + p.y * 104729) * 1000) % 360
	return (h + ((n * 53) % 5 - 2) * 10) % 360
end
-- The raw shreds: six authored pinches in turn (each on food_cheese_raw's footprint canvas).
local RAW_PINCHES = { "cheese_raw_pinch_1", "cheese_raw_pinch_2", "cheese_raw_pinch_3", "cheese_raw_pinch_4", "cheese_raw_pinch_5", "cheese_raw_pinch_6" }
-- A fresh pour: three authored puddles in turn, in place of the P7 dollop.
local POURS = { "sauce_pour_1", "sauce_pour_2", "sauce_pour_3" }
-- Piles: the golden heap stamps over each pile spot. Only golden heaps were made, so they fade
-- in from the melted state to the golden one and, for well and burnt, are multiplied toward the
-- base art's own colour change (mean opaque colour of cheese_base_even_well and _burnt over
-- _golden, measured on the originals): a declared tint, not authored heap art.
local PILE_WELL = Color3.new(241 / 249, 172 / 199, 69 / 92)
local PILE_BURNT = Color3.new(162 / 249, 70 / 199, 20 / 92)
local PILE_MIN = 0.1 -- dough-local: the least heap drawn over a pile spot (proposal)
type PileSpot = { x: number, y: number, w: number, h: number }
-- The connected pile spots of a look's pile field (nodes at level 0 or above), each with its
-- centre and its extent across and down (dough-local).
local function pileSpots(field: { number }): { PileSpot }
	local G0, step = CheeseMap.G, CheeseMap.GRID_STEP
	local seen: { [number]: boolean } = {}
	local out: { PileSpot } = {}
	for gx = -G0, G0 do
		for gy = -G0, G0 do
			local i = CheeseMap.index(gx, gy)
			if field[i] >= 0 and not seen[i] then
				seen[i] = true
				local stack = { { gx, gy } }
				local n, sx, sy = 0, 0, 0
				local x0, x1, y0, y1 = gx, gx, gy, gy
				while #stack > 0 do
					local c = table.remove(stack) :: { number }
					local x, y = c[1], c[2]
					n += 1
					sx += x
					sy += y
					x0, x1, y0, y1 = math.min(x0, x), math.max(x1, x), math.min(y0, y), math.max(y1, y)
					for _, d in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
						local nx, ny = x + d[1], y + d[2]
						if nx >= -G0 and nx <= G0 and ny >= -G0 and ny <= G0 then
							local j = CheeseMap.index(nx, ny)
							if not seen[j] and field[j] >= 0 then
								seen[j] = true
								table.insert(stack, { nx, ny })
							end
						end
					end
				end
				table.insert(out, { x = sx / n * step, y = sy / n * step, w = (x1 - x0 + 1) * step, h = (y1 - y0 + 1) * step })
			end
		end
	end
	return out
end
-- The heap for a spot: wide when it is clearly longer across than down, else small or medium by
-- size; and its canvas width (dough-local), so the heap covers the spot. Upright (no turn):
-- the heaps are lit from one side, like the bases.
local function pileStamp(spot: PileSpot): (string, number)
	local meta = Assets.Meta.pileStamps
	if spot.w >= 1.6 * spot.h then
		local w = math.max(spot.w, PILE_MIN)
		return "cheese_pile_wide", w / meta.wide.width
	end
	local size = math.max(spot.w, spot.h, PILE_MIN)
	if size < 0.2 then
		return "cheese_pile_small", size / meta.small.width
	end
	return "cheese_pile_medium", size / meta.medium.width
end
-- The heaps' look at `seconds` in the oven: how much they show (from melted to golden) and their
-- tint (golden, then toward well and burnt).
local function pileLook(seconds: number): (number, Color3)
	local O = Config.Oven
	local shown = math.clamp((seconds - O.cookedFrom) / (O.targets.regular - O.cookedFrom), 0, 1)
	local white = Color3.new(1, 1, 1)
	if seconds <= O.targets.regular then
		return shown, white
	elseif seconds <= O.targets.well then
		return shown, white:Lerp(PILE_WELL, (seconds - O.targets.regular) / (O.targets.well - O.targets.regular))
	elseif seconds < O.burntAt then
		return shown, PILE_WELL:Lerp(PILE_BURNT, (seconds - O.targets.well) / (O.burntAt - O.targets.well))
	end
	return shown, PILE_BURNT
end
-- The cheese surfaces' drawing grid (see strideFor): strides dividing CheeseMap.G, and the
-- least on-screen size of a drawn square.
local STRIDES = { 1, 2, 3, 4, 6 }
-- The sauce surface's strides divide its grid (MakeSauce.GRID * SauceCover.FINE). Never every
-- node: a spread redraws every frame while it is dragged, and every node cost 12 to 13 ms of
-- geometry a redraw in Studio (2026-11-02, with the deep-red bands); every 2nd node 3.5 to 4.3 ms
-- (the slice 2 discs: 1.9 ms), its squares about 16 px on the large desktop pizza.
local SAUCE_STRIDES = { 2, 3, 4, 6, 8, 12 }
local MIN_TILE_PX = 4.5
-- The melt (proposal, Lawson to judge): from the end of the raw state (rawUntil) to cooked
-- (cookedFrom). First the finished base fades in UNDER the still-solid shreds (the gaps between
-- them fill with cheese), then the shreds fade out over the now-solid base, so the sauce never
-- shows through a half-clear cheese (a cross-fade washed the cheese pink halfway through).
-- MELT_BASE: the share of the melt the base takes to appear.
local MELT_BASE = 0.4
local function meltShare(seconds: number?): number
	if not seconds then
		return 0
	end
	return math.clamp((seconds - Config.Oven.rawUntil) / (Config.Oven.cookedFrom - Config.Oven.rawUntil), 0, 1)
end
local function cheeseColor(seconds: number?): Color3
	if not seconds or seconds <= CHEESE_COLORS[1].at then
		return CHEESE_COLORS[1].color
	end
	for i = 1, #CHEESE_COLORS - 1 do
		local a, b = CHEESE_COLORS[i], CHEESE_COLORS[i + 1]
		if seconds < b.at then
			return a.color:Lerp(b.color, (seconds - a.at) / (b.at - a.at))
		end
	end
	return CHEESE_COLORS[#CHEESE_COLORS].color
end

-- The r13 stamps' single swap to the cooked P15 stamp (kept for the A/B only): halfway through
-- the toppings' raw-to-baked crossfade (Widgets: from half the light bake to the regular bake).
local SAUCE_COOKED_AT = (Config.Oven.targets.light * 0.5 + Config.Oven.targets.regular) / 2
local SCORCH = Color3.fromRGB(150, 105, 85) -- sauce at the burnt time (proposal)

-- The two neighbouring states and how far the bake is from the first to the second.
local function blend(states: { any }, seconds: number): (number, number)
	for i = 1, #states - 1 do
		if seconds < states[i + 1].at then
			return i, math.clamp((seconds - states[i].at) / (states[i + 1].at - states[i].at), 0, 1)
		end
	end
	return #states - 1, 1
end
-- Falling cheese (Lawson 2026-12-01: the drop looked "like a whole bunch of stickers are being
-- instantly slapped onto the pizza"): while the Make station pours (layers.drop), each new raw
-- pinch falls from the shaker to its place over FALL s, speeding up as it falls (gravity), turning
-- a little and coming in from FALL_FADE transparency, then lands where the record puts it. The
-- record, the map and the grade never wait for it: the pinch is on the pizza from the start, only
-- its picture travels. Reduced motion: no fall. Proposals.
local FALL = 0.3
-- A landed pinch settles: it arrives LAND_SWELL larger and eases to its size over LAND s (the
-- house rule: pictures give a little when they land; small things get no freeze or shake).
local LAND = 0.1
local LAND_SWELL = 0.14
local FALL_TURN = 30 -- degrees the pinch turns on the way down
local FALL_FADE = 0.4
local ROLLS = { "food_dough_roll_01", "food_dough_roll_02", "food_dough_roll_03", "food_dough_roll_04", "food_dough_roll_05", "food_dough_roll_06" }

export type Options = {
	-- "surface", "material" or "stamps" (default Config.FoodArt.sauce).
	sauce: string?,
	-- "v2" or "v1" (default Config.FoodArt.cheese).
	cheese: string?,
	-- "base", "strict" or "shreds" (default Config.FoodArt.cheeseView).
	cheeseView: string?,
	-- Lawson's Batch 1 art (default Config.FoodArt.batch1).
	batch1: boolean?,
}

-- What the cheese view last drew, for the proofs: the base variant, the map's measures, the
-- dough shares the base and the strict outline cover, and the drawn strict area against the
-- map's covered nodes (dough-local units).
export type CheeseInfo = {
	view: string,
	variant: string?,
	measure: CheeseMap.Measure?,
	baseShare: number?,
	strictShare: number?,
	strictDrawn: number?,
	baseDrawn: number?,
	tiles: number,
	heaps: number?, -- (Batch 1) heap stamps drawn over the pile spots
}

-- What the sauce last drew, for the proofs: the surface's tiles, its drawn area (dough-local) and
-- its drawing grid's stride (nil in the other modes), and the discs drawn (with the surface, the
-- specks beside it).
export type SauceInfo = {
	mode: string,
	tiles: number,
	drawn: number?,
	specks: number,
	stride: number?,
	deepTiles: number?,
}

export type Layers = {
	frame: Frame,
	place: (Layers, number, number, number, any, number?) -> (),
	dough: (Layers, boolean, number?) -> (),
	bake: (Layers, number?) -> (),
	sauce: (Layers, { number }?, { any }?) -> (),
	cheese: (Layers, { any }?) -> (),
	drop: (Layers, Vector2?) -> (),
	cheeseInfo: (Layers) -> CheeseInfo,
	sauceInfo: (Layers) -> SauceInfo,
}

local function key(S: any, F: number): string
	return string.format("%.5f,%.5f,%.5f,%.5f,%.3f", S.a, S.b, S.c, S.d, F)
end

-- (Stamps) Composite opacity wanted at thickness t: full credit (half an even layer) shows nearly
-- opaque; thinner shows proportionally thinner.
local function opacity(t: number): number
	if t <= 0 then
		return 0
	end
	return FULL_OPACITY * math.min(1, t / MakeSauce.HALF)
end

-- The unsheared draw R(phi) diag(a, b) nearest the view's local stretch J (least squares): every
-- material disc of a view uses it, so all of them sample the map with one orientation and scale
-- and their overlaps show the same material. Returns phi (degrees) and a, b (px per dough-local
-- unit along the drawn axes). Exact for a round dough; on a sheared oval the residual is the
-- shear the GUI cannot draw.
local function tileFit(J: any): (number, number, number)
	local function miss(phi: number): (number, number, number)
		local c, s = math.cos(phi), math.sin(phi)
		local m11, m12 = c * J.a + s * J.c, c * J.b + s * J.d
		local m21, m22 = -s * J.a + c * J.c, -s * J.b + c * J.d
		if m11 <= 0 or m22 <= 0 then
			return math.huge, m11, m22
		end
		return m12 * m12 + m21 * m21, m11, m22
	end
	local best, phi = math.huge, 0
	for k = 0, 359 do
		local e = miss(math.rad(k))
		if e < best then
			best, phi = e, math.rad(k)
		end
	end
	local step = math.rad(1)
	for _ = 1, 24 do
		step /= 2
		for _, p in { phi - step, phi + step } do
			local e = miss(p)
			if e < best then
				best, phi = e, p
			end
		end
	end
	local _, a, b = miss(phi)
	return math.deg(phi), a, b
end

function MakeLayers.new(parent: GuiObject, zIndex: number, options: Options?): Layers
	local opts: Options = options or {}
	local sauceMode = opts.sauce or Config.FoodArt.sauce
	local stampsMode = sauceMode == "stamps"
	local surfaceMode = sauceMode == "surface"
	local CHEESES = cheeseStates(opts.cheese or Config.FoodArt.cheese)
	local batch1 = if opts.batch1 ~= nil then opts.batch1 else Config.FoodArt.batch1
	local frame = Ui.new("Frame", { Name = "Food", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = zIndex, Parent = parent })
	local doughLayer = Ui.new("Frame", { Name = "Dough", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = zIndex, Visible = false, Parent = frame })
	local keys: { ImageLabel } = {}
	for i, name in ROLLS do
		local img = Ui.new("ImageLabel", { Name = "Roll" .. i, BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = zIndex, Visible = false, Parent = doughLayer })
		Art.apply(img, name)
		keys[i] = img
	end
	-- The baked crusts: the lower state fully shown, the upper fading in over it.
	local crustLower = Ui.new("ImageLabel", { Name = "CrustLower", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = zIndex, Visible = false, Parent = doughLayer })
	local crustUpper = Ui.new("ImageLabel", { Name = "CrustUpper", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = zIndex + 1, Visible = false, Parent = doughLayer })
	local spillLayer = Ui.new("Frame", { Name = "Spill", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = zIndex, Parent = frame })
	local sauceLayer = Ui.new("Frame", { Name = "Sauce", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = zIndex, Parent = frame })
	local dollopLayer = Ui.new("Frame", { Name = "Dollops", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = zIndex + 1, Parent = frame })
	local cheeseLayer = Ui.new("Frame", { Name = "Cheese", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = zIndex + 2, Parent = frame })
	-- One flattened group per layer, sized to the pizza (not the station), so overlapping discs
	-- or pinches inside a group never add opacity to each other and the cooking share is one
	-- GroupTransparency.
	local function group(name: string, z: number, under: Instance): CanvasGroup
		return Ui.new("CanvasGroup", { Name = name, BackgroundTransparency = 1, ZIndex = z, Parent = under })
	end
	local sauceRaw = group("Raw", 1, sauceLayer)
	local sauceCooked = group("Cooked", 2, sauceLayer)
	sauceCooked.Visible = false
	local cheeseLower = group("Lower", 1, cheeseLayer)
	local cheeseUpper = group("Upper", 2, cheeseLayer)
	cheeseUpper.Visible = false
	local fallLayer = Ui.new("Frame", { Name = "Falling", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 3, Parent = cheeseLayer })
	local cheeseView = opts.cheeseView or Config.FoodArt.cheeseView
	-- Slice 8a surfaces (FoodSurface): the strict outline, the baked base and its piles.
	-- The strict outline and the base lie under the piles, and all three under the shreds'
	-- groups (ZIndex 1 and 2 in the cheese layer).
	-- Batch 1: the base is the authored art of the current variant and state, a second surface
	-- of the next state fading in over it (BASE_STATES), and the piles are heap stamps.
	local strictSurface = FoodSurface.new(cheeseLayer, -3, "Strict", { color = CHEESE_RAW })
	local baseSurface = if batch1
		then FoodSurface.new(cheeseLayer, -3, "Base", { image = baseArt("even", "melted"), imagePx = BASE_PX, span = 1, group = true })
		else FoodSurface.new(cheeseLayer, -3, "Base", { color = CHEESE_COLORS[1].color })
	local baseUpper = if batch1 then FoodSurface.new(cheeseLayer, -2, "BaseUpper", { image = baseArt("even", "golden"), imagePx = BASE_PX, span = 1, group = true }) else nil
	local pileSurface = FoodSurface.new(cheeseLayer, -1, "Piles", { color = CHEESE_COLORS[1].color })
	local pileLayer = Ui.new("Frame", { Name = "PileStamps", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = -1, Parent = cheeseLayer })
	-- Slice 8a sauce surfaces ("surface" mode): the raw material, the cooked one fading in over
	-- it in the oven, and the deep-red bands over both; under the specks' groups (ZIndex 1 and 2
	-- in the sauce layer). Batch 1: the bands are the thick material, raw ones over the raw
	-- surface and cooked ones over the cooked surface, so the cooked pair fades in over the raw.
	local sauceSurfaces = if surfaceMode
		then {
			raw = FoodSurface.new(sauceLayer, if batch1 then -4 else -2, "SurfaceRaw", { image = "sauce_material_raw_v2", imagePx = MATERIAL_PX, span = SauceCover.SPAN }),
			cooked = FoodSurface.new(sauceLayer, if batch1 then -2 else -1, "SurfaceCooked", { image = "sauce_material_cooked_v2", imagePx = MATERIAL_PX, span = SauceCover.SPAN, group = true }),
			bands = {} :: { FoodSurface.Surface },
			cookedBands = {} :: { FoodSurface.Surface },
		}
		else nil
	if sauceSurfaces then
		for j in SauceCover.DEEP_LEVELS do
			if batch1 then
				local band = FoodSurface.new(sauceLayer, -3, "Thick" .. j, { image = "sauce_material_thick_raw", imagePx = MATERIAL_PX, span = SauceCover.SPAN, pad = 0 })
				band:look(Color3.new(1, 1, 1), 1 - THICK_OPACITY[j])
				sauceSurfaces.bands[j] = band
				local cooked = FoodSurface.new(sauceLayer, -1, "ThickCooked" .. j, { image = "sauce_material_thick_cooked", imagePx = MATERIAL_PX, span = SauceCover.SPAN, pad = 0 })
				cooked:look(Color3.new(1, 1, 1), 1)
				sauceSurfaces.cookedBands[j] = cooked
			else
				local band = FoodSurface.new(sauceLayer, 0, "Deep" .. j, { color = DEEP_RAW, pad = 0 })
				band:look(DEEP_RAW, 1 - BAND_OPACITY[j])
				sauceSurfaces.bands[j] = band
			end
		end
	end
	local deepTiles = 0
	local sauceTiles: { SurfaceTiles.Tile } = {}
	local sauceStride: number? = nil
	local speckCount = 0
	-- The map of the pinches last drawn, its look and tiles (nil until a view needs them).
	local mapKey = ""
	local cheeseLook: CheeseMap.Look? = nil
	local strictTiles: { SurfaceTiles.Tile } = {}
	local baseTiles: { SurfaceTiles.Tile } = {}
	local pileTiles: { SurfaceTiles.Tile } = {}
	local strictPileTiles: { SurfaceTiles.Tile } = {}
	local surfacesKey = ""
	-- Batch 1: the pile spots of the map last drawn and their heap stamps.
	local spots: { PileSpot } = {}
	local heaps: { ImageLabel } = {}
	local heapsShown = 0

	local geometry = ""
	local cx, cy, F, flat = 0, 0, 1, 1
	-- Seconds in the oven (nil: not baked, the raw art).
	local baked: number? = nil
	local sauceArt = "food_sauce_raw"
	local S: any = G.shape(0.95, 0.95, 0)
	-- The view's local stretch, the material discs' shared draw and the groups' top-left corners
	-- (px in the frame).
	local J: any = G.localStretch(S, F, flat)
	local tileRot, tileA, tileB = 0, 1, 1
	-- The surfaces' draw (SurfaceTiles.fit) and the turn of their tiles' grid.
	local surfRot, surfA, surfB, surfTurn = 0, 1, 1, 0
	-- A surface's drawing grid: every `stride`-th node of its field's, the finest whose squares
	-- (`step` dough-local apart) are at least MIN_TILE_PX on screen. A small pizza (the phone's
	-- oven, about 2.4 px per cheese map square) drawn square by square shows a ragged outline,
	-- each 2 px tile resolving its edge in a pixel or two; every second node gives about 5 px
	-- tiles and a smooth chain of straight pieces (nothing a phone could show is lost).
	local function strideFor(step: number, strides: { number }): number
		local square = math.min(surfA, surfB) * step
		for _, k in strides do
			if square * k >= MIN_TILE_PX then
				return k
			end
		end
		return strides[#strides]
	end
	local sauceOrigin, cheeseOrigin = Vector2.zero, Vector2.zero
	-- (Stamps) one per drawn grid point, with the fine cells it averages.
	-- near: the cells within the stamp's reach, nearest first, with their distances (for the edge).
	-- reach: the distance from the stamp's centre to the field's outer edge (extent plus half a
	-- cell), so no stamp is drawn past the grid the grade sees.
	type Stamp = { image: ImageLabel, cells: { number }, near: { { number } }, reach: number, turn: number, size: number, shown: number, tint: number, color: Color3? }
	local stamps: { Stamp } = {}
	-- (Material) one tile per field cell that has carried sauce (made on first use): its raw
	-- label, its cooked twin once the pizza has been in the oven, and what it last showed.
	type Tile = { raw: ImageLabel, cooked: ImageLabel?, key: string, shown: boolean }
	local tiles: { [number]: Tile } = {}
	local cookedOn = false
	local spills: { ImageLabel } = {}
	local dollops: { ImageLabel } = {}
	-- The cooking tint on the dollops and the smear (white when raw).
	local foodTint = Color3.new(1, 1, 1)
	-- Each pinch: its lower state (in cheeseLower) and its upper state (in cheeseUpper).
	local pinches: { { ImageLabel } } = {}
	-- The field last drawn: a replay memo's field is never changed, so the same table again
	-- (a frame with no new action) needs no redraw.
	local drawn: { number }? = nil
	-- The cheese last drawn (pinches, place and the pair of cooking states).
	local cheeseKey = ""
	-- Falling pinches (see FALL): where new pinches fall from (px from their place; nil: they
	-- appear in place), how many pinches were drawn last time, and the falling pictures by
	-- pinch number (a copy of the pinch in fallLayer, above the groups so nothing clips it).
	local dropOffset: Vector2? = nil
	local landed = 0
	type Fall = { img: ImageLabel, to: Vector2, from: Vector2, turn: number, size: Vector2, swell: number }
	local falls: { [number]: Fall } = {}
	local startFall: (number, Vector2, Vector2) -> ()

	local function screen(q: any): Vector2
		local o = G.screenOf(S, F, flat, q)
		return Vector2.new(cx + o.x, cy + o.y)
	end
	local function fit(img: ImageLabel, diameter: number, share: number, turn: number)
		local canvas = diameter / share
		local f = G.spriteFit(J, canvas, canvas, math.rad(turn))
		img.Size = UDim2.fromOffset(f.width, f.height)
		img.Rotation = f.rotation
	end
	-- Sizes a group to the screen box of the dough-local square +-reach; returns its corner.
	local function placeGroup(g: CanvasGroup, reach: number): Vector2
		local x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
		for _, q in { { x = -reach, y = -reach }, { x = reach, y = -reach }, { x = -reach, y = reach }, { x = reach, y = reach } } do
			local p = screen(q)
			x0, y0, x1, y1 = math.min(x0, p.X), math.min(y0, p.Y), math.max(x1, p.X), math.max(y1, p.Y)
		end
		x0, y0 = math.floor(x0), math.floor(y0)
		g.Position = UDim2.fromOffset(x0, y0)
		g.Size = UDim2.fromOffset(math.ceil(x1) - x0, math.ceil(y1) - y0)
		return Vector2.new(x0, y0)
	end

	local function newDisc(art: string, under: CanvasGroup): ImageLabel
		local img = Ui.new("ImageLabel", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Visible = false, Parent = under })
		Ui.new("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = img })
		Art.apply(img, art)
		return img
	end
	local function drawDisc(img: ImageLabel, disc: SauceCover.Disc)
		local p = screen(disc) - sauceOrigin
		-- Pinhole guard: a disc closing a patch is drawn at least CLOSE_PX (screen px, along the
		-- view's shorter axis) past the corner it shares with its diagonal neighbour, so pixel
		-- rounding never opens pinholes between four covered discs. It applies wherever that
		-- disc is small on screen (the phone views, and the flattened oven view at HD too), and
		-- never past the disc's own limit (SauceCover.EDGE_TOL onto a cell drawn bare), so it
		-- cannot fill or shrink a scored hole.
		if disc.kind == "full" then
			local least = MakeSauce.CELL * math.sqrt(2) + 2 * CLOSE_PX / math.min(tileA, tileB)
			least = math.min(least, 2 * disc.limit)
			if disc.w < least then
				disc = table.clone(disc)
				disc.w, disc.h = least, least
			end
		end
		img.Position = UDim2.fromOffset(p.X, p.Y)
		img.Size = UDim2.fromOffset(tileA * disc.w, tileB * disc.h)
		img.Rotation = tileRot
		local u, v, uw, vh = SauceCover.uv(disc)
		img.ImageRectOffset = Vector2.new(u * MATERIAL_PX, v * MATERIAL_PX)
		img.ImageRectSize = Vector2.new(uw * MATERIAL_PX, vh * MATERIAL_PX)
		img.ImageColor3 = Color3.new(1, 1, 1):Lerp(DEEP, disc.deep)
	end

	local function build()
		drawn = nil
		if stampsMode then
			for _, st in stamps do
				st.image:Destroy()
			end
			table.clear(stamps)
			local N = MakeSauce.GRID
			for gx = -N, N, 2 do
				for gy = -N, N, 2 do
					local centre = MakeSauce.cellAt(gx, gy)
					if centre then
						local cells = {}
						for dx = -1, 1 do
							for dy = -1, 1 do
								local i = MakeSauce.cellAt(gx + dx, gy + dy)
								if i then
									table.insert(cells, i)
								end
							end
						end
						-- A fixed small offset and turn per stamp, so the regular grid does not show
						-- through as a lattice.
						local n = #stamps + 1
						local jx = (((n * 0.6180339887) % 1) - 0.5) * JITTER
						local jy = (((n * 0.7548776662) % 1) - 0.5) * JITTER
						local px, py = MakeSauce.xs[centre] + jx, MakeSauce.ys[centre] + jy
						local near = {}
						for _, i in MakeSauce.cellsNear(px, py, STAMP / 2 + MakeSauce.CELL) do
							table.insert(near, { i, math.sqrt((MakeSauce.xs[i] - px) ^ 2 + (MakeSauce.ys[i] - py) ^ 2) })
						end
						table.sort(near, function(a, b)
							return a[2] < b[2]
						end)
						local s = screen({ x = px, y = py })
						local img = Ui.new("ImageLabel", {
							BackgroundTransparency = 1,
							AnchorPoint = Vector2.new(0.5, 0.5),
							Position = UDim2.fromOffset(s.X, s.Y),
							ImageTransparency = 1,
							Visible = false,
							ZIndex = zIndex,
							Parent = sauceLayer,
						})
						local turn = (n * 137.5) % 360
						fit(img, STAMP, SAUCE_SHARE, turn)
						Art.apply(img, sauceArt)
						local reach = Config.Sauce.extent + MakeSauce.CELL / 2 - math.sqrt(px * px + py * py)
						table.insert(stamps, { image = img, cells = cells, near = near, reach = reach, turn = turn, size = STAMP, shown = 0, tint = 0 })
					end
				end
			end
		else
			-- The discs are redrawn at the new place when next shown.
			for _, tile in tiles do
				tile.key = ""
			end
		end
		for _, d in dollops do
			d:Destroy()
		end
		table.clear(dollops)
		for _, p in pinches do
			p[1]:Destroy()
			p[2]:Destroy()
		end
		table.clear(pinches)
		cheeseKey = ""
		for n in falls do
			Motion.stop(falls[n])
			falls[n].img:Destroy()
		end
		table.clear(falls)
		landed = 0
	end

	local layers = {} :: Layers
	layers.frame = frame

	-- Where the dough is drawn: centre (px in the parent), pizza frame F (px, its width), dough
	-- shape S and the view's flatten (the oven's, StationLayout.OVEN; 1 elsewhere).
	function layers.place(_self: Layers, x: number, y: number, frameSize: number, shape: any, flatten: number?)
		local f = flatten or 1
		local k = key(shape, frameSize) .. string.format("|%.2f,%.2f|%.3f", x, y, f)
		if k == geometry then
			return
		end
		geometry = k
		cx, cy, F, S, flat = x, y, frameSize, shape, f
		J = G.localStretch(S, F, flat)
		tileRot, tileA, tileB = tileFit(J)
		surfRot, surfA, surfB, surfTurn = SurfaceTiles.fit(J)
		sauceOrigin = placeGroup(sauceRaw, SAUCE_REACH)
		placeGroup(sauceCooked, SAUCE_REACH)
		cheeseOrigin = placeGroup(cheeseLower, CHEESE_REACH)
		placeGroup(cheeseUpper, CHEESE_REACH)
		-- The surfaces' tiles are on the turned grid: back to dough-local, then to the screen.
		local turn = surfTurn
		local surfScreen = if turn == 0
			then screen
			else function(u: any): Vector2
				local px, py = SurfaceTiles.unturn(turn, u.x, u.y)
				return screen({ x = px, y = py })
			end
		for _, surf in { strictSurface, baseSurface, pileSurface } do
			surf:place(Vector2.zero, surfScreen, surfRot, surfA, surfB)
		end
		if baseUpper then
			baseUpper:place(Vector2.zero, surfScreen, surfRot, surfA, surfB)
		end
		if sauceSurfaces then
			sauceSurfaces.raw:place(Vector2.zero, surfScreen, surfRot, surfA, surfB)
			sauceSurfaces.cooked:place(Vector2.zero, surfScreen, surfRot, surfA, surfB)
			for _, band in sauceSurfaces.bands do
				band:place(Vector2.zero, surfScreen, surfRot, surfA, surfB)
			end
			for _, band in sauceSurfaces.cookedBands do
				band:place(Vector2.zero, surfScreen, surfRot, surfA, surfB)
			end
		end
		surfacesKey = ""
		build()
	end

	-- The rolled dough under the food (the Topping view; Make draws its own, with the ball): the
	-- two appearance keys either side of the mean radius, the upper one crossfaded in, fitted to
	-- the scored oval. With `seconds` (in the oven) the bare crusts take over by the bake
	-- timeline: raw keys, then light, regular, well done and burnt crusts, each crossfaded.
	function layers.dough(_self: Layers, on: boolean, seconds: number?)
		doughLayer.Visible = on
		if not on then
			return
		end
		local pl = G.bodyPlacement(G.ellipseOf(G.viewMatrix(S, F, flat)), DOUGH_BODY)
		local function put(img: ImageLabel)
			img.Size = UDim2.fromOffset(pl.width, pl.height)
			img.Rotation = pl.rotation
			img.Position = UDim2.fromOffset(cx + pl.offset.x, cy + pl.offset.y)
		end
		local ci, ct = 1, 0
		if seconds then
			ci, ct = blend(CRUSTS, seconds)
		end
		-- Raw keys show until the light crust is fully in.
		local rawShown = ci == 1
		local i1, i2, w = G.stateBlend(G.meanRadius(S))
		for i, k in keys do
			local shown = rawShown and (i == i1 or (i == i2 and w > 0))
			k.Visible = shown
			if shown then
				put(k)
				local upper = i == i2 and i2 ~= i1
				k.ZIndex = if upper then zIndex + 1 else zIndex
				k.ImageTransparency = if upper then 1 - w else 0
			end
		end
		local lowerArt = CRUSTS[ci].art
		crustLower.Visible = lowerArt ~= nil
		if lowerArt then
			Art.apply(crustLower, lowerArt)
			put(crustLower)
		end
		crustUpper.Visible = seconds ~= nil and ct > 0
		if crustUpper.Visible then
			Art.apply(crustUpper, CRUSTS[ci + 1].art :: string)
			put(crustUpper)
			-- Over the raw keys (two of them may be stacked) the light crust sits above both.
			crustUpper.ZIndex = zIndex + 2
			crustUpper.ImageTransparency = 1 - ct
		end
	end

	-- The cooking tint on the dollops and the board smear.
	local function tintFood()
		for _, img in dollops do
			img.ImageColor3 = foodTint
		end
		for _, img in spills do
			img.ImageColor3 = foodTint
		end
	end

	-- How long the pizza has been in the oven (nil: not baked). Material: the cooked discs come
	-- in over the raw ones as one group (the cooking share is its GroupTransparency), both
	-- scorch together, the dollops and the smear take the same cooking; nothing is redrawn.
	-- Stamps (A/B only): swaps every stamp to P15 at SAUCE_COOKED_AT and redraws the tints.
	-- The cheese moves through its states. Call before sauce() and cheese() so they draw with it.
	function layers.bake(_self: Layers, seconds: number?)
		baked = seconds
		if stampsMode then
			local art = if seconds and seconds >= SAUCE_COOKED_AT then "food_sauce_cooked" else "food_sauce_raw"
			if art ~= sauceArt then
				sauceArt = art
				for _, st in stamps do
					Art.apply(st.image, art)
				end
			end
			-- The deep-red and scorch tints are combined in sauce(); force them to be redone.
			drawn = nil
			return
		end
		if seconds and not cookedOn then
			-- The cooked twins are made by the next sauce().
			cookedOn = true
			drawn = nil
		end
		local k = math.floor(SauceCover.cooked(seconds) * 50 + 0.5) / 50
		sauceRaw.Visible = k < 1
		sauceCooked.Visible = cookedOn and k > 0
		sauceCooked.GroupTransparency = 1 - k
		local hot = Color3.new(1, 1, 1):Lerp(SCORCH, SauceCover.scorched(seconds))
		sauceRaw.GroupColor3 = hot
		sauceCooked.GroupColor3 = hot
		if sauceSurfaces then
			-- The cooked surface fades in over the raw one (same tiles); the raw one is hidden
			-- once covered. Scorch is the look colour of both.
			sauceSurfaces.raw:look(hot, if k >= 1 and cookedOn then 1 else 0)
			sauceSurfaces.cooked:look(hot, if cookedOn then 1 - k else 1)
			if batch1 then
				-- The thick material: raw bands under the cooked surface, cooked bands over it
				-- fading in with it; scorch is their colour too.
				for j, band in sauceSurfaces.bands do
					band:look(hot, if k >= 1 and cookedOn then 1 else 1 - THICK_OPACITY[j])
				end
				for j, band in sauceSurfaces.cookedBands do
					band:look(hot, if cookedOn then 1 - THICK_OPACITY[j] * k else 1)
				end
			else
				local deep = DEEP_RAW:Lerp(DEEP_COOKED, if cookedOn then k else 0)
				local color = Color3.new(deep.R * hot.R, deep.G * hot.G, deep.B * hot.B)
				for j, band in sauceSurfaces.bands do
					band:look(color, 1 - BAND_OPACITY[j])
				end
			end
		end
		local cook = Color3.new(1, 1, 1):Lerp(COOK_TINT, k)
		local tint = Color3.new(cook.R * hot.R, cook.G * hot.G, cook.B * hot.B)
		if tint ~= foodTint then
			foodTint = tint
			tintFood()
		end
	end

	-- (Stamps) the r13 drawing, kept for the A/B.
	local function drawStamps(field: { number }?)
		local bare = BARE * MakeSauce.HALF
		for _, st in stamps do
			local t = 0
			local size = STAMP
			if field then
				for _, i in st.cells do
					t += field[i]
				end
				t /= #st.cells
				-- The stamp's edge stops half a cell short of the nearest unsauced cell.
				for _, c in st.near do
					if field[c[1]] < bare then
						size = math.clamp(2 * (c[2] - MakeSauce.CELL / 2), 0, STAMP)
						break
					end
				end
				-- Nor past the field's own edge (1.2 plus half a cell): cells beyond it are never
				-- scored, so the drawn sauce stops there too.
				size = math.min(size, 2 * math.max(st.reach, 0))
				size = math.floor(size / SIZE_STEP) * SIZE_STEP
			end
			if size <= 0 then
				t = 0
			elseif math.abs(size - st.size) > 1e-6 then
				st.size = size
				fit(st.image, size, SAUCE_SHARE, st.turn)
			end
			-- Split the wanted opacity between the stamps that overlap one point.
			local a = 1 - (1 - opacity(t)) ^ (1 / OVERLAP)
			local shown = math.floor(a * 200 + 0.5) / 200
			local tint = math.floor(math.clamp((t / MakeSauce.EVEN - 1.3) / 1.7, 0, 1) * 20 + 0.5) / 20
			if shown ~= st.shown then
				st.shown = shown
				st.image.Visible = shown > 0
				st.image.ImageTransparency = 1 - shown
			end
			local scorch = 0
			if baked and baked > Config.Oven.targets.regular then
				scorch = math.clamp((baked - Config.Oven.targets.regular) / (Config.Oven.burntAt - Config.Oven.targets.regular), 0, 1)
			end
			local deep = Color3.new(1, 1, 1):Lerp(DEEP, tint)
			local hot = Color3.new(1, 1, 1):Lerp(SCORCH, scorch)
			local color = Color3.new(deep.R * hot.R, deep.G * hot.G, deep.B * hot.B)
			if tint ~= st.tint or color ~= st.color then
				st.tint = tint
				st.color = color
				st.image.ImageColor3 = color
			end
		end
	end

	-- (Surface) the continuous surface of the field (SauceCover.layers), raw and, once the
	-- pizza has been in the oven, cooked, with the deep-red bands of a thick layer over it.
	local function drawSurface(field: { number }?)
		local surfaces = sauceSurfaces :: any
		if not field then
			sauceTiles = {}
			sauceStride = nil
			deepTiles = 0
			surfaces.raw:clear()
			surfaces.cooked:clear()
			for _, band in surfaces.bands do
				band:clear()
			end
			for _, band in surfaces.cookedBands do
				band:clear()
			end
			return
		end
		local stride = strideFor(MakeSauce.CELL / SauceCover.FINE, SAUCE_STRIDES)
		sauceStride = stride
		local drawnLayers = SauceCover.layers(field, stride, true, surfTurn)
		sauceTiles = drawnLayers.surface
		surfaces.raw:draw(sauceTiles)
		if cookedOn then
			surfaces.cooked:draw(sauceTiles)
		else
			surfaces.cooked:clear()
		end
		deepTiles = 0
		for j, band in surfaces.bands do
			local b = drawnLayers.bands[j]
			if b and #b.tiles > 0 then
				band:draw(b.tiles)
				deepTiles += #b.tiles
			else
				band:clear()
			end
			local cooked = surfaces.cookedBands[j]
			if cooked then
				if cookedOn and b and #b.tiles > 0 then
					cooked:draw(b.tiles)
				else
					cooked:clear()
				end
			end
		end
	end

	-- (Material) the discs of the field and the smear of its spill. With the surface, only the
	-- specks of thin sauce it does not reach are discs.
	local function drawMaterial(field: { number }?)
		local seen: { [number]: boolean } = {}
		if surfaceMode then
			drawSurface(field)
		end
		speckCount = 0
		if field then
			for _, disc in (if surfaceMode then SauceCover.specks(field) else SauceCover.discs(field)) do
				speckCount += 1
				seen[disc.cell] = true
				local tile = tiles[disc.cell]
				if not tile then
					tile = { raw = newDisc("sauce_material_raw_v2", sauceRaw), cooked = nil, key = "", shown = false }
					tiles[disc.cell] = tile
				end
				if cookedOn and not tile.cooked then
					tile.cooked = newDisc("sauce_material_cooked_v2", sauceCooked)
					tile.key = ""
				end
				local key = string.format("%.4f,%.4f,%.4f,%.4f,%.2f,%.4f", disc.x, disc.y, disc.w, disc.h, disc.deep, math.min(disc.limit, 1))
				if tile.key ~= key then
					tile.key = key
					drawDisc(tile.raw, disc)
					if tile.cooked then
						drawDisc(tile.cooked, disc)
					end
				end
				if not tile.shown then
					tile.shown = true
					tile.raw.Visible = true
					if tile.cooked then
						tile.cooked.Visible = true
					end
				end
			end
		end
		for i, tile in tiles do
			if tile.shown and not seen[i] then
				tile.shown = false
				tile.raw.Visible = false
				if tile.cooked then
					tile.cooked.Visible = false
				end
			end
		end
		local n = 0
		for _, sp in (if field then SauceCover.spills(field) else {}) do
			n += 1
			local img = spills[n]
			if not img then
				img = Ui.new("ImageLabel", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), ImageColor3 = foodTint, Parent = spillLayer })
				Art.apply(img, "sauce_board_spill_v2")
				spills[n] = img
			end
			local s = screen(sp)
			img.Position = UDim2.fromOffset(s.X, s.Y)
			fit(img, sp.width, SPILL_SHARE, math.deg(sp.along))
			img.Visible = true
		end
		for i = n + 1, #spills do
			spills[i].Visible = false
		end
	end

	-- The sauce field (nil: none) and the pours that made it (for the dollops).
	function layers.sauce(_self: Layers, field: { number }?, actions: { any }?)
		if field ~= nil and rawequal(field, drawn) then
			return
		end
		drawn = field
		if stampsMode then
			drawStamps(field)
		else
			drawMaterial(field)
		end
		-- Dollops: a pour still mostly where it landed (the mean thickness around it against one
		-- fresh ladle's) shows the P7 deposit, fading as it is spread away.
		local fresh = 1 / (math.pi * Config.Sauce.pourRadius ^ 2)
		local n = 0
		for _, a in actions or {} do
			if a.kind == "pour" and field then
				local cells = MakeSauce.cellsNear(a.x, a.y, Config.Sauce.pourRadius * 0.5)
				local t = 0
				for _, i in cells do
					t += field[i]
				end
				t = if #cells > 0 then t / #cells else 0
				local strength = math.clamp((t / fresh - 0.7) / 0.3, 0, 1)
				n += 1
				local img = dollops[n]
				if not img then
					img = Ui.new("ImageLabel", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), ImageColor3 = foodTint, ZIndex = zIndex + 1, Parent = dollopLayer })
					Art.apply(img, if batch1 then POURS[(n - 1) % #POURS + 1] else "food_sauce_dollop")
					dollops[n] = img
				end
				local s = screen(a)
				img.Position = UDim2.fromOffset(s.X, s.Y)
				fit(img, DOLLOP, if batch1 then Assets.Meta.pourShare else DOLLOP_SHARE, (n * 97) % 360)
				img.ImageTransparency = 1 - strength
				img.Visible = strength > 0
			end
		end
		for i = n + 1, #dollops do
			dollops[i].Visible = false
		end
	end

	-- Starts pinch n's fall: a copy in fallLayer from (to + from) to `to` (px in the frame);
	-- when it lands the pinch itself shows and the copy goes.
	startFall = function(n: number, to: Vector2, from: Vector2)
		local img = Ui.new("ImageLabel", { Name = "Pinch", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Parent = fallLayer })
		local fall: Fall = { img = img, to = to, from = from, turn = 0, size = Vector2.zero, swell = 1 }
		falls[n] = fall
		Motion.run(fall, FALL + LAND, function(q)
			local t = q * (FALL + LAND)
			local p = math.min(1, t / FALL)
			local e = p * p
			local at = fall.to + fall.from * (1 - e)
			img.Position = UDim2.fromOffset(at.X, at.Y)
			img.Rotation = fall.turn + FALL_TURN * (1 - p)
			img.ImageTransparency = FALL_FADE * math.max(0, 1 - p / 0.3)
			-- Landed: a touch larger, easing out to its own size.
			local l = math.clamp((t - FALL) / LAND, 0, 1)
			fall.swell = if t >= FALL then 1 + LAND_SWELL * (1 - l) * (1 - l) else 1
			img.Size = UDim2.fromOffset(fall.size.X * fall.swell, fall.size.Y * fall.swell)
		end, function()
			img:Destroy()
			if falls[n] == fall then
				falls[n] = nil
				local pair = pinches[n]
				if pair then
					pair[1].ImageTransparency = 0
					pair[2].ImageTransparency = 0
				end
			end
		end)
	end

	-- The cheese pinches (dough-local), in placement order, in the cooking state of the bake
	-- (raw when not baked). Slice 8a (Config.FoodArt.cheeseView):
	--  * "base": the loose shreds (Astra's raw pinch art) until the melt; then the finished base
	--    fades in under them and they fade out over it (meltShare, MELT_BASE); the base and its
	--    piles are shaped from the shared map (CheeseMap.look). Batch 1: the base is the authored
	--    art of the map's variant through the bake states, the piles are heap stamps and the raw
	--    shreds are the six authored pinches; with batch1 off, the flat-colour placeholder.
	--  * "strict": the map's own outline (the scored coverage) and its piles, raw colour, then
	--    the bake's.
	--  * "shreds": the pinch sprites through every state (before slice 8a), the lower state in
	--    one group and the upper one fading in as a second group over it.
	-- Shreds near the dough's edge are drawn smaller, or moved in, so they stop at it
	-- (CheeseMap.shred).
	local function drawShreds(list: { any }?, i: number, fadeOut: number)
		local n = 0
		for _, p in list or {} do
			n += 1
			local pair = pinches[n]
			if not pair then
				local lower = Ui.new("ImageLabel", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Parent = cheeseLower })
				local upper = Ui.new("ImageLabel", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Parent = cheeseUpper })
				pair = { lower, upper }
				pinches[n] = pair
			end
			local centre, radius = CheeseMap.shred(p)
			local at = screen(centre)
			local s = at - cheeseOrigin
			-- A new pinch while the station pours: its picture falls (FALL), the pinch itself
			-- hidden until it lands.
			if n > landed and dropOffset and fadeOut == 0 and not Motion.reduced() and not falls[n] then
				startFall(n, at, (dropOffset :: Vector2) + Vector2.new(((n * 37) % 11 - 5) * 0.6, 0))
			end
			local fall = falls[n]
			for j, img in pair do
				img.Position = UDim2.fromOffset(s.X, s.Y)
				fit(img, 2 * radius, CHEESE_SHARE, shredTurn(p, n))
				local art = if j == 1 then CHEESES[i].art else CHEESES[i + 1].art
				if batch1 and art == "food_cheese_raw" then
					art = RAW_PINCHES[(n - 1) % #RAW_PINCHES + 1]
				end
				if img:GetAttribute("Look") ~= art then
					img:SetAttribute("Look", art)
					Art.apply(img, art)
				end
				-- The shreds fade out as one picture (their group), not each by itself: the
				-- pinches of a pile lie over one another, and fading each alone drew every
				-- overlap and soft edge as a grey outline on the melted base (the "small lines"
				-- of Lawson's playthrough, 23 Dec 2026, with FoodSurface's tile lines).
				img.ImageTransparency = if fall then 1 else 0
				img.Visible = fadeOut < 1
			end
			if fall then
				-- The falling copy takes the pinch's look and lands where it is drawn now.
				local lower = pair[1]
				fall.to = at
				fall.size = Vector2.new(lower.Size.X.Offset, lower.Size.Y.Offset)
				fall.img.Size = UDim2.fromOffset(fall.size.X * fall.swell, fall.size.Y * fall.swell)
				fall.turn = lower.Rotation
				if fall.img:GetAttribute("Look") ~= lower:GetAttribute("Look") then
					fall.img:SetAttribute("Look", lower:GetAttribute("Look"))
					Art.apply(fall.img, lower:GetAttribute("Look") :: string)
				end
			end
		end
		for j = n + 1, #pinches do
			pinches[j][1].Visible = false
			pinches[j][2].Visible = false
		end
		cheeseLower.GroupTransparency = fadeOut
		-- Pinches taken away (Undo, another pizza) stop falling.
		for k, fall in falls do
			if k > n then
				Motion.stop(fall)
				fall.img:Destroy()
				falls[k] = nil
			end
		end
		landed = n
	end

	local cheeseFields: { { number } }? = nil
	local tilesStride, tilesTurn = 0, 0
	local function buildTiles(stride: number)
		local fields = cheeseFields
		if not fields then
			return
		end
		tilesStride, tilesTurn = stride, surfTurn
		strictTiles = CheeseMap.tiles(fields[1], stride, surfTurn)
		baseTiles = CheeseMap.tiles(fields[2], stride, surfTurn)
		pileTiles = CheeseMap.tiles(fields[3], stride, surfTurn)
		strictPileTiles = CheeseMap.tiles(fields[4], stride, surfTurn)
		surfacesKey = ""
	end

	-- The map, its look and the surfaces' tiles, rebuilt only when the pinches (or the drawing
	-- grid) change.
	local function mapFor(list: { any }?)
		local parts = {}
		for _, p in list or {} do
			table.insert(parts, string.format("%.4f,%.4f", p.x, p.y))
		end
		local k = table.concat(parts, "|")
		local stride = strideFor(CheeseMap.GRID_STEP, STRIDES)
		if k == mapKey and cheeseLook then
			if stride ~= tilesStride or surfTurn ~= tilesTurn then
				buildTiles(stride)
			end
			return
		end
		mapKey = k
		local map = CheeseMap.build(list or {})
		local look = CheeseMap.look(map)
		cheeseLook = look
		cheeseFields = { map.edge, look.base, look.piles, look.strictPiles }
		spots = if batch1 then pileSpots(look.piles) else {}
		buildTiles(stride)
	end

	-- (Batch 1) the heap stamps over the pile spots, placed and sized; their look is set by
	-- layers.cheese.
	local function drawHeaps()
		local n = 0
		for _, spot in spots do
			n += 1
			local img = heaps[n]
			if not img then
				img = Ui.new("ImageLabel", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Parent = pileLayer })
				heaps[n] = img
			end
			local art, canvas = pileStamp(spot)
			if img:GetAttribute("Look") ~= art then
				img:SetAttribute("Look", art)
				Art.apply(img, art)
			end
			local s = screen(spot)
			img.Position = UDim2.fromOffset(s.X, s.Y)
			fit(img, canvas, 1, 0)
			img.Visible = true
		end
		for j = n + 1, #heaps do
			heaps[j].Visible = false
		end
		heapsShown = n
	end
	local function hideHeaps()
		for _, img in heaps do
			img.Visible = false
		end
		heapsShown = 0
	end

	-- Where new raw pinches fall from while the station pours (px above their place), or nil
	-- when they should appear in place (FALL).
	function layers.drop(_self: Layers, offset: Vector2?)
		dropOffset = offset
	end

	function layers.cheese(_self: Layers, list: { any }?)
		local i, t = 1, 0
		if baked and cheeseView == "shreds" then
			i, t = blend(CHEESES, baked)
			t = math.floor(t * 50 + 0.5) / 50
		end
		local melt = if cheeseView == "base" then math.floor(meltShare(baked) * 50 + 0.5) / 50 else 0
		local useMap = cheeseView == "strict" or (cheeseView == "base" and melt > 0)
		if useMap then
			mapFor(list)
		end
		-- The surfaces: drawn when the pinches or the place change, recoloured every call.
		local sk = geometry .. "|" .. mapKey .. "|" .. cheeseView .. "|" .. tostring(useMap)
		if useMap and sk ~= surfacesKey then
			surfacesKey = sk
			if cheeseView == "strict" then
				strictSurface:draw(strictTiles)
				baseSurface:clear()
				if baseUpper then
					baseUpper:clear()
				end
				hideHeaps()
				pileSurface:draw(strictPileTiles)
			else
				strictSurface:clear()
				baseSurface:draw(baseTiles)
				if baseUpper then
					baseUpper:draw(baseTiles)
				end
				if batch1 then
					pileSurface:clear()
					drawHeaps()
				else
					pileSurface:draw(pileTiles)
				end
			end
		elseif not useMap and surfacesKey ~= "" then
			surfacesKey = ""
			strictSurface:clear()
			baseSurface:clear()
			if baseUpper then
				baseUpper:clear()
			end
			hideHeaps()
			pileSurface:clear()
		end
		if cheeseView == "strict" then
			local c = if baked then cheeseColor(math.floor(baked * 50 + 0.5) / 50) else CHEESE_RAW
			strictSurface:look(c, 0)
			pileSurface:look(Color3.new(c.R * PILE_SHADE.R, c.G * PILE_SHADE.G, c.B * PILE_SHADE.B), 0)
		elseif cheeseView == "base" and melt > 0 and batch1 and baseUpper and cheeseLook then
			-- The authored base of the map's variant: the lower state shown in full once the
			-- melt has brought it in, the next one fading in over it; the heaps over the piles.
			local s = math.floor((baked :: number) * 50 + 0.5) / 50
			local bi, bt = blend(BASE_STATES, s)
			local variant = cheeseLook.variant
			baseSurface:setImage(baseArt(variant, BASE_STATES[bi].state))
			baseUpper:setImage(baseArt(variant, BASE_STATES[bi + 1].state))
			local shown = math.clamp(melt / MELT_BASE, 0, 1)
			local white = Color3.new(1, 1, 1)
			baseSurface:look(white, 1 - shown)
			baseUpper:look(white, if bt > 0 then 1 - shown * bt else 1)
			local heapShown, heapTint = pileLook(s)
			local heapTransparency = 1 - shown * heapShown
			for j = 1, heapsShown do
				heaps[j].ImageTransparency = heapTransparency
				heaps[j].ImageColor3 = heapTint
				heaps[j].Visible = heapTransparency < 1
			end
		elseif cheeseView == "base" and melt > 0 then
			local c = cheeseColor(math.floor((baked :: number) * 50 + 0.5) / 50)
			local shown = math.clamp(melt / MELT_BASE, 0, 1)
			baseSurface:look(c, 1 - shown)
			pileSurface:look(Color3.new(c.R * PILE_SHADE.R, c.G * PILE_SHADE.G, c.B * PILE_SHADE.B), 1 - shown)
		end
		-- The shreds.
		cheeseUpper.Visible = cheeseView == "shreds" and baked ~= nil and t > 0
		cheeseUpper.GroupTransparency = 1 - t
		local showShreds = cheeseView == "shreds" or (cheeseView == "base" and melt < 1)
		local parts = { geometry, tostring(i), cheeseView, tostring(melt), tostring(showShreds) }
		for _, p in list or {} do
			table.insert(parts, string.format("%.4f,%.4f", p.x, p.y))
		end
		local k = table.concat(parts, "|")
		if k == cheeseKey then
			return
		end
		cheeseKey = k
		-- The shreds go quickly at first and slowly at the end (1 - (1 - q)^2): over the solid
		-- base only their soft edges still show, as grey outlines, so most of them is gone in
		-- the first third of their fade (23 Dec 2026; the fade still ends with the melt).
		local leaving = if cheeseView == "base" then math.clamp((melt - MELT_BASE) / (1 - MELT_BASE), 0, 1) else 0
		drawShreds(if showShreds then list else {}, i, leaving * (2 - leaving))
	end

	function layers.sauceInfo(_self: Layers): SauceInfo
		return {
			mode = sauceMode,
			tiles = if sauceSurfaces then sauceSurfaces.raw:count() else 0,
			drawn = if sauceSurfaces then SurfaceTiles.area(sauceTiles) else nil,
			specks = speckCount,
			stride = sauceStride,
			deepTiles = deepTiles,
		}
	end

	function layers.cheeseInfo(_self: Layers): CheeseInfo
		local look = cheeseLook
		local info: CheeseInfo = { view = cheeseView, tiles = strictSurface:count() + baseSurface:count() + pileSurface:count(), heaps = heapsShown }
		if look then
			info.variant = look.variant
			info.measure = look.measure
			info.baseShare = look.baseShare
			info.strictShare = look.strictShare
			info.strictDrawn = SurfaceTiles.area(strictTiles)
			info.baseDrawn = SurfaceTiles.area(baseTiles)
		end
		return info
	end

	return layers
end

return MakeLayers
