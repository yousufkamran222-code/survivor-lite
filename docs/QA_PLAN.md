# Bug sweep and quality control plan (crazygamesv3, 2026-12-02)

**Why:** Yousuf keeps running into bugs during normal play: the menu came back empty after a run (W7 slide), and a long Nucleus results screen pushed Menu off a phone screen. Our 419 tests check **game logic** (World, Profile, data) well, but **nothing drives the real screens**: Main's flow (menu → run → level-up/chest → death/win → results → menu), overlays, layout at different screen sizes, input. Both bugs lived exactly there. This plan closes that gap first with tools that run on every change, then does a structured manual pass on his devices.

**Scheduled as step WQ (2026-12-03, his call): the whole plan runs after W9 and before W10.** Built on branch `crazygamesv3`, one step per "next", like the W steps. Each step: build, run it, fix what it finds (one commit per fix or small group), tests green, push, upload to light213/petri-cg, log results here.

## Severity (every bug gets one)
- **S1 Blocker:** crash/script error, softlock (no way forward), lost progress/gold/Genes, a run that can't end, an empty or unusable screen.
- **S2 Major:** a feature doesn't work, a control is unreachable (off-screen, hidden, can't scroll), wrong reward/number, a wrong state after a transition.
- **S3 Minor:** visual glitch, overlap, clipped text, wrong colour/icon, a missing sound.
- **S4 Polish:** feels off, unclear wording, small layout nits.

Bugs go into **`docs/BUGS.md`** (one line each: id, severity, where, steps, build SHA, status). S1/S2 are fixed before anything else; S3/S4 in batches.

## Q1. Automated screen sweep (layout at every size)
Extend `tools/ui/ui_shots.gd` into a checker (`tools/qa/layout_check.gd`) that opens **every screen and overlay** at a set of window sizes and **fails** on problems instead of just saving pictures:
- Sizes: phones 720x1280 (16:9), 720x1560 (19.5:9), 720x1600 (20:9), a short 720x1100, tablet 900x1200 (4:3); desktop 1280x720, 1920x1080, 1280x800 (16:10), a small 1024x600 window; each in the CrazyGames build and the plain build.
- Screens: menu (phone carousel + desktop hub), Mode Select, Upgrades, Lab (+ popup), Abilities, Arsenal (+ hold/drag states), Style, Handbook (each category), Profile, Daily missions, Settings (+ Developer), cheat menu, level-up (3 and 4+ cards, evolution card), chest, pause, build, death, results (**worst case: personal bests, story, achievements, missions, new styles, Virulence cleared, NEXT goals, double-gold button**, every mode), Nucleus defended / Free Mode, prologue results with medals, benchmark result.
- Checks (per screen): every visible Button is fully inside the window and at least 44 px tall on phones; no two visible buttons overlap; no Label clips its text (`get_line_count` vs `max_lines`, autowrap width 0); the overlay column fits (or is shrunk by `_fit_overlays` to no less than ~0.7, else flagged); screen not empty (at least one visible, clickable control); the keyboard ring has a start (`KeyNav.first`).
- Output: a table (screen × size → ok / problem) + screenshots of failures only.

## Q2. Flow monkey (random clicking through the real game)
`tools/qa/monkey.gd`: launches Main and, for N thousand steps with a fixed seed, clicks a random visible, enabled button (or presses a random key / drags the stick in runs), shortening runs with the cheat speed. After every step it asserts:
- no `SCRIPT ERROR` / engine `ERROR:` in the log (captured; the run fails on the first one),
- the current screen has something visible and clickable (catches "empty menu"),
- `screen` and the visible overlays agree (one overlay at a time; the HUD only in runs),
- within M steps of choosing "Menu" you are on the menu.
Every failure prints the seed + step list so it replays exactly. Runs in a few minutes; added to CI as a short smoke (200 steps) and run long (20k steps) per sweep.

### Q1 built (2026-12-03)
`tools/qa/layout_check.gd` (one window size per run, under xvfb) + `tools/qa/layout_check.sh [OUT] [--only NAME]` (9 sizes × CrazyGames + plain build; reports and screenshots in `build/qa/layout/`). Two fixed profiles (`tools/qa/qa_profiles.gd`: **fresh** = just finished Patient Zero, **rich** = everything owned, huge numbers), never the machine's save. ~75 screens per size: every menu screen in both profiles, shop/Lab popups, Arsenal holding a weapon, every Handbook category, quit, cheats; per mode: run, level-up (+ MUTATION), pause, build, chest, results (worst case: 3 personal bests, 4 achievements, 3 styles, 4 missions, a cleared Virulence) lost and won; Nucleus defended, the revive screen, Patient Zero results. Checks the top KeyNav scope: S1 script error while opening; S2 empty / off-screen / cut by a clipping parent / **blocked** (a pushed mouse event at the control's centre must hover that control) / a column wider than the window (`WIDE`, names the control that forces it); S3 overlap / under 44 px on phones / text off-screen or truncated / overlay shrunk below 70%. `--shots` saves every screen. Exit 1 on any S1/S2. One size takes ~5-10 min on the sandbox's software GL.
**First sweep found** B-002 (results wider than a phone with 2-3 personal bests), B-003 (Profile wider than a phone with big records), B-004 (desktop Lab node hit boxes reach into the next node); all fixed (`docs/BUGS.md`). Tool lessons: park the sandbox's real cursor in a corner (`Input.warp_mouse`), or its tooltip covers controls and reads as "blocked".

### Q2 built (2026-12-03)
`tools/qa/monkey.gd -- [--crazygames] --seed N --steps N --profile fresh|rich|new [--out DIR]`: random play through the real game every 0.35 s (clicks on visible pressables, weighted toward PLAY/START/CONTINUE; keys incl. F2/Esc/Backspace/1-4; movement; random taps; in runs: banked level-ups, chests, +40 s, and ending the run by death / 5:00 / nucleus lost). Never presses the app's Quit. Fails on S1 script error, S1 a menu screen with nothing pressable for 4 s, S2 two of Main's overlays at once / an overlay while playing / menu screen with the menu hidden, S2 a non-run screen for 90 s; prints the last 25 actions and saves a screenshot. Works headless too (CI: `test.yml` runs 200 steps in the plain build with a brand-new profile and 200 in the CrazyGames build with the rich one). Not bit-for-bit replayable (the game's own effects use unseeded randomness and real time), but a failure's action list shows the path.
**First runs found** B-001 (a Lab/shop popup left over the home menu after the cheat menu: its X hit a freed screen → script error); fixed.

### Q1 + Q2 results (2026-12-03, build fc6bd8f + tool-only changes)
- **Q1:** all 18 size × build combinations green (0 S1/S2, 0 S3) after the fixes.
- **Q2:** 4 × 5,000 steps (20k, the exit criterion) clean: plain 720x1280 new profile, CrazyGames 1280x720 rich, 720x1280 fresh, 1920x1080 rich. Coverage per run: hundreds of runs/results/pauses, 26-251 level-ups, 68-341 chests.
- Q3, Q4, Q5, Q6 done (below); next Q7 (his manual pass) + Q8.

## Q3. Full-run soak through Main (not just World)
`tools/qa/soak.gd`: the BalanceBot plays **through Main** (real level-up/chest/evolution overlays, results, back to menu, next run) for every mode × Virulence 1/5/10 × deck variants (free 4, bought 4, mixed), plus Patient Zero first-time and replay. Checks: run ends correctly (death, 5:00 win, Nucleus defended → COLLECT / Free Mode), rewards land once (gold/Genes/missions not doubled or lost: Profile before/after), records/unlocks update, no node/ObjectDB growth across 20 runs (leaks), frame-time drift, no errors.

### Q3 built (2026-12-03)
`tools/qa/soak.gd -- [--crazygames] [--profile rich|new] [--modes ...] [--virulence 1,5,10] [--decks free,bought,mixed] [--runs N] [--seed S] [--speed 16]` + `tools/qa/soak.sh [OUT]` (the matrix, 4 processes at a time, logs in `build/qa/soak/`, ~20 min). Headless; the bot steers through Main's `autopilot` hook and everything else goes through the real UI: level-up cards by their key (bot's pick), chest CONTINUE, revive offer (REVIVE / No thanks alternately), Nucleus COLLECT or KEEP GOING (then a minute of Free Mode), results PLAY AGAIN or Menu, DOUBLE GOLD sometimes (waits for the ad like a player), coach prompts answered like the tests. `Engine.time_scale` 16 + no frame cap → each game step is 1/30 s (a 5-minute run in ~70 s). Checks per run: S1 script errors; S2 gold at results = start + run gold + finished missions, Genes = `last_genes`, leaving results / the double-gold ad change gold by exactly what was shown; S2 a run still going at 25 game minutes; S2 an overlay it can't pass for 30 s; S3 nodes/objects at results growing over the runs. Prints each run's end, rewards and frame time.
**Results:** CrazyGames build 4 modes × V1/5/10 × decks free/bought/mixed (36 runs), plain build 4 modes × V1/5/10 (12), and a first launch in each build (Patient Zero, then the modes as they unlock, with coaches; 9 runs each): **66 runs, 0 problems**. Rewards exact everywhere (incl. PLAY AGAIN, double gold, revives, Nucleus COLLECT/KEEP GOING); node count at results flat (~270-320, no leak); frame time steady (~7.0 ms headless). No game bugs found.
**Tool lesson (also affected Q1/Q2):** in a `-s` tool script, Save's `_ready` (load_save) runs after the tool's `_initialize`, so the profile must be written to its scratch file (`qa_profiles.gd` now does, one file per process); before, "fresh"/"new" silently reloaded the previous tool run's profile. Q1's fresh screens and Q2's new/fresh monkeys were re-run after the fix: fresh screens green at all 18 size × build combinations, 3 × 2,500 monkey steps (plain new, CrazyGames new 1280x720, CrazyGames fresh 720x1280) clean.

## Q4. Saves, migration and edge states
- Load every save version (v1-v9 fixtures + today's), a corrupted/half-written file, an empty file, a save from a newer version: never crash, never lose progress (Profile tests exist; add fixtures for v8/v9 and the deck).
- CrazyGames cloud merge (Portal): local newer, cloud newer, both changed, cloud missing.
- Edge states: quitting mid level-up/chest/evolution reveal, pausing during an Outbreak/boss entrance/slow-mo, the app going to background (web tab hidden, phone lock) mid run, resize/rotate mid run and on every overlay, double-tapping buttons (double rewards/double screens), dev tools on/off.

### Q4 built (2026-12-03)
- **Saves** (`tests/test_saves.gd`, 7 tests): every save version v2-v9 loads with its progress (v6 shop split, v8 veteran unlock); every top-level field replaced by null/string/array/number/bool/dict never crashes and keeps the rest; wrong-typed settings fall back to defaults; nested wrong types; damaged files (empty, truncated, garbage bytes, array, number, null, wrong types) give a fresh profile that saves again; a damaged main file falls back to the backup; merges never lose progress (newer copy's gold, both copies' purchases, best records, an empty cloud takes nothing away). Found **B-005** (wrong-typed fields made the load fail).
- **Edge states** (`tools/qa/edges.gd`, xvfb for resizes, headless in CI): a level-up card pressed twice / two cards in one frame (exactly one level), chest CONTINUE twice (one chest), PLAY AGAIN twice, Menu twice, DOUBLE GOLD twice (gold exactly once), focus lost / app paused on every screen (play pauses, overlays stay), Android Back on every screen and twice in a row, focus lost 12 times in a running run, pause during an Outbreak (timer frozen, then continues), window resized 720x1280 ↔ 1280x720 ↔ 1024x600 ↔ 1920x1080 in play and on level-up / pause / build / results (columns inside the window), a save written mid-run reads back identical. Found **B-006** (Back during the card pick animation → script error) and **B-007** (desktop overlay sticking out after the window turned portrait). Both builds green after the fixes; the Q1 layout checker re-run on 5 sizes after the `_fit_overlays` change: green.
- Not automated here (his manual pass, Q7): a real app kill mid-run, real tab switching on CrazyGames, real phone rotation.

## Q5. Input and device behaviour
- Touch: joystick + a button at the same time, a drag that starts on a button, two fingers, very fast taps on CONTINUE/COLLECT.
- Keyboard/mouse (desktop): `tools/ui/key_walk.gd` exists; add mouse-only paths, hover tooltips never covering the button, Esc/Backspace back on every screen.
- Web: audio unlock on first tap, focus loss and fullscreen on CrazyGames, slow-load behaviour, memory over a long session.

### Q5 built (2026-12-03)
- **`tools/qa/input.gd`** (headless in CI; `xvfb-run ... --resolution 1280x720 ... -- --crazygames` for the tooltips): real events through `Input.parse_input_event` (touch → emulated mouse → GUI → Main), not `pressed.emit()`. Touch: a tap lands where aimed; stick + DASH with a second finger (one dash, the stick keeps steering); a second finger anywhere dashes (by design); a drag that starts on DASH (one dash, never grabs the stick, the next touch steers); stick + UPGRADE with a second finger, the steering finger held through the level-up (exactly one level, no drift after); stick + pause → resume (no drift); 8 taps in 16 frames on a level-up card / chest CONTINUE / Nucleus COLLECT (one level, one chest, one run recorded, no tap leaking into play as a dash). Desktop: the mouse alone opens and leaves all 9 menu screens by their BACK button; Backspace (and Esc outside CrazyGames) leaves all 9 and resumes from pause; hover tips never cover their tile and stay inside the window. Found **B-009** (tooltips over their tile).
- **`tools/qa/web_check.js`** (Node Playwright, after `tools/crazygames_build.sh`; `node tools/qa/web_check.js [--minutes 8] [--out DIR]`): serves the build on 127.0.0.1, replaces the CrazyGames SDK with a recording fake (`gameplayStart/Stop`, cloud saves; hands in the rich QA profile as the cloud save via `tools/qa/profile_json.gd`). Checks: slow load (~8 Mbit/s: the loading screen is up at 1.2 s, Patient Zero playing after ~35 s), audio running after the first tap (headless Chromium's autoplay rules differ, so the state before the tap is only noted), a tab switch / click outside mid-run pauses (`gameplayStop`) and Backspace resumes, the canvas follows the page at 1920x1080 (fullscreen size), 1280x720, 800x600, and memory over a keyboard-monkey session (menus + runs) levels off. Found **B-008** (S2: focus loss never paused on the web).
- Not automated: real fullscreen (Chromium headless has none; resize stands in) and real phones (his Q7 pass).

## Q6. Performance guard
`bench_cost.gd --late` numbers saved per commit in a small CSV; CI fails if our code's ms or draw calls rise more than ~10% vs the last accepted numbers (the perf twin of the tests). The web build gets the same check in a throttled Chromium (W8 harness: `--bench=late` launch flag).

### Q6 built (2026-12-03)
- **`tools/qa/perf_guard.py`** (CI: `.github/workflows/perf.yml`, its own job on every push/PR): plays the late-game fight (`bench_cost.gd --crazygames --late classic`, 1280x720, fixed 60 fps, 600 frames; `bench_cost --json` writes the numbers) for the **accepted commit** (`tools/qa/perf_baseline.json`, checked out in a git worktree under `build/qa/perf/base`) and the current code, 4 runs each in ABBA order on the same machine, best ms of each side. **Fails** if our code's ms per frame (sim + view + HUD) rises > 10% (and > 0.1 ms) or draw calls / canvas items / sprites / effects / fill rise > 10% (counts also against the file). Why both sides every time: ms differ ±20% between CI runners, and one run varies ±5% even on one machine (the first run of a pair is slower, hence ABBA); identical code measured within 0.5%. Counts repeat within 1% (the fight is fixed; a few effects/sounds are rate-limited by wall-clock time).
- **Accepting a wanted cost** (a new effect he asked for): commit, then `python3 tools/qa/perf_guard.py --accept` (writes the baseline with this commit and appends a row to `tools/qa/perf_history.csv`, the per-commit record), commit those two files.
- **Proved:** a planted ~0.4 ms busy loop + 30 draw calls in `WorldView._draw_world` → FAIL (ms total +14%, draw calls +24%); reverted → ok.
- **Web** (`--web`, local: needs the export templates): exports both commits as the CrazyGames build and measures each (`tools/qa/web_perf.js`: `--bench=late` launch arg, CPU throttled 4x, swiftshader) alternately; fails on our code's ms > 10% (and > 0.4 ms) or draw calls > 10%. Not in CI (two exports + ~4 throttled fights).
- Baseline (2f17c0e, this sandbox): sim 0.97 view 1.22 HUD 0.43 = 2.62 ms, 123 draw calls, 1,088 canvas items, 562 sprites, 123 effects.

## Q7. Manual pass on his devices (what tools can't judge)
A one-page checklist per device (his phone in the browser, his laptop; later the APK): first launch → Patient Zero → each mode once → each menu screen → a long run → results → Upgrades/Lab/Arsenal buys → settings changes survive a reload. For each: does it look right, can you reach everything, does it feel smooth (Show FPS on), anything confusing. He reports with the template:
`[S1-S4] Where (screen/mode) · What happened · What should happen · Steps · Build (menu label) · Screenshot`.

## Q8. Fix rounds and exit criteria
Fix S1/S2 as found; S3/S4 in batches. **Exit (ready for W10 resubmission):** Q1 all green at every size, Q2 20k steps clean, Q3 every mode × Virulence clean with no leaks, zero S1/S2 open, his manual pass done on phone + laptop with no S1/S2.

## Order
Q1 (layout) and Q2 (monkey) first: they would have caught both bugs he hit, and they keep guarding every later change. Then Q3 (soak), Q4 (saves/edges), Q5 (input), Q6 (perf guard), with his Q7 pass alongside once Q1-Q2 are green.
