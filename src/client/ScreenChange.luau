--!strict
-- The move between two screens (Lawson 2026-12-03: "a sound and smooth animation that we can
-- test (just as a prototype- will be cut if i deem it too much) between windows"). PROTOTYPE,
-- behind one switch: NavPlan.SCREEN_CHANGE. With it off this module is never played and a tab
-- switch is what it was before.
--
-- How it moves, inside the one transition system (NavPlan.T.change, 220 ms): the screen being
-- left dissolves into the backdrop picture of the next screen, the screens swap underneath
-- (the swap is the unchanged switch, run at that moment), then that picture fades away while
-- the next screen's content slides its last few pixels into place. The screen underneath
-- stays live the whole time: the one being left until the swap, the next one from it.
-- Going to the 3D room, which has no picture, the picture is the backdrop of the screen being
-- left instead (NavPlan.picture): its content dissolves away, then it fades into the room.
--
-- This module is the sequence only: what happens when, exactly once, whatever interrupts it
-- (another tap, a layout rebuild, a long frame). It draws nothing itself; a Stage does
-- (ScreenVeil in the game, a recorder in tests/screen_change_check.luau). NavPlan holds the
-- timing and curves; the Motion driver plays it, so the Studio test clock holds it.

local Motion = require(script.Parent.Motion)
local NavPlan = require(script.Parent.NavPlan)

local ScreenChange = {}

export type Stage = {
	-- Gets the backdrop picture of the screen `picture` ready, in place and clear.
	begin: (picture: string) -> (),
	-- How solid that picture is: 0 clear, 1 solid.
	solid: (picture: string, amount: number) -> (),
	-- Moves a screen's frame `px` sideways from its place (0: exactly in place).
	shift: (frame: any, px: number) -> (),
	-- The change is over: the picture is clear and can be put away.
	done: (picture: string) -> (),
}

export type Play = {
	-- The screen being opened.
	to: string,
	-- The screen whose backdrop picture covers the change (the key it was added under):
	-- NavPlan.picture. nil: no picture, the screens swap and slide without one.
	picture: string?,
	mode: NavPlan.Mode,
	-- 1: the next screen comes from the right, -1 from the left, 0 no slide.
	dir: number,
	-- Pixels the next screen slides.
	slide: number,
	-- The frame of the screen being left, moved a little while it is covered (nil: it stays).
	leaving: any?,
	-- The next screen's frame once the screens have swapped (nil: no slide).
	entering: () -> any?,
	-- Makes the next screen the live one: the switch itself. Runs exactly once.
	swap: () -> (),
}

export type ScreenChange = {
	play: (o: Play) -> (),
	-- Lands a change still playing at once: its swap done, the picture clear, the next screen
	-- exactly in place.
	finish: () -> (),
	-- Drops a change still playing without finishing it (the layout is being rebuilt and its
	-- frames are going). Returns the screen it was heading to if the swap had not happened.
	cancel: () -> string?,
	-- The screen a change still playing is heading to, before its swap (nil otherwise).
	heading: () -> string?,
}

function ScreenChange.new(stage: Stage): ScreenChange
	local key = {}
	local current: any = nil
	local self = {} :: ScreenChange

	function self.play(o: Play)
		self.finish()
		local total = NavPlan.changeLength(o.mode)
		local run = { o = o, swapped = false, entering = nil :: any }
		local picture = o.picture
		current = run
		if picture then
			stage.begin(picture)
		end
		local function swap()
			if run.swapped then
				return
			end
			run.swapped = true
			if o.leaving then
				stage.shift(o.leaving, 0)
			end
			o.swap()
			-- The swap itself may have started another change: this one is over then.
			if current == run then
				run.entering = o.entering()
			end
		end
		Motion.run(key, total, function(p: number)
			if current ~= run then
				return
			end
			local c = NavPlan.change(p * total, o.mode)
			if c.swapped then
				swap()
				if current ~= run then
					return
				end
			end
			if picture then
				stage.solid(picture, c.veil)
			end
			if not run.swapped then
				if o.leaving then
					stage.shift(o.leaving, -o.dir * o.slide * NavPlan.T.leaveShare * c.leave)
				end
			elseif run.entering then
				stage.shift(run.entering, o.dir * o.slide * c.enter)
			end
		end, function()
			if current == run then
				current = nil
				if picture then
					stage.done(picture)
				end
			end
		end)
	end

	function self.finish()
		if current then
			-- The last step swaps if it has not yet, clears the picture and rests the screen.
			Motion.stop(key, true)
		end
	end

	function self.cancel(): string?
		local run = current
		if not run then
			return nil
		end
		current = nil
		Motion.stop(key, false)
		return if run.swapped then nil else run.o.to
	end

	function self.heading(): string?
		local run = current
		return if run and not run.swapped then run.o.to else nil
	end

	return self
end

return ScreenChange
