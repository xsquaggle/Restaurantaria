--!strict
-- What a served pizza's cuts did wrong, in one line for the grade card and the receipt (Lawson,
-- 28 Dec 2026: "Could the cut result explain what went wrong, such as bad cuts, rather than only
-- showing the score? My cut score was 61; I don't know exactly what caused it."). The server
-- already named each fault that cost points (Scoring.cut's notes); the card only ever showed one
-- note for the whole order, so a cut's reason was hidden whenever another station cost more.
-- Words only: the score, the faults and what each one cost are the server's (detail.faults, the
-- costliest first). Every wording is a proposal for Lawson.

local CutAdvice = {}

CutAdvice.LEAD = "Cut: "
-- The picture before the line: the Cut tab's own.
CutAdvice.ICON = "icon_nav_cut_idle"
-- At most this many faults are named (CutAdvice.ranked): the card is read in passing.
CutAdvice.MOST = 2

export type Fault = { kind: string, count: number, cost: number, of: number? }

local function cuts(n: number, one: string, many: string): string
	return if n == 1 then one else string.format(many, n)
end

-- One fault in a few words. `alone`: it is the only one named, so it may take a longer form. A
-- count of 0: every cut was a little out and none by enough to be called so by itself.
function CutAdvice.words(fault: Fault, alone: boolean): string?
	local n = fault.count
	if fault.kind == "count" then
		return string.format("%d cut%s made, %d needed", n, if n == 1 then "" else "s", fault.of or 0)
	elseif fault.kind == "centre" then
		return cuts(n, "1 cut missed the middle", "%d cuts missed the middle")
	elseif fault.kind == "uneven" then
		return if alone then "the slices came out uneven" else "uneven slices"
	elseif fault.kind == "wobble" then
		if n == 0 then
			return "cuts a little wobbly"
		end
		return cuts(n, "1 wobbly cut", "%d wobbly cuts")
	elseif fault.kind == "short" then
		if n == 0 then
			return "cuts a little short of the crust"
		end
		if alone then
			return cuts(n, "1 cut stopped short of the crust", "%d cuts stopped short of the crust")
		end
		return cuts(n, "1 cut stopped short", "%d cuts stopped short")
	end
	return nil
end

-- The faults in the order they are said: a wrong number of cuts before anything else, however
-- little it cost (it is the first thing the guest says, and the plainest to put right), then
-- the server's order, the costliest first.
function CutAdvice.ranked(cut: any): { Fault }
	local faults: { Fault } = if type(cut.detail) == "table" and type(cut.detail.faults) == "table" then cut.detail.faults else {}
	local out: { Fault } = {}
	for _, fault in faults do
		if fault.kind == "count" then
			table.insert(out, 1, fault)
		else
			table.insert(out, fault)
		end
	end
	return out
end

-- The first of them as a tag beside the score, short enough for a phone's receipt row.
function CutAdvice.tag(cut: any): string?
	if type(cut) ~= "table" then
		return nil
	end
	local fault = CutAdvice.ranked(cut)[1]
	if not fault then
		return if type(cut.notes) == "table" and cut.notes[1] then "not cut" else nil
	end
	local n = fault.count
	if fault.kind == "count" then
		return string.format("%d of %d cuts", n, fault.of or 0)
	elseif fault.kind == "centre" then
		return string.format("%d off centre", n)
	elseif fault.kind == "short" then
		return if n == 0 then "a little short" else string.format("%d cut short", n)
	end
	return CutAdvice.words(fault, false)
end

-- The line for a cut's grade ({ score, notes, detail }), naming up to `most` faults; nil when
-- nothing cost enough to name. A pizza served whole says so.
function CutAdvice.line(cut: any, most: number?): string?
	if type(cut) ~= "table" then
		return nil
	end
	local faults = CutAdvice.ranked(cut)
	local named = math.min(#faults, most or CutAdvice.MOST)
	local said = {}
	for i = 1, named do
		local words = CutAdvice.words(faults[i], named == 1)
		if words then
			table.insert(said, words)
		end
	end
	if #said > 0 then
		return CutAdvice.LEAD .. table.concat(said, ", ")
	end
	local note = if type(cut.notes) == "table" then cut.notes[1] else nil
	if type(note) ~= "string" then
		return nil
	end
	return CutAdvice.LEAD .. string.lower(string.sub(note, 1, 1)) .. string.sub(note, 2)
end

return CutAdvice
