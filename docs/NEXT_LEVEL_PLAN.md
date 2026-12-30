# Next level plan (2026-12-28)

Yousuf's list: more and nastier enemies, a hard daily match, clearer level-up cards, consumables + victory chests, a talk about combat, multiplayer. One step per "next"; each ends with tests, sims where balance moves, a perf check and a playtest build. His answers of 2026-12-28 are built in (last section).

## Order
| # | Step |
|---|---|
| 1 | Clearer level-up cards: **done 2026-12-28** |
| 2 | Enemies, batch 1: Colony, Leech, Egg Sac, Burster elite: **done 2026-12-28** (waiting for his playtest) |
| 3 | The daily match, Today's Strain: **done 2026-12-29** (waiting for his playtest) |
| 4 | Victory chests + the first three items (Gumball, Shaken Soda, Lucky Coin): **done 2026-12-29** (waiting for his playtest) |
| 5 | Enemies, batch 2: Borer, Mimic, Hoarder, Blinker elite: **done 2026-12-29** (waiting for his playtest) |
| 6 | Dash attacks: 3-weapon test, then the rest if he likes it |
| 7 | The other three items |
| 8 | Multiplayer, M1 onwards (section 6), on its own branch |

**Fixed dates:** real testers play whatever is ready Jan 1-4; **nothing new after Jan 6**; covers, trailers (old name) and the full check Jan 7-9; submit Jan 10. The list is worked top to bottom, as fast as it goes. Anything not finished, played by him and stable on Jan 6 waits for the next update; multiplayer is merged only if it passes the same bar. Writing the code is not the slow part: his playtests, two real people on two real connections, and fixing what they find are.

Cards go first because they are the smallest and the only item from real feedback.

## 1. Clearer level-up cards
**Cause:** a new weapon's card has a sentence, but every level after that shows raw stats (`Main._stat_lines`): "Cooldown 0.55s » 0.4s", "Pierce 0 » 2", "Hit rate", "Jump range". A new player can't tell if lower is better or what it does.
- **Say what happens, in plain words, built from the data** so text and numbers can't drift apart: "Fires 27% faster", "Goes through 2 more germs", "Reaches further", "+1 bolt per shot".
- One main line, large; at most one smaller second line. No "»" pairs, no seconds. Exact numbers stay in the BUILD screen.
- Rewrite the vague passives: Replication ("+1 bolt, antibody, spark jump, T-cell and mine") names only the weapons you own; Afterimage, Adrenaline and Volatile get one short sentence each.
- Every weapon card says how it attacks in at most 8 words; the build hint (first 15 runs only today) stays on for a card you've never picked.
- Test: every card at every level has text, under a length limit, with none of the banned words (cooldown, pierce, area, hit rate). Screenshots of all cards on desktop and phone.

**Built (2026-12-28):** `Upgrades.card_lines` writes every card from the numbers in `levels` through the item's `says` templates (`data/upgrades.json`; most important stat first). Main line = what this level does; second line = the level's other gain, or when the item is good (new players), or a boost's total. One tag per card (NEW WEAPON / NEW BOOST / NEW DASH / LEVEL n / MAX LEVEL). Replication names only your weapons. A mutated card (2 levels at once) now shows what both levels give; before it showed only the first. Exact damage and speed are in the BUILD screen. Not done: hints for cards you've never picked (they stay for the first 15 runs).

## 2. Enemies
**Now:** 7 germs + the boss, but only three ways to behave (chase, shoot, lunge). Platelets, Puffers, Worms and Linked Pairs are stage extras.
**Rule for new ones:** weapons aim by themselves, so a germ must make you **move** differently, not aim differently. Each needs its own shape, a clear warning before it hurts, and one counter you can learn.

| New germ | What it does | How you beat it |
|---|---|---|
| **Colony** | Big. Pops into 3 medium germs, each pops into 3 tiny ones: 1 becomes 13 | Pop it where you have room |
| **Leech** | Leaps, clings to you, slows and drains you | Dash to shake it off |
| **Egg Sac** | Sits still and swells; after ~6 s it hatches 10 fast ones. Popped early: 2 | Go to it, don't run |
| **Borer** | Dives under the floor (can't be hit), a ripple follows you, it bursts up below you | Keep moving, dodge the ripple |
| **Mimic** | Looks like a pickup; bites when you get close | Its shine is slightly wrong |
| **Hoarder** | Ignores you, eats your XP gems and runs away fatter | Chase it: it drops everything plus a bonus |

**Two new elite powers** (4 today): **Burster** explodes into 10 small germs when it dies; **Blinker** vanishes and reappears beside you after a flash.

**Where they appear:** one new germ per stage, introduced alone with a name card, then mixed in: Wound = Colony, Blood = Leech, Lungs = Egg Sac, Gut = Borer, Brain = Mimic. Hoarder = rare, from Stage 2. Relapse stages mix all of them.
**Difficulty:** harder through behaviour, not bigger numbers (D-033). Target stays 1-2.5 tries per stage (`stage_account_sim.gd`), the opening checked with `opening_probe.gd`.
**Technical:** new `behavior` values in `World`, data in `enemies.json`; recursive splitting needs a depth and a crowd guard (`max_alive` 170, brief peak ~210). The 8-type cap (CLAUDE.md rule 8, `test_data.gd`) rises to 14. The germ atlas grows from 1024x1024 to 1024x1792 and stays one texture, so no extra draw calls. The bot must learn to shake off Leeches or the sims will lie.

**Batch 1 built (2026-12-28), campaign only** (`stages.json` `germs`, World "New germs", `tests/test_new_germs.gd`):
- *Where:* Colony from the Wound (first one at 1:10), Leech from the Bloodstream (0:40), Egg Sac from the Lungs (0:40); Gut, Brain and every Relapse mix all three. Burster elites from Stage 2. The first of each brings a name card, and the Handbook has a page for each.
- *On their own clock, not in the spawn pool:* as pool germs they took the budget of Spitters and Lancers (the real killers) and made the campaign easier (63 min instead of 77). Now one Colony comes about every 14-18 s, one Leech every 6-7 s and one Egg Sac every 15-16 s, on top of the normal waves, never during a boss fight. Tune `every_s`.
- *Leech:* leaps at where you are heading, so turning dodges it. While it leaps or holds on it takes 75% less damage: dodging or dashing is the answer, not the weapons. A dash swallows it. Its drain never takes your last health point.
- *Limits:* at most 4 Colonies, 6 Leeches and 2 Egg Sacs alive; pops stop adding germs at `max_alive` + 20.
- *Account sim, 9 new accounts, tries per stage (1-5, Relapse 1-5):* before 1.0, 1.9, 2.4, 1.7, 2.4, 2.1, 1.2, 1.9, 1.8, 2.1 (77.5 min to clear all, 43.9k gold); after 1.1, 1.9, 2.6, 1.6, 1.4, 1.6, 1.4, 2.0, 1.8, 1.8 (71.3 min, 41.9k gold). About the same difficulty; the bot answers these germs by rule, so only his playtest says how nasty they feel. The germs' own hits rarely end a run.
- *Performance:* +1.9% of our code's ms in the late fight, same draw calls. The germ atlas is 1024x1536.

**Batch 2 built (2026-12-29), campaign and daily** (`tests/test_new_germs_2.gd`):
- *Where:* Borer from the Gut (first at 0:30), Mimic from the Brain (0:25), Hoarder from the Bloodstream (1:25, then about every 80 s), Blinker elites from the Lungs; every Relapse has all of them. In the daily: Borers and Mimics on the clock, a HOARDER HEIST set piece (4 at once, one with a chest) and a day rule with Borers all match.
- *Hidden germs* (`World.TEAM_HIDDEN`): under the floor or in disguise nothing can aim at, hit or touch them; they still count toward their cap.
- *Borer:* a mound with ripples follows you, a red ring fills for 0.85 s, it bursts up (16 damage) and is dizzy for 1.1 s: hit it then. Walking on, in any direction, is enough to be missed.
- *Mimic:* a pickup with a purple glow that blinks and hops closer. Step close and it shows its teeth, lunges once and pants. Beaten, it drops the pickup it looked like.
- *Hoarder:* harmless; eats loose gems, swells and slows down, leaves after 17 s. Caught: 1.5x the XP it ate and a chest. An arrow points to it off screen.
- *Blinker:* a purple ring shows where it will appear (0.8 s), beside you.
- *Account sim, 8 new accounts, tries per stage (1-5, Relapse 1-5):* 1.1, 2.4, 1.5, 2.0, 1.5, 1.6, 1.4, 1.4, 1.8, 2.0 (16.6 runs, 67 min to clear all, 39k gold). With items: 16.5 runs, 67 min (4 accounts). With Borers every 12 s the Relapses took 2.8-4 tries, so there they come every 17 s. Daily, average player, 12 days: 2:50-5:16, median about 3:15 (before 3:40).
- *Performance:* the new germs cost nothing measurable in the late fight, but the slow rise since the last accepted version (step 2 on) reached the guard's 10% limit. Fixed without touching the look: a germ's body and eyes are drawn from one set of maths (`SpriteBatch.add_pair`), damage numbers remember their layout, the crowd search is cheaper, and the test bot (its thinking counts as game time in the benchmark) looks for special germs only when there are some. On CI: +10.2% -> +5.1% over the accepted version (limit 10%). The germ atlas is 1024x1920 (15 germs, the cap of rule 8: a 16th needs a talk).

**Elites made a threat (2026-12-30, his playtest: "the elites don't feel like much of a threat"):** campaign and daily only, `stages.json` `waves_overrides.elites` (texts in `_elites`), World `_elite_rush`, `tests/test_elite_rush.gd`.
- *Every elite dashes:* it stops, a red lane shows where it will go (it holds its line for the last 0.35 s), then it dashes about 410 px, bowling small germs aside, and hits 1.25x as hard. One dash in Stages 1-2, two in a row in 3-7 and the daily, three in 8-10; a Rammer does one more (this replaces its old charge).
- *The reward for dodging:* if every dash missed it stands out of breath for 1.1 s (stars) and takes 1.4x damage.
- *Numbers:* health x8 -> x11 (floor 6 -> 11 s of your damage), speed x1.15 -> x1.3, closes in faster from far away.
- *Measured* (average-player bot on saved accounts, one elite at a time, before -> after): health lost to one elite, Stages 1-2 4% -> 11%, 3-5 9% -> 11%, Relapse 13% -> 18%; it lives 13 / 8 / 7 s -> 16 / 11 / 9 s. 8 new accounts, tries per stage: 1.1, 1.9, 1.5, 1.9, 1.75, 2.0, 1.75, 1.6, 2.0, 1.5 (17.0 runs, 67 min; before 16.6 runs). Daily, 12 days: 2:43-4:51, median about 3:30.

**Open, his to decide: germ health over a run** (he asked how to stop everything evaporating once you evolve). Measured on the same accounts: in the Relapses the number of germs near you falls from 5.9 in minute 1 to about 3.3 from minute 2 on; the first evolution comes at about 1:30-2:30. Four ways tried (scratch only, nothing built), germs near you in Relapse minute 2 / 3 and how often you go down in a run (now 3.5 / 3.2 and 1.1 with health topped up each time):

| Way | Near you | Downs | Small germs last |
|---|---|---|---|
| Every germ tougher from 1:30 (+60% a minute) | 5.6 / 6.6 | 2.65 | 2x as long |
| **Only medium and big germs, from 1:30 (+80% a minute)** | 5.6 / 4.9 | 2.0 | the same |
| Every germ +60% per evolution you own | 5.1 / 5.1 | 1.9 | 1.8x as long |
| Medium and big +100% per evolution | 3.8 / 4.1 | 2.0 | the same |

Recommended: the second. Small germs keep popping in one hit (the fun part), what is left standing is the big ones. Not tied to evolutions, so evolving never feels punished. It needs damage or healing eased a little to keep the tries per stage.

## 3. The daily match (working name: **Today's Strain**)
One hard, endless match a day, the same for everyone. No boss to win: how long can you last?
- **Same for everyone:** the UTC date picks the organ, the starting weapon, the weapons on offer, 2 special rules (from the existing curveballs, organ hazards and Symptoms) and the whole wave script. Waves and card offers get their own random streams, so what you do can't change what comes.
- **Same strength for everyone, and it must never feel like a downgrade** (his condition: going from an upgraded account to a new one feels slow and unsatisfying). So the shared cell is a **supercharged** one, not a new one, and the difficulty comes from the germs:
  - **Feel is at the top of the shop or above.** A new account is far behind a full one: 30% slower movement and fire rate, 1 dash instead of 2 (and slower to recharge), half the pickup reach, no extra projectiles. The daily gives everybody the full-shop values for all of these, so nobody ever moves or shoots slower than at home.
  - **Starts already strong:** the day's weapon is **evolved from the first second**, with a second weapon at mid level. Big kills straight away; the slow first two minutes don't exist here.
  - **One power of the day that no normal run has**, so it is different rather than less: every kill explodes, 4 dashes, giant weapons, every level-up is mutated (2 levels at once), a permanent clone, dashing freezes time... About 10 to rotate, shown on the menu card.
  - **One item of the day**, the same for everyone and free, which also shows players what items do. Your own items stay home.
  - Germ health and numbers are tuned against this cell. Check: a full-shop account and the daily cell side by side in the sim (movement, kills per minute in the first minute); the daily must be equal or higher. Then his own hands decide.
- **Different waves:** not a steady drip but a set piece every 30-40 s with a short breather: a wall with one gap, two closing rings, a spiral, a stampede across the screen, an elite with a bodyguard ring, an egg field, a Hoarder heist. A random stage boss every 3 minutes. It speeds up until you die.
- **Hard:** most people should fall at 2-4 minutes, very few pass 8. Set with sims, then with his own runs.
- **Rewards by time**, each paid once a day, always showing the next one: 1:00 gold, 2:00 more gold, 3:00 a consumable, 4:30 Genes, 6:00 that day's cosmetic, 8:00 a big chest, 10:00 a rare badge. Until items exist (step 4), 3:00 pays gold. Unlimited tries; a retry can only add what you haven't earned.
- **Bragging:** score = time survived, kills break ties. Results show today's best, your all-time best and a copyable line: "One Cell Army daily #12: 4:37".
- **Ready for a leaderboard:** each best is stored as {day, rules version, time, kills, build} and goes through `Online.submit_score` (a stub today). CrazyGames' own boards are invite-only, one per game and reset weekly, so a true daily board needs our own small service: the same free Cloudflare account multiplayer needs. Names = CrazyGames username or a generated one, never typed, so nothing needs moderating.
- **Menu:** a big card at the top of the Daily page, above the missions. Opens after the first stage clear.
**Built (2026-12-29):** `data/daily.json` (everything tunable), `Daily` (the date's plan, wave script, reward ladder, your record in `settings.daily_match`), `GameData.apply_daily`, World "Today's Strain" section, `StrainScreen` (the Daily page's first tab; missions are the second tab because both don't fit one screen), its own results page. 11 powers, 12 rules, 6 set pieces (the Hoarder heist comes in step 5). Things decided while building:
- Organ, weapon, power and rules each go through a shuffled list, so nothing comes back before everything else has had its day.
- Germs get tougher by a **factor** every minute (health x2.2, damage x1.5): with plain growth the supercharged cell lived for 20 minutes.
- Sim, `tools/sim/daily_sim.gd`, 12 days, average-player bot: dies at 2:53-7:39, median about 4:10; every power lands in the same range. Feel (`--feel 1`): movement 250-264 px/s against 228-270 for a finished account, first dash back sooner or equal, 2,100-2,600 kills in the first minute against 1,200-1,300. `tests/test_daily.gd` fails if the cell ever drops below a finished account in speed, dashes or health.
- It counts for missions, kills and time played. A borrowed cell doesn't count for "reach level 30", streak or evolution trophies. New trophy Daily Survivor: 3:00, 6:00, 10:00.
- CHEATS: play other days or powers, earn the day's rewards again.
- Shared seed and no permanent upgrades were already agreed for a "Daily Outbreak" (D-043); this brings it forward.

## 4. Chests and consumables
**Victory chest:** the first clear of each campaign stage (5 + 5 Relapse = 10) opens a chest on the results screen, reusing the chest animation (`ChestShow`). Always gold, plus one random prize: consumables, Genes, or a cosmetic you don't own (never a duplicate). Players who already cleared stages get those chests waiting.

**Items: things the patient swallowed.** (Rewritten 2026-12-28: he rejected the first set, heal/bomb/revive, as boring; items must be creative, unique and fun. **No heals, no revives, no plain stat boosts.**) You are inside a person, and people swallow strange things. Every item is a real, oversized object that drops into the fight, looks funny at a glance, and changes how the next 10-15 seconds are played.

| Item | What happens |
|---|---|
| **Gumball** | A sticky ball lands. Germs that touch it get stuck and it grows. **Dash into it to kick it**: it rolls across the floor collecting more, then bursts with everything inside |
| **Shaken Soda** | You ride the can: 6 s of wild speed, you only steer. Foam sprays behind, you bounce off the screen edges and send germs flying |
| **Lucky Coin** | A giant coin flips. **Heads:** every germ on screen turns to gold. **Tails:** a furious elite lands, carrying a chest |
| **Chattering Teeth** | Wind-up toy teeth hop around chewing up germs, and turn on whatever you dash through |
| **Face Sticker** | Slaps your face on the biggest germ near you. Every other germ thinks it's you and attacks it |
| **Ice Cube** | The floor freezes for 10 s: germs can't turn or stop, so they skid past you and smash into each other |

- **They combine**, which is why there are two slots: kick the Gumball on ice and it never slows down; ride the Soda into it; put the Sticker on a germ, then roll the ball at the crowd around it.
- **First three:** Gumball, Shaken Soda, Lucky Coin (most different from each other). The rest follow if they are fun. Spare idea: Hot Pepper (a burning germ panics and sets fire to every germ it bumps into).
- **Technical:** World state and events like the abilities; damage through `_ability_power()` so it holds up in later stages; stuck germs leave the crowd count; bosses and elites can't be stuck, stickered or gilded, only hurt or pushed; objects drawn in code, one texture.
- **Get them:** gold (new tab in Upgrades), elite chests during a run (goes into an empty slot), victory chests, daily match rewards.
- **Use them:** two small slots beside DASH (keys 1 and 2, or tap), hidden until you own an item (his OK, 2026-12-28; this ends the "DASH is the only button" rule). A used item is gone.
- **Balance:** stages must be beatable without any. Prices come from the economy sim: a treat now and then, not a tax.
- **Real money:** none. Random chests must stay unpaid (loot-box rules).
- **Save:** Profile v11 (item counts, chests claimed), with old saves and cloud merges tested so spent items don't come back and nothing is lost.

**Built (2026-12-29):** `data/items.json` (every number, prices, chest contents), `Items` (what you own: counts, pockets, buying, victory chests; Profile v11), `RunItems` (what they do in a run; World holds one or null), `ItemArt` + `assets/processed/overhaul/items.png` (made by `tools/build_assets.py --items`), `ItemsScreen`, `tests/test_items.gd`. Decided while building:
- **Victory chest:** on a first clear the results' big button says OPEN YOUR CHEST, then turns into NEXT. An unopened chest hops on the menu's picture (that is also how players who already cleared stages get theirs). Stages 1-3 give Gumball, Soda and Coin in that order, so each item is met one at a time.
- **Two pockets fill themselves** with what you own; ITEMS (a tab in Upgrades) is only for changing or buying. The tab and the buttons stay hidden until your first item. Side modes have no items.
- **Gumball:** 60 germs fill it, then it waits 4 s for a last kick before it pops by itself. Elites and bosses don't stick, they get hit. **Soda:** you can't be hurt and can't dash while riding; the camera holds still so the screen's edges are the walls. **Coin:** heads pays about 45-150 gold (price 150, half the flips), so it can't be farmed.
- **The daily** has a free item of the day, the same for everyone, refilled by every boss; the 3:00 reward is that item to keep.
- An item found in an elite's chest is in your pocket at once (at most 2 a run).
- **Changed the same day (his note):** every item costs 300, a pocket holds up to 3 of a kind and all 3 can be used in one run, 18 s apart (`max_uses`, `cooldown_s`; the button shows how many are left and the seconds). The daily gives 3 of the item of the day, and each boss one more.
- **Found while testing that:** in the daily, damage that spills over from germs (their health grows 2.2x a minute) could one-shot a boss from about 6:00 on. It no longer grows against bosses (`GROWN_SRC`).
- **The Lucky Coin's elite is a mini boss now, The House** (2026-12-30, his note: the chest was a jackpot, the elite no threat). The chest stays at 3. It is 1.25x as big, has 1.6x an elite's health (at least 15 s of your damage), dashes three times in a row with a ring of 8 shots at the end of each, and items only chip it like a boss. Average-player bot at full health: knocked out in about one fight in three (before: 0% in Stages 1-2, 2% in 3-5, 15% in Relapse).
- **Sims:** 4 whole new accounts (average-player bot) with and without items: 15.8 runs to clear all ten stages both times (1.0-2.3 tries per stage), 65 vs 64 min, 2,620 vs 2,420 gold a run (26 items used per account). Items are fun, not needed. Daily with its free item: median 4:12 over 12 days (3:07-5:33; before 4:10). Perf (step 4 against the commit before it, same machine): no measurable cost without an item in use, +6.9% in all against the accepted baseline on CI (limit 10%); in use: +3 to +7 draw calls and about 0.1 ms (coin), 0.2 ms (a full gumball), 0.4 ms (soda) a frame.

## 5. Combat: dash attacks (he said yes to the test, 2026-12-28)
**The problem:** weapons fire by themselves and dodging is all you do. DASH is the one thing you press, and it only gets you out of trouble.

**Dash attacks.** Every dash also fires a special move from your starting weapon:

| Weapon | Your dash also... |
|---|---|
| Pulse Bolt | fires a burst of bolts behind you |
| Antibodies | flings them outward, then they return |
| Fever Pulse | leaves a burning trail |
| Nerve Spark | runs lightning along your path |
| Phago Lash | spins a full-circle slash where you land |
| Mines | drops three in a line |
| T-Cells | sends them all at the spot where you land |
| Complement Ray | fires a beam along your path |

Why: no new button, dashing becomes attack and escape in one, "do I save it?" becomes a real choice, and the starting weapon finally changes how you play. Risk: it overlaps the dash cards (Lunge, Volatile, Afterimage), which would build on it instead. Test with 3 weapons, off by default.

**Considered:** stand still to charge power (tense, but fights the dodging); manual aim (more skill, but bad on phones and a different game); a big reward for near misses (exists as Perfect Dodge; it only needs to be more visible, worth doing anyway).

## 6. Multiplayer
Design and rules: `docs/COOP_DESIGN.md`. This narrows it to a first version.
- **First version (default, not yet confirmed):** 2 players, friends only (link or room code), a normal campaign stage, shared XP but each picks their own cards, stand by a fallen friend to revive them. No random matchmaking: an empty queue looks dead. No chat, so nothing to moderate.
- **How:** the host's game runs the match and sends it to the friend; a small free Cloudflare relay passes messages. Its free plan covers roughly 160 co-op runs a day (COOP_DESIGN section 6); past that, co-op stops until midnight UTC and nothing is billed. If it gets popular, players connect directly instead.

| Step | What | Proves |
|---|---|---|
| M1 | Two players inside `World` (about 180 lines there use the player's position, plus 54 in the view), with the bot as player 2; one-player runs stay identical | the refactor is safe |
| M2 | **Two players on one keyboard** (WASD + arrows) | whether co-op is **fun**, before any server work. Could ship by itself |
| M3 | Relay + host/guest over the internet, tested with fake lag | it works online |
| M4 | Invite links, room codes, CrazyGames room reporting, leaving and rejoining | real friends can use it |
| M5 | Balance for two, performance for two sets of weapons, real devices | it's good |

**Stop point:** if M2 isn't clearly more fun than playing alone, stop there.
**Needs from him:** a free Cloudflare account (M3) and a friend to test with (M2 on).

## His answers (2026-12-28)
1. **Daily, same strength for everyone:** yes, but it must not feel bad or like a downgrade; give it a different baseline (section 3).
2. **Item buttons:** yes. The first item ideas: no; creative, unique and fun ones instead (section 4, new set waiting for his reaction).
3. **Dash attacks:** yes.
4. **Submitting without multiplayer:** fine, but he expects it may be ready in time; decided on Jan 6 by what is finished (Order).
