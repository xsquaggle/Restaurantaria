-- The bench restoration, played by a script: brush strokes, the build, the card, Continue.
-- SET: mode = brush | hold | idle | skip | tap; stay = seconds on the card; reduced = 1; cues = 1;
-- curtain = 1: from the wash that takes the shop away.
local Motion = client("Motion")
if SET.reduced then
	Motion.reduced = function()
		return true
	end
end
local Restore = client("BenchRestore")
local Plan = client("BenchPlan")
local W, H, INSET = VIEW.w, VIEW.h, VIEW.inset
-- The painted room behind, a still of the game (hd-order.jpg): where the bench will stand, where
-- the counter's top hides it, and the part the camera goes in to, as shares of the picture.
local STAND = { x = Plan.ROOM.x, foot = Plan.ROOM.foot, w = Plan.ROOM.w, counter = 0.628 }
local CLOSE = Plan.VIEW
local BACK = 1920 / 1079
local rest = { w = math.max(W, (H + INSET) * BACK) }
rest.h = rest.w / BACK
rest.x, rest.y = 0, -INSET
local bg = { x = rest.x, y = rest.y, w = rest.w, h = rest.h, blur = 0 }
local finished, stood = nil, nil
local session = Restore.start({
	gui = PlayerGui,
	seconds = 10,
	look = function(e)
		local w = rest.w * (math.max(W / CLOSE.w, rest.w) / rest.w) ^ e
		local h = w / BACK
		local cx, cy = W / 2 - CLOSE.x * w, (H - INSET) / 2 - CLOSE.y * h
		cy = math.min(-INSET, cy)
		local q = if rest.w == w then e else (w - rest.w) / (math.max(W / CLOSE.w, rest.w) - rest.w)
		bg.w, bg.h = w, h
		bg.x, bg.y = rest.x + (cx - rest.x) * q, rest.y + (cy - rest.y) * q
	end,
	soften = function(n)
		bg.blur = n
	end,
	home = function()
		return bg.x + STAND.x * bg.w, bg.y + STAND.foot * bg.h, STAND.w * bg.w, bg.y + STAND.counter * bg.h
	end,
	arrived = function()
		stood = clock
		print("arrived", string.format("%.2f", clock))
	end,
	onDone = function(skipped)
		finished = clock
		print("done", string.format("%.2f", clock), skipped)
	end,
	stay = true,
	hold = SET.curtain ~= nil,
})
if SET.curtain then
	local Moment = client("BenchMoment")
	local cover = Moment.curtain(PlayerGui, SET.reduced ~= nil)
	task.spawn(function()
		task.wait(0.3)
		cover.close()
		bg.blur = client("Theme").Light.blur
		cover.thin()
		task.wait(Moment.T.least)
		session.show()
		cover.open(function(n)
			bg.blur = math.max(bg.blur, client("Theme").Light.blur * n)
		end)
	end)
end
session.heard = function(name, step)
	if SET.cues then
		print(string.format("cue %.2f %s %.2f", clock, name, step))
	end
end

local mouse = { x = W * 0.72, y = H * 0.9, down = false }
local catcher = PlayerGui:FindFirstChild("BenchRestore"):FindFirstChild("Catcher", true)
local function input(state)
	return { UserInputType = Enum.UserInputType[state], KeyCode = Enum.KeyCode.Unknown, UserInputState = Enum.UserInputState.Change, Position = v3(mouse.x, mouse.y, 0) }
end
local function down()
	mouse.down = true
	catcher.InputBegan:Fire(input("MouseButton1"))
end
local function up()
	mouse.down = false
	UIS.InputEnded:Fire(input("MouseButton1"))
end
-- The hand: strokes on the workbench, each a from, a to, how long, and the pause before it.
local mode = SET.mode or "brush"
local plan = {
	{ 0.40, 0.05, -0.47, 0.105, 0.62, 0.55 },
	{ -0.44, 0.205, 0.45, 0.222, 0.60, 0.24 },
	{ 0.46, 0.300, -0.50, 0.320, 0.60, 0.24 },
	{ -0.40, 0.085, 0.47, 0.06, 0.55, 0.2 },
	{ 0.45, 0.22, -0.45, 0.21, 0.5, 0.2 },
	{ -0.45, 0.32, 0.45, 0.31, 0.5, 0.2 },
}
local n, since = 1, nil
local shotAt, stay = 0, tonumber(SET.stay or "4.6")
local opened, leftAt, tapped = nil, nil, false
local names = {}
while clock < 40 do
	for _ = 1, 60 / FPS do
		tick(1 / 60)
		local phase = session.phase
		if names[#names] ~= phase then
			table.insert(names, phase)
			print(string.format("phase %.2f %s", clock, phase))
		end
		if mode == "skip" and clock > tonumber(SET.at or "2") and not finished then
			session.skip()
		end
		if phase == "sweep" and mode ~= "hold" and mode ~= "idle" and plan[n] then
			local s = plan[n]
			since = since or clock
			local t = clock - since - s[6]
			local a, b = session.screen(s[1], s[2]), session.screen(s[3], s[4])
			if t < 0 then
				local q = math.clamp(1 + t / s[6], 0, 1)
				mouse.x += (a.X - mouse.x) * q * 0.35
				mouse.y += (a.Y - mouse.y) * q * 0.35
				UIS.InputChanged:Fire(input("MouseMovement"))
			else
				if not mouse.down then
					mouse.x, mouse.y = a.X, a.Y
					down()
				end
				local q = math.clamp(t / s[5], 0, 1)
				q = q * q * (3 - 2 * q)
				mouse.x, mouse.y = a.X + (b.X - a.X) * q, a.Y + (b.Y - a.Y) * q + 5 * math.sin(q * 3)
				UIS.InputChanged:Fire(input("MouseMovement"))
				if t >= s[5] then
					up()
					n += 1
					since = clock
				end
			end
		elseif phase == "sweep" and mode == "hold" and clock > 2 then
			local button = PlayerGui:FindFirstChild("HoldtobrushButton", true)
			if not mouse.down then
				mouse.down = true
				mouse.x, mouse.y = W / 2, H - 40
				button.Hit.InputBegan:Fire(input("MouseButton1"))
			end
		elseif phase == "open" then
			opened = opened or clock
			mouse.down = false
			local card = session.reveal()
			if mode == "tap" and card and not tapped and clock - opened > 1.1 then
				tapped = true
				card.go()
			end
			if card and card.rested() and clock - opened > 3.05 + stay and not leftAt then
				leftAt = clock
				print(string.format("continue %.2f", clock))
				card.go()
			end
		end
	end
	if clock >= shotAt then
		local show = session.phase == "sweep" and mode ~= "idle"
		shoot(string.format('"bg":[%.2f,%.2f,%.2f,%.2f,%.2f],"p":[%.1f,%.1f,%d]', bg.x, bg.y, bg.w, bg.h, bg.blur, if show then mouse.x else -99, mouse.y, if mouse.down then 1 else 0))
	end
	if finished and clock > finished + 0.5 then
		break
	end
end
if session.fault then
	print("FAULT " .. session.fault)
end
for _, w in warnings do
	print("warn: " .. w)
end
