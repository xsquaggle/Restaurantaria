--!strict
-- Sound slots. Astra's SOUND-STYLE.md sets the character: small, rounded, short sounds around
-- the loudness of a press, never louder for a bigger reward, and everything still reads with
-- the sound off.
--
-- The serve payoff (Lawson 2026-12-02: coins that "count up with the satisfying clink
-- sound"): a small, rounded, bright-but-soft coin tink (60 to 120 ms, never one sound per
-- coin, very small pitch steps that reset with each payout) and one soft paper thump as the
-- Done stamp lands. No sound has been chosen for these yet: an id stays empty until candidates
-- from the Roblox library have been auditioned in Studio, and an empty slot is silent.
--
-- Between screens (Lawson 2026-12-03, PROTOTYPE, played only while NavPlan.SCREEN_CHANGE is
-- on): `tab`, the "cushioned wooden/card click, a tiny rounded tap" of an accepted tab press
-- (35 to 80 ms, the reference level), and `screen`, a soft, quiet swish as the screens change.
-- Their candidates are sounds that ship inside the Roblox client (rbxasset), so they need no
-- upload and no permission. PROPOSALS: nobody has heard them in this game yet, and they were
-- picked by name without Studio. A slot may list several candidates; the first that loads is
-- the one played (the client's file names differ between .wav and .mp3 across versions), and
-- a slot none of whose candidates load stays silent. Replace or reorder after an audition.
-- Studio check 2026-12-03: all of them load; clickfast.wav is 288 ms long and swoosh.wav
-- 432 ms (350 ms at its speed), both longer than the slot asks for, so each slot now ends its
-- sound itself (Sounds.OVER): a fade over the tail, done by the limit. Still unheard by Lawson.
--
-- The level-up (Lawson 2026-12-20: sound design left to Claude; his approved sequence of
-- 2026-12-21): every beat of it is a cue, a voice at a pitch and a gain (Motion.hooks.cue,
-- fired by LevelUpCard on its own clock). The voices are few and all tuned to one scale (C, the
-- five notes C D E G A), so beats that land together make a chord and a run of beats climbs:
-- richer toward the landing and the pick, never louder for a bigger reward.
--   note   a marimba note (the sample is C4, played an octave up): letters, names, the pick
--   bell   a vibraphone note (C5): the landing, the pick, the level pill
--   thump  the marimba two octaves down: a soft low knock under a landing
--   whoosh the client's swoosh: the summary dropping, the panel unfolding, the reward flying
--   tick   the tab's cushioned click: the old number worrying, cards dealt, a card pressed
--   clink  the coin clink: Bigger tips
-- The two notes are single notes from MuseScore General (MIT licence) in the Roblox library,
-- uploaded by a verified creator; if one does not load, the temple block of the earlier card
-- stands in. PROPOSALS: checked in Studio for loading and length only. Nobody has heard them in
-- the game; Lawson judges them by ear.
--
-- The slots of the shift summary (same voices, same key; PROPOSALS, unheard): `press`, a
-- button going down (the tab click, quieter; a tab does not click twice); `coinTick` and
-- `xpTick`, the count-ups (a soft clink; a marimba note that climbs the scale a little and
-- stops); `impact`, something landing (a low knock); `complete`, a count finishing (two notes).

local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Motion = require(script.Parent.Motion)
local NavPlan = require(script.Parent.NavPlan)

local Sounds = {}

-- "rbxassetid://<id>" or "rbxasset://sounds/<file>" once chosen; "" is silent. A list is a set
-- of candidates in order of preference.
Sounds.IDS = {
	clink = "rbxassetid://73232555352581", -- proposal: "VC coin clink 1" (Vanta Systems), not yet heard by Lawson
	stamp = "",
	tab = { "rbxasset://sounds/clickfast.wav", "rbxasset://sounds/clickfast.mp3", "rbxasset://sounds/switch.wav", "rbxasset://sounds/switch.mp3" },
	screen = { "rbxasset://sounds/swoosh.wav", "rbxasset://sounds/swoosh.mp3" },
	-- The voices (see above).
	note = { "rbxassetid://108443995904245", "rbxassetid://9120917438" }, -- "MIDI Marimba_C4"
	bell = { "rbxassetid://112438902160302", "rbxassetid://108443995904245" }, -- "MIDI Vibraphone_C5"
	thump = { "rbxassetid://108443995904245", "rbxassetid://9120917438" },
	whoosh = { "rbxasset://sounds/swoosh.wav", "rbxasset://sounds/swoosh.mp3" },
	tick = { "rbxasset://sounds/clickfast.wav", "rbxasset://sounds/clickfast.mp3", "rbxasset://sounds/switch.wav", "rbxasset://sounds/switch.mp3" },
} :: { [string]: string | { string } }
-- Starting values to tune in audition: the swish sits well under the click.
Sounds.VOLUME = { clink = 0.45, stamp = 0.5, tab = 0.3, screen = 0.14, note = 0.3, bell = 0.2, thump = 0.42, whoosh = 0.13, tick = 0.2 }
-- Playback speed of a slot (1 when absent): the swish a little quicker and higher (the file
-- then runs 350 ms; Sounds.OVER ends it with the 220 ms change).
Sounds.SPEED = { screen = 1.25, note = 2, thump = 0.5 } :: { [string]: number }
-- Seconds after which a slot's sound is over, whatever the file's length (absent: the whole
-- file plays). The volume fades to nothing over the last NavPlan.T.soundFade of it. PROPOSAL,
-- unheard: remove a line here to hear the candidate whole.
Sounds.OVER = { tab = NavPlan.T.clickOver, screen = NavPlan.T.swishOver, note = 0.7, bell = 1.1, thump = 0.55, whoosh = 0.4, tick = NavPlan.T.clickOver } :: { [string]: number }
-- Each later clink of one payout plays this much higher, reset with the next payout (at most
-- four beats: +9 %, "very small bounded pitch steps"). A starting value to tune in audition.
Sounds.PITCH_STEP = 0.03
-- The count-ups of the summary: a tick of XP climbs these notes of the scale (playback speeds)
-- one step every few ticks and stays on the last; a pause starts it again.
Sounds.CLIMB = { 1, 9 / 8, 5 / 4, 3 / 2, 5 / 3, 2 }
Sounds.CLIMB_EVERY = 3
Sounds.CLIMB_RESET = 0.6

-- One uploaded file with a moment's own sounds one after another: each has its start and its length
-- in seconds, and is a voice of its own by its name, played as it was made. `id` stays empty, and
-- its sounds silent, until the file is uploaded.
--   bench  Astra's 36 for the bench's restoration (tools/bench/sounds.py lays them out)
Sounds.SHEETS = {
	bench = {
		id = "rbxassetid://139334566347028", -- uploaded 2026-12-28 on Lawson's yes
		parts = {
			bnc_board_1 = { 0.10, 0.35 }, bnc_board_2 = { 0.60, 0.35 }, bnc_board_3 = { 1.10, 0.35 }, bnc_brush_1 = { 1.60, 0.22 },
			bnc_brush_2 = { 1.95, 0.22 }, bnc_brush_3 = { 2.30, 0.22 }, bnc_card = { 2.65, 0.35 }, bnc_clack_1 = { 3.15, 0.16 },
			bnc_clack_2 = { 3.45, 0.16 }, bnc_clack_3 = { 3.75, 0.16 }, bnc_clack_4 = { 4.05, 0.16 }, bnc_clack_5 = { 4.35, 0.16 },
			bnc_count = { 4.65, 0.03 }, bnc_creak = { 4.85, 0.20 }, bnc_drop = { 5.20, 0.30 }, bnc_home = { 5.65, 0.20 },
			bnc_hop = { 6.00, 0.20 }, bnc_land = { 6.35, 0.25 }, bnc_lift = { 6.75, 0.30 }, bnc_party = { 7.20, 0.90 },
			bnc_pop = { 8.25, 0.10 }, bnc_reward = { 8.50, 0.70 }, bnc_rivet_1 = { 9.35, 0.10 }, bnc_rivet_2 = { 9.60, 0.10 },
			bnc_rivet_3 = { 9.85, 0.10 }, bnc_rivet_4 = { 10.10, 0.10 }, bnc_rivet_5 = { 10.35, 0.10 }, bnc_rivet_6 = { 10.60, 0.10 },
			bnc_shine = { 10.85, 0.40 }, bnc_star = { 11.40, 0.08 }, bnc_swish = { 11.60, 0.35 }, bnc_touch = { 12.10, 0.08 },
			bnc_travel = { 12.30, 0.35 }, bnc_tumble_1 = { 12.80, 0.10 }, bnc_tumble_2 = { 13.05, 0.10 }, bnc_tumble_3 = { 13.30, 0.10 },
		} :: { [string]: { number } },
	},
}
Sounds.TAIL = 0.02 -- the quiet after a part that is played with it, so its end is never clipped

local installed = false

-- Fills Motion's hooks for the slots that have a sound. Safe to call more than once.
function Sounds.install()
	if installed then
		return
	end
	installed = true
	local made: { [string]: { Sound } } = {}
	for name, ids in Sounds.IDS do
		local list: { string } = if type(ids) == "table" then ids else { ids :: string }
		for i, id in list do
			if id ~= "" then
				local s = Instance.new("Sound")
				s.Name = string.format("Sfx_%s_%d", name, i)
				s.SoundId = id
				s.Volume = (Sounds.VOLUME :: any)[name] or 0.5
				s.Parent = SoundService
				made[name] = made[name] or {}
				table.insert(made[name], s)
			end
		end
	end
	local partOf: { [string]: { sheet: Sound, from: number, long: number } } = {}
	for name, sheet in Sounds.SHEETS do
		if sheet.id ~= "" then
			local s = Instance.new("Sound")
			s.Name = "Sfx_sheet_" .. name
			s.SoundId = sheet.id
			s.PlaybackRegionsEnabled = true
			s.Parent = SoundService
			for part, at in sheet.parts do
				partOf[part] = { sheet = s, from = at[1], long = at[2] }
			end
		end
	end
	-- A part of a sheet, at a volume (1 is as loud as it was made).
	local function playPart(part: { sheet: Sound, from: number, long: number }, speed: number, volume: number)
		if not (part.sheet.IsLoaded and part.sheet.TimeLength > 0) then
			return
		end
		local c = part.sheet:Clone()
		c.PlaybackRegion = NumberRange.new(part.from, part.from + part.long + Sounds.TAIL)
		c.Volume = volume
		c.PlaybackSpeed = speed
		c.Parent = SoundService
		c:Play()
		task.delay((part.long + Sounds.TAIL) / speed + 0.1, function()
			c:Destroy()
		end)
	end
	-- The first candidate of a slot that has loaded (nil while none has: silence).
	local function ready(name: string): Sound?
		for _, s in made[name] or {} do
			if s.IsLoaded and s.TimeLength > 0 then
				return s
			end
		end
		return nil
	end
	-- A copy per play, so close beats never cut each other off.
	local function play(name: string, speed: number, gain: number?)
		if partOf[name] then
			playPart(partOf[name], speed, gain or 1)
			return
		end
		local s = ready(name)
		if not s then
			return
		end
		local c = s:Clone()
		c.Volume = s.Volume * (gain or 1)
		c.PlaybackSpeed = speed * (Sounds.SPEED[name] or 1)
		c.Parent = SoundService
		c.Ended:Once(function()
			c:Destroy()
		end)
		c:Play()
		local over = Sounds.OVER[name]
		if over then
			local fade = over * NavPlan.T.soundFade
			local out = TweenInfo.new(fade, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, 0, false, over - fade)
			TweenService:Create(c, out, { Volume = 0 }):Play()
			task.delay(over, function()
				-- Still there: the file is longer than the slot allows.
				if c.Parent then
					c:Destroy()
				end
			end)
		end
	end
	if made.clink then
		Motion.hooks.clink = function(beat: number, _beats: number)
			play("clink", 1 + (beat - 1) * Sounds.PITCH_STEP)
		end
	end
	if made.stamp then
		Motion.hooks.stamp = function()
			play("stamp", 1)
		end
	end
	if made.screen then
		Motion.hooks.screen = function()
			play("screen", 1)
		end
	end
	-- The level-up's beats: a voice at a pitch (a note of the scale as a playback speed) and a
	-- gain (a share of the voice's own volume).
	Motion.hooks.cue = function(voice: string, pitch: number, gain: number)
		play(voice, pitch, gain)
	end
	-- A button going down. A tab plays its own click when the press is accepted, so it does not
	-- click here as well.
	local lastPress = -math.huge
	Motion.hooks.press = function()
		lastPress = os.clock()
		play("tick", 1, 0.7)
	end
	if made.tab then
		Motion.hooks.tab = function()
			if os.clock() - lastPress > 0.3 then
				play("tab", 1)
			end
		end
	end
	Motion.hooks.coinTick = function(_n: number)
		play("clink", 1.06, 0.4)
	end
	local climb, climbAt = 0, -math.huge
	Motion.hooks.xpTick = function(_n: number)
		local clock = os.clock()
		climb = if clock - climbAt > Sounds.CLIMB_RESET then 0 else climb + 1
		climbAt = clock
		local step = math.min(#Sounds.CLIMB, 1 + climb // Sounds.CLIMB_EVERY)
		play("note", Sounds.CLIMB[step], 0.45)
	end
	Motion.hooks.impact = function(name: string)
		if name == "coins" then
			play("thump", 1.5, 0.6)
		elseif name == "rank" then
			play("thump", 1, 0.9)
			play("note", 1, 0.6)
		else
			play("thump", 1, 0.7)
		end
	end
	Motion.hooks.complete = function(name: string)
		local first, second = 5 / 4, 3 / 2
		if name == "coins" then
			first, second = 3 / 2, 2
		end
		play("note", first, 0.7)
		task.delay(0.08, function()
			play("note", second, 0.7)
		end)
	end
end

return Sounds
