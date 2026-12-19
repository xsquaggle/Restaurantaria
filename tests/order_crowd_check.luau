-- OrderCrowd.make hardening (Astra r19 residual risk: make assumed a fully built model, so a
-- partial look or a failed build could leave a customer missing until the next sync). The
-- crowd now builds only from a complete look (root, head, Humanoid), keeps the customer pending
-- when a build fails, marks that look and stands in another one, and stands a figure in its
-- rest pose if its animations fail. These rows check the look choice; the build itself needs
-- real avatars and is checked in Studio. Mock only: run it with tests/offline/run.py.

local OrderCrowd = require(game:GetService("StarterPlayer").StarterPlayerScripts.Client.OrderCrowd)

local failures = {}
local passed = 0
local function check(name: string, got: any, want: any)
	if got == want then
		passed += 1
	else
		table.insert(failures, string.format("%s: got %s, want %s", name, tostring(got), tostring(want)))
	end
end

-- The mock's IsA is exact, so the parts are made as the base class the code asks for.
local function look(name: string, parts: { string }, parent: Instance): Instance
	local m = Instance.new("Model")
	m.Name = name
	for _, p in parts do
		if p == "Humanoid" then
			Instance.new("Humanoid").Parent = m
		else
			local part = Instance.new("BasePart")
			part.Name = p
			part.Parent = m
		end
	end
	m.Parent = parent
	return m
end

local FULL = { "HumanoidRootPart", "Head", "Humanoid" }
local looks = Instance.new("Folder")
local marta = look("marta", FULL, looks)
local bo = look("bo", { "Head", "Humanoid" }, looks) -- still arriving: no root yet
local ines = look("ines", FULL, looks)

check("complete: full look", OrderCrowd.complete(marta), true)
check("complete: no root", OrderCrowd.complete(bo), false)
check("complete: no Humanoid", OrderCrowd.complete(look("x", { "HumanoidRootPart", "Head" }, Instance.new("Folder"))), false)
check("complete: no head", OrderCrowd.complete(look("y", { "HumanoidRootPart", "Humanoid" }, Instance.new("Folder"))), false)
check("complete: nil", OrderCrowd.complete(nil), false)
check("complete: a folder", OrderCrowd.complete(Instance.new("Folder")), false)

local none = {}
check("pick: own complete look", OrderCrowd.pick(looks, "marta", 0, none), marta)
check("pick: partial own look waits", OrderCrowd.pick(looks, "bo", 1, none), nil)
check("pick: partial own look past the wait stands in a complete one", OrderCrowd.pick(looks, "bo", 6, none) ~= nil, true)
check("pick: the stand-in is complete", OrderCrowd.complete(OrderCrowd.pick(looks, "bo", 6, none)), true)
check("pick: missing look waits", OrderCrowd.pick(looks, "nobody", 1, none), nil)
check("pick: missing look past the wait", OrderCrowd.pick(looks, "nobody", 6, none) ~= nil, true)
check("pick: no folder yet", OrderCrowd.pick(nil, "marta", 9, none), nil)
-- A build from marta failed: marta's customer gets another look at once, never marta again.
local failed = { [marta] = true }
check("pick: failed own look stands in another at once", OrderCrowd.pick(looks, "marta", 0, failed), ines)
failed[ines] = true
check("pick: every complete look failed: keep waiting", OrderCrowd.pick(looks, "marta", 9, failed), nil)
-- bo's look completes: bo is built from it.
local root = Instance.new("BasePart")
root.Name = "HumanoidRootPart"
root.Parent = bo
check("pick: bo complete now", OrderCrowd.pick(looks, "bo", 1, none), bo)

-- MOT-03: the sidestep that keeps standing customers' heads 8 px clear of the receipt (px,
-- leftwards). Boxes estimated from the v49 phone capture (667x375): the receipt reaches in
-- to 314; the three heads about 114 px apart.
local receipt = { x0 = 314, y0 = 15, x1 = 650, y1 = 239 }
local phone = {
	[1] = { x0 = 107, y0 = 54, x1 = 155, y1 = 120 },
	[2] = { x0 = 221, y0 = 54, x1 = 269, y1 = 120 },
	[3] = { x0 = 335, y0 = 54, x1 = 383, y1 = 120 },
}
local s = OrderCrowd.sidestep(phone, receipt, 8)
check("sidestep: third head clears by 8 px", phone[3].x1 - s[3] + 8 <= receipt.x0 + 1e-9, true)
check("sidestep: the group moves together", s[1] == s[2] and s[2] == s[3], true)
check("sidestep: least that clears", s[3], 383 + 8 - 314)
check("sidestep: first head stays on screen", phone[1].x0 - s[1] >= 8, true)
check("sidestep: no receipt, no move", OrderCrowd.sidestep(phone, nil, 8)[3], 0)
-- One customer, clear of the receipt: nobody moves.
check("sidestep: clear already", OrderCrowd.sidestep({ [1] = phone[1] }, receipt, 8)[1], 0)
-- A head below the receipt's box is not in its way.
check("sidestep: below the receipt", OrderCrowd.sidestep({ [3] = { x0 = 335, y0 = 260, x1 = 383, y1 = 300 } }, receipt, 8)[3], 0)
-- Too little room on the left: the group closes up, the rightmost clears, the leftmost stops
-- 8 px from the edge.
local tight = {
	[1] = { x0 = 30, y0 = 54, x1 = 78, y1 = 120 },
	[2] = { x0 = 150, y0 = 54, x1 = 198, y1 = 120 },
	[3] = { x0 = 270, y0 = 54, x1 = 318, y1 = 120 },
}
local narrow = { x0 = 250, y0 = 15, x1 = 650, y1 = 239 }
s = OrderCrowd.sidestep(tight, narrow, 8)
check("sidestep tight: rightmost clears", tight[3].x1 - s[3] + 8 <= narrow.x0 + 1e-9, true)
check("sidestep tight: leftmost at the edge", tight[1].x0 - s[1], 8)
check("sidestep tight: middle clears too", tight[2].x1 - s[2] + 8 <= narrow.x0 + 1e-9, true)
check("sidestep tight: order kept", tight[1].x0 - s[1] < tight[2].x0 - s[2] and tight[2].x0 - s[2] < tight[3].x0 - s[3], true)

local summary = string.format("order crowd checks: %d passed, %d failed", passed, #failures)
if #failures > 0 then
	error(summary .. "\n" .. table.concat(failures, "\n"))
end
print("  " .. summary)
