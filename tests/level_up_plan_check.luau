-- The level-up card's plan (LevelUpPlan; Lawson's approved direction, 2026-12-20): on the small
-- phone, two more phones, an iPad and a desktop the panel lies on the screen, its rows follow
-- one another without overlap, every card holds a picture, a name and a benefit pill inside
-- itself, every word keeps the type floors (16 primary, 14 secondary, 18 phone headings) and
-- every card is a touch target of 48 px or more; with two offers, one offer, no unlock and a
-- benefit too long for one line as well. Also: each perk has a picture made of art the game
-- already has, the words on the card, and the staging's order, freezes and bounds.
-- The sizes are the summary layer's own units (Main: the screen's height over the card scale);
-- the live card measures its real text widths, a Studio check.

local Shared = game:GetService("ReplicatedStorage").Shared
local Client = game:GetService("StarterPlayer").StarterPlayerScripts.Client
local Assets = require(Shared.Assets)
local Progression = require(Shared.Progression)
local LevelUpPlan = require(Client.LevelUpPlan)
local MotionPlan = require(Client.MotionPlan)
local SoundPlan = require(Client.SoundPlan)

local failures = {}
local passed = 0
local function check(name: string, got: any, want: any)
	if got == want then
		passed += 1
	else
		table.insert(failures, string.format("%s: got %s, want %s", name, tostring(got), tostring(want)))
	end
end
local function atLeast(name: string, got: number, want: number)
	check(string.format("%s (%s >= %s)", name, tostring(got), tostring(want)), got >= want, true)
end
local function atMost(name: string, got: number, want: number)
	check(string.format("%s (%s <= %s)", name, tostring(got), tostring(want)), got <= want, true)
end

local SCREENS = {
	{ name = "small phone 667x317", w = 667, h = 317, compact = true },
	{ name = "short phone 800x302", w = 800, h = 302, compact = true },
	{ name = "notched phone 780x344", w = 780, h = 344, compact = true },
	{ name = "narrow phone 568x262", w = 568, h = 262, compact = true },
	{ name = "ipad 1024x710", w = 1024, h = 710, compact = false },
	{ name = "desktop 1324x705", w = 1324, h = 705, compact = false },
	{ name = "laptop 1366x710", w = 1366, h = 710, compact = false },
	{ name = "small window 900x560", w = 900, h = 560, compact = false },
}

local longest = "+10 seconds of patience"
for _, screen in SCREENS do
	for offers = 1, 3 do
		for _, unlock in { true, false } do
			for _, long in { false, true } do
				local name = string.format("%s, %d offers%s%s", screen.name, offers, if unlock then "" else ", no unlock", if long then ", long benefit" else "")
				local L = LevelUpPlan.layout({ X = screen.w, Y = screen.h } :: any, screen.compact, offers, unlock, function(size: number): number
					return if long then 100000 else LevelUpPlan.textWidth(longest, size) * 0.5
				end)
				local P = L.panel
				-- The panel on the screen.
				atLeast(name .. ": panel left", P.x, 4)
				atLeast(name .. ": panel top", P.y, 4)
				atMost(name .. ": panel right", P.x + P.w, screen.w - 4)
				atMost(name .. ": panel bottom", P.y + P.h, screen.h - 4)
				-- Rows in order, none over the next.
				local y = L.title.y + L.title.h
				if unlock then
					check(name .. ": has a banner", L.banner ~= nil, true)
					local B = L.banner :: LevelUpPlan.Box
					atLeast(name .. ": banner under the title", B.y, y)
					atLeast(name .. ": banner height", B.h, 40)
					atLeast(name .. ": banner inside left", B.x, L.frame)
					atMost(name .. ": banner inside right", B.x + B.w, P.w - L.frame)
					atMost(name .. ": banner words fit its height", L.bannerText * 1.2, B.h)
					y = B.y + B.h
				else
					check(name .. ": no banner", L.banner, nil)
				end
				atLeast(name .. ": choose line under the banner", L.choose.y, y)
				atLeast(name .. ": choose line holds its words", L.choose.h, L.chooseText)
				check(name .. ": cards", #L.cards, offers)
				for i, c in L.cards do
					local cn = string.format("%s: card %d", name, i)
					atLeast(cn .. " under the choose line", c.y, L.choose.y + L.choose.h)
					atMost(cn .. " above the frame", c.y + c.h, P.h - L.frame)
					atLeast(cn .. " inside left", c.x, L.frame)
					atMost(cn .. " inside right", c.x + c.w, P.w - L.frame)
					atLeast(cn .. " touch width", c.w, 48)
					atLeast(cn .. " touch height", c.h, 48)
					if i > 1 then
						atLeast(cn .. " clear of the one before", c.x, L.cards[i - 1].x + L.cards[i - 1].w + 6)
					end
				end
				-- Inside a card: picture, name, pill, lip, top to bottom.
				local c = L.cards[1]
				atLeast(name .. ": picture inside the top", L.picture.y, 4)
				atLeast(name .. ": picture inside the left", L.picture.x, 4)
				atMost(name .. ": picture inside the right", L.picture.x + L.picture.w, c.w - 4)
				atLeast(name .. ": picture size", L.picture.w, LevelUpPlan.PICTURE_FLOOR)
				-- The chosen card's check: clear of the line above through the whole pop, inside
				-- the card, and clear of the picture's art on every card.
				local k = math.max(L.s, 0.5)
				atLeast(name .. ": check clear of the line above", LevelUpPlan.checkClear(L, k), LevelUpPlan.CHECK_CLEAR)
				local d, inset = LevelUpPlan.check(L)
				atLeast(name .. ": check inside the card", inset - d / 2, 2)
				for i = 1, offers do
					atLeast(string.format("%s: check clear of picture %d", name, i), LevelUpPlan.checkFromPicture(L, i), 0)
				end
				atMost(name .. ": picture above the name", L.picture.y + L.picture.h, L.name.y)
				atMost(name .. ": name above the pill", L.name.y + L.name.h, L.pill.y)
				atMost(name .. ": pill above the lip", L.pill.y + L.pill.h, c.h - L.lip)
				atLeast(name .. ": pill inside left", L.pill.x, 4)
				atMost(name .. ": pill inside right", L.pill.x + L.pill.w, c.w - 4)
				check(name .. ": benefit lines", L.benefitLines, if long then 2 else 1)
				atLeast(name .. ": pill holds its lines", L.pill.h, L.benefitSize * 1.37 * L.benefitLines)
				atLeast(name .. ": name box holds the name", L.name.h, L.nameSize)
				-- Type floors.
				atLeast(name .. ": benefit text", L.benefitSize, if screen.compact then 14 else 16)
				atLeast(name .. ": name text", L.nameSize, if screen.compact then 18 else 20)
				atLeast(name .. ": choose text", L.chooseText, 18)
				atLeast(name .. ": choose note", L.chooseNote, 14)
				atLeast(name .. ": banner text", L.bannerText, 18)
				atLeast(name .. ": banner note", L.bannerNote, 14)
				atLeast(name .. ": title text", L.titleSize, 30)
				atMost(name .. ": title stays on the panel's top band", L.titleSize, L.title.h)
			end
		end
	end
end

-- The approved picture itself: its 1206 x 612 panel on a 1334 x 750 screen comes back at its
-- own measures (within a few px).
-- The order perks are shown in: every perk once, and not the same first card at every level.
do
	for offers = 1, 3 do
		local firsts = {}
		for level = 2, 7 do
			local order = LevelUpPlan.order(offers, level)
			local seen = {}
			for _, at in order do
				seen[at] = true
			end
			local all = #order == offers
			for i = 1, offers do
				all = all and seen[i] == true
			end
			check(string.format("order: %d offers at level %d shows each once", offers, level), all, true)
			firsts[order[1]] = true
		end
		local n = 0
		for _ in firsts do
			n += 1
		end
		check(string.format("order: %d offers, every perk comes first at some level", offers), n, offers)
	end
	check("picked line", LevelUpPlan.picked("More patience"), "More patience!")
end

do
	local L = LevelUpPlan.layout({ X = 1334, Y = 750 } :: any, false, 3, true, nil)
	check("picture: scale is about 1", math.abs(L.s - 1) < 0.04, true)
	-- The panel is 84 % of the screen high, a little over the picture's 82 %: its cards come out
	-- about 375 wide for the picture's 360.
	check("picture: card width about 360", math.abs(L.cards[1].w - 360) <= 18, true)
	check("picture: card height about 272", math.abs(L.cards[1].h - 272) <= 12, true)
	check("picture: banner about 94 high", math.abs((L.banner :: LevelUpPlan.Box).h - 94) <= 6, true)
end

-- A phone gives the cards more room than the picture's own proportions would.
do
	local L = LevelUpPlan.layout({ X = 667, Y = 317 } :: any, true, 3, true, nil)
	atLeast("small phone: card height", L.cards[1].h, 140)
	atLeast("small phone: picture", L.picture.w, 64)
end

-- Every perk has a picture, made of art the game already holds.
for _, perk in Progression.Perks do
	local picture = LevelUpPlan.Pictures[perk.id]
	check(perk.id .. ": has a picture", picture ~= nil, true)
	if picture then
		atLeast(perk.id .. ": pieces", #picture.pieces, 1)
		for _, piece in picture.pieces do
			check(perk.id .. ": " .. piece.art .. " is uploaded", Assets.get(piece.art) ~= nil, true)
			check(perk.id .. ": piece inside its square", piece.x - piece.size / 2 >= -0.01 and piece.x + piece.size / 2 <= 1.01 and piece.y - piece.size / 2 >= -0.01 and piece.y + piece.size / 2 <= 1.03, true)
		end
		atLeast(perk.id .. ": sparkles", #picture.glints, 1)
	end
end
check("sparkle art is uploaded", Assets.get("ar66_fx_glint") ~= nil, true)
check("hat is uploaded", Assets.get("lvl_hat") ~= nil, true)
check("title marks are uploaded", Assets.get("lvl_burst") ~= nil, true)
-- The card's own pieces (Lawson's, 21 Dec) are uploaded and have their slice sizes; each
-- slice leaves both of its corners whole.
for name, meta in { lvl_panel = "levelPanel", lvl_card = "levelCard", lvl_banner = "levelBanner", lvl_pill = "levelPill" } do
	local m = (Assets.Meta :: any)[meta]
	check(name .. ": slice inside the image", m.slice.Min.X > 0 and m.slice.Max.X < m.width and m.slice.Min.Y > 0 and m.slice.Max.Y < m.height and m.slice.Min.X < m.slice.Max.X and m.slice.Min.Y < m.slice.Max.Y, true)
	check(name .. ": slice clears the corner", m.slice.Min.X >= m.corner * m.scale and m.width - m.slice.Max.X >= m.corner * m.scale, true)
	check(name .. ": has slice sizes", m ~= nil and m.slice ~= nil and m.scale > 0, true)
	check(name .. ": is uploaded", Assets.get(name) ~= nil, true)
end

-- Words.
do
	local lead, rest = LevelUpPlan.benefitParts("+1 coin per pizza")
	check("benefit lead", lead, "+1")
	check("benefit rest", rest, " coin per pizza")
	lead, rest = LevelUpPlan.benefitParts("+10 seconds of patience")
	check("benefit lead, two digits", lead, "+10")
	check("benefit rest, two digits", rest, " seconds of patience")
	lead, rest = LevelUpPlan.benefitParts("Bake two pizzas at once")
	check("no amount: no lead", lead, "")
	check("no amount: whole line", rest, "Bake two pizzas at once")
	for _, perk in Progression.Perks do
		local l, r = LevelUpPlan.benefitParts(Progression.benefit(perk.effect))
		check(perk.id .. ": benefit is the game's own line", l .. r, Progression.benefit(perk.effect))
		check(perk.id .. ": benefit leads with its amount", l ~= "", true)
	end
	local word, number = LevelUpPlan.titleWords(2)
	check("title word", word, "LEVEL")
	check("title number", number, "2!")
	check("level 2: nothing to add to Pepperoni", LevelUpPlan.pizzaNote("Pepperoni", { "Pepperoni" }, false), nil)
	check("level 3, wide", LevelUpPlan.pizzaNote("Basil", { "Margherita", "Pepperoni Basil" }, false), "New pizzas: Margherita, Pepperoni Basil")
	check("level 3, phone", LevelUpPlan.pizzaNote("Basil", { "Margherita", "Pepperoni Basil" }, true), "+2 pizzas")
	check("level 4, wide", LevelUpPlan.pizzaNote("Mushroom", { "Mushroom Pepperoni" }, false), "New pizza: Mushroom Pepperoni")
	check("level 4, phone", LevelUpPlan.pizzaNote("Mushroom", { "Mushroom Pepperoni" }, true), "+1 pizza")
	check("no pizzas", LevelUpPlan.pizzaNote("Olive", {}, false), nil)
end

-- Motion (Lawson's approved sequence of 2026-12-21): the beats come in their order, three acts
-- with one hero each; the freezes are the house's; the clock with its freezes taken out never
-- runs backwards and comes back to itself; the first tap is in time; what moves stays bounded.
do
	local FEEL, SPRING = MotionPlan.FEEL, MotionPlan.SPRING
	local T = LevelUpPlan.timeline(true)
	local order = { "burst", "letters", "old", "wobble", "shadow", "fall", "hit", "marks", "hat", "hatL", "rise", "banner", "pep", "pepL", "name", "stamp", "stampHit", "open", "deal", "ready" }
	for i = 2, #order do
		atLeast(order[i] .. " not before " .. order[i - 1], T[order[i]], T[order[i - 1]])
	end
	local function near(name: string, got: number, want: number)
		check(string.format("%s (%s ~ %s)", name, tostring(got), tostring(want)), math.abs(got - want) < 1e-6, true)
	end
	near("the number lands as its fall ends", T.fall + T.fallD, T.hit)
	near("the hat lands as its drop ends", T.hat + T.hatD, T.hatL)
	near("the topping lands as its drop ends", T.pep + T.pepD, T.pepL)
	near("the stamp lands as it comes down", T.stamp + T.stampD, T.stampHit)
	atLeast("the last letter is up before the old number", T.old, T.letters + 4 * FEEL.letterGap)
	atLeast("the hat has landed before the title settles", T.rise, T.hatL)
	atLeast("the gift waits for the title to settle", T.banner, T.rise + 0.2)
	atLeast("the choice waits for the stamp", T.open, T.stampHit + 0.2)
	atLeast("the question comes as the panel grows", T.choose, T.open)
	atMost("first tap of a rare reward, with an unlock", LevelUpPlan.readyAt(T) - T.burst, FEEL.firstTapRare)
	local N = LevelUpPlan.timeline(false)
	check("no unlock: the gift never comes", N.banner == math.huge and N.pepL == math.huge and N.stampHit == math.huge, true)
	near("no unlock: the title's beats are the same", N.hit, T.hit)
	atLeast("no unlock: the choice waits for the title's panel", N.open, N.rise + N.riseD)
	atMost("no unlock: the choice comes sooner", N.ready, T.ready - 0.5)
	atMost("no unlock: first tap of a rare reward", LevelUpPlan.readyAt(N) - N.burst, FEEL.firstTapRare)
	near("no unlock: the deal keeps its place after the panel grows", N.deal - N.open, T.deal - T.open)
	for _, freeze in LevelUpPlan.FREEZE do
		atLeast("a freeze is felt", freeze, FEEL.freezeMin)
		atMost("a freeze is short", freeze, FEEL.freezeMax)
	end
	for name, timeline in { unlock = T, plain = N } do
		near(name .. ": the clock is itself before the landing", LevelUpPlan.warp(timeline, timeline.hit - 0.01), timeline.hit - 0.01)
		near(name .. ": the staging stands still at the landing", LevelUpPlan.warp(timeline, timeline.hit + LevelUpPlan.FREEZE.hit / 2), timeline.hit)
		near(name .. ": and carries on from there", LevelUpPlan.warp(timeline, timeline.hit + LevelUpPlan.FREEZE.hit + 0.1), timeline.hit + 0.1)
		local before = -1
		for step = 0, 400 do
			local w = LevelUpPlan.warp(timeline, step * 0.02)
			atLeast(name .. ": the staging never runs backwards", w, before)
			atMost(name .. ": the staging never runs ahead of the clock", w, step * 0.02 + 1e-9)
			before = w
		end
		for beat, at in timeline do
			if at < math.huge then
				near(name .. ": " .. beat .. " comes back from the clock", LevelUpPlan.warp(timeline, LevelUpPlan.unwarp(timeline, at)), at)
			end
		end
		atLeast(name .. ": ready on the clock is not before ready on the staging", LevelUpPlan.readyAt(timeline), timeline.ready)
	end
	-- The deal.
	check("cards one after the other", LevelUpPlan.dealStart(T, 1) < LevelUpPlan.dealStart(T, 2) and LevelUpPlan.dealStart(T, 2) < LevelUpPlan.dealStart(T, 3), true)
	near("cards at the house's gap", LevelUpPlan.dealStart(T, 2) - LevelUpPlan.dealStart(T, 1), FEEL.cardGap)
	atMost("the last card has settled when the cards are ready", LevelUpPlan.dealStart(T, 3) + 0.3, T.ready)
	check("three cards: the picture's tilts", LevelUpPlan.dealTilt(1, 3) < 0 and LevelUpPlan.dealTilt(2, 3) > 0 and LevelUpPlan.dealTilt(3, 3) > 0, true)
	check("two cards tilt apart", LevelUpPlan.dealTilt(1, 2) * LevelUpPlan.dealTilt(2, 2) < 0, true)
	for i = 1, 3 do
		atMost("a dealt card's tilt is a lean, not a spin", math.abs(LevelUpPlan.dealTilt(i, 3)), 12)
	end
	-- The pick.
	local K = LevelUpPlan.PICK
	atMost("the squeeze is small", 1 - K.chosenFrom, 0.065)
	near("the squeeze is the house's card press", K.chosenFrom, FEEL.cardPress)
	local peak = 0
	for step = 0, 200 do
		peak = math.max(peak, K.chosenFrom + (K.chosenRest - K.chosenFrom) * MotionPlan.spring(step * 0.005, 3.4, 0.36))
	end
	check(string.format("the chosen card's peak is the one the check's room is measured at (%.4f)", peak), math.abs(peak - K.chosenPeak) < 0.004, true)
	atLeast("the press holds a freeze", K.press, FEEL.pressIn + FEEL.freezeMin)
	atLeast("the check has landed and been seen before the reward goes home", K.hold, K.press + K.checkAt + K.checkIn + 0.4)
	near("the level-up leaves in the house's time", K.leave, FEEL.screenLeave)
	atLeast("the perk has reached the pill when the pill turns", K.flip, K.pull + K.fly)
	atLeast("the topping has reached the tab when the tab pops", K.dot, K.toppingAt + K.fly)
	atLeast("the level-up has faded before the summary is back", K.back, K.fadeAt + K.fade)
	atLeast("the summary has settled when the level-up is over", K.gone, K.back + MotionPlan.springRest(SPRING.settle) * 0.9)
	atMost("an effect in front of the words is short", 0.6, FEEL.frontEffectMax)
	-- What moves stays bounded.
	for step = 0, 60 do
		local size = LevelUpPlan.twinkle(step * 0.11, 3)
		check("a sparkle swells from nothing to its own size", size >= 0 and size <= 1 + 1e-9, true)
	end
	check("shake starts at rest", LevelUpPlan.shake(0), 0)
	check("shake ends at rest", math.abs(LevelUpPlan.shake(1)) < 1e-9, true)
	for step = 0, 20 do
		atMost("shake bounded", math.abs(LevelUpPlan.shake(step / 20)), K.shakePx)
	end
	for _, picture in LevelUpPlan.Pictures do
		for _, piece in picture.pieces do
			for step = 0, 20 do
				local sway, hop = LevelUpPlan.life(piece, step * 0.23, 100)
				atMost("sway bounded", math.abs(sway), math.abs(piece.rock) + 1e-6)
				check("hop only upward", hop <= 1e-9 and hop >= -piece.hop - 1e-6, true)
			end
		end
	end
	-- The topping rain: the same every time, on the screen, in its sizes, over in time.
	local S = LevelUpPlan.STAGE
	local drops = LevelUpPlan.rain(S.rain, 1334, 9)
	check("rain: every piece", #drops, S.rain)
	local again = LevelUpPlan.rain(S.rain, 1334, 9)
	for i, drop in drops do
		check("rain: the same each time", drop.x0 == again[i].x0 and drop.vy == again[i].vy and drop.delay == again[i].delay, true)
		check("rain: starts on the screen's width", drop.x0 >= 0 and drop.x0 <= 1334, true)
		check("rain: starts above the screen", drop.y0 < 0, true)
		check("rain: falls", drop.vy > 0, true)
		check("rain: in its sizes", drop.size >= S.rainMin and drop.size <= S.rainMax, true)
		check("rain: starts within half a second", drop.delay >= 0 and drop.delay <= 0.5, true)
		-- Off the 750 px screen within 1.2 s of the topping landing.
		local a = 1.2 - drop.delay
		atLeast("rain: gone in time", drop.y0 + drop.vy * a + S.rainFall * a * a, 750)
	end
	-- The amount of a benefit: one and a half times its words, on every screen.
	for _, screen in SCREENS do
		local L = LevelUpPlan.layout(Vector2.new(screen.w, screen.h), screen.compact, 3, true)
		near(screen.name .. ": the amount is one and a half times its words", L.amountSize, math.floor(L.benefitSize * 1.5 + 0.5))
		atLeast(screen.name .. ": the small panel holds the title and the strip", L.small, (L.banner :: LevelUpPlan.Box).y + (L.banner :: LevelUpPlan.Box).h + L.frame)
		atMost(screen.name .. ": the small panel is smaller than the full one", L.small, L.panel.h - 40 * L.s)
		local plain = LevelUpPlan.layout(Vector2.new(screen.w, screen.h), screen.compact, 3, false)
		atLeast(screen.name .. ": without an unlock the small panel holds the title", plain.small, plain.title.h + plain.frame)
	end
end

-- Sound: every beat is a voice at a pitch. Each voice has a recording and a level, and none is
-- louder than the coin (SOUND-STYLE: never louder for a bigger reward). Since the sound
-- overhaul (24 Dec) the voices are presets of SoundPlan and each is a "voice.<name>" cue.
for _, voice in { "note", "bell", "thump", "whoosh", "tick" } do
	local preset = SoundPlan.VOICE[voice]
	check(voice .. ": voice exists", preset ~= nil and SoundPlan.SOURCES[preset.src] ~= nil, true)
	check(voice .. ": has a level", type(preset.gain), "number")
	atMost(voice .. ": no louder than the coin", preset.gain, SoundPlan.VOICE.clink.gain)
	check(voice .. ": ends by itself", type(preset.over), "number")
	check(voice .. ": a cue plays it", SoundPlan.CUES["voice." .. voice] ~= nil, true)
end
atMost("a tick is softer than a tab press", SoundPlan.VOICE.tick.gain, SoundPlan.VOICE.tab.gain)
local climb = (SoundPlan.CUES["summary.xp.tick"].climb :: any).scale
check("the XP count climbs notes of the scale", climb[1] == 1 and climb[#climb] == 2, true)
for i = 2, #climb do
	check("the XP count only climbs", climb[i] > climb[i - 1], true)
end

local summary = string.format("level-up plan checks: %d passed, %d failed", passed, #failures)
if #failures > 0 then
	error(summary .. "\n" .. table.concat(failures, "\n"))
end
return summary
