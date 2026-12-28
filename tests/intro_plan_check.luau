-- Checks for Pete's letter's plan (IntroPlan): on every screen the card stands clear between the
-- bars and the letter is the largest thing on it, the words fit its paper and miss the key and the
-- signature, the envelope answers each tap more than the last and comes to rest, the note unrolls
-- one way to its end, and every picture's cut lies inside its picture. Pure. Run offline with
-- tests/offline/run.py, or in Studio after a sync.

local Client = game:GetService("StarterPlayer").StarterPlayerScripts.Client
local IntroPlan = require(Client.IntroPlan)
local MotionPlan = require(Client.MotionPlan)

local failures = {}
local passed = 0
local function check(name: string, got: any, want: any)
	if got == want then
		passed += 1
	else
		table.insert(failures, string.format("%s: got %s, want %s", name, tostring(got), tostring(want)))
	end
end
local function near(name: string, got: number, want: number, within: number)
	if math.abs(got - want) <= within then
		passed += 1
	else
		table.insert(failures, string.format("%s: got %.5f, want %.5f within %.5f", name, got, want, within))
	end
end

-- Whole screens: a small phone, phones, a tablet, laptops, a big screen, a narrow window.
local SCREENS = { { 667, 375 }, { 740, 360 }, { 844, 390 }, { 932, 430 }, { 1024, 768 }, { 1194, 834 }, { 1104, 624 }, { 1366, 768 }, { 1920, 1080 }, { 800, 760 } }
local LINE = "One oven's broken, but the dough is good. Make your first pizza. We'll fix this place together."
local function wide(text: string, px: number): number
	return #text * px * 0.4
end

-- ---------------------------------------------------------------- the layout
for _, s in SCREENS do
	local w, h = s[1], s[2]
	local L = IntroPlan.layout(w, h)
	local at = string.format(" (%dx%d)", w, h)
	local top, foot = L.cardY - L.cardH / 2, L.cardY + L.cardH / 2
	near("the card fills about 80% of the height" .. at, L.cardH / h, 0.8, 0.02)
	check("the card stands clear of both bars" .. at, top > L.bar and foot < h - L.bar + 0.5, true)
	check("the emblem stays on the screen" .. at, top + L.emblemY - L.emblemPx * 0.5 >= -1, true)
	check("the note breaks out of the card on both sides" .. at, L.noteW > L.cardW * 1.2 and L.noteW < w * 0.9, true)
	check("the note is most of the card" .. at, L.noteH > L.cardH * 0.6, true)
	check("the title stands over the note" .. at, top + L.titleY < L.noteY - L.noteH / 2 + 1, true)
	check("Continue is a full target" .. at, L.buttonH >= 48 and L.buttonW >= 120, true)
	check("Continue is on the card" .. at, L.buttonY + L.buttonH / 2 < L.cardH, true)
	check("the envelope is on the screen" .. at, L.env * 0.86 < w and L.envFoot < h - L.bar, true)
	-- Continue leaves the signature free.
	local sign = IntroPlan.onNote(IntroPlan.SIGN, L.noteW)
	check("Continue misses the signature" .. at, L.noteW / 2 + L.buttonW / 2 <= sign.x + 2, true)
	-- The words.
	local W = IntroPlan.WORDS
	for name, share in { title = W.title, body = W.body } do
		local box = { x = L.noteW * share[1], y = L.noteH * share[2], w = L.noteW * (share[3] - share[1]), h = L.noteH * (share[4] - share[2]) }
		local set = IntroPlan.setWords(if name == "title" then "The keys are yours" else LINE, box, math.round(L.noteH * 0.115), 16, wide)
		check("the words are large enough" .. at, set.px >= 16, true)
		local inside, count = true, 0
		for _, word in set.list do
			inside = inside and word.x >= box.x - 1 and word.x + word.w <= box.x + box.w + 1 and word.y - set.px / 2 >= box.y - 1 and word.y + set.px / 2 <= box.y + box.h + 1
			count += 1
		end
		check("every word is on its part of the paper" .. at, inside, true)
		check("no word is lost" .. at, count, if name == "title" then 4 else 17)
		check("Continue misses the words" .. at, L.noteY - L.noteH / 2 + box.y + box.h <= top + L.buttonY - L.buttonH / 2 + L.noteH * 0.06, true)
	end
end
do
	local key, title = IntroPlan.KEY, IntroPlan.WORDS.title
	check("the title misses the key", (key.x + key.w) / IntroPlan.SHEET.w <= title[1], true)
	check("the body misses the key", (key.y + key.h) / IntroPlan.SHEET.h <= IntroPlan.WORDS.body[2] + 0.01, true)
	check("the body misses the signature", IntroPlan.SIGN.y / IntroPlan.SHEET.h >= IntroPlan.WORDS.body[4], true)
end

-- ---------------------------------------------------------------- the opening
check("it starts all black", IntroPlan.black(0), 1)
check("the black goes", IntroPlan.black(1), 0)
near("the bars open to their rest", IntroPlan.bars(2), 1, 1e-6)
check("the bars start wider", IntroPlan.bars(0) > 2, true)
for t = 0, 20, 0.1 do
	local k = IntroPlan.lens(t)
	if k > 1 or k < 0.8 then
		check("the camera never shows past its own view", k, "0.8..1")
	end
end

-- ---------------------------------------------------------------- the envelope
do
	local b = IntroPlan.body(IntroPlan.BODY.from)
	local hits, t = 0, 0
	while t < 1.4 do
		if IntroPlan.move(b, 1 / 60) > 0.5 then
			hits += 1
		end
		t += 1 / 60
	end
	check("it lands and bounces", hits >= 2, true)
	check("it is down when the words come", b.down, true)
	local last = 0
	for i, tap in IntroPlan.TAP do
		local best, lean = 0, 0
		IntroPlan.push(b, tap.high, tap.give, tap.tilt)
		for _ = 1, 150 do
			IntroPlan.move(b, 1 / 60)
			best, lean = math.max(best, b.y), math.max(lean, math.abs(b.tilt))
		end
		check("tap " .. i .. " does more than the one before", best > last, true)
		check("tap " .. i .. " never turns it over", lean < 16, true)
		near("tap " .. i .. " comes to rest", b.y + math.abs(b.give) + math.abs(b.tilt) / 40, 0, 0.02)
		last = best
	end
	check("one tap fewer than it takes has its own answer", #IntroPlan.TAP, IntroPlan.TAPS - 1)
	check("every tap has its words", #IntroPlan.CALLS, IntroPlan.TAPS)
	local down, over = IntroPlan.flap(0)
	check("shut", down == 1 and over == 0, true)
	down, over = IntroPlan.flap(1)
	check("open", down == 0 and over == 1, true)
	-- Between the taps it beats, quicker and stronger with each.
	check("a beat for every tap still to come", #IntroPlan.BEAT, IntroPlan.TAPS)
	for i, B in IntroPlan.BEAT do
		if type(i) == "number" then
			local top = 0
			for k = 0, 300 do
				local up = IntroPlan.beat(k / 100, i - 1)
				check("a beat stays within its size", up >= 0 and up <= 1, true)
				top = math.max(top, up)
			end
			check("beat " .. i .. " is felt", top > 0.98, true)
			near("beat " .. i .. " rests before the next", IntroPlan.beat(IntroPlan.BEAT.rest + B.every - 0.01, i - 1), 0, 0.02)
			local before = IntroPlan.BEAT[i - 1]
			check("beat " .. i .. " builds", not before or (B.every < before.every and B.swell > before.swell), true)
		end
	end
	near("it rests after a touch", IntroPlan.beat(IntroPlan.BEAT.rest, 2), 0, 0)
	-- Hard frames do not throw it.
	local slow = IntroPlan.body(0.98)
	for _ = 1, 40 do
		IntroPlan.move(slow, 0.1)
	end
	check("a slow phone's envelope rests too", slow.down and math.abs(slow.give) < 0.01, true)
end

-- ---------------------------------------------------------------- the note, the key
do
	local last = -1
	for p = 0, 1, 0.01 do
		local q, thick = IntroPlan.unroll(p)
		if q < last or thick > 1 or thick <= 0 then
			check("it unrolls one way", q, last)
		end
		last = q
	end
	near("all of it hangs", (IntroPlan.unroll(1)), 1, 1e-6)
	local q, size, turn = IntroPlan.rise(1.3)
	near("the roll is where the note hangs", q, 1, 0.01)
	near("at its size", size, 1, 0.01)
	near("and level", turn, 0, 0.1)
	check("no wider than the envelope while it is in it", IntroPlan.rise(0.1) and select(2, IntroPlan.rise(0.1)) < 0.7, true)
	local far, spin, big = IntroPlan.keyFall(1)
	check("the key lands in its corner", far == 0 and spin == 0 and math.abs(big - 1) < 1e-6, true)
	local _, y = IntroPlan.keyThrown(0.62)
	check("thrown out of the picture", y < -0.9, true)
end

-- ---------------------------------------------------------------- the beats
do
	local R, order = IntroPlan.REVEAL, { "burst", "roll", "card", "fall", "arrive", "unroll", "emblem", "title", "star", "land", "key", "clink", "sign", "button", "settle", "total" }
	for i = 2, #order do
		check(order[i] .. " after " .. order[i - 1], (R :: any)[order[i]] > (R :: any)[order[i - 1]], true)
	end
	near("the note hangs open as it lands", R.unroll + R.unrollFor, R.land, 1e-6)
	check("Lawson: about three seconds, then hold", R.total <= 3, true)
	near("the card has its size on its frame", (IntroPlan.pop(R.arrive - R.card)), 1, 0.1)
	local G = IntroPlan.LEAVE
	check("the first pointer waits for the card to be gone", G.hand > G.drop + G.dropFor, true)
	check("all of it ends", G.total >= math.max(G.room + G.roomFor, G.bars + G.barsFor), true)
end

-- ---------------------------------------------------------------- the bubbles
for _, compact in { true, false } do
	local n = if compact then IntroPlan.BUBBLES.countCompact else IntroPlan.BUBBLES.count
	local kinds, clear = {}, 0
	for i = 1, n do
		local b = IntroPlan.bubble(i, compact)
		kinds[b.kind] = (kinds[b.kind] or 0) + 1
		check("a bubble is one of the sheet's", b.kind >= 1 and b.kind <= 4, true)
		local _, y0 = IntroPlan.bubbleAt(b, 0, 0, 9, 0, 0)
		check("they start under the picture", y0 >= 1, true)
		local x, _, size = IntroPlan.bubbleAt(b, 6, 6, 0.2, 1.5, 0)
		check("a pulse keeps them round", size > 0.6 and size < 1.6 and math.abs(x) < 1.3, true)
		if math.abs(b.lane) > 0.42 then
			clear += 1
		end
	end
	for k = 1, 4 do
		check("every colour is there", (kinds[k] or 0) >= 2, true)
	end
	check("most float beside the card", clear > n * 0.6, true)
end

-- ---------------------------------------------------------------- the party at the end
-- Lawson: "a warm glow, sparkling accents, and gently moving bubbles, while keeping the text and
-- Continue button easy to read".
for _, s in SCREENS do
	local w, h = s[1], s[2]
	local L = IntroPlan.layout(w, h)
	local at = string.format(" (%dx%d)", w, h)
	local top = L.cardY - L.cardH / 2
	local titleW = L.cardW * 0.88
	local function over(x: number, y: number, r: number, x0: number, y0: number, x1: number, y1: number): boolean
		return x + r > x0 and x - r < x1 and y + r > y0 and y - r < y1
	end
	local onWords, onTitle, onButton, off, right, lit = 0, 0, 0, 0, 0, 0
	local nx, ny = L.x - L.noteW / 2, L.noteY - L.noteH / 2
	for i = 1, 200 do
		local x, y, px = IntroPlan.sparkle(i, L)
		local r = px * 0.25 -- its bright heart; the arms beyond it are hair thin
		for _, b in { IntroPlan.WORDS.title, IntroPlan.WORDS.body } do
			if over(x, y, r, nx + b[1] * L.noteW, ny + b[2] * L.noteH, nx + b[3] * L.noteW, ny + b[4] * L.noteH) then
				onWords += 1
			end
		end
		if over(x, y, r, L.x - titleW / 2, top + L.titleY - L.titlePx / 2, L.x + titleW / 2, top + L.titleY + L.titlePx / 2) then
			onTitle += 1
		end
		if over(x, y, r, L.x - L.buttonW / 2, top + L.buttonY - L.buttonH / 2, L.x + L.buttonW / 2, top + L.buttonY + L.buttonH / 2) then
			onButton += 1
		end
		off += if x < 0 or x > w or y < 0 or y > h then 1 else 0
		right += if x > L.x then 1 else 0
		lit += if math.abs(x - L.x) < L.noteW / 2 + h * 0.05 then 1 else 0
	end
	check("no sparkle on the letter's words" .. at, onWords, 0)
	check("no sparkle on the title" .. at, onTitle, 0)
	check("no sparkle on Continue" .. at, onButton, 0)
	check("every sparkle is on the screen" .. at, off, 0)
	check("as many left as right" .. at, right, 100)
	check("most run along the card's outline" .. at, lit > 110, true)
end
do
	local P = IntroPlan.PARTY
	check("a small screen has fewer lights and bubbles", P.lightsCompact < P.lights and P.bubblesCompact < P.bubbles and P.sparkCompact > P.spark, true)
	local low, high = 1, -1
	for i = 0, 100 do
		local b = IntroPlan.breath(i * P.beat / 100)
		low, high = math.min(low, b), math.max(high, b)
	end
	near("the light breathes in", high, 1, 1e-2)
	near("and out", low, -1, 1e-2)
	near("and comes round", IntroPlan.breath(P.beat * 7), 0, 1e-6)
	for i = 1, P.lights do
		local l = IntroPlan.light(i)
		for k = 0, 40 do
			local x, y, a = IntroPlan.lightAt(l, k * 1.7)
			check("a light keeps to the air beside the note", math.abs(x) > 0.46 and y > -0.2 and y < 1.2 and a >= 0.35 and a <= 1, true)
		end
		local _, y0 = IntroPlan.lightAt(l, 5)
		local _, y1 = IntroPlan.lightAt(l, 5.05)
		check("and drifts slowly", math.abs(y1 - y0) < 0.01 or math.abs(y1 - y0) > 1, true)
	end
end

-- ---------------------------------------------------------------- the pictures
do
	local E = IntroPlan.ENVELOPE
	check("the seal lies on the envelope", E.seal.X - E.sealPx / 2 > E.left and E.seal.X + E.sealPx / 2 < E.right and E.seal.Y + E.sealPx / 2 < E.bottom, true)
	check("the fold is its upper edge", math.abs(E.fold - E.top) <= 4, true)
	for _, b in { IntroPlan.KEY, IntroPlan.SIGN } do
		check("a piece lies on the sheet", b.x >= 0 and b.y >= 0 and b.x + b.w <= IntroPlan.SHEET.w and b.y + b.h <= IntroPlan.SHEET.h, true)
	end
end
near("its springs are the house's", MotionPlan.sprung(3, MotionPlan.SPRING.unfold), 1, 1e-3)

local report = string.format("intro plan checks: %d passed, %d failed", passed, #failures)
if #failures > 0 then
	error(report .. "\n" .. table.concat(failures, "\n"))
end
return report
