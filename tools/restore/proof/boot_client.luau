-- PLAY-ONLY PROOF HELPER: sent as one execute_luau call to the CLIENT of a running Studio play
-- session. It fetches the restoration's modules through the server stub and stands them beside
-- the game's own client modules, in the running game only. Nothing is written to the place.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local fetch = ReplicatedStorage:WaitForChild("RestoreProofFetch", 5)
local client = Players.LocalPlayer:WaitForChild("PlayerScripts"):WaitForChild("Client")
local report = {}
local function put(parent: Instance, name: string, path: string, class: string?)
	local ok, source = fetch:InvokeServer(path)
	assert(ok, "fetch " .. path .. ": " .. tostring(source))
	local old = parent:FindFirstChild(name)
	if old then
		old:Destroy()
	end
	local made = Instance.new(class or "ModuleScript")
	made.Name = name
	made.Source = source
	made.Parent = parent
	table.insert(report, name .. " " .. #source)
end
local control = ReplicatedStorage:FindFirstChild("RestoreProof")
if control then
	pcall(function()
		control:Invoke("stop")
	end)
end
put(ReplicatedStorage.Shared, "RestorePaintData", "src/shared/RestorePaintData.luau")
for _, name in { "RestorePlan", "RestorePaint", "RestoreKit", "CounterRestore" } do
	put(client, name, "src/client/" .. name .. ".luau")
end
-- The check files look for the modules under StarterPlayerScripts, as the repo's checks do.
local starter = StarterPlayer.StarterPlayerScripts:FindFirstChild("Client")
if starter then
	for _, name in { "RestorePlan", "RestorePaint" } do
		put(starter, name, "src/client/" .. name .. ".luau")
	end
end
local checks = StarterPlayer.StarterPlayerScripts:FindFirstChild("RestoreProofChecks")
if checks then
	checks:Destroy()
end
checks = Instance.new("Folder")
checks.Name = "RestoreProofChecks"
checks.Parent = StarterPlayer.StarterPlayerScripts
for _, name in { "restore_plan_check", "restore_paint_check" } do
	put(checks, name, "tests/" .. name .. ".luau")
end
put(client, "RestoreProofRunner", "tools/restore/proof/runner.luau", "LocalScript")
return table.concat(report, ", ")
