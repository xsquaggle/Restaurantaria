-- PLAY-ONLY PROOF HELPER (never saved into the place). A temporary LocalScript made during a
-- Studio play session: it stands the worn counter where the room's clean one is, hides the
-- game's own screens, and runs the counter restoration on it. Controlled through the
-- BindableFunction ReplicatedStorage.RestoreProof: "start", "state", "skip", "stop", "check".
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local Client = script.Parent
local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local old = ReplicatedStorage:FindFirstChild("RestoreProof")
if old then
	old:Destroy()
end
local control = Instance.new("BindableFunction")
control.Name = "RestoreProof"
control.Parent = ReplicatedStorage

local session: any = nil
local worn: MeshPart? = nil
local hiddenGuis: { ScreenGui } = {}
local blurs: { BlurEffect } = {}
local roomCounter: BasePart? = nil
local log: { string } = {}

local function stop()
	if session then
		session.destroy()
		session = nil
	end
	if worn then
		worn:Destroy()
		worn = nil
	end
	if roomCounter then
		roomCounter.Transparency = 0
		roomCounter = nil
	end
	for _, g in hiddenGuis do
		g.Enabled = true
	end
	table.clear(hiddenGuis)
	for _, b in blurs do
		b.Enabled = true
	end
	table.clear(blurs)
end

local function start(arg: any): string
	stop()
	local CounterRestore = require(Client.CounterRestore)
	local models = ReplicatedStorage:WaitForChild("Models3D")
	local template = models:FindFirstChild("prop3d_order_counter_worn") :: MeshPart
	local clean = models:FindFirstChild("prop3d_order_counter") :: MeshPart
	local found: BasePart? = nil
	for _, d in workspace:GetDescendants() do
		if d:IsA("MeshPart") and (d.Name == "prop3d_order_counter" or d.Name == "prop3d_order_counter_worn") and d.Parent and d.Parent.Name == "OrderRoom" then
			found = d
		end
	end
	if not found then
		return "no counter in the room"
	end
	roomCounter = found
	local copy = template:Clone()
	copy.Name = "proof_worn_counter"
	copy.Anchored = true
	copy.CanCollide = false
	copy.CFrame = found.CFrame
	copy.Parent = found.Parent
	found.Transparency = 1
	worn = copy
	for _, g in playerGui:GetChildren() do
		if g:IsA("ScreenGui") and g.Enabled and g.Name ~= "CounterRestore" then
			g.Enabled = false
			table.insert(hiddenGuis, g)
		end
	end
	for _, e in game:GetService("Lighting"):GetChildren() do
		if e:IsA("BlurEffect") and e.Enabled then
			e.Enabled = false
			table.insert(blurs, e)
		end
	end
	table.clear(log)
	session = CounterRestore.start({
		counter = copy,
		clean = clean,
		gui = playerGui,
		zones = arg and arg.zones,
		studioMap = true,
		pictureLimit = arg and arg.pictureLimit,
		stay = true,
		onDone = function(skipped: boolean)
			table.insert(log, "done skipped=" .. tostring(skipped))
		end,
	})
	return "started"
end

local function state(): { [string]: any }
	if not session then
		return { phase = "none" }
	end
	local out: { [string]: any } = { phase = session.phase, prepared = session.prepared, localized = session.localized, split = session.split, fault = session.fault, look = session.look, skipped = session.skipped, done = session.done, log = table.concat(log, "; ") }
	for k, v in session.stats do
		out["stat_" .. k] = v
	end
	if session.cover then
		out.cover = session.cover.count / session.cover.all
	end
	return out
end

control.OnInvoke = function(command: string, arg: any): any
	if command == "start" then
		return start(arg)
	elseif command == "state" then
		return state()
	elseif command == "skip" then
		if session then
			session.skip()
		end
		return state()
	elseif command == "stop" then
		stop()
		return "stopped"
	elseif command == "check" then
		-- Runs one of the repo's check files (already put beside the client's modules).
		local checks = StarterPlayer.StarterPlayerScripts:FindFirstChild("RestoreProofChecks")
		local m = checks and checks:FindFirstChild(arg)
		if not m then
			return "no check " .. tostring(arg)
		end
		local ok, result = pcall(require, m:Clone())
		return (if ok then "PASS " else "FAIL ") .. tostring(result)
	end
	return "unknown command"
end
