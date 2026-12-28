-- Checks for the coin shop's card states and wording (ShopLines; Astra Reply 24): owned comes
-- first, then a requirement, then the wallet; "Need N more" is price minus wallet; the benefit
-- line is written from the same configured effect the server applies. Text and state only: no
-- layout. Run offline with tests/offline/run.py, or from the Studio command bar after a sync.

local Shared = game:GetService("ReplicatedStorage").Shared
local Progression = require(Shared.Progression)
local ShopLines = require(game:GetService("StarterPlayer").StarterPlayerScripts.Client.ShopLines)

local failures = {}
local passed = 0
local function check(name: string, got: any, want: any)
	if got == want then
		passed += 1
	else
		table.insert(failures, string.format("%s: got %s, want %s", name, tostring(got), tostring(want)))
	end
end

local jar, bench, awning = Progression.UpgradeById.tipJar, Progression.UpgradeById.bench, Progression.UpgradeById.awning
local secondOven, portionCups = Progression.UpgradeById.secondOven, Progression.UpgradeById.portionCups
local counter = Progression.UpgradeById.counter
local order = {}
for i, u in Progression.Upgrades do
	order[i] = u.id
	check("order: by price, " .. u.id, i == 1 or u.price >= Progression.Upgrades[i - 1].price, true)
end
check("order", table.concat(order, " "), "tipJar bench secondOven awning portionCups counter")
check("pages of three", ShopLines.pages(), 2)
check("a full page fills the row", ShopLines.place(1) .. " " .. ShopLines.place(2) .. " " .. ShopLines.place(3), "1 2 3")
check("the second page is full too", ShopLines.place(4) .. " " .. ShopLines.place(5) .. " " .. ShopLines.place(6), "1 2 3")
check("names", jar.name .. "|" .. bench.name .. "|" .. awning.name, "Tip jar|Waiting bench|Striped awning")
check("benefit: jar", Progression.benefit(jar.effect), "Customers can leave tips")
check("benefit: bench", Progression.benefit(bench.effect), "+10 seconds of patience")
check("benefit: awning", Progression.benefit(awning.effect), "+1 guest per shift")
check("benefit: second oven", Progression.benefit(secondOven.effect), "Bake two pizzas at once")
check("benefit: portion cups", Progression.benefit(portionCups.effect), "Trays show what's left")
check("benefit: counter", Progression.benefit(counter.effect), "+10% customer patience")
check("benefit: a share as a percent", Progression.percent(0.1) .. " " .. Progression.percent(0.15), "10 15")
check("benefit: bigger tips", Progression.benefit(Progression.PerkById.biggerTips.effect), "+1 coin per pizza")
check("benefit: plural", Progression.benefit({ coins = 2 }), "+2 coins per pizza")

-- The offer and the applied effect are the same numbers.
local e = Progression.effects({ upgrades = { "tipJar", "bench", "awning" }, perks = {} })
check("applied: the jar's tips", e.tipChance .. "/" .. e.tipMost, jar.effect.tipChance .. "/" .. jar.effect.tipMost)
check("applied: the jar pays no certain coin", e.perkCoins, 0)
check("applied: bench seconds", e.patience, bench.effect.patience)
check("applied: awning guests", e.guests, awning.effect.guests)
check("applied: no share of patience without the counter", e.patienceTimes, 1)
local c = Progression.effects({ upgrades = { "counter" }, perks = {} })
check("applied: the counter is a tenth more patience", c.patienceTimes, 1 + counter.effect.patienceShare)
check("applied: and nothing else", string.format("%d %d %d %d", c.perkCoins + c.tipChance, c.patience, c.guests, c.ovens), "0 0 0 0")
check("applied: no oven repaired", e.ovens, 0)
check("applied: second oven", Progression.effects({ upgrades = { "secondOven" }, perks = {} }).ovens, 1)

local none: Progression.Business = { upgrades = {}, perks = {} }
-- Exact-price boundary.
local v = ShopLines.cardView(none, jar.price, jar)
check("exact price: buy", v.state, "buy")
check("exact price: can buy", v.canBuy, true)
check("exact price: no status", v.status, nil)
v = ShopLines.cardView(none, jar.price - 1, jar)
check("one short: state", v.state, "short")
check("one short: words", v.status, "Need 1 more")
check("one short: cannot buy", v.canBuy, false)
check("price shown in full", v.price, tostring(jar.price))
-- A shortage after buying another item: 44 coins, jar bought, bench then needs the rest.
local wallet = 44 - jar.price
v = ShopLines.cardView({ upgrades = { "tipJar" }, perks = {} }, wallet, bench)
check("after the jar: bench short", v.status, string.format("Need %d more", bench.price - wallet))
-- Owned wins over everything, even an empty wallet.
v = ShopLines.cardView({ upgrades = { "tipJar" }, perks = {} }, 0, jar)
check("owned: state", v.state, "owned")
check("owned: cannot buy again", v.canBuy, false)
-- A hypothetical requirement: locked before the wallet is looked at, then the wallet decides.
local locked: Progression.Upgrade = { id = "bench", name = "Waiting bench", price = 60, effect = { patience = 10 }, requires = "tipJar", art = "shop_waiting_bench" }
v = ShopLines.cardView(none, 500, locked)
check("locked: state", v.state, "locked")
check("locked: words", v.status, "Get tip jar first")
check("locked: cannot buy", v.canBuy, false)
v = ShopLines.cardView({ upgrades = { "tipJar" }, perks = {} }, 10, locked)
check("requirement met: wallet decides", v.status, "Need 50 more")
check("no requirement between the three live items", jar.requires == nil and bench.requires == nil and awning.requires == nil, true)
-- An item that opens at a later level says so before the wallet is looked at; owned still wins.
v = ShopLines.cardView(none, 500, secondOven, 1)
check("level 1: second oven state", v.state, "level")
check("level 1: second oven words", v.status, "Opens at level 2")
check("level 1: cannot buy", v.canBuy, false)
v = ShopLines.cardView(none, secondOven.price, secondOven, 2)
check("level 2: second oven can be bought", v.canBuy, true)
v = ShopLines.cardView(none, secondOven.price - 5, secondOven, 2)
check("level 2: wallet decides", v.status, "Need 5 more")
v = ShopLines.cardView({ upgrades = { "secondOven" }, perks = {} }, 0, secondOven, 1)
check("owned below its level", v.state, "owned")

v = ShopLines.cardView(none, 500, counter, 3)
check("level 3: counter words", v.status, "Opens at level 4")
v = ShopLines.cardView(none, counter.price - 1, counter, 4)
check("level 4: counter one short", v.status, "Need 1 more")
v = ShopLines.cardView(none, counter.price, counter, 4)
check("level 4: counter can be bought", v.canBuy, true)
v = ShopLines.cardView({ upgrades = { "counter" }, perks = {} }, 500, counter, 4)
check("counter owned: not sold again", v.state .. " " .. tostring(v.canBuy), "owned false")

-- Card pictures (audit v49 AR-64/65): the new art once uploaded, else the stand-in, else none;
-- the jar, bench and awning keep their own pictures.
local function all(_name: string): boolean
	return true
end
local function legacy(name: string): boolean
	return string.sub(name, 1, 2) ~= "ar"
end
local function nothing(_name: string): boolean
	return false
end
check("picture: second oven repair", ShopLines.picture(secondOven, all), "ar64_repair_oven")
check("picture: portion cups", ShopLines.picture(portionCups, all), "ar65_tool_cups")
check("picture: jar keeps its own", ShopLines.picture(jar, all), "shop_tip_jar")
check("picture: bench keeps its own", ShopLines.picture(bench, all), "shop_waiting_bench")
check("picture: awning keeps its own", ShopLines.picture(awning, all), "shop_striped_awning")
check("picture: oven stand-in until uploaded", ShopLines.picture(secondOven, legacy), secondOven.art)
check("picture: cups stand-in until uploaded", ShopLines.picture(portionCups, legacy), portionCups.art)
check("picture: none at all", ShopLines.picture(jar, nothing), nil)

check("picture: counter", ShopLines.picture(counter, all), "rst_hero_counter")
-- The OWNED! stamp lies on the picture, also on one much wider than it is tall.
check("stamp: a square picture", ShopLines.stampAt("shop_tip_jar", 448, 507), 0.74)
check("stamp: no picture", ShopLines.stampAt(nil, 448, 507), 0.74)
local onto = ShopLines.stampAt("rst_hero_counter", 448, 507)
check("stamp: comes up onto the counter", onto > 0.5 and onto * 507 < 507 / 2 + 448 * 0.3 / 2, true)

-- From a snapshot: the save's coins, the owned upgrades.
local coins, b, level = ShopLines.fromSnapshot({ profile = { tips = 31 }, progress = { level = 4, upgrades = { tipJar = true, bench = false, awning = false } } })
check("snapshot: level", level, 4)
check("snapshot: coins", coins, 31)
check("snapshot: owned", table.concat(b.upgrades, ","), "tipJar")
coins, b, level = ShopLines.fromSnapshot({})
check("empty snapshot: level 1", level, 1)
check("empty snapshot: 0 coins", coins, 0)
check("empty snapshot: nothing owned", #b.upgrades, 0)

-- The first purchase (ShopLines.firstBuy): the glove points at the shop and at the tip jar after
-- the first shift only, once it is saved, and only while the jar can be bought.
local function after(shifts: number, coins2: number, owned: boolean, finished: boolean, recorded: boolean): string?
	return ShopLines.firstBuy({ finished = finished, recorded = recorded, profile = { tips = coins2, shiftsCompleted = shifts }, progress = { level = 1, upgrades = { tipJar = owned } } })
end
check("first buy: the tip jar after the first shift", after(1, jar.price, false, true, true), "tipJar")
check("first buy: not before the shift is saved", after(1, jar.price, false, true, false), nil)
check("first buy: not while a shift runs", after(1, jar.price, false, false, true), nil)
check("first buy: not once it is owned", after(1, 0, true, true, true), nil)
check("first buy: not without the coins", after(1, jar.price - 1, false, true, true), nil)
check("first buy: not after later shifts", after(2, 40, false, true, true), nil)
check("first buy: nothing in an empty snapshot", ShopLines.firstBuy({}), nil)

-- The panel and its cards (ShopLines.layout). The well's height is what the picture gets: the
-- sweep of 24 Dec 2026 found it at 25 px on a 360 px high phone.
local function shape(L: any): string
	return string.format("%d %d %d %d %d %d %d %d %d", L.w, L.h, L.top, L.rowTop, L.cardW, L.wellH, L.nameY, L.benefitY, L.statusY)
end
-- As they were before the short phones' fix.
check("phone 667x375 unchanged", shape(ShopLines.layout(667, 317, true)), "579 283 12 70 178 63 73 97 121")
check("notched 874x402 unchanged", shape(ShopLines.layout(750, 324, true)), "662 290 12 70 206 70 80 104 128")
check("iPad unchanged", shape(ShopLines.layout(1024, 710, false)), "904 630 40 148 258 214 238 276 314")
check("HD unchanged", shape(ShopLines.layout(1920, 1003, false)), "1534 923 40 148 468 507 531 569 607")
-- Each screen's area and the least its picture gets (the 960 x 600 tablet's 46 px is as it was).
for _, screen in { { 704, 278, "Android 800x360", 60 }, { 800, 302, "Android 800x360 with no home bar", 60 }, { 724, 297, "notched 812x375", 60 }, { 568, 262, "small 568x320", 48 }, { 667, 317, "phone 667x375", 60 }, { 750, 324, "notched 874x402", 60 }, { 960, 542, "tablet 960x600", 40 }, { 1024, 710, "iPad", 60 }, { 1920, 1003, "HD", 60 } } :: { { any } } do
	local x, y, at, least = screen[1], screen[2], screen[3], screen[4]
	local compact = y < 520
	local L = ShopLines.layout(x, y, compact)
	check(string.format("%s: picture at least %d px (%d)", at, least, L.wellH), L.wellH >= least, true)
	check(at .. ": the panel is inside the area", L.top >= 8 and L.top + L.h <= y - 8, true)
	check(at .. ": the cards are inside the panel", L.pad * 2 + L.cardW * 3 + L.gap * 2 <= L.w and L.rowTop + L.rowH <= L.h - 12, true)
	check(at .. ": the rows are in order and touch nothing", L.wellTop + L.wellH < L.nameY and L.nameY + L.nameH <= L.benefitY and L.benefitY + L.benefitH <= L.statusY and L.statusY + L.statusH <= L.rowH - L.footerUp - L.footerH, true)
	check(at .. ": every row holds its text", L.nameH >= L.textMain + 3 and L.benefitH >= L.textSub + 3 and L.statusH >= L.textStatus + 2, true)
	check(at .. ": text over the floors", L.textMain >= 18 and L.textSub >= 16 and L.textStatus >= 14, true)
	check(at .. ": buttons at least 48 px", L.footerH >= 48 and L.headH >= 48, true)
end

local report = string.format("shop checks: %d passed, %d failed", passed, #failures)
if #failures > 0 then
	error(report .. "\n" .. table.concat(failures, "\n"))
end
return report
