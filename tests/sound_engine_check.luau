-- Checks for the sound engine (SoundEngine, the sound overhaul's Phase 1, 24 Dec 2026), run
-- on a stand-in driver that only writes down what it is told to play, on the mock's clock.
-- What is checked is everything that is not a recording: a cue plays its layers at their
-- levels, pitches and delays; a slot ends its sound itself; a cue and a bus carry only so
-- many sounds and the right one gives way; a run of coins is thinned and its last coin kept;
-- a tally climbs and starts again after a pause; reduced motion drops travel and nothing
-- else; a celebration behind a gate is silent until the server's yes and after a no; an alert
-- lowers the tools and the room and lets them back; a skipped screen takes its sounds with it,
-- the ones still on their way included; mute and the volume slider; a recording that has not
-- loaded is counted, never an error. Run offline with tests/offline/run.py or from the Studio
-- command bar after a sync. MOCK EVIDENCE: no audio is involved, and nobody has heard it.

local Client = game:GetService("StarterPlayer").StarterPlayerScripts.Client
local SoundPlan = require(Client.SoundPlan)
local SoundEngine = require(Client.SoundEngine)

local failures = {}
local passed = 0
local function check(name: string, got: any, want: any)
	if got == want then
		passed += 1
	else
		table.insert(failures, string.format("%s: got %s, want %s", name, tostring(got), tostring(want)))
	end
end
local function near(name: string, got: number, want: number, tol: number?)
	local ok = type(got) == "number" and math.abs(got - want) <= (tol or 1e-6)
	check(name, ok, true)
	if not ok then
		table.insert(failures, string.format("  (%s: %s vs %.6f)", name, tostring(got), want))
	end
end

-- A driver that plays nothing and remembers everything.
local function fakeDriver()
	local d: any = { name = "stand-in", loaded = {}, plays = {}, busVolume = {}, masterVolume = nil, down = {}, lengths = {}, leads = {} }
	function d.lead(src: string): number
		return d.leads[src] or 0
	end
	function d.load(src: string, ids: { string }, pool: number)
		d.loaded[src] = { ids = ids, pool = pool }
	end
	function d.ready(src: string): boolean
		return d.loaded[src] ~= nil and not d.down[src]
	end
	function d.length(src: string): number?
		return d.lengths[src] or 1
	end
	function d.play(src: string, bus: string, volume: number, speed: number, from: number?, to: number?): any?
		if d.refuse then
			return nil
		end
		local voice = { src = src, bus = bus, volume = volume, speed = speed, from = from, to = to, at = os.clock(), stoppedAt = nil, fade = nil, stops = 0 }
		table.insert(d.plays, voice)
		return voice
	end
	function d.stop(voice: any, fade: number)
		voice.stops += 1
		voice.stoppedAt = os.clock()
		voice.fade = fade
	end
	function d.bus(bus: string, volume: number, _fade: number)
		d.busVolume[bus] = volume
	end
	function d.master(volume: number, _fade: number)
		d.masterVolume = volume
	end
	function d.describe(src: string): string
		return "stand-in " .. src
	end
	return d
end

local function fresh(reduced: boolean?, roll: number?)
	local driver = fakeDriver()
	local state = { reduced = reduced == true }
	local engine = SoundEngine.new({
		driver = driver,
		reduced = function(): boolean
			return state.reduced
		end,
		random = function(): number
			return roll or 0.5
		end,
	})
	engine:start()
	return engine, driver, state
end

local function dropped(engine: any, name: string, why: string): number
	local stat = engine.stats[name]
	return if stat then stat.dropped[why] or 0 else 0
end

------------------------------------------------------------------------------------------
-- A recording with silence at its head is started where its sound begins (Studio reading,
-- 24 Dec: the client's click begins 0.119 s into its file, and its slot ended it after 80 ms,
-- so no click was ever heard). A recording that sounds at once is played whole, a layer's own
-- start wins, and the sound's length is counted from where it began.
do
	local engine, driver = fresh()
	driver.leads.click = 0.116
	driver.lengths.click = 0.288
	driver.leads.swoosh = 0.14
	driver.lengths.swoosh = 0.432
	engine:play("ui.press")
	local press = driver.plays[#driver.plays]
	near("the click starts where its sound begins", press.from, 0.116)
	check("and runs to its end", press.to, nil)
	engine:play("oven.ready")
	check("a recording that sounds at once is played whole", driver.plays[#driver.plays].from, nil)
	task.wait(2)
	-- The air voice may sound for 0.4 s; the swoosh has 0.292 s left after its silence, so it
	-- ends by itself then, not after the whole file's 0.432 s.
	engine:play("ui.screen")
	engine:play("voice.whoosh")
	local air = driver.plays[#driver.plays]
	near("the swoosh starts where its sound begins", air.from, 0.14)
	task.wait(0.292 + 0.05 - 0.01)
	check("still counted just before its end", air.stops, 0)
	task.wait(0.02)
	check("off the books at its end, counted from its start", air.stops, 1)
	near("an end by itself has no fade", air.fade, 0)
end
-- A driver without the question (an older stand-in) is asked nothing and plays whole.
do
	local engine, driver = fresh()
	driver.lead = nil
	check("no lead to ask for: still played", engine:play("ui.press"), true)
	check("from the head", driver.plays[#driver.plays].from, nil)
end
-- A driver that throws is the sound's problem, never the caller's.
do
	local engine, driver = fresh()
	driver.play = function()
		error("the audio object said no")
	end
	local ok = pcall(function()
		engine:play("ui.press")
		engine:play("oven.ready")
	end)
	check("a throwing driver does not reach the caller", ok, true)
	check("it is counted as failed", dropped(engine, "ui.press", "failed"), 1)
	check("each time", dropped(engine, "oven.ready", "failed"), 1)
	check("and nothing is left on the books", engine:sounding(), 0)
end

------------------------------------------------------------------------------------------
-- Starting: every recording is asked for, the mixer sits at the sheet's levels.

do
	local engine, driver = fresh()
	for name, source in SoundPlan.SOURCES do
		check("start: " .. name .. " is loaded", driver.loaded[name] ~= nil, true)
		check("start: " .. name .. " has its candidates", driver.loaded[name].ids, source.ids)
	end
	for _, bus in SoundPlan.BUS_ORDER do
		check("start: bus " .. bus .. " is at its level", driver.busVolume[bus], 1)
	end
	check("start: the master is full", driver.masterVolume, 1)
	check("start: nothing sounds", engine:sounding(), 0)
	check("start: nothing is missing", #engine:missing(), 0)
	engine:start()
	check("start: twice is once", #driver.plays, 0)
end

------------------------------------------------------------------------------------------
-- One cue: its layers at their levels, pitches and delays, and a slot that ends itself.

do
	local engine, driver = fresh()
	check("a press is taken up", engine:play("ui.press"), true)
	check("a press is one sound", #driver.plays, 1)
	local p = driver.plays[1]
	check("a press is the click", p.src, "click")
	check("a press is on the touch bus", p.bus, "touch")
	near("a press is the tick at 0.7", p.volume, 0.2 * 0.7)
	check("a press at its own pitch", p.speed, 1)
	check("it sounds", engine:sounding("touch"), 1)
	-- The click is 1 s long here and its slot allows 80 ms: it is faded over the last 40 %
	-- of that and off the books by the limit.
	local over = SoundPlan.VOICE.tick.over
	task.wait(over * (1 - SoundPlan.FADE_SHARE) + 0.001)
	check("the slot ends its sound", p.stops, 1)
	near("with a fade over the tail", p.fade, over * SoundPlan.FADE_SHARE)
	check("and it is off the books", engine:sounding(), 0)
	task.wait(2)
	check("a sound is ended once", p.stops, 1)
end

do
	-- A recording shorter than its slot plays whole and is taken off the books after it.
	local engine, driver = fresh()
	driver.lengths.vibes = 0.4
	engine:play("oven.ready")
	local p = driver.plays[1]
	check("Ready is the bell", p.src, "vibes")
	check("Ready is on the alert bus", p.bus, "alert")
	near("Ready at its level", p.volume, 0.2 * 1.2)
	near("Ready at its pitch", p.speed, 1.5)
	task.wait(0.4 / 1.5 - 0.01)
	check("a short recording is left alone", p.stops, 0)
	task.wait(0.1)
	check("and taken off the books after its end", p.stops, 1)
	check("with no fade", p.fade, 0)
	check("nothing sounds", engine:sounding(), 0)
end

do
	-- Layers arrive at their delays.
	local engine, driver = fresh()
	engine:play("oven.overdone")
	check("Overdone: the first knock at once", #driver.plays, 1)
	task.wait(0.1)
	check("Overdone: the second not yet", #driver.plays, 1)
	task.wait(0.06)
	check("Overdone: the second knock", #driver.plays, 2)
	near("Overdone: 150 ms apart", driver.plays[2].at - driver.plays[1].at, 0.15, 0.02)
	check("Overdone: the same knock twice", driver.plays[1].speed, driver.plays[2].speed)
	check("Overdone: the second a little softer", driver.plays[2].volume < driver.plays[1].volume, true)
end

do
	-- What the screen adds: a pitch, a gain, a delay; and a step of a run.
	local engine, driver = fresh()
	engine:play("voice.note", { pitch = 1.5, gain = SoundPlan.db(0.5) })
	near("an old call: the voice's volume times its share", driver.plays[1].volume, 0.3 * 0.5)
	near("an old call: the voice's speed times its pitch", driver.plays[1].speed, 2 * 1.5)
	engine:play("cut.made", { step = 3 })
	near("the third cut is a major third up", driver.plays[2].speed, 5 / 4)
	engine:play("ui.press", { at = 0.2 })
	check("a delayed request waits", #driver.plays, 2)
	task.wait(0.21)
	check("and then plays", #driver.plays, 3)
	engine:play("ui.press", { gain = 12 })
	near("nothing is played above the recording's full volume", driver.plays[4].volume <= 1 and 1 or 0, 1)
end

do
	-- Tiers.
	local engine, driver = fresh()
	engine:play("grade.hit", { tier = 1 })
	check("a plain grade: one knock", #driver.plays, 1)
	task.wait(1)
	engine:play("grade.hit", { tier = 4 })
	task.wait(0.2)
	check("a crown: knock, three notes and a bell", #driver.plays - 1, 5)
	check("the bell is the last to arrive", driver.plays[#driver.plays].src, "vibes")
end

------------------------------------------------------------------------------------------
-- Requests that are not played are counted, never an error.

do
	local engine, driver = fresh()
	check("an unknown cue is not played", engine:play("no.such.cue"), false)
	check("and is counted", dropped(engine, "no.such.cue", "unknown"), 1)
	check("a cue with no sound chosen is not played", engine:play("receipt.stamp"), false)
	check("and is counted", dropped(engine, "receipt.stamp", "silent"), 1)
	driver.down.coin = true
	check("a cue is taken up while its recording loads", engine:play("result.coin"), true)
	check("but nothing sounds", #driver.plays, 0)
	check("and the missing recording is counted", dropped(engine, "result.coin", "missing"), 1)
	check("and named", engine:missing()[1], "coin")
	check("and nothing is left on the books", #engine.insts, 0)
	driver.down.coin = nil
	driver.refuse = true
	task.wait(1)
	engine:play("result.coin")
	check("a driver that cannot play is counted", dropped(engine, "result.coin", "failed"), 1)
	check("and nothing is left on the books", #engine.insts, 0)
	local report = engine:report()
	check("the log names the driver", string.find(report, "stand-in", 1, true) ~= nil, true)
	check("the log lists what was asked", string.find(report, "result.coin", 1, true) ~= nil, true)
	check("the log says why", string.find(report, "missing 1", 1, true) ~= nil, true)
end

------------------------------------------------------------------------------------------
-- Limits: a cue is full, a bus is full.

do
	-- Stealing: Ready may sound twice at once; the third takes the oldest's place.
	local engine, driver = fresh()
	engine:play("oven.ready")
	task.wait(0.05)
	engine:play("oven.ready")
	task.wait(0.05)
	check("two Readys sound", engine:sounding("alert"), 2)
	engine:play("oven.ready")
	check("the third is played", #driver.plays, 3)
	check("the oldest gave way", driver.plays[1].stops, 1)
	near("with a short fade, not a cut", driver.plays[1].fade, SoundPlan.STEAL_FADE)
	check("the second is left alone", driver.plays[2].stops, 0)
	check("still two", engine:sounding("alert"), 2)
end

do
	-- Dropping: a cue that says so does not play the newcomer when it is full.
	local engine, driver = fresh()
	driver.lengths.coin = 3
	SoundPlan.CUES["test.drop"] = { means = "test", class = "count", voices = 3, full = "drop", layers = { { src = "coin", gain = -12, pitch = 1, at = 0 } } }
	for _ = 1, 3 do
		engine:play("test.drop")
		task.wait(0.06)
	end
	check("three coins sound", #driver.plays, 3)
	check("the fourth is not played", engine:play("test.drop"), false)
	check("and is counted as full", dropped(engine, "test.drop", "full"), 1)
	check("nothing gave way", driver.plays[1].stops, 0)
	SoundPlan.CUES["test.drop"] = nil
	-- A tally: three contacts may ring; the fourth lets the oldest go.
	for _ = 1, 4 do
		engine:play("result.coin")
		task.wait(0.06)
	end
	check("a tally plays its fourth contact", #driver.plays, 7)
	check("and its oldest gives way", driver.plays[4].stops, 1)
	check("the others ring on", driver.plays[5].stops + driver.plays[6].stops + driver.plays[7].stops, 0)
end

do
	-- The bus is full: the least important, oldest sound gives way to an equal or better one,
	-- and a lesser newcomer is not played.
	local engine, driver = fresh()
	local cap = SoundPlan.BUSES.touch.voices
	driver.lengths.click = 5
	driver.lengths.swoosh = 5
	SoundPlan.CUES["test.long"] = { means = "test", class = "touch", voices = 99, layers = { { src = "click", gain = -12, pitch = 1, at = 0 } } }
	SoundPlan.CUES["test.air"] = { means = "test", class = "travel", voices = 99, layers = { { src = "swoosh", gain = -12, pitch = 1, at = 0 } } }
	engine:play("test.air")
	task.wait(0.01)
	for _ = 2, cap do
		engine:play("test.long")
		task.wait(0.01)
	end
	check("the touch bus is full", engine:sounding("touch"), cap)
	engine:play("test.long")
	check("a press makes room for itself", #driver.plays, cap + 1)
	check("the air gave way first (least important)", driver.plays[1].stops, 1)
	check("the bus holds its limit", engine:sounding("touch"), cap)
	engine:play("test.air")
	check("air does not push a press out", dropped(engine, "test.air", "bus"), 1)
	check("the bus still holds its limit", engine:sounding("touch"), cap)
	engine:play("test.long")
	check("among equals the oldest gives way", driver.plays[2].stops, 1)
	SoundPlan.CUES["test.long"] = nil
	SoundPlan.CUES["test.air"] = nil
end

------------------------------------------------------------------------------------------
-- Runs of coins: thinned, the last one kept, the climb reset by a pause.

do
	local engine, driver = fresh()
	-- Twelve coins landing 55 ms apart (Shift Complete's flights).
	for n = 1, 12 do
		engine:play("summary.coin", { step = n, of = 12 })
		task.wait(0.055)
	end
	check("twelve coins: five contacts", #driver.plays, 5)
	check("twelve coins: seven not played", dropped(engine, "summary.coin", "gap"), 7)
	for i = 2, 4 do
		check("contacts are 150 ms apart or more", driver.plays[i].at - driver.plays[i - 1].at >= 0.15 - 1e-9, true)
	end
	near("the last coin sounds as it lands", driver.plays[5].at - driver.plays[1].at, 11 * 0.055, 1e-6)
	-- Each contact that sounds is 3 % higher, up to four.
	near("first contact plain", driver.plays[1].speed, 1)
	near("second 3 % up", driver.plays[2].speed, 1.03)
	near("fourth 9 % up", driver.plays[4].speed, 1.09)
	near("fifth no higher", driver.plays[5].speed, 1.09)
	-- After a pause the next payout starts again.
	task.wait(1)
	engine:play("summary.coin", { step = 1, of = 3 })
	near("a new payout starts plain", driver.plays[6].speed, 1)
end

do
	-- Several coins in one frame (a hitch): one contact.
	local engine, driver = fresh()
	for n = 1, 6 do
		engine:play("grade.coin", { step = n, of = 6 })
	end
	check("six coins at once: one contact", #driver.plays, 1)
end

do
	-- The XP tally: a note held for three ticks, then the next.
	local engine, driver = fresh()
	for _ = 1, 7 do
		engine:play("summary.xp.tick")
		task.wait(0.1)
	end
	near("XP tick 1", driver.plays[1].speed, 2 * 1)
	near("XP tick 3 holds", driver.plays[3].speed, 2 * 1)
	near("XP tick 4 moves on", driver.plays[4].speed, 2 * 9 / 8)
	near("XP tick 7 moves on again", driver.plays[7].speed, 2 * 5 / 4)
end

do
	-- A tab does not click on top of the press that chose it.
	local engine, driver = fresh()
	engine:play("ui.press")
	task.wait(0.05)
	check("a tab right after a press is quiet", engine:play("ui.tab"), false)
	check("counted as quiet", dropped(engine, "ui.tab", "quiet"), 1)
	task.wait(0.4)
	check("a tab alone clicks", engine:play("ui.tab"), true)
	check("two sounds in all", #driver.plays, 2)
end

------------------------------------------------------------------------------------------
-- Reduced motion: travel is dropped, every outcome still sounds.

do
	local engine, driver, state = fresh(true)
	check("reduced: the screens' swish is dropped", engine:play("ui.screen"), false)
	check("reduced: a flying ticket is dropped", engine:play("order.ticket.fly"), false)
	check("reduced: an old whoosh is dropped", engine:play("voice.whoosh", { pitch = 1.1, gain = -8 }), false)
	check("reduced: counted", dropped(engine, "ui.screen", "reduced"), 1)
	check("reduced: nothing travelled", #driver.plays, 0)
	engine:settle("purchase", true)
	local played = 0
	for name, cue in SoundPlan.CUES do
		if cue.class ~= "travel" and #cue.layers > 0 and cue.class ~= "confirm" then
			task.wait(1.2)
			if engine:play(name) then
				played += 1
			else
				table.insert(failures, "  reduced motion silenced " .. name)
			end
		end
	end
	check("reduced: everything else is played", played > 30, true)
	engine:settle("takeOut", true)
	engine:settle("purchase", true)
	task.wait(1.2)
	check("reduced: a purchase still sounds", engine:play("shop.bought"), true)
	check("reduced: taking a pizza out still sounds", engine:play("oven.out"), true)
	-- The run a screen plays in place of its motion.
	local before = #driver.plays
	for _, beat in SoundPlan.reducedSummary({ coins = 12, xp = 9, levelled = true }) do
		task.wait(0.4)
		engine:play(beat.cue)
	end
	check("reduced: Shift Complete says what happened", #driver.plays > before + 3, true)
	state.reduced = false
	task.wait(1)
	check("motion back on: the swish is back", engine:play("ui.screen"), true)
end

------------------------------------------------------------------------------------------
-- Gates: no celebration before the server's yes.

do
	local engine, driver = fresh()
	check("a gate nobody opened is shut", engine:open("purchase"), false)
	check("a purchase is silent before the answer", engine:play("shop.bought"), false)
	check("counted", dropped(engine, "shop.bought", "gate"), 1)
	engine:wait("purchase")
	check("still shut while the request is out", engine:play("shop.bought"), false)
	check("nothing has sounded", #driver.plays, 0)
	engine:settle("purchase", true)
	check("the yes opens the gate", engine:open("purchase"), true)
	check("now the purchase sounds", engine:play("shop.bought"), true)
	check("it sounded", #driver.plays > 0, true)
	-- The next request shuts it again.
	engine:wait("purchase")
	task.wait(1)
	check("the next request shuts it", engine:play("shop.bought"), false)
	-- A no keeps it shut.
	engine:settle("purchase", false)
	check("a no keeps it shut", engine:play("shop.bought"), false)
	-- One gate does not open another.
	engine:settle("purchase", true)
	check("one yes does not open another gate", engine:play("oven.out"), false)
	-- A yes does not last for ever: a forgotten wait cannot leave it open for next time.
	task.wait(SoundPlan.GATE_OPEN + 0.5)
	check("a yes runs out", engine:open("purchase"), false)
	check("and the celebration with it", engine:play("shop.bought"), false)
	-- Every celebration on the sheet is shut on a fresh engine.
	local cold = fresh()
	for name, cue in SoundPlan.CUES do
		if cue.class == "confirm" then
			check(name .. ": silent before any answer", cold:play(name), false)
		end
	end
end

------------------------------------------------------------------------------------------
-- An alert lowers the tools and the room, and lets them back.

do
	local engine, driver = fresh()
	engine:play("oven.ready")
	near("the tools dip 5 dB", SoundPlan.db(driver.busVolume.tool), -5, 1e-6)
	near("the room dips 6 dB", SoundPlan.db(driver.busVolume.room), -6, 1e-6)
	check("the alert's own bus is untouched", driver.busVolume.alert, 1)
	check("results are untouched", driver.busVolume.outcome, 1)
	task.wait(0.3)
	-- A second alert while the first holds: the dip stays until both are done.
	engine:play("oven.burnt")
	task.wait(0.35)
	near("still down under the second alert", SoundPlan.db(driver.busVolume.tool), -5, 1e-6)
	task.wait(0.3)
	check("the tools are back", driver.busVolume.tool, 1)
	check("the room is back", driver.busVolume.room, 1)
end

------------------------------------------------------------------------------------------
-- Stopping: a skipped screen takes its sounds with it.

do
	local engine, driver = fresh()
	driver.lengths.marimba = 3
	engine:play("summary.coins.done") -- two notes, the second 80 ms later
	engine:play("oven.ready")
	check("one note and the bell sound", #driver.plays, 2)
	engine:stop("summary")
	check("the summary's note is ended", driver.plays[1].stops, 1)
	near("with the stop's fade", driver.plays[1].fade, SoundPlan.STOP_FADE)
	check("the oven's bell is left alone", driver.plays[2].stops, 0)
	task.wait(0.2)
	check("the note still on its way never arrives", #driver.plays, 2)
	check("the summary is off the books", #engine.insts, 1)
	-- By cue name, and by family.
	engine:play("levelup.card.press")
	engine:stop("levelup")
	check("a family stops its members", driver.plays[3].stops, 1)
	engine:play("ui.press")
	engine:stop("ui.press", 0.2)
	check("a cue stops by its own name", driver.plays[4].stops, 1)
	near("with the fade asked for", driver.plays[4].fade, 0.2)
	-- An old call can be given a group to stop with.
	engine:play("voice.note", { group = "levelup" })
	engine:play("voice.note")
	engine:stop("levelup")
	check("an old call stops with its group", driver.plays[5].stops, 1)
	check("one without a group does not", driver.plays[6].stops, 0)
	-- Everything.
	engine:stop()
	check("stop with no key stops everything", engine:sounding(), 0)
	check("and clears the books", #engine.insts, 0)
	task.wait(5)
	for i, p in driver.plays do
		check("sound " .. i .. " was ended exactly once", p.stops, 1)
	end
end

------------------------------------------------------------------------------------------
-- The player's controls.

do
	local engine, driver = fresh()
	driver.lengths.vibes = 3
	engine:setVolume(0.5)
	near("half the slider is a quarter of the level", driver.masterVolume, 0.25)
	check("the engine remembers", engine:volume(), 0.5)
	engine:play("oven.ready")
	check("it still plays", #driver.plays, 1)
	engine:setMuted(true)
	check("mute silences the master", driver.masterVolume, 0)
	check("and ends what was sounding", driver.plays[1].stops, 1)
	check("a muted request is not played", engine:play("oven.ready"), false)
	check("counted as muted", dropped(engine, "oven.ready", "muted"), 1)
	check("the engine remembers", engine:muted(), true)
	engine:setMuted(false)
	near("unmuted: back at the slider's level", driver.masterVolume, 0.25)
	task.wait(1)
	check("and sound is back", engine:play("oven.ready"), true)
	engine:setVolume(0)
	check("a slider at nothing plays nothing", engine:play("ui.press"), false)
	engine:setVolume(9)
	check("the slider is held to its range", engine:volume(), 1)
end

local summary = string.format("sound engine checks: %d passed, %d failed", passed, #failures)
if #failures > 0 then
	error(summary .. "\n" .. table.concat(failures, "\n"))
end
return summary
