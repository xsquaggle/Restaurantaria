--!strict
-- The chef profile pill in the shared HUD (Astra's QA round 2, HUD-01, relayed by Lawson
-- 2026-12-03): the player's own Roblox headshot, their level and a teal XP bar, on the HUD's
-- cream pill. Informational: it takes no input. HudPlan decides the words and the sizes.
--
-- Supplied art: ui_hud_pill (the cream pill of the day and wallet), ui_xp_track and ui_xp_fill
-- (the shift summary's own bar, revealed by clipping, never squeezed). The portrait is the
-- player's real headshot from Roblox's thumbnails. DECLARED STAND-INS, code-drawn UI marks: the
-- portrait slot's plain mint disc and thin teal rim while the headshot loads (Astra's proof
-- shows a silhouette there; requested as AR-56 in ART-REQUESTS-PENDING.md). Nothing else is
-- drawn here.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Art = require(ReplicatedStorage.Shared.Art)
local Assets = require(ReplicatedStorage.Shared.Assets)
local HudPlan = require(script.Parent.HudPlan)
local Motion = require(script.Parent.Motion)
local MotionPlan = require(script.Parent.MotionPlan)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)

local ChefPill = {}

local SLOT = Color3.fromHex("#CFE6DC")
local RIM = Color3.fromHex("#1D6B70")
ChefPill.RETRY_SECONDS = 2
ChefPill.RETRIES = 3

export type Pill = {
	frame: ImageLabel,
	level: TextLabel,
	fraction: TextLabel,
	-- `land`: the XP has just been won, so the bar fills to it (from empty on a new level) and
	-- the pill pops; without it the pill shows the value at once.
	set: (Pill, HudPlan.Chef, boolean?) -> (),
	layout: (Pill, { mode: string, width: number, portrait: number, bar: number, textW: number }) -> (),
}

-- The headshot of `userId`, asked for once and again while Roblox says it is not ready yet
-- (a new avatar can take a few seconds). The slot keeps its size and its plain disc
-- throughout; a refused or impossible request (a Studio test player has no avatar) leaves the
-- disc. A label whose HUD has been rebuilt is left alone. The answer is kept per player, so a
-- rebuilt HUD (every resize, every new shift) shows the portrait at once and asks nothing.
local headshots: { [number]: { content: string, ready: boolean } } = {}
local function loadHeadshot(image: ImageLabel, userId: number)
	task.spawn(function()
		for attempt = 1, ChefPill.RETRIES do
			local ok, content, ready = pcall(function()
				return Players:GetUserThumbnailAsync(userId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size150x150)
			end)
			local good = ok and type(content) == "string" and content ~= ""
			if good then
				headshots[userId] = { content = content, ready = ready == true }
			end
			if not image.Parent then
				return
			end
			if good then
				image.Image = content
				image.Visible = true
				if ready then
					return
				end
			end
			if attempt < ChefPill.RETRIES then
				task.wait(ChefPill.RETRY_SECONDS)
			end
		end
	end)
end

function ChefPill.new(parent: Instance, pillH: number, compact: boolean, order: number): Pill
	Art.preload({ "ui_xp_track", "ui_xp_fill" })
	local frame = Ui.new("ImageLabel", {
		Name = "Chef",
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = Assets.Meta.hudPill.slice,
		SliceScale = pillH / Assets.Meta.hudPill.height,
		Size = UDim2.fromOffset(0, pillH),
		LayoutOrder = order,
		Parent = parent,
	})
	Art.apply(frame, "ui_hud_pill")
	-- The portrait slot: the same circle before, while and after the headshot loads.
	local slot = Ui.new("Frame", {
		Name = "Portrait",
		BackgroundColor3 = SLOT,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0, 0.5),
		ZIndex = 2,
		Parent = frame,
	}, {
		Ui.new("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		Ui.new("UIStroke", { Color = RIM, Thickness = if compact then 1.5 else 2 }),
		Ui.new("UIAspectRatioConstraint", { AspectRatio = 1 }),
	})
	local face = Ui.new("ImageLabel", {
		Name = "Headshot",
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Crop,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		ZIndex = 3,
		Parent = slot,
	}, { Ui.new("UICorner", { CornerRadius = UDim.new(0.5, 0) }) })
	local player = Players.LocalPlayer
	if player and player.UserId > 0 then
		local known = headshots[player.UserId]
		if known then
			face.Image = known.content
			face.Visible = true
		end
		if not (known and known.ready) then
			loadHeadshot(face, player.UserId)
		end
	end
	local textSize = if compact then 16 else 22
	local level = Ui.text({
		Name = "Level",
		Text = "Level 1",
		FontFace = Theme.Font.display,
		TextSize = textSize,
		TextColor3 = Theme.Colour.labelStroke,
		TextWrapped = false,
		ZIndex = 2,
		Parent = frame,
	})
	-- The exact fraction ("24 / 100 XP"), shown on a wide screen only.
	local fraction = Ui.text({
		Name = "Fraction",
		Text = "0 / 60 XP",
		FontFace = Theme.Font.bodyBold,
		TextSize = 16,
		TextColor3 = Theme.Colour.ink,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextWrapped = false,
		Visible = false,
		ZIndex = 2,
		Parent = frame,
	})
	local meta, fillMeta = Assets.Meta.xpTrack, Assets.Meta.xpFill
	-- The track art is 128 px tall with its well 68 px inside; drawn so the well is about 9 px
	-- on a phone and 10 px on a wide screen.
	local trackH = if compact then 16 else 18
	local s = trackH / meta.height
	local insetX, insetY = math.round(meta.insetX * s), math.round(meta.insetY * s)
	local fillH = trackH - insetY * 2
	local track = Ui.new("ImageLabel", {
		Name = "XpTrack",
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = meta.slice,
		SliceScale = s,
		ZIndex = 2,
		Parent = frame,
	})
	Art.apply(track, "ui_xp_track")
	local clip = Ui.new("Frame", {
		Name = "FillClip",
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Position = UDim2.fromOffset(insetX, insetY),
		Size = UDim2.fromOffset(0, fillH),
		ZIndex = 3,
		Parent = track,
	})
	local fill = Ui.new("ImageLabel", {
		Name = "Fill",
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = fillMeta.slice,
		SliceScale = fillH / fillMeta.height,
		ZIndex = 3,
		Parent = clip,
	})
	Art.apply(fill, "ui_xp_fill")

	local pill = {} :: Pill
	pill.frame = frame
	pill.level = level
	pill.fraction = fraction
	local shown: HudPlan.Chef? = nil
	local mode = ""
	local fillW = 0
	local fillKey = Motion.keyOf(clip, "fill")
	local function bar(share: number, span: number)
		clip.Size = UDim2.fromOffset(math.floor(fillW * share + 0.5), fillH)
		fill.Visible = share > 0
		fraction.Text = string.format("%d / %d XP", math.floor(share * span + 0.5), span)
	end
	local function draw()
		local c = shown
		if not c then
			return
		end
		level.Text = if mode == "mini" then c.shortText else c.levelText
		-- A fill on its way keeps the bar (it ends on these same values).
		if not Motion.isRunning(fillKey) then
			bar(c.share, c.span)
			fraction.Text = c.fraction
		end
	end
	function pill.set(_self: Pill, c: HudPlan.Chef, land: boolean?)
		local from = shown
		shown = c
		Motion.stop(fillKey, false)
		if land and from and fillW > 0 and not Motion.reduced() then
			local start = if from.level == c.level then math.min(from.share, c.share) else 0
			Motion.run(fillKey, 0.5, function(p)
				bar(start + (c.share - start) * MotionPlan.easeOut(p), c.span)
			end, draw)
			Motion.pop(Motion.scale(frame), 1, 1.1, 0.3)
		end
		draw()
	end
	function pill.layout(_self: Pill, plan: { mode: string, width: number, portrait: number, bar: number, textW: number })
		mode = plan.mode
		frame.Size = UDim2.fromOffset(plan.width, pillH)
		slot.Position = UDim2.new(0, 3, 0.5, 0)
		slot.Size = UDim2.fromOffset(plan.portrait, plan.portrait)
		local x = 3 + plan.portrait + 6
		-- The level's line over the bar, the two centred in the pill together.
		local lineH = textSize + 2
		local top = math.max(0, math.floor((pillH - (lineH + trackH - insetY)) / 2))
		-- A pixel apart each way: the words' feet stood on the track (device pass 2026-12-18).
		level.Position = UDim2.fromOffset(x, top - 1)
		level.Size = UDim2.fromOffset(plan.textW, lineH)
		fraction.Visible = plan.mode == "wide"
		fraction.Position = UDim2.fromOffset(x, top - 1)
		fraction.Size = UDim2.fromOffset(plan.textW, lineH)
		track.Position = UDim2.fromOffset(x, top + lineH - insetY + 1)
		track.Size = UDim2.fromOffset(plan.bar, trackH)
		fillW = plan.bar - insetX * 2
		fill.Size = UDim2.fromOffset(fillW, fillH)
		draw()
	end
	return pill
end

return ChefPill
