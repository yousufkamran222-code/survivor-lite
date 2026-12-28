# One Cell Army (formerly Petri Panic): one-page game spec (v1)

**Pitch:** You are a lone white blood cell in a petri dish. Germs pour in from every side. Survive 5 minutes, evolve a build, kill the Mother Cell.
**Platform:** Android (portrait, one thumb). **Session:** 3-5 min runs. **Audience:** global, Tier 1 first.
**Working theme only.** See `DECISIONS.md` D-006. Every name and colour below lives in `data/`.

## Core loop
1. **Drag anywhere** to move (a floating joystick appears under the thumb). WASD or arrows on desktop. **Dash** (button bottom-right, a second-finger tap, or Space): a 0.16 s burst with brief invulnerability on a 2.0 s cooldown. Dash cards: Double Flagella (+1 charge), Lunge (dash damages what it passes through), Afterimage (a decoy on its own 6 s cooldown lures nearby non-elite germs for 1.5 s, then bursts), Adrenaline (faster recharge; elite kills refill dashes).
2. Weapons **fire automatically** at nearby germs.
3. Killed germs drop **XP gems**, which fly to you inside the pickup radius.
4. A full XP bar means **level up** (the bar flashes and a **shockwave** shoves nearby germs back a little, no damage: `xp.levelup_wave`), which is **banked**: the game doesn't pause. A small "LEVEL n +1 upgrade" note appears above the **UPGRADE** button (bottom-left, with a badge counting banked level-ups). Tap it (or E/Tab) whenever it suits you to **pick 1 of 3** per banked level, or tap **Later** to keep the rest banked.
5. **Elites** (big, gold-ringed, tougher versions of current enemies) arrive at 0:35 and then every 40 s, with an off-screen arrow pointing to them. Weapons focus elites and the boss when in range. Each drops a **chest**: a slot-machine reveal of 1 item (3 from the boss). It's an **evolution** if one is ready, otherwise a level of something you own.
6. **Rare pickups** drop from normal kills: **Vacuum** (pulls every gem on the map), **Heal** (+30% HP), **Bomb** (kills normal enemies on screen and damages elites and the boss).
7. Survive to **5:00** for a win. The **Mother Cell** boss arrives at 3:50.
8. **Kill streak:** kills within 1.0 s of each other chain into a streak (`balance.streak`). The counter on the right punches on every kill, grows and changes colour through tiers (x10 COMBO, x25 CONTAGIOUS, x50 EPIDEMIC, x100 PANDEMIC, x250 PLAGUE, x500 EXTINCTION), shows a bar draining until it breaks, and bursts at milestones with a climbing chime, buzz and shake. Beating your lifetime best calls out NEW BEST STREAK. The best streak is saved (lifetime and per mode), shown on the results and Profile screens, and has 3 achievements (100 / 250 / 500). No gameplay effect yet: `balance.streak.rewards` is the hook for future streak upgrades or abilities.
9. **BUILD** (top-left HUD button, or B): pauses and lists every weapon and upgrade you own with its level, what it does and how it evolves.
10. **Boss Rift (shelved 2026-11-04, `balance.rift.enabled` false; code and tests kept):** 5-10 s after you use Outbreak a rift opens nearby (15 s). Step in to fight the **Phage Carrier** for 25 s in a private arena while the run freezes. Lure its Seeker Phage (it chases you, locks, then fires straight) into the Carrier for huge damage. Win: a **Rift Power** for the rest of the run from your strongest weapon (Lightning Lance, Barrage, Phalanx, Heatwave: a button left of DASH that recharges with kills). Time out: back as you were. "Die": thrown out at 1 HP with 2.5 s of everything else frozen. Details in ROADMAP Prototype 4.
11. **Swarm mode only: orders.** A button left of Outbreak shows the swarm's order; tap it to fan out three orders (**the run pauses** while the fan is open; tap anywhere else, Esc or Back to resume) and tap one to switch (1 s cooldown; keys 1-3): **Guard** (hold the bodyguard ring, allies take 40% less damage and knock germs back), **Hunt** (spread out and attack germs within 350 px of you, +50% ally damage), **Harvest** (fetch stray XP gems up to 1100 px away; a touched gem flies to you at full value; allies fight at 60%). Ally damage grows with enemy HP and your Enzymes/Potency, and Outbreak's frenzy boosts allies too (x1.5 damage and speed).
12. Death or win leads to results: **gold** earned, then spent in the menu on permanent upgrades. Then play again.

## Virulence (difficulty ladder, `data/difficulty.json`)
Each mode has its own 10-level ladder. Winning a level unlocks the next for that mode; the mode card's "< VIRULENCE n >" selector picks any unlocked level (older ones stay playable; it moves up to a newly unlocked level automatically). Level N stacks the modifiers of levels 2..N plus a compounding ramp (germ HP x1.5 and damage x1.22 per level; x0.55 strength in Nucleus, x0.85 in Infection, which already scale harder). Rewards: +15% gold and +10% score per level; achievements for winning Virulence 5 (Virulent) and 10 (Patient Zero).
| Lv | Adds |
|---|---|
| 1 | Normal game |
| 2 | Quick germs: +10% speed |
| 3 | Heavy crowd: germs barely get pushed back (+0.3 knock resist) |
| 4 | Swarming: +25% spawn budget |
| 5 | Spitters: ranged germs x2 as common, shots +30% faster |
| 6 | Thin membrane: invulnerability after a hit x0.6 |
| 7 | Early climax: final minute from 3:30 (Nucleus: breathers x0.6) |
| 8 | Mother's wrath: Mother Cell at 3:00 with double bursts |
| 9 | Virulent: germs hit +25% harder |
| 10 | Pandemic: germs +25% tougher |
Tuned so that with **every current permanent upgrade bought**, Virulence 3-4 is beatable, 5 just barely, and 6+ is beyond today's upgrades (the planned Lab will push further). Elites were deliberately left out: crowd density is the real danger.

## Run structure and difficulty curve (`data/waves.json`)
- A spawn **budget** (points/s) ramps 2.4 → 3.8 → 5.5 → 8.5 → 13.5 → 16.9 → 24 → 30 at 0/45/90/150/180/210/240/300 s (bigger crowds from 2:30, a surge in the final minute). Each enemy costs points (Spore 0.4, Germ 1, Lump 6, ...).
- Enemy HP grows +120% per minute (not the boss), and enemy damage +40% per minute.
- **Final minute** (timed modes, from 4:00): a FINAL MINUTE warning, the timer turns red, germs move 15% faster, elites come every 20 s instead of 40 s, and the spawn budget surges. Nucleus keeps its own finale (the boss wave). The on-screen cap is 170, plus short overshoot from rings and splits.
- New enemy types unlock over time (table below). Scripted beats: Spore ring at 1:00, Zipper ring at 2:15, Lump ring at 3:20, **boss at 3:50**, final Spore flood at 4:40.
- **Targets** (checked with `tools/sim/balance_sim.gd`, then real playtests): **a good player's first win after about 3-5 runs** with no permanent upgrades (Yousuf, 2026-11-03; he won Swarm and Infection on his first try, with one revive, before the final-minute change), median first-time death 3:00-4:30, bot win rate under ~30% without meta upgrades (a sanity check, ±10-15 points is fine) and over 60% with most meta bought, a level-up roughly every 15-25 s (all XP x0.7 via `xp.gain_mult`, 2026-11-04), and the boss killed in about half of the runs that reach it.

## Enemies (`data/enemies.json`), 8 types
| id | Name | Unlock | Behaviour | Role |
|---|---|---|---|---|
| grunt | Germ | 0:00 | chase | Baseline fodder |
| swarm | Spore | 0:30 | chase, groups of 6 | Fast and fragile. Tests area damage |
| runner | Zipper | 0:50 | chase, faster than you | Punishes standing still |
| spitter | Spitter | 1:15 | keeps range, shoots | Forces movement |
| brute | Lump | 1:35 | slow tank, resists knockback | Tests single-target damage |
| charger | Lancer | 2:00 | flashes, then dashes | Readable burst threat |
| splitter | Mitosis | 2:30 | splits into 2 Germs | Crowd growth |
| boss | Mother Cell | 3:50 | hunts you (×2.4 speed beyond 520 px), drags you in (pull 40/60/85 by phase), radial bursts + aimed 3-shot spreads; phase 2 (≤66% HP): telegraphed slam onto your spot (ring of 20 shots + 4 Germs); phase 3 (≤33%): spiral stream, ×1.3 speed | Climax, a real threat, gold bonus |

**Elites** (`waves.elites`, 2026-11-05): ×8 HP, bigger, and they **hunt** (×1.6 speed beyond 420 px, so you can't just outrun them). Each gets one telegraphed **affix**: **Rammer** (0.7 s red lane, then a fast charge), **Brood** (spits 2 Spores every 4.5 s), **Spiker** (0.45 s windup ring, then a 5-shot fan), **Magnet** (pulls you in within 380 px; purple ring). The spawn toast names it ("ELITE RAMMER!").
**HP floors:** elites have at least 6 s and the Mother Cell at least 30 s of your estimated damage as HP (base HP if that's higher), so an evolved build can't delete them; elites show a gold health bar.
**Lulls and surges** (`waves.lulls`, timed modes): at 1:28 and 2:58, 8 s of thin spawns ("The dish goes quiet..."), then 6 s of ×1.5 spawns ("SURGE!").
**Danger feedback:** a "hit by" label under the cell (e.g. "ELITE LUMP"), and a pulsing LOW HP label on top of the red edge vignette and heartbeat.

## Upgrades (`data/upgrades.json`), 4 weapons + 7 passives, max 4 weapons
| Upgrade | Type | Lv1 | Levels 2-5 |
|---|---|---|---|
| Pulse Bolt (start) | weapon | Shoots the nearest germ | +dmg, +1 bolt, faster, pierce |
| Antibodies | weapon | 2 orbiting blobs that also destroy enemy shots | +1 orb, +dmg, wider, faster |
| Fever Pulse | weapon | Damage + knockback ring every 3 s | +radius, +dmg, faster |
| Nerve Spark | weapon | Chain lightning, 2 jumps | +jumps, +dmg, faster |
| Enzymes | passive | +12% damage | x5 |
| Metabolism | passive | -7% cooldowns | x5 |
| Flagella | passive | +8% move speed | x5 |
| Thick Wall | passive | +20 max HP (and heal) | x5 |
| Receptors | passive | +35% pickup range | x5 |
| Replication | passive | +1 bolt, orb and jump | x2 |
| Repair | passive | +0.4 HP/s regen | x3 |
Offers are weighted, and owned items are 1.6x more likely so builds come together. If everything is maxed, you heal 20% instead.

## Evolutions (`data/evolutions.json`), one per weapon
Max the weapon (Lv 5) and own its paired passive, then open a chest. Level-up cards show the pairing.
| Weapon + passive | Evolution | What changes |
|---|---|---|
| Pulse Bolt + Replication | Cytotoxic Storm | Fan of big piercing bolts |
| Antibodies + Thick Wall | Immune Wall | Huge antibodies that heal 0.6 HP per hit |
| Fever Pulse + Repair | Fever Spike | Much wider pulse that strikes twice |
| Nerve Spark + Metabolism | Neural Storm | 3 sparks at once, longer jumps |

## Meta-progression (`data/meta.json`)
15 permanent upgrades with 96 tiers in total (about 17,000 gold to max everything), bought in a drag-scrolling grid shop; tapping an upgrade opens a popup with "now → next" in words and a big UPGRADE button:
- Survival: Thick Membrane (+10 HP ×10), Cell Wall (−2% damage ×8), Repair Enzymes (+0.1 HP/s ×6).
- Offence: Potency (+4% damage ×10), Metabolism (−3% cooldowns ×8), Replication (+1 projectile ×2, expensive).
- Utility: Mobility, Absorption, Growth, Greed.
- Dash: Flagella Training (−5% dash cooldown ×6), Extra Flagellum (+1 charge), Spiked Membrane (dash damage ×5), Ghost Trail (dash decoy ×3).
- Swarm: Viral Memory (+1% convert ×5).
Early tiers cost 25-60 gold, so the first purchase comes after the first run. Costs grow ~35% per tier. At ~100-280 gold per run, maxing takes about 100-170 runs, which is the long-tail retention goal.

**Evolution strength upgrades** (2026-11-06): Storm Surge, Wall Reinforcement, Fever Pitch, Synapse Boost: 12 tiers of +8% each for one evolution (damage; Immune Wall also healing). Without them evolutions are weaker than before (Cytotoxic Storm ×0.44, the others ×0.6); Storm matches its old strength at 7/12 tiers, the others at 5/12; maxed ×1.40 / ×1.56. 2,560 gold each.

## Monetisation and ad placements (all through `Ads`)
| Placement | Type | When | Rule |
|---|---|---|---|
| `revive` | rewarded | Death screen, big button | Once per run. 50% HP, clears nearby enemies, 2.5 s invulnerability |
| `double_gold` | rewarded | Results screen | Once per run |
| `reroll` | rewarded | Level-up screen, small button | Re-rolls the 3 offers |
| `between_runs` | interstitial | Leaving results | Every 3rd death, never in the first 2 runs, never right after a rewarded ad |
No banners. IAP (later): remove-ads (interstitials only, rewarded stays opt-in), starter pack.

## Game feel ("juice") knobs (`balance.json` → `juice`)
Camera look-ahead in the direction you move, a slow zoom-out as the crowd grows, zoom punches on level-ups/streak milestones/elite, boss and evolution moments; gems that hop out of kills; a pickup chime that climbs while gems stream in; an XP bar that glows near full and flashes on fill; a red edge vignette and heartbeat at low HP, a faint bloom on the side a hit came from, a small animation on the cell per owned weapon (stacking), visibly bigger evolved weapons and an evolution moment (freeze, flash, burst, banner) after the chest; hit flash, knockback and its decay, damage numbers that arc out and fall (colour by hit size, hot-pink killing blow), kill flash + burst, multi-kill shake, dash afterimages, elite auras, chest reveal spin, damage numbers (capped), kill bursts, screen shake (hurt, nova, boss kill), hit-stop (hurt, boss kill), haptics on hurt and death, pitch-jittered SFX with rate limits, and joystick radius and dead zone. Tune these from playtest notes and schedule a dedicated juice pass per milestone.

## Analytics events (via `Analytics.event`)
`session_start`, `run_start`, `upgrade_pick`, `chest_open`, `evolution`, `pickup` (kind), `boss_spawn`, `boss_killed`, `death` (time, level, cause), `run_end` (won, time, level, kills, gold, elites, chests, evolutions, dashes), `meta_buy`, `ad_rewarded_start/end` (placement, rewarded), `ad_interstitial`. These are enough for D1/D7 retention, session length, ads per user and the quit point.

## New-player start (`data/onboarding.json`)
- **Patient Zero** (first launch, no menu): a scripted ~2.5-3 min run. Beats: move (ghost finger) → auto-fire → collect gems → the first level-up: UPGRADE (the run pauses until you tap) → a Lancer winds up: DASH NOW (timed to its lunge; pauses with a pointer only if you miss it) → "dashing makes you briefly untouchable" → pick cards that work together → surrounded: dash out → an elite with an affix → its chest evolves your weapon → a horde for a big streak → OUTBREAK (pauses until you tap) → the Mother Cell → INFECTION COMPLETE. You can't die (hidden HP floor). Results: score (kills + streak + boss speed), medal, gold. Replayable from the menu: the showcased evolution and elite affix rotate; Gold medal unlocks the Prototype skin.
- **Staged menu:** Classic and Upgrades after the prologue; Style after 2 runs (one free item ≤ 2,500 gold); Infection after 3 runs or a win; Swarm after 5; Nucleus after 7; Virulence after the first win; the Lab once you've earned Genes. Locked modes and tiles stay visible with what opens them; each unlock gets a popup once and a NEW badge until opened.
- **Coaches:** the first real run of Infection, Swarm and Nucleus has short prompts (loop to claim; give orders; stand on a pad and build). No ad prompts in the first 3 runs.

## Skill moves (`balance.skill`)
- **Perfect Dodge:** dash at the last moment before a hit (shot, germ, elite charge, boss slam) → slow-motion flash, the dash comes back, a shockwave, and 3 s of ×1.6 damage and ×1.35 fire rate.
- **Overdrive:** 4 dashes back to back (each within 0.5 s of being ready) → 2.5 s of ×2 speed (still aimable) and invulnerability. With the Lab's Slipstream you ram germs the whole time.
- **Streak power:** kill streaks give growing in-run buffs (x25: +15% damage … x500: +120% damage, +25% speed, +60% fire rate), lost when the streak breaks; getting hit starts the power over (the streak keeps counting).
- **Perfect Loop (Infection):** close a loop without taking damage → ×2 claim XP.
- **Clutch Claim (Infection):** close a loop while its trail is flashing red (last 2.5 s) → every germ inside is stunned for 2 s.

## Cosmetics (`data/cosmetics.json`), visual only
- 4 categories: **Cell** (body, nucleus, cilia, pattern, glow), **Weapons** (per weapon since WD D3: a tab for each of the 8 weapons, each style sets that weapon's colour, shot shape (bolt, orbs, T-cell and mine cores) and evolved colour; the old all-weapon sets were split into pieces; one **Mastery** style per weapon for a win with only that weapon in the deck), **Pops** (kill particles, splat, ring and kill sound; Melody turns a kill streak into a tune), **Trails** (what the cell leaves behind while dashing). One equipped per category; the menu hero wears your skin.
- Unlocks: free defaults; **gold** (1,200-4,000, a sink once the shop is full); **challenges** (lifetime/best stats, e.g. 5,000 kills, a x250 streak, win every mode); **prestige** (Virulence 5 / 8 / 10 cleared in any mode). Past play counts. Paid packs later (Play Billing, M3).
- STYLE screen (menu): live preview of the selected item (even locked ones), BUY / EQUIP / challenge progress. Results show newly unlocked styles. No cosmetic changes a stat.

## Retention and run variety (built 2026-11-15, D-045/D-046)
- **Daily missions** (`data/missions.json`): **overhaul builds (WD, 2026-12-04): 10 a day** in 5 groups (General 3, Weapons 2, Small deck 2, Modes 2, Skill 1; `missions.daily`), the same for everyone that day; goals can name one of your weapons or open modes, or ask for a 1-2 weapon deck or a Virulence level; sized so a day takes several runs; rewards gold, Genes on the hard ones, and one random gold-priced style rolled in advance onto the hardest daily; **claimed by hand** on the Dailies page (CLAIM / CLAIM ALL / CLAIM BONUS; +200 gold +2 Genes for all ten; the menu DAILY pill shows "n TO CLAIM"). Other builds: three a day (60 / 100 / 160 gold, +100 for all three) from a 17-mission pool, paid at once. Results chips.
- **NEXT card** on results: up to two goals (next unlock, cheapest shop upgrade, nearest mission, time to beat).
- **Side Effects:** from level 6, a level-up may also offer a red trade-off card (25%, max 2 per run, never twice): Glass Membrane (+30% damage / -30% max HP), Fever Metabolism (+30% weapon speed / germs 15% faster), Gold Rush (+50% gold / germs +30% HP), Hunger (+40% XP / -50% pickup range), Rapid Division (+1 shot / take 25% more damage), Hyperflagella (+25% move, dash 30% faster / -20% max HP). Listed in the BUILD screen.
- **Pandemic Strain** (shop): 5 tiers (600-3,500 gold) that make Outbreak stronger (longer, more damage, faster weapons, less damage taken, then a Plague Trail). Plus 4 more tiers on max HP, damage resist, weapon speed and move speed.
- **Symptoms** (Virulence 5+ only, every mode): a dish event 45 s in and then every 40-60 s, announced 4 s ahead with a big banner: Fever (everything faster, orange germs), Antibiotics (a beam sweeps across: dodge it; it hurts germs badly), Swarm Burst (rings of fast germs, red ring warning), Nutrient Bloom (free XP, hungrier germs, green ring).

## Later (not v1)
- **The Army (prototype built 2026-12-28, left out, D-056):** finished runs fight beside you. Code kept, off (`balance.army`). Revisit only with "save your past self" (`docs/EXPERIMENTAL_OVERHAUL.md` Part 11).
- **Co-op multiplayer (post-launch):** 2-4 players, V1 Classic/Infection, down/revive, abilities as roles, a Tethered mode. Design and feasibility: `docs/COOP_DESIGN.md`.
More characters and maps, endless mode, daily challenge (Daily Outbreak, after launch: D-043), more evolutions, leaderboards (Play Games, M3 step 4), iOS.
- **Streak upgrades/abilities (hook built 2026-11-04):** e.g. a card "at x100: a free Fever Pulse" or "every x50: heal 10%". Add a reward kind in `World._streak_rewards()` and an entry in `balance.streak.rewards` (or have an upgrade add entries).
- **The Lab + Abilities: built 2026-11-05** (see "The Lab" / "Abilities" above). Still later: a Lab node to switch abilities mid-run; more abilities (Fever Aura, Antigen Mark, Repulse, Hijack); a Nucleus "Specialisations" row.
- **Kill-feel ideas not picked yet (2026-11-06):** per-type germ pop deaths; carnage stains that build up over a run; chain-reaction kills as a base rule; gem vacuum stream with a "cha-ching". (He rejected per-type deaths and goo build-up in an earlier feel round; ask again before building.)
- **Watch an ad for gold on the main menu (Yousuf, 2026-11-06):** rewarded, through `Ads`, likely with a daily cap; eases the early game.
- **Difficulty levels: built 2026-11-04 as Virulence (see "Virulence" above).** Original note: beating a mode unlocks Lv 2, 3, ... for that mode (like heat/danger levels). Each level adds one modifier from data (faster germs, extra elites, a tougher boss, ...) and +20% gold, so the first win stays a celebration, good players get a ladder, and a maxed account has something to beat (it wins 100% today). Needs: per-mode unlocked/selected level in `Profile` (bump `Profile.VERSION`), a level selector on the mode card, a `difficulty_levels` table merged like mode overrides, per-level records/leaderboards.
- **Sacrifice order (Swarm, 2026-11-03, revisit later):** a 4th swarm order: every ally bursts at once for damage based on its remaining HP, spending the swarm for a panic clear. Held back because it overlaps with Outbreak as a panic button; it would need a cost (e.g. no conversions for a while) or a different trigger so it doesn't become the obvious answer.
- **Boss Rift (Yousuf's idea, 2026-11-03): Phase 1 built 2026-11-04, then shelved the same day** ("decent, figured it out after several failed attempts", but not in the existing modes). Revisit bosses/rifts later, e.g. as their own mode. Everything is still in code and tests behind `balance.rift.enabled`; ROADMAP Prototype 4 has the design and tuning. Original note: every few minutes a glowing rift opens; step in (your choice) and the run freezes while you fight a unique mini-boss with special attack patterns for ~20 s in a cleared arena. Win: pick a rare reward (1 of 3 upgrades, or a guaranteed evolution step). Lose or run out of time: back to the run as it was (damage taken in the arena carries over, so it's a real risk). Open points: a new boss vs the 8-enemy-type cap (or a Mother Cell variant with new patterns); implement as a separate arena World that the run's World waits behind.
