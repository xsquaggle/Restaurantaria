--!strict
-- The bench restoration's numbers (Lawson, 28 Dec 2026): five pieces lie loose under leaves and
-- dirt; the player pushes the leaves off with a hand brush; the pieces and six rivets click
-- together by themselves; the restored bench is celebrated. Pure: no instances, checked offline by
-- tests/bench_plan_check.luau. The look is Theme's, the springs are MotionPlan's.
--
-- Lengths in the scene are shares of the workbench's width unless a name ends in Px. Positions on
-- the bench are shares of its picture (bnc_hero), which every piece's own picture was cut from.

local MotionPlan = require(script.Parent.MotionPlan)

local BenchPlan = {}

local function clamp01(n: number): number
	return math.clamp(n, 0, 1)
end

-- -------------------------------------------------------------------------------- the pictures

-- bnc_hero and what is seen on it: the shares of its canvas the bench covers, where its seat ends
-- and where its legs stand (tools/bench/post.py prints them).
BenchPlan.PICTURE = { aspect = 0.6697, left = 0.0286, right = 0.9714, top = 0.0991, foot = 0.9062, seat = 0.6309, legIn = 0.166, middle = 0.5 }
BenchPlan.GLOW = { w = 1.2056, h = 1.3035 } -- bnc_glow against the canvas

export type Part = { name: string, art: string, x: number, y: number, w: number, h: number }
-- In the order they are painted.
BenchPlan.PARTS = {
	{ name = "frameL", art = "bnc_frame_l", x = 0.1009, y = 0.5525, w = 0.1192, h = 0.7078 },
	{ name = "frameR", art = "bnc_frame_r", x = 0.8991, y = 0.5525, w = 0.1192, h = 0.7078 },
	{ name = "seatB", art = "bnc_seat_b", x = 0.5, y = 0.5397, w = 0.7740, h = 0.0979 },
	{ name = "seatF", art = "bnc_seat_f", x = 0.5, y = 0.5798, w = 0.8120, h = 0.1028 },
	{ name = "back", art = "bnc_back", x = 0.5, y = 0.2170, w = 0.8575, h = 0.2355 },
} :: { Part }
-- The six rivets: two through the backrest, two through each frame into the seat.
export type Rivet = { x: number, y: number, side: number }
BenchPlan.RIVETS = {
	{ x = 0.0423, y = 0.6549, side = -1 },
	{ x = 0.9577, y = 0.6549, side = 1 },
	{ x = 0.0441, y = 0.7133, side = -1 },
	{ x = 0.9559, y = 0.7133, side = 1 },
	{ x = 0.1077, y = 0.2805, side = -1 },
	{ x = 0.8923, y = 0.2805, side = 1 },
} :: { Rivet }
-- Where each waits for its turn, off its hole, in shares of the bench's width.
BenchPlan.RIVET_WAIT = { { -0.085, -0.150 }, { 0.085, -0.150 }, { -0.105, -0.088 }, { 0.105, -0.088 }, { -0.140, -0.050 }, { 0.140, -0.050 } }
BenchPlan.RIVET = 0.0408 -- a rivet's width on the canvas
BenchPlan.LEAVES = { cols = 4, cell = 256, leaf = 6, count = 8 } -- awn_leaves: six leaves, a twig, an acorn

-- ------------------------------------------------------------------------------------ timings

-- The hands-on part, in seconds. PROPOSALS until Lawson has played them.
BenchPlan.T = {
	enter = 0.70, -- the camera goes in and the pieces drop into place
	look = 0.25, -- a beat to see the mess before the first instruction
	hint = 1.7, -- idle this long: the brush shows a stroke by itself
	hintEvery = 2.8,
	hintFor = 1.0,
	board = 0.32, -- a board that is mostly swept finishes itself in this long
	cheer = 0.34, -- the last board's gleam before the pieces lift
	home = 0.42, -- after Continue: the bench goes to its place in the room
	stand = 0.95, -- and is seen standing there before the shop comes back
	hand = 0.22, -- once it has settled, the picture fades off the room's own bench
	handFor = 0.25,
}

-- The pieces come together, in seconds from the lift. `at` is the moment a piece strikes.
BenchPlan.BUILD = {
	lift = 0.36, -- everything rises off the floor and hangs in the air, pulled apart
	fly = 0.17, -- a piece's own flight, ending in the strike
	parts = { frameL = 0.54, frameR = 0.68, seatB = 0.84, seatF = 0.97, back = 1.13 } :: { [string]: number },
	-- The rivets go in quicker and quicker: a drum roll that lands on the celebration.
	rivets = { 1.35, 1.46, 1.555, 1.635, 1.70, 1.755 },
	crouch = 1.87, -- the whole bench gathers itself...
	drop = 2.03, -- ...and drops: the celebration's clock starts here
}
-- The celebration, from the moment the finished bench meets the floor (Lawson's beats).
BenchPlan.REVEAL = {
	creak = 0.10, -- 0.00-0.35: it settles, first one end and then the other; the last leaves scatter
	shine = 0.35, -- 0.35-0.70: warm light sweeps across the clean wood
	shineFor = 0.40,
	room = 0.44, -- the room behind goes soft and warm
	roomFor = 0.46,
	card = 0.70, -- 0.70-1.00: the card springs in behind it
	arrive = 0.85, -- the frame it first reaches its size: thump, confetti and bubbles, all at once
	emblem = 0.93,
	title = 1.00, -- 1.00-1.40: letter by letter
	letterGap = 0.029,
	crouch = 1.42, -- 1.40-1.80: a lively bounce: it gathers itself...
	hop = 1.51, -- ...leaves the floor...
	land = 1.75, -- ...and is set down again
	reward = 1.92, -- 1.80-2.40: the benefit: the clock hops in and counts the seconds
	count = 2.02,
	payoff = 2.36, -- the last second lands
	travel = 2.46, -- 2.40-3.00: a light goes from the number to Continue
	settle = 2.76,
	total = 3.05,
}

-- ------------------------------------------------------------------------------------ the scene

export type SceneLayout = {
	compact: boolean,
	x: number, -- the workbench's middle
	w: number, -- its width: the unit of every length below
	top: number, -- its top edge
	floor: number, -- the line leaves land on and the finished bench stands on
	benchW: number, -- the finished bench's canvas
	titlePx: number,
	titleY: number,
	hintY: number,
	pipPx: number,
	pipY: number,
	brushPx: number,
}
-- The loose pieces, in shares of the workbench's width: the three boards lie in rows, a frame
-- leans out from behind them at each end, the rivets lie in front. `z` is the painter's order.
export type Loose = { name: string, x: number, y: number, tilt: number, size: number, z: number }
BenchPlan.HEIGHT = 0.375 -- the workbench's height against its width
BenchPlan.LOOSE = {
	{ name = "frameL", x = -0.425, y = 0.196, tilt = -17, size = 0.90, z = 1 },
	{ name = "frameR", x = 0.428, y = 0.190, tilt = 15, size = 0.90, z = 1 },
	{ name = "back", x = -0.012, y = 0.083, tilt = -2.2, size = 0.94, z = 2 },
	{ name = "seatB", x = 0.022, y = 0.213, tilt = 1.7, size = 1.0, z = 3 },
	{ name = "seatF", x = -0.016, y = 0.312, tilt = -1.2, size = 1.0, z = 4 },
} :: { Loose }
BenchPlan.LOOSE_RIVETS = { { -0.462, 0.392 }, { -0.424, 0.402 }, { -0.386, 0.388 }, { 0.395, 0.398 }, { 0.432, 0.388 }, { 0.468, 0.402 } }

function BenchPlan.sceneLayout(viewX: number, viewY: number, inset: number): SceneLayout
	local compact = viewY + inset < 520
	local titlePx = math.round(math.clamp(math.min(viewX * 0.062, viewY * 0.085), 22, 88))
	local titleY = math.max(titlePx * 0.72 + 4 - math.max(0, inset - 12), viewY * (if compact then 0.055 else 0.095))
	local hintY = titleY + titlePx * 0.68
	local pipPx = math.round(math.clamp(viewY * 0.036, 14, 30))
	local pipY = hintY + (if compact then 22 else 30) + pipPx * 0.8
	local top = pipY + pipPx * (if compact then 0.9 else 1.3)
	-- The buttons keep the bottom.
	local bottom = viewY - (if compact then 62 else 86)
	local w = math.min(viewX * 0.86, (bottom - top) / (BenchPlan.HEIGHT + 0.045))
	local floor = top + w * (BenchPlan.HEIGHT + 0.035)
	local P = BenchPlan.PICTURE
	-- As large as it can stand between the screen's top edge and that floor.
	local benchW = math.min(viewX * 0.74, (floor - viewY * 0.06 + inset * 0.5) / ((P.foot - P.top) * P.aspect), w * 0.86)
	return {
		compact = compact,
		x = viewX / 2,
		w = w,
		top = top,
		floor = floor,
		benchW = benchW,
		titlePx = titlePx,
		titleY = titleY,
		hintY = hintY,
		pipPx = pipPx,
		pipY = pipY,
		brushPx = w * 0.205,
	}
end

-- ------------------------------------------------------------------------------------ the sweep

-- The brush pushes; it never flings. What is in front of it travels with it, heaps up, and tumbles
-- off the board's end onto the floor, where it stays until the finished bench drops beside it.
BenchPlan.SWEEP = {
	boards = { "back", "seatB", "seatF" },
	cells = 18, -- a board's dirt, along its length
	reach = 0.062, -- the bristles' half-length along the wood
	deep = 0.040, -- and how far above and below the hand they clean
	wide = 0.064, -- what lies a little further is still carried along
	clean = 1.7, -- a pass cleans this many times over in its middle, so one good stroke is enough
	enough = 0.70, -- share of a board swept before it finishes itself
	leavesLeft = 0.34, -- and at most this share of its leaves still on it
	drag = 11, -- how soon a pushed leaf stops by itself (1/s)
	hang = 0.12, -- and how far over a long edge one can hang before it falls, of its size
	pack = 0.60, -- how closely leaves pack in the heap, against their size
	gravity = 2.6, -- widths a second, a second
	assist = 1.15, -- boards a second while the button is held
	brushLean = 0.030, -- degrees for each px a second
	brushMost = 20,
}

export type Leaf = {
	board: number,
	x: number, -- from the workbench's middle, in its widths
	y: number, -- from its top
	r: number, -- half its size
	kind: number,
	turn: number,
	vx: number,
	vy: number,
	spin: number,
	lift: number, -- how far it rides up on the heap
	state: string, -- "on" a board, "fall", "floor", "gone"
	awake: boolean,
	phase: number,
	rest: number, -- the floor height it stops at
	bounced: number,
}
export type Board = { index: number, x: number, y: number, half: number, deep: number, tilt: number, dust: { number }, leaves: number, done: boolean }
-- floor: how far under the workbench's top the leaves land. heapAt: how far to each side they pile up.
export type Field = { boards: { Board }, leaves: { Leaf }, count: number, heap: { number }, floor: number, heapAt: number }

local function partOf(name: string): Part
	for _, p in BenchPlan.PARTS do
		if p.name == name then
			return p
		end
	end
	error("no part " .. name)
end
BenchPlan.partOf = partOf
function BenchPlan.looseOf(name: string): Loose
	for _, l in BenchPlan.LOOSE do
		if l.name == name then
			return l
		end
	end
	error("no loose part " .. name)
end

-- The same throws everywhere, in the game and in the offline checks: numbers in 0..1 from a seed.
local function dice(seed: number): (number, number) -> number
	local n = seed
	return function(low: number, high: number): number
		n = (n * 16807) % 2147483647
		return low + (high - low) * n / 2147483647
	end
end

-- The dirty workbench: its three boards and the leaves on them.
function BenchPlan.field(compact: boolean): Field
	local S = BenchPlan.SWEEP
	local roll = dice(90210)
	local boards: { Board } = {}
	local leaves: { Leaf } = {}
	for i, name in S.boards do
		local loose, part = BenchPlan.looseOf(name), partOf(name)
		local half = part.w * loose.size / 2
		local deep = part.h * BenchPlan.PICTURE.aspect * loose.size / 2
		local dust = table.create(S.cells, 1)
		local n = if i == 1 then (if compact then 17 else 23) else (if compact then 11 else 15)
		boards[i] = { index = i, x = loose.x, y = loose.y, half = half, deep = deep, tilt = math.rad(loose.tilt), dust = dust, leaves = n, done = false }
		for k = 1, n do
			local along = ((k - 0.5) / n * 2 - 1) * 0.95 + roll(-0.055, 0.055)
			local over = (if k % 2 == 0 then 0.40 else -0.40) + roll(-0.42, 0.42)
			local kind = if k % 9 == 5 then 7 elseif k % 7 == 3 then 8 else (k * 5 + i * 2) % BenchPlan.LEAVES.leaf + 1
			local r = (if compact then 0.044 else 0.039) * roll(0.78, 1.2) * (if kind == 8 then 0.68 elseif kind == 7 then 0.86 else 1)
			local lx, ly = along * half, over * deep
			local c, s = math.cos(boards[i].tilt), math.sin(boards[i].tilt)
			table.insert(leaves, {
				board = i,
				x = loose.x + lx * c - ly * s,
				y = loose.y + lx * s + ly * c,
				r = r,
				kind = kind,
				turn = roll(0, 360),
				vx = 0,
				vy = 0,
				spin = 0,
				lift = 0,
				state = "on",
				awake = false,
				phase = roll(0, 6.28),
				rest = 0,
				bounced = 0,
			})
		end
	end
	return { boards = boards, leaves = leaves, count = 0, heap = { 0, 0 }, floor = BenchPlan.HEIGHT + 0.035, heapAt = 0.59 }
end

-- A point of the workbench on a board: along it and across it, from its middle.
function BenchPlan.onBoard(b: Board, x: number, y: number): (number, number)
	local dx, dy = x - b.x, y - b.y
	local c, s = math.cos(b.tilt), math.sin(b.tilt)
	return dx * c + dy * s, -dx * s + dy * c
end

-- Off the board: it hops up and falls onto the heap at its side of the floor. The heap is a heap:
-- where on it each leaf lands is the leaf's own, whatever threw it.
local function tip(field: Field, leaf: Leaf, side: number)
	leaf.state = "fall"
	leaf.awake = true
	field.boards[leaf.board].leaves -= 1
	leaf.vy = -0.36 - 0.12 * math.sin(leaf.phase)
	local g = BenchPlan.SWEEP.gravity
	local fall = (-leaf.vy + math.sqrt(leaf.vy * leaf.vy + 2 * g * math.max(0.01, field.floor - leaf.y))) / g
	local to = side * (field.heapAt + 0.085 * math.sin(leaf.phase * 5.3) + 0.02 * math.cos(leaf.phase * 11))
	leaf.vx = (to - leaf.x) / fall
	leaf.spin = (if leaf.vx < 0 then -1 else 1) * (240 + 160 * math.cos(leaf.phase))
end

-- The brush goes from one point of the workbench to the next in `dt` seconds. Returns how much
-- dirt came off, and how many leaves it is pushing.
function BenchPlan.brush(field: Field, x0: number, y0: number, x1: number, y1: number, dt: number): (number, number)
	local S = BenchPlan.SWEEP
	local dx, dy = x1 - x0, y1 - y0
	local far = math.sqrt(dx * dx + dy * dy)
	if far < 1e-5 then
		return 0, 0
	end
	local steps = math.max(1, math.ceil(far / (S.reach * 0.6)))
	local ux, uy = dx / far, dy / far
	local speed = math.min(far / math.max(dt, 1 / 240), 3.2)
	local dirt = 0
	local pushed: { [Leaf]: boolean } = {}
	for k = 1, steps do
		local bx, by = x0 + dx * k / steps, y0 + dy * k / steps
		for _, b in field.boards do
			if not b.done then
				local along, over = BenchPlan.onBoard(b, bx, by)
				if math.abs(over) < b.deep + S.deep and math.abs(along) < b.half + S.reach then
					local cell = 2 * b.half / S.cells
					for i = 1, S.cells do
						local at = -b.half + (i - 0.5) * cell
						local near = 1 - math.abs(at - along) / (S.reach + cell)
						if near > 0 and b.dust[i] > 0 then
							local was = b.dust[i]
							b.dust[i] = math.max(0, was - near * S.clean * (far / steps) / S.reach)
							dirt += was - b.dust[i]
						end
					end
				end
			end
		end
		for _, l in field.leaves do
			local b = field.boards[l.board]
			local _, over = BenchPlan.onBoard(b, bx, by)
			if l.state == "on" and math.abs(over) < b.deep + 0.022 then
				local rx, ry = l.x - bx, l.y - by
				local ahead = rx * ux + ry * uy
				local aside = -rx * uy + ry * ux
				-- What the bristles meet is carried to just in front of them.
				if math.abs(aside) < S.wide + l.r * 0.45 and ahead > -S.reach * 0.5 and ahead < S.reach * 0.62 + l.r * 0.4 then
					local to = S.reach * 0.62 + l.r * 0.4
					l.x += ux * (to - ahead)
					l.y += uy * (to - ahead)
					l.vx, l.vy = ux * speed, uy * speed
					l.awake = true
					l.spin = (if ux < 0 then -1 else 1) * math.min(420, speed * 330) * (0.6 + 0.4 * math.sin(l.phase))
					pushed[l] = true
				end
			end
		end
	end
	local n = 0
	for _ in pushed do
		n += 1
	end
	return dirt, n
end

-- A leaf thrown off the floor when the bench lands beside it, `t` seconds on: where it is from
-- where it lay, how far it has turned, and nil once it is away. Each has its own way up.
BenchPlan.SCATTER = { life = 0.80, fade = 0.56, drag = 2.5, fall = 1.35 }
function BenchPlan.scattered(leaf: Leaf, t: number): (number?, number, number, number)
	local C = BenchPlan.SCATTER
	if t >= C.life then
		return nil, 0, 0, 0
	end
	local a, b = (leaf.phase * 7.13) % 1, (leaf.phase * 3.77) % 1
	local side = if leaf.x < 0 then -1 else 1
	-- Mostly up and away from the bench; a few blow across behind it.
	local way = math.rad(-90 + side * (-38 + 112 * a))
	local speed = 0.85 + 1.35 * b
	local slow = (1 - math.exp(-C.drag * t)) / C.drag
	return math.cos(way) * speed * slow + 0.022 * math.sin(6 * t + leaf.phase), math.sin(way) * speed * slow + C.fall * t * t * 0.5, side * (220 + 380 * b) * slow, math.clamp((t - C.fade) / (C.life - C.fade), 0, 1)
end

-- Every leaf, `dt` seconds on. `landed` hears each one that reaches the floor (which side, how hard).
function BenchPlan.leavesOn(field: Field, dt: number, landed: ((leaf: Leaf) -> ())?)
	local S = BenchPlan.SWEEP
	local awake: { Leaf } = {}
	for _, l in field.leaves do
		if l.state == "on" and l.awake then
			table.insert(awake, l)
		end
	end
	-- The heap: what is pushed together spreads forward and rides up.
	for i = 1, #awake do
		local a = awake[i]
		local crowd = 0
		for j = 1, #awake do
			if i ~= j then
				local b = awake[j]
				local dx, dy = b.x - a.x, b.y - a.y
				local want = (a.r + b.r) * S.pack
				local d2 = dx * dx + dy * dy
				if d2 < want * want then
					crowd += 1
					if j > i then
						local d = math.sqrt(math.max(d2, 1e-8))
						local push = (want - d) * 0.5
						local ux, uy = if d > 1e-4 then dx / d else 1, if d > 1e-4 then dy / d else 0
						-- Mostly along the way they are going, so the heap grows ahead of the brush.
						a.x -= ux * push * 0.5
						b.x += ux * push * 0.5
						a.y -= uy * push * 0.22
						b.y += uy * push * 0.22
					end
				end
			end
		end
		a.lift += (math.min(crowd, 6) * a.r * 0.34 - a.lift) * math.min(1, dt * 14)
	end
	for _, l in field.leaves do
		if l.state == "on" and l.awake then
			l.x += l.vx * dt
			l.y += l.vy * dt
			l.turn += l.spin * dt
			local slow = math.exp(-S.drag * dt)
			l.vx *= slow
			l.vy *= slow
			l.spin *= slow
			local b = field.boards[l.board]
			local along, over = BenchPlan.onBoard(b, l.x, l.y)
			if math.abs(along) > b.half - l.r * 0.1 then
				tip(field, l, if along < 0 then -1 else 1)
			elseif math.abs(over) > b.deep + l.r * S.hang then
				-- The heap has squeezed it out over the board's long edge.
				tip(field, l, if l.x < 0 then -1 else 1)
			elseif math.abs(l.vx) + math.abs(l.vy) < 0.004 and l.lift < 0.002 then
				l.awake = false
			end
		elseif l.state == "on" then
			l.lift *= math.exp(-10 * dt)
		elseif l.state == "fall" then
			l.vy += S.gravity * dt
			l.lift *= math.exp(-6 * dt)
			l.x += l.vx * dt
			l.y += l.vy * dt
			l.turn += l.spin * dt
			-- Each side's heap grows as they land on it, highest in its middle.
			local side = if l.x < 0 then 1 else 2
			local from = math.abs(math.abs(l.x) - field.heapAt)
			local rest = field.floor - l.r * 0.35 - math.max(0, 0.075 - from * 0.75) * math.min(1, field.heap[side] / 14)
			if l.vy > 0 and l.y >= rest then
				l.y = rest
				if l.bounced < 1 and l.vy > 0.5 then
					l.bounced += 1
					l.vy *= -0.24
					l.vx *= 0.15
					l.spin *= 0.4
				else
					l.state = "floor"
					l.rest = rest
					l.awake = false
					field.heap[side] += 1
				end
				if landed and l.bounced == 1 then
					landed(l)
				end
			end
		end
	end
end

function BenchPlan.swept(b: Board): number
	local left = 0
	for _, d in b.dust do
		left += d
	end
	return 1 - left / #b.dust
end
-- The boards that have had enough and are not finished yet: they finish themselves.
function BenchPlan.ready(field: Field): { Board }
	local S = BenchPlan.SWEEP
	local total: { number } = { 0, 0, 0 }
	for _, l in field.leaves do
		total[l.board] += 1
	end
	local out: { Board } = {}
	for _, b in field.boards do
		if not b.done and BenchPlan.swept(b) >= S.enough and b.leaves <= math.ceil(total[b.index] * S.leavesLeft) then
			table.insert(out, b)
		end
	end
	return out
end
-- What is left on it is shaken off its nearer end.
function BenchPlan.finish(field: Field, b: Board)
	b.done = true
	field.count += 1
	for _, l in field.leaves do
		if l.state == "on" and l.board == b.index then
			local along = BenchPlan.onBoard(b, l.x, l.y)
			local side = if along < 0 then -1 else 1
			tip(field, l, side)
		end
	end
end
function BenchPlan.tidy(field: Field, dt: number)
	for _, b in field.boards do
		if b.done then
			for i in b.dust do
				b.dust[i] = math.max(0, b.dust[i] - dt / BenchPlan.T.board)
			end
		end
	end
end

-- While the button is held (or the hint shows a stroke): along one board, back along the next.
-- `n` counts boards from the first; returns the point and the board.
function BenchPlan.assistAt(field: Field, n: number): (number, number, number)
	local i = math.clamp(math.floor(n) + 1, 1, #field.boards)
	local b = field.boards[i]
	local q = MotionPlan.easeInOut(clamp01(n - (i - 1)))
	local way = if i % 2 == 1 then -1 else 1 -- from the end the brush rests at
	local along = way * (-1 + 2 * q) * (b.half + BenchPlan.SWEEP.reach * 1.1)
	return b.x + along * math.cos(b.tilt), b.y + along * math.sin(b.tilt), i
end

-- ------------------------------------------------------------------------------------ the build

-- Where a piece hangs before its turn, off its place on the bench, in shares of the bench's width.
BenchPlan.APART = {
	frameL = { x = -0.17, y = -0.03, tilt = -13 },
	frameR = { x = 0.17, y = -0.03, tilt = 13 },
	seatB = { x = 0, y = -0.075, tilt = 4 },
	seatF = { x = 0, y = 0.085, tilt = -4 },
	back = { x = 0, y = -0.135, tilt = -5 },
} :: { [string]: { x: number, y: number, tilt: number } }
-- The way it is going when it strikes (what the bench feels).
BenchPlan.STRIKE = {
	frameL = { x = 1, y = 0.3 },
	frameR = { x = -1, y = 0.3 },
	seatB = { x = 0, y = 1 },
	seatF = { x = 0, y = -0.8 },
	back = { x = 0, y = 1.25 },
} :: { [string]: { x: number, y: number } }

-- How far a piece is from its place t seconds into the build: 1 hanging apart, 0 home. It draws
-- back a little, then goes in ever faster and stops dead, which is what makes a click a click.
function BenchPlan.flight(t: number, at: number, fly: number): number
	local q = (t - (at - fly)) / fly
	if q <= 0 then
		return 1
	elseif q >= 1 then
		return 0
	end
	return 1 + 0.16 * math.sin(math.pi * math.min(1, q / 0.45)) * (1 - q) - q * q * q
end
-- After a strike: the piece's own shiver (a share of its size), over in a quarter second.
function BenchPlan.shiver(s: number): number
	if s < 0 or s > 0.4 then
		return 0
	end
	return math.exp(-13 * s) * math.cos(2 * math.pi * 7 * s)
end
-- What the whole bench feels of every strike so far: moved (x, y in shares of its width), squashed.
function BenchPlan.jolt(t: number): (number, number, number)
	local x, y, squash = 0, 0, 0
	for name, at in BenchPlan.BUILD.parts do
		local s = t - at
		if s >= 0 and s < 0.6 then
			local way = BenchPlan.STRIKE[name]
			local ring = math.exp(-11 * s) * math.sin(2 * math.pi * 4.6 * s)
			x += way.x * 0.017 * ring
			y += way.y * 0.015 * ring
			squash += math.max(0, way.y) * 0.042 * ring
		end
	end
	for i, at in BenchPlan.BUILD.rivets do
		local s = t - at
		if s >= 0 and s < 0.4 then
			local ring = math.exp(-15 * s) * math.sin(2 * math.pi * 7 * s)
			local side = BenchPlan.RIVETS[i].side
			x -= side * (if i <= 4 then 0.0085 else 0.002) * ring
			squash += (if i > 4 then 0.018 else 0.006) * ring
		end
	end
	return x, y, squash
end
-- A rivet's flight: from out to its side, in on a curve. Returns how far it still is and its size.
function BenchPlan.rivetAt(t: number, i: number): (number, number)
	local at = BenchPlan.BUILD.rivets[i]
	local q = clamp01((t - (at - 0.20)) / 0.20)
	return 1 - q * q, 1 + 1.1 * (1 - q * q * q)
end

-- ------------------------------------------------------------------------------------ its weight

-- The bench standing: dy (shares of its width, up is minus), squash (its height against 1; its
-- width gives the other way) and tilt in degrees, about its feet.
export type Pose = { y: number, squash: number, tilt: number }
-- The drop that ends the build and starts the celebration: gathers, hangs, falls on `drop`.
function BenchPlan.gather(t: number): Pose
	local B = BenchPlan.BUILD
	local q = clamp01((t - B.crouch) / (B.drop - B.crouch))
	if q <= 0 then
		return { y = 0, squash = 0, tilt = 0 }
	end
	-- Up off the floor and down again.
	local up = math.sin(math.pi * q ^ 0.75)
	return { y = -0.045 * up, squash = 0.02 * up, tilt = -1.6 * up }
end
-- The celebration's own pose: it settles on one leg and then the other (the creak), later hops.
function BenchPlan.pose(t: number): Pose
	local R = BenchPlan.REVEAL
	local y, squash, tilt = 0, 0, 0
	if t >= 0 and t < 1.2 then
		squash -= 0.075 * math.exp(-9 * t) * math.cos(2 * math.pi * 3.6 * t)
		tilt += 1.5 * math.exp(-5.2 * t) * math.sin(2 * math.pi * 3.1 * t)
	end
	-- The lively one: down, up, over, and home.
	local c = (t - R.crouch) / (R.hop - R.crouch)
	if c > 0 and c < 1 then
		squash -= 0.085 * math.sin(math.pi * 0.5 * c)
	end
	local a = (t - R.hop) / (R.land - R.hop)
	if a >= 0 and a < 1 then
		y -= 0.085 * 4 * a * (1 - a)
		squash += 0.065 * math.cos(math.pi * 0.5 * a) - 0.085 * math.max(0, 1 - a * 6)
		tilt += -3.2 * math.sin(math.pi * a)
	end
	local s = t - R.land
	if s >= 0 and s < 1.6 then
		squash -= 0.095 * math.exp(-7.5 * s) * math.cos(2 * math.pi * 3.5 * s)
		tilt += 1.1 * math.exp(-6 * s) * math.sin(2 * math.pi * 3.2 * s)
		-- And a small second bounce.
		local b = (s - 0.10) / 0.16
		if b > 0 and b < 1 then
			y -= 0.017 * 4 * b * (1 - b)
		end
	end
	return { y = y, squash = squash, tilt = tilt }
end

-- ------------------------------------------------------------------------------------- the card

-- The counter's and the awning's card, by the same measures. A bench is much taller than either,
-- so it stands astride the card: its legs outside both edges, the benefit and Continue under its
-- seat. That keeps it the largest thing on the screen with nothing in front of it.
export type CardLayout = { unit: number, compact: boolean, x: number, cardW: number, cardH: number, cardY: number, heroW: number, heroX: number, heroY: number, emblemPx: number, emblemY: number, titlePx: number, titleY: number, rewardH: number, rewardY: number, iconPx: number, numberPx: number, labelPx: number, buttonW: number, buttonH: number, buttonY: number }
function BenchPlan.cardLayout(viewX: number, viewY: number, inset: number): CardLayout
	local P = BenchPlan.PICTURE
	local tall = viewY + inset
	local compact = tall < 520
	local cardH = math.round(tall * (if compact then 0.86 else 0.862))
	local unit = cardH / 850
	local emblemPx = math.round(if compact then cardH * 0.212 else 172 * unit)
	local over = emblemPx * 0.69
	local cardTop = (tall - cardH - over) / 2 + over - inset
	local titlePx = math.round(if compact then cardH * 0.103 else 90 * unit)
	local iconPx = math.round(if compact then cardH * 0.150 else 116 * unit)
	local buttonH = math.max(48, math.round((if compact then 0 else 84) * unit))
	local inside = emblemPx - over
	local gap = if compact then cardH * 0.021 else 18 * unit
	-- What is left between the title and the benefit is the bench's, from its top to its seat.
	local titleY = inside + gap * 0.2 + titlePx / 2
	local heroTop = titleY + titlePx / 2 + gap * 0.85
	local buttonY = cardH - gap * 1.15 - buttonH / 2
	local rewardY = buttonY - buttonH / 2 - gap * 0.75 - iconPx / 2
	local seat = rewardY - iconPx / 2 - gap * 0.85
	local heroW = math.min((seat - heroTop) / ((P.seat - P.top) * P.aspect), viewX * 0.78)
	-- On a tablet its width is the limit: what height is left over goes round it.
	local spare = math.max(0, seat - heroTop - heroW * (P.seat - P.top) * P.aspect)
	titleY += spare * 0.35
	seat -= spare * 0.3
	rewardY -= spare * 0.12
	local cardW = math.round(math.min(heroW * 0.80, if compact then viewX * 0.62 else 830 * unit))
	return {
		unit = unit,
		compact = compact,
		x = viewX / 2,
		cardW = cardW,
		cardH = cardH,
		cardY = cardTop + cardH / 2,
		heroW = heroW,
		heroX = viewX / 2,
		-- The middle of the bench's picture, its seat just over the benefit.
		heroY = cardTop + seat + (0.5 - P.seat) * P.aspect * heroW,
		emblemPx = emblemPx,
		emblemY = emblemPx / 2 - over,
		titlePx = titlePx,
		titleY = titleY,
		rewardH = iconPx,
		rewardY = rewardY,
		iconPx = iconPx,
		numberPx = math.round(if compact then cardH * 0.114 else 92 * unit),
		labelPx = math.max(16, math.round(if compact then cardH * 0.055 else 38 * unit)),
		buttonW = math.round(if compact then cardW * 0.46 else 400 * unit),
		buttonH = buttonH,
		buttonY = buttonY,
	}
end
-- Where its feet stand on the screen, for a picture `w` wide with its middle at `y`.
function BenchPlan.footOf(y: number, w: number): number
	return y + (BenchPlan.PICTURE.foot - 0.5) * BenchPlan.PICTURE.aspect * w
end
function BenchPlan.middleOf(foot: number, w: number): number
	return foot - (BenchPlan.PICTURE.foot - 0.5) * BenchPlan.PICTURE.aspect * w
end

-- ----------------------------------------------------------------------------------- in the room

-- Where the restored bench stands on the room's painting (bg_order), as shares of it: under the
-- chalkboard, before the plant. Every size is of its picture's canvas (bnc_hero).
BenchPlan.ROOM = {
	x = 0.619,
	foot = 0.576, -- its back against the wall (whose foot is painted at 0.556), clear of the tip jar
	w = 0.150,
	wCompact = 0.165, -- a phone shows it a little larger
	most = 0.26, -- of the way from the screen's left to the rail
	clear = 0.008, -- kept free beside the rail, of the same
	sunk = 0.10, -- at most this much of its height is behind the counter: its feet
	shade = 0.8, -- how dark its shadow on the painted floor is
}
-- The same for a screen, in its px: `left` and `wide` are the picture's as shown, `floor` its line
-- at ROOM.foot, `line` the counter's far top edge, `rail` the ticket rail's left edge. Returns the
-- middle, the feet and the width.
function BenchPlan.inRoom(left: number, wide: number, floor: number, line: number, rail: number, compact: boolean): (number, number, number)
	local R, P = BenchPlan.ROOM, BenchPlan.PICTURE
	local w = math.min(wide * (if compact then R.wCompact else R.w), rail * R.most)
	local half = w * (P.right - P.left) / 2
	local x = math.min(left + wide * R.x, rail * (1 - R.clear) - half)
	local high = w * P.aspect * (P.foot - P.top)
	return x, math.min(floor, line + high * R.sunk), w
end

-- The view of the bench's place while it is worked on: the camera goes in to this part of the
-- painting (its middle and how wide the screen's view of it is), as shares of it.
-- It ends before the plain partition the rail stands on (ScreenArea.ROOM_SHARE).
BenchPlan.VIEW = { x = 0.582, y = 0.470, w = 0.26 }

-- ------------------------------------------------------------------------------------- the sound

-- Astra's sounds (Sounds.SHEETS.bench), at the levels of her own preview over the film of it: the card
-- with its confetti is the loudest. A name with `files` has that many, numbered: by turns, or, where
-- they are `mixed`, any but the last one played. `gain` may give each turn its own.
export type Cue = { gain: { number }, files: number?, mixed: boolean? }
BenchPlan.CUE = {
	touch = { gain = { 0.145 } },
	brush = { gain = { 0.068, 0.066, 0.075 }, files = 3, mixed = true },
	tumble = { gain = { 0.064, 0.063, 0.086 }, files = 3 }, -- the third is the acorn's
	board = { gain = { 0.164, 0.174, 0.185 }, files = 3 },
	lift = { gain = { 0.102 } },
	clack = { gain = { 0.223, 0.215, 0.224, 0.232, 0.316 }, files = 5 },
	rivet = { gain = { 0.124, 0.120, 0.117, 0.115, 0.127, 0.145 }, files = 6 },
	drop = { gain = { 0.306 } },
	creak = { gain = { 0.062, 0.048 } },
	shine = { gain = { 0.056 } },
	star = { gain = { 0.080, 0.072, 0.072, 0.061 } },
	card = { gain = { 0.324 } },
	party = { gain = { 0.215 } },
	pop = { gain = { 0.154, 0.125 } }, -- the emblem's, then the smiley's and a tapped bubble's
	hop = { gain = { 0.135 } },
	land = { gain = { 0.184 } },
	count = { gain = { 0.051, 0.034, 0.040, 0.046, 0.036, 0.046, 0.056, 0.038, 0.058 } },
	reward = { gain = { 0.214 } },
	travel = { gain = { 0.034 } },
	swish = { gain = { 0.126 } },
	home = { gain = { 0.163 } },
} :: { [string]: Cue }

-- The voice and the level of a cue's nth turn (the first when absent).
function BenchPlan.voice(name: string, turn: number?): (string, number)
	local c = BenchPlan.CUE[name]
	local n = turn or 1
	local voice = "bnc_" .. name
	if c.files then
		n = (n - 1) % c.files + 1
		voice ..= "_" .. n
	end
	return voice, c.gain[math.min(n, #c.gain)]
end

return BenchPlan
