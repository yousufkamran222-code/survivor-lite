# CrazyGames submission kit (Chompocyte, 2026-12-23)

Everything the developer-portal form asks for, ready to paste. Files are made by `tools/footage/` (see the end). The game is the `experimental-overhaul` campaign.

## Title
Chompocyte

(Renamed on 2026-12-23. "Petri Panic" is taken: a white-blood-cell survivor called "Petri Panic: Germ Survivor" (Ark Labs, mobile) and a Steam "Petri Panic" puzzle game. "Immune Frenzy" read as generic, so it is now **Chompocyte** (chomp + phagocyte; no game or app by that name found). The save folder and package ID keep the old name, so no one's progress moves. To undo: `balance.title` and the loading screen in `export_presets.cfg`.)

## Short description (one line)
You are a white blood cell: dash into germs to swallow them, evolve your weapons and clear the infection organ by organ.

## Description
Germs are pouring in through a fresh cut, and you are the only white blood cell on duty.

Your weapons fire on their own. You move, and you DASH: straight through the small germs, swallowing them whole. Level up, pick 1 of 3 upgrades, and max a weapon so a chest can evolve it into something far nastier. Every organ ends with a boss that fights in its own way.

- A 5-organ campaign: Wound, Bloodstream, Lungs, Gut and Brain, each with its own germs, arena hazard and boss
- Relapse: every organ again, harder, for double gold
- 8 weapons, each with an evolution (win stages to unlock more)
- Permanent upgrades bought with the gold you earn, even from a loss
- Unlockable extras: side modes, a skill tree, abilities, daily missions, cell shapes and colours

## Controls
Desktop:
- WASD or arrow keys: move
- Space: dash (swallows small germs)
- R: ability (once unlocked)
- B: see your build
- P: pause
- Mouse: click buttons; you can also drag to move

Mobile (portrait): drag anywhere to move, tap DASH.

## Tags / category
Action, Survival, Roguelite, Upgrade, Arcade, Casual (category: Action)

## Technical answers
- Orientation on mobile: **portrait**. Desktop plays in landscape.
- Engine: Godot 4.7 (web export, no threads, no special server headers).
- Initial download: 19.9 MB (the zip, 2026-12-23: only just under the 20 MB the mobile homepage needs; check the size the portal reports).
- Progress save: local, plus the CrazyGames Data module (`Portal`).
- Ads: none (Basic Launch). In-game purchases: none.
- Multiplayer: no.

## Files
| Item | File (made locally, not in git) | Spec |
|---|---|---|
| Cover 16:9 | `build/store_kit/cover_landscape_1920x1080.png` | 1920x1080, title only |
| Cover 2:3 | `build/store_kit/cover_portrait_800x1200.png` | 800x1200, title only |
| Cover 1:1 | `build/store_kit/cover_square_800x800.png` | 800x800, title only |
| Trailer 16:9 | `build/store_kit/trailer_landscape_1920x1080.mp4` | 1080p, 60 fps, silent, ~19 s, starts on the cover (spec `tools/footage/trailer_landscape.json`) |
| Trailer 2:3 | `build/store_kit/trailer_portrait_1080x1620.mp4` | 1080x1620, 60 fps, silent, starts on the cover (spec `tools/footage/trailer_portrait.json`) |
| Game build | `build/crazygames.zip` (`tools/crazygames_build.sh`) | the cheat menu is off (`balance.crazygames.cheats` false) |

## Resubmitting
1. `tools/crazygames_build.sh` (check `balance.crazygames.cheats` is false), then test the zip (step 6 below).
2. In the portal upload it as **a new version of the same game** if their reply allows, change the title to Chompocyte, replace the 3 covers and both trailers, and say in the notes what changed: new name, a stage campaign, dash-to-swallow, a gentler first stage, new art and desktop layout, readable at small sizes.

## How the footage is made (to redo it after changes)
- `tools/footage/showcase.gd`: plays a scripted shot of the real game (bot or scripted path, invincible) at a fixed 60 fps and saves PNG frames. Campaign shots (need `--crazygames`): c_devour, c_blood, c_gut, c_evolution, c_boss1, c_boss3. Both orientations use `--crazygames` (without it you record the old build): landscape 1920x1080, portrait 1080x1620.
- `tools/footage/edit.py`: `encode` turns frames into a clip; `trailer SPEC.json` cuts clips into a trailer that opens on the cover, with short crossfades.
- `tools/footage/cover_art.py`: paints the cover art (the Bandana cell chomping into a horde under fire); `python3 tools/footage/cover_art.py art.png W H`.
- `tools/footage/cover.py`: puts the title (Lilita One, gold with a dark outline) on a rendered frame.
- Everything is deterministic: the same shot and seed give the same footage.

## Yousuf's publishing checklist (in order)
1. **Download the store kit** from the cloud session before it ends: `build/store_kit/` (covers, trailers, raw clips; plus `play/` for Google Play). If it's gone, a new session can regenerate it with `tools/footage/` (about 1-2 hours of rendering).
2. **Create the developer account** at developer.crazygames.com (sign up, verify email).
3. **Read the developer terms** (linked in the portal, `files.crazygames.com/documents/developer_terms_*.pdf`). Check: the revenue share %, the minimum age (if 18+, a parent may need to own the account), and the exclusivity bonus (+50% for 2 months if the game isn't on other browser portals). Ask their support whether the restricted itch.io playtest page counts; if it does and you want the bonus, unpublish it before Full Launch.
4. **Billing**: in the portal set up payouts (Tipalti) or choose "Hold payments" for now (needed before submitting).
5. **Get the game zip**: GitHub → Actions → **CrazyGames build** → Run workflow (branch `experimental-overhaul`) → download the artifact `chompocyte-crazygames-N` (a folder of files; zip it if the portal wants a .zip). Or ask Claude to run `tools/crazygames_build.sh`.
6. **Test it locally once**: unzip into a new folder, run `python -m http.server 8010` there, open `http://localhost:8010` (fresh port = no cached old build), play a run.
7. **Submit a game** in the portal: upload the build; title **Chompocyte**; paste the description, controls and tags from this file; **mobile orientation: portrait**; no multiplayer, no in-game purchases; **Progress Save: "Yes, using the Data Module from the CrazyGames SDK"** (the SDK is in since 2026-11-30, `Portal`).
8. **Upload the covers** (landscape 1920x1080, portrait 800x1200, square 800x800) and the **two trailers** (16:9 and 2:3) from `build/store_kit/`.
9. **Preview** it on crazygames.com/preview (desktop: a wide window and fullscreen; phone: portrait), then **submit for QA**.
10. **After QA → Basic Launch** (7-21 days, at least 500 plays, no ads/revenue). Watch the dashboard: average playtime (target 10+ min), day-1 retention (10-15%), conversion (80%+). Send the numbers to Claude; if invited to Full Launch, ask Claude to do Phase B (SDK ads + Data-module saves) from `docs/CRAZYGAMES_PLAN.md`.
