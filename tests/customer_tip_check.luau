-- Checks for the tip a customer may leave in the tip jar (Progression.tip and Actions.serve).
-- Lawson, 28 Dec 2026: "Higher ratings should increase the chance of a tip, capped at 50%. A tip
-- can be up to 75% of what the customer paid; larger tips should be progressively rarer." and
-- "Round to nearest 1." The rolls are set by the checks, so every answer is certain. Run offline
-- with tests/offline/run.py, or from the Studio command bar after a sync.

local ServerScriptService = game:GetService("ServerScriptService")
local Client = game:GetService("StarterPlayer").StarterPlayerScripts.Client
local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Progression = require(Shared.Progression)
local ResultLines = require(Client.ResultLines)
local ServeSequence = require(Client.ServeSequence)
local ShiftService = require(ServerScriptService.Server.ShiftService)

local failures = {}
local passed = 0
local function check(name: string, got: any, want: any)
	if got == want then
		passed += 1
	else
		table.insert(failures, string.format("%s: got %s, want %s", name, tostring(got), tostring(want)))
	end
end

local jar = Progression.UpgradeById.tipJar.effect
local CHANCE, MOST = jar.tipChance :: number, jar.tipMost :: number
check("the chance's cap", CHANCE, 0.5)
check("the largest share", MOST, 0.75)

-- The largest tip, in whole coins: three quarters of the pay to the nearest one, a half down.
for _, case in { { 0, 0 }, { 1, 1 }, { 2, 1 }, { 3, 2 }, { 4, 3 }, { 5, 4 }, { 6, 4 }, { 8, 6 }, { 10, 7 }, { 12, 9 } } do
	check("largest tip on " .. case[1], Progression.largestTip(MOST, case[1]), case[2])
end

-- How often each rating is tipped, counted over an even spread of rolls.
local ROLLS = 2000
local function chanceAt(grade: number): number
	local tipped = 0
	for i = 0, ROLLS - 1 do
		if Progression.tip(CHANCE, MOST, grade, 12, i / ROLLS, 0) > 0 then
			tipped += 1
		end
	end
	return tipped / ROLLS
end
for _, case in { { 0, 0 }, { 20, 0.1 }, { 50, 0.25 }, { 80, 0.4 }, { 100, 0.5 }, { 130, 0.5 }, { -5, 0 } } do
	check("chance at a rating of " .. case[1], chanceAt(case[1]), case[2])
end
local before = -1
for grade = 0, 100, 5 do
	local c = chanceAt(grade)
	check("a higher rating is tipped more often, " .. grade, c > before, true)
	before = c
end

-- Every size up to the largest can come, in whole coins, each rarer than the one below it.
for paid = 1, 12 do
	local count: { [number]: number } = {}
	for i = 0, ROLLS - 1 do
		local coins = Progression.tip(CHANCE, MOST, 100, paid, 0, i / ROLLS)
		count[coins] = (count[coins] or 0) + 1
	end
	local largest = Progression.largestTip(MOST, paid)
	local all = 0
	for coins = 1, largest do
		all += count[coins] or 0
		check(string.format("paid %d: a tip of %d can come", paid, coins), (count[coins] or 0) > 0, true)
		if coins > 1 then
			check(string.format("paid %d: %d is rarer than %d", paid, coins, coins - 1), count[coins] < count[coins - 1], true)
		end
	end
	check(string.format("paid %d: whole coins, none past the largest", paid), all, ROLLS)
end
check("the smallest roll is one coin", Progression.tip(CHANCE, MOST, 100, 12, 0, 0), 1)
check("the largest roll is nine", Progression.tip(CHANCE, MOST, 100, 12, 0, 0.9999), 9)
check("nothing paid, nothing left", Progression.tip(CHANCE, MOST, 100, 0, 0, 0.5), 0)

-- On the server: rolled as the pizza is served, only with the jar, beside the order's own coins.
local realRoll = ShiftService.roll
local rolls: { number } = {}
local asked = 0
ShiftService.roll = function(): number
	asked += 1
	return rolls[(asked - 1) % #rolls + 1]
end
local function serve(upgrades: { string }, perks: any, roll: { number }, first: boolean?): (any, any)
	rolls, asked = roll, 0
	local cuts = {}
	for i = 1, 4 do
		local a = math.rad((i - 1) * 45)
		table.insert(cuts, { x1 = -math.cos(a), y1 = -math.sin(a), x2 = math.cos(a), y2 = math.sin(a) })
	end
	local order = { recipe = "cheese", bake = "regular", slices = 8 }
	local session: any = {
		shift = {
			customers = { { id = 1, status = "ordered", order = order, arrivedAt = workspace:GetServerTimeNow() } },
			pizzas = { [2] = { id = 2, ticketId = 1, stage = "cutting", make = { step = "toppings", flour = {}, placed = false, strokes = {} }, toppings = {}, cuts = cuts, bakeSeconds = Config.Oven.targets.regular } },
			ovens = { false, false },
			ingredients = {},
			nextArrival = 1,
			customerCount = 5,
			effects = Progression.effects({ upgrades = upgrades, perks = perks }),
			firstJarTip = first,
			tips = 0,
			xp = 0,
			tutorial = false,
		},
	}
	check("served", (ShiftService.apply(session, "serve", { pizzaId = 2, ticketId = 1 })), true)
	return session.shift, session.shift.customers[1].result
end

local plain, bare = serve({}, {}, { 0, 0.999 })
check("no jar: no tip", bare.jarCoins, 0)
check("no jar: nothing rolled", asked, 0)
check("no jar: the order's own coins", plain.tips, bare.tip)
local shift, r = serve({ "tipJar" }, {}, { 0, 0.999 })
check("jar: two rolls", asked, 2)
check("jar: the same order's coins as before", r.tip, bare.tip)
check("jar: the largest tip on it", r.jarCoins, Progression.largestTip(MOST, r.tip))
check("jar: a tip was possible here", r.jarCoins > 0, true)
check("jar: paid into the shift, so saved with it", shift.tips, r.tip + r.jarCoins)
check("jar: the grade and its XP are the order's own", r.overall .. "/" .. r.xp, bare.overall .. "/" .. bare.xp)
local _, none = serve({ "tipJar" }, {}, { 0.999, 0 })
check("jar: an unlucky roll leaves nothing", none.jarCoins, 0)
local both, more = serve({ "tipJar" }, { { level = 2, id = "biggerTips" } }, { 0, 0 })
check("jar with Bigger tips: one tipped and one certain", more.jarCoins .. "/" .. more.perkCoins, "1/1")
check("jar with Bigger tips: all paid", both.tips, more.tip + 2)
-- The first pizza after the jar was bought is always tipped, then it is up to chance.
local welcomed, certain = serve({ "tipJar" }, {}, { 0.999, 0 }, true)
check("new jar: an unlucky roll still leaves one", certain.jarCoins, 1)
check("new jar: only once", welcomed.firstJarTip, false)
local _, sized = serve({ "tipJar" }, {}, { 0.999, 0.999 }, true)
check("new jar: its size is still the roll's", sized.jarCoins, Progression.largestTip(MOST, sized.tip))
local _, jarless = serve({}, {}, { 0, 0 }, true)
check("no jar: nothing to welcome", jarless.jarCoins, 0)
ShiftService.roll = realRoll
local owned = { upgrades = { "tipJar" }, perks = {}, bought = { tipJar = 1 } }
check("new jar: the shift after it was bought", Progression.justBought(owned, "tipJar", 1), true)
check("new jar: not the one after that", Progression.justBought(owned, "tipJar", 2), false)
check("new jar: tapping its first coin changes nothing", Progression.justBought({ upgrades = { "tipJar" }, perks = {}, bought = { tipJar = 1 }, met = { tipJar = true } }, "tipJar", 1), true)
check("new jar: a save from before the date was kept", Progression.justBought({ upgrades = { "tipJar" }, perks = {} }, "tipJar", 1), false)
check("new jar: one switch", Config.Rewards.firstJarTip, true)
for _ = 1, 200 do
	local n = ShiftService.roll()
	if n < 0 or n >= 1 then
		check("the server's own roll is from 0 up to 1", n, "0 to 1")
	end
end

-- The receipt says what was left, and says nothing when nothing was.
local tipped = ResultLines.model(r, "Bo")
check("receipt: the tip is named in the pay", string.find(tipped.pay, string.format("(+%d tip)", r.jarCoins), 1, true) ~= nil, true)
check("receipt: the total holds it", tipped.coins, r.tip + r.jarCoins)
local rows = ServeSequence.rows(tipped)
check("receipt: a line of its own", rows[#rows].name .. rows[#rows].value, "Tip+" .. r.jarCoins)
local untipped = ResultLines.model(none, "Bo")
check("receipt: no tip, no words", string.find(untipped.pay, "tip", 1, true), nil)
check("receipt: no tip, no line", #ServeSequence.rows(untipped), #rows - 1)

local summary = string.format("customer tip checks: %d passed, %d failed", passed, #failures)
if #failures > 0 then
	error(summary .. "\n" .. table.concat(failures, "\n"))
end
print("  " .. summary)
