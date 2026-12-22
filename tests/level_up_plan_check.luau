-- The level-up card's plan (LevelUpPlan; Lawson's approved direction, 2026-12-20): on the small
-- phone, two more phones, an iPad and a desktop the panel lies on the screen, its rows follow
-- one another without overlap, every card holds a picture, a name and a benefit pill inside
-- itself, every word keeps the type floors (16 primary, 14 secondary, 18 phone headings) and
-- every card is a touch target of 48 px or more; with two offers, one offer, no unlock and a
-- benefit too long for one line as well. Also: each perk has a picture made of art the game
-- already has, the words on the card, and the motion's order and bounds.
-- The sizes are the summary layer's own units (Main: the screen's height over the card scale);
-- the live card measures its real text widths, a Studio check.

local Shared = game:GetService("ReplicatedStorage").Shared
local Client = game:GetService("StarterPlayer").StarterPlayerScripts.Client
local Assets = require(Shared.Assets)
local Progression = require(Shared.Progression)
local LevelUpPlan = require(Client.LevelUpPlan)
local Sounds = require(Client.Sounds)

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

-- Motion: the arrival's order, its length, and the bounds of the idle life.
do
	local T = LevelUpPlan.T
	check("panel, then hat, word, number", T.panelAt < T.hatAt and T.hatAt <= T.wordAt and T.wordAt < T.numberAt, true)
	check("banner after the number has landed", T.bannerAt >= T.numberAt + T.numberLand, true)
	check("choose line after the stamp", T.chooseAt >= T.bannerAt + T.stampAt, true)
	check("cards after the choose line starts", T.dealAt >= T.chooseAt, true)
	check("cards one after the other", LevelUpPlan.dealStart(1) < LevelUpPlan.dealStart(2) and LevelUpPlan.dealStart(2) < LevelUpPlan.dealStart(3), true)
	atLeast("card taps no faster than ten a second", T.dealEvery, 0.1)
	atMost("arrival of three cards", LevelUpPlan.arrival(3), 2.3)
	atLeast("arrival ends after the last card", LevelUpPlan.arrival(3), LevelUpPlan.dealStart(3) + T.deal)
	atLeast("a press waits out stray taps", T.arm, 0.3)
	atMost("press sink is small", 1 - T.pressScale, 0.065)
	atLeast("the choice shows before the card leaves", T.hold, T.chosenPop + T.checkAt)
	for i = 1, 3 do
		for step = 0, 40 do
			atMost("bob bounded", math.abs(LevelUpPlan.bob(step * 0.17, i)), T.bobPx + 1e-6)
		end
	end
	check("cards float out of step", LevelUpPlan.bob(0.4, 1) ~= LevelUpPlan.bob(0.4, 2), true)
	for step = 0, 60 do
		local size, transparency = LevelUpPlan.twinkle(step * 0.11, 3)
		check("twinkle size bounded", size >= 0.8 and size <= 1.17, true)
		check("twinkle light bounded", transparency >= -1e-6 and transparency <= 0.13, true)
	end
	check("shake starts at rest", LevelUpPlan.shake(0), 0)
	check("shake ends at rest", math.abs(LevelUpPlan.shake(1)) < 1e-9, true)
	for step = 0, 20 do
		atMost("shake bounded", math.abs(LevelUpPlan.shake(step / 20)), T.shakePx)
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
end

-- Sound slots: each has a volume; the taps are softer than a tab press, and no cue is louder
-- than the coin (SOUND-STYLE: never louder for a bigger reward).
for _, slot in { "rank", "unlock", "deal", "perkChosen" } do
	check(slot .. ": slot exists", Sounds.IDS[slot] ~= nil, true)
	check(slot .. ": has a volume", type((Sounds.VOLUME :: any)[slot]), "number")
	atMost(slot .. ": no louder than the coin", (Sounds.VOLUME :: any)[slot], Sounds.VOLUME.clink)
end
check("a dealt card is softer than a tab press", Sounds.VOLUME.deal < Sounds.VOLUME.tab, true)
atMost("the deal's pitch step is small", Sounds.DEAL_STEP, 0.03)

local summary = string.format("level-up plan checks: %d passed, %d failed", passed, #failures)
if #failures > 0 then
	error(summary .. "\n" .. table.concat(failures, "\n"))
end
return summary
