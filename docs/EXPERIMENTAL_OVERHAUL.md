# Experimental overhaul (branch `experimental-overhaul`, from 2026-12-20)

> **Resume here (2026-12-23): read "Part 7" (the sweep fixes and GUI polish, `docs/SWEEP_REPORT_2026-12-23.md`), then "Part 5" (performance + GUI), "Part 4" (his playtest and the four rounds after it), then "Part 3" and "Part 2".** Branch `experimental-overhaul`, made from `ccr-07a4afab-eu5y9r` (the newest line: `crazygamesv3` + WF + the V1 safety net) at `eac9268`. Yousuf's brief (2026-12-20, before going to sleep): "full freedom to do whatever you want with the game ... make it a lot better in all aspects (performance, gameplay, balancing, combat, visuals) ... the primary goal is getting the game on CrazyGames; Google Play later ... I can revert to the previous branch if I think the game is ruined." Work and push only on `experimental-overhaul`. Every change stays behind the existing overhaul toggle (`Main.overhaul` / `balance.overhaul`), so the old look and rules are one flag away, and his previous branches are untouched.

## Part 7 (2026-12-23): the sweep report fixed, GUI polish, the name "Chompocyte"

His brief: fix everything in the sweep, with special focus on making the HUD and menus look really polished (the daily missions above all), then up to three skeptical critic rounds; a better name than "Immune Frenzy".

- **Name:** "Chompocyte". "Petri Panic" can't come back: Ark Labs has a mobile "Petri Panic: Germ Survivor" (a white-blood-cell survivor through skin, blood, lungs, gut and brain) and Steam has a "Petri Panic". The save folder (`project.godot` `config/name`) and package ID keep the old name.
- **Dailies:** three a day (easy / medium / hard, `missions.daily_campaign`), big cards with icons and bars, one free swap, a Daily Chest (gold, Genes, a style) and a 7-chest week (+1,000 gold, +8 Genes; `settings.daily_chests`, merged as the max). First day: three fixed easy ones.
- **Menus:** compact header with BACK everywhere (no full-width bars); quit and start-weapon popups on panels with weapon descriptions (no QUIT on the web); Lab = card tree (desktop rows by branch, phone tabs); Style = framed preview beside the shelves; new Records screen (lifetime, best runs, achievements) reachable from the menu; Settings in two cards; Handbook tabs that don't break words, plus pages for every organ germ and boss.
- **HUD:** one message card at a time (title + line, two queued), one skill callout at a time, smaller and softer ordinary damage numbers (every hit still shows one), boss countdown inside the top panel, key chip for pause, pill notice, tips in the corner, text buttons as outlined pills, results unlocks as one list.
- **Wording:** no "dish"/"Virulence"/"Mother Cell" for other bosses in the campaign ("Difficulty" for side-mode levels, stage-worded unlocks and achievements, `GameData.apply_campaign_wording`).
- **Balance:** Relapse keeps the first pass's cushion (`stages.relapse.overrides`), starts at the Brain's germ strength and its bosses last at least 35 s; Gut and Brain eased, Lungs gives more XP. Casual bot, ~30% of the shop, 24 runs: S4 63%, S5 63%, S6 75%, S8 29%, S9 25%, S10 21% (before: S5 8%, S6 8%, S8 0%, S10 0%). Full shop + Lab still wins almost always (accepted: the end game is the reward).

### Critic rounds (three, the agreed maximum)
Each was a fresh agent told to judge it as a CrazyGames reviewer. Round 1: broken popups and tooltips, placeholder art (pickups, gut villi, style tiles, Handbook germs, side mode cards, chest), HUD clutter. Round 2 (verdict "borderline"): claiming a daily felt like a debug message, Upgrades clipped at 720p, combat text piled up, bosses looked like big germs, the Lungs looked like the Wound. Round 3 verdict **"yes, submit"** after small fixes, all made. What came out of them:
- Dailies: claimed gold flies into a wallet pill, CLAIM ALL, the chest opens in its own popup with the loot and EQUIP, style rewards name their weapon.
- Bosses: upright faces (`tools/build_assets.py _boss_face`), an enraged third atlas row from HP phase 2, hit numbers on the rim.
- Lungs floor is a honeycomb of air sacs; Gut floor is dark terracotta; the base Pulse Bolt is cyan (`weapon_fx.bolt.color`).
- Pause: gold RESUME, two-press QUIT RUN, build names wrap. Results pay the gold into the wallet by themselves.

## Part 6 (2026-12-22): Immune Frenzy, the list from the launch-readiness review

A review of the whole game (with fresh eyes) said CrazyGames would not take it; this pass works through every point.

- **Blockers:** cheat menu off (`CHEATS=1 tools/cg_push.sh` for a playtest build), no build ID in the upload; every text at least 11 px in an 800x450 frame (`crazygames.min_font`, checked by the layout checker at 800x450 and 907x510); renamed **Immune Frenzy** ("Petri Panic" is taken; the project name is unchanged so saves stay); two console errors fixed; covers, trailer and listing redone for this game.
- **Signature move:** a dash **swallows** small germs (`balance.devour`, overhaul only): it heals a little, brings the next dash sooner, the cell swells, gulp sound, "GULP xN".
- **A first stage casual players can win:** the casual bot won Stage 1 2% of the time, now about 9 in 10; passive players dead inside a minute 79% -> about 6%. Stages 2-5 about 35-60% with the upgrades a player has by then. First-pass stages are softened (`stages[].first_overrides`); Relapse keeps its old strength. The casual bot now flees from germ edges, dodges close shots and half the boss slams (`--player casual|wander|bot`).
- **First screen:** closer desktop camera (`landscape_view_height` 620), bigger germs and cell, brighter floors, violet spores, a crowd from second 0.
- **Clutter and pacing:** numbers only for crits/elites/bosses, no skill tips for two runs, about a third fewer level-ups (every third was a MUTATION: 2 levels; taken out 2026-12-26, they belong to the Lab's keystone), one-line death tip.
- **Menu:** locked buttons replaced by one "Clear Stage N to open ..." line.
- **Not done:** the shop's per-tier values (changing them would undo the balance above; a first visit already buys ~20 tiers), and nothing about sound or real-device frame rate, which this sandbox can't judge.

**Two skeptical critic rounds followed** (fresh agents, game and web build only):
- Round 1: P resumes pause, no orphan key badges, instant retry, shop tiers sold in bundles of 5 steps, a face on the cell, early weapon offers, boss card, wording.
- Round 2: Stage 1 has a flesh floor and a gash (`bg_wound.png`, `cut.png`); **a player who has never pressed UPGRADE gets waiting level-ups opened** (first four after 1.5 / 5 s, later ones after 15 s); UPGRADES on the win screen; B/P close the Build screen; a first day of three easy dailies; boss art at 192 px; boss card takes the clearer lane; chest sparks behind the cards; min font 23; a third germ colour at 0:14; brighter Fever Pulse; covers with a horde under fire.
- Fixed on the way: `world_view.gd` had come to reference `UiKit`, so the benchmarks and perf guard measured nothing (and printed "PERF ok"). Perf baseline re-accepted: CPU time -4%, screen fill 2.2 -> 2.7 at 1280x720 (bigger germs and death splats; unchanged at the phone size).

- Round 3 (verdict: it would pass; early deaths are the main risk): the boss label fits ("BOSS FIGHT!"), floating words no longer overlap, a boss card over the cell turns see-through, Space no longer presses results buttons, the P hint only shows with a mouse, the first health step costs 75 (was 126), dailies open after 2 runs. Tried and dropped: a later first elite (65 s or 50 s): the elite's chest is what keeps new players alive (casual S1 91% -> 81% / 75%; passive deaths inside a minute 13% -> 13% / 28%). Kept as they are: level-ups wait behind UPGRADE once it has been pressed (his call).

**His playtest (2026-12-23):** feels good overall. The cover-style hero only flipped left/right: removed, then, having compared, he preferred its look. It is back in layers (body, cilia, nucleus, eyes, brows, mouth) with an eased face that turns to every direction.

**Stage win rates** (casual bot, 32 runs; shop progress 0 / 15% for stage 2 and then 15 / 25 / 45 / 55%): S1 91%, S2 34% / 78%, S3 44%, S4 47%, S5 44%. Passive player on S1: 13% dead inside a minute. These are bot models, not people.

## Part 5 (2026-12-22): performance and GUI, three critic rounds
His brief: "It's much better now but it could be even better. Especially in terms of performance but some of the other visuals too especially gui ... focus on improving the performance as much as physically possible", with a critic after each round, at most 3.

**Measuring.** Chromium at 4x CPU throttle with a software GPU is noisy (same build ±20%). What works: `"--fixed-fps","60","--bench=late"` in `index.html` args and a CDP CPU profile over the same frames (wasm / js / gl split). Phone fps is still unmeasured: ask for it.

**Web engine** (`tools/web_engine/patches/web_perf.patch`, applied by `build.sh`; the zip is rebuilt and committed):
- No explicit swap control. Every frame was drawn offscreen and copied, reading GL state back (`getParameter`, ~10% of the frame).
- Web audio: no position worklet (a main-thread message every ~3 ms per playing sound), one gain node per sound instead of 8, the decoded buffer shared instead of copied twice per play.
- `optimize=speed` gave nothing over `size` (+1.8 MB). The GDScript interpreter is now the largest cost; only running less script helps.

**Web game.**
- Music streams from `<audio>` elements (`Sfx.WEB_MUSIC_JS`, `tools/web_music.sh`, MP3s in `web/music/`). Godot decoded a whole song on the main thread at its first play (a freeze at run start and at the boss) and kept ~100 MB. **A web export without `web_music.sh` has no music.** Package 7.8 → 3.4 MB, wasm heap 166 → 115 MB.
- Phone browsers (Graphics: Fast): the canvas itself is 720 wide (`window.ppDpr` from `Main._cap_web_resolution`), no render-to-texture + stretch.
- HUD panel re-renders half as often.

**All builds.** `Strokes` (thin arcs and lines as batched quads: `draw_arc`/`draw_polyline` make a GPU buffer each per frame); chain lightning batched; elite rings are sprites; one germ pass instead of three; floor stains at 20 Hz; streak digits from a baked atlas; damage numbers on one spot merge. Auto quality can now step back up (it needed frames faster than vsync), holds if that fails, resets per run. Late fight vs the old perf baseline: draw calls −23%, our ms −4% on desktop (the big gains are web only). `canvas_items` doubled because each stroke segment counts; baseline re-accepted.

**GUI.** Round organ cells joined by veins, three star columns, a big PLAY, START WITH as one button + picker, build card on the phone's pause (names, stage, boss countdown), a rim that keeps your cell findable late game, no HUD buttons through overlays, fainter menu germs, wrapped stage subtitle, tip card clear of the ability button, "STAGE n" on locked desktop buttons.

**Checks.** 534 tests; `web_check.js` 5/5; monkey desktop + phone 700 steps ok; key walk 0 failures (now opens the picker). iOS Safari untested (no WebKit here).
**Playtest upload is `tools/cg_push.sh`** (the "Web" preset has no overhaul while `overhaul.all_builds` is false).

## Part 4 (2026-12-22): his playtest, then four more rounds
His notes: not sold on the overhaul yet; the new look is probably better; the campaign "cuts out overall content significantly"; wants hit numbers back; 30-40 fps on stage 2 on his phone; chest basic; level-ups popping up is annoying. Asked for up to 10 rounds with a critic each; **four were done, then usage limits** (round 4's critic was a short code review).

**Round 1.** Level-ups bank behind a glowing UPGRADE button again (shown only while one waits); every hit shows a number (`juice.num_cap`; the old cap of 12 was `perf.max_damage_numbers`); the Bloodstream current is one batch (stage 2: 130 -> 59 draw calls); new chest art and a drop / rattle / burst opening (`ChestShow`, `build_assets.build_chest_art/_sfx`), tap or key to skip.
**Round 2: content back** (`stages.json` `features`, `Campaign.feature_open`, announced on the win screen): after stage 1 dailies (also after 3 runs) + Handbook; 2 free Stasis + Disinfection; 3 the Lab + Swarm; 4 Nucleus. Side modes (`Main._show_side_modes`, `_side`) keep their Virulence levels, floors and coaches. Campaign dailies: `missions.daily_campaign`.
**Round 3: visuals.** Y antibodies, crystal gems, organ scenery (`WorldView.PROPS`, `props.png`), red-gel clots, a boss death that breaks apart with a cure ring at the real purge radius, peach Clot Queen, bigger tiny germs, desktop camera a bit closer (landscape view height 820 -> 740). Fixed: a dead boss's slot handed the boss bar to another germ.
**Round 4: each organ's own germ** (`stages.json` `trait`, World "Organ traits", own RNG stream; flags on the existing germ types, so the 8-type cap holds): platelets leave clots (Blood), puffers burst (Lungs), worms (Gut), linked pairs with a live wire (Brain). NEW GERM card the first time one is near; a chip on the stage card.

**Bot after round 4 (32 runs per stage, seeds 700+800), before -> after the germs:** Blood 47 -> 44, Lungs 44 -> 56, Gut 47 -> 40, Brain 40 -> 50%.
**Phone cost (bench_cost 720x1280, stage 2):** 130 draw calls in the build he played -> 68 now. His phone's frame rate is still unmeasured: ask for it.

**Not done (next, from the critics):** the boss death using her own sprite (shake, swell, burst into chunks, gems streaming in); chest rarity colours and icons that stop one at a time; a mid-stage event per organ; stacked damage numbers fanning out; an Endless/Overtime mode per organ; a weapon loadout in the campaign.

## Part 3 (2026-12-21, evening): critic rounds on the campaign
His brief: "keep improving it, go crazy ... bring in critic agents after every set of changes and then make the changes the critic tells you to." Each round = a set of changes, then a critic agent (CrazyGames reviewer + survivor-like designer) reviews screenshots of every stage (`tools/ui/campaign_shots.gd`: menus, each stage's title / mid fight / boss fight frames, level-up, results; desktop and phone) plus the code, then its findings are applied.

**Round 1 (`20be02e`): organs that play differently.** Each organ has an arena hazard (`stages.json` `hazard` → `balance.hazard`, World "Organs", own RNG stream, the bot reads the telegraphs): Bloodstream = a current that carries you (germs and loose gems drift too; turns every 20 s with chevrons), Lungs = slowing mucus patches, Gut = acid pools that burn you *and* germs (lure them in), Brain = telegraphed synapse lines. Each stage boss has a signature move (`boss.sig`, replaces the slam; `World._boss_signature`): Clot Queen = telegraphed rush leaving slowing clots, Spore Mother = spore bursts around you, Gut Lord = acid pools lobbed at you, Overmind = blinks beside you + a fan of synapse lines. Name cards and phase toasts use each boss's name and `intro` line.
**Critic 1 fixes (`0d22cf3`):** bosses in colours that contrast with their floor + their own silhouettes (`boss_df_clot/spore/gut/mind.png`, `build_assets.build_overhaul_boss`, `boss.sprite`) + a ground ring + radius 84; hazards never in the floor's hue; while a boss lives no timed elites, spawns x0.6, organ hazards wait (`balance.boss_fight`); no final minute in stages (`stages.waves_overrides`); no Symptoms in the Brain; pools placed beside your path; skill callouts (PERFECT!, OVERDRIVE!, MEGA KILL…) pop above the cell (`HudOverlay.pop`); toasts under the boss bar; aura rings only near you; a big boss arrow; a one-time hint per hazard; an opening ring of swarm germs; Lungs floor slate (was violet like the Brain); spawn mixes for Gut/Brain; shop hides Viral Memory (`stages.shop_cut`); equal level-up cards; results: stage-progress bar on a loss, a new-weapon card, no empty highlights.
**Round 2 (`dee2256`): replay.** Stage stars (`Campaign.gd`, `StarRow`, `stages.stars`: clear / clear with half HP / boss dead within 30 s of arriving; 40 x stage gold each the first time; `settings.stage_stars`, no save change). Relapse stages (`GameData.relapse_list`, `stages.relapse`): after the Brain a second map row brings each organ back as stages 6-10 (= Classic Virulence 6-10, so Symptoms flare up), ramp 4.0 + 0.5 per organ, gold x2. Dailies are not recorded in campaign runs.

**Critic 2 fixes (`d9e0dc3`):** BOSS IN m:ss + a bar under the timer; the boss *lands* on screen after a telegraph (`balance.boss_entrance`, `World._update_boss_arrival`), a slow-mo shockwave pops the germs near you; her phases drop chests (`boss_fight.phase_chest_items`); one toast lane; Wound boss at 3:00 and damage x0.7; shop sections + totals (`MetaShop.sections`), evolution upgrades only once seen; passive card totals; one free reroll per stage; desktop boss bar in the top strip; crackling synapse telegraphs; floors recoloured; ivory Clot Queen, mint Spore Mother.
**Round 3 (`eb4692b`):** a stage's new weapon is the next run's first card; a first run's coach goes before any tip; QA: key walk 0 failures, monkey desktop + phone ok, web checks 5/5, perf guard ms +3.3% / draw calls +2.5%.
**Critic 3 fixes (`6581a30`):** a clean landing (its kills feed no streak / MEGA KILL / Surge / chests, one gem magnet pulse, the auto-Surge waits 4 s, no tips during her), the camera leans toward her; loss pays (campaign 25 gold/min + `economy.distance_gold` 120 x progress to the boss); START WITH picker on the stage card (`settings.start_weapon`); stage rules on the title card; streak counter at 60%; aura rings only while inside; Lungs salmon, Gut Lord violet; results list the star goals; shop tiles taller + dimmed when unaffordable + a scroll cue.
**Bot after critic 3 (32 runs per stage):** 53/19/28/38/31% (Wound / Blood / Lungs / Gut / Brain); gold per run ~670-800.
**Critic 4 fixes:** her landing no longer piles up: level-ups wait for her telegraph + 3 s (`Main._boss_intro`), the name card sits in a lane on the half of the screen away from your cell on a dark plate (desktop: under the boss bar, x0.72), the combo counter hides while it shows, the evolution flash is the weapon's colour (not a white-out), tips clear when she's announced, "INCOMING!" replaces "BOSS IN 0:00"; the magnet pulse runs after her shockwave's drops (it missed them) and those kills give 50% XP (`boss_entrance.xp_mult`), clear radius 650 → 1000; at most 2 elites alive (`elite_cap`); damage numbers only for crits, elites and bosses, max 12 (`juice.num_only_big`, hit event `big`); first run: the coach line low on a plate, the first level-up offers Fever Pulse / Nerve Spark / Antibodies, the opening is 3 rings (0.3 / 11 / 22 s), no B or dodge tip (the dodge tip waits for your first hit after that); Commander aura = a soft fill + a COMMANDER label, plainer rules; START WITH names the pick; a loss says what popped you, a tip, and UPGRADES shows "N READY". Bloodstream boss 4:10 → 3:40, ramp 0.5 → 0.4; Lungs ramp 1.3 → 1.2.
**Bot after critic 4 (32 runs per stage, seeds 700+800; Lungs 48 runs, + seed 900):** 63/38/31/44/41% (was 53/19/28/38/31%). Not done: shop tier 1 x3 (a meta-economy change, left for his playtest).
**Round 5:** gems left lying 14 s fly to you (`xp.drift_after_s`: less clutter, no vacuum chore); the stage boss's death sends a wave out from her that pops every germ and clears their shots (`victory_purge`, `World._update_purge`: no XP/gold/kills from it; level-ups don't open after she dies); the stage map shows each boss's face over its node (her sprite in her colour, a dark silhouette while locked; `Main._boss_portrait`). Drift was a big buff (9 s: 66/44/69/41/50%), so 14 s and Lungs XP x0.55 (gain 0.7 → 0.55, ramp back to 1.3).
**Bot after round 5 (32 runs per stage, seeds 700+800; Lungs 48 runs):** 66/41/35/53/34%.
**Critic 5 fixes:** her landing's magnet pulse pulls only the gems her shockwave dropped (pulling every old gem stacked 3-6 level-ups at each fight's start) and those kills give 15% XP; landing kills never burst into Fragments (Bloodstream/Relapse refilled the cleared dish); she never lands on top of you; the name card lane is picked from *her* screen position (the camera centres you, so the old test always chose the top, over her); her HP-phase breaks shed a ring of 10 swarm germs (`boss_fight.phase_spawn`) + hit-stop + shake on top of the chest; no tips in the 8 s before she's due; no stains from landing/purge kills; Lungs and Gut floors 25% darker (`build_assets.STAGE_FLOORS`); the opening rings all at 300 px; win screen names "<boss> down in m:ss"; badges sit inside the button corner; map faces lower, locked ones lighter, room above the Relapse row. With the level-up backlog gone the bot met the first bosses weaker (Wound 66 → 44%), so the Wound/Bloodstream boss HP floors are 13 / 17 s (were 16 / 20).
**Bot after critic 5 (32 runs per stage, seeds 700+800):** 56/34/31/41/41%.
**Round 6:** at least 4 s of play between two level-up screens (`stages.levelup_gap_s`; banked levels wait, one screen takes every banked pick, the first opens at once; presentation only, the bot is unchanged); each new star on the win screen lands with a rising chime and NEXT glows; the "Kill an elite for a chest" toast stays quiet in the 10 s before her (her phases drop the chests). QA: monkey desktop (rich) + phone (new) 1500 steps ok, web checks 5/5, perf guard ms −5.1% / draw calls +1.7% (ok).
**Critic 6 (verdict: "yes, just, for Basic Launch once cheats + SHA are gone") fixes:** level-up screens 4 s apart up to level 3, then 7 s (`stages.levelup_gap_late_s`; 5 screens in the first 27 s before); enemy shots are hot pink-red halos with a white core (`overhaul.presentation.palette.enemy_shot` #ff3b6b, `WorldView._fill_shots`: they read as coins); the name card's lane is chosen once per card (it flipped mid-card), phone cards x0.82; her landing marker slides away when you walk up to it (the snap-aside was a hidden teleport; kept only as the last-frame fallback); badges grow leftward from the corner (`grow_horizontal`); win screen: the beaten boss's portrait stamped CURED; her death bursts into gem/gold sparks (`WorldView.boss_burst`); map faces smaller, on the tile corner; phase chests drop beside her, off her path; no "dish goes quiet" right before her warning; Wound mix grunt 7 / swarm 7 (was 10 / 4: more crowds that pop; 5 / 9 made it 94%); Gut floor 15% darker (25% read near-black).
**Bot after critic 6 (32 runs per stage, seeds 700+800; Wound 48 runs):** 69/38/28/41/41%.
**Round 7:** a new passive card says how far it goes ("Up to +60% at level 5"); callouts on a dark plate; campaign HUD panels more opaque.
**Critic 7 (verdict: "yes, approve for Basic Launch"; must-fix: the passive units and the duplicate style chips) fixes:** passive totals use the stat list + units (Repair "+0.4 HP/s", Thick Wall "+20 max HP"; a < 1.0 test made Repair read "+40%"); one NEW STYLE chip per set ("Candy (4 weapons)", `Main._style_chip_names`); her name card clears the toast lane first (it inherited the warning's lane); callout plates 0.62; Bloodstream's red cells are faint flat ellipses (discs with a pale centre looked like the new shots); a stage may carry its own `budget_curve` (`GameData.apply_stage`): the Wound opens at 3.5/s (was 5.0) so a fresh kit keeps up; a ring of 14 swarm germs 4 s after she lands (`boss_fight.landing_wave`: the arena was empty, area weapons had nothing to hit); Lungs ramp 1.15.
**Bot after critic 7 (32 runs per stage, seeds 700+800; Wound 48 runs):** 73/38/44/47/38%.
**Round 8: openings.** After each signature move (rush, spores, acid, blink) a stage boss is dazed for 1.6 s: she stops, stops pulling and shooting, and takes x1.5 damage (`boss_fight.stagger_s` / `stagger_dmg_mult`, World `boss_sig` 3, event `boss_opening`); the view circles gold stars over her and rings her, Main pops OPENING!. Dodging her move is now the cue to unload (critic 7's idea). The Mother Cell (slam, no `sig`) is unchanged.
**Bot after round 8 (32 runs per stage, seeds 700+800; Wound unchanged from critic 7):** 73/34/53/56/41%.
**Critic 8 (verdict: yes; must-fix: the stagger's mixed signals, teach it, Bloodstream >= 45%) fixes:** no ring burst while she's dazed (it ran before `_boss_threat`'s early return); the opening waits until her spores / acid / synapse lines have landed (`World._sig_resolve_s`; it began while red circles were still under you); it is earned: only if you took no damage since her windup (`_sig_hp0`), else she shrugs (`boss_shrug`); OPENING! floats over her (`WorldView.float_text`) and hits on her read gold while open; a one-time "Clean dodge! She's dazed: hit her" (`settings.seen_opening`, no save change); lines sent while her name card shows wait for it (`HudOverlay._toast_wait`), and the card fades to 35% when she walks under it; the swarm germ is "Speck" in overhaul builds (`overhaul.text_in.enemies`: "Most killed: Spore" read as the Spore Mother); Bloodstream ramp 0.25; `campaign_shots.gd` adds 4 frames later in each boss fight (`sN_fight0-3`).
**Bot after critic 8 (32 runs per stage, seeds 700+800):** 84/47/44/47/41% (the Wound is 73% over 48 runs).
**Round 9:** the Wound's Mother Cell is open for 1.6 s after a slam that missed you (phase 2+), so stage 1 teaches the opening before the signature bosses. Bot Wound 73% over 48 runs (unchanged).
**Critic 9 (verdict: yes; must-fix: the win beat was hijacked, a horde in the first boss fight) fixes:** her death drops no chest when it wins the stage, and a killing blow that skips her phases drops no phase chests or fodder (picking one up paused the cure countdown and the evolution reveal wiped STAGE CLEARED!); no auto-Surge in the win beat; no lull or HORDE INCOMING! from 12 s before she's due until she dies (`World._update_lull`); the name card's lane is chosen by where she is relative to you (the camera leans toward her, so screen halves were a coin flip); the opening forgives 10% max HP of stray damage (`boss_fight.stagger_hp_slack`) and a missed one says SHRUGGED IT OFF the first 3 times; a dodged slam fires half its ring and no grunts, so her opening reads cleanly; the held-back toast lines are cleared each run. QA (round 9 build): monkey desktop + phone 1500 steps ok, key walk 0 failures, perf guard ms +5.9% / draw calls +1.7% (ok).
**Bot after critic 9 (32 runs per stage, seeds 700+800; Wound 48 runs):** 69/47/44/47/41%.

**Bot (32 runs per stage, seeds 700+800, shop share 0/8/18/30/42%):** win before round 1 38/19/34/50/34% → after critic 1 44/16/34/44/50% (then the Brain's ramp 3.2 → 3.6). Relapse 6/8/10 at 55/70/85% shop: 50/25/31%. Perf guard (late fight): 3.25 → 2.92 ms, draw calls +0.8%.

## Part 2 (2026-12-21): the campaign redesign
His reaction to part 1 (below): **"I don't think this is overhaul enough."** Asked what to rebuild: "Up to you. Remember, full overhaul"; cutting: "Cut freely". So the game was restructured, not just reskinned:

| What | Before | Now (overhaul builds) |
|---|---|---|
| Goal | pick a mode (Classic / Disinfection / Swarm / Nucleus / Patient Zero) + a Virulence level 1-10, survive 5:00 | **a campaign of five organ stages**: The Wound → Bloodstream → The Lungs → The Gut → The Brain. Each stage ends when you **kill its boss** (Mother Cell, Clot Queen, Spore Mother, Gut Lord, The Overmind) |
| First launch | a scripted ~90 s hot start (3 tutorial stages) | straight into Stage 1 with four coach lines (`stages.coach`) and the stage's title card |
| Level-ups | banked behind an UPGRADE button, "Pick later" | open at once, pick 1 of 3 (keys 1-3) |
| Surge (Outbreak) | its own button | fires itself when the meter is full; the meter is a ring around DASH |
| In-run buttons | UPGRADE, Surge, ability, DASH | **DASH only** |
| Menu | 8-row hub / carousel: PLAY, Arsenal, Upgrades, Lab, Style, Handbook, Profile, Settings, Dailies pill, Mode Select, Virulence | **stage map + PLAY + Upgrades + Style + Settings** |
| Weapons | bought in the Arsenal, a 4-slot deck | the base four, plus one more per stage cleared (Phago Lash, Interferon Mines, Killer T-Cells, Complement Ray); weapons bought before stay |
| Cut from the campaign | | the Lab + abilities + Genes, Arsenal/deck bonus, Dailies, Handbook, Profile screen, Mode Select, Virulence, Side Effects, the hot start, Swarm / Nucleus / Disinfection modes (their code and tests remain; other builds still have everything) |
| Stage identity | one dish | each organ: its own floor (`bg_blood/lungs/gut/brain.png`), germ mix, rule (curveballs: Fragments, Shielded, Regrowth + Twin affixes, Commander + Daughter Cell; Symptoms in the Brain), boss name + colour, title card |

**How it's built (data first):** `data/stages.json` (stages, campaign `overrides`: `boss_kill_wins`, `outbreak.auto`, Side Effects off, economy; `budget_curve` for a busier opening; `base_weapons`; `coach`). `GameData.apply_stage(d, idx)` = Classic + overrides + spawn mix + `_apply_ladder` (the body of `apply_virulence`, shared: `ramp` compounding HP/damage steps, `mods`, `curveballs`) + boss name/colour/time/HP floor. `GameData.campaign_on`, `stage_list`, `stage_def`, `stage_weapons`. World: `balance.boss_kill_wins` (the boss's death wins after `boss_kill_delay_s`), `outbreak.auto`. Main: `campaign`, `_campaign_first_launch`, `_stage_idx/_stages_open/_stages_cleared/_select_stage`, `_build_campaign_menu` + `_stage_map` + `_refresh_stage_card`, campaign branches in `_start_run`, `_build_results`, the level-up (no Later) and an auto-open of pending level-ups. HUD: `HudOverlay.lean` (no UPGRADE/Surge buttons, `_draw_surge_ring`, STAGE N under the timer). View: per-stage floor and colours from each run's data. **Saves: no change** — stage progress is Classic's Virulence cleared/selected (Profile v4), so existing Classic progress maps onto stages; the developer "All Virulence levels" opens every stage. Sim: `balance_sim --overhaul --stage N`. Tests: `tests/test_campaign.gd`.

**Balance (bot, overhaul, seed 700 x 16 runs per stage, with the shop share a player can afford by then):**
| Stage | shop | win | time p10/p50/p90 | level p50 | gold/run |
|---|---|---|---|---|---|
| 1 The Wound | 0% | 38% | 167 / 254 / 339 s | 19 | 389 |
| 2 Bloodstream | 8% | 25% | 139 / 254 / 283 | 17 | 549 |
| 3 The Lungs | 18% | 44% | 138 / 280 / 313 | 21 | 594 |
| 4 The Gut | 30% | 44% | 162 / 290 / 317 | 37 | 802 |
| 5 The Brain | 42% | 38% | 155 / 205 / 309 | 22 | 744 |
About 20-25 runs from a fresh account to clearing the Brain. Stage 1 alone on a fresh account: 31-56% depending on the seed (boss HP floor 16 s of your DPS there, damage x0.85).

**Checks (part 2):** 502 tests; monkey 1500 steps desktop (rich profile) and phone (new profile → campaign first launch): ok; keyboard walk: 0 failures (the campaign menu's 9 buttons, stage nodes included); web checks: 5/5; playtest build pushed to light213/petri-cg. Also added: the hero with your weapon pool orbiting on the menu, a STAGE CLEARED! shockwave in the dish when the boss dies.

**Open questions for him:** Is the campaign the right spine? Is Stage 1 clearable in 1-3 tries for a new player? Should the Brain unlock an Endless mode? Do auto level-up popups feel better than the banked button he once asked for (feedback #8 in the handoff)? If not, `Main.campaign` gates it: one line.

## Part 1 (2026-12-20)

## The diagnosis (fresh eyes, as a CrazyGames reviewer)
Rendered the first launch (hot start), a fresh Disinfection run, a late-game horde and every screen at 1280x720 (`tools/footage/showcase.gd`, `tools/ui/ui_shots.gd`):
1. **The playfield looked empty and dim.** The dark-field germs were translucent grey-tinted bodies with thin rims on a near-black slide, so at their real size (25-35 px) they read as murky smudges. The floor's counting-chamber grid read as a debug grid.
2. **The hero was smaller than its own orbit orbs** and greyish.
3. **Late game was unreadable:** evolved Pulse Bolt (Cytotoxic Storm) painted the screen with fat pink streaks, and 5-digit damage numbers piled up.
4. **First-minute bugs:** the game title and "STAGE 1" overlapped at 0:02; the CHEATS button sat over gameplay.
5. **Disinfection (the default mode) was sparse** after the first minute: the dish spreads germs over far more area than a screen (bot: ~28 hostiles near the cell vs ~87 in Classic).

## What changed (one commit each, all pushed)
| # | Change | Where | Gameplay? |
|---|---|---|---|
| 1 | **Vivid germs**: opaque, cel-shaded bodies with an ink outline and a contact shadow (tinted per type), plus an untinted detail layer (googly eyes that look at you + a gloss). Both layers live in one atlas (`germs_df.png` 1024x1024: 8 body rows, then 8 detail rows), drawn interleaved from one texture, so it stays one draw call and each germ's eyes stay on its own body. | `tools/build_assets.py` (`_vivid_frames`, `build_overhaul_germs`), `WorldView._fill_enemies`, `MenuBackground`, `CosmeticPreview` | no |
| 2 | **A living agar floor** (`bg_df.png`): deep teal-blue, big soft blotches, a faint cell-wall network, out-of-focus cells; no grid. Clear colour `#10223a`. | `build_overhaul_background` | no |
| 3 | **The hero**: brighter opaque cell with a membrane line and glow (`player_df.png`), drawn x1.3 (`overhaul.player_draw_scale`), with googly eyes (`overhaul.player_eyes`, `CosmeticArt.draw_eyes`: in runs, on the menu hero, in Style previews and swatches). Germs drawn x1.12 (`germ_draw_scale`). Hit circles unchanged. | `WorldView._draw_player`, `CosmeticArt` | no |
| 4 | **Readable numbers**: damage numbers in the display font, compact above 9,999 (`26.9K`, `3.1M`; `DigitAtlas.compact`), at most 22 on screen in the overhaul (`juice.num_max`). | `DigitAtlas`, `WorldView._on_hit` | no |
| 5 | **Slim evolved bolts**: Cytotoxic Storm draws needles (`weapon_fx.bolt.streak_w_evo` 0.55, `tail_alpha_evo` 0.3, `evo_scale` 0.85, smaller glow). | `WorldView._fill_bolts_df` | no |
| 6 | **First minute**: toasts start below the title while it shows; the CHEATS button is never over gameplay (menu + pause only; F2 works); a busier opening (hot start move beat 54 germs, faster fire beat). | `HudOverlay`, `Main._set_screen`, `overhaul.hot_start` | opening only |
| 7 | **Bigger, twinkling gems** (`juice.gem_scale` 1.5), glossy orbit orbs (shade + glint), fainter kill splats. | `WorldView` | no |
| 8 | **A bigger crowd in Disinfection**: `territory.budget_base` (new, default 1.0) multiplies the dish's spawn budget; the overhaul's Disinfection uses 1.5. | `World._update_territory`, `overhaul.mode_overrides.infection` | **yes** |
| 10 | **Swarm allies** drawn as their own germ type in our colour (eyes + a soft ring) from the same atlas/batch (they were tiny white rings). | `WorldView._fill_enemies` | no |
| 11 | **Kill pop**: a dead germ's own sprite swells and fades (`juice.pop_ghost_s` 0.13, 48-slot ring buffer in the enemy batch; the kill event carries `etype`). | `WorldView._add_ghost/_fill_ghosts` | no |
| 12 | **A crisp Mother Cell**: her own 128 px atlas (`boss_df.png`, 2048x256, one small batch drawn only while she lives; she was a 64 px frame stretched ~4x). **Hit flash keeps the colour** (`juice.flash_mix` 0.65, x0.6 on elites/boss; she read as a white blob under fire). | `build_overhaul_boss`, `WorldView` | no |
| 13 | **Nucleus**: the core is a shaded cell with a glossy nucleus that looks at you; tower orbs are glossy beads. | `WorldView._draw_defense` | no |
| 14 | **Disinfection balance**: the x1.5 crowd fades out by Virulence (`territory.budget_base_until_v` 4: whole at V1, none from V4; `World.dish_budget_base`), and the mode's damage taken x2.0 → x1.6 (overhaul override). Found while checking #8: Disinfection at V5 with half the shop was a wall (bot median death 36 s to plain grunts; Classic 204 s, Swarm 160 s), because its own x2.0 compounds with the Virulence ramp. | `World`, `overhaul.mode_overrides.infection` | **yes** |
| 15 | **New covers** (16:9, 2:3, 1:1) from a new `keyart` showcase shot, and both trailers (16:9, and 2:3 rendered with `--crazygames` at 1080x1620 so it shows the new art in the phone layout). In `build/store_kit/` (container only; regenerate with `tools/footage/`). | `tools/footage/showcase.gd` | no |
| 16 | **A death moment**: the white cell bursts (flash, rings, particles, shake; `WorldView.player_burst`) and the results wait 1.1 s (`overhaul.death_beat_s`; not in Nucleus). Before, the results replaced the run on the frame you died. | `Main` "dead", `WorldView` | no |
| 17 | HUD: the SURGE READY toast goes away when the Surge starts; toasts spaced for their pop-in; the streak counter tops out at 88 px (was 104). | `HudOverlay`, `Main` | no |
| 9 | Perf baseline accepted for the new art (see below); DigitAtlas loads its font by path (via UiKit it pulled the `Sfx` autoload into tool scripts and `bench_cost` failed to compile). | `tools/qa/perf/` | no |

### Sim for #8 (bot, overhaul, V1, fresh account, seeds 600+700 x 16 = 32 runs)
| | before | after |
|---|---|---|
| win rate | 44% | 53% |
| time p10/p50/p90 | 121 / 244 / 256 s | 140 / 224 / 251 s |
| level p50 (per seed) | 25 / 25 | 24 / 33 |
| kills | ~1,900 | ~2,870 |
| hostiles within 650 of the cell (`near_mean`, new sim stat) | 27.7 | 35.2 |
**After #14** (same seeds): V1 win 59% (44% / 75% per seed), time p10/p50/p90 128-241 / 241-248 / 253-254 s, kills ~3,230, `near_mean` 35.4; V5 half shop (seed 800 x 12) win 8% → 25%, median death 36 → 56 s (still many deaths in the first 30 s: worth his eye). Classic is untouched (`near_mean` 87, win 38% at 16 runs, seed 500). 16-run variants tried first (seed 500): budget 1.6 / damage 1.6 → 44%, 1.6 / 2.0 → 50%, 1.8 / 1.6 → 50% (base 25%); 1.5 with the mode's damage unchanged was the gentlest.

### Performance (perf_guard vs `eac9268`, 2 rounds, late-game fight 1280x720)
ms total 3.26 → 3.18, draw calls 126.6 → 123.8, sprites +5%, **fill +14%** (1.9x → 2.2x the screen: bigger opaque germs). CPU cost is flat; fill this low is cheap for any GPU, so the new baseline was accepted (`--accept`, `29f33af`). The web build passes `tools/qa/web_check.js` (load, audio unlock, focus pause, resize, memory).

## Builds
- Latest playtest build pushed to light213/petri-cg after #17 (web checks pass again).
- Playtest build on his private page **light213/petri-cg** (pushed with `tools/cg_push.sh`; the menu shows the SHA). The previous playtest build there was `eac9268` (his `ccr-07a4afab-eu5y9r` line): re-push from that branch to get it back.
- `build/crazygames.zip` is rebuilt in the container only (gitignored): `tools/crazygames_build.sh`.

## How to revert
- Everything: check out his previous branch (`ccr-07a4afab-eu5y9r`, or `crazygamesv3`).
- Only the art: `git checkout eac9268 -- assets/processed/overhaul tools/build_assets.py` and set `overhaul.germ_draw_scale` / `player_draw_scale` to 1.0, `player_eyes` false (the view also reads the atlas height, so the old 512-tall atlas needs the old `WorldView` lines back: revert commit `d797ecc`).
- Only the Disinfection crowd: remove `"budget_base": 1.5` from `overhaul.mode_overrides.infection.territory`.

## Checks run
- Layout checker (`tools/qa/layout_check.sh`): 18 sizes, 0 problems. Edge states (`tools/qa/edges.gd`): 0 failures.
- Tests: 497 pass; keyboard walk (`tools/ui/key_walk.gd`) 0 failures (new: `test_overhaul_view.gd`, `test_overhaul_gameplay.gd`).
- Monkey (`tools/qa/monkey.gd`, 2000 steps): desktop fresh profile and phone rich profile, no failures. (The desktop fresh-profile monkey never leaves the menu; same on the base commit, so it's the monkey's profile, not a regression.)
- Web build (`tools/qa/web_check.js`): all 5 checks pass.
- Rendered and looked at: hot start, a fresh Disinfection run, horde, boss, Swarm, Nucleus, every menu at 1280x720 and 720x1280.

## Not changed on purpose
- `overhaul.all_builds` stays false (his rule: other builds get the overhaul only after CrazyGames approves; a test enforces it). Flipping it is the one switch that gives the APK all of this.
- The cheat menu (`balance.crazygames.cheats`) is **off** since Part 6; `CHEATS=1 tools/cg_push.sh` turns it on for one playtest build.
- Things he rejected before (germ wobble, spawn pop-ins, per-type deaths): the kill pop is one generic swell, not per type.

## Still to check (his playtest)
1. Does the new look feel like a real game at first glance (PC and phone)? Any germ type hard to tell apart?
2. Is Disinfection now busy enough, or too easy (bot +9 points)?
3. Do the slimmer Cytotoxic Storm bolts still feel powerful?
4. Anything that looks out of place next to the new art (chest/pickup icons, tower pads, effects)?
5. Disinfection V5+: still too punishing early?
6. The new covers: use them for the resubmission?

## The player cell (2026-12-23, decided)

### Picking it
He was unsure about the hero, so a test build had a CELL switch across 7 looks: Cover, Original, Visor, Bandana, Chomper, Brawler, Amoeba. Design notes: at this size the outline and one strong direction cue matter more than facial detail; the hero must not read as another googly-eyed germ. Two critic rounds had already cut Cyclops (reads as a virus), Neutrophil (germ colours), Comet (reads as a backwards arrow), Antibody (looks like the weapon), Arrow (looks like UI) and Grabber (same as Brawler). His playtest: disliked Brawler and Chomper (removed), liked the other five. Asked which looks best and most fun (eating germs mattering less), Claude said Bandana; he agreed (D-054). The switch and test skins are gone.

Fixed on the way: damage numbers show on every hit again (an earlier declutter change had limited them to big hits); every skin, bought ones too, had been drawn with the White Cell's face.

### Shape and colour
- **Shapes** (cosmetics category `shape`, `scripts/game/hero_art.gd`, overhaul builds): Bandana (default), Original (free), Hungry (the old cover face), Visor, Amoeba. The last three open on clearing Stages 1, 2 and 3 (stat `virulence_classic`, so stages already cleared count). The stage card names the cell a clear opens; the results screen shows it as a card.
- **Colours** (the 13 old cell skins, tab "Colour"): every colour works on every shape (body, outline, cilia, glow, pattern, see-through, rainbow, glitch; `band` and `visor` accents). Style tiles wear your other choice. Locked cell tiles are dimmed only lightly.
- **Saves:** no version bump. `settings.cosmetics` gains a `shape` key; bought and equipped colours are kept, the shape starts as Bandana.
- Other builds (`overhaul_on` false) keep the classic cell and have no shape tab; the colour values are shared, so a few colours look slightly different there too.
- One drawing everywhere: run, menu hero, Style preview and tiles, unlock card. The store cover paints the same Bandana cell (`cover_art.hero`).

### Performance
The first vector version failed the performance guard twice: +27 draw calls (every polygon, line and outline broke the batch), then +12% CPU (hundreds of quads). `HeroArt` now draws only textured quads from a small atlas it builds (disc, soft line, two rings): 1 draw call (Original 3), rims and ball outlines are single ring quads, and the guard passes. New art in it must use the same helpers.

### Colour review (two critic rounds, all 65 combinations on the stage floors)
Round 1 verdict "not ready": Jelly, Chrome, Glitch, Rainbow and Galaxy did not look worth getting, Patient Zero/Tiger read like germs, the Visor lost several colours' identity. Fixes: new hex values (Jelly, Chrome, Galaxy, Patient Zero, Golden, Tiger, Macrophage, Prototype), bolder patterns (metal reflection, torn glitch bars, claw stripes from the rim, four-point twinkles, a rainbow ring), darker visor panel on dark bodies, a light edge for the dark Original. Round 2: ready; its last notes (sparkles read as heal "+", Chrome's reflection as a second mouth, ring behind the eyes) fixed. Scores moved from 3.5-8 to 6.5-8.

A later colour or shape change: render every shape x colour on the floors again before shipping.

## Part 8: menu fixes from the second playtest (2026-12-23)

- A press on the screen you are on no longer replays its entrance (it read as the page reloading): difficulty arrows, stage taps, daily claims, picking a starting weapon.
- Phone pages start at the same height, so BACK stays put.
- Daily missions, side modes and the home menu were being scaled down to fit a 16:9 phone (83%, 88%, 94%); they now fit at full size.
- The phone Lab opens on an overview of the four branches; a branch opens on tap, BACK returns.
- Phone Settings uses the same two cards as desktop.
- Side modes: the pause rules are a two-column list, results no longer push MENU off screen, no stray "GERM" label.
- The name "Chompocyte" was rejected; no new cover art or trailers until a name is chosen.

## Part 9: the name, harder stages, rebalanced gold (2026-12-23)

**Name:** "One Cell Army". Menu logo (two lines, the cell beside ARMY), title, loading screen, app label. Covers and trailers still show the old name.

**His notes:** we take too little damage (stages 3 up should not be that easy); stages pay far too much gold and the other modes far too little.

| Number | Before | Now |
|---|---|---|
| Damage let through, first pass (`first_overrides`, before the ramp): Blood | 0.45 | 0.55 |
| Lungs, Gut, Brain | 0.45 | 1.0 |
| Relapse (`relapse.overrides`) | 0.45 | 1.0 |
| Regen, stages 3+ and Relapse | 0.6 | 0.3 |
| Low-health cushion (`low_hp_mult`), stages 3+ and Relapse | 0.6 / 0.7 | 0.8 |
| Stage base gold (`stages.overrides.economy.mode_gold_mult`) | 1.5 | 1.1 |
| Relapse gold | x2 | x1.5 |
| Side modes (`overhaul.mode_overrides`): Disinfection / Swarm / Nucleus | 1.0 / 1.0 / 1.8 | 2.0 / 2.5 / 4.0 |

Stage 1 is unchanged.

**Sims** (bot, seed 700; 32 runs now, 32 before; `shop` = share of each upgrade's tiers). "Lost" = health bars of damage taken per run, p50 (new stat `hp_lost_p50`; `low_hp_p50` = lowest health reached).

| Stage, shop | win before → now | gold/run before → now | lost now |
|---|---|---|---|
| 1, 0% (unchanged damage) | 91% → 91% | 954 → ~700 | n/a |
| 2, 0% / 20% | 88 / 100% → 81 / 97% | 1319 → 944 | 0.87 / 0.41 |
| 3, 0% / 20% | 84 / 97% → 47 / 88% | 1327 → 740-1050 | 1.43 / 0.65 |
| 4, 0% / 20% | 81 / 94% → 47 / 72% | 1513 → 852-1111 | 1.62 / 1.06 |
| 5, 0% / 20% | 75 / 91% → 22 / 81% | 1648 → 725-1295 | 1.83 / 1.11 |
| 6 / 8 / 10, 60% | 100% → 84 / 94 / 91% | 3688-5899 → 1879-3092 | 0.70 / 0.73 / 0.19 |

Side modes, 20% shop: Disinfection 327 → 654, Swarm 269 → 674, Nucleus 263 → 584.

**Watch:** a heavily upgraded account (45% of the shop) still takes very little (lost 0.05-0.25, 94-100% wins). Cheaper gold slows how soon that happens; if it still feels easy when upgraded, the next lever is enemy HP (`ramp`) or the shop's armor/HP/regen.

## Part 10: simple menu, round intros, new loading screen (2026-12-24)

Built from his picks on mockups (he disliked the body map and the first loading screens).

- **Menu** (`Main._build_campaign_menu`, `StageArt`; `BodyMap` removed): one column everywhere. Boss and your cell (tap for the stage's details), name and one line (the next star once cleared), five level tiles with stars, PLAY with the start weapon, round buttons for what's open. Relapse 6-10 behind a tab above the tiles. The Handbook moved to Settings → Guide.
- **Round intros** (`RoundIntro`, cosmetic category `intro`, `balance.overhaul.intro`): Versus and Dive free, Heartbeat 600 gold, Case File after Stage 3. They show the stage's boss (side modes: the mode's name and the Mother Cell). 3.2 s, 2.6 s on a replay (1.8/1.1 was too fast for him), tap or key skips, none on a first launch. The world does not step under one.
- **Loading screen**: "focus" (`tools/web_loading/`), in the CrazyGames and Web exports. The zip is 19.88 MB.

## Part 11: the Army prototype, and limits on weapons and evolutions (2026-12-28)

**Outcome (2026-12-28, D-056): left out of the game.** Yousuf played it: "nice", "kinda cool", not more. The code, tests and CHEATS switches stay, off; nothing in a normal build shows it. No weapon or evolution limit was added (4 weapons, no evolution limit, as before), and the weapon effects stay as they are (he said no to lighter Fever Spike and Engulfing Maw).
- **Why it fell short (Claude's view; he agreed to leave it out):** it reads as a helper drone. You can't tell it repeats your moves, you never decide anything about it, and its death just happens to you.
- **If it is ever picked up again, start here: save your past self.** At the second it died, the kind of germ that killed it comes for it, marked, with a short countdown. Kill that germ in time and your past self lives on to the boss; fail and it bursts. If that moment isn't exciting either, drop the Army for good.

**A prototype, off by default** (`balance.army.enabled` false; a run without it is byte-identical). Every finished campaign run (30 s or longer) leaves a past self that fights beside you in later runs. Nothing about it is final.

- **Recording** (`Army`, `scripts/core/army.gd`): moves every 0.25 s, weapon levels over time, damage per weapon, how the run ended, shape and colour. About 0.7 KB for 40 s, about 3-4 KB for a full run; the last 5 are kept in `settings.army_cells` (no save bump).
- **Playback** (`World.set_army`, `_update_army`): its old dodges around you, never under you (`min_gap`), with ONE weapon: the one it did most damage with, but not the weapon you start with (Pulse Bolt helpers doubled the bolts on screen, 35 -> 65). The weapon has the levels it had by that second, uses your bonuses and hits at `power` 0.8. It can't be hurt. A cell from a lost run bursts at the second that run ended; a winner's stays.
- It runs the player's own weapon code with the state swapped in, so all 8 weapons and evolutions work. Its damage counts as "army" (results: "Your Army"), has no crits or streak bonus, and raises elite and boss health floors.
- **Look:** see-through and blue, faint effects, small numbers in its own colour, no weapon sounds.
- **To try it:** a playtest build with cheats → CHEATS → PROTOTYPES: Army (0-3 past runs), Weapons a run (4/3/2), Evolutions a run (no limit/2/1). Those builds record even while the Army is off.
- Cost: 0.02 ms a step for one cell, 0.11 ms for three; about 0-3 more draw calls (66.5 -> 66.6 and 69.9 in two captures).

**What fills the screen** (own attacks as a share of a desktop screen, estimated from effect sizes and lifetimes; same late Stage 3 fight, maxed weapons):

| Loadout | None evolved | 1 evolved (bolt) | All evolved |
|---|---|---|---|
| Bolt, Antibodies, Fever, Nerve | 3.7% | 7.4% | 21.5% |
| Bolt, Antibodies, Fever | 3.4% | 7.5% | 19.9% |
| Bolt, Antibodies | 1.0% | 4.8% | 5.9% |

Evolutions fill the screen, not weapon count. Alone and evolved: Fever Spike 12.1%, Engulfing Maw 8.8%, Cytokine Field 6.5%, Membrane Attack 4.6%, Cytotoxic Storm 4.4%, Immune Wall 1.7%, Neural Storm 1.5%, T-Cell Squadron 0.1%. The later evolutions add little damage too: with the bolt evolved, evolving the rest adds only 2-16% damage for up to three times the clutter.

**Difficulty** (`tools/sim/limits_sim.gd`: 4 casual-bot accounts, 10 stages, 80 runs a row, same saves; a row is good to about ±5 points):

| Setup | Bot wins | First evolution | Army damage |
|---|---|---|---|
| Today (4 weapons, no limit) | 61% | 146 s | |
| 3 weapons | 60% | 132 s | |
| 1 evolution | 55% | 146 s | |
| 3 weapons, 1 evolution | 60% | 132 s | |
| Today + 1 past self (power 0.5) | 61% | 129 s | 9% |
| 3 weapons, 1 evolution + 1 past self (0.5) | 54% | 124 s | 8% |
| 3 weapons, 1 evolution + 1 past self (**0.8**) | 57% | 115 s | 11% |
| 3 weapons, 1 evolution + 3 past selves (0.5) | 74% | 134 s | 21% |

Bots average fewer than one evolution a run, so these rows understate what the limit takes from a strong player.

**Recommendation at the time (not taken): 3 weapons and 1 evolution a run, with 1 past self.** The evolution limit clears the screen; 3 weapons is for the Army's sake (it brings the weapon you couldn't) and evolves you a little sooner. No goal, trophy, daily or style needs two evolutions in one run.

**Before it could ship** (if it is ever picked up again): with one evolution a run, the player should choose which weapon evolves, and other maxed weapons need a clear "MAX" state; the Arsenal deck and Guide texts say 4 weapons.
