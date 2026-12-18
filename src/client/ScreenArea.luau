--!strict
-- The screen beyond the safe area (device pass, 2026-12-18). On a phone with a notch or a
-- home bar Roblox gives the game the part of the screen that is clear of them, so anything
-- sized to that part stops short: the sky or a brown strip showed at both ends of the screen.
-- Controls and words stay inside the safe area; pictures behind them (backdrops, scrims, the
-- top bar's strip, the rail's plate) reach the glass. This module says how far that is, and
-- where the painted Order room has to lie to fill it. The sums are pure, so the offline
-- checks can measure them for any phone; only `read` asks the engine.
--
-- Everything is in px from the top left of the core UI area (the corner of a ScreenGui with
-- the default insets), the way GuiService:GetInsetArea gives it.

local GuiService = game:GetService("GuiService")

local ScreenArea = {}

export type Box = { x0: number, y0: number, x1: number, y1: number }
-- How far the screen reaches past the game's own area: left, right and bottom past the core UI
-- area (which those three sides share with the device's safe area), top past the safe area.
export type Bleed = { left: number, right: number, top: number, bottom: number }
export type Area = { full: Box, device: Box, core: Box, bleed: Bleed }

function ScreenArea.measure(full: Box, device: Box, core: Box): Area
	return {
		full = full,
		device = device,
		core = core,
		bleed = {
			left = math.max(0, core.x0 - full.x0),
			right = math.max(0, full.x1 - core.x1),
			top = math.max(0, device.y0 - full.y0),
			bottom = math.max(0, full.y1 - core.y1),
		},
	}
end

local function box(insets: Enum.ScreenInsets): Box
	local r = GuiService:GetInsetArea(insets)
	return { x0 = r.Min.X, y0 = r.Min.Y, x1 = r.Max.X, y1 = r.Max.Y }
end

function ScreenArea.read(): Area
	return ScreenArea.measure(box(Enum.ScreenInsets.None), box(Enum.ScreenInsets.DeviceSafeInsets), box(Enum.ScreenInsets.CoreUISafeInsets))
end

-- The area the current layout was built for (Main sets it before building); the cards and the
-- shop read it for their scrims. Nothing outside the safe area until then.
local ZERO: Box = { x0 = 0, y0 = 0, x1 = 0, y1 = 0 }
ScreenArea.current = ScreenArea.measure(ZERO, ZERO, ZERO)

-- A bar or plate whose corners should leave the screen with it: on a side that has any bleed
-- it runs this much further, so its rounded end is past the glass and not floating short of it.
ScreenArea.CORNER = 16
function ScreenArea.past(bleed: number): number
	return if bleed > 0 then bleed + ScreenArea.CORNER else 0
end

-- Sizes a full-screen scrim inside a layer that fills the core UI area so it also covers the
-- sides and the home bar (the top row has its own scrim, in the top bar's gui).
function ScreenArea.coverSides(scrim: GuiObject)
	local b = ScreenArea.current.bleed
	scrim.Position = UDim2.fromOffset(-b.left, 0)
	scrim.Size = UDim2.new(1, b.left + b.right, 1, b.bottom)
end

function ScreenArea.same(a: Area, b: Area): boolean
	for _, name in { "full", "device", "core" } do
		local p, q = (a :: any)[name], (b :: any)[name]
		for _, side in { "x0", "y0", "x1", "y1" } do
			if math.abs(p[side] - q[side]) > 0.5 then
				return false
			end
		end
	end
	return true
end

-- The painted Order room (bg_order) is drawn with a plain partition at its right, where the
-- rail stands: the room itself ends at this share of the picture's width. Measured on the
-- uploaded picture at 1920 x 1080.
ScreenArea.ROOM_SHARE = 0.7126

-- Lays a picture of `artW` x `artH` over `cover` (any units, x to the right and y down) so it
-- fills it with no gap, centred, and so its room ends no earlier than `roomTo` (the rail's
-- left edge): on a wide screen the partition used to stand in view beside the rail. Grows the
-- picture only as far as it must. Returns its left, top, width and height.
function ScreenArea.paintRoom(cover: Box, roomTo: number, artW: number, artH: number, margin: number?): (number, number, number, number)
	local w = math.max(cover.x1 - cover.x0, (cover.y1 - cover.y0) * artW / artH, (roomTo - cover.x0) / ScreenArea.ROOM_SHARE) * (margin or 1)
	local h = w * artH / artW
	local x = (cover.x0 + cover.x1 - w) / 2
	x = math.min(math.max(x, roomTo - ScreenArea.ROOM_SHARE * w), cover.x0)
	return x, (cover.y0 + cover.y1 - h) / 2, w, h
end

-- The end-of-shift cards are laid out in fixed sizes for a laptop-sized window; on a taller
-- screen they are drawn larger by this much, so they do not sit lost in the middle of it.
function ScreenArea.cardScale(height: number): number
	return math.clamp(math.floor(height / 800 * 20 + 0.5) / 20, 1, 1.6)
end

return ScreenArea
