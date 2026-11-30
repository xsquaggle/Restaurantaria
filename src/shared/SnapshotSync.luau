--!strict
-- Keeps action replies small (code audit 2026-11-30, item 1). A snapshot used to carry every
-- pizza of the shift in full on every reply, about 10 KB each, served ones included. Now a
-- reply carries a pizza in full only when the client may not have its current version yet;
-- otherwise a stub { id, rev, same = true } that the client fills from its own copy. What the
-- interface receives is unchanged: Remote hands on the filled snapshot.
--
-- Server: each pizza has a revision (ShiftService.touch bumps it on any action that names
-- it). `sent` remembers, per pizza, its revision and the first snapshot version that carried
-- it in full. A stub goes out only when the client says (`seen`, the newest snapshot version
-- it has applied) that it applied that version or a later one. The first applied snapshot at
-- or past that version can't itself be a stub for this revision (a stub needs an earlier such
-- ack), so the client always holds the revision a stub names. Pushes send no `seen` and are
-- always full.
--
-- Client: `remember` keeps a copy of every full pizza from every snapshot that arrives, even
-- one too old to show; `fill` swaps each stub for a copy of the kept pizza, or returns nil if
-- one is missing (never expected), and the caller asks for a full reply next.

local SnapshotSync = {}

export type Sent = { [number]: { rev: number, version: number } }

function SnapshotSync.rev(pizza: any): number
	return pizza.rev or 0
end

-- pizzas: the shift's pizzas in snapshot order. Returns the list to send.
function SnapshotSync.pack(pizzas: { any }, sent: Sent, version: number, seen: number?): { any }
	local out = table.create(#pizzas)
	for i, p in pizzas do
		local rev = SnapshotSync.rev(p)
		local rec = sent[p.id]
		if seen and rec and rec.rev == rev and seen >= rec.version then
			out[i] = { id = p.id, rev = rev, same = true }
		else
			out[i] = p
			if not rec or rec.rev ~= rev then
				sent[p.id] = { rev = rev, version = version }
			end
		end
	end
	return out
end

local function copy(v: any): any
	if type(v) ~= "table" then
		return v
	end
	local t = {}
	for k, x in v do
		t[k] = copy(x)
	end
	return t
end
SnapshotSync.copy = copy

export type Cache = { shifts: { [string]: { [number]: any } } }

function SnapshotSync.newCache(): Cache
	return { shifts = {} }
end

-- Keeps a copy of each full pizza in snap (any age), the newest revision per pizza.
function SnapshotSync.remember(cache: Cache, snap: any)
	if type(snap) ~= "table" or type(snap.pizzas) ~= "table" or snap.shiftId == nil then
		return
	end
	local kept = cache.shifts[snap.shiftId]
	if not kept then
		kept = {}
		cache.shifts[snap.shiftId] = kept
	end
	for _, p in snap.pizzas do
		if not p.same then
			local old = kept[p.id]
			if not old or SnapshotSync.rev(old) <= SnapshotSync.rev(p) then
				kept[p.id] = copy(p)
			end
		end
	end
end

-- snap with every stub replaced by a copy of the kept pizza, or nil when one is missing.
-- Forgets other shifts' pizzas once a snapshot of this shift is filled.
function SnapshotSync.fill(cache: Cache, snap: any): any?
	local kept = cache.shifts[snap.shiftId] or {}
	for i, p in snap.pizzas do
		if p.same then
			local have = kept[p.id]
			if not have or SnapshotSync.rev(have) ~= p.rev then
				return nil
			end
			snap.pizzas[i] = copy(have)
		end
	end
	for id in cache.shifts do
		if id ~= snap.shiftId then
			cache.shifts[id] = nil
		end
	end
	return snap
end

return SnapshotSync
