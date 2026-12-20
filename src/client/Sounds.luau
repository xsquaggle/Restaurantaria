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
-- The level-up card (Lawson 2026-12-20: sound design left to Claude; SOUND-STYLE's XP and rank,
-- confirmation and button families): `rank`, the one rank cue as the level's number lands (a
-- soft tick with a gentle upward finish, 250 to 450 ms, a little above a press); `unlock`, a
-- short warm confirmation as "UNLOCKED!" stamps down (90 to 180 ms); `deal`, a cushioned card
-- tap as each perk card lands (the tab's own click, softer, with the smallest pitch step from
-- card to card and never a ladder); `perkChosen`, the warm confirmation of the choice (100 to
-- 220 ms). One sound per event, none on a pointer passing over a card, none again when the card
-- is rebuilt. PROPOSALS from the Roblox library, all "Wood Impacts Soft Impacts On Temple Blocks"
-- by Pro Sound Effects (Roblox's licensed library; "soft resonant clunks, higher pitch at tail",
-- 0.6 s each, cut to the slot's length by Sounds.OVER): number 1 for rank, 7 for unlock, 5 for
-- perkChosen, with number 6 as the second candidate of each. Checked in Studio only for loading
-- and length; nobody has heard them in the game yet.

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
	rank = { "rbxassetid://9120917438", "rbxassetid://9120917813" },
	unlock = { "rbxassetid://9120917861", "rbxassetid://9120917813" },
	deal = { "rbxasset://sounds/clickfast.wav", "rbxasset://sounds/clickfast.mp3", "rbxasset://sounds/switch.wav", "rbxasset://sounds/switch.mp3" },
	perkChosen = { "rbxassetid://9120917794", "rbxassetid://9120917813" },
} :: { [string]: string | { string } }
-- Starting values to tune in audition: the swish sits well under the click.
Sounds.VOLUME = { clink = 0.45, stamp = 0.5, tab = 0.3, screen = 0.14, rank = 0.4, unlock = 0.3, deal = 0.2, perkChosen = 0.38 }
-- Playback speed of a slot (1 when absent): the swish a little quicker and higher (the file
-- then runs 350 ms; Sounds.OVER ends it with the 220 ms change).
Sounds.SPEED = { screen = 1.25, deal = 0.9, unlock = 1.15, perkChosen = 1.08 } :: { [string]: number }
-- Seconds after which a slot's sound is over, whatever the file's length (absent: the whole
-- file plays). The volume fades to nothing over the last NavPlan.T.soundFade of it. PROPOSAL,
-- unheard: remove a line here to hear the candidate whole.
Sounds.OVER = { tab = NavPlan.T.clickOver, screen = NavPlan.T.swishOver, deal = NavPlan.T.clickOver, rank = 0.45, unlock = 0.18, perkChosen = 0.22 } :: { [string]: number }
-- Each later clink of one payout plays this much higher, reset with the next payout (at most
-- four beats: +9 %, "very small bounded pitch steps"). A starting value to tune in audition.
Sounds.PITCH_STEP = 0.03
-- Each perk card's tap, from the first dealt to the last: the smallest step, around the tap's own
-- pitch.
Sounds.DEAL_STEP = 0.03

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
	local function play(name: string, speed: number)
		local s = ready(name)
		if not s then
			return
		end
		local c = s:Clone()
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
	if made.tab then
		Motion.hooks.tab = function()
			play("tab", 1)
		end
	end
	if made.screen then
		Motion.hooks.screen = function()
			play("screen", 1)
		end
	end
	if made.rank then
		Motion.hooks.rank = function()
			play("rank", 1)
		end
	end
	if made.unlock then
		Motion.hooks.unlock = function()
			play("unlock", 1)
		end
	end
	if made.deal then
		Motion.hooks.deal = function(card: number, cards: number)
			play("deal", 1 + (card - (cards + 1) / 2) * Sounds.DEAL_STEP)
		end
	end
	if made.perkChosen then
		Motion.hooks.perkChosen = function()
			play("perkChosen", 1)
		end
	end
end

return Sounds
