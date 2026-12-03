-- Checks for the move between two screens as a sequence (ScreenChange, Lawson 2026-12-03,
-- prototype): the swap runs exactly once whatever happens (a normal change, one long frame, a
-- second tap part-way, a layout rebuild, a swap that itself starts another change); the screen
-- being left only moves before the swap and is back in place at it; the next screen ends
-- exactly in place with the picture clear; the game moving the player itself ("reveal") and
-- reduced motion swap before play() returns; going to the 3D room, the picture is the one of
-- the screen being left, never the room's own flat painting (Studio check 2026-12-03); with
-- no picture at all the screens still swap and slide. Drives the real Motion driver with a stand-in
-- Heartbeat on the mock's virtual clock and a recording Stage in place of the picture. Mock
-- only: what it looks like is for Lawson to judge in play.

local RunService = game:GetService("RunService")
local beats: { () -> () } = {}
local heartbeatBefore = RunService.Heartbeat
-- The mock has no engine loop: one frame is one call of every connected function.
RunService.Heartbeat = {
	Connect = function(_self: any, f: () -> ())
		table.insert(beats, f)
		local connection = {}
		function connection.Disconnect()
			local i = table.find(beats, f)
			if i then
				table.remove(beats, i)
			end
		end
		return connection
	end,
}
local Client = game:GetService("StarterPlayer").StarterPlayerScripts.Client
local Motion = require(Client.Motion)
local NavPlan = require(Client.NavPlan)
local ScreenChange = require(Client.ScreenChange)

local failures = {}
local passed = 0
local function check(name: string, got: any, want: any)
	if got == want then
		passed += 1
	else
		table.insert(failures, string.format("%s: got %s, want %s", name, tostring(got), tostring(want)))
	end
end

local function frames(n: number, dt: number)
	for _ = 1, n do
		task.wait(dt)
		for _, f in table.clone(beats) do
			f()
		end
	end
end

-- A stage that records what it is asked to draw, and a little game: which screen is live.
local function world()
	local w = {
		live = "Order",
		swaps = {} :: { string },
		solid = {} :: { [string]: number },
		shift = {} :: { [string]: number },
		log = {} :: { string },
		maxSolid = 0,
		-- The screens with a flat backdrop picture (Main's `pictures`), and the screen that
		-- shows the 3D room, whose frame never slides (nil: none does).
		flat = { Order = true, Topping = true, Bake = true, Cut = true } :: { [string]: boolean },
		room = nil :: string?,
	}
	w.stage = {
		begin = function(to: string)
			table.insert(w.log, "begin " .. to)
			w.solid[to] = 0
		end,
		solid = function(to: string, amount: number)
			w.solid[to] = amount
			w.maxSolid = math.max(w.maxSolid, amount)
		end,
		shift = function(frame: any, px: number)
			w.shift[frame] = px
		end,
		done = function(to: string)
			table.insert(w.log, "done " .. to)
			w.solid[to] = 0
		end,
	}
	w.change = ScreenChange.new(w.stage)
	-- A tap on `to`, as Main's switchTo makes it.
	function w.go(to: string, mode: string, dir: number, extra: (() -> ())?)
		w.change.play({
			to = to,
			picture = NavPlan.picture(w.live, to, w.flat),
			mode = mode :: any,
			dir = dir,
			slide = 40,
			leaving = if w.live ~= w.room then w.live else nil,
			entering = function()
				return if to ~= w.room then to else nil
			end,
			swap = function()
				w.live = to
				table.insert(w.swaps, to)
				if extra then
					extra()
				end
			end,
		})
	end
	return w
end

local T = NavPlan.T

-- 1. A tap at 60 frames a second: the old screen stays live under the cover, moves away a
-- little, is back in place at the swap; the next screen ends exactly in place, picture clear.
do
	local w = world()
	w.go("Bake", "full", 1)
	check("tap: begins the picture", w.log[1], "begin Bake")
	check("tap: the old screen is still live", w.live, "Order")
	check("tap: heading to Bake", w.change.heading(), "Bake")
	check("tap: nothing swapped on the first frame", #w.swaps, 0)
	frames(3, 1 / 60)
	check("tap: still the old screen at 50 ms", w.live, "Order")
	check("tap: the old screen moves away from the next one", (w.shift.Order or 0) < 0, true)
	check("tap: by no more than its share of the slide", (w.shift.Order or 0) >= -40 * T.leaveShare, true)
	check("tap: the picture is getting solid", w.solid.Bake > 0.5, true)
	frames(3, 1 / 60)
	check("tap: swapped by 100 ms", w.live, "Bake")
	check("tap: the old screen is back in place", w.shift.Order, 0)
	check("tap: the next screen is on its way in from the right", w.shift.Bake > 0 and w.shift.Bake <= 40, true)
	check("tap: no longer heading anywhere", w.change.heading(), nil)
	frames(12, 1 / 60)
	check("tap: one swap", table.concat(w.swaps, ","), "Bake")
	check("tap: the next screen is exactly in place", w.shift.Bake, 0)
	check("tap: the picture is clear", w.solid.Bake, 0)
	check("tap: the picture was put away", w.log[#w.log], "done Bake")
	check("tap: the picture got solid before the swap showed", w.maxSolid > 0.95, true)
	check("tap: nothing left running", #beats, 0)
end

-- 2. To a tab on the left: everything mirrors.
do
	local w = world()
	w.live = "Cut"
	w.go("Order", "full", -1)
	frames(3, 1 / 60)
	check("left: the old screen moves right", w.shift.Cut > 0, true)
	frames(4, 1 / 60)
	check("left: the next screen comes from the left", w.shift.Order < 0, true)
	frames(12, 1 / 60)
	check("left: in place", w.shift.Order, 0)
end

-- 3. One long frame covering the whole change: still one swap, everything in place.
do
	local w = world()
	w.go("Cut", "full", 1)
	frames(1, 2)
	check("long frame: swapped", w.live, "Cut")
	check("long frame: one swap", #w.swaps, 1)
	check("long frame: in place", w.shift.Cut, 0)
	check("long frame: clear", w.solid.Cut, 0)
	check("long frame: old screen in place", w.shift.Order, 0)
	check("long frame: nothing left running", #beats, 0)
end

-- 4. A second tap while the first change is still covering: the first lands at once (its
-- swap done, in place), then the second plays from there.
do
	local w = world()
	w.go("Bake", "full", 1)
	frames(2, 1 / 60)
	check("second tap: first not swapped yet", w.live, "Order")
	w.go("Cut", "full", 1)
	check("second tap: the first swap happened", w.swaps[1], "Bake")
	check("second tap: the first screen was put in place", w.shift.Bake, 0)
	check("second tap: the first picture is clear", w.solid.Bake, 0)
	check("second tap: now heading to Cut", w.change.heading(), "Cut")
	check("second tap: Bake is live meanwhile", w.live, "Bake")
	frames(20, 1 / 60)
	check("second tap: both swaps, in order", table.concat(w.swaps, ","), "Bake,Cut")
	check("second tap: Cut in place", w.shift.Cut, 0)
	check("second tap: Cut's picture clear", w.solid.Cut, 0)
	check("second tap: nothing left running", #beats, 0)
end

-- 5. A second tap during the reveal: no second swap of the first, the first screen is put in
-- place before the next change moves it as the one being left.
do
	local w = world()
	w.go("Bake", "full", 1)
	frames(7, 1 / 60)
	check("tap in the reveal: first already swapped", w.live, "Bake")
	check("tap in the reveal: first still sliding", w.shift.Bake > 0, true)
	w.go("Order", "full", -1)
	check("tap in the reveal: still one swap", #w.swaps, 1)
	check("tap in the reveal: Bake was put in place first", w.shift.Bake, 0)
	frames(20, 1 / 60)
	check("tap in the reveal: back on Order", w.live, "Order")
	check("tap in the reveal: swaps in order", table.concat(w.swaps, ","), "Bake,Order")
	check("tap in the reveal: Order in place", w.shift.Order, 0)
	check("tap in the reveal: Bake in place", w.shift.Bake, 0)
end

-- 6. finish() with nothing playing does nothing; finish() part-way lands the change.
do
	local w = world()
	w.change.finish()
	check("finish with nothing: no swap", #w.swaps, 0)
	w.go("Bake", "full", 1)
	w.change.finish()
	check("finish: swapped", w.live, "Bake")
	check("finish: in place", w.shift.Bake, 0)
	check("finish: clear", w.solid.Bake, 0)
	check("finish: put away", w.log[#w.log], "done Bake")
	w.change.finish()
	check("finish twice: still one swap", #w.swaps, 1)
	frames(20, 1 / 60)
	check("finish: nothing more happens", #w.swaps, 1)
	check("finish: nothing left running", #beats, 0)
end

-- 7. A layout rebuild part-way (cancel): nothing more is drawn or swapped, and the screen it
-- was heading to is handed back so the new layout can open on it; after the swap there is
-- nothing to hand back.
do
	local w = world()
	w.go("Bake", "full", 1)
	frames(2, 1 / 60)
	check("cancel before the swap: hands back the screen", w.change.cancel(), "Bake")
	check("cancel: no swap", #w.swaps, 0)
	local drawn = w.solid.Bake
	frames(20, 1 / 60)
	check("cancel: nothing drawn afterwards", w.solid.Bake, drawn)
	check("cancel: nothing swapped afterwards", #w.swaps, 0)
	check("cancel: nothing left running", #beats, 0)
	check("cancel with nothing playing", w.change.cancel(), nil)
	w.go("Cut", "full", 1)
	frames(7, 1 / 60)
	check("cancel after the swap: nothing to hand back", w.change.cancel(), nil)
	check("cancel after the swap: the swap stands", w.live, "Cut")
	frames(5, 1 / 60)
end

-- 8. The game moves the player itself ("reveal", after a serve): the next screen is live
-- before play() returns, the picture starts solid and no sound of a cover is needed.
do
	local w = world()
	w.live = "Cut"
	w.go("Order", "reveal", -1)
	check("reveal: live before play returns", w.live, "Order")
	check("reveal: starts solid", w.solid.Order, 1)
	check("reveal: the old screen was not moved", w.shift.Cut, 0)
	check("reveal: the next screen starts a slide away", w.shift.Order, -40)
	frames(10, 1 / 60)
	check("reveal: one swap", #w.swaps, 1)
	check("reveal: in place", w.shift.Order, 0)
	check("reveal: clear", w.solid.Order, 0)
	check("reveal: nothing left running", #beats, 0)
end

-- 9. Reduced motion: swapped at once, a plain fade, no screen ever moves.
do
	local w = world()
	local moved = false
	local shift = w.stage.shift
	w.stage.shift = function(frame: any, px: number)
		moved = moved or px ~= 0
		shift(frame, px)
	end
	w.go("Bake", "reduced", 1)
	check("reduced: live before play returns", w.live, "Bake")
	check("reduced: starts solid", w.solid.Bake, 1)
	frames(4, 1 / 60)
	check("reduced: fading", w.solid.Bake > 0 and w.solid.Bake < 1, true)
	frames(6, 1 / 60)
	check("reduced: clear", w.solid.Bake, 0)
	check("reduced: nothing moved", moved, false)
	check("reduced: one swap", #w.swaps, 1)
end

-- 10. A swap that itself starts another change (the switch's refresh moving the player on):
-- the outer change stops there, the inner one plays out, each swap once, in order.
do
	local w = world()
	local nested = false
	w.go("Bake", "reveal", 1, function()
		if not nested then
			nested = true
			w.go("Cut", "full", 1)
		end
	end)
	check("nested: the outer swap happened", w.swaps[1], "Bake")
	check("nested: heading on to Cut", w.change.heading(), "Cut")
	frames(20, 1 / 60)
	check("nested: swaps once each, in order", table.concat(w.swaps, ","), "Bake,Cut")
	check("nested: ends on the inner screen", w.live, "Cut")
	check("nested: the inner screen in place", w.shift.Cut, 0)
	check("nested: the outer screen left in place", w.shift.Bake or 0, 0)
	check("nested: pictures clear", (w.solid.Bake or 0) + (w.solid.Cut or 0), 0)
	check("nested: nothing left running", #beats, 0)
end

-- 11. Into the 3D room (Studio check 2026-12-03: the room's flat painting showed over the
-- room and the two ghosted). The room has no picture: the one of the screen being left
-- covers its own content, then fades into the room. The room's frame never slides.
do
	local w = world()
	w.live = "Cut"
	w.room = "Order"
	w.flat.Order = nil
	w.go("Order", "full", -1)
	check("room: the picture is the screen being left", w.log[1], "begin Cut")
	check("room: still heading to the room", w.change.heading(), "Order")
	frames(3, 1 / 60)
	check("room: the old screen is still live at 50 ms", w.live, "Cut")
	check("room: its own backdrop is covering it", (w.solid.Cut or 0) > 0.5, true)
	check("room: it moves away a little", (w.shift.Cut or 0) > 0, true)
	frames(3, 1 / 60)
	check("room: swapped by 100 ms", w.live, "Order")
	check("room: the old screen is back in place", w.shift.Cut, 0)
	check("room: the picture is fading into the room", (w.solid.Cut or 0) > 0 and (w.solid.Cut or 0) < 1, true)
	frames(12, 1 / 60)
	check("room: one swap", table.concat(w.swaps, ","), "Order")
	check("room: the picture is clear", w.solid.Cut, 0)
	check("room: the picture was put away", w.log[#w.log], "done Cut")
	check("room: the room's own painting was never drawn", w.solid.Order, nil)
	check("room: only one picture was used", table.concat(w.log, ","), "begin Cut,done Cut")
	check("room: the room's frame never moved", w.shift.Order, nil)
	check("room: got solid before the swap showed", w.maxSolid > 0.95, true)
	check("room: nothing left running", #beats, 0)
end

-- 12. Back to the room after a serve ("reveal") and with reduced motion: the room is live
-- before play() returns, under the solid picture of the screen just left, which then fades.
for _, mode in { "reveal", "reduced" } do
	local w = world()
	w.live = "Cut"
	w.room = "Order"
	w.flat.Order = nil
	w.go("Order", mode, -1)
	check(mode .. " to the room: live before play returns", w.live, "Order")
	check(mode .. " to the room: under the picture of the screen left", w.solid.Cut, 1)
	check(mode .. " to the room: not its own painting", w.solid.Order, nil)
	frames(20, 1 / 60)
	check(mode .. " to the room: the picture is clear", w.solid.Cut, 0)
	check(mode .. " to the room: put away", table.concat(w.log, ","), "begin Cut,done Cut")
	check(mode .. " to the room: one swap", table.concat(w.swaps, ","), "Order")
	check(mode .. " to the room: nothing left running", #beats, 0)
end

-- 13. Out of the room: the next screen's own picture, over the room, as for any other screen.
do
	local w = world()
	w.room = "Order"
	w.flat.Order = nil
	w.go("Bake", "full", 1)
	check("from the room: the next screen's picture", w.log[1], "begin Bake")
	frames(3, 1 / 60)
	check("from the room: the room's frame stays still", w.shift.Order, nil)
	frames(15, 1 / 60)
	check("from the room: the next screen is in place", w.shift.Bake, 0)
	check("from the room: put away", table.concat(w.log, ","), "begin Bake,done Bake")
end

-- 14. No picture on either side: nothing is drawn over the screens, and the change is still
-- one swap with the next screen sliding into place.
do
	local w = world()
	w.flat = {}
	w.go("Bake", "full", 1)
	check("no picture: heading to Bake", w.change.heading(), "Bake")
	frames(3, 1 / 60)
	check("no picture: the old screen still moves away", (w.shift.Order or 0) < 0, true)
	frames(15, 1 / 60)
	check("no picture: one swap", table.concat(w.swaps, ","), "Bake")
	check("no picture: the next screen is in place", w.shift.Bake, 0)
	check("no picture: nothing was drawn", #w.log, 0)
	check("no picture: nothing was made solid", w.maxSolid, 0)
	check("no picture: nothing left running", #beats, 0)
	w.go("Cut", "full", 1)
	w.change.finish()
	check("no picture: finish still lands the change", w.live, "Cut")
	check("no picture: and rests the screen", w.shift.Cut, 0)
end

-- 15. The tab pictures' lengths never hold the screen: a change is over long before them.
check("the change ends before any tab animation does", NavPlan.changeLength("full") < NavPlan.length("Cut"), true)
check("the motion driver is idle at the end", Motion.isRunning({}), false)

RunService.Heartbeat = heartbeatBefore

local summary = string.format("screen change checks: %d passed, %d failed", passed, #failures)
if #failures > 0 then
	error(summary .. "\n" .. table.concat(failures, "\n"))
end
print("  " .. summary)
