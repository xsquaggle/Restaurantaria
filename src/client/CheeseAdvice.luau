--!strict
-- The cheese's words, read from the picture (Astra's QA of the Batch 1 build, 2026-12-01):
--  * during Make, specific coverage guidance while more cheese can still go on;
--  * on the result card, the bare-spot line only when the served pizza shows a visible miss,
--    and a preparation line when it looks fully covered (the clean pass: Cheese 88, card 93%).
-- Presentation only: it reads the same shared map the pizza is drawn from (CheeseMap.look) and
-- never changes a grade, coins or XP. Every line here is a proposal for Lawson.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local CheeseMap = require(Shared.CheeseMap)
local Config = require(Shared.Config)

local CheeseAdvice = {}

CheeseAdvice.BARE_RESULT = "Spread cheese over the bare spots"
-- Shortened on 23 Dec 2026 (Astra's reply 28: "I would shorten its advice"; "raw" added nothing).
CheeseAdvice.EVEN_RESULT = "Next time, spread the cheese more evenly."
CheeseAdvice.EVEN_MAKE = "Spread the cheese more evenly: shake between the clumps"
CheeseAdvice.BARE_MAKE = "Bare patch %s: shake cheese there"

-- A miss shows on the finished pizza when the baked base keeps a broad bare region inside the
-- rim, or covers less than the good share there (the measures that make the base "patchy").
function CheeseAdvice.visibleMiss(look: CheeseMap.Look): boolean
	return look.broadMiss >= CheeseMap.BROAD_MISS or look.baseCoverage < CheeseMap.GOOD_COVERAGE
end

-- The look of a pinch list; the last one is kept, so a refresh with the same pinches costs
-- nothing (a look costs about 16 ms in Studio).
local lastKey: string? = nil
local lastLook: CheeseMap.Look? = nil
function CheeseAdvice.look(pinches: { CheeseMap.Vec }): CheeseMap.Look
	local parts = table.create(#pinches)
	for i, p in pinches do
		parts[i] = string.format("%.4f,%.4f", p.x, p.y)
	end
	local key = table.concat(parts, "|")
	if key ~= lastKey or not lastLook then
		lastKey = key
		lastLook = CheeseMap.look(CheeseMap.build(pinches))
	end
	return lastLook :: CheeseMap.Look
end

-- The centre (dough-local) of the baked base's largest bare region inside the rim, or nil.
local function largestBareCentre(look: CheeseMap.Look): (number?, number?)
	local G, H = CheeseMap.G, CheeseMap.GRID_STEP
	local seen: { [number]: boolean } = {}
	local best, bx, by = 0, 0, 0
	for gx = -G, G do
		for gy = -G, G do
			local i = CheeseMap.index(gx, gy)
			if CheeseMap.inner[i] and look.base[i] < 0 and not seen[i] then
				seen[i] = true
				local stack = { { gx, gy } }
				local n, sx, sy = 0, 0, 0
				while #stack > 0 do
					local c = table.remove(stack) :: { number }
					n += 1
					sx += c[1]
					sy += c[2]
					for _, d in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
						local x, y = c[1] + d[1], c[2] + d[2]
						if x >= -G and x <= G and y >= -G and y <= G then
							local j = CheeseMap.index(x, y)
							if CheeseMap.inner[j] and look.base[j] < 0 and not seen[j] then
								seen[j] = true
								table.insert(stack, { x, y })
							end
						end
					end
				end
				if n > best then
					best, bx, by = n, sx / n * H, sy / n * H
				end
			end
		end
	end
	if best == 0 then
		return nil, nil
	end
	return bx, by
end

-- Where a dough-local point lies as the player sees it: the dough's own shape S turns and
-- stretches it (PrepGeometry.screenOf), and screen y points down.
local WORDS = { "on the right", "at the top right", "at the top", "at the top left", "on the left", "at the bottom left", "at the bottom", "at the bottom right" }
function CheeseAdvice.where(S: any, x: number, y: number): string
	local sx, sy = S.a * x + S.b * y, S.c * x + S.d * y
	if sx * sx + sy * sy < 0.2 * 0.2 then
		return "in the middle"
	end
	local angle = math.deg(math.atan2(-sy, sx))
	return WORDS[math.floor(((angle + 22.5) % 360) / 45) + 1]
end

-- During Make: what the coverage needs while the player can still add cheese, or nil (too
-- little cheese down to judge yet, or nothing to fix). S: the dough's shape (MakeDough.shape).
function CheeseAdvice.makeLine(pinches: { CheeseMap.Vec }, S: any): string?
	local inside = 0
	for _, p in pinches do
		if p.x * p.x + p.y * p.y <= CheeseMap.EDIBLE * CheeseMap.EDIBLE then
			inside += 1
		end
	end
	if inside < Config.Cheese.fewBelow then
		return nil
	end
	local look = CheeseAdvice.look(pinches)
	if CheeseAdvice.visibleMiss(look) then
		local x, y = largestBareCentre(look)
		if x and y then
			return string.format(CheeseAdvice.BARE_MAKE, CheeseAdvice.where(S, x, y))
		end
	end
	if look.measure.coverage < Config.Cheese.bunchedBelow then
		return CheeseAdvice.EVEN_MAKE
	end
	return nil
end

-- The result card's cheese line for the served pizza (replaces ResultLines' cheese group line).
function CheeseAdvice.resultLine(look: CheeseMap.Look): string
	return if CheeseAdvice.visibleMiss(look) then CheeseAdvice.BARE_RESULT else CheeseAdvice.EVEN_RESULT
end

return CheeseAdvice
