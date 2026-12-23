--!strict
-- The level-up card as numbers (Lawson's approved direction, 2026-12-20,
-- Level-2-approved-direction.png): where everything on it lies for any screen, how large its
-- words are, which supplied picture stands for each perk, the words it shows, and the timing of
-- its staging: the arrival in three acts (the number, the gift, the choice), its idle life, a
-- press, the pick, the reward going home and the card leaving (audit of 2026-12-21).
-- Pure: no services and no instances, so the layout can be checked offline for the small phone,
-- an iPad and a desktop (tests/level_up_plan_check.luau). LevelUpCard builds and plays it.
--
-- Everything is measured on the approved picture (1334 x 750, its panel 1206 x 612) and scaled
-- by `s`, card px per picture px. Words never go under the type floors: 16 primary, 14
-- secondary, 18 for headings on a phone.

local LevelUpPlan = {}

-- The approved picture's own measures, in its px.
LevelUpPlan.PICTURE = {
	panelW = 1206,
	panelH = 612,
	frame = 43, -- the red frame and its bevel: the face starts this far in
	titleRow = 128, -- from the panel's top to the banner's top
	titleCentre = 70,
	titleSize = 110,
	banner = 94,
	bannerText = 44,
	chooseRow = 46,
	chooseText = 38,
	chooseNote = 28,
	gapAbove = 14, -- banner to the choose line
	gapBelow = 12, -- choose line to the cards
	cardGap = 20,
	cardLip = 8,
	nameText = 46,
	benefitText = 26,
	pill = 54,
	pillInset = 14,
	cardAspect = 360 / 272,
}

-- A perk's picture is never smaller than this, px.
LevelUpPlan.PICTURE_FLOOR = 40

export type Box = { x: number, y: number, w: number, h: number }
-- Everything in px of the summary layer's own units. panel: from the layer's top left. title,
-- banner, choose and cards: from the panel's top left. picture, name and pill: from a card's.
export type Layout = {
	s: number,
	panel: Box,
	frame: number,
	title: Box,
	titleSize: number,
	numberSize: number,
	hat: number, -- the hat's height
	burst: number, -- a title mark's height
	banner: Box?,
	bannerText: number,
	bannerNote: number,
	bannerIcon: number,
	choose: Box,
	chooseText: number,
	chooseNote: number,
	cards: { Box },
	lip: number,
	picture: Box,
	name: Box,
	nameSize: number,
	pill: Box,
	benefitSize: number,
	benefitLines: number,
	-- The benefit's amount ("+10"), in gold lettering, one and a half times its words.
	amountSize: number,
	-- The panel's height while it holds only the title and the unlock strip (the title alone
	-- when the level opens nothing): a panel is never bigger than what is on it.
	small: number,
}

local function round(x: number): number
	return math.floor(x + 0.5)
end

-- A line's width in px: an estimate (about 0.53 em a character in the body face), used when the
-- engine has not measured the label yet and by the offline check.
function LevelUpPlan.textWidth(text: string, size: number): number
	return math.ceil(#text * size * 0.53)
end

-- area: the summary layer's size in its own units; compact: a phone held sideways;
-- offers: perks on offer (1 to 3); unlock: the level opens a topping (the banner);
-- benefitWidth(size): the longest benefit line's width at that text size (nil: nothing known,
-- one line).
function LevelUpPlan.layout(area: Vector2, compact: boolean, offers: number, unlock: boolean, benefitWidth: ((number) -> number)?): Layout
	local P = LevelUpPlan.PICTURE
	local n = math.clamp(offers, 1, 3)
	local marginX, marginY = if compact then 8 else 24, if compact then 6 else 24
	local maxW, maxH = area.X - 2 * marginX, area.Y - 2 * marginY
	-- The picture's panel is 82 % of the screen high and twice as wide. A phone gives it all
	-- the height there is, and a little more width than that for its three cards.
	local h = if compact then maxH else math.min(maxH, math.floor(area.Y * 0.84))
	local w = math.min(maxW, math.floor(h * (if compact then 2.14 else 2)))
	h = math.min(h, math.floor(w / 1.45))

	local function build(hh: number, squeeze: number): (Layout, number)
		local s = math.min(w / P.panelW, hh / P.panelH)
		-- A phone's rows above the cards are a little tighter than the picture's, so the cards
		-- keep room for a picture, a name and a benefit at their floors.
		local tight = (if compact then 0.85 else 1) * squeeze
		local frame = round(P.frame * s)
		local titleRow = round(P.titleRow * s * tight)
		local titleSize = math.max(round(P.titleSize * s * tight), 30)
		local title: Box = { x = 0, y = 0, w = w, h = titleRow }
		local y = titleRow
		local banner: Box? = nil
		local bannerText = math.max(round(P.bannerText * s), 18)
		if unlock then
			local bh = math.max(round(P.banner * s * tight), 40)
			banner = { x = frame + round(2 * s), y = y, w = w - 2 * (frame + round(2 * s)), h = bh }
			y += bh + math.max(round(P.gapAbove * s * tight), 4)
		else
			y += math.max(round(4 * s), 2)
		end
		local chooseText = math.max(round(P.chooseText * s), 18)
		local chooseRow = math.max(round(P.chooseRow * s), chooseText + 4)
		local choose: Box = { x = frame, y = y, w = w - 2 * frame, h = chooseRow }
		y += chooseRow + math.max(round(P.gapBelow * s * tight), 4)
		local cardsBottom = hh - frame - math.max(round(2 * s), 1)
		local cardH = cardsBottom - y
		local gap = math.max(round(P.cardGap * s), 8)
		local innerW = w - 2 * (frame + round(2 * s))
		local cardW = math.min(math.floor((innerW - gap * (n - 1)) / n), round(cardH * 1.6))
		local total = cardW * n + gap * (n - 1)
		local cards: { Box } = {}
		for i = 1, n do
			cards[i] = { x = round((w - total) / 2) + (i - 1) * (cardW + gap), y = y, w = cardW, h = cardH }
		end
		-- Inside a card: the benefit pill at the foot, the name above it, the picture in the rest.
		local lip = math.max(round(P.cardLip * s), 3)
		local benefitSize = math.max(round(23 * s), if compact then 14 else 16)
		local pillInset = math.max(round(P.pillInset * s), 6)
		local pillW = cardW - 2 * pillInset
		local padX = math.max(round(10 * s), 6)
		local lines = 1
		if benefitWidth and benefitWidth(benefitSize) > pillW - 2 * padX then
			lines = 2
		end
		local lineH = benefitSize * 1.37
		local pillH = math.max(round(50 * s), math.ceil(lineH * lines + 8))
		local pillBottom = cardH - lip - math.max(round(9 * s), 5)
		local pill: Box = { x = pillInset, y = pillBottom - pillH, w = pillW, h = pillH }
		-- The picture leads: about 40% of the card's width at the picture's own size (audit fault
		-- 14), so the name and the pill sit close under it.
		local nameSize = math.max(round(42 * s), if compact then 18 else 20)
		local nameH = math.ceil(nameSize * 1.1)
		local name: Box = { x = padX, y = pill.y - math.max(round(4 * s), 2) - nameH, w = cardW - 2 * padX, h = nameH }
		local top = math.max(round(10 * s), 5)
		local side = math.min(name.y - math.max(round(2 * s), 1) - top, cardW - 2 * math.max(round(28 * s), 10))
		-- The picture's art (the round shape inside its square) also stays clear of the chosen
		-- card's check at its largest, in the card's upper right corner.
		local checkD = math.max(26, round(60 * s))
		local checkAt = round(checkD * LevelUpPlan.CHECK_INSET)
		local checkR = checkD / 2 * LevelUpPlan.PICK.checkPeak
		local function clearOfCheck(sd: number): number
			local py = top + math.max(round((name.y - top - sd) / 2), 0) + sd / 2
			return math.sqrt((cardW / 2 - checkAt) ^ 2 + (checkAt - py) ^ 2) - checkR - sd / 2
		end
		while side > LevelUpPlan.PICTURE_FLOOR and clearOfCheck(side) < 0.6 do
			side -= 1
		end
		local picture: Box = { x = round((cardW - side) / 2), y = top + math.max(round((name.y - top - side) / 2), 0), w = side, h = side }
		local layout: Layout = {
			s = s,
			panel = { x = round((area.X - w) / 2), y = round((area.Y - hh) / 2), w = w, h = hh },
			frame = frame,
			title = title,
			titleSize = titleSize,
			numberSize = round(titleSize * 1.2),
			-- The hat's and the marks' canvases are square with clear padding (Assets.Meta.levelHat,
			-- levelBurst): these sizes draw the hat as tall as the picture's and the marks at theirs.
			hat = round(titleSize * 1.11),
			burst = round(titleSize * 0.67),
			banner = banner,
			bannerText = bannerText,
			bannerNote = math.max(round(26 * s), 14),
			bannerIcon = if banner then round(banner.h * 0.66) else 0,
			choose = choose,
			chooseText = chooseText,
			chooseNote = math.max(round(P.chooseNote * s), 14),
			cards = cards,
			lip = lip,
			picture = picture,
			name = name,
			nameSize = nameSize,
			pill = pill,
			benefitSize = benefitSize,
			benefitLines = lines,
			amountSize = round(benefitSize * 1.5),
			small = (if banner then banner.y + banner.h else titleRow) + frame + math.max(round(6 * s), 3),
		}
		return layout, cardW
	end

	local layout, cardW = build(h, 1)
	-- A very short phone with a benefit on two lines: the rows above the cards give up a little
	-- more, so the perk's picture never falls under PICTURE_FLOOR.
	for _, squeeze in { 0.85, 0.7, 0.6 } do
		if not compact or layout.picture.w >= LevelUpPlan.PICTURE_FLOOR then
			break
		end
		layout, cardW = build(h, squeeze)
	end
	-- On a squarer screen (an iPad) the cards would stand much taller than they are wide: the
	-- panel gives the difference back, so they keep close to the picture's shape.
	local tall = layout.cards[1].h - math.floor(cardW * 0.95)
	if tall > 0 and not compact then
		layout = build(h - tall, 1)
	end
	return layout
end

------------------------------------------------------------------------------------------
-- Pictures and words

-- The picture that stands for each perk: supplied art already in the game, one or more images
-- laid in a square (x, y: the image's centre; size: its side; all as shares of the square;
-- turn: degrees). Bigger tips is the game's own coin twice; More patience and Lunch rush are
-- Astra's day pictures (AR-68: the stopwatch and the three guests), the same two the approved
-- picture uses. A perk with no entry shows no picture.
-- rock: degrees a piece sways either way while the card waits; hop: px it bobs.
-- glints: gold sparkles beside the picture (ar66_fx_glint), as in the approved picture.
export type Piece = { art: string, x: number, y: number, size: number, turn: number, rock: number, hop: number }
export type Picture = { pieces: { Piece }, glints: { { x: number, y: number, size: number } } }
LevelUpPlan.Pictures = {
	biggerTips = {
		pieces = {
			{ art = "icon_coin", x = 0.36, y = 0.4, size = 0.6, turn = -10, rock = 5, hop = 0 },
			{ art = "icon_coin", x = 0.64, y = 0.62, size = 0.6, turn = 8, rock = -5, hop = 0 },
		},
		glints = { { x = 0.9, y = 0.12, size = 0.26 }, { x = 0.06, y = 0.78, size = 0.16 } },
	},
	morePatience = {
		pieces = { { art = "ar68_day_rush", x = 0.5, y = 0.52, size = 0.98, turn = 0, rock = 3.5, hop = 0 } },
		glints = { { x = 0.96, y = 0.14, size = 0.26 }, { x = 0.04, y = 0.84, size = 0.16 } },
	},
	lunchRush = {
		pieces = { { art = "ar68_day_team", x = 0.5, y = 0.52, size = 1, turn = 0, rock = 0, hop = 2.5 } },
		glints = { { x = 0.97, y = 0.1, size = 0.26 }, { x = 0.02, y = 0.8, size = 0.16 } },
	},
} :: { [string]: Picture }

-- A piece's sway (degrees) and bob (px, of a picture `side` px across) at `clock` seconds.
LevelUpPlan.LIFE = 2.3 -- seconds a sway takes
function LevelUpPlan.life(piece: Piece, clock: number, side: number): (number, number)
	local w = math.sin(clock / LevelUpPlan.LIFE * 2 * math.pi)
	return piece.rock * w, -math.abs(w) * piece.hop * side / 100
end

-- A benefit line in two parts: its leading amount ("+10"), drawn in gold, and the rest
-- (" seconds of patience"). A line with no leading amount comes back whole as the rest.
function LevelUpPlan.benefitParts(text: string): (string, string)
	local lead, rest = string.match(text, "^([%+%-]?%d+)(.*)$")
	if lead then
		return lead, rest
	end
	return "", text
end

-- The line under the banner. The perk a player picks counts from the next day's shift
-- (ShiftService applies choices between shifts).
LevelUpPlan.CHOOSE = "Choose 1 perk!"
-- When a perk starts and how long it lasts (Lawson, 22 Dec 2026: "says when the perk starts,
-- but not how long it lasts"). A perk is kept for as long as the business is run.
LevelUpPlan.CHOOSE_NOTE = "Starts next day, stays with your pizzeria"
LevelUpPlan.UNLOCKED = "UNLOCKED!"
LevelUpPlan.SAVE_FAILED = "Couldn't save your choice. Try again."

function LevelUpPlan.titleWords(level: number): (string, string)
	return "LEVEL", string.format("%d!", level)
end

-- The banner's second, quiet line: the pizzas the level opens, when their names say more than
-- the topping's own (level 2 opens "Pepperoni" with pepperoni: nothing to add). `short` is the
-- phone's form.
function LevelUpPlan.pizzaNote(topping: string, pizzas: { string }, short: boolean): string?
	local more = false
	for _, name in pizzas do
		if string.lower(name) ~= string.lower(topping) then
			more = true
		end
	end
	if not more or #pizzas == 0 then
		return nil
	end
	if short then
		return string.format("+%d pizza%s", #pizzas, if #pizzas == 1 then "" else "s")
	end
	return (if #pizzas == 1 then "New pizza: " else "New pizzas: ") .. table.concat(pizzas, ", ")
end

------------------------------------------------------------------------------------------
-- The staging (Lawson's approved sequence: the audit of 2026-12-21 and its moving sketch,
-- restaurantaria/audit-2026-12-21/preview-page/preview.js, whose timing table this is).
-- Seconds on the card's clock, px and sizes of the approved picture (scaled by the layout's s),
-- degrees. Springs, staggers and touch numbers are the house's (MotionPlan.SPRING, FEEL); this
-- table says when the beats happen. Every value is a starting value, tuned by eye in Studio.

export type Timeline = { [string]: number }

-- Three acts, one hero each: the number, the gift, the choice. Before them the shift summary's
-- own beat (the bar fills, holds and throws a spark), which starts the clock at 0.
local BEATS: Timeline = {
	fill0 = 0.30, -- the XP bar fills
	fillD = 0.90,
	full = 1.20, -- full: it holds, pulses and trembles
	spark = 1.54, -- a spark jumps from the bar to the middle
	sparkD = 0.18,
	burst = 1.72, -- flash, the summary drops away, the room warms
	letters = 1.80, -- L E V E L, one by one
	old = 2.04, -- the old number
	wobble = 2.16, -- it wobbles, the view creeps in
	shadow = 2.28, -- a shadow grows under it
	fall = 2.54, -- the new number falls
	fallD = 0.15,
	hit = 2.69, -- it lands: a short freeze, the view punches in
	marks = 2.86,
	hat = 2.92,
	hatD = 0.16,
	hatL = 3.08,
	rise = 3.30, -- the title settles onto a panel just big enough for it
	riseD = 0.34,
	banner = 3.54,
	bannerD = 0.20,
	pep = 3.60, -- a big piece of the new topping drops; its rain starts
	pepD = 0.20,
	pepL = 3.80,
	name = 3.90,
	stamp = 4.00, -- UNLOCKED!
	stampD = 0.13,
	stampHit = 4.13,
	open = 4.40, -- the panel grows to make room for the choice
	choose = 4.54,
	deal = 4.52,
	ready = 5.10,
}
-- The beats of the gift, which a level that opens nothing leaves out.
local GIFT = { "banner", "pep", "pepL", "name", "stamp", "stampHit" }

-- Freezes: the card's own clock stands still for this long at a landing (the game runs on).
LevelUpPlan.FREEZE = { hit = 0.055, stamp = 0.03, pick = 0.05 }

-- The beats for a level. Without an unlock the gift's beats never come (math.huge) and the
-- choice follows the title's panel at once.
function LevelUpPlan.timeline(unlock: boolean): Timeline
	local T = table.clone(BEATS)
	if not unlock then
		local sooner = BEATS.open - (BEATS.rise + BEATS.riseD + 0.08)
		for _, beat in GIFT do
			T[beat] = math.huge
		end
		for _, beat in { "open", "choose", "deal", "ready" } do
			T[beat] -= sooner
		end
	end
	return T
end

-- The card's clock with its freezes taken out: at a landing the staging stands still while
-- the clock runs on, then carries on from where it stood.
function LevelUpPlan.warp(T: Timeline, t: number): number
	local w = t
	for _, stop in { { T.hit, LevelUpPlan.FREEZE.hit }, { T.stampHit, LevelUpPlan.FREEZE.stamp } } do
		if w < stop[1] then
			break
		end
		w = if w < stop[1] + stop[2] then stop[1] else w - stop[2]
	end
	return w
end

-- The clock time at which the staging reaches `w` (the freezes put back in).
function LevelUpPlan.unwarp(T: Timeline, w: number): number
	local t = w
	for _, stop in { { T.hit, LevelUpPlan.FREEZE.hit }, { T.stampHit, LevelUpPlan.FREEZE.stamp } } do
		if w > stop[1] then
			t += stop[2]
		end
	end
	return t
end

-- When the cards can be pressed: a rare reward may take up to FEEL.firstTapRare from its burst.
function LevelUpPlan.readyAt(T: Timeline): number
	return LevelUpPlan.unwarp(T, T.ready)
end

LevelUpPlan.STAGE = {
	-- The title: this many times its size on the panel while it is the hero, before and after
	-- the number lands; the letters arrive from 40 px below, turned 12 degrees.
	heroBig = 1.62,
	heroAfter = 1.36,
	heroY = 318, -- the hero's place on the picture's 750 px high screen
	letterRise = 40,
	letterTurn = 12,
	letterHop = 24, -- the wave through the letters as the number lands
	-- The new number: falls from 380 px above, 2.2 times and 24 degrees, to 1.14 and 8; lands
	-- squeezed to 0.86 and rings back to 1, resting at 5 degrees.
	fallFrom = 380,
	fallScale = 2.2,
	fallTurn = 24,
	landScale = 1.14,
	landTurn = 8,
	landSqueeze = 0.14,
	restTurn = 5,
	-- The old number is knocked off: px a second sideways and up, falling, spinning.
	knockX = 900,
	knockY = 300,
	knockFall = 2500,
	knockSpin = 1100,
	knockGone = 0.46,
	-- The view: creeps in while the old number worries, punches in on the landing (the card
	-- and the room), and shakes.
	creep = 0.03,
	punchCard = 0.045,
	punchRoom = 0.055,
	punchBack = 0.42,
	shakeX = 12,
	shakeY = 9,
	shakeDies = 0.3,
	-- The hat drops from 320 px above, turned 50 degrees, and squashes as it lands.
	hatFrom = 320,
	hatTurn = 50,
	hatSquash = 0.18,
	-- The panel unfolds from 300 by 30 under the title.
	panelFromW = 300,
	panelFromH = 30,
	-- The gift: the topping drops from 3.2 times to 2.1, squashes 30% and settles to 1; the
	-- panel dips under it; "UNLOCKED!" stamps down from 2.3 times.
	dropFrom = 3.2,
	dropTo = 2.1,
	dropSquash = 0.3,
	dip = 9,
	stampFrom = 2.3,
	stampTurn = 18,
	-- Its rain behind the panel: pieces of 44 to 84 px for about 1.2 s.
	rain = 30,
	rainMin = 44,
	rainMax = 84,
	rainFall = 900,
	-- The deal: px of travel and each card's tilt as it arrives.
	dealTravel = 100,
	dealTilt = { -10, 7, 11 },
	-- Your turn (Lawson, 22 Dec 2026: "more movement while the choices are on screen"): the
	-- cards never quite rest (a slow float and sway, each out of step), take turns hopping with
	-- a wiggle, their pictures rock, light sweeps them, sparkles come and go round the panel,
	-- and the hat, the title marks, the gold one of the question and the topping take turns.
	floatPx = 3,
	floatEvery = 3.2,
	swayDeg = 0.8,
	swayEvery = 4.1,
	hopEvery = 2.4,
	hop = 12,
	hopWiggle = 2.4,
	sheenEvery = 3.6,
	hatEvery = 4.4,
	marksEvery = 3.1,
	oneEvery = 3.3,
	toppingEvery = 4.7,
	twinkleEvery = 2.3,
	twinkle = 0.7,
}

-- The pick and what follows it, seconds from the press being let go.
LevelUpPlan.PICK = {
	press = 0.12, -- the squeeze (FEEL.pressIn) and its freeze, before the card springs
	-- The chosen card springs from 0.94 to 1.08 from its top edge (f 3.4, z 0.36: its first
	-- peak is chosenPeak) and lifts 6 px; the others drop 30 px, tip 7 degrees and fade to 38%.
	chosenFrom = 0.94,
	chosenRest = 1.08,
	chosenPeak = 1.122,
	chosenLift = 6,
	-- The cards not picked drop, tip and are gone (Lawson, 22 Dec 2026: they "sit there looking
	-- dead"): they fade away as they fall, and the chosen card takes the middle of the row.
	othersDrop = 46,
	othersTip = 9,
	othersFadeAt = 0.12,
	othersFade = 0.3,
	othersTo = 0.9,
	centreAt = 0.42,
	-- The check stamps down inside the corner from checkPeak times its size.
	checkAt = 0.2,
	checkIn = 0.12,
	checkPeak = 1.4,
	checkTurn = 28,
	-- The reward goes home `hold` after the pick at the earliest (and not before the save has
	-- the choice): the perk's picture pulls back and flies to the level pill, the topping to
	-- the Make tab; the level-up leaves as one piece; the summary comes back.
	hold = 1.6,
	pull = 0.12,
	fly = 0.44,
	toppingAt = 0.18,
	leaveAt = 0.16,
	leave = 0.22, -- FEEL.screenLeave
	fadeAt = 0.28,
	fade = 0.10,
	flip = 0.56, -- the level pill shows the new level
	dot = 0.62,
	back = 0.5, -- the summary returns
	gone = 0.95, -- everything of the level-up is over
	-- A refused save: the card shakes its head and everything comes back.
	shake = 0.34,
	shakePx = 7,
	restore = 0.3,
}

-- The chosen card's check: its diameter and how far its centre lies inside the card's upper
-- right corner (the same on both axes), px of the layer.
LevelUpPlan.CHECK_INSET = 0.82
function LevelUpPlan.check(L: Layout): (number, number)
	local d = math.max(26, round(60 * L.s))
	return d, round(d * LevelUpPlan.CHECK_INSET)
end

-- The least room, px, between the check and the words of the line above the cards at any
-- moment of a choice: the card at the top of its spring (it grows from its top edge, so only
-- its lift raises it), the check at its largest. `k` is the card's motion scale. Words are
-- taken to reach half their size under the row's middle; the refused-save line counts too.
LevelUpPlan.CHECK_CLEAR = 6
function LevelUpPlan.checkClear(L: Layout, k: number): number
	local K = LevelUpPlan.PICK
	local d, inset = LevelUpPlan.check(L)
	local words = math.max(L.chooseText, L.chooseNote, 16)
	local wordsBottom = L.choose.y + L.choose.h / 2 + words / 2
	local top = L.cards[1].y - K.chosenLift * k + inset * K.chosenPeak - d / 2 * K.chosenPeak * K.checkPeak
	return top - wordsBottom
end

-- Whether the check at its largest reaches a sparkle of the card's picture (g: a glint of
-- LevelUpPlan.Pictures). The card hides such a sparkle as the check lands.
function LevelUpPlan.checkCovers(L: Layout, i: number, g: { x: number, y: number, size: number }): boolean
	local d, inset = LevelUpPlan.check(L)
	local r = d / 2 * LevelUpPlan.PICK.checkPeak
	local cx, cy = L.cards[i].w - inset, inset
	local gx, gy = L.picture.x + g.x * L.picture.w, L.picture.y + g.y * L.picture.h
	local gr = math.max(8, round(L.picture.w * g.size)) / 2
	return (cx - gx) ^ 2 + (cy - gy) ^ 2 < (r + gr) ^ 2
end

-- Room, px, between the check at its largest and the picture's art, taken as the round shape
-- inside its square. Under 0 they would touch.
function LevelUpPlan.checkFromPicture(L: Layout, i: number): number
	local d, inset = LevelUpPlan.check(L)
	local cx, cy = L.cards[i].w - inset, inset
	local px, py = L.picture.x + L.picture.w / 2, L.picture.y + L.picture.h / 2
	return math.sqrt((cx - px) ^ 2 + (cy - py) ^ 2) - d / 2 * LevelUpPlan.PICK.checkPeak - L.picture.w / 2
end

-- The order the offered perks are shown in at `level`: the same perks, turned round by the
-- level, so the first card is not the same perk every time. Returns positions into the offer.
function LevelUpPlan.order(offers: number, level: number): { number }
	local out = {}
	for i = 1, offers do
		out[i] = (i - 1 + level) % offers + 1
	end
	return out
end

-- The line above the cards once a perk is picked: the question gives way to the answer.
function LevelUpPlan.picked(name: string): string
	return name .. "!"
end

-- When card `i` of the deal starts on the staging's clock.
function LevelUpPlan.dealStart(T: Timeline, i: number): number
	return T.deal + (i - 1) * 0.09
end

-- The tilt card `i` of `n` is dealt with: the picture's three, the outer two for two cards.
function LevelUpPlan.dealTilt(i: number, n: number): number
	local tilts = LevelUpPlan.STAGE.dealTilt
	if n == 2 then
		return tilts[if i == 1 then 1 else 3]
	elseif n == 1 then
		return tilts[2]
	end
	return tilts[i] or 0
end

-- A sparkle's size (share of its own) at `clock` seconds; `k` sets its place in the cycle: it
-- swells and shrinks to nothing, as the approved picture's gold sparkles twinkle.
function LevelUpPlan.twinkle(clock: number, k: number): number
	return math.max(0, math.sin(2 * math.pi * (clock / 1.9 + k * 0.37)))
end

-- A head shake: px to the side at progress p (three swings, dying away), ending on 0.
function LevelUpPlan.shake(p: number): number
	p = math.clamp(p, 0, 1)
	return math.sin(p * math.pi * 6) * (1 - p) * LevelUpPlan.PICK.shakePx
end

-- One piece of the topping rain: where it starts, how it falls and when (deterministic, so a
-- still can be compared). `i` of `n` pieces across a screen `width` px wide; sizes and speeds
-- in px of the approved picture.
export type Drop = { x0: number, y0: number, vx: number, vy: number, spin: number, delay: number, size: number, sway: number }
function LevelUpPlan.rain(n: number, width: number, seed: number): { Drop }
	local state = seed
	local function rnd(): number
		state = (state * 1664525 + 1013904223) % 4294967296
		return state / 4294967296
	end
	local K = LevelUpPlan.STAGE
	local out: { Drop } = {}
	for i = 0, n - 1 do
		local size = K.rainMin + rnd() * (K.rainMax - K.rainMin)
		local x0 = 30 + (i + rnd() * 0.8) * ((width - 60) / n)
		local y0 = -40 - rnd() * 150
		local vy = 640 + rnd() * 460
		local vx = (rnd() - 0.5) * 120
		local spin = (rnd() - 0.5) * 620
		out[i + 1] = { x0 = x0, y0 = y0, vx = vx, vy = vy, spin = spin, delay = (i * 7 % n) / n * 0.62 * 0.68, size = size, sway = (i * 7 % n) / n * 0.62 * 40 }
	end
	return out
end

return LevelUpPlan
