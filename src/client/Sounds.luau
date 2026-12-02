--!strict
-- Sound slots for the serve payoff (Lawson 2026-12-02: coins that "count up with the satisfying
-- clink sound"). Astra's SOUND-STYLE.md sets the character: a small, rounded, bright-but-soft
-- coin tink (60 to 120 ms, around the loudness of a press, never one sound per coin, very
-- small pitch steps that reset with each payout) and one soft paper thump as the Done stamp
-- lands. No sound has been chosen yet: an id stays empty until candidates from the Roblox
-- library have been auditioned in Studio, and an empty slot is silent. Everything still reads
-- with the sound off.

local SoundService = game:GetService("SoundService")

local Motion = require(script.Parent.Motion)

local Sounds = {}

-- "rbxassetid://<id>" once auditioned and chosen; "" is silent.
Sounds.IDS = {
	clink = "",
	stamp = "",
}
Sounds.VOLUME = { clink = 0.45, stamp = 0.5 }
-- Each later clink of one payout plays this much higher, reset with the next payout (at most
-- four beats: +9 %, "very small bounded pitch steps"). A starting value to tune in audition.
Sounds.PITCH_STEP = 0.03

local installed = false

-- Fills Motion's hooks for the slots that have a sound. Safe to call more than once.
function Sounds.install()
	if installed then
		return
	end
	installed = true
	local made: { [string]: Sound } = {}
	for name, id in Sounds.IDS do
		if id ~= "" then
			local s = Instance.new("Sound")
			s.Name = "Serve_" .. name
			s.SoundId = id
			s.Volume = (Sounds.VOLUME :: any)[name] or 0.5
			s.Parent = SoundService
			made[name] = s
		end
	end
	-- A copy per play, so close beats never cut each other off.
	local function play(s: Sound, speed: number)
		local c = s:Clone()
		c.PlaybackSpeed = speed
		c.Parent = SoundService
		c.Ended:Once(function()
			c:Destroy()
		end)
		c:Play()
	end
	local clink = made.clink
	if clink then
		Motion.hooks.clink = function(beat: number, _beats: number)
			play(clink, 1 + (beat - 1) * Sounds.PITCH_STEP)
		end
	end
	local stamp = made.stamp
	if stamp then
		Motion.hooks.stamp = function()
			play(stamp, 1)
		end
	end
end

return Sounds
