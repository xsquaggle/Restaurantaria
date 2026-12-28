-- The awning restoration, played by a script: swipes, a pull of the cord, the card, Continue.
-- SET: mode = swipe | hold | tap (the cord) | skip (in the sweep); stay = seconds on the card;
-- hurry = seconds after the cord lets go that a tap asks for the resting card;
-- reduced = 1 for a player who asked for less motion.
if SET.reduced then
	game:GetService("GuiService").ReducedMotionEnabled = true
end
local Restore = client("AwningRestore")
local Plan = client("AwningPlan")
local W, H, INSET = VIEW.w, VIEW.h, VIEW.inset
-- The painted room behind, a still of the game: where its window is, as shares of the picture.
local WINDOW = { x = 0.0971, y = 0.046, w = 0.301, h = 0.326 }
local ROOF = 0.054 -- above this the still shows the top bar, not the wall
local BACK = 1920 / 1079
local bg = { x = 0, y = -INSET, w = W, h = W / BACK, blur = 0 }
if bg.h < H + INSET then
	bg.h = H + INSET
	bg.w = bg.h * BACK
end
local rest0 = { x = bg.x, y = bg.y, w = bg.w }
local finished = nil
local session = Restore.start({
	gui = PlayerGui,
	guests = 1,
	look = function(e, rest)
		local home = { x = rest0.x + WINDOW.x * rest0.w, y = rest0.y + WINDOW.y * rest0.w / BACK, w = WINDOW.w * rest0.w }
		local w = home.w * (rest.w / home.w) ^ e
		local q = if rest.w == home.w then e else (w - home.w) / (rest.w - home.w)
		local x, y = home.x + (rest.x - home.x) * q, home.y + (rest.y - home.y) * q
		bg.w = w / WINDOW.w
		bg.h = bg.w / BACK
		bg.x, bg.y = x - WINDOW.x * bg.w, y - WINDOW.y * bg.h
		return { x = x, y = y, w = w, h = WINDOW.h * bg.h }, bg.y + ROOF * bg.h * math.min(1, e * 3)
	end,
	soften = function(n)
		bg.blur = n
	end,
	onDone = function(skipped)
		finished = clock
		print("done", string.format("%.2f", clock), skipped)
	end,
	stay = true,
})
Motion = client("Motion")
Motion.hooks.cue = function(voice, pitch, gain)
	if SET.cues then
		print(string.format("cue %.2f %s %.2f %.2f", clock, voice, pitch, gain))
	end
end

local L = Plan.sceneLayout(W, H, INSET)
local mouse = { x = W * 0.5, y = H * 0.9, down = false }
local catcher = PlayerGui:FindFirstChild("AwningRestore"):FindFirstChild("Catcher", true)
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
-- The hand: a list of strokes, each a from, a to, how long and the pause before it.
local mode = SET.mode or "swipe"
local function at(u, v)
	return L.x + (130 + 1788 * u - 1024) * L.k, L.y + (129 + 260 * v - 320) * L.k
end
local plan = {}
local function stroke(u0, v0, u1, v1, life, wait)
	local ax, ay = at(u0, v0)
	local bx, by = at(u1, v1)
	table.insert(plan, { ax = ax, ay = ay, bx = bx, by = by, life = life, wait = wait })
end
stroke(-0.02, 0.35, 0.42, 0.62, 0.34, 0.5)
stroke(0.44, 0.85, 0.02, 0.8, 0.32, 0.2)
stroke(0.36, 0.4, 0.8, 0.55, 0.32, 0.22)
stroke(0.74, 0.9, 0.38, 0.72, 0.28, 0.18)
stroke(0.62, 0.35, 1.06, 0.7, 0.32, 0.2)
stroke(1.0, 0.95, 0.66, 0.8, 0.26, 0.18)
stroke(0.1, 0.55, 0.95, 0.6, 0.5, 0.2)
local n, since = 1, nil
local pulled, began = nil, nil
local shotAt = 0
local stay = tonumber(SET.stay or "4.2")
local leftAt = nil
local reveal
local names = {}
local hurried = false
while clock < 40 do
	for _ = 1, 60 / FPS do
		tick(1 / 60)
		local phase = session.phase
		if names[#names] ~= phase then
			table.insert(names, phase)
			print(string.format("phase %.2f %s", clock, phase))
		end
		if mode == "skip" and phase == "sweep" and clock > 2.4 then
			session.skip()
		elseif phase == "sweep" and mode ~= "hold" and plan[n] then
			local s = plan[n]
			since = since or clock
			local t = clock - since - s.wait
			if t < 0 then
				local q = math.clamp(1 + t / s.wait, 0, 1)
				mouse.x += (s.ax - mouse.x) * q * 0.3
				mouse.y += (s.ay - mouse.y) * q * 0.3
			else
				if not mouse.down then
					mouse.x, mouse.y = s.ax, s.ay
					down()
				end
				local q = math.clamp(t / s.life, 0, 1)
				q = q * q * (3 - 2 * q)
				mouse.x, mouse.y = s.ax + (s.bx - s.ax) * q, s.ay + (s.by - s.ay) * q + 10 * math.sin(q * 3)
				UIS.InputChanged:Fire(input("MouseMovement"))
				if t >= s.life then
					up()
					n += 1
					since = clock
				end
			end
		elseif phase == "sweep" and mode == "hold" and clock > 2 then
			local button = PlayerGui:FindFirstChild("HoldtosweepButton", true)
			if not mouse.down then
				mouse.down = true
				mouse.x, mouse.y = W / 2, H - 40
				button.Hit.InputBegan:Fire(input("MouseButton1"))
			end
		elseif phase == "cord" then
			mouse.down = mouse.down and pulled ~= nil
			pulled = pulled or clock
			local t = clock - pulled
			local knob = session.knob()
			if t < 1.1 then
				mouse.x += (knob.X - mouse.x) * 0.08
				mouse.y += (knob.Y - mouse.y) * 0.08
			elseif not mouse.down then
				mouse.x, mouse.y = knob.X, knob.Y
				down()
			elseif mode == "tap" then
				if t > 1.2 then up() end
			else
				mouse.y += 3.4 * math.min(1, (t - 1.1) * 4)
				UIS.InputChanged:Fire(input("MouseMovement"))
			end
		elseif phase == "open" then
			if not began then
				began = clock
				mouse.down = false
				print(string.format("release %.2f", clock))
			end
			reveal = session.reveal()
			if SET.hurry and reveal and not hurried and clock - began > tonumber(SET.hurry) then
				hurried = true
				reveal.skip()
			end
			if reveal and reveal.rested() and clock - began > 3.05 + stay and not leftAt then
				leftAt = clock
				print(string.format("continue %.2f", clock))
				PlayerGui:FindFirstChild("ContinueButton", true).Hit.Activated:Fire()
				reveal.go()
			end
		end
	end
	if clock >= shotAt then
		local show = mode ~= "hold" or mouse.down
		shoot(string.format('"bg":[%.2f,%.2f,%.2f,%.2f,%.2f],"p":[%.1f,%.1f,%d]', bg.x, bg.y, bg.w, bg.h, bg.blur, if began and not leftAt then -99 else mouse.x, mouse.y, if mouse.down then 1 else 0))
	end
	if finished and clock > finished + 0.5 then
		break
	end
end
for _, w in warnings do
	print("warn: " .. w)
end
