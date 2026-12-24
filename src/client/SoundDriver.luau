--!strict
-- The two ways a recording reaches the speakers (sound overhaul, Phase 1, 24 Dec 2026), each
-- behind the small interface SoundEngine plays through (SoundEngine.Driver).
--
--   graph    Roblox's current audio objects: every recording is an AudioPlayer wired through
--            its bus's AudioFader, the master AudioFader and an AudioLimiter to the
--            AudioDeviceOutput. The limiter is what keeps a pile of sounds from clipping.
--   classic  the Sound objects the game used before, grouped in SoundGroups (a bus each, under
--            one master). No limiter.
--
-- SoundDriver.auto builds both and plays each slot through the graph when the graph has
-- loaded it, and through classic when only classic has. So a recording the old game could
-- play is never lost to the new objects (the client's own click and swoosh are the ones in
-- doubt: nobody has loaded an rbxasset file into an AudioPlayer in this game yet). The log
-- says which way each slot went.
--
-- NOT RUN ANYWHERE YET: written from Roblox's reference pages (read 24 Dec 2026), never
-- played. The first Studio sync is its first test; the loading log is how it is read.

local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local SoundPlan = require(script.Parent.SoundPlan)

local studio = RunService:IsStudio()

local SoundDriver = {}

-- Moves a Volume to a value over some seconds, replacing a move already running there. One
-- Heartbeat steps every move (a volume is not a picture: this is no tween of the motion kit).
type Ramp = { from: number, to: number, start: number, seconds: number }
local ramps: { [Instance]: Ramp } = {}
local stepping: RBXScriptConnection? = nil

local function step()
	local now = os.clock()
	for object, ramp in ramps do
		local p = math.clamp((now - ramp.start) / ramp.seconds, 0, 1);
		(object :: any).Volume = ramp.from + (ramp.to - ramp.from) * p
		if p >= 1 then
			ramps[object] = nil
		end
	end
	if next(ramps) == nil and stepping then
		stepping:Disconnect()
		stepping = nil
	end
end

local function volumeTo(object: Instance, volume: number, seconds: number)
	ramps[object] = nil
	if seconds <= 0 then
		(object :: any).Volume = volume
		return
	end
	ramps[object] = { from = (object :: any).Volume, to = volume, start = os.clock(), seconds = seconds }
	if not stepping then
		stepping = RunService.Heartbeat:Connect(step)
	end
end

-- Ends a move where it is (the object is about to be reused or destroyed).
local function settle(object: Instance)
	ramps[object] = nil
end

------------------------------------------------------------------------------------------
-- The graph of audio objects.

type Slot = { player: any, wire: any, id: string, order: number, busy: boolean, turn: number }

function SoundDriver.graph(parent: Instance)
	local root = Instance.new("Folder")
	root.Name = "PeteSoundGraph"

	local function wire(from: Instance, to: Instance): Instance
		local w = Instance.new("Wire") :: any
		w.SourceInstance = from
		w.TargetInstance = to
		w.Parent = from
		return w
	end

	local output = Instance.new("AudioDeviceOutput") :: any
	output.Name = "Out"
	output.Parent = root
	local limiter = Instance.new("AudioLimiter") :: any
	limiter.Name = "Limiter"
	limiter.MaxLevel = -1
	limiter.Parent = root
	wire(limiter, output)
	local master = Instance.new("AudioFader") :: any
	master.Name = "Master"
	master.Parent = root
	wire(master, limiter)
	local faders: { [string]: any } = {}
	for _, bus in SoundPlan.BUS_ORDER do
		local fader = Instance.new("AudioFader") :: any
		fader.Name = "Bus_" .. bus
		fader.Parent = root
		wire(fader, master)
		faders[bus] = fader
	end
	root.Parent = parent

	local pools: { [string]: { Slot } } = {}
	local sizes: { [string]: number } = {}

	local function add(src: string, id: string, order: number): Slot
		local player = Instance.new("AudioPlayer") :: any
		player.Name = string.format("%s_%d", src, order)
		-- Loaded as soon as it has its asset, not at its first play: the engine only plays a
		-- recording that says it is ready. (AutoLoad is asked for by name in case a client's
		-- default is otherwise; an engine without the property loads at once anyway.)
		pcall(function()
			player.AutoLoad = true
		end)
		player.Asset = id
		player.Parent = root
		local slot: Slot = { player = player, wire = wire(player, faders.outcome), id = id, order = order, busy = false, turn = 0 }
		table.insert(pools[src], slot)
		return slot
	end

	-- The first candidate, in order of preference, that has loaded (nil while none has).
	local function best(src: string): Slot?
		local found: Slot? = nil
		for _, slot in pools[src] or {} do
			if slot.player.IsReady and slot.player.TimeLength > 0 and (not found or slot.order < found.order) then
				found = slot
			end
		end
		return found
	end

	-- Fills the chosen candidate's pool up to its size, so a chord finds a copy for each note.
	local function tend(src: string)
		local chosen = best(src)
		if not chosen then
			return
		end
		local have = 0
		for _, slot in pools[src] do
			if slot.order == chosen.order then
				have += 1
			end
		end
		for _ = have + 1, sizes[src] do
			add(src, chosen.id, chosen.order)
		end
	end

	local driver = {}
	driver.name = "graph"

	function driver.load(src: string, ids: { string }, pool: number)
		pools[src] = {}
		sizes[src] = pool
		for order, id in ids do
			if id ~= "" then
				add(src, id, order)
			end
		end
		-- The pool is filled as soon as one candidate has loaded; given up after a while (a slot
		-- that never loads stays at one player per candidate, and is named in the log).
		task.spawn(function()
			for _ = 1, 80 do
				if best(src) then
					tend(src)
					return
				end
				task.wait(0.25)
			end
		end)
	end

	function driver.ready(src: string): boolean
		return best(src) ~= nil
	end

	function driver.length(src: string): number?
		local chosen = best(src)
		return if chosen then chosen.player.TimeLength else nil
	end

	function driver.lead(src: string): number
		local chosen = best(src)
		return if chosen then SoundPlan.lead(src, chosen.order) else 0
	end

	-- Studio only: where a slot's last sound really was 50 ms after a start that was not at
	-- the head of its file, for the loading log (a start that was ignored reads near 0.05 s).
	local seen: { [string]: string } = {}

	function driver.describe(src: string): string
		local chosen = best(src)
		if not chosen then
			return "graph, nothing loaded"
		end
		return string.format("graph, candidate %d of %s", chosen.order, chosen.id) .. (if seen[src] then "; " .. seen[src] else "")
	end

	function driver.play(src: string, bus: string, volume: number, speed: number, from: number?, to: number?): any?
		local chosen = best(src)
		if not chosen then
			return nil
		end
		local free: Slot? = nil
		for _, slot in pools[src] do
			if slot.order == chosen.order and not slot.busy and slot.player.IsReady then
				free = slot
				break
			end
		end
		if not free then
			tend(src)
			return nil
		end
		free.busy = true
		free.turn += 1
		local player = free.player
		settle(player)
		free.wire.TargetInstance = faders[bus] or faders.outcome
		player.Volume = volume
		player.PlaybackSpeed = speed
		-- Equal ends mean the whole recording; a start alone runs to the recording's end.
		local start = from or 0
		player.PlaybackRegion = NumberRange.new(start, to or (if start > 0 then math.max(player.TimeLength, start + 0.01) else 0))
		player.TimePosition = start
		player:Play()
		if start > 0 and studio then
			local turn = free.turn
			task.delay(0.05, function()
				if free.turn == turn then
					seen[src] = string.format("last asked to start %.3f s in, was %.3f s in 50 ms later (speed %.2f)", start, player.TimePosition, speed)
				end
			end)
		end
		return { slot = free, turn = free.turn }
	end

	function driver.stop(voice: any, fade: number)
		local slot: Slot = voice.slot
		if slot.turn ~= voice.turn then
			return
		end
		local function finish()
			if slot.turn == voice.turn and slot.busy then
				settle(slot.player)
				slot.player:Stop()
				slot.busy = false
			end
		end
		if fade > 0 then
			volumeTo(slot.player, 0, fade)
			task.delay(fade, finish)
		else
			finish()
		end
	end

	function driver.bus(bus: string, volume: number, fade: number)
		if faders[bus] then
			volumeTo(faders[bus], volume, fade)
		end
	end

	function driver.master(volume: number, fade: number)
		volumeTo(master, volume, fade)
	end

	return driver
end

------------------------------------------------------------------------------------------
-- The Sound objects the game used before.

function SoundDriver.classic(parent: Instance)
	local root = Instance.new("Folder")
	root.Name = "PeteSoundClassic"
	root.Parent = parent
	local master = Instance.new("SoundGroup")
	master.Name = "PeteSound"
	master.Parent = SoundService
	local groups: { [string]: SoundGroup } = {}
	for _, bus in SoundPlan.BUS_ORDER do
		local group = Instance.new("SoundGroup")
		group.Name = "Bus_" .. bus
		group.Parent = master
		groups[bus] = group
	end

	local made: { [string]: { Sound } } = {}

	local function best(src: string): (Sound?, number)
		for order, sound in made[src] or {} do
			if sound.IsLoaded and sound.TimeLength > 0 then
				return sound, order
			end
		end
		return nil, 0
	end

	local driver = {}
	driver.name = "classic"

	function driver.load(src: string, ids: { string }, _pool: number)
		made[src] = {}
		for order, id in ids do
			if id ~= "" then
				local sound = Instance.new("Sound")
				sound.Name = string.format("%s_%d", src, order)
				sound.SoundId = id
				sound.Volume = 0
				sound.Parent = root
				table.insert(made[src], sound)
			end
		end
	end

	function driver.ready(src: string): boolean
		return (best(src)) ~= nil
	end

	function driver.length(src: string): number?
		local sound = best(src)
		return if sound then sound.TimeLength else nil
	end

	function driver.lead(src: string): number
		local sound, order = best(src)
		return if sound then SoundPlan.lead(src, order) else 0
	end

	function driver.describe(src: string): string
		local sound, order = best(src)
		return if sound then string.format("classic, candidate %d of %s", order, sound.SoundId) else "classic, nothing loaded"
	end

	function driver.play(src: string, bus: string, volume: number, speed: number, from: number?, to: number?): any?
		local sound = best(src)
		if not sound then
			return nil
		end
		-- A copy per play, so close beats never cut each other off.
		local copy = sound:Clone()
		copy.SoundGroup = groups[bus] or groups.outcome
		copy.Volume = volume
		copy.PlaybackSpeed = speed
		if from or to then
			-- A start alone runs to the recording's end. Play() begins at the last position a
			-- script set, so the start is given both ways.
			local start = from or 0
			copy.PlaybackRegionsEnabled = true
			copy.PlaybackRegion = NumberRange.new(start, to or math.max(sound.TimeLength, start + 0.01))
			copy.TimePosition = start
		end
		copy.Parent = root
		copy.Ended:Once(function()
			settle(copy)
			copy:Destroy()
		end)
		copy:Play()
		return copy
	end

	function driver.stop(voice: any, fade: number)
		local copy: Sound = voice
		if not copy.Parent then
			return
		end
		local function finish()
			settle(copy)
			if copy.Parent then
				copy:Destroy()
			end
		end
		if fade > 0 then
			volumeTo(copy, 0, fade)
			task.delay(fade, finish)
		else
			finish()
		end
	end

	function driver.bus(bus: string, volume: number, fade: number)
		if groups[bus] then
			volumeTo(groups[bus], volume, fade)
		end
	end

	function driver.master(volume: number, fade: number)
		volumeTo(master, volume, fade)
	end

	return driver
end

------------------------------------------------------------------------------------------
-- Both: the graph where it has the recording, classic where only classic has.

-- `prefer` (Studio tests): "graph" or "classic" alone. Anything else: both, as above. Falls
-- back to classic alone when the audio objects cannot be built at all.
function SoundDriver.auto(prefer: string?)
	local classic = SoundDriver.classic(SoundService)
	if prefer == "classic" then
		return classic
	end
	local ok, built = pcall(SoundDriver.graph, SoundService)
	if not ok then
		warn("[Sound] the audio graph could not be built; playing through Sound objects: " .. tostring(built))
		return classic
	end
	local graph = built
	if prefer == "graph" then
		return graph
	end

	local driver = {}
	driver.name = "graph, with classic for what it has not loaded"

	local function route(src: string): any?
		if graph.ready(src) then
			return graph
		elseif classic.ready(src) then
			return classic
		end
		return nil
	end

	function driver.load(src: string, ids: { string }, pool: number)
		graph.load(src, ids, pool)
		classic.load(src, ids, pool)
	end

	function driver.ready(src: string): boolean
		return route(src) ~= nil
	end

	function driver.length(src: string): number?
		local way = route(src)
		return if way then way.length(src) else nil
	end

	function driver.lead(src: string): number
		local way = route(src)
		return if way then way.lead(src) else 0
	end

	function driver.describe(src: string): string
		local way = route(src)
		return if way then way.describe(src) else "nothing loaded either way"
	end

	function driver.play(src: string, bus: string, volume: number, speed: number, from: number?, to: number?): any?
		local way = route(src)
		if not way then
			return nil
		end
		local voice = way.play(src, bus, volume, speed, from, to)
		if voice == nil and way == graph and classic.ready(src) then
			-- Every copy in the graph's pool is busy: classic takes this one.
			way = classic
			voice = classic.play(src, bus, volume, speed, from, to)
		end
		return if voice ~= nil then { way = way, voice = voice } else nil
	end

	function driver.stop(voice: any, fade: number)
		voice.way.stop(voice.voice, fade)
	end

	function driver.bus(bus: string, volume: number, fade: number)
		graph.bus(bus, volume, fade)
		classic.bus(bus, volume, fade)
	end

	function driver.master(volume: number, fade: number)
		graph.master(volume, fade)
		classic.master(volume, fade)
	end

	return driver
end

return SoundDriver
