--!strict
-- The one cheese map (Lawson, 2026-10-29 13:45: cheese is graded on how much of the pizza it
-- really covers, one shared coverage map read by both the picture and the grade). Built from the
-- accepted pinches on the actual dough (dough-local, so an oval keeps its own outline) and read
-- by MakeCheese.grade (coverage), by the Make hints, and by every drawn view (MakeLayers): the
-- strict surface is this map's own outline, the baked base is chosen and shaped from it.
-- Pure functions, shared by server, client and tests.
--
-- The map is a grid of nodes GRID_STEP apart over the dough-local square. At each node on the
-- dough (radius up to DOUGH) it holds:
--  * count: how many pinch footprints (PrepFood.PINCH_RADIUS discs) cover the node; and
--  * edge: the signed distance to the nearest footprint's rim (positive inside), clipped by the
--    dough's own edge, so the strict surface is the union of the footprints on the dough, drawn
--    with its real outline (linear interpolation between nodes; no gap fill).
-- Cheese stops at the dough's actual outer edge (Lawson; Astra r21): no node past DOUGH ever
-- holds cheese, and PrepFood refuses pinch centres past it (no accepted deposit, no supply used).
-- The smaller edible target (EDIBLE, 0.84) is only where coverage is graded.
--
-- Presentation (Lawson 2026-11-01 22:08, with Astra): the baked look is an authored finished
-- cheese base chosen by coverage, amount and evenness, not the order grade. look() picks the
-- variant and shapes the base from this map (broad misses and heavy piles kept, gaps between
-- shreds closed). It changes the picture only: the recorded score is the grade's, from the map.
-- Every threshold below marked "proposal" is a proposal, not an approved value.

local PrepFood = require(script.Parent.PrepFood)
local SurfaceTiles = require(script.Parent.SurfaceTiles)

local CheeseMap = {}

CheeseMap.DOUGH = 0.95 -- the dough's outer edge, dough-local
CheeseMap.EDIBLE = 0.84 -- the edible target, where coverage is graded
CheeseMap.GRID_STEP = 0.04
CheeseMap.G = 24 -- nodes run from -G to G on each axis (0.96 each way)
-- Proposals (presentation only, Lawson to judge; no earlier percentage is approved):
-- PILE: a node under this many footprints or more is a heavy pile.
CheeseMap.PILE = 4
-- CLOSE: the baked base closes any bare gap the cheese leaves that a disc of this radius cannot
-- fit into (a morphological closing of the covered nodes), so the gaps between shreds melt shut
-- while a miss wider than about 2 x CLOSE stays bare. SMOOTH: the base's outline is then
-- smoothed (a blur cut at half). BROAD_MISS: a bare region of the base at least this share of
-- the edible area is a broad miss. RIM: a bare band this wide just inside the edible edge is
-- left out of the variant's measures, as on a real pizza where sauce shows between the cheese
-- and the crust (the grade still counts it).
CheeseMap.CLOSE = 0.2 -- 0.08 before 2026-11-30 (petal gaps and a pinhole stayed open)
CheeseMap.SMOOTH = 0.05
CheeseMap.BROAD_MISS = 0.03
CheeseMap.RIM = 0.08
-- MELT (2026-11-30, Lawson and Astra's QA of the finished-base art): after the closing, the base
-- spreads this far past the cheese (a dilation), as melting cheese runs, so a normal pass reaches
-- the rim as one melt; a broad miss shrinks by MELT at its edge and stays bare. BASE_EDGE: the base stops here, inside the crust band, so a rim of crust shows
-- (0.89 of the dough's 0.95 edge: about 4 px of rim on a 120 px pizza). Proposals; the map,
-- its coverage and every score are unchanged (look() only draws).
CheeseMap.MELT = 0.08
CheeseMap.BASE_EDGE = 0.89
-- Variant bands (proposals): "heavy" when at least HEAVY_SHARE of the deposited cheese is piled
-- above PILE - 1 layers, or the deposit is over HEAVY_AMOUNT even layers; otherwise "even" when
-- the base covers at least GOOD_COVERAGE of the edible area inside the rim with no broad miss;
-- otherwise "patchy".
CheeseMap.GOOD_COVERAGE = 0.8
CheeseMap.HEAVY_SHARE = 0.25
CheeseMap.HEAVY_AMOUNT = 1.6

local G, H = CheeseMap.G, CheeseMap.GRID_STEP
local SIDE = 2 * G + 1
CheeseMap.SIDE = SIDE

-- Node index of grid coordinates (gx, gy) in -G..G.
local function idx(gx: number, gy: number): number
	return (gx + G) * SIDE + (gy + G) + 1
end
CheeseMap.index = idx

-- Fixed per-node data: radius and whether on the dough / edible area.
local NODES = SIDE * SIDE
local radius: { number } = table.create(NODES, 0)
local onDough: { boolean } = table.create(NODES, false)
local edible: { boolean } = table.create(NODES, false)
local inner: { boolean } = table.create(NODES, false)
local edibleCount, innerCount = 0, 0
for gx = -G, G do
	for gy = -G, G do
		local i = idx(gx, gy)
		local r = math.sqrt((gx * H) ^ 2 + (gy * H) ^ 2)
		radius[i] = r
		onDough[i] = r <= CheeseMap.DOUGH + 1e-9
		edible[i] = r <= CheeseMap.EDIBLE + 1e-9
		inner[i] = r <= CheeseMap.EDIBLE - CheeseMap.RIM + 1e-9
		if edible[i] then
			edibleCount += 1
		end
		if inner[i] then
			innerCount += 1
		end
	end
end
CheeseMap.radius = radius
CheeseMap.onDough = onDough
CheeseMap.edible = edible
CheeseMap.inner = inner
CheeseMap.EDIBLE_NODES = edibleCount

export type Vec = { x: number, y: number }
export type Map = {
	count: { number },
	edge: { number },
	pinches: number,
}

local FAR = -1 -- edge value of a node no footprint comes near (well outside every rim)

-- Builds the map from accepted pinches (dough-local). Pinches past the dough's edge (which
-- PrepFood refuses) would add nothing past it either.
function CheeseMap.build(pinches: { Vec }): Map
	local R = PrepFood.PINCH_RADIUS
	local count = table.create(NODES, 0)
	local edge = table.create(NODES, FAR)
	local reach = R + 2 * H
	for _, p in pinches do
		local x0, x1 = math.max(-G, math.floor((p.x - reach) / H)), math.min(G, math.ceil((p.x + reach) / H))
		local y0, y1 = math.max(-G, math.floor((p.y - reach) / H)), math.min(G, math.ceil((p.y + reach) / H))
		for gx = x0, x1 do
			for gy = y0, y1 do
				local i = idx(gx, gy)
				local d = math.sqrt((gx * H - p.x) ^ 2 + (gy * H - p.y) ^ 2)
				local e = R - d
				if e > edge[i] then
					edge[i] = e
				end
				if e >= 0 and onDough[i] then
					count[i] += 1
				end
			end
		end
	end
	-- Clip by the dough's own edge: nothing shows or counts past it.
	for i = 1, NODES do
		local inside = CheeseMap.DOUGH - radius[i]
		if inside < edge[i] then
			edge[i] = inside
		end
		if not onDough[i] then
			count[i] = 0
		end
	end
	return { count = count, edge = edge, pinches = #pinches }
end

-- Coverage of the edible area (share of edible nodes under at least one footprint), the mean
-- footprint count there (amount; one even layer of 24 pinches is about 1), the share of edible
-- nodes piled (count >= PILE), evenness (1 minus the spread of the counts over the edible area
-- against their mean, 0..1), the share of the crust band covered, and the largest bare region
-- inside the edible area (share of the edible area, 4-connected nodes).
export type Measure = {
	coverage: number,
	amount: number,
	piled: number,
	evenness: number,
	crust: number,
	largestMiss: number,
}

function CheeseMap.measure(map: Map): Measure
	local covered, sum, sum2, piled, crustN, crustCovered = 0, 0, 0, 0, 0, 0
	for i = 1, NODES do
		local c = map.count[i]
		if edible[i] then
			sum += c
			sum2 += c * c
			if c >= 1 then
				covered += 1
			end
			if c >= CheeseMap.PILE then
				piled += 1
			end
		elseif onDough[i] then
			crustN += 1
			if c >= 1 then
				crustCovered += 1
			end
		end
	end
	local n = edibleCount
	local mean = sum / n
	local var = math.max(0, sum2 / n - mean * mean)
	local evenness = if mean > 0 then math.clamp(1 - math.sqrt(var) / mean, 0, 1) else 0
	-- Largest bare region inside the edible area.
	local seen: { [number]: boolean } = {}
	local largest = 0
	for gx = -G, G do
		for gy = -G, G do
			local i = idx(gx, gy)
			if edible[i] and map.count[i] == 0 and not seen[i] then
				local size = 0
				local stack = { { gx, gy } }
				seen[i] = true
				while #stack > 0 do
					local top = table.remove(stack) :: { number }
					size += 1
					for _, d in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
						local nx, ny = top[1] + d[1], top[2] + d[2]
						if nx >= -G and nx <= G and ny >= -G and ny <= G then
							local j = idx(nx, ny)
							if edible[j] and map.count[j] == 0 and not seen[j] then
								seen[j] = true
								table.insert(stack, { nx, ny })
							end
						end
					end
				end
				largest = math.max(largest, size)
			end
		end
	end
	return {
		coverage = covered / n,
		amount = mean,
		piled = piled / n,
		evenness = evenness,
		crust = if crustN > 0 then crustCovered / crustN else 0,
		largestMiss = largest / n,
	}
end

-- A separable blur of a 0/1 node field with a Gaussian of sigma SMOOTH (in dough-local units),
-- kept on the dough. Used for the baked base's shape (presentation only).
local function blur(field: { number }, sigma: number): { number }
	local k = math.max(1, math.ceil(2.5 * sigma / H))
	local w = {}
	local total = 0
	for j = -k, k do
		w[j] = math.exp(-0.5 * (j * H / sigma) ^ 2)
		total += w[j]
	end
	for j = -k, k do
		w[j] /= total
	end
	local tmp = table.create(NODES, 0)
	for gx = -G, G do
		for gy = -G, G do
			local s = 0
			for j = -k, k do
				local x = gx + j
				if x >= -G and x <= G then
					s += w[j] * field[idx(x, gy)]
				end
			end
			tmp[idx(gx, gy)] = s
		end
	end
	local out = table.create(NODES, 0)
	for gx = -G, G do
		for gy = -G, G do
			local s = 0
			for j = -k, k do
				local y = gy + j
				if y >= -G and y <= G then
					s += w[j] * tmp[idx(gx, y)]
				end
			end
			out[idx(gx, gy)] = s
		end
	end
	return out
end

-- The largest connected bare region (4-connected nodes) of a node field (bare: value < 0) within
-- the nodes `within` marks, as a share of the edible area.
local function largestBare(field: { number }, within: { boolean }): number
	local seen: { [number]: boolean } = {}
	local largest = 0
	for gx = -G, G do
		for gy = -G, G do
			local i = idx(gx, gy)
			if within[i] and field[i] < 0 and not seen[i] then
				local size = 0
				local stack = { { gx, gy } }
				seen[i] = true
				while #stack > 0 do
					local top = table.remove(stack) :: { number }
					size += 1
					for _, d in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
						local nx, ny = top[1] + d[1], top[2] + d[2]
						if nx >= -G and nx <= G and ny >= -G and ny <= G then
							local j = idx(nx, ny)
							if within[j] and field[j] < 0 and not seen[j] then
								seen[j] = true
								table.insert(stack, { nx, ny })
							end
						end
					end
				end
				largest = math.max(largest, size)
			end
		end
	end
	return largest / edibleCount
end

-- Node offsets within radius r (a disc of nodes), built once per radius.
local discs: { [number]: { { number } } } = {}
local function discOf(r: number): { { number } }
	local d = discs[r]
	if not d then
		d = {}
		local k = math.floor(r / H + 1e-9)
		for dx = -k, k do
			for dy = -k, k do
				if (dx * H) ^ 2 + (dy * H) ^ 2 <= r * r + 1e-9 then
					table.insert(d, { dx, dy })
				end
			end
		end
		discs[r] = d
	end
	return d
end

-- Morphological closing of a 0/1 node field by a disc of radius CLOSE: dilate, then erode. A
-- node past the base's edge (BASE_EDGE) counts as covered while eroding only where cheese
-- inside it comes within CLOSE of it, so gaps that open onto the rim (the petals between the
-- outer pinches) close like gaps inside, and cheese that stops well short of the edge keeps its
-- own outline there (the base is clipped to BASE_EDGE afterwards).
local function close(field: { number }): { number }
	local DISC = discOf(CheeseMap.CLOSE)
	local edgeR = CheeseMap.BASE_EDGE + 1e-9
	local function onDough(j: number): boolean
		return radius[j] <= edgeR
	end
	local grown = table.create(NODES, 0)
	for gx = -G, G do
		for gy = -G, G do
			local i = idx(gx, gy)
			if field[i] >= 1 then
				for _, d in DISC do
					local x, y = gx + d[1], gy + d[2]
					if x >= -G and x <= G and y >= -G and y <= G then
						grown[idx(x, y)] = 1
					end
				end
			end
		end
	end
	-- Whether cheese on the dough lies within CLOSE of node (x, y) (memoised per node).
	local near: { [number]: boolean } = {}
	local function nearCheese(x: number, y: number): boolean
		local i = idx(x, y)
		local v = near[i]
		if v == nil then
			v = false
			for _, d in DISC do
				local a, b = x + d[1], y + d[2]
				if a >= -G and a <= G and b >= -G and b <= G then
					local j = idx(a, b)
					if onDough(j) and field[j] >= 1 then
						v = true
						break
					end
				end
			end
			near[i] = v
		end
		return v
	end
	local out = table.create(NODES, 0)
	for gx = -G, G do
		for gy = -G, G do
			local i = idx(gx, gy)
			if grown[i] >= 1 then
				local keep = 1
				for _, d in DISC do
					local x, y = gx + d[1], gy + d[2]
					if x >= -G and x <= G and y >= -G and y <= G then
						local j = idx(x, y)
						if onDough(j) and grown[j] < 1 then
							keep = 0
							break
						elseif not onDough(j) and not nearCheese(x, y) then
							keep = 0
							break
						end
					end
				end
				out[i] = keep
			end
		end
	end
	return out
end

-- Dilation of a 0/1 node field by a disc of radius r: every node within r of a covered node
-- (the melt spreading the cheese). r = 0 leaves the field as it is.
local function dilate(field: { number }, r: number): { number }
	if r <= 0 then
		return field
	end
	local d = discOf(r)
	local out = table.create(NODES, 0)
	for gx = -G, G do
		for gy = -G, G do
			if field[idx(gx, gy)] >= 1 then
				for _, o in d do
					local x, y = gx + o[1], gy + o[2]
					if x >= -G and x <= G and y >= -G and y <= G then
						out[idx(x, y)] = 1
					end
				end
			end
		end
	end
	return out
end

-- The baked look (presentation only): the variant ("even", "patchy" or "heavy") and two node
-- fields to draw at level 0 (positive inside): the base (the covered area closed by CLOSE so
-- the gaps between shreds melt shut, broad misses kept, outline smoothed, clipped to the dough)
-- and the piles (where the cheese lies PILE footprints deep, drawn over the base; strictPiles
-- are the same spots for the strict view, which keeps its piles too). Also what
-- the variant was chosen from, and the dough shares the base and the strict outline cover, so
-- every proof can report the visual-only fill.
export type Look = {
	variant: string,
	base: { number },
	piles: { number },
	strictPiles: { number }, -- the same piles clipped by the strict outline (map.edge)
	measure: Measure,
	baseCoverage: number, -- share of the edible area inside the rim under the base
	broadMiss: number, -- the base's largest bare region inside the rim (share of the edible area)
	pileShare: number, -- share of the deposited cheese piled above PILE - 1 layers
	baseShare: number,
	strictShare: number,
}

function CheeseMap.look(map: Map): Look
	local m = CheeseMap.measure(map)
	local covered = table.create(NODES, 0)
	local heavy = table.create(NODES, 0)
	local mass, pileMass = 0, 0
	for i = 1, NODES do
		local c = map.count[i]
		if c >= 1 then
			covered[i] = 1
		end
		mass += c
		if c >= CheeseMap.PILE then
			heavy[i] = 1
			pileMass += c - (CheeseMap.PILE - 1)
		end
	end
	local soft = blur(dilate(close(covered), CheeseMap.MELT), CheeseMap.SMOOTH)
	local softHeavy = blur(heavy, CheeseMap.SMOOTH)
	local base = table.create(NODES, FAR)
	local piles = table.create(NODES, FAR)
	local strictPiles = table.create(NODES, FAR)
	local baseN, strictN, doughN, edibleBase = 0, 0, 0, 0
	for i = 1, NODES do
		local inside = CheeseMap.BASE_EDGE - radius[i]
		-- Level 0 at half the blur; scaled to dough-local distance near the outline (the blur's
		-- slope at its half point is about 0.4 / sigma per unit), clipped by the dough's edge.
		base[i] = math.min((soft[i] - 0.5) * CheeseMap.SMOOTH * 2.5, inside)
		local pile = (softHeavy[i] - 0.5) * CheeseMap.SMOOTH * 2.5
		piles[i] = math.min(pile, inside, base[i])
		-- The strict view's piles: the same spots, inside its own outline.
		strictPiles[i] = math.min(pile, inside, map.edge[i])
		if onDough[i] then
			doughN += 1
			if base[i] >= 0 then
				baseN += 1
			end
			if map.count[i] >= 1 then
				strictN += 1
			end
		end
		if inner[i] and base[i] >= 0 then
			edibleBase += 1
		end
	end
	local baseCoverage = edibleBase / innerCount
	local broadMiss = largestBare(base, inner)
	local pileShare = if mass > 0 then pileMass / mass else 0
	local variant = "patchy"
	if pileShare >= CheeseMap.HEAVY_SHARE or m.amount > CheeseMap.HEAVY_AMOUNT then
		variant = "heavy"
	elseif baseCoverage >= CheeseMap.GOOD_COVERAGE and broadMiss < CheeseMap.BROAD_MISS then
		variant = "even"
	end
	return {
		variant = variant,
		base = base,
		piles = piles,
		strictPiles = strictPiles,
		measure = m,
		baseCoverage = baseCoverage,
		broadMiss = broadMiss,
		pileShare = pileShare,
		baseShare = baseN / doughN,
		strictShare = strictN / doughN,
	}
end

-- A node field's surface (level 0) as tiles, drawn on every `stride`-th node (1, 2, 3, 4 or 6:
-- strides dividing G). The client draws a small pizza on a coarser grid so its tiles are not
-- a pixel or two each (MakeLayers); the fields are smooth, so the outline keeps its shape.
-- With `turn`, on that grid turned (SurfaceTiles.build: a view stretching the dough along
-- turned axes).
function CheeseMap.tiles(field: { number }, stride: number?, turn: number?): { SurfaceTiles.Tile }
	local k = stride or 1
	assert(G % k == 0, "stride must divide CheeseMap.G")
	return SurfaceTiles.build(G // k, CheeseMap.GRID_STEP * k, function(gx: number, gy: number): number
		return field[idx(gx * k, gy * k)]
	end, 0, nil, turn)
end

-- The loose shreds (the raw pinch art, until the melt): one sprite per pinch of footprint radius
-- PrepFood.PINCH_RADIUS, drawn smaller near the dough's edge so it stops at the edge (Lawson
-- 2026-10-29: cheese stops at the pizza edge), never under SHRED_MIN. A pinch too near the edge
-- for that keeps SHRED_MIN and is drawn moved in along its radius, so it still stops at the edge.
-- Presentation only: the map (the grade) keeps the pinch where it landed. Returns the sprite's
-- centre and radius (dough-local).
CheeseMap.SHRED_MIN = 0.07
function CheeseMap.shred(p: Vec): (Vec, number)
	local r = math.sqrt(p.x * p.x + p.y * p.y)
	local radius = math.clamp(CheeseMap.DOUGH - r, CheeseMap.SHRED_MIN, PrepFood.PINCH_RADIUS)
	if r + radius <= CheeseMap.DOUGH then
		return p, radius
	end
	local k = (CheeseMap.DOUGH - radius) / r
	return { x = p.x * k, y = p.y * k }, radius
end

return CheeseMap
