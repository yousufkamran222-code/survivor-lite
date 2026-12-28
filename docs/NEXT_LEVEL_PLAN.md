# Next level plan (2026-12-28)

Yousuf's list: more and nastier enemies, a hard daily match, clearer level-up cards, consumables + victory chests, a talk about combat, multiplayer. One step per "next"; each ends with tests, sims where balance moves, a perf check and a playtest build. **[decide]** = his call; the default is used if he just says go.

## Order
| # | Step | When |
|---|---|---|
| 1 | Clearer level-up cards | before the testers |
| 2 | Enemies, batch 1: Colony, Leech, Egg Sac, Burster elite | before the testers |
| 3 | Daily match | before the testers if it's ready |
| - | **Real testers** (still the most important step of `CG_READINESS`) | Jan 1-4 |
| 4 | Enemies, batch 2: Borer, Mimic, Hoarder, Blinker elite | Jan 4-6 |
| 5 | Victory chests, then consumables | Jan 4-6; moves after launch if anything slips |
| 6 | Fix what testers found, covers + trailers (old name), full check. **Nothing new from Jan 7** | Jan 7-9 |
| - | **Submit** | Jan 10 |
| 7 | Dash attacks (if he likes the idea, section 5) | after submitting |
| 8 | Multiplayer | after submitting, on its own branch |

Cards go first because they are the smallest and the only item from real feedback. Multiplayer goes last: it touches almost every line of the simulation and must not put Jan 10 at risk.

## 1. Clearer level-up cards
**Cause:** a new weapon's card has a sentence, but every level after that shows raw stats (`Main._stat_lines`): "Cooldown 0.55s » 0.4s", "Pierce 0 » 2", "Hit rate", "Jump range". A new player can't tell if lower is better or what it does.
- **Say what happens, in plain words, built from the data** so text and numbers can't drift apart: "Fires 27% faster", "Goes through 2 more germs", "Reaches further", "+1 bolt per shot".
- One main line, large; at most one smaller second line. No "»" pairs, no seconds. Exact numbers stay in the BUILD screen.
- Rewrite the vague passives: Replication ("+1 bolt, antibody, spark jump, T-cell and mine") names only the weapons you own; Afterimage, Adrenaline and Volatile get one short sentence each.
- Every weapon card says how it attacks in at most 8 words; the build hint (first 15 runs only today) stays on for a card you've never picked.
- Test: every card at every level has text, under a length limit, with none of the banned words (cooldown, pierce, area, hit rate). Screenshots of all cards on desktop and phone.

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

## 3. The daily match (working name: **Today's Strain**)
One hard, endless match a day, the same for everyone. No boss to win: how long can you last?
- **Same for everyone:** the UTC date picks the organ, the starting weapon, the weapons on offer, 2 special rules (from the existing curveballs, organ hazards and Symptoms) and the whole wave script. Waves and card offers get their own random streams, so what you do can't change what comes.
- **Fair [decide, default yes]:** everyone plays the same fixed strength. No shop, Lab or consumables, or the leaderboard only measures who has grinded longest.
- **Different waves:** not a steady drip but a set piece every 30-40 s with a short breather: a wall with one gap, two closing rings, a spiral, a stampede across the screen, an elite with a bodyguard ring, an egg field, a Hoarder heist. A random stage boss every 3 minutes. It speeds up until you die.
- **Hard:** most people should fall at 2-4 minutes, very few pass 8. Set with sims, then with his own runs.
- **Rewards by time**, each paid once a day, always showing the next one: 1:00 gold, 2:00 more gold, 3:00 a consumable, 4:30 Genes, 6:00 that day's cosmetic, 8:00 a big chest, 10:00 a rare badge. Until consumables exist, 3:00 pays gold. Unlimited tries; a retry can only add what you haven't earned.
- **Bragging:** score = time survived, kills break ties. Results show today's best, your all-time best and a copyable line: "One Cell Army daily #12: 4:37".
- **Ready for a leaderboard:** each best is stored as {day, rules version, time, kills, build} and goes through `Online.submit_score` (a stub today). CrazyGames' own boards are invite-only, one per game and reset weekly, so a true daily board needs our own small service: the same free Cloudflare account multiplayer needs. Names = CrazyGames username or a generated one, never typed, so nothing needs moderating.
- **Menu:** a big card at the top of the Daily page, above the missions. Opens after the first stage clear.
- Shared seed and no permanent upgrades were already agreed for a "Daily Outbreak" (D-043); this brings it forward.

## 4. Chests and consumables
**Victory chest:** the first clear of each campaign stage (5 + 5 Relapse = 10) opens a chest on the results screen, reusing the chest animation (`ChestShow`). Always gold, plus one random prize: consumables, Genes, or a cosmetic you don't own (never a duplicate). Players who already cleared stages get those chests waiting.

**Consumables:** bring up to 2 into a run; a used one is gone. Most reuse things the game can already do, so they are cheap to build.

| Item | Effect |
|---|---|
| **Bandage** | Heal 40% now |
| **Antibiotic** | Pops every small germ on screen, hurts elites |
| **Sugar Cube** | Lures every germ to one spot for 5 s |
| **Adrenaline Shot** | 8 s of double fire speed |
| **Sponge** | Pulls in all XP on the floor |
| **Stem Cell** | Brings you back once, by itself, at 50% health (max 1 per run) |

- **Get them:** gold (new tab in Upgrades), elite chests during a run (goes into an empty slot), victory chests, daily match rewards.
- **Use them [decide, default a button]:** two small slots beside DASH (keys 1 and 2, or tap). This ends the "DASH is the only button" rule, so slots stay hidden until you own an item. The alternative is automatic use, which needs no buttons but gives you no decision.
- **Balance:** stages must be beatable without any. Prices come from the economy sim: a treat now and then, not a tax.
- **Real money:** none. Random chests must stay unpaid (loot-box rules).
- **Save:** Profile v11 (item counts, chests claimed), with old saves and cloud merges tested so spent items don't come back and nothing is lost.

## 5. Combat: for discussion, nothing decided
**The problem:** weapons fire by themselves and dodging is all you do. DASH is the one thing you press, and it only gets you out of trouble.

**Recommended: dash attacks.** Every dash also fires a special move from your starting weapon:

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
- **First version [decide]:** 2 players, friends only (link or room code), a normal campaign stage, shared XP but each picks their own cards, stand by a fallen friend to revive them. No random matchmaking: an empty queue looks dead. No chat, so nothing to moderate.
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

## Decisions wanted
1. Daily match: same fixed strength for everyone? (default yes)
2. Consumables: used with a button or automatically? (default button)
3. Dash attacks: try them? (default: a 3-weapon test after submitting)
4. Submit on Jan 10 without multiplayer? (default yes: it can't be done well by then, and the enemies and the daily already make this a clearly different build)
