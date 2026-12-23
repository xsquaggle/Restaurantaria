# Pete's house style: the look and motion standard

Version 0.9, 21 December 2026, wording updated 23 December. Every screen in the game follows this page for its look, motion, sound and touch.

It is set from the level-up Lawson approved: the picture of 20 December and the moving preview of 21 December. His words: "That is absolutely lovely." and "I want the ENTIRE game's UI look and animation mechanics to be tied around this style." It becomes version 1.0 when the level-up is built in the game and he approves it in play.

- Reading copy for Lawson: [Pete's house style](https://claude.ai/artifact/Y8exsesW6SMqgEedSUHiMh). This file is the one threads work from.
- The reference: [Level-up motion preview](https://claude.ai/artifact/TFZyt61c91tpoc1NiDbXuQ), film `restaurantaria/audit-2026-12-21/levelup-proposed-sketch.mp4` in the project files.
- Where the rules were worked out: `restaurantaria/audit-2026-12-21/LEVEL-UP-AUDIT.md` (19 faults, 18 motion rules, sources).
- Outside this page: the play surfaces (dough, ovens, cutting board, the room) and all food. They are artwork and stay under the V2 station mockups.

## The look: eight things that make it

| # | What | In the level-up | Rule for every screen | In code |
| --- | --- | --- | --- | --- |
| 1 | **A warm room, never a dark veil** | The room behind is blurred and warmed. Rays of light turn slowly behind the title. | A screen that opens over the game blurs and warms what is behind it. Light sits behind the hero. No dark teal veil. | `Theme.Light.ray`, `.edge`, `.flash` |
| 2 | **Chunky lettering** | "LEVEL 2!" is live text in three layers: a face tinted top to bottom, a brown outline 5.5% of its size, and a darker side 10% below it. It sits loosely tilted. | Every screen title and every stamp uses this lettering. Body text stays plain Nunito. | `Theme.Lettering.word`, `.name`, `.stamp` |
| 3 | **One gold thing** | Only the "2!" and the amounts (+1, +10) are gold. | Gold marks the one thing that was won or that counts. One gold item in a group. | `Theme.Lettering.number` |
| 4 | **Thick, soft pieces** | The panel is a tomato-red frame with a bevel round a cream face. Cards have a lip below, so they look thick. Corners are wide and round. | Panels and cards are thick pieces with a frame or a lip. Never a flat box with a thin line. | Kit pictures: panel, card, green strip, mint pill |
| 5 | **Colours have jobs** | Cream is the surface. Red is the frame and the main button. Gold is the reward. Green is success. Mint is information. Brown is ink. | A colour never takes a second job. The doneness colours and red for burnt or error stay as already bound. | `Theme.Colour`, `Theme.Light.onMint`, `.onGreen` |
| 6 | **Pictures lead, words are few** | A perk card is a picture about 40% of its width, a two-word name and one benefit line. The amount is one and a half times the size of its words. | A card is a picture, a name and one line. Numbers are larger than their words. Text floors 16, 14, and 18 for a phone heading. | `Theme.Type` |
| 7 | **Hand-placed, never square-on** | The title tilts. Cards are dealt at -10, 7 and 11 degrees. The hat is perched. | Hero pieces sit a few degrees off level. Everything is rounded. No hairlines and no hard rings. | |
| 8 | **Depth in layers** | Back to front: the room, the light, falling toppings, the card, the words, a few sparkles. | Effects sit behind the words. Anything in front of the content is gone within 0.8 seconds. | `MotionPlan.FEEL.frontEffectMax` |

## The motion: eight things that make it

| # | What | In the level-up | Rule for every screen | In code |
| --- | --- | --- | --- | --- |
| 1 | **A story in beats** | Three acts with one hero each: the number, the gift, the choice. | One hero at a time. Every arrival that matters builds up, hits and settles. | The screen's own timing table |
| 2 | **Cause and effect** | A spark leaves the full bar and becomes the burst. "2!" knocks the 1 away. The card grows only when the next thing arrives. The reward flies to the top bar. | Nothing fades in from nowhere. Every arrival has a source and every reward travels to where it lives. A panel is never bigger than what is on it for more than 0.15 seconds. One screen at a time, and a screen leaves as one piece in 0.22 seconds. | `FEEL.emptyMax`, `.screenLeave` |
| 3 | **Springs in, quick out** | Four springs that overshoot by 10 to 30 percent. | Arrivals use one of the four springs. Exits take two thirds of the arrival and speed up as they go. Nothing arrives on a plain fade. | `MotionPlan.SPRING`, `.sprung`, `.easeIn`, `FEEL.exitShare` |
| 4 | **Never all at once** | Letters land 45 ms apart, cards 90 ms apart. | Groups are staggered. | `FEEL.letterGap`, `.cardGap` |
| 5 | **Weight, saved for the peak** | Pictures squash when they land. Three freezes of 30 to 55 ms. One shake of 12 px. The view punches in. | Pictures squash; text only scales and turns. Only the biggest landing on a screen freezes and shakes. Small things get neither. | `MotionPlan.ring`, `FEEL.freeze…`, `.shake…` |
| 6 | **The party is the prize** | Pepperoni rains for a pepperoni unlock. Each perk bursts in its own way. | Particles are the game's own things: toppings, coins, flour. A payout is shown with coins. A little paper confetti may join a celebration. | |
| 7 | **Alive while waiting** | The cards hop in turn, a sheen passes, sparkles twinkle. | While the game waits for the player, something small moves every 2 to 3 seconds. | `FEEL.idleMin`, `.idleMax` |
| 8 | **Touch answers at once** | A press squeezes the card to 94% with a warm tint in 70 ms. A pointer lifts it 7 px. A tap skips the arrival. | A press shows within 70 ms and a pointer within 140 ms. A press warms, it never greys, and no button looks dead. Any arrival can be skipped and is ready within 0.15 seconds. The first tap is possible within 2.5 seconds, or 4 for a rare reward. | `FEEL.pressIn`, `.hoverIn`, `.cardPress`, `.buttonPress`, `.firstTap`, `Theme.Light.pressTint` |

The four springs (f = cycles a second, z = damping):

| Name | f | z | Overshoot | Use |
| --- | --- | --- | --- | --- |
| pop | 3.6 | 0.40 | 25% | Letters, pictures, short words |
| settle | 3.0 | 0.50 | 16% | Cards and panels landing |
| unfold | 2.9 | 0.60 | 10% | A panel opening or growing |
| wobble | 3.3 | 0.36 | 30% | A tilt coming upright |

## Sound, vibration and reduced motion

- Every beat has a sound. All sounds are in one key, and the pitch climbs toward the peak. A bigger reward is richer, never louder.
- Vibration on phones: a light click on a press and a short knock on the biggest landing. A proposal until tried on a real phone.
- Reduced motion keeps the order and the sound. It drops the travel, the shake and the freezes.

## How it is locked in

1. **This page.** Every thread that changes a screen reads it first. The level-up is the reference build.
2. **One kit in code.** The look lives in `src/client/Theme.luau` (`Lettering`, `Light`, `Type`). The feel lives in `src/client/MotionPlan.luau` (`SPRING`, `FEEL`, `spring`, `easeIn`, `ring`). A screen's file says when its beats happen. It holds no colours, fonts or curves of its own. The builders for chunky lettering and thick panels sit inside `LevelUpCard.luau` today; the level-up build moves them into `Widgets.luau`, so the level-up is the first screen on the kit and not a one-off.
3. **A gate that fails.** `tests/style_check.luau` checks the kit's numbers (57 checks). `python3 -I tests/offline/style_gate.py` counts the colours, fonts and tweens written straight into screen files: 195 in 28 files on 21 December. A file may never go above its allowance, a new file gets none, and allowances only go down (`--update` after a screen is moved over).
4. **A done test.** A screen is finished when the answer to each line below is right, and Lawson has seen a clip of it beside the level-up.

### The done test

1. Is there one hero at every moment?
2. Does every arrival come from somewhere, and does every reward travel home?
3. Is a panel ever empty for more than 0.15 seconds, or are two screens ever half visible together? (No.)
4. Is the title in chunky lettering, with one gold thing?
5. Are the surfaces thick pieces, with a warm room behind and nothing dark?
6. Do all arrivals use one of the four springs, and are exits quicker?
7. Does a press answer within 70 ms with a warm tint, with no grey and no dead button?
8. Can the player tap within 2.5 seconds (4 for a rare reward), and does a tap skip?
9. Does every beat have a sound, is a payout shown with coins, and do the particles (the game's own, or a little confetti for a celebration) stay behind the words?
10. Does it pass the style gate, the text floors and 48 px targets at 667 by 375 and 1920 by 1080?

## Where each screen stood on 21 December (historical)

**Historical.** This ranking is the starting point as it was on 21 December. It was judged from stills of private versions 49 to 54 and from the code, not from play and not on a real phone. The level-up, the grade card, Shift complete, the plain cards and the shop have been restyled since (private version 81), so it no longer describes the game. Farthest first.

| Rank | Screen | Distance | Biggest gaps | Fixed in step |
| --- | --- | --- | --- | --- |
| 1 | Pete's note, day cards, goals card, star earned | Far | A plain cream box with a thin line, a flat title, a dark veil, no picture, no hero. | C |
| 2 | Coin shop | Far | Flat cards and title, grey buttons on what cannot be bought yet, small text, its own tweens, no sound. | C |
| 3 | Level-up card as built | Far | The 19 faults in the audit. | A |
| 4 | "Excellent" and step-complete praise | Far | A flat green word. Lawson asked on 2 December for it to be much more noticeable. It becomes a green stamp with a freeze. | B |
| 5 | Order receipt | Middle | The grade ring and rows move well. Flat title, thin frame, small text. | B |
| 6 | Shift summary | Middle | The richest motion in the game today, with glow and rays. Flat title, thin frame, paper confetti, and it gives the new level away. | A and B |
| 7 | Order ticket and hint chips | Middle | Flat paper and small text. Lawson, 3 December: the happiness bar is not cartoony enough. | D |
| 8 | Station buttons and the Make step strip | Middle | Mauve waiting buttons. Lawson said the strip "doesn't look polished yet". The topping station has 12 tweens of its own. | D |
| 9 | Top bar | Near | The pills have the right shape. Rewards do not land on it yet. | A (the flight home), then D |
| 10 | Bottom tabs | Near | Animated selects with sound already. They move onto the four springs. | D |

### Order of work (historical)

This was the order proposed on 21 December. The order now followed is in the overhaul plan of 22 December, `restaurantaria/audit-2026-12-22/UI-OVERHAUL-PLAN.md` in the project files. Screens were to be moved over by shared piece, not one by one, with each step ending in something Lawson can see and play.

- **A. The level-up, built on the kit.** It moves the lettering and panel builders into `Widgets`, and adds the flight home, the topping rain and the stamp as shared moves.
- **B. Every-pizza and every-shift rewards.** Shift summary, order receipt, the "Excellent" stamp.
- **C. The plain cards.** One house panel, title and button change the shop, Pete's note, day cards, goals and the star at once.
- **D. What is always on screen.** Ticket, hint chips, top bar, station buttons, step strip, tabs.

## Not settled

- This page is set from a moving sketch in a web page, not from the game. The colours in `Theme.Lettering` are read from the approved picture.
- Nobody has heard a sound yet. Nothing has been seen on a real phone. Vibration is untried.
- The kit pictures (panel, card, green strip, mint pill, hat, title marks) are stand-ins cut from the approved picture. They and five delivered effect pictures wait for Lawson's upload OK. The look cannot spread before that.
- The payout direction is settled and not yet judged in play. Lawson, 23 December: "the settled payout direction: coins with a little confetti for celebration". The paper confetti he asked for on the shift summary (28 October) and the two-ladle sauce bonus (1 December) stays, as a little celebration beside the coins.
- Small calls made here: a button squeezes to 97% (Astra's number, already in the game) and a card to 94% (the preview).
