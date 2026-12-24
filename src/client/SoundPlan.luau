--!strict
-- The game's sound, worked out from names and numbers alone (sound overhaul, Phase 1,
-- 24 Dec 2026). Lawson's first priority for it: "Audio foundation — Playback management,
-- overlapping sounds, volume balancing, distinct alerts and reliable event triggers."
--
-- A screen no longer asks for a voice at a pitch. It asks for a CUE by what the moment means
-- ("oven.ready", "cut.made", "shop.bought"), and this sheet alone says what plays: which
-- recordings, layered how, how loud, on which bus, how many at once, and what happens to it
-- under reduced motion. Changing a sound is a change here and nowhere else. SoundEngine plays
-- the sheet; Sounds puts it behind Motion's hooks.
--
-- Pure: no instances and no clock, so the offline checks can read every rule.
--
-- PHASE 1 CHANGES HOW SOUND WORKS, NOT YET HOW IT SOUNDS. Every cue below is still built from
-- the five recordings the game already had (a coin, a marimba note, a vibraphone note, the
-- client's click and its swoosh) at the levels they had, with four deliberate exceptions:
--   1 the oven's three calls are told apart by rhythm and register, and the Ready bell means
--     Ready and nothing else (a purchase and a star no longer ring it);
--   2 a run of coins is thinned: at most one contact every COIN_GAP, the last one kept;
--   3 a celebration waits behind a GATE until the server has said yes;
--   4 under reduced motion only travel sounds are dropped; every outcome still sounds.
-- Nobody on the Claude side can hear. Everything here is IMPLEMENTED, not heard: Lawson
-- judges it by ear. The materials (wood, paper, metal, ceramic, food) arrive in Phase 2.

local NavPlan = require(script.Parent.NavPlan)

local SoundPlan = {}

------------------------------------------------------------------------------------------
-- Levels are decibels: 0 dB is a recording played at its full volume, -6 dB about half.

function SoundPlan.db(linear: number): number
	if linear <= 0 then
		return -120
	end
	return 20 * math.log10(linear)
end

function SoundPlan.linear(db: number): number
	if db <= -120 then
		return 0
	end
	return 10 ^ (db / 20)
end

------------------------------------------------------------------------------------------
-- Sources: the recordings. A slot lists candidates in order of preference; the first that
-- loads is the one played, and a slot none of whose candidates load is silent (and is named
-- in the loading log). `pool` is how many copies may sound at once.
--
-- MEASURED in Studio by the Sound Lab, 24 Dec 2026 (first candidate of each slot):
--   `peak`  the recording's peak in dB. The marimba is stored 13 dB hotter than the swoosh,
--           so a voice's share says little by itself: what is heard is peak + gain.
--   `lead`  seconds of silence at the head of each candidate, in the order of `ids`. The
--           client's click begins to sound 0.119 s into its file (switch 0.049 s) and the
--           swoosh 0.152 s; the others at once. A sound is started there, just before the
--           first of it, so it is heard at the moment that asks for it. Until this was
--           measured the click was ended after 80 ms (VOICE `over`), before it had begun:
--           no click in the game was ever heard.
-- CLEARANCE: none of the three uploaded recordings has a clearance record yet (creator,
-- licence, date checked); they are what the game shipped with before the overhaul.

export type Source = { ids: { string }, pool: number?, peak: number?, lead: { number }?, note: string }

SoundPlan.SOURCES = {
	coin = { ids = { "rbxassetid://73232555352581" }, pool = 4, peak = -7.7, note = '"VC coin clink 1", group Vanta Systems' },
	marimba = { ids = { "rbxassetid://108443995904245", "rbxassetid://9120917438" }, pool = 12, peak = -1.3, note = '"MIDI Marimba_C4"; second: the temple block of the earlier card' },
	vibes = { ids = { "rbxassetid://112438902160302", "rbxassetid://108443995904245" }, pool = 6, peak = -3.4, note = '"MIDI Vibraphone_C5"; second: the marimba' },
	click = { ids = { "rbxasset://sounds/clickfast.wav", "rbxasset://sounds/clickfast.mp3", "rbxasset://sounds/switch.wav", "rbxasset://sounds/switch.mp3" }, pool = 6, peak = -2.4, lead = { 0.116, 0.116, 0.046, 0.046 }, note = "ships inside the Roblox client: no upload, no permission" },
	swoosh = { ids = { "rbxasset://sounds/swoosh.wav", "rbxasset://sounds/swoosh.mp3" }, pool = 4, peak = -14.0, lead = { 0.14, 0.14 }, note = "ships inside the Roblox client: no upload, no permission" },
} :: { [string]: Source }

-- Where candidate `order` of a slot begins to sound, in seconds of its file (0: at once).
function SoundPlan.lead(src: string, order: number?): number
	local source = SoundPlan.SOURCES[src]
	local lead = if source and source.lead then source.lead[order or 1] else nil
	return if type(lead) == "number" and lead > 0 then lead else 0
end

------------------------------------------------------------------------------------------
-- Buses: the mixer's groups, loudest job first. `level` is the group's own trim in dB and
-- `voices` how many sounds it carries at once; past that the least important, oldest one
-- gives way.

export type Bus = { level: number, voices: number }

SoundPlan.BUS_ORDER = { "alert", "outcome", "touch", "tool", "room", "music" }
SoundPlan.BUSES = {
	alert = { level = 0, voices = 4 },
	outcome = { level = 0, voices = 16 },
	touch = { level = 0, voices = 6 },
	tool = { level = 0, voices = 2 },
	room = { level = 0, voices = 2 },
	music = { level = 0, voices = 1 },
} :: { [string]: Bus }
-- Every bus together.
SoundPlan.VOICES_MAX = 28

-- A sound that must give way (its cue is full, its bus is full, its screen was skipped) is
-- faded over this long, never cut: a cut clicks.
SoundPlan.STEAL_FADE = 0.03
SoundPlan.STOP_FADE = 0.06
-- A layer that is ended before its file is (Layer.over) fades over this share of its length.
SoundPlan.FADE_SHARE = NavPlan.T.soundFade
-- Lowering one bus under another: how fast it dips and how fast it comes back.
SoundPlan.DUCK_ATTACK = 0.04
SoundPlan.DUCK_RELEASE = 0.25
-- A confirmation opens its gate for this long (longer than any celebration), then it closes
-- by itself, so a forgotten "wait" can never leave a gate open for the next time.
SoundPlan.GATE_OPEN = 8
-- The master volume follows the square of the slider, so the middle of it is -12 dB and the
-- bottom half is still useful.
function SoundPlan.masterGain(volume: number, muted: boolean): number
	if muted then
		return 0
	end
	local v = math.clamp(volume, 0, 1)
	return v * v
end
SoundPlan.VOLUME_DEFAULT = 1

-- The player's own control (the Sound card): the volume is a whole percent in steps of
-- VOLUME_STEP, and a mute that keeps the volume it covers. Moving the slider says "I want
-- sound", so it lifts the mute; the mute button only turns the mute on and off.
export type Control = { volume: number, muted: boolean }
SoundPlan.VOLUME_STEP = 5

-- The percent for a place along the slider (0 at its left end, 1 at its right).
function SoundPlan.volumePercent(share: number): number
	local step = SoundPlan.VOLUME_STEP
	local p = if share ~= share then 0 else math.clamp(share, 0, 1) * 100
	return math.clamp(math.floor(p / step + 0.5) * step, 0, 100)
end

-- What the card writes beside the slider.
function SoundPlan.volumeText(control: Control): string
	return if control.muted then "Muted" elseif control.volume <= 0 then "Off" else string.format("%d%%", control.volume)
end

-- The mute button's word: what a press will do.
function SoundPlan.muteText(control: Control): string
	return if control.muted then "Unmute" else "Mute"
end

-- The slider was moved to `share` of its length.
function SoundPlan.slid(control: Control, share: number): Control
	return { volume = SoundPlan.volumePercent(share), muted = false }
end

-- The mute button was pressed.
function SoundPlan.muteToggled(control: Control): Control
	return { volume = control.volume, muted = not control.muted }
end

-- A control from what the game has (a share 0 to 1 and a mute), and back.
function SoundPlan.controlOf(volume: number, muted: boolean): Control
	return { volume = math.clamp(math.floor(volume * 100 + 0.5), 0, 100), muted = muted == true }
end

------------------------------------------------------------------------------------------
-- Classes: what kind of moment a cue is. The class sets the cue's bus, how important it is,
-- how many of it may sound at once, what happens when it is full ("steal": the oldest gives
-- way; "drop": the new one is not played) and what reduced motion does to it ("keep" or
-- "drop"). A cue may override any of these.
--   alert    the game calling the player: the oven, a guest about to leave
--   confirm  a result the server has accepted; waits behind a gate
--   refuse   a result the server (or a rule) has refused: its own dry sound
--   outcome  something landing or finishing: a stamp, a card, a total
--   count    one contact of a tally: a coin, an XP tick. Thinned by a gap, not by dropping:
--            when three are still ringing the oldest (by then a tail) gives way
--   touch    the hand on the interface: a press, a tab
--   travel   air: something flying or sliding. Decoration, so reduced motion drops it
--   texture  a tool following the hand (Phase 3)
--   room, music

export type Class = { bus: string, priority: number, voices: number, full: string, reduced: string }

SoundPlan.CLASSES = {
	alert = { bus = "alert", priority = 90, voices = 2, full = "steal", reduced = "keep" },
	confirm = { bus = "outcome", priority = 70, voices = 2, full = "steal", reduced = "keep" },
	refuse = { bus = "outcome", priority = 70, voices = 1, full = "steal", reduced = "keep" },
	outcome = { bus = "outcome", priority = 60, voices = 3, full = "steal", reduced = "keep" },
	count = { bus = "outcome", priority = 40, voices = 3, full = "steal", reduced = "keep" },
	touch = { bus = "touch", priority = 30, voices = 2, full = "steal", reduced = "keep" },
	travel = { bus = "touch", priority = 20, voices = 2, full = "steal", reduced = "drop" },
	texture = { bus = "tool", priority = 40, voices = 1, full = "steal", reduced = "keep" },
	room = { bus = "room", priority = 10, voices = 1, full = "steal", reduced = "keep" },
	music = { bus = "music", priority = 5, voices = 1, full = "steal", reduced = "keep" },
} :: { [string]: Class }

------------------------------------------------------------------------------------------
-- Layers and cues.

-- One recording inside a cue.
export type Layer = {
	src: string, -- a slot of SOURCES
	gain: number, -- dB, 0 = the recording at full volume
	pitch: number, -- playback speed
	at: number, -- seconds after the cue is asked
	over: number?, -- seconds after which it is over, whatever the file's length
	from: number?, -- the part of the file that is played, in seconds of the file
	to: number?,
	swing: number?, -- +/- dB chosen afresh each time
	bend: number?, -- +/- share of the pitch chosen afresh each time (0.02 is 2 %)
}

-- A tally that climbs by itself: each contact that actually sounds takes the next step, and a
-- pause of `reset` seconds starts it again. `step` adds that share of pitch per contact up to
-- `max` contacts; `scale` lists the pitches instead, moving on every `every` contacts.
export type Climb = { step: number?, max: number?, scale: { number }?, every: number?, reset: number }

export type Cue = {
	means: string, -- the one thing it means, in plain words
	class: string,
	layers: { Layer },
	-- Other ways of saying the same thing: one is picked each time, never the same twice
	-- running (Phase 2 fills these).
	variants: { { Layer } }?,
	-- The same moment at different sizes (a grade's party, a crown or none): the screen passes
	-- `tier` and the sheet picks; out of range clamps to the nearest.
	tiers: { { Layer } }?,
	-- A position in a run (the third guest, the second cut): the screen passes `step` and the
	-- sheet turns it into a pitch. `scale` lists pitches (the last one is held, or with `wrap`
	-- the list starts again); `rise` adds that share of pitch for each step after the first.
	scale: { number }?,
	wrap: boolean?,
	rise: number?,
	climb: Climb?,
	bus: string?,
	priority: number?,
	voices: number?,
	full: string?,
	reduced: string?,
	-- Shortest time between two of it; a request inside the gap is not played. With
	-- `closing`, the last of a run (step == of) is played anyway once that much has passed.
	gap: number?,
	closing: number?,
	-- Not played for `quiet[2]` seconds after cue `quiet[1]` started (a tab does not click on
	-- top of the press that chose it).
	quiet: { any }?,
	gate: string?, -- the confirmation it waits for
	group: string?, -- what stops it: the screen or run it belongs to
	duck: { [string]: number }?, -- dB by which it lowers other buses while it sounds
	hold: number?, -- for how long
}

-- The voices of the old sheet, kept as presets so a cue can still be written the way the old
-- calls were (a voice, a pitch, a share of the voice's own volume) and sound as it did.
--   note   the marimba an octave up        bell  the vibraphone
--   thump  the marimba two octaves down    whoosh the client's swoosh
--   tick   the client's click, soft        tab   the same click at the reference level
--   clink  the coin                        screen the swoosh, quicker, under a screen change
export type Voice = { src: string, gain: number, pitch: number, over: number? }

SoundPlan.VOICE = {
	clink = { src = "coin", gain = SoundPlan.db(0.45), pitch = 1 },
	note = { src = "marimba", gain = SoundPlan.db(0.3), pitch = 2, over = 0.7 },
	bell = { src = "vibes", gain = SoundPlan.db(0.2), pitch = 1, over = 1.1 },
	thump = { src = "marimba", gain = SoundPlan.db(0.42), pitch = 0.5, over = 0.55 },
	-- The two air voices were 0.13 and 0.14 until the Lab's reading: with the swoosh stored at
	-- a peak of -14 dB they were heard near -32 dB, some 20 dB under the notes. Lifted 8 dB,
	-- to about the level of a button press.
	whoosh = { src = "swoosh", gain = SoundPlan.db(0.32), pitch = 1, over = 0.4 },
	tick = { src = "click", gain = SoundPlan.db(0.2), pitch = 1, over = NavPlan.T.clickOver },
	tab = { src = "click", gain = SoundPlan.db(0.3), pitch = 1, over = NavPlan.T.clickOver },
	screen = { src = "swoosh", gain = SoundPlan.db(0.34), pitch = 1.25, over = NavPlan.T.swishOver },
} :: { [string]: Voice }

-- A layer written as the old calls were: voice, pitch, share of the voice's volume, delay.
local function v(voice: string, pitch: number?, share: number?, at: number?, over: number?): Layer
	local p = SoundPlan.VOICE[voice]
	return {
		src = p.src,
		gain = p.gain + SoundPlan.db(share or 1),
		pitch = p.pitch * (pitch or 1),
		at = at or 0,
		over = over or p.over,
	}
end
SoundPlan.voiceLayer = v

-- The notes of the one scale the old sheet is tuned to, as playback speeds of the `note`
-- voice (C5 = 1). Kept only until Phase 2 replaces the tuned sounds.
local NOTE = { G4 = 3 / 4, C5 = 1, D5 = 9 / 8, E5 = 5 / 4, G5 = 3 / 2, A5 = 5 / 3, C6 = 2, E6 = 5 / 2, G6 = 3 }
SoundPlan.NOTE = NOTE

-- A run of coins: at most one contact this often (the visuals land one every 55 ms; a contact
-- for each is the "machine gun" of the audit). Twelve coins make five contacts.
SoundPlan.COIN_GAP = 0.15
SoundPlan.COIN_CLOSING = 0.06

SoundPlan.CUES = {
	---------------------------------------------------------------------------------------
	-- The hand on the interface.
	["ui.press"] = { means = "a button goes down", class = "touch", layers = { v("tick", 1, 0.7) }, voices = 3 },
	["ui.tab"] = { means = "a tab is chosen", class = "touch", layers = { v("tab") }, quiet = { "ui.press", 0.3 } },
	["ui.screen"] = { means = "the screens change", class = "travel", layers = { v("screen") } },
	["ui.volume"] = { means = "the volume control's sample: how loud the game is now", class = "touch", layers = { v("clink") }, voices = 1 },
	["ui.refused"] = { means = "the server said no to what was pressed", class = "refuse", layers = { v("thump", 1, 0.5) } },

	---------------------------------------------------------------------------------------
	-- The oven calling. Told apart with the eyes shut: Ready is one high ring that hangs,
	-- Overdone two mid knocks, Burnt one low knock that stops dead, the warning a dry double
	-- tick that quickens. Only Ready rings the bell at this pitch (see `problems`).
	-- Levels from the Lab's reading (24 Dec): Ready was heard 14 dB under Overdone and Burnt
	-- (-33 against -19 dB on average) and is lifted to 5 dB under them, about as loud to the
	-- ear for a higher note; the warning's two clicks are lifted 4 dB; taking a pizza out was
	-- at -40 dB, under anything a phone plays, and is now the plain air voice.
	["oven.ready"] = { means = "a pizza is ready to take out", class = "alert", group = "oven", layers = { v("bell", 1.5, 1.2) }, duck = { tool = -5, room = -6 }, hold = 0.6 },
	["oven.overdone"] = { means = "a pizza has gone past ready", class = "alert", group = "oven", layers = { v("thump", 1.5, 0.6, 0, 0.3), v("thump", 1.5, 0.5, 0.15, 0.3) }, duck = { tool = -5, room = -6 }, hold = 0.5 },
	["oven.burnt"] = { means = "a pizza has burnt", class = "alert", group = "oven", layers = { v("thump", 0.8, 0.7, 0, 0.22), v("thump", 0.53, 0.5, 0, 0.3) }, duck = { tool = -5, room = -6 }, hold = 0.5 },
	["oven.warning"] = { means = "a pizza is about to burn", class = "alert", group = "oven", priority = 80, layers = { v("tick", 1, 1.6), v("tick", 1, 1.6, 0.09) }, voices = 2 },
	["oven.in"] = { means = "a pizza is in the oven", class = "outcome", layers = { v("thump", 1.2, 0.45) } },
	["oven.out"] = { means = "a pizza is taken out of the oven", class = "confirm", gate = "takeOut", layers = { v("whoosh", 1.1, 1) } },
	["oven.on"] = { means = "an oven is switched on", class = "outcome", layers = { v("thump", 1, 0.9), v("note", 1, 0.6) } },

	---------------------------------------------------------------------------------------
	-- Orders.
	["order.ticket.land"] = { means = "a ticket lands on the rail", class = "outcome", layers = { v("thump", 1.5, 0.3) } },
	["order.ticket.fly"] = { means = "a ticket flies to the rail", class = "travel", layers = { v("whoosh", 1.3, 0.35) } },

	---------------------------------------------------------------------------------------
	-- Make.
	["make.excellent"] = { means = "a step is done excellently", class = "outcome", layers = { v("thump", 1.3, 0.5), v("note", 3 / 2, 0.55), v("bell", 5 / 2, 0.45) }, voices = 1 },

	---------------------------------------------------------------------------------------
	-- Cut. One contact for every cut the server has credited, the last one different.
	["cut.made"] = { means = "a cut is credited", class = "outcome", layers = { v("tick", 1, 0.7) }, scale = { 1, 9 / 8, 5 / 4, 3 / 2 }, voices = 4 },
	["cut.done"] = { means = "the last cut is credited", class = "outcome", layers = { v("bell", 2, 0.6) }, voices = 1 },
	["cut.refused"] = { means = "a cut is refused", class = "refuse", layers = { v("note", 0.7, 0.5), v("note", 0.53, 0.5, 0.11) } },
	["cut.full"] = { means = "no cuts are left", class = "refuse", layers = { v("thump", 1, 0.5) } },

	---------------------------------------------------------------------------------------
	-- The serve payoff and the receipt.
	["receipt.coin"] = { means = "a line of the receipt pays", class = "count", layers = { v("clink") }, climb = { step = 0.03, max = 4, reset = 0.6 }, gap = 0.05 },
	["receipt.stamp"] = { means = "the Done stamp lands", class = "outcome", layers = {} }, -- unchosen: silent until a sound is picked
	["result.coin"] = { means = "the pay of a plain result card lands", class = "count", layers = { v("clink") }, gap = 0.05 },

	---------------------------------------------------------------------------------------
	-- The grade card.
	["grade.fly"] = { means = "the grade card flies in", class = "travel", group = "grade", layers = { v("whoosh", 1.3, 0.6) } },
	["grade.ring"] = { means = "the grade ring starts", class = "touch", group = "grade", layers = { v("tick", 1.4, 0.4) } },
	["grade.hit"] = {
		means = "the grade lands",
		class = "outcome",
		group = "grade",
		voices = 1,
		layers = { v("thump", 1.2, 0.5) },
		-- By the size of the party: none, small, big, crown.
		tiers = {
			{ v("thump", 1.2, 0.5) },
			{ v("thump", 1.2, 0.9), v("note", NOTE.C5, 0.6, 0.04), v("note", NOTE.E5, 0.6, 0.04) },
			{ v("thump", 0.9, 0.9), v("note", NOTE.C5, 0.6, 0.04), v("note", NOTE.E5, 0.6, 0.04), v("note", NOTE.G5, 0.6, 0.04) },
			{ v("thump", 0.9, 0.9), v("note", NOTE.C5, 0.6, 0.04), v("note", NOTE.E5, 0.6, 0.04), v("note", NOTE.G5, 0.6, 0.04), v("bell", NOTE.C6, 0.5, 0.08) },
		},
	},
	["grade.stamp"] = {
		means = "the grade's stamp lands",
		class = "outcome",
		group = "grade",
		voices = 1,
		layers = { v("thump", 1.3, 0.55) },
		-- Plain, with a party, with the crown.
		tiers = {
			{ v("thump", 1.3, 0.55) },
			{ v("thump", 1.3, 0.55), v("note", NOTE.G5, 0.6, 0.03) },
			{ v("thump", 1.3, 0.55), v("note", NOTE.G5, 0.6, 0.03), v("bell", NOTE.E6, 0.5, 0.07) },
		},
	},
	["grade.part"] = { means = "a part of the grade is shown", class = "touch", group = "grade", layers = { v("tick", 1.25, 0.35) }, rise = 0.04, voices = 4 },
	["grade.coin"] = { means = "a coin of the grade lands in the wallet", class = "count", group = "grade", layers = { v("clink") }, climb = { step = 0.03, max = 4, reset = 0.6 }, gap = SoundPlan.COIN_GAP, closing = SoundPlan.COIN_CLOSING },

	---------------------------------------------------------------------------------------
	-- Shift Complete.
	["summary.panel"] = { means = "the Shift Complete card lands", class = "outcome", group = "summary", layers = { v("thump", 1, 0.7) }, voices = 1 },
	["summary.guest"] = { means = "a guest of the shift is counted", class = "outcome", group = "summary", layers = { v("note", 1, 0.5) }, scale = { 1, 9 / 8, 5 / 4, 3 / 2, 5 / 3, 2, 9 / 4, 5 / 2 }, wrap = true, voices = 8 },
	["summary.coins"] = { means = "the coins of the shift arrive", class = "outcome", group = "summary", layers = { v("thump", 1.5, 0.6) }, voices = 1 },
	["summary.coin"] = { means = "a coin of the shift lands in the total", class = "count", group = "summary", layers = { v("clink") }, climb = { step = 0.03, max = 4, reset = 0.6 }, gap = SoundPlan.COIN_GAP, closing = SoundPlan.COIN_CLOSING },
	["summary.coin.tick"] = { means = "the coin total counts up", class = "count", group = "summary", layers = { v("clink", 1.06, 0.4) } },
	["summary.coins.done"] = { means = "the coin total is final", class = "outcome", group = "summary", layers = { v("note", 3 / 2, 0.7), v("note", 2, 0.7, 0.08) }, voices = 1 },
	["summary.xp.tick"] = { means = "the XP counts up", class = "count", group = "summary", layers = { v("note", 1, 0.45) }, climb = { scale = { 1, 9 / 8, 5 / 4, 3 / 2, 5 / 3, 2 }, every = 3, reset = 0.6 }, voices = 4 },
	["summary.xp.done"] = { means = "the XP is final", class = "outcome", group = "summary", layers = { v("note", 5 / 4, 0.7), v("note", 3 / 2, 0.7, 0.08) }, voices = 1 },
	["summary.settled"] = { means = "the rewards were skipped to their totals", class = "outcome", group = "summary", layers = { v("clink") }, voices = 1 },
	["summary.rank"] = { means = "a new level is reached", class = "outcome", group = "summary", layers = { v("thump", 1, 0.9), v("note", 1, 0.6) }, voices = 1 },

	---------------------------------------------------------------------------------------
	-- The shop, goals and stars. A purchase and a star no longer ring the Ready bell.
	["shop.open"] = { means = "the shop slides open or shut", class = "travel", group = "shop", layers = { v("whoosh", 1, 0.35) } },
	["shop.deal"] = { means = "a shop card is dealt", class = "touch", group = "shop", layers = { v("note", 1, 0.35) }, rise = 0.12, voices = 6 },
	["shop.coin"] = { means = "a coin is paid", class = "count", group = "shop", layers = { v("clink") }, climb = { step = 0.03, max = 4, reset = 0.6 }, gap = SoundPlan.COIN_GAP, closing = SoundPlan.COIN_CLOSING },
	["shop.bought"] = { means = "a purchase is yours", class = "confirm", gate = "purchase", group = "shop", layers = { v("thump", 1, 0.55), v("note", NOTE.C5, 0.6, 0.02), v("note", NOTE.G5, 0.6, 0.11) }, voices = 1 },
	["star.note"] = { means = "a point of the star is counted", class = "outcome", layers = { v("note", 1, 0.4) }, rise = 0.12, voices = 6 },
	["star.earned"] = { means = "a star is earned", class = "outcome", layers = { v("thump", 1.3, 0.5), v("note", NOTE.E5, 0.6, 0.02), v("note", NOTE.C6, 0.6, 0.1) }, voices = 1 },

	---------------------------------------------------------------------------------------
	-- The counter's restoration (the first interactive upgrade; its own branch asks for these
	-- as voices from RestorePlan.CUE today). The same voices, pitches and levels under names,
	-- so nothing sounds different when its calls take them, a skip can end them as one group,
	-- and the Booth can play each by itself. Its wet, wood and metal sounds are Phase 4's,
	-- with cleared recordings.
	["restore.grab"] = { means = "the loose board is taken hold of", class = "touch", group = "restore", layers = { v("tick", 0.7, 0.5) }, voices = 1 },
	["restore.popA"] = { means = "the board's first fixing gives", class = "outcome", group = "restore", layers = { v("tick", 1.25, 0.55) }, voices = 1 },
	["restore.popB"] = { means = "the board's second fixing gives", class = "outcome", group = "restore", layers = { v("tick", 1.5, 0.6) }, voices = 1 },
	["restore.clack"] = { means = "the board comes away", class = "outcome", group = "restore", layers = { v("thump", 1.4, 0.45) }, voices = 1 },
	["restore.press"] = { means = "the sponge is pressed to the counter", class = "touch", group = "restore", layers = { v("tick", 0.6, 0.35) }, voices = 1 },
	-- One for each finished cabinet (`step` 1 to 3), an eighth higher each time, ringing over
	-- the one before; then the stamp, once, when the third is done.
	["restore.clean"] = { means = "a cabinet is scrubbed clean", class = "outcome", group = "restore", layers = { v("note", 3 / 2, 0.4) }, rise = 0.125, voices = 3 },
	["restore.squeaky"] = { means = "the whole counter is clean: the squeaky-clean stamp lands", class = "outcome", group = "restore", layers = { v("note", 2, 0.5) }, voices = 1 },

	---------------------------------------------------------------------------------------
	-- The level-up. Its long run before the choice still asks for voices (below) until Phase 2
	-- rebuilds it; the choice itself is named, because it waits for the server.
	["levelup.card.press"] = { means = "a perk card is pressed", class = "touch", group = "levelup", layers = { v("tick", 1, 0.7) } },
	-- The pick is a celebration, so it waits behind the gate for the save's yes (the card asks
	-- for it once the choice is saved, never at the press). Its notes are the card's own of
	-- before, written here against the moment the chosen card springs.
	["levelup.pick"] = {
		means = "the perk choice is saved: the pick is yours",
		class = "confirm",
		gate = "perk",
		group = "levelup",
		voices = 1,
		layers = {
			v("note", NOTE.C5, 0.75),
			v("note", NOTE.E5, 0.75, 0.055),
			v("note", NOTE.G5, 0.75, 0.11),
			v("note", NOTE.C6, 0.75, 0.165),
			v("note", NOTE.E6, 0.75, 0.22),
			v("bell", NOTE.G6, 0.5, 0.3),
		},
	},
	["levelup.pick.own"] = {
		means = "the chosen perk's own sound",
		class = "confirm",
		gate = "perk",
		group = "levelup",
		voices = 1,
		layers = { v("note", NOTE.G5, 0.55, 0.12), v("note", NOTE.A5, 0.55, 0.23), v("note", NOTE.C6, 0.55, 0.34) },
		-- By how the perk's picture moves: 1 coins flip, 2 the bell rattles, 3 anything else.
		tiers = {
			{ v("clink", 1.04, 0.5, 0.1), v("clink", 1.08, 0.5, 0.2), v("clink", 1.12, 0.5, 0.28), v("clink", 1.16, 0.5, 0.4), v("clink", 1.2, 0.5, 0.5) },
			{ v("tick", 1.9, 0.4, 0.05), v("tick", 1.9, 0.4, 0.1), v("tick", 1.9, 0.4, 0.15), v("tick", 1.9, 0.4, 0.2), v("tick", 1.9, 0.4, 0.25), v("tick", 1.9, 0.4, 0.3), v("tick", 1.9, 0.4, 0.35) },
			{ v("note", NOTE.G5, 0.55, 0.12), v("note", NOTE.A5, 0.55, 0.23), v("note", NOTE.C6, 0.55, 0.34) },
		},
	},
	["levelup.pick.check"] = { means = "the check stamps onto the chosen perk", class = "confirm", gate = "perk", group = "levelup", voices = 1, layers = { v("thump", 1.4, 0.45), v("note", NOTE.C6, 0.5, 0.02) } },
	["levelup.refused"] = { means = "the perk choice was refused", class = "refuse", group = "levelup", layers = { v("note", 0.7, 0.5), v("note", 0.53, 0.5, 0.11) } },

	---------------------------------------------------------------------------------------
	-- The old voices, for callers that still ask for a voice at a pitch (the level-up's run,
	-- the counter restoration). Generous limits: these carry chords. `voice.whoosh` is travel.
	["voice.note"] = { means = "(old call) a marimba note", class = "outcome", layers = { v("note") }, voices = 12 },
	["voice.bell"] = { means = "(old call) a vibraphone note", class = "outcome", layers = { v("bell") }, voices = 6 },
	["voice.thump"] = { means = "(old call) a low knock", class = "outcome", layers = { v("thump") }, voices = 6 },
	["voice.whoosh"] = { means = "(old call) air", class = "travel", layers = { v("whoosh") }, voices = 3 },
	["voice.tick"] = { means = "(old call) a click", class = "touch", layers = { v("tick") }, voices = 6 },
	["voice.clink"] = { means = "(old call) a coin", class = "count", layers = { v("clink") }, voices = 4 },
	-- The old hooks, for callers that have not been given a name of their own yet.
	["coin"] = { means = "(old call) a coin of a payout", class = "count", layers = { v("clink") }, climb = { step = 0.03, max = 4, reset = 0.6 }, gap = SoundPlan.COIN_GAP, closing = SoundPlan.COIN_CLOSING },
	["land"] = { means = "(old call) something lands", class = "outcome", layers = { v("thump", 1, 0.7) } },
} :: { [string]: Cue }

-- What the old hooks ask for now (Sounds fills Motion.hooks with these).
SoundPlan.HOOK = {
	press = "ui.press",
	tab = "ui.tab",
	screen = "ui.screen",
	clink = "coin",
	stamp = "receipt.stamp",
	coinTick = "summary.coin.tick",
	xpTick = "summary.xp.tick",
	impact = { coins = "summary.coins", rank = "summary.rank", panel = "summary.panel", other = "land" },
	complete = { coins = "summary.coins.done", xp = "summary.xp.done", other = "summary.xp.done" },
}

------------------------------------------------------------------------------------------
-- Reading the sheet.

export type Resolved = { cue: Cue, bus: string, priority: number, voices: number, full: string, reduced: string }

-- A cue with its class's defaults filled in (nil: no such cue).
function SoundPlan.resolve(name: string): Resolved?
	local cue = SoundPlan.CUES[name]
	if not cue then
		return nil
	end
	local class = SoundPlan.CLASSES[cue.class]
	if not class then
		return nil
	end
	return {
		cue = cue,
		bus = cue.bus or class.bus,
		priority = cue.priority or class.priority,
		voices = cue.voices or class.voices,
		full = cue.full or class.full,
		reduced = cue.reduced or class.reduced,
	}
end

-- The pitch a position in a run adds (1: none).
function SoundPlan.stepPitch(cue: Cue, step: number?): number
	if not step then
		return 1
	end
	local n = math.max(1, math.floor(step))
	if cue.scale then
		local i = if cue.wrap then (n - 1) % #cue.scale + 1 else math.min(n, #cue.scale)
		return cue.scale[i]
	end
	if cue.rise then
		return 1 + cue.rise * (n - 1)
	end
	return 1
end

-- The pitch of the `count`-th contact (from 1) of a tally that climbs by itself.
function SoundPlan.climbPitch(climb: Climb, count: number): number
	local n = math.max(1, count)
	if climb.scale then
		local i = math.min(#climb.scale, 1 + (n - 1) // (climb.every or 1))
		return climb.scale[i]
	end
	return 1 + (climb.step or 0) * (math.min(n, climb.max or n) - 1)
end

-- Which layers a request plays: a tier when the cue has tiers and one is asked for, else a
-- variant other than the last one picked (`last`, `roll` a number in [0, 1)), else the cue's
-- own. Returns the layers and the index of the variant picked (0: none).
function SoundPlan.pick(cue: Cue, tier: number?, last: number?, roll: number?): ({ Layer }, number)
	if cue.tiers and tier then
		return cue.tiers[math.clamp(math.floor(tier), 1, #cue.tiers)], 0
	end
	local variants = cue.variants
	if variants and #variants > 0 then
		local n = #variants
		if n == 1 then
			return variants[1], 1
		end
		-- One of the others: never the same twice running.
		local skip = if last and last >= 1 and last <= n then last else 0
		local choices = if skip > 0 then n - 1 else n
		local i = 1 + math.floor(math.clamp(roll or 0, 0, 0.999999) * choices)
		if skip > 0 and i >= skip then
			i += 1
		end
		return variants[i], i
	end
	return cue.layers, 0
end

-- How long a cue takes from being asked to its last layer being over, in seconds (a layer
-- with no `over` counts `unknown`, the length of a file not yet measured).
function SoundPlan.length(layers: { Layer }, unknown: number?): number
	local longest = 0
	for _, layer in layers do
		longest = math.max(longest, layer.at + (layer.over or unknown or 0))
	end
	return longest
end

-- The loudest layer of a cue in dB (nil: silent).
function SoundPlan.loudest(layers: { Layer }): number?
	local top: number? = nil
	for _, layer in layers do
		if not top or layer.gain > top then
			top = layer.gain
		end
	end
	return top
end

------------------------------------------------------------------------------------------
-- Reduced motion: a screen that shows its end state at once still says what happened, as a
-- short run of the outcome cues, one after another (nothing travels, nothing tallies).
-- Shift Complete: the card, the coins' total, the XP's total and, on a new level, the rank.

export type Beat = { at: number, cue: string }

SoundPlan.REDUCED_GAP = 0.32

function SoundPlan.reducedSummary(facts: { coins: number, xp: number, levelled: boolean }): { Beat }
	local run: { Beat } = { { at = 0, cue = "summary.panel" } }
	local at = SoundPlan.REDUCED_GAP
	if facts.coins > 0 then
		table.insert(run, { at = at, cue = "summary.coins.done" })
		at += SoundPlan.REDUCED_GAP
	end
	if facts.xp > 0 then
		table.insert(run, { at = at, cue = "summary.xp.done" })
		at += SoundPlan.REDUCED_GAP
	end
	if facts.levelled then
		table.insert(run, { at = at, cue = "summary.rank" })
	end
	return run
end

------------------------------------------------------------------------------------------
-- The sheet checks itself: every problem as a line of text (none: {}). The offline check
-- fails on any, and the engine prints them in Studio.

local function same(a: number, b: number): boolean
	return math.abs(a - b) <= 0.03 * math.max(math.abs(a), math.abs(b))
end

function SoundPlan.problems(): { string }
	local out: { string } = {}
	local function bad(name: string, why: string)
		table.insert(out, name .. ": " .. why)
	end
	for _, bus in SoundPlan.BUS_ORDER do
		if not SoundPlan.BUSES[bus] then
			bad("bus " .. bus, "is in the order but has no entry")
		end
	end
	for name, class in SoundPlan.CLASSES do
		if not SoundPlan.BUSES[class.bus] then
			bad("class " .. name, "plays on an unknown bus")
		end
	end
	for name, voice in SoundPlan.VOICE do
		if not SoundPlan.SOURCES[voice.src] then
			bad("voice " .. name, "uses an unknown source")
		end
	end
	local function layersOf(cue: Cue): { { Layer } }
		local all = { cue.layers }
		for _, list in cue.variants or {} do
			table.insert(all, list)
		end
		for _, list in cue.tiers or {} do
			table.insert(all, list)
		end
		return all
	end
	for name, cue in SoundPlan.CUES do
		local r = SoundPlan.resolve(name)
		if not r then
			bad(name, "has an unknown class")
			continue
		end
		if type(cue.means) ~= "string" or cue.means == "" then
			bad(name, "does not say what it means")
		end
		if not SoundPlan.BUSES[r.bus] then
			bad(name, "plays on an unknown bus")
		end
		if r.full ~= "steal" and r.full ~= "drop" then
			bad(name, "has an unknown rule for when it is full")
		end
		if r.reduced ~= "keep" and r.reduced ~= "drop" then
			bad(name, "has an unknown reduced-motion rule")
		end
		if r.voices < 1 then
			bad(name, "may never sound")
		end
		-- Reduced motion drops travel and nothing else.
		if (cue.class == "travel") ~= (r.reduced == "drop") then
			bad(name, "reduced motion drops travel sounds and only those")
		end
		-- A celebration waits for its confirmation; nothing else may.
		if cue.class == "confirm" and not cue.gate then
			bad(name, "is a confirmation with no gate")
		end
		if cue.class ~= "confirm" and cue.gate then
			bad(name, "has a gate but is not a confirmation")
		end
		if cue.duck then
			for bus in cue.duck do
				if not SoundPlan.BUSES[bus] then
					bad(name, "lowers an unknown bus")
				elseif bus == r.bus then
					bad(name, "lowers its own bus")
				end
			end
		end
		if cue.quiet and not SoundPlan.CUES[cue.quiet[1]] then
			bad(name, "is kept quiet by an unknown cue")
		end
		for _, layers in layersOf(cue) do
			for _, layer in layers do
				if not SoundPlan.SOURCES[layer.src] then
					bad(name, "uses an unknown source " .. tostring(layer.src))
				end
				if layer.gain > 0 then
					bad(name, "plays a recording above its full volume")
				end
				if layer.pitch <= 0 or layer.at < 0 then
					bad(name, "has a layer with a pitch or a delay that cannot be")
				end
			end
		end
	end
	-- One job per sound, for the alerts: no other cue may open with an alert's own opening
	-- (the same recording at the same pitch), and no two alerts may share one.
	for name, cue in SoundPlan.CUES do
		if cue.class ~= "alert" or #cue.layers == 0 then
			continue
		end
		local lead = cue.layers[1]
		for other, otherCue in SoundPlan.CUES do
			-- The old voices are parts, not moments: they have no pitch of their own.
			if other == name or string.sub(other, 1, 6) == "voice." then
				continue
			end
			for _, layers in layersOf(otherCue) do
				local first = layers[1]
				if first and first.src == lead.src and same(first.pitch, lead.pitch) and #layers == #cue.layers then
					bad(name, "shares its sound with " .. other)
				end
				-- The bell at Ready's pitch belongs to Ready wherever it sits in a cue.
				if name == "oven.ready" then
					for _, layer in layers do
						if layer.src == lead.src and same(layer.pitch, lead.pitch) then
							bad(name, "its bell also rings in " .. other)
						end
					end
				end
			end
		end
	end
	table.sort(out)
	return out
end

return SoundPlan
