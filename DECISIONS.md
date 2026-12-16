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
