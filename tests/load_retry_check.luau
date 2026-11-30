-- Checks the background retry of a failed load (code audit 2026-11-30 item 2): a failed load
-- is read again later; reading never writes, so the real save is never overwritten with the
-- defaults; the shift being played stays unsaved as promised and the save takes over from the
-- next shift, which then saves on top of the real progress; it gives up after its tries, stops
-- when the player leaves, and never retries "unavailable". Every store is an in-memory
-- FakeStore. Mock results: nothing here touches a real DataStore.

local Server = game:GetService("ServerScriptService").Server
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

local savedStore, savedRetry, savedReload = SaveService.store, SaveService.retryWait, SaveService.reloadWait
local waits = {}
SaveService.retryWait = function() end
SaveService.reloadWait = function(t: number)
	table.insert(waits, t)
end

local KEY = "p_-5151"
local REAL = { tips = 500, xp = 900, shiftsCompleted = 10, recentShiftIds = { "old" }, unlockedRecipes = { "cheese" }, tutorialBonusPaid = true }

local function newPlayer(store: any): any
	SaveService.store = store
	local player = { UserId = -5151, Name = "RetryCheck", Parent = true }
	SaveService.load(player :: any)
	return player
end

local function finish(player: any, tips: number): any
	local session = ShiftService.sessions[player] or ShiftService.start(player)
	local shift = session.shift
	shift.nextArrival = shift.customerCount + 1
	shift.tips, shift.xp = tips, 1
	ShiftService.finishIfDone(session)
	for _ = 1, 50 do
		if shift.settlement ~= "pending" then
			break
		end
		task.wait(0.1)
	end
	return session
end

local function done(player: any)
	ShiftService.sessions[player] = nil
	SaveService.release(player)
end

-- 1. Load fails, a later read succeeds, the save takes over from the next shift.
do
	local store = FakeStore.new()
	store.data[KEY] = table.clone(REAL)
	store.failGetNext = 3
	local p = newPlayer(store)
	local profile = SaveService.profiles[p]
	check("1 load failed", profile.status, "failed")
	check("1 session starts from defaults", profile.data.tips, 0)
	local session = finish(p, 7)
	local sessionShiftId = session.shift.id
	check("1 session shift kept for the session", session.shift.settlement, "session")
	check("1 nothing written", store.writes, 0)
	-- The first background read fails too (three quick tries), the second works.
	store.failGetNext = 3
	table.clear(waits)
	check("1 retry reads the save", SaveService.retryFailedLoad(p), true)
	check("1 waited twice (15 then 30 s)", table.concat(waits, ","), "15,30")
	check("1 still nothing written", store.writes, 0)
	check("1 profile still session-only until the next shift", SaveService.profiles[p].status, "failed")
	check("1 recovered holds the real tips", profile.recovered and profile.recovered.tips, 500)
	check("1 message says when it takes over", profile.message, SaveService.RECOVERED_MESSAGE)
	check("1 new shift starts", (ShiftService.apply(session, "newShift", {})), true)
	local now = SaveService.profiles[p]
	check("1 save taken over", now.status, "ok")
	check("1 real tips", now.data.tips, 500)
	check("1 next shift is day 11", session.shift.day, 11)
	check("1 not a tutorial", session.shift.tutorial, false)
	check("1 same store", now.store, store)
	finish(p, 5)
	check("1 next shift saved", session.shift.settlement, "saved")
	check("1 saved on top of the real tips", store.data[KEY].tips, 505)
	check("1 shifts completed 11", store.data[KEY].shiftsCompleted, 11)
	check("1 old shift id kept", store.data[KEY].recentShiftIds[1], "old")
	check("1 the next shift's id recorded", table.find(store.data[KEY].recentShiftIds, session.shift.id) ~= nil, true)
	check("1 the session shift never written", table.find(store.data[KEY].recentShiftIds, sessionShiftId), nil)
	check("1 one write", store.writes, 1)
	done(p)
end

-- 2. Every read fails: gives up after its tries and never writes.
do
	local store = FakeStore.new()
	store.data[KEY] = table.clone(REAL)
	store.failGetNext = 1000
	local p = newPlayer(store)
	table.clear(waits)
	check("2 gives up", SaveService.retryFailedLoad(p), false)
	check("2 tries", #waits, SaveService.RELOAD_TRIES)
	check("2 last wait repeats", waits[#waits], 300)
	check("2 still session-only", SaveService.profiles[p].status, "failed")
	check("2 nothing written", store.writes, 0)
	check("2 real save untouched", store.data[KEY].tips, 500)
	done(p)
end

-- 3. The player leaves while it waits: it stops.
do
	local store = FakeStore.new()
	store.data[KEY] = table.clone(REAL)
	store.failGetNext = 3
	local p = newPlayer(store)
	SaveService.reloadWait = function()
		SaveService.release(p)
	end
	local gets = store.gets
	check("3 stops when the player leaves", SaveService.retryFailedLoad(p), false)
	check("3 no read after leaving", store.gets, gets)
	SaveService.reloadWait = function(t: number)
		table.insert(waits, t)
	end
	done(p)
end

-- 4. "unavailable" (no store) is never retried; nor is a good load.
do
	local p = newPlayer(nil)
	check("4 unavailable", SaveService.profiles[p].status, "unavailable")
	check("4 not retried", SaveService.retryFailedLoad(p), false)
	done(p)
	local store = FakeStore.new()
	local q = newPlayer(store)
	check("4 good load not retried", SaveService.retryFailedLoad(q), false)
	check("4 nothing to adopt", SaveService.adoptRecovered(q), false)
	done(q)
end

-- 5. The load-failure test hook keeps the reads failing too.
do
	local store = FakeStore.new()
	store.data[KEY] = table.clone(REAL)
	SaveService.simulateLoadFailure = true
	local p = newPlayer(store)
	check("5 simulated failure", SaveService.profiles[p].status, "failed")
	check("5 retries keep failing", SaveService.retryFailedLoad(p), false)
	check("5 no reads while simulated", store.gets, 0)
	SaveService.simulateLoadFailure = false
	done(p)
end

-- 6. A new player whose first load failed: the later read finds no save; the defaults are
-- taken over and the next shift writes the first save (nothing existed to overwrite).
do
	local store = FakeStore.new()
	store.failGetNext = 3
	local p = newPlayer(store)
	check("6 retry reads an empty save", SaveService.retryFailedLoad(p), true)
	local session = ShiftService.start(p)
	check("6 taken over at shift start", SaveService.profiles[p].status, "ok")
	check("6 first shift is the tutorial", session.shift.tutorial, true)
	done(p)
end

SaveService.store, SaveService.retryWait, SaveService.reloadWait = savedStore, savedRetry, savedReload
local summary = string.format("load retry checks: %d passed, %d failed", passed, #failures)
if #failures > 0 then
	error(summary .. "\n" .. table.concat(failures, "\n"))
end
print("  " .. summary)
