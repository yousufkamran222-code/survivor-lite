extends TestCase
## Daily missions (data/missions.json, Missions): picked by the date, one per
## tier, progress from run summaries, gold paid once, a bonus for all three.


func _cfg() -> Dictionary:
	return data().missions


func _run(over: Dictionary = {}) -> Dictionary:
	var s := {"mode": "classic", "won": false, "time": 120.0, "kills": 100, "level": 8, "elites": 1, "chests": 1,
		"evolved_ids": [], "conversions": 0, "dashes": 10, "boss_killed": false, "best_streak": 30,
		"outbreaks": 1, "perfect_dodges": 0, "infected_pct": 0}
	for k in over:
		s[k] = over[k]
	return s


func test_data_is_valid() -> void:
	check(GameData.validate(data()).is_empty(), str(GameData.validate(data())))


func test_same_day_same_missions_one_per_tier() -> void:
	var a := Missions.pick(_cfg(), "2026-11-15", ["classic"])
	var b := Missions.pick(_cfg(), "2026-11-15", ["classic"])
	check_eq(a, b, "seeded by the date")
	check_eq(a.size(), int(_cfg().per_day))
	var tiers := {}
	for id in a:
		tiers[int(Missions.find(_cfg(), id).tier)] = true
	check_eq(tiers.size(), a.size(), "one per tier")
	var differs := false
	for k in 10:
		if Missions.pick(_cfg(), "2026-12-%02d" % (k + 1), ["classic"]) != a:
			differs = true
	check(differs, "other days get other missions")


func test_locked_modes_are_skipped() -> void:
	for k in 40:
		for id in Missions.pick(_cfg(), "2027-01-%02d" % (k % 28 + 1) + str(k), ["classic"]):
			check(not Missions.find(_cfg(), id).has("requires"), "no Infection/Swarm mission before they unlock")


func test_progress_pays_once_and_bonus() -> void:
	var p := Profile.new()
	var day := "2026-11-15"
	var st := Missions.today(p, _cfg(), day, ["classic"])
	# Force a known set: one sum, one best, one win.
	st.ids = ["kill_300", "level_15", "win_1"]
	var g0 := p.gold
	var r1 := Missions.record_run(p, _cfg(), _run({"kills": 200}), day, ["classic"], 1)
	check(r1.is_empty(), "200/300 kills: not yet")
	var r2 := Missions.record_run(p, _cfg(), _run({"kills": 150, "level": 16}), day, ["classic"], 2)
	check_eq(r2.size(), 2, "kills add up over runs; level 16 in one run")
	check_eq(p.gold - g0, 160)
	var r3 := Missions.record_run(p, _cfg(), _run({"kills": 999, "level": 30}), day, ["classic"], 3)
	check(r3.is_empty(), "a finished mission never pays twice")
	var r4 := Missions.record_run(p, _cfg(), _run({"won": true}), day, ["classic"], 4)
	check_eq(r4.size(), 2, "the win + the all-done bonus")
	check_eq(str(r4[1].id), "all")
	check_eq(p.gold - g0, 160 + 160 + int(_cfg().all_bonus))
	check_eq(Missions.done_count(Missions.today(p, _cfg(), day, ["classic"])), 3)


func test_new_day_resets() -> void:
	var p := Profile.new()
	Missions.record_run(p, _cfg(), _run({"kills": 5000}), "2026-11-15", ["classic"], 1)
	var st := Missions.today(p, _cfg(), "2026-11-16", ["classic"])
	check_eq(str(st.day), "2026-11-16")
	check(st.done.is_empty() and st.progress.is_empty(), "fresh missions every day")


func test_state_survives_a_save() -> void:
	var p := Profile.new()
	Missions.record_run(p, _cfg(), _run({"kills": 120}), "2026-11-15", ["classic"], 1)
	var q := Profile.from_dict(JSON.parse_string(JSON.stringify(p.to_dict())))
	var a := Missions.today(p, _cfg(), "2026-11-15", ["classic"])
	var b := Missions.today(q, _cfg(), "2026-11-15", ["classic"])
	check_eq(b.ids, a.ids, "the same missions after a reload")
	for id in a.ids:
		var m := Missions.find(_cfg(), str(id))
		check_eq(Missions.progress(b, m), Missions.progress(a, m), "progress kept")


func test_text() -> void:
	check_eq(Missions.text(Missions.find(_cfg(), "kill_300")), "Kill 300 germs")
	check_eq(Missions.text(Missions.find(_cfg(), "infect_50")), "Infect 50% of the dish in one run")


# ------------------------------------------------ WD D2: grouped dailies

func _daily() -> Dictionary:
	return data().missions.daily


func _ctx(weapons: Array = ["bolt", "orbit", "nova", "chain", "lash"]) -> Dictionary:
	return {"weapons": weapons, "weapon_names": {"lash": "Phago Lash", "bolt": "Pulse Bolt"}, "mode_names": {"classic": "Classic"},
		"virulence": 1, "cosmetics": data().cosmetics}


func _run2(over: Dictionary = {}) -> Dictionary:
	var s := _run({"deck": ["lash"], "deck_size": 1, "virulence": 1, "weapons": {"lash": {"damage": 900, "kills": 90, "evolved": false}}})
	for k in over:
		s[k] = over[k]
	return s


func test_daily_roll_fills_every_group_and_is_seeded() -> void:
	var cfg := _daily()
	var want := 0
	for g in cfg.groups:
		want += int(g.count)
	for k in 30:
		var day := "2026-12-%02d" % (k % 28 + 1)
		var p := Profile.new()
		var st := Missions.today(p, cfg, day, ["classic"], _ctx())
		check_eq(st.ids.size(), want, "%d dailies a day" % want)
		var q := Profile.new()
		check_eq(Missions.today(q, cfg, day, ["classic"], _ctx()).ids, st.ids, "same day, same dailies")
		var seen := {}
		for id in st.ids:
			var m := Missions.find(cfg, str(id))
			check(not m.is_empty(), "known: %s" % id)
			check(not seen.has(str(m.id)), "no template twice")
			seen[str(m.id)] = true
			check(not m.has("requires") or str(m.requires) == "classic", "no locked mode")
			check(int(m.get("virulence_min", 0)) <= 1, "no Virulence goal before it's unlocked")
			if str(m.get("weapon", "")) == "*":
				check(["bolt", "orbit", "nova", "chain", "lash"].has(str(m.param)), "an owned weapon")
			if str(m.get("mode", "")) == "*":
				check_eq(str(m.param), "classic")
			check(not str(st.labels[id]).contains("{"), "labels filled in: %s" % st.labels[id])
		check_eq(st.cosmetics.size(), int(cfg.cosmetic_per_day), "a style rolled in advance")
		for id in st.cosmetics:
			var it := Cosmetics.find(data().cosmetics, str(st.cosmetics[id]))
			check_eq(Cosmetics.unlock_type(it), "gold", "only gold-priced styles")


func test_daily_cosmetic_skips_owned_and_goes_on_a_hard_one() -> void:
	var cfg := _daily()
	var p := Profile.new()
	for it in Cosmetics.items(data().cosmetics):
		if Cosmetics.unlock_type(it) == "gold":
			p.cosmetics[str(it.id)] = 1
	var keep := ""
	for id in p.cosmetics:
		keep = str(id)
	p.cosmetics.erase(keep)
	var st := Missions.today(p, cfg, "2026-12-05", ["classic"], _ctx())
	check_eq(st.cosmetics.values(), [keep], "the only unowned gold style")
	var top := 0
	for id in st.ids:
		top = maxi(top, int(Missions.find(cfg, str(id)).tier))
	check_eq(int(Missions.find(cfg, str(st.cosmetics.keys()[0])).tier), top, "on the hardest daily")
	p.cosmetics[keep] = 1
	var all := Missions.today(p, cfg, "2026-12-06", ["classic"], _ctx())
	check(all.cosmetics.is_empty(), "nothing left to roll")


func test_daily_conditions_and_weapon_stats() -> void:
	var lash := Missions.find(_daily(), "w_kills_250:lash")
	check_eq(Missions.mission_value(_run2(), lash), 90)
	check_eq(Missions.mission_value(_run2(), Missions.find(_daily(), "w_kills_250:bolt")), 0, "another weapon")
	var solo := Missions.find(_daily(), "d_runs_1")
	check_eq(Missions.mission_value(_run2(), solo), 1)
	check_eq(Missions.mission_value(_run2({"deck_size": 3}), solo), 0, "a bigger deck doesn't count")
	check_eq(Missions.mission_value(_run2({"deck_size": 0}), solo), 0, "no deck doesn't count")
	var mw := Missions.find(_daily(), "m_win:classic")
	check_eq(Missions.mission_value(_run2({"won": true}), mw), 1)
	check_eq(Missions.mission_value(_run2({"won": true, "mode": "swarm"}), mw), 0, "the wrong mode")
	var vir := Missions.find(_daily(), "m_vir_3")
	check_eq(Missions.mission_value(_run2({"won": true, "virulence": 2}), vir), 0)
	check_eq(Missions.mission_value(_run2({"won": true, "virulence": 4}), vir), 1)
	check_eq(Missions.mission_value(_run2({"won": true}), Missions.find(_daily(), "w_win:lash")), 1)
	check_eq(Missions.mission_value(_run2({"won": true}), Missions.find(_daily(), "w_win:mines")), 0)


func test_daily_rewards_pay_gold_genes_and_the_style_once() -> void:
	var cfg := _daily()
	var p := Profile.new()
	var day := "2026-12-05"
	var st := Missions.today(p, cfg, day, ["classic"], _ctx())
	var cos := ""
	for it in Cosmetics.items(data().cosmetics):
		if Cosmetics.unlock_type(it) == "gold":
			cos = str(it.id)
			break
	st.ids = ["g_kill_300", "w_win:lash", "s_streak_250"]
	st.cosmetics = {"w_win:lash": cos}
	st.labels = {}
	var g0 := p.gold
	var r := Missions.record_run(p, cfg, _run2({"won": true, "kills": 400}), day, ["classic"], 5, _ctx())
	check_eq(r.size(), 2)
	check(p.cosmetics.has(cos), "the style is unlocked")
	check_eq(p.genes, 1, "w_win pays a Gene")
	check_eq(int(p.stats.genes_earned), 1)
	check_eq(p.gold - g0, 40 + 120)
	var again := Missions.record_run(p, cfg, _run2({"won": true, "kills": 400}), day, ["classic"], 6, _ctx())
	check(again.is_empty(), "never twice")
	var last := Missions.record_run(p, cfg, _run2({"best_streak": 300}), day, ["classic"], 7, _ctx())
	check_eq(last.size(), 2, "the last one + the all-done bonus")
	check_eq(str(last[1].id), "all")
	check_eq(p.genes, 1 + 1 + int(cfg.all_bonus.genes))
	check_eq(Missions.paid(last), [120 + int(cfg.all_bonus.gold), 1 + int(cfg.all_bonus.genes)])


func test_daily_style_bought_meanwhile_pays_its_price() -> void:
	var cfg := _daily()
	var p := Profile.new()
	var st := Missions.today(p, cfg, "2026-12-05", ["classic"], _ctx())
	var it: Dictionary = Cosmetics.items(data().cosmetics).filter(func(x: Dictionary) -> bool: return Cosmetics.unlock_type(x) == "gold")[0]
	st.ids = ["g_kill_300"]
	st.cosmetics = {"g_kill_300": str(it.id)}
	p.cosmetics[str(it.id)] = 1
	var g0 := p.gold
	var r := Missions.record_run(p, cfg, _run2({"kills": 400}), "2026-12-05", ["classic"], 2, _ctx())
	check_eq(str(r[0].cosmetic), "")
	check_eq(int(r[0].reward), 40 + Cosmetics.cost(it))
	check(p.gold - g0 >= 40 + Cosmetics.cost(it))


func test_old_state_is_replaced_by_the_grouped_dailies() -> void:
	var p := Profile.new()
	Missions.today(p, _cfg(), "2026-12-05", ["classic"])  # the 3-a-day list (non-overhaul build)
	var st := Missions.today(p, _daily(), "2026-12-05", ["classic"], _ctx())
	check_eq(int(st.v), 2)
	check(st.ids.size() > 3)
	var back := Profile.from_dict(JSON.parse_string(JSON.stringify(p.to_dict())))
	check_eq(Missions.today(back, _daily(), "2026-12-05", ["classic"], _ctx()).ids, st.ids, "kept over a reload")
