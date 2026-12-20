# Experimental overhaul (branch `experimental-overhaul`, from 2026-12-20)

> **Resume here.** Branch `experimental-overhaul`, made from `ccr-07a4afab-eu5y9r` (the newest line: `crazygamesv3` + WF + the V1 safety net) at `eac9268`. Yousuf's brief (2026-12-20, before going to sleep): "full freedom to do whatever you want with the game ... make it a lot better in all aspects (performance, gameplay, balancing, combat, visuals) ... the primary goal is getting the game on CrazyGames; Google Play later ... I can revert to the previous branch if I think the game is ruined." Work and push only on `experimental-overhaul`. Every change stays behind the existing overhaul toggle (`Main.overhaul` / `balance.overhaul`), so the old look and rules are one flag away, and his previous branches are untouched.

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
| 9 | Perf baseline accepted for the new art (see below); DigitAtlas loads its font by path (via UiKit it pulled the `Sfx` autoload into tool scripts and `bench_cost` failed to compile). | `tools/qa/perf/` | no |

### Sim for #8 (bot, overhaul, V1, fresh account, seeds 600+700 x 16 = 32 runs)
| | before | after |
|---|---|---|
| win rate | 44% | 53% |
| time p10/p50/p90 | 121 / 244 / 256 s | 140 / 224 / 251 s |
| level p50 (per seed) | 25 / 25 | 24 / 33 |
| kills | ~1,900 | ~2,870 |
| hostiles within 650 of the cell (`near_mean`, new sim stat) | 27.7 | 35.2 |
Classic is untouched (`near_mean` 87, win 38% at 16 runs, seed 500). 16-run variants tried first (seed 500): budget 1.6 / damage 1.6 → 44%, 1.6 / 2.0 → 50%, 1.8 / 1.6 → 50% (base 25%); 1.5 with the mode's damage unchanged was the gentlest.

### Performance (perf_guard vs `eac9268`, 2 rounds, late-game fight 1280x720)
ms total 3.26 → 3.18, draw calls 126.6 → 123.8, sprites +5%, **fill +14%** (1.9x → 2.2x the screen: bigger opaque germs). CPU cost is flat; fill this low is cheap for any GPU, so the new baseline was accepted (`--accept`, `29f33af`). The web build passes `tools/qa/web_check.js` (load, audio unlock, focus pause, resize, memory).

## Builds
- Playtest build on his private page **light213/petri-cg** (pushed with `tools/cg_push.sh`; the menu shows the SHA). The previous playtest build there was `eac9268` (his `ccr-07a4afab-eu5y9r` line): re-push from that branch to get it back.
- `build/crazygames.zip` is rebuilt in the container only (gitignored): `tools/crazygames_build.sh`.

## How to revert
- Everything: check out his previous branch (`ccr-07a4afab-eu5y9r`, or `crazygamesv3`).
- Only the art: `git checkout eac9268 -- assets/processed/overhaul tools/build_assets.py` and set `overhaul.germ_draw_scale` / `player_draw_scale` to 1.0, `player_eyes` false (the view also reads the atlas height, so the old 512-tall atlas needs the old `WorldView` lines back: revert commit `d797ecc`).
- Only the Disinfection crowd: remove `"budget_base": 1.5` from `overhaul.mode_overrides.infection.territory`.

## Still to check (his playtest)
1. Does the new look feel like a real game at first glance (PC and phone)? Any germ type hard to tell apart?
2. Is Disinfection now busy enough, or too easy (bot +9 points)?
3. Do the slimmer Cytotoxic Storm bolts still feel powerful?
4. Anything that looks out of place next to the new art (old textures still used: Swarm allies, Nucleus core, chest/pickup icons)?
