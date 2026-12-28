-- A small stand-in for the parts of Roblox that the game's screens use, for tools/preview/film.py:
-- it runs the real client modules on a stepped clock and writes out what is on screen each frame.
-- Not an engine: layout, transforms, gradients, strokes and springs are followed closely enough to
-- judge composition and timing; the final word is always a recording in Studio.
-- film.py puts SOURCES (path -> text), FONTS (advance widths) and PICTURES (name -> w, h) before it,
-- and the scenario after it.

local REAL_G = getfenv()
local clock = 0
local threads: { any } = {}

-- ------------------------------------------------------------------ values
local V2, V3, UD2, C3 = {}, {}, {}, {}
local function v2(x, y)
	return setmetatable({ X = x or 0, Y = y or 0 }, V2)
end
V2.__index = function(a, k)
	if k == "Magnitude" then
		return math.sqrt(a.X * a.X + a.Y * a.Y)
	elseif k == "Unit" then
		local m = math.sqrt(a.X * a.X + a.Y * a.Y)
		return v2(a.X / m, a.Y / m)
	elseif k == "Dot" then
		return function(p, q)
			return p.X * q.X + p.Y * q.Y
		end
	elseif k == "Lerp" then
		return function(p, q, t)
			return v2(p.X + (q.X - p.X) * t, p.Y + (q.Y - p.Y) * t)
		end
	end
	return nil
end
V2.__add = function(a, b) return v2(a.X + b.X, a.Y + b.Y) end
V2.__sub = function(a, b) return v2(a.X - b.X, a.Y - b.Y) end
V2.__unm = function(a) return v2(-a.X, -a.Y) end
V2.__mul = function(a, b)
	if type(a) == "number" then return v2(a * b.X, a * b.Y) end
	if type(b) == "number" then return v2(a.X * b, a.Y * b) end
	return v2(a.X * b.X, a.Y * b.Y)
end
V2.__div = function(a, b)
	if type(b) == "number" then return v2(a.X / b, a.Y / b) end
	return v2(a.X / b.X, a.Y / b.Y)
end
V2.__eq = function(a, b) return a.X == b.X and a.Y == b.Y end
local function v3(x, y, z)
	return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, V3)
end
V3.__index = V3
local function ud2(a, b, c, d)
	return setmetatable({ X = { Scale = a or 0, Offset = b or 0 }, Y = { Scale = c or 0, Offset = d or 0 } }, UD2)
end
UD2.__index = {
	Lerp = function(a, b, t)
		local function l(p, q) return p + (q - p) * t end
		return ud2(l(a.X.Scale, b.X.Scale), l(a.X.Offset, b.X.Offset), l(a.Y.Scale, b.Y.Scale), l(a.Y.Offset, b.Y.Offset))
	end,
}
UD2.__add = function(a, b) return ud2(a.X.Scale + b.X.Scale, a.X.Offset + b.X.Offset, a.Y.Scale + b.Y.Scale, a.Y.Offset + b.Y.Offset) end
UD2.__sub = function(a, b) return ud2(a.X.Scale - b.X.Scale, a.X.Offset - b.X.Offset, a.Y.Scale - b.Y.Scale, a.Y.Offset - b.Y.Offset) end
local function c3(r, g, b)
	return setmetatable({ R = r or 0, G = g or 0, B = b or 0 }, C3)
end
C3.__index = {
	Lerp = function(a, b, t)
		return c3(a.R + (b.R - a.R) * t, a.G + (b.G - a.G) * t, a.B + (b.B - a.B) * t)
	end,
}
C3.__eq = function(a, b) return a.R == b.R and a.G == b.G and a.B == b.B end

local enumCache = {}
local EnumItem = {}
EnumItem.__index = function(t, k)
	if k == "Value" then return 200 end
	if k == "Name" then return rawget(t, "path"):match("[^.]+$") end
	local path = rawget(t, "path") .. "." .. k
	if not enumCache[path] then
		enumCache[path] = setmetatable({ path = path }, EnumItem)
	end
	return enumCache[path]
end
EnumItem.__tostring = function(t) return rawget(t, "path") end
local Enum = setmetatable({ path = "Enum" }, EnumItem)

local RandomT = {}
RandomT.__index = RandomT
function RandomT.NextNumber(self, lo, hi)
	self.s = (self.s * 1103515245 + 12345) % 2147483648
	local u = (self.s // 8) / 268435456
	if lo then return lo + (hi - lo) * u end
	return u
end
function RandomT.NextInteger(self, lo, hi)
	return lo + math.floor(self:NextNumber() * (hi - lo + 1))
end

-- ------------------------------------------------------------------ signals and threads
local Signal = {}
Signal.__index = Signal
local function signal()
	return setmetatable({ list = {} }, Signal)
end
function Signal.Connect(self, f)
	local c = { f = f, Connected = true }
	c.Disconnect = function(me)
		me.Connected = false
		local i = table.find(self.list, me)
		if i then table.remove(self.list, i) end
	end
	table.insert(self.list, c)
	return c
end
function Signal.Fire(self, ...)
	for _, c in table.clone(self.list) do
		if c.Connected then c.f(...) end
	end
end
local function resume(co, ...)
	local ok, wait = coroutine.resume(co, ...)
	if not ok then
		error("thread: " .. tostring(wait))
	end
	if coroutine.status(co) ~= "dead" then
		table.insert(threads, { at = clock + (wait or 0), co = co })
	end
end
local task = {}
function task.spawn(f, ...)
	local co = if type(f) == "thread" then f else coroutine.create(f)
	resume(co, ...)
	return co
end
function task.defer(f, ...)
	local args = { ... }
	table.insert(threads, { at = clock, co = coroutine.create(function() f(table.unpack(args)) end) })
end
function task.delay(t, f)
	table.insert(threads, { at = clock + t, co = coroutine.create(f) })
end
function task.wait(t)
	coroutine.yield(math.max(t or 0, 1 / 60))
	return t
end
function task.cancel() end

-- ------------------------------------------------------------------ instances
local Inst, Methods = {}, {}
local GUI = { Position = ud2(), Size = ud2(), AnchorPoint = v2(), Rotation = 0, Visible = true, ZIndex = 1, BackgroundTransparency = 0, BackgroundColor3 = c3(0.64, 0.64, 0.64), ClipsDescendants = false, Active = false }
local IMAGE = { ImageTransparency = 0, ImageColor3 = c3(1, 1, 1), IsLoaded = true, ImageRectOffset = v2(), ImageRectSize = v2(), SliceScale = 1 }
local TEXT = { Text = "Label", TextSize = 14, TextColor3 = c3(), TextTransparency = 0, TextStrokeTransparency = 1, TextScaled = false }
local function merge(...)
	local out = {}
	for _, t in { ... } do
		for k, v in t do out[k] = v end
	end
	return out
end
local DEFAULT = {
	Frame = GUI,
	CanvasGroup = merge(GUI, { GroupTransparency = 0 }),
	ImageLabel = merge(GUI, IMAGE),
	ImageButton = merge(GUI, IMAGE),
	TextLabel = merge(GUI, TEXT),
	TextButton = merge(GUI, TEXT),
	UIScale = { Scale = 1 },
	UIStroke = { Thickness = 1, Transparency = 0, Color = c3(), Enabled = true },
	UIGradient = { Rotation = 0, Offset = v2(), Enabled = true },
	ScreenGui = { Enabled = true, DisplayOrder = 0 },
	BlurEffect = { Size = 0, Enabled = true },
}
local ISA = {
	Frame = "GuiObject", CanvasGroup = "GuiObject", ImageLabel = "GuiObject", ImageButton = "GuiObject", TextLabel = "GuiObject", TextButton = "GuiObject",
	UIScale = "UIBase", UIStroke = "UIBase", UIGradient = "UIBase", UICorner = "UIBase", UITextSizeConstraint = "UIBase", UIPadding = "UIBase", UIListLayout = "UIBase",
	ScreenGui = "LayerCollector", SurfaceGui = "LayerCollector",
}
local VIEW = { w = 1104, h = 624, inset = 36 }
local abs
local function advance(text, font, size)
	local t = FONTS[font] or FONTS.fredoka
	local w = 0
	for i = 1, #text do
		w += t.adv[string.byte(text, i)] or t.adv[111]
	end
	return w * size / t.line
end
local function fontOf(face)
	if not face then return "fredoka" end
	if string.find(face.Family, "Fredoka") then return "fredoka" end
	local w = tostring(face.Weight)
	return if string.find(w, "ExtraBold") then "n800" elseif string.find(w, "SemiBold") then "n600" else "n700"
end
local SIGNALS = { MouseButton1Down = true, MouseButton1Up = true, TouchTap = true, SelectionGained = true, SelectionLost = true, AncestryChanged = true, InputBegan = true, InputEnded = true, InputChanged = true, Activated = true, MouseButton1Click = true, MouseEnter = true, MouseLeave = true, Heartbeat = true, RenderStepped = true, WindowFocusReleased = true, ChildAdded = true, Destroying = true, LastInputTypeChanged = true }
Inst.__index = function(self, k)
	local m = Methods[k]
	if m then return m end
	local props = rawget(self, "_p")
	local v = props[k]
	if v ~= nil then return v end
	if k == "Parent" then return nil end
	if SIGNALS[k] then
		props[k] = signal()
		return props[k]
	end
	if k == "AbsoluteSize" or k == "AbsolutePosition" then
		local a = abs(self)
		return if k == "AbsoluteSize" then v2(a.w, a.h) else v2(a.x, a.y)
	end
	if k == "TextBounds" then
		local s = props.TextSize or 14
		return v2(math.ceil(advance(props.Text or "", fontOf(props.FontFace), s)), s)
	end
	local d = DEFAULT[props.ClassName]
	if d and d[k] ~= nil then return d[k] end
	for _, c in rawget(self, "_c") do
		if rawget(c, "_p").Name == k then return c end
	end
	return nil
end
Inst.__newindex = function(self, k, v)
	local props = rawget(self, "_p")
	if k == "Parent" then
		local old = props.Parent
		if old then
			local list = rawget(old, "_c")
			local i = table.find(list, self)
			if i then table.remove(list, i) end
		end
		if v then table.insert(rawget(v, "_c"), self) end
	end
	props[k] = v
end
local function make(class, name, parent)
	local self = setmetatable({ _p = { ClassName = class, Name = name or class }, _c = {}, _a = {} }, Inst)
	if parent then self.Parent = parent end
	return self
end
function Methods.FindFirstChild(self, name, deep)
	for _, c in rawget(self, "_c") do
		if c.Name == name then return c end
	end
	if deep then
		for _, c in rawget(self, "_c") do
			local f = c:FindFirstChild(name, true)
			if f then return f end
		end
	end
	return nil
end
function Methods.FindFirstChildOfClass(self, class)
	for _, c in rawget(self, "_c") do
		if c.ClassName == class then return c end
	end
	return nil
end
function Methods.WaitForChild(self, name) return assert(self:FindFirstChild(name), "no child " .. name) end
function Methods.GetChildren(self) return table.clone(rawget(self, "_c")) end
function Methods.GetDescendants(self)
	local out = {}
	for _, c in rawget(self, "_c") do
		table.insert(out, c)
		for _, d in c:GetDescendants() do table.insert(out, d) end
	end
	return out
end
function Methods.IsA(self, class) return self.ClassName == class or ISA[self.ClassName] == class end
function Methods.IsDescendantOf(self, what)
	local p = self.Parent
	while p do
		if p == what then return true end
		p = p.Parent
	end
	return false
end
function Methods.GetAttribute(self, k) return rawget(self, "_a")[k] end
function Methods.SetAttribute(self, k, v) rawget(self, "_a")[k] = v end
function Methods.ClearAllChildren(self)
	for _, c in table.clone(rawget(self, "_c")) do c:Destroy() end
end
function Methods.Destroy(self)
	self.Parent = nil
	for _, c in table.clone(rawget(self, "_c")) do c:Destroy() end
end
local changed = setmetatable({}, { __mode = "k" })
function Methods.GetPropertyChangedSignal(self, k)
	changed[self] = changed[self] or {}
	changed[self][k] = changed[self][k] or signal()
	return changed[self][k]
end
function Methods.GetAttributeChangedSignal() return signal() end

function abs(self)
	local class = self.ClassName
	if ISA[class] == "LayerCollector" then
		if self.ScreenInsets == Enum.ScreenInsets.None then
			return { x = 0, y = -VIEW.inset, w = VIEW.w, h = VIEW.h + VIEW.inset, s = 1 }
		end
		return { x = 0, y = 0, w = VIEW.w, h = VIEW.h, s = 1 }
	end
	local p = self.Parent
	if not p then return { x = 0, y = 0, w = 0, h = 0, s = 1 } end
	local a = abs(p)
	local s = a.s
	local own = self:FindFirstChildOfClass("UIScale")
	local k = if own then own.Scale else 1
	local size, pos, anchor = self.Size, self.Position, self.AnchorPoint
	local w = (size.X.Scale * a.w + size.X.Offset * s) * k
	local h = (size.Y.Scale * a.h + size.Y.Offset * s) * k
	return { x = a.x + pos.X.Scale * a.w + pos.X.Offset * s - anchor.X * w, y = a.y + pos.Y.Scale * a.h + pos.Y.Offset * s - anchor.Y * h, w = w, h = h, s = s * k }
end

-- ------------------------------------------------------------------ services and globals
local game = make("DataModel", "game")
local services = {}
local function service(name)
	if not services[name] then services[name] = make(name, name, game) end
	return services[name]
end
function Methods.GetService(_, name) return service(name) end
local workspace = make("Workspace", "Workspace", game)
workspace.CurrentCamera = make("Camera", "Camera", workspace)
local Run = service("RunService")
rawget(Run, "_p").IsStudio = function() return false end
rawget(Run, "_p").IsClient = function() return true end
local bound = {}
rawget(Run, "_p").BindToRenderStep = function(_, name, _pr, f) bound[name] = f end
rawget(Run, "_p").UnbindFromRenderStep = function(_, name) bound[name] = nil end
local GuiService = service("GuiService")
rawget(GuiService, "_p").GetGuiInset = function() return v2(0, VIEW.inset) end
GuiService.ReducedMotionEnabled = false
local UIS = service("UserInputService")
UIS.PreferredInput = Enum.PreferredInput.KeyboardAndMouse
-- A tween that never runs: what one moves stays where it was.
rawget(service("TweenService"), "_p").Create = function() return { Play = function() end, Cancel = function() end } end
local PlayerGui = make("PlayerGui", "PlayerGui", game)
local warnings = {}

local GLOBALS = setmetatable({
	game = game, workspace = workspace, task = task, Enum = Enum,
	os = setmetatable({ clock = function() return clock end }, { __index = os }),
	Instance = { new = function(class) return make(class) end },
	Vector2 = { new = v2, zero = v2(), one = v2(1, 1) },
	Vector3 = { new = v3, zero = v3(), one = v3(1, 1, 1) },
	UDim = { new = function(s, o) return { Scale = s or 0, Offset = o or 0 } end },
	UDim2 = { new = ud2, fromScale = function(x, y) return ud2(x, 0, y, 0) end, fromOffset = function(x, y) return ud2(0, x, 0, y) end },
	Color3 = {
		new = c3,
		fromRGB = function(r, g, b) return c3(r / 255, g / 255, b / 255) end,
		fromHex = function(hex)
			local h = string.gsub(hex, "#", "")
			return c3(tonumber(string.sub(h, 1, 2), 16) / 255, tonumber(string.sub(h, 3, 4), 16) / 255, tonumber(string.sub(h, 5, 6), 16) / 255)
		end,
	},
	Rect = { new = function(a, b, c, d) return { Min = v2(a, b), Max = v2(c, d), Width = c - a, Height = d - b } end },
	Font = { new = function(f, w, s) return { Family = f, Weight = w or Enum.FontWeight.Regular, Style = s } end },
	NumberSequence = { new = function(a, b)
		if type(a) == "number" then return { Keypoints = { { Time = 0, Value = a }, { Time = 1, Value = b or a } } } end
		return { Keypoints = a }
	end },
	NumberSequenceKeypoint = { new = function(t, v) return { Time = t, Value = v } end },
	ColorSequence = { new = function(a, b)
		if a.R then return { Keypoints = { { Time = 0, Value = a }, { Time = 1, Value = b or a } } } end
		return { Keypoints = a }
	end },
	ColorSequenceKeypoint = { new = function(t, v) return { Time = t, Value = v } end },
	TweenInfo = { new = function(...) return { ... } end },
	Random = { new = function(seed) return setmetatable({ s = (seed or 1) * 7919 + 17 }, RandomT) end },
	CFrame = { new = function() return {} end },
	typeof = function(v)
		local m = getmetatable(v)
		return if m == Inst then "Instance" elseif m == V2 then "Vector2" elseif m == V3 then "Vector3" elseif m == UD2 then "UDim2" elseif m == C3 then "Color3" else type(v)
	end,
	warn = function(...)
		local t = {}
		for _, x in { ... } do table.insert(t, tostring(x)) end
		table.insert(warnings, string.format("%.2f %s", clock, table.concat(t, " ")))
	end,
}, { __index = REAL_G })

-- Pictures: the ones film.py has. Everything else is reported missing, as in the game.
local ArtStub = {}
function ArtStub.has(name) return PICTURES[name] ~= nil end
function ArtStub.apply(label, name)
	rawget(label, "_p").Art = name
	return PICTURES[name] ~= nil
end
function ArtStub.preload() end
function ArtStub.release() end
function ArtStub.restore() end
function ArtStub.size(name) local p = PICTURES[name] return p and v2(p[1], p[2]) end
function ArtStub.aspect(name, f) local p = PICTURES[name] return if p then p[1] / p[2] else f end

local sourceOf, loaded = {}, {}
for dir, at in { ["src/shared/"] = { service("ReplicatedStorage"), "Shared" }, ["src/client/"] = { service("StarterPlayer"), "Client" } } do
	local folder = make("Folder", at[2], at[1])
	for path, source in SOURCES do
		if string.sub(path, 1, #dir) == dir then
			local parts = string.split(string.sub(path, #dir + 1), "/")
			local parent = folder
			for i = 1, #parts - 1 do
				parent = parent:FindFirstChild(parts[i]) or make("Folder", parts[i], parent)
			end
			local inst = make("ModuleScript", (string.gsub(parts[#parts], "%.luau$", "")), parent)
			sourceOf[inst] = { path = path, source = source }
		end
	end
end
GLOBALS.require = function(inst)
	if loaded[inst] == nil then
		local entry = sourceOf[inst]
		if entry.path == "src/shared/Art.luau" then
			loaded[inst] = ArtStub
		else
			local fn, err = loadstring(entry.source, "=" .. entry.path)
			if not fn then error(err, 0) end
			setfenv(fn, setmetatable({ script = inst }, { __index = GLOBALS }))
			loaded[inst] = fn()
		end
	end
	return loaded[inst]
end
local function client(name) return GLOBALS.require(service("StarterPlayer").Client:FindFirstChild(name)) end

-- ------------------------------------------------------------------ a frame
local buf = {}
local function n(x) return string.format("%.2f", x) end
local function rgb(c) return string.format("%d,%d,%d", math.round(c.R * 255), math.round(c.G * 255), math.round(c.B * 255)) end
local function gradient(inst)
	local g = inst:FindFirstChildOfClass("UIGradient")
	if not g or g.Enabled == false then return "" end
	local t, c = {}, {}
	if g.Transparency then
		for _, k in g.Transparency.Keypoints do table.insert(t, "[" .. n(k.Time) .. "," .. n(k.Value) .. "]") end
	end
	if g.Color then
		for _, k in g.Color.Keypoints do table.insert(c, "[" .. n(k.Time) .. ',"' .. rgb(k.Value) .. '"]') end
	end
	return string.format(',"g":{"r":%s,"x":%s,"y":%s,"t":[%s],"c":[%s]}', n(g.Rotation), string.format("%.4f", g.Offset.X), string.format("%.4f", g.Offset.Y), table.concat(t, ","), table.concat(c, ","))
end
local function corner(inst, w, h, s)
	local c = inst:FindFirstChildOfClass("UICorner")
	if not c then return 0 end
	local r = c.CornerRadius or { Scale = 0, Offset = 8 }
	return math.min(r.Scale * math.min(w, h) + r.Offset * s, math.min(w, h) / 2)
end
local function walk(inst, px, py, pw, ph, ps, m, dim)
	if inst.Visible == false then return end
	local own = inst:FindFirstChildOfClass("UIScale")
	local k = if own then own.Scale else 1
	local size, pos, anchor = inst.Size, inst.Position, inst.AnchorPoint
	local w = (size.X.Scale * pw + size.X.Offset * ps) * k
	local h = (size.Y.Scale * ph + size.Y.Offset * ps) * k
	local x = px + pos.X.Scale * pw + pos.X.Offset * ps - anchor.X * w
	local y = py + pos.Y.Scale * ph + pos.Y.Offset * ps - anchor.Y * h
	local s = ps * k
	local rot = inst.Rotation
	if rot ~= 0 then
		-- Turned about its middle, everything in it with it.
		local a = math.rad(rot)
		local c, sn = math.cos(a), math.sin(a)
		local cx, cy = x + w / 2, y + h / 2
		local r = { c, sn, -sn, c, cx - c * cx + sn * cy, cy - sn * cx - c * cy }
		m = {
			m[1] * r[1] + m[3] * r[2], m[2] * r[1] + m[4] * r[2],
			m[1] * r[3] + m[3] * r[4], m[2] * r[3] + m[4] * r[4],
			m[1] * r[5] + m[3] * r[6] + m[5], m[2] * r[5] + m[4] * r[6] + m[6],
		}
	else
		-- The engine puts unturned pieces on whole pixels.
		if m[2] == 0 then
			local x1, y1 = math.round(x + w), math.round(y + h)
			x, y = math.round(x), math.round(y)
			w, h = x1 - x, y1 - y
		end
	end
	if inst.ClassName == "CanvasGroup" then dim *= 1 - inst.GroupTransparency end
	local head = string.format('"m":[%.4f,%.4f,%.4f,%.4f,%.2f,%.2f],"b":[%.2f,%.2f,%.2f,%.2f]', m[1], m[2], m[3], m[4], m[5], m[6], x, y, w, h)
	local round = corner(inst, w, h, s)
	local a = (1 - inst.BackgroundTransparency) * dim
	if a > 0.002 and w > 0 and h > 0 then
		table.insert(buf, string.format('{"k":"r",%s,"c":"%s","a":%.3f,"q":%.1f%s}', head, rgb(inst.BackgroundColor3), a, round, gradient(inst)))
	end
	local class = inst.ClassName
	local line = inst:FindFirstChildOfClass("UIStroke")
	if line and (line.Enabled == false or line.Transparency >= 0.998) then line = nil end
	if (class == "ImageLabel" or class == "ImageButton") and inst.Art and PICTURES[inst.Art] then
		local ia = (1 - inst.ImageTransparency) * dim
		if ia > 0.002 and w > 0 and h > 0 then
			local o, r = inst.ImageRectOffset, inst.ImageRectSize
			local extra = ""
			if inst.ScaleType == Enum.ScaleType.Slice and inst.SliceCenter then
				local c = inst.SliceCenter
				extra = string.format(',"s":[%d,%d,%d,%d,%.4f]', c.Min.X, c.Min.Y, c.Max.X, c.Max.Y, inst.SliceScale)
			elseif inst.ScaleType == Enum.ScaleType.Fit then
				extra = ',"f":1'
			end
			table.insert(buf, string.format('{"k":"i",%s,"n":"%s","a":%.3f,"c":"%s","o":[%.2f,%.2f,%.2f,%.2f]%s%s}', head, inst.Art, ia, rgb(inst.ImageColor3), o.X, o.Y, r.X, r.Y, extra, gradient(inst)))
		end
	elseif (class == "TextLabel" or class == "TextButton") and inst.Text ~= "" then
		local ta = (1 - inst.TextTransparency) * dim
		if ta > 0.002 then
			local font = fontOf(inst.FontFace)
			local px1 = inst.TextSize * s
			if inst.TextScaled then
				local lim = inst:FindFirstChildOfClass("UITextSizeConstraint")
				px1 = math.min(h, w / math.max(0.01, advance(inst.Text, font, 1)))
				if lim then px1 = math.clamp(px1, lim.MinTextSize, lim.MaxTextSize) end
			end
			local st = ""
			if line then
				local thick = if line.StrokeSizingMode == Enum.StrokeSizingMode.ScaledSize then line.Thickness * px1 else line.Thickness
				st = string.format(',"l":["%s",%.2f,%.3f]', rgb(line.Color), thick, (1 - line.Transparency) * dim)
			end
			local al = tostring(inst.TextXAlignment or "Center"):match("[^.]+$")
			table.insert(buf, string.format('{"k":"t",%s,"t":%s,"f":"%s","z":%.2f,"c":"%s","a":%.3f,"h":"%s"%s%s}', head, '"' .. string.gsub(inst.Text, '"', "'") .. '"', font, px1, rgb(inst.TextColor3), ta, al, st, gradient(inst)))
		end
	end
	if line and class ~= "TextLabel" and class ~= "TextButton" then
		table.insert(buf, string.format('{"k":"l",%s,"c":"%s","a":%.3f,"w":%.2f,"q":%.1f}', head, rgb(line.Color), (1 - line.Transparency) * dim, line.Thickness, round))
	end
	local kids = {}
	for i, c in rawget(inst, "_c") do
		if ISA[c.ClassName] == "GuiObject" then table.insert(kids, { c, c.ZIndex, i }) end
	end
	if #kids > 0 then
		table.sort(kids, function(p, q) return if p[2] ~= q[2] then p[2] < q[2] else p[3] < q[3] end)
		if inst.ClipsDescendants then table.insert(buf, string.format('{"k":"c",%s}', head)) end
		for _, c in kids do walk(c[1], x, y, w, h, s, m, dim) end
		if inst.ClipsDescendants then table.insert(buf, '{"k":"p"}') end
	end
end
local function shoot(extra)
	table.clear(buf)
	local screens = {}
	for _, g in PlayerGui:GetChildren() do
		if g.ClassName == "ScreenGui" and g.Enabled then table.insert(screens, g) end
	end
	table.sort(screens, function(a, b) return a.DisplayOrder < b.DisplayOrder end)
	for _, g in screens do
		local kids = {}
		for i, c in g:GetChildren() do
			if ISA[c.ClassName] == "GuiObject" then table.insert(kids, { c, c.ZIndex, i }) end
		end
		table.sort(kids, function(p, q) return if p[2] ~= q[2] then p[2] < q[2] else p[3] < q[3] end)
		local a = abs(g)
		for _, c in kids do walk(c[1], a.x, a.y, a.w, a.h, 1, { 1, 0, 0, 1, 0, 0 }, 1) end
	end
	print("F{" .. extra .. ',"d":[' .. table.concat(buf, ",") .. "]}")
end
-- One step of the clock, in Roblox's order: the render steps, threads that are due, the motions.
local function tick(dt)
	clock += dt
	for _, f in table.clone(bound) do f(dt) end
	for i = #threads, 1, -1 do
		local th = threads[i]
		if th.at <= clock then
			table.remove(threads, i)
			resume(th.co)
		end
	end
	Run.Heartbeat:Fire(dt)
end
