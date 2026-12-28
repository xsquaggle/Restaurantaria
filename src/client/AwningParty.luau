--!strict
-- What celebrates behind the Awning Restored card (Lawson, 28 Dec 2026: "a burst of colorful
-- confetti synced to its arrival. Let the confetti fan out and drift down while a bubbly background
-- gently moves and pulses behind the card"). One burst of paper from behind the card on the frame
-- it reaches its size, and round bubbles that spring out with it, bob in place and breathe: a slow
-- wave that runs outward from the card, and a stronger one whenever the card asks (`pulse`).
--
-- Where everything is comes from AwningPlan.PARTY and its functions; this only draws it, from one
-- `step`, so a tap that hurries the card on leaves the paper falling.
--
-- Art: Astra's confetti atlas (fx_confetti_atlas) and, for the bubbles, fx_party_bubbles, asked of
-- Astra. Until it is uploaded they are her soap bubble (rst_bubble) tinted from inside.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Art = require(ReplicatedStorage.Shared.Art)
local AwningPlan = require(script.Parent.AwningPlan)
local Motion = require(script.Parent.Motion)
local Shine = require(script.Parent.Shine)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)

local AwningParty = {}

AwningParty.PICTURES = { "fx_confetti_atlas", "fx_party_bubbles", "rst_bubble", "fx_oven_glow", "fx_select_ring", "fx_sparkle" }

export type Party = {
	burst: () -> (), -- the card has just reached its size: paper and bubbles come out from behind it
	pulse: (strength: number) -> (), -- a beat of the card, felt in the bubbles
	step: (now: number) -> (),
	pop: (at: Vector2) -> boolean, -- a finger on a bubble
	fade: (n: number) -> (), -- 0 as it is, 1 gone
}

local MIDDLE = Vector2.new(0.5, 0.5)
local WHITE = Theme.Colour.white

function AwningParty.new(parent: GuiObject, L: AwningPlan.CardLayout, view: Vector2, inset: number, reduced: boolean): Party
	local P = AwningPlan.PARTY
	local gone = 0

	-- ---------------------------------------------------------------- the bubbles
	type Bubble = { spot: AwningPlan.Bubble, gui: GuiObject, scale: UIScale, parts: { { gui: GuiObject, rest: number, prop: string } }, poppedAt: number, x: number, y: number, size: number }
	local air = Ui.new("Frame", { Name = "Bubbles", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 3, Visible = false, Parent = parent })
	local sheet = Art.has("fx_party_bubbles")
	local bubbles: { Bubble } = {}
	for i, spot in AwningPlan.bubbles(L, view.X, view.Y, inset) do
		local px = math.round(spot.r * 2)
		local gui = Ui.new("Frame", { Name = "Bubble", BackgroundTransparency = 1, AnchorPoint = MIDDLE, Position = UDim2.fromOffset(spot.x, spot.y), Size = UDim2.fromOffset(px, px), ZIndex = 3, Parent = air })
		local parts = {}
		local function part(name: string, share: number, colour: Color3, rest: number): ImageLabel
			local made = Ui.new("ImageLabel", { Name = name, BackgroundTransparency = 1, AnchorPoint = MIDDLE, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(share, share), ImageColor3 = colour, ImageTransparency = rest, ZIndex = 3, Parent = gui })
			Art.apply(made, name)
			table.insert(parts, { gui = made, rest = rest, prop = "ImageTransparency" })
			return made
		end
		if sheet then
			local ball = part("fx_party_bubbles", 1, WHITE, P.clear + 0.1 * spot.far)
			local S = AwningPlan.BUBBLES
			ball.ImageRectSize = Vector2.new(S.cell, S.cell)
			ball.ImageRectOffset = Vector2.new((spot.kind - 1) % S.cols * S.cell, (spot.kind - 1) // S.cols * S.cell)
		else
			-- The oven's glow round them read as heat: the colour stays inside the skin.
			local tint = Ui.new("Frame", { Name = "Tint", BackgroundColor3 = Theme.Party[spot.kind], BackgroundTransparency = 0.62, BorderSizePixel = 0, AnchorPoint = MIDDLE, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.93, 0.93), ZIndex = 3, Parent = gui })
			Ui.round().Parent = tint
			table.insert(parts, { gui = tint, rest = 0.62, prop = "BackgroundTransparency" })
			part("rst_bubble", 1, WHITE, 0.05)
		end
		bubbles[i] = { spot = spot, gui = gui, scale = Motion.scale(gui), parts = parts, poppedAt = -10, x = spot.x, y = spot.y, size = 1 }
	end

	-- ---------------------------------------------------------------- the paper
	type Paper = { throw: AwningPlan.Paper, gui: ImageLabel }
	local papers: { Paper } = {}
	local burstAt: number? = nil
	local pulseAt, pulseBy = -10, 0
	local function throw()
		if reduced or not Art.has("fx_confetti_atlas") then
			return
		end
		for _, t in AwningPlan.confetti(L, view.X, view.Y, inset) do
			local gui = Ui.new("ImageLabel", { Name = "Paper", BackgroundTransparency = 1, AnchorPoint = MIDDLE, Size = UDim2.fromOffset(t.size, t.size), Visible = false, ZIndex = if t.front then 10 else 4, Parent = parent })
			Art.apply(gui, "fx_confetti_atlas")
			local cell = P.cell
			gui.ImageRectSize = Vector2.new(cell, cell)
			gui.ImageRectOffset = Vector2.new((t.piece - 1) % 4 * cell, (t.piece - 1) // 4 * cell)
			table.insert(papers, { throw = t, gui = gui })
		end
	end

	local function step(now: number)
		if not burstAt then
			return
		end
		local t = now - burstAt
		for _, b in bubbles do
			local s = b.spot
			local size, x, y
			if reduced then
				size, x, y = 1, s.x, s.y
			else
				size, x, y = AwningPlan.bubbleAt(s, t, now, now - pulseAt, pulseBy, L)
			end
			local since = now - b.poppedAt
			if since < P.back then
				size = 0
			elseif since < P.back + 1 then
				size *= AwningPlan.grow(since - P.back)
			end
			b.x, b.y, b.size = x, y, size
			b.gui.Visible = size > 0.02
			b.gui.Position = UDim2.fromOffset(x, y)
			b.scale.Scale = math.max(0.02, size)
		end
		for i = #papers, 1, -1 do
			local p = papers[i]
			local f = AwningPlan.paperAt(p.throw, t, L)
			if not f then
				p.gui:Destroy()
				table.remove(papers, i)
			else
				local g = p.gui
				g.Visible = true
				g.Position = UDim2.fromOffset(f.x, f.y)
				g.Rotation = f.turn
				-- End over end: it narrows, and darkens as it turns its edge.
				-- In the end it shrinks away: a faded one was a smudge on whatever it hung over.
				local px = p.throw.size * f.scale * (1 - f.fade)
				g.Size = UDim2.fromOffset(px * f.face, px)
				g.ImageColor3 = WHITE:Lerp(Theme.Light.shadow, (1 - f.face) * 0.28 + (if p.throw.front then 0 else 0.05))
				g.ImageTransparency = gone
			end
		end
	end

	return {
		burst = function()
			if burstAt then
				return
			end
			burstAt = Motion.now()
			air.Visible = true
			throw()
			step(Motion.now())
		end,
		pulse = function(strength)
			pulseAt, pulseBy = Motion.now(), strength
		end,
		step = step,
		pop = function(at)
			if not burstAt or reduced then
				return false
			end
			for i = #bubbles, 1, -1 do
				local b = bubbles[i]
				if b.size > 0.5 and (Vector2.new(b.x, b.y) - at).Magnitude <= math.max(24, b.spot.r * b.size) then
					b.poppedAt = Motion.now()
					local where = UDim2.fromOffset(b.x, b.y)
					local px = b.spot.r * 2
					Shine.ring(nil, air, { at = where, from = px * 0.8, to = px * 1.5, life = 0.3, colour = WHITE, peak = 0.3, z = 4 })
					Shine.twinkle(nil, air, { at = where, size = math.clamp(px * 0.7, 24, 90), colour = WHITE, halo = Shine.GOLD, z = 4, life = 0.4 })
					return true
				end
			end
			return false
		end,
		fade = function(n)
			gone = n
			for _, b in bubbles do
				for _, p in b.parts do
					(p.gui :: any)[p.prop] = 1 - (1 - p.rest) * (1 - n)
				end
			end
		end,
	}
end

return AwningParty
