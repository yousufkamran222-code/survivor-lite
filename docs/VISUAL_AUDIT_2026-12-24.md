# Visual and GUI audit, 2026-12-24 (build 43b7d21)

Analysis and plan only. No game code changed.

**How it was checked:** screenshots of every menu page and popup at 720x1280 (new, mid and maxed saves) and 1600x900 (mid and maxed), and frame captures of runs (stages, bosses, level-up, chest, evolution, boss kill, death, results, side modes, first launch). Animation was judged from frame sequences and the drawing code, not watched live. Not covered: a real phone, sound, cover art and trailers.

**Priority:** 1 = a new player or reviewer notices it, or it undercuts a whole system. 2 = clearly looks unfinished. 3 = polish.
**Size:** S = small and contained, M = a screen or system, L = several screens or a new art set.

## The short version

1. **Rewards don't feel like rewards.** Achievements, unlocks and boss kills mostly arrive as text in a purple box.
2. **Icons are the weakest art in the game.** Thin one-colour glyphs stand for weapons, upgrades, Lab nodes and achievements, next to much better painted bosses, chest and hero.
3. **Effects look like drawing guides.** Thin circles and flat discs for pulses, hazards, pads and land.
4. **Menus are one box, repeated.** Same dark purple panel and purple button everywhere, so nothing stands out.

## What already looks good (keep, and use as the bar)
- **The chest opening.** The best moment in the game: drop, burst, rays, cards flying out.
- Boss faces, the hero and its shapes, the logo.
- The Wound's gash, and a distinct colour per organ.
- Daily missions (redone last round).
- Glossy buttons, and action from the first second of a first launch.

## 1. Achievements and Records

| # | Problem | P |
|---|---|---|
| A1 | **On a phone you can't see them.** 12 stat tiles and the best runs fill the page; only the "0 / 19" heading and an empty bar show. Nothing says to scroll. | 1 |
| A2 | No door. They live under a small unlabelled trophy icon (labelled RECORDS on desktop). Nothing on screen says "achievements". | 1 |
| A3 | **No visible reward.** 9 of the 19 goals already unlock a cosmetic at the exact same number (100/250/500 streak, 10 wins, 5,000 kills, 1,000 dashes, 4 evolutions, Stage 5, Stage 10), and the page never says so. The other 10 give nothing. | 1 |
| A4 | All 19 use the same trophy icon. No tiers, no medals, no sense that one is rarer than another. | 1 |
| A5 | No moment. Nothing happens in the run; the results show one grey line, "Also unlocked: 3 achievements", without names. | 1 |
| A6 | Nothing tells you one is close ("40 kills to Exterminator"). | 2 |
| A7 | The Records stat grid reads like a spreadsheet. | 3 |

## 2. Main menu

| # | Problem | P |
|---|---|---|
| M1 | The stage map is five circles on a straight line. It reads as a progress bar, not a journey through a body. | 2 |
| M2 | The stage card is a wall of text: name, blurb, rule, up to four chips in four colours, a weapon row, three star goals. | 2 |
| M3 | With all 10 stages the phone menu is packed and the hero is gone; on desktop 1600x900 it is scaled down to 81-84% to fit. | 2 |
| M4 | The five bottom tiles are identical purple with tiny one-colour icons. | 2 |
| M5 | It is the darkest, flattest screen in the game, while the runs have rich floors. The hero floats, unconnected to the map. | 2 |
| M6 | Phone header icons (settings, handbook, records) are small and unlabelled. | 3 |

## 3. Icons (affects about ten screens)

| # | Problem | P |
|---|---|---|
| I1 | The 8 weapons are white or pastel line glyphs. Pulse Bolt is a line with a dot. They appear on the HUD, level-up cards, start picker, results, handbook, style tabs, and **the evolution reveal shows the same glyph scaled up**. | 1 |
| I2 | Shop upgrades: the same gold glyph-in-a-circle 15+ times. | 2 |
| I3 | Lab nodes: tiny generic glyphs; most nodes can only be told apart by reading. | 2 |

## 4. In a run

| # | Problem | P |
|---|---|---|
| G1 | **A boss just vanishes.** The sprite is gone on the last hit, replaced by thin rings and "STAGE CLEARED!". Every stage's climax lasts no longer than a normal pop. | 1 |
| G2 | **Effects look like guides:** thin white, gold and purple circles (pulse, surge, boss rings, auras), flat discs with dashed edges for acid, mucus and clots. Several stack on top of each other. | 1 |
| G3 | **Germs don't move on their own.** No wobble, breathing or blink; they slide rigidly and only squash when hit. The hero breathes, they don't. | 2 |
| G4 | Damage numbers pile into blocks (63, 63, 252, 315 on top of each other). Every hit keeps its number (your rule); the fix is spacing and size. | 2 |
| G5 | Death is small: a puff of dots, and **the antibodies keep orbiting the empty spot** (a bug). Weapon rings stay too. | 1 |
| G6 | HUD weapon strip: tiny icons with five tiny level dots, hard to read on a phone. | 2 |
| G7 | Pickups (magnet, bomb, heal) are flat and small next to the chest. | 3 |
| G8 | Lungs and Gut floors are the same wavy pattern re-tinted; only the Wound has a landmark. | 3 |
| G9 | PLAY cuts straight into the stage with only the title fading in. | 3 |

## 5. Run overlays

| # | Problem | P |
|---|---|---|
| O1 | Results are a long stack of same-looking boxes. On a phone **win**, Today's Missions sits above Rewards, pushing gold and unlocks down. | 1 |
| O2 | Phone level-up cards look alike and weapon cards don't show what they evolve into (desktop cards do). | 2 |
| O3 | Chest reward cards are plain compared with the opening before them. | 3 |
| O4 | Pause and Build are clean but plain. Fine for now. | 3 |

## 6. Other pages

| # | Page | Problem | P |
|---|---|---|---|
| P1 | Upgrades | Every card identical; every affordable one has the same green edge, so it stops meaning anything; tiny level pips. | 2 |
| P2 | Style | The preview shows your cell about a tenth of the box wide: you shop for a look you can barely see. Weapon, pop and trail thumbnails are tiny dots that look alike. | 2 |
| P3 | Lab (phone) | A branch is a list of dim rows with small text. It reads like a settings page, not a research tree. | 2 |
| P4 | Handbook | A text wiki. Germ pages could be a bestiary with big portraits and silhouettes for unmet ones. | 3 |
| P5 | Abilities | Text blocks with no picture of what the ability does. | 3 |
| P6 | Start weapon (phone) | A narrow column of buttons with half the width empty. | 3 |
| P7 | Side modes | The banner art is a flat strip with a few tiny germs. | 3 |
| P8 | Desktop pages | BACK and the title sit in a different place from page to page. | 3 |

## 7. Side modes in play

| # | Problem | P |
|---|---|---|
| S1 | **Nucleus is the least finished screen:** pads are outline circles with "25" in them, the nucleus a flat orange blob. | 2 |
| S2 | Disinfection's claimed land is a flat grey polygon. | 2 |

## Plan

**One limit first:** the CrazyGames zip is 19.92 MB against a 20 MB mobile-homepage limit. About 80 KB is spare, so new art should be **drawn in code and baked at startup** (as current icons are), not added as image files. New effects and germ motion must also pass the performance guard.

### Step 1: Achievements become a Trophy Room (L) — A1-A6
- Its own labelled button on the menu. Records keeps the stats.
- A wall of medals, not a list. Group related goals into bronze/silver/gold chains (kills, streak, wins, stages), so about 10 medals replace 19 rows. Each has its own emblem. Locked ones are dark silhouettes with a progress ring.
- **Each medal shows its prize**: the cosmetic it unlocks, drawn on the card.
- Tap a finished medal to claim it: flip, burst, prize flies to the wallet (reuse the daily-chest effects). Already-earned ones are claimable once.
- A banner in the run the moment one unlocks, a medal card on the results, and "closest trophy" on the NEXT card.
- Claimed state needs saving (a settings entry, as dailies do, so no save-version change).
- Check: tests for tiers and claiming; screenshots on phone and desktop with a new and a maxed save.

### Step 2: Make the climaxes land (M) — G1, G5, O1
- Boss: flashes, swells and shakes through the existing 1.6 s delay, bursts into chunks with a coin and gem shower, then the CURED stamp.
- Death: clear weapons and auras, slow the moment, drain colour, bigger burst.
- Results: rewards first on phone; unlocks as picture cards, one at a time.

### Step 3: One new icon set (L) — I1-I3, G6, O2
- Chunky two-tone icons with outline and shading, matching the chest: weapons and evolutions first, then passives and shop, then Lab.
- Bigger HUD weapon strip; evolution path on phone level-up cards.

### Step 4: Effects and life (M) — G2, G3, G4
- Replace thin circles with soft filled shockwaves; give acid, mucus and clots textured blob shapes.
- A light idle wobble on germs; spread damage numbers out.

### Step 5: Menu (M-L) — M1-M5
- Stage select as a map of a body with a landmark per organ and the hero standing on the current one.
- Cut the stage card to name, boss, one rule and stars; the rest behind a tap.
- A colour and picture per bottom tile.

### Later — P1-P8, S1, S2, G7-G9
Shop colour by category and a purchase pop, a big Style preview, a Lab tree on phone, the bestiary, Nucleus and Disinfection art.

**Quick fixes that can ride along with Step 1:** scroll or tab so achievements show on phone; name the unlocked achievements on results; the antibodies-after-death bug; rewards above missions; a cosmetic unlock still says "all four weapons" though there are eight.

## Status (2026-12-24)
**Steps 1 to 5 are built** (see below) with the quick fixes. "Later" is not started, except P6 (the phone start-weapon picker is two across now).

Step 5 (menu): the stage map is a body (`BodyMap`, drawn in code) with an organ landmark per stage, a route between them and your cell standing on the chosen one; the Relapse is the same body, feverish, behind a tab in each top corner. The stage card is name, boss, rule, stars and DETAILS (the rest is a popup); the start weapon is a square beside PLAY. Feature tiles each have a colour, the phone's corner buttons are labelled, and the backdrop is the chosen organ's floor.

**Replaced the same day:** he found the body map weird. The menu is now the boss and your cell, five level tiles with stars, PLAY and round buttons (`StageArt`); see CLAUDE.md "Menu, intros, loading screen".

Step 4 (effects and life): rings are soft shockwaves (`Shockwave`: one unit mesh per band width, one draw call, only the band filled) for pulses, surges, boss and elite auras and telegraphs; acid, mucus and clots are goo blobs (`ShapeTextures.goo`, built while loading); germs breathe (`juice.germ_wobble`, overhaul only, off in Stasis and while stunned); damage numbers step up out of each other's way (`WorldView._space_numbers`; none are hidden).

Step 3 (icons): `IconArt` redraws every key (ink outline, shading, shine) through `IconMesh`, which builds one triangle list per icon (one draw call, cached; no image files). The 8 evolutions have their own drawings; shop upgrades and Lab nodes each have a different glyph (`data/lab.json` node `icon`). HUD weapon strip: 56 px icons with a level badge. Phone level-up cards name the evolution. `tests/test_icons.gd` fails if the data names an icon with no drawing.

### Climaxes (Step 2, overhaul builds)
- **Boss death** (`WorldView.boss_die`, `boss_broke`): her body stays 1.1 s flashing, swelling and shaking, then breaks into chunks with coins and gems; "STAGE CLEARED!" lands on the break. `stages.json`: `boss_kill_delay_s` 2.2 (was 1.6), `victory_purge.delay_s` 0.55 so the cure wave starts as she breaks. **Nothing can hurt you once the boss is dead** (World `_hurt`).
- **Your death** (`WorldView.player_burst`): the dish drains grey, the camera pushes in, the cell breaks into pieces with its eyes and bandana, "POPPED!", the HUD hides. `death_beat_s` 1.8 (was 1.1).
- **Results**: on a phone the rewards sit above the stats (win) and highlights (loss). Unlocks (weapon, cell, styles, trophies) are picture cards popping in one at a time (`Main._unlock_items/_unlock_cards`). With cards on a phone, highlights and missions shorten so the page fits 720x1280 without shrinking.

### Trophy Room (overhaul builds)
- Data: `data/online.json` `trophies`: 17 medals (12 show in the campaign, 19 tiers) grouping all 28 achievements; `gold` per tier metal (150 / 300 / 500). A tier's cosmetic prize is read from `data/cosmetics.json` (same stat and goal), so it is never listed twice.
- Logic: `scripts/core/trophies.gd` (claim once, `settings.trophies`, merged with older saves; no save-version bump). Tests: `tests/test_trophies.gd`. A new achievement must be put in a medal (`GameData._validate_trophies` fails otherwise).
- Screens: `TrophyScreen` (wall, medal popup, CLAIM / CLAIM ALL; STATS opens Records, which has no achievement list in these builds), `MedalArt` (medals drawn in code around the shipped germ, boss, chest and pickup art: no new image files).
- In a run: a "TROPHY UNLOCKED" banner as a tier is reached (`Main._watch_trophies`, `HudOverlay.trophy_toast`); results show the new medals, or the nearest one.
- Quick fixes: antibodies no longer circle a burst cell; phone win results put Rewards above Today's Missions; the "all four weapons" text.
- The phone win page that shrank to about 73% is fixed by Step 2.

## Decision (answered: yes)
Should medals also pay gold or Genes? Recommendation: the cosmetic where one exists, plus a small gold amount on claim (and on the 10 without a cosmetic). Keep it small: stage gold was only just cut.
