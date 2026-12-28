-- The restored awning in the Order room, as AwningHang hangs it: over the painted window, under the
-- top bar. SET.bar: the top bar's lower edge in the view; SET.rail: the rail's left edge.
local Plan = client("AwningPlan")
local Hang = client("AwningHang")
Motion = client("Motion")
local gui = client("Ui").new("ScreenGui", { Name = "Room", Parent = PlayerGui })
local tall = VIEW.h + VIEW.inset
local w = math.max(VIEW.w, tall * 16 / 9)
local h = w * 9 / 16
local x0, y0 = (VIEW.w - w) / 2, -VIEW.inset + (tall - h) / 2
local window = Plan.painted(w, h)
window.x += x0
window.y += y0
local box = Plan.inRoom(window, tonumber(SET.bar), 0, tonumber(SET.rail))
local hang = Hang.new(gui)
hang.place(box, tonumber(SET.bar))
while clock < 11 do
	for _ = 1, 60 / FPS do
		tick(1 / 60)
		hang.step()
	end
	shoot(string.format('"bg":[%.2f,%.2f,%.2f,%.2f,0],"p":[-99,-99,0]', x0, y0, w, h))
end
for _, line in warnings do
	print("warn: " .. line)
end
