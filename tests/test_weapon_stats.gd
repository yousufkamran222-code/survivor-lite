extends TestCase
## WD D1: a run records what it was built with (deck size, each weapon's
## damage/kills/evolution), and the Profile (v10) keeps per-weapon totals and
## small-deck wins; v9 saves start at 0.


func _summary(won: bool, deck: Array, weapons: Dictionary, virulence: int = 1) -> Dictionary:
	return {
		"mode": "classic", "won": won, "time": 300.0, "kills": 100, "level": 10, "elites": 0, "chests": 0,
		"evolved_ids": [], "conversions": 0, "dashes": 0, "boss_killed": false, "kills_by_type": {},
		"infected_pct": 0, "score": 1, "virulence": virulence,
		"deck": deck, "deck_size": deck.size(), "weapons": weapons,
	}


func test_world_counts_killing_blows_by_source() -> void:
	var w := World.new(GameData.apply_mode(data(), "classic"), 3)
	w.emit_events = false
	w._add_enemy("grunt", Vector2(300, 0))
	w._add_enemy("grunt", Vector2(-300, 0))
	w._src = "lash"
	w._damage(0, 1.0, Vector2.ZERO)  # not a kill
	w._damage(0, 1.0e6, Vector2.ZERO)
	w._damage(0, 1.0e6, Vector2.ZERO)  # already dead: no second kill
	w._src = "bolt"
	w._damage(1, 1.0e6, Vector2.ZERO)
	w._src = "other"
	check_eq(int(w.kills_by.get("lash", 0)), 1)
	check_eq(int(w.kills_by.get("bolt", 0)), 1)


func test_run_summary_has_deck_and_weapons() -> void:
	var d := GameData.apply_mode(data(), "classic")
	d.balance["deck"] = ["lash"]
	var w := World.new(d, 3)
	w.emit_events = false
	w.damage_by["bolt"] = 120.7
	w.kills_by["bolt"] = 4
	var s := Progression.run_summary(w, false, "classic", data().online.score)
	check_eq(int(s.deck_size), 1)
	check_eq(str(s.deck[0]), "lash")
	for id in w.wstats:
		check(s.weapons.has(id), "every weapon the run had is listed")
	if s.weapons.has("bolt"):
		check_eq(int(s.weapons.bolt.damage), 120)
		check_eq(int(s.weapons.bolt.kills), 4)


func test_profile_sums_weapons_and_small_deck_wins() -> void:
	var p := Profile.new()
	p.record_run(_summary(true, ["lash"], {"lash": {"damage": 500, "kills": 40, "evolved": true}}, 3), [], 1)
	p.record_run(_summary(false, ["lash"], {"lash": {"damage": 100, "kills": 10, "evolved": false}}), [], 2)
	p.record_run(_summary(true, ["bolt", "lash"], {"bolt": {"damage": 50, "kills": 5, "evolved": false},
		"lash": {"damage": 70, "kills": 7, "evolved": false}}), [], 3)
	var l := p.weapon_stat("lash")
	check_eq(int(l.runs), 3)
	check_eq(int(l.kills), 57)
	check_eq(int(l.damage), 670)
	check_eq(int(l.evolutions), 1)
	check_eq(int(l.wins), 2)
	check_eq(int(l.solo_wins), 1, "only the one-weapon deck counts as solo")
	check_eq(int(l.best_solo_virulence), 3)
	check_eq(int(p.weapon_stat("bolt").solo_wins), 0)
	var f := p.flat()
	check_eq(int(f.w_solo_wins_lash), 1)
	check_eq(int(f.w_kills_bolt), 5)
	check_eq(int(f.deck_wins_1), 1)
	check_eq(int(f.deck_wins_2), 1)
	check_eq(int(f.solo_best_virulence), 3)


func test_runs_without_a_deck_count_no_deck_wins() -> void:
	var p := Profile.new()
	p.record_run(_summary(true, [], {"bolt": {"damage": 9, "kills": 1, "evolved": false}}), [], 1)
	check(p.stats.deck_wins.is_empty())
	check_eq(int(p.weapon_stat("bolt").wins), 1)
	check_eq(int(p.weapon_stat("bolt").solo_wins), 0)


func test_old_summaries_still_record() -> void:
	var p := Profile.new()
	var s := _summary(true, [], {})
	s.erase("deck")
	s.erase("deck_size")
	s.erase("weapons")
	p.record_run(s, [], 1)
	check_eq(int(p.stats.wins), 1)


func test_v9_save_loads_with_empty_weapon_stats_and_roundtrips() -> void:
	var p := Profile.from_dict({"version": 9.0, "gold": 10.0, "stats": {"runs": 3.0}})
	check(p.stats.weapon_stats.is_empty())
	check(p.stats.deck_wins.is_empty())
	p.record_run(_summary(true, ["ray"], {"ray": {"damage": 10, "kills": 2, "evolved": false}}), [], 5)
	var back := Profile.from_dict(JSON.parse_string(JSON.stringify(p.to_dict())))
	check_eq(int(back.weapon_stat("ray").solo_wins), 1)
	check_eq(int(back.stats.deck_wins["1"]), 1)
	check(back.weapon_stat("ray").kills is int, "ints after JSON")


func test_damaged_weapon_stats_never_crash() -> void:
	var p := Profile.from_dict({"version": 10.0, "stats": {"weapon_stats": {"lash": "x", "bolt": {"kills": "7", "junk": 1}}, "deck_wins": []}})
	check(not p.stats.weapon_stats.has("lash"))
	check_eq(int(p.weapon_stat("bolt").kills), 7)
	check(not p.weapon_stat("bolt").has("junk"))
	check(p.stats.deck_wins.is_empty())


func test_merge_keeps_the_larger_weapon_numbers() -> void:
	var a := Profile.new()
	a.record_run(_summary(true, ["lash"], {"lash": {"damage": 5, "kills": 50, "evolved": false}}), [], 1)
	var b := Profile.new()
	b.record_run(_summary(false, ["mines"], {"mines": {"damage": 5, "kills": 9, "evolved": false}}), [], 2)
	var m := Profile.merge(a, b)
	check_eq(int(m.weapon_stat("lash").kills), 50)
	check_eq(int(m.weapon_stat("mines").kills), 9)
	check_eq(int(m.stats.deck_wins["1"]), 1)
