# Bugs (QA sweep, step WQ; plan in `docs/QA_PLAN.md`)

One line per bug. Severity: **S1** blocker (crash/script error, softlock, lost progress, empty screen), **S2** major (feature broken, control unreachable/off-screen, wrong reward), **S3** minor (visual glitch, overlap, clipped text), **S4** polish.
Found by: Q1 = `tools/qa/layout_check.sh`, Q2 = `tools/qa/monkey.gd`, P = his playtest.

| ID | Sev | Where | What / steps | Found (build) | Status |
|---|---|---|---|---|---|
| B-001 | S1 | Lab / Upgrades popup (all builds with the cheat menu, i.e. CrazyGames playtests) | Open a Lab node or shop item popup, press F2 (cheat menu), CLOSE: the home menu shows with the popup still floating over it; its X then calls a freed screen (script error). Popups live on the menu layer, outside the screen. Fix: a Lab/shop screen frees its popup when it is freed. Test `test_screen_popups.gd`. | Q2 (d8ad153) | fixed |
| B-002 | S2 | Results, phones (720 px wide) | A run with 2-3 personal bests: the one-line "NEW PERSONAL BEST · BEST SCORE · LONGEST RUN · BEST STREAK" ribbon is ~800 px, so the whole results column is wider than the phone and PLAY AGAIN / Menu / the reward chips stick out at the right. Fix: two lines on phones (`_pb_ribbon`). | Q1 (d8ad153) | fixed |
| B-003 | S2 | Profile, phones | Large records (score, kills, runs) make a BEST RUNS line wider than the phone: the whole screen (BACK included) sticks out at the right. Fix: that line wraps. | Q1 (d8ad153) | fixed |
| B-004 | S3 | The Lab, desktop | The squeezed desktop tree's node buttons were 20 px taller than their content, so a click on a node's "0/3" opened the node below. Fix: desktop node buttons end under their level text. | Q1 (d8ad153) | fixed |
