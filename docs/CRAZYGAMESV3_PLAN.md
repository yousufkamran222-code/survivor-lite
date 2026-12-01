# The crazygamesv3 overhaul (plan for discussion, 2026-12-01)

Branch **`crazygamesv3`** (from `crazygamesv2` at `b311021`, so it has all of V0-V9, the balance pass and the CrazyGames SDK). The Play launch still waits for CrazyGames approval. `docs/CRAZYGAMESV2_PLAN.md` is history for this branch.

**Rules:** the same as v2 unless Yousuf changes them. Gameplay and look changes are gated on `Main.overhaul`, with their numbers in `data/`. Desktop-only layout goes on `landscape`, never on `crazygames`. Balance changes need the sim before and after (CLAUDE.md rule 2). Nothing may cost measurable frame time compared with the S8 numbers (`tools/sim/bench_cost.gd`). Steps are built one at a time, when he says "next".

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
- **P-a: his numbers first.** Run the CrazyGames build locally, press F9 on the menu and send the BENCH + PROF lines from his PC and from the weakest laptop he can borrow. Also tell me *when* it stutters (menu? first seconds? late game? Outbreak? evolution?). Without this I'd be guessing.
- **P-b: automatic quality (my main proposal).** We can't test every laptop, so let the game adapt. If the frame time stays over budget for about 3 s in a run, step down one tier: fewer particles/sparks → web caps (`balance.web`) → render scale (Fast). Step back up when there's headroom. Tiers live in data, the change is never visible as a pop, and it shows in Settings as "Auto". This is what keeps a weak laptop at 60 fps.
- **P-c: load time and first frame.** Measure the download (`.pck` + `.wasm`) and time to the menu, then compress audio (music as lower-bitrate OGG) and lazy-load the music that isn't needed at start. CrazyGames weighs load time heavily.
- **P-d: fix what P-a shows** (sounds on the web, effects at Outbreak or evolutions, the menu background's idle cost).

### 2 + 4. Main menu and UI/UX: a real desktop menu
**Recommendation: (A) a "game hub" layout, desktop only (portrait/phone keeps today's menu).**
- **Left:** a vertical list of big display-font buttons: **PLAY**, ARSENAL, UPGRADES, LAB, STYLE, FIELD GUIDE (tips), PROFILE, SETTINGS. It takes more buttons without clutter (that's why most PC games use it). Hover slides the button right and plays a tick. Badges (NEW, BUY, 3 Genes ready) sit on the right edge.
- **Right/centre:** a big hero showcase: the title, the cell in its equipped skin **with your equipped weapons orbiting it** (so the Arsenal shows on the menu), and the germs drifting behind.
- **Top bar:** gold, Genes, DAILY n/3, a small settings gear.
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

### 5. Polish
A sweep, driven by a checklist instead of guessing:
- The same transition on every screen (slide + fade), hover states and sounds on every desktop control, count-up numbers wherever currency changes, and consistent fonts (titles in Lilita, item names in Lilita too, not the body font).
- Empty and locked states always say **why** and **how** ("Win Virulence 1 to earn your first Genes").
- Results: a "Tip" line from the Field Guide that fits what happened (died early with 4 weapons → the deck tip).
- Pause menu and level-up layout on desktop (use the width like the other screens).
- **I'd like his own list:** the 5-10 things that look or feel cheap to him. They matter more than mine.

### 6. Virulence: new rules, not just numbers
Each level adds **one rule that changes how you play**, stacking like today. The compounding HP/damage ramp gets **flatter** so the rules carry the difficulty. Every rule uses existing germs, affixes and draw paths (within the 8-enemy cap). Candidates (he picks about 9; the order is a proposal):

| V | Rule | What changes in play |
|---|---|---|
| 2 | **Quick germs** (keep) | an easy step in |
| 3 | **Fragments**: small germs split into 2 tiny ones on death | crowds stay dense, AoE matters |
| 4 | **Spitters** (keep) | ranged pressure |
| 5 | **Symptoms** begin (exists) | dish events |
| 6 | **Twin affixes**: elites get 2 affixes | elites become real fights |
| 7 | **Regrowth**: germs not hit for 3 s heal | you can't ignore stragglers |
| 8 | **Toxic pools**: elites leave a short-lived hazard on death | where you kill matters |
| 9 | **Resistance**: germs slowly adapt to your most-used weapon (up to −25% from it, shown on the HUD) | pushes a varied deck, ties into the Arsenal |
| 10 | **Pandemic**: the Mother Cell gets a 4th phase and the final minute starts at 3:30 | a final exam |

- Each level's rules appear as icon chips on Mode Select and in the run's pause screen.
- The bot must handle each rule. Sim every mode before and after, and target today's "full account clears V3-4, barely V5".
- Nucleus keeps its own ramp; some rules may not apply there (data says which modes).

### 7. A better Lab
I need to know what "better" means to him: **the look, the content, or how slowly it opens?** My proposal covers all three, in this order:
- **Look:** a proper tree with lit connecting lines, branch colour panels, the full 7 tiers on screen (desktop width), a detail panel on hover (what it does at each level, why it's locked, its cost), and a glow on the nodes you can afford now.
- **Opening:** new players see 0 Genes and a wall of locks. Give a small Gene trickle from **Mother Cell kills** (any Virulence) so the Lab opens in the first few hours, not after the first win. An economy change, so I'd sim it.
- **Content:** swap the weakest small-stat nodes for rule-changers. For example, Toxin: "Evolved weapons fire a mini-nova every 5 s"; Membrane: "Glass Cell: −40% max HP, +40% damage" (a keystone); Flagella: "Dash through a germ to mark it: marked germs take +50%"; Genome: "Your START weapon begins at Lv 3". Plus the long-planned per-mode **Specialisations** row (fixes Nucleus V10 at 0%). Retired nodes are refunded on load (`Profile.migrate_lab`, already built).

### 8. Field Guide (the hints/tips wiki)
- A new **FIELD GUIDE** screen (name open: Field Guide / Handbook / Lab Notes), driven by `data/guide.json`: categories (Basics, Weapons & Evolutions, The Arsenal, Dash & Skill Moves, Modes, Virulence, The Lab, Gold & Genes), each entry a title, a few lines and an icon.
- **Pages built from game data automatically:** every weapon with its evolution path, every germ type and elite affix (a small bestiary, revealed once seen), and every Virulence rule. These stay correct when numbers change.
- Entries unlock as they become relevant (locked ones show "???", a tease). NEW badges, linked from the results "Tip" line and from the menu.
- Example entry: *"Fast evolutions: equip only 2-3 weapons in the Arsenal. Fewer weapons in the pool means each level-up is more likely to offer the one you're maxing."*
- Pure data plus one screen, with tests (every entry valid, every weapon page has an evolution).

## Proposed order (one step per "next")
| Step | What | Why here |
|---|---|---|
| W0 | His perf numbers + his polish list + answers below | everything after depends on them |
| W1 | Desktop menu hub + Mode Select | the frame everything else plugs into |
| W2 | Two-pane desktop screens (shared widget) + Settings tabs | Arsenal/Lab/Guide reuse it |
| W3 | Arsenal loadout | his sharpest complaint |
| W4 | Field Guide | small, plugs into the hub |
| W5 | Lab look (+ the Gene trickle if he agrees) | |
| W6 | Lab content (new nodes, Specialisations) | sim |
| W7 | Virulence rules | biggest gameplay change, sim heavy |
| W8 | Performance: auto quality + load time + P-a fixes | after the new screens and rules, so they're measured too |
| W9 | Polish sweep (his list + mine) | |
| W10 | Check, cheats off, zip, resubmit | |

About 10-14 cloud sessions. W8 can move first if his numbers show something bad.

## Questions for Yousuf
1. **Menu:** (A) game hub with a left button list + Mode Select after PLAY (recommended), (B) today's menu with one more tile, or (C) a bottom tab bar?
2. **Arsenal:** slot 1 = start weapon, click-to-swap + drag. OK?
3. **Virulence:** are the new rules in the table OK (which ones do you like or hate)? Should the HP/damage ramp get flatter to make room?
4. **Lab:** what bothers you most: the look, the content or how late it opens? OK to give Genes for Mother Cell kills?
5. **Performance:** where and on what machine did you see it? Please send the F9 BENCH line.
6. **Polish:** your list of things that feel cheap.
7. **Tips menu name:** Field Guide, Handbook, Lab Notes, or your own?
