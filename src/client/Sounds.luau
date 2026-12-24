--!strict
-- Sound behind Motion's hooks (sound overhaul, Phase 1, 24 Dec 2026). What plays is written
-- in SoundPlan (the cue sheet), how it is played in SoundEngine (limits, buses, gates, volume)
-- and through what in SoundDriver. This module only joins them to the game: it starts the
-- engine and fills the hooks the screens call.
--
-- A screen asks for a sound by what the moment means:
--   Motion.sound("oven.ready")                       a cue of SoundPlan.CUES
--   Motion.sound("cut.made", { step = 2 })           the second of a run
--   Motion.soundStop("levelup")                      a skipped screen takes its sounds with it
--   Motion.soundWait("perk") / Motion.soundSettle("perk", accepted)
--                                                    a celebration waits for the server's yes
-- The hooks of before (press, tab, screen, clink, stamp, coinTick, xpTick, impact, complete
-- and cue, a voice at a pitch) still work and now go through the same engine: SoundPlan.HOOK
-- says which cue each of them asks for, and a voice is a "voice.<name>" cue.
--
-- History, kept because the choices still stand. The coin is "VC coin clink 1" (kept on
-- 16 Dec, DECISIONS.md). The click and the swoosh ship inside the Roblox client (rbxasset), so
-- they need no upload and no permission (Lawson 2026-12-03, the between-screens prototype;
-- Studio check that day: clickfast.wav is 288 ms and swoosh.wav 432 ms, so their slots end
-- them early). The two notes are single notes from MuseScore General in the Roblox library
-- (level-up, 21 Dec). The Done stamp has no sound chosen and is silent. NOBODY HAS HEARD ANY
-- OF IT ON THE CLAUDE SIDE: Lawson judges sound by ear.
--
-- Studio-only test switches (LocalPlayer attributes; ignored in a live game):
--   RestaurantariaSoundDriver  "graph" or "classic": play through that driver alone (read once
--                              as the game starts; also read from SoundService, where it
--                              can be set in Edit before Play)
--   RestaurantariaSoundLog     true: RestaurantariaSoundReport is kept filled with the log
--                              (every slot loaded or missing, every cue asked and played)
-- and the tools of SoundLab: the Booth (F2: hear any cue by itself), play by name, and the
-- Lab (every recording measured without being played).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local Motion = require(script.Parent.Motion)
local SoundDriver = require(script.Parent.SoundDriver)
local SoundEngine = require(script.Parent.SoundEngine)
local SoundLab = require(script.Parent.SoundLab)
local SoundPlan = require(script.Parent.SoundPlan)

local Sounds = {}

local engine: SoundEngine.Engine? = nil

-- The running engine (nil before install).
function Sounds.engine(): SoundEngine.Engine?
	return engine
end

-- The player's own controls. Safe before install: the values are kept and applied then.
local wanted = { volume = SoundPlan.VOLUME_DEFAULT, muted = false }

function Sounds.setVolume(volume: number)
	wanted.volume = math.clamp(volume, 0, 1)
	if engine then
		engine:setVolume(wanted.volume)
	end
end

function Sounds.setMuted(muted: boolean)
	wanted.muted = muted
	if engine then
		engine:setMuted(muted)
	end
end

function Sounds.volume(): number
	return wanted.volume
end

function Sounds.muted(): boolean
	return wanted.muted
end

-- Starts the engine and fills Motion's hooks. Safe to call more than once.
function Sounds.install()
	if engine then
		return
	end
	local player = Players.LocalPlayer
	local studio = RunService:IsStudio()
	-- The driver switch is read once, here. On the player it has to be there before the game
	-- starts; on SoundService it can be set in Edit before pressing Play (and taken off after).
	local prefer: any = nil
	if studio then
		prefer = if player then player:GetAttribute("RestaurantariaSoundDriver") else nil
		if type(prefer) ~= "string" then
			prefer = SoundService:GetAttribute("RestaurantariaSoundDriver")
		end
	end
	local e = SoundEngine.new({
		driver = SoundDriver.auto(if type(prefer) == "string" then prefer else nil),
		reduced = Motion.reduced,
	})
	engine = e
	e:start()
	e:setVolume(wanted.volume)
	e:setMuted(wanted.muted)

	local hooks = Motion.hooks
	local HOOK = SoundPlan.HOOK
	hooks.sound = function(name: string, opts: any?)
		e:play(name, opts)
	end
	hooks.soundStop = function(key: string?, fade: number?)
		e:stop(key, fade)
	end
	hooks.soundWait = function(gate: string)
		e:wait(gate)
	end
	hooks.soundSettle = function(gate: string, yes: boolean)
		e:settle(gate, yes == true)
	end
	-- The hooks of before.
	hooks.cue = function(voice: string, pitch: number, gain: number, group: string?)
		e:play("voice." .. tostring(voice), { pitch = pitch, gain = SoundPlan.db(gain or 1), group = group })
	end
	hooks.press = function()
		e:play(HOOK.press)
	end
	hooks.tab = function()
		e:play(HOOK.tab)
	end
	hooks.screen = function()
		e:play(HOOK.screen)
	end
	hooks.clink = function(beat: number, beats: number)
		e:play(HOOK.clink, { step = beat, of = beats })
	end
	hooks.stamp = function()
		e:play(HOOK.stamp)
	end
	hooks.coinTick = function(_n: number)
		e:play(HOOK.coinTick)
	end
	hooks.xpTick = function(_n: number)
		e:play(HOOK.xpTick)
	end
	hooks.impact = function(name: string)
		e:play((HOOK.impact :: any)[name] or HOOK.impact.other)
	end
	hooks.complete = function(name: string)
		e:play((HOOK.complete :: any)[name] or HOOK.complete.other)
	end

	if studio then
		-- Once things have had time to load: what the sheet gets wrong and what never loaded.
		task.delay(8, function()
			for _, problem in SoundPlan.problems() do
				warn("[Sound] cue sheet: " .. problem)
			end
			local missing = e:missing()
			if #missing > 0 then
				warn("[Sound] not loaded: " .. table.concat(missing, ", "))
			end
		end)
		if player then
			task.spawn(function()
				while true do
					task.wait(2)
					if player:GetAttribute("RestaurantariaSoundLog") == true then
						player:SetAttribute("RestaurantariaSoundReport", e:report())
					end
				end
			end)
		end
		-- The Booth and the Lab, on their own thread: a tool that waits or fails to start must
		-- never hold the game's start or take the sound with it.
		task.spawn(function()
			local ok, problem = pcall(SoundLab.start, e)
			if not ok then
				warn("[Sound] lab: " .. tostring(problem))
			end
		end)
	end
end

return Sounds
