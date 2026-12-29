extends TestCase
## The campaign's bigger germ list (docs/NEXT_LEVEL_PLAN.md step 2): Colony,
## Leech, Egg Sac and the Burster elite (World "New germs", stages.json `germs`).

const DT := 1.0 / 30.0


func _world(k: int = 0, seed_value: int = 5) -> World:
	var d := data().duplicate(true)
	GameData.apply_overhaul(d, true)
	var w := World.new(GameData.apply_stage(d, k), seed_value)
	w.bal.debug["invincible"] = false
	w.cheat_no_spawn = true
	w.wstats.clear()  # no weapons: each germ is tested on its own
	return w


func _count(w: World, id: String) -> int:
	return w._alive_of(w.enemy_idx[id])


func _kill(w: World, id: String) -> void:
	for i in w.e_pos.size():
		if w.enemy_defs[w.e_type[i]].id == id:
			w._damage(i, 1.0e6, Vector2.ZERO)
	w._process_dead()


func _seen(w: World, type: String) -> int:
	var n := 0
	for e in w.events:
		if e.type == type:
			n += 1
	return n


func test_one_colony_becomes_thirteen() -> void:
	var w := _world()
	w._add_enemy("colony", Vector2(300, 0))
	_kill(w, "colony")
	check_eq(_count(w, "clump"), 3, "3 clumps")
	_kill(w, "clump")
	check_eq(_count(w, "swarm"), 9, "each into 3 small ones")
	check_eq(w.kills, 4)
	for i in w.e_pos.size():
		check(w.e_knock[i].length() > 100.0, "they fly out")


func test_pops_respect_the_crowd_limit() -> void:
	var w := _world()
	w._add_enemy("colony", Vector2(300, 0))
	for k in int(w.data.waves.max_alive) + 60:
		w._add_enemy("grunt", Vector2(900 + k, 900))
	_kill(w, "colony")
	check_eq(_count(w, "clump"), 0, "a packed dish: nothing more")


func test_leech_leaps_clings_and_drinks() -> void:
	var w := _world(1)
	w._add_enemy("leech", Vector2(200, 0))
	w.e_timer[0] = 0.0
	var phases := {}
	var hp := w.p_hp
	for k in 90:
		w.org = {}
		w.flow = Vector2.ZERO
		w.step(DT, Vector2.ZERO)
		phases[w.e_phase[0]] = true
	check(phases.has(1), "it crouches first (the warning)")
	check(phases.has(2), "then leaps")
	check_eq(w.leech_n, 1, "and holds on")
	check(w.leech_slow < 1.0, "you are slower")
	check(w.leech_drunk > 0.5 and w.p_hp < hp, "it drinks")
	check(w.p_iframes <= 0.0, "drinking gives no hit immunity")
	check(w.e_pos[0].distance_to(w.p_pos) < w.p_radius + w.e_rad[0] + 14.0, "it rides along")
	var h0 := w.e_hp[0]
	w._damage(0, 4.0, Vector2.ZERO)
	check(h0 - w.e_hp[0] < 2.0, "weapons barely hurt it while it clings")


func test_a_dash_shakes_leeches_off() -> void:
	for c in [[true, Vector2.RIGHT], [true, Vector2.LEFT], [false, Vector2.LEFT]]:  # in front of the dash, or behind it
		var devour: bool = c[0]
		var side: Vector2 = c[1]
		var w := _world(1)
		w._devour = w._devour.duplicate()
		w._devour["enabled"] = devour
		w._add_enemy("leech", w.p_pos + side * 20.0)
		w.e_phase[0] = 3
		w.e_timer[0] = 5.0
		w.e_dir[0] = side
		w.step(DT, Vector2.RIGHT)
		check_eq(w.leech_n, 1)
		check(w.dash(), "dash")
		w.step(DT, Vector2.RIGHT)
		check_eq(w.leech_n, 0, "off (swallow %s)" % devour)
		check_eq(w.leech_slow, 1.0, "full speed again")
		check_eq(_count(w, "leech"), 0 if devour else 1, "swallowed by the dash, or thrown off")


func test_a_leech_never_takes_the_last_point() -> void:
	var w := _world(1)
	w._add_enemy("leech", w.p_pos + Vector2(20, 0))
	w.e_phase[0] = 3
	w.e_timer[0] = 99.0
	w.e_dir[0] = Vector2.RIGHT
	w.p_hp = 1.5
	w.bal.player["regen"] = 0.0
	for k in 90:
		w.step(DT, Vector2.ZERO)
	check_eq(w.state, "playing")
	check(w.p_hp >= 1.0, "a germ's hit has to finish you")


func test_only_three_leeches_hold_on() -> void:
	var w := _world(1)
	for k in 6:
		w._add_enemy("leech", w.p_pos + Vector2.from_angle(TAU * k / 6.0) * 60.0)
		w.e_phase[k] = 2
		w.e_timer[k] = 0.4
		w.e_dir[k] = -Vector2.from_angle(TAU * k / 6.0)
	for k in 12:
		w.step(DT, Vector2.ZERO)
	check(w.leech_n <= 3 and w.leech_n > 0, "at most 3, got %d" % w.leech_n)


func test_egg_sac_hatches_or_is_popped() -> void:
	var w := _world(2)
	w._add_enemy("sac", Vector2(300, 0))
	var at := w.e_pos[0]
	var r0 := w.e_rad[0]
	for k in 90:
		w.step(DT, Vector2.ZERO)
	check_eq(w.e_pos[0], at, "it sits still")
	check(w.e_rad[0] > r0, "and swells")
	for k in 120:
		w.step(DT, Vector2.ZERO)
	check_eq(_count(w, "sac"), 0)
	check_eq(_count(w, "swarm"), 10, "too late: ten")
	check_eq(w.kills, 0, "nobody killed it")
	check_eq(w.g_pos.size(), 0, "and it pays nothing")
	w = _world(2)
	w._add_enemy("sac", Vector2(300, 0))
	_kill(w, "sac")
	check_eq(_count(w, "swarm"), 2, "in time: two")
	check_eq(w.sacs_popped, 1)
	check(w.g_val.size() > 0 and w.g_val[0] >= 4.0, "and a big gem")


func test_an_egg_sac_never_hurts_by_touch() -> void:
	var w := _world(2)
	w._add_enemy("sac", w.p_pos)
	var hp := w.p_hp
	for k in 30:
		w.step(DT, Vector2.ZERO)
	check(w.p_hp >= hp, "harmless")


func test_burster_elite_bursts() -> void:
	var w := _world(1)
	w._add_enemy("grunt", Vector2(300, 0), true)
	w.e_affix[0] = World.AFFIX_IDS.find("burst")
	w._damage(0, 1.0e6, Vector2.ZERO)
	w._process_dead()
	check_eq(_count(w, "swarm"), 10)
	check_eq(w.elites_killed, 1)


func test_each_germ_gets_one_card_when_near() -> void:
	var w := _world(2)
	w._add_enemy("sac", w.p_pos + Vector2(900, 0))
	w.step(DT, Vector2.ZERO)
	check_eq(_seen(w, "germ_seen"), 0, "too far to see")
	w._add_enemy("sac", w.p_pos + Vector2(250, 0))
	w._add_enemy("sac", w.p_pos + Vector2(-250, 0))
	for k in 5:
		w.step(DT, Vector2.ZERO)
	check_eq(_seen(w, "germ_seen"), 1)


func test_the_new_germs_are_introduced_one_by_one_and_only_in_the_campaign() -> void:
	var d := data().duplicate(true)
	GameData.apply_overhaul(d, true)
	var special := {}
	for e in d.enemies:
		if bool(e.get("campaign", false)):
			special[e.id] = true
			check(e.has("card") or e.has("part_of"), "%s has a name card" % e.id)
	for m in d.modes:
		for p in GameData.apply_mode(d, str(m.id)).waves.pool:
			check(not special.has(p.enemy), "%s stays out of %s" % [p.enemy, m.id])
		check(not GameData.apply_mode(d, str(m.id)).waves.has("timed"), "nothing on a clock in %s" % m.id)
	check(not d.waves.elites.affixes.has("burst"), "Bursters too")
	var met := {}
	for st in d.stages.stages:
		var fresh := 0
		for g in st.get("germs", []):
			if not met.has(g.enemy):
				fresh += 1
				check(g.has("at") and float(g.from) > float(g.at), "%s first walks in alone" % g.enemy)
			met[g.enemy] = true
		check(fresh <= (2 if st.id == "blood" else 1), "%s: one new germ at a time (the rare Hoarder comes with the Leech)" % st.id)
	check_eq(met.size(), 6)
	check(not GameData.apply_stage(d, 0).waves.elites.affixes.has("burst"), "no Burster in the first stage")
	check(GameData.apply_stage(d, 1).waves.elites.affixes.has("burst"))


func test_only_so_many_at_once() -> void:
	var w := _world(2)
	w.cheat_no_spawn = false
	w.data.waves["pool"] = [{"enemy": "sac", "from": 0, "until": 9999, "weight": 1}]
	w.data.waves.erase("timed")
	w.data.waves["events"] = []
	w.data.waves.erase("crowd")
	for k in 90:
		w.director.budget = 30.0
		w.step(DT, Vector2.ZERO)
		check(_count(w, "sac") <= int(w.enemy_defs[w.enemy_idx.sac].alive_max), "cap")
	check(_count(w, "sac") > 0, "they do arrive")
	for i in w.e_pos.size():
		check(w.e_pos[i].distance_to(w.p_pos) < 360.0, "in view, to go to")
