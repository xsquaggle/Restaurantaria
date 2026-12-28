--!strict
-- Live UI tokens from Style Guide v1 (Astra). Generated art is approximate; these are exact.

local Theme = {}

Theme.Colour = {
	ink = Color3.fromHex("#482C24"),
	paper = Color3.fromHex("#FFF2D7"),
	dough = Color3.fromHex("#E7CE9F"),
	mutedInk = Color3.fromHex("#7D6254"),
	tomato = Color3.fromHex("#C6513D"),
	basil = Color3.fromHex("#5B7D48"),
	oven = Color3.fromHex("#E6A143"),
	action = Color3.fromHex("#1D6B70"),
	actionPressed = Color3.fromHex("#175A60"),
	actionEdge = Color3.fromHex("#69B6B3"),
	disabled = Color3.fromHex("#C7B79C"),
	white = Color3.new(1, 1, 1),
	-- Live labels on Astra's V2 art (UI V2 integration proof 01 README).
	label = Color3.fromHex("#FFF8E8"),
	labelStroke = Color3.fromHex("#643027"),
	labelDisabled = Color3.fromHex("#40241F"),
	-- Dark live text on the mint standby button (response 6 manifest).
	labelStandby = Color3.fromHex("#40241F"),
	-- Success green (Lawson 2026-12-01: "pop up on the screen in green text saying
	-- 'Excellent'"). Proposals: success on the cream card, praise with an ink outline for the
	-- big "Excellent" word over the station.
	success = Color3.fromHex("#2E8040"),
	-- The red of a fault's flash (a cut that did not go all the way through): brighter than
	-- tomato, so it reads on the pizza. A proposal.
	fault = Color3.fromHex("#FF4632"),
	praise = Color3.fromHex("#4CC35A"),
	-- Scene stand-ins until station art exists.
	wall = Color3.fromHex("#F3E2C4"),
	wallShade = Color3.fromHex("#DBC498"), -- the painted Order room's wall beside its window
	counter = Color3.fromHex("#B98A5E"),
	tile = Color3.fromHex("#EAD7B5"),
}

Theme.Font = {
	display = Font.new("rbxasset://fonts/families/FredokaOne.json"),
	-- Rounded body face to sit with Fredoka; its larger x-height keeps TextSize 14 legible.
	body = Font.new("rbxasset://fonts/families/Nunito.json", Enum.FontWeight.SemiBold),
	bodySemi = Font.new("rbxasset://fonts/families/Nunito.json", Enum.FontWeight.Bold),
	bodyBold = Font.new("rbxasset://fonts/families/Nunito.json", Enum.FontWeight.ExtraBold),
}

Theme.Motion = {
	press = 0.08,
	release = 0.11,
	station = 0.14,
	status = 0.16,
	nudge = 0.45,
	repeatGuard = 0.35,
	-- The order result card no longer times out (ResultLines.STAYS_UNTIL_DISMISSED, 2026-12-01).
	toastSeconds = 4.5,
}

-- ------------------------------------------------------------------------------------------
-- THE HOUSE LOOK (STYLE.md). Set 2026-12-21 from the level-up Lawson approved (picture of
-- 2026-12-20, moving preview of 2026-12-21). Every screen takes its lettering, light and
-- press colours from here; a screen file holds no colour of its own.

-- Chunky lettering in live text: a face tinted top to bottom with an outline, standing on a
-- darker side below it. `stroke` and `depth` are shares of the text's size, so the weight
-- holds on every screen. The colours are read from the approved picture.
export type LetterStyle = { top: Color3, bottom: Color3, outline: Color3, side: Color3, stroke: number, depth: number }
local function letters(top: string, bottom: string, outline: string, side: string, stroke: number, depth: number): LetterStyle
	return { top = Color3.fromHex(top), bottom = Color3.fromHex(bottom), outline = Color3.fromHex(outline), side = Color3.fromHex(side), stroke = stroke, depth = depth }
end
Theme.Lettering = {
	-- A screen's title and other hero words: cream on brown.
	word = letters("#FFFDF4", "#F4BE84", "#482011", "#8A4320", 0.055, 0.1),
	-- The one thing on a screen that was won or counts: gold.
	number = letters("#FFEA5A", "#F5981B", "#482011", "#9A4A12", 0.055, 0.1),
	-- A name on a card or a button face.
	name = letters("#FFFEFA", "#FFEBC4", "#482011", "#8A4320", 0.075, 0.1),
	-- A stamp of success ("UNLOCKED!", "Excellent"): green.
	stamp = letters("#CBFD84", "#7CF25C", "#104824", "#0B3518", 0.07, 0.09),
	-- A fault the player can put right at once ("Incomplete, redo"): red, the game's only red
	-- besides Burnt. A proposal: no red lettering is in the approved picture.
	fault = letters("#FFE3D8", "#FF8D6E", "#5C1A12", "#8A2B1D", 0.07, 0.09),
	-- A number about to be replaced: pale, so the gold one that knocks it away is the hero.
	pale = letters("#FFFDF4", "#EADCC4", "#8A6A55", "#B79C86", 0.055, 0.1),
}

-- Light and touch. Light is warm and sits behind the hero; a press warms, it never greys.
Theme.Light = {
	ray = Color3.fromRGB(255, 232, 168),
	edge = Color3.fromRGB(255, 212, 120),
	flash = Color3.fromHex("#FFF7E0"),
	pressTint = Color3.fromHex("#E9A24A"),
	pressTintStrength = 0.24,
	-- Words on the mint pill and the green strip.
	onMint = Color3.fromHex("#154E4B"),
	onGreen = Color3.fromHex("#234930"),
	note = Color3.fromHex("#3F6B45"),
	-- The room behind an open screen is blurred and warmed with this, never darkened.
	warmRoom = Color3.fromHex("#F3B46E"),
	warmRoomStrength = 0.3,
	blur = 14, -- px of blur on the 3D room
	-- A soft shadow on the cream face (under a piece about to land).
	shadow = Color3.fromHex("#482C24"),
	-- Gold light (sparkles, a card's halo) and the white of a sparkle's core.
	gold = Color3.fromRGB(255, 196, 64),
	spark = Color3.fromRGB(255, 249, 232),
	-- What a picture of cloth is multiplied with in the shade of a deep fold (a fifth darker).
	fold = Color3.fromRGB(218, 204, 193),
}

-- The colours of a celebration's bubbles: tomato, butter, mint, peach.
Theme.Party = {
	Color3.fromHex("#FF8F7A"),
	Color3.fromHex("#FFD978"),
	Color3.fromHex("#9BE3CB"),
	Color3.fromHex("#FFC59A"),
}

-- The colours of a celebration's bubbles: tomato, butter, mint, peach.
Theme.Party = {
	Color3.fromHex("#FF8F7A"),
	Color3.fromHex("#FFD978"),
	Color3.fromHex("#9BE3CB"),
	Color3.fromHex("#FFC59A"),
}

-- Text floors in px (binding since 2026-10-19): primary, secondary, a heading on a phone.
Theme.Type = { primary = 16, secondary = 14, compactHeading = 18 }

return Theme
