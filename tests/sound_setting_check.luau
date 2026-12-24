-- Checks for the player's own sound setting in the save (sound overhaul, Phase 1): the field
-- is optional and additive, asking for a setting never writes by itself, the setting rides
-- along with the next write or is written once as the player leaves, nothing a newer server
-- wrote inside `settings` is lost, and a bad request is refused.
-- Run offline with tests/offline/run.py (or from the Studio command bar after a sync). Every
-- save goes to an in-memory FakeStore; SaveService.productionStore is replaced by a stand-in
-- for the whole run, so the real DataStore is never read or written. Mock results: they say
-- nothing about the real DataStore.

local ServerScriptService = game:GetService("ServerScriptService")
local Server = ServerScriptService.Server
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

local KEY = "p_-4343"
local players = {} :: { any }
local store: any
local trueProductionStore = SaveService.productionStore
local realStandIn = FakeStore.new()

-- A stand-in player on a fresh fake store holding `raw` (or on the given store), loaded
-- through SaveService.
local function newPlayer(raw: any?, onStore: any?): any
	if onStore then
		store = onStore
	else
		store = FakeStore.new()
		store.data[KEY] = raw
	end
	SaveService.store = store
	assert(SaveService.store ~= SaveService.productionStore, "fake store not in place")
	local player = { UserId = -4343, Name = "SoundTest" }
	table.insert(players, player)
	SaveService.load(player :: any)
	return player
end

local function stored(): any
	return store.data[KEY]
end

local function storedSound(): any
	local raw = stored()
	return if type(raw) == "table" and type(raw.settings) == "table" then raw.settings.sound else nil
end

local function run()
	SaveService.simulateLoadFailure = false
	SaveService.retryWait = function() end
	SaveService.productionStore = realStandIn

	-- 1. What counts as a setting.
	local s = SaveService.soundFrom(40, true) :: any
	check("a setting: volume", s.volume, 40)
	check("a setting: muted", s.muted, true)
	check("a volume is a whole percent", (SaveService.soundFrom(40.6, false) :: any).volume, 41)
	check("muted only for a plain true", (SaveService.soundFrom(10, "yes") :: any).muted, false)
	check("zero is a volume", (SaveService.soundFrom(0, false) :: any).volume, 0)
	check("a hundred is a volume", (SaveService.soundFrom(100, false) :: any).volume, 100)
	for name, bad in { text = "40", below = -1, above = 101, nan = 0 / 0, huge = math.huge, none = nil :: any, list = {} :: any } do
		check("not a volume: " .. name, SaveService.soundFrom(bad, false), nil)
	end

	-- 2. A save from before the field: loads with no setting and is written back without one.
	local p = newPlayer({ version = 2, tips = 30, xp = 10, shiftsCompleted = 1 })
	check("old save: no setting", SaveService.soundOf(p), nil)
	check("old save: nothing unsaved", SaveService.soundUnsaved(p), false)
	check("old save: the snapshot has none", (function()
		ShiftService.start(p)
		return ShiftService.snapshot(p).sound
	end)(), nil)
	local outcome = SaveService.change(p, function(data)
		data.tips += 1
		return "changed"
	end)
	check("old save: a change is saved", outcome.state, "saved")
	check("old save: written back with no settings field", stored().settings, nil)
	check("old save: the change itself landed", stored().tips, 31)

	-- 3. Asking for a setting writes nothing by itself.
	local callsBefore, writesBefore = store.calls, store.writes
	check("asking: accepted", SaveService.setSound(p, 55, false), true)
	check("asking: no store call", store.calls, callsBefore)
	check("asking: no write", store.writes, writesBefore)
	check("asking: unsaved", SaveService.soundUnsaved(p), true)
	check("asking: the game uses it at once", (SaveService.soundOf(p) :: any).volume, 55)
	check("asking: the snapshot carries it", ShiftService.snapshot(p).sound.volume, 55)
	check("asking: nothing in the save yet", storedSound(), nil)
	check("asking: a bad volume is refused", SaveService.setSound(p, 140, false), false)
	check("asking: and changes nothing", (SaveService.soundOf(p) :: any).volume, 55)

	-- 4. A refused change writes nothing, and the setting stays wanted.
	outcome = SaveService.change(p, function(_data)
		return "not enough coins"
	end)
	check("refused change: refused", outcome.state, "refused")
	check("refused change: no write", store.writes, writesBefore)
	check("refused change: setting still unsaved", SaveService.soundUnsaved(p), true)

	-- 5. It rides along with the next change that is written anyway.
	outcome = SaveService.change(p, function(data)
		data.tips += 1
		return "changed"
	end)
	check("ride along: saved", outcome.state, "saved")
	check("ride along: one write", store.writes, writesBefore + 1)
	check("ride along: volume in the save", storedSound().volume, 55)
	check("ride along: mute in the save", storedSound().muted, false)
	check("ride along: the change itself landed", stored().tips, 32)
	check("ride along: nothing unsaved", SaveService.soundUnsaved(p), false)
	check("ride along: the profile holds it", ((SaveService.profiles[p] :: any).data.sound :: any).volume, 55)

	-- 6. A new setting with nothing else to change: the setting alone is written, once.
	check("alone: accepted", SaveService.setSound(p, 20, true), true)
	writesBefore = store.writes
	outcome = SaveService.change(p, function(_data)
		return "unchanged"
	end)
	check("alone: saved", outcome.state, "saved")
	check("alone: one write", store.writes, writesBefore + 1)
	check("alone: volume", storedSound().volume, 20)
	check("alone: muted", storedSound().muted, true)
	outcome = SaveService.change(p, function(_data)
		return "unchanged"
	end)
	check("alone: nothing more to write", store.writes, writesBefore + 1)
	check("alone: coins untouched", stored().tips, 32)

	-- 7. The leaving write: once, and only when something is unsaved.
	callsBefore = store.calls
	check("flush: nothing unsaved, no outcome", SaveService.flushSound(p), nil)
	check("flush: and no store call", store.calls, callsBefore)
	SaveService.setSound(p, 70, false)
	local flushed = SaveService.flushSound(p) :: any
	check("flush: saved", flushed.state, "saved")
	check("flush: volume", storedSound().volume, 70)
	check("flush: again is nothing", SaveService.flushSound(p), nil)

	-- 8. Leaving writes an unsaved setting; the next visit starts with it.
	SaveService.setSound(p, 35, true)
	writesBefore = store.writes
	ShiftService.leave(p)
	check("leaving: one write", store.writes, writesBefore + 1)
	check("leaving: volume", storedSound().volume, 35)
	check("leaving: muted", storedSound().muted, true)
	check("leaving: the profile is released", SaveService.profiles[p], nil)
	check("leaving: nothing asked is kept", SaveService.soundOf(p), nil)
	local again = newPlayer(nil, store)
	check("next visit: volume", (SaveService.soundOf(again) :: any).volume, 35)
	check("next visit: muted", (SaveService.soundOf(again) :: any).muted, true)
	ShiftService.start(again)
	check("next visit: the snapshot carries it", ShiftService.snapshot(again).sound.volume, 35)
	check("next visit: nothing unsaved", SaveService.soundUnsaved(again), false)
	-- Leaving with nothing new writes nothing.
	callsBefore = store.calls
	ShiftService.leave(again)
	check("leaving unchanged: no store call", store.calls, callsBefore)

	-- 9. No time left (a server closing at its deadline): the setting is skipped, never the
	-- shift's own save.
	local late = newPlayer(nil, store)
	ShiftService.start(late)
	SaveService.setSound(late, 90, false)
	callsBefore = store.calls
	ShiftService.leave(late, os.clock() + 1)
	check("no time: no store call", store.calls, callsBefore)
	check("no time: the save keeps the old setting", storedSound().volume, 35)

	-- 10. The request, as a client sends it: accepted during a shift and after it, refused
	-- for values that are not a setting.
	local live = newPlayer({ version = 2, tips = 5 })
	local session = ShiftService.start(live)
	local seq = 0
	local function send(action: string, args: any): (boolean, string?)
		seq += 1
		return ShiftService.handle(live, seq, action, args)
	end
	local ok, why = send("setSound", { volume = 45, muted = true })
	check("request: accepted", ok, true)
	check("request: taken", (SaveService.soundOf(live) :: any).volume, 45)
	check("request: no write", store.writes, 0)
	ok, why = send("setSound", { volume = "loud" })
	check("request: a word is refused", ok, false)
	check("request: reason", why, "bad sound setting")
	ok, why = send("setSound", { volume = 250, muted = false })
	check("request: too high is refused", ok, false)
	ok, why = send("setSound", {})
	check("request: nothing is refused", ok, false)
	check("request: the earlier setting stands", (SaveService.soundOf(live) :: any).volume, 45)
	-- After the shift (the summary is up): still taken.
	session.shift.finished = true
	ok, why = send("setSound", { volume = 60, muted = false })
	check("request after the shift: accepted", ok, true)
	check("request after the shift: reason", why, nil)
	session.shift.finished = false
	ShiftService.leave(live)
	check("request: saved on leaving", storedSound().volume, 60)

	-- 11. What a newer server wrote inside `settings` is kept, also inside `sound`; a volume
	-- that is not one reads as never set and is still not thrown away with the rest.
	local newer = newPlayer({
		version = 2,
		tips = 9,
		settings = { sound = { volume = 80, muted = false, music = 30 }, language = "nl" },
	})
	check("newer fields: the setting is read", (SaveService.soundOf(newer) :: any).volume, 80)
	SaveService.setSound(newer, 15, true)
	SaveService.change(newer, function(data)
		data.tips += 1
		return "changed"
	end)
	check("newer fields: volume updated", storedSound().volume, 15)
	check("newer fields: muted updated", storedSound().muted, true)
	check("newer fields: sound's other key kept", storedSound().music, 30)
	check("newer fields: settings' other key kept", stored().settings.language, "nl")
	SaveService.release(newer)

	local broken = newPlayer({ version = 2, tips = 9, settings = { sound = { volume = "max", music = 30 }, language = "nl" } })
	check("broken volume: reads as never set", SaveService.soundOf(broken), nil)
	SaveService.change(broken, function(data)
		data.tips += 1
		return "changed"
	end)
	check("broken volume: the other key inside sound is kept", storedSound().music, 30)
	check("broken volume: no volume is invented", storedSound().volume, nil)
	check("broken volume: settings' other key kept", stored().settings.language, "nl")
	SaveService.release(broken)

	local odd = newPlayer({ version = 2, tips = 9, settings = "none" })
	check("settings that are not a table: no setting", SaveService.soundOf(odd), nil)
	SaveService.setSound(odd, 50, false)
	check("settings that are not a table: a setting can still be saved", (SaveService.flushSound(odd) :: any).state, "saved")
	check("settings that are not a table: volume", storedSound().volume, 50)
	SaveService.release(odd)

	-- 12. A profile that is not saving (a failed load) keeps the setting for the session and
	-- never writes.
	SaveService.simulateLoadFailure = true
	local failed = newPlayer({ version = 2, tips = 77 })
	SaveService.simulateLoadFailure = false
	check("failed load: status", (SaveService.profiles[failed] :: any).status, "failed")
	check("failed load: asking is accepted", SaveService.setSound(failed, 25, false), true)
	check("failed load: the game uses it", (SaveService.soundOf(failed) :: any).volume, 25)
	callsBefore = store.calls
	local kept = SaveService.flushSound(failed) :: any
	check("failed load: kept for the session", kept.state, "session")
	check("failed load: no store call", store.calls, callsBefore)
	check("failed load: the save is untouched", stored().tips, 77)
	check("failed load: the save has no settings", stored().settings, nil)
	-- The save read again later takes over between shifts: what was asked is still wanted.
	SaveService.reloadWait = function() end
	check("failed load: read again", SaveService.retryFailedLoad(failed), true)
	check("failed load: adopted", SaveService.adoptRecovered(failed), true)
	check("after adopting: still wanted", (SaveService.soundOf(failed) :: any).volume, 25)
	check("after adopting: unsaved", SaveService.soundUnsaved(failed), true)
	check("after adopting: flushed", (SaveService.flushSound(failed) :: any).state, "saved")
	check("after adopting: volume in the save", storedSound().volume, 25)
	check("after adopting: coins untouched", stored().tips, 77)
	SaveService.release(failed)

	-- 13. A player with no profile.
	check("no profile: asking is refused", SaveService.setSound({ UserId = -1, Name = "Nobody" } :: any, 50, false), false)

	check("real store stand-in: never written", realStandIn.writes, 0)
end

local ok, err = pcall(run)
-- Always put the real store back and drop the stand-in players.
SaveService.productionStore = trueProductionStore
SaveService.store = trueProductionStore
SaveService.retryWait = task.wait
SaveService.reloadWait = task.wait
SaveService.simulateLoadFailure = false
for _, player in players do
	ShiftService.sessions[player] = nil
	SaveService.release(player)
end
if not ok then
	error("sound setting checks stopped: " .. tostring(err))
end
local report = string.format("sound setting checks: %d passed, %d failed", passed, #failures)
if #failures > 0 then
	error(report .. "\n" .. table.concat(failures, "\n"))
end
return report
