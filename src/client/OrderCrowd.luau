--!strict
-- Native avatar customers in the 3D Order room (QA-002). Each customer is a clone of their
-- look from the server's CustomerLooks folder (LooksFolder: the one the server stamped, never
-- a stale saved folder of the same name), which the server builds offstage. They walk in from
-- the left along a lane behind the counter, step up to a free spot and idle there; once their
-- order is taken they step back a pace in their own spot to wait for their pizza, and when it
-- is served they step up again, react (react(): the head's nod, tilt or shake, a hop for an
-- excellent grade, the face where the avatar's head can show one) and walk out to the right
-- (Lawson 2026-12-02: "The customer should have a reaction on their face"). Only the root is
-- anchored and moved; the walk and idle animations drive the limbs, and the walk plays at the
-- speed its planted foot travels, so the feet keep pace with the floor. Labels are not drawn
-- here: head() gives each figure's projected head box so the station can place its name tag
-- and the reaction's bubble.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LooksFolder = require(ReplicatedStorage.Shared.LooksFolder)
local ServeReaction = require(script.Parent.ServeReaction)

local OrderCrowd = {}

-- Roblox's default R15 idle and walk (the ids its Animate script uses).
local IDLE = "rbxassetid://507766388"
local WALK = "rbxassetid://913402848"
-- How fast the walk animation's planted foot moves back, in hip heights per second at speed
-- 1 (measured on the three fallbacks: 2.769 to 2.773).
local STANCE = 2.77
-- Walking speed in hip heights per second, about 5 studs a second for an average avatar.
local PACE = 2.4
-- Turning rate in radians per second, and the largest change of heading taken while walking.
local TURN = 9
local FACE = 1
-- From the measured layout (lobby-layout-sheet rev 3): counter spots as shares of the
-- counter's width (screen left is +X), the stand line behind its back edge, the lane that
-- walkers use behind the waiting customers, and the off-screen start and finish.
local SPOTS = { 0.3, 0, -0.3 }
local STAND = 1.2
-- Where a customer waits for their pizza once their order is taken: one pace back from the
-- stand line in their own spot, clear of the lane (a proposal: a waiting area of its own is
-- the waiting-flow plan's, measured in Studio).
local WAIT = 2.5
local LANE = 3.9
local ENTER_X = 18
local EXIT_X = -22
-- Parts more than this far above the head are left out of the head box: some accessories
-- carry stray invisible parts far above the avatar.
local HEAD_REACH = 3
-- Hair can show a little above its part's box (Marta's by 5 px at HD), so the box's top is
-- raised by this much, in studs.
local HEAD_PAD = 0.15
-- A look that has not replicated by then is stood in for by any other look.
local LOOK_WAIT = 5
-- MOT-03: px kept clear between a customer's head box and the receipt, and how fast the
-- standing customers sidestep out from under it and back (share of the gap closed per second;
-- 12 settles in about a quarter of a second). The sidestep is rounded to this many px so the
-- idle animation's sway never makes them shuffle.
OrderCrowd.MARGIN = 8
local SIDE_RATE = 12
local SIDE_STEP = 4

export type Box = ServeReaction.Box

-- The crowd of the Order room on screen now (one at a time), for the receipt (MOT-03).
local active: any = nil
local holder: any = nil

-- The reaction on faces that can move (dynamic heads' FaceControls), per mood: proposals to
-- check in Studio. A property a head lacks is skipped.
OrderCrowd.EXPRESSION = {
	pleased = { LeftLipCornerPuller = 0.85, RightLipCornerPuller = 0.85, LeftCheekRaiser = 0.5, RightCheekRaiser = 0.5 },
	neutral = { MouthLeft = 0.3, LeftBrowLowerer = 0.25, RightOuterBrowRaiser = 0.35 },
	letDown = { LeftLipCornerDown = 0.7, RightLipCornerDown = 0.7, LeftInnerBrowRaiser = 0.6, RightInnerBrowRaiser = 0.6 },
	grumpy = { LeftBrowLowerer = 0.8, RightBrowLowerer = 0.8, LeftLipCornerDown = 0.5, RightLipCornerDown = 0.5, LipPresser = 0.5 },
} :: { [string]: { [string]: number } }
-- Classic flat faces cannot move: a face texture per mood to wear while reacting, chosen in
-- Studio; empty keeps the customer's own face (their mood shows in the bubble beside it).
OrderCrowd.FACE_TEXTURES = { pleased = "", neutral = "", letDown = "", grumpy = "" } :: { [string]: string }
-- How long the face takes to change.
local FACE_IN = 0.15

type Reacting = {
	started: number,
	mood: string,
	gesture: string,
	tl: ServeReaction.Timeline,
	faceBase: { [string]: number },
	faceSet: boolean,
	rested: boolean,
}

type Figure = {
	id: number,
	model: Model,
	root: BasePart,
	lift: number,
	-- Nil when the animations could not load: the figure still stands, walks and leaves,
	-- in its rest pose (Astra r19, OrderCrowd.make hardening).
	idle: AnimationTrack?,
	walk: AnimationTrack?,
	walking: boolean,
	pos: Vector3,
	yaw: number,
	path: { Vector3 },
	spot: number?,
	leaving: boolean,
	headParts: { BasePart },
	headTop: number,
	-- Their order is taken: they wait a pace back in their spot.
	ordered: boolean,
	-- Their pizza is served: they wait for react() (or leave after servedWait).
	servedAt: number?,
	reacting: Reacting?,
	neck: Motor6D?,
	neckRest: CFrame?,
	faceControls: Instance?,
	faceDecal: Decal?,
	hop: number,
	-- Studs the figure stands to the left of its place while the receipt needs the room
	-- (sidestep below; +X is screen left). Drawn on top of pos, never walked.
	side: number,
}

-- A look is complete once the parts a figure needs have replicated: its root, its Humanoid
-- and its head. A look still arriving (a partial model) is left until it is.
function OrderCrowd.complete(template: Instance?): boolean
	if not template or not template:IsA("Model") then
		return false
	end
	local root = template:FindFirstChild("HumanoidRootPart")
	local head = template:FindFirstChild("Head")
	return root ~= nil and root:IsA("BasePart") and head ~= nil and head:IsA("BasePart") and template:FindFirstChildOfClass("Humanoid") ~= nil
end

-- The look a waiting customer is built from: their own once it is complete; after `waited`
-- passes LOOK_WAIT, or once their own has failed to build, any other complete look that has
-- not failed. Nil: keep waiting.
function OrderCrowd.pick(looks: Instance?, look: string, waited: number, failed: { [Instance]: boolean }): Model?
	if not looks then
		return nil
	end
	local own = looks:FindFirstChild(look)
	if own and not failed[own] and OrderCrowd.complete(own) then
		return own :: Model
	end
	if waited > LOOK_WAIT or (own ~= nil and failed[own]) then
		for _, other in looks:GetChildren() do
			if other ~= own and not failed[other] and OrderCrowd.complete(other) then
				return other :: Model
			end
		end
	end
	return nil
end

-- MOT-03: how far (px, leftwards) each spot's customer sidesteps so no head box comes within
-- `margin` of `avoid` (the receipt), in station px. boxes: the head box of each occupied spot
-- where it stands unmoved. The whole group moves together by the least that clears; only if
-- the leftmost head would then pass the station's left edge (less its margin) is the group
-- also drawn closer: the leftmost moves as far as it can, the rightmost all the way, the
-- others in between by where they stand. Nothing in the way: all 0.
function OrderCrowd.sidestep(boxes: { [number]: Box }, avoid: Box?, margin: number): { [number]: number }
	local out: { [number]: number } = {}
	for i in boxes do
		out[i] = 0
	end
	if not avoid then
		return out
	end
	local need, left, first, last = 0, math.huge, math.huge, -math.huge
	for _, b in boxes do
		if b.y1 + margin > avoid.y0 and b.y0 - margin < avoid.y1 and b.x0 - margin < avoid.x1 then
			need = math.max(need, b.x1 + margin - avoid.x0)
		end
		left = math.min(left, b.x0)
		first = math.min(first, (b.x0 + b.x1) / 2)
		last = math.max(last, (b.x0 + b.x1) / 2)
	end
	if need <= 0 then
		return out
	end
	local room = math.max(0, left - margin)
	for i, b in boxes do
		if need <= room or last - first < 1 then
			out[i] = need
		else
			out[i] = room + (need - room) * (((b.x0 + b.x1) / 2 - first) / (last - first))
		end
	end
	return out
end

-- The head boxes of the Order room's spots (station px), for the receipt to keep clear of:
-- empty when no room or no customer is shown. See crowd.zones.
function OrderCrowd.zones(): { Box }
	return if active then active.zones() else {}
end

-- While a receipt (owner) shows over the room, the standing customers sidestep out from under
-- its box (station px); release() with the same owner, or nil for any, lets them return.
function OrderCrowd.reserve(box: Box, owner: any)
	holder = owner
	if active then
		active.reserve(box)
	end
end

function OrderCrowd.release(owner: any?)
	if owner ~= nil and holder ~= owner then
		return
	end
	holder = nil
	if active then
		active.reserve(nil)
	end
end

function OrderCrowd.new(room: any)
	-- The server's container (QA18-01): never just the first folder of the name, which a saved
	-- place can leave empty.
	local container = LooksFolder.binder(ReplicatedStorage)
	local warned = false
	local origin = room.origin :: Vector3
	local size = room.size :: Vector3
	local back = size.Z / 2
	local function floor(x: number, z: number): Vector3
		return Vector3.new(origin.X + x, origin.Y, origin.Z + z)
	end
	local standZ, laneZ, waitZ = back + STAND, back + LANE, back + WAIT

	local figures: { [number]: Figure } = {}
	-- Customers whose figure is not built yet. A build that fails keeps them here: the look
	-- that failed is marked and the next tick tries another (never "missing until the next
	-- sync").
	local pending: { [number]: { look: string, since: number, instant: boolean, ordered: boolean } } = {}
	local failed: { [Instance]: boolean } = {}
	local spots: { [number]: number } = {}
	-- The look each customer's figure was built from, kept after they leave: their face on the
	-- order's receipt is the avatar the player saw.
	local used: { [number]: Model } = {}
	local clock = 0
	-- MOT-03: the receipt's box while it needs room (station px), and the sidestep each spot's
	-- customer takes for it now, in studs (+X: screen left).
	local avoid: Box? = nil
	local stepAside: { [number]: number } = {}
	-- Defined with crowd.head and crowd.reserve below.
	local boxAt: (Figure, Vector3) -> (number, number, number, number)
	local sidesteps: () -> ()

	-- The head box of a seated figure as it will stand in spot i with no sidestep, at the
	-- counter or a pace back (either can happen while a receipt shows), as one box.
	local function spotBox(f: Figure, i: number): Box
		local shown = f.pos + Vector3.new(f.side, 0, 0)
		local x = size.X * SPOTS[i]
		local a0, a1, a2, a3 = boxAt(f, floor(x, standZ) - shown)
		local b0, b1, b2, b3 = boxAt(f, floor(x, waitZ) - shown)
		return { x0 = math.min(a0, b0), y0 = math.min(a1, b1), x1 = math.max(a2, b2), y1 = math.max(a3, b3) }
	end

	local function build(id: number, model: Model): Figure
		local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
		local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
		root.Anchored = true
		humanoid.EvaluateStateMachine = false
		humanoid.BreakJointsOnDeath = false
		humanoid.RequiresNeck = false
		-- The animations are a finish, not a requirement: if they fail to load the figure
		-- stands in its rest pose rather than not appearing at all.
		local idle: AnimationTrack?, walk: AnimationTrack? = nil, nil
		local animated, why = pcall(function()
			local animator = humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator", humanoid)
			local function track(asset: string): AnimationTrack
				local a = Instance.new("Animation")
				a.AnimationId = asset
				local t = (animator :: Animator):LoadAnimation(a)
				t.Looped = true
				return t
			end
			local i, w = track(IDLE), track(WALK)
			i:Play(0, 1, 1)
			-- Out of step with each other, so a row of customers does not breathe in unison.
			i.TimePosition = math.random() * math.max(i.Length, 1)
			w:Play(0, 0.001, PACE / STANCE)
			idle, walk = i, w
		end)
		if not animated then
			warn("[OrderCrowd] customer " .. id .. " stands without animation: " .. tostring(why))
		end
		local head = model:FindFirstChild("Head") :: BasePart
		local neck = model:FindFirstChild("Neck", true)
		local headParts = { head }
		for _, a in model:GetChildren() do
			local handle = if a:IsA("Accessory") then a:FindFirstChild("Handle") else nil
			if handle and handle:IsA("BasePart") and handle.Transparency < 1 then
				table.insert(headParts, handle)
			end
		end
		local figure: Figure = {
			id = id,
			model = model,
			root = root,
			lift = humanoid.HipHeight + root.Size.Y / 2,
			idle = idle,
			walk = walk,
			walking = false,
			pos = floor(ENTER_X, laneZ),
			yaw = math.pi / 2,
			path = {},
			spot = nil,
			leaving = false,
			headParts = headParts,
			headTop = 0,
			ordered = false,
			servedAt = nil,
			reacting = nil,
			neck = if neck and neck:IsA("Motor6D") then neck else nil,
			neckRest = if neck and neck:IsA("Motor6D") then neck.C0 else nil,
			faceControls = head:FindFirstChildOfClass("FaceControls"),
			faceDecal = nil,
			hop = 0,
			side = 0,
		}
		local decal = head:FindFirstChild("face")
		if decal and decal:IsA("Decal") then
			figure.faceDecal = decal
		end
		model.Parent = room.folder
		return figure
	end

	-- Builds a customer's figure from a clone of `template`; on any failure the clone is
	-- removed and nil returned, so nothing half-built is left in the room.
	local function make(id: number, template: Model): Figure?
		local model = template:Clone()
		local ok, result = pcall(build, id, model)
		if ok then
			return result
		end
		model:Destroy()
		warn(string.format("[OrderCrowd] customer %d's figure failed to build from %s: %s", id, template.Name, tostring(result)))
		return nil
	end

	-- Sends a figure to the leftmost free spot, along the lane behind the others: to the stand
	-- line to order, or a pace back from it once their order is taken.
	local function seat(f: Figure)
		for i = 1, #SPOTS do
			if spots[i] == nil then
				spots[i] = f.id
				f.spot = i
				local x = size.X * SPOTS[i]
				f.path = { floor(x, laneZ), floor(x, if f.ordered then waitZ else standZ) }
				return
			end
		end
	end

	-- Walks a seated figure within its own spot to depth z: straight there once in its spot,
	-- or along the lane to it first.
	local function within(f: Figure, z: number)
		if f.spot == nil then
			return
		end
		local x = size.X * SPOTS[f.spot :: number]
		if math.abs(f.pos.X - (origin.X + x)) > 0.05 then
			f.path = { floor(x, laneZ), floor(x, z) }
		else
			f.path = { floor(x, z) }
		end
	end

	local function leave(f: Figure)
		f.leaving = true
		-- A sidestepped customer walks out from where they stand.
		f.pos += Vector3.new(f.side, 0, 0)
		f.side = 0
		local x = f.pos.X - origin.X
		f.path = { floor(x, laneZ), floor(EXIT_X, laneZ) }
	end

	-- The reaction's face: FaceControls eased toward the mood's values (by `weight`), or the
	-- mood's face texture on a classic face when one has been chosen.
	local function face(f: Figure, r: Reacting, weight: number)
		local fc = f.faceControls
		if fc then
			for prop, value in OrderCrowd.EXPRESSION[r.mood] or {} do
				local base = r.faceBase[prop]
				if base == nil then
					local ok, v = pcall(function()
						return (fc :: any)[prop]
					end)
					base = if ok and type(v) == "number" then v else -1
					r.faceBase[prop] = base
				end
				if base >= 0 then
					pcall(function()
						(fc :: any)[prop] = base + (value - base) * weight
					end)
				end
			end
		elseif f.faceDecal and not r.faceSet then
			local texture = OrderCrowd.FACE_TEXTURES[r.mood]
			if texture and texture ~= "" then
				(f.faceDecal :: Decal).Texture = texture
			end
		end
		r.faceSet = true
	end

	-- The reaction's motion at this tick: the face, the gesture on the neck, the hop; then the
	-- customer leaves when the timeline says.
	local function animate(f: Figure, r: Reacting)
		local T = ServeReaction.T
		local t = clock - r.started
		local tl = r.tl
		local faceAt = tl.gestureAt or 0
		if t >= faceAt then
			face(f, r, if tl.reduced then 1 else math.clamp((t - faceAt) / FACE_IN, 0, 1))
		end
		local neck, rest = f.neck, f.neckRest
		if tl.gestureAt and neck and rest and not r.rested then
			local g = t - tl.gestureAt
			if g >= T.gesture then
				neck.C0 = rest
				r.rested = true
			elseif g >= 0 then
				local x, y, z = ServeReaction.gesture(r.gesture, g / T.gesture)
				neck.C0 = rest * CFrame.Angles(x, y, z)
			end
		end
		f.hop = 0
		if tl.hopAt then
			local h = t - tl.hopAt
			if h >= 0 and h <= T.hop then
				f.hop = ServeReaction.hop(h / T.hop) * T.hopHeight
			end
		end
		if t >= tl.leaveAt and not f.leaving then
			if neck and rest then
				neck.C0 = rest
			end
			f.hop = 0
			leave(f)
		end
	end

	local crowd = {}

	-- customers: the shift's customers with their status; instant: new figures start where
	-- their status puts them (customers already there when the room is built). "waiting"
	-- stands at the counter, "ordered" waits a pace back, "served" waits for react(). A customer
	-- first seen served (after a rebuild) gets no figure, so nothing is replayed.
	function crowd.sync(customers: { any }, instant: boolean?)
		local status: { [number]: string } = {}
		for _, customer in customers do
			local s = customer.status
			status[customer.id] = s
			if s == "waiting" or s == "ordered" then
				local f = figures[customer.id]
				local p = pending[customer.id]
				if f then
					if s == "ordered" and not f.ordered then
						f.ordered = true
						if not f.leaving then
							within(f, waitZ)
						end
					end
				elseif p then
					p.ordered = s == "ordered"
				else
					pending[customer.id] = { look = customer.look, since = clock, instant = instant == true, ordered = s == "ordered" }
				end
			end
		end
		for id in pending do
			local s = status[id]
			if s ~= "waiting" and s ~= "ordered" then
				pending[id] = nil
			end
		end
		for id, f in figures do
			local s = status[id]
			if s == "served" then
				if f.servedAt == nil then
					f.servedAt = clock
				end
			elseif s == nil and not f.leaving then
				leave(f)
			end
		end
	end

	-- The served customer steps up to the counter and reacts (ServeReaction's beats from now:
	-- face, gesture, hop), then leaves. False when they have no figure in a spot to react with.
	function crowd.react(id: number, mood: string, gesture: string, tl: ServeReaction.Timeline): boolean
		local f = figures[id]
		if not f or f.leaving or f.spot == nil or f.reacting then
			return false
		end
		f.servedAt = f.servedAt or clock
		within(f, standZ)
		f.reacting = { started = clock, mood = mood, gesture = gesture, tl = tl, faceBase = {}, faceSet = false, rested = false }
		return true
	end

	function crowd.tick(dt: number)
		clock += dt
		-- Anyone without a spot waits off-screen by the entrance until one frees, longest
		-- waiting first.
		local queue = {}
		for id, f in figures do
			if f.spot == nil and not f.leaving then
				table.insert(queue, id)
			end
		end
		table.sort(queue)
		for _, id in queue do
			seat(figures[id])
		end
		-- New arrivals, in arrival order so the longest-waiting stands furthest left.
		local ids = {}
		for id in pending do
			table.insert(ids, id)
		end
		table.sort(ids)
		local looks = if #ids > 0 then container() else nil
		for _, id in ids do
			local p = pending[id]
			local template = OrderCrowd.pick(looks, p.look, clock - p.since, failed)
			-- A look still worn by a figure in the room (one leaving after their pizza) waits for
			-- them to go, so no twins share the room.
			for other, f in figures do
				if template and other ~= id and used[other] == template then
					template = nil
				end
			end
			if not looks and not warned and clock - p.since > LOOK_WAIT then
				warned = true
				warn("[OrderCrowd] the server's CustomerLooks folder has not arrived; customers show once it does")
			end
			if template then
				local f = make(id, template)
				if f then
					pending[id] = nil
					figures[id] = f
					used[id] = template
					f.ordered = p.ordered
					seat(f)
					if p.instant and f.spot then
						f.pos = f.path[#f.path]
						f.yaw = 0
						table.clear(f.path)
					end
				else
					-- Still pending: the next tick tries another look.
					failed[template] = true
				end
			end
		end
		sidesteps()
		for id, f in figures do
			local r = f.reacting
			if r then
				animate(f, r)
			elseif f.servedAt and not f.leaving and clock - f.servedAt > ServeReaction.T.servedWait then
				-- Served with no reaction to play (the result was not shown): they just go.
				leave(f)
			end
			local moving = false
			local target = f.path[1]
			if target then
				local gap = target - f.pos
				local dist = gap.Magnitude
				local turn = if dist > 1e-3 then (math.atan2(-gap.X, -gap.Z) - f.yaw + math.pi) % (2 * math.pi) - math.pi else 0
				f.yaw += math.clamp(turn, -TURN * dt, TURN * dt)
				-- A sharp change of direction is turned on the spot first, so nobody walks
				-- sideways or backwards.
				if math.abs(turn) <= FACE then
					moving = dist > 1e-3
					local speed = PACE * (f.lift - f.root.Size.Y / 2)
					if dist <= speed * dt then
						f.pos = target
						table.remove(f.path, 1)
						-- A leaver frees their spot once back in the lane, so the next customer
						-- never walks into them.
						if f.leaving and f.spot then
							spots[f.spot] = nil
							f.spot = nil
						end
					else
						f.pos += gap.Unit * speed * dt
					end
				end
			elseif f.leaving then
				f.model:Destroy()
				figures[id] = nil
				continue
			else
				-- At the counter: face the player.
				local turn = (0 - f.yaw + math.pi) % (2 * math.pi) - math.pi
				f.yaw += math.clamp(turn, -TURN * dt, TURN * dt)
			end
			-- MOT-03: a seated customer sidesteps (still facing the player) to where the
			-- receipt leaves them room, and back once it has gone. One reacting or leaving
			-- stays where they are.
			if not f.reacting and not f.leaving then
				local want = if f.spot then stepAside[f.spot :: number] or 0 else 0
				local before = f.side
				f.side += (want - f.side) * math.min(1, dt * SIDE_RATE)
				if math.abs(want - f.side) < 0.01 then
					f.side = want
				end
				-- The feet step while the sidestep is under way.
				if dt > 0 and math.abs(f.side - before) / dt > 0.3 then
					moving = true
				end
			end
			if moving ~= f.walking then
				f.walking = moving
				if f.walk and f.idle then
					f.walk:AdjustWeight(if moving then 1 else 0.001, 0.2)
					f.idle:AdjustWeight(if moving then 0.001 else 1, 0.2)
				end
			end
			local at = f.pos + Vector3.new(f.side, f.lift + f.hop, 0)
			f.root.CFrame = CFrame.new(at) * CFrame.Angles(0, f.yaw, 0)
		end
	end

	-- Pixels between neighbouring spots on the stand line, at head height: the closest pair
	-- while customers sidestep for the receipt (their name tags narrow to match).
	function crowd.spacing(): number
		local xs = {}
		for i = 1, #SPOTS do
			xs[i] = room.project(floor(size.X * SPOTS[i] + (stepAside[i] or 0), standZ) + Vector3.new(0, 5, 0)).X
		end
		local least = math.huge
		for i = 1, #SPOTS - 1 do
			least = math.min(least, math.abs(xs[i] - xs[i + 1]))
		end
		return least
	end

	-- The head box of each spot (station px) as its customer stands there with no sidestep,
	-- at the counter or a pace back. An empty spot gets a seated customer's box moved over to
	-- it, so a customer who arrives while the receipt shows is kept clear too. Empty when no
	-- customer is seated.
	function crowd.zones(): { Box }
		local byspot: { [number]: Box } = {}
		local any: Figure? = nil
		for _, f in figures do
			if f.spot and not f.leaving then
				byspot[f.spot :: number] = spotBox(f, f.spot :: number)
				any = any or f
			end
		end
		local out: { Box } = {}
		if not any then
			return out
		end
		for i = 1, #SPOTS do
			table.insert(out, byspot[i] or spotBox(any :: Figure, i))
		end
		return out
	end

	-- The receipt's box (station px) while it shows over the room; nil once it has gone.
	function crowd.reserve(box: Box?)
		avoid = box
		if not box then
			table.clear(stepAside)
		end
	end

	-- Each tick: the sidestep each occupied spot needs for the receipt, in studs. Rounded to
	-- SIDE_STEP px so the idle sway never shifts it; figures that react or leave do not count.
	sidesteps = function()
		table.clear(stepAside)
		if not avoid then
			return
		end
		local boxes: { [number]: Box } = {}
		for _, f in figures do
			if f.spot and not f.leaving and not f.reacting then
				boxes[f.spot :: number] = spotBox(f, f.spot :: number)
			end
		end
		local px = OrderCrowd.sidestep(boxes, avoid, OrderCrowd.MARGIN)
		local a = room.project(floor(size.X * SPOTS[1], standZ) + Vector3.new(0, 5, 0))
		local b = room.project(floor(size.X * SPOTS[2], standZ) + Vector3.new(0, 5, 0))
		local studsPerPx = math.abs(size.X * (SPOTS[1] - SPOTS[2])) / math.max(math.abs(a.X - b.X), 1)
		for i, n in px do
			if n > 0 then
				stepAside[i] = math.ceil(n / SIDE_STEP) * SIDE_STEP * studsPerPx
			end
		end
	end

	-- True once the customer stands at their spot.
	function crowd.standing(id: number): boolean
		local f = figures[id]
		return f ~= nil and not f.leaving and f.spot ~= nil and #f.path == 0
	end

	-- The projected box around a figure's head and its accessories, in station pixels:
	-- x0, y0, x1, y1. Nil when the customer has no figure. atStand: where it will be once they
	-- stand at the counter in their spot (the reaction's bubble is placed before they step up).
	function crowd.head(id: number, atStand: boolean?): (number?, number?, number?, number?)
		local f = figures[id]
		if not f then
			return nil
		end
		-- Where it stands on the floor now (with any sidestep), and where it is asked about.
		local shown = f.pos + Vector3.new(f.side, 0, 0)
		local shift = Vector3.zero
		if atStand and f.spot then
			shift = floor(size.X * SPOTS[f.spot :: number] + f.side, standZ) - shown
		end
		return boxAt(f, shift)
	end

	-- The head box of figure f moved by `shift` (studs) from where it is drawn: x0, y0, x1, y1.
	boxAt = function(f: Figure, shift: Vector3): (number, number, number, number)
		local head = f.headParts[1]
		local limit = head.Position.Y + head.Size.Y / 2 + HEAD_REACH
		local x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
		local top = -math.huge
		for _, part in f.headParts do
			local cf, half = part.CFrame, part.Size / 2
			if cf.Position.Y - half.Y > limit then
				continue
			end
			for _, c in { Vector3.new(-1, -1, -1), Vector3.new(1, -1, -1), Vector3.new(-1, 1, -1), Vector3.new(1, 1, -1), Vector3.new(-1, -1, 1), Vector3.new(1, -1, 1), Vector3.new(-1, 1, 1), Vector3.new(1, 1, 1) } do
				local w = cf:PointToWorldSpace(half * c) + shift
				local p = room.project(w)
				top = math.max(top, w.Y)
				x0, y0 = math.min(x0, p.X), math.min(y0, p.Y)
				x1, y1 = math.max(x1, p.X), math.max(y1, p.Y)
			end
		end
		local crown = room.project(Vector3.new(head.Position.X + shift.X, top + HEAD_PAD, head.Position.Z + shift.Z))
		return x0, math.min(y0, crown.Y), x1, y1
	end

	-- The avatar a customer was shown as (their figure's look), or their own look while they
	-- have not been shown; nil when neither is there.
	function crowd.avatar(id: number, look: string?): Model?
		local shown = used[id]
		if shown and shown.Parent then
			return shown
		end
		local looks = container()
		local own = if looks and look then looks:FindFirstChild(look) else nil
		if own and OrderCrowd.complete(own) then
			return own :: Model
		end
		return nil
	end

	function crowd.destroy()
		for _, f in figures do
			f.model:Destroy()
		end
		table.clear(figures)
		table.clear(pending)
		if active == crowd then
			active = nil
		end
	end

	-- The newest room's crowd is the one the receipt keeps clear of (a layout rebuild makes a
	-- new one and destroys the old).
	active = crowd
	return crowd
end

return OrderCrowd
