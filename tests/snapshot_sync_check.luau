-- Checks the small replies (SnapshotSync, code audit 2026-11-30 item 1): over a whole shift
-- played through the real actions, with replies and pushes arriving late and out of order,
-- every snapshot the client hands on equals the full snapshot the server would have sent, and
-- the replies are much smaller. Mock results: sizes are a rough count of a JSON-like encoding,
-- not Roblox's wire format.

local Server = game:GetService("ServerScriptService").Server
local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local MakeDough = require(Shared.MakeDough)
local PrepFood = require(Shared.PrepFood)
local SnapshotSync = require(Shared.SnapshotSync)
local FakeStore = require(Server.FakeStore)
local SaveService = require(Server.SaveService)
local ShiftService = require(Server.ShiftService)
local CustomerLooks = require(Server.CustomerLooks)

local failures = {}
local passed = 0
local function check(name: string, got: any, want: any)
	if got == want then
		passed += 1
	else
		table.insert(failures, string.format("%s: got %s, want %s", name, tostring(got), tostring(want)))
	end
end

local function size(v: any): number
	local t = type(v)
	if t == "number" then
		return #string.format("%.17g", v)
	elseif t == "string" then
		return #v + 2
	elseif t == "boolean" then
		return if v then 4 else 5
	elseif t == "table" then
		local n = 2
		for k, x in v do
			n += size(x) + 1 + (if type(k) == "string" then #k + 3 else 0)
		end
		return n
	end
	return 4
end

local function same(a: any, b: any): boolean
	if type(a) ~= "table" or type(b) ~= "table" then
		return a == b
	end
	for k, v in a do
		if not same(v, b[k]) then
			return false
		end
	end
	for k in b do
		if a[k] == nil then
			return false
		end
	end
	return true
end

-- The pure parts first.
do
	local sent = {}
	local p1, p2 = { id = 1, rev = 2, big = { 1, 2, 3 } }, { id = 2, big = { 4 } }
	local a = SnapshotSync.pack({ p1, p2 }, sent, 5, nil)
	check("pack: no seen sends full", a[1] == p1 and a[2] == p2, true)
	local b = SnapshotSync.pack({ p1, p2 }, sent, 6, 4)
	check("pack: seen before the full send keeps full", b[1] == p1, true)
	local c = SnapshotSync.pack({ p1, p2 }, sent, 7, 5)
	check("pack: seen at the full send stubs", c[1].same == true and c[1].rev == 2 and c[1].big == nil, true)
	check("pack: rev 0 stubs too", c[2].same == true and c[2].rev == 0, true)
	p1.rev = 3
	local d = SnapshotSync.pack({ p1 }, sent, 8, 7)
	check("pack: a new revision goes full", d[1] == p1, true)
	check("pack: and is recorded at its version", sent[1].version, 8)
	local cache = SnapshotSync.newCache()
	SnapshotSync.remember(cache, { shiftId = "s", pizzas = { { id = 1, rev = 3, v = "new" } } })
	SnapshotSync.remember(cache, { shiftId = "s", pizzas = { { id = 1, rev = 2, v = "old" } } })
	local f = SnapshotSync.fill(cache, { shiftId = "s", pizzas = { { id = 1, rev = 3, same = true } } })
	check("fill: newest revision kept", f and f.pizzas[1].v, "new")
	check("fill: missing revision refuses", SnapshotSync.fill(cache, { shiftId = "s", pizzas = { { id = 1, rev = 4, same = true } } }), nil)
	check("fill: unknown pizza refuses", SnapshotSync.fill(cache, { shiftId = "s", pizzas = { { id = 9, rev = 0, same = true } } }), nil)
	f.pizzas[1].v = "edited"
	local g = SnapshotSync.fill(cache, { shiftId = "s", pizzas = { { id = 1, rev = 3, same = true } } })
	check("fill: hands out copies", g and g.pizzas[1].v, "new")
end

-- A whole shift through the real actions.
SaveService.store = FakeStore.new()
local player = { UserId = 98, Name = "SyncCheck", Parent = true } :: any
SaveService.load(player)
SaveService.profiles[player].data.shiftsCompleted = 3
CustomerLooks.start()
local session = ShiftService.start(player)
local shift = session.shift

-- The client: Remote's receive, with snapshots arriving in a scrambled order.
local cache = SnapshotSync.newCache()
local applied = 0
local resync = false
local shown: any = nil
local refused = 0
local function receive(snap: any)
	SnapshotSync.remember(cache, snap)
	if snap.version <= applied then
		return
	end
	local whole = SnapshotSync.fill(cache, snap)
	if not whole then
		resync = true
		refused += 1
		return
	end
	applied = snap.version
	resync = false
	shown = whole
end

-- In flight: { snap (as the wire would copy it), expected pizzas at build time }.
local inFlight = {}
local seed = 7
local function rand(n: number): number
	seed = (seed * 1103515245 + 12345) % 2147483648
	return 1 + seed % n
end
local mismatches, delivered = 0, 0
local fullBytes, smallBytes, largestFull, largestSmall = 0, 0, 0, 0
local function deliver(count: number)
	for _ = 1, count do
		if #inFlight == 0 then
			return
		end
		local item = table.remove(inFlight, rand(#inFlight))
		receive(item.snap)
		delivered += 1
		if shown and shown.version == item.snap.version and not same(shown.pizzas, item.expected) then
			mismatches += 1
		end
	end
end
local function send(snap: any)
	local full = {}
	for _, p in shift.pizzas do
		table.insert(full, SnapshotSync.copy(p))
	end
	table.sort(full, function(a, b)
		return a.id < b.id
	end)
	table.insert(inFlight, { snap = SnapshotSync.copy(snap), expected = full })
	local s = size(snap)
	local f = size(full) + size(snap) - size(snap.pizzas)
	smallBytes += s
	fullBytes += f
	largestSmall = math.max(largestSmall, s)
	largestFull = math.max(largestFull, f)
	-- Up to three snapshots wait in flight; one to three arrive before the next request.
	if #inFlight > 3 or rand(2) == 1 then
		deliver(rand(3))
	end
end
local seq = 0
local function act(a, args)
	seq += 1
	ShiftService.handle(player, seq, a, args)
	send(ShiftService.snapshot(player, if resync then nil else applied))
	-- Stay under the request rate limit.
	task.wait(1 / Config.Net.maxActionsPerSecond)
end
local function push()
	send(ShiftService.snapshot(player))
end

for _ = 1, 100 do
	task.wait(0.5)
	if ShiftService.tick(session) then
		push()
	end
	if #shift.customers >= shift.customerCount then
		break
	end
end
check("shift: every customer arrived", #shift.customers, shift.customerCount)
for _, c in shift.customers do
	act("takeOrder", { customerId = c.id })
	local id = c.pizzaId
	if not id then continue end
	local reach = Config.Make.flourReach
	for _, y in { -0.45, 0, 0.45 } do
		local sampler = MakeDough.flourSampler()
		local points = {}
		local half = math.sqrt(reach * reach - y * y) - 1e-6
		for i = 0, 40 do for _, p in sampler.feed({ x = -half + 2 * half * i / 40, y = y }) do table.insert(points, p) end end
		act("flour", { pizzaId = id, points = points })
	end
	act("placeDough", { pizzaId = id })
	for _, deg in { 90, 0, 90 } do
		local a = math.rad(deg)
		act("rollDough", { pizzaId = id, x1 = -1.2 * math.cos(a), y1 = -1.2 * math.sin(a), x2 = 1.2 * math.cos(a), y2 = 1.2 * math.sin(a) })
	end
	act("finishDough", { pizzaId = id, from = "dough" })
	for k = 0, 2 do local a = math.pi / 2 + k * 2 * math.pi / 3; act("pourSauce", { pizzaId = id, x = 0.4 * math.cos(a), y = 0.4 * math.sin(a) }) end
	for _, r in { 0.3, 0.5, 0.7 } do
		local points = {}
		for i = 0, 40 do local a = 2 * math.pi * i / 40; table.insert(points, { x = r * math.cos(a), y = r * math.sin(a) }) end
		act("spreadSauce", { pizzaId = id, points = points })
	end
	act("finishSauce", { pizzaId = id, from = "sauce" })
	for i = 1, PrepFood.SAUCE_CELLS do local cc = PrepFood.centroids[i]; act("addCheese", { pizzaId = id, newStroke = true, points = { { x = cc.x, y = cc.y } } }) end
	act("finishCheese", { pizzaId = id, from = "cheese" })
end
for _, p in shift.pizzas do
	act("sendToOven", { pizzaId = p.id })
	task.wait(Config.Oven.targets.regular)
	act("takeOut", { pizzaId = p.id })
	for _, deg in { 0, 45, 90, 135 } do
		local a = math.rad(deg)
		act("cut", { pizzaId = p.id, path = { { x = -1.2 * math.cos(a), y = -1.2 * math.sin(a) }, { x = 1.2 * math.cos(a), y = 1.2 * math.sin(a) } } })
	end
	act("serve", { pizzaId = p.id, ticketId = p.ticketId })
end
deliver(100)
check("shift: all served", shift.finished, true)
check("client: every snapshot it showed equals the full one", mismatches, 0)
check("client: shows the newest snapshot", shown and shown.version, session.version)
check("client: final pizzas equal the server's", shown and #shown.pizzas, 3)
print(string.format("  %d snapshots delivered, %d refused for a missing pizza (then a full reply)", delivered, refused))
print(string.format("  bytes over the shift: full %d, small %d (%.0f%%); largest reply full %d, small %d", fullBytes, smallBytes, 100 * smallBytes / fullBytes, largestFull, largestSmall))
check("size: replies at most half the bytes over a shift", smallBytes * 2 <= fullBytes, true)

ShiftService.sessions[player] = nil
SaveService.release(player)
local summary = string.format("snapshot sync checks: %d passed, %d failed", passed, #failures)
if #failures > 0 then
	error(summary .. "\n" .. table.concat(failures, "\n"))
end
print("  " .. summary)
