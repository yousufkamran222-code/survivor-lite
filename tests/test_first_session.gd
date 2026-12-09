extends TestCase
## WF (overhaul): a simple first ten minutes. Locked menu tiles are hidden
## (not padlocked) in a new player's first session, only the next locked mode
## shows, features reveal on a run schedule, the first day of dailies is
## short, and veterans see everything exactly as before.


func _ov() -> Dictionary:
	var d := data().duplicate(true)
	GameData.apply_overhaul(d, true)
	return d


func _new_player(runs: int) -> Profile:
	var p := Profile.new()
	Onboarding.record_prologue(p, 1, 1, 1)  # the hot start
	p.stats.runs = runs
	return p


func test_data_is_valid() -> void:
	var errors := GameData.validate(_ov())
	check(errors.is_empty(), str(errors))


func test_reveal_schedule() -> void:
	var d := _ov()
	# {runs: tiles that are open}
	var after_one := ["shop", "infection", "profile", "style", "dailies", "arsenal", "handbook", "classic"]
	var want := {
		0: ["shop", "infection"],
		1: after_one,
		2: after_one + ["swarm"],
		3: after_one + ["swarm", "nucleus"],
	}
	var all_ids := ["shop", "infection", "profile", "style", "dailies", "arsenal", "handbook", "classic", "swarm", "nucleus", "lab", "virulence"]
	for runs in want:
		var p := _new_player(runs)
		for id in all_ids:
			check_eq(Onboarding.unlocked(d, p, id), want[runs].has(id), "run %d: %s" % [runs, id])


func test_locked_tiles_are_hidden_and_only_the_next_mode_shows() -> void:
	var d := _ov()
	var p := _new_player(0)
	for id in ["arsenal", "style", "lab", "profile", "dailies", "handbook"]:
		check(not Onboarding.visible(d, p, id), id + " hidden while locked")
	check(Onboarding.visible(d, p, "shop"))
	check(Onboarding.visible(d, p, "infection"))
	check(Onboarding.visible(d, p, "classic"), "the next locked mode shows (with its lock)")
	check(not Onboarding.visible(d, p, "swarm") and not Onboarding.visible(d, p, "nucleus"))
	p.stats.runs = 1
	check(Onboarding.visible(d, p, "swarm"), "after Classic opens, Swarm is next")
	check(not Onboarding.visible(d, p, "nucleus"))
	check(not Onboarding.visible(d, p, "lab"), "the Lab stays hidden until Genes")
	# Without the overhaul nothing is hidden (padlocks as before).
	var plain := data()
	var q := _new_player(0)
	for id in ["style", "lab", "swarm", "nucleus"]:
		check(Onboarding.visible(plain, q, id), id + " shows (locked) in other builds")


func test_next_unlock_is_the_soonest() -> void:
	var d := _ov()
	check_eq(str(Onboarding.next_unlock(d, _new_player(0)).id), "classic")
	check_eq(str(Onboarding.next_unlock(d, _new_player(1)).id), "swarm")
	check_eq(str(Onboarding.next_unlock(d, _new_player(2)).id), "nucleus")
	check_eq(str(Onboarding.next_unlock(d, _new_player(0), "mode").id), "classic")
	check(Onboarding.next_unlock(d, _new_player(3)).is_empty(), "nothing run-based left")
	var ids := []
	for u in Onboarding.next_batch(d, _new_player(0)):
		ids.append(str(u.id))
	ids.sort()
	check_eq(ids, ["arsenal", "classic", "dailies", "handbook", "style"], "everything after the first run (not Profile: no teaser)")


func test_first_session_window() -> void:
	var d := _ov()
	check(Onboarding.first_session(d, _new_player(0)))
	check(not Onboarding.first_session(d, _new_player(1)))
	check(Onboarding.first_session(d, _new_player(1), 1), "slack: the results of run 1")
	check(not Onboarding.first_session(data(), _new_player(0)), "other builds: off")
	var vet := Profile.from_dict({"version": 7, "gold": 900, "stats": {"runs": 1}})
	check(not Onboarding.first_session(d, vet), "onboarding.all: off")


func test_veterans_see_everything_and_get_no_new_banners() -> void:
	var d := _ov()
	var old := Profile.from_dict({"version": 7, "gold": 900, "stats": {"runs": 40, "wins": 0}})
	for u in d.onboarding.unlocks:
		check(Onboarding.visible(d, old, u.id), u.id + " visible")
	# A v8+ player already 20 runs in (no `all` flag): open, and the new
	# Handbook/Profile/Dailies entries arrive quietly.
	var p := _new_player(20)
	p.stats.wins = 1
	p.stats.genes_earned = 3
	for u in d.onboarding.unlocks:
		check(Onboarding.unlocked(d, p, u.id), u.id + " open at 20 runs")
	var ids := []
	for u in Onboarding.pending_announcements(d, p):
		ids.append(str(u.id))
	for id in ["profile", "dailies", "handbook"]:
		check(not ids.has(id), id + " quiet for a player who had it")
	# A new player gets the banner when it opens.
	var n := _new_player(2)
	ids = []
	for u in Onboarding.pending_announcements(d, n):
		ids.append(str(u.id))
	check(ids.has("dailies") and ids.has("profile"), str(ids))


func test_first_day_of_dailies_is_short_then_full() -> void:
	var cfg: Dictionary = data().missions.daily
	var ctx := {"weapons": ["bolt"], "mode_names": {}, "virulence": 1, "cosmetics": data().cosmetics, "new_player": true}
	var p := Profile.new()
	var st := Missions.today(p, cfg, "2026-12-04", ["infection"], ctx)
	var first := 0
	var total := 0
	for g in cfg.groups:
		total += int(g.count)
		if cfg.first_day_groups.has(str(g.id)):
			first += int(g.count)
	check_eq(st.ids.size(), first, "day one: only the first-day groups")
	for id in st.ids:
		var m := Missions.find(cfg, str(id))
		check(cfg.first_day_groups.has(str(m.get("group", ""))), "a first-day group: %s" % id)
		check(int(m.get("tier", 1)) <= int(cfg.first_day_max_tier), "an easy one: %s" % id)
	check(Missions.first_day(p, cfg, "2026-12-04"))
	check_eq(Missions.today(p, cfg, "2026-12-04", ["infection"], ctx).ids, st.ids, "same day, same dailies")
	var next := Missions.today(p, cfg, "2026-12-05", ["infection"], ctx)
	check_eq(next.ids.size(), total, "the next day: all of them")
	check(not Missions.first_day(p, cfg, "2026-12-05"))
	# A player who wasn't new at their first roll never gets a short day.
	var vet := Profile.new()
	ctx.new_player = false
	check_eq(Missions.today(vet, cfg, "2026-12-04", ["infection"], ctx).ids.size(), total)
	check(not Missions.first_day(vet, cfg, "2026-12-04"))
