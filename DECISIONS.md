# Decisions

One line each: what, why, how to reverse. Newest at the bottom. Calls made by Claude unless marked Lawson.

- 2026-12-16 Roadmap = 9 slices, publish parked work first | brief: nothing counts until it is live | reorder slices in ROADMAP.md
- 2026-12-16 Keep L2 = 60 XP and L3 = 160 XP | Lawson's numbers (2 Dec) | Progression.THRESHOLDS
- 2026-12-16 XP 15 a pizza at full grade (was 10) + 15 a finished shift | levels every ~10 min need ~12-15 XP/min | Config.Rewards.xpPerOrder back to 10, drop the bonus
- 2026-12-16 Level gaps grow 120, 140, 160 ... to 300, then +300 each | new thing every 5-10 min, slowing after the first hour | Progression.THRESHOLDS / LATER_STEP
- 2026-12-16 Unlock order L4-L10 = mushroom, pepper, olive, pineapple+bacon, bread oven, sausage, onion | Lawson's 2 Dec order, with existing-art toppings first and appliances spaced between toppings | edit Progression.Unlocks
- 2026-12-16 New recipe Mushroom Pepperoni at L4 | L4 otherwise opens no dish; it makes the twelfth dish | remove from Recipes.List
- 2026-12-16 Twelve dishes = 10 pizzas + bread family + dessert family; drinks excluded | Lawson's counting rule (2 Dec) | ROADMAP level table
- 2026-12-16 Extra well done bake request from L6 | a station twist using the existing orange tone, no new art | leave Recipes.Doneness without it
- 2026-12-16 Shop = 10 room upgrades + 3 appliances, prices 20 to 650, level-gated | one purchase every 1-2 shifts early; ~3,700 coins fills ~2 h | Progression.Upgrades
- 2026-12-16 Tip jar / bench / awning keep 20 / 60 / 120 and their benefits | Lawson's "first upgrade cheap enough after one shift"; awning +1 guest is his | Progression.Upgrades
- 2026-12-16 Benefits are certain and shown before purchase; no chance-based bonuses | Lawson's no-random-tips rule (1 Dec) | n/a
- 2026-12-16 Guests per shift capped at 8 (3 base + 3 upgrades + 2 perk) | keeps 3 tickets on screen manageable | Config.Shift.arrivals needs 8 times
- 2026-12-16 Return hooks: daily streak, daily special x2, overnight tip jar (cap 30), next-unlock tease | cheap, proven in Roblox tycoons, no Robux | drop any one in slice 4
- 2026-12-16 No Robux items before launch | money is Lawson's call | add in slice 9 with his prices
- 2026-12-16 Appliances in order bread, drinks, dessert | Lawson's 1 Dec order; dessert is the biggest build | swap slices 6/7
- 2026-12-16 Straight-line cutter left out of the first 2 h | changes cut grading; revisit after launch data | add as shop item later
- 2026-12-16 Analytics via Roblox AnalyticsService funnel + economy events in slice 3 | tune from real numbers | remove the calls
- 2026-12-16 Shop cards use crops of the prop sheets as stand-in pictures | empty cream boxes looked broken | replace the three shop_ ids in Assets
- 2026-12-16 Keep the "VC coin clink 1" sound from Studio | it was already in the place; a silent payout is worse | clink = "" in Sounds.IDS

## Re-audit, 16 Dec (version 2 of the roadmap). Replaces the v1 lines on slices, XP, level gaps, unlock order past L6, shop size, return hooks, appliances and the cutter.

- 2026-12-16 Roadmap = 11 slices; soft launch after slice 9; slices 10-11 are the first weekly updates | every slice changes the live game; players average ~14 min a visit so return hooks come before launch | reorder ROADMAP.md section 4
- 2026-12-16 Seven progress tracks (level, coins, stars, Skill Pizza, medals, people, collections) | Lawson: don't confine progress to levels | drop a track by leaving its slice out
- 2026-12-16 XP 20 a pizza + 20 a day; thresholds 60, 160, 270, 390, 520, 660, 810, 970, 1140, 1320, 1510, 1710, then +220 | pacing model: level 12 at ~2 h, a level every 7-13 min | Progression.THRESHOLDS, Config.Rewards.xpPerOrder
- 2026-12-16 Each dish has its own menu price (12 to 32) in place of one flat 12 | unlocking recipes should raise income; gives the economy growth | one price for all in Config.Rewards.baseTip
- 2026-12-16 Skill tree = the Skill Pizza: 4 slices x 8 skills, 60 Chef Points, re-bake for 50 coins | Lawson asked for skill points and a tree; a pizza is the on-theme shape and reuses delivered topping art | keep the built 3-perk card (say KEEP PERKS)
- 2026-12-16 Built perks become Tip magnet, Warm welcome, Word of mouth (no longer stackable); a chosen perk returns as a point | one system instead of two | Progression.Perks as built
- 2026-12-16 Chef skills that touch grading state the change on the card | grades stay truthful (project rule) | remove the skill
- 2026-12-16 Stars 1-5 from a goals card shown up front; goals never need Robux, luck, pets or playing friends | Lawson's 1 Dec "goals shown up front" and 22 Oct checklist rule | edit CONTENT.md section 6
- 2026-12-16 Shop grows to 52 items in four families; 27 by slice 11, the rest in weekly updates | Lawson asked for as many upgrades as possible; items are data, models are the cost | trim the list
- 2026-12-16 "Machines" open systems, not stats: telephone (call-in orders), Pete's computer (Back Office), loyalty stamp, neon sign (late nights), Help Wanted | Lawson's manager-computer idea, generalised | sell them as plain stat items
- 2026-12-16 Second oven starts broken; 80 coins to fix | makes the kitchen part of the restoration and gives an early upgrade you feel | Config.Oven.slots = 2 from day 1 (say TWO OVENS)
- 2026-12-16 3D room shell switched on with the 15 existing pieces as declared stand-ins | repairs need a room that can change; the painted backdrop cannot | ReplicatedStorage.LobbyShell unset (say BACKDROP)
- 2026-12-16 Every purchase ends with the player doing one last step | cheap, and makes each repair theirs | play the reveal without input
- 2026-12-16 Guests capped at 8 a day; three tickets at once unchanged | a late day stays near 10 min, inside one visit | Config.Shift
- 2026-12-16 Day cards (15), fixed week (Pizza Friday, Mr. Crumb on Sunday), The Daily Slice front page | day 10 must not play like day 2; no new art needed | plain days only
- 2026-12-16 Critic: rave at 90+, +1 coin a pizza next week, no penalty for a miss | a weekly high point that never punishes a kid | drop Critic Sunday
- 2026-12-16 Medals per dish at 3 / 10 / 25 good serves, +1 coin each, gold = 1 Chef Point | steady small goals between levels | Recipe Book without medals
- 2026-12-16 Customer pool starts at 3 faces and grows with the shop | regulars form fast, new faces become events | full pool from day 1
- 2026-12-16 Regulars shown as Roblox headshots on a wall | personal, and needs no new art | list only
- 2026-12-16 House Special named from word wheels, read by friends' games, 1 coin per order there (cap 25 a day), kept in its own data store | the one social feature a solo game can have safely; no free text, no risk to the main save | keep it local to the player
- 2026-12-16 Return = postcards that wait (no streak to lose), Doughy (pauses, never resets), overnight jar, chalkboard special | reasons to come back that never punish missing a day | swap for a plain streak reward
- 2026-12-16 Pete's safe: four digits on postcard stamps, opens on visit 7 with Pete's Original | a small mystery that pays off a week of visits | hand the recipe over at level 13
- 2026-12-16 Lucky toppings ~1 in 25, +3 coins when used | a find, not a purchased benefit, so Lawson's no-chance rule for purchases holds | set the rate to 0
- 2026-12-16 Pete's wheel cutter back in (350 coins, level 7): straightness always full, aim and centre graded | Lawson's own idea; the grading answer is now stated | leave it out
- 2026-12-16 Pizzeria ships first; later businesses arrive by Pete's postcard | brief: finish the pizzeria first; keeps every existing save | build the Lemonade Stand as the opening (say LEMONADE FIRST)
- 2026-12-16 Pete's visit at 5 stars brings the deed, the stray cat and the next business | matches "pets after the first pizzeria is complete" (Lawson, 22 Oct) | end on the deed only
- 2026-12-16 Launch has one appliance (bread oven); drinks and desserts are weekly updates | shortest path to open doors | pull them before slice 9
- 2026-12-16 No pre-rolled dough or any tool that cooks for the player | "nothing is cooked for the player" (Oct) | n/a
- 2026-12-16 Staff only as an order-taker, at 4 stars and 8 medals | Lawson's 22 Oct gate: late, and never from renovation alone | CONTENT.md section 8

## Device pass and slice 2, 18 Dec

- 2026-12-18 Pictures and bars run past the safe area to the screen's edge; words and controls stay inside it | notched phones showed sky and brown strips | ScreenArea.luau
- 2026-12-18 Summary, level and goal cards draw larger on tall screens (height / 700, at most 1.8) | they looked lost on a desktop | ScreenArea.cardScale
- 2026-12-18 Make's board takes 85 % of the station's height on iPads, tool cells down to 110 px | it was 241 px wide on an iPad | StationLayout BOARD_SHARE, CELL_MIN
- 2026-12-18 A finger dragged from the cheese bowl onto the pizza pours | on touch nothing happened | Make.luau
- 2026-12-18 Studio-only art (DevArt, DevModels, 69 MB) moved from ReplicatedStorage to ServerStorage | every player downloaded it | move the two folders back
- 2026-12-18 The 3D room shell stays off | restored, it looks plainer than the painting, and phones hide most of it; needs Astra's eye | ReplicatedStorage.LobbyShell
- 2026-12-18 The second oven starts broken on every save, Lawson's too; 80 coins from level 2 | roadmap slice 2 | Config.Oven.startWorking = 2 (say TWO OVENS)
- 2026-12-18 Portion cups open at level 3, not 6 | levels past 3 opened nothing else in the shop | Progression.Upgrades
- 2026-12-18 Star 2 asks for "buy 3 things" in place of "patch the roof" | the painted room has no leak to patch yet | Goals.Stars
- 2026-12-18 A new star is shown between the summary and the next day | it covered the summary | Main.client (the summary's button)
- 2026-12-18 Pizzas served is a new save field beside the old ones; older saves start from the fewest their days can hold | star 2 counts pizzas | SaveService businesses.pizzeria.served
- 2026-12-18 Upgrade ids a server does not know are kept in the save and written back | an older server would have dropped a newer purchase; version 47 and older still would, so restart the servers when publishing | SaveService unknownUpgrades
- 2026-12-18 Levels 4, 5 and 6 open mushroom, bell pepper and olive at Lawson's 100 XP a level; the roadmap's new XP numbers are NOT in | content without touching his numbers | Progression.Unlocks
- 2026-12-18 From four recipes up, orders are dealt by the day: nothing repeats until all were asked for, each three orders hold every bake and slice count | every day asked for the same pizzas | Recipes.dayOrder
- 2026-12-18 Ten day cards, the gentle first week, Fridays always Pizza Friday; weekends plain until Mr. Crumb is built | days played alike; needs no art | Config.Shift.dayCards = false (say PLAIN DAYS)
- 2026-12-18 A card's coins are paid beside the order's own and named on the receipt; no card changes a grade | grades stay truthful | DayCards.pay
- 2026-12-18 A day with a card starts when the player closes the card, at the latest after 20 s | reading it cost patience | Config.Shift.cardHold
- 2026-12-18 A seventh arrival time (104 s), only for Pizza Friday's extra guest at full upgrades | the card would have promised a guest who never came | Config.Shift.arrivals

## Cleared from Lawson's list, 20 Dec

- 2026-12-20 The small phone's flour step shows all five step dots, with the scoop outline clear of the row | Astra's reply 28 (MAKE-01) and the clean run both ask for it | the Make strip as in version 51
- 2026-12-20 The receipt's cheese advice reads "Next time, spread the cheese more evenly." | Astra's reply 28: shorter, and "raw" adds nothing | the advice text as in version 51
- 2026-12-20 The tip jar stands clear of the third guest on the small phone | the clean run found it hidden behind them | OrderRoom.UPGRADE_SPOTS
- 2026-12-20 The first-coin tap is offered once more when the game is reopened before it was ever tapped | the clean run found it lost on a reopen | as in version 51
- 2026-12-20 The awning stays without a level gate and portion cups stay at level 3 (the plan said 3 and 6) | at 120 coins the awning is past level 3 in practice, and a card that is both locked and too dear reads as two walls; levels 4 to 6 open toppings, not shop items | level = 3 on the awning, level = 6 on portion cups (CONTENT.md section 4)
- 2026-12-20 Star 2 stays "buy 3 things" until the roof leak exists in the room, then becomes "patch the roof" with earned stars kept | the painted room has nothing to patch | Goals.Stars
- 2026-12-20 Cut tremor stays 0.15, and a cut that both bends and misses the centre pays only the larger fault | provisional since 29 Oct with no complaint in play | the cut constants in Config
- 2026-12-20 November's open polish picks (cutter lift A/B, oven A/B, waiting lines, chatter line, serve settle, 3D box, one Make gesture grammar) wait for the final polish pass | Lawson, 2 Dec: polish at the end | restaurantaria/rundown/OPEN-DECISIONS.md in the shared folder
- 2026-12-20 The offline suite runs in the cloud, not on Lawson's PC; paper_card_check is Studio-only | no download needed on his PC; that check builds real UI the mock does not cover | add it back to DEFAULT_CHECKS in tests/offline/run.py

## Lawson's answers, 20 Dec 19:30 UTC (his words; to be built, not built yet)

- 2026-12-20 Lawson: "80%. Award full coverage credit at 80% of the intended cheese area, excluding the crust. Keep excessive quantity as a separate consideration." | replaces full credit only at 100% real coverage, which made a perfect cheese score impossible | coverageFull back to 1
- 2026-12-20 Lawson: "Cap at 50 for the initial playtest. I agree that 70 is too generous for a fully burnt pizza, but 35 feels overly punitive for our youngest players. Ensure there's a clear warning before burning begins." | a burnt pizza with everything else perfect graded 70 | foodCapOn = false; the cap value is for the initial playtest and is his to revisit
- 2026-12-20 Lawson: "Fix. Make cheese dispensing primarily distance-based, with a small initial sprinkle and no continuous dispensing while stationary. Slow and fast gestures following the same path should produce comparable amounts." | a slow, careful hand over-poured and read "Too much cheese" (clean run, 20 Dec) | the shaker's timed drop as in version 51

## Upgrade models in the place, 20 Dec (version 52)

- 2026-12-20 The jar, bench and awning are Astra's GLBs with the vertex colours re-encoded for Roblox | glTF stores them in linear light and Roblox shows them as stored, so they came in dark (copper coins, near-black brackets) | upload the originals again (`restaurantaria/models/upgrades/` in the shared folder)
- 2026-12-20 Each is scaled 1/0.28 after insert and has Yaw 0 | an Open Cloud model upload comes in at 1 unit = 1 stud, and the importer already turns the front to the camera | Model:ScaleTo, the Yaw attribute
- 2026-12-20 The jar's glass is 0.3 transparent, SmoothPlastic throughout | at 0.5 the jar all but vanished on the counter; Roblox ignores the file's vertex alpha | the part's Transparency
- 2026-12-20 Awning over the painted window's top, bench on the left behind the first guest, both almost on the painting's plane (RoomOffset attributes on the models) | the first guesses left the awning floating over the chalkboard and the bench hidden behind the counter | delete the RoomOffset attributes

## Level-up card to the approved direction, 20 Dec

- 2026-12-20 Lawson: the approved picture sets typography, colours, illustration style, hierarchy, depth and personality; motion, feedback, effects and sound are Claude's; its perk names and effects are illustrative | his brief | n/a
- 2026-12-20 The game's three perks and their rules stay; only the card changed | no balance change without his word | Progression.Perks
- 2026-12-20 Perk pictures are art already in the game: the coin twice, AR-68's stopwatch and guests | the approved picture uses the same two; nothing new to upload | LevelUpPlan.Pictures
- 2026-12-20 Panel, perk card, banner, pill, hat and title marks are stand-ins cut from the approved picture, used only once uploaded; until then the older art | art must be supplied; an upload needs Lawson's OK | the lvl_ ids in Assets
- 2026-12-20 The title, names and "UNLOCKED!" are live text in layered lettering (face, side, outline) | labels stay live, and it reads the same for every level | LevelUpCard.lettering
- 2026-12-20 "Starts next day" stands where the picture says "Once per shift" | the game's perks are passive and count from the next shift | LevelUpPlan.CHOOSE_NOTE
- 2026-12-20 The banner names the topping; the pizzas it opens are a quiet second line, "+N pizza" on a phone, nothing when the pizza's name is the topping's | keeps what the old card told | LevelUpPlan.pizzaNote
- 2026-12-20 On a phone the rows above the cards are 15% tighter than the picture and the benefit line is 14 px | the cards keep room for picture, name and benefit | LevelUpPlan.layout (tight)
- 2026-12-20 A press counts 0.35 s after the last card is dealt or the arrival is skipped | taps that hurry the summary must not pick a perk | LevelUpPlan.T.arm
- 2026-12-20 The card leaves by itself 0.85 s after a saved choice; a refused save shakes the card and shows the retry line | the choice is seen before it goes | LevelUpPlan.T.hold
- 2026-12-20 Sounds: Temple Blocks 1, 7 and 5 (Pro Sound Effects, Roblox's licensed library) for the level, the unlock and the choice; the tab's click, softer, for each card | SOUND-STYLE's rank, confirmation and button families; proposals nobody has heard | empty the four slots in Sounds.IDS
- 2026-12-21 Lawson's final pieces (AR-69 to AR-73) replace the stand-ins, uploaded byte-exact with his pack's slice rectangles; the hat and the title marks are sized for their padded square canvases | his pack and its IMPORT.md | the lvl_ ids and sizes in Assets
- 2026-12-21 The approved level-up is the look and motion standard for every screen (Lawson: "I want the ENTIRE game's UI look and animation mechanics to be tied around this style"); STYLE.md is version 0.9 until the level-up is approved in play | one law, one kit, one gate instead of per-screen taste | delete STYLE.md and the HOUSE LOOK / HOUSE FEEL blocks in Theme and MotionPlan
- 2026-12-21 Four shared springs (pop, settle, unfold, wobble) and one table of touch and staging numbers; a button squeezes to 0.97 (Astra r15), a card to 0.94 (the preview) | the preview's numbers, so every screen moves like it | MotionPlan.SPRING, MotionPlan.FEEL
- 2026-12-21 Screens are moved onto the standard by shared piece in four steps: level-up, every-shift rewards, plain cards, always-on chrome; a file's off-kit colours, fonts and tweens may only go down | each step is something Lawson can see and play | tests/offline/style_baseline.json
- 2026-12-22 The level-up is one render of a staging table on the card's own clock (the approved sketch, ported): a freeze is the clock warped, a skip is a jump, a hitch under half a second does not skip beats | any moment can be held and checked, and the order cannot drift | LevelUpPlan.timeline/warp, LevelUpCard render
- 2026-12-22 A level changes at its level-up: the top bar's pill and the summary's bar stay on the level before it (the bar full, "60 / 60 XP") until the perk's picture lands on the pill; then the summary shows the new level and its bar fills from empty | the audit's faults 3 and 4: nothing names the level before the level-up does | Main levelStage, SummaryLines.bar's stage, SummaryCard.refill
- 2026-12-22 The summary no longer celebrates a level itself (no "Level up!" words, no rank confetti from the bar) when a level-up follows | the level-up is the celebration | pass no stage to SummaryLines.model
- 2026-12-22 The room behind the level-up is blurred (BlurEffect 14) and warmed (30% of a warm tone), never darkened; the view creeps 3% and punches 5.5% on the landing through the camera's field of view | the audit's murky olive light | Theme.Light.warmRoom/blur, LevelUpPlan.STAGE.creep/punchRoom
- 2026-12-22 The level's own topping rains behind the panel in place of paper confetti; the old number is knocked off by the new one | the audit: nothing over a word, one hero at a time | LevelUpPlan.STAGE.rain, LevelUpCard
- 2026-12-22 Perk pictures about 40% of the card's width (44% on the small phone, more on the iPad's taller cards), never touching the check; amounts in gold lettering one and a half times their words | the audit's faults 14 and 15 | LevelUpPlan.layout
- 2026-12-22 Every picture of the level-up is drawn once as a two px dot in the summary layer's corner from the moment a level-up is owed | a picture that was hidden or fully transparent came 0.3 to 0.4 s after its words | LevelUpCard.warm
- 2026-12-22 Sounds: every beat is a voice at a pitch of one scale (C D E G A), not louder for bigger moments: a marimba note and a vibraphone note (single notes of MuseScore General, MIT licence, from the Roblox library), the marimba two octaves down as a knock, the client's swoosh and click, the coin clink | SOUND-STYLE (small, rounded, short) and the audit (richer, not louder); proposals nobody has heard | Sounds.IDS note/bell/thump/whoosh/tick and Motion.hooks.cue
- 2026-12-22 The five empty slots are bound with the same voices: a button going down clicks softly (a tab does not click twice), coin and XP count-ups tick (the XP note climbs the scale a little and stops), a landing knocks, a finished count plays two notes | they were silent; same key as the level-up | the press, coinTick, xpTick, impact and complete hooks in Sounds.install
- 2026-12-22 The Make tab pops once when the new topping lands on it; no lasting "new" dot | a dot needs a rule for when it clears, and perhaps art | LevelUpCard stage.landed in Main
- 2026-12-22 The lettering, thick-piece and fading builders moved from LevelUpCard into Widgets; the warm room, the shadow, gold light and the pale number are Theme tokens | STYLE.md: a screen file holds no colour of its own | Widgets.lettering/piece/parts, Theme.Light, Theme.Lettering.pale
- 2026-12-22 Astra's effect pictures uploaded byte-exact with Lawson's go-ahead; the level-up uses the beam, the sparkle (tinted gold or pale), the flour puff sheet and the contact shadow, and keeps Shine's drawn edge glow, since the glow picture is the summary panel's outline and its corners are far tighter than the level-up panel's | supplied art over stand-ins, but never a picture bent to a shape it was not made for | the fx_ ids in Assets; LevelUpCard falls back by Art.has
- 2026-12-22 While the cards wait they never rest: a slow float and sway out of step, a hop with a wiggle every 2.4 s, pictures rocking, sparkles round the panel, the gold "1", the title marks and the topping taking turns | Lawson: "more movement while the choices are on screen" | LevelUpPlan.STAGE float/sway/hop/marks/one/topping/twinkle
- 2026-12-22 After a pick the other cards drop, tip and fade out fully within 0.42 s and the chosen card glides to the middle of the row, with sparkles round it, for 1.6 s before the reward goes home | Lawson: the others "sit there looking dead"; the chosen perk "gets its moment" | LevelUpPlan.PICK others*, centreAt, hold
- 2026-12-22 The perk note reads "Starts next day, stays with your pizzeria" (also under the answer after a pick) | Lawson: it said when, not how long; a perk is kept for as long as the business is run, so "forever" would be wrong once there is a second business | LevelUpPlan.CHOOSE_NOTE
- 2026-12-22 Cheese falls by movement only: one pinch at the press, then one every 0.25 of travel; the timed flow while held still (one pinch every 0.15 s) is removed (Lawson 20 and 22 Dec: "one initial sprinkle, then dispense based on movement while held, not continuously while stationary") | a slow hand no longer over-pours; slow and fast strokes on one path give the same count | MakeCheese.pour, Config.Cheese.flowTime
- 2026-12-22 A hand that trembles while holding still pours nothing: travel counts only 0.03 (dough-local, about 3 px on the small phone) from where it last counted | otherwise jitter adds up to pinches over a long hold | Config.Cheese.moveSlack
- 2026-12-22 The cheese instruction is a short large line on the board's top edge ("Hold and move to sprinkle", "Keep moving to sprinkle" after 0.45 s held still, "Shaker empty"), 18 px on a phone and 28 on wide screens, on the hint chip art, gone while cheese falls; the footer is quiet while it speaks | the footer line was too small to notice, and one place speaks at a time | CheeseCoach, Make's coach chip
- 2026-12-22 Running out: a small copy of the "Cheese left" bar rides above the shaker in the hand, the label reads "Running low" from 12 pinches left (a quarter) and both bars pop once when it changes; the shaker's strands and shake stop while it is held still | the eye is on the pizza, not the tool column; the bowl picture emptying needs art (AR-76) | CheeseCoach.supply, Make's handGauge
- 2026-12-22 Supply (48), the target (24), the grade and Undo (the whole last pour) are unchanged; a tap is one pinch and one stroke | his words: "Preserve the illustrated shaker/shreds, supply limits and scoring" | nothing to undo
- 2026-12-22 The grade plays in the middle of the Order room as a badge, a stamped word, score chips and coins to the wallet; the small receipt stays as what "View receipt" opens | Lawson: the cut and grade card "felt absolutely horrible compared with the level-up", bring it to "the burst and impact, expressive lettering, staged motion and illustrated treatment"; the overhaul plan's three beats | `GradeCard`, `GradePlan`; undo: remove the `GradeCard.available()` branch in `ctx.showResult`.
- 2026-12-22 The word and the size of the party follow the server's grade and never change it: PERFECT! 100, EXCELLENT! 95+, GREAT! 85+, GOOD! 70+, OKAY 50+, OOPS! below; flash, shake and freeze from 70, thrown sparkles and beams from 85, twelve beams from 95; nothing is celebrated under 70 and no red word | proposals until Lawson has seen them; "Excellent" is the game's own praise word from 95 | `GradePlan.BANDS`, `GradePlan.STAGE`.
- 2026-12-22 The card never blocks the game: it leaves by itself, a tap in the room skips and a second closes, tabs and tickets stay pressable and a station switch closes it with the coins counted in | it plays after every order; his acceptance note asks for pacing and skip over repeated orders | the tap button covers the room only.
- 2026-12-22 The top bar's wallet holds the total from before the order and counts the coins in as they land (at most eight fly; the last brings the exact total); skip or close counts the rest in at once | the reward should land where it is kept | `ctx.coinsOwed`, `GradePlan.counted`.
- 2026-12-22 The Order room's hint strip rests while the grade card is up | on a small phone the chips and the advice lie over it | Main's tick.
- 2026-12-22 With reduced motion the grade card keeps its order and its sound, drops flight, shake, flash, sparkles, puff and beams, and fades where it stands | the house rule for reduced motion.
- 2026-12-22 Shift complete keeps its content, order, save line and sequence and takes the level-up's look in steps: first the hat on the panel's edge, the lettered title landing letter by letter, the gold total and small movements at rest | Lawson: "too plain and just sits there", closer to the level-up "while keeping the coins, XP and buttons clear"; a rewrite of the 1,950-line card was not needed for that | `SummaryCard.build`, `atRest`; `view.coins` is the lettering's face, so the count still writes to it.
- 2026-12-22 On a phone held sideways (under 430 px high) the hat sits beside the title and the rows are sized so nothing scrolls | the first build scrolled the XP bar out of view at 667x375 | `short` in `SummaryCard.build`.
- 2026-12-22 The paper confetti stays | it was Lawson's ask of 28 October and he has not said otherwise; the audit's swap to coins is its own call.
- 2026-12-22 The room behind Shift complete is warmed and blurred, never darkened; over a 2D station, which a blur cannot reach, the warmth is stronger (0.55) | the level-up's room is the house look; the teal veil was the old one | Main (the summary's `Scrim` is now a Frame with `Lighting.SummaryBlur`); the level-up fades that room into its own and back, so its approved look is unchanged (`LevelUpCard.scrim`).
- 2026-12-22 Shift complete shows the day's guests as their own avatar faces with the grade each gave on the gold grade badge, in a row under the title | the audit's plan for this screen; the faces and the badge are existing art, so nothing new had to be drawn | `SummaryLines.model().guests`, `SummaryCard.build(..., faces)`; Main fills a face with `AvatarFace.fill`.
- 2026-12-22 On a phone held sideways the guests share the coin row (guests left, coin and total right) instead of getting a row | a row of their own made the card scroll at 667x375 | `short` in `SummaryCard.build`.
- 2026-12-22 The total counts by coins landing (at most 12 in flight, shared among the guests by what each paid, one guest after another), not on the old timed count-up | the grade card already counts the wallet this way; the flight and the number now tell the same story | `MotionPlan.coinFlights`, `landed`, `landedTotal`; the count stays under the same key, so a skip or a corrected amount behaves as before.
- 2026-12-22 The XP star on the bar is a second, smaller star thrown from the award's star, not the award's star itself leaving its place | the bar fills fast at first while the award's star is still spinning in, so moving that one would cut its entrance short | `fillLight` in SummaryCard (`Runner`).
- 2026-12-22 The rail's "Shift complete" note is hidden while the summary is up | it repeated the card's title and showed cut off behind the card on a phone | `refreshSummary` in Main.
- 2026-12-23 The shift's XP lands on the top bar's level pill only after the Shift complete card has shown it; the pill then fills and pops | the save often counts the shift before the card plays, and the pill jumping ahead gave the award away | `ctx.xpLanded`, `refreshHud(snap, land)`, `SummaryCard.show(..., onRest)`, `ChefPill.set(c, land)`.
- 2026-12-23 The band over the top bar is warm, not dark, while Shift complete is up; a paper keeps its dark veil | the room behind the card is warmed and never darkened (version 61), and the dark band over it was the one leftover | `refreshSummary` in Main (attribute `Warm` on `HudScrim`); `LevelUpCard.scrim` leaves a warm band alone.
- 2026-12-23 Send to oven is the rail's one button on the cheese step of a no-toppings pizza when an oven is free; no hover option, no split slot on touch; with the ovens busy the button stays Next | Lawson (22 Dec): it "doesn't fit very well and seems to pop up too quickly"; a second button that appears over the rail cannot sit well on every screen, and on a cheese-only pizza the step after cheese has nothing to do. It replaces his own hover idea of 2 Dec, so it is flagged for him ("keep hover" reverses it) | `Stations/Make.luau` (`direct`, the Next button's label and picture).
