# Pete's Pizzeria: roadmap to a published game

16 Dec 2026. Lawson approves this once ("go", or edits lines). After that it is the approval for every slice below; design calls are logged in `DECISIONS.md`, progress in `PROGRESS.md`, live status in `STATE.md`. Every number is a first guess to be tuned from analytics after launch.

**Goal:** a stranger plays 1 to 2 hours, meets something new every 5 to 10 minutes, and has a reason to come back tomorrow.

## Slices (one at a time; done = published + a box ticked in PROGRESS.md)

| # | Slice | A player can now... |
|---|---|---|
| 1 | **Get parked work live.** Publish the PR 8 build (Make tab, freehand cut, serve payoff, save v2, levels, coin shop, tab motion). Upload the 3 shop pictures, fix the level-up card background, put Studio's coin clink line in the repo, check for other players' saves, note rollback version. | level up, earn coins and buy the 3 upgrades in the live game |
| 2 | **Room restoration v1.** Inherited look in the Order room (leak, cracked window, worn walls) and the tip jar, bench and awning as Blender pieces that appear when bought. Short skippable intro ("Pete left you his pizzeria"). | see the shop get fixed up by what they buy |
| 3 | **Content ladder to level 10.** New XP curve and shift bonus, levels 4 to 6 with existing toppings, upgrades 4 to 9, Extra well done bake, bigger shifts, next-unlock tease on the summary, analytics events. | climb ten levels with a new thing every few shifts |
| 4 | **Return hooks.** Daily streak reward, daily special recipe, overnight tip jar, "come back tomorrow" line on the last summary. | come back tomorrow and get something for it |
| 5 | **New toppings.** Pineapple, bacon, sausage, onion (stand-in art first) giving Hawaiian, Meat Lovers, Veggie Supreme. | make 10 pizzas |
| 6 | **Bread oven.** First appliance: garlic bread with a brush-the-butter gesture, ordered as a side. | add a side to orders |
| 7 | **Drink machine and dessert oven.** Hold-the-lever pour; scoop-the-dough cookies. Twelve dishes reached. | serve full meals |
| 8 | **Launch polish.** Motion and sound pass (Lawson's 2 Dec notes), real-phone check, icon and thumbnails, then Lawson switches the game to Public. | find it and play it on a phone |
| 9 | **After launch.** Tune from analytics; pick the second business (franchise vs buyout); any Robux items. | (decided from real data) |

Art never blocks a slice: stand-ins ship, real art replaces them later. Astra gets one batch request per slice, following RELAY-PROTOCOL.md.

## Economy basics

- **Shift = one day.** Base 3 guests (tutorial day 1). Upgrades and perks add guests, up to 8.
- **XP:** 15 per pizza at a 100 % grade (scaled by grade, today 10), plus 15 for finishing a shift.
- **Coins:** today's pay (about 10 a pizza at a good grade) plus upgrade and perk bonuses.
- **Assumed pace** (to be measured): about 90 s per pizza, a 3-guest shift in about 5 min, so 12 to 15 XP and 7 to 12 coins a minute.

## Level table (total XP; target minute of play)

| Lvl | XP | ~min | Guaranteed unlock | New dishes |
|---|---|---|---|---|
| 1 | 0 | 0 | Cheese pizza | 1 Cheese |
| 2 | 60 | 6 | Pepperoni | 2 Pepperoni |
| 3 | 160 | 12 | Basil | 3 Margherita, 4 Pepperoni Basil |
| 4 | 280 | 20 | Mushroom | 5 Mushroom Pepperoni |
| 5 | 420 | 28 | Bell pepper | 6 Garden |
| 6 | 580 | 37 | Olive + Extra well done bake | 7 Half & Half |
| 7 | 760 | 47 | Pineapple + bacon | 8 Hawaiian |
| 8 | 960 | 58 | Bread oven in the shop | 9 Garlic bread (family) |
| 9 | 1180 | 70 | Sausage | 10 Meat Lovers |
| 10 | 1420 | 83 | Onion | 11 Veggie Supreme |
| 11 | 1680 | 97 | Drink machine in the shop | (drinks don't count) |
| 12 | 1960 | 112 | Dessert oven in the shop | 12 Cookies (family) |
| 13+ | +300 each | | Next item inside an owned appliance (breadsticks, root beer, brownie...) | |
| 15 | 2560 | ~150 | "Fully restored" goal: the franchise offer is teased | |

Every level also gives the pick-one-of-three perk (Bigger tips, More patience, Lunch rush; existing caps).

## Coin shop (each piece visible in the Order room, each with a real benefit)

| # | Upgrade | Price | Level | Benefit | Room change |
|---|---|---|---|---|---|
| 1 | Tip jar | 20 | 1 | +1 coin a pizza | jar on the counter |
| 2 | Waiting bench | 60 | 1 | +10 s patience | bench by the window |
| 3 | Patch the roof | 90 | 2 | +2 XP a pizza | leak and bucket gone |
| 4 | Striped awning | 120 | 3 | +1 guest a shift | awning outside the window |
| 5 | New window glass | 160 | 4 | +1 coin a pizza | crack gone, brighter light |
| 6 | Potted plants | 220 | 5 | +10 s patience | plants by the door |
| 7 | Fresh paint | 280 | 6 | +3 XP a pizza | cream and mint walls |
| 8 | Checked tables | 340 | 7 | +1 guest a shift | tables and chairs |
| 9 | Hanging lights | 420 | 8 | +2 coins a pizza | lamps over the counter |
| 10 | Neon OPEN sign | 550 | 10 | +1 guest a shift | sign in the window |
| A1 | Bread oven | 400 | 8 | garlic bread sides | oven on the back wall |
| A2 | Drink machine | 450 | 11 | drink sides (+2 coins each) | fountain on the counter |
| A3 | Dessert oven | 650 | 12 | cookie sides | second oven |

About 3,700 coins in all: roughly the first 2 to 2.5 hours, one purchase every 1 to 2 shifts early.

## Return hooks

1. **Daily streak:** 25 / 40 / 60 / 80 / 100 / 120 coins, day 7 a chef hat cosmetic; a missed day restarts the streak.
2. **Daily special:** one unlocked recipe pays double today, shown on the Order screen; changes at midnight UTC.
3. **Overnight tip jar:** with the jar owned, it holds up to 30 coins waiting on return.
4. **Next-unlock tease:** the summary says what the next level gives and how far away it is.
5. **Friends as customers:** friends' avatars walk in (built), a reason to bring them.

## Measured from launch (slice 3 adds them)

Funnel: join, tutorial done, shift 1/3/5/10, level 2/5/10, first purchase. Economy: coins earned by source, coins spent by item. Retention: day-1 and day-7 returns. Tuning after launch uses these, not guesses.

## Only Lawson decides

Robux prices or game passes (none planned before launch), anything that could wipe saves, switching the game to Public (slice 8), and the second business.
