--!strict
-- Player progress persistence.
-- Rules: a failed or unavailable load never writes (so it can't overwrite real data);
-- rewards are committed once per shift id inside UpdateAsync, so retries and parallel
-- sessions cannot pay a shift twice. A shift's commit settles as "saved" (in the DataStore),
-- "session" (kept for this session only, by design: the load failed or saving is
-- unavailable) or "retry" (the write failed, or its reply was lost; the caller keeps the
-- receipt to commit again). A profile keeps the store it was loaded from and a receipt the
-- store its shift began on; a receipt is only ever written to that same store, so nothing
-- earned on a test store can reach the real save.

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Progression = require(Shared.Progression)
local Recipes = require(Shared.Recipes)
local SaveBackend = require(script.Parent.SaveBackend)

local RECENT_SHIFT_LIMIT = 30
local RETRIES = 3

-- Save format (code audit 2026-11-30 item 3). Version 1 had no version number. Version 2 adds
-- `version`, keeps every field it does not know (top level, inside `businesses` and inside the
-- pizzeria) so a newer server's additions survive an older server's write, checks every number
-- (not a number, NaN, infinite or negative counts as 0; fractions round down), and holds the
-- pizzeria's own progress under businesses.pizzeria (upgrades bought, perks chosen and, since
-- 18 Dec 2026, pizzas served). Coins
-- (`tips`) and `xp` stay at the top level, where version 1 kept them, so nothing moves; they
-- belong to the pizzeria while it is the only business. A save written by a newer version
-- than this server knows is played without saving (status "newer"), never written over.
local VERSION = 2
local KNOWN_FIELDS = { version = true, tips = true, xp = true, shiftsCompleted = true, recentShiftIds = true, unlockedRecipes = true, tutorialBonusPaid = true, tutorialBonusReceipt = true, businesses = true, settings = true }
-- `settings` was added on 24 Dec 2026 (the sound overhaul) and is optional: it is written only
-- once the player has moved the game's own volume or its mute, so every earlier save loads and
-- is written back as it was. It holds settings.sound = { volume (0 to 100), muted }; any other
-- key inside `settings` or inside `sound` is kept and written back unchanged.
-- `bought` and `met` were added on 23 Dec 2026 and are optional: `bought` is written only once
-- an upgrade is bought on a server that knows it, `met` only once such an upgrade's welcome is
-- met, so every earlier save loads and is written back as it was.
local KNOWN_BUSINESS_FIELDS = { upgrades = true, perks = true, served = true, bought = true, met = true }

-- The game's own volume, a whole number of percent, and its mute.
export type Sound = { volume: number, muted: boolean }

-- tutorialBonusReceipt records which shift the one-time bonus was paid to and how much, so a
-- retry after a lost reply reports the same payment instead of guessing.
export type Data = {
	tips: number,
	xp: number,
	shiftsCompleted: number,
	recentShiftIds: { string },
	unlockedRecipes: { string },
	tutorialBonusPaid: boolean,
	tutorialBonusReceipt: { shiftId: string, coins: number }?,
	-- The pizzeria's progress (Progression.Business), format v2.
	pizzeria: Progression.Business,
	-- Fields this version does not know, written back unchanged (format v2): top-level ones,
	-- other businesses, and the pizzeria's own.
	unknown: { [string]: any },
	otherBusinesses: { [string]: any },
	pizzeriaUnknown: { [string]: any },
	-- Upgrade ids this server does not sell (bought on a newer one): kept and written back.
	unknownUpgrades: { string },
	-- The player's own sound setting (optional; see KNOWN_FIELDS), and what else `settings` and
	-- its `sound` held, written back unchanged.
	sound: Sound?,
	settingsUnknown: { [string]: any },
	soundUnknown: { [string]: any },
	-- The version the save was written with, when newer than SaveService.VERSION.
	newer: number?,
}
-- store: where this profile was loaded from; every write for it goes there (nil: no store).
-- recovered: after a failed load, the save a later background load read (retryFailedLoad);
-- the profile switches to it when the next shift starts (adoptRecovered).
export type Profile = { status: string, data: Data, message: string?, store: any?, recovered: Data? }
-- One finished shift's rewards, fixed when it ends and committed unchanged on every attempt.
-- store: the store of the profile the shift began on.
export type Receipt = { shiftId: string, tips: number, xp: number, tutorialBonus: number?, store: any?, completedShiftDay: number?, served: number? }
-- bonusPaid is what the save paid this shift as its tutorial bonus; nil when unknown (retry).
export type Outcome = { state: string, bonusPaid: number?, message: string? }

local SaveService = {}
SaveService.VERSION = VERSION
SaveService.profiles = {} :: { [Player]: Profile }

-- Test hook: when true, loads fail as if the DataStore were down (test and memory stores only).
SaveService.simulateLoadFailure = false

-- Where saves go, chosen once before any store is opened (SaveBackend): kind is "production",
-- "test" (an isolated test DataStore) or "memory" (a FakeStore).
local selected = SaveBackend.select()
SaveService.backend = table.freeze({ kind = selected.kind, name = selected.name })
-- The production DataStore, only in a production runtime; nil in a test or memory one, which
-- never opens it.
SaveService.productionStore = if selected.kind == "production" then selected.store else nil :: any
local storeError: string? = selected.error
-- The store new loads use. The Studio save-flow hook (TestStore) and tests swap in a FakeStore;
-- profiles already loaded keep their own.
SaveService.store = selected.store :: any
-- Waits between attempts; tests make it instant.
SaveService.retryWait = task.wait

-- What kind of store this is: "production", "test", "memory" or "none". Anything else counts
-- as production, so test-only commands fail closed.
function SaveService.kindOf(store: any): string
	if store == nil then
		return "none"
	elseif store == SaveService.productionStore then
		return "production"
	elseif type(store) == "table" and (store.kind == "test" or store.kind == "memory") then
		return store.kind
	end
	return "production"
end

local function defaultData(): Data
	return {
		tips = 0,
		xp = 0,
		shiftsCompleted = 0,
		recentShiftIds = {},
		unlockedRecipes = table.clone(Recipes.Starting),
		tutorialBonusPaid = false,
		pizzeria = { upgrades = {}, perks = {}, served = 0 },
		unknown = {},
		otherBusinesses = {},
		pizzeriaUnknown = {},
		unknownUpgrades = {},
		settingsUnknown = {},
		soundUnknown = {},
	}
end

-- A count read from a save: a whole number from 0 up; anything else (missing, NaN, infinite,
-- negative) is 0, and a fraction rounds down.
local function count(v: any): number
	if type(v) ~= "number" or v ~= v or v == math.huge or v < 0 then
		return 0
	end
	return math.floor(v)
end
SaveService.count = count

-- A sound setting from untrusted values (a save, or a client's request): nil unless the volume
-- is a number from 0 to 100; the volume as a whole percent, and muted only for a plain true.
function SaveService.soundFrom(volume: any, muted: any): Sound?
	if type(volume) ~= "number" or volume ~= volume or volume < 0 or volume > 100 then
		return nil
	end
	return { volume = math.floor(volume + 0.5), muted = muted == true }
end

-- What each player has asked for this session, until a write carries it into the save. Kept
-- beside the profiles (not in them: a recovered or reloaded profile is a new table).
local wantedSound: { [Player]: Sound } = {}

-- Puts the player's asked-for sound setting into `data`; true when that changed it.
local function applySound(player: Player, data: Data): boolean
	local want = wantedSound[player]
	if not want then
		return false
	end
	local have = data.sound
	if have and have.volume == want.volume and have.muted == want.muted then
		return false
	end
	data.sound = { volume = want.volume, muted = want.muted }
	return true
end

-- The pizzeria's progress from a save: known upgrade ids once each; one known perk per level
-- (from 2), the first one listed winning.
local function readBusiness(raw: any, data: Data)
	if type(raw) ~= "table" then
		return
	end
	for k, v in raw do
		if not KNOWN_BUSINESS_FIELDS[k] then
			data.pizzeriaUnknown[k] = v
		end
	end
	if type(raw.upgrades) == "table" then
		for _, id in raw.upgrades do
			if type(id) == "string" then
				local list = if Progression.UpgradeById[id] then data.pizzeria.upgrades else data.unknownUpgrades
				if not table.find(list, id) then
					table.insert(list, id)
				end
			end
		end
	end
	if type(raw.perks) == "table" then
		local seen = {}
		for _, p in raw.perks do
			if type(p) == "table" and type(p.id) == "string" and Progression.PerkById[p.id] then
				local level = count(p.level)
				if level >= 2 and not seen[level] then
					seen[level] = true
					table.insert(data.pizzeria.perks, { level = level, id = p.id })
				end
			end
		end
	end
	data.pizzeria.served = if type(raw.served) == "number" then count(raw.served) else nil
	-- When each upgrade was bought, in finished shifts (optional; see KNOWN_BUSINESS_FIELDS).
	-- Every id is kept, known here or not, so nothing a newer server wrote is lost.
	if type(raw.bought) == "table" then
		local bought: { [string]: number } = {}
		for id, at in raw.bought do
			if type(id) == "string" and type(at) == "number" then
				bought[id] = count(at)
			end
		end
		if next(bought) ~= nil then
			data.pizzeria.bought = bought
		end
	end
	-- Upgrades whose welcome was met (optional, as `bought`). Only a plain true counts.
	if type(raw.met) == "table" then
		local met: { [string]: boolean } = {}
		for id, done in raw.met do
			if type(id) == "string" and done == true then
				met[id] = true
			end
		end
		if next(met) ~= nil then
			data.pizzeria.met = met
		end
	end
end

-- Pizzas served before the save counted them: the tutorial's one and three for each shift after
-- it, the fewest those shifts can have had.
local function servedBefore(shiftsCompleted: number): number
	return if shiftsCompleted <= 0 then 0 else Config.Shift.tutorialCustomers + (shiftsCompleted - 1) * Config.Shift.customerCount
end

-- Levels reached give their recipes (Progression.Unlocks), whatever the save listed: a version
-- 1 save that already has the XP gets them on its first load.
local function grantLevelUnlocks(data: Data)
	local ids = table.clone(data.unlockedRecipes)
	for _, id in Progression.recipesThrough(Progression.levelAt(data.xp)) do
		table.insert(ids, id)
	end
	data.unlockedRecipes = Recipes.known(ids)
end
SaveService.grantLevelUnlocks = grantLevelUnlocks

local function sanitize(raw: any): Data
	local data = defaultData()
	if type(raw) == "table" then
		for k, v in raw do
			if type(k) ~= "string" or not KNOWN_FIELDS[k] then
				data.unknown[k] = v
			end
		end
		local version = count(raw.version)
		if version > SaveService.VERSION then
			data.newer = version
		end
		if type(raw.businesses) == "table" then
			for k, v in raw.businesses do
				if k ~= "pizzeria" then
					data.otherBusinesses[k] = v
				end
			end
			readBusiness(raw.businesses.pizzeria, data)
		end
		data.tips = count(raw.tips)
		data.xp = count(raw.xp)
		data.shiftsCompleted = count(raw.shiftsCompleted)
		local written = type(raw.businesses) == "table" and type(raw.businesses.pizzeria) == "table" and type(raw.businesses.pizzeria.served) == "number"
		if not written then
			data.pizzeria.served = servedBefore(data.shiftsCompleted)
		end
		-- Saves from before the flag existed count as used once they are past the tutorial.
		data.tutorialBonusPaid = if type(raw.tutorialBonusPaid) == "boolean" then raw.tutorialBonusPaid else data.shiftsCompleted > 0
		local receipt = raw.tutorialBonusReceipt
		if type(receipt) == "table" and type(receipt.shiftId) == "string" and type(receipt.coins) == "number" then
			data.tutorialBonusReceipt = { shiftId = receipt.shiftId, coins = count(receipt.coins) }
		end
		if type(raw.recentShiftIds) == "table" then
			for _, id in raw.recentShiftIds do
				if type(id) == "string" then
					table.insert(data.recentShiftIds, id)
				end
			end
		end
		-- The player's sound setting: a volume that is a number from 0 to 100 (rounded to a
		-- whole percent) with its mute; anything else reads as never set.
		if type(raw.settings) == "table" then
			for k, v in raw.settings do
				if k ~= "sound" then
					data.settingsUnknown[k] = v
				end
			end
			local sound = raw.settings.sound
			if type(sound) == "table" then
				for k, v in sound do
					if k ~= "volume" and k ~= "muted" then
						data.soundUnknown[k] = v
					end
				end
				data.sound = SaveService.soundFrom(sound.volume, sound.muted)
			end
		end
		-- Saves from before unlocks existed, or with nothing known left, start from the
		-- starting recipes.
		if type(raw.unlockedRecipes) == "table" then
			local known = Recipes.known(raw.unlockedRecipes)
			if #known > 0 then
				data.unlockedRecipes = known
			end
		end
	end
	grantLevelUnlocks(data)
	return data
end
SaveService.sanitize = sanitize

-- The table written to the store (format v2): the known fields plus every unknown one.
local function encode(data: Data): any
	local out: { [any]: any } = {}
	for k, v in data.unknown do
		out[k] = v
	end
	local pizzeria: { [any]: any } = {}
	for k, v in data.pizzeriaUnknown do
		pizzeria[k] = v
	end
	pizzeria.upgrades = table.clone(data.pizzeria.upgrades)
	table.move(data.unknownUpgrades, 1, #data.unknownUpgrades, #pizzeria.upgrades + 1, pizzeria.upgrades)
	local perks = {}
	for _, p in data.pizzeria.perks do
		table.insert(perks, { level = p.level, id = p.id })
	end
	pizzeria.perks = perks
	pizzeria.served = data.pizzeria.served or 0
	if data.pizzeria.bought and next(data.pizzeria.bought) ~= nil then
		pizzeria.bought = table.clone(data.pizzeria.bought)
	end
	if data.pizzeria.met and next(data.pizzeria.met) ~= nil then
		pizzeria.met = table.clone(data.pizzeria.met)
	end
	local businesses: { [any]: any } = {}
	for k, v in data.otherBusinesses do
		businesses[k] = v
	end
	businesses.pizzeria = pizzeria
	out.version = SaveService.VERSION
	out.tips = data.tips
	out.xp = data.xp
	out.shiftsCompleted = data.shiftsCompleted
	out.recentShiftIds = table.clone(data.recentShiftIds)
	out.unlockedRecipes = table.clone(data.unlockedRecipes)
	out.tutorialBonusPaid = data.tutorialBonusPaid
	out.tutorialBonusReceipt = if data.tutorialBonusReceipt then table.clone(data.tutorialBonusReceipt) else nil
	out.businesses = businesses
	-- Only when there is something to keep: a save that never had settings gets none.
	if data.sound or next(data.soundUnknown) ~= nil or next(data.settingsUnknown) ~= nil then
		local settings: { [any]: any } = table.clone(data.settingsUnknown)
		if data.sound or next(data.soundUnknown) ~= nil then
			local sound: { [any]: any } = table.clone(data.soundUnknown)
			if data.sound then
				sound.volume = data.sound.volume
				sound.muted = data.sound.muted
			end
			settings.sound = sound
		end
		out.settings = settings
	end
	return out
end
SaveService.encode = encode

SaveService.NEWER_MESSAGE = "This save is from a newer version of the game. Playing without saving so nothing gets overwritten."

local function key(player: Player): string
	return "p_" .. player.UserId
end

local function withRetries<T>(fn: () -> T): (boolean, any)
	local lastErr
	for attempt = 1, RETRIES do
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end
		lastErr = result
		if attempt < RETRIES then
			SaveService.retryWait(2 ^ (attempt - 1))
		end
	end
	return false, lastErr
end

-- onStore: load from this store instead of SaveService.store (the Studio test hook names its
-- fake store, so a test profile can never fall back to the real one).
function SaveService.load(player: Player, onStore: any?): Profile
	local profile: Profile
	local store = onStore or SaveService.store
	-- The load-failure test hook never applies to a production load.
	if SaveService.simulateLoadFailure and SaveService.kindOf(store) ~= "production" then
		profile = { status = "failed", data = defaultData(), message = "Couldn't load your progress. Playing without saving so nothing gets overwritten." }
	elseif not store then
		profile = { status = "unavailable", data = defaultData(), message = "Saving is unavailable in this session (" .. tostring(storeError) .. ")" }
	else
		local ok, result = withRetries(function()
			return store:GetAsync(key(player))
		end)
		if ok then
			local data = sanitize(result)
			profile = if data.newer
				then { status = "newer", data = data, message = SaveService.NEWER_MESSAGE }
				else { status = "ok", data = data }
		else
			local text = tostring(result)
			local unpublished = string.find(text, "publish", 1, true) ~= nil or string.find(text, "API", 1, true) ~= nil
			profile = {
				status = if unpublished then "unavailable" else "failed",
				data = defaultData(),
				message = if unpublished
					then "Saving is unavailable here: publish the place and enable Studio access to API services"
					else "Couldn't load your progress. Playing without saving so nothing gets overwritten.",
			}
		end
	end
	profile.store = store
	SaveService.profiles[player] = profile
	return profile
end

-- After a failed load (status "failed"; never "unavailable", which a retry can't fix), the
-- save is read again in the background: after each wait in RELOAD_WAITS (the last one
-- repeating) up to RELOAD_TRIES times, each read with the usual quick retries. Reading never
-- writes, so nothing can overwrite the real save. A good read is kept as profile.recovered and
-- only taken over between shifts (adoptRecovered): the shift being played began on the
-- session-only profile and stays unsaved, as its banner said, so nothing is paid twice or
-- paid into a save it was never graded against. Stops when the player leaves or the profile
-- is replaced (the Studio reload hook). Returns true when a read succeeded.
SaveService.RELOAD_WAITS = { 15, 30, 60, 120, 300 }
SaveService.RELOAD_TRIES = 12
-- Waits between background reads; tests make it instant.
SaveService.reloadWait = task.wait
SaveService.RECOVERED_MESSAGE = "Progress loaded. It is used from your next shift; this shift stays unsaved."

function SaveService.retryFailedLoad(player: Player): boolean
	local profile = SaveService.profiles[player]
	if not profile or profile.status ~= "failed" or profile.store == nil then
		return false
	end
	local store = profile.store
	for attempt = 1, SaveService.RELOAD_TRIES do
		local waits = SaveService.RELOAD_WAITS
		SaveService.reloadWait(waits[math.min(attempt, #waits)])
		if SaveService.profiles[player] ~= profile then
			return false
		end
		-- The load-failure test hook keeps failing these too (never on a production store).
		local simulated = SaveService.simulateLoadFailure and SaveService.kindOf(store) ~= "production"
		if not simulated then
			local ok, result = withRetries(function()
				return store:GetAsync(key(player))
			end)
			if SaveService.profiles[player] ~= profile then
				return false
			end
			if ok then
				profile.recovered = sanitize(result)
				profile.message = SaveService.RECOVERED_MESSAGE
				return true
			end
		end
	end
	return false
end

-- Between shifts: a profile whose save was read by retryFailedLoad becomes that save, and
-- shifts from here on save normally. Returns true when it switched.
function SaveService.adoptRecovered(player: Player): boolean
	local profile = SaveService.profiles[player]
	if not profile or profile.recovered == nil then
		return false
	end
	local data = profile.recovered :: Data
	SaveService.profiles[player] = if data.newer
		then { status = "newer", data = data, store = profile.store, message = SaveService.NEWER_MESSAGE }
		else { status = "ok", data = data, store = profile.store }
	return true
end

-- The player's level (Progression's curve: L2 at 60 XP, L3 at 160, then every 100). The
-- name "rank" stays for the snapshot field the client already reads.
function SaveService.rank(xp: number): number
	return Progression.levelAt(xp)
end

-- The tutorial bonus this save paid to a shift, from its durable receipt (0 if none).
local function bonusRecorded(data: Data, shiftId: string): number
	local r = data.tutorialBonusReceipt
	return if r and r.shiftId == shiftId then r.coins else 0
end

-- Adds a receipt to data. tutorialBonus is set only for a tutorial shift; it is paid at most
-- once per save, guarded by the saved flag inside the same write as the shift's coins.
-- Returns the bonus paid by this write.
local function apply(data: Data, receipt: Receipt): number
	local paid = 0
	if receipt.tutorialBonus and not data.tutorialBonusPaid then
		paid = receipt.tutorialBonus
		data.tutorialBonusPaid = true -- set even for a 0 bonus: the guarantee is used once
		data.tutorialBonusReceipt = { shiftId = receipt.shiftId, coins = paid }
	end
	data.tips += receipt.tips + paid
	data.xp += receipt.xp
	-- A level reached gives its recipes in the same write (Progression.Unlocks).
	grantLevelUnlocks(data)
	data.shiftsCompleted += 1
	data.pizzeria.served = (data.pizzeria.served or 0) + (receipt.served or 0)
	table.insert(data.recentShiftIds, receipt.shiftId)
	while #data.recentShiftIds > RECENT_SHIFT_LIMIT do
		table.remove(data.recentShiftIds, 1)
	end
	return paid
end

-- Adds one shift's rewards exactly once. Committing the same receipt again (a retry, or a
-- reply that was lost after the write) reports what was recorded and never pays twice.
function SaveService.commitShift(player: Player, receipt: Receipt): Outcome
	local profile = SaveService.profiles[player]
	if not profile then
		return { state = "retry", message = "No profile" }
	end
	if receipt.store ~= profile.store then
		-- Earned on another store (a Studio test store, or before a reload from another one):
		-- never written here.
		return { state = "retry", message = "This shift belongs to a different save store; nothing was written." }
	end
	local sessionOnly = profile.status ~= "ok"
	if table.find(profile.data.recentShiftIds, receipt.shiftId) then
		-- For a loaded save, profile.data only holds what a write returned, so this is durable.
		return {
			state = if sessionOnly then "session" else "saved",
			bonusPaid = bonusRecorded(profile.data, receipt.shiftId),
			message = if sessionOnly then profile.message else nil,
		}
	end

	if sessionOnly then
		-- Keep the session's totals visible, but never write over data we failed to read.
		local paid = apply(profile.data, receipt)
		return { state = "session", bonusPaid = paid, message = profile.message }
	end

	-- Decided inside the transform on every call, so the last call (the one UpdateAsync kept)
	-- sets it; nothing carries over from an earlier attempt.
	local paid: number? = nil
	local latest: Data? = nil
	local ok, result = withRetries(function()
		paid = nil
		return (profile.store :: any):UpdateAsync(key(player), function(old)
			local data = sanitize(old)
			latest = data
			if data.newer then
				-- A newer server wrote this save since it was loaded: never written over.
				return nil
			end
			if table.find(data.recentShiftIds, receipt.shiftId) then
				-- Recorded by an earlier attempt whose reply was lost; cancel the write.
				paid = bonusRecorded(data, receipt.shiftId)
				return nil
			end
			paid = apply(data, receipt)
			return encode(data)
		end)
	end)
	if ok and paid ~= nil then
		profile.data = if result ~= nil then sanitize(result) else (latest :: Data)
		return { state = "saved", bonusPaid = paid }
	end
	return { state = "retry", message = "Couldn't save this shift: " .. tostring(result) }
end

-- A change to the save between shifts (a purchase, a perk choice), made exactly once. change
-- edits the data it is given and returns "changed", "unchanged" (already done, e.g. by an
-- earlier attempt whose reply was lost: nothing is written) or a refusal reason. It runs on
-- the stored save inside UpdateAsync, so it decides on the latest coins, never on a stale copy.
-- A profile that is not saving (failed load, unavailable, newer save) changes in memory only.
-- Returns { state = "saved" | "session" | "refused" | "retry", message }.
export type ChangeOutcome = { state: string, message: string? }
function SaveService.change(player: Player, change: (Data) -> string): ChangeOutcome
	local profile = SaveService.profiles[player]
	if not profile then
		return { state = "retry", message = "No profile" }
	end
	if profile.status ~= "ok" then
		local result = change(profile.data)
		if result ~= "changed" and result ~= "unchanged" then
			return { state = "refused", message = result }
		end
		applySound(player, profile.data)
		return { state = "session", message = profile.message }
	end
	local refusal: string? = nil
	local latest: Data? = nil
	local ok, result = withRetries(function()
		refusal = nil
		return (profile.store :: any):UpdateAsync(key(player), function(old)
			local data = sanitize(old)
			latest = data
			if data.newer then
				refusal = SaveService.NEWER_MESSAGE
				return nil
			end
			local r = change(data)
			if r == "changed" then
				-- The player's sound setting rides along with any write (setSound).
				applySound(player, data)
				return encode(data)
			elseif r ~= "unchanged" then
				refusal = r
			elseif applySound(player, data) then
				-- Nothing else to do, but the sound setting is new: that alone is written.
				return encode(data)
			end
			return nil
		end)
	end)
	if not ok then
		return { state = "retry", message = "Couldn't save: " .. tostring(result) }
	end
	if SaveService.profiles[player] == profile then
		profile.data = if result ~= nil then sanitize(result) else (latest :: Data)
	end
	if refusal then
		return { state = "refused", message = refusal }
	end
	return { state = "saved" }
end

-- The player's own sound setting (the game's volume, 0 to 100, and its mute). Asking never
-- writes by itself, so a slider can never crowd the save or hold up a purchase: the setting
-- goes into the save with the next change that is written anyway (a purchase, a perk choice)
-- and, failing that, in one small write when the player leaves (flushSound). False for values
-- that are not a setting, and for a player with no profile.
function SaveService.setSound(player: Player, volume: any, muted: any): boolean
	local sound = SaveService.soundFrom(volume, muted)
	if not sound or not SaveService.profiles[player] then
		return false
	end
	wantedSound[player] = sound
	return true
end

-- The setting the player's game should use: what they asked for this session, else what the
-- save holds; nil when neither (the game's default).
function SaveService.soundOf(player: Player): Sound?
	local profile = SaveService.profiles[player]
	local sound = wantedSound[player] or (if profile then profile.data.sound else nil)
	return if sound then { volume = sound.volume, muted = sound.muted } else nil
end

-- True while the player has asked for a setting their save does not hold yet.
function SaveService.soundUnsaved(player: Player): boolean
	local profile = SaveService.profiles[player]
	local want = wantedSound[player]
	if not profile or not want then
		return false
	end
	local have = profile.data.sound
	return not (have and have.volume == want.volume and have.muted == want.muted)
end

-- Writes an unsaved sound setting, once (the player is leaving). Nothing to write, or a
-- profile that is not saving: no store call. Returns the write's outcome, or nil for none.
function SaveService.flushSound(player: Player): ChangeOutcome?
	if not SaveService.soundUnsaved(player) then
		return nil
	end
	return SaveService.change(player, function(_data)
		return "unchanged"
	end)
end

function SaveService.release(player: Player)
	SaveService.profiles[player] = nil
	wantedSound[player] = nil
end

return SaveService
