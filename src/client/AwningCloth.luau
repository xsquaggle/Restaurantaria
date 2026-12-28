--!strict
-- The awning as something that moves: its picture cut into narrow columns, each hung from the bar
-- at its own height, so a sag, a wave or an unfurl runs along the cloth without a step in it. The
-- same one is swept, unfurled, shown on the card and hung back over the window, so there is only
-- ever one awning on screen.
--
-- Art: the APPROVED awning model rendered in Blender (tools/awning): awn_cloth (the fresh
-- fabric), awn_dust (the same cloth neglected), awn_light (its light alone) and awn_parts (the
-- bar, the arms, the cord and a soft silhouette). How it moves is AwningPlan's.
--
-- Every edge is put on a whole pixel here, not by a scale above: a scaled column would leave
-- hairline gaps between itself and the next.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Art = require(ReplicatedStorage.Shared.Art)
local AwningPlan = require(script.Parent.AwningPlan)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)

local AwningCloth = {}

AwningCloth.PICTURES = { "awn_cloth", "awn_dust", "awn_light", "awn_parts" }

local P = AwningPlan.PICTURE
local WHITE = Theme.Colour.white

-- ext: how far out the cloth is; swing: the valance's length; shade: 1 lit, less in a fold.
export type Look = (u: number) -> (number, number, number)
type Column = { u: number, x0: number, x1: number, half: number, canvas: ImageLabel, valance: ImageLabel, dusts: { ImageLabel }, lights: { ImageLabel }, dust: number, light: number, shade: number }
export type Cloth = {
	root: Frame,
	behind: Frame, -- between the arms and the cloth: the cord
	n: number,
	x: number,
	y: number,
	w: number,
	k: number, -- screen px for one px of the picture
	place: (x: number, y: number, w: number) -> (),
	draw: (look: Look) -> (),
	dust: (i: number, alpha: number) -> (),
	light: (f: (u: number) -> number) -> (), -- 0..1 along the cloth
	halo: (n: number) -> (), -- gold light from behind
	shadow: (n: number) -> (), -- its soft shadow on what is behind it
	flash: (n: number) -> (),
	fade: (n: number) -> (), -- 0 all there, 1 gone
	at: (px: number, py: number) -> Vector2, -- a point of the picture on screen
	edge: (u: number) -> number, -- the front edge's y on screen at u, as last drawn
	hem: (u: number) -> number, -- the valance's lowest y there
	along: (x: number) -> number, -- u of a screen x
}

local function image(name: string, parent: Instance, z: number, box: any): ImageLabel
	local made = Ui.new("ImageLabel", { Name = name, BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Stretch, ZIndex = z, Parent = parent })
	Art.apply(made, name)
	made.ImageRectOffset = Vector2.new(box.x, box.y)
	made.ImageRectSize = Vector2.new(box.w, box.h)
	return made
end

function AwningCloth.new(parent: Instance, columns: number, z: number, dusty: boolean): Cloth
	local root = Ui.new("Frame", { Name = "Awning", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = z, Parent = parent })
	local function layer(name: string, at: number): Frame
		return Ui.new("Frame", { Name = name, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = at, Parent = root })
	end
	local C, Q = AwningPlan.CLOTH, AwningPlan.PARTS
	local shade = image("awn_parts", root, 1, Q.glow)
	shade.Name, shade.ImageColor3, shade.ImageTransparency = "Shade", Theme.Light.shadow, 1
	local halo = image("awn_parts", root, 2, Q.glow)
	halo.Name, halo.ImageColor3, halo.ImageTransparency = "Halo", Theme.Light.gold, 1
	local arms = layer("Arms", 3)
	local behind = layer("Behind", 4)
	local canvases = layer("Canvas", 5)
	local valances = layer("Valance", 6)
	local bars = layer("Bar", 7)
	local flash = image("awn_parts", root, 8, Q.glow)
	flash.Name, flash.ImageColor3, flash.ImageTransparency, flash.Visible = "Flash", Theme.Light.flash, 1, false

	local rods, knobs = {}, {}
	local bar = {}
	for i = 1, 2 do
		local a = Q.arm[i]
		rods[i] = image("awn_parts", arms, 1, { x = a.x, y = a.y, w = a.w, h = a.h - Q.armKnob + 10 })
		knobs[i] = image("awn_parts", arms, 2, { x = a.x, y = a.y + a.h - Q.armKnob, w = a.w, h = Q.armKnob })
		bar[i] = image("awn_parts", bars, 1, Q.bar[i])
	end

	local cols: { Column } = {}
	local perHalf = columns / 2
	for i = 1, columns do
		local half = if i <= perHalf then 1 else 2
		local j = if half == 1 then i - 1 else i - 1 - perHalf
		local from = if half == 1 then P.left else P.middle
		local wide = (if half == 1 then P.middle - P.left else P.right - P.middle) / perHalf
		local x0 = from + j * wide
		local canvas = image("awn_cloth", canvases, 1, C.canvas[half])
		local valance = image("awn_cloth", valances, 1, C.valance[half])
		local function over(name: string, order: number): { ImageLabel }
			local out = {}
			for _, pair in { { canvas, C.canvas[half] }, { valance, C.valance[half] } } do
				local made = image(name, pair[1] :: Instance, order, pair[2])
				made.Size = UDim2.fromScale(1, 1)
				table.insert(out, made)
			end
			return out
		end
		local dusts = if dusty then over("awn_dust", 1) else {}
		local lights = over("awn_light", 2)
		for _, l in lights do
			l.ImageColor3 = Theme.Light.spark
			l.Visible = false
			Ui.new("UIGradient", { Parent = l })
		end
		cols[i] = { u = (x0 + wide / 2 - P.left) / (P.right - P.left), x0 = x0, x1 = x0 + wide, half = half, canvas = canvas, valance = valance, dusts = dusts, lights = lights, dust = if dusty then 1 else 0, light = 0, shade = 1 }
	end

	local self: Cloth
	local ox, oy = 0, 0 -- the picture's top left on screen
	local seen: { number } = table.create(columns, P.wall + P.open) -- the front edge per column, picture px
	local hems: { number } = table.create(columns, P.wall + P.open + P.valance)
	local gone = 0

	local function put(gui: GuiObject, x0: number, y0: number, x1: number, y1: number)
		gui.Position = UDim2.fromOffset(x0, y0)
		gui.Size = UDim2.fromOffset(math.max(0, x1 - x0), math.max(0, y1 - y0))
	end
	local function sx(px: number): number
		return math.round(ox + px * self.k)
	end
	local function sy(py: number): number
		return oy + py * self.k
	end

	local function place(x: number, y: number, w: number)
		if x == self.x and y == self.y and w == self.w then
			return
		end
		self.x, self.y, self.w = x, y, w
		self.k = w / P.w
		ox, oy = x - w / 2, y - self.k * P.h / 2
		for _, c in cols do
			local a, b = sx(c.x0), sx(c.x1)
			local k = self.k
			-- The part of the sheet that belongs to these whole pixels.
			local ra = math.clamp((a - ox) / k - C.from[c.half], 0, C.canvas[1].w)
			local rb = math.clamp((b - ox) / k - C.from[c.half], 0, C.canvas[1].w)
			local function cut(label: ImageLabel, box: any)
				label.ImageRectOffset = Vector2.new(box.x + ra, box.y)
				label.ImageRectSize = Vector2.new(rb - ra, box.h)
			end
			cut(c.canvas, C.canvas[c.half])
			cut(c.valance, C.valance[c.half])
			for _, set in { c.dusts, c.lights } do
				if set[1] then
					cut(set[1], C.canvas[c.half])
					cut(set[2], C.valance[c.half])
				end
			end
		end
		for i = 1, 2 do
			local b = Q.bar[i]
			local a = Q.barAt[i]
			-- The halves meet on one pixel; the right one's lap lies under the left's.
			put(bar[i], sx(a), math.round(sy(Q.barTop)), sx(a + b.w), math.round(sy(Q.barTop + b.h)))
		end
		local pad = Q.glowPad
		for _, g in { shade, halo, flash } do
			local down = if g == shade then 34 else 0
			put(g, ox - pad * self.k, sy(-pad + down), ox + (P.w + pad) * self.k, sy(P.h + pad + down))
		end
	end

	local function draw(look: Look)
		local first, last = 1, 1
		for i, c in cols do
			local ext, swing, lit = look(c.u)
			local front = P.wall + P.open * ext
			local a, b = sx(c.x0), sx(c.x1)
			local top = math.round(sy(P.wall))
			local at = math.round(sy(front))
			put(c.canvas, a, top, b, math.round(sy(P.wall + P.canvas * ext)))
			put(c.valance, a, at, b, math.round(sy(front + P.valance * swing)))
			seen[i], hems[i] = front, front + P.valance * swing
			lit = math.floor(lit * 128 + 0.5) / 128
			if lit ~= c.shade then
				c.shade = lit
				-- A fold is warmer as well as darker: grey would turn the cream green.
				local tint = WHITE:Lerp(Theme.Light.fold, (1 - lit) / 0.2)
				c.canvas.ImageColor3 = tint
				c.valance.ImageColor3 = tint
				for _, d in c.dusts do
					d.ImageColor3 = tint
				end
			end
			if i == 1 then
				first = ext
			end
			last = ext
		end
		for i, ext in { first, last } do
			local a = Q.arm[i]
			local x0, x1 = sx(Q.armAt[i]), sx(Q.armAt[i] + a.w)
			local down = P.open * (ext - 1)
			local top = Q.armTop + a.h - Q.armKnob + down
			local from = P.wall + (Q.armTop - P.wall) * math.clamp(ext, 0, 1.2)
			rods[i].Visible = top > from
			put(rods[i], x0, sy(from), x1, sy(top + 10))
			put(knobs[i], x0, sy(top), x1, sy(top + Q.armKnob))
		end
	end

	self = {
		root = root,
		behind = behind,
		n = columns,
		x = -1,
		y = -1,
		w = -1,
		k = 1,
		place = place,
		draw = draw,
		dust = function(i, alpha)
			local c = cols[i]
			if c and c.dust ~= alpha then
				c.dust = alpha
				for _, d in c.dusts do
					d.Visible = alpha > 0
					d.ImageTransparency = 1 - alpha * (1 - gone)
				end
			end
		end,
		light = function(f)
			for _, c in cols do
				-- From one edge of the column to the other, so the light never shows its columns.
				local half = (c.x1 - c.x0) / (P.right - P.left) / 2
				local a, b = math.clamp(f(c.u - half), 0, 1), math.clamp(f(c.u + half), 0, 1)
				local n = a + b
				if n < 0.008 then
					n = 0
				end
				if n > 0 or n ~= c.light then
					c.light = n
					for _, l in c.lights do
						l.Visible = n > 0
						if n > 0 then
							(l:FindFirstChildOfClass("UIGradient") :: UIGradient).Transparency = NumberSequence.new(1 - a, 1 - b)
						end
					end
				end
			end
		end,
		halo = function(n)
			halo.ImageTransparency = 1 - math.clamp(n, 0, 1)
		end,
		shadow = function(n)
			shade.ImageTransparency = 1 - math.clamp(n, 0, 1)
		end,
		flash = function(n)
			flash.Visible = n > 0
			flash.ImageTransparency = 1 - math.clamp(n, 0, 1)
		end,
		fade = function(n)
			gone = n
			for _, c in cols do
				c.canvas.ImageTransparency = n
				c.valance.ImageTransparency = n
				for _, d in c.dusts do
					d.ImageTransparency = 1 - c.dust * (1 - n)
				end
			end
			for i = 1, 2 do
				rods[i].ImageTransparency, knobs[i].ImageTransparency, bar[i].ImageTransparency = n, n, n
			end
		end,
		at = function(px, py)
			return Vector2.new(ox + px * self.k, sy(py))
		end,
		edge = function(u)
			return sy(seen[math.clamp(math.floor(u * columns) + 1, 1, columns)])
		end,
		hem = function(u)
			return sy(hems[math.clamp(math.floor(u * columns) + 1, 1, columns)])
		end,
		along = function(x)
			return ((x - ox) / self.k - P.left) / (P.right - P.left)
		end,
	}
	return self
end

-- A leaf (or a twig, an acorn) of awn_leaves, by its number on the sheet.
function AwningCloth.leaf(parent: Instance, kind: number, px: number, z: number): ImageLabel
	local L = AwningPlan.LEAVES
	local w, h = L.w / L.cols, L.h / L.rows
	local i = (kind - 1) % L.count
	local made = image("awn_leaves", parent, z, { x = (i % L.cols) * w, y = math.floor(i / L.cols) * h, w = w, h = h })
	made.Name = "Leaf"
	made.AnchorPoint = Vector2.new(0.5, 0.5)
	made.Size = UDim2.fromOffset(px * w / h, px)
	made.ImageColor3 = WHITE
	return made
end

-- The cord: a rope from behind the cloth with a turned knob on its end, hanging from (x, y) on
-- screen, `long` px to the knob's top, `turn` degrees from straight.
export type Cord = { set: (x: number, y: number, long: number, turn: number, k: number) -> (), show: (on: boolean) -> (), fade: (n: number) -> (), knob: ImageLabel }
function AwningCloth.cord(parent: Instance): Cord
	local Q = AwningPlan.PARTS
	local rope = image("awn_parts", parent, 1, Q.rope)
	local knob = image("awn_parts", parent, 2, Q.knob)
	for _, g in { rope, knob } do
		g.AnchorPoint = Vector2.new(0.5, 0.5)
	end
	return {
		knob = knob,
		set = function(x, y, long, turn, k)
			local a = math.rad(turn)
			local dx, dy = -math.sin(a), math.cos(a)
			local cut = math.min(Q.rope.h, long / k)
			rope.ImageRectOffset = Vector2.new(Q.rope.x, Q.rope.y + Q.rope.h - cut)
			rope.ImageRectSize = Vector2.new(Q.rope.w, cut)
			rope.Size = UDim2.fromOffset(Q.rope.w * k, long)
			rope.Position = UDim2.fromOffset(x + dx * long / 2, y + dy * long / 2)
			rope.Rotation = turn
			local down = long + Q.knob.h * k * 0.44
			knob.Size = UDim2.fromOffset(Q.knob.w * k, Q.knob.h * k)
			knob.Position = UDim2.fromOffset(x + dx * down, y + dy * down)
			knob.Rotation = turn
		end,
		show = function(on)
			rope.Visible, knob.Visible = on, on
		end,
		fade = function(n)
			rope.ImageTransparency, knob.ImageTransparency = n, n
		end,
	}
end

return AwningCloth
