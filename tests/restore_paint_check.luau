-- Checks for the counter restoration's localized cleaning (RestorePaint) on a small made-up
-- paint map: a texel is found where it lies on the counter, only ever gets cleaner, ends on
-- exactly the clean picture's colour, and nothing outside the mapped surface is touched. Pure.
-- Run offline with tests/offline/run.py, or in Studio after a sync.

local RestorePaint = require(game:GetService("StarterPlayer").StarterPlayerScripts.Client.RestorePaint)

local failures = {}
local passed = 0
local function check(name: string, got: any, want: any)
	if got == want then
		passed += 1
	else
		table.insert(failures, string.format("%s: got %s, want %s", name, tostring(got), tostring(want)))
	end
end

-- A paint map of three triangles on a 64 px picture: a square piece of the front (two
-- triangles, 1 m by 0.5 m on the counter, the middle quarter of the picture) and one triangle
-- of the top.
local SIZE = 64
local function blob(tris: { { number } }): buffer
	local b = buffer.create(12 + #tris * 76)
	buffer.writestring(b, 0, "PPT1")
	buffer.writeu32(b, 4, #tris)
	buffer.writeu32(b, 8, SIZE)
	for t, row in tris do
		for i = 1, 18 do
			buffer.writef32(b, 12 + (t - 1) * 76 + (i - 1) * 4, row[i])
		end
		buffer.writeu32(b, 12 + (t - 1) * 76 + 72, row[19])
	end
	return b
end
local map = RestorePaint.build(
	blob({
		--  worn picture (x, y)        on the counter (a, b)     clean picture (x, y)      zone
		{ 0.25, 0.25, 0.75, 0.25, 0.75, 0.75, 0, 0.5, 1, 0.5, 1, 0, 0.1, 0.1, 0.9, 0.1, 0.9, 0.9, 3 },
		{ 0.25, 0.25, 0.75, 0.75, 0.25, 0.75, 0, 0.5, 1, 0, 0, 0, 0.1, 0.1, 0.9, 0.9, 0.1, 0.9, 3 },
		{ 0.05, 0.05, 0.15, 0.05, 0.05, 0.15, 0, 0, 1, 0, 0, 1, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 4 },
	}),
	SIZE,
	4000
)
check("the square is 32 by 32 texels and a rim", map.total[RestorePaint.FRONT] >= 1024 and map.total[RestorePaint.FRONT] <= 1024 + 4 * 36 * 2, true)
check("the top has its own texels", map.total[RestorePaint.TOP] > 10, true)
check("every texel once", map.count, map.total[1] + map.total[2])
do
	local seen: { [number]: boolean } = {}
	local twice = 0
	for i = 0, map.count - 1 do
		local at = buffer.readu32(map.idx, i * 4)
		if seen[at] then
			twice += 1
		end
		seen[at] = true
	end
	check("no texel claimed twice", twice, 0)
end

-- The two pictures: worn is one rust colour, clean one mint, so every mix is easy to read.
local worn = buffer.create(SIZE * SIZE * 4)
for i = 0, SIZE * SIZE - 1 do
	buffer.writeu8(worn, i * 4, 200)
	buffer.writeu8(worn, i * 4 + 1, 60)
	buffer.writeu8(worn, i * 4 + 2, 20)
	buffer.writeu8(worn, i * 4 + 3, 255)
end
local CLEAN = 8
local clean = buffer.create(CLEAN * CLEAN * 4)
for i = 0, CLEAN * CLEAN - 1 do
	buffer.writeu8(clean, i * 4, 10)
	buffer.writeu8(clean, i * 4 + 1, 220)
	buffer.writeu8(clean, i * 4 + 2, 160)
	buffer.writeu8(clean, i * 4 + 3, 255)
end
RestorePaint.bind(map, worn, clean, CLEAN)
local pixels = map.pixels :: buffer
local function at(x: number, y: number): (number, number, number, number)
	local o = (y * SIZE + x) * 4
	return buffer.readu8(pixels, o), buffer.readu8(pixels, o + 1), buffer.readu8(pixels, o + 2), buffer.readu8(pixels, o + 3)
end
check("it starts as the worn picture", buffer.tostring(pixels) == buffer.tostring(worn), true)
check("nothing to write yet", (RestorePaint.take(map)), nil)

-- A dab of the sponge in the middle of the square (a = 0.5, b = 0.25 is the picture's middle).
local changed = RestorePaint.stroke(map, RestorePaint.FRONT, 0.5, 0.25, 0.5, 0.25, 0.1, 0.2)
check("the dab cleans texels", changed > 0, true)
do
	local r, g, b, a = at(32, 32)
	check("under the sponge: the clean colour exactly", string.format("%d %d %d %d", r, g, b, a), "10 220 160 255")
	r, g, b = at(20, 44)
	check("far from it: still worn", string.format("%d %d %d", r, g, b), "200 60 20")
	r, g, b = at(4, 4)
	check("the top is not the front's to clean", string.format("%d %d %d", r, g, b), "200 60 20")
	-- At the sponge's edge a texel is somewhere between the two pictures, never outside them.
	local between = true
	for x = 16, 47 do
		local er, eg, eb = at(x, 32)
		between = between and er >= 10 and er <= 200 and eg >= 60 and eg <= 220 and eb >= 20 and eb <= 160
	end
	check("every mix lies between the two pictures", between, true)
end
check("the same dab again changes nothing", RestorePaint.stroke(map, RestorePaint.FRONT, 0.5, 0.25, 0.5, 0.25, 0.1, 0.2), 0)
check("a weaker dab never dirties", RestorePaint.stroke(map, RestorePaint.FRONT, 0.5, 0.25, 0.5, 0.25, 0.01, 0.05), 0)

-- What changed is handed over as one rectangle, once.
do
	local x, y, w, h, out = RestorePaint.take(map)
	check("a rectangle to write", x ~= nil and out ~= nil, true)
	if x and y and w and h and out then
		check("inside the square's part of the picture", x >= 14 and y >= 14 and x + w <= 50 and y + h <= 50, true)
		check("as wide as the sponge's reach, not the picture", w <= 16 and h <= 30, true)
		check("its pixels", buffer.len(out), w * h * 4)
		local o = ((32 - y) * w + (32 - x)) * 4
		check("hold the clean colour", buffer.readu8(out, o + 1), 220)
	end
	check("and then nothing more", (RestorePaint.take(map)), nil)
end

-- A stroke is a line, not two dabs: the texels between its ends are cleaned too.
RestorePaint.stroke(map, RestorePaint.FRONT, 0.1, 0.4, 0.9, 0.4, 0.05, 0.08)
do
	local _, g = at(32, 22) -- b = 0.4 is a fifth of the way down the square
	check("the middle of a fast stroke is clean", g, 220)
end

-- A rule sets a shape: a half-clean band never goes past the two pictures, and a later
-- stroke still finishes it.
local band = RestorePaint.preset(map, RestorePaint.FRONT, 0, 0, 1, 0.1, function(_a: number, _b: number): number
	return 0.5
end)
check("the band sets texels", band > 0, true)
do
	local r, g = at(40, 46) -- b = 0.03
	check("half clean is in between", r >= 10 and r <= 200 and g >= 60 and g <= 220, true)
end

-- The wipe finishes whatever is left, edge to edge.
RestorePaint.wipe(map, RestorePaint.FRONT, -1, 2, 1)
check("the front is all clean", RestorePaint.share(map, RestorePaint.FRONT), 1)
check("the top is untouched", RestorePaint.share(map, RestorePaint.TOP), 0)
do
	local wrong = 0
	for i = 0, map.count - 1 do
		if buffer.readu8(map.plane, i) == RestorePaint.FRONT then
			local o = buffer.readu32(map.idx, i * 4) * 4
			if buffer.readu8(pixels, o) ~= 10 or buffer.readu8(pixels, o + 1) ~= 220 or buffer.readu8(pixels, o + 2) ~= 160 then
				wrong += 1
			end
		end
	end
	check("every front texel is the clean colour", wrong, 0)
	-- Nothing that is not on the map has changed.
	local mapped: { [number]: boolean } = {}
	for i = 0, map.count - 1 do
		mapped[buffer.readu32(map.idx, i * 4)] = true
	end
	local strays = 0
	for p = 0, SIZE * SIZE - 1 do
		if not mapped[p] and buffer.readu32(pixels, p * 4) ~= buffer.readu32(worn, p * 4) then
			strays += 1
		end
	end
	check("no pixel off the counter changed", strays, 0)
	local alpha = 0
	for p = 0, SIZE * SIZE - 1 do
		if buffer.readu8(pixels, p * 4 + 3) ~= 255 then
			alpha += 1
		end
	end
	check("the picture stays solid", alpha, 0)
end

-- Sheltered paint: the worn colour itself is nearer the clean one, evenly, and it is still
-- unscrubbed paint that a stroke takes the rest of the way.
do
	local other = RestorePaint.build(
		blob({
			{ 0.25, 0.25, 0.75, 0.25, 0.75, 0.75, 0, 0.5, 1, 0.5, 1, 0, 0.1, 0.1, 0.9, 0.1, 0.9, 0.9, 3 },
			{ 0.25, 0.25, 0.75, 0.75, 0.25, 0.75, 0, 0.5, 1, 0, 0, 0, 0.1, 0.1, 0.9, 0.9, 0.1, 0.9, 3 },
		}),
		SIZE,
		4000
	)
	RestorePaint.bind(other, worn, clean, CLEAN)
	local n = RestorePaint.shelter(other, RestorePaint.FRONT, 0, 0, 1, 0.5, function(a: number, _b: number): number
		return if a < 0.5 then 0.5 else 0
	end)
	check("half the square is sheltered", n > 400 and n < 700, true)
	local px = other.pixels :: buffer
	local o = (32 * SIZE + 24) * 4
	check("halfway between the two pictures, evenly", string.format("%d %d %d", buffer.readu8(px, o), buffer.readu8(px, o + 1), buffer.readu8(px, o + 2)), "105 140 90")
	o = (32 * SIZE + 40) * 4
	check("the other half is as worn as before", string.format("%d %d %d", buffer.readu8(px, o), buffer.readu8(px, o + 1), buffer.readu8(px, o + 2)), "200 60 20")
	check("sheltered paint is not scrubbed paint", RestorePaint.share(other, RestorePaint.FRONT), 0)
	RestorePaint.stroke(other, RestorePaint.FRONT, 0.25, 0.25, 0.25, 0.25, 0.1, 0.2)
	o = (32 * SIZE + 24) * 4
	check("a stroke cleans it the rest of the way", string.format("%d %d %d", buffer.readu8(px, o), buffer.readu8(px, o + 1), buffer.readu8(px, o + 2)), "10 220 160")
end

-- How a texel breaks: not at all untouched, wholly when rubbed through, and never backwards.
check("untouched: worn", RestorePaint.broken(0, 255), 0)
check("untouched, any grit: worn", RestorePaint.broken(0, 0), 0)
check("rubbed through, most grit: clean", RestorePaint.broken(255, 255), 1)
do
	local steady = true
	for noise = 0, 255, 51 do
		local was = 0
		for m = 0, 255, 5 do
			local now = RestorePaint.broken(m, noise)
			steady = steady and now >= was
			was = now
		end
	end
	check("more rubbing never makes it dirtier", steady, true)
end

local report = string.format("restore paint checks: %d passed, %d failed", passed, #failures)
if #failures > 0 then
	error(report .. "\n" .. table.concat(failures, "\n"))
end
return report
