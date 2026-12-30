# Development and release pipeline

## Who does what
| Claude Code (cloud) | Yousuf | GitHub Actions |
|---|---|---|
| Code, data tables, tests, tools | Playtests on phone, judges feel | Tests on every push and PR |
| Balance sims, asset generation | Account steps (Play, AdMob, keystore) | Web builds to itch.io (`tools/web_push.sh`, `tools/cg_push.sh`) |
| PRs with sim numbers | Merges PRs, art-direction calls | APK on demand and on `v*` tags |

## The daily loop (about 1 hour)
1. Open the itch.io page on your phone and play 2-3 runs. Check that the build SHA at the bottom of the menu matches the latest merge.
2. Write short, specific notes: "Lancer dash unreadable", "too quiet before 1:00", "level-up every 5 s is too often at 2:00".
3. Paste the notes into a Claude Code session. Claude turns them into data or code changes, runs the tests and the sim, and opens a PR quoting before/after numbers.
4. Merge the PR. About 3 minutes later the new web build is live. Repeat.
5. Before any session where you judge **feel or performance**, and at every milestone, run **Actions → Android build → Run workflow**, then install the APK on both phones.

## Verification layers
| Layer | Catches | Where |
|---|---|---|
| `tests/` (headless, seeded) | Logic bugs: damage, XP, upgrades, spawns, revive, data references | Every push |
| `balance_sim.gd` (bot runs) | Difficulty spikes, broken upgrades, run length | Every push (4-run smoke), PRs (12+ runs) |
| Playwright screenshot of web build | UI layout, boot errors | In the cloud session, ad hoc |
| Web build on phone | Feel, readability, rough UX | Every merge |
| APK on 2 phones | Performance, touch latency, audio, ads, lifecycle | Milestones and feel sessions |

## Milestones
| # | Goal | Status |
|---|---|---|
| **M0** | Repo bootstrap: CLAUDE.md, CI, tests, sim, web build, AdService stub | **done** |
| **M1** | Core loop playable: 8 enemies, 11 upgrades, boss, level-ups, death, results, meta shop, stub ads, SFX | **done (first pass)** |
| M2 | Feel and balance pass from phone playtests. Low-end perf check on APK (60 fps at 170+ enemies confirmed on Yousuf's phone). Fun pass: dash, elites + chests, 4 evolutions, rare pickups (done, needs playtest). Pick the final theme and name. **The Lab** + Abilities done (2026-11-05). Elite/boss threats, HP floors, evolution-strength shop (2026-11-05/06). UI overhaul "glossy chunky" steps 1-6 + kill feel (2026-11-06), awaiting playtest. Balance "fine for now" (Yousuf, 2026-11-06). 2026-11-14/15: polish A-C, perf rounds 1-3, daily missions, NEXT goals, Side Effects, Pandemic Strain + shop tiers, Symptoms (V5+), economy study + Genes fix | **in progress** |
| M3 | Android release plumbing (D-042): **step 1 done** (store AAB via `store.yml`, Back button, safe gold/saves, 60 fps; 2026-11-09), **step 2 done** (AdMob v5.1.0 + UMP consent, test IDs, menu "+75" chip; 2026-11-09), step 3 Firebase Analytics + Crashlytics (needs Yousuf's `google-services.json`), step 4 Play Games. Signed release once the keystore secrets exist. Billing after launch | **in progress** |
| M4 | Store kit: icon, 4-5 screenshots, short 15 s gameplay capture, store text, privacy policy, data-safety form | **mostly done 2026-11-17** (`docs/PLAY_LISTING.md`, `build/store_kit/`): left = contact email in the policy, run pages.yml, YouTube promo, console forms |
| CG | **CrazyGames approval** (rejected 2026-11-27 for "overall quality"; the Play launch waits on it): Phase Q + Phase R overhaul on branch `crazygames1` (`docs/CRAZYGAMES_PLAN.md`) | **in progress**: Phase Q/R/S done (`crazygames1`), crazygamesv2 V0-V9 + balance pass done (`crazygamesv2`), **crazygamesv3 W1-W7 + W9 (Lab rework) done, W8 performance paused for his Chromebook numbers; WQ the bug sweep (`docs/QA_PLAN.md` Q1-Q8, before W10; Q1-Q6 + QT (the opening tutorial) done 2026-12-03; 2026-12-04 deck bonus; **WD done** (per-weapon stats, grouped dailies claimed by hand, per-weapon styles, small-deck achievements; D5 checked), next Q7/Q8, then Q7/Q8) + his W9 playtest, then W10 resubmit** (`crazygamesv3`, `docs/CRAZYGAMESV3_PLAN.md`) |
| M5 | Closed test: upload the AAB, 12+ testers opted in for 14 days, fix bugs, iterate on telemetry | |
| M6 | Production release, then small paid UA tests ($50-100) to measure CPI, D1/D7 and ROAS | |

## Release calendar (compressed, critical path first)
The **14-day closed test** (if it applies to your account) is the long pole, so start the accounts on day 1.
| Day | Work |
|---|---|
| 1 | Accounts: Play Console ($25), AdMob, PSEB. Recruit testers. Enable Pages. Pick the theme |
| 2-6 | M2 feel and balance via daily phone playtests |
| 7-10 | M3: AAB, AdMob (test IDs), Firebase |
| 11-12 | M4 store kit, privacy policy, data safety |
| 13 | Upload to closed testing and send the link to testers |
| 14-27 | Tester clock: fix, polish, read telemetry |
| 28 | Apply for production and release |

## Release gates
- **Closed test → production:** no crash or ANR seen in a week, a median session of 2 runs or more, and every ad placement verified on a real device with test IDs.
- **Production → paid UA:** D1 ≥ 35%, D7 ≥ 10%, median session ≥ 6 min, and no single upgrade dominating sim win rates.

## Facts to verify (not yet confirmed)
- Whether the Play closed-test requirement (12 testers, 14 days) applies to your account type. Check Play Console when you register.
- That Pakistan is supported for Play merchant payouts before relying on IAP. AdMob payouts by wire are the safer path.
- The current Godot AdMob plugin (e.g. Poing Studios `godot-admob-android`) and Firebase plugin versions that support Godot 4.7. Check before M3.
- PSEB, tax and SBP export details with an accountant.

## Balance baseline (bot, 2026-11-01)
| | runs | p10 | p50 | p90 | win | boss kill | level p50 | kills | gold |
|---|---|---|---|---|---|---|---|---|---|
| no meta | 16 | 1:14-2:07 | ~3:05 | 5:00 | 31% | 13% | 10-13 | ~455 | ~85 |
| all meta (`--meta`, before early-game softening) | 8 | 5:00 | 5:00 | 5:00 | 100% | 13% | 16 | ~910 | ~170 |

Known bot bias: it flees the boss, so the boss kill rate is understated, and a human will engage it. Make the first M2 tuning decisions from phone playtests.

### 2026-11-01 performance pass
First phone web playtest: frame drops once enemies pile up behind a kiting player.
- Browser, Chromium software GL, 405x720, 160-175 enemies: **23-29 fps → 57-60 fps**.
- Sim step at 150+ enemies (`tools/sim/bench.gd`, desktop CPU): **1.76 ms → 0.72 ms**.
- Changes: batched sprite rendering (`SpriteBatch`), tiled background texture, enemy separation every 3rd frame per enemy, cached per-type stats and integer grid keys, one clamped sim step per frame (no physics catch-up spiral), and an on-screen perf readout (`debug.show_perf`).
- Rebalance after the change (tighter crowds made area weapons stronger): `hp_growth_per_min` 0.55 → 0.65. Bot, seeds 600/700 × 8 runs: before 25-38% win, p50 2:54-3:14; after 38-50% win, p50 3:03-5:00.

### 2026-11-01 fun pass (dash, elites, chests, evolutions, pickups)
Goal: give runs mid-goals and a build payoff instead of "circle while stats rise".
- Added dash (button, second-finger tap or Space), elites every 40 s (from 0:35) with chests, 4 evolutions (weapon Lv5 + paired passive, opened from a chest), rare pickups (vacuum, heal, bomb), off-screen arrows, toasts, and evolution hints on level-up cards.
- Snappier opening: bolt range 460 → 580, cooldown 0.75 → 0.55, opening spawn budget 1.6 → 2.4/s, pickup radius 105 → 125.
- Re-tuned for the stronger player: enemy HP growth 0.65 → 1.2/min, new `damage_growth_per_min` 0.3, gold per kill 0.08 → 0.05.
- Bot after (seeds 600/700/800 × 8, no meta): win 25-50% (~42%), p10 2:21-3:24, p50 3:32-5:00, level p50 11-20, ~3.1 chests and ~0.7 evolutions per run, boss killed ~38%. All meta: 88% win.
- Bot bias: it dashes with perfect reflexes, so humans will find it harder. Next tuning comes from the phone playtest.

### 2026-11-02 prototype 1: territory
Built per `docs/ROADMAP.md`: bounded dish, loop-claiming with flood fill, claim burst, land slow/DoT/buff, erosion, % infected, and a Classic/Territory menu toggle.
- Bot, territory on (seeds 600/700/800 × 8, no meta): win 13-38% (~30%), p10 2:08-2:55, p50 3:12-3:46, level p50 23-27, ~4.3 chests and ~1.1 evolutions per run, mean infected 6-10% (the bot's loops are small, so humans should claim far more).
- Perf: 0.80 ms per step at 150+ enemies (was 0.60).
- Open questions for the playtest: does claiming feel good while chased? Is erosion too fast? Should the grid be finer (64 → 96) for smoother edges?

### 2026-11-02 game modes, Spitter fix, territory tuning
- Modes: Infection (territory) and Classic, picked from the main menu. The upgrade shop moved to its own screen.
- Antibodies destroy enemy shots on contact.
- Infection tuning from the playtest (see ROADMAP). Bot, seeds 600/700/800 × 8:
  - before (prototype 1): win ~30%, p50 3:12-3:46, level 23-27, infected 6-10%, ~1.1 evolutions
  - after: win ~34% (0-63% by seed), p50 2:55-5:00, level 20-32, **infected 12-21%**, ~1 evolution; top killer: Lump (brute)
- Classic after the Spitter fix (seed 600 × 8): win 25%, p50 4:52, level 15.

### 2026-11-02 prototype 2: Swarm mode (conversion)
- Built per ROADMAP; see its Prototype 2 section for rules and numbers.
- Tuning: base chance 0.06 → 0.09 and ally lifetime 30 → 40 s. Before: win ~25%, peak allies 6-10. After: win ~25%, p50 4:22-5:00, peak allies 10-15.

### 2026-11-02 Swarm rework: bodyguard formation
- See ROADMAP Prototype 2 "Rework" for rules. Data: max_allies 20 → 12, ally_hp_mult 2 → 3, ally_damage_mult 1.2 → 2, plus new ring/feed keys.
- Fixed a bot bug: it treated allies as threats (this also biased the earlier Swarm numbers).
- Bot, seeds 600/700/800 × 8: before (roaming swarm, buggy bot) win ~25%, p50 4:22-5:00. After: win ~54%, p10 2:35-3:55, p50 5:00, level 15-17, peak allies 12-15. Control (conversion off): ~42%.

### 2026-11-03 playtest fixes: Swarm too easy, frame spikes, joystick
- Swarm "untouchable" with the swarm plus Antibodies: ally HP ×3 → ×2, damage ×2 → ×1.5, feed cap +150% → +75%, feed heal 15% → 8%, and Swarm gets its own XP curve (linear 4, quad 0.16). Bot, seeds 600/700/800 × 8: before ~54% win, p50 5:00, level 15-17; after ~42% win, p50 3:24-5:00, level 10-13.
- Frame spikes with heavy late-game effects at only ~80 enemies: the simulation was cheap (0.58 ms per step fully loaded, `bench.gd --loaded`). The cause was rendering, where screen-sized translucent ring fills (Fever Spike, vacuum, bomb) are heavy on phone fill rate. Big rings now draw only their outline, and damage numbers are capped at 12. Probe (xvfb, loaded Swarm build): worst frame ~30-35 ms → ~20-28 ms. The perf readout now also shows draw calls and live effects.
- Joystick: the base stays where you first touch (`juice.stick_follow` = false; true restores the drag-along base).

### 2026-11-03 banked level-ups and dash upgrades
- Level-ups no longer pause the game (`upgrades.bank_levelups`). They bank up behind an UPGRADE button with a count badge, a small reminder note appears on each level-up, and the picker has a "Later" option. Per Yousuf: banking only, no auto-open.
- Dash: base cooldown 3.2 → 2.0 s, charges, and 4 dash cards (Double Flagella, Lunge, Afterimage, Adrenaline).
- Bot (it opens banked picks immediately), Classic, seeds 600/700/800 × 8: before win ~34%, p50 2:56-5:00, level 11-16; after win ~29%, p50 3:25-4:43, level 12-20 (within noise; the 4 extra cards dilute the bot's random picks).

### 2026-11-03 deeper permanent upgrades
- `data/meta.json`: 6 upgrades / 22 tiers → 15 upgrades / 96 tiers (~17k gold total), including 4 dash upgrades and a Swarm one. The shop scrolls and shows current totals. Validation checks stats and that costs increase. Runs now start with full dash charges.
- New-player balance is unchanged (no meta). All meta maxed, Classic, seeds 600/700 × 8: before (old shop) 88-100% win; after 100% win, level 41. That's expected for a fully maxed account; harder difficulty tiers are the long-term answer.

### 2026-11-03 Afterimage nerf and upgrade polish
- Afterimage felt overpowered in play. Cause: with a 2 s dash and charges, a decoy could be up almost constantly. Fix: its own 6 s cooldown (4.5 s at Lv2), lure 2.0 → 1.5 s, radius 360 → 260 px, elites ignore it. The bot doesn't exploit decoys, so its numbers barely move (Classic 3 × 8: win 29% → 34%, within noise).
- Polish: `IconArt` vector icons for every upgrade, evolution and permanent upgrade (no image files). Level-up cards show an icon, level pips and a category-coloured border, with a staggered pop-in. Picking gives a coloured burst and a note. Level-ups flash the XP bar and pulse a ring. Chests spin through icons and land on the reward (evolutions get a star). The HUD has an owned-upgrades strip on the left edge, and the shop shows icons.

### 2026-11-03 progress tracking and main menu polish
- `Profile` (pure) replaces the flat save: lifetime stats (kills per enemy type, time played, evolutions found, ...), per-mode records, 18 achievements (`data/online.json`), and `merge()` for future cloud sync. `Save` stores it as versioned JSON (`user://profile.json`) with an atomic write and a `.bak` fallback, and imports the old `save.cfg` once. A test caught a real bug: `DirAccess.copy` with bare file names failed, so no backup was ever written. It now uses `copy_absolute`.
- `Online` facade + `StubOnlineBackend`: leaderboards (5, by score/infected %/conversions), achievements and cloud save API. Play Games plugs in later as another backend.
- Run score (`data/online.json` score weights) on the results screen, with "NEW BEST!" and newly unlocked achievements.
- Main menu redesign: animated dish background with a hero cell, outlined title and tagline, gold pill, mode cards with icons and per-mode bests, pulsing PLAY, and icon tiles for Upgrades/Profile/Sound. New Profile screen: lifetime stats, best runs, achievements with progress bars.

### 2026-11-02 upgrades shop redesign (Yousuf: "doesn't scroll, hard to read")
- **Scrolling:** the shop's buttons swallowed the press, so the list only moved via the thin scroll bar. New `DragScroll` (scripts/ui/drag_scroll.gd): drag anywhere to scroll (finger or mouse) with momentum; a press that turns into a drag never counts as a tap. Also used on the Profile screen (its achievement bars now ignore input so they don't block the drag).
- **Readability:** `MetaShop` (scripts/ui/meta_shop.gd) replaces the text-button list with a 3-column grid of tiles: big icon, name, a segmented tier bar, the price with a coin (greyed when you can't afford it), "MAXED" in gold, and a pulsing green badge plus green border when you can buy the next level.
- **Detail popup per upgrade:** icon on a glowing halo, description, tier bar and "Level 3 of 10", **NOW → NEXT** in words ("+30 max HP" → "+40 max HP", from the new `label` field in `data/meta.json`), and a big green 3D UPGRADE button with the price. On buy: new `upgrade` chime (pitch climbs per level), haptic tick, particle burst and rings, the icon punches, the new segment flashes, the gold counter ticks down; the final tier gets a gold burst, the evolve sound and a "MAXED!" stamp. Can't afford: grey button saying "Need N more gold"; tapping it plays a soft `deny` sound and shakes. Tap outside or X to close.
- Logic: purchases moved into `Profile.buy_meta()` (tested), `Progression.meta_effect_text()` (tested), `GameData.validate()` requires a `label` per permanent upgrade. Save format unchanged. 94 tests.

### 2026-11-02 menu/web performance pass (Yousuf: "constant 45 fps on web, menus jittery")
- Measured (xvfb, relative): no gameplay regression from the shop change (fight 18.2 → 16.9 ms, ~56 draw calls). But the **menu cost more than a fight** (119 draw calls) and the new shop 277.
- `MenuBackground`: every circle is now one tinted disc texture, so they batch (menu 119 → 65 draw calls). `TierBar` uses plain rects instead of rounded style boxes (shop 277 → 150).
- **Web only:** Godot renders the canvas at the phone's full devicePixelRatio (≈1236×2745 on a 3× phone, 2.6-3× more pixels than the 720 layout needs, plus the browser's compositing copy). `export_presets.cfg` `head_include` now caps devicePixelRatio at 2 (824×1830, still sharper than 720). Playwright, 3× phone, CPU-rendered: menu 6.4 → 12.2 fps (relative). Touch mapping, swipe-scroll and taps verified in the exported build. The APK is unaffected.
- Shop tiles now show what one level gives ("+4% damage") under the name.

### 2026-11-02 Nucleus mode (tower defence), step 1
- New mode "Nucleus" (plan: `docs/ROADMAP.md` Prototype 3, D-013). Defend a central nucleus for 12 waves; germs come from rim vents and switch to you when close; kills give biomass; stand on one of 6 pads to build/upgrade a Bolt Spire (3 levels); you respawn after 5 s; only the nucleus falling ends the run.
- Data: `balance.defense`, `data/towers.json` (new, validated), `waves.defense.waves` (12 waves; weights/groups from `waves.pool`), mode entry + menu card + leaderboard. "Adaptable" achievement goal 3 → 4 (now 4 modes).
- Code: World (nucleus, aggro targeting, pads/towers, wave state machine, biomass, respawn, per-wave enemy scaling; the dish clamp no longer needs territory), SpawnDirector wave mode (+ fix: a wave could stay "spawning" forever when the leftover budget couldn't buy the already-picked enemy; regression test), bot, sim fields (waves cleared, towers, nucleus left), WorldView (rim, nucleus, pads, towers, vents, fx), HUD, Main (events, results, no revive in this mode).
- Bot sims: see ROADMAP "Step 1 as built" (~30% win, bimodal at wave 6-7). Classic/Infection unchanged (identical seeded results before/after). 110 tests.

### 2026-11-02 Nucleus mode, step 2
- Yousuf's step-1 verdict: "feels nice". Step 2: Antibody Post, Fever Node (slow) and Spark Coil towers; tower-pick popup; 3-2-1 countdown, boss warning and longer pre-boss breather; win screen with COLLECT or KEEP GOING into endless Free Mode. Details and sim numbers in ROADMAP "Step 2 as built". 115 tests.

### 2026-11-02 Nucleus step-2 playtest fixes
- Non-pausing tower bar replaces the pick popup; stronger towers that grow per wave; harder waves; Free Mode compounds. Sim `--free` flag. Numbers in ROADMAP "Step 2 playtest → changes". 116 tests.

### 2026-11-02 Polish Phase 0: on-device benchmark
- Hidden benchmark (tap the build label 5 times; F9 on desktop): a fixed 45 s heavy Classic fight that ends with one pasteable line (fps, avg/p95/worst frame ms, % hitches, sim/view/HUD ms, draw calls, refresh rate). Perf readout v2. `tools/sim/bench_render.gd` for desktop comparisons. Baseline and findings in `docs/POLISH_PLAN.md` Phase 0. 120 tests.

### 2026-11-03 Polish Phase 1, chunk 1: HUD layers, icon atlas, menu frame cap
- Yousuf's phone baseline: APK 87.7 fps on a 120 Hz screen (HUD 1.94 ms, dc 104), web 48.1 fps. Changes: cached HUD layers, baked icon atlas for the HUD strip, menu/pause frame caps. Desktop bench 71-75 → 87 fps, HUD 0.40 → ~0.11 ms, dc ~100 → ~54. Details in `docs/POLISH_PLAN.md`.

### 2026-11-03 Polish Phase 1, chunk 2: separation and damage numbers
- Phone after chunk 1: APK 87.7 → 117.4 fps (120 Hz), hitches 18.6% → 1.4%; web 48 → 56 fps. Chunk 2: time-based enemy separation (sims identical; sim step 1.14 → 0.63 ms in bench.gd), damage numbers from a baked digit atlas, benchmark v2 counts sprite batches in "view". A 2x2 separation search was rejected (Classic bot wins 33% → 54%). Details in `docs/POLISH_PLAN.md`.

### 2026-11-03 Polish Phase 2: combat feel
- Hit pulse + sparks, merging/popping/gold damage numbers, kill rings, floor goo splats, kill-sound pitch ladder with a second variant, elite hit-stop + gold shower, boss slow-mo, smooth shake, cosmetic "x25" streak. Presentation only (balance sims unchanged). Details in `docs/POLISH_PLAN.md` Phase 2.

### 2026-11-03 Polish Phase 3: the player cell
- Eased movement (accel 0.07 s / decel 0.09 s), rescaled stick response, a new generated cell (rim, organelles, cilia, squash/stretch, breathing, hurt squish, nucleus that leads turns), joystick direction marker. Sims: no real balance shift (6 seeds × 8, ≈36% vs 44%, noise). Details in `docs/POLISH_PLAN.md` Phase 3.

### 2026-11-03 XP gem cap fix (Yousuf: "around level 20 enemies weren't dropping XP")
- Real bug: at the 120-gem cap (`xp.max_gems`), new XP merged into a **random** gem, often far off-screen, so nearby kills dropped nothing visible. Infection sat at the cap 12% of a bot run, with 73% of uncollected XP far off-screen at the end. Now the gem farthest from the player folds into its nearest neighbour and the new gem drops where the germ died (no XP lost; the random draw is kept so the RNG sequence is unchanged). Regression test added.
- Also normal: each level needs more XP (level 20 needs ~100-140 XP vs ~10 early).
- Rejected first try: merging into the gem nearest the kill.
- Bot sims, Infection × 8, seeds 600/700/900/1000/1100: before 25/38/38/25/38% (≈33%) → after 13/13/25/13/0% (≈13%); p50 roughly unchanged (164-190 s vs 166-222 s), level 19-22 vs 18-24. Likely the greedy bot now runs into crowds for gems that used to vanish. Humans get correctly placed XP; watch Infection difficulty in the next playtest.

### 2026-11-03 Polish Phase 4: music and settings
- Generated music (menu loop; run loop in two synced layers, the drive layer fading in with intensity), Music/SFX buses with ducking, and a Settings screen (volumes, vibration, shake, frame rate, FPS readout) from the menu and pause. Details in `docs/POLISH_PLAN.md` Phase 4.

### 2026-11-03 Web audio fix; music direction
- Yousuf: no sound at all on web since the music build. Cause: the "Music"/"SFX" buses were created at runtime, and the web build's Web Audio sample path never connects runtime buses to the output. Verified in Chromium by routing the output through an `AnalyserNode`: peak 0.45 (before) → 0.0000 (broken) → 0.4548 (fixed). Fix: no extra buses; `Sfx` applies the Music/Effects volumes per player.
- Feedback on the generated music: "trash". Agreed: hand-synthesised melodic music won't reach the quality of composed tracks. Next: CC0 tracks from OpenGameArt (FreePD has shut down), chosen by Yousuf.

### 2026-11-03 Real music: Juhani Junkala, "5 Chiptunes (Action)" (CC0)
- Yousuf loved this pack (not "4 Chiptunes"). The WAVs (50 MB) re-encoded to OGG Vorbis q3 (4.1 MB) in `assets/raw/juhani_junkala_action_chiptunes/` with the pack's `INFO.txt` (CC0) and a MANIFEST row. Every track plays at full level from first to last sample (made as loops), so each loops whole (`loop=true` on import).
- Menu: Title Screen. Runs: a random Level 1-3; while a boss is alive, a 1.5 s cross-fade to a different level track and back. Win results: Ending. Generated music removed.
- Verified in Chromium (AnalyserNode on the output): menu music peak 0.43 with no taps; a run with effects 0.69.

### 2026-11-03 Phase 4 UI: transitions, restyled screens, counting results
- Overlay reveals and screen cross-fades, button press squash, restyled Profile (`ProfileScreen`), level-up cards, chest reveal and results with count-ups. Details in `docs/POLISH_PLAN.md` Phase 4.

### 2026-11-03 Enemy telegraphs, first-run hints, Profile scroll fix
- Lancer dash lanes, Spitter charge glow, Mother Cell burst ring; one-time hints from `data/hints.json` (time or event triggered, Settings can reset). Profile panels now pass drags to the scroll list (Yousuf: it only scrolled from the gaps). 122 tests. Details in `docs/POLISH_PLAN.md` Phase 4.

### 2026-11-03 Card + permanent upgrade audit and fixes (Yousuf: "a bit buggy/confused")
- Audit: every stat fed by both a card and a permanent upgrade, measured in-game. Charges (up to 4), damage, haste, HP, pickup range and projectiles stacked correctly. Three dash problems fixed:
  1. **Adrenaline Lv3 could do nothing:** card + permanent cooldown cuts were added and hit the 0.4x floor (full Flagella Training: Lv2 and Lv3 both 0.80 s). They now multiply (floor 0.3x): every level helps; full permanent + Lv3 ≈ 0.77 s. Same as before without permanent upgrades.
  2. **Afterimage cooldown:** Ghost Trail's half-levels counted toward the card's Lv2 cooldown (card Lv1 gave 4.5 s while its text said 6 s). Only the card's own Lv2 shortens it now; Ghost Trail grows the burst.
  3. **Wording:** Lunge/Afterimage Lv1 text now leads with the boost ("+20 dash damage: ...", "Decoy burst +100%: ..."), and level-up cards show **BOOST** instead of NEW when a permanent upgrade already gives that effect.
- Sims: Classic, no permanent upgrades, seed 600 × 6: identical before/after (50% win, p50 5:00, level 18); all permanent upgrades maxed, seeds 600/700 × 6: 100% win, level 41 both before and after. Regression tests added. 124 tests.

### 2026-11-03 Volatile, Outbreak meter, UPGRADE pill
- **Volatile** (dash card, 3 levels, `requires_stat: dash_damage`): germs the dash kills burst for (15% + 15%/level) of their max HP in a 50 + 20/level px radius; burst kills chain up to 2 generations. Scope: 16 shared cards (5 dash).
- **Outbreak meter** (`balance.outbreak`, all modes): kills fill it (180 kills; elite 15%, boss 50%), tap the button above DASH (or Q) for a 5 s frenzy: weapons x1.6 speed, all damage x1.25; the meter can't fill during it. Bot triggers it when crowded. A test caught a float bug (120 x 1/120 never reached 1.0).
- **UPGRADE** is now a top-right pill beside pause; Nucleus tower bar and hint banner moved up; streak counter lower.
- Classic bot sims, seeds 600/700/800 x 8: before 50/25/38% (p10 2:39-2:58, p50 4:02-5:00, level 14-15); first tuning (120 kills, 6 s, x1.8) 38/75/63%; final (180 kills, 5 s, x1.6) 63/25/25% (~38%, p50 3:15-5:00, level 17-19). Benchmark v3 (the bot uses Outbreak). 127 tests; a fragile test now checks elites were *met*, not killed.

### 2026-11-03 Outbreak fires bomb + vacuum + heal; UPGRADE in the right column
- Yousuf: Outbreak "too underpowered, especially early"; his idea: fire all three rare pickups. Chosen: bomb + vacuum + heal at once, then a 4 s frenzy (x1.6 weapons, x1.25 damage), every 250 kills. Outbreak's bomb and vacuum are local (`outbreak.bomb_radius` 380, `vacuum_radius` 700; the pickups themselves keep 720 / whole map). Announced as one burst (no three separate toasts). `outbreak.pickups` is validated.
- UPGRADE is now a bigger round button in the right column above Outbreak and DASH (the top-right pill was "too small and too at the top"); the Nucleus tower bar and hint banner moved left/narrowed to keep that column clear.
- **Balance, Classic bot, seeds 600/700/800 x 8 (win | level):** before (frenzy only) 63/25/25% (~38%) | 17-19; pickups+frenzy, 200 kills, full-screen bomb/vacuum 88/63/63% | 27-34; 300 kills 75/75/75% | 32-34; local vacuum 700, 250 kills 88/75/63% | 25-34; no vacuum 88/63/75% | 23-31; **local bomb 380 (shipped) 63/100/88% (~83%) | 22-30**; no heal 63/75/50% | 22-25. Any version works as an extra life the bot fires at the perfect moment. Open question for Yousuf: keep and raise difficulty elsewhere, or tone Outbreak down. 128 tests.

### 2026-11-03 Outbreak back to frenzy-only (interim)
- Yousuf: "nerf this thing to the ground"; the pickup version is out. Data only: `outbreak.pickups` [] , 180 kills, 5 s frenzy (x1.6 weapons, x1.25 damage): the config measured at ~38% Classic bot wins (63/25/25%, level 17-19). The pickup mechanism stays in code (tested) but unused. Next: design an *active* Outbreak (creates an opportunity the player must exploit, like the dash) instead of a panic button.

### 2026-11-03 Outbreak = Plague Trail (D-017)
- Tap a full Outbreak meter (180 kills): for 6 s the player leaves a violet toxic trail (points every 22 px, fading over 3 s). Germs within 30 px of it are infected for 3 s and lose 35% of their max HP per second (elites x0.2, bosses x0.05); an infected germ that dies infects germs within 60 px. Checked 10x a second; trail drawn as one sprite batch; infected germs tint violet (plague ticks don't white-flash). The frenzy's weapon speed and damage are set to 1.0 (neutral). Violet because every germ colour family except violet is taken.
- Boss Rift idea recorded in SPEC "Later" and the handoff backlog.
- **Yousuf's constraint: Classic bot wins must stay at or under 40-45%.** Classic bot, x 8 runs: before (frenzy) 63/25/25% (~38%) on seeds 600/700/800; Plague 0.25 HP/s 25/25/25%; **Plague 0.35 HP/s (shipped) 38/13/0% on 600/700/800 and 13/38/25% on 900/1000/1100: 21% over 48 runs**, p50 2:47-4:13, level 9-23. The bot doesn't herd germs into the trail, so humans get more out of it. 130 tests.

### 2026-11-03 Outbreak = Frenzy v2 (Yousuf's design), gold counter, per-mode difficulty
- Yousuf: Plague Trail "too gimmicky" (enemies die before it matters). His design: a ~5 s frenzy with the original buffs (weapons x1.6, damage x1.25), plus **half damage taken**, **triple gold from kills** (`World.frenzy_kills`, `bonus_gold_kills()`, `Progression.run_gold(..., bonus_kills)`), **XP x1.5**. Plague Trail switched off in data (`outbreak.plague_trail` false; code and tests kept). Meter: 300 kills.
- **Gold counter** on the HUD next to the kills (`World.run_gold_now()`, same maths as the results screen). Note: a kill is 0.05 gold, so the frenzy's triple gold adds only a few gold per frenzy.
- **Key finding:** Classic was already above Yousuf's 40-45% cap *without* Outbreak: 50% over 48 runs (seeds 600-1100 x 8; earlier "38%" figures came from 24 runs and were noise). Frenzy at 180 kills: 59%; 300 kills: 52%; 300 kills + 4 s: 56%.
- **Per-mode difficulty** (`balance.difficulty`: `enemy_hp_mult`, `damage_taken_mult` (player only), set via `modes.json`): Classic enemy HP x1.2 -> **40%** (38/38/50/38/50/25, p50 3:31-5:00, level 15-17). Swarm: HP x1.2 47%, x1.3 56% (allies inherit enemy HP), convert 7% 56%, **damage taken x1.3 -> 38%** (25/50/38/38, level 11-23). Infection 25% and Nucleus 38% (2 seeds x 8) without knobs. 132 tests.

### 2026-11-03 Outbreak gold blast (D-019)
- Replaces x3 gold (Yousuf's idea): triggering Outbreak sends a no-damage 380 px gold ring; germs inside are gilded (gold tint, `World.e_gild`) and pay `outbreak.gild_gold` 0.5 each when killed (vs 0.05), with a coin sparkle + pickup tick. Toast "OUTBREAK! N GILDED". `gold_mult` set to 1.0.
- Bot, Classic seeds 600/700 x 8: survival unchanged (38% win, p50 4:16 / 4:06, level 15). Mean bot gold seed 600: 92.6 (x3) -> 116.6 (gild). 133 tests.

### 2026-11-03 Swarm orders, ally scaling, Outbreak boosts the swarm (D-020)
- Yousuf: the swarm is "kinda useless". Measured with a new sim stat (`mean_ally_damage_share`): allies dealt 2.5% of all damage. Fixes: ally damage scales with enemy HP and your might; a fan-out **order menu** (Guard / Hunt / Harvest, his idea) left of Outbreak; Outbreak's frenzy also boosts allies x1.5. Details and the tuning path in ROADMAP Prototype 2 "Orders rework".
- **Swarm bot, seeds 600-1100 x 8 (48 runs): before 48% win, p10 2:19-3:38, p50 3:56-5:00, p90 5:00, level p50 11-23, ally share 2.5% → after 40% win, p10 1:20-2:30, p50 2:38-5:00, p90 2:47-5:00, level p50 14-30, ally share 22%.** Same settings without conversions: 9% (the swarm is worth +31 points; it was ~+8). Data: `conversion.ally_damage_mult` 2.0, Swarm `damage_taken_mult` 2.0, Swarm XP quad 0.22. Watch on the phone: damage taken x2 is steep, so lean on Guard when hurt.
- Classic, Nucleus and Infection sims byte-identical before/after (seed 600 x 6). Bench (`--mode swarm --loaded`, ~20 allies): Guard 0.48, Hunt 0.49, Harvest 0.53 ms/step.
- Tools: sim `--order guard|hunt|harvest` (bot keeps one order) and `--set key.path=value,...` (tuning overrides without editing data); bench `--order`. New sim fields: `mean_ally_damage_share`, `mean_gems_harvested`, `mean_order_changes`. Analytics `swarm_order`. One new hint (first conversion). 146 tests.

### 2026-11-03 Swarm order fan pauses the run
- Yousuf ("really love these changes"): pause while the fan is open. Main stops stepping while `hud.orders_open`; the field dims with "SWARM ORDERS / Paused"; tap an order to switch and resume, tap anywhere else (or Esc / Android Back) to resume without switching; other keys are ignored while it's open. The 3 s auto-close is gone. No sim change (the sim never opens the fan). 146 tests.

### 2026-11-03 Harder, more satisfying late game: bigger crowds + final minute (D-021)
- Yousuf beat Swarm and Infection on his first try with no permanent upgrades (one revive each; he'd have lost without it). Target: a good player's first win after about 3-5 runs. The bot cap is now only a sanity alarm (±10-15 points is fine).
- Finding: in Classic the 170 cap is full from 1:00 (the bot drags its crowd), in Infection/Swarm almost never. More budget alone made the bot *stronger* (more kills, more XP: Classic 40%, Infection 36%, Swarm 44%), so the final minute also needed real bite (not HP sponges).
- Data: budget curve x1.25-1.3 from 2:30 and a surge from 4:00 (`waves.budget_curve` ... 240: 24, 300: 30); enemy damage growth 0.3 → 0.4/min; **final minute** (`waves.final_minute_s` 240): germs x1.15 speed (`final_speed_mult`), elites every 20 s (`elites.final_from_s`/`final_every_s`), FINAL MINUTE warning (toast, boss sound, shake, red timer); Swarm XP quad 0.22 → 0.27 (Harvest feeds lots of XP). Boss bar moved below the SWARM/INFECTED readout (they overlapped).
- **Bot, seeds 600-1100 x 8 (48 runs per mode), before → after:**
  - Classic: win 40% → 27%, p10 2:22-3:05 → 2:18-3:08, p50 3:31-5:00 → 2:56-5:00, p90 5:00 → 4:44-5:00, level 15-17 → 12-18
  - Infection: win 31% → 27%, p10 1:56-3:07 → 1:56-2:41, p50 2:48-5:00 → 2:31-3:42, p90 5:00 → 2:59-5:00, level 20-34 → 20-26
  - Swarm: win 40% → 27%, p10 1:19-2:30 → 1:08-2:18, p50 2:37-5:00 → 2:26-5:00, p90 2:47-5:00 → 3:26-5:00, level 14-30 → 13-32
  - Nucleus: byte-identical (wave mode; no final minute). Peak enemies unchanged (~210).
- Sim `--set` now also takes `waves.*` keys. 150 tests.

### 2026-11-04 Slower level-ups: XP x0.7 in every mode (D-022)
- Yousuf: still won Swarm and Infection on the first try; damage feels fine, but "a new level-up every few seconds". Fix: `balance.xp.gain_mult` 0.7 (all gems and Infection claim XP, every mode; stacks with Growth/xp_gain and the Outbreak x1.5). New sim stats: `mean_sec_per_level`, `mean_levels_by_2min`.
- **Bot, seeds 600-1100 x 8 (48 runs per mode), before → after:**
  - Classic: win 27% → 19%, p10 2:18-3:08 → 2:19-2:50, p50 2:56-5:00 → 4:11-4:42, p90 4:44-5:00 → 4:42-5:00, level p50 12-18 → 8-14; levels by 2:00 7.0 → 5.2
  - Infection: win 27% → 21%, p10 1:56-2:41 → 1:50-2:19, p50 2:31-3:42 → 2:14-5:00, p90 2:59-5:00 → 2:46-5:00, level p50 20-26 → 15-33; levels by 2:00 14.3 → 10.8
  - Swarm: win 27% → 15%, p10 1:08-2:18 → 1:29-2:17, p50 2:26-5:00 → 2:17-3:44, p90 3:26-5:00 → 3:23-5:00, level p50 13-32 → 9-12; levels by 2:00 9.6 → 6.7
  - Nucleus: win 32% → 31%, p50 2:22-5:59 → 2:24-6:09, level p50 9-17 → 8-14; levels by 2:00 7.0 → 5.4
- Swarm drops the most because its own steeper curve (quad 0.27, from the final-minute pass) stacks with the cut; if it feels slow, revert that to 0.22 first. 151 tests.

### 2026-11-04 Kill/number juice v3 and the BUILD overlay
- Damage numbers arc and fall, pop springily, colour by hit size, and the killing blow turns hot pink; kills flash white and burst harder; 6+ kills in a frame shake and ring. The unreadable owned-upgrade strip is now a BUILD button that opens a paused overlay of everything you own (level, tier bar, effect, evolution path). Details and costs in `docs/POLISH_PLAN.md` "Kill and damage-number juice v3". Presentation only: no balance change. 152 tests.

### 2026-11-04 Kill streak (D-023)
- Yousuf: a kill-streak counter that's extremely satisfying at high numbers, the best streak as a stat with achievements, ready for future streak-triggered upgrades/abilities.
- **World** owns the streak (`balance.streak`: 1.0 s window, milestones 25/50/100/150/250/350/500 then every 250, 6 named tiers): `streak`, `streak_t` (game time, so pauses and the order fan don't break it), `best_streak`, events `streak` / `streak_end`. **Hook:** `balance.streak.rewards` [{at, pickup | outbreak}], applied after the kill pass, validated, empty by default (so no balance change; sims byte-identical in all 4 modes).
- **HUD:** big right-aligned "x123" below the toasts: punches and jitters on every kill (harder in higher tiers), grows roughly with log(streak), tier colour (the top tier shimmers), tier name and a draining timer bar; milestones swell the tier name and ring it, with a chime climbing per tier, haptics and shake; a broken streak floats away. NEW BEST STREAK! once per run when you pass your lifetime best (≥25). The kill-sound pitch ladder now follows World's streak.
- **Progress:** `best_streak` in the run summary, Profile stats and per-mode records (**Profile.VERSION 2 → 3**; old saves load it as 0; merge keeps the max), results and Profile screens, achievements Chain Reaction (100), Plague Bearer (250), Extinction Event (500). Sim reports `best_streak_p50/p90` (bot p50: Classic 66, Swarm 149, Nucleus 242, Infection 431: kills in the dish are nearly continuous; 0.6 s still gave 175, so the tiers were scaled up instead).
- Bug caught by a test: JSON milestones are floats, so `Array.has(25)` never matched. 159 tests.

### 2026-11-04 Satisfaction round 1: camera + XP loop
- Camera look-ahead, crowd zoom-out, zoom punches; gems hop out of kills; pickup chime ladder; XP bar glow/flash; **level-up shockwave** (shoves germs within 220 px, no damage). Details in `docs/POLISH_PLAN.md` "Satisfaction round 1".
- **Bot, seeds 600-1100 x 8 (48 runs per mode), before → after (shockwave is the only gameplay change):**
  - Classic: win 19% → 15%, p10 2:19-2:50 → 1:58-3:04, p50 4:11-4:42 → 2:19-4:11, p90 4:42-5:00 → 3:28-5:00, level p50 8-14 → 8-13
  - Infection: win 21% → 19%, p10 1:50-2:19 → 1:28-2:16, p50 2:14-5:00 → 2:22-3:29, p90 2:46-5:00 → 2:41-5:00, level p50 15-33 → 15-20
  - Swarm: win 15% → 15%, p10 1:29-2:17 → 1:25-2:22, p50 2:17-3:44 → 2:17-4:40, p90 3:23-5:00 → 3:21-5:00, level p50 9-12 → 10-13
  - Nucleus: win 31% → 40%, p50 2:24-6:09 → 2:55-6:06, p90 3:22-6:13 → 6:01-6:11, level p50 8-14 → 9-14 (pushing germs off the nucleus buys the towers time)
  - All inside the ±10-15 point alarm band. The kiting bot loses a little in Classic (germs knocked out of orbit/pulse reach); humans should feel it as breathing room. 159 tests.

### 2026-11-04 Satisfaction round 2: danger readability + weapons
- Low-HP edge vignette + heartbeat, subtle hit-direction bloom, a cheap animation on the cell per owned weapon (stacking by zone), bigger evolved weapon visuals, and an evolution moment after the chest. Presentation only (World's `hurt` event gains `from`; no rule changes, so no sim change). New generated sound `heartbeat`. Details in `docs/POLISH_PLAN.md` "Satisfaction round 2". 160 tests.

### 2026-11-04 Evolution moment v2; developer gold tools
- Evolution moment is now a ~1.9 s frozen sequence (charge, burst, banner): see `docs/POLISH_PLAN.md` "Evolution moment v2".
- Developer tools in Settings (`balance.debug.dev_tools`, on for playtests, off for release): **+10,000 gold** (not counted as earned) and **Refund upgrades** (all permanent-upgrade gold back). For testing permanent upgrades on any build, e.g. a fresh web host with an empty save. 162 tests.

### 2026-11-04 Web playtests move to itch.io
- GitHub Pages' deploy step timed out twice ("updating_pages" for 10 min) although the build itself passed. Yousuf chose itch.io (free, made for browser games, restricted page, no file-size problem: index.wasm is 39.5 MB, over Cloudflare Pages' 25 MB cap).
- `tools/web_push.sh`: stamps the build SHA, exports, `butler push build/web light213/petri:html5`. Run from the cloud session after each change (no dependency on Actions). `web.yml` now does the same as a manual backup (Pages removed).

### 2026-11-04 Satisfaction round 3: results highlights, gold fly-in, claim fill
- See `docs/POLISH_PLAN.md` "Satisfaction round 3". World gains damage-by-source accounting (stats only; sims byte-identical in all 4 modes; the sim's ally share now counts effective damage, Swarm 0.33 → 0.35). 164 tests.

### 2026-11-04 Gold fly-in v2
- Yousuf: the fly-in was "very buggy and looks bad". Now a smooth rising stream: run total counts down as coins leave, wallet counts up as they land, buttons locked; fixed the count-up overwriting the number when you tapped early. Presentation only. 164 tests.

### 2026-11-04 Boss Rift, Phase 1 (D-025)
- Built per ROADMAP "Prototype 4": rift 5-10 s after Outbreak, arena inside the same World (run frozen), Phage Carrier + Seeker Phage (bait it into its owner), 1-HP ejection with a 2.5 s frozen grace, four Rift Powers (Lance / Barrage / Phalanx / Heatwave) on a button left of DASH. Arena tuning with `tools/sim/rift_bench.gd` (numbers in ROADMAP).
- **Bot, seeds 600-1100 x 8 (48 runs per mode), before → after:**
  - Classic: win 15% → 15%, p10 1:58-3:04 → 1:57-3:53, p50 2:19-4:11 → 2:52-4:31, p90 3:28-5:00 → 4:15-5:00, level p50 8-13 → 8-14; rifts entered 42, won 18, timed out 22, ejected 2; 34 phage hits on the Carrier
  - Infection: win 19% → 25%, p10 1:28-2:16 → 1:37-2:23, p50 2:22-3:29 → 2:40-3:18, p90 2:41-5:00 → 3:41-5:00, level p50 15-20 → 17-21; rifts entered 191 (~4 per run: Outbreak fills fast in the dish), won 59
  - Swarm: win 15% → 6%, p10 1:25-2:22 → 1:25-2:17, p50 2:17-4:40 → 1:59-3:21, p90 3:21-5:00 → 2:14-4:12, level p50 10-13 → 7-13; rifts entered 54, won 19 (Swarm's x2 damage taken also applies in the arena)
  - Nucleus: win 40% → 30%, p50 2:55-6:06 → 2:51-6:01, level p50 9-14 → 10-15; rifts entered 47, won 22
  - All within the ±10-15 alarm band. The bot beats the Carrier 31-47% of the time in real runs (it baits imperfectly with odd builds); humans should do better. 176 tests.

### 2026-11-04 Boss Rift shelved
- Yousuf: scrap the rift inside the existing modes for now (revisit bosses later). `balance.rift.enabled` false; code/tests/harness kept. Bot sims, seed 600 x 8 per mode: byte-identical to before the rift (Classic, Infection, Swarm, Nucleus), so the balance is back to the pre-rift numbers (Classic 15%, Infection 19%, Swarm 15%, Nucleus 40% over 48 runs). 177 tests.

### 2026-11-04 Virulence 1-10 (D-027)
- `data/difficulty.json` (10 levels, validated), `GameData.apply_virulence()` (stacks levels 2..N + compounding ramp, per-mode `ramp_scale`), World hooks for germ speed / knock resist / shot speed, Mother Cell HP ramp, gold and score multipliers, Profile v4 (`records.<mode>.virulence` = highest cleared, `settings.virulence` = selected), menu selector, results "VIRULENCE n CLEARED!", HUD "Vn", 2 achievements, sim `--level N`.
- Virulence 1 = the game as before (sims byte-identical; a resist-cap bug that nudged the Mother Cell at level 1 was caught by that check).
- **Tuning with every permanent upgrade maxed (`--meta`), seeds 600/700/800 x 6 = 18 runs per level, bot win rate:**
  - flavour modifiers only: Classic 100% at levels 1-10 (no effect on a maxed account)
  - linear ramp HP +125%/DMG +50% per level: Classic L3 42%, L4 17%, L5 34%, L6 17%, L10 0%; +80%/+35%: L3 78%, L4 44%, L5 39%, L6 28%, L8 6%; +90%/+40%: L3 56%, L4 33%, L5 28%, L6 28%, L7 11%, L10 6%
  - **shipped, compounding HP x1.5 / DMG x1.22:** Classic L3 72%, L4 44%, **L5 22%**, L6 11%, L8 0%, L10 0%; Swarm L3 67%, L5 22%, L8 6%; Infection (x0.85) L3 72%, L4 61%, L5 22%, L8 0%; Nucleus (x0.55) L3 89%, L5 22%, L8 0%. (Full ramp in Nucleus: L3 22%, L5 0%; Infection full: L5 6%.)
- 187 tests.

### 2026-11-05 Developer tools behind a code; unlock all Virulence levels
- Settings → DEVELOPER opens an on-screen keypad (works on APK and web without a keyboard); the code is `balance.debug.dev_password` (1289) and stays unlocked until the app closes. New toggle "All Virulence levels": every level in every mode selectable (`settings.dev_all_virulence`), records and achievements untouched; off restores real progress. 189 tests.

### 2026-11-05 The Lab + Abilities: design agreed (not started)
- Discussed with Yousuf and written up in ROADMAP "Next: the Lab + Abilities" (D-028, D-029): Genes from Virulence wins, 4 branches with forks and keystones, cheap gold respec, abilities (Stasis / Engulf / Cloak / Mitosis) with one equipped via an Abilities menu, replacing Strains. Target for players: full Lab + shop clears V7-8 easily, V9-10 decently. He'll start it in a new session.

### 2026-11-06 Evolution tiers bias level-up offers
- `World.offer_bias()` → `Upgrades.roll_offers(..., bias)`: a weapon's shop evolution tiers raise its offer weight ×(1 + 1.5 × share of tiers), its partner passive ×(1 + 0.75 × share) (`upgrades.evo_offer_bias` / `evo_partner_bias`). Equal tiers = equal odds. Sim V5 maxed shop, 24 runs seed 100, before → after: Classic p10/p50/p90 138/211/300 → 189/250/300, win 13% → 17%, L18 → L22; Infection 122/147/241 → 118/158/261, win 4% → 4%, L21 → L22. 254 tests.

### 2026-11-06 Kill feel: CC0 sounds, hit squash, crits, MEGA KILL
- Sounds from CC0 OpenGameArt recordings (Kenney's site blocks automated downloads): 6 squelch kill variants with a synth low pop, a deep thump under 6+ kills in a frame, a crunch on elite kills, a punch on crits, a dry tap for hits, a chunky explosion for MEGA KILL and the bomb pickup. Sources in `assets/raw/sfx_cc0/SOURCES.md`.
- Germs squash along their knockback, hit sparks fly along the shot, crit numbers are big and gold.
- MEGA KILL: 25 kills within 0.3 s → 0.7 s slow motion (×0.35), white + gold shockwave rings, boom, toast; 8 s cooldown. Bot: ~0-1 per run (fresh), ~5 (maxed shop).
- Render bench A/B with the squash on/off: 66-69 fps both (noise). 256 tests.

### 2026-11-06 Cosmetics v1 (D-038)
- `data/cosmetics.json` (24 items: 9 cell skins, 7 weapon styles, 8 pop styles; validated), `Cosmetics` (pure rules: unlocked/equipped/buy/look, retroactive challenge + prestige unlocks from `Profile.flat()`), Profile v7 (`cosmetics` = bought; equipped in `settings.cosmetics`; v6 saves load with defaults; merge keeps purchases from both copies).
- Drawing: `CosmeticArt` shared by the run (`WorldView.set_look`), the STYLE screen preview and swatches, and the menu hero. Skins: body/nucleus/cilia/glow + patterns (spots, stars, sparkle, bubbles, flame, glitch). Weapon styles recolour the 4 weapons (and their evolved look) and can swap bolt/orbit shapes (star, heart, diamond). Pop styles: particle shape (square/star/ring/coin/disc), colours, motion (gravity, drag, flutter, upward), splat, ring, flash and sound. New textures in `ShapeTextures` (star, square, heart, coin) and 5 synth pop sounds (`build_pop_sfx`, existing sounds byte-identical).
- STYLE tile on the menu (`StyleScreen`): live preview (your cell shooting germs that pop with the selected style and sound), tabs, item grid with price / challenge %, BUY (auto-equips) / EQUIP / progress bar. Results: "NEW STYLE" chips. Settings → Developer → "All cosmetics" On/Off. Analytics `cosmetic_buy`, `cosmetic_equip`.
- Render bench A/B (default vs Golden + Starlight + Fireworks): 66.5-69.9 vs 65.6-66.6 fps, +3-6 draw calls (noise level). Balance untouched (visual only). 269 tests.

### 2026-11-06 Cosmetics: more items + dash Trails
- 20 more items (44 total): skins Chrome (shine), Tiger (stripes), Rainbow (colour cycles); weapon styles Abyss, Neon (stars), Royal (gems, 6,000 gold); pops Squeaky, Slime, Shatter, Zap, Melody, Kaboom, each with its own new synth/CC0 sound (`pop_squeak/slime/glass/zap/chime/boom`, loudness matched to the squelch; older sounds byte-identical). **Melody** plays a pentatonic scale up and down: kill n of a streak = note n, so a streak is a tune and a break restarts it.
- New category **Trails** (dash): Afterimage (default), Sparkle, Bubble Stream, Flame, Hearts (1,000 dashes), Lightning (500 Lancers), Rainbow (V3), Comet (V7). Particles per second of dash, not per frame (same at 60/120 fps), own SpriteBatch (cap 120). The STYLE preview cell now drifts and dashes every 2.2 s so trails show.
- 272 tests (3 new: melody notes, trail emission rate, rainbow colour).

### 2026-11-07 New-player start: Patient Zero, staged unlocks, mode coaches (D-039)
- `data/onboarding.json` + `Tutorial` (scripted beats inside a World: start actions, repeating spawns, one condition or a timeout, prompt text/target/slow motion) + `Onboarding` (prologue rotation, score, medals, unlock rules, announcements, coaches, ad gating) + Profile v8 (`onboarding`; older saves that had played get everything unlocked).
- **Patient Zero:** first launch starts it with the title over the dish. 14 beats teach every core mechanic and end with an evolution, a ×100+ streak, Outbreak and a weakened Mother Cell. Bot: 104-110 s of game time, score ~1,030-1,190 (Silver); medals 500/900/1,300; the Gold medal unlocks the new **Prototype** skin. Replays rotate the showcased evolution (Storm → Wall → Fever → Neural) and the elite affix.
- **Staged menu:** locked mode cards and tiles show what opens them; unlock popups (NICE!) once each, NEW badges until opened; the Virulence row appears after the first win; Style comes with a free pick; Patient Zero button with best medal. New players start in Classic.
- **Coaches:** Infection (loop to claim, erosion), Swarm (allies, order fan with slow motion), Nucleus (defend, pad pointer, build). Shared text hints are skipped once the prologue has taught them.
- No reroll/double-gold/between-run ads in the first 3 runs. Settings → Developer → "Replay new-player start".
- Fixes found on the way: a refused damage number (effects list full) was still registered and crashed the next merge; the chest reels touched freed cards if closed mid-spin.
- 290 tests (18 new: the bot finishes the prologue with an evolution and a boss kill, can't die, rotation, forced offers, score/medals, unlock rules, announcements, free pick, coaches finish in their modes, veteran saves, merge).
- Fix (Yousuf: unlock text cut off bottom-right): the locked-tile/mode banner was anchored wrongly; now a full-width panel over the hero cell's space (follows the menu on any screen shape), one at a time; clearer wording ("Play 2 more runs to unlock", "Win a run (it earns Genes) to unlock", cards "3 more runs or a win").

### 2026-11-08 New-player start: fewer screens (Yousuf: "it needs to be seamless", picked "fewer screens only")
- Unlock popups removed: new unlocks show as a banner over the hero area that fades by itself ("UNLOCKED: Style, Infection"), plus NEW badges on the mode card or tile until opened (selecting the mode or starting a run in it clears it). The old static "NEW" tags in modes.json are gone (the badge is real now).
- Build paths are taught on the level-up cards: a short lavender line per card from `onboarding.card_hints` ("Dash build: your dash becomes a weapon", "Tank builds: wade through crowds", ...), in Patient Zero and a player's first 15 real runs (`card_hint_runs`); hidden when the card shows an evolution hint.
- Patient Zero basics are quicker (move beat 150 px / 5 s max, shorter text); the grow beat now says "Pick upgrades that work together".
- 291 tests.

### 2026-11-08 Main menu redesign (Yousuf: "cluttered, low quality"; "why does the whole menu fade every time I switch Virulence")
- The fade: changing Virulence or tapping a mode card rebuilt the whole menu, replaying its entrance animation. Now the mode area is rebuilt in place (`_build_mode_panel`), nothing else moves.
- New layout: settings gear (top-left) + gold (top-right), title, hero cell, **one big mode card** (icon, name, one line, best record / V cleared, NEW chip) with arrows and swipe, a compact Virulence pill (- VIRULENCE N +, one info line), page dots, PLAY (shows LOCKED on a locked page), and 4 tiles (Upgrades, Lab, Style, Profile). Locked modes and Patient Zero (medal + best score) are carousel pages, so the old 4-card row, the Patient Zero button and the settings tile are gone.
- Fix: saves from before v8 (`onboarding.all`) no longer get an "UNLOCKED: everything" banner.
- Mode picker: tapping the mode card (a tap, not a swipe) opens a clean GAME MODE list (every mode + Patient Zero; selected one marked; locked ones dim with what opens them); picking one closes it and slides that mode onto the card.

### 2026-11-08 Skill moves (D-041): bot sims, seeds 600/700/800 × 8 per mode (win %, level p50, time p50 s)
- Before → after (all moves on): Classic win 0/0/0 → 0/13/0, level 7-11 → 8-16; **Infection 0/0/0 → 50/38/63**, level 15-19 → 27-34, t50 148-201 → 248-300; Swarm 0/0/0 → 25/13/13, level 7-12 → 13-18; Nucleus 63/13/13 → 63/75/25.
- Turning one move off at a time (Infection): no Perfect Loop 38/63/63, no Perfect Dodge 38/63/75, no Overdrive 38/25/63, **no streak power 0/0/0** (level 16-21). Classic without Perfect Dodge ≈ the same as with it. So streak power is the whole jump: late-run kills are nearly continuous (bot streak p50 344-569 in Infection), so it acted as a permanent +80-120% damage buff.
- Option `skill.streak_power_breaks_on_hit` (a hit resets the power, the streak goes on; off by default, pending Yousuf): Classic 0/0/0 (level 8-12), Infection 0/0/0 (level 17-22, t50 168-222), Swarm 13/25/13, Nucleus 50/75/13.
- `balance_sim --set` now reaches list entries (numeric keys) and takes true/false.

### 2026-11-09 Skill moves tuned (Yousuf)
- A hit resets streak power (`streak_power_breaks_on_hit` true; the streak itself goes on). Overdrive speed ×2.6 → ×2.0 (so you can aim through specific germs). Perfect Loop now only gives ×2 claim XP (no wipe of the inside).
- Simple teaching: one-time tips (hints.json, `"skill": true`, shown even after the prologue): first dash → Perfect Dodge; first Perfect Dodge → Overdrive; first streak power → "without getting hit"; Infection first claim → Perfect Loop; trail starts flashing (new `trail_red` event) → Clutch Claim. Patient Zero lines: "DASH right before it hits!", "Dash 4x fast for OVERDRIVE!".
- Sims, seeds 600/700/800 × 8 (original, before any skill moves → now): Classic win 0/0/0 → 0/0/0, p10 103-162 → 69-172, p50 140-202 → 201-247, p90 190-248 → 243-263, level 7-11 → 8-11; Infection 0/0/0 → 25/13/13, p50 148-201 → 173-239, level 15-19 → 18-26; Swarm 0/0/0 → 25/25/13, p50 137-140 → 163-234, level 7-12 → 9-14; Nucleus 63/13/13 → 50/63/13, level 9-14 → 10-15. 304 tests.

### 2026-11-09 M3 step 1: release-ready build
- `store.yml` + preset "Android Store" → AAB (Gradle, target API 36 from Godot 4.7.2's template, min 24), Auto Backup on, 16 KB alignment check, `store` feature strips dev tools/perf readout/invincibility (`GameData.apply_store_build`). The test APK workflow is unchanged.
- Android Back no longer quits (`config/quit_on_go_back=false`): pause in a run, Later on the picker, close the chest, sub-screen → menu (Abilities → Lab), "QUIT?" confirm on the menu.
- Run gold and the double-gold bonus are credited and saved when results open (the coin fly-in is display only), so an ad or a killed app can't lose them.
- Saves: an unreadable main file is copied to `profile.corrupt` and never copied over the backup; a save from a newer version is copied to `profile.newer` first.
- Frame rate defaults to 60 (Settings still offers Max and 30).
- 306 tests.

### 2026-11-09 M3 step 2: AdMob with consent (test ads)
- Poing Studios AdMob v5.1.0 installed (5.2 isn't released; v5.1.0 ships a build for Godot 4.7.2). Its Android AARs are committed so CI never downloads; the Google Mobile Ads SDK comes from Maven via Gradle.
- `AdmobBackend` behind `Ads`: UMP consent → SDK init → rewarded + interstitial kept loaded (retry 5/15/45/120 s), reward only on `on_user_earned_reward`, audio muted while an ad shows, `ad_paid` analytics (value micros + currency).
- Settings → "Privacy options (ads)" when required. Menu "+75" ad chip (3/day, after 3 runs, only when an ad is ready).
- Test APK switched to the Gradle build (ads included). Store build injects real AdMob IDs from secrets when they exist.
- Web export unchanged (stub ads; plugin art/C#/mocks/iOS excluded). 307 tests.

### 2026-11-14 Polish pass A (while Play Console verification runs)
- Checked his report "a second dash stops the decoy": it doesn't (headless probe: same position, burst on time; the decoy's own 6 s cooldown means a second dash can't replace it). The real problem: the decoy was never drawn. `WorldView._draw_decoy`: a see-through copy of the cell with a fuse ring closing from the burst radius to the cell, blinking faster before the pop.
- First level-up of a session hung 1-2 s on his APK (first draw of new font sizes/outlines and GPU state). `Main._warm_up_ui()` at the first run start builds the level-up/chest widgets (a card per kind, titles, chips, text button, every glyph at each size) on a CanvasLayer under the dish for 3 frames (a near-transparent copy on top showed faintly; fully transparent items aren't drawn). xvfb probe: the first open's extra frame cost is gone; the cost moves to the run's first frame (dt is clamped, nothing moves). Needs his phone to confirm.
- Tutorial findings for pass B (probe of Patient Zero with a delayed-reaction player): the dash prompt + slow-mo start on a fixed 1.3 s timer while the Lancer is ~220 px away and not attacking (no Perfect Dodge threat during the prompt), then the beat's bomb clears the screen; slow-mo snaps to ×0.22; prompt text cuts off instantly; long stretches with no prompt (the elite took ~45 s game time with its text gone after 4 s). 307 tests.

### 2026-11-14 Polish pass B: tutorial (D-044)
- Tap beats pause instead of slow-mo: `pause_after_s` (the prompt pops first, then the run stands still; `Tutorial.paused()/poll()`, Main skips `World.step` and only polls). Used by UPGRADE, OUTBREAK and the Swarm orders coach.
- UPGRADE on the first level-up: new `gems` beat ("Collect the gems they drop to level up") ends on the `banked` condition, so level 2 is the one you are asked to spend (it was 3-4: early levels were banked silently).
- Dash timed to a real threat: the tutorial Lancer spawns with `hp_mult` 5 (it used to melt or sit far away), the `lancer` beat ends on the new `lunge` condition (`World.lancer_lunging()`: a dash germ winding up/lunging within 380 px), then "DASH NOW!"; if missed it pauses with the pointer after 2 s, never while the dash recharges. No more screen-clearing bomb after the dash; a "Dashing makes you briefly untouchable" beat follows. Probe: DASH NOW shows 0.6-1.0 s after the Lancer appears; the simulated player landed 2-3 Perfect Dodges.
- HUD: `elite` target (ring on the elite or an edge arrow; shared `_point_world` with Nucleus pads); the UPGRADE pointer only shows when a level is banked; coach text fades up when it disappears (a new line replaces the old one outright); the pop is a scale transform, not a new font size per frame (each size rasterised new glyphs: a hitch on phones at every prompt).
- Texts: "Surrounded! DASH through them" (was an Overdrive tip), "Tap UPGRADE: pick cards that work together". Prologue ~2:10 real time for the simulated player. 311 tests (4 new in `test_onboarding.gd`).

### 2026-11-14 Performance pass (docs/PERF_PLAN.md §5)
- Animated HUD text at fixed base sizes (`_stext`), baked HUD top panel (`BakedLayer`), Settings → Graphics Sharp/Fast (Fast default on web, only when the window exceeds 720×1280), leaner view loops (packed-array locals, off-screen culling, merged elite passes), web-only visual caps (`balance.web`). Benchmark draw calls 173 → ~90, HUD CPU 0.74 → 0.46 ms desktop; same look (screenshots compared at 1× and 1.5×). No gameplay change (sims untouched). 312 tests.

### 2026-11-15 Shop additions, daily missions, NEXT goals, Side Effects (D-045)
- **Pandemic Strain** (shop, Outbreak): 5 tiers 600/1000/1600/2400/3500 merging `balance.outbreak.shop_tiers` (6.5 s + x1.4 dmg; weapons x1.85 + 260-kill meter; x1.55 dmg + 65% less damage taken; 8 s + weapons x2.1; x1.75 dmg + Plague Trail). +4 tiers on max HP (to +120), damage resist (to 20%), weapon speed (to 30%), move speed (to 30%). Full shop ~59.9k gold.
- Sim, maxed account, Virulence 4, 24 runs, seed 600, before → after: Classic win 54% → 79% (time p10 176 → 200 s, p50 300, level_p50 37 → 44); Infection 79% → 100% (p10 239 → 300, level 45 → 46); Swarm 67% → 79% (p10 198 → 164, level 34 → 35); Nucleus 50% → 58% (level 23 → 22). Fresh accounts unchanged.
- **Daily missions**: 17-mission pool, 3/day by tier (60/100/160 gold + 100 for all three), menu pill + page, results chips. **NEXT** card on results. **Side Effects**: 6 cards (Glass Membrane, Fever Metabolism, Gold Rush, Hunger, Rapid Division, Hyperflagella; tuned 2026-11-15: Glass +30% dmg, Gold Rush +50% gold, Hunger +40% XP / -50% pickup), 25% chance per level-up from level 6, max 2 per run. No-upgrade sims byte-identical in all 4 modes. 322 tests.

### 2026-11-15 Genes fix + Infection/Nucleus harder
- Bug (Yousuf): the per-minute Genes (V3+) were meant only as a consolation for a loss, but every win also got them (+5 per V3+ clear on top of the clear reward). `Profile.record_run` now pays a win its clear only, a loss its minutes only. Test `test_wins_get_no_minute_genes`. This was a big part of the fast V10 climb in ECONOMY_REPORT (Lab too fast).
- Infection: `damage_taken_mult` 2.0 (same as Swarm). Nucleus: `enemy_hp_mult` 1.2 (like Classic). Sims not re-run (Yousuf: no lengthy runs unless asked); re-run economy_sim/campaign_sim when he asks.

### 2026-11-15 Symptoms readable, Side Effects in the build screen, Infection/Classic tweaks
- Symptoms: warning 2.5 → 4 s; a big banner for the whole warning ("FEVER IN 3" + what it does), then a card under the top panel with name, what it does, a time bar and seconds left (`HudOverlay._draw_symptom`, one colour per event). In the dish: Fever turns germs orange and gives you a hot aura, Swarm Burst draws a red ring where they'll come in, Nutrient Bloom a green ring blooming outward, Antibiotics the beam. The fading toast is gone; a sound marks the start.
- BuildScreen lists Side Effects taken (name, power, drawback).
- Infection: spitter (shooter) spawn weight 3 → 3.75 via the new per-mode `spawn_weights` in modes.json (`GameData.apply_mode`, validated). Classic gold ×2.0 → ×1.85. Sims not re-run (Yousuf: no lengthy runs unless asked). 326 tests.

### 2026-11-15 Economy re-run (after the Genes fix and mode tweaks)
- Same study as before (economy_sim seed 700, 12 runs/cell; campaign_sim seed 1, 150 runs max), results at the top of `docs/ECONOMY_REPORT.md` with before → after tables. Shop-only clears (cheapest buyer, full shop): Classic V5 → V5, Infection V6 → V5 (40k: V5 → V2), Swarm V5 → V4, Nucleus V5 → V4. Fresh account V10: Classic run 67 → 74, Swarm 72 → 106, Infection and Nucleus not within 150 runs (V7 / V9). Infection is the big mover; suggested lever if it feels too hard: damage ×2.0 → ×1.6.

### 2026-11-15 CrazyGames build, step A1 (export + cleanup)
- Yousuf: launch on CrazyGames in parallel with the Play Store (plan: `docs/CRAZYGAMES_PLAN.md`; name stays Petri Panic, the dish widens for landscape later, a skip button for the tutorial). **Other builds are unchanged**: everything is behind the custom feature `crazygames`, which only the new export preset "CrazyGames" carries (checked by `test_crazygames_preset_is_separate`).
- Preset "CrazyGames" (web, no threads, output `build/crazygames/`): its HTML head also stops Space/arrows/PageUp/Down/wheel from scrolling the portal page, blocks the right-click menu and text selection. `tools/crazygames_build.sh` → `build/crazygames.zip` (~15.6 MB); `.github/workflows/crazygames.yml` (manual) uploads the same as an artifact.
- `GameData.apply_crazygames_build`: debug flags forced off (like the store build). `Ads`: `NoAdBackend` on this build (nothing ever ready: revive, double gold, reroll, the "+75" chip and the interstitial all hide; Basic Launch allows no ads). Esc no longer closes the Swarm order fan there (CrazyGames reserves Esc).
- **SKIP TUTORIAL** (top right, under pause) during a first Patient Zero after `balance.crazygames.prologue_skip_after_s` (6 s): same as Pause → Quit to menu (counts as skipped, unlocks Classic + shop).
- Checked in Chromium (Playwright): CrazyGames build boots with ad backend "none", no perf readout, skip button visible at 0:09 and lands on the menu with no ad chip; the itch Web export still uses the stub ads, has no skip button and keeps the perf readout. 329 tests.

### 2026-11-16 CrazyGames build, step A2 prototype (landscape)
- Main branch `claude/bold-brown-h48pfg` fast-forwarded to include the CrazyGames work; work continues there.
- CrazyGames build only (`Main._apply_orientation`, on start and every resize): in a window wider than tall the canvas becomes `balance.crazygames.landscape_ui_height` tall (base size h×h, `expand`), screens keep their centred 720 column, and `WorldView.base_zoom` keeps the portrait view's diagonal of dish on screen (16:9 shows ~1280×720 world units), so germs still spawn off-screen and balance is unchanged. Before this the camera showed ~2276×1280 units (tiny germs, spawns visible at the sides). Graphics Fast only applies in landscape when it really draws fewer pixels.
- Screenshots at 1280×720 (Playwright): height 1280 = every screen fits, text ×0.56 (card details ~10-11 px); height 960 = text ×0.75 and much more readable, but the menu touches the top/bottom edges and tall screens would need fitting. Left at 1280 pending Yousuf's pick.
- Yousuf picked the bigger text: `landscape_ui_height` 960 (text ×0.75 at a 1280×720 frame). Fitting: `UiKit.trim` (= 1280 − canvas height in landscape, else 0) and `UiKit.tall(h, share)` shorten the scrolling lists (shop, Lab, abilities, profile, BUILD, Style preview + grid) and the menu hero spacer; the menu drops its subtitle in landscape; `Main._fit_overlays` (CrazyGames build, every frame) shrinks any overlay column still taller than the canvas around the screen's middle (Settings ×0.83). The coach line sits at 36% of the height in landscape (500 px in portrait as before). Profile says "saved in this browser" instead of naming Play Games on that build.
- `GameData.is_crazygames()`: the feature, or the user argument `-- --crazygames` (desktop playtests from the editor and `tools/ui/ui_shots.gd`, which screenshots every screen and prints each column's height vs the canvas: `xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1280x720 -s res://tools/ui/ui_shots.gd -- --crazygames --out DIR`). All 14 screens fit at 1706×960. 329 tests.

### 2026-11-16 CrazyGames: more dish, key labels, desktop hover (Yousuf's PC playtest)
- "Extremely zoomed in": landscape now shows `crazygames.landscape_view_height` 960 world units top to bottom (1707×960 on 16:9, ~1.8× the area of the first try's 1280×720), capped so the view's corners stay inside the spawn ring. Landscape runs merge `crazygames.landscape` into their own balance (`Main._landscape_run`): spawns 760-860 → 1000-1100, despawn 1300 → 1600. Sim (bot, Virulence 1, before → after): Classic 24 runs seed 600: time p10/p50/p90 138/202/260 → 138/224/281, win 0% → 8%, level_p50 9 → 10; Infection 48 runs seed 900: 42/133/300 → 90/145/242, win 13% → 6%, level_p50 15 → 15 (noise either way). Portrait (phones, other builds) unchanged.
- Key labels: `HudOverlay.show_keys` (landscape) draws key chips (SPACE, E, Q, R, 1-3, B) and a hover ring on the HUD buttons, "P" under pause (P pauses on this build), pointing-hand cursor over them. Tutorial/coach/hint lines swap to key wording from `crazygames.desktop_text` (`Main._desk`; a test checks every line still exists).
- Hover: `UiKit.hover_feedback` (grow 1.5-6% by size + brighten via self_modulate, hand cursor) on every Button created while `UiKit.hover` is on (CrazyGames build with a real mouse: `matchMedia('(hover: hover) and (pointer: fine)')`; `is_touchscreen_available()` is true on desktop because of mouse-to-touch emulation), plus the menu's mode card; press feedback springs back to the hover size. 330 tests.

### 2026-11-17 CrazyGames: checks + store footage
- 144 Hz check: `tests/test_frame_rate.gd` (movement, chasing, weapon damage per second, dash distance, gem pickup the same at 60 and 144 Hz). A whole bot run diverges between rates (different RNG paths), so it isn't a usable test. `tests/run_tests.gd` now reports a test file that doesn't load instead of hanging. 335 tests.
- Render bench at 1920×1080 landscape: CPU per frame about the same as portrait (sim 0.83, view 0.90, hud 0.48 ms); the lower fps under xvfb is the software renderer filling 2.25× the pixels.
- Footage tools (`tools/footage/`): `showcase.gd` plays scripted shots of the real game at a fixed 60 fps (bot or scripted path, invincible, part-upgraded shop, Virulence 3-4) and saves frames; shots horde, outbreak (a ring of germs closes in → MEGA KILL → OUTBREAK gilds them), evolution (chest → Cytotoxic Storm), dash (Perfect Dodge + Overdrive, comet trail + galaxy skin), swarm, infection (scripted loop → Clutch claim), boss, nucleus, cover (no HUD, zoomed, no damage numbers). Main got a single hook, `autopilot` (unset in the game). `edit.py` encodes clips and cuts trailers (opens on the cover, short crossfades); `cover.py` puts the Lilita One title on a frame. Deliverables in `build/store_kit/` (gitignored): 3 covers, a 19.2 s 16:9 trailer and a 17.2 s 2:3 trailer (60 fps, silent, ~34 MB), plus every raw clip in `clips/`. Page text: `docs/CRAZYGAMES_SUBMISSION.md`.

### 2026-11-17 Play Store listing kit + launch cleanup
- **App icon** (`tools/build_icon.py` → `assets/processed/icon/`): the white cell (rounded cilia, cyan nucleus) on the dish with germs; 512 full-bleed (project icon + Play hi-res), 192 legacy and adaptive foreground/background/monochrome, wired into both Android presets (`launcher_icons/*`). Old `icon.svg` kept.
- **Listing art** (`tools/build_store_art.py`, outputs in `build/store_kit/play/`, gitignored): 6 captioned 1080x1920 screenshots from portrait renders (`showcase.gd --resolution 1080x1920`) and the 1024x500 feature graphic. Text + console-form answers: `docs/PLAY_LISTING.md`.
- **versionCode**: `tools/version_code.sh apk|store` (2 x seconds since 2026-01-01 UTC; even for the test APK, odd for the store AAB, so the two builds a v* tag starts never share a code) in android.yml and store.yml: one rising number for APK and AAB (was the per-workflow run number, then minutes). Older builds still update. **Privacy guards:** pages.yml refuses to deploy while `site/privacy.html` has the `CONTACT_EMAIL` placeholder; store.yml checks the live `links.privacy_url` (error for an upload-key build, warning otherwise), android.yml warns.
- **Privacy policy**: `site/privacy.html` (AdMob/UMP, local saves, 13+, no analytics yet), copied into the Pages deploy (`pages.yml`) → `https://yousufkamran222-code.github.io/survivor-lite/privacy.html` once Yousuf fills `CONTACT_EMAIL` and runs the workflow. Settings shows "Privacy policy" (`balance.links.privacy_url`, `OS.shell_open`), hidden on the CrazyGames build.
- Profile no longer says "Play Games sync coming soon" ("saved on this device" / "in this browser"). There is no leaderboard UI; achievements are local and work. 335 tests.

### 2026-11-26 CrazyGames submission
- Played the CrazyGames export in Chromium (1280x720 desktop + Pixel 7 portrait): Patient Zero, SKIP TUTORIAL, menu, Classic run, level-up, results all fine; no console errors. Fixed: level-up stat arrow `→` drew a missing-glyph box on web (no system-font fallback; now `»`, new `test_text_glyphs_exist_in_fonts`), and the pause "P" key chip showed on portrait phones. 336 tests. Zip `42cd048` uploaded by Yousuf.
- Portal: 44.1 MB counted (no SDK = total uncompressed size) → under the 50 MB limit, but not eligible for the mobile homepage (< 20 MB). Compressed it is ~15 MB. Agreed: minimal SDK later (`docs/CRAZYGAMES_PLAN.md` A6), not started.

### 2026-11-27 CrazyGames rejected → Phase Q quality pass (branch `crazygames1`)
- QA rejected the build ("overall quality"). First-minute audit of the export at 1280x720 / 1920x1080 → `docs/CRAZYGAMES_PLAN.md` Phase Q (Q1-Q7). Work on branch `crazygames1`.
- Q1+Q2 (+ prologue part of Q3, Q5 hurt label): `balance.crazygames.prologue` = `overrides` (hp_floor 0.35 > lowhp_frac 0.3, damage taken ×0.5, regen 2/s), `waves_overrides` (budget curve ×2 early), `beats` merged by id (`fire`/`gems`/`dodged` silent, more germs in move/fire/gems), `hide_hurt_label`. `GameData.apply_prologue(d, extra)` / `GameData.prologue_beats(d, extra)`; Main passes the block only when `crazygames`. Note: more germs = more kills, so medals come a bit easier on this build. Test `test_crazygames_prologue` (bot still finishes it). 337 tests pass.
- Q3: landscape spawns on a box just outside the view (`perf.spawn_box_x/_y` = 1000/540 in `crazygames.landscape.perf`, `World._box_spawn_point`; rings follow it, `_ring_offset`), so germs reach the top/bottom of a 16:9 view in ~1 s instead of ~6 s. 0/absent = the old circle (every other build). Sim in CRAZYGAMES_PLAN Phase Q. Test `test_spawn_box`. 338 tests pass.
- Q4: level-up picker keys 1-4 (and numpad) press that card in **every build** (`Main._levelup_key`, same path as a click: input delay + double-pick guard apply); on the CrazyGames desktop layout the cards get key badges (`_key_chip`), "Later (keep N)" reads "Pick later (E)" and E/Tab closes the picker. Bug fix, every build: the coach line is cleared when any overlay opens (`_set_screen`), so it no longer shows beside the cards.
- Q5: desktop move hint = W A S D keycaps lighting in turn (CrazyGames landscape) instead of the touch ghost; tagline `crazygames.tagline` on the run title card and menu ("You are the infection." elsewhere); no "what hit you" name in the CrazyGames prologue. `landscape_ui_height` stays 960 (840 tested: LEVEL UP! title hits the HUD panel; menu/modes/results/settings shrink to fit).
- Q6: `balance.crazygames.presentation` (juice only) merged by `GameData.apply_crazygames_build` on this build: bolts drawn ×1.4 (`juice.bullet_scale`, new, 1.0 elsewhere; hit radius unchanged), bigger kill flash, 12 burst particles, faster burst. Sims never apply it.
- Q7: rebuilt the export and re-ran the capture (results in CRAZYGAMES_PLAN Phase Q). It found two more: chest CONTINUE had no key (now Space/Enter/E in any build, "CONTINUE (SPACE)" on desktop) and the elite toast overlapping the coach line (CrazyGames elite beat silent). 338 tests pass. **Waiting on Yousuf's playtest of the new zip.**
- Later 2026-11-27: Phase R planned (bigger overhaul before resubmitting, `docs/CRAZYGAMES_PLAN.md`): R0 outside playtests + CrazyGames' reply, R1 art overhaul, R2 desktop scale, R3 landscape menus, R4 hot start, R5 feel/sound, R6 web perf, R7 mouse-only key hints, R8 covers + resubmit. Waiting on his decisions.
- Phase R decisions (Yousuf): overhaul CrazyGames-only behind one toggle, no playtests until the end, Play launch waits for CrazyGames approval. Built: the toggle `balance.overhaul` (`all_builds` false; `tagline`, `presentation`, `prologue` moved from `crazygames`), `GameData.overhaul_on` / `apply_overhaul`, `Main.overhaul`; R7 `hud.show_keys = landscape and UiKit.hover`. Test `test_overhaul_toggle`. 339 tests pass. Next: R0b + R1.
- R0b + R1 (dark-field art): reference from CrazyGames "New" (Swarm Overload = the genre bar: coherent neon on dark). New generated art in `assets/processed/overhaul/` (`build_assets.py --overhaul`), `balance.overhaul.art/enemy_colors/presentation.palette`, SpriteBatch atlas rows, additive batches; render bench unchanged (~81 draw calls). All builds: the floor tiles on its own node (repeat on the whole view drew small textures shifted). Open: a teal square during Overdrive (R5). Details: CRAZYGAMES_PLAN Phase R.
- R2: desktop camera closer: `crazygames.landscape_view_height` 960 → 820, `spawn_box_y` 540 → 470; landscape sim within noise (CRAZYGAMES_PLAN Phase R).
- R4: hot start (overhaul, first launch): `balance.overhaul.hot_start` beats (~60-100 s, evolution + Outbreak, no boss) instead of Patient Zero, results → PLAY CLASSIC. Checked in the real export (Playwright: fresh save → hot start → PLAY CLASSIC → Classic run). 341 tests.
- R3: desktop menus (`Main._two_columns`: main menu, results, prologue/hot-start results), 5-column shop/Style grids (`UiKit.wide`), width-aware `_fit_overlays`, dark-field menu background with the overhaul (`MenuBackground.setup(..., dark_field)`, hero follows its slot). 341 tests. Docs updated for a fresh session: next is R5 (CRAZYGAMES_PLAN "Remaining Phase R steps").
- R5: the "teal square" found and fixed (all builds: the big level-up-shove flash drawn from a 32 px disc that touched its texture border → `ShapeTextures.disc()` now fades inside its square, the view's disc is 64 px). Weapon spectacle on the dark slide (`balance.overhaul.weapon_fx`: comet bolts, orbit track + halos, nova shock fill, glowing chain arcs; evolved clearly bigger). Level-up/evolution stings already existed. 343 tests. Next: R6.
- R6: web performance measured, overhaul vs pre-overhaul (desktop bench, Chromium web export, first-launch hitches, hiDPI): no CPU/draw-call/hitch regression, Fast already handles hiDPI; web Sfx calls ~0.4 ms each (left alone, ~0.1 ms/frame at 60 fps). Nothing changed in the game. Real fps from Yousuf at the end (F9 on the menu). Next: R8.
- R8 (Claude's part): all footage re-rendered with the overhaul; new covers (3) + landscape/portrait trailers (~20 s, specs in `tools/footage/trailer_*.json`, `edit.py` `crf`); export presets exclude `build/*` (store PNGs were being packed into the game); `build/crazygames.zip` rebuilt. **Waiting on Yousuf:** playtest + F9 benchmark lines, outside players, CrazyGames' reply, then upload the new version.

### 2026-11-28 His playtest of the Phase S zip → 3 fixes
His notes: (1) the lightning (Neural Storm) is noticeable but lacks weight; (2) he doesn't like how Pulse Bolt / Cytotoxic Storm shoot out of the cell (a fan of beaded comets, worst once evolved); (3) the Style screen preview used the pre-overhaul art. Done:
- **Lightning weight** (overhaul, `balance.overhaul.weapon_fx.neural`): thicker/brighter bolts, a white flash on the strike (`flash_s`), a shock ring at every germ hit, camera shake + punch, a 35 ms hitstop and a low thump under the crackle (Main). He liked it a lot; his worry that the freeze would stutter at high weapon speed (a storm every ~0.4-0.5 s with haste + Outbreak + Mitosis) → the freeze is rate-limited to once per `hitstop_gap_s` (2 s) of run time and skipped during an Outbreak; flash, rings, shake and thump stay on every storm.
- **Bolts** (all builds): first tried two launch pods firing in turn; **he disliked it** ("takes away from my player character", looks weird) and only wanted the bolts not to appear inside the cell. Final: the old fan, all at once, but each bolt starts **at the membrane** (`balance.bolt_rim` 1.0 × cell radius, `World._update_weapons`). Overhaul look kept: evolved bolts slimmer with a smooth streak (`tail_gap_evo`), tail/glow grow as a bolt flies (`fade_in_s`), so nothing is drawn over the cell. Also dropped: one target per bolt (Infection bot 4% → 31% wins). Bot sim, 48 runs/mode, seed 100, before → after: Classic win 4% → 4% (time p10/p50/p90 136/211/255 → 125/205/263, level p50 10 → 11); Infection 4% → 2% (85/131/237 → 84/143/241, 15 → 15); Swarm 21% → 23% (117/154/300 → 66/168/300, 12 → 13); Nucleus 27% → 21% (138/203/364 → 138/194/362, 11 → 9): noise. Two tests that only passed by luck were fixed: the Antibiotics test tracked germ id 0 (never exists) and passed only when a bolt killed the germ (now no weapons, no spawns, the player can't die before the beam passes); the tutorial Lancer spawned 40 px outside its lunge range and bolt knockback could stop it lunging in time, so DASH NOW showed with no lunge (Patient Zero and the hot start now spawn it at 300 = its lunge range). BalanceBot walks to a chest from anywhere during a scripted opening (the pointer shows it); normal sims unchanged. `tests/test_bolt_rim.gd`.
- **Style screen** (overhaul): the preview uses the slide floor, the rim-lit cell and the overhaul germs (shape per type, overhaul colours from Main's data) and glowing bolts; the skin swatches use the in-game cell (`StyleScreen.darkfield/enemy_defs`).

### 2026-11-28 S8: Phase S checked + kit
- Same fixed fight as S1: our code 2.09 → 2.16 ms/frame (noise), draw calls 81 (cheats off), zip 16.6 → ~13 MB. key_walk 0 failures, both layouts. Zip rebuilt for his playtest. **Phase S complete.** Next: his playtest notes; then cheats off + resubmit (`docs/CRAZYGAMES_SUBMISSION.md` "Resubmitting").

### 2026-11-28 S7: every screen by keyboard
- Enter on a fresh screen = its main button; mode card + carousel by keys; row wrap in grids; level-up/chest/BUILD by keys; `tools/ui/key_walk.gd` walks 17 screens (0 failures, landscape + portrait). Details: CRAZYGAMES_PLAN "S7 done". 355 tests. Next: S8 (check + kit).

### 2026-11-28 S6: keyboard menus (foundation)
- `KeyNav` (`scripts/ui/key_nav.gd`): arrows/WASD move a sliding glow ring between the buttons of the topmost screen/popup, Enter/Space press, Backspace (Esc off CrazyGames) back; shows only after a key, hides on mouse/touch; every build. Details: CRAZYGAMES_PLAN "S6 done". Tests 354 (`tests/test_key_nav.gd`). Next: S7 (every screen: shop/Style grids, Lab, carousel/Virulence, level-up/chest/BUILD by arrows, a walk-every-screen test).

### 2026-11-28 Temporary cheat menu (CrazyGames build, branch `crazygames1`)
- He asked for a cheat menu to test everything quickly. `balance.crazygames.cheats` (true for now, **false before upload**) → CHEATS button bottom-left, F2 or ` (run paused while open; also in the pause menu). Run: god mode, damage ×10 / one-hit, XP ×5/×20, heal, fill meters, collect XP, +1/+5/+10 levels, max owned, chests, evolve each / all, +1 level of any card, kill all, boss, elites (each affix), germ packs, pickups, the 4 Symptoms at any Virulence, Nucleus biomass / skip wave, game speed ×0.5/×2/×4, stop spawns, time skips (missed scripted spawns dropped, the Mother Cell kept), win / die. Account: gold, Genes, max/refund shop, unlock every mode, all Virulence, all cosmetics, replay new-player start, FPS. Logic `scripts/core/cheats.gd` (+ `tests/test_cheats.gd`: all toggles off = byte-identical runs), UI `scripts/ui/cheat_menu.gd`; World hooks `cheat_god` / `cheat_dmg` / `cheat_no_spawn`. 351 tests.

### 2026-11-28 Phase S (after his first overhaul playtest; branch `crazygames1`)
- His notes: better than the old build, needs more: lighter to run without losing looks; Fever Spike and Neural Storm don't read like Cytotoxic Storm / Immune Wall (VFX + SFX only, no balance); arrow keys must drive every menu. Plan: `docs/CRAZYGAMES_PLAN.md` Phase S (S1-S8).
- S1: measured (`tools/sim/bench_cost.gd`: identical fight via `--fixed-fps`, fill per layer, sounds/s; `Sfx.plays`). Fill ~1.5× screen (not a problem); our code ~2.2 ms/frame; the stock web engine 39.5 MB.
- S2: slim web engine (`tools/web_engine/`: Godot 4.7.2 built without 3D/physics/net etc.; presets Web + CrazyGames): wasm 39.5 → 25.4 MB (6.4 MB gzipped), zip 16.6 → 12.9 MB, half the JS heap; HUD key chips on a cached layer. (The itch build was pushed from this branch after S2, against the handoff's rule; it shows no overhaul there but uses the slim engine.)
- S3: Fever Spike (heat fronts, inhale, white-hot second pulse, embers, hot germs; sounds `fever`/`fever2`). S4: Neural Storm (jagged crackling bolts that linger, staggered forks, hit flashes, crackling germs, static aura; sound `neural`). S5: own sounds for Storm (`storm`) and Wall (`wall`), per-weapon kill marks, the reveal shows the new effect; `hit`/`kill`/`nova`/`chain` events carry presentation fields (`src`, `pulse`, `uids`, `fork`). Bot sim byte-identical throughout. 346 tests. `build/crazygames.zip` rebuilt for his playtest. Next: S6 (keyboard menus).

### 2026-12-01 crazygamesv3 W1: late-game performance (branch `crazygamesv3`)
- His note: frames drop late in a run with stacked evolutions (worse since the new weapons), on phone and laptop; the laptop heats up.
- Late-game benchmark (`Benchmark.LATE`, Shift+F9 / LATE-GAME TEST, `bench_cost.gd --late classic|new --quality N`): ~1.6× the old benchmark (our code 4.2 vs 2.6 ms native); Cytotoxic Storm comets, evolved-weapon effects and ~90 sounds/s are the cost. Frame rate already defaults to 60.
- Auto quality (`AutoQuality`, `balance.perf.auto_quality`, Settings → Graphics): 3 tiers, presentation only; tier 2 = our code −18% (view −26%). Numbers and screenshots in `docs/CRAZYGAMESV3_PLAN.md` "W1 done".

### 2026-12-01 crazygamesv3 W2: desktop menu hub + Mode Select
- Landscape + overhaul only: left column of big buttons (PLAY shows mode + Virulence), hero cell with the equipped weapons orbiting, top bar DAILY / Genes / gold; PLAY opens Mode Select (`ModeSelect`: mode cards side by side, 10 Virulence level buttons, START). Phone menu unchanged. Details: `docs/CRAZYGAMESV3_PLAN.md` "W2 done".

### 2026-12-01 crazygamesv3 W3: desktop screens use the width
- Lab: whole tree on screen + detail panel instead of the popup (desktop); Upgrades: 7 columns, no scrolling; Settings: two columns on desktop, and two-choice rows on one line so the phone screen fits again. Details: `docs/CRAZYGAMESV3_PLAN.md` "W3 done".

### 2026-12-01 Lab popup back on desktop + crazygamesv3 W4: Arsenal loadout
- His test: the desktop Lab was "weird and bad to use" → the popup is back (the tree still fits without scrolling); the hub had been stretching every screen opened from it (fixed).
- Arsenal: 4 deck slots (slot 1 = START, x to remove), 8 weapon tiles, click to equip / hold-and-swap when full, drag to slots, detail panel with the evolution path and actions; `Arsenal.place`. Details: `docs/CRAZYGAMESV3_PLAN.md` "W4 done".


### 2026-12-01 Arsenal clarity + drag polish, FPS readout moved (his W1-W4 notes)
- His notes: picking a weapon up and swapping wasn't clear, dragging felt rough, the SWAP IN button did nothing new, Show FPS was hidden at the phone's bottom edge.
- Arsenal: holding a weapon now shows a banner (icon + "Click a slot to put X there" + CANCEL; right-click / Esc / Backspace also cancel), the held tile lifts and bobs with IN HAND while the other tiles step back, every slot pulses with a START / REPLACE / SWAP / EQUIP band (TAP: on phones), and the slot under the mouse previews the incoming weapon over the dimmed current one. Dragging: a tilted card centred on the pointer, the source dims, the same slot bands and preview, a slot dragged onto the weapon grid is taken out. After any change the slot(s) spring and flash, and the hint says what happened ("Mines in, Pulse Bolt out"). SWAP IN removed. The page keeps a fixed height, so nothing jumps between states. Check: `tools/ui/arsenal_shots.gd` (idle, held + hover, drag, swapped).
- Show FPS: two short lines on a dark strip under the top panel (was one long line at the very bottom).

### 2026-12-01 crazygamesv3 W5: the Handbook
- `data/guide.json` + `Handbook` (pure) + `HandbookScreen`: hand-written tips and pages built from the data (weapons + evolutions, germs, elite affixes, modes, Virulence levels), unlocking as they become relevant (??? + how to unlock), NEW markers (first open = all read). HANDBOOK row on the desktop hub (rows now 64 px), a book button by the gear on the phone menu (overhaul, after Patient Zero). Validation `GameData._validate_guide`, `tests/test_handbook.gd`; `ui_shots`/`key_walk` steps. Details: `docs/CRAZYGAMESV3_PLAN.md` "W5 done".

### 2026-12-02 crazygamesv3 W6: Virulence curveballs
- His "your picks": V4 Fragments, V5 Shielded, V6 Twin affixes, V7 Regrowth, V8 Commander, V9 Resistance, V10 Daughter Cell; they **stack**, and the germ damage ramp is eased at V7-V10 (`curveball_dmg_mult`, V10 about −26%). Overhaul builds only (`difficulty.curveballs_on`), V1-V3 byte-identical. `World` "Curveballs" section, `tests/test_curveballs.gd`, Mode Select / phone line / pause card / Handbook / first-meeting hint. Sim: maxed timed modes unchanged (100%, Classic V10 88%), Nucleus V9-V10 harder (nucleus damage never used the Virulence damage ramp). Details: `docs/CRAZYGAMESV3_PLAN.md` "W6 done". His follow-up: half/low accounts checked (`balance_sim --meta-frac`); balance + a full human playtest evaluation go on the pre-launch list (LAUNCH_READINESS).

### 2026-12-02 crazygamesv3 W7: polish (overhaul builds)
- Screen slides (`UiKit.screen_in`), hover tick + desktop tooltips, number roll-ups (`UiKit.roll_to`), the Lab says where Genes come from, item names in Lilita, a branded web loading screen (CrazyGames `head_include`), desktop level-up as three tall cards with the evolution path, the Mother Cell's warning + entrance (camera glance, name card), desktop pause in two panes (your build | buttons), a results story card (timeline `RunTimeline`, best moment, `Handbook.run_tip`), a personal-best ribbon. Details: `docs/CRAZYGAMESV3_PLAN.md` "W7 done".

### 2026-12-02 crazygamesv3 W8 part 2: his phone numbers, packed particles
- His phone (web, a6c4435): standard fight 49 fps, late fight 38 fps (avg 26 ms; our code 11.7 ms, the rest engine/browser drawing). Top late sections: sim.bullets, main.events (sfx.play 0.70), fx_draw, bullets_dots.
- Plain particles (`"dot"` effects, ~80% of effects late game) now live in packed arrays in `WorldView` (`_pd_*`, `fx_count()`), so the effects loops skip them: late view 1.50 -> 1.25 ms desktop, 10.05 -> 8.59 ms in the throttled browser. Same look (no gameplay change). Sound-player reuse was measured and dropped (no gain). Details: CRAZYGAMESV3_PLAN "W8".
- Part 2 on his phone: standard 49 -> 54 fps, late 38 -> 42 fps. Part 3: grid lookups inline `World._key()` (bullets, `query()`, separation): sim.bullets 0.32 -> 0.22 ms desktop, balance sim output identical.

### 2026-12-21 experimental-overhaul part 2: the campaign
His reaction to part 1: "not overhaul enough"; his answers: "up to you, full overhaul", "cut freely". The overhaul now plays a five-stage organ campaign (Wound, Bloodstream, Lungs, Gut, Brain), each ended by killing its boss, with its own floor, germ mix, rule and boss; level-ups pop up at once, the Surge is automatic, DASH is the only button; the menu is a stage map; weapons unlock by stage; the Lab, Arsenal, Dailies, Handbook, modes, Virulence, Side Effects and the hot start are cut from it. Stage sims and the design: `docs/EXPERIMENTAL_OVERHAUL.md` "Part 2".

### 2026-12-20 experimental-overhaul: a night of overhaul with full authority
His brief: full freedom to make the game a lot better for CrazyGames (then Play), on a new branch `experimental-overhaul` (from `ccr-07a4afab-eu5y9r`) he can drop. Built (details, sims, perf and how to revert: `docs/EXPERIMENTAL_OVERHAUL.md`): vivid cartoon germs (two-layer atlas: tinted cel-shaded body + untinted googly eyes/gloss), a living agar floor, a bigger hero cell with eyes (also on the menu and in Style), compact display-font damage numbers, slim evolved bolts, title/STAGE overlap fixed, CHEATS button off gameplay, a busier opening, bigger gems, glossy orbs, a bigger Disinfection crowd (`territory.budget_base` 1.5: bot win 44% → 53%, kills +50%). Perf: CPU and draw calls flat, fill +14% (baseline accepted). Playtest build on light213/petri-cg.

### 2026-12-09 crazygamesv3: faster Classic levels + a V1 safety net
His call. Classic's XP curve front-loaded (level 10 ~33% cheaper, late game unchanged); `balance.safety_net` at V1 (a hit at ≥ 40% HP never leaves you below 10% + 1 s grace; ×0.75 damage at ≤ 25% HP). Bot V1 fresh: Classic 6% → 29% (level 11 → 22), Infection 21% → 29%. Extending the net to all levels was evaluated and not recommended (high-V deaths are bursts, not single hits; details and numbers in `docs/CRAZYGAMESV3_PLAN.md` "WF done"). New sim stats: big hits, max hit share, burst deaths.

### 2026-12-09 crazygamesv3: WF revised (faster reveals) + Virulence 1 check
His playtest: reveals took too long. Now almost everything opens after the first real run, Swarm after 2, Nucleus after 3, Side Effects from run 2; the menu teaser lists the batch. Padlock hiding, one-click PLAY and the short first day of dailies stay. V1 for fresh accounts measured (Classic 6% bot win, slow levelling; Infection 21%; the Mother Cell kills most); numbers and candidates in `docs/CRAZYGAMESV3_PLAN.md` "WF done".

### 2026-12-04 crazygamesv3: WF, a simple first ten minutes (overhaul only)
For the Basic Launch metrics (conversion, playtime, Day-1 retention). In a new player's first session locked menu tiles are hidden instead of padlocked and only the next locked mode shows; features reveal by real runs (Profile 1, Style + Dailies 2, Arsenal + Handbook + Classic 3, Side Effects 4); a NEXT teaser names what opens next; PLAY starts the run directly while one mode is open; UPGRADES says BUY when something is affordable; the first results are shorter; day one of dailies is the 3 easy General ones with "10 new dailies tomorrow". Veterans see everything as before (no new banners). Sims identical, 487 tests, key walk clean. Details: `docs/CRAZYGAMESV3_PLAN.md` "WF done"; screenshots: `tools/ui/first_session_shots.gd`.

### 2026-12-04 crazygamesv3: docs pass after WD
Every doc brought in line with WD: SPEC (dailies, weapon styles), SESSION_HANDOFF (cosmetics count, Profile v10, 28 achievements, dailies, a WD summary + two gotchas), QA_PLAN (saves to v10, the WD check), DECISIONS (D-052), the CrazyGames kit (96 cosmetics). The in-game Handbook now shows the overhaul's dailies ("ten in groups, CLAIM") and a Weapon styles entry, while the plain build keeps its own text (`"plain": true` entries, `Handbook.categories`). Tests 480.

### 2026-12-04 crazygamesv3: B-014, daily progress showed 0
His report: "Kill N germs with Interferon Mines" and "Kill N germs in Nucleus" stayed at 0. The runs were counted (bot probe: 916 Mines kills, 1,273 Nucleus kills) but the page read progress under the template id; every weapon/mode daily showed 0 until it completed. Fixed in `Missions.progress` (`Missions.key`), test added. Tests 479.

### 2026-12-04 crazygamesv3: WD D5, the check
Layout (18 sizes, both builds, plus the weapon tab and the CLAIM page), keyboard walk, edge states, the soak matrix (66 runs) and CI all pass. The monkey found two older crashes, fixed: B-012 (a stale level-up card click) and B-013 (the COLLECT coin flight after the results were rebuilt). WD is complete.

### 2026-12-04 crazygamesv3: WD D4 + his daily notes
Five small-deck achievements (Purist, Duet, Minimalist, Lone Survivor, One-Cell Army). Dailies made harder (one strong run now finishes 3-6 of 10, was 8) and claimed by hand on the Dailies page (CLAIM / CLAIM ALL / CLAIM BONUS, a "TO CLAIM" badge on the menu pill). Details in `docs/CRAZYGAMESV3_PLAN.md` "D4 built". Tests 474 → 478.

### 2026-12-04 crazygamesv3: WD D3, per-weapon styles
Style → WEAPONS gets a tab per weapon (8), each with Standard + its own styles and a preview that alternates the normal and evolved look. The old global sets are split into per-weapon pieces (owned/equipped sets carry over with no migration); the 4 newer weapons get 4 gold styles each; 8 mastery styles unlock by winning with only that weapon in the deck. Details in `docs/CRAZYGAMESV3_PLAN.md` "D3 built". Tests 468 → 474.

### 2026-12-04 crazygamesv3: WD D2, the dailies overhaul
His call: ~10 dailies a day in groups; rewards gold + Genes + a random gold-priced cosmetic rolled in advance and shown on the daily. Built as `missions.daily` (overhaul builds): General 3 / Weapons 2 / Small deck 2 / Modes 2 / Skill 1, per-weapon and per-mode templates, deck-size and Virulence conditions, a redesigned page (groups, reward chips, two columns on desktop). Details in `docs/CRAZYGAMESV3_PLAN.md` "D2 built". Tests 462 → 468.

### 2026-12-04 crazygamesv3: WD started, D1 per-weapon stats (Profile v10)
His answers to the 5 WD questions (~10 dailies a day in groups; rewards gold + Genes + cosmetics; weapon styles = colour + shape + evolved look; old sets split per weapon; styles unlock by gold + weapon challenges) are in `docs/CRAZYGAMESV3_PLAN.md` "WD". D1: runs record deck size and each weapon's damage/kills/evolution (`World.kills_by`, `Progression.run_summary`); Profile v10 keeps per-weapon totals (`stats.weapon_stats`), small-deck wins (`stats.deck_wins`) and the best solo Virulence, exposed through `flat()`. Sim byte-identical. Tests 454 → 462.

### 2026-12-04 crazygamesv3: small-deck rerolls + weapon odds, WD planned
- Deck bonus: +2 / +1 free rerolls for 1 / 2 weapons; hidden weapon offer odds tuned to his targets (×2.15 / ×1.55 → 65% / 70% of level-ups offer a deck weapon). Phase WD planned (dailies overhaul, per-weapon cosmetics, small-deck goals). 454 tests.

### 2026-12-04 crazygamesv3: deck bonus + Classic gold
- Classic gold ×1.85 → ×1.5 (all builds). Deck bonus (overhaul): 1/2/3/4 weapons → +60/40/20/0% gold (`balance.deck_bonus`, tiers of run stats so more small-deck buffs are data), live tier strip in ARSENAL. Details: CRAZYGAMESV3_PLAN "Deck bonus + Classic gold". 453 tests.

### 2026-12-03 crazygamesv3 W9: the Lab rework (overhaul only)
- His decisions + edits: Toxin/Membrane bigger numbers, Inflammation (new, replaces Feed, refunded), Recoil hurts, Biofilm shockwave, Thick Skin ram, Second Wind 40% + Inflammation, MUTATION every 3rd level-up (every card x2), +1 Gene per Mother Cell kill. Sim (V5, half shop, one branch maxed): Toxin 58-67% -> 92-100% win, Membrane 79-92% -> 96%, Genome 63-71% -> 46-54%. Details: CRAZYGAMESV3_PLAN "W9".

### 2026-12-20/22 experimental overhaul (branch `experimental-overhaul`)
Parts 1-6: the campaign of five organ stages, swallow dash, performance and GUI, critic rounds, renamed Immune Frenzy, new store kit, cheats off. Full log: `docs/EXPERIMENTAL_OVERHAUL.md` (decisions D-053).

### 2026-12-23 player cell: test skins, then shape + colour
- Damage numbers back on every hit (`tests/test_campaign.gd` guards it).
- Five cell shapes and 13 colours, chosen separately; Bandana default; Hungry/Visor/Amoeba unlock with Stages 1-3; colours retuned after two critic rounds (D-054, `docs/EXPERIMENTAL_OVERHAUL.md` "The player cell"). No save version bump. Tests 543.
- Store covers and trailers redone with the Bandana cell.

### 2026-12-28 clearer level-up cards (NEXT_LEVEL_PLAN step 1)
Tester feedback: the cards were "a bit confusing". They showed raw stats ("Cooldown 0.55s » 0.4s", "Volatile 1 » 2"); now every level says what happens ("Fires 38% faster", "Bolts go through 2 more germs"), built from the numbers. One tag per card. Fixed on the way: a mutated card showed only the first of its two levels, and its tag ran off phone cards. No balance change.

### 2026-12-28 new germs, batch 1 (NEXT_LEVEL_PLAN step 2)
Campaign only: Colony (1 becomes 13), Leech (leaps, clings, drinks; dash shakes it off), Egg Sac (hatches 10 unless popped) and Burster elites (10 specks when they die), each with a name card, Handbook page and CHEATS button. They come on their own clock (`waves.timed` from `stages.json` `germs`) on top of the normal waves: in the spawn pool they replaced the dangerous germs and made stages easier. Account sim before/after: 77.5 -> 71.3 min, 1.0-2.4 -> 1.1-2.6 tries per stage. Perf +1.9% ms. Side modes unchanged.

### 2026-12-29 the daily match, Today's Strain (NEXT_LEVEL_PLAN step 3)
- One endless match a day, the same for everyone (UTC date): organ, evolved weapon, a power no other run has, two rules, a script of set pieces, a random stage boss every 3 minutes. Rewards by time, once a day. Daily page tab, HUD line, own results page with a copyable result, Daily Survivor trophy.
- Average-player bot over 12 days: 2:53-7:39, median about 4:10. Other modes and the campaign are unchanged (sim output identical apart from timing).

### 2026-12-29 victory chests + the first three items (NEXT_LEVEL_PLAN step 4)
- The first clear of each stage opens a chest: gold, an item, a surprise. Items (Gumball, Shaken Soda, Lucky Coin) are used up in a run from two pockets beside DASH; a new ITEMS tab in Upgrades; elite chests can hold one; the daily has a free one. Save version 11.
- 4 whole new accounts (average-player bot) with and without items: 15.8 runs to clear all ten stages both times (1.0-2.3 tries per stage), 65 vs 64 min, 2,620 vs 2,420 gold a run (26 items used per account). Items are fun, not needed. Daily with its free item: median 4:12 over 12 days (3:07-5:33; before 4:10). Perf (step 4 against the commit before it, same machine): no measurable cost without an item in use, +6.9% in all against the accepted baseline on CI (limit 10%); in use: +3 to +7 draw calls and about 0.1 ms (coin), 0.2 ms (a full gumball), 0.4 ms (soda) a frame.

### 2026-12-29 items: 300 gold, up to 3 of a kind; new germs, batch 2 (NEXT_LEVEL_PLAN step 5)
- Items cost 300; all 3 of a kind can be used in a run, 18 s apart. In the daily, bosses can't be one-shot by spill-over damage any more.
- Borer (digs under you), Mimic (a fake pickup), Hoarder (steals gems, carries a chest), Blinker elites (vanish and appear beside you); a Hoarder Heist and Borers in the daily. 8 new accounts: 1.1-2.4 tries per stage, 67 min to clear all ten. Daily: 2:50-5:16, median about 3:15. Side modes byte-identical.

### 2026-12-30 elites that dash, The House, the daily's rewards (his playtest notes)
- The daily's results show a card for each thing the run paid (gold, item, Genes, style, chest, badge); before, items and the badge were missing (B-039).
- Campaign and daily elites: more health, faster, and every one dashes down a red lane (1-3 in a row by stage); dodge them all and it is out of breath. The Lucky Coin's tails elite is a mini boss, The House. 8 new accounts: 1.1-2.0 tries per stage, 67 min. Daily median about 3:30. Side modes byte-identical. Numbers: NEXT_LEVEL_PLAN section 2 and 4.
- Germ health over a run: four ways measured, waiting for his choice (NEXT_LEVEL_PLAN section 2).

### 2026-12-28 the Army prototype (off) + weapon/evolution limits measured
Past runs fight beside you, tried through CHEATS → PROTOTYPES; numbers and recommendation in `docs/EXPERIMENTAL_OVERHAUL.md` Part 11. He played it (itch build `ff36260`, cheats on) and it is left out (D-056); code kept, off, no limits added.
