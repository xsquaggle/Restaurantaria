-- Device pass check (phone, notched phone, iPad, desktop). Run in the Client datamodel during
-- play with the device simulator on the device to check; it is kept in _G.DeviceAudit so later
-- calls in the same play session are one line: `return _G.DeviceAudit("what is on screen")`.
-- Reports faults only, measured on what is drawn: text under 14 px and under 16 px (UIScale and
-- TextScaled solved), text that does not fit its box, text or controls outside the screen or
-- outside the device's safe area, touch areas under 48 px, texts drawn over each other, and
-- controls that cover each other. Read-only. tools/PhoneAudit.luau lists everything instead.
_G.DeviceAudit = function(title: string?): string
	local GuiService = game:GetService("GuiService")
	local Players = game:GetService("Players")
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local viewport = workspace.CurrentCamera.ViewportSize
	local topInset = GuiService:GetGuiInset()

	-- The device's safe area, from a probe ScreenGui that respects only the device's cut-outs.
	local probeGui = Instance.new("ScreenGui")
	probeGui.Name = "DeviceAuditProbe"
	probeGui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	probeGui.Parent = playerGui
	local probe = Instance.new("Frame")
	probe.BackgroundTransparency = 1
	probe.Size = UDim2.fromScale(1, 1)
	probe.Parent = probeGui
	task.wait()
	task.wait()
	local safeMin = probe.AbsolutePosition + topInset
	local safeMax = safeMin + probe.AbsoluteSize
	probeGui:Destroy()

	local function shown(o: Instance): boolean
		local p: Instance? = o
		while p and p ~= playerGui do
			if p:IsA("GuiObject") and not p.Visible then
				return false
			elseif p:IsA("LayerCollector") and not p.Enabled then
				return false
			elseif p:IsA("CanvasGroup") and p.GroupTransparency > 0.95 then
				return false
			end
			p = p.Parent
		end
		return true
	end
	local function scaleAbove(o: Instance): number
		local k = 1
		local p: Instance? = o
		while p and p ~= playerGui do
			local s = p:FindFirstChildOfClass("UIScale")
			if s then
				k *= s.Scale
			end
			p = p.Parent
		end
		return k
	end
	local function path(o: Instance): string
		return (o:GetFullName():gsub("^.-PlayerGui%.", ""):gsub("^Restaurantaria%.Root%.", ""))
	end
	-- The clip rectangle of everything above an object (ClipsDescendants and scrolling frames).
	local function clip(o: Instance): (Vector2, Vector2)
		local lo, hi = Vector2.zero, viewport
		local p = o.Parent
		while p and p ~= playerGui do
			if p:IsA("GuiObject") and (p.ClipsDescendants or p:IsA("CanvasGroup")) then
				local a = p.AbsolutePosition + topInset
				lo, hi = lo:Max(a), hi:Min(a + p.AbsoluteSize)
			end
			p = p.Parent
		end
		return lo, hi
	end

	local texts, inputs, faults = {}, {}, {}
	local function fault(kind: string, text: string)
		faults[kind] = faults[kind] or {}
		table.insert(faults[kind], text)
	end
	local function n2(v: Vector2): string
		return string.format("%d,%d", math.round(v.X), math.round(v.Y))
	end
	for _, d in playerGui:GetDescendants() do
		if not d:IsA("GuiObject") or d:FindFirstAncestorWhichIsA("SurfaceGui") or d:FindFirstAncestor("RestaurantariaDevDiagnostics") or d:FindFirstAncestor("Freecam") then
			continue
		end
		local isText = (d:IsA("TextLabel") or d:IsA("TextButton")) and d.Text ~= "" and d.TextTransparency < 0.95
		local isInput = d:IsA("GuiButton") and d.Active
		if not (isText or isInput) or not shown(d) then
			continue
		end
		local a = d.AbsolutePosition + topInset
		local s = d.AbsoluteSize
		local lo, hi = clip(d)
		if s.X <= 0 or (s.Y <= 0 and not isText) or a.X >= hi.X or a.Y >= hi.Y or a.X + s.X <= lo.X or a.Y + s.Y <= lo.Y then
			continue
		end
		if isText then
			local b = d.TextBounds
			local k = scaleAbove(d)
			local x0 = if d.TextXAlignment == Enum.TextXAlignment.Left then a.X elseif d.TextXAlignment == Enum.TextXAlignment.Right then a.X + s.X - b.X else a.X + (s.X - b.X) / 2
			local y0 = if d.TextYAlignment == Enum.TextYAlignment.Top then a.Y elseif d.TextYAlignment == Enum.TextYAlignment.Bottom then a.Y + s.Y - b.Y else a.Y + (s.Y - b.Y) / 2
			local size = d.TextSize * k
			local how = ""
			if d.TextScaled then
				-- What the engine drew: one line of it is the drawn size.
				local _, breaks = string.gsub(d.Text, "\n", "")
				size = if breaks == 0 and not d.TextWrapped then b.Y else math.min(b.Y, (d:FindFirstChildOfClass("UITextSizeConstraint") :: any or { MaxTextSize = 100 }).MaxTextSize)
				how = " scaled"
			end
			local label = string.format("%q %.1fpx%s at %s in %dx%d %s", d.Text:gsub("\n", "/"):sub(1, 44), size, how, n2(Vector2.new(x0, y0)), s.X, s.Y, path(d))
			if size < 13.95 then
				fault("text under 14", label)
			elseif size < 15.95 then
				fault("text 14-16 (secondary only)", label)
			end
			if not d.TextFits and d.TextTruncate == Enum.TextTruncate.None then
				fault("text does not fit", label)
			elseif d.TextTruncate ~= Enum.TextTruncate.None and not d.TextFits then
				fault("text cut with ...", label)
			end
			local t0, t1 = Vector2.new(x0, y0), Vector2.new(x0 + b.X, y0 + b.Y)
			if t0.X < lo.X - 1 or t0.Y < lo.Y - 1 or t1.X > hi.X + 1 or t1.Y > hi.Y + 1 then
				fault("text clipped or off screen", label)
			elseif t0.X < safeMin.X - 1 or t1.X > safeMax.X + 1 or t1.Y > safeMax.Y + 1 then
				fault("text outside safe area", label)
			end
			table.insert(texts, { o = d, a = t0, b = t1, label = string.format("%q %s", d.Text:gsub("\n", "/"):sub(1, 30), path(d)) })
		end
		if isInput then
			local full = s.X >= viewport.X * 0.9 and s.Y >= viewport.Y * 0.6
			local row = string.format("%dx%d at %s %s", s.X, s.Y, n2(a), path(d))
			if not full then
				if math.min(s.X, s.Y) < 47.5 then
					fault("touch area under 48", row)
				end
				if a.X < safeMin.X - 1 or a.X + s.X > safeMax.X + 1 or a.Y + s.Y > safeMax.Y + 1 or a.Y < -1 then
					fault("control outside safe area", row)
				end
				table.insert(inputs, { o = d, a = a, b = a + s, label = row })
			end
		end
	end
	local function overlap(p: any, q: any, slack: number): boolean
		return math.min(p.b.X, q.b.X) - math.max(p.a.X, q.a.X) > slack and math.min(p.b.Y, q.b.Y) - math.max(p.a.Y, q.a.Y) > slack
	end
	for i = 1, #texts do
		for j = i + 1, #texts do
			if overlap(texts[i], texts[j], 2) then
				fault("texts over each other", texts[i].label .. "  <>  " .. texts[j].label)
			end
		end
	end
	for i = 1, #inputs do
		for j = i + 1, #inputs do
			if overlap(inputs[i], inputs[j], 2) and not inputs[i].o:IsDescendantOf(inputs[j].o) and not inputs[j].o:IsDescendantOf(inputs[i].o) then
				fault("controls over each other", inputs[i].label .. "  <>  " .. inputs[j].label)
			end
		end
	end
	local lines = { string.format("== %s | viewport %s safe %s to %s | texts %d inputs %d", title or "", n2(viewport), n2(safeMin), n2(safeMax), #texts, #inputs) }
	for kind, rows in faults do
		table.insert(lines, string.format("%s: %d", kind, #rows))
		for i, r in rows do
			if i <= 14 then
				table.insert(lines, "   " .. r)
			end
		end
	end
	return table.concat(lines, "\n")
end
return "DeviceAudit ready"
