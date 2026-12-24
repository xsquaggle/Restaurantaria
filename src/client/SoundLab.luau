--!strict
-- Studio-only tools for the sound overhaul (Phase 1, 24 Dec 2026). Nothing here runs in a live
-- game: Sounds starts it only when RunService:IsStudio().
--
--   The Booth     a plain list of every cue of the sheet (SoundPlan.CUES) with what it means.
--                 A press plays the cue through the game's own engine, so limits, levels and
--                 the player's volume all apply. Cues that come in tiers have a row per tier,
--                 a run steps along with each press, and a cue that waits for the server has
--                 its gate opened first. Open it with F2 while playing in Studio, or set the
--                 LocalPlayer attribute RestaurantariaSoundBooth to true.
--   Play by name  set the attribute RestaurantariaSoundPlay to a cue's name, with what the
--                 moment knows after it if need be: "cut.made step=3", "grade.hit tier=4".
--                 What happened is written to RestaurantariaSoundPlayed.
--   The Lab       set RestaurantariaSoundMeasure to true: every recording of the sheet is
--                 read without being played (AudioPlayer:GetWaveformAsync) and its length,
--                 peak, average level, lead-in and ring are written to
--                 RestaurantariaSoundMeasured, for the level balance pass.
--
-- The Booth is a work tool, not a screen of the game: plain rows, the game's own colours and
-- faces, no art. NEVER RUN ON THE CLAUDE SIDE when written: the first Studio session checks it.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")

local SoundEngine = require(script.Parent.SoundEngine)
local SoundPlan = require(script.Parent.SoundPlan)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)

local C = Theme.Colour

local SoundLab = {}

SoundLab.KEY = Enum.KeyCode.F2
-- A run with no scale of its own steps this far in the Booth before it starts again.
SoundLab.RUN = 8
-- How finely a recording is read: this many points a second, within these bounds.
SoundLab.POINTS_PER_SECOND = 2000
SoundLab.POINTS_MIN = 200
SoundLab.POINTS_MAX = 4000
SoundLab.LOAD_SECONDS = 8

------------------------------------------------------------------------------------------
-- Pure parts (read by the offline check).

-- "cut.made step=3 tier=2" is the cue "cut.made" with { step = 3, tier = 2 }. Only numbers are
-- taken; a word that is not key=number is left out. Nothing to play: nil.
function SoundLab.parse(text: any): (string?, { [string]: number })
	local opts: { [string]: number } = {}
	if type(text) ~= "string" then
		return nil, opts
	end
	local name: string? = nil
	for word in string.gmatch(text, "%S+") do
		if not name then
			name = word
		else
			local key, value = string.match(word, "^(%a+)=(%-?[%d%.]+)$")
			local n = if value then tonumber(value) else nil
			if key and n then
				opts[key] = n
			end
		end
	end
	return name, opts
end

-- The Booth's rows: every cue in the order of its name, a cue in tiers once per tier.
export type Row = { label: string, name: string, tier: number?, run: number?, means: string }
function SoundLab.rows(): { Row }
	local names = {}
	for name in SoundPlan.CUES do
		table.insert(names, name)
	end
	table.sort(names)
	local rows: { Row } = {}
	for _, name in names do
		local cue = SoundPlan.CUES[name]
		-- How long its run is, when a press should step along one.
		local run = if cue.scale then #cue.scale elseif cue.rise then SoundLab.RUN else nil
		if cue.tiers then
			for tier = 1, #cue.tiers do
				table.insert(rows, { label = string.format("%s  (tier %d)", name, tier), name = name, tier = tier, run = run, means = cue.means })
			end
		else
			table.insert(rows, { label = name, name = name, run = run, means = cue.means })
		end
	end
	return rows
end

-- One recording as read: how many points, its peak and its average level (shares of full
-- scale), when it starts and how long it rings (the first and the last moment within 20 dB of
-- its peak), in seconds. Nil for nothing to read.
export type Reading = { points: number, peak: number, rms: number, starts: number, rings: number }
function SoundLab.read(wave: any, length: number): Reading?
	if type(wave) ~= "table" or #wave == 0 or length <= 0 then
		return nil
	end
	local n = #wave
	local peak, sum = 0, 0
	for _, x in wave do
		local a = math.abs(x)
		peak = math.max(peak, a)
		sum += x * x
	end
	if peak <= 0 then
		return { points = n, peak = 0, rms = 0, starts = 0, rings = 0 }
	end
	local floor = peak * 0.1
	local first, last = n, 1
	for i, x in wave do
		if math.abs(x) >= floor then
			first = math.min(first, i)
			last = i
		end
	end
	local dt = length / n
	return { points = n, peak = peak, rms = math.sqrt(sum / n), starts = (first - 1) * dt, rings = last * dt }
end

-- A share of full scale in decibels, as text.
function SoundLab.db(share: number): string
	return if share <= 0 then "silent" else string.format("%.1f dB", 20 * math.log10(share))
end

-- How many points to ask for a recording of this length.
function SoundLab.points(length: number): number
	return math.clamp(math.ceil(length * SoundLab.POINTS_PER_SECOND), SoundLab.POINTS_MIN, SoundLab.POINTS_MAX)
end

function SoundLab.line(src: string, id: string, length: number?, reading: Reading?, problem: string?): string
	if problem or not reading or not length then
		return string.format("  %-8s %-34s %s", src, id, problem or "could not be read")
	end
	return string.format(
		"  %-8s %-34s length %.3f s, peak %s, average %s, starts %.3f s, rings to %.3f s (%d points)",
		src,
		id,
		length,
		SoundLab.db(reading.peak),
		SoundLab.db(reading.rms),
		reading.starts,
		reading.rings,
		reading.points
	)
end

------------------------------------------------------------------------------------------
-- Playing a cue as the game would, and saying what happened.

-- Plays `name` through the engine. A cue behind a gate has it opened for this one request
-- (in the game the server's yes does that) and left as it was found, so a press in the Booth
-- never lets the game celebrate early afterwards. Returns what happened, in words.
function SoundLab.play(engine: SoundEngine.Engine, name: string, opts: { [string]: number }?): string
	local cue = SoundPlan.CUES[name]
	if not cue then
		return name .. ": no such cue"
	end
	local gate = cue.gate
	local found = if gate then engine.gates[gate] else nil
	if gate then
		engine:settle(gate, true)
	end
	local stat = engine.stats[name]
	local before: { [string]: number } = {}
	if stat then
		for reason, n in stat.dropped do
			before[reason] = n
		end
	end
	local taken = engine:play(name, opts)
	if gate then
		engine.gates[gate] = found
	end
	if taken then
		return name .. ": played"
	end
	local why = "not played"
	stat = engine.stats[name]
	if stat then
		for reason, n in stat.dropped do
			if n > (before[reason] or 0) then
				why = "not played (" .. reason .. ")"
			end
		end
	end
	return name .. ": " .. why
end

------------------------------------------------------------------------------------------
-- The Lab: every recording of the sheet, read without being played.

-- Yields while recordings load and are read. Returns the report.
function SoundLab.measure(parent: Instance): string
	local lines = { "sound lab: each recording as it is stored (point samples: a peak between two points reads low)" }
	local sources = {}
	for src in SoundPlan.SOURCES do
		table.insert(sources, src)
	end
	table.sort(sources)
	for _, src in sources do
		local source = SoundPlan.SOURCES[src] :: any
		local ids: { string } = {}
		for _, id in source.ids or {} do
			table.insert(ids, id)
		end
		for _, id in source.candidates or {} do
			if not table.find(ids, id) then
				table.insert(ids, id)
			end
		end
		if #ids == 0 then
			table.insert(lines, SoundLab.line(src, "-", nil, nil, "no recording chosen"))
		end
		for _, id in ids do
			local ok, problem = pcall(function()
				local player = Instance.new("AudioPlayer") :: any
				player.Name = "PeteSoundLab"
				pcall(function()
					player.AutoLoad = true
				end)
				player.Asset = id
				player.Parent = parent
				local waited = 0
				while not player.IsReady and waited < SoundLab.LOAD_SECONDS do
					waited += task.wait(0.1)
				end
				if not player.IsReady then
					player:Destroy()
					table.insert(lines, SoundLab.line(src, id, nil, nil, "did not load as an AudioPlayer in " .. SoundLab.LOAD_SECONDS .. " s"))
					return
				end
				local length = player.TimeLength
				local wave = player:GetWaveformAsync(NumberRange.new(0, length), SoundLab.points(length))
				player:Destroy()
				table.insert(lines, SoundLab.line(src, id, length, SoundLab.read(wave, length), nil))
			end)
			if not ok then
				table.insert(lines, SoundLab.line(src, id, nil, nil, "error: " .. tostring(problem)))
			end
		end
	end
	return table.concat(lines, "\n")
end

------------------------------------------------------------------------------------------
-- The Booth.

local function booth(engine: SoundEngine.Engine, parent: Instance, measure: () -> ()): ScreenGui
	local gui = Ui.new("ScreenGui", { Name = "PeteSoundBooth", ResetOnSpawn = false, DisplayOrder = 1000, Enabled = false, Parent = parent })
	local panel = Ui.new("Frame", {
		Name = "Panel",
		BackgroundColor3 = C.paper,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(8, 8),
		Size = UDim2.new(0, 380, 1, -16),
		Parent = gui,
	}, { Ui.corner(10), Ui.stroke(C.ink, 2) })
	Ui.text({ Name = "Title", Text = "Sound Booth (Studio only, F2)", FontFace = Theme.Font.display, TextSize = 18, Position = UDim2.fromOffset(12, 8), Size = UDim2.new(1, -24, 0, 24), Parent = panel })
	local status = Ui.text({
		Name = "Status",
		Text = "Press a row to hear it as the game plays it.",
		FontFace = Theme.Font.bodySemi,
		TextSize = 14,
		TextColor3 = C.action,
		TextYAlignment = Enum.TextYAlignment.Top,
		Position = UDim2.fromOffset(12, 34),
		Size = UDim2.new(1, -24, 0, 36),
		Parent = panel,
	})
	local function say(text: string)
		status.Text = text
		local player = Players.LocalPlayer
		if player then
			player:SetAttribute("RestaurantariaSoundPlayed", text)
		end
	end
	local function action(text: string, x: number, w: number, f: () -> ())
		local b = Ui.new("TextButton", {
			Name = text,
			Text = text,
			FontFace = Theme.Font.bodyBold,
			TextSize = 14,
			TextColor3 = C.label,
			BackgroundColor3 = C.action,
			BorderSizePixel = 0,
			AutoButtonColor = true,
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, x, 1, -10),
			Size = UDim2.fromOffset(w, 48),
			Parent = panel,
		}, { Ui.corner(8) })
		b.Activated:Connect(f)
	end
	action("Stop all", 12, 84, function()
		engine:stop()
		say("Stopped everything.")
	end)
	action("Measure", 104, 84, function()
		say("Reading every recording...")
		measure()
	end)
	action("Log", 196, 60, function()
		print(engine:report())
		say("The log is in the Output window.")
	end)
	action("Close", 264, 104, function()
		gui.Enabled = false
	end)

	local list = Ui.new("ScrollingFrame", {
		Name = "Cues",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(8, 74),
		Size = UDim2.new(1, -16, 1, -74 - 68),
		CanvasSize = UDim2.fromOffset(0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 8,
		ScrollBarImageColor3 = C.mutedInk,
		Parent = panel,
	}, { Ui.new("UIListLayout", { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder }) })
	for order, row in SoundLab.rows() do
		local step = 0
		local b = Ui.new("TextButton", {
			Name = row.label,
			Text = "",
			AutoButtonColor = true,
			BackgroundColor3 = C.dough,
			BackgroundTransparency = if order % 2 == 0 then 0.55 else 0.8,
			BorderSizePixel = 0,
			Size = UDim2.new(1, -10, 0, 48),
			LayoutOrder = order,
			Parent = list,
		}, { Ui.corner(6) })
		Ui.text({ Name = "Cue", Text = row.label, FontFace = Theme.Font.bodyBold, TextSize = 16, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(8, 4), Size = UDim2.new(1, -16, 0, 20), Parent = b })
		Ui.text({ Name = "Means", Text = row.means, FontFace = Theme.Font.body, TextSize = 14, TextColor3 = C.mutedInk, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(8, 25), Size = UDim2.new(1, -16, 0, 18), Parent = b })
		b.Activated:Connect(function()
			local opts: { [string]: number } = {}
			if row.tier then
				opts.tier = row.tier
			end
			if row.run then
				step = step % row.run + 1
				opts.step = step
			end
			local said = SoundLab.play(engine, row.name, opts)
			say(if row.run then string.format("%s, step %d of %d", said, step, row.run) else said)
		end)
	end
	return gui
end

------------------------------------------------------------------------------------------

local started = false

-- Starts the tools for this engine (Sounds.install, Studio only). Safe to call twice.
function SoundLab.start(engine: SoundEngine.Engine)
	if started or not RunService:IsStudio() then
		return
	end
	local player = Players.LocalPlayer
	if not player then
		return
	end
	started = true
	local playerGui = player:WaitForChild("PlayerGui")

	local measuring = false
	local function measure()
		if measuring then
			return
		end
		measuring = true
		task.spawn(function()
			-- Under SoundService, where the game's own players live.
			local ok, report = pcall(SoundLab.measure, SoundService)
			local text = if ok then report else "sound lab stopped: " .. tostring(report)
			player:SetAttribute("RestaurantariaSoundMeasured", text)
			player:SetAttribute("RestaurantariaSoundMeasure", false)
			player:SetAttribute("RestaurantariaSoundPlayed", "Measured: see the Output window.")
			print(text)
			measuring = false
		end)
	end

	local gui: ScreenGui? = nil
	local function show(on: boolean)
		if on and not gui then
			gui = booth(engine, playerGui, measure)
		end
		if gui then
			gui.Enabled = on
		end
	end
	UserInputService.InputBegan:Connect(function(input: InputObject, _processed: boolean)
		if input.KeyCode == SoundLab.KEY then
			show(not (gui ~= nil and gui.Enabled))
		end
	end)
	player:GetAttributeChangedSignal("RestaurantariaSoundBooth"):Connect(function()
		show(player:GetAttribute("RestaurantariaSoundBooth") == true)
	end)
	if player:GetAttribute("RestaurantariaSoundBooth") == true then
		show(true)
	end

	player:GetAttributeChangedSignal("RestaurantariaSoundPlay"):Connect(function()
		local name, opts = SoundLab.parse(player:GetAttribute("RestaurantariaSoundPlay"))
		if name then
			player:SetAttribute("RestaurantariaSoundPlayed", SoundLab.play(engine, name, opts))
			-- Cleared, so the same name can be asked for again.
			player:SetAttribute("RestaurantariaSoundPlay", "")
		end
	end)
	player:GetAttributeChangedSignal("RestaurantariaSoundMeasure"):Connect(function()
		if player:GetAttribute("RestaurantariaSoundMeasure") == true then
			measure()
		end
	end)
	if player:GetAttribute("RestaurantariaSoundMeasure") == true then
		measure()
	end
end

return SoundLab
