--!strict
-- The shop's stars (roadmap version 2, section 2; CONTENT.md section 6): a short list of goals
-- shown up front, and a star when all of them are met. Worked out from the save alone, so
-- nothing about stars is stored and no star can be lost: the server sends the few counts and
-- the client shows this.
--
-- Goals never need Robux, luck, pets or playing friends (Lawson, 22 Oct). EVERY NUMBER IS A
-- PLAYTEST PROPOSAL. Stars 3 to 5 need systems that are not built (medals, regulars, reviews),
-- so the list stops at star 2 for now. Star 2's "patch the roof" waits for the worn room to be
-- switched on (the painted room has no leak to patch); "buy 3 things" stands in its place.

local Goals = {}

export type Stats = { days: number, pizzas: number, level: number, upgrades: { [string]: boolean } }
export type Goal = { text: string, need: number, have: (Stats) -> number }
export type Star = { name: string, goals: { Goal } }

local function bought(s: Stats): number
	local n = 0
	for _, owned in s.upgrades do
		if owned then
			n += 1
		end
	end
	return n
end

-- The star row always shows this many places.
Goals.MAX = 5
Goals.Stars = {
	{ name = "Open again", goals = {
		{ text = "Finish your first day", need = 1, have = function(s: Stats): number return s.days end },
	} },
	{ name = "Not falling apart", goals = {
		{ text = "Serve 15 pizzas", need = 15, have = function(s: Stats): number return s.pizzas end },
		{ text = "Fix the second oven", need = 1, have = function(s: Stats): number return if s.upgrades.secondOven then 1 else 0 end },
		{ text = "Buy 3 things for the shop", need = 3, have = bought },
		{ text = "Reach level 3", need = 3, have = function(s: Stats): number return s.level end },
	} },
} :: { Star }

export type Line = { text: string, have: number, need: number, done: boolean }
-- stars: earned so far (a star counts only with every star before it). next: the star being
-- worked on, nil when every star in the list is earned.
export type Progress = { stars: number, next: { star: number, name: string, lines: { Line } }? }

function Goals.progress(s: Stats): Progress
	for i, star in Goals.Stars do
		local lines, done = {}, true
		for _, g in star.goals do
			local have = math.clamp(g.have(s), 0, g.need)
			local met = have >= g.need
			done = done and met
			table.insert(lines, { text = g.text, have = have, need = g.need, done = met })
		end
		if not done then
			return { stars = i - 1, next = { star = i, name = star.name, lines = lines } }
		end
	end
	return { stars = #Goals.Stars, next = nil }
end

-- The counts a snapshot carries (ShiftService.snapshot).
function Goals.fromSnapshot(snap: any): Stats
	local profile, progress = snap.profile or {}, snap.progress or {}
	return {
		days = profile.shiftsCompleted or 0,
		pizzas = progress.served or 0,
		level = progress.level or 1,
		upgrades = progress.upgrades or {},
	}
end

return Goals
