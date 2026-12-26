-- Checks for the counter restoration's plan (RestorePlan): the board stays a rigid piece of
-- wood whatever the hand does, it hinges on the second screw, a tap and a pull both take it
-- off, and scrubbing counts new surface only and never asks for the last spot. Pure. Run
-- offline with tests/offline/run.py, or in Studio after a sync.

local RestorePlan = require(game:GetService("StarterPlayer").StarterPlayerScripts.Client.RestorePlan)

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
local function has(list: { string }, what: string): boolean
	return table.find(list, what) ~= nil
end

-- The board of the worn counter: its two screws and its middle, on the counter's face.
local A = { u = 0.986, v = -0.149 }
local B = { u = 1.422, v = 0.004 }
local C = { u = 1.2016, v = -0.0719 }
local LENGTH = math.sqrt((A.u - B.u) ^ 2 + (A.v - B.v) ^ 2)
local function length(rig: any): number
	local pose = RestorePlan.rigPose(rig)
	local au, av = RestorePlan.posed(pose, A.u, A.v)
	local bu, bv = RestorePlan.posed(pose, B.u, B.v)
	return math.sqrt((au - bu) ^ 2 + (av - bv) ^ 2)
end

-- The pull is in screen pixels, between a floor and a ceiling.
check("a small phone: the floor", RestorePlan.fullPull(300), 44)
near("in between: a share of the counter", RestorePlan.fullPull(800), 68, 1e-9)
check("a big screen: the ceiling", RestorePlan.fullPull(3000), 120)

-- Both screws in: it gives a few millimetres and no more, and nothing pops.
do
	local rig = RestorePlan.rig(A, B, C)
	near("it hangs from the second screw about 70 degrees round", math.deg(rig.hang), 70.7, 1.5)
	RestorePlan.rigPress(rig, C.u, C.v)
	local events = RestorePlan.rigMove(rig, C.u - 0.4, C.v + 0.3, 0.25, 1 / 60)
	check("a short pull pops nothing", #events, 0)
	for _ = 1, 120 do
		RestorePlan.rigStep(rig, 1 / 60)
	end
	check("still on both screws", rig.stage, "set")
	local pose = RestorePlan.rigPose(rig)
	check("it gives", math.sqrt(pose.tu ^ 2 + pose.tv ^ 2) > 0.002, true)
	check("but only by millimetres", math.sqrt(pose.tu ^ 2 + pose.tv ^ 2) <= RestorePlan.BOARD.shift + 1e-9, true)
	near("and keeps its length", length(rig), LENGTH, 1e-9)
	check("both screws hold it flat on the door", pose.tz == 0 and pose.tiltX == 0 and pose.tiltY == 0, true)
	check("letting go pops nothing", #RestorePlan.rigRelease(rig, false), 0)
	for _ = 1, 60 do
		RestorePlan.rigStep(rig, 1 / 60)
	end
	near("and it goes back", RestorePlan.rigPose(rig).tu, 0, 1e-4)
end

-- A full pull: the first screw at 30%, the second at 100%, and the board flies off whole.
do
	local rig = RestorePlan.rig(A, B, C)
	RestorePlan.rigPress(rig, A.u, A.v)
	local log: { string } = {}
	local longest, shortest = 0, math.huge
	local pivotDrift = 0
	local hingeOut, freeEndOut, inWall = 0, 0, 0
	for i = 1, 60 do
		local travel = i / 60
		for _, e in RestorePlan.rigMove(rig, A.u - travel * 0.5, A.v - travel * 0.2, travel, 1 / 60) do
			table.insert(log, e .. "@" .. tostring(i))
		end
		for _, e in RestorePlan.rigStep(rig, 1 / 60) do
			table.insert(log, e)
		end
		longest, shortest = math.max(longest, length(rig)), math.min(shortest, length(rig))
		if rig.stage == "loose" then
			local bu, bv = RestorePlan.posed(RestorePlan.rigPose(rig), B.u, B.v)
			pivotDrift = math.max(pivotDrift, math.sqrt((bu - B.u) ^ 2 + (bv - B.v) ^ 2))
			local pose = RestorePlan.rigPose(rig)
			hingeOut = math.max(hingeOut, math.abs(RestorePlan.posedZ(pose, B.u, B.v)))
			freeEndOut = math.min(freeEndOut, RestorePlan.posedZ(pose, A.u, A.v))
			inWall = math.max(inWall, RestorePlan.posedZ(pose, A.u, A.v), RestorePlan.posedZ(pose, C.u, C.v))
		end
	end
	near("hinged, the screw's end stays on the door", hingeOut, 0, 1e-9)
	check("the free end tips toward the player", freeEndOut < -0.02, true)
	check("and never into the door", inWall <= 1e-9, true)
	check("the first screw at 30% of the pull", log[1], "popA@18")
	check("the second at the full pull", log[2], "popB@60")
	check("then it is free", rig.stage, "free")
	near("never longer than itself", longest, LENGTH, 1e-9)
	near("never shorter", shortest, LENGTH, 1e-9)
	near("hinged, the second screw's hole stays put", pivotDrift, 0, 1e-9)
	local clack, gone, t = false, false, 0
	local v0 = rig.pv
	local rose = false
	while not gone and t < 3 do
		for _, e in RestorePlan.rigStep(rig, 1 / 60) do
			clack = clack or e == "clack"
			gone = gone or e == "gone"
		end
		rose = rose or rig.pv > v0 + 0.005
		near("in the air it keeps its length", length(rig), LENGTH, 1e-9)
		t += 1 / 60
	end
	check("a small hop before it drops", rose, true)
	check("it meets the floor", clack, true)
	check("and is gone", gone, true)
	check("within the plan's time", t <= RestorePlan.T.fall + 1 / 30, true)
	check("stage gone", rig.stage, "gone")
end

-- One screw out and let go early: the board hangs and swings, and stays on.
do
	local rig = RestorePlan.rig(A, B, C)
	RestorePlan.rigPress(rig, A.u, A.v)
	local events = RestorePlan.rigMove(rig, A.u - 0.1, A.v - 0.1, 0.4, 1 / 60)
	check("first screw out", has(events, "popA"), true)
	check("not past keep: letting go leaves it on", #RestorePlan.rigRelease(rig, false), 0)
	check("hanging on one screw", rig.stage, "loose")
	local widest = 0
	for _ = 1, 60 * 4 do
		RestorePlan.rigStep(rig, 1 / 60)
		widest = math.max(widest, math.abs(rig.angle))
	end
	near("it comes to rest hanging down", rig.angle, rig.hang, 0.03)
	near("and still", rig.spin, 0, 0.05)
	check("it never swings past its stops", widest <= RestorePlan.BOARD.maxTurn + 1e-6, true)
	near("still its own length", length(rig), LENGTH, 1e-9)
	check("hanging, its low end stands clear of the door's frame", RestorePlan.posedZ(RestorePlan.rigPose(rig), A.u, A.v) < -0.018, true)
	-- A second grab needs less: one screw is already out.
	RestorePlan.rigPress(rig, A.u, A.v)
	check("half a pull is not yet enough", #RestorePlan.rigMove(rig, A.u, A.v - 0.1, 0.5, 1 / 60), 0)
	check("a full one is", has(RestorePlan.rigMove(rig, A.u, A.v - 0.2, 1, 1 / 60), "popB"), true)
end

-- Past keep, letting go takes it off.
do
	local rig = RestorePlan.rig(A, B, C)
	RestorePlan.rigPress(rig, A.u, A.v)
	RestorePlan.rigMove(rig, A.u - 0.2, A.v, 0.7, 1 / 60)
	check("let go at 70%: off it comes", has(RestorePlan.rigRelease(rig, false), "popB"), true)
end

-- The tap alternative: one tap, both screws, no dragging.
do
	local rig = RestorePlan.rig(A, B, C)
	RestorePlan.rigPress(rig, C.u, C.v)
	local events = RestorePlan.rigRelease(rig, true)
	check("a tap: the first screw at once", has(events, "popA"), true)
	local popB, gone, t = nil :: number?, false, 0
	while not gone and t < 3 do
		for _, e in RestorePlan.rigStep(rig, 1 / 60) do
			if e == "popB" then
				popB = t
			end
			gone = gone or e == "gone"
		end
		t += 1 / 60
	end
	near("the second follows by itself", popB or -1, RestorePlan.T.tapAuto, 1 / 30)
	check("and the board goes", gone, true)
	-- A key press does the same with no hand on it.
	local keyed = RestorePlan.rig(A, B, C)
	check("a key: the first screw", has(RestorePlan.rigTap(keyed), "popA"), true)
	check("a second key: the other", has(RestorePlan.rigTap(keyed), "popB"), true)
end

-- A long frame (a hitch) does not break the hinge's spring.
do
	local rig = RestorePlan.rig(A, B, C)
	RestorePlan.rigPress(rig, A.u, A.v)
	RestorePlan.rigMove(rig, A.u - 0.3, A.v - 0.3, 0.5, 1 / 60)
	for _ = 1, 20 do
		RestorePlan.rigStep(rig, 0.1)
	end
	check("the angle is a number", rig.angle == rig.angle, true)
	check("inside its stops", rig.angle >= RestorePlan.BOARD.minTurn - 1e-6 and rig.angle <= RestorePlan.BOARD.maxTurn + 1e-6, true)
end

-- A screw's flight: out toward the player, up a little, then down.
do
	local u, v, z = RestorePlan.screwFlight(1, 0)
	check("it starts in its hole", u == 0 and v == 0 and z == 0, true)
	local _, v1, z1 = RestorePlan.screwFlight(1, 0.1)
	check("it jumps", v1 > 0, true)
	check("toward the player", z1 < 0, true)
	local _, v2 = RestorePlan.screwFlight(1, RestorePlan.T.screw)
	check("and falls", v2 < 0, true)
	local ua = RestorePlan.screwFlight(1, 0.2)
	local ub = RestorePlan.screwFlight(2, 0.2)
	check("the two go apart", ua < 0 and ub > 0, true)
end

-- Scrubbing: new surface counts once.
local RIGHT = { name = "right", u0 = 0.56, v0 = -0.321, u1 = 1.69, v1 = 0.179 }
local LEFT = { name = "left", u0 = -1.71, v0 = -0.321, u1 = -0.58, v1 = 0.179 }
do
	local cover = RestorePlan.cover({ RIGHT })
	check("nothing scrubbed", RestorePlan.share(cover), 0)
	local first = RestorePlan.scrub(cover, 0.7, -0.07, 1.55, -0.07)
	check("a swipe cleans something", first > 0, true)
	check("the same swipe again adds nothing", RestorePlan.scrub(cover, 0.7, -0.07, 1.55, -0.07), 0)
	check("rubbing one spot adds nothing", RestorePlan.scrub(cover, 1.0, -0.07, 1.0, -0.07), 0)
	local one = RestorePlan.share(cover)
	check("one swipe through the middle is most of a cabinet", one > 0.5 and one < 0.95, true)
	check("but one swipe alone is not the whole job", RestorePlan.ready(cover) == (one >= RestorePlan.SCRUB.need), true)
	RestorePlan.scrub(cover, 0.8, 0.08, 1.45, 0.08)
	RestorePlan.scrub(cover, 0.8, -0.22, 1.45, -0.22)
	check("three swipes: clean enough", RestorePlan.ready(cover), true)
	check("with corners still untouched", RestorePlan.share(cover) < 1, true)
end
do
	-- Two cabinets: scrubbing one of them to the last spot is not enough.
	local cover = RestorePlan.cover({ LEFT, RIGHT })
	for v = -0.3, 0.16, 0.05 do
		RestorePlan.scrub(cover, 0.56, v, 1.69, v)
	end
	near("the right one is spotless", RestorePlan.share(cover, 2), 1, 1e-9)
	check("the left one is waiting", RestorePlan.dirtiest(cover), 1)
	check("so it is not done", RestorePlan.ready(cover), false)
	RestorePlan.scrub(cover, -1.6, -0.07, -0.7, -0.07)
	RestorePlan.scrub(cover, -1.6, 0.09, -0.7, 0.09)
	check("most of everything, and most of each: done", RestorePlan.ready(cover), true)
end
do
	-- A fast flick is one stroke from where the sponge was to where it is: no gaps.
	local slow = RestorePlan.cover({ RIGHT })
	local fast = RestorePlan.cover({ RIGHT })
	for i = 0, 99 do
		RestorePlan.scrub(slow, 0.6 + i * 0.01, -0.07, 0.61 + i * 0.01, -0.07)
	end
	RestorePlan.scrub(fast, 0.6, -0.07, 1.6, -0.07)
	check("a flick cleans what a slow drag does", math.abs(fast.count - slow.count) <= 1, true)
end
do
	-- Hold to scrub: its path stays on the cabinet and finishes the job by itself.
	local cover = RestorePlan.cover({ RIGHT })
	local d, over = 0, false
	local lu, lv = RestorePlan.assistPath(RIGHT, 0)
	local inside = true
	local readyAt: number? = nil
	while not over and d < 20 do
		d += RestorePlan.SCRUB.assist / 60
		local u, v, o = RestorePlan.assistPath(RIGHT, d)
		over = o
		inside = inside and u >= RIGHT.u0 and u <= RIGHT.u1 and v >= RIGHT.v0 and v <= RIGHT.v1
		RestorePlan.scrub(cover, lu, lv, u, v)
		lu, lv = u, v
		if not readyAt and RestorePlan.ready(cover) then
			readyAt = d / RestorePlan.SCRUB.assist
		end
	end
	check("the path stays on the cabinet", inside, true)
	check("holding alone gets it clean", readyAt ~= nil, true)
	check("in a few seconds", (readyAt or 99) < 4, true)
end

-- The cleaner strip under the board: inside the board's outline, nothing past its ends.
near("under the board's middle", RestorePlan.underBoard(A, B, 0.30, 0.04, C.u, C.v), 1, 1e-9)
check("not beside it", RestorePlan.underBoard(A, B, 0.30, 0.04, C.u, C.v + 0.15), 0)
check("under a screw", RestorePlan.underBoard(A, B, 0.30, 0.04, A.u, A.v), 1)
check("it stops at the board's end", RestorePlan.underBoard(A, B, 0.30, 0.04, A.u - 0.0755, A.v - 0.0265), 0)
check("and has square ends, not round ones that poke out", RestorePlan.underBoard(A, B, 0.30, 0.04, A.u - 0.09, A.v), 0)

-- The camera: the counter fills the share of the width the plan asks for.
do
	local fov = RestorePlan.fieldOfView(14, 22, 16 / 9, 0.9)
	local halfWide = math.atan(math.tan(math.rad(fov) / 2) * 16 / 9)
	near("14 studs across 90% of a 16:9 screen", 14 / 2 / (22 * math.tan(halfWide)), 0.9, 1e-6)
	check("a narrow lens, as the room's own", fov > 15 and fov < 35, true)
	-- On a low screen the camera tips down until the counter's foot is above the buttons.
	local foot = RestorePlan.screenY(3, 22, 338, 19)
	local tip = RestorePlan.tilt(foot, 274, 338, 19)
	local ahead, down = 22 * math.cos(tip) + 3 * math.sin(tip), 3 * math.cos(tip) - 22 * math.sin(tip)
	check("the foot starts behind the buttons", foot > 274, true)
	near("tipped, it lands on the line asked for", RestorePlan.screenY(down, ahead, 338, 19), 274, 1e-6)
	check("a foot that is clear is left alone", RestorePlan.tilt(200, 274, 338, 19), 0)
	check("a pip on a phone", RestorePlan.pip(280), 22)
	check("a pip on a desktop", RestorePlan.pip(1022), 44)
end

-- The mix: nothing in the restoration is louder than a button press.
for name, cue in RestorePlan.CUE do
	check("gain of " .. name .. " at or under 0.6", cue.gain <= 0.6, true)
end

-- A cabinet that finishes itself, and how far its wipe runs (24 Dec 2026).
do
	local zs = { { name = "a", u0 = -1.71, v0 = -0.3, u1 = -0.6, v1 = 0.2 }, { name = "b", u0 = -0.5, v0 = -0.3, u1 = 0.5, v1 = 0.2 } }
	local c = RestorePlan.cover(zs)
	check("nothing scrubbed: not ready", RestorePlan.ready(c), false)
	RestorePlan.fill(c, 1)
	check("one cabinet filled: its share is whole", RestorePlan.share(c, 1), 1)
	check("one cabinet filled: still not ready", RestorePlan.ready(c), false)
	RestorePlan.fill(c, 2)
	check("both filled: ready", RestorePlan.ready(c), true)
	check("filling twice adds nothing", RestorePlan.fill(c, 2), 0)
	local lo, hi = RestorePlan.reach(zs[1])
	check("an end cabinet's wipe runs past the counter's end", lo, -RestorePlan.SCRUB.past)
	check("and a little onto the upright beside it", hi, -0.6 + RestorePlan.SCRUB.onto)
end
-- Play: pops, the soft sponge and the camera's lean (24 Dec 2026).
do
	check("the first pop is the scale's first note", RestorePlan.popPitch(1), 1)
	check("pops climb", RestorePlan.popPitch(3) > RestorePlan.popPitch(2), true)
	check("and stay at the octave", RestorePlan.popPitch(40), 2)
	check("a swipe through a bubble pops it", RestorePlan.pops(0, 0, 100, 0, 50, 12, 10), true)
	check("a swipe well past it does not", RestorePlan.pops(0, 0, 100, 0, 50, 40, 10), false)
	check("a tap beside it, within reach, pops it", RestorePlan.pops(60, 0, 60, 0, 50, 0, 5), true)
	local x, v = 0, RestorePlan.SPONGE.press
	local low = 0
	for _ = 1, 120 do
		x, v = RestorePlan.jelly(x, v, 1 / 60)
		low = math.min(low, x)
	end
	check("a pressed sponge squashes", low < -0.05, true)
	check("and is at rest within two seconds", math.abs(x) < 0.005 and math.abs(v) < 0.05, true)
	local a, b = RestorePlan.jelly(0, RestorePlan.SPONGE.press, 1 / 20)
	local c, d = RestorePlan.jelly(0, RestorePlan.SPONGE.press, 1 / 40)
	c, d = RestorePlan.jelly(c, d, 1 / 40)
	check("the spring does not depend on the frame rate", math.abs(a - c) < 0.01 and math.abs(b - d) < 0.3, true)
	check("no lean before the nudge", RestorePlan.lean(0, 0.04), 0)
	check("no lean after it", RestorePlan.lean(RestorePlan.LEAN.time, 0.04), 0)
	check("the lean peaks early", RestorePlan.lean(0.17, 0.04) > RestorePlan.lean(0.4, 0.04), true)
	check("and never passes its amount", RestorePlan.lean(0.17, 0.04) <= 0.04, true)
end
-- The celebration's beats come in order, inside the pace Lawson set (26 Dec 2026).
do
	local R = RestorePlan.REVEAL
	local order = { RestorePlan.T.sweep, R.shine, R.room, R.burst, R.card, R.emblem, R.confetti, R.title, R.hop, R.land, R.polish, R.reward, R.payoff, R.settle, R.total }
	local rising = true
	for i = 2, #order do
		rising = rising and order[i] > order[i - 1]
	end
	check("the celebration's beats come in order", rising, true)
	check("the light has crossed the counter before it lifts", R.shine + R.shineFor <= R.card, true)
	check("the title is complete before the benefit", R.title + 16 * R.letterGap < R.reward, true)
	check("the handles and the shelf have glinted before the benefit", R.polish + 0.1 + 2 * R.glintGap <= R.reward, true)
	check("at rest three seconds after the last scrub", R.total <= 3.0, true)
	check("its cues exist", RestorePlan.CUE.card ~= nil and RestorePlan.CUE.land ~= nil and RestorePlan.CUE.star ~= nil and RestorePlan.CUE.count ~= nil and RestorePlan.CUE.reward ~= nil, true)
end
-- Its layout on the screens the game is checked on (view height is under a 58 px top bar).
for _, screen in { { 1920, 1022 }, { 1366, 710 }, { 1024, 710 }, { 844, 332 }, { 667, 317 }, { 2560, 1382 } } do
	local name = screen[1] .. "x" .. screen[2] + 58
	local L = RestorePlan.revealLayout(screen[1], screen[2], 58)
	local H = RestorePlan.HERO
	local tall = screen[2] + 58
	local share = L.cardH / tall
	check(name .. ": the panel is 78 to 84% of the screen's height", share >= 0.78 and share <= 0.845, true)
	check(name .. ": the counter passes both edges of the panel", L.heroW >= L.cardW * 1.15 and L.heroW <= screen[1] * 0.96, true)
	local cardTop = L.cardY - L.cardH / 2
	check(name .. ": the emblem is on the screen", cardTop + L.emblemY - L.emblemPx / 2 >= -58, true)
	check(name .. ": the panel is on the screen", cardTop + L.cardH <= screen[2], true)
	local crown = L.heroY + (H.crown - 0.5) * H.aspect * L.heroW - cardTop
	local base = L.heroY + (H.base - 0.5) * H.aspect * L.heroW - cardTop
	check(name .. ": the emblem is over the title", L.emblemY + L.emblemPx / 2 <= L.titleY - L.titlePx * 0.4, true)
	check(name .. ": the title is over the counter", L.titleY + L.titlePx * 0.5 <= crown, true)
	check(name .. ": the counter is over the benefit", base <= L.rewardY - L.rewardH / 2, true)
	check(name .. ": the benefit is over Continue", L.rewardY + L.rewardH / 2 <= L.buttonY - L.buttonH / 2, true)
	check(name .. ": Continue is inside the panel, 48 px at least", L.buttonY + L.buttonH / 2 < L.cardH and L.buttonH >= 48, true)
	check(name .. ": the benefit's words can be read", L.labelPx >= 16, true)
end
local report = string.format("restore plan checks: %d passed, %d failed", passed, #failures)
if #failures > 0 then
	error(report .. "\n" .. table.concat(failures, "\n"))
end
return report
