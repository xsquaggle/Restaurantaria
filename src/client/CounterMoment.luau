--!strict
-- From buying the counter's restoration to owning the restored counter: what links the shop to
-- the hands-on scene (CounterRestore) and back. The purchase is already saved when this starts,
-- so nothing here can lose or grant anything: however it ends (finished, skipped, a fault, a
-- device without the mesh and image tools), the room gets the restored counter and the player
-- gets the shop back at the page they left.
--
-- In order: the shop plays its own thanks (the coins fly, the card is stamped OWNED!) under a
-- cover that takes every press, while the scene is already being made out of sight (three to four
-- seconds of small steps on a PC); a warm wash takes the shop away and thins to the worn room,
-- soft, with the sponge at work and a line; the room pulls into focus and the camera goes in;
-- afterwards the room's counter is changed for the restored one before the game's own screens
-- come back.
--
-- Supplied art: rst_emblem_sponge and rst_bubble (Astra). The line is live lettering; its words
-- are a proposal.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Art = require(ReplicatedStorage.Shared.Art)
local CounterRestore = require(script.Parent.CounterRestore)
local Motion = require(script.Parent.Motion)
local MotionPlan = require(script.Parent.MotionPlan)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)
local Widgets = require(script.Parent.Widgets)

local CounterMoment = {}

-- Seconds. stamp: the shop's own thanks; close: the wash over the shop; thin: from the wash to the
-- soft room; least: the soft room stays at least this long, so its line can be read; open: into
-- focus; most: a scene not ready by then is given up.
CounterMoment.T = { stamp = 1.0, close = 0.22, thin = 0.3, least = 1.2, open = 0.45, most = 15 }
CounterMoment.VEIL = 0.5 -- how clear the wash is over the soft room
CounterMoment.LINE = "LET'S FIX IT UP!"
-- Screens that stay as they are: this one, the scene's own, and the turn-your-device note.
local KEEP = { CounterCurtain = true, CounterRestore = true, RestaurantariaLandscapeOnly = true }

export type Options = {
	gui: Instance, -- the PlayerGui
	room: any, -- the Order room (OrderRoom), which need not be on screen yet
	stage: () -> (), -- brings the Order room on screen; called once the shop is covered
	percent: number, -- the patience bonus, for the celebration's card
	done: () -> (), -- the game's screens are back; always called, once
}

local function curtain(parent: Instance, reduced: boolean): any
	local gui = Ui.new("ScreenGui", { Name = "CounterCurtain", ResetOnSpawn = false, DisplayOrder = 70, ScreenInsets = Enum.ScreenInsets.None, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = parent })
	-- Clear at first, and already taking every press meant for the shop.
	local veil = Ui.new("TextButton", { Name = "Veil", Text = "", AutoButtonColor = false, Modal = true, BackgroundColor3 = Theme.Light.warmRoom, BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), Parent = gui })
	local middle = Ui.new("Frame", { Name = "Middle", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), Visible = false, ZIndex = 2, Parent = gui })
	local view = gui.AbsoluteSize
	if view.Y < 1 then
		view = workspace.CurrentCamera.ViewportSize
	end
	local emblem = Ui.new("ImageLabel", { Name = "Emblem", BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 0.53), Size = UDim2.fromOffset(view.Y * 0.3, view.Y * 0.3), Parent = middle })
	if Art.has("rst_emblem_sponge") then
		Art.apply(emblem, "rst_emblem_sponge")
	end
	local size = math.clamp(math.round(math.min(view.X * 0.062, view.Y * 0.1)), 26, 96)
	local line = Widgets.lettering(Widgets.scratch(middle), CounterMoment.LINE, size, Theme.Lettering.word, "Line")
	line.root.Position = UDim2.fromScale(0.5, 0.62)
	line.root.Parent = middle
	local grow = Motion.scale(middle)
	-- The room behind is out of focus until the scene is ready.
	local blur = Instance.new("BlurEffect")
	blur.Name = "CounterCurtainBlur"
	blur.Size = 0
	blur.Parent = Lighting
	-- Bubbles rising past the sponge, each on its own round.
	local bubbles: { { gui: ImageLabel, x: number, px: number, speed: number, phase: number } } = {}
	if not reduced and Art.has("rst_bubble") then
		local rng = Random.new(5)
		for i = 1, 12 do
			local px = view.Y * rng:NextNumber(0.025, 0.065)
			local gui1 = Ui.new("ImageLabel", { Name = "Bubble", BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 2), Size = UDim2.fromOffset(px, px), ZIndex = 0, Parent = middle })
			Art.apply(gui1, "rst_bubble")
			bubbles[i] = { gui = gui1, x = 0.5 + (i - 6.5) * 0.055 + rng:NextNumber(-0.02, 0.02), px = px, speed = rng:NextNumber(0.16, 0.3), phase = rng:NextNumber() }
		end
	end
	local self: any = {}

	function self.close()
		Motion.run(veil, CounterMoment.T.close, function(p)
			veil.BackgroundTransparency = 1 - p
		end)
		task.wait(CounterMoment.T.close)
		veil.BackgroundTransparency = 0
		middle.Visible = true
		if reduced then
			return
		end
		Motion.hook("cue", "whoosh", 1, 0.35)
		local began = Motion.now()
		Motion.run(grow, 0.5, function(_p)
			grow.Scale = MotionPlan.sprung(Motion.now() - began, MotionPlan.SPRING.pop)
		end, function()
			grow.Scale = 1
		end)
		-- The sponge scrubs to and fro while the scene is made.
		Motion.run(emblem, CounterMoment.T.most, function(p)
			local t = p * CounterMoment.T.most
			emblem.Rotation = 7 * math.sin(t * 7)
			emblem.Position = UDim2.new(0.5, view.Y * 0.035 * math.sin(t * 7), 0.53, 0)
			for _, b in bubbles do
				local up = (b.phase + t * b.speed) % 1
				b.gui.Position = UDim2.new(b.x, math.sin((t + b.phase * 9) * 2.4) * b.px * 0.4, 0.95 - up * 0.85, 0)
				b.gui.ImageTransparency = 1 - math.min(1, up * 6, (1 - up) * 4)
			end
		end)
	end

	-- The shop is gone behind the wash: it thins to the room, out of focus.
	function self.thin()
		blur.Size = Theme.Light.blur
		Motion.run(veil, CounterMoment.T.thin, function(p)
			veil.BackgroundTransparency = CounterMoment.VEIL * p
		end)
	end

	function self.open()
		Motion.stop(grow)
		Motion.stop(emblem)
		middle.Visible = false
		-- From here the scene underneath takes the presses.
		veil.Active = false
		veil.Interactable = false
		veil.Modal = false
		local from, soft = veil.BackgroundTransparency, blur.Size
		Motion.run(veil, CounterMoment.T.open, function(p)
			veil.BackgroundTransparency = from + (1 - from) * p
			blur.Size = soft * (1 - p)
		end, self.destroy)
	end

	function self.destroy()
		Motion.stop(grow)
		Motion.stop(emblem)
		Motion.stop(veil)
		blur:Destroy()
		gui:Destroy()
	end
	return self
end

function CounterMoment.play(o: Options)
	local reduced = Motion.reduced()
	local cover = curtain(o.gui, reduced)
	local hidden: { Instance } = {}
	local room = o.room
	local session: any = nil

	-- The shop, the summary and the blur behind them wait out of sight, and only what was hidden
	-- here is shown again.
	local function hide()
		for _, g in o.gui:GetChildren() do
			if g:IsA("ScreenGui") and g.Enabled and not KEEP[g.Name] then
				g.Enabled = false
				table.insert(hidden, g)
			end
		end
		for _, e in Lighting:GetChildren() do
			if e:IsA("BlurEffect") and e.Enabled and e.Name ~= "CounterCurtainBlur" then
				e.Enabled = false
				table.insert(hidden, e)
			end
		end
	end

	local function scene()
		local models = ReplicatedStorage:FindFirstChild("Models3D")
		local clean = models and models:FindFirstChild("prop3d_order_counter")
		if not room or not room.worn or not clean or not clean:IsA("MeshPart") then
			return
		end
		local began = os.clock()
		local finished = false
		session = CounterRestore.start({
			counter = room.counter,
			clean = clean,
			gui = o.gui,
			percent = o.percent,
			hold = true,
			stay = true,
			onDone = function(_skipped: boolean)
				finished = true
			end,
		})
		task.wait(CounterMoment.T.stamp)
		cover.close()
		o.stage()
		hide()
		cover.thin()
		local down = os.clock()
		while not session.prepared and not finished do
			if os.clock() - began > CounterMoment.T.most then
				warn("[CounterMoment] the scene was not ready in time; the counter is simply restored")
				return
			end
			task.wait()
		end
		task.wait(math.max(0, CounterMoment.T.least - (os.clock() - down)))
		session.show()
		cover.open()
		while not finished do
			task.wait()
		end
	end

	task.spawn(function()
		local ok, err = pcall(scene)
		if not ok then
			warn("[CounterMoment] " .. tostring(err))
		end
		-- The room's own counter is the restored one before the scene's pieces go.
		room.restore()
		if session then
			pcall(session.destroy)
		end
		for _, thing in hidden do
			if thing.Parent then
				(thing :: any).Enabled = true
			end
		end
		cover.destroy()
		o.done()
	end)
end

return CounterMoment
