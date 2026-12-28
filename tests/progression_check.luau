-- Checks for the first progression cycle: save format v2 (version number, unknown fields kept,
-- numbers checked, version 1 saves migrate with their coins and XP, a newer save is never
-- written over), the level curve and its free unlocks, the coin shop's purchases and the perk
-- choice (each saved exactly once, also after a lost reply), and what upgrades and perks do to
-- the next shift. Every save goes to an in-memory FakeStore; mock results only.
-- Run offline with tests/offline/run.py, or from the Studio command bar after a sync.

local ServerScriptService = game:GetService("ServerScriptService")
local Server = ServerScriptService.Server
local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local DayCards = require(Shared.DayCards)
local Progression = require(Shared.Progression)
local Recipes = require(Shared.Recipes)
local FakeStore = require(Server.FakeStore)
local SaveService = require(Server.SaveService)
local ShiftService = require(Server.ShiftService)

local failures = {}
local passed = 0
local function check(name: string, got: any, want: any)
	if got == want then
		passed += 1
	else
		table.insert(failures, string.format("%s: got %s, want %s", name, tostring(got), tostring(want)))
	end
end

local KEY = "p_-5151"
local players = {} :: { any }
local store: any
local savedStore = SaveService.store
local savedProduction = SaveService.productionStore
local savedCards = Config.Shift.dayCards

local function newPlayer(raw: any?): any
	store = FakeStore.new()
	store.data[KEY] = raw
	SaveService.store = store
	local player = { UserId = -5151, Name = "ProgressionTest" }
	table.insert(players, player)
	SaveService.load(player :: any)
	return player
end

local function finish(session: any, tips: number, xp: number)
	local shift = session.shift
	shift.nextArrival = shift.customerCount + 1
	shift.tips, shift.xp = tips, xp
	if shift.tutorial then
		shift.tutorialBonus = ShiftService.tutorialBonusFor(tips)
	end
	ShiftService.finishIfDone(session)
	local t = os.clock()
	while session.shift.settlement == "pending" and os.clock() - t < 10 do
		task.wait(0.05)
	end
end

local function act(session: any, action: string, args: any?): (boolean, string?)
	return ShiftService.apply(session, action, args or {})
end

local function run()
	SaveService.retryWait = function() end
	SaveService.productionStore = FakeStore.new()
	-- Plain days: the day cards have their own checks (day_cards_check) and section 11.
	Config.Shift.dayCards = false

	-- 1. Level curve (Lawson 00:48 UTC 2 Dec): L2 at 60, L3 at 160, then every 100.
	for _, case in { { 0, 1 }, { 59, 1 }, { 60, 2 }, { 159, 2 }, { 160, 3 }, { 259, 3 }, { 260, 4 }, { 1000, 11 }, { -5, 1 }, { 0 / 0, 1 } } do
		check("level at " .. tostring(case[1]), Progression.levelAt(case[1]), case[2])
	end
	check("level 2 starts at 60", Progression.levelStart(2), 60)
	check("level 4 starts at 260", Progression.levelStart(4), 260)
	check("span of level 1", Progression.levelSpan(1), 60)
	check("span of level 2", Progression.levelSpan(2), 100)
	check("span of level 5", Progression.levelSpan(5), 100)
	local at, topping = Progression.nextUnlock(1)
	check("next unlock from level 1", tostring(at) .. tostring(topping), "2pepperoni")
	at, topping = Progression.nextUnlock(5)
	check("next unlock from level 5", tostring(at) .. tostring(topping), "6olive")
	check("nothing after the last unlock", Progression.nextUnlock(6), nil)
	check("every recipe opens by level 6", #Progression.recipesThrough(6) + #Recipes.Starting, #Recipes.List)

	-- 2. A version 1 save migrates: coins, XP, shifts and recipes kept; reached levels unlock.
	local p = newPlayer({ tips = 87, xp = 170, shiftsCompleted = 9, recentShiftIds = { "a" }, unlockedRecipes = { "cheese" }, tutorialBonusPaid = true, futureThing = { x = 1 } })
	local profile = SaveService.profiles[p]
	check("v1: loads ok", profile.status, "ok")
	check("v1: coins kept", profile.data.tips, 87)
	check("v1: xp kept", profile.data.xp, 170)
	check("v1: shifts kept", profile.data.shiftsCompleted, 9)
	check("v1: level 3 recipes", table.concat(profile.data.unlockedRecipes, ","), "cheese,pepperoni,pepbasil,margherita")
	check("v1: nothing written on load", store.writes, 0)
	local s = ShiftService.start(p)
	check("v1: basil tray at level 3", table.concat(s.shift.ingredients, ","), "pepperoni,basil")
	-- The new recipes reach the next shift's orders (newest first for the replaced slots).
	local orders = {}
	for i = 1, 3 do
		table.insert(orders, Recipes.menuOrder(s.shift.menu, i).recipe)
	end
	check("v1: first three orders", table.concat(orders, ","), "pepperoni,margherita,pepbasil")
	-- Two perk choices owed (levels 2 and 3), the lowest first.
	local snap = ShiftService.snapshot(p)
	check("v1: snapshot level", snap.progress.level, 3)
	check("v1: perk owed for level 2", snap.progress.perkChoice and snap.progress.perkChoice.level, 2)
	check("v1: three perks offered", snap.progress.perkChoice and #snap.progress.perkChoice.offer, 3)
	check("v1: rank is the level", snap.profile.rank, 3)

	-- The first write turns it into version 2, keeping the unknown field.
	finish(s, 10, 20)
	check("v1 -> v2: saved", s.shift.settlement, "saved")
	local stored = store.data[KEY]
	check("v2: version", stored.version, 2)
	check("v2: coins", stored.tips, 97)
	check("v2: xp", stored.xp, 190)
	check("v2: unknown field kept", type(stored.futureThing) == "table" and stored.futureThing.x, 1)
	check("v2: pizzeria present", type(stored.businesses) == "table" and type(stored.businesses.pizzeria) == "table", true)

	-- 3. Perk choice: only the owed level, only offered perks, exactly once.
	local ok, why = act(s, "choosePerk", { id = "biggerTips", level = 3 })
	check("perk: wrong level refused", ok, false)
	check("perk: wrong level reason", why, "no perk choice for that level")
	ok, why = act(s, "choosePerk", { id = "nope", level = 2 })
	check("perk: unknown refused", why, "unknown perk")
	ok = act(s, "choosePerk", { id = "biggerTips", level = 2 })
	check("perk: level 2 chosen", ok, true)
	check("perk: saved", #store.data[KEY].businesses.pizzeria.perks, 1)
	ok = act(s, "choosePerk", { id = "lunchRush", level = 2 })
	check("perk: a repeat for level 2 changes nothing", ok, true)
	check("perk: still one", #store.data[KEY].businesses.pizzeria.perks, 1)
	check("perk: still bigger tips", store.data[KEY].businesses.pizzeria.perks[1].id, "biggerTips")
	check("perk: level 3 owed next", ShiftService.snapshot(p).progress.perkChoice.level, 3)
	-- A lost reply: the write landed, the retry sees it done and writes nothing more.
	store.loseAckNext = 1
	local writes = store.writes
	ok = act(s, "choosePerk", { id = "morePatience", level = 3 })
	check("perk: lost reply still chosen", ok, true)
	check("perk: lost reply wrote once", store.writes, writes + 1)
	check("perk: two chosen", #store.data[KEY].businesses.pizzeria.perks, 2)
	check("perk: none owed", ShiftService.snapshot(p).progress.perkChoice, nil)

	-- 4. Shop: needs the coins, charges once, owned once.
	ok, why = act(s, "buyUpgrade", { id = "awning" })
	check("buy: awning refused (97 < 120)", why, "not enough coins")
	check("buy: coins untouched", store.data[KEY].tips, 97)
	ok = act(s, "buyUpgrade", { id = "tipJar" })
	check("buy: tip jar", ok, true)
	check("buy: charged 5", store.data[KEY].tips, 92)
	ok = act(s, "buyUpgrade", { id = "tipJar" })
	check("buy: second press changes nothing", ok, true)
	check("buy: charged once", store.data[KEY].tips, 92)
	store.loseAckNext = 1
	ok = act(s, "buyUpgrade", { id = "bench" })
	check("buy: bench through a lost reply", ok, true)
	check("buy: bench charged once", store.data[KEY].tips, 32)
	check("buy: profile follows the save", SaveService.profiles[p].data.tips, 32)
	ok, why = act(s, "buyUpgrade", { id = "rocket" })
	check("buy: unknown refused", why, "unknown upgrade")
	-- A failing store: nothing paid, nothing owned, the next try works.
	store.failNext = 3
	ok = act(s, "buyUpgrade", { id = "awning" })
	check("buy: failed write refused", ok, false)

	-- 5. The next shift: patience +10 bench +10 perk, tips from the jar, +1 coin perk, guests 3.
	ok = act(s, "newShift")
	check("next shift starts", ok, true)
	check("effects: patience", s.shift.patience, Config.Patience.seconds + 20)
	check("effects: coins per pizza", s.shift.effects.perkCoins, 1)
	check("effects: the jar's tips", s.shift.effects.tipChance .. "/" .. s.shift.effects.tipMost, "0.5/0.75")
	check("effects: guests (no awning)", s.shift.customerCount, Config.Shift.customerCount)
	-- Nothing to buy or choose while a shift runs.
	ok, why = act(s, "buyUpgrade", { id = "awning" })
	check("buy: refused mid-shift", why, "shift still running")
	-- 5b. The jar bought before this shift is new to the room until its first coin is tapped:
	-- the tap is saved once, in the running shift, and a reload does not offer it again.
	check("welcome: the day of the purchase is saved", store.data[KEY].businesses.pizzeria.bought.tipJar, store.data[KEY].shiftsCompleted)
	check("welcome: offered", ShiftService.snapshot(p).progress.fresh.tipJar, true)
	check("welcome: the bench of the same visit too", ShiftService.snapshot(p).progress.fresh.bench, true)
	check("welcome: nothing met yet in the save", store.data[KEY].businesses.pizzeria.met, nil)
	local reloaded = SaveService.sanitize(store.data[KEY])
	check("welcome: still offered after a reload before the tap", ShiftService.progress(reloaded).fresh.tipJar, true)
	writes = store.writes
	local coinsBefore, xpBefore = store.data[KEY].tips, store.data[KEY].xp
	ok, why = act(s, "meetUpgrade", { id = "rocket" })
	check("welcome: unknown refused", why, "unknown upgrade")
	ok = act(s, "meetUpgrade", { id = "awning" })
	check("welcome: one not bought is accepted", ok, true)
	check("welcome: and writes nothing", store.writes, writes)
	ok = act(s, "meetUpgrade", { id = "tipJar" })
	check("welcome: the tap is taken mid-shift", ok, true)
	check("welcome: one write", store.writes, writes + 1)
	check("welcome: the tap is in the save", store.data[KEY].businesses.pizzeria.met.tipJar, true)
	check("welcome: coins untouched", store.data[KEY].tips, coinsBefore)
	check("welcome: xp untouched", store.data[KEY].xp, xpBefore)
	check("welcome: the jar is still owned", table.find(store.data[KEY].businesses.pizzeria.upgrades, "tipJar") ~= nil, true)
	check("welcome: no longer offered", ShiftService.snapshot(p).progress.fresh.tipJar, nil)
	check("welcome: the bench's is untouched", ShiftService.snapshot(p).progress.fresh.bench, true)
	ok = act(s, "meetUpgrade", { id = "tipJar" })
	check("welcome: a second tap is accepted", ok, true)
	check("welcome: and writes nothing more", store.writes, writes + 1)
	reloaded = SaveService.sanitize(store.data[KEY])
	check("welcome: not offered after a reload either", ShiftService.progress(reloaded).fresh.tipJar, nil)
	-- A lost reply: the write landed, the retry sees it done.
	store.loseAckNext = 1
	ok = act(s, "meetUpgrade", { id = "bench" })
	check("welcome: through a lost reply", ok, true)
	check("welcome: written once", store.writes, writes + 2)
	check("welcome: both met", store.data[KEY].businesses.pizzeria.met.bench, true)
	check("welcome: the running shift goes on", s.shift.finished, false)

	-- 6. Effects and caps, pure.
	local e = Progression.effects({ upgrades = { "awning" }, perks = { { level = 2, id = "lunchRush" }, { level = 3, id = "lunchRush" } } })
	check("effects: awning + two rushes", e.guests, 3)
	check("offer: rush capped at 2", table.find(Progression.perkOffer({ upgrades = {}, perks = { { level = 2, id = "lunchRush" }, { level = 3, id = "lunchRush" } } }), "lunchRush"), nil)
	check("guests never past the arrival list", Config.Shift.customerCount + 3 <= #Config.Shift.arrivals, true)

	-- 7. Number checks and unknown fields on a damaged save.
	p = newPlayer({ version = 2, tips = -5, xp = 0 / 0, shiftsCompleted = 3.7, recentShiftIds = {}, unlockedRecipes = { "cheese", "pizza-of-the-future" }, businesses = { pizzeria = { upgrades = { "tipJar", "tipJar", "spaceship" }, perks = { { level = 2, id = "biggerTips" }, { level = 2, id = "lunchRush" }, { level = 1, id = "biggerTips" } }, futureCounter = 4 }, lemonade = { cups = 2 } } })
	local d = SaveService.profiles[p].data
	check("damaged: negative coins -> 0", d.tips, 0)
	check("damaged: NaN xp -> 0", d.xp, 0)
	check("damaged: fraction rounds down", d.shiftsCompleted, 3)
	check("damaged: upgrades once, known only", table.concat(d.pizzeria.upgrades, ","), "tipJar")
	check("damaged: one perk per level from 2", #d.pizzeria.perks, 1)
	local encoded = SaveService.encode(d)
	check("damaged: other business kept", encoded.businesses.lemonade.cups, 2)
	check("damaged: pizzeria unknown kept", encoded.businesses.pizzeria.futureCounter, 4)
	check("damaged: an upgrade from a newer server is written back", table.concat(encoded.businesses.pizzeria.upgrades, ","), "tipJar,spaceship")
	-- The optional `bought` (23 Dec 2026): absent in, absent out; present, it comes back whole.
	check("bought: on (Lawson approved the saved fields, 23 Dec 2026)", Config.Saving.boughtAt, true)
	check("bought: a save without it is written without it", encoded.businesses.pizzeria.bought, nil)
	local withBought = SaveService.sanitize({ version = 2, tips = 10, xp = 0, shiftsCompleted = 2, recentShiftIds = {}, unlockedRecipes = { "cheese" }, businesses = { pizzeria = { upgrades = { "tipJar" }, perks = {}, served = 4, bought = { tipJar = 2, spaceship = 1, broken = "x" } } } })
	check("bought: read", withBought.pizzeria.bought and withBought.pizzeria.bought.tipJar, 2)
	check("bought: an unknown id is kept", withBought.pizzeria.bought and withBought.pizzeria.bought.spaceship, 1)
	check("bought: a damaged entry is dropped", withBought.pizzeria.bought and withBought.pizzeria.bought.broken, nil)
	check("bought: written back", SaveService.encode(withBought).businesses.pizzeria.bought.tipJar, 2)
	check("bought: not among the unknown fields", withBought.pizzeriaUnknown.bought, nil)
	check("fresh: new to the room until a shift is finished", ShiftService.progress(withBought).fresh.tipJar, true)
	withBought.shiftsCompleted = 3
	check("fresh: no longer once one is", ShiftService.progress(withBought).fresh.tipJar, nil)
	-- The optional `met`: absent in, absent out; present, it comes back whole and ends the welcome.
	check("met: a save without it is written without it", SaveService.encode(withBought).businesses.pizzeria.met, nil)
	local withMet = SaveService.sanitize({ version = 2, tips = 10, xp = 0, shiftsCompleted = 2, recentShiftIds = {}, unlockedRecipes = { "cheese" }, businesses = { pizzeria = { upgrades = { "tipJar", "bench" }, perks = {}, served = 4, bought = { tipJar = 2, bench = 2 }, met = { tipJar = true, spaceship = true, broken = "yes", bench = false } } } })
	check("met: read", withMet.pizzeria.met and withMet.pizzeria.met.tipJar, true)
	check("met: an unknown id is kept", withMet.pizzeria.met and withMet.pizzeria.met.spaceship, true)
	check("met: only a plain true counts", withMet.pizzeria.met and withMet.pizzeria.met.broken, nil)
	check("met: a false is not kept", withMet.pizzeria.met and withMet.pizzeria.met.bench, nil)
	check("met: written back", SaveService.encode(withMet).businesses.pizzeria.met.tipJar, true)
	check("met: not among the unknown fields", withMet.pizzeriaUnknown.met, nil)
	check("fresh: a met welcome is not offered again", ShiftService.progress(withMet).fresh.tipJar, nil)
	check("fresh: the other purchase of that day still is", ShiftService.progress(withMet).fresh.bench, true)
	check("new to the room: needs the upgrade owned", Progression.newToRoom({ upgrades = {}, perks = {}, bought = { tipJar = 2 } }, "tipJar", 2), false)
	check("new to the room: nothing without the day it was bought", Progression.newToRoom({ upgrades = { "tipJar" }, perks = {} }, "tipJar", 2), false)

	-- 8. A save from a newer version is played without saving.
	p = newPlayer({ version = 3, tips = 50, xp = 70, shiftsCompleted = 4, recentShiftIds = {}, unlockedRecipes = { "cheese" } })
	check("newer: not written", SaveService.profiles[p].status, "newer")
	s = ShiftService.start(p)
	finish(s, 5, 5)
	check("newer: shift kept for the session", s.shift.settlement, "session")
	check("newer: store untouched", store.writes, 0)
	check("newer: store version untouched", store.data[KEY].version, 3)

	-- 9. Level-up through a shift: 50 XP + 10 crosses 60 and unlocks pepperoni in the same write.
	p = newPlayer({ tips = 0, xp = 50, shiftsCompleted = 2, recentShiftIds = {}, unlockedRecipes = { "cheese" } })
	s = ShiftService.start(p)
	check("pre level-up: cheese only", table.concat(s.shift.menu, ","), "cheese")
	finish(s, 12, 10)
	check("level-up: saved", s.shift.settlement, "saved")
	check("level-up: pepperoni stored", table.concat(store.data[KEY].unlockedRecipes, ","), "cheese,pepperoni")
	check("level-up: perk owed", ShiftService.snapshot(p).progress.perkChoice.level, 2)
	local refused, reason = act(s, "newShift")
	check("level-up: next shift waits for the perk", refused, false)
	check("level-up: reason", reason, "choose a perk first")
	check("level-up: perk", (act(s, "choosePerk", { id = "lunchRush", level = 2 })), true)
	check("level-up: next shift now", (act(s, "newShift")), true)
	check("level-up: lunch rush adds a guest", s.shift.customerCount, Config.Shift.customerCount + 1)
	check("level-up: pepperoni on the next menu", table.concat(s.shift.menu, ","), "cheese,pepperoni")
	check("level-up: pepperoni tray", table.concat(s.shift.ingredients, ","), "pepperoni")

	-- 10. The second oven starts broken: one slot until it is bought, which opens at level 2.
	p = newPlayer({ version = 2, tips = 200, xp = 50, shiftsCompleted = 2, recentShiftIds = {}, unlockedRecipes = { "cheese" }, tutorialBonusPaid = true })
	check("served: an older save is given its fewest", SaveService.profiles[p].data.pizzeria.served, Config.Shift.tutorialCustomers + Config.Shift.customerCount)
	s = ShiftService.start(p)
	check("ovens: one works", ShiftService.snapshot(p).ovenSlots, Config.Oven.startWorking)
	s.shift.customers = { { status = "served" }, { status = "served" }, { status = "served" } } :: any
	finish(s, 0, 0)
	check("served: the shift's customers are added", store.data[KEY].businesses.pizzeria.served, Config.Shift.tutorialCustomers + 2 * Config.Shift.customerCount)
	check("served: in the snapshot's progress", ShiftService.snapshot(p).progress.served, Config.Shift.tutorialCustomers + 2 * Config.Shift.customerCount)
	ok, why = act(s, "buyUpgrade", { id = "secondOven" })
	check("ovens: not for sale at level 1", ok, false)
	check("ovens: reason", why, "opens at a later level")
	check("ovens: nothing charged", store.data[KEY].tips, 200)
	SaveService.change(p :: any, function(data)
		data.xp = 60
		return "changed"
	end)
	check("ovens: perk first", (act(s, "choosePerk", { id = "biggerTips", level = 2 })), true)
	check("ovens: bought at level 2", (act(s, "buyUpgrade", { id = "secondOven" })), true)
	check("ovens: charged 80", store.data[KEY].tips, 120)
	check("ovens: next shift", (act(s, "newShift")), true)
	check("ovens: both work", ShiftService.snapshot(p).ovenSlots, Config.Oven.slots)

	-- Only the working slots take a pizza.
	local function pizza(id: number): any
		return { id = id, stage = "topping", make = { step = "toppings" }, toppings = {} }
	end
	s.shift.pizzas = { [7] = pizza(7), [8] = pizza(8), [9] = pizza(9) } :: any
	s.shift.ovenSlots = 1
	check("ovens: the first pizza goes in", (act(s, "sendToOven", { pizzaId = 7 })), true)
	ok, why = act(s, "sendToOven", { pizzaId = 8 })
	check("ovens: a broken oven takes nothing", ok, false)
	check("ovens: one oven, reason", why, "the oven is full")
	s.shift.ovenSlots = 2
	check("ovens: repaired, the second pizza goes in", (act(s, "sendToOven", { pizzaId = 8 })), true)
	check("ovens: in slot 2", (s.shift.pizzas :: any)[8].slot, 2)
	ok, why = act(s, "sendToOven", { pizzaId = 9 })
	check("ovens: two ovens, reason", why, "both oven slots are full")

	-- 11. A day card on a real shift: day 5 is Pizza Friday.
	Config.Shift.dayCards = true
	p = newPlayer({ version = 2, tips = 0, xp = 170, shiftsCompleted = 4, recentShiftIds = {}, unlockedRecipes = { "cheese" }, tutorialBonusPaid = true })
	s = ShiftService.start(p)
	check("card: in the snapshot", ShiftService.snapshot(p).card, "friday")
	check("card: one more guest", s.shift.customerCount, Config.Shift.customerCount + 1)
	check("card: patience unchanged", s.shift.patience, Config.Patience.seconds)
	Config.Shift.dayCards = false
	s = ShiftService.start(p)
	check("cards off: a plain day", ShiftService.snapshot(p).card, nil)
	check("cards off: the plain count", s.shift.customerCount, Config.Shift.customerCount)

	-- 12. The restored counter: a tenth more patience, put on once and last. Everything about
	-- owning it is decided and saved here, whatever the scene on the player's screen does.
	local price = Progression.UpgradeById.counter.price
	p = newPlayer({ version = 2, tips = price + 5, xp = 259, shiftsCompleted = 2, recentShiftIds = {}, unlockedRecipes = { "cheese" }, tutorialBonusPaid = true, businesses = { pizzeria = { upgrades = { "bench" }, perks = { { level = 2, id = "biggerTips" }, { level = 3, id = "biggerTips" } }, served = 9 } } })
	s = ShiftService.start(p)
	check("counter: patience before it", s.shift.patience, Config.Patience.seconds + 10)
	finish(s, 0, 0)
	ok, why = act(s, "buyUpgrade", { id = "counter" })
	check("counter: not for sale at level 3", why, "opens at a later level")
	SaveService.change(p :: any, function(data)
		data.xp = 260
		data.pizzeria.perks = { { level = 2, id = "biggerTips" }, { level = 3, id = "biggerTips" }, { level = 4, id = "biggerTips" } }
		data.tips = price - 1
		return "changed"
	end)
	check("counter: refused one coin short", (act(s, "buyUpgrade", { id = "counter" })), false)
	check("counter: not owned", ShiftService.snapshot(p).progress.upgrades.counter == true, false)
	SaveService.change(p :: any, function(data)
		data.tips = price + 5
		return "changed"
	end)
	store.loseAckNext = 1
	check("counter: bought at level 4, through a lost reply", (act(s, "buyUpgrade", { id = "counter" })), true)
	check("counter: charged once", store.data[KEY].tips, 5)
	check("counter: in the save", table.find(store.data[KEY].businesses.pizzeria.upgrades, "counter") ~= nil, true)
	check("counter: in the snapshot", ShiftService.snapshot(p).progress.upgrades.counter, true)
	act(s, "buyUpgrade", { id = "counter" })
	check("counter: a second press charges nothing", store.data[KEY].tips, 5)
	check("counter: owned after a reload", table.find(SaveService.sanitize(store.data[KEY]).pizzeria.upgrades, "counter") ~= nil, true)
	check("counter: next shift", (act(s, "newShift")), true)
	local function near(name: string, got: number, want: number)
		check(name, math.floor(got * 1000 + 0.5) / 1000, want)
	end
	near("counter: with the bench, a tenth over both", s.shift.patience, (Config.Patience.seconds + 10) * 11 / 10)
	check("counter: brings no tips", s.shift.effects.tipChance, 0)
	local base = Config.Patience.seconds
	for _, case in {
		{ "plain", {}, {}, nil, 165 },
		{ "bench", { "bench" }, {}, nil, 176 },
		{ "bench and a patience perk", { "bench" }, { { level = 2, id = "morePatience" } }, nil, 187 },
		{ "bench and two", { "bench" }, { { level = 2, id = "morePatience" }, { level = 3, id = "morePatience" } }, nil, 198 },
		{ "a rainy day", {}, {}, "rainy", 187 },
		{ "a heatwave", {}, {}, "heat", 132 },
	} :: { { any } } do
		local upgrades = table.clone(case[2])
		table.insert(upgrades, "counter")
		local fx = Progression.effects({ upgrades = upgrades, perks = case[3] })
		near("counter: " .. case[1], DayCards.patience(if case[4] then DayCards.ById[case[4]] else nil, base + fx.patience) * fx.patienceTimes, case[5])
	end
end

local ok, err = pcall(run)
SaveService.store = savedStore
SaveService.productionStore = savedProduction
Config.Shift.dayCards = savedCards
SaveService.retryWait = task.wait
for _, player in players do
	ShiftService.sessions[player] = nil
	SaveService.profiles[player] = nil
end
if not ok then
	error("progression checks stopped: " .. tostring(err))
end
local report = string.format("progression checks: %d passed, %d failed", passed, #failures)
if #failures > 0 then
	error(report .. "\n" .. table.concat(failures, "\n"))
end
return report
