--!strict
-- The navigation's motion as numbers (Lawson 2026-12-03: "when selecting a tab like order, I
-- want the paper to fill up in warm color and a pencil to animate in, and toppings, sauces,
-- and cheese to fall onto the pizza when you have it selected, smoke to come out the chimney,
-- or the cutting blade to shine with a glimmer when you select it, as well as a sound and
-- smooth animation that we can test (just as a prototype- will be cut if i deem it too much)
-- between windows"): the move between two screens and the four tab pictures' animations.
-- Pure: no services, no instances, so the timing and the values every motion ends on can be
-- checked offline (tests/nav_plan_check.luau). TabFx and ScreenChange play these.
--
-- Every number here is a proposal for Lawson to judge in play. The rules it keeps: a tab
-- switch finishes inside the one transition system (220 ms default, 250 ms at most); a tab
-- picture's animation plays on top of that and never delays the screen; reduced motion is a
-- plain fade.

local MotionPlan = require(script.Parent.MotionPlan)

local NavPlan = {}

-- THE SWITCH for the prototype between screens: the dissolve, the slide and both sounds. Off,
-- a tab switch is exactly what it was before (the new screen slides in 24 px over 140 ms, in
-- silence). In Studio a LocalPlayer attribute of the same purpose flips it during play
-- (RestaurantariaScreenChange = false or true), so both can be compared without a new build.
NavPlan.SCREEN_CHANGE = true
-- The four tab pictures' animations (Studio attribute RestaurantariaTabFx). Off, nothing
-- moves; the chosen tab still keeps its colours (NavPlan.tabPicture).
NavPlan.TAB_FX = true

NavPlan.T = {
	-- Between screens: the screen being left dissolves into the picture behind the next one
	-- (cover), the screens swap under it, and the next screen's content fades in while it
	-- slides the last few pixels into place (reveal). Cover and reveal add up to `change`.
	change = 0.22,
	cover = 0.08,
	-- The slide: this share of the work surface's width, inside a pixel range. The screen
	-- being left moves `leaveShare` of it the other way while it is covered.
	slideShare = 0.03,
	slideMin = 20,
	slideMax = 44,
	leaveShare = 0.4,
	-- The coral pill under the tabs travels with the screens.
	pill = 0.22,
	-- The chosen tab's picture and label answer the tap: one small overshoot.
	popFrom = 0.94,
	popPeak = 1.08,
	pop = 0.22,
	-- How long the two sounds may be heard, whatever the file's own length (the first
	-- candidates measured 288 ms and 350 ms in Studio): the click inside the sound style's
	-- 35 to 80 ms, the swish over with the change. Each fades out over its last `soundFade`.
	clickOver = 0.08,
	swishOver = 0.22,
	soundFade = 0.4,
}

local function clamp01(x: number): number
	return if x < 0 then 0 elseif x > 1 then 1 else x
end

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

------------------------------------------------------------------------------------------
-- The tab pictures

-- The picture a tab shows. Lawson 2026-12-03, playing the first build: "The "Bake" and "Cut"
-- tab icons lose color when selected". The V2 pack's "selected" pictures of Order, Bake and
-- Cut are the same drawings in pale cream, made for the coral pill; only Make's (Astra r14)
-- is in colour. So a chosen tab keeps the picture it has when it is not chosen, and all four
-- are in colour. DECLARED INTERIM: coloured "selected" pictures for the three are asked for
-- (ART-REQUESTS-PENDING AR-55); name a tab here once its own has arrived. The pale pictures
-- stay in use as the light in two animations (TabFx: Order's paper before it fills, the
-- streak on the cutter's blade).
NavPlan.COLOURED_SELECTED = { Topping = true } :: { [string]: boolean }

function NavPlan.tabPicture(name: string, chosen: boolean): string
	return string.format("icon_nav_%s_%s", name:lower(), if chosen and NavPlan.COLOURED_SELECTED[name] then "selected" else "idle")
end

------------------------------------------------------------------------------------------
-- Between screens

-- Which way the next screen comes from: 1 from the right (its tab is further right), -1 from
-- the left, 0 when there is no travel (the same screen, or one the tab row does not hold).
function NavPlan.direction(order: { string }, from: string?, to: string): number
	local a = if from then table.find(order, from) else nil
	local b = table.find(order, to)
	if not a or not b or a == b then
		return 0
	end
	return if b > a then 1 else -1
end

-- Whose backdrop picture covers a change from `from` to `to` (`flat`: the screens that have
-- one). The next screen's own. A screen that shows the 3D room has none, the room is what is
-- behind it (Studio check 2026-12-03: its flat painting showed over the room and the two
-- ghosted), so going there the picture is that of the screen being left, which then
-- dissolves into the room. nil: no picture, the screens swap as they are.
function NavPlan.picture(from: string?, to: string, flat: { [string]: boolean }): string?
	if flat[to] then
		return to
	end
	return if from and from ~= to and flat[from] then from else nil
end

-- Pixels the next screen slides, for a work surface `width` px wide.
function NavPlan.slide(width: number): number
	local T = NavPlan.T
	return math.clamp(math.round(width * T.slideShare), T.slideMin, T.slideMax)
end

-- "full": cover, swap, reveal (a tab or an oven pill was tapped). "reveal": the screens have
-- swapped already and only the reveal plays (the game moved the player itself, after a
-- serve, and what follows needs the new screen at once). "reduced": a plain fade.
export type Mode = "full" | "reveal" | "reduced"

function NavPlan.changeLength(mode: Mode): number
	local T = NavPlan.T
	if mode == "reduced" then
		return MotionPlan.T.reducedFade
	elseif mode == "reveal" then
		return T.change - T.cover
	end
	return T.change
end

-- When the screens swap, in seconds from the start.
function NavPlan.swapAt(mode: Mode): number
	return if mode == "full" then NavPlan.T.cover else 0
end

export type Change = {
	-- How solid the picture over the screens is (0 clear, 1 solid).
	veil: number,
	-- True once the next screen is the one underneath.
	swapped: boolean,
	-- Share of its slide the screen being left has moved away (0 to 1).
	leave: number,
	-- Share of its slide the next screen still has to travel (1 to 0).
	enter: number,
}

-- The state of a change `t` seconds in. It starts clear, is solid at the swap and ends clear
-- with the next screen exactly in place.
function NavPlan.change(t: number, mode: Mode): Change
	local total = NavPlan.changeLength(mode)
	if mode == "reduced" then
		local q = clamp01(t / total)
		return { veil = 1 - q, swapped = true, leave = 1, enter = 0 }
	end
	local cover = NavPlan.swapAt(mode)
	if t < cover then
		local q = clamp01(t / cover)
		-- Quick at first, so the screen being left is gone before the swap.
		return { veil = math.sin(q * math.pi / 2), swapped = false, leave = q * q, enter = 1 }
	end
	local q = clamp01((t - cover) / (total - cover))
	local r = 1 - q
	return { veil = r * r, swapped = true, leave = 1, enter = 1 - MotionPlan.easeOut(q) }
end

-- Where the picture over the screens sits so that it lies exactly on the screen's own
-- backdrop: the backdrop covers a `view` px viewport from an `alignX`, `alignY` corner inside
-- its layer (`layerX`, `layerY`, `layerW`, `layerH` in the same space as `clipX`, `clipY`,
-- the corner of the frame that holds the picture). Returns x, y, width, height in that frame.
function NavPlan.veilRect(
	viewX: number,
	viewY: number,
	artW: number,
	artH: number,
	alignX: number,
	alignY: number,
	layerX: number,
	layerY: number,
	layerW: number,
	layerH: number,
	clipX: number,
	clipY: number
): (number, number, number, number)
	local k = math.max(viewX / artW, viewY / artH)
	local w, h = math.ceil(artW * k), math.ceil(artH * k)
	local x = layerX + alignX * (layerW - w) - clipX
	local y = layerY + alignY * (layerH - h) - clipY
	return x, y, w, h
end

------------------------------------------------------------------------------------------
-- Tab pictures. Positions and sizes are shares of the tab's square icon (0, 0 its top left).

-- A track of keys { t, x, y, turn, show }: the value at `t`, easing in and out of each key.
type Key = { number }
local function track(keys: { Key }, t: number): (number, number, number, number)
	local first, last = keys[1], keys[#keys]
	if t <= first[1] then
		return first[2], first[3], first[4], first[5]
	end
	for i = 2, #keys do
		local a, b = keys[i - 1], keys[i]
		if t < b[1] then
			local q = MotionPlan.easeInOut((t - a[1]) / (b[1] - a[1]))
			return lerp(a[2], b[2], q), lerp(a[3], b[3], q), lerp(a[4], b[4], q), lerp(a[5], b[5], q)
		end
	end
	return last[2], last[3], last[4], last[5]
end

-- Order: the white paper fills with its warm colours from the bottom up, and a pencil comes
-- in from the upper right, writes across the paper and rests on its lower right corner.
NavPlan.ORDER = {
	fillAt = 0.04,
	fill = 0.36,
	-- The pencil's picture is this share of the icon, its point at (tipX, tipY) of the picture.
	pencilSize = 0.62,
	tipX = 0.08,
	tipY = 0.92,
	-- Where the point is: { seconds, x, y, turn in degrees, show (0 hidden, 1 shown) }.
	pencil = {
		{ 0.16, 1.10, 0.10, -24, 0 },
		{ 0.30, 0.66, 0.40, 0, 1 },
		{ 0.365, 0.42, 0.47, -6, 1 },
		{ 0.43, 0.68, 0.54, 0, 1 },
		{ 0.495, 0.44, 0.61, -6, 1 },
		{ 0.56, 0.70, 0.68, 0, 1 },
		{ 0.74, 0.84, 0.86, 10, 1 },
	} :: { Key },
	length = 0.74,
}

-- Share of the paper that is filled (0 none, 1 all of it), from the bottom.
function NavPlan.orderFill(t: number): number
	local o = NavPlan.ORDER
	return MotionPlan.easeOut((t - o.fillAt) / o.fill)
end

-- The pencil's point at `t`: x, y, turn (degrees), show.
function NavPlan.pencil(t: number): (number, number, number, number)
	return track(NavPlan.ORDER.pencil, t)
end

-- Make: sauce, then cheese, then toppings fall onto the dough, each landing with a small
-- squash, clear of the rolling pin that lies across the picture. Delivered food art.
export type Piece = { art: string, x: number, y: number, size: number, turn: number, at: number }
NavPlan.MAKE = {
	pieces = {
		{ art = "sauce_pour_1", x = 0.31, y = 0.31, size = 0.28, turn = 0, at = 0.06 },
		{ art = "cheese_raw_pinch_1", x = 0.67, y = 0.69, size = 0.26, turn = 0, at = 0.20 },
		{ art = "topping_pepperoni_1", x = 0.44, y = 0.20, size = 0.20, turn = 0, at = 0.34 },
		{ art = "topping_basil_1", x = 0.58, y = 0.80, size = 0.20, turn = -20, at = 0.44 },
	} :: { Piece },
	-- A piece falls `drop` icon heights in `fall` seconds, fading in over the first part of
	-- the way, then squashes by `squashBy` for `squash` seconds.
	fall = 0.26,
	drop = 0.9,
	fadeIn = 0.35,
	squash = 0.12,
	squashBy = 0.22,
	length = 0.84,
}

-- A piece that starts falling at `at`, seen at `t`: how far above its resting place it is
-- (icon heights), its width and height as shares of its own size, and how solid it is.
function NavPlan.fall(t: number, at: number): (number, number, number, number)
	local m = NavPlan.MAKE
	local since = t - at
	if since < 0 then
		return m.drop, 1, 1, 0
	end
	if since < m.fall then
		local q = since / m.fall
		return m.drop * (1 - q * q), 1, 1, clamp01(q / m.fadeIn)
	end
	local s = clamp01((since - m.fall) / m.squash)
	local k = (1 - s) * (1 - s) * m.squashBy
	return 0, 1 + k, 1 - k, 1
end

-- Bake: three puffs of smoke leave the chimney, rise, spread and fade.
NavPlan.BAKE = {
	-- When each puff leaves and how far it drifts sideways by the end.
	puffs = { { at = 0.04, drift = -0.10 }, { at = 0.22, drift = 0.12 }, { at = 0.40, drift = -0.04 } },
	life = 0.62,
	-- The chimney's top, the rise, and a puff's size at each end of its life.
	x = 0.5,
	y = 0.07,
	rise = 0.62,
	from = 0.24,
	to = 0.6,
	-- Supplied smoke frames (fx_smoke_puff_1 to _8), once uploaded: they grow and thin out
	-- by themselves, so a puff keeps one size and rises less.
	frames = 8,
	frameSize = 0.92,
	frameRise = 0.2,
	length = 1.04,
}

-- A puff at `q` of its life (0 to 1): share of its rise, share of the way from its first to
-- its last size, how solid it is, and which smoke frame shows.
function NavPlan.puff(q: number): (number, number, number, number)
	q = clamp01(q)
	local grown = MotionPlan.easeOut(q)
	local solid = clamp01(q / 0.15)
	if q > 0.45 then
		solid *= 1 - ((q - 0.45) / 0.55) ^ 1.5
	end
	local frame = math.min(NavPlan.BAKE.frames, 1 + math.floor(q * NavPlan.BAKE.frames))
	return grown, grown, solid, frame
end

-- Cut: the cutter rocks once as if it had just sliced, a streak of light crosses the blade
-- and two twinkles flare on its rim.
NavPlan.CUT = {
	rock = 0.3,
	rockBy = -12, -- degrees at the far end of the rock
	rockBack = 0.25, -- share of the rock it swings past upright on the way back
	sweepAt = 0.04,
	sweep = 0.42,
	-- The streak of light crosses the blade only: the blade is the right two thirds of the
	-- picture (0.30 to 0.93 of its width), and over the wooden handle a pale streak would be
	-- a stripe. The middle of the band goes from `glintFrom` to `glintTo` of the picture's
	-- width (the band is `glintWide` wide), coming up over the first `glintIn` of the way.
	glintFrom = 0.40,
	glintTo = 1.10,
	glintWide = 0.28,
	glintIn = 0.3,
	twinkles = {
		{ x = 0.8, y = 0.16, size = 0.46, at = 0.16, life = 0.5 },
		{ x = 0.4, y = 0.5, size = 0.28, at = 0.34, life = 0.42 },
	},
	length = 0.76,
}

-- The cutter's turn (degrees) at `t`: out to rockBy, back past upright once, ending on 0.
function NavPlan.rock(t: number): number
	local c = NavPlan.CUT
	local q = clamp01(t / c.rock)
	if q < 0.3 then
		return c.rockBy * MotionPlan.easeOut(q / 0.3)
	end
	return c.rockBy * (1 - MotionPlan.pop((q - 0.3) / 0.7, 0, 1 + c.rockBack))
end

-- The streak on the cutter's blade at `t`: where the middle of the band is (share of the
-- picture's width) and how solid the streak is (0 nothing, 1 all of it). Nothing before it
-- starts and nothing once it has crossed.
function NavPlan.glint(t: number): (number, number)
	local c = NavPlan.CUT
	local q = (t - c.sweepAt) / c.sweep
	if q <= 0 or q >= 1 then
		return if q <= 0 then c.glintFrom else c.glintTo, 0
	end
	return lerp(c.glintFrom, c.glintTo, MotionPlan.easeInOut(q)), clamp01(q / c.glintIn)
end

-- Seconds a tab picture's animation runs ("Order", "Topping", "Bake", "Cut").
function NavPlan.length(name: string): number
	if name == "Order" then
		return NavPlan.ORDER.length
	elseif name == "Topping" then
		return NavPlan.MAKE.length
	elseif name == "Bake" then
		return NavPlan.BAKE.length
	elseif name == "Cut" then
		return NavPlan.CUT.length
	end
	return 0
end

return NavPlan
