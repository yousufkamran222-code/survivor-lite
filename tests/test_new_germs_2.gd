extends "res://tests/test_new_germs.gd"
## Batch 2 (docs/NEXT_LEVEL_PLAN.md step 5): Borer, Mimic, Hoarder and the
## Blinker elite. Inherits the helpers (and runs batch 1's tests again).


func _run(w: World, secs: float, move: Vector2 = Vector2.ZERO) -> void:
	for k in roundi(secs / DT):
		w.org = {}
		w.flow = Vector2.ZERO
		w.step(DT, move)


func test_borer_cannot_be_touched_under_the_floor() -> void:
	var w := _world(3)
	w._add_enemy("borer", w.p_pos + Vector2(400, 0))
	check_eq(w.e_team[0], World.TEAM_HIDDEN)
	w.step(DT, Vector2.ZERO)
	check_eq(w.query(w.e_pos[0], 200.0).size(), 0, "nothing can hit it")
	check_eq(w._nearest_enemy(w.p_pos, 900.0), -1, "or aim at it")
	check_eq(w._priority_target(w.p_pos, 900.0), -1)
	check_eq(_count(w, "borer"), 1, "but it counts toward the cap")


func test_borer_bursts_up_under_a_cell_that_stands_still() -> void:
	var w := _world(3)
	w._add_enemy("borer", w.p_pos + Vector2(400, 0))
	var hp := w.p_hp
	var warned := 0.0
	for k in 240:
		w.org = {}
		w.step(DT, Vector2.ZERO)
		if w.e_phase[0] == World.BORE_WARN:
			warned += DT
		if w.p_hp < hp:
			break
	check(warned > 0.7, "a warning first: %.2f s" % warned)
	check(w.p_hp < hp, "then it hurts")
	check_eq(w.e_team[0], 0, "and it is up")
	check(w.e_stun[0] > 0.5, "dizzy: your turn")
	check_eq(w.death_cause, "")


func test_borer_misses_who_walks_away() -> void:
	for turn in [0.0, 0.5, PI / 2.0, PI]:
		var w := _world(3)
		w._add_enemy("borer", w.p_pos + Vector2(300, 0))
		var hp := w.p_hp
		var dir := Vector2.LEFT
		var up := false
		for k in 400:
			w.org = {}
			if w.e_phase[0] == World.BORE_WARN:
				dir = Vector2.LEFT.rotated(turn)
			w.step(DT, dir)
			if w.e_team[0] == 0:
				up = true
				break
		check(up, "it came up")
		check(w.p_hp >= hp, "walking on is enough (turn %.1f)" % turn)


func test_borer_digs_in_again() -> void:
	var w := _world(3)
	w._add_enemy("borer", w.p_pos + Vector2(500, 0))
	w.e_phase[0] = World.BORE_UP
	w.e_team[0] = 0
	w.e_timer[0] = 0.5
	_run(w, 1.2)
	check_eq(w.e_phase[0], World.BORE_UNDER)
	check_eq(w.e_team[0], World.TEAM_HIDDEN)


func test_mimic_waits_then_bites_and_pays_the_pickup() -> void:
	var w := _world(4)
	w._add_enemy("mimic", w.p_pos + Vector2(300, 0))
	w.step(DT, Vector2.ZERO)
	check_eq(w.query(w.e_pos[0], 60.0).size(), 0, "a pickup is no target")
	check_eq(_seen(w, "germ_seen"), 0, "and no name card gives it away")
	var d0 := w.e_pos[0].distance_to(w.p_pos)
	_run(w, 8.0)
	check(w.e_pos[0].distance_to(w.p_pos) < d0 - 60.0, "it shuffles closer")
	check_eq(w.e_team[0], World.TEAM_HIDDEN)
	w.p_pos = w.e_pos[0] + Vector2(90, 0)
	w.step(DT, Vector2.ZERO)
	check_eq(w.e_phase[0], World.MIMIC_WAKE, "step close: teeth")
	check_eq(w.e_team[0], 0)
	check_eq(_seen(w, "mimic_wake"), 1)
	var hp := w.p_hp
	_run(w, 1.0)
	check(w.p_hp < hp, "stand there and it bites")
	check(_seen(w, "germ_seen") == 1, "now it is introduced")
	var kind := w.mimic_kind(0)
	w.i_pos.clear()
	w.i_kind.clear()
	w.bal.pickups["chances"] = {}
	_kill(w, "mimic")
	check_eq(w.i_kind.size(), 1, "the real pickup")
	check_eq(int(w.i_kind[0]), kind, "the one it looked like")


func test_mimic_misses_who_steps_back() -> void:
	var w := _world(4)
	w._add_enemy("mimic", w.p_pos + Vector2(100, 0))
	var hp := w.p_hp
	w.step(DT, Vector2.ZERO)
	check_eq(w.e_phase[0], World.MIMIC_WAKE)
	for k in 40:
		w.org = {}
		w.step(DT, Vector2.UP)
		if w.e_phase[0] == World.MIMIC_REST:
			break
	check(w.p_hp >= hp, "sideways and it misses")


func test_hoarder_eats_swells_and_pays_back_more() -> void:
	var w := _world(1)
	w._add_enemy("hoarder", w.p_pos + Vector2(500, 0))
	for k in 6:
		w._drop_gem(w.p_pos + Vector2(420 + 12 * k, 40), 2.0)
	var r0 := w.e_rad[0]
	_run(w, 3.0)
	check(w.e_adir[0].x >= 8.0, "it ate %.0f XP" % w.e_adir[0].x)
	check(w.e_rad[0] > r0 * 1.15, "and swelled")
	check(w.g_pos.size() <= 2)
	var held := w.e_adir[0].x
	w.g_pos.clear(); w.g_val.clear(); w.g_pull.clear(); w.g_born.clear()
	_kill(w, "hoarder")
	var back := 0.0
	for v in w.g_val:
		back += v
	check(back > held * 1.5, "all of it and more: %.1f for %.1f" % [back, held])
	check_eq(w.c_pos.size(), 1, "and its chest")


func test_hoarder_runs_from_you_and_never_hurts() -> void:
	var w := _world(1)
	w._add_enemy("hoarder", w.p_pos + Vector2(120, 0))
	var hp := w.p_hp
	_run(w, 1.5)
	check(w.e_pos[0].distance_to(w.p_pos) > 200.0, "off it goes")
	w.p_pos = w.e_pos[0]
	_run(w, 0.3)
	check(w.p_hp >= hp)


func test_hoarder_gets_away_in_the_end() -> void:
	var w := _world(1)
	w._add_enemy("hoarder", w.p_pos + Vector2(350, 0))
	_run(w, float(w.enemy_defs[w.enemy_idx.hoarder].stay_s) + 2.0)
	check_eq(_count(w, "hoarder"), 0)
	check_eq(w.hoarders_lost, 1)
	check_eq(w.kills, 0, "nobody caught it")
	check_eq(w.c_pos.size(), 0)


func test_blinker_shows_where_then_appears_there() -> void:
	for flee in [false, true]:
		var w := _world(2)
		w._add_enemy("brute", w.p_pos + Vector2(400, 0), true)
		w.e_affix[0] = World.AFFIX_IDS.find("blink")
		w.e_atimer[0] = 0.0
		w.step(DT, Vector2.ZERO)
		check_eq(w.e_aphase[0], 1, "winds up")
		var to := w.e_adir[0]
		check(to.distance_to(w.p_pos) < 100.0, "beside you")
		var hp := w.p_hp
		for k in 40:
			w.org = {}
			w.step(DT, (w.p_pos - to).normalized() if flee else Vector2.ZERO)
			if w.e_aphase[0] == 2:
				break
		check(w.e_pos[0].distance_to(to) < 30.0, "there it is")
		check_eq(w.p_hp >= hp, flee, "off the ring in time = no hit")


func test_a_blinker_never_has_a_second_windup() -> void:
	var w := _world(3)  # the Gut: twin powers
	var seen := false
	for k in 120:
		w._add_enemy("grunt", w.p_pos + Vector2(600, k * 5), true)
		var i := w.e_pos.size() - 1
		seen = seen or w.affix_id(i) == "blink"
		check(not ["charge", "volley", "blink"].has(w.affix2_id(i)), "the windup power is the first one, got %s + %s" % [w.affix_id(i), w.affix2_id(i)])
	check(seen, "Blinkers do come")


func test_a_gumball_that_catches_a_hoarder_still_pays() -> void:
	var w := _world(1)
	w._add_enemy("hoarder", w.p_pos + Vector2(200, 0))
	w.e_adir[0] = Vector2(10, 0)
	w.set_items(w.data.items, ["gumball"], 3)
	w.items._stick(w, 0, Vector2(20, 0), 20.0)
	w._process_dead()
	check_eq(w.c_pos.size(), 1, "its chest")
	check(w.g_pos.size() >= 4, "and the gems it ate")


func test_batch_two_joins_where_the_plan_says() -> void:
	var d := data().duplicate(true)
	GameData.apply_overhaul(d, true)
	var first := {}
	for k in d.stages.stages.size():
		for g in d.stages.stages[k].get("germs", []):
			if not first.has(g.enemy):
				first[g.enemy] = k + 1
	check_eq(first.get("borer"), 4, "the Gut")
	check_eq(first.get("mimic"), 5, "the Brain")
	check_eq(first.get("hoarder"), 2, "from Stage 2")
	check(not GameData.apply_stage(d, 1).waves.elites.affixes.has("blink"))
	check(GameData.apply_stage(d, 2).waves.elites.affixes.has("blink"))
	for g in d.stages.relapse.germs:
		first.erase(g.enemy)
	check(first.is_empty(), "every Relapse has all of them")


func test_the_landing_and_the_win_reach_under_the_floor() -> void:
	var w := _world(3)
	w._add_enemy("borer", w.p_pos + Vector2(300, 0))
	w._add_enemy("mimic", w.p_pos + Vector2(-300, 0))
	w.boss_arrive_at = w.p_pos + Vector2(0, -300)
	w.boss_arrive_t = DT * 0.5
	w._update_boss_arrival(DT)
	w._process_dead()
	check_eq(_count(w, "borer") + _count(w, "mimic"), 0, "her landing clears them too")
	check_eq(w.i_pos.size(), 0, "and pays no pickup")
