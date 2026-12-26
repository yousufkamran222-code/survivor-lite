# CrazyGames readiness review and plan (2026-12-24)

CrazyGames submissions are closed until **2027-01-10** (Yousuf). The time goes into making sure the next submission is not rejected. The last one (2026-11-27) got only "overall quality does not yet meet the expectations". Their FAQ says a resubmission needs real improvement ("small tweaks" get the same answer) and **three failed submissions in a row mean a 14-day wait**, so the next one should count.

How this was checked: their current docs (requirements, metrics, FAQ), the real CrazyGames build in a browser, a filmed first run by a casual-level bot, screenshots of all five stages, and `tools/sim/stage_account_sim.gd` (new: whole new accounts playing the campaign and spending their gold). **Bots are not people**: they show the shape of the difficulty, not whether it is fun.

## Their rules against our build
| Rule | Us | |
|---|---|---|
| Total ≤ 250 MB (50 without SDK), ≤ 1500 files | ~40 MB unpacked, SDK in | OK |
| Initial download ≤ 50 MB; ≤ 20 MB for the mobile homepage | ~9.4 MB compressed before the first frame, 13.6 MB with music | OK if the portal counts compressed bytes; without the SDK it once counted unpacked ones. **Read the number it reports on upload** |
| Load time (top games: under 10 s) | first playable frame 6.8 s at 25 Mbit, 13.6 s at 8 Mbit | OK. The older "33 s" was measured without compression |
| Text ≥ 11 px at 800x450, sizes 821x462 to 1920x1080 | layout checker + min font | OK |
| No own fullscreen button, no Esc, no cross-promotion, English, PEGI 12 | yes | OK |
| Keys adapt to the keyboard (AZERTY named) | the keys worked, the labels said WASD | **Fixed** (step 1) |
| Smooth on a 4 GB Chromebook | not measured on a real one | **Open: needs a device** |
| Safari / iPhone | not tested on a real one | **Open: needs a device** |
| 144/165 Hz | tests cover it | OK |
| Covers (3) + videos (2, 15-20 s) with the current name | still "Chompocyte" | **Open** |
| Not a clone, bugs or asset flip | own art, own name; genre is crowded | see findings 2-4 |

## Findings (what could still read as "overall quality")
1. **Difficulty was upside down** (fixed in step 1). Six casual accounts needed 5.7 tries on average for the Lungs (one needed 11), one try each for the Gut, and nobody ever lost a Relapse stage.
2. **The floor is the weakest part of the picture.** Each stage is one 512 px tile repeated for 3-5 minutes. Stage 1's gash is the only landmark, and it scrolls away in seconds. A screenshot at 1:30 looks like one at 0:20.
3. **The screen is often half empty in the first two minutes** at desktop size: germs come in small clumps from the edges, and the player's own weapons clear them before they reach the middle.
4. **Too many pauses at the start.** Seven level-up screens in the first 41 seconds of the filmed run (level 17 by 2:17). The player keeps being stopped just as the action begins.
5. **Rewards flood the first death.** Six unlock cards, +263 gold, and 1,100 more waiting in Trophies: "12 upgrades ready" after one run. It hides the one thing that matters and weakens the gold balance.
6. **Damage numbers are all the same big orange.** They cover the germs in a crowd; a big hit looks like a small one. (Every hit keeps its number: his rule.)
7. **Small:** "EVOLUTION READY: ..." ran off the level-up card (fixed); "LOW HP" is plain grey text beside the cell; tips and the chain counter can overlap germs and the boss banner.
8. **Never heard, never played by strangers.** No one but Yousuf has played this version. The sandbox has no sound.

## Plan to January 10
One step per "next". Each ends with tests, checks and a playtest build.

| # | Step | Fixes | Target |
|---|---|---|---|
| 1 | Difficulty curve, clipped card, AZERTY keys | 1, 7 | **done 2026-12-24** |
| 2 | **Living floors:** painted landmarks through every stage, laid out anew each run | 2 | **done 2026-12-25** |
| 3 | **First two minutes:** a crowd that refills, half the early pauses, a calm first results screen | 3, 4, 5 | **done 2026-12-26** |
| 4 | **Readable fights:** numbers sized by how hard you hit, a real low-health alert, pop-ups off the action | 6, 7 | **done 2026-12-26** |
| 5 | **Real people:** 5-10 strangers or friends play with no help; watch where they stop. Yousuf's sound pass; a Chromebook and an iPhone | 8 | Jan 1-4 |
| 6 | Fix what step 5 shows | | Jan 5-7 |
| 7 | New covers and both trailers in the final look and name | covers | Jan 7-8 |
| 8 | Full check of everything (all QA tools, all their screen sizes), final zip, portal preview | | Jan 9 |
| | **Submit** | | Jan 10 |

Steps 5 and 7 matter most: they are the two things a reviewer sees that no tool here can judge.

## Step 1 (built)
- **Lungs** eased (damage let through 1.0 → 0.8, regen 0.3 → 0.45, XP ×0.65 → ×0.75). **Gut** ramp 1.3 → 1.7, **Brain** 1.8 → 2.4, **Relapse** ramp 1.85 + 0.05 per stage → 4.4 + 0.5.
- Average tries per clear, casual accounts:

| Stage | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 |
|---|---|---|---|---|---|---|---|---|---|---|
| Before (6 accounts) | 1.2 | 1.2 | 5.7 | 1.0 | 1.7 | 1.0 | 1.0 | 1.0 | 1.0 | 1.0 |
| Now (8 accounts) | 1.1 | 1.2 | 2.1 | 1.6 | 2.4 | 1.6 | 1.4 | 1.6 | 1.6 | 1.8 |

  All ten stages: 52-79 min of play before, 58-75 now, every account finishes. The sim leaves out trophy gold, so real players are a little stronger.
- Level-up cards on desktop say "EVOLUTION READY!" (the evolution is named just above).
- AZERTY: prompts and key chips show Z Q S D (guessed from the browser language, settled by the first key pressed).

## Step 2 (built)
- Seven painted landmarks per organ (`tools/build_landmarks.py` → `assets/processed/overhaul/land_<organ>.png`): stitched cuts, scabs, a splinter, hairs, blisters; red cells, vessel openings, clots, plaque, veins, valves; air sacs, airways, soot; villi, glands, corn, a burst capsule, folds, sores; neurons, a synapse, cortex folds, a star cell.
- `WorldView._draw_landmarks` puts one per 480 px square, never the same one side by side, laid out from the run's seed, over soft light and dark patches that hide the tile's repeat. Each stage opens on its own big one (the Wound keeps its gash). They move with the organ: heartbeat, breathing, squirming, nerve flashes. Numbers: `balance.overhaul.landmarks`.
- Side modes use them too; Nucleus only gets the small bits, since big pieces hid its build pads.
- Cost (bench_cost, stages 2 and 5): draw calls unchanged, no extra view time. The floor tiles are now stored lossy (0.98), which made room for the new art.
- Also fixed: on desktop, Nucleus' wave counter ran under the pause button's P chip.

## Step 3 (built)
Measured with `tools/sim/opening_probe.gd` (new: germs in view each second and level-up times for a fresh casual account, desktop or phone view).

| Stage 1, desktop | Before | Now |
|---|---|---|
| Nearly empty screen (< 10 germs), 1:00-2:00 | 30-66% of the time | 5-30% |
| Germs in view, 1:00-2:00 | 15-30 | 28-43 |
| Level-ups in the first 41 s / first minute | 6 / 8 | 3 / 5 |
| Trophies and styles after a typical first death | 6 | 3 |
| Trophy gold waiting after it | 1,100 | 300 |

- **Minimum crowd** (`waves.crowd` in `stages.json` `waves_overrides`, `SpawnDirector._fill_crowd`): while fewer germs are around you than the curve asks, cheap ones join. Counts only germs near the screen (`World._near_crowd`). Off in boss fights. Builds without `waves.crowd` are unchanged.
- **Bug:** the opening rings' `radius` was never passed on, so every stage opened empty. Now you start surrounded. Later rings come from the edge (no pop-ins); the second and third arrive at 5 and 17 s. The lulls are shorter and shallower.
- **Levels:** XP 3 + 3n + 0.35n² → 5 + 9n + 0.15n², and every 2nd level-up (was 3rd) is a MUTATION, so fewer stops give about the same power by the boss.
- **Rebalanced around it:** Stage 1 damage 1.0 → 0.45 (more, weaker hits), Gut ramp 2.2, Brain 2.7, Relapse 5.2 + 0.6 per stage; gold per kill 0.07 → 0.035, since runs have more kills (gold per run 2,484 → 2,550). Tries per stage on the final numbers, 8 casual accounts: 1.1, 1.6, 2.1, 1.5, 1.8 | Relapse 1.2, 1.9, 2.2, 2.0, 1.9; 63-83 min for all ten.
- **Results:** in the first three runs at most three unlock cards, the most useful first, then "+N more". "12 READY" on UPGRADES is just "READY" above five.
- **Streak goals** in the campaign: 300 / 1,500 / 4,000 (were 100 / 250 / 500; a first run often passed all three). Saves that already earned a style keep it (`unlock.or_achievement`). Daily streak goals went up too.

## Step 4 (built)
- **Damage numbers by strength** (`juice.num_strength`, `WorldView.num_power`): size and colour (white, yellow, orange, red-orange) come from the hit against the run's usual hit (a slow average), so it reads the same at 10 damage and at 10,000. Before, size was the share of the germ's health, so every popped speck printed the biggest orange number and a boss hit the smallest white one. Every hit still shows one; crits and boss openings always stand out; ordinary ones leave sooner and strong ones are drawn on top.
- **Low health:** a red LOW HEALTH plate under your cell for 1.8 s as you drop under 30% (at most every 5 s), then a big blinking health bar under the cell while it lasts. It was plain grey text.
- **Pop-ups:** with no boss up, message cards sit at the top (a trophy card used to land under your cell on phones); on desktop the streak counter sits under the pause button instead of mid-screen.
- Words in the dish (COMMANDER, POPPED!, pad prices) use the game's font.

## Bug sweep (2026-12-26, his request; between steps 4 and 5)
He noticed MUTATION level-ups every third level with nothing in the Lab. They were built into every stage (12-22), so the whole game was searched for the same kind of fault: something shown, sold or promised that the campaign gives away, ignores or can't deliver. All fixed; the list is `docs/BUGS.md` B-015 to B-026.
- **Balance without the free mutations:** XP 5 + 5n + 0.05n² (was 5 + 9n + 0.15n² with every 2nd level-up doubled), Lungs XP x1.0, Gut x0.74, damage taken on the first pass of Stage 1 0.38 and Stage 2 0.47, Relapse ramp 4.8 + 0.6 per stage. More level-ups than before: about one every 8 s in Stage 1's first two minutes (was every 12 s, half of them doubled); the first four still come at 6, 17, 26 and 36 s. Tries per stage, 8 casual accounts: 1.2, 1.2, 1.5, 1.9, 2.0 | Relapse 2.1, 1.5, 1.2, 2.0, 2.9.
- **New check:** `tools/qa/perk_audit.gd` plays the same fight with and without every level of every Lab node, shop item and card and reports any that change nothing. Run it after changing a stage override, a perk or a cap.
- **Checks that were blind:** `run_tests.gd` now fails on a script error inside a test; the QA tools' rich profile owns a full Lab; the layout checker opens the campaign's own pages and popups; the monkey beats bosses, uses abilities and watches for free mutations.

