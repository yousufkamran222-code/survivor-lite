# Session handoff: One Cell Army, formerly Petri Panic (read this first in a new session)

Last updated **2026-12-04** (crazygamesv3: WQ QT tutorial fixes + the deck bonus; next session starts WD, see the "Then (2026-12-03/04)" note in the crazygamesv3 paragraph). Before that, **2026-12-01** at the end of the crazygamesv3 session (see "crazygamesv3 session" below). Before that, **2026-11-28** at the end of the ninth session (see "Ninth session" below: Phase S of the CrazyGames overhaul on branch `crazygames1`). Before that, the eighth session (see "Eighth session" below: the CrazyGames overhaul on branch `crazygames1`). Before that, the fifth long session (see "Fifth session" below). Before that, the fourth session (cosmetics → new-player start → fewer-screens rework → menu carousel + mode picker → skill moves → M3 steps 1-2: store AAB, AdMob + consent). Before that, the third session (Lab phase 1 + abilities → dash/Virulence scaling fix → Lab middle-node rework + shop tier split → balance report + campaign sim → economy fixes → LAUNCH_READINESS + COOP_DESIGN docs → elite/boss threats, lulls/surges → elite/boss HP floors + health bars → evolution-strength shop upgrades → UI overhaul steps 1-6 ("glossy chunky": design system, motion, level-up, HUD, results, art) → evolution tiers bias level-up offers → kill feel (CC0 sounds, hit squash, gold crits, MEGA KILL)). It is the complete working context: who the owner is, how we work, how the code is built, every gotcha we hit, the current balance, the feedback history, and what comes next. `CLAUDE.md` is the short rulebook; this is the long version. `docs/HANDOFF.md` is the **original** planning handoff from before any code existed. It is historical context only; where they differ, this file wins.

**Experimental overhaul (2026-12-20): START HERE.** Branch **`experimental-overhaul`** (from `ccr-07a4afab-eu5y9r` at `eac9268`). Yousuf, before going to sleep: full freedom to make the game a lot better (performance, gameplay, balance, combat, visuals), CrazyGames first, Play later; don't stop to ask; he can revert to the previous branch. Everything built, the numbers and how to revert are in `docs/EXPERIMENTAL_OVERHAUL.md`; ask him its "Still to check" questions first.

**crazygamesv3 session (2026-12-01): the third CrazyGames overhaul.** Branch **`crazygamesv3`** (made from `crazygamesv2` at `b311021` on his request; work and push only there). Plan, his decisions, per-step results and a **"Resume here" box**: `docs/CRAZYGAMESV3_PLAN.md`. His list: performance, UI/UX, the Arsenal ("trash" to equip/unequip), a proper desktop main menu, polish, Virulence beyond numbers, a better Lab, a Hints/Tips wiki. **His decisions:** hub menu = Claude's pick; Arsenal slot 1 = start weapon with click-to-swap + drag; Virulence: **keep every current number, add new curveballs only from V4** (he picks 7 of the 11 candidates in the plan's §6, still open); Lab: **decided 2026-12-03 and built as W9** (D-050); polish: every idea in §5 except #8 (already exists); tips menu name **Handbook**. **Built (one commit each, all pushed, each build uploaded to light213/petri-cg):** W1 late-game benchmark (Shift+F9 / LATE-GAME TEST / `bench_cost.gd --late`) + auto quality (`AutoQuality`, `balance.perf.auto_quality`; tier 0 = today's look); W2 desktop menu hub + Mode Select; W3 desktop screens use the width (Upgrades 7 columns, Settings two columns, Settings fits a 16:9 phone again); W4 Arsenal loadout. **His one test note:** the desktop Lab side panel (first W3 version) was bad → the popup is back; the cause of the "weird" look was the hub widening the shared menu column (fixed: the hub builds its own box). **Gotchas found:** anything built inside `_menu[1]` must not change that column's own size (it is shared by every menu screen); a GDScript test/check script that uses autoload names must live under `res://` (a scratchpad script fails to compile); the sound counter in `bench_cost` uses wall-clock gaps, so sounds/s there is a trend only. **Then (same day, new session):** his notes on W1-W4 → Arsenal hold/drag made clear (banner + CANCEL, slot bands, swap preview, drag card, SWAP IN removed) and Show FPS moved under the top panel; then **W5 the Handbook** built. **Then (2026-12-02):** W6 Virulence curveballs (his "your picks"; stacking + an eased damage ramp at V7-V10; Nucleus V9-V10 got harder because nucleus damage never used the Virulence damage ramp). Then W7 polish (all 11 of his picks, overhaul only). **Then (2026-12-02/03):** W8 performance parts 1-3 from his phone's benchmark lines (web sound budget, HUD rebake throttle, bolt streaks, packed particles, inlined grid keys; his phone late fight 38 -> ~41 fps); he declined cuts that lower quality and **paused W8 until he benchmarks a Chromebook** (D-049: CrazyGames' players are mostly on computers). **W9 the Lab rework** (D-050, overhaul only, `balance.overhaul.lab`): bigger Toxin/Membrane numbers, Inflammation replaces Feed (refunded), Recoil hurts, Biofilm shockwave, Thick Skin ram, MUTATION every 3rd level-up, +1 Gene per Mother Cell kill. Bot (V5, half shop): Toxin 58-67% -> 92-100%, Membrane 79-92% -> 96%, Genome 63-71% -> 46-54%; his playtest decides whether Toxin needs a trim. **Next: his playtest of W9, then W10 (cheats off, zip, resubmit).** Tests: 432. Gotchas (W8/W9): the browser's own sound start is the cost of `sfx.play` (reusing players doesn't help); particles use unseeded randomness, so two runs never match pixel for pixel; a SceneTree tool script (ui_shots) must not type a variable as a class whose script uses autoloads (`LabScreen`), or it fails to compile; a level-up card named Adrenaline already exists (dash passive), so check names against `upgrades.json` before naming a Lab node. Gotcha: a new `class_name` script needs `godot --headless --path . --import` once before tests/tools see it. **Then (2026-12-03/04): WQ + QT + the deck bonus.** WQ Q1-Q6 built (layout checker, monkey, soak, saves/edges, input/web, perf guard; bugs B-001..B-009 fixed, `docs/BUGS.md`, `docs/QA_PLAN.md`). He hit a **tutorial softlock** (B-010: Immune Surge used just before its beat → the beat refilled an unusable meter and froze the run forever) and called the tutorial broken ("DASH NOW weird and unsynced", B-011) → **QT** built: `Tutorial.can_act` (a tap beat only freezes while its button works), `meter_locked` (the Surge meter can't fill before its beat), `FREEZE_MAX_S` 10 s (real time via `poll(w, delta)`), a guarded Lancer (spawn `"guard": true`: can't die, hurries to you) with slow motion through its wind-up and the freeze on the impact (`freeze_on: "impact"`, `pause_text` "DASH NOW!", `done.pop_guard`), player-style tests (on cue / mash / late / never) in `test_onboarding.gd`, `tools/qa/tutorial_shots.gd`. **Deck bonus** (his request 2026-12-04): Classic gold ×1.85 → ×1.5; `balance.deck_bonus` tiers per number of equipped weapons, each a set of run stats added like the shop bonus (`Arsenal.add_bonus` in Main's run start; overhaul builds only, where the deck exists): 1 weapon +60% gold +2 free rerolls, 2 weapons +40% +1, 3 weapons +20%, 4 none; hidden `weapon_offers` (×2.15 / ×1.55: 65% / 70% of level-ups offer a deck weapon, his targets); ARSENAL shows a live tier strip. More small-deck buffs = more keys in a tier (validated). His pick for more small-deck rewards: rerolls (done) + goals, which grew into **phase WD** (dailies overhaul + a cosmetics tab per weapon + small-deck achievements/mastery styles; `docs/CRAZYGAMESV3_PLAN.md` "WD", 5 open questions for him). He prefers no balance sims unless he asks (D-046); quick offer-odds measurements are fine. Gotcha: a `"` inside a `_doc` string in balance.json breaks the JSON (every test then fails with odd World errors); check with `python3 -c "import json;json.load(open('data/balance.json'))"`. Gotcha: in a `-s` tool script, change the profile after Main is ready (Save loads after `_initialize`). **Then (2026-12-04): phase WD built and checked** (`docs/CRAZYGAMESV3_PLAN.md` "WD", D-052): D1 per-weapon stats + small-deck records (Profile v10, `World.kills_by`), D2 grouped dailies (`missions.daily`), D3 per-weapon styles (old sets split into pieces, owned/equipped sets carry over without a migration, 8 Mastery styles), D4 five small-deck achievements; his notes → dailies made harder and claimed by hand; D5 check found B-012/B-013 (old crashes, fixed); his playtest found B-014 (weapon/mode dailies showed 0 progress, fixed). Gotcha: a daily with a parameter is stored under `template:param` (`Missions.key`); read progress through `Missions.progress`, never `st.progress[m.id]`. Gotcha: the Handbook can show a different entry per build (`"overhaul": true` / `"plain": true`).

**Between (2026-11-29/30): the crazygamesv2 overhaul** on branch `crazygamesv2` (weapon deck + 4 new weapons, white-cell wording, Disinfection, opening stages, stains, balance pass B1-B3, CrazyGames SDK v3 via `Portal`): see CLAUDE.md "Now" and `docs/CRAZYGAMESV2_PLAN.md`.

**Ninth session (2026-11-28): Phase S, after his first overhaul playtest.** He played the overhaul build: better than before, "could still use a lot of work". His three notes: (1) **performance**: "a very simple game concept", so it should be lighter to draw/run, **without downgrading any looks**; (2) **evolutions**: Cytotoxic Storm and Immune Wall (antibodies) are very clear, Fever Spike and Neural Storm aren't and feel weaker: **VFX + SFX only, balance is fine**; (3) **desktop menus**: arrow keys should navigate everything smoothly and satisfyingly, no mouse. Plan + per-step results: `docs/CRAZYGAMES_PLAN.md` **"Phase S"** (S1-S8, one step per "next", same rules as Phase R: branch `crazygames1`, overhaul-only looks behind `Main.overhaul` with numbers in `balance.overhaul`; perf work that changes no pixels and keyboard navigation go to all builds). He confirmed: **work and push on `crazygames1`** (this session's own branch `ccr-09d1ab43-lun38c` holds only the first plan commit). Built: **S1** measuring (`tools/sim/bench_cost.gd`; the cloud renderer is software, so GPU time can't be measured here), **S2** slim web engine (`tools/web_engine/`, rebuild with `build.sh` when `GODOT_VERSION` changes; it must keep deprecated APIs (`Image.create`) and Brotli (the built-in WOFF2 body font)) + cached HUD key chips, **S3** Fever Spike, **S4** Neural Storm, **S5** evolution sounds/kill marks/reveal. Bot sim byte-identical after every step; 346 tests. `build/crazygames.zip` was rebuilt at the end and sent to him for a playtest (he asked for it after S5). **Slip to know about:** after S2 the itch build was pushed from this branch (CLAUDE.md says push itch after each change; the eighth-session note below says not from this branch). It runs with the overhaul off, so it looks like before, but it is the `crazygames1` code on the slim engine. Re-push from his main branch if he wants the old one back.
**Cheat menu (end of the ninth session, his request):** a temporary CHEATS menu on the CrazyGames build (`balance.crazygames.cheats`, F2 / ` / the bottom-left button / pause menu; `scripts/core/cheats.gd`, `scripts/ui/cheat_menu.gd`, PIPELINE 2026-11-28). A new zip with it went to him. **It must be switched off (`cheats: false`) before any upload to CrazyGames.**
**S6 built (same day, on "next"):** keyboard menus foundation (`KeyNav`, CRAZYGAMES_PLAN "S6 done"). He'll send the zip playtest notes later. Then **S7** (every screen by keyboard, `tools/ui/key_walk.gd`). He asked how to build the zip himself: Actions → "CrazyGames build" → Run workflow on `crazygames1` (artifact = the uploadable zip), or locally `tools/crazygames_build.sh` with Godot 4.7.2 + export templates. Then **S8** (measured against S1: no extra cost; zip rebuilt and sent). **Phase S complete.** His playtest notes → lightning weight, bolts start at the membrane (he rejected launch pods: keep the player cell clean), Style preview in the overhaul art (PIPELINE 2026-11-28 "His playtest of the Phase S zip"); zip sent. Next: his notes on it, then cheats off + resubmit.
**Where the ninth session stopped:** S6 next (keyboard menus foundation), then S7, S8; briefs at the end of CRAZYGAMES_PLAN Phase S. Ask for his notes from the zip playtest first (sounds can't be heard in the cloud: the new `fever`, `fever2`, `neural`, `storm`, `wall` were only checked by their spectrum). Review tool for evolutions: `showcase.gd --shot fever|neural|storm|wall --crazygames`.

**Eighth session (2026-11-27): CrazyGames rejection → quality pass.** CrazyGames QA rejected the build (generic template; only line: "overall quality does not yet meet the expectations"). Yousuf sent a reply asking for specifics and about resubmitting (no answer yet). A first-minute audit of the export in Chromium found 6 problem areas (tutorial feels like dying, too many interruptions, empty screen, clumsy desktop level-up, small UI issues, weak visual punch). **He asked for all of it fixed for the CrazyGames build on a new branch `crazygames1`** (made from the newest branch `ccr-7661443c-lfpjhc`, which is ahead of his main branch by 2 commits). Plan + per-step status: `docs/CRAZYGAMES_PLAN.md` "Phase Q"; dated log: PIPELINE. **Work and push only on `crazygames1`**; don't touch his main branch until he says. **Status at the end of the session: Q1-Q7 all built and pushed** (one commit per step, each with its docs); tests 338/338. Any-build changes (harmless): 1-4 pick level-up cards, Space/Enter/E continue a chest, the coach line is cleared under overlays. Everything else only on the CrazyGames build. `build/crazygames.zip` was rebuilt in the cloud container (gitignored; rebuild with `tools/crazygames_build.sh`). **Next:** his playtest of the zip; CrazyGames' reply to his email; then resubmit as a new version and/or carry some fixes to Android (his call). Test count in §0 step 3 is now 338. Later the same day he said Q alone probably isn't enough to get approved: **Phase R** (a bigger overhaul, R0-R8) is planned in `docs/CRAZYGAMES_PLAN.md` with 4 open decisions for him; nothing of R is built yet. **His decisions (same day):** (1) the whole overhaul is CrazyGames-only behind one toggle (`balance.overhaul.all_builds`) so every build can get it after approval; (2) he won't playtest until the overhaul is done, direction is Claude's call, he says "next" to advance; (3) the Play launch waits until CrazyGames approves. Built right after: the toggle (`balance.overhaul`, `GameData.overhaul_on/apply_overhaul`, `Main.overhaul`; Phase Q's prologue/presentation/tagline moved into it) and R7 (key hints need a real mouse). Then on "next": **R0b + R1 built** (dark-field art; see CRAZYGAMES_PLAN Phase R). R2 built too (desktop view 820 world units tall, spawn box y 470). R4 built (hot start: `balance.overhaul.hot_start`, PLAY CLASSIC after it). R3 built (desktop two-column menu/results, wide shop/Style grids, dark-field menu background).
**Where the eighth session stopped (read this, then CRAZYGAMES_PLAN "Remaining Phase R steps"):** branch `crazygames1`, everything committed and pushed; 343 tests pass (after R5). Built: Q1-Q7 (first-minute fixes), R-T (the overhaul toggle), R0 (reference), R1 (dark-field art), R2 (desktop camera 820), R3 (desktop menus), R4 (hot start), R7 (key hints need a mouse), R5 (ninth session: teal square fixed, weapon spectacle), R6 (web perf measured: no regression), R8's build side (covers, trailers, zip; `build/` excluded from exports). **Left: his playtest of `build/crazygames.zip` (incl. F9 benchmark lines from his PC + a weak laptop), outside players, CrazyGames' reply, upload as a new version (`docs/CRAZYGAMES_SUBMISSION.md` "Resubmitting"). Then fix what he finds on `crazygames1`.** The kit lives only in the container (`build/`): remind him to download it; it can be regenerated from `tools/footage/` (~1.5 h). He says "next" (or "go") to start the next step; do one step, verify it visually (footage/ui_shots/Playwright), update CRAZYGAMES_PLAN + PIPELINE + this note + CLAUDE.md "Now", commit, push to `crazygames1`, and report in a few lines with images. He won't playtest until the end, so don't ask him to test in between. Nothing is pushed to itch from this branch (it would replace his live playtest build) unless he asks. Tip: `tools/footage/showcase.gd --crazygames --every 60` renders real gameplay frames to check art; the unit tests don't compile `main.gd`/`world_view.gd`, so always render once after view changes (since R1 `test_game_scripts_compile` at least catches parse errors there). He also confirmed the WASD hint is meant for CrazyGames desktop only (true today: `show_keys` = CrazyGames landscape; R7 tightens it to a real mouse so a sideways tablet keeps touch hints).

**Seventh session (2026-11-26): submitting.** Session branch `ccr-7661443c-lfpjhc` (same base as his main branch). Fixed two web bugs found by playing the CrazyGames export in Chromium (desktop + phone): the level-up stat arrow `→` was a missing-glyph box in every web build (neither font has it; now `»`, plus `test_text_glyphs_exist_in_fonts`), and the pause button's "P" key chip showed on portrait phones. Built `build/crazygames.zip` (42cd048) and pushed itch. **He uploaded to CrazyGames** (form: progress save "No" (local saves only), mobile portrait, no multiplayer, no SDK mute) and is sending it to QA. The portal warned the build counts as 44.1 MB (no SDK = total uncompressed size), so it can't be on the **mobile homepage** (< 20 MB): agreed to add a minimal SDK later (**`docs/CRAZYGAMES_PLAN.md` A6**, not started until he says). Play Console: verified; he was choosing **trader status** (advised Trader, since the app shows ads; EU listing then shows his contact details). Still waiting on: his privacy-page contact email (he wants a different address from his Gmail), whether to fast-forward his main branch.

**Sixth session (2026-11-15 → 2026-11-17): CrazyGames + store kits.** All work is on his main branch **`claude/bold-brown-h48pfg`** (moved there from `ccr-122e1e16-0x1u2g` with his OK; work there from now on). Built, in order:
- **CrazyGames web build** (D-047, `docs/CRAZYGAMES_PLAN.md`): a separate export (preset "CrazyGames", custom feature `crazygames`, `GameData.is_crazygames()`; nothing else reads it, enforced by a test): debug forced off, `NoAdBackend` (Basic Launch has no ads), SKIP TUTORIAL in a first Patient Zero, Esc unused, page-scroll keys blocked. **Landscape desktop layout**: canvas 960 tall (`crazygames.landscape_ui_height`), screens fit (`UiKit.trim/tall`, `Main._fit_overlays`), a wider dish (`landscape_view_height` 960 world units) with spawns pushed out for landscape runs only (`crazygames.landscape`, sim-checked) (Phase Q, 2026-11-27: spawns on a box just outside the view, `perf.spawn_box_x/_y`), key chips on HUD buttons + desktop wording (`crazygames.desktop_text`), P pauses, hover feedback on every button with a real mouse (`UiKit.hover_feedback`). Phones on CrazyGames stay portrait.
- **Checks**: `tests/test_frame_rate.gd` (60 vs 144 Hz), the runner reports broken test files instead of hanging, render bench at 1920x1080.
- **Footage pipeline** `tools/footage/` (`showcase.gd` scripted shots of the real game → frames, `edit.py` clips + trailers, `cover.py` titles; Main has one hook, `autopilot`). **CrazyGames kit** (`build/store_kit/`, gitignored: 3 covers, 16:9 + 2:3 trailers, raw clips; page text `docs/CRAZYGAMES_SUBMISSION.md`). **Play kit** (`build/store_kit/play/`: icon, feature graphic, 6 screenshots; text + form answers `docs/PLAY_LISTING.md`).
- **Launch cleanup**: adaptive app icon (`tools/build_icon.py`, in both Android presets), shared rising versionCode (`tools/version_code.sh`), privacy policy page (`site/privacy.html` → Pages, Settings link), honest Profile save line.
- **Waiting on Yousuf**: (1) CrazyGames account + terms + upload (his checklist is at the end of `docs/CRAZYGAMES_SUBMISSION.md`); (2) put his contact email in `site/privacy.html` (`CONTACT_EMAIL`) and run **Actions → GitHub Pages web build** (it refuses to deploy while the placeholder is there, and a store.yml build signed with the upload key fails until the page is live); (3) Play Console verification, then the closed test (12+ testers × 14 days). CrazyGames Full Launch work (SDK ads + Data-module saves, plan B1-B3) **only if invited** after the Basic Launch (his call: wait). `build/store_kit/` lives only in the cloud container: he should download it; it can be regenerated with the tools above.
- **Co-op (D-048, 2026-11-19)**: still **after launch**. Free networking only: Cloudflare Durable Objects WebSocket relay (cross-play Play + CrazyGames), WebRTC P2P as the fallback; `docs/COOP_DESIGN.md` §3/§6. Scope and upgrades/rewards are to be discussed later.
- **Next for a new session**: ask for his CrazyGames Basic Launch numbers / playtest notes; then Firebase (M3 step 3, needs his `google-services.json`) or game work (backlog §10).

**Fifth session (2026-11-14 → 2026-11-15): where we stopped.** All work is committed and pushed to **`ccr-122e1e16-0x1u2g`** (the branch this cloud session was assigned) and is on itch.io; APK runs #62-#72 are signed with his upload key (they update in place; the Play Store version won't update over them, uninstall once when switching). At the end, with his OK, **his main branch `claude/bold-brown-h48pfg` was fast-forwarded to include all of it** (§0 step 4). In order:
- **Launch admin:** marketing plan (`docs/MARKETING.md`), leaderboard/co-op direction (D-043), keystore secrets done (SETUP §2 rewritten for Windows), Play Console account created and **waiting on Google's verification**. Store kit / privacy policy / name / Firebase deliberately **after** the game work (D-045). A story/campaign idea was discussed and **dropped** ("maybe for a different game"); the mindless-fun concept stays.
- **Polish A-C** (PIPELINE 2026-11-14): Afterimage decoy drawn (it worked, it was just invisible); first-open UI warm-up (the first level-up hung 1-2 s on his phone); tutorial pass B (D-044: tap beats pause instead of slow-mo, UPGRADE taught on the first level-up, the dash prompt waits for the Lancer's real lunge, elite pointer, fading text); UI bugs (Lab last row, evolution chip text).
- **Performance** (`docs/PERF_PLAN.md`): round 1 (HUD panel baked into a texture via `BakedLayer`, fixed-size animated text `_stext`, Settings → Graphics Sharp/Fast, leaner view loops, `balance.web` caps), benchmark v4 with a `PROF` line (`Prof`), round 2 (allocation-free bullet hits, one-pass particles), round 3 (all `draw_circle` → `_dot` textured quads). His phone (APK, 120 Hz): ~99-109 fps, CPU-bound (Fast ≈ Sharp); web ~43 fps (browser-bound). Native C++ (GDExtension) was offered as the next step and **not** chosen (headroom is fine).
- **Game work** (D-045/D-046): daily missions (`data/missions.json`, `Missions`), NEXT card on results, Side Effects (trade-off level-up cards, tuned once by him), Pandemic Strain (Outbreak shop upgrade) + 4 extra tiers on HP/resist/weapon speed/move, Symptoms (V5+ only, made readable after his feedback), Side Effects listed in the BUILD screen.
- **Economy:** `tools/sim/economy_sim.gd` + `economy_report.py` → `docs/ECONOMY_REPORT.md` (gold budgets × buying strategies × Virulence, plus campaign runs-to-budget). Findings led to his fixes: per-minute Genes now **losses only** (wins used to get both), Infection damage ×2.0 + spitter weight 3.75, Nucleus HP ×1.2, Classic gold ×1.85. The report was **re-run at the end of the session** with all of this in (see the report's date header).
- **Working preference (new):** don't run complex or lengthy tests/sims unless he asks (unit tests before commits are fine). He wants numbers on request.
- **Open decisions for him:** Lab/Virulence pacing after the re-run (does V10 still come too fast?), smoothing uneven Virulence steps, and his playtest notes on everything above (questions in §10).

**Before that (2026-11-14): polish while Play Console verification runs.** He set up the keystore secrets and has started the Play Console account (waiting on Google; store kit/privacy policy on hold until then). He asked for a polish pass; agreed plan: **A** quick fixes (done: decoy drawn, first-open UI warm-up; PIPELINE 2026-11-14), **B** tutorial pass (done 2026-11-14, D-044; he tests A and B together), **C** UI bugs (done 2026-11-14). Then he asked for a **performance analysis** (web felt slow even early): `docs/PERF_PLAN.md` (HUD is ~125 of ~170 draw calls; animated font sizes cause hitches; native-resolution drawing; a 6-step plan, **all six built 2026-11-14**: fixed-size animated text, baked HUD panel (`BakedLayer`), Settings → Graphics Sharp/Fast (Fast default on web only), leaner view loops, web-only visual caps. Draw calls 173 → ~90. Needs his phone benchmark lines (web + APK) to confirm). He skipped the HUD tidy and the balance check ("balancing is fine": he can't win Classic V1 with no upgrades but wins after 2-3 runs, doubling gold with ads). **Pass B brief (his words + probe):** "the tutorial is kinda bad and unsynchronized", "doesn't teach the game properly", and the UPGRADE prompt only comes at level 3-4 (natural level-ups during the `fire` beat are banked silently before the `upgrade` beat). Slow-mo: his pick **(b)**: a short full pause for button-tap beats (UPGRADE, OUTBREAK), no slow-mo for the dash; time the dash prompt to a real threat (`_perfect_threat()`), so it doubles as a Perfect Dodge; fade prompt text; point at the elite; tighten dead stretches. Also D-043 (leaderboards: 4 boards in Play Games UI; Daily Outbreak after launch; co-op ASAP after launch with the AI partner shipping alongside).

**Before that (2026-11-11):** Everything is pushed (`03b57f0` + this doc commit) and on itch.io; last APK runs #52-#61, store AAB runs #1-#2 (throwaway-signed: never upload). Built this session, all **waiting for his playtest**:
- **Cosmetics** (D-038): STYLE screen, 96 items (13 skins, 61 weapon styles across a tab per weapon incl. 8 Mastery styles (WD D3), 14 pop styles with their own kill sounds, 8 dash trails).
- **New-player start** (D-039 → D-040 "seamless", his pick "fewer screens only"): Patient Zero prologue (14 beats: build paths, dash timing, Overdrive, elite/chest, evolution, streak, Outbreak, Mother Cell; medals, Gold = Prototype skin), staged menu unlocks announced by a fading banner + NEW badges (no popups), short coaches on the first Infection/Swarm/Nucleus run, build hints on level-up cards for 15 runs, ad prompts after 3 runs.
- **Menu redesign**: a swipeable mode carousel with page dots; tapping the centre mode card opens a clean mode picker; Virulence pill on the card; no full-menu fade when changing Virulence.
- **Skill moves** (D-041, `balance.skill`): Perfect Dodge, Overdrive (4 quick dashes → ×2 speed + invulnerable, keeps Slipstream ramming), streak buffs (a hit restarts the power), Perfect Loop (×2 claim XP only), Clutch Claim (stun inside). Taught by one-time skill hints.
- **M3 step 1** (store build) and **step 2** (AdMob with UMP consent, test IDs, menu "+75" chip 3/day). D-042 holds his M3 choices.

**Next agreed: M3 step 3** (Firebase Analytics + Crashlytics behind `Analytics`; he must create the Firebase project and add `google-services.json` as a CI secret first; check a Godot 4.7-compatible plugin), then **step 4** Play Games behind `Online` (needs his Play Console account). Play Billing after launch. Alongside: marketing (`docs/MARKETING.md`, written 2026-11-11). Open with: ask for his playtest notes on the items above (questions in §10).

**Earlier (2026-11-06, later):** **Cosmetics** built (D-038: STYLE screen, 44 items in 4 categories incl. dash Trails and 12 distinct kill sounds, challenge/gold/prestige unlocks, dev toggle), waiting for his playtest. Agreed order after it: **new-player start** (Classic first, progressive mode unlocks, hide Virulence until the first clear, no early ad prompts), then **M3** (AAB, AdMob + UMP, Firebase, cloud save, Play Billing for paid cosmetics), alongside an **Instagram account + marketing plan**.

**Where we stopped before that (2026-11-06):** everything Yousuf asked for is built, pushed (`926f154` and later doc commits) and on itch.io; the last APK is run #51 (before the kill-feel commit, so build a new one when he asks). He said **"balancing seems fine for now"** (early game maybe a bit hard; his idea: a "watch an ad for gold" button on the main menu later). The newest work, waiting for his playtest: the **kill feel** pass (CC0 squelch sounds, hit squash, gold crits, MEGA KILL) and the **UI overhaul**. No new feature is agreed yet: ask him what's next (open kill-feel ideas he hasn't picked are in §10).

---

## 0. First 10 minutes in a new session (checklist)

**Newest (2026-12-23): the game is "One Cell Army" (was briefly "Chompocyte") and the current work is on branch `experimental-overhaul`** (the CrazyGames campaign overhaul; push only there). Read `docs/EXPERIMENTAL_OVERHAUL.md` first; it supersedes steps 4-5 below and the older priorities in §10. Tests: 543. Playtest upload: `tools/cg_push.sh <butler>`.

1. Read `CLAUDE.md`, then this file, then skim `docs/PIPELINE.md` (dated log) and `docs/ROADMAP.md` (plan).
2. Set up the tools (section 3). Godot 4.7.2 + export templates, then `godot --headless --path . --import` **twice**.
3. Run the tests: `godot --headless --path . -s res://tests/run_tests.gd` should report **480 tests, 0 failure(s)** (as of 2026-12-04, after the WD docs pass, branch `crazygamesv3`). Some `ERROR: Parse JSON failed` lines are expected: one test deliberately corrupts a save file.
4. **Branch check (2026-12-01): the current work is on branch `crazygamesv3`**: `git fetch origin crazygamesv3 && git checkout -B crazygamesv3 origin/crazygamesv3`, work and push there only (a new session may be assigned a `ccr-...` branch: he asked for `crazygamesv3`). The older notes below are history. (Before:) **the work was on branch `crazygames1`** (the CrazyGames overhaul; isolated from his main branch so he can revert): `git fetch origin crazygames1 && git checkout -B crazygames1 origin/crazygames1`, work and push there only. His main branch `claude/bold-brown-h48pfg` is behind it and untouched; don't merge or fast-forward until he says. (History:) the fifth session worked on `ccr-122e1e16-0x1u2g` and, with his OK, fast-forwarded his main branch `claude/bold-brown-h48pfg` to it at the end (2026-11-15). Check `git merge-base --is-ancestor bb05bb8 origin/claude/bold-brown-h48pfg` succeeds. If a new session is assigned another branch, work there and fast-forward main at the end only when he says so. Then: `git status` / `git log --oneline` should show the branch `claude/bold-brown-h48pfg`: **Yousuf's main branch** (the default branch). A new cloud session may be checked out on a session branch (e.g. `ccr-...`); Yousuf wants all work on `claude/bold-brown-h48pfg`, so check it out (`git fetch origin claude/bold-brown-h48pfg && git checkout -B claude/bold-brown-h48pfg origin/claude/bold-brown-h48pfg`) and push there.
5. **Next agreed work (2026-12-04): Q7** (his manual pass; write the checklist first, `docs/QA_PLAN.md`), then Q8 and W10. Phase WD is complete (`docs/CRAZYGAMESV3_PLAN.md` "WD"). Then Q7/Q8 (`docs/QA_PLAN.md`), then W10. (Older:) **Next agreed work (2026-12-01): W6 Virulence curveballs (his 7 picks first)**, then W7-W10 of `docs/CRAZYGAMESV3_PLAN.md` (read its "Resume here" box). He says "next" for each step; after each step upload the playtest build with `tools/cg_push.sh <butler>` and send screenshots. (Older:) **Next agreed work (2026-11-28): the next Phase S step of the CrazyGames overhaul** (S6 keyboard menus, then S7, S8; `docs/CRAZYGAMES_PLAN.md` Phase S). Phase R is done. The Play launch, Firebase and Play Games wait until CrazyGames approves (his call). He isn't playtesting until the overhaul is done.
6. For web builds and the APK, see §3 "CI and builds": install butler + the web export templates, push with `tools/web_push.sh` after every change, dispatch `android.yml`, and give him the run URL without waiting on CI.

---

## 1. The owner and how to work with him

- **Yousuf**, an A-Level student in Karachi. About 6-8 hours a week, with pauses around exams. Solo: no team, no artist. Weak PC (GTX 750 Ti); tests on his Android phone (and ideally a cheap one).
- Goals: a real shipped, monetised Android game with analytics, both for income and for university applications (CS, scholarships). He wants to **move fast but end up genuinely polished**.
- **Communication style that works:**
  - Concise and concrete. Lead with what changed and what he should test.
  - Use tables for options and for "your note → change".
  - End with numbered questions for his next playtest.
  - After every change: push the **web build to itch.io** (`tools/web_push.sh`; he plays at light213.itch.io/petri and checks the build SHA at the bottom of the menu) and give the **APK link** (the Actions run URL; since run #62 APKs are signed with his upload key and install as updates). Don't sit waiting on CI: GitHub's queue has been slow; he asked why a task took 15 minutes once.
  - Quote sim numbers before and after any balance change, briefly, **but don't start complex or lengthy sims/tests unless he asks** (2026-11-15; unit tests before commits are fine). Say what you didn't run.
  - APKs are now signed with his upload key (since run #62): they install as updates, no uninstall needed.
- **He decides the design; you propose.** On open design questions, give 2-4 options with a clear recommendation (AskUserQuestion works well for multi-choice). When he says "go ahead with it", implement fully. When he says "discuss"/"plan"/"don't implement", **only plan**.
- He prefers **minimal, surgical changes** over rewrites, and data changes over code changes.
- He playtests by playing on his phone and reports qualitative notes (e.g. "the ranged enemy seems way more powerful", "too easy once I had a swarm", "fps dropped to 20 with lots of effects"). Treat his notes as ground truth over the bot.
- He plays the web build on itch.io (restricted page, account `light213`, project `petri`) and installs APKs from Actions artifacts. On the web build he uses Settings → DEVELOPER (code 1289) → +10,000 gold / all Virulence levels to test. He added the **keystore secrets on 2026-11-14** (signed upload-key builds now) and created his **Play Console account** (waiting on Google's identity verification as of 2026-11-15). He has **not** yet set up AdMob, Firebase or PSEB (`docs/SETUP.md` §2 and §4). Remind him when relevant, but don't nag.

---

## 2. Current state (what exists)

**Game:** "Petri Panic" (working title; theme: microbes in a petri dish, you're a white cell with a "you are the infection" angle). It's a portrait one-thumb survivor-lite in Godot 4.7.2 (Compatibility renderer).

| Area | Status |
|---|---|
| Core loop | Drag-anywhere joystick (base locks where you touch), auto weapons, XP gems (x0.7 gain, level-up shockwave), **banked level-ups** (round UPGRADE button in the right column with a count badge; no pausing popups), 5:00 runs with a FINAL MINUTE from 4:00, boss (Mother Cell) at 3:50, Outbreak frenzy button, kill streak, death → revive (rewarded stub ad) → results (highlights card, gold fly-in) → menu |
| Content | 8 enemy types, 4 weapons, 16 shared cards (incl. 5 dash cards, Volatile) + 3 Swarm-only passives, 4 evolutions (with a frozen evolution sequence), elites every 40 s (20 s in the final minute) with chests, 3 rare pickups (vacuum/heal/bomb) |
| Dash | Button bottom-right / second-finger tap / Space. 2.0 s cooldown, charges, Lunge/Afterimage/Adrenaline/Double Flagella cards; Afterimage decoy has its own 6 s cooldown |
| Game modes | **Infection** (bounded dish, loop-claim territory), **Swarm** (kills convert into allies you command: Guard / Hunt / Harvest from a fan-out button left of Outbreak; the run pauses while the fan is open), **Nucleus** (tower defence), **Classic** (open field). Picked on the menu via mode cards |
| Meta | **Gold shop**: 20 permanent upgrades (incl. Pandemic Strain, 2026-11-15), 59,886 gold to max (was 39,736) (tiers split in two in Profile v6; 4 of them are evolution strength, which also bias level-up offers). **The Lab** (Genes from Virulence wins/minutes): 4 branches × 8 nodes (play-changing nodes, a fork, a keystone, an ability node), respec for gold. **Abilities**: Stasis / Engulf / Cloak / Mitosis, one equipped (Abilities screen), button left of DASH. **Virulence 1-10** difficulty ladder per mode (selector on the mode card). **Cosmetics** (STYLE screen): 13 cell skins, 10 weapon styles, 14 pop styles, 8 dash trails; gold / challenge / prestige unlocks; visual only |
| Progress | `Profile` (v10: per-weapon stats `weapon_stats` + small-deck wins `deck_wins` (WD D1); v9 bought weapons; v8 cosmetics bought, onboarding flags, menu-ad count in settings): lifetime stats incl. best kill streak, per-mode Virulence cleared/selected, Genes + Lab + equipped ability, per-mode records, 28 achievements (5 small-deck ones, WD D4), run score, NEW BEST, Profile screen. Versioned JSON save with backup and legacy import |
| Online | `Online` facade + stub (leaderboards/achievements/cloud API). **Play Games not connected yet**, planned for after M3 |
| Polish | **"Glossy chunky" UI** (2026-11-06): glossy 9-slice buttons with press squash, Lilita One display font, cards, staggered entrances; redesigned level-up (category frames, now→next stats, slide-in, pick animation), HUD (top panel, weapon strip, glossy disc buttons), results (banner, count-up tiles, rewards card); art pass (shaded germs, new floor, glows). Vector icons (IconArt), chest slot-machine, paused build overlay (`BuildScreen`), animated main menu. **Kill feel**: CC0 squelch/impact sounds, hit squash, gold crits, MEGA KILL. Elites have affixes + health bars; the Mother Cell has phases, slam, pull, spiral |
| Onboarding | Patient Zero prologue on first launch (replayable from the menu, medals), staged unlocks (banner + NEW badges), mode coaches, level-up build hints (D-039/D-040) |
| Menu | Mode carousel (swipe/arrows, page dots), tap the card → mode picker, Virulence pill, tiles (Upgrades, Style, Lab, Profile...), gated tiles show how to unlock, Android Back opens a QUIT? confirm |
| Skill moves | Perfect Dodge, Overdrive, streak buffs, Perfect Loop, Clutch Claim (`balance.skill`, D-041) |
| Ads/analytics | `Ads`: real AdMob on Android (`admob_backend.gd`, Poing v5.1.0, UMP consent, Google test IDs unless the store build injects secrets), stub elsewhere; placements revive, double_gold, reroll, between-runs interstitial, menu "+75" chip. `Analytics.event` still prints only (Firebase = M3 step 3) |
| CI | Tests + 4-run balance smoke on every push; web build → itch.io via `tools/web_push.sh` from the session (`web.yml` = manual backup); test APK (`android.yml`, Gradle, test ads, dev tools on) and Play AAB (`store.yml`, dev tools forced off, 16 KB check, Auto Backup) on manual dispatch or `v*` tag; both share `.github/actions/android-gradle` |
| Retention / variety (2026-11-15) | Daily missions (overhaul builds: 10 a day in groups, Genes + a pre-rolled style, claimed by hand on the Dailies page, WD; other builds: DAILY n/3, paid at once; results chips), NEXT card on results, Side Effects (trade-off cards, BUILD screen lists them), Symptoms at Virulence 5+ (Fever, Antibiotics beam, Swarm Burst, Nutrient Bloom) |
| Perf | APK ~99-109 fps on his 120 Hz phone in the benchmark fight (CPU-bound), web ~43 fps; benchmark (tap the build label 5×) prints BENCH + PROF lines; `docs/PERF_PLAN.md`. 60 fps at 170+ enemies on Yousuf's phone (APK). Sim ~0.6-1.0 ms per step on desktop at peak. `debug.show_perf` and `debug.dev_tools` are ON for playtests; turn both off before release |
| Shelved | **Boss Rift** (built 2026-11-04, then switched off: `balance.rift.enabled` false; code, tests and `tools/sim/rift_bench.gd` kept). The Rift Power button/meter is the planned base for Lab abilities |

**Milestones** (`docs/PIPELINE.md`): M0 and M1 done; M2 (feel/balance/fun/UI) ongoing via playtests; **M3 in progress**: steps 1-2 done, step 3 Firebase next, step 4 Play Games. M4-M6 not started (`docs/LAUNCH_READINESS.md` lists the known blockers).

---

## 3. Environment setup (fresh cloud container)

The container is ephemeral. Godot is **not** preinstalled; a new session must install it (about 1 min plus a 1.2 GB template download):

```bash
mkdir -p /tmp/claude-0/godot && cd /tmp/claude-0/godot
V=4.7.2
curl -sSL -o godot.zip https://github.com/godotengine/godot/releases/download/${V}-stable/Godot_v${V}-stable_linux.x86_64.zip && unzip -o -q godot.zip
ln -sf /tmp/claude-0/godot/Godot_v${V}-stable_linux.x86_64 /usr/local/bin/godot
# Export templates (only needed for local web export; CI has its own):
curl -sSL -o templates.tpz https://github.com/godotengine/godot/releases/download/${V}-stable/Godot_v${V}-stable_export_templates.tpz
mkdir -p ~/.local/share/godot/export_templates/${V}.stable && unzip -q -o templates.tpz -d tpl
mv tpl/templates/web_* tpl/templates/version.txt ~/.local/share/godot/export_templates/${V}.stable/ && rm -rf tpl templates.tpz
cd /home/user/survivor-lite && godot --headless --path . --import && godot --headless --path . --import
# butler (itch.io uploads; BUTLER_API_KEY is in the environment):
mkdir -p /tmp/claude-0/dl/butler && cd /tmp/claude-0/dl/butler && curl -sSL -o butler.zip https://broth.itch.zone/butler/linux-amd64/LATEST/archive/default && unzip -q -o butler.zip && chmod +x butler
cd /home/user/survivor-lite && tools/web_push.sh /tmp/claude-0/dl/butler/butler   # export + upload to light213/petri:html5
```
- Run the template download in the background (it's large).
- **Import twice** on a fresh clone. The first pass can error on `preload()` of not-yet-imported wavs, and new `class_name` scripts aren't registered until an import runs. After adding any new `class_name` file, run `--import` before running tests, or you'll see "Could not find type X".
- Python 3 with numpy and Pillow is available (asset pipeline). Node + Playwright + Chromium are preinstalled. `xvfb-run` is available.
- **AdMob plugin:** `project.godot` enables the `addons/admob` editor plugin. Yousuf approved running Godot (import, tests, exports) with it enabled; it downloads nothing because the Android AARs are committed in `addons/admob/android/bin` and `addons/admob/ios/bin/package.gd` is a marker that stops its iOS download. Don't delete either. To update the plugin, the poingstudios repos are public: read them via `git clone` (the API/raw URLs may be blocked by the proxy); release assets for 5.2.0 404'd, 5.1.0 is the version for Godot 4.7.2.
- **Android locally** isn't needed: CI unpacks the Android build template into `android/` (gitignored, ~200 MB). Build APKs/AABs through Actions.

### Everyday commands
```bash
godot --headless --path . -s res://tests/run_tests.gd                      # 307 tests
godot --headless --path . -s res://tools/sim/balance_sim.gd -- --runs 8 --seed 600 --mode classic --json /tmp/claude-0/x.json
godot --headless --path . -s res://tools/sim/bench.gd -- --mode swarm --loaded   # perf per subsystem
python3 tools/build_assets.py                                               # regenerate SFX + bg tile, then --import
```
- **Balance sims:** each run takes ~2-10 s, so 8 runs take about 1-2 min. Run 3 seeds in parallel (`600 700 800`), each `--runs 8`, in the background, then wait with an `until [ -f ... ]; do sleep 5; done` loop. Modes: `--mode infection|swarm|classic`; `--meta` = every permanent upgrade maxed. The output JSON has p10/p50/p90 time, win_rate, level_p50, mean kills/chests/evolutions/infected/conversions/peak_allies, death_causes, and `upgrade_mean_time` (mean survival of runs that owned each upgrade).
- Sim also reports `mean_sec_per_level` and `mean_levels_by_2min` (level-up pace).
- Tuning without editing data: `--set conversion.ally_damage_mult=2.5,difficulty.damage_taken_mult=1.8` (dotted balance keys, after the mode is applied). Swarm: `--order hunt` makes the bot keep one order. Yousuf's win-rate cap needs **48 runs** (seeds 600-1100 × 8); 24-run numbers swing ±10 points.
- The standard comparison set is seeds 600/700/800 × 8 runs. Quote "before → after" win rate, p50 range and level range.

### Visual verification in the cloud (important: we cannot see the phone)
- **xvfb probe pattern (preferred, fast):** write a throwaway `probe_tmp.gd` in the repo root that `extends SceneTree`. It instantiates `res://scenes/main.tscn` (name it `"Main"`), drives it frame by frame in `_process` (call `main._start_run()`, poke `main.world`, set `main.hud.stick_active/stick_origin/stick_pos` to steer, call `main._open_banked()`, `_pick()`, `_show_shop()`, `_show_profile()`...), and saves screenshots with `root.get_texture().get_image().save_png(...)`. Run it with:
  `timeout 120 xvfb-run -a godot --path . --rendering-driver opengl3 -s res://probe_tmp.gd > /tmp/claude-0/probe/log.txt 2>&1`
  Then **delete `probe_tmp.gd` and `probe_tmp.gd.uid`** before committing, and read the PNGs (combine several with PIL to save tokens).
  - Autoloads can't be referenced by name from a SceneTree script: use `root.get_node("Save")`.
  - xvfb runs at ~100-140 fps, so convert frame counts to game time accordingly.
  - Frame-time measurements under llvmpipe are CPU-rendered, so compare *relative* numbers (`/tmp/claude-0/render_probe.gd` was the pattern: disable vsync, measure ms/frame and worst frame plus `Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME`).
- **Web export + Playwright:** `godot --headless --path . --export-release "Web" build/web/index.html`, serve it with `python3 -m http.server 8765` (run with `run_in_background`), and drive Chromium with `--use-gl=angle --use-angle=swiftshader --enable-unsafe-swiftshader`. Slower; use it only to check WebGL-specific issues.

### CI and builds (GitHub)
- There is no `gh` CLI. Use the GitHub MCP tools (load them via ToolSearch: `mcp__github__actions_run_trigger`, `actions_list`, `actions_get`, `get_job_logs`).
- The Play AAB: dispatch `store.yml` the same way (artifact `one-cell-army-aab-N-<signing>`; it says THROWAWAY until the keystore secrets exist, and that one must never be uploaded to Play).
- After pushing, **dispatch** `android.yml` on ref `claude/bold-brown-h48pfg` (`method: run_workflow`) and give Yousuf the run URL straight away (don't sit polling: GitHub's queue has been slow). Push the web build with `tools/web_push.sh`. To check runs, use the public API:
  `curl -sS "https://api.github.com/repos/yousufkamran222-code/survivor-lite/actions/runs?per_page=4&head_sha=$(git rev-parse HEAD)"` in an `until ... all completed` loop (sleep 20).
- `test.yml` runs automatically on push. Give Yousuf the **Android build run URL**; the APK is the artifact `one-cell-army-apk-N`.
- **Web builds go to itch.io** (since 2026-11-04; GitHub Pages' deploy kept timing out): project `light213/petri`, channel `html5`, restricted page owned by Yousuf. From this session after every change: install the web export templates (`templates/web_*` from the 4.7.2 tpz into `~/.local/share/godot/export_templates/4.7.2.stable/`) and butler (`curl -sSL -o butler.zip https://broth.itch.zone/butler/linux-amd64/LATEST/archive/default`), then `tools/web_push.sh /path/to/butler`. It reads `BUTLER_API_KEY` from the environment (set in the cloud environment settings; never print or commit it). `web.yml` (manual dispatch) does the same from Actions with the repo secret `BUTLER_API_KEY`. The web export is ~44 MB (index.wasm 39.5 MB), too big for hosts with 25 MB per-file caps (Cloudflare Pages). New host = fresh browser save: Settings → Developer → +10,000 gold.
- Push only to `claude/bold-brown-h48pfg` (`git push -u origin claude/bold-brown-h48pfg`). Don't create PRs unless asked.

### Commit conventions
- Commit messages have a clear summary line, then bullets. **Include before → after sim numbers for balance changes.** End with the attribution trailer the system provides, e.g. `Co-Authored-By: ...` and `Claude-Session: ...`.
- Before committing:
  - The tests pass.
  - `grep '"invincible"' data/balance.json` shows `false`.
  - No `probe_tmp.gd` is left behind.
  - `docs/PIPELINE.md` has a dated log entry for the change.
  - SPEC/ROADMAP/DECISIONS are updated if rules or plans changed.

---

## 4. Repository map

```
CLAUDE.md                 Short rulebook (read first). Points here.
GODOT_VERSION             4.7.2 (CI reads it)
project.godot             Portrait 720x1280, Compatibility renderer, autoloads: Save, Analytics, Sfx, Ads, Online
export_presets.cfg        "Web" (single-threaded, include_filter data/*.json), "Android" (Gradle test APK) and "Android Store" (Gradle AAB, custom feature `store`); AdMob editor art/C#/mocks/iOS excluded
scenes/main.tscn          One node "Main" with scripts/game/main.gd. Everything else is built in code.
data/                     ALL tuning (see section 6)
scripts/core/             Pure logic (RefCounted, no Nodes), deterministic for a seed
  world.gd       (1428)   The whole simulation: player, enemies/allies (SoA), weapons, bullets, shots, gems,
                          chests, pickups, dash, territory hooks, conversion, level-ups. Emits events.
  territory.gd   (190)    Dish tiles (64x64), trail, loop-claim flood fill, erosion, dirty list for the view
  spawn_director.gd       Spawn budget curve, enemy pool, scripted events, elite schedule, budget_mult (pressure), hp/damage growth
  upgrades.gd             Stat summing from level tables, offer rolling, GLOBAL_STATS list
  progression.gd          XP curve, run gold, meta bonus/costs/text, run_summary + run_score + metric_value
  profile.gd     (226)    Persistent progress model: stats, records, achievements, merge(), legacy import
  lab.gd                  The Lab rules: tiers, forks, costs, bonus(), full_owned() (pure)
  cosmetics.gd            Cosmetics: unlock/buy/equip rules, look() for the view (visual only)
  tutorial.gd             Tutorial: scripted beats inside a World (start actions, until conditions, prompts)
  onboarding.gd           Onboarding: prologue options/score/medals, staged unlocks + announcements, coaches, card hints, ads gating
  missions.gd             Missions: daily missions (pick by date, progress from run summaries, pay gold; state in settings.missions)
  prof.gd                 Prof: section timers, on only while the benchmark measures (the PROF line)
  game_data.gd            Loads data/*.json, apply_mode() deep-merge, validate() cross-references
  balance_bot.gd          Sim/test "player": dodge, chase loot, loop home in territory, dash, random-ish picks
scripts/game/
  main.gd        (885)    Screen flow and all UI screens (menu, shop, profile, level-up, chest, death, results, pause), input, event → sfx/haptics
  world_view.gd  (438)    Renderer: bg tile, territory texture, SpriteBatches, top layer (player, orbit, rings, chain, numbers, loot, trail), effects, camera shake
  sprite_batch.gd         Same-texture rect batching (NOT MultiMesh)
  shape_textures.gd       Generated textures: enemy blob atlas (16 eye directions), ally cell, disc, diamond, star/square/heart/coin
  cosmetic_art.gd         CosmeticArt: skins (patterns, rainbow), weapon colours, pop bursts + pop sounds, dash trails
scripts/ui/
  ui_kit.gd               Theme, label/button/overlay helpers, icon_card() + Pips
  hud_overlay.gd (221)    XP bar, timer, % infected / swarm count, BUILD button (`build_rect`), Swarm order fan, arrows, toasts, notice, DASH and UPGRADE buttons, joystick, perf readout, Symptoms banner/card; `_stext` (animated text), `_dot` (circles as quads)
  baked_layer.gd          BakedLayer: the HUD top panel + weapon strip rendered to a SubViewport texture only when they change
  icon_art.gd    (170)    All vector icons (upgrades, meta, modes, trophy, sound, gold)
  upgrade_icon.gd         Control wrapper for one icon
  meta_shop.gd            Permanent-upgrade shop: tile grid + per-upgrade popup, buy VFX/sfx (MetaShop)
  lab_screen.gd           The Lab: branch columns, node popup, Genes pill, two-tap respec (LabScreen)
  abilities_screen.gd     Ability cards with EQUIP (AbilitiesScreen)
  drag_scroll.gd          ScrollContainer you drag anywhere (momentum; was_dragged() guards taps)
  menu_background.gd      Animated menu backdrop + hero cell (wears the equipped skin)
  style_screen.gd         StyleScreen: cosmetics tabs, swatches, buy/equip
  cosmetic_preview.gd     Live preview cell (moves, dashes, pops, Melody notes)
  settings_screen.gd      Settings (sound, haptics, fps, privacy options) + Developer rows behind the keypad
scripts/autoload/
  save_service.gd         "Save": Profile ↔ user://profile.json (+ .bak, legacy save.cfg import); old props as pass-throughs
  online_service.gd       "Online": leaderboards/achievements/cloud facade; report_run()
  stub_online_backend.gd  Local-only backend (never signed in)
  ad_service.gd           "Ads": rewarded/interstitial facade
  stub_ad_backend.gd      Fake ad overlay, always rewards
  admob_backend.gd        Real AdMob (Android only, when the PoingGodotAdMob singleton exists): UMP consent, preload, retries, ad_paid
addons/admob/             Poing Studios AdMob v5.1.0 (MIT), Android AARs committed
  analytics.gd            "Analytics": event(name, params) → print + ring buffer
  sfx.gd                  "Sfx": preloaded synthesised wavs, player pool, rate limits
tests/                    run_tests.gd (runner), test_case.gd (asserts), test_*.gd (336 tests as of 2026-11-26; newest: test_frame_rate (60 vs 144 Hz), CrazyGames checks in test_data)
tools/build_assets.py     Synthesises all SFX (sfxr-style) + bg_tile.png (deterministic)
tools/sim/balance_sim.gd  Bot balance runs → JSON report
tools/sim/economy_sim.gd  Gold budget → shop build (cheapest/offense/defense/value) → bot win rate per Virulence; economy_report.py → docs/ECONOMY_REPORT.md
tools/sim/bench.gd        Per-subsystem ms/step during a kiting run (--mode, --loaded)
tools/sim/rift_bench.gd   Boss Rift arena harness: 24 fights, bait vs --nobait (Carrier HP tuning)
assets/processed/         Generated wavs + bg_tile.png (+ .import files, committed). MANIFEST.md lists licences.
.github/                  actions/setup-godot (cached Godot + templates), actions/android-gradle (SDK 36, template, Auto Backup), workflows test/web/pages/android/store
docs/                     SPEC (game rules), PIPELINE (milestones + dated log), ROADMAP (plan), DECISIONS (log),
                          SETUP (Yousuf's manual steps), HANDOFF (original), SESSION_HANDOFF (this)
```

---

## 5. Architecture in depth

### 5.1 World (`scripts/core/world.gd`)
- Constructed with `World.new(game_data_after_apply_mode, seed, meta_bonus)`. Everything comes from data: no tuning numbers in code.
- **`step(dt, move)` order:** time/victory → `_update_player` (dash, charges, decoy, regen, dish clamp) → `_update_territory` (if dish) → `_spawn` → `_rebuild_grid` → `_update_enemies` (enemies and allies, separation every `SEP_EVERY`=3 frames) → `_update_ally_combat` (if allies) → `_update_weapons` → `_update_bullets` → `_update_enemy_shots` → `_process_dead` → `_contact_damage` → `_update_gems` → `_update_pickups` (chests/items) → auto-open level-up **only if not banking**.
- **States:** `playing | levelup | chest | dead | won`. Sims and tests must handle `chest` (call `close_chest()`) and open banked level-ups themselves (`if w.pending_levelups > 0 and w.state == "playing": w.open_banked()`).
- **Enemies are struct-of-arrays:** `e_type, e_uid, e_pos, e_knock, e_hp, e_maxhp, e_flash, e_timer, e_phase, e_dir, e_hitcd, e_rad, e_spd, e_elite, e_team, e_life`. Removal is swap-remove (`_remove_enemy`). **Add any new per-enemy array to `_add_enemy` and `_remove_enemy`.**
- **Teams:** `e_team == 1` are Swarm allies living in the same arrays.
  - `query(center, radius, team=0)` and the targeting helpers (`_nearest_enemy`, `_priority_target`) return hostiles only.
  - **Any loop over `e_pos` must skip allies itself** when it should (territory DoT/erosion, the claim burst and the bot already do). The bot once fled its own allies because of this.
  - `hostile_count()` feeds the spawn cap.
- **Spatial grid:** `_grid` dict keyed by integer `_key(cx, cy)`, CELL 64. Rebuild it after removals (`_process_dead` does).
- **Damage:** `_damage(i, amount, knock, show)`. It applies land buff and Hive Mind multipliers, knock resist (elites resist more), and marks `_dead`. `_hurt(amount, cause)` for the player scales with `director.damage_mult(time)` and armor and respects `debug.invincible`.
- **Weapons** are matched by id in `_update_weapons`: bolt (aims via `_priority_target`: elites/boss first), orbit (also `_block_shots`), nova (`_fire_nova`, Fever Spike double pulse via `_nova_echo`), chain (forks for Neural Storm). Final weapon stats come from `_recompute_stats()`: level tables + evolution deltas + globals (might/haste/amount).
- **Global stats** (`Upgrades.GLOBAL_STATS`): might, haste, move, max_hp, magnet, amount, regen, xp_gain, gold_gain, armor, convert, ally_power, ally_cap, hive, convert_heal, dash_charges, dash_damage, dash_decoy, dash_cd, dash_reset. Sources: owned passives plus the meta bonus. Any new stat must be added to this list (validation enforces it for meta).
- **Level-ups:** `_update_gems` grants XP, `pending_levelups++`, and emits `level_gained`. `open_banked()` → `_open_levelup()` (rolls 3 offers via `Upgrades.roll_offers`, respecting `"modes"` and weapon slots) → state `levelup`. `choose_upgrade(id)` keeps the picker open while picks remain. `close_levelup()` is "Later".
- **Chests/evolutions:** elites and the boss drop chests (`c_pos/c_items`). Touch → `_open_chest(n)` → each item is an evolution if `ready_evolutions()` (weapon at max level + paired passive owned), else +1 level of an owned non-maxed item, else a new item, else a heal. State `chest` until `close_chest()`.
- **Offer odds:** `Upgrades.roll_offers(..., bias)` multiplies weights by `World.offer_bias()`: shop evolution tiers (`evo_<weapon>`) boost that weapon by ×(1 + `upgrades.evo_offer_bias` × share of tiers) and its evolution partner by ×(1 + `evo_partner_bias` × share). Equal tiers give equal odds; no tiers, no change.
- **Kill feel (presentation only):** Main `_on_kill_streak` (random squelch of `Sfx.KILLS`, pitch by radius × streak), `_on_kills` (multikill thump + MEGA KILL detection: `juice.mega_*`, `_start_slowmo`), `elite_killed` → crunch, crit hits → `crit`. WorldView: hit squash from `e_knock`, directional sparks, gold crit numbers (`num_crit_scale`), `mega_kill(at)`.
- **Rare pickups:** `i_pos/i_kind` with kinds `PICKUP_KINDS = ["vacuum","heal","bomb"]`, rolled per normal kill (`balance.pickups.chances`).
- **Dash:** `dash()` uses charges (`p_dash_charges`, `dash_max_charges()`, `dash_cooldown()`), iframes, Lunge hits (`_lunge_hits`), and the Afterimage decoy (`decoy_pos/decoy_t/decoy_cd`, `_decoy_blast`). Enemies (not elites or the boss) within `decoy_radius` chase the decoy.
- **Territory hooks:** the dish clamp, `_spawn_point` avoids land and the outside, land slows enemies, `_update_territory` (trail and claims, DoT/erosion tick), `_on_claim` (40% max HP burst plus claim XP), `_pressure()` scales spawn budget and enemy HP with % infected.
- **Boss Rift** (`balance.rift`, World section "Boss Rift"): `rift_state` NONE/PENDING/OPEN/ACTIVE; `trigger_outbreak()` schedules it. ACTIVE (and the exit `rift_grace`) hand `step()` to `_step_rift()`, which runs only the player, Rift Power, the Carrier (`_update_rift_boss`: drift, spread, Seeker Phage `m_state` 0-3), weapons, bullets, shots and contact damage; everything else in the World is untouched (frozen). The arena is `RIFT_CENTER` (100000, 0); `_in_dish` clamps to it. The Carrier is a "boss" enemy identified by `rift_uid` (own colour/name/AI; `_process_dead` and `_contact_damage` special-case it). `_hurt` at 0 HP in the arena calls `_rift_exit("eject")` (1 HP, 2.5 s grace). Rift Powers: `rift_power`, `rift_power_lv`, `rp_kills` meter (kills outside the arena), `use_rift_power()`, multi-step effects in `_update_rift_power` (Barrage bolts are `b_ally` 3 = source "power"). Anything new that drives a World must cope with the rift (the bot's `_rift_move`).
- **Damage by source:** set `_src` (bolt/orbit/nova/chain/allies/towers/dash/land/bomb/outbreak/revive/other) around anything that calls `_damage`; it adds effective damage (capped at remaining HP) to `damage_by` and tracks `biggest_hit`/`biggest_src` (ignoring 1e6 instant kills). Bullets map `b_ally` 0/1/2 to bolt/allies/towers (`BULLET_SRC`). New damage code must set `_src`, or it shows as nothing on the results card.
- **Kill streak** (`balance.streak`): `_add_streak()` on every hostile kill; `streak`, `streak_t` (game time, so pauses don't break it), `best_streak`. Milestones (`milestones`, then every `repeat_every`) emit `streak` {n, tier}; a break emits `streak_end`. **Hook for future streak upgrades/abilities:** `balance.streak.rewards` [{at, pickup | outbreak}] fire in `_streak_rewards()` after the kill pass (empty by default, validated); add new reward kinds there. Tiers (`tiers`: name + colour) drive the HUD. JSON numbers are floats: compare milestones with `int()`.
- **Swarm orders:** `ally_order` (`ORDER_GUARD/HUNT/HARVEST`, ids in `ORDER_IDS`), `set_ally_order(o)` (1 s cooldown `order_cd`), `_order` = the current def from `balance.conversion.orders`. `_ally_velocity` picks the goal: the ring slot (Guard; Hunt widens it), the germ from `_hunt_target` (Hunt, retargets every 3rd frame per ally), or a gem from `_harvest_target` (Harvest; `_gem_claims` spreads allies over different gems; `_grab_gems` sets `g_pull` so the gem flies to the player). Allies reuse `e_dir` as their goal (`Vector2.INF` = none). `_ally_power()` scales with `_hp_mult()` and might (`scale_with_hp`, `might_applies`), the order's `damage_mult` and the Outbreak boost. Stats: `damage_dealt`, `ally_damage` (via the `_src_ally` flag and `b_ally` per bullet), `gems_harvested`, `order_changes`.
- **Conversion (Swarm):** `_try_convert` on a normal kill (chance = base + `convert`). Allies get the hp/speed multipliers and a lifetime; on a full swarm the conversion **feeds** instead (`swarm_power` up to `feed_power_max`, plus a heal). `_ally_velocity` holds the bodyguard ring slot (teleports if too far), ranged allies shoot (`_ally_shot`), `_ally_block_shots` soaks enemy shots, and `_update_ally_combat` is the melee tick.
- **Events** (`events` array, consumed by Main then WorldView, then cleared): `ally_lost boss_killed boss_spawn chain chest claim convert dash death decoy elite_killed elite_spawn evolution evolution_ready hit hurt kill land_lost level_gained level_up nova pickup pickup_item revive shoot shot_blocked swarm_feed trail_lost upgrade victory`. Set `emit_events = false` in sims and tests for speed.

### 5.2 Modes (`data/modes.json`, `GameData.apply_mode`)
- A mode is `overrides`, deep-merged into a *copy* of `balance`, and it sets `balance.mode_id`.
  - **Infection** = territory on + XP curve (linear 4, quad 0.17).
  - **Swarm** = conversion on + XP (4, 0.16).
  - **Classic** = territory off.
- Upgrades with `"modes": [...]` only appear in those modes (World filters `upgrade_list` by `mode_id`).
- `balance.json` itself has `territory.enabled: true` and `conversion.enabled: false`; the mode overrides decide. **Tests that construct `World.new(data(), ...)` without `apply_mode` get territory ON.** Use `GameData.apply_mode(data(), "classic")` when you need the open field.
- Menu cards read `icon`, `color`, `special`, `special_label` from the mode entry.

### 5.3 Rendering (`world_view.gd`)
- Layer order (children of WorldView, drawn after the parent's `_draw`):
  1. the parent `_draw`: bg tile (`texture_repeat`) + territory texture + dish rim
  2. gems → enemy shots → enemies (blob atlas) → **allies** (ally cell) → bullets → dots (particles)
  3. the `_top` Node2D (`_draw_top`): trail, loot, elite auras, orbit, player, rings, chain, damage numbers, boss bar
- **Do not use MultiMesh**: it rendered nothing in the WebGL build. `SpriteBatch` (same-texture rects via `draw_texture_rect_region`) is the batching method.
- **Phone fill rate:** big translucent fills are expensive. Rings with r ≥ 160 draw outline only (this fixed real frame drops). Damage numbers are capped at 12 (text drawing is costly).
- Effects `fx` are dicts with `kind` dot/pop/ring/chain/claim/num, capped by `perf.max_effects`.
- `SpriteBatch.add(pos, size, color, rot, aspect)`: `aspect` ≠ 1 stretches the rect (area kept); used for the hit squash from `e_knock`. Glows (`ShapeTextures.glow`, `_draw_glows`) sit under the batches. `mega_kill(at)` = flash + two outline rings (no big fills).
- Weapon colours switch to the evolution colour via `_wcolor()`.

### 5.4 UI (`main.gd`, `hud_overlay.gd`, `ui_kit.gd`, `icon_art.gd`)
- Screens are overlays from `UiKit.overlay()` (ColorRect + CenterContainer + VBox `col`), rebuilt on show with `UiKit.clear(col)`. `screen` is one of `menu | playing | levelup | chest | dead | results | paused`. `_set_screen()` toggles the HUD/view/pause button.
- **Input** (`_unhandled_input`): the UPGRADE button opens the picker; the DASH button or a second finger dashes; otherwise the touch starts the joystick (base locked; `juice.stick_follow` restores drag-along). Keys: WASD/arrows, Space = dash, E/Tab = upgrade.
- `_process` steps the world once per frame with dt clamped to 1/30 (no physics catch-up).
- Level-up (redesigned 2026-11-06): `_show_levelup` builds cards via `_upgrade_card` inside per-card slot Controls (`_card_slot`, sized deferred by `_fit_card`, so consecutive level-ups don't misplace them), `_slide_in`, `_pick_animated`; owned cards show now→next lines (`STAT_NAMES`, `_stat_lines`); "Later" keeps the same offers (`World._kept_offers`). Evolution hints come from `_evolution_hint()`.
- Glossy style: `UiKit.gloss` / `style_button(b, kind)`, `UiKit.display(label)` (Lilita One), `UiKit.card()`, `press_feedback`, `fade_in` / `reveal` / `stagger`. HUD drawn in `HudOverlay` (`_bar`, `_rrect`, `_text`, `_gloss_disc`, cached layers). Results: `_build_results`, `_stat_tile`.
- Audio: `Sfx.play(name, jitter, pitch)`; `Sfx.GROUP` shares one rate limit across variants (the six `Sfx.KILLS`). Main `_on_kill_streak(radius)` picks a random squelch; `_on_kills` handles the multikill thump and MEGA KILL; `_start_slowmo(secs, scale)` (boss kill, mega kill).
- **Labels inside narrow containers (HBox, Grid, pills) need `autowrap_mode = AUTOWRAP_OFF`.** `UiKit.label` turns word-wrap on by default, and those labels otherwise collapse to one character per line (this bit us twice).
- The menu (redesigned 2026-11-08): `MenuBackground` (child 0 of the menu overlay; `show_hero` off for shop/profile), `_gold_pill` + `_menu_ad_chip`, the mode carousel (`_carousel`, `_build_mode_panel`, `_step_mode`, swipe/tap in `_on_card_input`, `_page_dots`, `_arrow_button`), the picker opened by tapping the card (`_open_mode_picker`, `_mode_row`), `_virulence_pill`, `_refresh_play` / `_on_play` (changing mode or Virulence refreshes in place, no full-menu fade), `_tile_button` / `_gated_tile` (locked tiles toast how to unlock via `_menu_toast`), `_announce_next` (unlock banner). Android Back: `_menu_back` / `_ask_quit`.
- Patient Zero / coaches: `_start_run(prologue)`, the HUD draws `World.coach()` (`HudOverlay._draw_coach`), `_show_prologue_results` (score + medal), `_quit_prologue`.

### 5.5 Services
- **Save/Profile:**
  - `Save.profile` is the source of truth. `Save.write()` writes JSON atomically (tmp → rename via `DirAccess.rename_absolute`) after copying the old file to `.bak` (`copy_absolute`).
  - `load_save()` reads the main file → `profile.bak` → legacy `save.cfg` (then writes JSON). An unreadable main file is copied to `profile.corrupt` (never over the backup); a save from a newer version is copied to `profile.newer` first.
  - Run end (`_show_results`): `Progression.run_summary` → `profile.record_run(summary, achievements, now)` → `Online.report_run` → `Save.write()`. Gold (and the double-gold bonus) is credited and saved when results open; the coin fly-in is display only.
  - **`Profile.from_dict` must cast numbers** (JSON makes everything a float); a test guards this.
- **Online:** `submit_score`, `unlock_achievement`, `push_profile/pull_profile`, `report_run`. The stub logs only. A future `PlayGamesBackend` implements the same methods and is chosen when the plugin singleton exists. Conflict resolution is `Profile.merge(local, cloud)`.
- **Ads:** `Ads.show_rewarded(placement, cb)` with placements `revive`, `double_gold`, `reroll`, `menu_gold` (the menu chip, `Profile.claim_menu_ad`); no ad prompts before `onboarding.ads_from_runs` (3) runs; on Android `AdmobBackend`, else the stub; `Ads.show_interstitial("between_runs", next)` every 3rd death after 2 runs (not right after a rewarded ad).
- **Analytics:** events include run_start, run_end (with mode, score inputs), upgrade_pick, chest_open, evolution, pickup, death, boss_spawn/killed, meta_buy, ad events. Names are snake_case, 40 characters or fewer.
- **Sfx:** names in `SOUNDS` (preloaded from `assets/processed/sfx`). To add a sound: add a `write("name", ...)` line in `tools/build_assets.py`, run it, `--import` twice, then add it to `SOUNDS`.

---

## 6. Data reference (`data/*.json`)

- **balance.json:**
  - title, run_length_s (300), start_weapon (bolt)
  - **player:** speed 175, pickup 125, iframes, dash_*, decoy_*
  - **territory:** dish 1500, grid 64, erosion 0.12/s, slow 0.25, dps 2.5, claim burst 0.4, claim XP 0.15/tile, pressure budget ×2 / HP ×1.5 at 100%
  - **conversion:** base 0.09, max_allies 12, hp ×2, dmg ×1.5, speed ×1.6, life 40 s, ring 80-150, feed 0.06 up to 0.75
  - chests, pickups, xp (base 5, linear 3, quad 0.1)
  - **upgrades:** offers 3, bank_levelups true, max_weapons 4
  - **economy:** gold_per_kill 0.05, 8/min, boss 60, win 50
  - revive, ads, perf caps, debug (show_perf true, invincible false), juice (feel knobs, joystick, dash button), palette
- **enemies.json:** grunt (Germ), swarm (Spore), runner (Zipper), brute (Lump), spitter (ranged), charger (Lancer, dash), splitter (Mitosis), boss (Mother Cell, `fixed_hp` 1000).
- **waves.json:**
  - budget_curve (2.4 → 20/s), max_alive 170
  - hp_growth_per_min 1.2, damage_growth_per_min 0.3
  - elites: first 35 s, every 40 s, hp ×8, radius ×1.7, speed ×1.15
  - pool unlock times; scripted events: rings, boss at 230 s, final flood
- **upgrades.json:** 4 weapons (bolt/orbit/nova/chain, 5 levels each; orbit has `blocks_shots`), passives might/haste/swift/vitality/magnet/multishot(2)/regen(3), dash cards flagella2/lunge/afterimage/adrenaline, Swarm-only viral/hive/incubate. Each level row is stat deltas; `desc` is per level, or one string.
- **evolutions.json:** storm (bolt + multishot), wall (orbit + vitality, heal_on_hit), fever (nova + regen, pulses 2), neural (chain + haste, forks 3).
- **lab.json:** `genes` {first_clear[10] = 4..13, repeat_win 2, dev_grant}, `respec_gold`, `tuning`, `abilities` {id: {name, branch, color, desc, levels[{duration_s, kills}], ...}}, `repriced` / `retired` (old costs, refunded by `Profile.migrate_lab`), 4 `branches` {id, name, role, color, icon, nodes[{id, icon?, tier 1-7, name, label|desc, fmt, effects {stat: per level}, costs[], fork?, keystone?, ability?}]}; validated by `GameData._validate_lab`. Full Lab = 238 Genes.
- **meta.json** (split into 2× tiers at the same caps on 2026-11-05, Profile v6; full shop 29,496 gold): 15 entries `{id, name, stat, per_level, desc, fmt pct|flat, costs[]}`; costs must strictly increase (validated).
- **modes.json:** infection/swarm/nucleus/classic with overrides plus menu card fields.
- **balance.json `defense`** (Nucleus mode): nucleus hp/radius/damage taken, aggro_radius, pads, build_s, biomass rates, vents, breathers, max wave wait, respawn, per-wave enemy growth. **towers.json:** towers with per-level stats (`weapon` must be one World knows how to fire: `bolt` for now). **waves.json `defense.waves`:** duration, budget, enemies, vents, elites, boss.
- **difficulty.json:** Virulence ladder: name, gold/score per level, `hp_growth` 1.5 / `damage_growth` 1.22 (compounding), `ramp_scale` per mode (nucleus 0.55, infection 0.85), 10 `levels` {name, desc, mods}; mods are `GameData.VIRULENCE_MODS` (validated). Applied by `GameData.apply_virulence(apply_mode(data, mode), level)` in Main and in the sim (`--level N`).
- **online.json:** `score` weights; 5 `leaderboards` {id, name, mode, metric score|infected_pct|conversions|kills|time}; 21 `achievements` {id, name, desc, stat (a key of `Profile.flat()`), goal}; 3 are kill-streak ones (`best_streak` 100/250/500).

---

## 7. Balance state (bot, seeds 600-1100 × 8 = 48 runs per mode, no meta, Virulence 1)

| Mode | Win | p50 | Level p50 | Notes |
|---|---|---|---|---|
| Classic | 15% | 2:19-4:11 | 8-13 | After final minute, XP x0.7, level-up shockwave |
| Infection | 19% | 2:22-3:29 | 15-20 | Fastest levelling (~10 s per level-up) |
| Swarm | 15% | 2:17-4:40 | 10-13 | Allies ~25-30% of damage; damage taken x2.0; XP quad 0.27 |
| Nucleus | 40% | 2:55-6:06 | 9-14 | Shockwave helped it most |
| **Since 2026-11-06 (elite/boss HP floors)** | Classic 0%, Infection 0%, Swarm ~2%, Nucleus ~33% (V1, no meta) | | | The bot can't outlast a Mother Cell it can't burst; the table above is from before. Yousuf: "balancing seems fine for now" |
| V5, full shop, 24 runs seed 100 (after the evolution offer bias) | Classic 17% (p50 4:10, L22), Infection 4% (p50 2:38, L22) | | | PIPELINE 2026-11-06 |
| All shop upgrades maxed (`--meta`) | V1-2 ~100%; V3 72%, V4 44%, **V5 22%**, V6 11%, V8 0% (Classic) | | | The Virulence ramp; other modes in PIPELINE 2026-11-04 |

The bot win rate is a **sanity alarm**, not the target (±10-15 points is fine). Yousuf's real target: a good player's first win after about 3-5 runs with no upgrades; with the full shop, clear V3-4 and barely V5; with the future Lab + shop, V7-8 easily and V9-10 decently.

**Bot biases:**
- It dashes with perfect reflexes, so humans find the game harder.
- It never exploits decoys or territory well, and it flees the boss (understating boss kills).
- It collects gems worse than humans.

Yousuf's feel overrides the bot; use the bot for relative comparisons and catching breakage.

---

## 8. Playtest feedback history (what he said → what we did)

1. Web build lagged as enemies piled up → batched rendering (SpriteBatch), faster separation, no physics catch-up. The APK then hit 60 fps at 170+ enemies on his phone.
2. "Make the core loop more fun" → he chose all four: dash, elites + chests, evolutions, rare pickups. The opening was also made snappier.
3. Spitter (ranged) felt overpowered, especially against Antibodies → Antibodies destroy enemy shots (his choice).
4. Asked for a unique angle → "you are the infection": territory (Infection) + conversion (Swarm), kept as **game modes** (his idea) rather than choosing one.
5. Territory: claiming felt nice, but erosion was too fast, so he turtled at under 10% infected and still won → slower erosion, claim XP, pressure scaling with land, its own XP curve.
6. Swarm v1: chaotic, engaging the swarm cost more HP than kiting, upgrades weak → **bodyguard ring** rework, cap 12 + feeding, distinct ally look, Hive Mind / Viral Load heal. (A bot bug had also skewed the Swarm sims.)
7. Swarm v2: too easy/untouchable with Antibodies; fps drops with heavy effects; wanted a locked joystick → ally nerfs + Swarm XP curve; big ring fills removed; joystick base locked.
8. Level-up popups annoying → **banked level-ups only** (his spec: UPGRADE button with a count badge, a small reminder, no auto-open). Dash: 2.0 s cooldown plus four dash cards.
9. Wanted more permanent upgrades with more tiers, including dash ones (he deferred strains and the "Lab" talent tree) → 15 upgrades / 96 tiers.
10. Afterimage felt overpowered; the upgrade UI felt like plain text → decoy gets its own cooldown and smaller lure; IconArt icons, cards, VFX, chest icons, HUD strip.
11. Accounts/progress/leaderboards → Play Games later; built local progress tracking, the `Online` stub, achievements and score. The main menu "looked bad" → redesigned.
13. Nucleus step 2: towers weak vs the player, pick popup interrupted building, Free Mode too easy → non-pausing tower bar (his pick), stronger towers that grow per wave, harder waves, compounding Free Mode.
16. Asked for a kill-streak feature that's extremely satisfying at high numbers, a best-streak stat + achievement, and room for future streak-triggered upgrades → World-side streak with tiers (COMBO → CONTAGIOUS → EPIDEMIC → PANDEMIC → PLAGUE → EXTINCTION), milestone bursts, a draining timer bar, NEW BEST STREAK call-out, `best_streak` saved (Profile v3) + 3 achievements, and the `streak.rewards` hook.
15. Kills "not very satisfying", numbers could be better; the owned-upgrade dots were unreadable → damage numbers v3 (arc + gravity, springy pop, white→yellow→orange→pink by hit size, hot killing blow), kill flash + faster dragged burst, multi-kill shake/ring; a BUILD button that opens a paused overlay listing every weapon/upgrade with level, tier bar, effect and evolution path.
14. Swarm "kinda useless" (allies measured at 2.5% of damage) → his order menu (fan-out: Guard / Hunt / Harvest gems only), ally damage scaling with enemy HP + might, Outbreak boosts allies; difficulty via damage taken x2.0 and a steeper XP curve. Sacrifice order parked in SPEC "Later".
17. "Pause when the order fan is open" → done. He then won Swarm and Infection on his first try → bigger crowds from 2:30 + a FINAL MINUTE (faster germs, elites every 20 s, surge, warning, red timer); still too easy, and "level-ups every few seconds" → XP x0.7 (his "about 30%"); bot cap becomes only a sanity alarm.
18. Feel rounds (his picks from an idea list, two sets at a time): camera look-ahead + crowd zoom-out + zoom punches; gem hop, pickup chime ladder, XP bar glow; level-up shockwave (push, no damage); low-HP vignette + heartbeat; subtle hit-direction bloom; per-weapon cell animations (stackable, cheap); bigger evolved visuals; evolution moment v2 (1.9 s frozen charge/burst/banner, after "not big enough"); results highlights (damage per source) + gold fly-in v2 (after "buggy, looks bad": run total counts down, wallet counts up); animated Infection claim fill. He **rejected**: enemies-alive set (wobble/blink/spawn pop-in/per-type deaths/goo build-up), the HP ring, muzzle flashes, the living-dish background.
19. Kill streak: wanted it extremely satisfying, a stat + achievements, future hooks → see item 16 (tiers scaled to x500 because late-game kills are nearly continuous).
20. GitHub Pages deploys kept timing out → web builds moved to itch.io (his account, restricted page), pushed from the session with butler; dev gold tools added because the new host starts with an empty save.
21. Boss Rift (his design: rift after Outbreak, 1-HP ejection with a frozen grace, a power from your strongest weapon, a homing missile to bait into its owner) → built and tuned; "decent, figured it out after several failed attempts", then **shelved** from the existing modes (revisit bosses later).
22. Virulence 1-10 (his: fixed ladder, 10 levels, per mode, replayable older levels, no elite steps, full shop clears 3-4 / barely 5) → built; flavour modifiers alone did nothing to a maxed account, so a compounding HP/damage ramp was added.
23. Developer tools behind a code (1289, on-screen keypad) + "All Virulence levels" toggle.
24. The Lab + Abilities (his: Genes, 4 branches, cheap gold respec, V7-8 easy / V9-10 decent with everything; abilities like invisibility and time stop; one equipped via a separate Abilities menu; later a node to switch mid-run; abilities replace Strains) → **built 2026-11-05** (phase 1 Lab, phase 2 abilities).
12. Upgrades shop didn't scroll (only via the thin scroll bar) and was hard to read ("0/2") → `DragScroll` (drag anywhere, momentum, drags never count as taps) + `MetaShop`: tile grid with tier bars, prices and "can buy" badges, a detail popup per upgrade with NOW → NEXT in words and a big green UPGRADE button with sound, haptics and VFX.
25. Dash dealt thousands at high Virulence → dash family / abilities scale with in-run growth only (`_power_scale()` divides out Virulence); Lysis and Volatile fixed the same way.
26. Lab middle nodes just repeated shop stats → all new play-changing nodes (his picks), more nodes per branch; shop tiers split in two at the same caps (Profile v6); a balance report (`docs/BALANCE_REPORT.md`) and an account sim (`campaign_sim.gd`). Deferred by him: Swarm + full Lab too strong, Nucleus V10 wall.
27. Asked for a Play Store critic pass (not to implement) → `docs/LAUNCH_READINESS.md`. Co-op discussion → `docs/COOP_DESIGN.md` (post-launch).
28. Core pace discussion: keep enemy damage; make **elites and bosses much more dangerous without more damage** → elite affixes (charge/brood/volley/magnet), Mother Cell phases/slam/pull/spiral, lulls then surges, danger telegraphs.
29. "Bosses still die too quickly when evolved" → HP floors from `player_dps_estimate()` (elites ≥6 s, Mother Cell ≥30 s) + elite health bars. Bot V1 timed-mode wins fell to ~0%; options were offered, he hasn't asked to change it.
30. Evolution strength shop upgrades (4 × 12 tiers; base evolutions weaker, today's strength at ~50-60% of tiers) → built; then "whichever weapon's evolution tiers are higher shows up more at level-up, equal tiers = equal odds" → `World.offer_bias()`.
31. UI evaluation → his pick "glossy chunky" (Kenney font, then OFL allowed → Lilita One), done in 6 steps. Fixed on the way: jittery gold animation, broken Lab scrolling, level-up cards misplaced on a second consecutive level-up, "Later" re-rolling the cards.
32. "Kills not satisfying enough compared to other mobile games" → his picks from an idea list: CC0 sounds (2), hit feel (3), MEGA KILL (first idea of 6). Not picked yet: germ pop animations per type (1), carnage stains that build up (4), chain-reaction kills as a base rule (5), gem vacuum stream + cha-ching (6b).
33. "Balancing seems fine for now" (2026-11-06); early game a bit difficult → his idea for later: a "watch an ad for gold" button on the main menu (goes through `Ads`). Built in M3 step 2 as a subtle "+75" chip.
34. Cosmetics ("make the game ten times more fun", some paid later) → his picks: skins, weapon styles, pop styles first; challenges + gold + prestige unlocks, paid later; dev toggle to unlock all and turn it off. Then "more of each, especially kill sounds" + a dash Trails category (D-038).
35. New-player start ("teach every major concept, fun enough that repeat players don't skip it") → Patient Zero + staged unlocks (D-039, my five picks). His playtest: buggy (unlock text cut off bottom right), only teaches joystick/dash, not playstyles/build paths/permanent upgrades → I proposed more screens; he said **"No no I don't like this approach. It needs to be seamless"** → "fewer screens only" (D-040): no popups, build paths taught in the prologue beats + one-line card hints.
36. Menu "low quality, cluttered", whole menu faded on every Virulence change → redesign (carousel, tiles, no full fade); then "tap the selected mode to open a clean picker" → done.
37. Skill-based moves (no new buttons; rewards "big"): his picks + his ideas (D-041). Tuning after: hits reset streak power, Overdrive ×2 speed (was 2.6) so you can aim through germs, Perfect Loop only ×2 XP (removed the kill-everything-inside), teaching "simple".
38. M3 (D-042): start it; Billing after launch; keep all 4 modes; ad-for-gold "simple and not in your face at all". He approved running Godot with the AdMob plugin enabled ("option 1").

---

## 9. Gotchas and lessons (read before coding)

- **Overhaul toggle (2026-11-27):** anything the CrazyGames overhaul changes is gated on `Main.overhaul` / `balance.overhaul_on` (view) with numbers in `balance.overhaul`; `all_builds: true` gives it to every build. Portal-only things (landscape, key hints, no ads, skip, spawn box) use `crazygames`/`landscape`. New art sits beside old art (`assets/processed/overhaul/`, `build_assets.py --overhaul`).
- **Texture repeat on a CanvasItem shifts every other small texture by half a tile** (a 32 px disc drew as a square). Only the floor node (`WorldView._floor`) repeats; tile by hand elsewhere (MenuBackground does).
- **The unit tests don't run `main.gd`/`world_view.gd`;** `test_game_scripts_compile` catches parse errors, but always render once after view/UI changes: `xvfb-run ... -s res://tools/footage/showcase.gd -- --crazygames --every 60` (gameplay frames) and `tools/ui/ui_shots.gd -- --crazygames` (every screen). For the real web build: `tools/crazygames_build.sh`, serve `build/crazygames` on 127.0.0.1, drive Chromium with Playwright (`--use-angle=swiftshader`; it runs ~3× slower than real time).
- **Never `git checkout --` a file with uncommitted work to undo a debug edit;** copy the file to the scratchpad first and copy it back.

- **`pkill -f <pattern>` / `pgrep -f` can match your own shell command** if the same command line contains the pattern (e.g. it also launches the sim). That killed the shell twice and silently skipped edits. Use a separate command or a bracket trick (`pgrep -f "[b]alance_sim"`), and re-check that edits applied.
- **GDScript typing:** `:=` can't infer from Variant (Dictionary values, untyped Array elements). Use typed for-loops (`for i: int in arr`) and explicit types (`var c: Vector2 = ...`). `var x: bool = r.kind == "evolution"` needs the explicit type too.
- `match` with `continue` inside a `for` loop continues the loop (Godot 4).
- Python edits via `str.replace` with `assert s.count(old)==1` are the reliable way to patch big files. Check the counts.
- **DirAccess.copy() fails with bare file names.** Use `DirAccess.copy_absolute` / `rename_absolute`.
- **JSON numbers come back as floats.** Cast them in loaders (`Profile.from_dict`).
- **MultiMesh doesn't render in the WebGL build.** Use SpriteBatch.
- New `class_name` files need `--import` before tests can see them.
- Export: `include_filter="data/*.json"` is required or the JSON tables aren't packed.
- The bot and every loop over enemies must skip allies (`e_team == 1`).
- Tests that run the bot must open banked level-ups and close chests, or they stall.
- `test_bot_run_with_loot_is_stable` uses Classic because the Infection bot turtles and never dashes.
- Screen-sized translucent fills cause phone frame drops; keep big fx as outlines.
- **Every `draw_circle`/style box is its own draw call;** same-texture `draw_texture_rect` calls batch. In menus/UI that is drawn every frame, prefer a tinted disc texture (`ShapeTextures.disc`) and plain `draw_rect`. Check `RENDER_TOTAL_DRAW_CALLS_IN_FRAME` (menu ~65, shop ~150, fight ~56).
- **Web canvas resolution:** the web build caps devicePixelRatio at 2 via `html/head_include` in `export_presets.cfg` (Godot otherwise renders at full device density). Web-only; the APK renders natively.
- `UiKit.label` autowraps; turn it off in narrow containers.
- **Scrolling lists:** use `DragScroll`. Buttons inside need `MOUSE_FILTER_PASS` and should ignore the press when `was_dragged()`; anything else that is `STOP` by default (ProgressBar, Panel) must be set to `IGNORE` or it blocks the drag.
- Debug builds (no keystore secrets) can't update over each other. Tell Yousuf to uninstall first.
- Analytics and the online stub print only in debug builds.
- `balance.json` `debug.show_perf` and `debug.dev_tools` (Settings → DEVELOPER → keypad code `debug.dev_password` (1289) → +10,000 gold, refund all permanent upgrades, "All Virulence levels" toggle = `settings.dev_all_virulence`, which unlocks every level in every mode without touching records/achievements; Profile.dev_grant_gold / refund_meta / dev_all_virulence) are on for playtests. **Turn both off for release builds.** `debug.invincible` must stay false.
- **No audio buses created at runtime** (`AudioServer.add_bus`): the web build plays audio through Web Audio "samples", which never connect runtime buses to the output, so every sound on them is silent (found 2026-11-03: output peak 0.45 → 0.0). `Sfx` sets volumes per player instead. Check web audio with Playwright by tapping the output with an `AnalyserNode` (see PIPELINE 2026-11-03).
- **`tools/build_assets.py`: append new sounds at the end of `build_sfx()`.** The noise generator is shared, so inserting a sound earlier silently changes every sound after it.
- **Don't pipe a Godot export into `head`**: SIGPIPE kills the export mid-way. Redirect to a file and read that.
- **Probe scripts:** the `Save` autoload loads after a SceneTree probe starts; the backup file is `user://profile.bak`.
- **Toasts/banners over the menu** must be placed after layout (await a few frames, use `_menu_hero.global_position`); anchoring to the overlay put the unlock toast off-screen bottom right.
- **Damage numbers:** only register one after checking `fx.size() < max_fx` (a refused number that was registered crashed). Chest reels must guard `is_instance_valid` (freed nodes).
- **`data/hints.json`** keeps hand formatting: edit it textually, don't `json.dumps` it.
- **Big balance swings from new buffs:** the first streak-buff version took Infection from 0% to 38-63% bot wins; ablate one stat at a time with `--set` (now supports list indices and booleans, e.g. `skill.streak_buffs.2.damage=0`).
- Anything that drives a World with a tutorial (tests, sims, Main) must answer prompts: open banked level-ups, dash / Outbreak when asked.
- **Perf rules learned 2026-11-14/15:** `draw_circle` records ~3.1 µs (builds a polygon), `draw_arc` ~4.8 µs, a textured quad ~0.14 µs: use `_dot()` (HUD/WorldView) for circles. Every new font size or outline width rasterises glyphs (a phone hitch): animate text with `HudOverlay._stext`. The HUD top panel is a `BakedLayer` (SubViewport at screen density, premultiplied alpha, `oversampling_override`): add panel content to `_draw_bars` + its signature. Fully transparent canvas items are skipped by the renderer (a warm-up must be drawn behind something opaque).
- **Optional features get their own RNG stream** (Side Effects `_side_rng`, Symptoms `_sym_rng`) so runs that don't use them stay byte-identical; verify with 4-run sims (seed 100) diffed without the `sim_ms_per_run` field.
- **Measuring perf in the cloud:** xvfb Godot is capped near 60 fps and CPU-rendered; Playwright Chromium uses SwiftShader (CPU), so draw-call and fill savings barely show in fps there. Compare draw calls and the sim/view/HUD ms, and ask him for the phone benchmark lines (BENCH + PROF).
- **The container can restart mid-session** (uptime resets, /tmp/claude-0 survived): don't compare numbers across restarts, and never run two benchmarks at once.
- **Clipboard on web:** itch.io's iframe blocks the Clipboard API; `Main._copy_text` falls back to `execCommand("copy")` and the benchmark line sits in a selectable TextEdit.
- **Sims and edits:** a running sim loads data/scripts per process, so don't edit game files while a multi-mode sim batch is running (later modes would pick up half-done changes). `economy_sim`/`campaign_sim` batches: run with `xargs -P 4` (4 cores), ~1 h for the full study.
- Keep `docs/PIPELINE.md` dated entries appended at the end. Decisions go in `docs/DECISIONS.md` (newest last).

---

## 10. What's next (prioritised backlog)

**The current plan (2026-12-28): `docs/NEXT_LEVEL_PLAN.md`**, his list: clearer level-up cards, more enemies, a hard daily match, victory chests + consumables, dash attacks, multiplayer. One step per "next"; his answers (2026-12-28) are at its end. Steps 1 (cards), 2 (enemies batch 1: Colony, Leech, Egg Sac, Burster elites, campaign only) 3 (the daily match, Today's Strain), 4 (victory chests + Gumball, Shaken Soda, Lucky Coin) and 5 (enemies batch 2: Borer, Mimic, Hoarder, Blinker elites) are done; next: his playtest notes on them, then step 6, dash attacks (3-weapon test).

**Closed (2026-12-28, D-056): the Army prototype is left out** (code kept, off; no weapon or evolution limits; effects unchanged). See `docs/EXPERIMENTAL_OVERHAUL.md` Part 11 for why and how it could come back. He is now looking for something else that makes the game stand out before Jan 10. Growing the eating mechanic was turned down too (D-057).

**Top priority (2026-12-24): get approved on Jan 10.** CrazyGames submissions are closed until 2027-01-10. `docs/CG_READINESS_2026-12-24.md` has the review against their current rules, the findings and an eight-step dated plan, one step per "next". Steps 1 (difficulty curve, card tag, AZERTY labels), 2 (living floors), 3 (first two minutes) and 4 (readable fights: numbers by strength, low-health alert, pop-ups off the action) are built, and a full bug sweep followed on 12-26 (his report: MUTATION level-ups without the Lab's keystone; `docs/BUGS.md` B-015 to B-026); **next: step 5, real people** (5-10 testers, his sound pass, a Chromebook and an iPhone), Jan 1-4.

**Top priority (2026-12-23): his playtest of the experimental overhaul** (`docs/EXPERIMENTAL_OVERHAUL.md` "Still to check" + the new cell shapes and colours), then resubmit to CrazyGames (`docs/CRAZYGAMES_SUBMISSION.md` "Resubmitting").

**Latest (2026-12-24, after step 5):** he disliked the body map. Built from his picks: a simple one-column menu with five level tiles and stars, a short intro before every round with the stage's boss (a Style cosmetic, four of them) and a new web loading screen ("focus"). See CLAUDE.md "Menu, intros, loading screen". Waiting for his playtest.

**Visual audit (2026-12-24):** `docs/VISUAL_AUDIT_2026-12-24.md` lists what looks weak, with a five-step fix plan. **All five steps are built** (Trophy Room; boss death, player death, results; new icon set and bigger HUD strip; soft shockwaves, goo pools, germ wobble, spaced damage numbers; the menu as a body map with a short stage card and coloured tiles), waiting for his playtest (the audit's "Status" section). Next when he says so: the audit's "Later" list.

**(Older, before the overhaul) Top priority (2026-12-04): phase WD** (dailies overhaul, a cosmetics tab per weapon, small-deck goals; `docs/CRAZYGAMESV3_PLAN.md` "WD"), then Q7 his manual pass + Q8, then W10 resubmit. **(2026-12-01): the crazygamesv3 overhaul** on `crazygamesv3`: W1-W7 + W9 done, W8 paused for his Chromebook benchmark → **WQ the bug sweep (`docs/QA_PLAN.md` Q1-Q8, Q1 + Q2 first; his call 2026-12-03; Q1-Q6 done, Q7 his manual pass next; a perf rise he wants → `tools/qa/perf_guard.py --accept`)** + his W9 playtest → W10 cheats off, zip, resubmit (`docs/CRAZYGAMESV3_PLAN.md`). The Play launch still waits until CrazyGames approves.

**(Older) Top priority (2026-11-27): finish the CrazyGames overhaul** on `crazygames1`: all Phase R build steps done (R8 kit made) → his playtest → resubmit (`docs/CRAZYGAMES_PLAN.md` "Remaining Phase R steps"). Everything below waits until CrazyGames approves (his call), except A6 which can ship with the resubmission.

**CrazyGames A6 (agreed 2026-11-26, waiting for his go):** minimal SDK so the mobile homepage's < 20 MB limit can be measured properly; a slimmer engine if needed (`docs/CRAZYGAMES_PLAN.md` A6).

**Next (2026-11-15), in his order of preference:**
1. **His playtest notes** on everything from the fifth session (questions below). He tests web + APK together.
2. **Economy decisions** from `docs/ECONOMY_REPORT.md` (re-run 2026-11-15 after the Genes fix; results: Classic unchanged shop-only and V10 at run 74 (was 67); **Infection got much harder** (40k gold clears V2, was V5; fresh account only V7 in 150 runs): soften its damage ×2.0 → ×1.6 first if his playtest agrees; Nucleus harder (no V1 win with 0 gold; full shop V4); Swarm about the same, slower campaign): if V10 still comes too fast, options are fewer Genes, pricier Lab nodes, or a steeper ramp from V6 (recommended: the V6+ ramp, `difficulty.json`), plus smoothing uneven Virulence steps. Re-run the study only when he asks (~1 h, `xargs -P 4`).
3. **More game work** he may pick next (offered 2026-11-15, not chosen yet): HUD tidy + left-handed layout; Daily Outbreak (offline version now, leaderboards later); a new germ type or elite affix (within the 8-type cap); kill-feel extras (overkill splash chain, gem stream with a rising pitch).
4. **Launch prep, after the game work (D-045):** lock the name (package name is permanent at first upload), store kit (icon, 8 screenshots, trailer, text), privacy policy (GitHub Pages), Families/age settings, a monotonic version code across APK/AAB, hide leaderboard/achievement UI until Play Games, then M3 step 3 Firebase (he creates the project) and step 4 Play Games (needs Play Console verified). Then closed test (12+ testers × 14 days; `docs/MARKETING.md` covers recruiting).

**Playtest questions for the fifth-session work:**
- Polish/tutorial: does the first upgrade menu still hang? Is the decoy readable? Does DASH NOW feel timed? Is the pause on UPGRADE/OUTBREAK clear?
- Daily missions (WD build): harder now (one strong run finishes 3-6 of 10) and claimed by hand; right difficulty? Rewards (60 / 90-100 / 120-160 gold, Genes on hard ones, +200 gold +2 Genes for all ten) right?
- Side Effects: fun gamble? Any must-pick or never-pick card after his nerfs?
- Pandemic Strain: worth its price? Is the tier-5 Plague Trail exciting?
- Symptoms: readable now? Too frequent (every 40-60 s from 0:45)? Which one is unfun?
- Infection after damage ×2 + more shooters, Nucleus after HP ×1.2, Classic gold ×1.85: too much?
- Performance: any stutter left on the APK? (Benchmark line + PROF line if so.)

**Earlier agreed (2026-11-11), still open:**
- **M3 step 3: Firebase Analytics + Crashlytics** behind `Analytics` (no SDK calls elsewhere; keep the stub for web/desktop/tests; forward `ad_paid` for ROAS). First check which Godot Firebase plugin supports 4.7 with the Gradle build (e.g. godot-x/firebase), verify like AdMob (pin a release, commit its Android libs if it downloads at import). Needs from Yousuf: a Firebase project + Android app (package name from `export_presets.cfg`), `google-services.json` as a CI secret (never committed). Update the Play data-safety notes (LAUNCH_READINESS).
- **M3 step 4: Play Games Services** behind `Online` (`PlayGamesBackend`: sign-in, Saved Games via `Profile.merge`, leaderboards from `data/online.json`, achievements). Needs his Play Console account and console entries.
- **Play Billing** (paid cosmetics, `"paid": true` items): after launch.
- **After launch (D-043):** Daily Outbreak (fair daily board), then **online co-op ASAP** (`docs/COOP_DESIGN.md`; AI partner ships with it; design still open). Leaderboards at launch = 4 per-mode score boards in Play Games' own UI.
- **Marketing plan**: written 2026-11-11 in `docs/MARKETING.md` ($0, ~1 h/week: the same 9:16 clip to TikTok + Shorts + Reels 3×/week, Reddit at milestones, 20 testers, store listing). Realistic launch is ~3-4 weeks after his Play Console account exists (14-day closed test). Offered: try rendering bot clips with Godot Movie Maker.
- **His own to-do list** (remind gently): Play Console needs an account holder aged 18+ (a parent may have to own it); ~~keystore secrets~~ done 2026-11-14; AdMob account, app + ad units, GDPR message, then the `ADMOB_*` secrets (SETUP §6); Firebase project; 12+ closed-test testers for 14 days (M5).

**Playtest questions to ask him (built this session, unplayed):**
- Cosmetics: which items feel worth chasing? Any pop sound annoying? Are gold prices fair?
- Patient Zero after the fewer-screens rework: does it feel seamless now? Too long/short (~2.5-3 min)? Do the card hints help?
- Menu: carousel + picker feel good? Anything still cluttered?
- Skill moves: is the Perfect Dodge window (0.2 s) fair on a phone? Does Overdrive trigger when he wants (4 dashes, 0.5 s gaps) and is it fun with Slipstream? Do streak powers matter now that hits reset them?
- Ads (APK only): consent form, test ads showing, the "+75" chip visible but unobtrusive.

**Older open items:**
1. **Kill feel playtest** (built 2026-11-06, `926f154`; nobody has heard the sounds yet, since the sandbox has no audio): are any of the new sounds too loud, quiet or annoying (6 squelch variants, multikill `thump`, elite `crunch`, `crit`, `hit` tap, `mega`/`bomb` explosion; volumes in `Sfx.VOLUME_DB`, gaps in `MIN_GAP_MS`)? Does the hit squash read on the phone (`juice.hit_squash` 0.3)? Is MEGA KILL too rare or too common (`juice.mega_kill_count` 25 in 0.3 s, 8 s cooldown; bot ~0-1 per run fresh, ~1 in Infection/Swarm, ~5 maxed)? **Kill-feel ideas he hasn't picked yet:** (a) germs swell then pop like water balloons, a different death per type (splitters tear, armoured ones crack, the Mother Cell bursts in stages); (b) carnage stains that build up on the dish over a run (measure WebGL cost first; long-lived low-detail stains with a higher cap is the safe version); (c) chain-reaction kills as a base rule (a germ that dies to heavy overkill splashes its neighbours; Volatile/Overkill as the big version; gameplay, so sim it); (d) gem vacuum as a stream with rising pitch and a "cha-ching" at the end. Note: in an earlier feel round (§8 item 18) he **rejected** per-type deaths and goo build-up, so mention that when offering (a)/(b).
2. **UI overhaul playtest** (steps 1-6 done 2026-11-06, "glossy chunky"): his notes on the level-up, HUD, results, menu art. Details of what was built: CLAUDE.md "UI look" and PIPELINE 2026-11-06 entries.
3. ~~Watch an ad for gold on the main menu~~: built in M3 step 2 ("+75" chip).
4. **Elite/boss HP floors (2026-11-06)** made timed-mode V1 bot wins ~0% (the bot can't survive 3:50-5:00 with an un-burstable Mother Cell). He has since said "balancing seems fine for now", so leave it unless his playtests say otherwise. Options if needed: spawn her later (e.g. 4:20), lower `min_life_s`, or pay a big bonus / end the run early when she's killed. Tune threats via `enemies.json` boss (`hunt_mult`, `aim_every_s`, `slam_every_s`) and `waves.elites` (`hunt_mult`, affix numbers).
5. **Balance report 2026-11-05 (`docs/BALANCE_REPORT.md`).** Done: Genes per minute survived at V3+ and per-mode gold (Classic ×2, Nucleus ×1.8). **Deferred (Yousuf, deal with later):** (a) Swarm + full Lab wins 100% even at V10: measure with `--labx feed,clot,last_stand` (sustain nodes + allies soaking hits are the suspects), then tone down per mode; (b) Nucleus V10 is 0% even with everything: Nucleus-only Lab nodes (the planned "Specialisations" row) or a lower Nucleus `ramp_scale`. Also open: V6 (Thin membrane) and V9 (Virulent) are spike levels; the economy overshoots (a fresh account reaches V10 in ~40 runs in Classic/Swarm; a softer setting was offered, not chosen).
6. **Abilities playtest** (built 2026-11-05): do they feel like skill/utility? Are recharges (135-240 kills) right?
7. **Lab playtest**: are the Gene amounts and node costs fair? Do the forks feel like real choices? Use Settings → Developer "+50 Genes" to try it.

Done this session, for reference (details in PIPELINE): dash/ability/Lysis/Volatile scaling divides out Virulence (`_power_scale()`, `_vhp()`); Lab middle-node rework; shop tier split (Profile v6); elite affixes + Mother Cell threats + lulls/surges; HP floors + elite health bars; evolution-strength shop upgrades + offer bias; UI steps 1-6; kill feel.

**Awaiting his playtest notes** (ask when he's played):
- Virulence 1-10 (D-027): does each step feel fair? Is V2 (germs x1.5 HP) too big a jump without upgrades? Where does he get stuck with his upgrades?
- Feel rounds 1-3, the kill streak, the BUILD overlay, Swarm orders: mostly confirmed "fine"; watch for anything that gets annoying over long sessions (pickup chime ladder, heartbeat, camera look-ahead, crowd zoom-out).

**Agreed for later / deferred by him** (details in SPEC "Later" and ROADMAP):
- **Boss Rift / bosses**: shelved 2026-11-04 (D-026). Revisit later, maybe as its own mode, with more bosses and a reward pool. Don't delete the code.
- **Mode-specific Lab nodes** (Specialisations row).
- **Later abilities**: Fever Aura, Antigen Mark, Repulse, Hijack; a Lab node to switch abilities mid-run.
- **Streak-triggered upgrades** via `balance.streak.rewards` (hook built, empty).
- **Sacrifice order** (Swarm): parked; overlaps Outbreak.
- Swarm extras offered but not chosen: type roles per order, one Swarm card per order.
- Nucleus step 3: build/upgrade VFX, best-wave record + leaderboard/achievements, nucleus-repair ad, smoothing the wave 6-7 spike.
- Ideas never picked: combining Swarm + Infection (ROADMAP Step 3), organ chapters (Bloodstream/Lungs/Gut), daily cosmetics, more maps/evolutions, iOS. (Built 2026-11-15: Mutations as **Side Effects**, **Symptoms**, **daily missions**. Daily Outbreak: after launch, D-043. A story/campaign "inside a patient" was discussed and dropped for this game.)
- **Strains** are replaced by Lab abilities (D-029); the "one genome tree per strain" question is moot.

**Release track** (full checklist of known blockers and issues: `docs/LAUNCH_READINESS.md`, to re-assess near launch):
- **M3 release plumbing:** steps 1-2 done (Gradle AAB, AdMob + consent). Remaining: Firebase (step 3), Play Games (step 4), signed release once the `ANDROID_KEYSTORE_*` secrets exist (SETUP §2).
- **Play Games Services** as `PlayGamesBackend` behind `Online`: sign-in, Saved Games with `Profile.merge`, leaderboards from `data/online.json`, achievements. Yousuf creates the console entries.
- M4 store kit (icon, screenshots, 15 s clip, privacy policy, data safety), M5 closed test (12+ testers × 14 days), M6 release + small UA tests.
- Before release: `debug.show_perf` false, `debug.dev_tools` false, `debug.invincible` false.
- His account steps still open: Play Console (18+ account holder), AdMob (SETUP §6), Firebase, PSEB.

**Tech debt:**
- Territory grid 64 → 96 for smoother edges (check flood-fill cost on the phone).
- `main.gd` is ~3,340 lines and `world.gd` ~4,270; splitting screens into scripts would help (ask first; he prefers minimal changes).
- Hint entries for the shelved rift (`rift`, `rift_bait` in `data/hints.json`) never fire while it's off; harmless.

**Open questions for Yousuf:**
- Theme and final name ("Petri Panic" is a working title); decide before M4.
- Whether to auto-open the picker when many level-ups are banked (currently never, by his choice).
