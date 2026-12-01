-- Studio-only before/after sheet for Lawson's Batch 1 art (1 Dec 2026). Run in Studio during
-- Play, in the Client: it returns { sheet, clear }; call sheet with the bake seconds (nil = raw,
-- on Make) to lay a sheet over the game: one column per cheese proof (CheeseProofs: even, large
-- miss, heavy pile; the same clean sauce), the top row drawn by MakeLayers with
-- Config.FoodArt.batch1 off (the PR 3 look: flat-colour base placeholder, r13 pinch, flat
-- deep-red bands) and the bottom row with it on. The same input per column, so only the art
-- differs; each caption gives the variant and the Cheese grade the server would record. Wait
-- about 3 s before a capture (new images load). `clear` removes the sheet.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Client = Players.LocalPlayer:WaitForChild("PlayerScripts"):WaitForChild("Client")
local MakeLayers = require(Client.MakeLayers)
local MakeSauce = require(Shared.MakeSauce)
local MakeCheese = require(Shared.MakeCheese)
local CheeseProofs = require(Shared.CheeseProofs)
local G = require(Shared.PrepGeometry)

local function cleanSauce(): any
	local actions = {}
	for k = 0, 2 do
		local a = math.pi / 2 + k * 2 * math.pi / 3
		table.insert(actions, { kind = "pour", x = 0.4 * math.cos(a), y = 0.4 * math.sin(a) })
	end
	for _, r in { 0.3, 0.5, 0.7 } do
		local points = {}
		for i = 0, 40 do
			local a = 2 * math.pi * i / 40
			table.insert(points, { x = r * math.cos(a), y = r * math.sin(a) })
		end
		table.insert(actions, { kind = "spread", points = points })
	end
	return { actions = actions }
end

local ROWS = {
	{ batch1 = false, label = "BEFORE: PR 3 build (flat-colour base placeholder, r13 pinch, flat deep-red bands)" },
	{ batch1 = true, label = "AFTER: Batch 1 art (authored bases, raw pinches, heaps, thick sauce)" },
}

local function clear()
	local old = Players.LocalPlayer.PlayerGui:FindFirstChild("ArtAB")
	if old then
		old:Destroy()
	end
end

local function label(parent: Instance, text: string, size: number, color: Color3, pos: UDim2, dims: UDim2, font: Enum.Font)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Position = pos
	l.Size = dims
	l.Font = font
	l.TextSize = size
	l.TextColor3 = color
	l.Text = text
	l.Parent = parent
end

local function sheet(seconds: number?): string
	clear()
	local gui = Instance.new("ScreenGui")
	gui.Name = "ArtAB"
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 100
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ResetOnSpawn = false
	gui.Parent = Players.LocalPlayer.PlayerGui
	local scr = gui.AbsoluteSize
	local back = Instance.new("Frame")
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3 = Color3.fromRGB(58, 46, 38)
	back.BorderSizePixel = 0
	back.Parent = gui
	local text = if scr.Y < 500 then 12 else 16
	local head = text + 8
	local cols = #CheeseProofs.names
	local cellW = scr.X / cols
	local cellH = (scr.Y - head) / #ROWS
	local px = math.floor(math.min(cellW - 8, cellH - 2 * (text + 4) - 6))
	local sauce = cleanSauce()
	local field = MakeSauce.replay(sauce)
	local S = G.shape(0.95, 0.95, 0)
	local title = string.format("Same 24 pinches, dough, sauce and bake per column, drawn by the game's MakeLayers (%s)", if seconds then string.format("%.0f s in the oven", seconds) else "raw, on Make")
	label(back, title, text, Color3.new(1, 1, 1), UDim2.new(), UDim2.new(1, 0, 0, head), Enum.Font.GothamBold)
	local lines = { title, string.format("screen %dx%d pizza %d px", scr.X, scr.Y, px) }
	for r, row in ROWS do
		label(back, row.label, text, Color3.fromRGB(255, 226, 170), UDim2.fromOffset(0, math.floor(head + (r - 1) * cellH)), UDim2.new(1, 0, 0, text + 4), Enum.Font.GothamMedium)
		for c, name in CheeseProofs.names do
			local pinches = CheeseProofs.pinches(name)
			local holder = Instance.new("Frame")
			holder.BackgroundTransparency = 1
			holder.Size = UDim2.fromOffset(px, px)
			holder.Position = UDim2.fromOffset(math.floor((c - 0.5) * cellW - px / 2), math.floor(head + (r - 1) * cellH + text + 6))
			holder.Parent = back
			local food = MakeLayers.new(holder, 1, { cheeseView = "base", batch1 = row.batch1 })
			food:place(px / 2, px / 2, px, S, 1)
			food:dough(true, seconds)
			food:bake(seconds)
			food:sauce(field, sauce.actions)
			food:cheese(pinches)
			local info = food:cheeseInfo()
			local strokes = {}
			for _, q in pinches do
				table.insert(strokes, { q })
			end
			local g = MakeCheese.grade({ strokes = strokes })
			local caption = string.format("%s: %.0f%% covered%s, Cheese %d", CheeseProofs.labels[name], g.detail.coverage * 100, if info.variant then ", " .. info.variant .. " base" else "", math.floor(g.score + 0.5))
			label(back, caption, text, Color3.new(1, 1, 1), UDim2.fromOffset(math.floor((c - 1) * cellW), math.floor(head + (r - 1) * cellH + text + 8 + px)), UDim2.fromOffset(cellW, text + 2), Enum.Font.Gotham)
			table.insert(lines, string.format("%s %s: variant=%s coverage=%.3f cheese=%d heaps=%s tiles=%d", if row.batch1 then "after" else "before", name, tostring(info.variant), g.detail.coverage, math.floor(g.score + 0.5), tostring(info.heaps), info.tiles))
		end
	end
	return table.concat(lines, "\n")
end

return { sheet = sheet, clear = clear }
