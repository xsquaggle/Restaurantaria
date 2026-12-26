--!strict
-- The counter restoration's plan: its timings, how far a pull or a scrub has to go, and the
-- two small pieces of physics it needs (the board on its screws, and what counts as scrubbed).
-- Pure: no instances and no engine calls, so every number here can be checked offline
-- (tests/restore_plan_check.luau). The presentation is CounterRestore.luau; ownership and the
-- +10% patience are the server's (Progression) and are not touched from here.
--
-- Lawson's direction (24 Dec 2026): "The board should behave like a solid piece of wood with
-- physical resistance, rotation around its fasteners and a satisfying release. Avoid rubbery
-- stretching, excessive scaling, bending or distortion." So the board is only ever MOVED: a
-- pose here is a turn about a point and a shift, never a size.
--
-- Places on the counter's front are "face" coordinates in metres of the model: u to the
-- screen's right, v up, from the middle of the counter's box. The model's own X runs the
-- other way (u = -X); CounterRestore converts.

local RestorePlan = {}

-- PROPOSALS until Lawson has played them.
RestorePlan.T = {
	enter = 0.8, -- the camera settles on the counter
	look = 0.45, -- a beat to see the damage before the first instruction
	hint = 1.65, -- idle this long: a small pointer shows what to do
	tapAuto = 0.22, -- a tap: the second screw follows the first after this
	fall = 0.75, -- the board is gone at the latest this long after it comes free
	screw = 0.55, -- a popped screw's flight
	wipeSoft = 0.14, -- metres: how softly the finishing wipe's edge comes on while it moves
	cabinet = 0.45, -- a cabinet that is mostly scrubbed finishes itself in this long
	sweep = 0.38, -- what is left dissolves, as one wipe from the sponge outward
	done = 0.5, -- the proof's own ending: a beat on the clean cabinet
}

-- The pull, in screen pixels so a thumb on a phone and a mouse feel alike: the full pull is a
-- share of the counter's width on screen, held between a floor and a ceiling.
RestorePlan.PULL = {
	share = 0.085,
	min = 44,
	max = 120,
	first = 0.30, -- the first screw lets go at this share of a full pull
	keep = 0.57, -- let go past this and the board comes off anyway
	again = 0.45, -- a second grab starts here: one screw is already out
	tapPx = 12, -- a press that moved less than this is a tap
	tapTime = 0.4,
}

function RestorePlan.fullPull(counterPx: number): number
	return math.clamp(counterPx * RestorePlan.PULL.share, RestorePlan.PULL.min, RestorePlan.PULL.max)
end

-- The board's own numbers. Metres, radians, seconds.
RestorePlan.BOARD = {
	shift = 0.006, -- how far it gives against both screws
	give = 0.03, -- the pull (metres on the face) at which half of that is reached
	twist = 0.025, -- and how far it twists
	wobble = 0.014, -- the loose rattle when it is grabbed or nudged
	wobbleHz = 9,
	wobbleFade = 0.24,
	follow = 260, -- hinged on one screw and held: how firmly it follows the hand
	followDamp = 24,
	swing = 42, -- hinged and let go: gravity over its length (a quick, toy-like pendulum)
	swingDamp = 3.2,
	minTurn = -0.55,
	maxTurn = 1.9,
	tilt = 0.16, -- hinged and pulled: the free end tips this far out of the wall, toward the player
	hangTip = 0.45, -- and this share of it when it only hangs, so it clears the door's frame
	gravity = 7.5,
	hop = 0.55, -- the release: a small jump up and out before it drops
	out = 0.45,
	spin = 3.6,
	tumble = 2.4,
	floor = -0.95, -- below this (v) it has left the picture
	clack = -0.46, -- passing this it meets the floor: the wooden clack
}

export type Point = { u: number, v: number }
export type Pose = {
	-- Turn `angle` (anticlockwise as the player sees it) about the point (ou, ov) of the board
	-- at rest, then move that point by (tu, tv, tz); tz < 0 is toward the player. tiltX and
	-- tiltY tip it out of the wall. Rigid: no scale anywhere.
	ou: number,
	ov: number,
	tu: number,
	tv: number,
	tz: number,
	angle: number,
	tiltX: number,
	tiltY: number,
}
export type Rig = {
	a: Point, -- the screw that lets go first (the lower one)
	b: Point, -- the screw it hinges on
	c: Point, -- the board's middle
	hang: number, -- the turn at which it hangs straight down from b
	stage: "set" | "loose" | "free" | "gone",
	held: boolean,
	pull: number, -- 0..1 and past it
	base: number, -- where this grab's pull began (a second grab starts part of the way)
	grab: Point,
	hand: Point,
	shiftU: number,
	shiftV: number,
	twist: number,
	wobbleAt: number, -- seconds since the last rattle began (large: none)
	angle: number,
	spin: number,
	tip: number, -- 0..1: how far the free end is tipped toward the player (only once a screw is out)
	auto: number?, -- a tap's countdown to the second screw
	-- free fall
	pu: number,
	pv: number,
	pz: number,
	vu: number,
	vv: number,
	vz: number,
	tiltX: number,
	tiltY: number,
	freeFor: number,
	clacked: boolean,
	handVu: number,
	handVv: number,
}

local function turnTo(from: Point, to: Point): number
	return math.atan2(to.v - from.v, to.u - from.u)
end

local function wrap(a: number): number
	return (a + math.pi) % (2 * math.pi) - math.pi
end

function RestorePlan.rig(a: Point, b: Point, c: Point): Rig
	return {
		a = a,
		b = b,
		c = c,
		hang = wrap(-math.pi / 2 - turnTo(b, c)),
		stage = "set",
		held = false,
		pull = 0,
		base = 0,
		grab = { u = c.u, v = c.v },
		hand = { u = c.u, v = c.v },
		shiftU = 0,
		shiftV = 0,
		twist = 0,
		wobbleAt = math.huge,
		angle = 0,
		spin = 0,
		tip = 0,
		auto = nil,
		pu = 0,
		pv = 0,
		pz = 0,
		vu = 0,
		vv = 0,
		vz = 0,
		tiltX = 0,
		tiltY = 0,
		freeFor = 0,
		clacked = false,
		handVu = 0,
		handVv = 0,
	}
end

-- A rattle without a hand on it: the idle hint that the board is loose.
function RestorePlan.rigNudge(rig: Rig)
	if rig.stage == "set" and not rig.held then
		rig.wobbleAt = 0
	end
end

function RestorePlan.rigPress(rig: Rig, u: number, v: number)
	if rig.stage == "free" or rig.stage == "gone" then
		return
	end
	rig.held = true
	rig.grab = { u = u, v = v }
	rig.hand = { u = u, v = v }
	rig.handVu, rig.handVv = 0, 0
	rig.base = if rig.stage == "loose" then RestorePlan.PULL.again else 0
	rig.pull = rig.base
	rig.wobbleAt = 0
end

local function free(rig: Rig, events: { string })
	local B = RestorePlan.BOARD
	rig.stage = "free"
	rig.held = false
	rig.auto = nil
	table.insert(events, "popB")
	-- From here the board is its middle, flying: where the middle is now.
	local cosA, sinA = math.cos(rig.angle), math.sin(rig.angle)
	local ru, rv = rig.c.u - rig.b.u, rig.c.v - rig.b.v
	rig.pu = rig.b.u + ru * cosA - rv * sinA + rig.shiftU
	rig.pv = rig.b.v + ru * sinA + rv * cosA + rig.shiftV
	-- It goes on from the tip it had on the hinge: no jump in depth or tilt.
	local tipped = B.tilt * rig.tip
	local along = math.atan2(rv, ru) + rig.angle
	rig.pz = -math.sqrt(ru * ru + rv * rv) * math.sin(tipped)
	rig.tiltX, rig.tiltY = -math.sin(along) * tipped, -math.cos(along) * tipped
	-- It leaves the way the hand was going (a little), with a small hop up and out, turning the
	-- way it was already swinging.
	rig.vu = math.clamp(rig.handVu * 0.35, -0.9, 0.9)
	rig.vv = B.hop + math.clamp(rig.handVv * 0.25, -0.3, 0.5)
	rig.vz = -B.out
	local way = if rig.spin < -0.2 then -1 else 1
	rig.spin = math.clamp(rig.spin, -4, 4) + way * B.spin
	rig.freeFor = 0
	rig.clacked = false
end

local function loosen(rig: Rig, events: { string })
	rig.stage = "loose"
	table.insert(events, "popA")
	-- The freed end kicks a little before the hand or gravity takes it.
	rig.spin += 1.6
	rig.shiftU, rig.shiftV, rig.twist = 0, 0, 0
end

-- The hand moved. u, v: where it is on the face; travel: the furthest it has been from the
-- press, as a share of a full pull (RestorePlan.fullPull). Returns what happened.
function RestorePlan.rigMove(rig: Rig, u: number, v: number, travel: number, dt: number): { string }
	local events: { string } = {}
	if not rig.held then
		return events
	end
	if dt > 0 then
		local k = math.min(1, dt * 30)
		rig.handVu += ((u - rig.hand.u) / dt - rig.handVu) * k
		rig.handVv += ((v - rig.hand.v) / dt - rig.handVv) * k
	end
	rig.hand = { u = u, v = v }
	rig.pull = math.max(rig.pull, rig.base + travel * (1 - rig.base))
	if rig.stage == "set" and rig.pull >= RestorePlan.PULL.first then
		loosen(rig, events)
	end
	if rig.stage == "loose" and rig.pull >= 1 then
		free(rig, events)
	end
	return events
end

-- The hand let go. tap: it hardly moved and was quick. Returns what happened.
function RestorePlan.rigRelease(rig: Rig, tap: boolean): { string }
	local events: { string } = {}
	if not rig.held then
		return events
	end
	rig.held = false
	if tap then
		return RestorePlan.rigTap(rig)
	end
	if rig.stage == "loose" and rig.pull > RestorePlan.PULL.keep then
		free(rig, events)
	end
	rig.pull = 0
	return events
end

-- The tap alternative (and the keyboard's): the whole removal plays by itself.
function RestorePlan.rigTap(rig: Rig): { string }
	local events: { string } = {}
	rig.held = false
	if rig.stage == "set" then
		loosen(rig, events)
		rig.auto = RestorePlan.T.tapAuto
	elseif rig.stage == "loose" then
		free(rig, events)
	end
	return events
end

function RestorePlan.rigStep(rig: Rig, dt: number): { string }
	local B = RestorePlan.BOARD
	local events: { string } = {}
	rig.wobbleAt += dt
	if rig.stage == "set" then
		-- Both screws hold: it gives a few millimetres toward the pull and twists a touch.
		local du, dv = rig.hand.u - rig.grab.u, rig.hand.v - rig.grab.v
		local d = math.sqrt(du * du + dv * dv)
		local want = if rig.held then B.shift * d / (d + B.give) else 0
		local wu, wv = 0, 0
		if d > 1e-6 then
			wu, wv = du / d * want, dv / d * want
		end
		-- Twist: the pull's lever about the middle.
		local lever = (rig.grab.u - rig.c.u) * dv - (rig.grab.v - rig.c.v) * du
		local wt = if rig.held then math.clamp(lever * 4, -1, 1) * B.twist * d / (d + B.give) else 0
		local k = math.min(1, dt * 26)
		rig.shiftU += (wu - rig.shiftU) * k
		rig.shiftV += (wv - rig.shiftV) * k
		rig.twist += (wt - rig.twist) * k
		-- Both screws hold it against the door: it cannot come off the wall yet.
		rig.tip = 0
	elseif rig.stage == "loose" then
		if rig.auto then
			rig.auto -= dt
			if rig.auto <= 0 then
				free(rig, events)
				return events
			end
		end
		-- Hinged on the one screw. Small steps keep the spring steady on a long frame.
		local steps = math.max(1, math.ceil(dt / (1 / 120)))
		local h = dt / steps
		for _ = 1, steps do
			local acc: number
			if rig.held then
				local want = wrap(turnTo(rig.b, rig.hand) - turnTo(rig.b, rig.grab))
				want = math.clamp(want, B.minTurn, B.maxTurn)
				acc = B.follow * (want - rig.angle) - B.followDamp * rig.spin
			else
				acc = -B.swing * math.sin(rig.angle - rig.hang) - B.swingDamp * rig.spin
			end
			rig.spin += acc * h
			rig.angle += rig.spin * h
			if rig.angle < B.minTurn then
				rig.angle, rig.spin = B.minTurn, math.max(0, rig.spin) * 0.3
			elseif rig.angle > B.maxTurn then
				rig.angle, rig.spin = B.maxTurn, math.min(0, rig.spin) * 0.3
			end
		end
		local k = math.min(1, dt * 14)
		local wantTip = if rig.held then math.min(1, rig.pull) else B.hangTip
		rig.tip += (wantTip - rig.tip) * k
	elseif rig.stage == "free" then
		rig.freeFor += dt
		rig.vv -= B.gravity * dt
		rig.pu += rig.vu * dt
		rig.pv += rig.vv * dt
		rig.pz += rig.vz * dt
		rig.angle += rig.spin * dt
		rig.tiltX += B.tumble * dt
		rig.tiltY += B.tumble * 0.35 * dt
		if not rig.clacked and rig.pv < B.clack then
			rig.clacked = true
			table.insert(events, "clack")
		end
		if rig.pv < B.floor or rig.freeFor > RestorePlan.T.fall then
			rig.stage = "gone"
			if not rig.clacked then
				rig.clacked = true
				table.insert(events, "clack")
			end
			table.insert(events, "gone")
		end
	end
	return events
end

function RestorePlan.rigPose(rig: Rig): Pose
	local B = RestorePlan.BOARD
	local rattle = 0
	if rig.wobbleAt < B.wobbleFade * 4 then
		rattle = B.wobble * math.sin(rig.wobbleAt * B.wobbleHz * 2 * math.pi) * math.exp(-rig.wobbleAt / B.wobbleFade)
	end
	if rig.stage == "set" then
		return { ou = rig.c.u, ov = rig.c.v, tu = rig.shiftU, tv = rig.shiftV, tz = 0, angle = rig.twist + rattle, tiltX = 0, tiltY = 0 }
	elseif rig.stage == "loose" then
		-- Hinged: the screw's end stays on the door and the free end tips toward the player,
		-- about the line across the board at the screw.
		local turned = rig.angle + rattle * 0.5
		local along = turnTo(rig.b, rig.c) + turned
		local tipped = B.tilt * rig.tip
		return { ou = rig.b.u, ov = rig.b.v, tu = 0, tv = 0, tz = 0, angle = turned, tiltX = -math.sin(along) * tipped, tiltY = -math.cos(along) * tipped }
	end
	return { ou = rig.c.u, ov = rig.c.v, tu = rig.pu - rig.c.u, tv = rig.pv - rig.c.v, tz = rig.pz, angle = rig.angle, tiltX = rig.tiltX, tiltY = rig.tiltY }
end

-- Where a point of the board at rest is now, on the face (the tilt left out: it is small
-- until the board is free). For checks that the board keeps its size.
function RestorePlan.posed(pose: Pose, u: number, v: number): (number, number)
	local c, s = math.cos(pose.angle), math.sin(pose.angle)
	local ru, rv = u - pose.ou, v - pose.ov
	return pose.ou + pose.tu + ru * c - rv * s, pose.ov + pose.tv + ru * s + rv * c
end

-- How far out of the wall a point of the board at rest is now: negative is toward the player,
-- positive would be inside the door. In the model's metres.
function RestorePlan.posedZ(pose: Pose, u: number, v: number): number
	local c, s = math.cos(pose.angle), math.sin(pose.angle)
	local ru, rv = u - pose.ou, v - pose.ov
	local x, y = -(ru * c - rv * s), ru * s + rv * c
	return pose.tz + y * math.sin(pose.tiltX) - x * math.sin(pose.tiltY) * math.cos(pose.tiltX)
end

-- A popped screw's flight from its hole: out toward the player and away, then down.
-- i: 1 the first screw, 2 the second. Returns its offset (u, v, z) and its spin, t seconds on.
function RestorePlan.screwFlight(i: number, t: number): (number, number, number, number)
	local side = if i == 1 then -1 else 1
	return side * 0.55 * t, 1.5 * t - 5.2 * t * t, -0.9 * t, side * 14 * t
end

-- ---------------------------------------------------------------------------------------
-- Scrubbing. "Cleaning progress should primarily depend on newly covered surface area...
-- Repeatedly scrubbing the same tiny area should not falsely complete the entire counter...
-- The player should never be forced to locate the last few dirty pixels." A coarse grid of
-- cells over each cabinet; a cell counts once, when the sponge's middle part passes over it.

RestorePlan.SCRUB = {
	cell = 0.055, -- metres
	outer = 0.21, -- the sponge's reach on the face
	inner = 0.12, -- fully clean inside this
	count = 0.17, -- a cell counts when its middle is this close to the stroke
	need = 0.75, -- of all cells
	needEach = 0.7, -- and of each cabinet's own: the words come only when all three are done (Lawson, 24 Dec 2026)
	assist = 0.62, -- hold-to-scrub: metres a second along its path
	assistWave = 0.14, -- how far its path swings up and down
	assistRows = 2.2, -- waves per metre
	spongeLift = 34, -- touch: the sponge is drawn at most this many pixels above the finger
	underBoard = 0.6, -- how much less weathered the paint under the board is ("the wood protected that area")
	underSoft = 0.02, -- and how softly that strip ends, in metres
	past = 2.3, -- metres from the middle: beyond the counter's ends, so an end cabinet's wipe has no edge on it
	onto = 0.08, -- how far a cabinet's own wipe runs onto the upright beside it
	edge = 0.07, -- and how softly it fades there
}

export type Zone = { name: string, u0: number, v0: number, u1: number, v1: number }
export type Cover = {
	zones: { Zone },
	cols: { number },
	rows: { number },
	seen: { { boolean } },
	have: { number },
	total: { number },
	all: number,
	count: number,
}

function RestorePlan.cover(zones: { Zone }): Cover
	local cell = RestorePlan.SCRUB.cell
	local cover: Cover = { zones = zones, cols = {}, rows = {}, seen = {}, have = {}, total = {}, all = 0, count = 0 }
	for i, z in zones do
		local cols = math.max(1, math.round((z.u1 - z.u0) / cell))
		local rows = math.max(1, math.round((z.v1 - z.v0) / cell))
		cover.cols[i], cover.rows[i] = cols, rows
		cover.seen[i] = table.create(cols * rows, false)
		cover.have[i] = 0
		cover.total[i] = cols * rows
		cover.all += cols * rows
	end
	return cover
end

-- One stroke of the sponge from (u0, v0) to (u1, v1). Returns how many cells are new.
function RestorePlan.scrub(cover: Cover, u0: number, v0: number, u1: number, v1: number): number
	local r = RestorePlan.SCRUB.count
	local du, dv = u1 - u0, v1 - v0
	local len2 = du * du + dv * dv
	local new = 0
	for i, z in cover.zones do
		local cols, rows = cover.cols[i], cover.rows[i]
		local cw, ch = (z.u1 - z.u0) / cols, (z.v1 - z.v0) / rows
		local c0 = math.max(0, math.floor((math.min(u0, u1) - r - z.u0) / cw))
		local c1 = math.min(cols - 1, math.floor((math.max(u0, u1) + r - z.u0) / cw))
		local r0 = math.max(0, math.floor((math.min(v0, v1) - r - z.v0) / ch))
		local r1 = math.min(rows - 1, math.floor((math.max(v0, v1) + r - z.v0) / ch))
		local seen = cover.seen[i]
		for row = r0, r1 do
			for col = c0, c1 do
				local k = row * cols + col + 1
				if not seen[k] then
					local pu, pv = z.u0 + (col + 0.5) * cw, z.v0 + (row + 0.5) * ch
					local t = if len2 > 0 then math.clamp(((pu - u0) * du + (pv - v0) * dv) / len2, 0, 1) else 0
					local ex, ey = pu - (u0 + du * t), pv - (v0 + dv * t)
					if ex * ex + ey * ey <= r * r then
						seen[k] = true
						cover.have[i] += 1
						cover.count += 1
						new += 1
					end
				end
			end
		end
	end
	return new
end

function RestorePlan.share(cover: Cover, zone: number?): number
	if zone then
		return cover.have[zone] / cover.total[zone]
	end
	return cover.count / cover.all
end
-- Counts a whole cabinet as scrubbed: a cabinet that is mostly done finishes itself.
function RestorePlan.fill(cover: Cover, zone: number): number
	local seen = cover.seen[zone]
	local new = 0
	for k = 1, cover.total[zone] do
		if not seen[k] then
			seen[k] = true
			new += 1
		end
	end
	cover.have[zone] += new
	cover.count += new
	return new
end

-- How far a cabinet's own finishing wipe runs along the face: past the counter's end at an end
-- cabinet, and a little onto the upright between two cabinets, where it fades (SCRUB.edge).
function RestorePlan.reach(z: Zone): (number, number)
	local S = RestorePlan.SCRUB
	return if z.u0 < -1.6 then -S.past else z.u0 - S.onto, if z.u1 > 1.6 then S.past else z.u1 + S.onto
end

-- Enough: three quarters of everything, and no cabinet left mostly dirty.
function RestorePlan.ready(cover: Cover): boolean
	if cover.count < RestorePlan.SCRUB.need * cover.all then
		return false
	end
	for i in cover.zones do
		if cover.have[i] < RestorePlan.SCRUB.needEach * cover.total[i] then
			return false
		end
	end
	return true
end

-- The cabinet with the most left to do, for the idle hint and for hold-to-scrub.
function RestorePlan.dirtiest(cover: Cover): number
	local best, least = 1, math.huge
	for i in cover.zones do
		local s = cover.have[i] / cover.total[i]
		if s < least then
			best, least = i, s
		end
	end
	return best
end

-- Hold-to-scrub: where the sponge is after it has travelled `d` metres along one cabinet,
-- going back and forth in rows. Returns u, v and whether that cabinet's path is finished.
function RestorePlan.assistPath(z: Zone, d: number): (number, number, boolean)
	local S = RestorePlan.SCRUB
	local w = z.u1 - z.u0
	local inset = math.min(S.inner, w / 4)
	local span = math.max(0.01, w - inset * 2)
	local leg = d / span
	local pass = math.floor(leg)
	local along = leg - pass
	if pass % 2 == 1 then
		along = 1 - along
	end
	local mid = (z.v0 + z.v1) / 2
	local half = math.max(0, (z.v1 - z.v0) / 2 - S.inner * 0.6)
	local u = z.u0 + inset + span * along
	local v = mid + math.min(half, S.assistWave) * math.sin(d * S.assistRows * 2 * math.pi)
	return u, v, pass >= 2
end

-- The strip the board covered: a slanted bar centred between its two screws, halfLength
-- along them and halfWidth across. 1 inside it, fading to 0 at its edge (SCRUB.underSoft), so
-- nothing of it shows past the board while the board is still on. For the cleaner paint under it.
function RestorePlan.underBoard(a: Point, b: Point, halfLength: number, halfWidth: number, u: number, v: number): number
	local du, dv = b.u - a.u, b.v - a.v
	local len = math.sqrt(du * du + dv * dv)
	if len < 1e-6 then
		return 0
	end
	du, dv = du / len, dv / len
	local pu, pv = u - (a.u + b.u) / 2, v - (a.v + b.v) / 2
	local along, across = math.abs(pu * du + pv * dv), math.abs(pv * du - pu * dv)
	return math.clamp(math.min(halfLength - along, halfWidth - across) / RestorePlan.SCRUB.underSoft, 0, 1)
end

-- ---------------------------------------------------------------------------------------
-- The camera: the game's own Order camera, tipped down onto the counter's front and closed in
-- until the counter is `fill` of the screen's width. Returns the vertical field of view in
-- degrees for an eye `back` studs in front of a counter `width` studs wide.
-- aimDown: the aim, as a share of the counter's height below its top. A little above the top
-- (negative) puts the counter in the lower half of the screen, with the words above it and a
-- strip under it for the buttons.
-- Play, 24 Dec 2026 (Lawson: "bubbly, playful and rewarding"). None of it is ever required.

-- Big slow bubbles float up from fresh scrubbing; brushing or tapping one pops it.
RestorePlan.POP = {
	every = 0.42, -- seconds of fresh scrubbing between bubbles
	most = 6, -- afloat at once; half of that on a small screen
	life = 3.2, -- seconds a bubble floats if nobody pops it
	rise = 46, -- px a second, at the size of a 1080-high screen
	sway = 14, -- px to each side
	reach = 10, -- px beyond a bubble's edge that still pops it
	quiet = 1.5, -- seconds without a pop before the notes start low again
	notes = { 1, 9 / 8, 5 / 4, 3 / 2, 5 / 3, 2 }, -- a five-note scale and its octave: any run of them sounds right
}

-- The pitch of the n-th pop in a run: it climbs the scale and stays at the top.
function RestorePlan.popPitch(n: number): number
	local notes = RestorePlan.POP.notes
	return notes[math.clamp(n, 1, #notes)]
end

-- Whether a pointer that moved from (x0, y0) to (x1, y1) touched a bubble of radius r at (bx, by).
function RestorePlan.pops(x0: number, y0: number, x1: number, y1: number, bx: number, by: number, r: number): boolean
	local dx, dy = x1 - x0, y1 - y0
	local len2 = dx * dx + dy * dy
	local t = if len2 > 0 then math.clamp(((bx - x0) * dx + (by - y0) * dy) / len2, 0, 1) else 0
	local ex, ey = bx - (x0 + dx * t), by - (y0 + dy * t)
	local reach = r + RestorePlan.POP.reach
	return ex * ex + ey * ey <= reach * reach
end

-- The sponge is soft where the board is rigid: a spring that a press or a let-go knocks, and a
-- stretch along a fast rub.
RestorePlan.SPONGE = {
	stiff = 380,
	damp = 15,
	press = -3.4, -- the knock a press gives: it squashes
	lift = 2.6, -- and a let-go: it springs up
	wobble = 0.9, -- share of its size at one unit of the spring
	stretch = 0.16, -- share it lengthens at full speed
	thin = 0.1, -- and thins
	fast = 3.2, -- metres a second on the face that count as full speed
}

function RestorePlan.jelly(x: number, v: number, dt: number): (number, number)
	local S = RestorePlan.SPONGE
	local steps = math.max(1, math.ceil(dt / (1 / 120)))
	local h = dt / steps
	for _ = 1, steps do
		v += (-S.stiff * x - S.damp * v) * h
		x += v * h
	end
	return x, v
end

-- The camera leans in a touch when a cabinet comes clean, and a little more at the finish.
RestorePlan.LEAN = { cabinet = 0.018, finish = 0.04, time = 0.55 }

-- The share by which the view narrows, t seconds after the nudge: quickly in, slowly back.
function RestorePlan.lean(t: number, amount: number): number
	local q = t / RestorePlan.LEAN.time
	if q <= 0 or q >= 1 then
		return 0
	end
	return amount * math.sin(math.pi * q ^ 0.6)
end

-- A pip over the counter for each cabinet, lit as it comes clean: share of the screen's height,
-- its limits in px, the gap as a share of a pip, and the stagger of their hop at the finish.
RestorePlan.PIPS = { size = 0.05, min = 22, max = 44, gap = 0.5, stagger = 0.08 }
function RestorePlan.pip(height: number): number
	local P = RestorePlan.PIPS
	return math.round(math.clamp(height * P.size, P.min, P.max))
end

-- Light ticks in the hand on a phone or a gamepad: milliseconds and strength.
RestorePlan.BUZZ = {
	tick = { { 0, 0.35 }, { 45, 0 } },
	done = { { 0, 0.55 }, { 70, 0.2 }, { 150, 0 } },
} :: { [string]: { { number } } }
-- The celebration (Lawson, 26 Dec 2026), in seconds from the last scrub. Shift Complete's pace is
-- its yardstick: see RestoreReveal. Continue answers from `card` on, and a tap goes to the rest.
RestorePlan.REVEAL = {
	shine = 0.40, -- the light starts across the counter; what it passes is finished
	shineFor = 0.42,
	room = 0.44, -- the room behind goes soft and warm
	roomFor = 0.42,
	burst = 0.76, -- gold light from behind it
	card = 0.87, -- the panel springs in behind; the counter lifts to its place
	emblem = 1.00,
	confetti = 1.06,
	title = 1.08, -- letter by letter
	letterGap = 0.036,
	hop = 1.40, -- the counter leaves the panel...
	land = 1.62, -- ...and is set down: the big moment
	polish = 1.70, -- light travels over the wood; the handles and the shelf catch it in turn
	polishFor = 0.60,
	glintGap = 0.13,
	reward = 2.08, -- the benefit pops up and counts
	payoff = 2.52, -- the last step of the count
	settle = 2.66, -- the light goes to Continue
	total = 3.00, -- at rest
	home = 0.34, -- after Continue: the counter goes back to its place in the room
}
-- The hero picture (rst_hero_counter): where things are on it, as shares of its width and height,
-- and the camera it was rendered with, so the model can stand in for it exactly.
RestorePlan.HERO = {
	aspect = 0.30, -- height over width
	left = 0.024, -- the ends of the top's front edge
	right = 0.976,
	top = 0.2461,
	base = 0.8765,
	crown = 0.1344, -- the back of the top: the highest thing on it
	cornerL = { 0.05, 0.2 },
	cornerR = { 0.95, 0.2 },
	wood = { 0.5, 0.3 },
	handleL = { 0.3221, 0.6223 },
	shelf = { 0.4976, 0.6164 },
	handleR = { 0.673, 0.6223 },
	baseL = { 0.09, 0.86 },
	baseR = { 0.91, 0.86 },
	glowWide = 1.199, -- rst_hero_glow's canvas over the counter's
	glowTall = 1.667,
	shade = 0.5, -- how strong its soft shadow on the panel is, and how far under it that hangs
	shadeDrop = 0.07,
	contact = 0.6,
	metres = 3.92,
	fov = 24,
	tilt = 11,
	lift = -0.006,
	back = 10.2327,
}

-- Where everything on the celebration goes, in px, for a view under a top bar of `inset` px. The
-- panel is about four fifths of the whole screen high (Shift Complete's is 81%) and centred on it
-- with its emblem; the counter is as wide as three quarters of the screen, past both its edges.
export type RevealLayout = { unit: number, compact: boolean, stacked: boolean, x: number, cardW: number, cardH: number, cardY: number, heroW: number, heroY: number, emblemPx: number, emblemY: number, titlePx: number, titleY: number, rewardH: number, rewardY: number, iconPx: number, numberPx: number, labelPx: number, buttonW: number, buttonH: number, buttonY: number }
function RestorePlan.revealLayout(viewX: number, viewY: number, inset: number): RevealLayout
	local H = RestorePlan.HERO
	local tall = viewY + inset
	local compact = tall < 520
	local cardH = math.round(tall * (if compact then 0.84 else 0.82))
	local unit = cardH / 850
	local heroW = math.round(math.min(viewX * (if compact then 0.78 else 0.74), tall * (if compact then 1.44 else 1.52)))
	local cardW = math.round(math.min(if compact then viewX * 0.64 else 830 * unit, heroW / 1.18))
	local emblemPx = math.round(if compact then cardH * 0.235 else 206 * unit)
	local over = emblemPx * (if compact then 0.52 else 0.46) -- of the emblem above the panel's edge
	local cardTop = (tall - cardH - over) / 2 + over - inset
	local titlePx = math.round(if compact then cardH * 0.108 else 80 * unit)
	local iconPx = math.round(if compact then cardH * 0.158 else 146 * unit)
	local rewardH = iconPx
	local buttonH = math.max(48, math.round(90 * unit))
	local seen = (H.base - H.crown) * H.aspect * heroW
	-- What is left over is shared between the rows; the emblem and the title sit closer.
	local inside = emblemPx - over
	local used = inside + titlePx + seen + rewardH + buttonH
	local gap = (cardH - used) / 5.1
	local titleY = inside + gap * 0.5 + titlePx / 2
	local heroTop = titleY + titlePx / 2 + gap * 1.05
	local rewardY = heroTop + seen + gap * 1.15 + rewardH / 2
	local buttonY = rewardY + rewardH / 2 + gap + buttonH / 2
	return {
		unit = unit,
		compact = compact,
		stacked = not compact,
		x = viewX / 2,
		cardW = cardW,
		cardH = cardH,
		cardY = cardTop + cardH / 2,
		heroW = heroW,
		heroY = cardTop + heroTop + seen / 2 - ((H.base + H.crown) / 2 - 0.5) * H.aspect * heroW,
		emblemPx = emblemPx,
		emblemY = emblemPx / 2 - over,
		titlePx = titlePx,
		titleY = titleY,
		rewardH = rewardH,
		rewardY = rewardY,
		iconPx = iconPx,
		numberPx = math.round(if compact then cardH * 0.125 else 112 * unit),
		labelPx = math.max(16, math.round(if compact then cardH * 0.068 else 45 * unit)),
		buttonW = math.round(if compact then cardW * 0.5 else 420 * unit),
		buttonH = buttonH,
		buttonY = buttonY,
	}
end

RestorePlan.CAMERA = { fill = 0.9, aimDown = -0.086 }

function RestorePlan.fieldOfView(width: number, back: number, aspect: number, fill: number): number
	local halfWide = math.atan(width / 2 / fill / back)
	return math.deg(2 * math.atan(math.tan(halfWide) / aspect))
end

-- How far down the screen (px) a point lands, `down` below and `ahead` in front of the camera.
function RestorePlan.screenY(down: number, ahead: number, height: number, fov: number): number
	return height / 2 * (1 + down / ahead / math.tan(math.rad(fov) / 2))
end

-- How far the camera tips down (radians) to bring a point from `foot` px up to `limit` px: on a
-- low screen the counter's foot would stand behind the buttons. 0 where it is clear already.
function RestorePlan.tilt(foot: number, limit: number, height: number, fov: number): number
	if foot <= limit then
		return 0
	end
	local k = math.tan(math.rad(fov) / 2) / (height / 2)
	return math.atan((foot - height / 2) * k) - math.atan((limit - height / 2) * k)
end

-- Sound: every cue of the restoration with its voice, pitch and gain, in one place so the mix
-- is one table. Lawson (24 Dec 2026): "The preview was VERY loud... softer individual effects,
-- balanced layers." PROPOSALS, unheard: the voices are the game's existing ones (Sounds.luau),
-- all at or under the level of a button press; the wet, wood and metal sounds of the brief
-- need their own cleared recordings (Milestone E) and are silent until then.
RestorePlan.CUE = {
	grab = { voice = "tick", pitch = 0.7, gain = 0.5 },
	popA = { voice = "tick", pitch = 1.25, gain = 0.55 },
	popB = { voice = "tick", pitch = 1.5, gain = 0.6 },
	clack = { voice = "thump", pitch = 1.4, gain = 0.45 },
	press = { voice = "tick", pitch = 0.6, gain = 0.35 },
	clean = { voice = "note", pitch = 3 / 2, gain = 0.4 },
	squeaky = { voice = "note", pitch = 2, gain = 0.5 },
	pop = { voice = "note", pitch = 2, gain = 0.28 },
	card = { voice = "thump", pitch = 0.9, gain = 0.4 },
	land = { voice = "thump", pitch = 1.1, gain = 0.5 },
	star = { voice = "note", pitch = 3 / 2, gain = 0.34 },
	swish = { voice = "tick", pitch = 0.5, gain = 0.22 },
	count = { voice = "tick", pitch = 1.6, gain = 0.2 },
	reward = { voice = "note", pitch = 2, gain = 0.5 },
} :: { [string]: { voice: string, pitch: number, gain: number } }

return RestorePlan
