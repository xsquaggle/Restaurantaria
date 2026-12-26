--!strict
--!native
--!optimize 2
-- Localized cleaning for a single-mesh counter: which texels of the worn counter's picture a
-- sponge at a place on the counter touches, and what each becomes as it is cleaned.
--
-- Nothing is drawn here. A cleaned texel takes the colour the APPROVED CLEAN counter has at
-- the same spot on the same surface; in between it is a mix of the two approved pictures. The
-- pairing comes from the paint map (tools/restore/make_paintmap.py, built from copies of the
-- approved Blender files): one record for every triangle of the worn counter's body that the
-- camera can see, saying where it lies in the worn picture, where it lies on the counter, and
-- where the same surface lies in the clean counter's picture.
--
-- Pure (buffers and numbers only), so it runs offline (tests/restore_paint_check.luau). The
-- caller owns the picture: it reads the two approved pictures' pixels, hands them to bind(),
-- and writes the rectangle take() returns into its EditableImage once a frame.
--
-- "Places on the counter" here are the paint map's own plane coordinates in metres: on the
-- front plane a = the model's X and b = its Y; on the top plane a = X and b = Z.

local RestorePaint = {}

RestorePaint.FRONT = 1
RestorePaint.TOP = 2
-- Texels just outside a triangle's edge are claimed too, so the picture's own filtering never
-- shows a worn rim round a cleaned piece. In texels.
RestorePaint.FAT = 1.6
RestorePaint.CELL = 0.05 -- metres: the grid that finds the texels under the sponge
-- How a texel breaks from worn to clean as it is rubbed: not a smooth fade but patches letting
-- go, each texel with its own threshold (`noise`). PROPOSALS, to tune by eye.
RestorePaint.BREAK = { gain = 1.25, grit = 0.45, width = 0.55 }

export type Grid = { a0: number, b0: number, nx: number, ny: number, start: buffer, items: buffer }
export type Map = {
	size: number,
	count: number,
	idx: buffer, -- u32: the texel's place in the picture (row * size + column)
	a: buffer, -- f32
	b: buffer, -- f32
	plane: buffer, -- u8: FRONT or TOP
	cu: buffer?, -- f32, until bind()
	cv: buffer?,
	mask: buffer, -- u8: how clean, 0..255
	noise: buffer, -- u8
	worn: buffer, -- 3 bytes a texel
	clean: buffer,
	pixels: buffer?, -- the whole picture, RGBA, as it stands now
	grids: { Grid },
	x0: number, -- the rectangle changed since the last take()
	y0: number,
	x1: number,
	y1: number,
	cleaned: { number }, -- per plane: texels at full clean
	total: { number },
}

local RECORD = 76
local HEADER = 12

local function hash(x: number, y: number): number
	-- Products stay under 2^53, so no bits are lost on the way to 32.
	local h = bit32.bxor(bit32.band(x * 73856093, 0xffffffff), bit32.band(y * 19349663, 0xffffffff))
	h = bit32.band(bit32.band(bit32.bxor(h, bit32.rshift(h, 15)), 0xfffff) * 40503, 0xffffffff)
	h = bit32.bxor(h, bit32.rshift(h, 11))
	return bit32.band(h, 0xffff) / 0xffff
end

-- Smooth blotches about 3 cm across, with a little per-texel grit on top.
local function blotch(a: number, b: number, k: number): number
	local x, y = a * 34 + 500, b * 34 + 500
	local xi, yi = math.floor(x), math.floor(y)
	local fx, fy = x - xi, y - yi
	fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
	local top = hash(xi, yi) + (hash(xi + 1, yi) - hash(xi, yi)) * fx
	local bottom = hash(xi, yi + 1) + (hash(xi + 1, yi + 1) - hash(xi, yi + 1)) * fx
	return (top + (bottom - top) * fy) * 0.72 + hash(k, 77) * 0.28
end

-- blob: the paint map (header "PPT1", triangle count, the picture size it was checked at; then
-- per triangle 18 f32: its three corners in the worn picture (0..1, from the top left), on the
-- counter's plane (metres), and in the clean picture; then a u32 zone, 4 = the top).
-- size: the side of the worn picture as it will be shown. capacity: the most texels to hold.
function RestorePaint.build(blob: buffer, size: number, capacity: number, breathe: (() -> ())?): Map
	assert(buffer.readstring(blob, 0, 4) == "PPT1", "not a paint map")
	local n = buffer.readu32(blob, 4)
	local claim = buffer.create(size * size)
	local idx = buffer.create(capacity * 4)
	local ea = buffer.create(capacity * 4)
	local eb = buffer.create(capacity * 4)
	local ecu = buffer.create(capacity * 4)
	local ecv = buffer.create(capacity * 4)
	local plane = buffer.create(capacity)
	local count = 0
	local total = { 0, 0 }
	for pass = 1, 2 do
		local margin = if pass == 1 then 0.001 else RestorePaint.FAT
		for t = 0, n - 1 do
			if breathe and t % 32 == 0 then
				breathe()
			end
			local o = HEADER + t * RECORD
			local x0, y0 = buffer.readf32(blob, o) * size, buffer.readf32(blob, o + 4) * size
			local x1, y1 = buffer.readf32(blob, o + 8) * size, buffer.readf32(blob, o + 12) * size
			local x2, y2 = buffer.readf32(blob, o + 16) * size, buffer.readf32(blob, o + 20) * size
			local d = (y1 - y2) * (x0 - x2) + (x2 - x1) * (y0 - y2)
			if math.abs(d) < 1e-9 then
				continue
			end
			local a0, b0 = buffer.readf32(blob, o + 24), buffer.readf32(blob, o + 28)
			local a1, b1 = buffer.readf32(blob, o + 32), buffer.readf32(blob, o + 36)
			local a2, b2 = buffer.readf32(blob, o + 40), buffer.readf32(blob, o + 44)
			local u0, v0 = buffer.readf32(blob, o + 48), buffer.readf32(blob, o + 52)
			local u1, v1 = buffer.readf32(blob, o + 56), buffer.readf32(blob, o + 60)
			local u2, v2 = buffer.readf32(blob, o + 64), buffer.readf32(blob, o + 68)
			local which = if buffer.readu32(blob, o + 72) == 4 then RestorePaint.TOP else RestorePaint.FRONT
			-- The three weights of a point are straight lines in x on a row: l = k * x + c(y).
			local k0, k1 = (y1 - y2) / d, (y2 - y0) / d
			local k2 = -(k0 + k1)
			local ad = math.abs(d)
			local m0 = margin * math.sqrt((x1 - x2) ^ 2 + (y1 - y2) ^ 2) / ad
			local m1 = margin * math.sqrt((x2 - x0) ^ 2 + (y2 - y0) ^ 2) / ad
			local m2 = margin * math.sqrt((x0 - x1) ^ 2 + (y0 - y1) ^ 2) / ad
			local rowLo = math.max(0, math.floor(math.min(y0, y1, y2) - margin))
			local rowHi = math.min(size - 1, math.ceil(math.max(y0, y1, y2) + margin))
			-- A thin triangle's widened edges meet far past its corner: stay in its own box.
			local colLo = math.max(0, math.floor(math.min(x0, x1, x2) - margin))
			local colHi = math.min(size - 1, math.ceil(math.max(x0, x1, x2) + margin))
			for py = rowLo, rowHi do
				local gy = py + 0.5
				local c0 = (-(y1 - y2) * x2 + (x2 - x1) * (gy - y2)) / d
				local c1 = (-(y2 - y0) * x2 + (x0 - x2) * (gy - y2)) / d
				local c2 = 1 - c0 - c1
				local lo, hi = -math.huge, math.huge
				local open = true
				-- k * x + c >= -m
				if k0 > 1e-12 then
					lo = math.max(lo, (-m0 - c0) / k0)
				elseif k0 < -1e-12 then
					hi = math.min(hi, (-m0 - c0) / k0)
				elseif c0 < -m0 then
					open = false
				end
				if k1 > 1e-12 then
					lo = math.max(lo, (-m1 - c1) / k1)
				elseif k1 < -1e-12 then
					hi = math.min(hi, (-m1 - c1) / k1)
				elseif c1 < -m1 then
					open = false
				end
				if k2 > 1e-12 then
					lo = math.max(lo, (-m2 - c2) / k2)
				elseif k2 < -1e-12 then
					hi = math.min(hi, (-m2 - c2) / k2)
				elseif c2 < -m2 then
					open = false
				end
				if not open then
					continue
				end
				local pxLo = math.max(colLo, math.ceil(lo - 0.5))
				local pxHi = math.min(colHi, math.floor(hi - 0.5))
				for px = pxLo, pxHi do
					local at = py * size + px
					if buffer.readu8(claim, at) == 0 and count < capacity then
						buffer.writeu8(claim, at, 1)
						local gx = px + 0.5
						local l0, l1 = k0 * gx + c0, k1 * gx + c1
						local l2 = 1 - l0 - l1
						buffer.writeu32(idx, count * 4, at)
						buffer.writef32(ea, count * 4, l0 * a0 + l1 * a1 + l2 * a2)
						buffer.writef32(eb, count * 4, l0 * b0 + l1 * b1 + l2 * b2)
						buffer.writef32(ecu, count * 4, l0 * u0 + l1 * u1 + l2 * u2)
						buffer.writef32(ecv, count * 4, l0 * v0 + l1 * v1 + l2 * v2)
						buffer.writeu8(plane, count, which)
						total[which] += 1
						count += 1
					end
				end
			end
		end
	end

	local noise = buffer.create(count)
	for i = 0, count - 1 do
		if breathe and i % 8192 == 0 then
			breathe()
		end
		local v = blotch(buffer.readf32(ea, i * 4), buffer.readf32(eb, i * 4), buffer.readu32(idx, i * 4))
		buffer.writeu8(noise, i, math.floor(math.clamp(v, 0, 1) * 255))
	end

	-- A grid per plane: the texels of each cell, one after another.
	local grids: { Grid } = {}
	for which = 1, 2 do
		local alo, blo, ahi, bhi = math.huge, math.huge, -math.huge, -math.huge
		for i = 0, count - 1 do
			if buffer.readu8(plane, i) == which then
				local a, b = buffer.readf32(ea, i * 4), buffer.readf32(eb, i * 4)
				alo, ahi = math.min(alo, a), math.max(ahi, a)
				blo, bhi = math.min(blo, b), math.max(bhi, b)
			end
		end
		if total[which] == 0 then
			alo, blo, ahi, bhi = 0, 0, 0, 0
		end
		local cell = RestorePaint.CELL
		local nx = math.max(1, math.floor((ahi - alo) / cell) + 1)
		local ny = math.max(1, math.floor((bhi - blo) / cell) + 1)
		local start = buffer.create((nx * ny + 1) * 4)
		for i = 0, count - 1 do
			if buffer.readu8(plane, i) == which then
				local cx = math.floor((buffer.readf32(ea, i * 4) - alo) / cell)
				local cy = math.floor((buffer.readf32(eb, i * 4) - blo) / cell)
				local c = (cy * nx + cx + 1) * 4
				buffer.writeu32(start, c, buffer.readu32(start, c) + 1)
			end
		end
		for c = 1, nx * ny do
			buffer.writeu32(start, c * 4, buffer.readu32(start, c * 4) + buffer.readu32(start, (c - 1) * 4))
		end
		local items = buffer.create(math.max(1, total[which]) * 4)
		local fill = buffer.create(nx * ny * 4)
		for i = 0, count - 1 do
			if buffer.readu8(plane, i) == which then
				local cx = math.floor((buffer.readf32(ea, i * 4) - alo) / cell)
				local cy = math.floor((buffer.readf32(eb, i * 4) - blo) / cell)
				local c = cy * nx + cx
				local at = buffer.readu32(start, c * 4) + buffer.readu32(fill, c * 4)
				buffer.writeu32(items, at * 4, i)
				buffer.writeu32(fill, c * 4, buffer.readu32(fill, c * 4) + 1)
			end
		end
		grids[which] = { a0 = alo, b0 = blo, nx = nx, ny = ny, start = start, items = items }
	end

	return {
		size = size,
		count = count,
		idx = idx,
		a = ea,
		b = eb,
		plane = plane,
		cu = ecu,
		cv = ecv,
		mask = buffer.create(count),
		noise = noise,
		worn = buffer.create(count * 3),
		clean = buffer.create(count * 3),
		pixels = nil,
		grids = grids,
		x0 = math.huge,
		y0 = math.huge,
		x1 = -math.huge,
		y1 = -math.huge,
		cleaned = { 0, 0 },
		total = total,
	}
end

-- wornPixels: the worn picture, RGBA, map.size square. cleanPixels: the clean counter's
-- picture, RGBA, cleanSize square. After this the map holds each texel's two colours and the
-- picture as it stands (all worn).
function RestorePaint.bind(map: Map, wornPixels: buffer, cleanPixels: buffer, cleanSize: number)
	local cu, cv = map.cu :: buffer, map.cv :: buffer
	local hi = cleanSize - 1
	for i = 0, map.count - 1 do
		local at = buffer.readu32(map.idx, i * 4) * 4
		buffer.writeu8(map.worn, i * 3, buffer.readu8(wornPixels, at))
		buffer.writeu8(map.worn, i * 3 + 1, buffer.readu8(wornPixels, at + 1))
		buffer.writeu8(map.worn, i * 3 + 2, buffer.readu8(wornPixels, at + 2))
		-- The clean colour, read between its four nearest texels.
		local x = math.clamp(buffer.readf32(cu, i * 4) * cleanSize - 0.5, 0, hi)
		local y = math.clamp(buffer.readf32(cv, i * 4) * cleanSize - 0.5, 0, hi)
		local xi, yi = math.min(math.floor(x), hi - 1), math.min(math.floor(y), hi - 1)
		local fx, fy = x - xi, y - yi
		local p = (yi * cleanSize + xi) * 4
		local q = p + cleanSize * 4
		for c = 0, 2 do
			local top = buffer.readu8(cleanPixels, p + c) * (1 - fx) + buffer.readu8(cleanPixels, p + 4 + c) * fx
			local bottom = buffer.readu8(cleanPixels, q + c) * (1 - fx) + buffer.readu8(cleanPixels, q + 4 + c) * fx
			buffer.writeu8(map.clean, i * 3 + c, math.floor(top * (1 - fy) + bottom * fy + 0.5))
		end
	end
	local pixels = buffer.create(map.size * map.size * 4)
	buffer.copy(pixels, 0, wornPixels, 0, map.size * map.size * 4)
	map.pixels = pixels
	map.cu, map.cv = nil, nil
end

-- How far toward clean a texel rubbed to `m` (0..255) has broken, 0..1.
function RestorePaint.broken(m: number, noise: number): number
	local B = RestorePaint.BREAK
	local t = math.clamp((m / 255 * B.gain - noise / 255 * B.grit) / B.width, 0, 1)
	return t * t * (3 - 2 * t)
end

local function paint(map: Map, i: number, m: number)
	local old = buffer.readu8(map.mask, i)
	buffer.writeu8(map.mask, i, m)
	local which = buffer.readu8(map.plane, i)
	if m == 255 and old < 255 then
		map.cleaned[which] += 1
	elseif old == 255 and m < 255 then
		map.cleaned[which] -= 1
	end
	local f = RestorePaint.broken(m, buffer.readu8(map.noise, i))
	local pixels = map.pixels :: buffer
	local at = buffer.readu32(map.idx, i * 4)
	local o = i * 3
	for c = 0, 2 do
		local w = buffer.readu8(map.worn, o + c)
		buffer.writeu8(pixels, at * 4 + c, math.floor(w + (buffer.readu8(map.clean, o + c) - w) * f + 0.5))
	end
	local x, y = at % map.size, at // map.size
	if x < map.x0 then
		map.x0 = x
	end
	if x > map.x1 then
		map.x1 = x
	end
	if y < map.y0 then
		map.y0 = y
	end
	if y > map.y1 then
		map.y1 = y
	end
end

-- One stroke of the sponge on a plane, from (a0, b0) to (a1, b1): fully clean within `inner`
-- of the stroke, falling to nothing at `outer`. A texel only ever gets cleaner. Returns how
-- many texels changed.
function RestorePaint.stroke(map: Map, which: number, a0: number, b0: number, a1: number, b1: number, inner: number, outer: number): number
	local g = map.grids[which]
	local cell = RestorePaint.CELL
	local cx0 = math.max(0, math.floor((math.min(a0, a1) - outer - g.a0) / cell))
	local cx1 = math.min(g.nx - 1, math.floor((math.max(a0, a1) + outer - g.a0) / cell))
	local cy0 = math.max(0, math.floor((math.min(b0, b1) - outer - g.b0) / cell))
	local cy1 = math.min(g.ny - 1, math.floor((math.max(b0, b1) + outer - g.b0) / cell))
	local da, db = a1 - a0, b1 - b0
	local len2 = da * da + db * db
	local outer2 = outer * outer
	local changed = 0
	for cy = cy0, cy1 do
		for cx = cx0, cx1 do
			local c = cy * g.nx + cx
			for k = buffer.readu32(g.start, c * 4), buffer.readu32(g.start, c * 4 + 4) - 1 do
				local i = buffer.readu32(g.items, k * 4)
				local old = buffer.readu8(map.mask, i)
				if old < 255 then
					local pa, pb = buffer.readf32(map.a, i * 4), buffer.readf32(map.b, i * 4)
					local t = if len2 > 0 then math.clamp(((pa - a0) * da + (pb - b0) * db) / len2, 0, 1) else 0
					local ex, ey = pa - (a0 + da * t), pb - (b0 + db * t)
					local d2 = ex * ex + ey * ey
					if d2 < outer2 then
						local d = math.sqrt(d2)
						local w = 1
						if d > inner then
							local s = (d - inner) / (outer - inner)
							w = 1 - s * s * (3 - 2 * s)
						end
						local m = math.floor(w * 255 + 0.5)
						if m > old then
							paint(map, i, m)
							changed += 1
						end
					end
				end
			end
		end
	end
	return changed
end

-- Everything on a plane between a = from and a = to becomes at least `level` clean (0..1):
-- the wipe that finishes what the sponge left, and later the cloth along the top. Call it
-- with a moving edge. Returns how many texels changed.
function RestorePaint.wipe(map: Map, which: number, from: number, to: number, level: number, soft: number?): number
	local g = map.grids[which]
	local cell = RestorePaint.CELL
	local lo, hi = math.min(from, to), math.max(from, to)
	local cx0 = math.max(0, math.floor((lo - g.a0) / cell))
	local cx1 = math.min(g.nx - 1, math.floor((hi - g.a0) / cell))
	local m = math.floor(math.clamp(level, 0, 1) * 255 + 0.5)
	local changed = 0
	for cx = cx0, cx1 do
		for cy = 0, g.ny - 1 do
			local c = cy * g.nx + cx
			for k = buffer.readu32(g.start, c * 4), buffer.readu32(g.start, c * 4 + 4) - 1 do
				local i = buffer.readu32(g.items, k * 4)
				local old = buffer.readu8(map.mask, i)
				if old < m then
					local pa = buffer.readf32(map.a, i * 4)
					if pa >= lo and pa <= hi then
						-- With `soft` (metres) the wipe's two ends fade in, so a moving wipe has no hard line.
						local now = m
						if soft and soft > 0 then
							now = math.floor(m * math.clamp(math.min(pa - lo, hi - pa) / soft, 0, 1) + 0.5)
						end
						if now > old then
							paint(map, i, now)
							changed += 1
						end
					end
				end
			end
		end
	end
	return changed
end

-- A shape set by a rule: within the box, each texel becomes at least as clean as level(a, b)
-- says (0..1). For the cleaner strip the board kept covered.
function RestorePaint.preset(map: Map, which: number, a0: number, b0: number, a1: number, b1: number, level: (number, number) -> number): number
	local g = map.grids[which]
	local cell = RestorePaint.CELL
	local cx0 = math.max(0, math.floor((a0 - g.a0) / cell))
	local cx1 = math.min(g.nx - 1, math.floor((a1 - g.a0) / cell))
	local cy0 = math.max(0, math.floor((b0 - g.b0) / cell))
	local cy1 = math.min(g.ny - 1, math.floor((b1 - g.b0) / cell))
	local changed = 0
	for cy = cy0, cy1 do
		for cx = cx0, cx1 do
			local c = cy * g.nx + cx
			for k = buffer.readu32(g.start, c * 4), buffer.readu32(g.start, c * 4 + 4) - 1 do
				local i = buffer.readu32(g.items, k * 4)
				local m = math.floor(math.clamp(level(buffer.readf32(map.a, i * 4), buffer.readf32(map.b, i * 4)), 0, 1) * 255 + 0.5)
				if m > buffer.readu8(map.mask, i) then
					paint(map, i, m)
					changed += 1
				end
			end
		end
	end
	return changed
end

-- Paint that was sheltered: within the box, each texel's WORN colour itself moves toward its
-- clean colour by level(a, b) (0..1), evenly, with no breaking up. It is still worn paint (it
-- counts as unscrubbed and a stroke cleans it the rest of the way), only less weathered. For
-- the strip the board kept covered. Returns how many texels changed.
function RestorePaint.shelter(map: Map, which: number, a0: number, b0: number, a1: number, b1: number, level: (number, number) -> number): number
	local g = map.grids[which]
	local cell = RestorePaint.CELL
	local cx0 = math.max(0, math.floor((a0 - g.a0) / cell))
	local cx1 = math.min(g.nx - 1, math.floor((a1 - g.a0) / cell))
	local cy0 = math.max(0, math.floor((b0 - g.b0) / cell))
	local cy1 = math.min(g.ny - 1, math.floor((b1 - g.b0) / cell))
	local changed = 0
	for cy = cy0, cy1 do
		for cx = cx0, cx1 do
			local c = cy * g.nx + cx
			for k = buffer.readu32(g.start, c * 4), buffer.readu32(g.start, c * 4 + 4) - 1 do
				local i = buffer.readu32(g.items, k * 4)
				local l = math.clamp(level(buffer.readf32(map.a, i * 4), buffer.readf32(map.b, i * 4)), 0, 1)
				if l > 0 then
					for ch = 0, 2 do
						local w = buffer.readu8(map.worn, i * 3 + ch)
						buffer.writeu8(map.worn, i * 3 + ch, math.floor(w + (buffer.readu8(map.clean, i * 3 + ch) - w) * l + 0.5))
					end
					paint(map, i, buffer.readu8(map.mask, i))
					changed += 1
				end
			end
		end
	end
	return changed
end

-- The part of the picture that changed since the last call: its left, top, width, height and
-- its pixels (RGBA, row by row), or nil when nothing changed. `scratch` is reused when it is
-- big enough.
function RestorePaint.take(map: Map, scratch: buffer?): (number?, number?, number?, number?, buffer?)
	if map.x1 < map.x0 then
		return nil, nil, nil, nil, nil
	end
	local x, y = map.x0, map.y0
	local w, h = map.x1 - map.x0 + 1, map.y1 - map.y0 + 1
	local out = if scratch and buffer.len(scratch) == w * h * 4 then scratch else buffer.create(w * h * 4)
	local pixels = map.pixels :: buffer
	for row = 0, h - 1 do
		buffer.copy(out, row * w * 4, pixels, ((y + row) * map.size + x) * 4, w * 4)
	end
	map.x0, map.y0, map.x1, map.y1 = math.huge, math.huge, -math.huge, -math.huge
	return x, y, w, h, out
end

-- The share of a plane's texels that are fully clean.
function RestorePaint.share(map: Map, which: number): number
	return if map.total[which] > 0 then map.cleaned[which] / map.total[which] else 0
end

return RestorePaint
