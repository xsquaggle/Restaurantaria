-- Checks for the navigation's motion (NavPlan, Lawson 2026-12-03): the move between two
-- screens stays inside the one transition system (220 ms default, 250 at most), starts clear,
-- is solid at the swap and ends clear with the next screen exactly in place, at any frame
-- rate; reduced motion is a plain fade with no slide; the picture over the screens lands on
-- the backdrop whatever inset the layers have; and each tab picture's animation starts from
-- nothing and ends on its resting state (the paper filled and the pencil at rest, the food on
-- the dough and clear of the rolling pin, no smoke, the cutter upright). Run offline with
-- tests/offline/run.py or from the Studio command bar after a sync. Numbers only: whether it
-- looks and feels right is for Lawson to judge in play.

local Client = game:GetService("StarterPlayer").StarterPlayerScripts.Client
local NavPlan = require(Client.NavPlan)
local MotionPlan = require(Client.MotionPlan)
local SoundPlan = require(Client.SoundPlan)

local failures = {}
local passed = 0
local function check(name: string, got: any, want: any)
	if got == want then
		passed += 1
	else
		table.insert(failures, string.format("%s: got %s, want %s", name, tostring(got), tostring(want)))
	end
end
local function near(name: string, got: number, want: number, tol: number?)
	local ok = math.abs(got - want) <= (tol or 1e-9)
	check(name, ok, true)
	if not ok then
		table.insert(failures, string.format("  (%s: %.6f vs %.6f)", name, got, want))
	end
end

local T = NavPlan.T

------------------------------------------------------------------------------------------
-- The switches and the budget.

check("the between-screens prototype is one boolean", type(NavPlan.SCREEN_CHANGE), "boolean")
check("the tab animations are one boolean", type(NavPlan.TAB_FX), "boolean")
check("a change is the 220 ms default", T.change, 0.22)
check("a change is inside the 250 ms maximum", T.change <= 0.25, true)
check("a tab switch is under 260 ms", NavPlan.changeLength("full") < 0.26, true)
check("the cover is the shorter part", T.cover > 0 and T.cover < T.change / 2, true)
check("the pill travels with the screens", T.pill <= T.change, true)
check("the tab's pop is inside the transition", T.pop <= 0.25, true)
check("the pop overshoots a little", T.popPeak > 1 and T.popPeak <= 1.1, true)
check("full length", NavPlan.changeLength("full"), T.change)
near("reveal length is the change without its cover", NavPlan.changeLength("reveal"), T.change - T.cover)
check("reduced length is the short fade", NavPlan.changeLength("reduced"), MotionPlan.T.reducedFade)
check("full swaps after the cover", NavPlan.swapAt("full"), T.cover)
check("reveal swaps at once", NavPlan.swapAt("reveal"), 0)
check("reduced swaps at once", NavPlan.swapAt("reduced"), 0)

------------------------------------------------------------------------------------------
-- Direction and distance.

local ORDER = { "Order", "Topping", "Bake", "Cut" }
check("to a tab further right: from the right", NavPlan.direction(ORDER, "Order", "Bake"), 1)
check("to a tab further left: from the left", NavPlan.direction(ORDER, "Cut", "Topping"), -1)
check("neighbours right", NavPlan.direction(ORDER, "Topping", "Bake"), 1)
check("neighbours left", NavPlan.direction(ORDER, "Topping", "Order"), -1)
check("the same screen: no travel", NavPlan.direction(ORDER, "Bake", "Bake"), 0)
check("an unknown screen: no travel", NavPlan.direction(ORDER, "Shop", "Bake"), 0)
check("no screen before: no travel", NavPlan.direction(ORDER, nil, "Bake"), 0)
check("phone slide (487 px surface) at the floor", NavPlan.slide(487), 20)
check("desktop slide (1459 px surface) at the cap", NavPlan.slide(1459), 44)
check("between: 3% of the width", NavPlan.slide(1000), 30)

-- Whose backdrop picture covers a change. The 3D room (Order in play) has none: going there
-- the picture is the one of the screen being left (Studio check 2026-12-03: the room's flat
-- painting over the room was two rooms at once).
do
	local flat = { Topping = true, Bake = true, Cut = true }
	check("picture: the next screen's own", NavPlan.picture("Topping", "Bake", flat), "Bake")
	check("picture: out of the room, the next screen's own", NavPlan.picture("Order", "Cut", flat), "Cut")
	check("picture: into the room, the screen being left", NavPlan.picture("Cut", "Order", flat), "Cut")
	check("picture: into the room from each screen", NavPlan.picture("Topping", "Order", flat), "Topping")
	check("picture: never the room's own", NavPlan.picture("Bake", "Order", flat) ~= "Order", true)
	check("picture: none when neither screen has one", NavPlan.picture("Order", "Order", flat), nil)
	check("picture: none from nowhere into the room", NavPlan.picture(nil, "Order", flat), nil)
	check("picture: none with no pictures at all", NavPlan.picture("Topping", "Bake", {}), nil)
	-- Without the 3D room (it is not available) Order is a flat screen like the others.
	local all = { Order = true, Topping = true, Bake = true, Cut = true }
	check("picture: a flat Order uses its own", NavPlan.picture("Cut", "Order", all), "Order")
end

-- A chosen tab keeps its colours (Lawson 2026-12-03: "The "Bake" and "Cut" tab icons lose
-- color when selected"): Order, Bake and Cut show the same picture chosen or not, never the
-- pale "selected" one; Make has its own coloured chosen picture.
for _, name in { "Order", "Bake", "Cut" } do
	check(name .. ": chosen, the same picture as not chosen", NavPlan.tabPicture(name, true), NavPlan.tabPicture(name, false))
	check(name .. ": chosen, the picture in colour", NavPlan.tabPicture(name, true), "icon_nav_" .. name:lower() .. "_idle")
end
check("Make: its own coloured chosen picture", NavPlan.tabPicture("Topping", true), "icon_nav_topping_selected")
check("Make: not chosen", NavPlan.tabPicture("Topping", false), "icon_nav_topping_idle")

-- The sounds are over inside their limits whatever the file's length: the click inside the
-- sound style's 35 to 80 ms, the swish with the change.
check("click over within 80 ms", NavPlan.T.clickOver <= 0.08 and NavPlan.T.clickOver >= 0.035, true)
check("swish over with the change", NavPlan.T.swishOver <= NavPlan.T.change, true)
check("the fade is part of the sound", NavPlan.T.soundFade > 0 and NavPlan.T.soundFade < 1, true)

------------------------------------------------------------------------------------------
-- The change: clear, solid at the swap, clear again, the next screen exactly in place.

do
	local c = NavPlan.change(0, "full")
	check("full starts clear", c.veil, 0)
	check("full starts unswapped", c.swapped, false)
	check("full: the old screen has not moved yet", c.leave, 0)
	check("full: the next screen has its whole slide to go", c.enter, 1)
	c = NavPlan.change(T.cover - 1e-6, "full")
	check("full: not swapped before the cover ends", c.swapped, false)
	check("full: nearly solid as the cover ends", c.veil > 0.999, true)
	c = NavPlan.change(T.cover, "full")
	check("full: swapped at the cover's end", c.swapped, true)
	check("full: solid at the swap", c.veil, 1)
	check("full: the next screen starts a full slide away", c.enter, 1)
	c = NavPlan.change(T.change, "full")
	check("full ends clear", c.veil, 0)
	check("full ends with the next screen in place", c.enter, 0)
	check("full ends swapped", c.swapped, true)
	c = NavPlan.change(5, "full")
	check("long after: still clear", c.veil, 0)
	check("long after: still in place", c.enter, 0)
end

-- At 60, 30 and 7 frames a second: the picture only gets more solid until the swap and only
-- clearer after it, the slide only shrinks, and nothing leaves its range.
for _, fps in { 60, 30, 7 } do
	for _, mode in { "full", "reveal", "reduced" } do
		local total = NavPlan.changeLength(mode :: any)
		local t, lastVeil, lastEnter, lastLeave, wasSwapped = 0, -1, 2, -1, false
		local rising, falling, shrinking, leaving, inRange, sticky = true, true, true, true, true, true
		while t < total + 2 / fps do
			local c = NavPlan.change(t, mode :: any)
			inRange = inRange and c.veil >= 0 and c.veil <= 1 and c.enter >= 0 and c.enter <= 1 and c.leave >= 0 and c.leave <= 1
			if c.swapped then
				if wasSwapped then
					falling = falling and c.veil <= lastVeil + 1e-12
				end
				shrinking = shrinking and c.enter <= lastEnter + 1e-12
				lastEnter = c.enter
			else
				sticky = sticky and not wasSwapped
				rising = rising and c.veil >= lastVeil
				leaving = leaving and c.leave >= lastLeave
				lastLeave = c.leave
			end
			lastVeil = c.veil
			wasSwapped = c.swapped
			t += 1 / fps
		end
		local label = string.format("%s at %d fps", mode, fps)
		check(label .. ": values in range", inRange, true)
		check(label .. ": more solid until the swap", rising, true)
		check(label .. ": clearer after it", falling, true)
		check(label .. ": the slide only shrinks", shrinking, true)
		check(label .. ": the old screen only moves away", leaving, true)
		check(label .. ": swapped stays swapped", sticky, true)
		check(label .. ": ends swapped", wasSwapped, true)
		check(label .. ": ends clear", lastVeil, 0)
		check(label .. ": ends in place", lastEnter, 0)
	end
end

do
	local c = NavPlan.change(0, "reveal")
	check("reveal starts swapped", c.swapped, true)
	check("reveal starts solid", c.veil, 1)
	check("reveal starts a full slide away", c.enter, 1)
	c = NavPlan.change(0, "reduced")
	check("reduced starts swapped", c.swapped, true)
	check("reduced starts solid", c.veil, 1)
	check("reduced never slides (start)", c.enter, 0)
	c = NavPlan.change(MotionPlan.T.reducedFade / 2, "reduced")
	near("reduced is a plain even fade", c.veil, 0.5)
	check("reduced never slides (middle)", c.enter, 0)
end

------------------------------------------------------------------------------------------
-- The picture lands on the backdrop: same size and corner as Main's background(), whatever
-- inset the two layers have.

do
	-- 1920 x 1080, the backdrop layer 58 px above the game's (the top bar), tiles art.
	local x, y, w, h = NavPlan.veilRect(1920, 1080, 1920, 1080, 0, 0.5, 0, -58, 1920, 1080, 0, 0)
	check("tiled art: left edge", x, 0)
	check("tiled art: top edge at the viewport's top", y, -58)
	check("tiled art: width", w, 1920)
	check("tiled art: height", h, 1080)
	-- The same with the HUD inside the game's layer (the frame starts 44 px down).
	_, y = NavPlan.veilRect(1920, 1080, 1920, 1080, 0, 0.5, 0, -58, 1920, 1080, 0, 44)
	check("a frame that starts lower: the picture starts higher in it", y, -102)
	-- A 3:2 picture centred on 16:9: it covers the width and loses top and bottom evenly.
	x, y, w, h = NavPlan.veilRect(1920, 1080, 1536, 1024, 0.5, 0.5, 0, -58, 1920, 1080, 0, 0)
	check("3:2 art: width covers", w, 1920)
	check("3:2 art: height overflows", h, 1280)
	check("3:2 art: centred across", x, 0)
	check("3:2 art: centred down", y, -58 - 100)
	-- A phone (667 x 375) whose layers are both pushed in by a notch: the offsets cancel.
	x, y, w, h = NavPlan.veilRect(667, 375, 1920, 1080, 0, 0.5, 44, -58, 623, 375, 44, 0)
	check("notch: the same shift on both layers cancels", x, 0)
	check("notch: cover scale from the viewport", w, 667)
	check("notch: height", h, 376)
	check("notch: centred down", y, -58 + 0.5 * (375 - 376))
end

------------------------------------------------------------------------------------------
-- Order: the paper fills from nothing to all of it; the pencil comes in hidden, writes on the
-- paper and rests.

do
	local o = NavPlan.ORDER
	check("fill: nothing at the start", NavPlan.orderFill(0), 0)
	check("fill: all of it at the end", NavPlan.orderFill(o.length), 1)
	check("fill: done before the pencil rests", o.fillAt + o.fill < o.length, true)
	local last, rising = 0, true
	for i = 0, 100 do
		local f = NavPlan.orderFill(o.length * i / 100)
		rising = rising and f >= last and f >= 0 and f <= 1
		last = f
	end
	check("fill: only rises, inside 0 to 1", rising, true)
	local _, _, _, show = NavPlan.pencil(0)
	check("pencil: hidden at the start", show, 0)
	local keys = o.pencil
	check("pencil: its track ends with the animation", keys[#keys][1], o.length)
	local x, y, turn
	x, y, turn, show = NavPlan.pencil(o.length)
	check("pencil: rest x", x, keys[#keys][2])
	check("pencil: rest y", y, keys[#keys][3])
	check("pencil: rest turn", turn, keys[#keys][4])
	check("pencil: shown at rest", show, 1)
	x, y, turn, show = NavPlan.pencil(o.length + 3)
	check("pencil: stays at rest", x == keys[#keys][2] and y == keys[#keys][3] and show == 1, true)
	local ordered = true
	for i = 2, #keys do
		ordered = ordered and keys[i][1] > keys[i - 1][1]
	end
	check("pencil: keys in time order", ordered, true)
	-- While it writes (from its first to its last stroke) the point stays on the paper: the
	-- paper spans about 0.13 to 0.86 across and 0.04 to 0.95 down the icon.
	local onPaper, shown = true, true
	for i = 0, 50 do
		local t = keys[2][1] + (keys[#keys - 1][1] - keys[2][1]) * i / 50
		x, y, _, show = NavPlan.pencil(t)
		onPaper = onPaper and x >= 0.3 and x <= 0.8 and y >= 0.3 and y <= 0.8
		shown = shown and show == 1
	end
	check("pencil: writes on the paper", onPaper, true)
	check("pencil: fully shown while it writes", shown, true)
	check("pencil: its point is inside its picture", o.tipX >= 0 and o.tipX <= 1 and o.tipY >= 0 and o.tipY <= 1, true)
	check("pencil: at rest it stays over the icon's corner", keys[#keys][2] <= 0.9 and keys[#keys][3] <= 0.9, true)
end

------------------------------------------------------------------------------------------
-- Make: sauce, cheese, then toppings; each lands exactly on its place; all on the dough and
-- clear of the rolling pin (measured on the 128 px icon: dough centre 62, 64, radius 52; the
-- pin's axis from 16, 100 to 116, 20, half as wide as 13 px).

do
	local m = NavPlan.MAKE
	check("four pieces", #m.pieces, 4)
	check("sauce first", string.find(m.pieces[1].art, "sauce") ~= nil, true)
	check("cheese second", string.find(m.pieces[2].art, "cheese") ~= nil, true)
	check("toppings after", string.find(m.pieces[3].art, "topping") ~= nil and string.find(m.pieces[4].art, "topping") ~= nil, true)
	local staggered, onDough, clearOfPin, inTime = true, true, true, true
	for i, piece in m.pieces do
		if i > 1 then
			staggered = staggered and piece.at > m.pieces[i - 1].at
		end
		local px, py, half = piece.x * 128, piece.y * 128, piece.size * 128 / 2
		local fromCentre = math.sqrt((px - 62) ^ 2 + (py - 64) ^ 2)
		onDough = onDough and fromCentre + half <= 52 + 2
		local fromPin = math.abs(80 * px + 100 * py - 11280) / math.sqrt(80 ^ 2 + 100 ^ 2)
		clearOfPin = clearOfPin and fromPin - half >= 13
		inTime = inTime and piece.at + m.fall + m.squash <= m.length + 1e-9
		local up, wide, tall, solid = NavPlan.fall(piece.at - 0.01, piece.at)
		check(piece.art .. ": hidden before it falls", solid, 0)
		up, wide, tall, solid = NavPlan.fall(piece.at, piece.at)
		check(piece.art .. ": starts a full drop up", up, m.drop)
		up, wide, tall, solid = NavPlan.fall(piece.at + m.fall + 1e-6, piece.at)
		check(piece.art .. ": lands on its place", up, 0)
		check(piece.art .. ": solid as it lands", solid, 1)
		check(piece.art .. ": squashed wide as it lands", wide > 1 and tall < 1, true)
		near(piece.art .. ": the squash keeps its size", wide + tall, 2)
		up, wide, tall, solid = NavPlan.fall(m.length, piece.at)
		check(piece.art .. ": rests in place", up == 0 and wide == 1 and tall == 1 and solid == 1, true)
		local falling, last = true, m.drop + 1
		for k = 0, 20 do
			up = NavPlan.fall(piece.at + m.fall * k / 20, piece.at)
			falling = falling and up < last
			last = up
		end
		check(piece.art .. ": only falls", falling, true)
	end
	check("pieces start one after another", staggered, true)
	check("pieces rest on the dough", onDough, true)
	check("pieces rest clear of the rolling pin", clearOfPin, true)
	check("the last piece has settled by the end", inTime, true)
end

------------------------------------------------------------------------------------------
-- Bake: each puff starts and ends unseen, rises all the way and runs through the frames once.

do
	local b = NavPlan.BAKE
	local rise, grown, solid, frame = NavPlan.puff(0)
	check("puff: unseen as it leaves", solid, 0)
	check("puff: starts at the chimney", rise, 0)
	check("puff: first frame", frame, 1)
	rise, grown, solid, frame = NavPlan.puff(1)
	check("puff: gone at the end", solid, 0)
	check("puff: risen all the way", rise, 1)
	check("puff: full size", grown, 1)
	check("puff: last frame", frame, b.frames)
	local frames, seen, peak = true, 0, 0
	for i = 0, 200 do
		_, _, solid, frame = NavPlan.puff(i / 200)
		frames = frames and frame >= seen and frame >= 1 and frame <= b.frames
		seen = frame
		peak = math.max(peak, solid)
		frames = frames and solid >= 0 and solid <= 1
	end
	check("puff: frames only advance, inside 1 to 8", frames, true)
	check("puff: fully there in between", peak, 1)
	check("three puffs", #b.puffs, 3)
	local last, staggered, inTime = -1, true, true
	for _, puff in b.puffs do
		staggered = staggered and puff.at > last
		last = puff.at
		inTime = inTime and puff.at + b.life <= b.length + 1e-9
	end
	check("puffs leave one after another", staggered, true)
	check("the last puff is gone by the end", inTime, true)
	check("smoke leaves from the chimney's top", b.x == 0.5 and b.y < 0.15, true)
end

------------------------------------------------------------------------------------------
-- Cut: the cutter rocks out, swings past upright once and ends upright; the light is over by
-- the end.

do
	local c = NavPlan.CUT
	check("rock: upright at the start", NavPlan.rock(0), 0)
	check("rock: upright at the end", NavPlan.rock(c.rock), 0)
	check("rock: upright after", NavPlan.rock(c.length), 0)
	near("rock: reaches its far end", NavPlan.rock(c.rock * 0.3), c.rockBy)
	local least, most = 0, 0
	for i = 0, 300 do
		local a = NavPlan.rock(c.rock * i / 300)
		least, most = math.min(least, a), math.max(most, a)
	end
	near("rock: never further out than rockBy", least, c.rockBy, 1e-6)
	check("rock: swings past upright once", most > 0 and most <= -c.rockBy * c.rockBack + 1e-6, true)
	check("the streak is over by the end", c.sweepAt + c.sweep <= c.length, true)
	-- The streak of light: nothing before it starts or once it has crossed; it crosses the
	-- blade (0.30 to 0.93 of the picture's width) and never the wooden handle left of it.
	check("glint: nothing before it starts", select(2, NavPlan.glint(0)), 0)
	check("glint: nothing once it has crossed", select(2, NavPlan.glint(c.sweepAt + c.sweep)), 0)
	check("glint: nothing at the end", select(2, NavPlan.glint(c.length)), 0)
	local between, forward, shown, last = true, true, 0, -math.huge
	for i = 1, 299 do
		local at, solid = NavPlan.glint(c.sweepAt + c.sweep * i / 300)
		between = between and at >= c.glintFrom - 1e-9 and at <= c.glintTo + 1e-9
		forward = forward and at >= last
		last = at
		shown = math.max(shown, solid)
	end
	check("glint: stays between its ends", between, true)
	check("glint: only moves forward", forward, true)
	check("glint: is fully shown on the way", shown, 1)
	check("glint: starts at the blade's edge, not on the handle", c.glintFrom - c.glintWide / 2 >= 0.25, true)
	check("glint: has left the blade at the end", c.glintTo - c.glintWide / 2 >= 0.93, true)
	local inTime = true
	for _, tw in c.twinkles do
		inTime = inTime and tw.at + tw.life <= c.length + 1e-9
	end
	check("the twinkles are over by the end", inTime, true)
end

------------------------------------------------------------------------------------------
-- Lengths: every tab has an animation, none outstays a second or so.

for _, name in ORDER do
	local length = NavPlan.length(name)
	check(name .. ": has an animation", length > 0, true)
	check(name .. ": over within 1.1 s", length <= 1.1, true)
end
check("an unknown tab has none", NavPlan.length("Shop"), 0)

------------------------------------------------------------------------------------------
-- Sounds: the tab's click and the screens' swish are recordings that ship inside the client
-- (no upload, no permission), each ends itself with its slot, and the serve payoff's Done
-- stamp is still unchosen. Since the sound overhaul (24 Dec) the sheet is SoundPlan.

for _, slot in { "tab", "screen" } do
	local voice = SoundPlan.VOICE[slot]
	local ids = SoundPlan.SOURCES[voice.src].ids
	check(slot .. ": a list of candidates", type(ids), "table")
	local good = type(ids) == "table" and #ids > 0
	if type(ids) == "table" then
		for _, id in ids do
			good = good and string.sub(id, 1, 18) == "rbxasset://sounds/"
		end
	end
	check(slot .. ": client sounds only", good, true)
	check(slot .. ": has a level", type(voice.gain), "number")
	check(slot .. ": a cue asks for it", SoundPlan.CUES[SoundPlan.HOOK[slot]] ~= nil, true)
end
-- As heard: the recording's measured peak plus the voice's gain (the swoosh is stored 11.6 dB
-- under the click, Sound Lab reading of 24 Dec 2026).
check(
	"the swish is quieter than the click",
	SoundPlan.VOICE.screen.gain + (SoundPlan.SOURCES.swoosh.peak :: number) < SoundPlan.VOICE.tab.gain + (SoundPlan.SOURCES.click.peak :: number),
	true
)
check("the click is no louder than the coin", SoundPlan.VOICE.tab.gain <= SoundPlan.VOICE.clink.gain, true)
check("the click is over within its slot", SoundPlan.VOICE.tab.over, T.clickOver)
check("the swish is over with the change", SoundPlan.VOICE.screen.over, T.swishOver)
-- The clink was chosen on 16 Dec (DECISIONS.md: keep "VC coin clink 1" from the place).
check("clink is chosen", (SoundPlan.SOURCES.coin.ids[1] or "") ~= "", true)
check("stamp still unchosen", #SoundPlan.CUES["receipt.stamp"].layers, 0)

local summary = string.format("nav plan checks: %d passed, %d failed", passed, #failures)
if #failures > 0 then
	error(summary .. "\n" .. table.concat(failures, "\n"))
end
print("  " .. summary)
