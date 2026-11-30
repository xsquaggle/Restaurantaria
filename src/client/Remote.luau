--!strict
-- Client side of the action channel. Calls are async so a pending request never freezes the
-- interface; callers mark the one order as pending instead.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)
local SnapshotSync = require(ReplicatedStorage.Shared.SnapshotSync)

local folder = Net.folder()
local actionRemote = folder:WaitForChild(Net.ACTION) :: RemoteFunction
local stateRemote = folder:WaitForChild(Net.STATE) :: RemoteEvent

local Remote = {}
Remote.seq = 0
Remote.onSnapshot = nil :: ((any) -> ())?
Remote.onRejected = nil :: ((string, string) -> ())?

-- Replies carry stubs for pizzas this client already holds (SnapshotSync); they are filled
-- here, so onSnapshot always gets whole snapshots, as before.
local cache = SnapshotSync.newCache()
-- The newest snapshot version handed on (onSnapshot drops older ones the same way).
local applied = 0
-- Set when a stub could not be filled: the next request asks for a full reply.
local resync = false

local function receive(snapshot: any)
	SnapshotSync.remember(cache, snapshot)
	if not Remote.onSnapshot or snapshot.version <= applied then
		return
	end
	local whole = SnapshotSync.fill(cache, snapshot)
	if not whole then
		resync = true
		return
	end
	applied = snapshot.version
	resync = false
	Remote.onSnapshot(whole)
end

function Remote.send(action: string, args: { [string]: any }, done: ((boolean, string?) -> ())?)
	Remote.seq += 1
	local seq = Remote.seq
	task.spawn(function()
		-- A failed call (the server errored, or the connection dropped) counts as a refusal, so
		-- the caller's done still clears its pending state and the button works again instead
		-- of showing "Sending..." for good (code audit 2026-11-30 item 6).
		local called, ok, reason, snapshot = pcall(actionRemote.InvokeServer, actionRemote, seq, action, args, if resync then nil else applied)
		if not called then
			warn("[Restaurantaria] " .. action .. " failed: " .. tostring(ok))
			ok, reason, snapshot = false, "request failed", nil
		end
		if snapshot then
			receive(snapshot)
		end
		if not ok and Remote.onRejected then
			Remote.onRejected(action, reason or "rejected")
		end
		if done then
			done(ok, reason)
		end
	end)
end

stateRemote.OnClientEvent:Connect(function(snapshot)
	if snapshot then
		receive(snapshot)
	end
end)

return Remote
