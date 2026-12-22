--!strict
-- The level-up card as numbers (Lawson's approved direction, 2026-12-20,
-- Level-2-approved-direction.png): where everything on it lies for any screen, how large its
-- words are, which supplied picture stands for each perk, the words it shows, and the timing of
-- its arrival, its idle life, a press, a choice and its leaving.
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
		local benefitSize = math.max(round(P.benefitText * s), if compact then 14 else 16)
		local pillInset = math.max(round(P.pillInset * s), 6)
		local pillW = cardW - 2 * pillInset
		local padX = math.max(round(10 * s), 6)
		local lines = 1
		if benefitWidth and benefitWidth(benefitSize) > pillW - 2 * padX then
			lines = 2
		end
		local lineH = benefitSize * 1.37
		local pillH = math.max(round(P.pill * s), math.ceil(lineH * lines + 8))
		local pillBottom = cardH - lip - math.max(round(13 * s), 6)
		local pill: Box = { x = pillInset, y = pillBottom - pillH, w = pillW, h = pillH }
		local nameSize = math.max(round(P.nameText * s), if compact then 18 else 20)
		local nameH = math.ceil(nameSize * 1.22)
		local name: Box = { x = padX, y = pill.y - math.max(round(6 * s), 2) - nameH, w = cardW - 2 * padX, h = nameH }
		local top = math.max(round(16 * s), 6)
		local side = math.min(name.y - math.max(round(2 * s), 1) - top, cardW - 2 * math.max(round(28 * s), 10))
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
LevelUpPlan.CHOOSE_NOTE = "Starts next day"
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
-- Motion: seconds, scales, px and degrees. One table, so the feel is tuned in one place.

LevelUpPlan.T = {
	-- The backdrop deepens, then the panel lands from below with one overshoot while light rays
	-- and a warm edge glow come up behind it and a little confetti leaves its top edge.
	scrimIn = 0.2,
	panelAt = 0.04,
	panelFrom = 0.84,
	panelPeak = 1.045,
	panelEnter = 0.44,
	panelRise = 26,
	panelFade = 0.14,
	confettiAt = 0.16,
	confetti = 34,
	confettiCompact = 22,
	raysIn = 0.7,
	raysLevel = 0.5,
	edgeLevel = 0.55,
	-- The title: the hat drops in tilted and rights itself, the word pops, then the number
	-- slams down from large with a flash, a ring, sparkles and the two title marks flicking out.
	hatAt = 0.24,
	hatFrom = 0.3,
	hatPeak = 1.2,
	hatTilt = -30,
	hatStamp = 0.5,
	hatDrop = 22,
	wordAt = 0.3,
	wordFrom = 0.4,
	wordPeak = 1.14,
	wordPop = 0.34,
	numberAt = 0.5,
	numberFrom = 2.3,
	numberPeak = 0.9,
	numberSlam = 0.32,
	numberLand = 0.14, -- the slam meets the card this long after it starts (the rank cue)
	markFlick = 0.26,
	-- The unlock banner pops open, its topping spins in and "UNLOCKED!" stamps down.
	bannerAt = 0.86,
	bannerFrom = 0.82,
	bannerPeak = 1.035,
	bannerPop = 0.32,
	bannerFade = 0.12,
	iconAt = 0.06, -- after the banner
	iconFrom = 0.2,
	iconPeak = 1.25,
	iconTurn = -200,
	iconSpin = 0.5,
	stampAt = 0.2, -- after the banner
	stampFrom = 1.9,
	stampPeak = 0.92,
	stamp = 0.28,
	stampLand = 0.12,
	-- The choose line rises in; the cards are dealt up from below, one after the other, each
	-- with a small turn that straightens; a card's picture pops as the card lands.
	chooseAt = 1.22,
	chooseIn = 0.24,
	chooseRise = 10,
	dealAt = 1.34,
	dealEvery = 0.11,
	dealRise = 54,
	dealFrom = 0.84,
	dealPeak = 1.05,
	deal = 0.36,
	dealTilt = 6,
	dealFade = 0.12,
	dealLand = 0.16, -- a dealt card meets the panel this long after it starts (its tap sound)
	pictureAt = 0.12, -- after its card
	pictureFrom = 0.5,
	picturePeak = 1.16,
	picturePop = 0.34,
	-- A press on a card counts from this long after the last card is dealt, and after a skip:
	-- taps meant to hurry the summary along must not pick a perk.
	arm = 0.35,
	-- Idle: the cards float a little, out of step; their sparkles twinkle; a glint crosses one
	-- card after another; the number breathes; the rays turn.
	bob = 2.8,
	bobPx = 3,
	twinkle = 1.9,
	glintEvery = 2.6,
	glint = 0.7,
	breathe = 2.2,
	breatheTo = 1.035,
	raysSpin = 7, -- degrees a second
	-- A pointer over a card (desktop) lifts it.
	hoverScale = 1.04,
	hoverLift = 7,
	hover = 0.14,
	-- A press sinks the card into its lip; the release lets it back.
	pressScale = 0.94,
	pressSink = 3,
	pressIn = 0.07,
	pressOut = 0.12,
	-- The choice: the chosen card pops and keeps a little of it, its picture celebrates, a ring
	-- and sparkles leave it, a check lands on its corner; the others step back and dim.
	-- The chosen card grows downward from its top edge (LevelUpPlan.checkClear: it and its
	-- check stay clear of the line above); the others drop, tip away and fade.
	chosenPeak = 1.095,
	chosenRest = 1.08,
	chosenPop = 0.4,
	chosenLift = 6,
	othersTo = 0.93,
	othersDim = 0.62, -- transparency the others' fade ends on
	othersDrop = 30,
	othersTip = 7,
	others = 0.26,
	checkFrom = 0.2,
	checkPeak = 1.2,
	checkTilt = -24,
	check = 0.36,
	checkAt = 0.12,
	ringLife = 0.6,
	-- The save may be quicker than the celebration: the card stays at least this long after the
	-- choice before it leaves, then goes: the others fall away, the panel lifts off and fades.
	hold = 0.85,
	leaveOthers = 0.2,
	leaveDrop = 30,
	leaveAt = 0.1,
	leave = 0.26,
	leaveTo = 0.9,
	leaveRise = 18,
	-- A refused save: the card shakes its head and everything comes back.
	shake = 0.34,
	shakePx = 7,
	restore = 0.2,
	-- Reduced motion: short fades only.
	reducedFade = 0.12,
}

-- The chosen card's check: its diameter and how far its centre lies inside the card's upper
-- right corner (the same on both axes), px of the layer.
LevelUpPlan.CHECK_INSET = 0.72
function LevelUpPlan.check(L: Layout): (number, number)
	local d = math.max(26, round(60 * L.s))
	return d, round(d * LevelUpPlan.CHECK_INSET)
end

-- The least room, px, between the check and the words of the line above the cards at any
-- moment of a choice: the card at the top of its pop (it grows from its top edge, so only its
-- lift raises it), the check at the top of its own. `k` is the card's motion scale. Words are
-- taken to reach half their size under the row's middle; the refused-save line counts too.
LevelUpPlan.CHECK_CLEAR = 6
function LevelUpPlan.checkClear(L: Layout, k: number): number
	local T = LevelUpPlan.T
	local d, inset = LevelUpPlan.check(L)
	local words = math.max(L.chooseText, L.chooseNote, 16)
	local wordsBottom = L.choose.y + L.choose.h / 2 + words / 2
	local top = L.cards[1].y - T.chosenLift * k + inset * T.chosenPeak - d / 2 * T.chosenPeak * T.checkPeak
	return top - wordsBottom
end

-- Whether the check at the top of its pop reaches a sparkle of the card's picture (g: a glint
-- of LevelUpPlan.Pictures). The card fades such a sparkle as the check lands.
function LevelUpPlan.checkCovers(L: Layout, i: number, g: { x: number, y: number, size: number }): boolean
	local T = LevelUpPlan.T
	local d, inset = LevelUpPlan.check(L)
	local r = d / 2 * T.checkPeak
	local cx, cy = L.cards[i].w - inset, inset
	local gx, gy = L.picture.x + g.x * L.picture.w, L.picture.y + g.y * L.picture.h
	local gr = math.max(8, round(L.picture.w * g.size)) / 2
	return (cx - gx) ^ 2 + (cy - gy) ^ 2 < (r + gr) ^ 2
end

-- Room, px, between the check at the top of its pop and the picture's art, taken as the
-- round shape inside its square. Under 0 they would touch.
function LevelUpPlan.checkFromPicture(L: Layout, i: number): number
	local T = LevelUpPlan.T
	local d, inset = LevelUpPlan.check(L)
	local cx, cy = L.cards[i].w - inset, inset
	local px, py = L.picture.x + L.picture.w / 2, L.picture.y + L.picture.h / 2
	return math.sqrt((cx - px) ^ 2 + (cy - py) ^ 2) - d / 2 * T.checkPeak - L.picture.w / 2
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

-- When card `i` of the deal starts.
function LevelUpPlan.dealStart(i: number): number
	local T = LevelUpPlan.T
	return T.dealAt + (i - 1) * T.dealEvery
end

-- When the whole arrival has played for `offers` cards.
function LevelUpPlan.arrival(offers: number): number
	local T = LevelUpPlan.T
	return LevelUpPlan.dealStart(math.max(offers, 1)) + math.max(T.deal, T.pictureAt + T.picturePop)
end

-- A float: px above or below rest at `clock` seconds for card `i` (the cards are out of step).
function LevelUpPlan.bob(clock: number, i: number): number
	local T = LevelUpPlan.T
	return math.sin((clock / T.bob + i * 0.31) * 2 * math.pi) * T.bobPx
end

-- A sparkle's size (share of its own) and transparency at `clock` seconds; `k` sets its place
-- in the cycle. It rests a little smaller and softer, flares once a cycle and falls back.
function LevelUpPlan.twinkle(clock: number, k: number): (number, number)
	local q = (clock / LevelUpPlan.T.twinkle + k * 0.37) % 1
	local flare = math.max(0, 1 - math.abs(q - 0.5) / 0.22)
	flare = flare * flare * (3 - 2 * flare)
	return 0.84 + 0.32 * flare, 0.12 - 0.12 * flare
end

-- A head shake: px to the side at progress p (three swings, dying away), ending on 0.
function LevelUpPlan.shake(p: number): number
	p = math.clamp(p, 0, 1)
	return math.sin(p * math.pi * 6) * (1 - p) * LevelUpPlan.T.shakePx
end

return LevelUpPlan
