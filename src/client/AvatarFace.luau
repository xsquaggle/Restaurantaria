--!strict
-- A customer's own face in a round picture (Lawson 2026-12-02: "let's change the M for Marta
-- to a picture of her avatar face"). A friend's look is their real avatar headshot from
-- Roblox's thumbnails; any other look (the fallback customers) is the same avatar model the
-- room shows, seen face-on in a small viewport. Only when there is no avatar at all does the
-- caller fall back to the name's first letter.
--
-- Nothing here is drawn art: the picture is the avatar itself. Check in Studio: the
-- viewport's round clip (a CanvasGroup with a UICorner) and the framing on tall hats.

local AvatarFace = {}

-- Head-box framing: a little room round the head and its hair or hat, and the camera's
-- narrow field of view (less perspective, like a portrait).
AvatarFace.ROOM = 1.18
AvatarFace.FOV = 22
-- Accessory parts further than this (studs) from the head are left out of the box, as in
-- OrderCrowd (some accessories carry stray invisible parts high above the avatar).
local HEAD_REACH = 3
local CREAM = Color3.fromRGB(0xFB, 0xF4, 0xE8)

-- The friend's user id from a look key ("friend:<userId>"), or nil.
function AvatarFace.friendId(look: string?): string?
	return if look then string.match(look, "^friend:(%d+)$") else nil
end

-- A friend's headshot (rbxthumb works in live games), or nil for any other look.
function AvatarFace.headshot(look: string?): string?
	local id = AvatarFace.friendId(look)
	return if id then string.format("rbxthumb://type=AvatarHeadShot&id=%s&w=150&h=150", id) else nil
end

-- Puts every accessory where it is worn. A model that has never stood in the world can still have
-- one lying far away (its weld has not been solved), which left the face out of the picture.
local function wear(model: Model)
	local at: { [string]: CFrame } = {}
	for _, part in model:GetChildren() do
		if part:IsA("BasePart") then
			for _, a in part:GetChildren() do
				if a:IsA("Attachment") then
					at[a.Name] = part.CFrame * a.CFrame
				end
			end
		end
	end
	for _, accessory in model:GetChildren() do
		local handle = if accessory:IsA("Accessory") then accessory:FindFirstChild("Handle") else nil
		local own = if handle then handle:FindFirstChildOfClass("Attachment") else nil
		if handle and handle:IsA("BasePart") and own and at[own.Name] then
			handle.CFrame = at[own.Name] * own.CFrame:Inverse()
		end
	end
end

-- The head and the accessory handles worn round it, as one box in the head's own space:
-- centre (x, y) and the larger of its width and height.
local function headBox(model: Model, head: BasePart): (number, number, number)
	local parts: { BasePart } = { head }
	for _, a in model:GetChildren() do
		local handle = if a:IsA("Accessory") then a:FindFirstChild("Handle") else nil
		if handle and handle:IsA("BasePart") and handle.Transparency < 1 then
			table.insert(parts, handle)
		end
	end
	local limit = head.Size.Y / 2 + HEAD_REACH
	local x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
	for _, part in parts do
		local cf, half = part.CFrame, part.Size / 2
		local centre = head.CFrame:PointToObjectSpace(cf.Position)
		-- Nor one centred under the chin: layered hair is drawn on the head wherever its handle is.
		if centre.Y - half.Y > limit or centre.Y < -head.Size.Y / 2 or math.abs(centre.X) > limit or math.abs(centre.Z) > limit then
			continue
		end
		for _, c in { Vector3.new(-1, -1, -1), Vector3.new(1, -1, -1), Vector3.new(-1, 1, -1), Vector3.new(1, 1, -1), Vector3.new(-1, -1, 1), Vector3.new(1, -1, 1), Vector3.new(-1, 1, 1), Vector3.new(1, 1, 1) } do
			local p = head.CFrame:PointToObjectSpace(cf:PointToWorldSpace(half * c))
			x0, x1 = math.min(x0, p.X), math.max(x1, p.X)
			y0, y1 = math.min(y0, p.Y), math.max(y1, p.Y)
		end
	end
	-- Hats can be very wide; the face stays the subject, so the box is never more than about
	-- twice the head's own height.
	local size = math.min(math.max(x1 - x0, y1 - y0), head.Size.Y * 2.2)
	return (x0 + x1) / 2, (y0 + y1) / 2, size
end

-- Fills `slot` (a square frame `size` px across) with the customer's face: their headshot
-- for a friend, else a face-on view of `model` (the avatar the room shows, or their look's
-- template). False when there is neither, so the caller can show the initial instead.
function AvatarFace.fill(slot: GuiObject, size: number, look: string?, model: Model?): boolean
	local shot = AvatarFace.headshot(look)
	if shot then
		local img = Instance.new("ImageLabel")
		img.Name = "Face"
		img.BackgroundColor3 = CREAM
		img.BackgroundTransparency = 0
		img.BorderSizePixel = 0
		img.ScaleType = Enum.ScaleType.Crop
		img.Size = UDim2.fromScale(1, 1)
		img.ZIndex = slot.ZIndex
		img.Image = shot
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = img
		img.Parent = slot
		return true
	end
	if not model then
		return false
	end
	local ok = pcall(function()
		local clone = model:Clone()
		for _, d in clone:GetDescendants() do
			if d:IsA("BaseScript") or d:IsA("Sound") then
				d:Destroy()
			end
		end
		local head = clone:FindFirstChild("Head")
		if not head or not head:IsA("BasePart") then
			error("no head")
		end
		-- A CanvasGroup with a UICorner clips the viewport to a circle.
		local round = Instance.new("CanvasGroup")
		round.Name = "Face"
		round.BackgroundColor3 = CREAM
		round.BackgroundTransparency = 0
		round.BorderSizePixel = 0
		round.Size = UDim2.fromScale(1, 1)
		round.ZIndex = slot.ZIndex
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = round
		local view = Instance.new("ViewportFrame")
		view.BackgroundTransparency = 1
		view.Size = UDim2.fromScale(1, 1)
		view.ZIndex = slot.ZIndex
		view.Ambient = Color3.fromRGB(178, 170, 160)
		view.LightColor = Color3.fromRGB(255, 246, 232)
		wear(clone)
		clone.Parent = view
		local cx, cy, box = headBox(clone, head)
		local half = math.rad(AvatarFace.FOV) / 2
		local dist = (box * AvatarFace.ROOM / 2) / math.tan(half)
		-- The face is on the head's front (its look direction, local -Z).
		local eye = head.CFrame:PointToWorldSpace(Vector3.new(cx, cy, -dist))
		local target = head.CFrame:PointToWorldSpace(Vector3.new(cx, cy, 0))
		local camera = Instance.new("Camera")
		camera.FieldOfView = AvatarFace.FOV
		camera.CFrame = CFrame.lookAt(eye, target)
		camera.Parent = view
		view.CurrentCamera = camera
		-- Lit from a little above and to the side of the camera, so the face has some shape.
		view.LightDirection = (target - eye).Unit + Vector3.new(0.25, -0.55, 0)
		view.Parent = round
		round.Parent = slot
	end)
	if not ok then
		local left = slot:FindFirstChild("Face")
		if left then
			left:Destroy()
		end
	end
	return ok
end

return AvatarFace
