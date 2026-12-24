-- Checks for the Studio-only sound tools (SoundLab, sound overhaul Phase 1): the parts that
-- need no Studio. A name with what the moment knows is read as the game needs it; the Booth
-- has a row for every cue, one per tier, and knows how long a run is; a recording's numbers
-- are worked out as the report says; and playing by name goes through the engine, opens a
-- gate first and says why a cue did not sound. The Booth's own screen, the keys and the
-- measuring of real recordings are Studio's to check. Run offline with tests/offline/run.py.

local Client = game:GetService("StarterPlayer").StarterPlayerScripts.Client
local SoundPlan = require(Client.SoundPlan)
local SoundEngine = require(Client.SoundEngine)
local SoundLab = require(Client.SoundLab)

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

------------------------------------------------------------------------------------------
-- A name, with what the moment knows.
do
	local name, opts = SoundLab.parse("oven.ready")
	check("a bare name", name, "oven.ready")
	check("with nothing else", next(opts), nil)
	name, opts = SoundLab.parse("cut.made step=3")
	check("a step: name", name, "cut.made")
	check("a step: value", opts.step, 3)
	name, opts = SoundLab.parse("  grade.hit   tier=4  step=2 ")
	check("spaces do not matter: name", name, "grade.hit")
	check("spaces do not matter: tier", opts.tier, 4)
	check("spaces do not matter: step", opts.step, 2)
	name, opts = SoundLab.parse("ui.press gain=-6.5")
	check("a negative number", opts.gain, -6.5)
	name, opts = SoundLab.parse("ui.press loud step=two =3")
	check("words that are not key=number are left out: name", name, "ui.press")
	check("words that are not key=number are left out", next(opts), nil)
	check("nothing to play", (SoundLab.parse("")), nil)
	check("only spaces", (SoundLab.parse("   ")), nil)
	check("not text", (SoundLab.parse(nil)), nil)
	check("not text: a number", (SoundLab.parse(12)), nil)
end

------------------------------------------------------------------------------------------
-- The Booth's rows.
do
	local rows = SoundLab.rows()
	local byName: { [string]: number } = {}
	local sorted = true
	for i, row in rows do
		byName[row.name] = (byName[row.name] or 0) + 1
		if i > 1 and rows[i - 1].name > row.name then
			sorted = false
		end
		if type(row.means) ~= "string" or row.means == "" then
			check("row says what it means: " .. row.label, false, true)
		end
	end
	check("rows are in the order of their names", sorted, true)
	local missing, wrong = 0, 0
	for name, cue in SoundPlan.CUES do
		local want = if cue.tiers then #cue.tiers else 1
		if not byName[name] then
			missing += 1
		elseif byName[name] ~= want then
			wrong += 1
		end
	end
	check("every cue has its row", missing, 0)
	check("a cue in tiers has a row for each", wrong, 0)
	check("the grade lands in four sizes", byName["grade.hit"], 4)
	local function rowOf(name: string): any
		for _, row in rows do
			if row.name == name then
				return row
			end
		end
		return nil
	end
	check("a scale's run is its length", rowOf("cut.made").run, #(SoundPlan.CUES["cut.made"].scale :: any))
	check("a rising run has the Booth's own length", rowOf("shop.deal").run, SoundLab.RUN)
	check("a single sound has no run", rowOf("oven.ready").run, nil)
	check("a tier's label says so", rowOf("grade.hit").label, "grade.hit  (tier 1)")
end

------------------------------------------------------------------------------------------
-- A recording's numbers.
do
	-- One second in ten points: silence, a knock at full scale, a ring dying away.
	local wave = { 0, 0, 1, -0.5, 0.25, -0.12, 0.05, 0.02, 0, 0 }
	local r = SoundLab.read(wave, 1) :: any
	check("points", r.points, 10)
	check("peak", r.peak, 1)
	near("average", r.rms, math.sqrt((1 + 0.25 + 0.0625 + 0.0144 + 0.0025 + 0.0004) / 10))
	near("starts at the first point within 20 dB of the peak", r.starts, 0.2)
	near("rings to the last such point", r.rings, 0.6)
	local quiet = SoundLab.read({ 0, 0, 0 }, 0.5) :: any
	check("silence: peak", quiet.peak, 0)
	check("silence: rings", quiet.rings, 0)
	check("nothing to read", SoundLab.read({}, 1), nil)
	check("no length", SoundLab.read({ 0.5 }, 0), nil)
	check("not a wave", SoundLab.read(nil, 1), nil)
	check("full scale is 0 dB", SoundLab.db(1), "0.0 dB")
	check("half is 6 dB down", SoundLab.db(0.5), "-6.0 dB")
	check("nothing is silent", SoundLab.db(0), "silent")
	check("a short recording keeps enough points", SoundLab.points(0.05), SoundLab.POINTS_MIN)
	check("a second is read at 2000 points", SoundLab.points(1), 2000)
	check("a long one is capped", SoundLab.points(30), SoundLab.POINTS_MAX)
	local line = SoundLab.line("coin", "rbxassetid://1", 1, r, nil)
	check("the line names the slot", string.find(line, "coin", 1, true) ~= nil, true)
	check("the line gives the peak", string.find(line, "peak 0.0 dB", 1, true) ~= nil, true)
	check("the line gives the length", string.find(line, "length 1.000 s", 1, true) ~= nil, true)
	local bad = SoundLab.line("coin", "rbxassetid://1", nil, nil, "did not load")
	check("a recording that did not load says so", string.find(bad, "did not load", 1, true) ~= nil, true)
	check("a recording with no reading says so", string.find(SoundLab.line("coin", "x", 1, nil, nil), "could not be read", 1, true) ~= nil, true)
end

------------------------------------------------------------------------------------------
-- Playing by name goes through the engine.
do
	local plays = {}
	local driver: any = { name = "stand-in" }
	function driver.load() end
	function driver.ready(): boolean
		return true
	end
	function driver.length(): number?
		return 1
	end
	function driver.play(src: string, bus: string, volume: number, speed: number): any?
		local voice = { src = src, bus = bus, volume = volume, speed = speed }
		table.insert(plays, voice)
		return voice
	end
	function driver.stop() end
	function driver.bus() end
	function driver.master() end
	local engine = SoundEngine.new({ driver = driver, reduced = function()
		return false
	end })
	engine:start()

	check("a cue plays", SoundLab.play(engine, "oven.ready"), "oven.ready: played")
	check("and reached the driver", #plays > 0, true)
	check("an unknown name says so", SoundLab.play(engine, "oven.nothing"), "oven.nothing: no such cue")
	-- A cue behind a gate: shut in the game until the server's yes; the Booth opens it.
	check("the gate is shut to the game", engine:play("shop.bought"), false)
	check("the Booth opens it", SoundLab.play(engine, "shop.bought"), "shop.bought: played")
	check("and leaves it shut to the game", engine:play("shop.bought"), false)
	-- A gate the server has opened stays as the game left it.
	engine:settle("purchase", true)
	SoundLab.play(engine, "shop.bought")
	check("a gate the server opened stays open", engine:open("purchase"), true)
	engine:wait("purchase")
	-- A tier and a step reach the engine (once the purchase's own later layers are out).
	task.wait(2)
	local before = #plays
	check("a tier plays", SoundLab.play(engine, "grade.hit", { tier = 4 }), "grade.hit: played")
	-- Its later layers come in a moment after the knock.
	task.wait(0.2)
	check("the biggest landing has the most layers", #plays - before, #(SoundPlan.CUES["grade.hit"].tiers :: any)[4])
	before = #plays
	SoundLab.play(engine, "cut.made", { step = 3 })
	near("a step sets the pitch", plays[before + 1].speed, (SoundPlan.CUES["cut.made"].scale :: any)[3] * SoundPlan.CUES["cut.made"].layers[1].pitch)
	-- Why a cue did not sound.
	engine:setMuted(true)
	check("muted: said so", SoundLab.play(engine, "oven.ready"), "oven.ready: not played (muted)")
	engine:setMuted(false)
	SoundLab.play(engine, "summary.coin")
	check("thinned coins: said so", SoundLab.play(engine, "summary.coin"), "summary.coin: not played (gap)")
end

local summary = string.format("sound lab checks: %d passed, %d failed", passed, #failures)
if #failures > 0 then
	error(summary .. "\n" .. table.concat(failures, "\n"))
end
return summary
