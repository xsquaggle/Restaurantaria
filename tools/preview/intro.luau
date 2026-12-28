-- Pete's letter, played by a script: three taps on the envelope, the card, Continue.
-- SET: taps = seconds of the three taps (2.9,4.1,5.5); wait = 1: no taps; stay = seconds on the
-- card; skip = seconds after the last tap a tap asks for the rest; reduced = 1; cues = 1.
local UDim2, Vector2 = GLOBALS.UDim2, GLOBALS.Vector2
local Motion = client("Motion")
local Theme = client("Theme")
local Plan = client("IntroPlan")
if SET.reduced then
	Motion.reduced = function()
		return true
	end
end
local Intro = client("PeteIntro")
local W, H, INSET = VIEW.w, VIEW.h, VIEW.inset
local BACK = 1920 / 1079
local full = { w = math.max(W, (H + INSET) * BACK) }
full.h = full.w / BACK
local bg = { x = 0, y = -INSET, w = full.w, h = full.h, blur = 0 }
local finished, handed = nil, nil
-- What the letter hands over to, for the exit: a rail with its button, and the real glove.
local hud = make("ScreenGui", "Hud", PlayerGui)
hud.Enabled, hud.DisplayOrder = false, 0
local layer = make("Frame", "Root", hud)
layer.BackgroundTransparency, layer.Size = 1, UDim2.fromScale(1, 1)
local Tutorial = client("Tutorial")
local target = client("Widgets").button("Take order", function() end, "primary")
target.frame.Size = UDim2.fromOffset(W * 0.17, 48)
target.frame.AnchorPoint = Vector2.new(1, 1)
target.frame.Position = UDim2.new(1, -12, 1, -70)
target.frame.Parent = layer
local glove = Tutorial.new(layer, H < 480)
local card = Intro.show({
	gui = PlayerGui,
	buzz = function() end,
	note = client("PaperCard").NOTE,
	reduced = SET.reduced ~= nil,
	lens = function(k)
		bg.w, bg.h = full.w / k, full.h / k
		bg.x, bg.y = W / 2 - (W / 2) / k, -INSET + (H + INSET) / 2 * (1 - 1 / k)
	end,
	soften = function(n)
		bg.blur = Theme.Light.blur * n
	end,
	ready = function()
		return true
	end,
	lift = function() end,
	leaving = function()
		print(string.format("leaving %.2f", clock))
		hud.Enabled = true
	end,
	hand = function(at)
		handed = clock
		glove.from(at)
		print(string.format("hand %.2f at %d,%d", clock, at.X, at.Y))
	end,
	done = function()
		finished = clock
		print(string.format("done %.2f", clock))
	end,
})
card.heard = function(name, step)
	if SET.cues then
		print(string.format("cue %.2f %s %.2f", clock, name, step))
	end
end
local mouse = { x = W * 0.5, y = H * 0.55, down = 0 }
local veil = card.gui:FindFirstChild("Veil", true)
local function press()
	mouse.down = 5
	veil.InputBegan:Fire({ UserInputType = Enum.UserInputType.MouseButton1, KeyCode = Enum.KeyCode.Unknown, Position = v3(mouse.x, mouse.y, 0) })
end
local taps = string.split(SET.taps or "2.9;4.1;5.5", ";")
local n, opened, left, skipped = 1, nil, nil, false
local shotAt = 0
while clock < 30 do
	for _ = 1, 60 / FPS do
		tick(1 / 60)
		if handed then
			glove.show({ target = target.frame, text = "", from = "left" }, clock)
		end
		mouse.down = math.max(0, mouse.down - 1)
		if not SET.wait and taps[n] and clock >= tonumber(taps[n]) then
			n += 1
			press()
			if n > #taps then
				opened = clock
			end
		end
		if opened and SET.skip and not skipped and clock > opened + tonumber(SET.skip) then
			skipped = true
			press()
		end
		if card.rested() and not left and clock > (opened or 0) + Plan.REVEAL.total + tonumber(SET.stay or "4") then
			left = clock
			card.go()
		end
	end
	if clock >= shotAt then
		shoot(string.format('"bg":[%.2f,%.2f,%.2f,%.2f,%.2f],"p":[%.1f,%.1f,%d]', bg.x, bg.y, bg.w, bg.h, bg.blur, if mouse.down > 0 then mouse.x else -99, mouse.y, 1))
	end
	if (finished and clock > finished + 1) or (SET.wait and clock > 9) then
		break
	end
end
for _, w in warnings do
	print("warn: " .. w)
end
