# The crazygamesv3 overhaul (plan for discussion, 2026-12-01)

> **Resume here (2026-12-04): WF is built** (a simple first ten minutes, see "WF done"; on branch `ccr-07a4afab-eu5y9r` from `crazygamesv3`, merge it in when he's happy). **WD is complete** (D1-D5; see "WD"). **Next: Q7** (his manual pass; write the checklist first) and Q8, then W10. Still waiting on him: his replay of the new tutorial, his W9 Lab playtest (Toxin maybe too strong), his Chromebook numbers (W8), his notes on the WD build (dailies difficulty/claiming, weapon styles).
>
> **Older resume box (2026-12-03):** W8 parts 1-3 done (packed particles, sound budget, HUD rebake throttle, bolt streaks, inlined grid keys); **W8 paused** until his Chromebook benchmark (CrazyGames' players are mostly on computers; he declined cuts that lower quality). **W9 the Lab rework done** (his decisions, see "W9"); **WQ Q1-Q6 done** (layout checker, monkey, soak, saves + edge states, input + web, perf guard; 9 bugs fixed, `docs/BUGS.md`); B-010 (tutorial softlock: Q pressed before the IMMUNE SURGE beat) fixed; **WQ QT done** (the opening tutorial: DASH NOW freezes on the Lancer's impact, Surge meter waits for its beat, no freeze over 10 s, player-style tests; `docs/QA_PLAN.md` "QT built"); next: his replay of the first launch, then **WQ Q7** (his manual pass on phone + laptop: a one-page checklist) and Q8 (fix rounds, exit check), then the rest of **WQ, the bug sweep** (`docs/QA_PLAN.md` Q1-Q8, his call 2026-12-03: all of it before W10; start with Q1 layout checker + Q2 monkey), then W10 (cheats off, zip, resubmit). His W9 playtest notes can come in alongside.
>
> **Older resume box (2026-12-01; superseded by the 2026-12-03 update above).** Branch `crazygamesv3`, all pushed. **Done: W1 (late-game perf + auto quality), W2 (desktop menu hub + Mode Select), W3 (desktop screens use the width; Lab revised: popup kept on his request), W4 (Arsenal loadout, revised after his notes), W5 (the Handbook), W6 (Virulence curveballs, Claude's 7 picks, stacking, with a damage offset at V7-V10), W7 (polish: his 11 picks).** **Next on his "next": W8 re-measure** (perf of everything new against the W1 late-game bench) (his picks: everything in §5 except #8; table of what exists), W8 re-measure, W9 Lab (pending his details), W10 cheats off + zip + resubmit.
> **Per step:** build it, check it visually (`tools/ui/ui_shots.gd` at 1280x720 with `--crazygames` and at 720x1280; `tools/ui/key_walk.gd`), run the tests (444 after Q5), update this file ("Wn done" + the order table) + `docs/PIPELINE.md` + CLAUDE.md "Now", commit, push `crazygamesv3`, then upload the playtest build with `tools/cg_push.sh <butler>` (private itch page light213/petri-cg; `BUTLER_API_KEY` is in the environment; this container had butler at `/opt/butler/butler`, a fresh one needs it downloaded from broth.itch.zone and the web export templates installed) and send him screenshots (SendUserFile).
> **His feedback so far in this overhaul:** Arsenal hold/drag unclear + SWAP IN useless, Show FPS hidden on his phone (both fixed, "W4 revised"); the desktop Lab side panel was "weird and bad to use" → the popup is back (W3 revised). The real cause was a hub bug (fixed). Not yet tried by him: W2 hub, Arsenal drag/drop on a real mouse/phone, auto quality on his devices.

Branch **`crazygamesv3`** (from `crazygamesv2` at `b311021`, so it has all of V0-V9, the balance pass and the CrazyGames SDK). The Play launch still waits for CrazyGames approval. `docs/CRAZYGAMESV2_PLAN.md` is history for this branch.

**Rules:** the same as v2 unless Yousuf changes them. Gameplay and look changes are gated on `Main.overhaul`, with their numbers in `data/`. Desktop-only layout goes on `landscape`, never on `crazygames`. Balance changes need the sim before and after (CLAUDE.md rule 2). Nothing may cost measurable frame time compared with the S8 numbers (`tools/sim/bench_cost.gd`). Steps are built one at a time, when he says "next".

## Yousuf's decisions (2026-12-01)
1. **Menu:** Claude's pick, the (A) game hub + Mode Select. Change it if it looks bad in playtests.
2. **Arsenal:** yes. Slot 1 = start weapon, click-to-swap + drag.
3. **Virulence:** **don't flatten anything** (the new weapons made us much stronger). Keep every current number and modifier, and **add** the new curveballs **only at V4 and above**. He picks from Claude's candidate list (below).
4. **Lab: pending.** His view: the first two branches (Toxin, Membrane) are too weak and the last (Genome) is too strong because of Mutation, though he loves the concept. He'll give details when we get there. Claude's input is below.
5. **Performance:** no specific spot, but frames drop in the **late game with several evolutions stacked** (worse since the new weapons), on mobile and on his laptop, and the laptop heats up in long late-game sessions.
6. **Polish:** open to Claude's ideas; he decides (list below).
7. **Tips menu name:** **Handbook**.

## Yousuf's list (2026-12-01)
1. Performance
2. UI/UX
3. The Arsenal menu (equipping, unequipping and using weapons feels bad)
4. The main menu look: maybe a proper game-style desktop menu that can take more buttons without clutter
5. Polish
6. Virulence scaling with more than bigger numbers
7. A better Lab
8. A Hints/Tips menu: a small wiki (e.g. "equip fewer weapons to evolve faster")

## What I found (screenshots of every screen at 1280x720, CrazyGames build)
- **The desktop screens are phone screens.** Arsenal, Upgrades, Lab, Settings and Style are a 600-640 px column in the middle of a 1280 px screen, with two thirds of it empty. This one cause drives most of the "feels trash" problems. The Arsenal fits about 2.5 weapons, the Lab shows 4 of its 7 tiers, and both need scrolling. Settings is taller than the screen (1121 px against 960) and gets shrunk to 83%.
- **Main menu:** the right column holds the mode card, the Virulence +/- buttons, the page dots, PLAY and 5 tiles. A 6th tile (Tips) would make the bottom row too tight. Daily, the settings gear and gold sit far apart, and the left half is only the title and the hero.
- **Arsenal:** one long list of tall cards. Every card has its own UNEQUIP / SET START / EQUIP button. With a full deck you have to unequip one weapon before you can equip another ("Deck full: unequip one first"). START is a separate idea from "equipped". Nothing shows the deck as 4 slots, nothing compares weapons, and the "fewer weapons = faster evolutions" tip is one grey line.
- **Lab:** a grid of small dim icons reading "0/3". It doesn't say why a node is locked, the shop line is "Win Virulence levels to earn Genes" next to a 0 balance, and most first-tier nodes are small stat bumps.
- **Virulence:** 10 levels in `difficulty.json`. Each adds one modifier, and 9 of the 10 are a multiplier (speed +10%, knockback, +25% spawns, ranged weight, i-frames, an earlier final minute, an earlier boss, +25% damage, +25% HP), on top of a compounding HP×1.5 / damage×1.22 ramp. Symptoms (V5+) are the only new mechanic.
- **Performance:** our own code is about 2.2 ms a frame and about 81 draw calls (S8). The sandbox uses a software GPU, so **real frame times can only come from his machines**. The open lever is the web's ~0.4 ms per sound started. I don't know what he saw or on which machine.

## Proposals per item (my recommendation first)

### 1. Performance
- **Updated after his answer:** the cost is **late game with stacked evolutions**, and he also sees heat. Today's benchmark fight (`bench_cost.gd`) uses the old 4 weapons and no evolutions, so it never measured this. Plan:
  - **P-0: a new "late game" benchmark.** A fixed-seed fight at 4:00+ with 170 germs and a full deck where all 4 weapons are evolved (plus a variant with the new weapons: Lash/Maw, Mines/Cytokine Field, T-Cells/Squadron, Ray/Membrane Attack). Measure ms per weapon (Prof sections), effects and sounds per second, and draw calls. It's added to `bench_cost.gd` as `--late`, so every later fix is measured on the same fight.
  - **P-1: fix the top costs it finds,** without any visible downgrade. Likely suspects: the per-frame queries of chains, T-Cells and mines over 170 germs, effects spawned per hit by evolved weapons, and the sound starts (~0.4 ms each on the web).
  - **P-2: a heat cap.** "Max" frame rate on a 120/144 Hz laptop or phone runs 2-2.4× the work of 60. Check what the web build defaults to, and make 60 the default in runs on web and desktop (60 is already the phone default). This alone can cut the heat roughly in half on high-refresh screens.
  - **P-3: automatic quality** (P-b below), as the safety net for weak machines.
- **P-a: his numbers (now optional).** Run the CrazyGames build locally, press F9 on the menu and send the BENCH + PROF lines from his PC and from the weakest laptop he can borrow. Also tell me *when* it stutters (menu? first seconds? late game? Outbreak? evolution?). Without this I'd be guessing.
- **P-b: automatic quality (my main proposal).** We can't test every laptop, so let the game adapt. If the frame time stays over budget for about 3 s in a run, step down one tier: fewer particles/sparks → web caps (`balance.web`) → render scale (Fast). Step back up when there's headroom. Tiers live in data, the change is never visible as a pop, and it shows in Settings as "Auto". This is what keeps a weak laptop at 60 fps.
- **P-c: load time and first frame.** Measure the download (`.pck` + `.wasm`) and time to the menu, then compress audio (music as lower-bitrate OGG) and lazy-load the music that isn't needed at start. CrazyGames weighs load time heavily.
- **P-d: fix what P-a shows** (sounds on the web, effects at Outbreak or evolutions, the menu background's idle cost).

### 2 + 4. Main menu and UI/UX: a real desktop menu
**Recommendation: (A) a "game hub" layout, desktop only (portrait/phone keeps today's menu).**
- **Left:** a vertical list of big display-font buttons: **PLAY**, ARSENAL, UPGRADES, LAB, STYLE, HANDBOOK, PROFILE, SETTINGS. It takes more buttons without clutter (that's why most PC games use it). Hover slides the button right and plays a tick. Badges (NEW, BUY, 3 Genes ready) sit on the right edge.
- **Right/centre:** a big hero showcase: the title, the cell in its equipped skin **with your equipped weapons orbiting it** (so the Arsenal shows on the menu), and the germs drifting behind.
- **Top bar:** gold, Genes, DAILY n/3 (n/10 + "TO CLAIM" since WD), a small settings gear.
- **PLAY opens a Mode Select screen**: the modes as large cards side by side (unlocked/locked, best record), Virulence as a row of 10 pips under the chosen card with each level's rule shown, and a big START. This removes the carousel and the +/- buttons from the menu.
- Alternatives: (B) keep today's layout and just add a 6th tile (cheap, but it stays cramped); (C) a bottom tab bar like a mobile game (works on phone and desktop, but looks less like a PC game).

**Desktop screens use the width (all landscape screens):** a two-pane pattern. On the left is the list or grid, on the right a detail panel for whatever is hovered or selected. Arsenal, Upgrades, Lab, Style and the Field Guide all use it. No more phone column, and no scrolling for 8 weapons or 7 Lab tiers. Settings becomes two columns or tabs (Game / Audio / Graphics / Controls).

### 3. Arsenal: a loadout screen
- **Top: the deck as 4 big slots.** Slot 1 is the start weapon (a "START" ribbon), so START is no longer a separate button.
- **Below: all 8 weapons as a grid of tiles** (owned / BUY price / locked with progress).
- **One action per tile:** click (or Enter) on an owned weapon → it goes into the first empty slot. If the deck is full, it's picked up and you click the slot to **swap** (no unequip first). Click a slot to remove it. Drag a tile onto a slot, or drag between slots to reorder (moving one into slot 1 makes it the start). Keyboard: arrows + Enter, same behaviour.
- **Right: the detail panel.** Big icon, what it does, damage and rate as simple bars, its **evolution path drawn as icons** (weapon max → [partner] → evolved weapon), and a short tip ("Fewer weapons in the deck = faster evolutions").
- A deck summary line: "3 weapons: you'll evolve sooner."
- Rules stay in `Arsenal` (add `swap`/`move`, tested). No save change.

### 5. Polish: Claude's ideas (he picks)
Menus and flow:
1. **One transition everywhere:** a short slide + fade between screens, and the same pop-in for overlays (today some screens fade, some appear instantly).
2. **Hover on every desktop control:** a lift, a soft tick sound, and a tooltip after 0.4 s on icons (shop tiles, Lab nodes, weapon tiles).
3. **Count-up numbers** wherever gold or Genes change (buying, results, missions), with a coin sound per step.
4. **Locked and empty states always say why and how** ("Win Virulence 1 to earn your first Genes" instead of a 0 balance and grey icons).
5. **Consistent type:** every title and item name in Lilita; body text in the default font only for sentences.
6. **A loading screen** with the logo and a Handbook tip, instead of a blank page while the game loads.

In the run:
7. **Level-up cards on desktop:** wider cards side by side, with the evolution path shown as icons on the card.
8. **Evolution moment:** a 0.5 s freeze-frame with the new weapon's name banner (presentation only, no balance change).
9. **The Mother Cell's entrance:** a short warning, a camera nudge toward her and a name card, so the boss arrives like a boss.
10. **Pause screen on desktop:** your build (weapons, evolutions, Virulence curveballs) in two panes instead of a narrow column.

After the run:
11. **The results screen tells a story:** a timeline strip (evolutions, elites, Outbreaks, the death or the win), a best-moment stat ("Biggest MEGA KILL: 41") and a Handbook tip that fits the run.
12. **Personal-best fanfare:** a new best time or streak gets its own banner and sound.

Plus his own list whenever something bugs him in a playtest.

**His picks (2026-12-01): all except 8.** Checked against the code:
| # | Already there | Still to build |
|---|---|---|
| 1 | `UiKit.fade_in` / `reveal` pop children in | a shared slide + fade between screens |
| 2 | buttons grow and brighten on hover (`UiKit.hover`) | a tick sound on hover, tooltips on icon tiles (none today) |
| 3 | results score and gold count up (`UiKit.count_up`) | the menu gold/Genes pill, shop/Lab/Arsenal purchases, mission payouts |
| 4 | some locked tiles show a goal | every locked/empty state says why and how |
| 5 | titles in Lilita | item names (weapon, shop, Lab) still in the body font |
| 6 | nothing (the browser shows a blank page, then Godot's boot screen) | a branded loading screen with a tip |
| 7 | (check the landscape level-up at W7) | wide side-by-side cards with the evolution path |
| 8 | **already built** (S5 evolution reveal panel + sound); not picked | - |
| 9 | "MOTHER CELL INCOMING" banner + toasts | camera nudge + name card |
| 10 | pause screen (narrow column) | two-pane build view on desktop |
| 11 | stat tiles, score, NEW BEST chip | timeline strip, best-moment stat, a fitting Handbook tip |
| 12 | "NEW BEST!" chip, "NEW BEST STREAK!" toast | a proper banner + sound |

### 6. Virulence: new curveballs from V4 (his decision: keep every number, add rules)
Today's ladder stays exactly as it is: V2 Quick germs, V3 Heavy crowd, V4 Swarming, V5 Spitters (+ Symptoms), V6 Thin membrane, V7 Early climax, V8 Mother's wrath, V9 Virulent, V10 Pandemic, plus the HP/damage ramp. **V1-V3 stay byte-identical** (the curveballs never run below V4, so their sims don't move). From V4, each level **adds one curveball** that stacks. All of them use existing germ types (flags and affixes, within the 8-type cap) and existing draw paths. Each one is data in `difficulty.json` (`curveball` per level, numbers in a `curveballs` table), shown as an icon chip on Mode Select and in the pause screen, warned the first time you meet it, and handled by the bot.

**Candidates (he picks 7 for V4-V10; my picks are starred, in a suggested order of difficulty):**
| # | Curveball | What it does | Why it's interesting |
|---|---|---|---|
| ★1 | **Fragments** | small germs burst into 2 tiny fast ones on death | crowds stay dense, AoE and Antibodies matter |
| ★2 | **Shielded** | some germs spawn inside a bubble that blocks the first hit (bubble visible) | counters spray-everything builds, rewards Ray/Lash/Bolt |
| ★3 | **Twin affixes** | elites get 2 telegraphed affixes | elites become real fights |
| ★4 | **Regrowth** | germs that aren't hit for 3 s heal over time | you can't kite forever and leave stragglers |
| ★5 | **Commander** | one elite per wave buffs nearby germs (speed + armour aura, drawn as a ring) | kill-priority decisions |
| ★6 | **Resistance** | germs slowly adapt to your most-damaging weapon (up to −25% from it, shown on the HUD) | pushes a varied deck, ties into the Arsenal |
| ★7 | **Daughter Cell** | the Mother Cell splits off a smaller second boss at 50% HP | a true final exam |
| 8 | **Toxic pools** | elites leave a short-lived hazard on death | where you kill matters |
| 9 | **Flankers** | small fast packs spawn behind your movement direction | punishes running in a straight line |
| 10 | **Mutating elites** | an elite's affix changes at half HP | keeps elite fights unpredictable |
| 11 | **Spore clouds** | Spitter shots leave a slowing cloud | movement pressure |

Suggested ladder: V4 Fragments, V5 Shielded, V6 Twin affixes, V7 Regrowth, V8 Commander, V9 Resistance, V10 Daughter Cell. Per mode: the data says which modes get each curveball (e.g. Flankers make no sense in Nucleus, whose ramp stays separate). The sim runs before and after for every mode at V4-V10, but nothing is re-tuned to a target unless he asks: harder is the point.

### 7. The Lab: DECIDED 2026-12-03 (built as W9, see "W9" below)
**Status (history):** decisions were pending. He'll say specifically what to do when we reach it. His view so far: Toxin and Membrane are too weak, Genome is too strong because of Mutation (a concept he loves).

**Claude's input, for when we get there:**
- **Why Genome is too strong:** Mutation gives 2 levels on one card *every* level-up, Lucky Strain adds a 4th card, and the v2 weapon deck already shrinks the pool. Together, a 2-3 weapon deck maxes and evolves about twice as fast, and evolutions are where the power is. It multiplies everything else instead of adding to it.
- **Keep Mutation, give it a rhythm.** Options: (a) a mutated card shows on every 3rd level-up (a "MUTATION READY" beat), (b) mutations stop once a weapon is evolved, or (c) a mutated card is always one you *don't* own yet, so it speeds up new weapons, not the evolution rush. My pick is (a): it keeps the fun moment and makes it an event. Lucky Strain is probably fine on its own.
- **Why Toxin and Membrane feel weak:** most of their nodes are flat or situational (Toxic Burst, Overkill, Last Stand, Feed, Clotting) and don't grow with evolutions. Late game, when the build is evolved, they're noise.
- **Toxin should scale with your build:** e.g. "Evolved weapons hit +X% harder" per level; Lysis bursts that chain; a keystone "Glass Cell: −40% max HP, +40% damage".
- **Membrane should turn defence into offence:** Recoil deals damage, Biofilm breaking fires a nova, Thick Skin i-frames make you ram germs. Survival nodes that also kill feel stronger than "+HP".
- **Look (independent of balance):** the whole tree on one screen at desktop width, lit lines between nodes, a detail panel on hover (each level's effect, why it's locked, the cost), and a glow on affordable nodes.
- **Opening:** a small Gene trickle from Mother Cell kills at any Virulence, so the Lab opens before the first win (an economy change, sim it).
- **Specialisations** (per mode, long planned) would fix Nucleus V10 at 0%.
- Every Lab change needs `Profile.migrate_lab` refunds and the `--lab all/alt` sims before and after.

### 8. The Handbook (the hints/tips wiki)
- A new **HANDBOOK** screen (his name choice), driven by `data/guide.json`: categories (Basics, Weapons & Evolutions, The Arsenal, Dash & Skill Moves, Modes, Virulence, The Lab, Gold & Genes), each entry a title, a few lines and an icon.
- **Pages built from game data automatically:** every weapon with its evolution path, every germ type and elite affix (a small bestiary, revealed once seen), and every Virulence rule. These stay correct when numbers change.
- Entries unlock as they become relevant (locked ones show "???", a tease). NEW badges, linked from the results "Tip" line and from the menu.
- Example entry: *"Fast evolutions: equip only 2-3 weapons in the Arsenal. Fewer weapons in the pool means each level-up is more likely to offer the one you're maxing."*
- Pure data plus one screen, with tests (every entry valid, every weapon page has an evolution).

## W1 done (2026-12-01): late-game performance
**Measured first.** New late-game benchmark: the final minute (4:05) with a maxed deck where all 4 weapons are evolved and 4 passives are maxed (`Benchmark.LATE`). Shift+F9 on the menu, the LATE-GAME TEST button after a benchmark, or `bench_cost.gd --late classic|new [--quality N]`. It adds per-weapon Prof sections (`w.<id>`) and sounds per group (`Sfx.count_names`). Desktop native, 1280x720, the identical fight each run (our code only; the sandbox has no real GPU):

| Fight | sim | view | HUD | total | draw calls | sounds/s* |
|---|---|---|---|---|---|---|
| old benchmark (2:50, 4 weapons, no evolutions) | 0.80 | 1.28 | 0.56 | 2.6 ms | 90 | 24 |
| **late, the 4 free weapons evolved** | 1.43 | 2.27 | 0.52 | **4.2 ms** | 136 | 66-89 |
| late, the 4 bought weapons evolved | 1.26 | 1.83 | 0.56 | 3.7 ms | 136 | 54 |
*the sound counter runs on wall-clock gaps while the bench runs slower than real time, so read sounds/s as a trend only.

**What costs:** late game is ~1.6× the old benchmark. Evolved Pulse Bolt (Cytotoxic Storm) is the biggest single cost: ~80 bolts on screen, each a comet of ~11 sprites (`view.bullets_dots` 0.7 ms), and its hits and kills (`sim.bullets` 0.45 ms, mostly damage and kill processing, which is gameplay). Then the evolved weapons' effects (rings, Neural Storm bolts, glow lines: `view.fx_draw`/`fx_update` ~0.7 ms), up to ~90 sounds a second (each ~0.4 ms on the web), and +46 draw calls (more icons in the HUD strip, the evolved weapons' lines). On a phone's browser this is roughly 3.5-6× slower: ~15-25 ms, over a 60 fps frame. That matches what he feels.

**Heat cap:** already in place. Frame rate defaults to 60 in runs on every build (Settings → Frame rate). Only "Max" on a 120/144 Hz screen does more frames. Nothing to change.

**Built: auto quality** (`AutoQuality`, `balance.perf.auto_quality`, Settings → Graphics → Auto quality, on by default). When a run can't hold its frame cap for ~2 s it steps down a tier; after ~10 s of headroom it steps back up. Tier 0 is the full look, so a machine that keeps up sees no change (and the standard benchmark is unchanged). The tiers:
- 1: effects ×0.7, hit sparks ×0.5, bolt tails 60% as long, one shared gap of 30 ms for hit/pickup/shoot sounds.
- 2: effects ×0.45, sparks ×0.34, bolt tails 35% as long, sound gap 50 ms, and the faint wide under-glow of chains, Neural Storm, Fever rings, the Lash and the Ray skipped (the bright lines stay).

Late classic fight, same machine, one after the other: tier 0 4.22 ms → tier 1 3.87 → tier 2 3.47 (view 2.27 → 2.00 → 1.68, −26%). Tier 2 screenshot checked: evolved bolts are shorter comets. (A first try that spread fewer discs over the same length read as beads, so it was dropped.) The perf readout (Show FPS) ends with `Q<tier>`.

**What's left:** the sim's share (kills, damage, gems) is gameplay and stays. If his phone still drops at tier 2, next levers would be a cap on evolved bolts on screen (a gameplay change: sim it) or a cheaper evolved-bolt look for everyone (one stretched sprite instead of a disc chain).

**His check:** play a late run with several evolutions with Show FPS on (Settings) and watch the `Q` number and the fps; or run Shift+F9 / LATE-GAME TEST and send the two lines.

## W2 done (2026-12-01): desktop menu hub + Mode Select
Landscape + overhaul only (`Main._build_hub`); the phone menu is unchanged.
- **Hub:** the title and tagline top-left, then a column of big buttons: **PLAY** (yellow, showing the current mode and Virulence), ARSENAL (BUY badge), UPGRADES, LAB, STYLE, PROFILE, SETTINGS. Locked ones are dim with a lock and say why on press. Hover slides the row's content right with a soft tick. Top bar: DAILY, Genes, gold. Right: the hero cell, bigger, with **one orbiting disc per equipped weapon in its colour** (`MenuBackground.deck_colors`).
- **Mode Select** (`ModeSelect`, `_show_mode_select`): every mode as a big card side by side (icon, name, line, best record or what unlocks it, NEW chip), Patient Zero last; clicking a card picks it (saved), clicking it again starts. Under it, once Virulence is unlocked: the **10 levels as buttons** (locked ones dim with a lock) and what the chosen level adds. BACK / START.
- Checked: `ui_shots` (new `mode_select` shot) and `key_walk` (menu 8 buttons, ring starts on PLAY; mode_select 17, ring on START), all screens ok. The HANDBOOK row arrives in W5.

## W3 done (2026-12-01): desktop screens use the width
Checked first: Style and Profile already used the width; Arsenal gets its own redesign in W4. So W3 did:
- ~~**Lab** (`LabScreen._setup_wide`)~~ (first version, replaced): the **whole tree on one screen** (rows ×0.72, icons ×0.7, no scrolling) on the left, and a **detail panel on the right in place of the popup** (what the node does now/next, EVOLVE, RESPEC / ABILITIES / BACK). Clicking a node shows it in the panel and rings it in the tree. It starts on the first node you can afford. The keyboard ring starts on that node.
- **Lab, revised after his test (2026-12-01, "weird and bad to use on laptop, keep the popup as it was"):** the side panel is gone and **tapping a node opens the old popup again**. The whole tree still fits on screen without scrolling. The real cause of the "weird" look: the W2 hub set the shared menu column's width and never reset it, so screens opened from the hub came out stretched (the Lab tree stuck to the left). The hub now sizes only its own box.
- ~~Lab detail panel~~ (removed, see above).
- **Upgrades:** 7 columns with slightly shorter tiles, so all 21 upgrades fit without scrolling (the hint line is dropped on desktop).
- **Settings:** two columns on desktop (sound and feel left; frame rate, graphics, auto quality, FPS and the developer tools right) instead of a too-tall column scaled to 83%. **Phone too:** two-choice rows (Vibration, Graphics, Auto quality, Show FPS) put the label and buttons on one line, so BACK is back on a 16:9 screen (it was already pushed off by Privacy policy + Developer, and W1's Auto quality row made it worse).
- Every landscape screen fits (`ui_shots`: tallest 953 of 960); `key_walk` passes. The shared list + detail widget is deferred to W4 (Arsenal), where it gets its first real second user.

## W4 done (2026-12-01): Arsenal loadout
`ArsenalScreen` rewritten (desktop and phone; it is overhaul-only anyway):
- **Top: the deck as 4 big slots**, slot 1 marked START (no separate SET START any more). A small x on a slot takes that weapon out (one always stays).
- **Below: all 8 weapons as tiles** (EQUIPPED / OWNED / BUY price / LOCKED n/goal).
- **Click (or tap) an owned weapon:** it goes into the first free slot. With a full deck it is *held* (every slot lights up, "Click a slot to swap in X") and the next slot you click swaps it in: no more "unequip one first".
- **Drag** a tile onto a slot, or a slot onto another slot; whatever lands on slot 1 becomes the START weapon.
- **Detail panel** (beside the grid on desktop, below it on phones): big icon, name, what it does, the **evolution path as icons** (weapon at MAX → evolved weapon, with the partner if a build needs one), the actions (MAKE START, REMOVE, EQUIP, SWAP IN, BUY with "need N more gold", or the challenge), and the deck tip ("3 weapons in your deck: you evolve sooner").
- Rules: new `Arsenal.place(id, slot)` (move/swap within the deck, replace a slot, or take a free one), with a test; no save change.
- Checked: screenshots at 1280x720 and 720x1280 (both fit), a scripted run of equip / hold-and-swap / drop / slot-to-slot drag, `key_walk`, 398 tests.

**W4 revised after his notes (2026-12-01):** "not clear what's happening" when a weapon is held, dragging not smooth, SWAP IN useless → hold banner with CANCEL (+ right-click/Esc/Backspace), lifted IN HAND tile, pulsing slot bands (START/REPLACE/SWAP/EQUIP), a swap preview on the slot under the mouse, a tilted drag card centred on the pointer, drag a slot onto the grid to remove it, spring + flash + "X in, Y out" after each change, fixed page height; SWAP IN removed. Show FPS moved under the top panel in two lines (it was cut off at the phone's bottom edge). Screenshot tool: `tools/ui/arsenal_shots.gd`.

## W5 done (2026-12-01): the Handbook
- `data/guide.json` (8 categories: Basics, Weapons, Arsenal (overhaul only), Dash & Skill, Germs, Modes, Virulence, Gold & Genes) + `Handbook` (pure: categories, unlocks, NEW, tokens) + `HandbookScreen`.
- Hand-written tips (incl. "Evolve faster: 2-3 weapons in the deck") plus pages **built from the game data**: every weapon with its evolution path and how to get it, every germ (unlocks when you've killed one; shows the count), every elite affix (after your first elite), every mode (locked ones say how to unlock), every Virulence level (up to the next one you can play). Wording follows the build (Immune Surge on the overhaul), and "click"/"tap", keys/buttons follow the device.
- Locked entries show ??? with how to unlock them. The first open counts everything so far as read; after that newly unlocked entries get NEW, categories a count, the HANDBOOK button a count (NEW before the first open).
- Ways in: a HANDBOOK row on the desktop hub (rows 72 → 64 px so it fits), a book button beside the gear on the phone menu (overhaul builds, after Patient Zero).
- Desktop: categories | list | page side by side; phone: category chips, the list, the page under it. `ui_shots` (`handbook`) and `key_walk` cover it; `GameData._validate_guide`; `tests/test_handbook.gd` (7 tests).
- Not done (W7 #11): a results-screen tip that links into the Handbook.

## W6 done (2026-12-02): Virulence curveballs
- **His call:** "your picks"; asked whether they should stack, or stack with less germ damage on the higher levels. **Claude's call: they stack** (each level is a real step, V10 = everything at once) **and** the damage ramp is eased: `curveball_dmg_mult` per level in `difficulty.json` (V7 ×0.95, V8-V10 ×0.92 each: V10 germ damage ×2.47 instead of ×3.34, about −26%, which cancels V9's +25%). Every other number and modifier is unchanged.
- **Ladder:** V4 Fragments, V5 Shielded, V6 Twin affixes, V7 Regrowth, V8 Commander, V9 Resistance, V10 Daughter Cell (`difficulty.json` `curveball` per level, numbers in `curveballs`). Overhaul builds only: `GameData.apply_overhaul` sets `difficulty.curveballs_on`; `apply_virulence` writes `balance.curveballs = {id: config}` (`GameData.curveballs_at`, optional per-curveball `modes`). V1-V3 and non-overhaul builds are byte-identical (every rng call is behind a curveball).
- **World** ("Curveballs" section; `e_cb` flags, `e_affix2`/`e_atimer2`, `e_hit_t`): Fragments = small germs (radius ≤ 17, not splitters/elites/boss) burst into 2 faster swarm germs at 60% HP, no XP, never again (chance 0.6, cap max_alive + 20). Shielded = 22% of normal germs spawn with a bubble that eats the first hit (instant kills go through). Twin = elites get a second affix, never two windup affixes (the windup one stays in slot 0, where the view and bot look; the second runs on its own timer). Regrowth = germs not hit for 3 s heal 8% max HP/s (not the boss). Commander = elites give germs within 230 px ×1.2 speed and −30% damage taken. Resistance = every 4 s the weapon that did the most damage since the last check gains 5% resistance (max 25%), the others lose 5%. Daughter Cell = at 50% HP the Mother Cell splits off an elite brute (40% of the mother's max HP, ×1.25 size, Spiker volley; twin rules apply).
- **Seen:** blue bubbles (one extra ring batch), orange Commander aura rings + tinted germs inside, green pulse on regrowing germs, slot-2 Magnet ring; toasts for "ELITE RAMMER MAGNET!", "THE MOTHER CELL SPLITS!", "GERMS ADAPT: <weapon> -n%"; first meeting = a hint ("New rule: ..."); Mode Select and the phone menu line say the level's new rule and what stays on; the pause screen lists the run's rules in a card; the Handbook's Virulence pages name each level's rule.
- **Sim** (maxed account `--overhaul --meta --lab all`, 8 runs, seed 100; before = `--no-curveballs`): Classic V4-V9 100% → 100%, V10 88% → 88%; Infection 100% everywhere (p50 win time 180-208 s → 165-200 s); Swarm 100% everywhere; **Nucleus** V4 75→100%, V5 38→63%, V6 63→25%, V7 13→63%, V8 13→38%, V9 13→0%, V10 0→0% (p50 216 s → 112 s, 8 → 4 waves). Mostly noise at 8 runs, but **Nucleus V9-V10 got clearly harder**: a lost nucleus is what ends it, and nucleus damage never used the Virulence damage ramp, so the damage offset can't help there (the curveballs make germs leak through). Left as is ("harder is the point"); a Nucleus-only trim is a one-line data change (`modes` on a curveball) if his playtest says so. A no-upgrades bot dies in seconds at V4+ either way (not meaningful).
- Tests: `tests/test_curveballs.gd` (13). Validation: unknown curveball/enemy/affix ids. Tools: `balance_sim --no-curveballs`, `ui_shots --virulence N`.
- **Half / low accounts (2026-12-02, `--meta-frac 0.5 / 0.2`, no Lab, 8 runs):** the curveballs barely move Classic/Infection/Swarm (half: V4 25/13/50% → 25/88/75%; everyone 0% from V6 either way: the HP ramp is the wall); Nucleus ends about twice as fast from V4 at every account level. **His call: balancing and a full human playtest evaluation go on the pre-launch list** (`docs/LAUNCH_READINESS.md` "Deferred balance items"), nothing changed now.
- Not done: a permanent HUD chip for Resistance (it's a toast + the pause card); the bot has no special play for any curveball (none needs one).

## W7 done (2026-12-02): polish (his picks: all of §5 except #8)
All overhaul-only (`UiKit.motion` = `Main.overhaul`; desktop-only parts also need `UiKit.wide`), presentation only (no sim change).
1. **Screen transitions:** `UiKit.screen_in(c, key)` = the pop-in plus a short slide from the right when the menu screen changes (rebuilding the same screen only pops); overlays (`reveal`) rise 26 px. The slide moves the overlay's CenterContainer by an offset only (its rest position isn't 0: a column taller than the screen grows it both ways, see `_fit_overlays`).
2. **Hover:** a quiet tick (`Sfx` "tick" = the click at −20 dB, pitched up) on every hovered control; desktop tooltips (`UiKit.tip`, theme `TooltipPanel`) on shop tiles, Lab nodes (incl. why a node is locked) and Arsenal tiles.
3. **Count-ups:** `UiKit.roll_to(label, to)` rolls numbers both ways with ticks: the menu gold pill counts from what it last showed (purchases anywhere; the results screen already counts run gold), Lab Genes, Style purchases.
4. **Says why:** the Lab with 0 Genes says exactly where Genes come from (next first clear and its payout, repeat wins, losses from V3); on desktop it sits beside the title.
5. **Type:** item names (shop, Arsenal, Lab) in Lilita (`UiKit.item_name`).
6. **Loading screen** (CrazyGames preset `html/head_include`): the app icon, PETRI PANIC, a gold progress bar and a random tip on a dark-violet field, replacing Godot's splash (checked in Chromium with a throttled wasm).
7. **Desktop level-up:** three tall cards side by side (`_tall_cards`), each with its evolution path as icons (weapon + partner → evolution, owned parts lit; `_evo_path`).
9. **The Mother Cell:** timed modes warn 5 s before ("The dish trembles..."); on arrival the camera glances toward her (`WorldView.glance`), a shake and a THE MOTHER CELL name card with what she does (`boss_spawn` now carries `pos`).
10. **Desktop pause:** two panes: YOUR BUILD (time, level, kills, every weapon/passive with its level, evolved ones glowing) + the Virulence rules | the buttons.
11. **Results story:** a card with a timeline strip (`RunTimeline`: evolutions, elites, Outbreaks, the Mother Cell, the end; desktop only), the best moment (biggest MEGA KILL, else best streak, else biggest hit) and a Handbook tip picked for the run (`Handbook.run_tip`: early death without dashing → Dash, no evolution with a full deck → Evolve faster, ... ; tested).
12. **Personal bests:** a green NEW PERSONAL BEST ribbon stamps in under the banner with a fanfare (best score, longest run, best streak; not on a mode's first run).
- Checked: `ui_shots` at 1280x720 and 720x1280 (CrazyGames, V6), `key_walk`, a scripted 2-minute run's results. Not done: mission payouts have no extra count-up (they show as chips on the results screen, which already counts the run's gold).

## W8 (2026-12-02, in progress): performance for real phones
His report: late game with only 1-2 evolutions drops to ~30 fps (or lower) on his low-end phone, **in the browser** (petri-cg; the overhaul is only in the CrazyGames build). He wants a smooth 60, ideally the phone's 90/120.

**How it's measured now (new):** the web build in Chromium with the CPU throttled 4x via the DevTools protocol (about a cheap phone), launched straight into the late fight with the new `--bench` / `--bench=late` launch flag (the export's `args`); the log gets every Prof section (`PROFALL`). Harness: a Playwright script (scratchpad; recipe in SESSION_HANDOFF). Swiftshader (software GPU) sets the fps there, so read **our code's ms**, not the fps; rate-limited work (sounds, rebakes) is inflated at its ~11 fps.

**Found (4x throttled browser, late classic fight, per frame):** our code ~26 ms (sim 12.4 incl. events, view 9.7, HUD 4.4), and the engine's own drawing work about as much again. Biggest items: **sound starts** (`sfx.play` 4.2 ms: each `AudioStreamPlayer.play()` crosses into JavaScript, ~0.5-0.8 ms each, ~60 a second late game; natively it's free), evolved Pulse Bolt drawing (2.5 ms: ~12 sprites per bolt), the HUD panel rebake (1.8 ms: kills/gold change every frame), then ~30 sections of 0.3-1.5 ms.

**Done (part 1, commits 64159aa, a6c4435; no gameplay change):**
- Web sound budget (`balance.web.sfx`, `Sfx.configure`): hit/pickup/shoot/storm/wall/crit share one 55 ms gap, other per-sound gaps x1.5; boss/level-up/hurt etc. untouched. ~60 -> ~35 starts a second. Native builds unchanged (test).
- HUD panel: kills/gold/XP/time rebake at most every 0.15 s; HP, level, boss, Outbreak and nucleus within 0.05 s.
- Bolt tails: one streak quad (`SpriteBatch.add_streak`, own `_streaks` batch so it doesn't break batching) instead of ~9 discs; own bolts' glow + head + core baked into one sprite per run (`_bake_bolt_core`). Screenshots compared: same look, smoother tail.
- Immune Wall orb halos use the orbs' texture (batch together).
- Late classic fight: canvas items 1248 -> 962, draw calls 115 -> 98, batched sprites now 535 (stains 150, particles 107, bolts 128, shots 67, gems 57). Throttled browser: our code 26.5 -> 23.6 ms per frame (at an inflated 11-12 fps).
- Engine: our slim web engine is compiled for size (`optimize` in `custom.py` is ignored by scons, like `target`; the web default is `size`). **A speed build (`optimize=speed` on the command line) was measured and rejected:** wasm 25.4 -> 36.2 MB (+1.8 MB gzipped download) for only ~3% less time in our code (4 alternating runs, within noise). The GDScript VM, not compiler flags, is the cost; the gains have to come from doing less work.

**His phone (2026-12-02, web build a6c4435, benchmark on the device):** standard fight 49.2 fps (avg 20.3 ms, p95 27.8, slow 8.9%; our code sim 3.27 + view 4.24 + HUD 1.21 = 8.7 ms, dc 62); **late fight 38.2 fps** (avg 26.2 ms, p95 34.5, slow 52.6%; our code sim 4.70 + view 5.58 + HUD 1.42 = 11.7 ms, dc 90). So about half of his frame is our GDScript and half the engine/browser drawing. A browser shows frames on vsync, so a frame that needs 17-20 ms is shown at 33 ms: the average overstates the real work, and every ms we cut under ~16.6 ms turns 30 fps frames into 60 fps ones. His top sections late: sim.bullets 1.23, main.events 1.22 (of which sfx.play 0.70), view.fx_draw 1.09, view.bullets_dots 0.85, view.batches 0.70, view.top_loop 0.69, sim.enemies 0.66, view.player_threats 0.58.

**Done (part 2, no gameplay or look change):** plain particles (`"dot"` effects, ~100 of the ~125 effects alive in the late fight) moved from per-particle dictionaries in `WorldView.fx` into packed arrays (`_pd_*`, `_update_dots`, `fx_count()`); the effects loops (`fx_update`, `fx_draw`, the damage-number pass) now walk ~20 dictionaries instead of ~125. Desktop late fight: view 1.50 -> 1.25 ms (fx_update 0.19 -> 0.06, fx_draw 0.29 -> 0.17); throttled browser: view 10.05 -> 8.59 ms (of ~28 ms of our code at its ~10 fps). Estimate on his phone: ~0.5-0.6 ms a frame. Shots compared by eye (the particles use unseeded randomness, so two runs of the same build never match pixel for pixel). `bench_cost` prints `FX per frame` by kind.
**Tried and dropped:** reusing an idle sound player that already holds the sound (skips the stream swap): sfx.play 3.78 -> 3.68 ms throttled, noise. The cost is inside the engine's web sample start, so the only lever left for sound is fewer starts (a tighter `balance.web.sfx`), a trade against how full the fight sounds: his call.

**His phone on part 2 (4d1262b):** standard 49.2 -> **54.2 fps** (slow frames 8.9% -> 2.2%); late 38.2 -> **41.9 fps** (avg 26.2 -> 23.9 ms, slow 52.6% -> 31.7%; view 5.58 -> 4.66 ms, fx_draw 1.09 -> 0.67). Top late sections now: sim.bullets 1.35, main.events 1.10 (sfx.play 0.61), view.batches 0.72, bullets_dots 0.69, fx_draw 0.67, sim.enemies 0.64, top_loop 0.63, player_threats 0.62.

**Done (part 3, results byte-identical):** the grid lookups inline `World._key()` (a GDScript call per grid cell: ~12 cells per bullet, ~1000 calls a frame late game) in `_bullet_hits`, `query()` and enemy separation. Probing showed `_damage` itself is tiny inside sim.bullets; the cell scan was the cost. Desktop late fight: sim.bullets 0.32 -> 0.22 ms, sim 1.10 -> ~1.0 ms; the 4-run balance sim gives identical output and runs ~20% faster. Also probed the top layer: enemy loop (elite rings, spitter/lancer telegraphs) ~0.16 ms desktop, the cell ~0.09, threats ~0.06, orbit ~0.04: many small immediate draws, no single big item; cutting them would change the look.
**His phone on part 3 (cb3e871):** late 40.6 fps (avg 24.6 ms, slow 34.3%; within his phone's run-to-run noise of ~±1.5 fps vs 41.9): **sim.bullets 1.35 -> 0.89 ms** (the cut is real), sim 4.62 -> 4.37, but view 4.66 -> 4.97 and sfx.play 0.61 -> 0.72 went up by noise. Standard fight 52.1 fps, but with 113 germs vs 81 last time (the standard fight isn't fixed on the device), so not comparable. Our code is now ~10.8 ms of a ~24.6 ms frame; the rest is the engine and browser drawing.
**Possible next (not done):** a tighter bullet search radius (most germs are <= 30 px but every bullet searches for a 72 px one; big ones would get their own short list). ~40% fewer cells, but hit order can change, so runs are no longer identical to before (needs a sim check).

**Paused (2026-12-03, his call):** no more cuts that touch quality (he declined fewer web sounds and the tighter bullet radius: "they'll affect the core quality"). CrazyGames' audience is mostly computers (no official split; CEO once said ~1/5 mobile; Semrush Oct 2026: ~16% mobile from the US/UK, 27% India, 33% Brazil; many players are reportedly on school laptops/Chromebooks), so the real target is a weak laptop/Chromebook, not his phone. **He will run the late-game benchmark (Shift+F9 on the menu, CrazyGames build) on a Chromebook; performance work reopens with those numbers.** Then also check that auto quality steps down there.

**Old note:** his phone's numbers on this build (tap the build label 5x on the menu → benchmark → LATE-GAME TEST → COPY), then the next cuts by what his phone shows (HUD text/buttons, effect particles, the top layer's immediate draws, stains on the web).

## W9 (2026-12-03): the Lab rework (overhaul only)
**His decisions (2026-12-03), after Claude's proposal:** Mutation every 3rd level-up, and on that level-up **every** card gives 2 levels (his twist); Toxin and Membrane get bigger numbers plus new passives that feel good; Mother Cell kills give Genes. His edits to the proposal: keep Overkill as it is; Arsenal stays, only 2% -> 4%; Overclock +20% speed but Precision stays 25%; Lysis 10%; Adrenaline +40/50/60% damage for 3/4/5 s; Clotting 20%; 1 Gene per Mother Cell kill.

**Built** (all in `balance.overhaul.lab`, merged into the Lab by `GameData._overhaul_lab`; builds without the overhaul keep the old Lab):
- **Toxin:** Toxic Burst 5% -> **10%**/level; Streak Venom 1.5% -> **3%**/tier; Overkill unchanged; Arsenal 2% -> **4%**/weapon; Overclock **+20%** weapon speed (-10% max HP); Precision 25% (unchanged); Lysis 8% -> **10%**, described as chains (germs killed by a burst already burst too: their kills go through `_process_dead` again next step).
- **Membrane:** Last Stand 13% -> **20%**; Recoil now also **hurts** (`lab.tuning.recoil_damage` 18 + 10/level, dash scaling); **Inflammation** replaces Feed (Feed refunded on load via `lab.retired`): after a hit, +40/50/60% damage for 3/4/5 s (`World.inflame_t/inflame_mult`, applied in `skill_damage_mult()`, so not allies/towers; event `inflamed` → "INFLAMED!" toast). **Named Inflammation, not Adrenaline: a level-up card called Adrenaline (dash passive) already exists.** Clotting 15% -> **20%**; Biofilm every **15 s** and **its break fires a shockwave** (`shield_nova`); Thick Skin **rams**: while invulnerable, germs you touch take damage every 0.15 s (`ram`); Second Wind revives at **40%** and gives **5 s of Inflammation at +60%**.
- **Genome:** Mutation Lab: every 3rd level-up is a **MUTATION** (`lab.tuning.mutation_every` 3; `World.mutation_all`, `is_mutated(id)`): every card on it gives 2 levels; the level-up screen says MUTATION! / "Every card gives 2 levels" (sound + buzz); rerolls and LATER keep it (a LATER'd level-up that is re-rolled still counts once). Without the overhaul: the old single mutated card on every level-up.
- **Genes:** the Mother Cell's death pays **+1 Gene at any Virulence** (`lab.genes.boss_kill`, `Profile.record_run`), so the Lab opens before the first win; the Lab's Genes line, the menu tile and the Handbook say so (overhaul text).
- **Sim (Classic, overhaul, Virulence 5, half the shop, 24 runs, seed 700; one branch maxed at a time, `all` = first fork side, `alt` = second; p10/p50/p90 survival s, win, level p50):**

| Branch | Before | After |
|---|---|---|
| no Lab | 86/170/244, 4%, lv 14 | same (byte-identical) |
| Toxin (Overclock) | 120/300/300, 67%, lv 41 | 300/300/300, **92%**, lv 41 |
| Toxin (Precision) | 121/300/300, 58%, lv 40 | 300/300/300, **100%**, lv 41 |
| Membrane (Biofilm) | 300/300/300, 92%, lv 37 | 300/300/300, 96%, lv 34 |
| Membrane (Thick Skin) | 236/300/300, 79%, lv 27 | 300/300/300, **96%**, lv 36 |
| Genome (Head Start) | 125/300/300, 71%, lv 40 | 158/300/300, **54%**, lv 41 |
| Genome (Lucky Strain) | 131/300/300, 63%, lv 40 | 115/234/300, **46%**, lv 28 |

  Toxin and Membrane are now the strong branches and Genome the weakest (the reverse of before, which is what he asked for), but Toxin jumped the most. Dropping one Toxin change at a time (Overclock side): without the crit change 79%, without Streak Venom 79%, without Arsenal 75%: the three share the jump. The bot is a sanity alarm, not the target: **his playtest decides** whether Toxin needs trimming (e.g. Toxic Burst 8%/level).
- Node popups can have per-level text (`level_text`, `Lab.effect_text`).
- Tests: `tests/test_lab_overhaul.gd` (12). `ui_shots` gained `lab_node` (a node popup) and `mutation` (a MUTATION level-up).

## Deck bonus + Classic gold (2026-12-04, his request)
- **Classic gold ×1.85 → ×1.5** (`modes.json`; Nucleus stays ×1.8, Infection/Swarm ×1.0). All builds.
- **Deck bonus** (overhaul builds, where the deck exists): `balance.deck_bonus.tiers`, one per number of equipped weapons, each a set of run stats added like the shop bonus (Main: `Arsenal.add_bonus` on the run's bonus). Today: 1 weapon **+60% gold**, 2 **+40%**, 3 **+20%**, 4 none (`gold_gain`, so it stacks with the shop's gold). **Built to grow:** a later small-deck buff is one more key in a tier's `stats` (any run stat: `might`, `xp_gain`, ...) plus a word in `deck_bonus.labels`; validated (`GameData._validate_deck_bonus`).
- **ARSENAL** shows it live: "DECK BONUS +40% gold · fewer weapons, bigger bonus", a chip per tier (1-4 weapons, what each gives) with the current one lit gold, a pop when equipping/unequipping moves you to another tier, and the count line "2/4 equipped · +40% gold". Handbook "Your deck" mentions it.
- Sims not run (his preference; gold only, no survival change). Tests `test_arsenal.gd` (3 new).
- **Hidden weapon odds for small decks** (his note: with 1 weapon the passives crowded it out for many level-ups): tier `weapon_offers` (not shown in ARSENAL) multiplies the deck weapons' offer weight in `World.offer_bias`. First ×3 / ×2 (1 weapon 42% → 76%, 2 weapons 57% → 78% of level-ups offering a deck weapon); **his targets (2026-12-04): 65% and 70% → ×2.15 / ×1.55** (measured at a run's start, 4 seeds × 4,000 rolls: 1 weapon 65.0%, 2 weapons 70.0%, 3 weapons 65.6%, 4 weapons 72.3%; the 4-weapon deck reads higher than 3 because more weapons can hit). Test `test_small_deck_offers_its_weapons_more`.

- **Small-deck rerolls** (his pick #1, 2026-12-04): 1 weapon **+2 free rerolls** per run, 2 weapons **+1** (`free_rerolls` in the tier's stats, the Lab's existing stat; ARSENAL chips list each bonus on its own line, flat stats in `deck_bonus.flat` read "+2 rerolls"). (Odds at ×3 / ×2, before his retune: 1 weapon 75%, 2 weapons 77%, 3 weapons 65%, 4 weapons 73% of level-ups offering a deck weapon; per weapon 0.75 / 0.49 / 0.27 / 0.24 cards per level-up.)

## WD (planned 2026-12-04, his call): dailies overhaul + per-weapon cosmetics + small-deck goals
**Why:** his pick #6 (goals for small decks: a solo-win achievement, daily missions, a cosmetic) grows into two things he wanted anyway: a **complete overhaul of the dailies**, and **weapon cosmetics per weapon** (a sub-category for every weapon in Style → Weapons). One step per "next"; his answers to the questions below come first.

**Today:** dailies = 3 a day (one per tier 1/2/3 from a pool of 17 generic goals: kills, runs, dashes, chests, survive, elites, level, evolve, streak, Surge, win, boss, Perfect Dodges, infect %, conversions), gold only (60/100/160 + 100 for all three), `settings.missions`. Weapon styles = 10 **global** sets (Standard + Frost, Inferno, Candy, Toxic, Void, Starlight, Abyss, Neon, Royal) that recolour/reshape only the 4 original weapons; the 4 new weapons (Lash, Mines, T-Cells, Ray) have no styles at all. The run already tracks damage per weapon (`World.damage_by`), not saved per weapon.

**Steps (proposal):**
| Step | What |
|---|---|
| D1 | **Record what a run was built with:** deck size and each weapon's damage/kills in the run summary; saved per-weapon totals (kills, evolutions, wins, solo wins) and small-deck records (wins with 1 / 2 weapons, best Virulence with 1). Profile v10, old saves start at 0. The base for every goal below. |
| D2 | **Dailies overhaul** (shape to agree): e.g. 3 dailies (easy/medium/hard) + 1 **daily challenge** with a rule (e.g. "Win Classic with a 1-weapon deck", "Infection with only Phago Lash"), **weekly** goals (bigger, ~5 a week), a **login streak** bonus, one free daily reroll; new goal types: per weapon, per deck size, per mode, per Virulence; rewards beyond gold (cosmetics, Genes); a redesigned page + "mission done" toast in the run. |
| D3 | **Per-weapon cosmetics:** Style → Weapons gets a tab per weapon (8), each with its own styles (Standard + several looks: colours, shot shape, evolved look, maybe kill effect), a live preview of that weapon firing. The old global sets are migrated (whatever you own stays owned: each old set becomes that look on the 4 original weapons, or stays a "set" that applies to all). |
| D4 | **Small-deck goals:** achievements (e.g. Purist: win with 1 weapon; Duet: win with 2; a solo win with each weapon), a **mastery style per weapon** unlocked by solo play with it, daily/weekly goals that ask for small decks. |
| D5 | Check (layout, saves from v9, tests), playtest build. |

**Questions for him (before D2/D3):**
1. Dailies: what bugs you about them now, and what should they feel like? Keep 3 a day? Add weekly goals, a daily challenge with a rule, a login streak?
2. Daily rewards: gold only, or also cosmetics / Genes / a new currency for the cosmetics?
3. Weapon cosmetics: how many styles per weapon (4-6?), and should a style also change the evolved weapon and the kill effect, or only colour + shape?
4. Old global sets: split into per-weapon pieces, or kept as "sets" next to the per-weapon tabs?
5. How styles unlock: gold, challenges (per weapon), dailies/weeklies, later paid (Play Billing)? What mix?

**His answers (2026-12-04):**
1. Dailies: **more of them, ~10 a day, of different types, grouped by type** (e.g. General, Weapons, Deck, Modes/Virulence, Skill). No weekly/challenge/login streak asked for (not built unless he asks).
2. Rewards: **gold (as now) + Genes + cosmetics**.
3. A weapon style changes **colour + shot shape + the evolved form's look** (kill effects stay with Pop styles).
4. Old global sets: **split into per-weapon pieces** (owned stays owned; the 4 new weapons get their own new styles).
5. Weapon styles unlock by **gold + weapon challenges** (mastery per weapon). So the dailies' cosmetic rewards will be non-weapon cosmetics (skins/pops/trails) or a daily-only item; confirm with him in D2.

**His clarification (2026-12-04, with "next"):** weapon styles unlock **only by gold and specific challenges**: 8 custom styles, one per weapon, each unlocked by **winning a run with a solo deck of that weapon** (D3/D4). **Dailies can unlock any random gold-priced cosmetic**; the roll happens in advance and the player sees which cosmetic a daily will unlock; plus the other daily rewards (gold, Genes).

**D1 built (2026-12-04):** `World.kills_by` (killing blows per damage source, counted in `_damage`; hostiles only); `Progression.run_summary` adds `deck`, `deck_size` (0 = no deck) and `weapons` {id: damage, kills, evolved} for every weapon the run had; **Profile v10**: `stats.weapon_stats` {id: `Profile.WEAPON_FIELDS` kills/damage/runs/evolutions/wins/solo_wins/best_solo_virulence} (`Profile.weapon_stat(id)`), `stats.deck_wins` {"<size>": wins}; `flat()` exposes `w_<field>_<weapon>`, `deck_wins_<n>`, `solo_best_virulence` for achievements/missions/challenges; merge keeps the larger values; v9 saves load with everything at 0. Gameplay untouched (sim byte-identical). Tests: `tests/test_weapon_stats.gd`.

**D2 built (2026-12-04):** `missions.daily` (overhaul builds; Main `_missions_cfg()`, the old 3-a-day stays for other builds): **10 a day in 5 groups** (General 3, Weapons 2, Small deck 2, Modes 2, Skill 1), seeded by the date, no template twice, at most one hard (tier 3) per group; templates can name `"weapon": "*"` (one of your owned weapons, spread out: id `w_win:lash`) or `"mode": "*"` (an open mode, not `not_modes`), and conditions `deck_max` (deck of 1..n weapons), `virulence_min` (offered once that level is unlocked anywhere), `requires`; new stats `weapon_kills` / `weapon_evolved` / `weapon_won` (from D1's run summary). Rewards: gold (`reward`), Genes (`genes`), and `cosmetic_per_day` (1) **random gold-priced cosmetic you don't own, rolled at the start of the day onto the hardest daily and shown on its card** (`STYLE: name (category)`); if you buy it meanwhile, that daily pays its gold price instead. All 10 done: +200 gold +2 Genes. State `settings.missions` v2 (`labels`, `cosmetics`; a v1 state is replaced on the next open; no save bump). New page `Main._show_dailies` (group headers in their colours, compact cards with reward chips + progress, two columns on desktop, scrolls); results chips show Genes/style; a daily's style also shows as NEW STYLE. Validated (`GameData._validate_daily`). Tests in `tests/test_missions.gd`. Economy: ~600-700 gold/day if all done (was 420) + up to ~6 Genes + 1 style; no sim (dailies don't touch runs).

**D3 built (2026-12-04):** weapon styles are **per weapon** (`data/cosmetics.json`: items with `"weapon": id`, look `color` / `evo` (the evolved look) / `shape`). Style → WEAPONS has a row of 8 weapon icon tabs (`StyleScreen.weapons`: all 8 in the overhaul, the original 4 otherwise); each tab = Standard + that weapon's styles; the preview focuses the open weapon (the 4 newer weapons get their own little effect: lash swipe, mines, T-cells, ray beam) and alternates **NORMAL / EVOLVED** every 5 s (`CosmeticPreview.focus`). **The 9 old global sets are split** into 36 pieces (`<set>_<weapon>`, `"set"`: old id; gold pieces cost the set's price / 4): **an old set you own owns its pieces** (`Cosmetics.earned`), and **an old equipped set still dresses each original weapon** until you pick per weapon (`Cosmetics.equipped_weapon`; `settings.cosmetics["weapon_<id>"]`; no save bump, nothing migrated, so a downgrade still works); challenge sets keep their challenge per piece. **New:** 4 gold styles for each newer weapon (Ember 600, Glacier 600, Venom 900, Gilded 1,500) and **8 mastery styles** (`<weapon>_mastery`, `"mastery": true`: Pulse Prime, Halo Guard, Solar Flare, Storm Core, Maw Master, Minefield Ace, Squad Leader, Zenith Beam), each unlocked by **winning a run with only that weapon in your deck** (`w_solo_wins_<id>` from D1). Shapes are per weapon (`CosmeticArt.weapon_shape(style, weapon)`): bolt heads, Antibodies orbs, and now the T-Cells and Mines cores (`WorldView._shape_dot`). `Cosmetics.look()` merges every weapon's style into the dict the view reads, so World/sims never see it. The dailies' cosmetic roll skips pieces owned through a set. Tests in `tests/test_cosmetics.gd` (474 total).

**D4 built + his notes on D2 (2026-12-04):** (1) **Small-deck achievements** (`data/online.json`): Purist (win with a 1-weapon deck), Duet (2-weapon deck), Minimalist (10 one-weapon wins), Lone Survivor (a one-weapon win on Virulence 5), One-Cell Army (a one-weapon win with each of the 8 weapons; new `flat()` stat `solo_weapons`). With the mastery styles (D3) and the Small-deck dailies (D2) that covers his pick #6. (2) **Harder dailies** (his note: "I read all 10, planned one run and knocked out 8"): 'sum' goals now take ~2-3 runs (kills 3,000 / 6,000, chests 8, runs 4, dashes 150, Outbreak 8, weapon kills 1,200 / 3,000, evolve in 2 runs), 'best' goals ask for a long run (survive 4:00-4:30, level 28, streaks x300 / x600), rewards up a little (60 / 90-100 / 120-160). `tests/test_missions.gd` checks that a strong winning run (2,000 kills, level 30, boss, a one-weapon deck) finishes **3-6** of 10 over 20 seeded days (was 8). A day saved with retired ids is rolled again. (3) **Claim by hand** (`missions.daily.claim_by_hand`): finishing a daily no longer pays; the Dailies page shows **CLAIM** on each finished card, **CLAIM ALL (n)**, and **CLAIM BONUS** once all 10 are done (`Missions.claim / claim_all / claim_bonus / unclaimed`); the menu DAILY pill carries an "n TO CLAIM" badge; results chips say "DAILY DONE: ... (claim it in Dailies)". The rolled style is granted on claim (its gold price if you own it by then). States saved before this count their finished dailies as claimed (they were paid). Tests 474 → 478.

**Decision record:** D-052 (`docs/DECISIONS.md`). **Handbook:** overhaul entries `dailies` + `weapon_styles` (the plain build keeps `missions`).

**D5 checked (2026-12-04):** tests 478/478; layout checker at all 18 sizes in both builds, now also on the weapon tab (`style_lash`) and a Dailies page with CLAIM buttons (`missions_claim`): 0 problems; key walk 0 failures; edge states (both builds) ok; soak matrix 66 runs ok (reward checks count only claimed daily rewards); CI tests + perf guard green on every WD push. The monkey found two older crashes, both fixed (`docs/BUGS.md` B-012: a stale level-up card click; B-013: the COLLECT coin flight writing to a rebuilt results label); seeds 7/11/12/13 pass after the fixes.

## WF (planned 2026-12-04): a simple first ten minutes (overhaul only)
**Why:** CrazyGames scores Basic Launch on conversion, average playtime and Day-1 retention, and its QA reviewers judge the first few minutes. A new player should only have to decide one thing at a time: play, buy an upgrade, play again. Depth should arrive over the first session and the next day, not all at once.

### What a new player sees today (overhaul builds, read from the code)
- **Hot start** (~75-90 s, `overhaul.hot_start`), then results → straight into run 1 (Infection, `overhaul.default_mode`). This part is good.
- **The hub after the hot start** (`Main._build_hub`; the phone menu `_gated_tile` is the same): the DAILY pill (10 dailies in 5 groups), gold, PLAY, **ARSENAL (locked)**, UPGRADES, **LAB (locked)**, **STYLE (locked)**, HANDBOOK, PROFILE, SETTINGS. That's 8 rows and a pill. 3 of the rows are locked padlocks.
- **PLAY** always opens Mode Select, where every mode card shows, most of them locked. This is an extra step while only Infection is open.
- **Results** have everything from run 1 on: banner, stat tiles, rewards, RunTimeline, the PB ribbon, mission chips and the NEXT card.
- **Unlocks** (`onboarding.json` + `overhaul.unlocks`/`unlock_patch`): Infection 0 runs, Upgrades 0, Arsenal 1, Style 2, Classic 3 or a win, Swarm 5, Nucleus 7, Virulence on the first win, Lab on the first Gene. Handbook, Profile and Dailies are open as soon as the hot start ends.
- **Side Effects** (trade-off cards) can appear from level 6 in any run from run 1 on.

### Session 1 timeline we're designing for
Hot start (1.5 min) + three runs (a new player dies at about 1.5-3 min in Infection; bot p10-p50 was ~55-160 s) + menus ≈ **10 minutes**. So "first ten minutes" ≈ "before run 3 ends", and the schedule below keys off real runs (`stats.runs`, which the hot start doesn't count).

### Principles
1. **Hide, don't padlock, in session 1.** A locked tile is clutter and a "no". Features appear when they open, with the existing NEW banner and badge (D-040, no popups).
2. **One visible "next" at a time.** A single teaser line on the hub ("NEXT: Arsenal in 2 runs") shows there is more to come. This matters because a reviewer who sees only PLAY could think the game is thin.
3. **The loop first:** play → gold → one upgrade → play again, in as few clicks as possible.
4. **No balance change.** Run rules stay the same. Sims (which have no profile) must give byte-identical output.
5. **Existing players lose nothing.** Unlocks still come from lifetime stats, so anyone past run 3 (and `onboarding.all` saves) sees everything as before.

### The new reveal schedule (data, overhaul only)
| Real runs finished | Appears | Change from today |
|---|---|---|
| 0 (after hot start) | PLAY, UPGRADES, SETTINGS, gold pill, one NEXT teaser | Handbook, Profile, Dailies, locked tiles hidden |
| 1 | PROFILE; UPGRADES shows a BUY badge if something is affordable | Arsenal moves 1 → 3 |
| 2 | STYLE (free pick, as today); DAILY pill with **only the General group on day one** + a "more dailies tomorrow" line | Dailies were run 0 and all 10 |
| 3 | ARSENAL, HANDBOOK, Classic (as today), Mode Select | Arsenal 1 → 3, Handbook 0 → 3 |
| 4+ | Side Effects can be offered | were possible from run 1 |
| 5 / 7 / first win / first Gene | Swarm / Nucleus / Virulence / Lab (unchanged) | none |

### Steps (one per "next")
| Step | What | Where |
|---|---|---|
| F1 | **Hidden locks.** An unlock entry may carry `"hide_runs": N`. While it's locked and `stats.runs < N`, it is left out of the hub, the phone menu and Mode Select instead of showing a padlock (`Onboarding.hidden()`; `_hub_gated`/`_gated_tile` skip it). Mode Select shows open modes plus only the next locked one. New unlock ids `handbook`, `profile`, `dailies` so those use the same rules. | `onboarding.gd`, `main.gd`, `mode_select.gd`, `overhaul.unlocks` |
| F2 | **Schedule** from the table above, as data in `overhaul.unlocks`/`unlock_patch`. Plus a **NEXT teaser** row under PLAY: the nearest unlock and "in N runs" (reuse `Onboarding.unlock_text(..., short)`), hidden once everything up to run 7 is open. | data + `_build_hub` / phone menu |
| F3 | **One-click replay.** PLAY skips Mode Select while only one mode is open. Results before run 3 are compact: no RunTimeline or mission chips, the NEXT card shows the next unlock, PLAY AGAIN has focus (Space/Enter) and starts the run directly. | `main.gd` (`_show_results`, hub PLAY) |
| F4 | **Dailies day one.** `missions.daily.first_day_groups: ["general"]`: on the date of the first real run only that group is rolled (3 missions), with a "10 new dailies tomorrow" line. This gives a reason to come back for Day-1 retention. From the next day, the normal 10. Deterministic from the date, as now. | `missions.json`, `Missions.today`, dailies page |
| F5 | **Side Effects from run 4** (`side_effects.from_runs`, 0 = today). It's read from the profile by Main and passed into World options, so World and sims stay profile-free and byte-identical. | `balance.overhaul`, Main → World opts |
| F6 | **Check** (exit criteria below), then fold into the Q7 manual pass. | tests, tools |

### Checks and exit criteria
- **Tests:** extend `tests/test_onboarding.gd` for the schedule (runs 0-7), hidden vs. locked, `onboarding.all` and an old save at 20 runs (everything visible), dailies first-day group and next-day full roll, and Side Effects off before run 4 on/off parity.
- **Sims:** `balance_sim --overhaul` for Classic and Infection, same seeds before/after: identical JSON (no balance change).
- **Screens:** `tools/ui/ui_shots.gd` with a fresh profile stepped to 0/1/2/3/4 runs, at 1280x720 `--crazygames` and 720x1280: hub, Mode Select, results. `tools/ui/key_walk.gd`: 0 failures (hidden rows must not leave focus holes).
- **Exit:** after the hot start, the hub has **at most 4 rows** (PLAY, NEXT teaser, UPGRADES, SETTINGS) and **no padlocks**; run 2 starts **within 1 click/key** of run 1's results; everything is unchanged for a 20-run save.
- **People (Q7):** 3-5 outside players, a fresh browser profile, a stopwatch. Note: time to run 1, did they buy an upgrade before run 2, how many runs before they stopped, and anything they said "what's this?" about.

### Risks
- **Looking thin to a reviewer.** The NEXT teaser, the trailer and the description carry the depth. If testers still read it as small, show Style from run 1 instead of 2.
- **Players who want everything now.** Settings → Developer "Replay new-player start" stays the dev path. Players reach the full menu after run 3 (about 10 minutes).
- **Day-one dailies too easy or too hard.** Check the General group's targets fit 2 short runs. Tune in data only.

### Decisions (Yousuf, 2026-12-04: "Go" = the recommendations)
1. The schedule as in the table. 2. Hide locked features in the first session. 3. Side Effects from run 4.

### WF done (2026-12-04)
- **Data:** `balance.overhaul.unlocks` (Arsenal 1 → 3; new `profile` 1, `dailies` 2, `handbook` 3, each with `quiet_from_runs` so players already past them get no banner; Profile has `"teaser": false`), `balance.overhaul.first_session` (`hide_locked`, `runs` 3, `side_effects_from_runs` 4), `missions.daily.first_day_groups` ["general"] + `first_day_max_tier` 1.
- **Logic:** `GameData.apply_overhaul` copies `first_session` into `onboarding.hide_locked/first_session_runs`; `Onboarding.visible` (locked tiles hidden, only the next locked mode shows), `next_unlock` (soonest run-based unlock), `first_session(d, p, slack)`; `pending_announcements` honours `quiet_from_runs`; `Missions.first_day` + the short first roll (the day is fixed at the first roll in `settings.missions_first`, "" for anyone not new then; no save bump).
- **Main:** hub + phone menu skip hidden tiles and gate Profile/Handbook/Dailies on their unlocks; a **NEXT teaser** under PLAY (hub) / under the tiles (phone); the hub's PLAY starts the run directly while only one mode is open in the first session (`_hub_play`); the Patient Zero replay card appears after the first session; UPGRADES shows **BUY** when the cheapest upgrade is affordable (first 6 runs, `_shop_nudge`); results of the first runs drop the timeline strip, say "TIP" until the Handbook opens, and hide daily chips until Dailies open; NEXT goals name the soonest unlock; Side Effects are switched off in the run's own balance before run 4 (World and the sims untouched); the Dailies page shows "10 new dailies tomorrow" on a short first day.
- **Checks:** `tests/test_first_session.gd` (7 tests: schedule, hidden vs. locked, other builds unchanged, next unlock, first-session window, veterans + quiet banners, first-day dailies) → 487 tests pass. `balance_sim --overhaul --runs 12 --seed 100`, Classic and Infection: output identical to `crazygamesv3` (only `sim_ms_per_run` differs). `tools/ui/key_walk.gd` 0 failures. New `tools/ui/first_session_shots.gd` screenshots the menu after 0-4 runs, Mode Select and Dailies (desktop + phone): after the hot start the hub is PLAY, NEXT, UPGRADES, SETTINGS with no padlocks.
- **Revised 2026-12-09 (his playtest: "it took too long to get things revealed"):** reveals were timed by runs and a run is 2-5 min, so run 3 could be 15+ min. Now almost everything opens **after the first real run** (Classic, Style, Arsenal, Profile, Dailies, Handbook), Swarm after 2, Nucleus after 3 (were 5/7), Side Effects from run 2; `first_session.runs` 1. Kept: no padlocks, one-click PLAY, the short first day of dailies. The teaser lists the whole batch ("AFTER THIS RUN: Classic, Style + 3 more", `Onboarding.next_batch`).
- **Virulence 1 for fresh / lightly upgraded accounts (checked 2026-12-09, nothing changed yet):** bot, overhaul, V1, 48 runs, seed 500. Fresh account: Classic win 6%, time p10/p50/p90 135/215/262 s, level_p50 11, 20 s per level, 0.35 evolutions; Infection win 21%, 125/222/247 s, level_p50 23, 9.6 s per level, 1.1 evolutions. Shop at 15% of every upgrade: Classic 42% (level 27, 1.9 evolutions), Infection 38%. The Mother Cell is the top killer in every case. Candidates (fresh account): Classic `xp.gain_mult` 0.9 → 15% / level 17; Classic damage taken ×0.7 → 17% / level 14; both (XP 0.9 + damage ×0.8) → 29% / level 20 / 1.1 evolutions; Infection damage taken 2.0 → 1.4 → 33%; Infection XP 0.85 → 33%. See the chat recommendation (a new-player assist that fades with shop spend, V1 only) before building.
- **Faster Classic levels + a V1 safety net (2026-12-09, his call; overhaul only):** Classic XP curve 5/3/0.1 → 3/1.5/0.17 (`overhaul.mode_overrides.classic.xp`: level 10 ~33% cheaper, level 35+ the same). `balance.safety_net` (`World._hurt`, off in other builds, `overhaul.safety_net` turns it on at V1): a hit taken at ≥40% HP never leaves you below 10% (1 s grace, gold ring + sound, event `safety_net`); at ≤25% HP hits are ×0.75. Tests `tests/test_safety_net.gd`. Sim (bot, V1, 48 runs, seed 500), before → after: **Classic fresh** win 6% → 29%, time p10/p50/p90 135/215/262 → 176/244/300 s, level_p50 11 → 22, evolutions 0.35 → 0.96 (the XP curve does nearly all of it: XP alone 29%, net alone 6%); **Infection fresh** 21% → 29%, 125/222/247 → 126/238/250, level 23 → 25; **15% shop** Classic 42% → 48%, Infection 38% → 44%.
- **Should the net cover every Virulence level? Evaluated 2026-12-09: not as it is.** New sim stats: `mean_big_hits` (a hit from a healthy bar that would leave < 10%), `max_hit_frac_p50/p90` (biggest single hit / max HP), `burst_death_rate` (dead within 1.5 s of a hit taken at ≥ 60%). Single-hit one-shots are rare everywhere (≤ 0.2 per run; the biggest hit is usually 30-70% of max HP, p90 up to ~1.0 only in Infection); what kills "from full" is **bursts**: 25-35% of deaths at V1, 25% in Classic V8 (maxed), 60-70% in Infection V8-V10. The net (one hit from a healthy bar) barely touches those: with it on at every level, win rates at V3/V5/V8/V10 (half and full shop) were identical except Classic V5 half-shop 29% → 38%. So extending it would be a hidden buff that changes little where the complaint is. If high-Virulence bursts are a problem in his play, the standard fixes are (a) longer i-frames after a big hit (scaled by damage; today 0.5 s flat), (b) a cap on HP lost per second, (c) clearer telegraphs; each needs a V5-V10 re-tune. Also found: **Infection V8-V10 is a wall for the bot without the Lab** (maxed shop: dies at 15-30 s, V5 100% → V8 4%); check whether people hit it too.
- **For his playtest:** are day-one dailies reachable (tier 1 General: 3000 kills / 4 runs / 8 chests / survive 4:00; tune in `missions.json`)? Does the menu feel thin to a first-time player (fallback: Style from run 1)?

## Order (updated 2026-12-01 after his answers; one step per "next")
| Step | What | Why here |
|---|---|---|
| W1 ✅ | **Performance: late-game benchmark (P-0) + fixes (P-1) + heat cap (P-2)** (+ auto quality pulled forward from W8) | he feels it now; the new screens and curveballs are then built on the cheaper paths and measured against the same fight |
| W2 ✅ | Desktop menu hub + Mode Select | the frame everything else plugs into |
| W3 ✅ | Two-pane desktop screens + Settings in two columns (Lab, Upgrades, Settings) | Arsenal, Handbook and Lab reuse it |
| W4 ✅ | Arsenal loadout | his sharpest complaint |
| W5 ✅ | Handbook | small, plugs into the hub |
| W6 ✅ | Virulence curveballs V4-V10 (Claude's picks, stacking + damage offset) | sim heavy |
| W7 ✅ | Polish (his 11 picks) | |
| W8 ⏸ | Re-measure everything → phone performance pass (parts 1-3 done; paused for his Chromebook numbers, see W8) | his phone drops to ~30 fps late game |
| W9 ✅ | The Lab rework (his decisions 2026-12-03; see W9) | |
| WQ | **Bug sweep: `docs/QA_PLAN.md` Q1-Q8** (layout checker, monkey, soak, saves/edges, input, perf guard, his manual pass, fix rounds) | his call 2026-12-03: every step before W10; its exit criteria gate the resubmission |
| WD | **Dailies overhaul + per-weapon cosmetics + small-deck goals** (planned 2026-12-04; see "WD") | his pick #6 for small decks, plus two overhauls he wanted |
| WF ✅ | **A simple first ten minutes** (2026-12-04; see "WF"): hidden locks, a reveal schedule, one-click replay, dailies day one, Side Effects from run 4 | conversion, playtime and D1 retention decide Full Launch |
| W10 | Check, cheats off, zip, resubmit (after WQ's exit criteria) | |

## Still open for Yousuf
1. ~~Virulence picks~~ (done: "your picks", W6). His playtest: are V8-V10 fair with all rules stacked; is Nucleus V9-V10 too hard?
2. ~~Lab details~~ (done: W9). His playtest: does Inflammation feel good, is the MUTATION rhythm fun, are Toxin/Membrane now worth it?
3. **His playtest of W1-W4** (`light213/petri-cg`): auto quality's `Q` number and fps late in a run (Show FPS on), Shift+F9 / LATE-GAME TEST lines, the hub, Mode Select, the Arsenal with a real mouse and on a phone.
