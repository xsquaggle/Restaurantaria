--!strict
-- Plays SoundPlan's cues (sound overhaul, Phase 1, 24 Dec 2026). The engine owns everything
-- that is not a recording: which request is played and which is not, how many sounds a cue
-- and a bus may carry at once and which one gives way, the gates a celebration waits behind,
-- one bus dipping under another, the master volume and mute, and stopping a screen's sounds
-- when the screen is skipped. It keeps count of every request, so the Studio log can say what
-- was asked, played, missing or not played, and why.
--
-- It never touches an instance: recordings are played through a DRIVER (SoundDriver has the
-- two real ones). The clock, the timer, the random numbers and the reduced-motion switch are
-- handed in as well, so the offline checks run the real engine on a stand-in driver and the
-- mock's clock.
--
-- A request that is not played is never an error and never waits: sound must not hold up or
-- break the game. Why each one was not played is counted under one of these words:
--   unknown  no such cue                 muted    the player has sound off
--   reduced  travel, and reduced motion  gate     a celebration before its confirmation
--   quiet    kept quiet by another cue   gap      too soon after the last one
--   full     the cue is full and drops   silent   the cue has no sound chosen yet
--   missing  the recording has not loaded
--   bus      the bus is full of more important sounds
--   failed   the driver could not play it

local SoundPlan = require(script.Parent.SoundPlan)

local SoundEngine = {}
SoundEngine.__index = SoundEngine

export type Driver = {
	name: string,
	-- Starts loading a slot's candidates; `pool` copies may sound at once.
	load: (src: string, ids: { string }, pool: number) -> (),
	ready: (src: string) -> boolean,
	-- Seconds of the recording that will be played (nil while unknown).
	length: (src: string) -> number?,
	-- Starts a recording now and returns a handle, or nil when it cannot.
	play: (src: string, bus: string, volume: number, speed: number, from: number?, to: number?) -> any?,
	-- Ends a sound, fading over `fade` seconds (0: at once). Called once for every handle.
	stop: (voice: any, fade: number) -> (),
	bus: (bus: string, volume: number, fade: number) -> (),
	master: (volume: number, fade: number) -> (),
	-- Which candidate a slot is playing and through what, for the log.
	describe: ((src: string) -> string)?,
}

export type Config = {
	driver: Driver,
	now: (() -> number)?,
	delay: ((number, () -> ()) -> ())?,
	reduced: (() -> boolean)?,
	random: (() -> number)?,
}

-- What a screen may say about one request: `step` of `of` in a run, the `tier` of the moment,
-- a `pitch` and a `gain` (dB) on top of the sheet's, a delay `at`, and the `group` it stops
-- with when that is not the cue's own.
export type Opts = { gain: number?, pitch: number?, at: number?, step: number?, of: number?, tier: number?, group: string? }

type Resolved = SoundPlan.Resolved
type Inst = { name: string, group: string?, started: number, cancelled: boolean, voices: { any }, pending: number, r: Resolved }
type Voice = { inst: Inst, handle: any, bus: string, priority: number, started: number, alive: boolean }
type Stat = { asked: number, played: number, dropped: { [string]: number } }

-- The length assumed for a recording whose own is not known yet.
local UNKNOWN_LENGTH = 2
-- Past a recording's own end before it is taken off the books, so a tail is never cut.
local TAIL = 0.05

function SoundEngine.new(config: Config)
	local self = setmetatable({}, SoundEngine)
	self.driver = config.driver
	self.now = config.now or os.clock
	self.delay = config.delay or function(t: number, f: () -> ())
		task.delay(t, f)
	end
	self.reduced = config.reduced or function(): boolean
		return false
	end
	self.random = config.random or math.random
	self.insts = {} :: { Inst }
	self.voices = {} :: { Voice }
	self.lastStart = {} :: { [string]: number }
	self.lastVariant = {} :: { [string]: number }
	self.climbs = {} :: { [string]: { count: number, at: number } }
	self.gates = {} :: { [string]: number }
	self.faulted = false
	self.ducks = {} :: { [string]: { { depth: number } } }
	self.stats = {} :: { [string]: Stat }
	self.recent = {} :: { string }
	self.volumeNow = SoundPlan.VOLUME_DEFAULT
	self.mutedNow = false
	self.started = false
	return self
end

export type Engine = typeof(SoundEngine.new({ driver = (nil :: any) :: Driver }))

-- Starts every recording loading and sets the mixer to the sheet's levels.
function SoundEngine.start(self: Engine)
	if self.started then
		return
	end
	self.started = true
	for name, source in SoundPlan.SOURCES do
		self.driver.load(name, source.ids, source.pool or 4)
	end
	for _, bus in SoundPlan.BUS_ORDER do
		self.driver.bus(bus, SoundPlan.linear(SoundPlan.BUSES[bus].level), 0)
	end
	self.driver.master(SoundPlan.masterGain(self.volumeNow, self.mutedNow), 0)
end

------------------------------------------------------------------------------------------
-- The books.

local function statOf(self: Engine, name: string): Stat
	local stat = self.stats[name]
	if not stat then
		stat = { asked = 0, played = 0, dropped = {} }
		self.stats[name] = stat
	end
	return stat
end

local function remember(self: Engine, name: string, what: string)
	table.insert(self.recent, string.format("%.3f %s %s", self.now(), name, what))
	if #self.recent > 300 then
		table.remove(self.recent, 1)
	end
end

local function drop(self: Engine, name: string, why: string): boolean
	local stat = statOf(self, name)
	stat.dropped[why] = (stat.dropped[why] or 0) + 1
	remember(self, name, "not played: " .. why)
	return false
end

-- An instance of a cue leaves the books once nothing of it is pending or sounding.
local function settleInst(self: Engine, inst: Inst)
	if inst.pending > 0 and not inst.cancelled then
		return
	end
	for _, voice in inst.voices do
		if voice.alive then
			return
		end
	end
	local i = table.find(self.insts, inst)
	if i then
		table.remove(self.insts, i)
	end
end

local function endVoice(self: Engine, voice: Voice, fade: number)
	if not voice.alive then
		return
	end
	voice.alive = false
	local i = table.find(self.voices, voice)
	if i then
		table.remove(self.voices, i)
	end
	self.driver.stop(voice.handle, fade)
	settleInst(self, voice.inst)
end

local function stopInst(self: Engine, inst: Inst, fade: number)
	inst.cancelled = true
	for _, voice in table.clone(inst.voices) do
		endVoice(self, voice, fade)
	end
	settleInst(self, inst)
end

-- The sound that gives way first: the least important, then the oldest.
local function victim(list: { Voice }, bus: string?): Voice?
	local found: Voice? = nil
	for _, voice in list do
		if bus == nil or voice.bus == bus then
			if not found or voice.priority < found.priority or (voice.priority == found.priority and voice.started < found.started) then
				found = voice
			end
		end
	end
	return found
end

-- Makes room for one more sound on a bus and overall. False: everything sounding there is
-- more important than the newcomer.
local function makeRoom(self: Engine, bus: string, priority: number): boolean
	local onBus = 0
	for _, voice in self.voices do
		if voice.bus == bus then
			onBus += 1
		end
	end
	if onBus >= SoundPlan.BUSES[bus].voices then
		local v = victim(self.voices, bus)
		if not v or v.priority > priority then
			return false
		end
		endVoice(self, v, SoundPlan.STEAL_FADE)
	end
	if #self.voices >= SoundPlan.VOICES_MAX then
		local v = victim(self.voices, nil)
		if not v or v.priority > priority then
			return false
		end
		endVoice(self, v, SoundPlan.STEAL_FADE)
	end
	return true
end

local function applyBus(self: Engine, bus: string, fade: number)
	local level = SoundPlan.BUSES[bus].level
	local deepest = 0
	for _, duck in self.ducks[bus] or {} do
		deepest = math.min(deepest, duck.depth)
	end
	self.driver.bus(bus, SoundPlan.linear(level + deepest), fade)
end

local function startLayer(self: Engine, inst: Inst, layer: SoundPlan.Layer, pitch: number, gain: number)
	inst.pending -= 1
	if inst.cancelled then
		settleInst(self, inst)
		return
	end
	local name, r = inst.name, inst.r
	if not self.driver.ready(layer.src) then
		drop(self, name, "missing")
		settleInst(self, inst)
		return
	end
	if not makeRoom(self, r.bus, r.priority) then
		drop(self, name, "bus")
		settleInst(self, inst)
		return
	end
	local db = layer.gain + gain
	if layer.swing then
		db += (self.random() * 2 - 1) * layer.swing
	end
	local speed = layer.pitch * pitch
	if layer.bend then
		speed *= 1 + (self.random() * 2 - 1) * layer.bend
	end
	speed = math.clamp(speed, 0.05, 20)
	-- Where its sound begins: the layer's own `from`, or past the silence at the head of the
	-- recording that loaded (SoundPlan.SOURCES `lead`), so it is heard when it is asked for.
	local from = layer.from or (if self.driver.lead then self.driver.lead(layer.src) else 0)
	-- Never above a recording's full volume: louder is the mixer's job, not a cue's. A driver
	-- that throws is counted and named once, never the caller's error: sound must not stop a
	-- button from doing its work.
	local played, handle = pcall(self.driver.play, layer.src, r.bus, SoundPlan.linear(math.min(db, 0)), speed, if from > 0 then from else nil, layer.to)
	if not played then
		if not self.faulted then
			self.faulted = true
			warn("[Sound] the driver could not play " .. tostring(layer.src) .. ": " .. tostring(handle))
		end
		handle = nil
	end
	if handle == nil then
		drop(self, name, "failed")
		settleInst(self, inst)
		return
	end
	local length = self.driver.length(layer.src) or UNKNOWN_LENGTH
	local to = math.min(layer.to or length, length)
	local natural = math.max(0.01, (to - from) / speed)
	local voice: Voice = { inst = inst, handle = handle, bus = r.bus, priority = r.priority, started = self.now(), alive = true }
	table.insert(inst.voices, voice)
	table.insert(self.voices, voice)
	local over = layer.over
	if over and over < natural then
		-- The slot ends its sound itself: a fade over the tail, done by the limit.
		local fade = over * SoundPlan.FADE_SHARE
		self.delay(over - fade, function()
			endVoice(self, voice, fade)
		end)
	else
		self.delay(natural + TAIL, function()
			endVoice(self, voice, 0)
		end)
	end
end

------------------------------------------------------------------------------------------
-- Asking for a sound.

-- Plays a cue. True when it was taken up (its layers may still be on their way), false when
-- it was not, for whatever reason: the caller never needs to know which.
function SoundEngine.play(self: Engine, name: string, opts: Opts?): boolean
	local o: Opts = opts or {}
	local r = SoundPlan.resolve(name)
	if not r then
		return drop(self, tostring(name), "unknown")
	end
	local cue = r.cue
	local stat = statOf(self, name)
	stat.asked += 1
	local now = self.now()
	if self.mutedNow or self.volumeNow <= 0 then
		return drop(self, name, "muted")
	end
	if r.reduced == "drop" and self.reduced() then
		return drop(self, name, "reduced")
	end
	if cue.gate and not self:open(cue.gate) then
		return drop(self, name, "gate")
	end
	if cue.quiet then
		local at = self.lastStart[cue.quiet[1]]
		if at and now - at <= cue.quiet[2] then
			return drop(self, name, "quiet")
		end
	end
	local last = self.lastStart[name]
	if cue.gap and last then
		local since = now - last
		local closing = cue.closing ~= nil and o.step ~= nil and o.of ~= nil and o.step >= o.of and since >= cue.closing
		if since < cue.gap and not closing then
			return drop(self, name, "gap")
		end
	end
	local layers, variant = SoundPlan.pick(cue, o.tier, self.lastVariant[name], self.random())
	if variant > 0 then
		self.lastVariant[name] = variant
	end
	if #layers == 0 then
		return drop(self, name, "silent")
	end
	-- The cue is full: the oldest of it gives way, or the new one is not played.
	local live: { Inst } = {}
	for _, inst in self.insts do
		if inst.name == name and not inst.cancelled then
			table.insert(live, inst)
		end
	end
	if #live >= r.voices then
		if r.full == "drop" then
			return drop(self, name, "full")
		end
		stopInst(self, live[1], SoundPlan.STEAL_FADE)
	end
	local pitch = (o.pitch or 1) * SoundPlan.stepPitch(cue, o.step)
	if cue.climb then
		local c = self.climbs[name]
		if not c or now - c.at > cue.climb.reset then
			c = { count = 0, at = now }
			self.climbs[name] = c
		end
		c.count += 1
		c.at = now
		pitch *= SoundPlan.climbPitch(cue.climb, c.count)
	end
	self.lastStart[name] = now
	stat.played += 1
	remember(self, name, "played")
	local inst: Inst = { name = name, group = o.group or cue.group, started = now, cancelled = false, voices = {}, pending = #layers, r = r }
	table.insert(self.insts, inst)
	if cue.duck then
		local hold = cue.hold or SoundPlan.length(layers, 0.5)
		for bus, depth in cue.duck do
			local list = self.ducks[bus]
			if not list then
				list = {}
				self.ducks[bus] = list
			end
			local entry = { depth = depth }
			table.insert(list, entry)
			applyBus(self, bus, SoundPlan.DUCK_ATTACK)
			self.delay(hold, function()
				local i = table.find(list, entry)
				if i then
					table.remove(list, i)
				end
				applyBus(self, bus, SoundPlan.DUCK_RELEASE)
			end)
		end
	end
	for _, layer in layers do
		local at = layer.at + (o.at or 0)
		if at <= 0 then
			startLayer(self, inst, layer, pitch, o.gain or 0)
		else
			self.delay(at, function()
				startLayer(self, inst, layer, pitch, o.gain or 0)
			end)
		end
	end
	return true
end

-- Ends what is sounding and what is still on its way for a group, a cue or a family of cues
-- ("levelup" also ends "levelup.card.press"), with a short fade. No key: everything.
function SoundEngine.stop(self: Engine, key: string?, fade: number?)
	for _, inst in table.clone(self.insts) do
		local hit = key == nil or inst.group == key or inst.name == key or string.sub(inst.name, 1, #key + 1) == key .. "."
		if hit then
			stopInst(self, inst, fade or SoundPlan.STOP_FADE)
		end
	end
end

------------------------------------------------------------------------------------------
-- Gates: a celebration waits for the server's yes. `wait` shuts a gate when the request is
-- sent; `settle` opens it on a yes (for SoundPlan.GATE_OPEN seconds) and keeps it shut on a
-- no. A gate nobody has settled is shut.

function SoundEngine.wait(self: Engine, gate: string)
	self.gates[gate] = nil
end

function SoundEngine.settle(self: Engine, gate: string, yes: boolean)
	self.gates[gate] = if yes then self.now() else nil
end

function SoundEngine.open(self: Engine, gate: string): boolean
	local at = self.gates[gate]
	return at ~= nil and self.now() - at <= SoundPlan.GATE_OPEN
end

------------------------------------------------------------------------------------------
-- The player's own controls.

function SoundEngine.setVolume(self: Engine, volume: number)
	self.volumeNow = math.clamp(volume, 0, 1)
	self.driver.master(SoundPlan.masterGain(self.volumeNow, self.mutedNow), 0.08)
end

function SoundEngine.setMuted(self: Engine, muted: boolean)
	self.mutedNow = muted
	self.driver.master(SoundPlan.masterGain(self.volumeNow, self.mutedNow), 0.08)
	if muted then
		-- Nothing is left ringing behind the switch.
		self:stop(nil, SoundPlan.STOP_FADE)
	end
end

function SoundEngine.volume(self: Engine): number
	return self.volumeNow
end

function SoundEngine.muted(self: Engine): boolean
	return self.mutedNow
end

------------------------------------------------------------------------------------------
-- The log.

-- How many sounds are sounding now, in all or on one bus.
function SoundEngine.sounding(self: Engine, bus: string?): number
	if not bus then
		return #self.voices
	end
	local n = 0
	for _, voice in self.voices do
		if voice.bus == bus then
			n += 1
		end
	end
	return n
end

-- The slots whose recording has not loaded (sorted).
function SoundEngine.missing(self: Engine): { string }
	local out = {}
	for name in SoundPlan.SOURCES do
		if not self.driver.ready(name) then
			table.insert(out, name)
		end
	end
	table.sort(out)
	return out
end

-- Everything asked since the start: one line per slot and per cue that was asked for.
function SoundEngine.report(self: Engine): string
	local lines = { "sound: driver " .. self.driver.name }
	local sources = {}
	for name in SoundPlan.SOURCES do
		table.insert(sources, name)
	end
	table.sort(sources)
	for _, name in sources do
		local ready = self.driver.ready(name)
		local detail = if self.driver.describe then self.driver.describe(name) else ""
		local length = self.driver.length(name)
		table.insert(lines, string.format("  slot %-8s %s %s %s", name, if ready then "loaded " else "MISSING", if length then string.format("%.3f s", length) else "-", detail))
	end
	local cues = {}
	for name in self.stats do
		table.insert(cues, name)
	end
	table.sort(cues)
	for _, name in cues do
		local stat = self.stats[name]
		local why = {}
		for reason, n in stat.dropped do
			table.insert(why, string.format("%s %d", reason, n))
		end
		table.sort(why)
		table.insert(lines, string.format("  cue %-22s asked %d, played %d%s", name, stat.asked, stat.played, if #why > 0 then " (not played: " .. table.concat(why, ", ") .. ")" else ""))
	end
	for _, problem in SoundPlan.problems() do
		table.insert(lines, "  PROBLEM " .. problem)
	end
	return table.concat(lines, "\n")
end

return SoundEngine
