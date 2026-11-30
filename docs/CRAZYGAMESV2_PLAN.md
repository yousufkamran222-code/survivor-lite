# The crazygamesv2 overhaul (plan, 2026-11-29)

Branch **`crazygamesv2`** (from `crazygames1` at `8216ef9`, so it has every Phase Q/R/S change). The Play launch still waits for CrazyGames approval. The aim is the "overall quality" bar CrazyGames rejected us on. `docs/CRAZYGAMES_PLAN.md` (Phases Q, R and S) is history for this branch.

**Rules (same as Phase R/S unless Yousuf changes them):** gameplay and look changes are gated on `Main.overhaul` with their numbers in `data/` (no new `crazygames` checks except for portal-only things). Any balance change needs the sim before and after (CLAUDE.md rule 2). Perf: nothing in this plan may cost measurable frame time vs the S1 numbers (`tools/sim/bench_cost.gd`, `bench_render.gd`). It is built one step at a time, when he says "next".

## Yousuf's decisions (2026-11-29)
- **Multiple evolutions stay** (no cap).
- **8 weapons**, only today's 4 owned at the start; which 4 new ones is decided later (the table below is a proposal, not final). CLAUDE.md rule 8 changes when the first new weapon lands.
- **Infection is shown as "Disinfection"** (same id). Built in V0.
- **Weapon unlocks:** gold, or a new currency the Mother Cell drops, Claude's call at V3. Claude's lean: no third wallet (gold + Genes already exist and the plan's goal is less clutter); instead the deck uses gold **plus a challenge gate** (e.g. "defeat the Mother Cell 3 times"), the same pattern cosmetics already use (a `Profile.flat()` stat, nothing new saved). It gives the boss kill the meaning a boss currency would, without a new number to explain.
- **Order approved**; build one step per "next".

## The five pillars (Yousuf, 2026-11-29)
1. **Weapons: depth.** More weapons, a **weapon deck** in the menu (buy or unlock weapons, equip up to 4), and a decision on multiple evolutions.
2. **One clear fantasy: the white cell fighting bacteria.** Drop "you are the infection" everywhere. This is text and data only.
3. **Infection mode becomes the main mode** and must feel like the flagship: polished, satisfying, obviously the core game.
4. **A new-player start built on satisfaction:** a few very easy opening levels where everything feels great, instead of a lesson.
5. **More satisfying kills at no performance cost**, plus **better free music** (CC0).

## 1. Weapons

### Facts today
- 4 weapons (Pulse Bolt, Antibodies, Fever Pulse, Nerve Spark), each with 1 evolution (`data/evolutions.json`) that needs the weapon maxed + one partner passive + an elite chest. `upgrades.max_weapons` = 4, so a run can already hold all four.
- Multiple evolutions per run are allowed. Sim (Classic, V1, 24 runs, seed 600): **fresh account 0.25 evolutions per run, 4% wins; maxed shop 3.67 evolutions per run, 100% wins.** So stacking evolutions is a maxed-account thing. A new player almost never sees one.

### Multiple evolutions: recommendation = keep them
- In this genre, stacking evolutions is the late-run power fantasy. Taking it away makes the end of a run feel flat.
- Restricting to 1 means rebalancing the HP floors, Virulence ramp, shop evolution tiers and the bot's numbers (Classic, Infection, Swarm, Nucleus × V1-10). That is a lot of work for a less exciting run.
- The real problem is that a maxed account wins every time, which is a meta and Virulence tuning question, not an evolution rule. The deck also limits it on its own: fewer equipped weapons means fewer possible evolutions.
- A cheap safety valve: a data knob `upgrades.max_evolutions` (default 4 = no change) so a cap can be tried in the sim without code changes.

### The weapon deck (menu)
- A new **ARSENAL** screen: every weapon as a card (locked, buyable, owned), with equip slots 1-4. You need at least 1 equipped. The run's level-up offers only draw weapons from the deck. The start weapon is deck slot 1.
- Fewer equipped weapons = a smaller pool = faster to max and evolve (his meta-farming idea). This is deliberate, and the offer odds already handle it (`Upgrades.roll_offers`).
- Unlocks: the 4 current weapons are free. New ones cost gold, and maybe 1-2 come from challenges (`Profile.flat()` goals, as cosmetics do). Save: `Profile.VERSION` bump with `deck` and `weapons_owned`; old saves get the 4 current weapons equipped (no change to their runs).
- Sims: the bot uses the default deck, so existing sims stay comparable. Add `--deck a,b,c`.

### New weapons (proposal: +4, to 8 total, each with an evolution)
CLAUDE.md rule 8 (4 weapons, 4 evolutions) changes to 8 + 8. All use existing draw paths (SpriteBatch / a few lines), with no new per-enemy nodes.

| Weapon | Plays like | Evolution (partner passive) | Draw cost |
|---|---|---|---|
| **Phago Lash** | a short sweeping arc in front of you, big knockback; rewards moving into germs | **Engulfing Maw**: a full-circle bite that pulls germs in (Thick Wall) | 1 arc sprite |
| **Interferon Mines** | drops sticky mines on your trail; pairs with territory (Infection) | **Cytokine Field**: mines chain-detonate (Receptors) | ≤12 sprites |
| **Killer T-Cells** | 2-3 small homing helpers that dart at the strongest germ | **T-Cell Squadron**: more, faster, and they mark targets for crits (Replication) | 3-6 sprites |
| **Complement Ray** | a slow-charging piercing beam along your facing | **Membrane Attack**: a sweeping beam that melts lines of germs (Enzymes) | 1 stretched sprite |

Partner passives reuse the existing ones, so the passive count doesn't grow (about 16 shared upgrades stays). Some partners would be shared, which is fine because evolution still needs the weapon maxed.

## 2. One fantasy: the white cell
- Text sweep: the tagline (`main.gd` fallback "You are the infection."), `balance.overhaul.tagline`, onboarding, hints, missions, achievements (`online.json`), store and CrazyGames text, and `docs/DECISIONS.md` (new D-entry).
- **Infection mode needs a new name and story**, because the white cell isn't infecting anything. Proposal: you are **reclaiming the dish**. Claimed ground is sterile tissue and the bacteria re-infect it (that is today's erosion). Name ideas: **Sterilize**, **Reclaim**, **Purge**. Mode id `infection` stays (saves, records, sims); only the display text changes.

## 3. The flagship mode (today's Infection)
Why it reads as "not the main mode" (to verify by playing it): claim feedback is small next to kills, the trail/fill look is plain, there is no claim sound ladder, its upgrades are generic, and the HUD shows % without a goal.
Candidate fixes (to pick from after a recorded playthrough):
- **Claim feel:** a fill sweep animation across the claimed area, a rising pitch per claim in a combo, a screen pop scaled to the area, germs inside the claim popping in a wave (Clutch Claim already stuns them).
- **Goals in the run:** % milestones (25/50/75) with rewards, and a "cleanse the dish" win banner.
- **Its own cards:** 2-3 territory upgrades (some exist via the Lab; check), plus Interferon Mines as a natural fit.
- **Look:** a clean-tissue texture for claimed ground vs the infected floor (one extra tile, no shader), and a glowing trail.
- Make it the default mode card on CrazyGames, and the mode the hot start leads into.

### V1 audit (done 2026-11-29)
How: `tools/footage/showcase.gd --shot audit_infection --crazygames --every 60` (a fresh V1 run from 0:00, the bot playing, 1 frame/s, 1280x720), plus the sim (Infection, 24 runs, seed 600: time p10/p50/p90 47/139/241 s, win 4%, level_p50 16, **mean land 12.8%**).
Why it reads as "not the main mode", worst first:
1. **The land isn't the goal.** You win by surviving 5:00, exactly like Classic; cleaning is an optional buff (the bot ends at ~13%). Nothing in the run says "clean the dish".
2. **The land looks unfinished:** blurry 64-unit squares with soft halos and no edge line. It reads as a rendering glitch, not as clean tissue.
3. **No sense of the dish:** the rim is off screen, and progress is small "CLEAN 13%" text in a corner with no milestones.
4. **Small claim payoff:** one sound, a fill wave, a toast only for big claims; germs inside lose 40% HP, so most survive (no mass pop).
5. **Thin trail:** a hairline, so "you are exposed while looping" doesn't read. Land being eaten back is silent.

### V2 proposal
- **A. Objective (gameplay, needs the sim; Yousuf's pick):**
  - A1 (recommended): **milestones** at 25 / 50 / 75% clean, each with a reward (heal + chest / Surge refill / gold bag) and a big banner; the Mother Cell surfaces at 5:00 **or as soon as you reach 60% clean**, so cleaning fast ends the run sooner (a reason to loop big). The 5:00 clock stays as the fallback.
  - A2: a pure "clean 60% to win" race, no clock (bigger change, more tuning).
  - A3: keep survival as the goal, milestones only.
- **B. Look (presentation):** smooth land edges (a marching-squares outline computed only when land changes, drawn as one glowing polyline), a clean-tissue tint inside, land being re-infected flickers red at the edge; a thicker glowing trail that pulses faster as its timer runs out.
- **C. Claim payoff:** a "+7%" number at the claimed area's centre for every claim; a rising sound ladder for claims in quick succession; germs inside pop in a wave from the edge (presentation on the existing burst); claim_burst_frac 0.4 → enough to kill basic germs outright (gameplay: in the A sim).
- **D. HUD:** a dish progress ring (with milestone ticks) instead of the corner text; the dish rim drawn on the minimap edge of the screen when it is off screen.
Perf: B's outline is rebuilt only on claim/erosion (cached), C reuses existing fx, D is in the baked HUD panel. Bench before/after.

### V2 built (2026-11-29)
- **Objective (gameplay, overhaul only):** `balance.overhaul.mode_overrides.infection` is merged into the Infection mode's overrides by `GameData.apply_overhaul` (sims: `--overhaul`). `territory.objective.milestones`: **10%** clean = heal 50% + Immune Surge ready; **25%** = heal 25% + a 2-item chest; **40%** = full heal + **the Mother Cell surfaces now** (its 3:50 event is skipped: `SpawnDirector.skip_event`). `boss_kill_wins`: the Mother Cell's death wins the run after `cure_delay_s` 1.5 (`World.cured`, results "DISH CURED!"); surviving to 5:00 still wins. Claims pop basic germs inside (`claim_burst_frac` 0.4 → 1.0; elites lose `claim_burst_elite_frac` 0.3). World: `clean_goal`, `boss_called`, `_check_objective()` after each claim; event `clean_milestone`.
- **Sim** (Infection, 48 runs, seed 600, V1, no meta; before = every other build, after = `--overhaul`): time p10/p50/p90 47/155/248 → 81/143/244 s, win 10% → 15%, level_p50 17 → 15, boss kills 13% → 15%, land p50/p90 12.8/23% → 11.7/18%, milestones per run 0.79, median win time 5:00 → 4:09. The bot doesn't chase land, so it never reaches 40%; people who loop will.
- **Look (`balance.overhaul.land`):** a crisp glowing outline around the land (marching squares over the tile grid, rebuilt only when land changes, at most ~8×/s: 0.77 ms per rebuild at a ragged 35% on desktop), a red flash where germs eat land back, a thick glowing trail that flashes red faster in its last 3 s.
- **Payoff:** a "+N%" tag over each claim (WorldView fx `tag`), claims within 4 s climb in pitch (6 steps × 0.08), milestone banners (name + reward) with rings, shake and a sting, the Mother Cell call in red.
- **HUD:** a progress bar under "CLEAN n%" filling to the last milestone with a tick per milestone (in the baked panel).
- Tests: `test_territory.gd` (objective only with the overhaul, milestones in order and once, the Mother Cell called once and not again at 3:50, killing it cures the dish, plain Infection unchanged).

### V3 deck sim (Classic, V1, no meta, 24 runs, seed 600)
| deck | time p10/p50/p90 | win | level_p50 | evolutions/run |
|---|---|---|---|---|
| all four (default) | 126 / 203 / 250 s | 0% | 11 | 0.08 |
| bolt only | 139 / 236 / 282 s | 4% | 10 | 0.08 |
| bolt + nova | 139 / 230 / 300 s | 17% | 12 | 0.29 |
**Finding:** a focused 2-weapon deck beats the full deck for the bot (levels go deeper instead of wider). Open question for Yousuf: fine as a strategy, or should a full deck get something back (e.g. Lab Arsenal-style damage per equipped weapon, or more weapon offers)? Revisit when the new weapons land (V4-V7).

### Weapon report (2026-11-30, before the next balance pass)
Classic, Virulence 1, no shop or Lab, 48 runs per row, seed 600, `balance_sim.gd --deck ... [--loadout id:lv --evolve id]`. The bot fights up close when it has no ranged weapon (`BalanceBot._has_ranged`). Evolution rows start solo with the weapon maxed + its partner at level 1, evolved or not.

### Solo (deck = only this weapon)
| Weapon | Survival p10 / p50 / p90 | Win | Level | Kills |
|---|---|---|---|---|
| Killer T-Cells | 2:43 / 4:04 / 5:00 | 21% | 13 | 724 |
| Pulse Bolt | 2:19 / 3:56 / 4:37 | 2% | 10 | 590 |
| Interferon Mines | 2:20 / 3:13 / 4:42 | 4% | 17 | 1139 |
| Complement Ray | 2:02 / 3:12 / 4:02 | 4% | 19 | 1163 |
| Phago Lash | 2:05 / 2:55 / 5:00 | 25% | 19 | 1409 |
| Nerve Spark | 1:58 / 2:44 / 3:58 | 0% | 9 | 392 |
| Antibodies | 1:24 / 2:11 / 3:57 | 2% | 14 | 572 |
| Fever Pulse | 1:09 / 1:47 / 2:39 | 0% | 12 | 490 |

### Starting weapon (+ 3 of the original four)
| Weapon | Survival p10 / p50 / p90 | Win | Level | Kills |
|---|---|---|---|---|
| Killer T-Cells | 2:38 / 4:05 / 5:00 | 15% | 16 | 1021 |
| Phago Lash | 2:47 / 4:02 / 4:42 | 10% | 12 | 675 |
| Interferon Mines | 2:20 / 3:45 / 5:00 | 21% | 19 | 1591 |
| Pulse Bolt | 2:06 / 3:11 / 4:25 | 4% | 9 | 537 |
| Antibodies | 1:57 / 2:57 / 4:12 | 2% | 9 | 396 |
| Fever Pulse | 1:43 / 2:53 / 4:06 | 0% | 10 | 377 |
| Complement Ray | 2:05 / 2:51 / 5:00 | 13% | 17 | 1252 |
| Nerve Spark | 1:37 / 2:51 / 4:19 | 2% | 9 | 392 |

### Evolutions (solo, starting maxed + partner; evolved vs not)
| Evolution | Maxed: p50 / win / kills | Evolved: p50 / win / kills | Change in kills |
|---|---|---|---|
| T-Cell Squadron (Killer T-Cells) | 5:00 / 58% / 2092 | 5:00 / 71% / 2135 | +2% |
| Engulfing Maw (Phago Lash) | 5:00 / 88% / 2700 | 5:00 / 88% / 2767 | +2% |
| Cytotoxic Storm (Pulse Bolt) | 4:11 / 17% / 2234 | 4:14 / 35% / 2334 | +4% |
| Cytokine Field (Interferon Mines) | 4:12 / 40% / 1636 | 4:11 / 31% / 1634 | +0% |
| Fever Spike (Fever Pulse) | 4:40 / 44% / 2107 | 4:09 / 40% / 2075 | -2% |
| Immune Wall (Antibodies) | 4:04 / 19% / 1662 | 4:06 / 23% / 1728 | +4% |
| Membrane Attack (Complement Ray) | 4:06 / 29% / 2022 | 4:02 / 33% / 2119 | +5% |
| Neural Storm (Nerve Spark) | 3:54 / 17% / 1830 | 4:02 / 23% / 1982 | +8% |

**Findings:** Fever Pulse and Antibodies are the weakest on their own; Nerve Spark is weak too. On a fresh account an evolution adds almost nothing over the maxed weapon (+0-8% kills, Fever Spike/Cytokine Field even slightly worse): evolution damage is scaled by `base_power` 0.44-0.6 until the shop's evolution tiers are bought (by design since 2026-11-06), which also undoes the evolution's own damage bonus. Rerun: `/tmp` script in the session; the commands are above.

## 4. New-player start: satisfying easy levels
What we saw on the portal: some new games open with a few very easy, very juicy levels, so the first minute is pure reward.
- Replace the hot start's lesson feel with **2-3 short "stages"** (about 30-45 s each): lots of weak germs that pop in big chains, generous XP (a level-up every few seconds), a guaranteed evolution in stage 2, then a mini Mother Cell that dies dramatically. Each stage ends with a quick "STAGE CLEAR" plus a star burst and gold counting up. Then straight into the first real run of the flagship mode.
- Teaching rides along silently (move = WASD keycaps, dash prompted once, upgrade cards with one-line hints). No pauses except the level-up picker.
- Built on the existing beat system (`balance.overhaul.hot_start.beats`), so it is mostly data.

## 5. Kill feedback (cheap) and music

### Kill feedback ideas, ranked by impact per cost
1. **Splat stains** that build up on the floor: draw them into one cached texture (like `BakedLayer`) so 500 stains cost 1 draw call. Fade or cap them. This was idea 4 in feedback item 32.
2. **Gem vacuum stream** with a rising cha-ching pitch while gems are collected in a burst (sound only plus existing gem sprites).
3. **Chain pops:** a big germ's death pops small nearby germs below X% HP (gameplay, so it needs the sim; it can be overhaul-only).
4. **Per-type death animation:** reuse the atlas squash (`hit_squash`) as a 3-frame death squash before the burst, so there are no new particles.
5. **Kill counter tick** in the HUD that bumps on multi-kills (inside the baked panel signature rules).
Every item gets a `bench_cost` before/after.

### Music (CC0 candidates, licence pages read 2026-11-29)
| Pack | Licence (quoted) | Notes |
|---|---|---|
| Tallbeard / Abstraction "Music Loop Bundle" (itch.io, tallbeard) | "LICENSE CC-0 (Public Domain)" | 200+ seamless loops, upbeat and chiptune to ambient; pay what you want; the artist doesn't endorse AI/NFT/resale use (fine for us). **Best candidate.** |
| Newc42 "Four Retro Synthwave Tracks" (itch.io, spacewave) | "Creative Commons Zero v1.0 Universal" | 4 tracks, calmer and spacey; possible menu music. |
| Swarajthegreat "Retro Synthwave Music Pack" | "CC0" | 20 tracks, but AI-generated per the author and a commenter says it is compressed. **Avoid.** |
| SubspaceAudio (Juhani Junkala) other OGA packs ("12 music loops", JRPG Pack 5 Action) | CC0 per search listings (pages blocked to our fetcher: verify by hand) | Same artist as today's tracks; consistent, but still chiptune. |
Not CC0 (don't use): Fatal Exit (CC-BY), ppeak action pack (CC-BY). Each chosen file gets a MANIFEST.md line (rule 6) and is re-encoded to OGG q3 like the current tracks. Yousuf picks by ear: Claude can shortlist 6-8 tracks (menu, run, final minute, boss) once the pack is downloaded.

## Proposed step order (one per "next")
| Step | What |
|---|---|
| V0 | **done 2026-11-29.** Theme text sweep + Infection shown as Disinfection: `balance.overhaul.text` (exact string → new string) applied to every data file by `GameData.apply_overhaul`, code labels via `GameData.text(bal, s)` (HUD "CLEAN n%", results tile, "CLEANED +n%" toast, "INFECTION CURED", damage source "Clean land"); tagline "You are the white cell. Pop every germ."; achievements Colonist/Takeover → Scrubber/Sanitiser. Off-overhaul builds unchanged; test `test_overhaul_text` (every key must match a real string). Then (his OK, same day) the germ words for your own powers: Outbreak → **Immune Surge** (toasts SURGE READY / IMMUNE SURGE!), Pandemic Strain → **Surge Strain**, Plague Trail → Purge Trail, streak tiers COMBO / **RAMPAGE / ONSLAUGHT / PURGE / ERADICATION** / EXTINCTION, achievements Pandemic → Eradicator, Plague Bearer → Purifier. `overhaul.text_in` = per-file replacements (Virulence 10 keeps "Pandemic": it is the germs' side). Wording used as a dict key (`crazygames.desktop_text`) is renamed too. Virulence keeps its name. |
| V1 | **done 2026-11-29** (see "V1 audit" in section 3): Disinfection audit → V2 proposal A-D |
| V2 | **done 2026-11-29** (A1, his pick of Claude's recommendation). See "V2 built" in section 3. |
| V3 | **done 2026-11-29.** Weapon deck: `Arsenal` (pure rules), `ArsenalScreen` (ARSENAL tile, overhaul only, unlocked after 1 run via `overhaul.unlocks`), Profile v9 `weapons` (bought), `settings.deck` (equipped, slot 1 = start weapon), `GameData.apply_deck` (Main, overhaul only; sims `--deck a,b`), World offers/chests/Head Start only use deck weapons. A weapon with an `arsenal` block {gold, stat, goal, text} is bought after its challenge (none yet: the new weapons arrive in V4-V7). Tests `test_arsenal.gd`. |
| V4 | **done 2026-11-30.** **Phago Lash** (`lash`): a melee sweep toward the nearest threat (16 dmg, 1.1 s, reach 120, 150° arc, big shove; levels: +dmg, wider, faster, +dmg/reach); evolution **Engulfing Maw** (with Receptors): a full-circle bite that snaps twice. Bought in ARSENAL for 1,500 gold after defeating the Mother Cell once. A weapon with an `arsenal` price is never offered without a deck (other builds byte-identical: Classic 8-run sim identical). View: a crescent blade that sweeps across (`fx lash`); icon; swish sound (Maw adds a thump). Bot: with melee-only weapons it lets germs within `melee_radius` 110 (bot only). Cheat menu: "All weapons". Sim (Classic, V1, no meta, 48 runs, seed 600, `--deck`): bolt,orbit,nova,chain 126/191/265 s, win 4%, level 9, evo 0.10; bolt,**lash**,nova,chain 126/195/262 s, win 2%, level 10, evo 0.08 (Lash ≈ Antibodies); **lash**,bolt,nova,chain (Lash starts) 121/212/254 s, win 0%, level 12. Tests in `test_arsenal.gd`. |
| V4b | **Lash buff (2026-11-30, Yousuf: Antibodies is the weakest weapon and he'll buff it later; a bought weapon should be stronger):** level 1 22 dmg / 0.9 s / reach 135 / 160° (was 16 / 1.1 / 120 / 150), bigger level steps, Maw +20 dmg. Sim (Classic, 48 runs, seed 600): Lash instead of Antibodies 126/195/262 s, win 2%, level 10 → 128/206/283 s, win 6%, level 11; Lash starts 121/212/254 s, win 0% → 167/242/282 s, win 10%, level 12. |
| V5 | **done 2026-11-30.** **Interferon Mines** (`mines`): drops a mine where you stand every 0.9 s (max `count` 5, so Replication adds more); armed after 0.4 s, a germ within 60 bursts it (36 dmg in 115, big shove, germs slowed 45% for 1.5 s: the existing `e_slow`, now also set outside Nucleus, but only by mines). Evolution **Cytokine Field** (with Flagella): bigger bursts that set off every mine they cover. 2,000 gold after killing 30 elites. `World.mine_pos/mine_t`, `_update_mines`, `_mine_burst`; view: mines on the floor + burst rings; icon; sound. Sim (Classic, 48 runs, seed 600; default deck 126/191/265 s, win 4%, level 9): first version (30 dmg/1.4 s, 4 mines) was weak (Mines instead of Antibodies 121/173/257 s; Mines start 79/137/219 s) → tuned to the numbers above: Mines instead of Antibodies 125/194/267 s, win 6%, level 13; Mines start 141/226/300 s, win 21%, level 19. No-deck Classic still identical. |
| V6 | **done 2026-11-30.** **Killer T-Cells** (`tcells`): `count` (2) lime helper cells hover around you and each darts at the strongest germ in range 420 (elites first) every 0.9 s, hitting it (22 dmg), then flies back; Replication adds helpers. Evolution **T-Cell Squadron** (with Replication): +2 helpers, faster, each dart pierces up to 3 germs. 2,500 gold after evolving 3 weapons. `World.tc_*`, `_update_tcells` (skipped on the Mitosis clone's pass: `_cloning`). Sim (Classic, 48 runs, seed 600; default deck 126/191/265 s, win 4%, level 9): T-Cells instead of Antibodies 127/207/283 s, win 10%, level 12; T-Cells start 158/245/300 s, win 15%, level 16. No-deck Classic identical. |
| V7 | **done 2026-11-30.** **Complement Ray** (`ray`): a 0.25 s visible charge toward the strongest germ, then a beam (620 long, 42 wide) that hits every germ on the line (40 dmg, 0.9 s); level 5 adds a second beam. Evolution **Membrane Attack** (with Enzymes): three beams in a fan, wider and harder. 3,000 gold after your first win. `World.ray_charge/ray_dir`, `_fire_ray`; the Mitosis clone skips it. Sim (Classic, 48 runs, seed 600; default deck 126/191/265 s, win 4%): first version (44 dmg / 1.5 s + 0.35 s charge) Ray instead of Antibodies 125/191/250 s, win 2%; Ray start 80/138/197 s, win 2% → tuned: 122/197/300 s, win 15%, level 13; Ray start 126/171/300 s, win 13%, level 17. No-deck Classic identical. **All four new weapons are in.** |
| V8 | **done 2026-11-30.** The hot start is now **three short stages** (`balance.overhaul.hot_start.beats`; Tutorial beat start keys `stage`/`stage_name` → event `stage_start`, `stage_clear` → `stage_clear`): **1 First Contact** (clouds of 1-hit swarmers, ×2.5 XP, the first card), **2 Grow Stronger** (Lancer + dash, combo cards, surrounded, elite chest = evolution), **3 The Purge** (streak horde, Immune Surge, a weak Mother Cell to pop), each opened by a 1.6 s banner beat with no coach text (STAGE n + name, 64 px toast) and closed by a clear that pops every germ (STAGE n CLEAR! + n / 3, rings, shake, slow motion; the MEGA KILL text is held back for 1.5 s so it doesn't stack), ending on INFECTION CURED. ~90 s for the test bot (Patient Zero ~115 s). `HudOverlay.toast(..., px)` for bigger toasts. Tests: `test_hot_start_stages`; showcase shot `hotstart`. |
| V9 | **done 2026-11-30 (cheap part).** Overhaul presentation juice: kill **stains build up** (`splat_max` 50 → 160, `splat_s` 3 → 14 s; new `splat_darken`/`splat_alpha` so goo shows on the dark floor: lighter, 0.32 alpha) and a steeper, longer **gem pickup pitch ladder** (step 0.03 → 0.05, max 0.6 → 0.9, chain 0.35 → 0.5 s). Web cap `balance.web.juice.splat_max` 40 → 120. Bench (`bench_cost.gd --crazygames`, 1200 frames): draw calls 81 → 81, splat view 0.03 → 0.05 ms, fill 1.47 → 1.53× screen. Not done (gameplay, for the balance pass): chain pops; the death squash was dropped (it needs germs to linger after death). |
| V10 | **Skipped 2026-11-30 (Yousuf): music stays as is** (he likes the gameplay and results tracks). Menu music candidates saved in `docs/LAUNCH_READINESS.md` (Minor) to revisit before launch. |
| V11 | Check (tests, sims, bench, key_walk, screenshots), cheat menu off, zip, covers/trailer, resubmit |

## Balance pass (Yousuf, 2026-11-30; overhaul only, one step per "next")
His calls: Cytotoxic Storm may stay the top evolution (the game is high damage both ways); buff Antibodies (the base weapon is very weak), probably Nerve Spark, and Fever Pulse's base weapon a little (Fever Spike is fine: it clears crowds, it isn't meant to be used solo); Lash may come down slightly to match the other bought weapons if needed; evolutions need only the maxed weapon (the partner passive goes: too complicated for new players).
| Step | What |
|---|---|
| B1 | **done 2026-11-30.** Evolution shop: every evolution upgrade has **10 tiers to buy**; the first tiers of the old 12 are free for everyone (2, Cytotoxic Storm 1), moved into `base_power` (Storm 0.44 → 0.52, maxed 1.40 → 1.32; others 0.6 → 0.76, maxed 1.56 as before); the 4 new weapons get theirs (Maw Hunger, Cytokine Surge, Squadron Drill, Lytic Focus; same costs), shown once the weapon is bought in ARSENAL. `balance.overhaul.evolution`, `GameData._overhaul_evolutions` / `shop_items`; saves keep their bought count (an old 12 counts as 10; no save change). Full overhaul shop +10,240 gold. Test `test_overhaul_evolution_shop`. Sim (`--overhaul`, 48 runs, seed 600; before → after): Classic 126/191/265 s, win 4%, level 9 → identical (0.1 evolutions per run); Infection 81/142/244 s, win 15%, level 15 → 81/142/238 s, win 6%, level 15 (seed 900: 2% → 0%, p50 126 both: noise from diverging RNG, evolutions are rare until B2). Evolved solo (deck = the weapon, maxed + partner, evolved from the start): Storm 254 s / 35% / 2333 kills → 256 s / 33% / 2444; Wall 246 / 23% / 1728 → 248 / 31% / 1861; Fever Spike 249 / 40% / 2074 → 300 / 58% / 2355; Neural Storm 242 / 23% / 1982 → 285 / 44% / 2373. |
| B2 | **done 2026-11-30.** A maxed weapon evolves on its own at the next elite chest (`balance.overhaul.evolution.needs_partner` false → every evolution's `requires` becomes "" in `GameData._overhaul_evolutions`; code treats "" as no partner: `World.ready_evolutions`, `offer_bias` (no partner bias), the Patient Zero chest + its offers (a spare card instead of the partner), card hints ("* MAX: evolves into X", EVOLUTION READY on the card that maxes it), BUILD chips ("Evolves at Lv 5 = X"), ARSENAL ("max it"), cheats; the coach line → "EVOLVED! Max a weapon, then open an elite chest" via `overhaul.text`). Non-overhaul builds identical (Classic 24-run sim byte-identical). Test `test_overhaul_evolves_without_partner`. Sim (`--overhaul`, 48 runs, seed 600; before → after): Classic 126/191/265 s, win 4%, level 9, 0.08 evolutions/run → 126/198/265 s, win 6%, level 9, 0.35; Infection 81/142/238 s, win 6%, level 15, 0.21 → 81/142/245 s, win 15%, level 15, 0.54. |
| B3 | **done 2026-11-30.** Weapon numbers (`balance.overhaul.weapon_tuning`, deep-merged into upgrades/evolutions by `GameData.apply_overhaul`; a levels/desc list replaces the whole list). **Antibodies**: L1 8 → 15 dmg, spin 3.2 → 3.6, hits every 0.5 → 0.38 s; level steps +5 → +8, +6 → +9 dmg. **Immune Wall** +14 → +18 dmg. **Nerve Spark**: L1 12 → 18 dmg, cooldown 1.6 → 1.2 s, jumps 2 → 3; +6 → +8 dmg steps; "sparks faster" -0.4 → -0.3. **Neural Storm** +12 → +16 dmg. **Fever Pulse** (base only, a little): L1 14 → 18 dmg, cooldown 3.0 → 2.6 s, L4 -0.6 → -0.5 (Fever Spike unchanged). **Phago Lash** (slightly down; Engulfing Maw is easy to reach since B2): L2 +9 → +6, L4 -0.25 → -0.2 s, L5 +12 → +10 dmg; **Engulfing Maw** +20 → +14 dmg. Solo sim (`--overhaul`, Classic, deck = that weapon, 48 runs, seed 600; p10/p50/p90, win; after B2 → after B3): Antibodies 85/135/237 s 2% → 127/238/269 s 10%; Nerve Spark 118/160/231 s 2% → 124/201/300 s 27%; Fever Pulse 69/108/219 s 2% → 82/132/263 s 10%; Phago Lash 137/300/300 s 52% → 123/223/300 s 40%; unchanged for reference: Pulse Bolt 140/236/277 4%, Mines 138/194/283 8%, T-Cells 163/236/300 23%, Ray 122/200/300 21%. Default deck (48 runs; before → after): Classic seed 600 126/198/265 s, win 6%, level 9 → 137/224/258 s, 6%, level 14; Infection seed 600 81/142/245 s, 15%, level 15 → 81/164/248 s, 21%, level 18; seed 900 84/130/240 s, 8%, level 14 → 83/173/244 s, 15%, level 18. Validation now accepts requires "" (B2). Test `test_overhaul_weapon_tuning`. **Balance pass complete.** |

## After the balance pass (2026-11-30)
- **Disinfection first:** fresh players start in it (`overhaul.default_mode`, `GameData.default_mode`), it is open from the start and Classic unlocks after 3 runs or a win (`overhaul.unlock_patch`); the hot start's button says PLAY DISINFECTION (`hot_start.next_text`).
- **Phones:** ARSENAL and Abilities lists didn't scroll (their panels swallowed the press); `DragScroll` now lets presses through every non-interactive control inside it. `tools/ui/scroll_walk.gd` drags every list at any window size.
- **First toy (Yousuf: keep the 4 free weapons, make the new ones the first toys):** the bought weapons are a cheap ladder: Interferon Mines after 2 runs for 200 gold, Killer T-Cells after your first evolution for 500, Phago Lash after a Mother Cell kill for 900, Complement Ray after a win for 1,400 (was 2,000 / 30 elites, 2,500 / 3 evolutions, 1,500, 3,000). Buying always equips it (a full deck swaps out its last weapon, never START) and the next run's first level-up offers it (`settings.fresh_weapon`). The results NEXT card puts the next weapon first; the ARSENAL tile shows a BUY badge when one is affordable. `Arsenal.next_toy`. Test `test_first_toy`.

## Open questions for Yousuf
(1-5 answered 2026-11-29, see the decisions at the top.)
6. (answered: renamed, see V0) **Germ-side words for your own powers:** Outbreak (your frenzy), Pandemic Strain (shop), streak tiers PLAGUE / PANDEMIC, achievement Plague Bearer, Plague Trail. As a white cell these are the enemy's words. Rename (e.g. Outbreak → **Immune Surge**, Pandemic Strain → **Surge Strain**, PLAGUE/PANDEMIC → **PURGE/CURE**), or keep them? Virulence (the difficulty ladder) fits as is: it is how strong the germs are.

### Old questions
1. Multiple evolutions: keep them (recommended), or restrict to 1?
2. Add 4 new weapons (to 8, CLAUDE.md rule 8 changes)? Do any of the 4 above appeal or annoy?
3. Infection's new display name: Sterilize, Reclaim, Purge, or your own?
4. Weapon unlocks: gold only, or some from challenges?
5. Is the step order right (flagship before the deck), or do you want the weapons first?
