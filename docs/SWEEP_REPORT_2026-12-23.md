# Immune Frenzy: full sweep report (2026-12-23)

Branch `experimental-overhaul`, commit `f3e7817`, the CrazyGames build. Nothing was changed: this is a list of problems only.

## Status after the fixes (2026-12-23)

The game is now called **Chompocyte**. The report below is kept as written; this table says where each item stands.

| Items | Status |
|---|---|
| B1 Relapse wall | Fixed. Casual bot with 30% of the shop: stages 4-6 win 63-75%, 8-10 win 21-29% |
| B2 full shop + Lab is trivial | Left as is: a reward for finishing the shop |
| B3 stages 4-5 for a new account, B4 side-mode difficulty | Open: needs a human playtest |
| H1-H8 in-run clutter | Fixed (one message at a time, damage numbers take free spots, boss bar panel) |
| H9 world labels into the HUD, H10 four streak names | Open, minor |
| G1-G12 menus and popups | Fixed |
| G13 small text at 800x450 | Open, minor (no S1/S2 in the layout checker) |
| T1-T6 campaign wording | Fixed |
| T7 | Fine: the campaign has its own description |
| T8 "Patient Zero" | Open, minor |
| U1, U2 records and Handbook gaps | Fixed |
| U3, U5 code and builds that are not the campaign | Open (kept on purpose) |
| U4 unused functions, P4 test script error | Fixed |
| A1 music | Your call |
| P1, P3, P5, P6, P7 | Open |
| P2 zip size | Check at each upload |
| D1, D2 old name | Fixed (`project.godot` `config/name` stays, so saves do not move) |
| D3, D4 stale docs | Fixed |
| D5 docs sprawl | Open |

**Severity**
- **S1**: breaks something, or likely to cost players or a CrazyGames approval.
- **S2**: a clear flaw that most players will see.
- **S3**: polish.
- **S4**: housekeeping (code, docs, repo).

## The short version

Nothing crashed. All 543 tests pass, the edge-case and browser checks pass, and CI is green. The problems are in balance, screen layout, and leftovers from the pre-campaign game.

Worst ten, in the order I'd fix them:

| # | Sev | Problem |
|---|---|---|
| 1 | S1 | Relapse (stages 6-10) is a wall for any realistic account, then free for a maxed one |
| 2 | S1 | In-run text piles up: damage numbers, toasts and labels cover each other |
| 3 | S1 | The Lab tree on desktop has overlapping, barely readable labels |
| 4 | S2 | The Handbook's category tabs break mid-word on phones ("WEAPO / NS") |
| 5 | S2 | Pre-campaign wording is all over the campaign ("dish", "Virulence", "Mother Cell") |
| 6 | S2 | The Handbook is missing the campaign's own germs and four of its five bosses |
| 7 | S2 | Achievements and the Profile screen cannot be reached in this build |
| 8 | S2 | Quit and start-weapon popups have no panel, so they overlap the menu |
| 9 | S2 | Lists are cut off with no scroll cue (Style, Abilities, Profile) |
| 10 | S2 | The privacy page still says "Petri Panic" |

---

## 1. Balance and progression

Bot simulations, 12 runs per row. **The bots are not people**, so read the shape, not the exact percentages.

Win rate by stage, "casual" bot:

| Stage | No upgrades | ~30% of shop | Half shop | Full shop + Lab |
|---|---|---|---|---|
| 1 Wound | 83% | | 100% | |
| 2 Bloodstream | 33% | | 100% | |
| 3 Lungs | 33% | | 100% | |
| 4 Gut | 0% | | 67% | |
| 5 Brain | 0% | | 50% | |
| 6 Relapse Wound | 0% | 8% | 33% | 100% |
| 8 Relapse Lungs | 0% | 0% | 0% | 100% |
| 10 Relapse Brain | 0% | 0% | 0% | 100% |

- **B1 (S1) Relapse wall.** A player who has just beaten stage 5 will own roughly 30% of the shop (my estimate, from about 1,000 gold a run against a 58,700 gold shop). At that level the casual bot wins 8% at stage 6 and 0% at stages 8 and 10. At stages 8 and 10 most casual-bot deaths come in under 60 seconds, to ordinary germs. The better bot also wins 0% there.
- **B2 (S1) Then it flips to trivial.** With the full shop and Lab both bots win 100% of stages 6, 8 and 10. So the second half of the game is decided by gold grind, not by play.
- **B3 (S2) Stages 4-5 jump for a new account.** 0% with no upgrades, against 33% at stage 3. Some shop gold is expected by then, so this needs a real playtest.
- **B4 (S3) Side modes run on a second difficulty system** (Virulence 1-10), while the campaign uses stages and Relapse.

## 2. HUD and in-run readability

- **H1 (S1) Clutter in fights.** Large orange numbers stack over each other, the boss and your cell (Bloodstream boss: six "57"s on top of one another; Gut: "663 189 126" in a pile). In portrait at the Brain boss, "STASIS READY", "STASIS!", "EVOLUTION READY" and damage numbers occupy the same spot. You wanted every hit to show a number, so the fix is size, lifetime, stacking and toast lanes, not hiding hits.
- **H2 (S2) Toasts hide under numbers.** "OPENING!" renders as "OPENIN". "OPENING" also does not tell a player what to do.
- **H3 (S2) Toasts overlap each other**: "Pops leave a clot that slows you" sits on "THE CLOT QUEEN STIRS!".
- **H4 (S2) Faint text**: "NEW GERM: WORM" and its description, "PERFECT!", and the weapon level-up text are very hard to read.
- **H5 (S2) Tips appear mid-fight** in a box over the left of the playfield ("Press B to pause and see every upgrade you own").
- **H6 (S3) The boss countdown bar looks like a glitch**: a thin line with a ring hanging half outside the top panel (`hud_overlay.gd`, `_draw_bars`).
- **H7 (S3) The boss name card covers the boss**, and its one-line subtitle is tiny over a busy background.
- **H8 (S3) The "P" key hint** under the pause button reads as a stray letter.
- **H9 (S3) World labels run into the HUD** ("COMMANDER" over the weapon level text and the ability button; a chest under the boss bar).
- **H10 (S3) Four streak labels** compete: COMBO, RAMPAGE, ONSLAUGHT, MEGA KILL.

## 3. Menus and GUI

- **G1 (S1) Lab tree, desktop** (the normal 1280x720 view): "Overclock" and "Precision" run together, "Thick Skin", "Twin Flagella" and "Head Start / Lucky Strain" wrap into the row below, cost numbers float next to icons, and locked nodes are nearly invisible. `docs/BUGS.md` B-004 fixed the click areas, not the look.
- **G2 (S1) Lab, phone**: the same collisions, plus the bottom rows are hidden behind the footer buttons.
- **G3 (S2) Lab header, desktop, with 0 Genes**: the three-line hint is squeezed beside the title against the top edge.
- **G4 (S2) Handbook tabs, phone**: "WEAPO/NS", "DASH &/SKILL", "VIRULEN/CE", "GOLD &/GENES".
- **G5 (S2) Quit popup has no panel**: the title, text and tiny "Quit" link sit straight on top of the stage card and PLAY. A web portal game also has little use for Quit.
- **G6 (S2) Start-weapon picker has no panel and no descriptions**: a new player cannot tell what the weapons do.
- **G7 (S2) Cut-off lists**: Style (second row of tiles half hidden), Abilities (third card sliced), Profile (second record sliced). Only Upgrades says "Scroll for more".
- **G8 (S2) Style screen wastes its space**: a tiny preview cell in a wide empty area while the grid below is clipped. A stray "NORMAL" label floats in the weapon tab preview.
- **G9 (S3) "Toxic 0%"** on a locked weapon style does not say what the 0% is.
- **G10 (S3) Relapse stage map**: the "RELAPSE" label and second row crowd the first row's stars, and the hero's headband touches the top edge.
- **G11 (S3) Win screen is overloaded** (stars, stats, weapon, cell, two unlocks, stage, achievements). In portrait the "STAGE CLEARED!" banner runs under the gold pill.
- **G12 (S3) Weak buttons**: "Reroll", "Pick later", "Menu" and "Quit" are bare text links.
- **G13 (S3) Small text** at 800x450 on Lab, Dailies, and the Relapse results (layout checker, S3 notes only).
- **G14 (S3) The Handbook button** is a small unlabeled icon in the corner with a NEW badge.

## 4. Text and theme consistency

- **T1 (S2) "Dish" in an organ campaign**: "The dish goes quiet..." (`main.gd:1054`) and "The dish trembles... something big is coming" (`main.gd:6006`) show in normal stage runs. The Disinfection card and the Handbook's Symptoms page also say "dish".
- **T2 (S2) Pause screen in Relapse** says "VIRULENCE 10 RULES" and "The Mother Cell splits off a daughter" while the boss is The Overmind.
- **T3 (S2) "Virulence" shown to campaign players**: the Lab hint ("first Virulence wins"; the phone version is correct), Style unlock texts ("Clear Virulence 5 in any mode"), Handbook pages.
- **T4 (S2) "Mother Cell" used for every boss**: Style unlock "Defeat the Mother Cell 10 times", the Lab hint, the Profile tile, the run timeline legend (`run_timeline.gd`).
- **T5 (S3) Wrong stage name**: Visor says "Clear Stage 2 (The Blood)"; the stage is "Bloodstream" (`data/cosmetics.json:15`).
- **T6 (S3) The Handbook lists "Classic"** ("An endless field... survive 5:00"), which is not a mode in this build.
- **T7 (S3) Stale achievement**: "Discover all 4 evolutions"; there are 8.
- **T8 (S3) "Patient Zero"** names three things (a prologue, a colour, an achievement), none of which explains itself in this build.

## 5. Broken, unreachable or dead in this build

- **U1 (S2) No Profile screen**, so no lifetime stats and no achievement list. Achievements still pop as chips on the results screen. The campaign menu never adds the button (`_build_campaign_menu`).
- **U2 (S2) Handbook gaps**: no pages for Platelet, Puffer, Worm, Linked Pair, Clot Queen, Spore Mother, Gut Lord or The Overmind (germ pages are built from `enemies.json` only).
- **U3 (S4) Dead in the CrazyGames build but still shipped**: the desktop hub and Mode Select (`_build_hub`, `ModeSelect`), the Arsenal screen (with the deck bonus, small-deck achievements and mastery styles), the Patient Zero prologue and its medals and skin, Boss Rift (shelved), the cheat menu (off).
- **U4 (S4) Unused functions**: `UiKit.icon_card`, `Main.world_length`, `OnlineService.backend_name`.
- **U5 (S2) Two different games**: with `overhaul.all_builds` false, the Android, Play and plain web builds still ship the pre-campaign game. Every fix and test matrix is doubled, and the Play listing kit shows the old game.

## 6. Audio

- **A1 (S3) Chiptune music under a glossy organ theme** is a mismatch to my ear; your call. The menu loop is only 11 s long (already noted in `LAUNCH_READINESS.md`).
- I could not listen to anything: the sandbox has no sound device. Mix and feel need your ears.

## 7. Technical, performance, build

- **P1 (S2) Load time**: 33.5 s from page open to playing on a throttled ~8 Mbit/s connection (the loading screen shows after 1.2 s).
- **P2 (S2) Size margin**: the zip is 19.3 MB; CrazyGames' mobile homepage limit is 20 MB. Check what the portal reports.
- **P3 (S2) Low-end phones are still untested** (as noted in `LAUNCH_READINESS.md`).
- **P4 (S3) A test prints `SCRIPT ERROR` and still passes**: `test_sound_budget_shares_one_gap` calls `Sfx.play` before the players exist (`sfx.gd:331`), so it can hide a real error later.
- **P5 (S3) Exit noise**: tool runs end with leaked-texture errors.
- **P6 (S4) Very large files**: `main.gd` 6,262 lines, `world.gd` 5,698, `world_view.gd` 3,176.
- **P7 (S4) Debug flags are on in the source** (`show_perf`, `dev_tools`, password in `balance.json`). CrazyGames and Store builds force them off; the test APK does not.

## 8. Docs, repo, store

- **D1 (S2) `site/privacy.html` says "Petri Panic"**. It is the public policy page.
- **D2 (S3) Old name elsewhere**: `README.md`, `docs/PLAY_LISTING.md` (app name), `docs/SESSION_HANDOFF.md` title, `docs/SPEC.md`, `docs/SETUP.md`, the CI artifact names (`petri-panic-*`), `project.godot` `config/name` (kept on purpose so saves do not move).
- **D3 (S3) `CRAZYGAMES_SUBMISSION.md`** says to check the build SHA on the menu, while Part 6 says the upload shows no build ID.
- **D4 (S3) `LAUNCH_READINESS.md` is stale**: its first blocker says the cheat menu is on (it is off), and several counts date from November.
- **D5 (S4) Docs sprawl**: 23 files in `docs/`, several finished plans among them.

## What passed

- 543 unit tests, 0 failures.
- Edge cases (double presses, focus loss, back button, resizes, save mid-run), both builds.
- Monkey tests (random input): 5 of 5 runs passed (3 CrazyGames, 2 plain; 1,500 steps each).
- Soak test (long automated runs): 64 runs, 0 problems, node and object counts level. 4 of the 68 planned configurations were not played (the test driver skipped past them).
- Browser check on the real CrazyGames build: loads, pauses on focus loss, survives resizes, no memory growth over 3 minutes.
- CI (tests and performance guard) green on `f3e7817`.
- Stages 1-3 are winnable and well paced for bots with a few upgrades.

## Not checked

- No human play: feel, difficulty, fun and first-minute confusion are not measured.
- No real phone, no iOS Safari, no real CrazyGames portal or SDK.
- No sound.
- Balance for side modes, the Lab's individual nodes and dailies pacing.
- Screenshots used scripted jumps, so some odd numbers in them (1800 kills at level 1, "Popped by: Test") are artifacts of the tool, not bugs.

## Suggested order

1. **Before resubmitting**: B1/B2 (Relapse), H1-H4 (in-run clutter), G1/G2 (Lab), G4-G6 (tabs and popups), T1-T4 (wording).
2. **Next**: U1, U2, G7/G8, D1, B3.
3. **Later**: the S3 polish, then U3/U5 and the file split.
