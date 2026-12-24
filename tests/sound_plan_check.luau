-- Checks for the cue sheet (SoundPlan, the sound overhaul's Phase 1, 24 Dec 2026): the sheet
-- has no problem it can find in itself, every cue says what it means and resolves to a bus
-- and its limits, reduced motion drops travel sounds and nothing else, a celebration waits
-- behind a gate, the oven's three calls can be told apart and only Ready rings its bell, a
-- run of coins is thinned, the old voices still read as they did, and the sheet's own checks
-- catch the mistakes they are there for. Run offline with tests/offline/run.py or from the
-- Studio command bar after a sync. Names and numbers only: whether any of it sounds right is
-- for Lawson to judge by ear.

local Client = game:GetService("StarterPlayer").StarterPlayerScripts.Client
local SoundPlan = require(Client.SoundPlan)
local NavPlan = require(Client.NavPlan)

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
	local ok = math.abs(got - want) <= (tol or 1e-6)
	check(name, ok, true)
	if not ok then
		table.insert(failures, string.format("  (%s: %.6f vs %.6f)", name, got, want))
	end
end

------------------------------------------------------------------------------------------
-- Levels.

near("full volume is 0 dB", SoundPlan.db(1), 0)
near("half is about -6 dB", SoundPlan.db(0.5), -6.0206, 1e-3)
near("-20 dB is a tenth", SoundPlan.linear(-20), 0.1)
check("nothing is silence", SoundPlan.linear(SoundPlan.db(0)), 0)
for _, x in { 0.13, 0.2, 0.3, 0.42, 0.45, 1 } do
	near("there and back " .. x, SoundPlan.linear(SoundPlan.db(x)), x)
end
check("the slider's top is full", SoundPlan.masterGain(1, false), 1)
check("the slider's bottom is silent", SoundPlan.masterGain(0, false), 0)
near("the slider's middle is -12 dB", SoundPlan.db(SoundPlan.masterGain(0.5, false)), -12.0412, 1e-3)
check("mute is silent whatever the slider says", SoundPlan.masterGain(1, true), 0)
check("a slider out of range is held", SoundPlan.masterGain(7, false), 1)
check("sound starts at full", SoundPlan.VOLUME_DEFAULT, 1)

------------------------------------------------------------------------------------------
-- The sheet finds nothing wrong with itself.

local problems = SoundPlan.problems()
check("the sheet has no problems", #problems, 0)
for _, problem in problems do
	table.insert(failures, "  sheet: " .. problem)
end

local cueCount = 0
for name, cue in SoundPlan.CUES do
	cueCount += 1
	local r = SoundPlan.resolve(name)
	check(name .. ": resolves", r ~= nil, true)
	if r then
		check(name .. ": plays on a bus", SoundPlan.BUSES[r.bus] ~= nil, true)
		check(name .. ": may sound", r.voices >= 1, true)
		check(name .. ": says what it means", type(cue.means) == "string" and #cue.means > 3, true)
		-- Reduced motion: only travel is dropped (Lawson: "Preserve meaningful audio when
		-- reduced motion is enabled").
		check(name .. ": reduced motion drops travel only", r.reduced == "drop", cue.class == "travel")
		-- A celebration of something the server decides waits for the yes (Lawson: "Avoid
		-- celebrating actions before server confirmation").
		if cue.class == "confirm" then
			check(name .. ": waits behind a gate", type(cue.gate), "string")
		else
			check(name .. ": has no gate", cue.gate, nil)
		end
	end
end
check("the sheet has cues", cueCount > 40, true)
check("an unknown cue resolves to nothing", SoundPlan.resolve("no.such.cue"), nil)

-- Every bus in the order exists, and the order is the ladder: the game's calls first.
check("six buses", #SoundPlan.BUS_ORDER, 6)
check("alerts come first", SoundPlan.BUS_ORDER[1], "alert")
for _, bus in SoundPlan.BUS_ORDER do
	check("bus " .. bus .. ": exists", SoundPlan.BUSES[bus] ~= nil, true)
	check("bus " .. bus .. ": fits in the total", SoundPlan.BUSES[bus].voices <= SoundPlan.VOICES_MAX, true)
end
-- Importance follows the ladder: an alert outranks a result, a result a tally, a tally a
-- press, a press air.
local C = SoundPlan.CLASSES
check("an alert outranks a confirmation", C.alert.priority > C.confirm.priority, true)
check("a confirmation outranks an outcome", C.confirm.priority > C.outcome.priority, true)
check("a refusal is as important as a confirmation", C.refuse.priority, C.confirm.priority)
check("an outcome outranks a tally", C.outcome.priority > C.count.priority, true)
check("a tally outranks a press", C.count.priority > C.touch.priority, true)
check("a press outranks air", C.touch.priority > C.travel.priority, true)
check("a full tally lets its oldest contact go", C.count.full, "steal")
check("a full alert makes room", C.alert.full, "steal")

-- The old hooks all lead to a cue.
for hook, target in SoundPlan.HOOK do
	if type(target) == "string" then
		check("hook " .. hook .. ": its cue exists", SoundPlan.CUES[target] ~= nil, true)
	else
		for key, name in target :: any do
			check("hook " .. hook .. "." .. key .. ": its cue exists", SoundPlan.CUES[name] ~= nil, true)
		end
		check("hook " .. hook .. ": has a fallback", (target :: any).other ~= nil, true)
	end
end

------------------------------------------------------------------------------------------
-- The old voices read as they did (Sounds.VOLUME, SPEED and OVER before the overhaul).

local OLD = {
	clink = { 0.45, 1, nil },
	note = { 0.3, 2, 0.7 },
	bell = { 0.2, 1, 1.1 },
	thump = { 0.42, 0.5, 0.55 },
	whoosh = { 0.32, 1, 0.4 }, -- 0.13 until the Lab's reading (24 Dec): lifted 8 dB
	tick = { 0.2, 1, NavPlan.T.clickOver },
	tab = { 0.3, 1, NavPlan.T.clickOver },
	screen = { 0.34, 1.25, NavPlan.T.swishOver }, -- 0.14 until then
}
for name, old in OLD do
	local voice = SoundPlan.VOICE[name]
	near("voice " .. name .. ": volume", SoundPlan.linear(voice.gain), old[1])
	check("voice " .. name .. ": speed", voice.pitch, old[2])
	check("voice " .. name .. ": over", voice.over, old[3])
end
local press = SoundPlan.CUES["ui.press"].layers[1]
near("a press is the tick at 0.7", SoundPlan.linear(press.gain), 0.2 * 0.7)
local layer = SoundPlan.voiceLayer("thump", 1.3, 0.5, 0.04)
near("a layer from a voice: volume", SoundPlan.linear(layer.gain), 0.42 * 0.5)
near("a layer from a voice: pitch", layer.pitch, 0.5 * 1.3)
check("a layer from a voice: delay", layer.at, 0.04)
check("a layer from a voice: over", layer.over, 0.55)
check("a tab does not click on top of its press", SoundPlan.CUES["ui.tab"].quiet[1], "ui.press")
check("the fade share is the nav's", SoundPlan.FADE_SHARE, NavPlan.T.soundFade)

------------------------------------------------------------------------------------------
-- The oven's calls: told apart by how many knocks, how high and how long, and only Ready
-- rings the bell.

local ready, overdone, burnt, warning = SoundPlan.CUES["oven.ready"], SoundPlan.CUES["oven.overdone"], SoundPlan.CUES["oven.burnt"], SoundPlan.CUES["oven.warning"]
for name, cue in { ready = ready, overdone = overdone, burnt = burnt, warning = warning } do
	check("oven " .. name .. ": is an alert", cue.class, "alert")
	check("oven " .. name .. ": stops with the oven", cue.group, "oven")
end
check("Ready is one sound", #ready.layers, 1)
check("Ready rings the bell", ready.layers[1].src, "vibes")
check("Ready hangs", (ready.layers[1].over :: number) >= 1, true)
check("Overdone is two knocks", #overdone.layers, 2)
check("Overdone's second knock comes after the first", overdone.layers[2].at > overdone.layers[1].at + 0.1, true)
check("Overdone does not ring", overdone.layers[1].src ~= "vibes" and overdone.layers[2].src ~= "vibes", true)
check("Overdone is short", SoundPlan.length(overdone.layers) <= 0.5, true)
check("Burnt does not ring", burnt.layers[1].src ~= "vibes", true)
check("Burnt starts at once", burnt.layers[1].at, 0)
check("Burnt is lower than Overdone", burnt.layers[1].pitch < overdone.layers[1].pitch, true)
check("Burnt stops dead", SoundPlan.length(burnt.layers) <= 0.3, true)
check("the warning is a dry double tick", #warning.layers == 2 and warning.layers[1].src == "click" and warning.layers[2].src == "click", true)
check("the warning gives way to a call", (SoundPlan.resolve("oven.warning") :: any).priority < (SoundPlan.resolve("oven.ready") :: any).priority, true)
for _, cue in { ready, overdone, burnt } do
	check("an oven call lowers the tools", (cue.duck :: any).tool < 0, true)
	check("an oven call lowers the room", (cue.duck :: any).room < 0, true)
end
-- No other cue rings the bell at Ready's pitch, in any layer of any size.
local bell = ready.layers[1]
for name, cue in SoundPlan.CUES do
	if name ~= "oven.ready" and string.sub(name, 1, 6) ~= "voice." then
		local lists = { cue.layers }
		for _, list in cue.tiers or {} do
			table.insert(lists, list)
		end
		for _, list in cue.variants or {} do
			table.insert(lists, list)
		end
		local rings = false
		for _, list in lists do
			for _, l in list do
				if l.src == bell.src and math.abs(l.pitch - bell.pitch) < 0.05 then
					rings = true
				end
			end
		end
		check(name .. ": does not ring the Ready bell", rings, false)
	end
end
check("a purchase waits for the server", SoundPlan.CUES["shop.bought"].gate, "purchase")
check("taking a pizza out waits for the server", SoundPlan.CUES["oven.out"].gate, "takeOut")

------------------------------------------------------------------------------------------
-- Runs: a position in a run is a pitch, a tally climbs by itself, coins are thinned.

local cut = SoundPlan.CUES["cut.made"]
check("no step, no change", SoundPlan.stepPitch(cut, nil), 1)
check("first cut", SoundPlan.stepPitch(cut, 1), 1)
check("second cut", SoundPlan.stepPitch(cut, 2), 9 / 8)
check("a scale holds its last note", SoundPlan.stepPitch(cut, 9), 3 / 2)
check("a step below one is the first", SoundPlan.stepPitch(cut, 0), 1)
local guest = SoundPlan.CUES["summary.guest"]
check("guests climb", SoundPlan.stepPitch(guest, 2) > SoundPlan.stepPitch(guest, 1), true)
check("guests start again after the scale", SoundPlan.stepPitch(guest, #(guest.scale :: any) + 1), SoundPlan.stepPitch(guest, 1))
local deal = SoundPlan.CUES["shop.deal"]
near("a rise adds a share per step", SoundPlan.stepPitch(deal, 3), 1 + 0.12 * 2)
local part = SoundPlan.CUES["grade.part"]
near("the grade's parts climb as before: first", part.layers[1].pitch * SoundPlan.stepPitch(part, 1), 1.25)
near("the grade's parts climb as before: third", part.layers[1].pitch * SoundPlan.stepPitch(part, 3), 1.35)

local coinClimb = SoundPlan.CUES["summary.coin"].climb :: any
check("the first coin is plain", SoundPlan.climbPitch(coinClimb, 1), 1)
near("each coin that sounds is 3 % higher", SoundPlan.climbPitch(coinClimb, 2), 1.03)
near("the climb stops at four", SoundPlan.climbPitch(coinClimb, 9), 1.09)
local xpClimb = SoundPlan.CUES["summary.xp.tick"].climb :: any
check("the XP holds a note for three ticks", SoundPlan.climbPitch(xpClimb, 3), 1)
check("then moves on", SoundPlan.climbPitch(xpClimb, 4), 9 / 8)
check("and stays on the last", SoundPlan.climbPitch(xpClimb, 99), 2)

for _, name in { "summary.coin", "grade.coin", "shop.coin", "coin" } do
	local cue = SoundPlan.CUES[name]
	check(name .. ": is a tally", cue.class, "count")
	check(name .. ": at most one contact every 150 ms", cue.gap, 0.15)
	check(name .. ": the last coin still sounds", (cue.closing :: number) > 0 and (cue.closing :: number) < 0.15, true)
end
-- Twelve coins landing 55 ms apart: five contacts, the last coin among them.
do
	local cue = SoundPlan.CUES["summary.coin"]
	local last, sounded, lastSounded = -math.huge, 0, 0
	for n = 1, 12 do
		local t = (n - 1) * 0.055
		local since = t - last
		if since >= (cue.gap :: number) or (n == 12 and since >= (cue.closing :: number)) then
			sounded += 1
			last = t
			lastSounded = n
		end
	end
	check("twelve coins make five contacts", sounded, 5)
	check("the last coin is one of them", lastSounded, 12)
end

------------------------------------------------------------------------------------------
-- Tiers and variants.

local hit = SoundPlan.CUES["grade.hit"]
local plain = SoundPlan.pick(hit, 1, nil, 0)
local crown = SoundPlan.pick(hit, 4, nil, 0)
check("a plain grade is one knock", #plain, 1)
check("a crown is the fullest", #crown > #plain, true)
check("a tier past the end is the last", SoundPlan.pick(hit, 99, nil, 0), crown)
check("a tier before the start is the first", SoundPlan.pick(hit, -3, nil, 0), plain)
check("no tier asked: the cue's own", SoundPlan.pick(hit, nil, nil, 0), hit.layers)
check("each bigger grade is at least as full", #SoundPlan.pick(hit, 2, nil, 0) <= #SoundPlan.pick(hit, 3, nil, 0), true)
do
	-- Variants never repeat: with three, whatever the roll, the pick differs from the last.
	local cue: any = { means = "test", class = "touch", layers = {}, variants = { { "a" }, { "b" }, { "c" } } }
	local same = 0
	for last = 1, 3 do
		for step = 0, 9 do
			local _, i = SoundPlan.pick(cue, nil, last, step / 10)
			if i == last then
				same += 1
			end
			check("a variant is one of the three", i >= 1 and i <= 3, true)
		end
	end
	check("a variant never plays twice running", same, 0)
	local seen = {}
	for step = 0, 9 do
		local _, i = SoundPlan.pick(cue, nil, nil, step / 10)
		seen[i] = true
	end
	check("the first pick can be any of them", seen[1] and seen[2] and seen[3], true)
	local _, only = SoundPlan.pick({ means = "t", class = "touch", layers = {}, variants = { { "a" } } } :: any, nil, 1, 0.5)
	check("one variant is always that one", only, 1)
end

------------------------------------------------------------------------------------------
-- Lengths and levels of a cue.

check("a cue's length is its last layer's end", SoundPlan.length(SoundPlan.CUES["summary.coins.done"].layers), 0.08 + 0.7)
check("an unmeasured layer counts the stand-in", SoundPlan.length(SoundPlan.CUES["summary.coin"].layers, 0.4), 0.4)
check("a silent cue has no level", SoundPlan.loudest(SoundPlan.CUES["receipt.stamp"].layers), nil)
near("the loudest layer", SoundPlan.loudest(SoundPlan.CUES["make.excellent"].layers) :: number, SoundPlan.db(0.42 * 0.5))

------------------------------------------------------------------------------------------
-- Reduced motion on Shift Complete: the outcomes, in order, nothing travelling.

do
	local run = SoundPlan.reducedSummary({ coins = 33, xp = 27, levelled = true })
	check("reduced summary: four outcomes", #run, 4)
	check("reduced summary: the card first", run[1].cue, "summary.panel")
	check("reduced summary: at once", run[1].at, 0)
	check("reduced summary: then the coins", run[2].cue, "summary.coins.done")
	check("reduced summary: then the XP", run[3].cue, "summary.xp.done")
	check("reduced summary: the new level last", run[4].cue, "summary.rank")
	for i, beat in run do
		local r = SoundPlan.resolve(beat.cue)
		check("reduced summary: beat " .. i .. " is kept under reduced motion", r ~= nil and r.reduced == "keep", true)
		if i > 1 then
			check("reduced summary: beat " .. i .. " has room", beat.at - run[i - 1].at >= 0.3, true)
		end
	end
	check("reduced summary: over within 1.2 s", run[4].at <= 1.2, true)
	local bare = SoundPlan.reducedSummary({ coins = 0, xp = 0, levelled = false })
	check("reduced summary: nothing earned is the card alone", #bare, 1)
	local noLevel = SoundPlan.reducedSummary({ coins = 5, xp = 3, levelled = false })
	check("reduced summary: no new level, no rank", #noLevel, 3)
end

------------------------------------------------------------------------------------------
-- The sheet's own checks catch what they are there for.

local function problemsWith(name: string, cue: any): { string }
	SoundPlan.CUES[name] = cue
	local found = SoundPlan.problems()
	SoundPlan.CUES[name] = nil
	return found
end
local function mentions(list: { string }, name: string): boolean
	for _, line in list do
		if string.find(line, name, 1, true) then
			return true
		end
	end
	return false
end
local v = SoundPlan.voiceLayer
check("caught: a celebration with no gate", mentions(problemsWith("test.bad", { means = "test", class = "confirm", layers = { v("note") } }), "test.bad"), true)
check("caught: a gate on something else", mentions(problemsWith("test.bad", { means = "test", class = "touch", gate = "x", layers = { v("tick") } }), "test.bad"), true)
check("caught: travel kept under reduced motion", mentions(problemsWith("test.bad", { means = "test", class = "travel", reduced = "keep", layers = { v("whoosh") } }), "test.bad"), true)
check("caught: an outcome dropped under reduced motion", mentions(problemsWith("test.bad", { means = "test", class = "outcome", reduced = "drop", layers = { v("note") } }), "test.bad"), true)
check("caught: an unknown class", mentions(problemsWith("test.bad", { means = "test", class = "fanfare", layers = {} }), "test.bad"), true)
check("caught: an unknown recording", mentions(problemsWith("test.bad", { means = "test", class = "touch", layers = { { src = "kazoo", gain = -6, pitch = 1, at = 0 } } }), "test.bad"), true)
check("caught: a cue that says nothing of what it means", mentions(problemsWith("test.bad", { means = "", class = "touch", layers = { v("tick") } }), "test.bad"), true)
check("caught: louder than the recording", mentions(problemsWith("test.bad", { means = "test", class = "touch", layers = { { src = "click", gain = 3, pitch = 1, at = 0 } } }), "test.bad"), true)
check("caught: a cue lowering its own bus", mentions(problemsWith("test.bad", { means = "test", class = "alert", layers = { v("tick", 3) }, duck = { alert = -3 } }), "test.bad"), true)
check("caught: the Ready bell rung elsewhere", mentions(problemsWith("test.bad", { means = "test", class = "outcome", layers = { v("thump"), v("bell", 1.5, 0.5) } }), "test.bad"), true)
check("caught: a second alert with Ready's sound", mentions(problemsWith("test.bad", { means = "test", class = "alert", layers = { v("bell", 1.5, 0.3) } }), "test.bad"), true)
check("and the sheet is clean again", #SoundPlan.problems(), 0)

------------------------------------------------------------------------------------------
-- The player's own control: whole steps, a mute that keeps its volume, a slider that lifts it.
do
	check("the slider's left end is 0", SoundPlan.volumePercent(0), 0)
	check("its right end is 100", SoundPlan.volumePercent(1), 100)
	check("it moves in steps of 5: 0.52", SoundPlan.volumePercent(0.52), 50)
	check("it moves in steps of 5: 0.53", SoundPlan.volumePercent(0.53), 55)
	check("left of the slider is 0", SoundPlan.volumePercent(-0.4), 0)
	check("right of the slider is 100", SoundPlan.volumePercent(1.7), 100)
	check("a place that is not a number is 0", SoundPlan.volumePercent(0 / 0), 0)
	check("words: a volume", SoundPlan.volumeText({ volume = 70, muted = false }), "70%")
	check("words: nothing", SoundPlan.volumeText({ volume = 0, muted = false }), "Off")
	check("words: muted", SoundPlan.volumeText({ volume = 70, muted = true }), "Muted")
	check("the button mutes", SoundPlan.muteText({ volume = 70, muted = false }), "Mute")
	check("the button unmutes", SoundPlan.muteText({ volume = 70, muted = true }), "Unmute")
	local muted = SoundPlan.muteToggled({ volume = 70, muted = false })
	check("muting keeps the volume", muted.volume, 70)
	check("muting mutes", muted.muted, true)
	check("unmuting brings the volume back", SoundPlan.muteToggled(muted).volume, 70)
	check("unmuting unmutes", SoundPlan.muteToggled(muted).muted, false)
	local slid = SoundPlan.slid(muted, 0.4)
	check("moving the slider sets the volume", slid.volume, 40)
	check("and lifts the mute", slid.muted, false)
	local c = SoundPlan.controlOf(SoundPlan.VOLUME_DEFAULT, false)
	check("the game starts at full volume", c.volume, 100)
	check("and not muted", c.muted, false)
	check("a share becomes a whole percent", SoundPlan.controlOf(0.349, true).volume, 35)
	check("full volume is the recordings' own level", SoundPlan.masterGain(1, false), 1)
	near("half the slider is a quarter of the level", SoundPlan.masterGain(0.5, false), 0.25)
	check("a mute is silence", SoundPlan.masterGain(1, true), 0)
	check("the control has a sample", SoundPlan.CUES["ui.volume"] ~= nil, true)
end

------------------------------------------------------------------------------------------
-- The counter's restoration has its seven sounds under names, each as its own branch plays
-- it today (RestorePlan.CUE on the counter's branch: voice, pitch, share of the voice).
do
	local today = {
		grab = { "tick", 0.7, 0.5 },
		popA = { "tick", 1.25, 0.55 },
		popB = { "tick", 1.5, 0.6 },
		clack = { "thump", 1.4, 0.45 },
		press = { "tick", 0.6, 0.35 },
		clean = { "note", 3 / 2, 0.4 },
		squeaky = { "note", 2, 0.5 },
	}
	for name, was in today do
		local cue = SoundPlan.CUES["restore." .. name]
		check("restoration cue exists: " .. name, cue ~= nil, true)
		if cue then
			local want = SoundPlan.voiceLayer(was[1], was[2], was[3])
			local got = cue.layers[1]
			check("restoration " .. name .. ": one layer", #cue.layers, 1)
			check("restoration " .. name .. ": same recording", got.src, want.src)
			check("restoration " .. name .. ": same pitch", math.abs(got.pitch - want.pitch) < 1e-9, true)
			check("restoration " .. name .. ": same level", math.abs(got.gain - want.gain) < 1e-9, true)
			check("restoration " .. name .. ": ends with its screen", cue.group, "restore")
			check("restoration " .. name .. ": waits for nothing", cue.gate, nil)
		end
	end
	-- A cabinet's own note is an eighth higher for each one finished before it, as the
	-- counter's branch plays it (pitch * (1 + 0.125 * (done - 1))), and the three may ring
	-- over each other.
	local clean = SoundPlan.CUES["restore.clean"]
	for done = 1, 3 do
		check("restoration clean: cabinet " .. done, math.abs(SoundPlan.stepPitch(clean, done) - (1 + 0.125 * (done - 1))) < 1e-9, true)
	end
	check("restoration clean: three ring together", clean.voices, 3)
	check("restoration squeaky: no run", SoundPlan.stepPitch(SoundPlan.CUES["restore.squeaky"], 3), 1)
end

------------------------------------------------------------------------------------------
-- What the Sound Lab read in Studio on 24 Dec 2026 is in the sheet, and the sheet acts on it.
do
	local S = SoundPlan.SOURCES
	for src, source in S do
		check(src .. ": its peak is measured", type(source.peak) == "number" and source.peak <= 0, true)
		if source.lead then
			check(src .. ": a lead-in for every candidate", #source.lead, #source.ids)
		end
	end
	-- The click begins to sound 0.119 s into its file and has rung out by 0.165 s: it is
	-- started just before, and all of it lies inside the 80 ms its slot allows, before the
	-- fade over the slot's tail. (Before: played from the head, ended at 80 ms, never heard.)
	local lead = SoundPlan.lead("click", 1)
	check("the click starts just before its first sound", lead > 0.10 and lead <= 0.119, true)
	local over = SoundPlan.VOICE.tick.over :: number
	check("it was over before it began, played from the head", over < 0.119, true)
	check("its sound now ends before the slot's fade", (0.165 - lead) <= over * (1 - SoundPlan.FADE_SHARE) + 0.002, true)
	check("the second click candidate has its own", SoundPlan.lead("click", 3) > 0.03 and SoundPlan.lead("click", 3) <= 0.049, true)
	check("the swoosh starts just before its first sound", SoundPlan.lead("swoosh", 1) > 0.12 and SoundPlan.lead("swoosh", 1) <= 0.152, true)
	check("a recording that sounds at once has none", SoundPlan.lead("coin", 1), 0)
	check("nor the marimba", SoundPlan.lead("marimba", 1), 0)
	check("an unknown slot has none", SoundPlan.lead("nothing", 1), 0)
	check("an unknown candidate has none", SoundPlan.lead("click", 9), 0)

	-- As heard: the recording's own peak plus the layer's gain.
	local function heard(layer: any): number
		return (S[layer.src].peak :: number) + layer.gain
	end
	local ready, knock = SoundPlan.CUES["oven.ready"].layers[1], SoundPlan.CUES["oven.overdone"].layers[1]
	check("Ready is no longer far under the other calls", heard(knock) - heard(ready) <= 4, true)
	check("nor above them", heard(ready) <= heard(knock), true)
	check("the warning's clicks are as loud as a tab's click or louder", heard(SoundPlan.CUES["oven.warning"].layers[1]) >= heard(SoundPlan.CUES["ui.tab"].layers[1]) - 0.5, true)
	check("taking a pizza out can be heard", heard(SoundPlan.CUES["oven.out"].layers[1]) >= -26, true)
	local air, press = SoundPlan.voiceLayer("whoosh"), SoundPlan.CUES["ui.press"].layers[1]
	check("air is no louder than a button press", heard(air) <= heard(press), true)
	check("and within 6 dB of one", heard(press) - heard(air) <= 6, true)
	-- Nothing in the sheet asks for more than a recording's full volume.
	local over0 = 0
	for _, cue in SoundPlan.CUES do
		for _, layer in cue.layers do
			if layer.gain > 0 then
				over0 += 1
			end
		end
	end
	check("no layer above full volume", over0, 0)
end

local summary = string.format("sound plan checks: %d passed, %d failed", passed, #failures)
if #failures > 0 then
	error(summary .. "\n" .. table.concat(failures, "\n"))
end
return summary
