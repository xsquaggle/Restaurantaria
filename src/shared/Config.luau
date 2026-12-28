--!strict
-- Every pacing and tolerance value lives here so tuning is an edit, not a code change.

local Config = {}

-- Saving. boughtAt: a purchase's own write also records how many shifts were finished when the
-- upgrade was bought (SaveService's optional `bought`), so the tip jar's first-coin welcome is
-- still offered after the game is reopened (ShiftService.progress's `fresh`), and the tap
-- itself is saved (the optional `met`), so it is offered once and never again. Lawson approved
-- both saved fields on 23 Dec 2026 ("save the day the tip jar was bought", "truly once-only by
-- saving the tap as well"). Off: no save gains either field, and nothing reads as newly bought
-- after a reopen.
Config.Saving = { boughtAt = true }

Config.Shift = {
	-- Customers served in one shift after the tutorial (separate from the character roster
	-- size). Three, provisionally (Lawson, 2026-10-21), until arrival spacing and ticket
	-- pressure are tuned against the full preparation cycle.
	customerCount = 3,
	-- Customers on a save's first shift, the tutorial (Lawson, 2026-10-21). Later shifts use
	-- customerCount.
	tutorialCustomers = 1,
	-- Seconds after shift start when each customer arrives.
	-- One more than the upgrades and perks can fill (6), for a day card's extra guest.
	arrivals = { 1, 10, 24, 50, 64, 90, 104 },
	maxActiveTickets = 3,
	-- Days differ by a card (DayCards); false makes every day a plain one.
	dayCards = true,
	-- A day with a card starts when the player closes it (openUp), at the latest after this many
	-- seconds.
	cardHold = 20,
}

Config.Patience = {
	-- Seconds from arrival until patience reaches zero. Zero patience lowers the wait
	-- grade; early ranks never walk out.
	seconds = 150,
	-- Display bands for the four faces (fraction of patience remaining).
	happy = 0.70,
	neutral = 0.40,
	impatient = 0.15,
}

Config.Oven = {
	slots = 2,
	-- Ovens that work on a new save; the coin shop's repair (Progression secondOven) adds the other
	-- (roadmap version 2: "the shop is broken everywhere", its "TWO OVENS" switch is 2 here).
	startWorking = 1,
	-- Target bake seconds per doneness.
	targets = { light = 18, regular = 24, well = 30 },
	perfectWindow = 2, -- within +/- this many seconds scores 100
	zeroAt = 12, -- this far from target scores 0
	-- Burnt is one absolute time for every order, so the gauge's red zone means the same
	-- thing on every ticket: past it the pizza is burnt whatever bake was asked for. 36 s is a
	-- proposal pending Lawson.
	burntAt = 36,
	-- The food's own state, apart from the doneness the ticket asked for (slice 1, 2026-10-27;
	-- Astra r14): raw up to rawUntil, cooked from cookedFrom to scorchFrom, burnt past burntAt.
	-- Raw or burnt food holds the order grade to foodCap; the hold's approach is continuous, so
	-- no state boundary makes the grade jump: none from cookedFrom to scorchFrom, falling evenly to
	-- foodCap at rawUntil and at burntAt, foodCap beyond. scorchFrom is the latest perfect
	-- window's end (well 30 + 2), so no pizza baked inside its window is ever held. The Bake score
	-- itself is only the distance from the asked doneness (it no longer drops to 0 past burntAt).
	-- Every value is a proposal, NOT approved (the 35 cap and the 36 s burn time are Lawson's).
	-- Off until 23 Dec 2026 (Astra r16 option (a); built in slice 7b-1): the rule was Bake 0
	-- past burntAt (burnt strictly after 36 s) and no hold, and a burnt pizza with everything
	-- else perfect graded 70.
	-- ON at 50 since then (Lawson, 2026-12-20: "Cap at 50 for the initial playtest. I agree that
	-- 70 is too generous for a fully burnt pizza, but 35 feels overly punitive for our youngest
	-- players. Ensure there's a clear warning before burning begins."). The cap is for the
	-- initial playtest and his to revisit; the Studio debug command foodCap false compares the
	-- old rule. The warning is the client's, from scorchFrom to burntAt (ctx.ovenStatus).
	foodCapOn = true,
	foodCap = 50,
	rawUntil = 8,
	cookedFrom = 12,
	scorchFrom = 32,
}

-- The Make tab's first steps (Lawson, 2026-10-26): flour the board, pull the dough onto it and
-- roll it. Flour is graded inside the Dough score: no new grade weight, no flour stock. Every
-- value below is a proposal, not a balance decision. Coordinates are pizza-local (radius 1 at
-- the pizza frame's edge, the drawn crust at 0.95; the board's edge at 1 / 0.9).
Config.Make = {
	-- Flour: dragging the scoop drops one dust stamp at the press point and then one every
	-- flourStep of travel; each stamp floors a disc of flourRadius.
	flourStep = 0.15,
	flourRadius = 0.35,
	-- Stamp centres stay this close to the middle (the board's edge, 1 / 0.9, less one stamp
	-- radius) so no dust lands off the board; the client pulls a drag past it back inside.
	flourReach = 0.76,
	flourMaxPerStroke = 40,
	flourMaxStamps = 96,
	-- Past this many stamps the extra flour shows as clumps (looks only; not a penalty).
	flourPlenty = 64,
	-- The flour amount gauge (Lawson 2026-12-01: "it's a little too easy to accidentally
	-- overpour"; Astra Reply 23 section 1): "Just right" from flourIdeal stamps to flourPlenty
	-- (the clump line above), "Too much" past it, on a bar that is full at flourMaxStamps.
	-- flourIdeal = 36 is a NEW proposed number (even rows across the board cover it fully by
	-- then; a spiral needs about 48), for Lawson to judge in play. Guidance only: the Dough
	-- grade still reads the flour under the dough, never this count.
	flourIdeal = 36,
	-- Share of the finished dough's area that sits on flour: full flour credit from
	-- flourCoverFull, none at flourCoverZero.
	flourCoverFull = 0.8,
	flourCoverZero = 0.2,
	-- Flour's share of the Dough score; the roll (size and roundness) is the rest.
	flourWeight = 0.2,
	-- Rolling: a held drag is split into passes (MakeDough.rollDrag): a pass fixes its direction
	-- once the pointer is rollLock from where it began, and ends once the pointer, going no
	-- further along it, is rollTurn from where it went furthest (a turn), or at the release.
	-- Each pass is a stroke, judged on its two end points (PrepGeometry.roll); it must cross the
	-- dough and be minStroke long.
	strokeReach = 1.6,
	minStroke = 0.3,
	maxStrokes = 24,
	rollLock = 0.12,
	rollTurn = 0.1,
	-- Size (mean semi-axis): full marks from sizeFullLow to sizeFullHigh, none at sizeZeroLow
	-- and at sizeZeroHigh (the 1.1 cap). Roundness (short / long axis): full at roundFull, none
	-- at roundZero. The roll part is half size, half roundness (cooking plan rev 6, 3.1).
	sizeFullLow = 0.95,
	sizeFullHigh = 1.05,
	sizeZeroLow = 0.6,
	sizeZeroHigh = 1.1,
	roundFull = 0.9,
	roundZero = 0.5,
}

-- The Make tab's sauce step (MakeSauce): tap the dough to pour a ladle, drag across the sauce to
-- spread it. Every value is a proposal, not a balance decision. Units are dough-local (radius 0.95
-- is the dough's edge, 0.84 the edible area's).
Config.Sauce = {
	-- The thickness field's grid: cells this far apart, out to this radius (past the dough's
	-- edge, so spilled sauce lies on the board).
	cell = 0.05,
	extent = 1.2,
	-- A pour spreads one ladle evenly over the cells within pourRadius of its point.
	pourRadius = 0.3,
	-- Spreading: the ladle's back is a disc of ladleRadius; every spreadStep of the path it
	-- takes pick of the sauce under it and lays lay of its load back.
	ladleRadius = 0.18,
	spreadStep = 0.04,
	pick = 0.5,
	lay = 0.5,
	-- A cell at least this thick counts as sauce for "the spread must cross sauce".
	occupied = 0.05,
	-- A press that moves this many pixels before release is a spread, otherwise a pour (plan
	-- rev 6, D8).
	tapPixels = 8,
	targetPours = 3,
	maxPours = 6,
	maxSpreads = 30,
	-- One spread's path: at most maxPoints points within strokeReach, at least minSpread and at
	-- most maxSpread long (a bound on the server's replay work; a longer drag goes out as more
	-- than one spread).
	maxPoints = 64,
	strokeReach = 1.6,
	minSpread = 0.2,
	maxSpread = 6,
	-- The score: amount (pours against targetPours), coverage of the edible area, clean (sauce
	-- on the crust band counts once, off the dough offWeight times).
	amountWeight = 0.3,
	coverWeight = 0.5,
	cleanWeight = 0.2,
	offWeight = 2,
	-- Notes: coverage under bareBelow; more than crustAbove of the sauce on the crust band; more
	-- than spillAbove off the dough.
	bareBelow = 0.9,
	crustAbove = 0.05,
	spillAbove = 0.02,
	-- Saving sauce (Lawson 2026-12-01; MakeSauce.saved). Proposals: with fewer ladles than
	-- targetPours, coverage measured against half an even layer of the sauce poured reaching
	-- savedCover (bareBelow's line: no bare spots), with no spill note, counts as the full
	-- amount, and the order grade gets savedBonus points (capped at 100, still under any hold).
	savedCover = 0.9,
	-- Lawson 2026-12-02 (option B, "what you see is what is graded"): a pass also saves only
	-- when the picture itself draws at least this share of the pizza as solid sauce
	-- (MakeSauce.pictureSolid; the cells drawn as specks are the dotted patches). Adjustable.
	savedSolid = 0.9,
	savedBonus = 2,
	-- Severe-coverage safeguard (plan rev 6, 5.3d): the Make score is held to ceilingFloor at
	-- coverage ceilingFrom or less, not held at all from ceilingTo, evenly between.
	ceilingFloor = 35,
	ceilingFrom = 0.25,
	ceilingTo = 0.75,
}

-- The Make tab's cheese step (PrepFood's pinch model, plan rev 6, 3.3): hold and move to sprinkle,
-- one pinch at the press and one every PrepFood.PINCH_STEP of travel. Proposals.
Config.Cheese = {
	-- A batch the client sends: at most batchSize pinches, at most one batch every batchGap s
	-- while a sprinkle is held (the rest go out on release).
	batchSize = 8,
	batchGap = 0.1,
	-- A held pour (MakeCheese.pour) drops one pinch at the press and then one every
	-- PrepFood.PINCH_STEP of travel; held still it drops nothing (Lawson 2026-12-22; the timed
	-- flow of slice 7a, one pinch every 0.15 s, is gone). moveSlack: the pointer must be this far
	-- (dough-local, about 3 px on a phone and 7 px at 1080p) from where its travel last counted
	-- before more counts, so a trembling hand holding still pours nothing. A proposal.
	moveSlack = 0.03,
	-- Supply words and cues (the client's CheeseCoach): "Running low" from lowAt pinches left of
	-- PrepFood.MAX_PINCHES (a quarter); the "keep moving" line after stillAfter s of a held
	-- pour with no cheese falling. Proposals.
	lowAt = 12,
	stillAfter = 0.45,
	-- Notes: fewer than fewBelow or more than manyAbove pinches on the edible area; spread under
	-- bunchedBelow.
	fewBelow = 20,
	manyAbove = 28,
	bunchedBelow = 0.7,
	-- Since slice 8a the Cheese score reads the real coverage of the edible area (CheeseMap,
	-- Lawson 2026-10-29). Coverage credit is min(1, coverage / coverageFull), used by the score's
	-- coverage part and the severe-coverage ceiling; the coverage shown is always the real one.
	-- 1 = the plan's weights unchanged (full credit only at full coverage), which made a perfect
	-- cheese score impossible. 0.8 since 23 Dec 2026 (Lawson, 2026-12-20: "80%. Award full
	-- coverage credit at 80% of the intended cheese area, excluding the crust. Keep excessive
	-- quantity as a separate consideration."): the count's own term still marks too much down.
	coverageFull = 0.8,
}

Config.Topping = {
	maxPieces = 48,
	-- Dough-local radius inside which a piece's centre may sit (slice 1, 2026-10-27: pieces are
	-- stored dough-local, PrepGeometry.toDough, so 0.95 is the made dough's own edge and 0.84 the
	-- sauce edge on any oval).
	placeRadius = 0.84,
	wrongIngredientPenalty = 8,
}

Config.Cut = {
	maxLines = 4,
	-- A cut line must pass this close to the centre (normalized radius) to count. 0.16 until
	-- Lawson asked for leniency (2026-12-01); 0.20 is a proposal (cut_leniency_check).
	centreTolerance = 0.20,
	-- Since 7b-2 (Lawson, 2026-10-29: no cliffs, no stacked penalties; provisional): a cut's
	-- centre penalty grows from nothing at centreTolerance to its full step this much further
	-- out (dough-local units), instead of the full step just past the tolerance.
	centreRamp = 0.1,
	-- Angular error (degrees) that still scores full marks, and where it reaches zero.
	-- 5 until Lawson asked for leniency (2026-12-01); 8 is a proposal.
	perfectDegrees = 8,
	zeroDegrees = 30,
	-- A drag shorter than this share of the chord its fitted line crosses on the dough is ignored
	-- (slice 1, 2026-10-27: 0.9 of the full round's 1.9 chord, as the earlier fixed 0.9 length,
	-- now relative so a stroke across a thin oval's narrow way counts). Proposal.
	minDragShare = 0.47,
	-- Freehand cuts (Lawson, 2026-10-26): the server keeps the dragged path and grades how
	-- straight and how complete each cut is. The values below are proposals, not balance
	-- decisions. Cut coordinates are the pizza frame's (frame edge 1), so the full round crust
	-- is at 0.95. Since slice 1 (2026-10-27) cuts are clipped and graded against the made
	-- pizza's own dough outline (Scoring.footprint); crustRadius is the full round's, kept for
	-- pizzas with no dough record. centreTolerance is in dough-local units (dough edge 0.95).
	crustRadius = 0.95,
	-- Most points one cut's path may carry. Since slice 3 (2026-10-27) the client records the
	-- drag as at most this many samples, one each `spacing` cut units (CutStroke), and sends
	-- exactly those; nothing is resampled. 0.07 lets a straight drag cross the whole accepted
	-- range (3.2 units) in 47 steps; at maxPoints the stroke is finished and records nothing
	-- more until the next press.
	-- Proposal: 0.07 = 26 px at 1920x1080 and 6 px on a 667x375 phone.
	maxPoints = 48,
	spacing = 0.07,
	-- Since slice 7b-2 the samples are spaced by position (CutStroke, stream): a point is kept
	-- when it reaches spacing further from the press point than any sample so far, or detour
	-- from the last sample (a turn or a way back). Proposal: 3 x spacing, 78 px at 1920x1080.
	detour = 0.21,
	-- Cutting assist (slice 3; Lawson's request, Astra's 0.10 starting value). Test proposals,
	-- not balance decisions. The rule is in
	-- CutStroke.filter. travel, deviation, backtrack and centre are in the dough's unit disc
	-- (u = S^-1 p, edge 1); strength is the share of the measured offset corrected; the
	-- correction is capped at strength x deviation (u); decay fades the last correction per
	-- sample once the gates switch the assist off.
	-- Since 2026-12-01 (Lawson: "a little bit of leniency/aim assist or autocorrection on the
	-- pizza cuttings", reversing his 2026-10-29 "assist OFF") it is on for every shift, with
	-- strength unchanged at 0.10 and its centre pull reaching lines within 0.20 (was 0.10) of
	-- the centre: proposals (cut_leniency_check prints the before / after grades; 0.15 and 0.20
	-- strength were tried and let a deliberate chevron gain). The hook still switches it per
	-- shift for comparison.
	assist = {
		on = true,
		strength = 0.10,
		travel = 0.10,
		deviation = 0.15,
		backtrack = 0.05,
		centre = 0.20,
		decay = 0.5,
	},
	-- Widest distance (cut units) of the path inside the crust from its best-fit line that
	-- still counts as straight, and where straightness reaches zero. One cut unit is the pizza
	-- frame's radius, measured in Studio: 372 px at 1920x1080 (0.04 = 15 px, 0.2 = 74 px) and
	-- 86.5 px on a 667x375 phone (0.04 = 3.5 px, 0.2 = 17 px).
	straightPerfect = 0.04,
	-- Hand tremor and input noise (Lawson, 2026-10-29: "a forgiving tolerance"; provisional):
	-- the wobble is measured on the path averaged over this stretch along it (cut units), so
	-- shakes quicker than this cancel out, and a drift or bend much longer than this keeps
	-- most of its size. The averaging also rounds off the tip of a short sharp kink, so such a
	-- kink can still score as straight (Astra r21; under review, provisional).
	-- 0.15 = 56 px at 1920x1080 and 13 px on a 667x375 phone.
	tremor = 0.15,
	-- Every Cut note (wrong number of cuts, missed centre, uneven slices, a wobbly or a short
	-- cut) shows only when that problem cost at least this many points of the Cut score
	-- (Lawson, 2026-10-29; provisional). Notes only: the score is the same either way.
	noteMinPoints = 3,
	-- A cut counts as wobbly for its note below this straightness (with the cost rule above).
	wobbleNoteBelow = 0.9,
	straightZero = 0.2,
	-- Share of the fitted line's chord across the crust the path covers: full credit from
	-- completeFull, none at completeZero; below minComplete the cut is refused.
	completeFull = 0.95,
	completeZero = 0.5,
	minComplete = 0.25,
}

Config.Wait = {
	fullScoreAbove = 0.70, -- patience fraction
	floorScore = 40,
}

-- How the parts join the order grade (grade split, 2026-10-27). Every value and switch is a
-- proposal, not a balance decision: Lawson's 50 / 30 / 20 are his provisional playtest weights
-- (2026-10-21); the rest follows cooking plan rev 6, 5.1 to 5.3 (rev 7 amendment).
Config.Grade = {
	-- "split": Grade = Make 50 / Bake 30 / Cut 20 and Service joins the pay once (plan 5.2);
	-- "average": the earlier join, the plain mean of Wait, Make, Bake and Cut.
	join = "split",
	weights = { make = 0.5, bake = 0.3, cut = 0.2 },
	-- Where the Make ceilings (coverage, and completeness when on) hold: "order" the whole grade
	-- (plan 5.3), "make" only the Make part (as slice 2 built it).
	ceilingsOn = "order",
	-- Completeness ceilings (plan 5.3c): sauce pours on the dough / Config.Sauce.targetPours,
	-- cheese pinches on the dough / 24, dough area a x b / 0.95^2. Same ramp as coverage.
	completeness = true,
	doughCompleteness = true,
	-- Topping completeness ceiling (slice 1, 2026-10-27; Astra r14 P1): for each ingredient the
	-- ticket asks for, the right pieces inside the asked region against the count; the lowest
	-- share sets a ceiling on the same ramp (35 at a quarter or less, none from three quarters).
	-- Wrong or extra pieces never count toward it. Proposal; false turns it off for comparison.
	toppingCompleteness = true,
	-- Split join only: Service is a 0.85-1.00 pay modifier before integer rounding (Service runs
	-- 40 to 100, so 1 - 0.25 + 0.25 x Service / 100 runs 0.85 to 1.00): Paid = round(Grade x that
	-- modifier), coins = round(12 x Paid / 100). Service is not in the grade and not in XP (XP from
	-- the Grade). Because both steps round, the final coin cut can exceed 15 % on small payouts
	-- (grade 100: 12 -> 10 coins; grade 13: 2 -> 1). Still a proposal pending Lawson, as is
	-- dropping the intermediate rounding (that would change payouts). The tutorial top-up is
	-- separate (Config.Rewards.tutorialGuarantee).
	serviceShare = 0.25,
}

Config.Rewards = {
	baseTip = 12, -- tip at a 100% grade, scaled by grade
	xpPerOrder = 10,
	-- Old even rank curve, kept for the summary checks; the game's levels are Progression's curve.
	xpPerRank = 100,
	-- The least a save's first shift ends with, and the tip jar's price (Lawson 2026-12-28: "if the
	-- player's balance is below 5 coins after the first shift, it gets automatically set to 5
	-- coins"). What is missing is the one-time tutorial bonus, paid as its own labelled amount,
	-- never folded into the tip or grade (Lawson 2026-10-21). A better first shift keeps its coins.
	tutorialGuarantee = 5,
	-- The first pizza served after the tip jar was bought is always tipped, so a new jar never
	-- looks broken; once per save, every later one by its rating's chance (Progression.tip). A
	-- proposal of 28 Dec 2026, not Lawson's words; false leaves the first one to chance too.
	firstJarTip = true,
}

-- How the player's own sauce and cheese are drawn (slice 2, Astra r14). "material": one thick
-- marinara material through the scored coverage (SauceCover), raw and cooked maps blended under
-- one mask; "stamps": the r13 soft translucent stamps, kept only for the same-input A/B. The
-- cooked cheese family: "v2" Astra's r14 denser exports on the shared alpha, "v1" the r13 ones.
-- MakeLayers.new can override both for a comparison view.
Config.FoodArt = {
	-- How the sauce is drawn (MakeLayers): "surface" (slice 8a, Astra r21: one continuous thick
	-- material over the sauced area, thin sauce as specks beside it), "material" (slice 2: a
	-- material disc per field cell, kept for the A/B) or "stamps" (r13 soft stamps, A/B only).
	sauce = "surface",
	cheese = "v2",
	-- How the cheese is drawn (slice 8a; MakeLayers): "base" (Lawson 2026-11-01 22:08: the loose
	-- shreds melt in the oven into a finished cheese base shaped from the shared map), "strict"
	-- (the map's own outline through every state, the comparison view) or "shreds" (the pinch
	-- sprites through every state, as before slice 8a).
	cheeseView = "base",
	-- Lawson's Batch 1 art (2026-12-01): the authored finished bases (even, patchy, heavy, each
	-- melted, golden, well and burnt) in the "base" view, the raw pinch stamps, the pile heaps,
	-- the fresh-pour puddles and the thick sauce material. false draws the earlier look (the
	-- flat-colour base placeholder, the r13 pinch, the P7 dollop, flat deep-red bands) for the
	-- same-input A/B. Presentation only: no grade reads it.
	batch1 = true,
}

Config.Dev = {
	-- Development and test only: orders draw on every recipe, as in the mixed proof shift,
	-- instead of the save's unlocked recipes. Off for real play, where a new save gets cheese
	-- orders only.
	mixedOrders = false,
}

Config.Net = {
	maxActionsPerSecond = 20,
}

return Config
