--!strict
-- What the move between two screens draws (ScreenChange's Stage; prototype, see there): one
-- screen's backdrop picture over the stations, faded in and out, and the screens' frames
-- slid a few pixels. A station's backdrop is delivered art; only its opacity is animated here
-- (as with Astra's scrim). No station is looked inside, so nothing a station animates itself
-- can be disturbed, and the picture never takes input.
--
-- The picture has to lie exactly on the real backdrop, which lives in another ScreenGui (the
-- full-viewport one behind the game). It is placed from the two layers' AbsolutePosition, so
-- whatever inset the engine gives either of them cancels out. Studio check 2026-12-03 (motion
-- clock held mid-change, 1680 x 605): Make and Cut half a pixel off, Bake none.
--
-- Only screens whose backdrop is a flat picture get one here. The 3D room is not a picture:
-- Main leaves it out and NavPlan.picture chooses the other screen's.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Art = require(ReplicatedStorage.Shared.Art)
local Assets = require(ReplicatedStorage.Shared.Assets)
local NavPlan = require(script.Parent.NavPlan)
local ScreenChange = require(script.Parent.ScreenChange)
local Ui = require(script.Parent.Ui)

local ScreenVeil = {}

type Veil = { holder: Frame, tiles: { ImageLabel }, names: { string }, meta: any, kept: boolean }

export type ScreenVeil = {
	-- The backdrop `art` (Assets.Meta.backgrounds) as the picture of the screen `name`.
	-- False when there is no such backdrop (the screen then has no picture).
	add: (name: string, art: string) -> boolean,
	stage: ScreenChange.Stage,
}

-- `clip`: the frame the picture is drawn in, above the stations and under the rail, hint
-- strip and tab bar. `layer`: a frame filling a ScreenGui set up like the backdrop's (the whole
-- screen, no insets), which gives the backdrop layer's place and size on screen.
function ScreenVeil.new(clip: Frame, layer: GuiObject): ScreenVeil
	local veils: { [string]: Veil } = {}

	local function add(name: string, art: string): boolean
		local meta = Assets.Meta.backgrounds[art]
		if not meta then
			return false
		end
		local holder = Ui.new("Frame", { Name = name, BackgroundTransparency = 1, Parent = clip })
		local tiles: { ImageLabel } = {}
		local names: { string } = {}
		local uploaded = true
		-- Cut into the same tiles as the backdrop itself (Main's background()).
		for r = 0, meta.rows - 1 do
			for c = 0, meta.cols - 1 do
				local tileName = if meta.cols * meta.rows == 1 then art else string.format("%s_%d", art, r * meta.cols + c + 1)
				table.insert(names, tileName)
				uploaded = uploaded and Assets.get(tileName) ~= nil
				table.insert(
					tiles,
					Ui.new("ImageLabel", {
						BackgroundTransparency = 1,
						Position = UDim2.fromScale(c / meta.cols, r / meta.rows),
						-- One extra pixel hides seams between tiles, as on the backdrop.
						Size = UDim2.new(1 / meta.cols, 1, 1 / meta.rows, 1),
						ImageTransparency = 1,
						Parent = holder,
					})
				)
			end
		end
		-- Uploaded art stays on its (clear) tiles, so the picture is there on the first frame.
		-- Studio-only dev art is put on only while a change plays: four full-screen backdrops
		-- at once overrun its memory budget.
		if uploaded then
			for i, tile in tiles do
				Art.apply(tile, names[i])
			end
			Art.preload(names)
		end
		veils[name] = { holder = holder, tiles = tiles, names = names, meta = meta, kept = uploaded }
		return true
	end

	local stage: ScreenChange.Stage = {
		begin = function(picture: string)
			local veil = veils[picture]
			if not veil then
				return
			end
			-- The same sizing as the backdrop (the whole screen), laid on the backdrop layer's own
			-- place.
			local view = layer.AbsoluteSize
			local align: Vector2 = veil.meta.align or Vector2.new(0, 0.5)
			local at, size, corner = layer.AbsolutePosition, layer.AbsoluteSize, clip.AbsolutePosition
			local x, y, w, h =
				NavPlan.veilRect(view.X, view.Y, veil.meta.width, veil.meta.height, align.X, align.Y, at.X, at.Y, size.X, size.Y, corner.X, corner.Y)
			-- A backdrop drawn larger than the cover (its zoom, set by its station) keeps its
			-- aligned corner.
			local zoom = (veil.meta :: any).zoom or 1
			if zoom ~= 1 then
				local w2, h2 = math.ceil(w * zoom), math.ceil(h * zoom)
				x += align.X * (w - w2)
				y += align.Y * (h - h2)
				w, h = w2, h2
			end
			veil.holder.Position = UDim2.fromOffset(x, y)
			veil.holder.Size = UDim2.fromOffset(w, h)
			if not veil.kept then
				for i, tile in veil.tiles do
					Art.apply(tile, veil.names[i])
				end
			end
		end,
		solid = function(picture: string, amount: number)
			local veil = veils[picture]
			if veil then
				for _, tile in veil.tiles do
					tile.ImageTransparency = 1 - amount
				end
			end
		end,
		shift = function(frame: any, px: number)
			(frame :: GuiObject).Position = UDim2.fromOffset(px, 0)
		end,
		done = function(picture: string)
			local veil = veils[picture]
			if veil then
				for _, tile in veil.tiles do
					tile.ImageTransparency = 1
					if not veil.kept then
						Art.release(tile)
					end
				end
			end
		end,
	}

	return { add = add, stage = stage }
end

return ScreenVeil
