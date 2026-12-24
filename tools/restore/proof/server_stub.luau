-- PLAY-ONLY PROOF HELPER (never saved into the place). A temporary server Script made during a
-- Studio play session: it hands the proof's files to the client from a file server on this PC
-- (python -m http.server 8765 --bind 127.0.0.1, run in the repo's folder). Gone when Play stops.
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local old = ReplicatedStorage:FindFirstChild("RestoreProofFetch")
if old then
	old:Destroy()
end
local fetch = Instance.new("RemoteFunction")
fetch.Name = "RestoreProofFetch"
fetch.Parent = ReplicatedStorage
fetch.OnServerInvoke = function(_player: Player, path: string)
	local ok, body = pcall(function()
		return HttpService:GetAsync("http://127.0.0.1:8765/" .. path, true)
	end)
	return ok, body
end
