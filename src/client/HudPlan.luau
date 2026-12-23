--!strict
-- The shared HUD row worked out from numbers alone (Astra's QA round 2, HUD-01 and
-- profile-hud.md, relayed by Lawson 2026-12-03: "Show me my chef profile"): what the chef pill
-- says for a saved XP total, how the day and wallet shorten, and which parts of the row give
-- way, in which order, when the row is short. Pure, so the offline checks can measure a
-- 667 x 375 phone without a client. Nothing here changes XP, levels, coins or pay: it reads the
-- same curve the shift summary reads (Progression.curve) and only decides what is drawn.
--
-- Order of giving way (her "Compact the day/wallet first"; both ovens keep their number and
-- written state for as long as anything else can shrink):
--   1 roomy     everything at its normal size
--   2 tight     day and wallet pills lose padding and icon size
--   3 narrow    the oven pills keep only the room their longest word needs
--   4 mini      the chef pill shortens to the portrait, "Lv 2" and a short bar
--   5 folded    the oven pills fold to their rings (the row's old last resort)

local HudPlan = {}

export type Curve = { levelAt: (number) -> number, start: (number) -> number, span: (number) -> number }
export type Chef = { level: number, into: number, span: number, share: number, levelText: string, shortText: string, fraction: string }

-- The chef pill's words for a confirmed (saved) XP total. 59 XP: Level 1, 59 / 60. 60 XP:
-- Level 2, 0 / 100. 84 XP: Level 2, 24 / 100. A missing or broken total reads as Level 1, 0.
function HudPlan.chef(xp: any, curve: Curve): Chef
	local total = if type(xp) == "number" and xp == xp and xp > 0 then math.floor(xp) else 0
	local level = curve.levelAt(total)
	local span = math.max(1, curve.span(level))
	local into = math.clamp(total - curve.start(level), 0, span)
	return {
		level = level,
		into = into,
		span = span,
		share = into / span,
		levelText = string.format("Level %d", level),
		shortText = string.format("Lv %d", level),
		fraction = string.format("%d / %d XP", into, span),
	}
end

-- "Day 2"; on a phone a three-digit day keeps the sun and the number alone.
function HudPlan.dayText(day: number, compact: boolean): string
	return if compact and day >= 100 then tostring(day) else string.format("Day %d", day)
end

-- 12,345 as "12.3K", 125,000 as "125K", 1,250,000 as "1.3M": never rounded up past what the
-- player has (the exact balance stays in the shop).
local function short(n: number): string
	local unit, suffix = 1000, "K"
	if n >= 1e6 then
		unit, suffix = 1e6, "M"
	end
	local v = n / unit
	if v >= 100 then
		return string.format("%d%s", v // 1, suffix)
	end
	local tenths = (v * 10) // 1
	return if tenths % 10 == 0 then string.format("%d%s", tenths // 10, suffix) else string.format("%d.%d%s", tenths // 10, tenths % 10, suffix)
end

-- The wallet: exact while it is short ("44", "0 coins" on a wide screen), compact notation
-- from 10,000 on a phone and from a million on a wide screen.
function HudPlan.coinText(total: number, compact: boolean): string
	local n = math.max(0, math.floor(total))
	if compact then
		return if n >= 10000 then short(n) else tostring(n)
	end
	return if n >= 1e6 then short(n) .. " coins" else string.format("%d coins", n)
end

-- A width guess for the display face (Fredoka One), for the offline checks and for a label
-- whose TextBounds are not in yet. Wide on purpose: a guess that is too wide only gives way a
-- step early. Calibrated on the Studio check of 5298f46 (1680 x 605): "Day 1" measured 48 px
-- and "0 coins" 64 px at 22 px type, 0.79 and 0.77 of the first guess (Roblox's TextSize is
-- the line's height, larger than the face's em), so the guess is scaled by 0.85, still about
-- 8% over those two.
function HudPlan.textWidth(text: string, size: number): number
	local w = 0
	for i = 1, #text do
		local c = string.sub(text, i, i)
		w += if c == " " then 0.3 elseif c == "1" or c == "i" or c == "l" or c == "." or c == "/" then 0.38 elseif c == "m" or c == "M" or c == "W" or c == "w" then 0.86 else 0.62
	end
	return math.ceil(w * size * 0.85)
end

-- The oven ring (badge) size, fixed when the row is built. A phone uses a smaller badge
-- inside the row (her measured 27 px badge in a 42 px pill; 28 px here at a 56 px row) so two
-- written oven states fit beside the chef pill; a wide screen keeps the ring at the row's
-- height.
function HudPlan.ovenRing(hudH: number, compact: boolean): number
	return if compact then math.clamp(math.round(hudH * 0.5), 27, hudH - 6) else hudH - 6
end

-- The oven's status word: 16 px on a phone; on a wide screen it grows with the ring (20 px in
-- Roblox's own 58 px row, 30 px in the tall row of a 1080 px screen).
function HudPlan.ovenTextSize(ring: number, compact: boolean): number
	return if compact then 16 else math.clamp(math.floor(ring * 0.4), 16, 30)
end

-- Where the oven's status word sits in its pill (Widgets.ovenStatus): after the ring and 2 px,
-- ending a fifth of the pill's height before its right end.
local function ovenWidth(ring: number, word: number): number
	return ring + 2 + word + math.round(math.round(ring * 0.8) * 0.2) + 2
end

export type Style = { pad: number, icon: number, gap: number }
export type Input = {
	width: number, -- the row's free width (Roblox's top bar inset, or the screen)
	hudH: number,
	compact: boolean,
	dayW: number, -- measured widths of the live texts, px
	coinW: number,
	levelW: number,
	shortLevelW: number,
	fractionW: number,
	ovenWordW: number, -- the longest oven word that can show (HudPlan.ovenWordWidth)
	bannerW: number?, -- the save warning's words, when it is showing
}
-- The chef pill as planned; `x` is where its words and bar start, after the portrait.
export type Chefs = { mode: string, width: number, portrait: number, bar: number, textW: number, x: number }
export type Plan = {
	tier: number,
	style: Style, -- day and wallet pills
	groupGap: number,
	chef: Chefs,
	ovenW: number,
	ovenGap: number,
	fold: boolean,
	bannerWords: boolean,
	used: number, -- the row's width as planned
	spare: number, -- width - used (negative: even the last step does not fit)
}

HudPlan.OVEN_GAP = 6
HudPlan.EDGE = 8 -- left margin, and the gap between the left group and the ovens
HudPlan.RIGHT = 4
HudPlan.BAR_MIN = 60 -- the XP bar's shortest length in the normal chef pill
HudPlan.BAR_MINI = 36

-- Sets the day, wallet and warning pills to a style: each pill's padding ("Pad"), the gap of
-- its row ("Row") and its icon's size ("Icon"). All of them or none: when any pill has lost a
-- part (a HUD row that a layout rebuild has destroyed still gets late calls), nothing is
-- changed and the answer is false, so the caller stops there. Never errors.
function HudPlan.stylePills(holders: { any }, style: Style): boolean
	local parts = {}
	for _, holder in holders do
		local padding = holder:FindFirstChild("Pad")
		local row = holder:FindFirstChild("Row")
		local icon = holder:FindFirstChild("Icon")
		if not (padding and row and icon) then
			return false
		end
		table.insert(parts, { padding = padding, row = row, icon = icon })
	end
	for _, p in parts do
		p.padding.PaddingLeft, p.padding.PaddingRight = UDim.new(0, style.pad), UDim.new(0, style.pad)
		p.row.Padding = UDim.new(0, style.gap)
		p.icon.Size = UDim2.fromOffset(style.icon, style.icon)
	end
	return true
end

-- The oven words a pill can show, and the widest of them by the width guess: "Overdone" on a
-- phone (not "Cooking"), "Cooking 12s" on a wide screen.
HudPlan.OVEN_WORDS = { "Empty", "Cooking", "Ready", "Overdone", "Burnt", "Broken", "Fixed" }
function HudPlan.ovenWordWidth(compact: boolean, size: number): number
	local w = if compact then 0 else HudPlan.textWidth("Cooking 12s", size)
	for _, word in HudPlan.OVEN_WORDS do
		w = math.max(w, HudPlan.textWidth(word, size))
	end
	return w
end

-- One oven's standing (v49 OVEN-01, "Agree on the paid repair"): the HUD pill and the Bake
-- station both read this, so they cannot disagree. Before it, the HUD judged by the shift's
-- working count alone and kept saying Broken after a confirmed purchase (the count is fixed
-- when a shift starts), then said Empty while Bake said Fixed.
--   broken   not working this shift and not paid for
--   fixed    paid for (the server owns the upgrade, or acknowledged the purchase in this
--            visit) but this shift was started before it: it works from the next shift
--   switch   working, paid for in this visit and not switched on yet ("Switch it on")
--   working  working: Empty, or the baking states (Cooking, Ready, Overdone, Burnt), which
--            the caller takes from ctx.ovenStatus
-- A pizza in the oven means it is on, so the automatic path (loading it before the switch)
-- and the manual switch end in the same state; consumesFresh tells the caller to drop its
-- fresh flag then, so taking the pizza out never brings the switch back.
export type OvenInput = {
	slot: number, -- the oven, 1-based
	working: number, -- ovens that work this shift (snapshot ovenSlots)
	base: number, -- ovens that work without the repair (Config.Oven.startWorking)
	owned: boolean, -- the server's progress says the repair is owned
	fresh: boolean, -- the client's ctx.freshOven: the purchase was acknowledged in this visit and the oven not switched on
	occupied: boolean, -- a pizza is in it (snapshot ovens[slot])
}
export type OvenState = {
	state: string, -- "broken" | "fixed" | "switch" | "working"
	word: string, -- the written state while no pizza is in it
	button: string, -- Bake's button
	enabled: boolean, -- whether Bake's button acts without a pizza
	consumesFresh: boolean,
}
HudPlan.OVEN_UPGRADE = "secondOven"

function HudPlan.ovenState(i: OvenInput): OvenState
	local repaired = i.slot > i.base
	if i.slot > i.working then
		if i.owned or i.fresh then
			return { state = "fixed", word = "Fixed", button = "Works next shift", enabled = false, consumesFresh = false }
		end
		return { state = "broken", word = "Broken", button = "Fix it in the shop", enabled = false, consumesFresh = false }
	end
	if i.occupied then
		return { state = "working", word = "Empty", button = "Take out", enabled = false, consumesFresh = repaired and i.fresh }
	end
	if repaired and i.fresh then
		return { state = "switch", word = "Fixed", button = "Switch it on", enabled = true, consumesFresh = false }
	end
	return { state = "working", word = "Empty", button = "Take out", enabled = false, consumesFresh = false }
end

-- The same, read from a snapshot (ovens, ovenSlots, progress.upgrades) and the client's fresh
-- flag. Missing fields read as an older snapshot: every oven works, nothing owned.
function HudPlan.ovenSlot(snap: any, slot: number, fresh: boolean, base: number): OvenState
	local ovens = if type(snap) == "table" and type(snap.ovens) == "table" then snap.ovens else {}
	local slots = #ovens
	local working = if type(snap) == "table" and type(snap.ovenSlots) == "number" then snap.ovenSlots else math.max(slots, slot)
	local progress = if type(snap) == "table" then snap.progress else nil
	local upgrades = if type(progress) == "table" then progress.upgrades else nil
	local owned = type(upgrades) == "table" and upgrades[HudPlan.OVEN_UPGRADE] == true
	return HudPlan.ovenState({
		slot = slot,
		working = working,
		base = base,
		owned = owned,
		fresh = fresh == true,
		occupied = ovens[slot] ~= nil and ovens[slot] ~= false,
	})
end

-- When an oven calls out (the UI plan's Bake moments: "Ready pops the plate with a bell"). An
-- oven's pizza reaches Ready, then Overdone, then Burnt; each is called once, wherever the
-- player is, so the top bar's pill can pop and ring. `said` is what was last noted for this
-- oven (nil: nothing). A pizza seen for the first time never calls, whatever its state (the
-- screen was rebuilt, or the player has just joined), and Cooking is never a call.
-- Returns what to note now and the call, if any: "ready", "overdone" or "burnt".
function HudPlan.ovenCall(said: string?, pizzaId: any, state: string?): (string?, string?)
	if pizzaId == nil or state == nil then
		return nil, nil
	end
	local id = tostring(pizzaId)
	local now = id .. "|" .. state
	if said == now then
		return now, nil
	end
	local same = said ~= nil and string.sub(said, 1, #id + 1) == id .. "|"
	if same and state ~= "cooking" then
		return now, state
	end
	return now, nil
end

-- A ticket's number as the rail writes it ("#01", Widgets' ticket and rail tabs).
function HudPlan.ticketText(id: number): string
	return string.format("#%02d", id)
end

-- The row's height (Lawson, 22 Dec 2026: the HUD "feels small compared with the level-up
-- screen"). A phone and any screen up to about 770 px tall keep Roblox's own top bar row
-- (`insetH`); a taller wide screen grows the row with the screen, 81 px at 1080, so the day,
-- the wallet, the chef and the ovens are read at the size of the tab bar and the rail. The part
-- below Roblox's row is taken from the stations (Main's `top`).
HudPlan.ROW_SHARE = 0.075
HudPlan.ROW_MAX = 84
function HudPlan.rowHeight(insetH: number, screenH: number, compact: boolean): number
	if compact then
		return insetH
	end
	return math.clamp(math.round(screenH * HudPlan.ROW_SHARE), insetH, math.max(insetH, HudPlan.ROW_MAX))
end

-- 36 px on a phone; 44 px in Roblox's 58 px row and about three quarters of a taller one.
function HudPlan.pillHeight(hudH: number, compact: boolean): number
	return math.min(if compact then 36 else math.max(44, math.round(hudH * 0.76)), hudH - 4)
end

-- The pills' display type: 16 px on a phone, half the pill on a wide screen (22 px at 44).
function HudPlan.textSize(pillH: number, compact: boolean): number
	return if compact then 16 else math.clamp(math.round(pillH * 0.5), 22, 32)
end

-- The exact fraction beside the level ("24 / 100 XP") and the XP track under it, wide screens.
function HudPlan.fractionSize(pillH: number): number
	return math.clamp(math.round(pillH * 0.36), 16, 22)
end
function HudPlan.trackHeight(pillH: number, compact: boolean): number
	return if compact then 16 else math.max(18, math.round(pillH * 18 / 44))
end

function HudPlan.fit(i: Input): Plan
	local compact = i.compact
	local pillH = HudPlan.pillHeight(i.hudH, compact)
	local ring = HudPlan.ovenRing(i.hudH, compact)
	-- A wide screen's pills are drawn for a 44 px pill and grow with a taller one (`k`); a
	-- phone's sizes are fixed.
	local k = if compact then 1 else pillH / 44
	local function grown(n: number): number
		return math.round(n * k)
	end
	local roomy: Style = if compact then { pad = 12, icon = 28, gap = 8 } else { pad = grown(16), icon = grown(32), gap = grown(10) }
	local tight: Style = { pad = 7, icon = 18, gap = 4 }
	local portrait = pillH - 4
	local chefPadL, chefGap, chefPadR = 3, grown(6), if compact then 8 else grown(14)
	local function chefOf(mode: string): Chefs
		local textW: number
		if mode == "wide" then
			-- Level and the exact fraction on one line, the bar under both.
			textW = math.max(i.levelW + grown(12) + i.fractionW, grown(120))
		elseif mode == "bar" then
			textW = math.max(i.levelW, if compact then HudPlan.BAR_MIN else grown(96))
		else
			textW = math.max(i.shortLevelW, HudPlan.BAR_MINI)
		end
		return { mode = mode, width = chefPadL + portrait + chefGap + textW + chefPadR, portrait = portrait, bar = textW, textW = textW, x = chefPadL + portrait + chefGap }
	end
	local ovenRoomy = ring + (if compact then 82 else math.max(124, math.round(124 * ring / 52)))
	local ovenNarrow = math.min(ovenRoomy, ovenWidth(ring, i.ovenWordW))
	local full = if compact then "bar" else "wide"
	local steps = {
		{ style = roomy, groupGap = if compact then 8 else grown(12), chef = full, oven = ovenRoomy, fold = false },
		{ style = tight, groupGap = 4, chef = full, oven = ovenRoomy, fold = false },
		{ style = tight, groupGap = 4, chef = full, oven = ovenNarrow, fold = false },
		{ style = tight, groupGap = 4, chef = "mini", oven = ovenNarrow, fold = false },
		{ style = tight, groupGap = 4, chef = "mini", oven = ring, fold = true },
	}
	local chosen: Plan? = nil
	for tier, s in steps do
		local st = s.style :: Style
		local function pill(textW: number): number
			return st.pad * 2 + st.icon + st.gap + textW
		end
		local chef = chefOf(s.chef :: string)
		local left = pill(i.dayW) + s.groupGap + pill(i.coinW) + s.groupGap + chef.width
		local function total(withWords: boolean): number
			local banner = 0
			if i.bannerW then
				banner = s.groupGap + st.pad * 2 + st.icon + (if withWords then st.gap + i.bannerW else 0)
			end
			return HudPlan.EDGE + left + banner + HudPlan.EDGE + 2 * s.oven + HudPlan.OVEN_GAP + HudPlan.RIGHT
		end
		-- The save warning keeps its words until the last step; there it keeps its badge.
		local words = total(true) <= i.width or tier < #steps
		local used = total(words)
		chosen = {
			tier = tier,
			style = st,
			groupGap = s.groupGap,
			chef = chef,
			ovenW = s.oven,
			ovenGap = HudPlan.OVEN_GAP,
			fold = s.fold,
			bannerWords = words,
			used = used,
			spare = i.width - used,
		}
		if used <= i.width then
			break
		end
	end
	return chosen :: Plan
end

return HudPlan
