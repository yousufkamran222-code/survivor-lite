extends TestCase
## Every elite's dash in the campaign and Today's Strain (World _elite_rush,
## stages.json waves_overrides.elites.rush).

const DT := 1.0 / 30.0


func _world(k: int = 0, overhaul: bool = true) -> World:
	var d := data().duplicate(true)
	GameData.apply_overhaul(d, overhaul)
	var w := World.new(GameData.apply_stage(d, k) if overhaul else GameData.apply_mode(d, "classic"), 5)
	w.bal.debug["invincible"] = false
	w.cheat_no_spawn = true
	w.wstats.clear()
	return w


## One plain elite `off` away, its dash ready.
func _elite(w: World, off: Vector2, affix: String = "") -> int:
	w._add_enemy("grunt", w.p_pos + off, true)
	var i := w.e_pos.size() - 1
	w.e_affix[i] = maxi(World.AFFIX_IDS.find(affix), 0)
	w.e_affix2[i] = World.AFFIX_NONE
	return i


func _until(w: World, i: int, ph: int, move: Vector2 = Vector2.ZERO, max_s: float = 6.0) -> bool:
	for k in int(max_s / DT):
		if w.rush_phase(i) == ph:
			return true
		w.step(DT, move)
	return false


func test_it_aims_then_dashes_down_its_lane() -> void:
	var w := _world()
	var i := _elite(w, Vector2(300, 0))
	check(_until(w, i, World.RUSH_AIM), "it aims")
	var at := w.e_pos[i]
	w.step(DT, Vector2.ZERO)
	w.step(DT, Vector2.ZERO)
	check(w.e_pos[i].distance_to(at) < 12.0, "standing still while it aims")
	check(_until(w, i, World.RUSH_GO), "then goes")
	var hp := w.p_hp
	at = w.e_pos[i]
	for k in 11:
		w.step(DT, Vector2.ZERO)
	check(w.e_pos[i].distance_to(at) > 250.0, "a long way, fast")
	check(w.p_hp < hp, "standing in the lane hurts")


func test_a_dodged_dash_leaves_it_out_of_breath() -> void:
	var w := _world()
	var i := _elite(w, Vector2(300, 0))
	_until(w, i, World.RUSH_GO)
	w.p_pos += Vector2(0, 200)  # out of the lane
	var hp := w.p_hp
	check(_until(w, i, World.RUSH_TIRED), "every dash missed")
	check_near(w.p_hp, hp, 0.01)
	var e0 := w.e_hp[i]
	w._damage(i, 5.0, Vector2.ZERO)
	check_near(e0 - w.e_hp[i], 5.0 * float(w.rush_cfg.tired_dmg_mult), 0.01, "and it takes more damage")
	check(_until(w, i, World.RUSH_READY), "then it's back")


func test_no_rest_after_a_dash_that_hit() -> void:
	var w := _world()
	var i := _elite(w, Vector2(300, 0))
	_until(w, i, World.RUSH_GO)
	for k in int(3.0 / DT):
		w.step(DT, Vector2.ZERO)
		check(w.rush_phase(i) != World.RUSH_TIRED)
		if w.rush_phase(i) == World.RUSH_READY:
			break


func test_more_dashes_later_and_for_a_rammer() -> void:
	for row in [[0, "", 1], [2, "", 2], [7, "", 3], [2, "charge", 3]]:
		var w := _world(int(row[0]))
		w.p_max_hp = 1.0e6
		w.p_hp = 1.0e6
		var i := _elite(w, Vector2(250, 0), str(row[1]))
		var n := 0
		var last := 0
		for k in int(7.0 / DT):
			w.step(DT, Vector2.ZERO)
			var ph := w.rush_phase(i)
			n += 1 if ph == World.RUSH_GO and last != World.RUSH_GO else 0
			if n > 0 and ph == World.RUSH_READY:
				break
			last = ph
		check_eq(n, int(row[2]), "stage %d %s" % [int(row[0]) + 1, row[1]])


func test_never_on_top_of_another_windup_and_forgotten_when_it_dies() -> void:
	var w := _world(3)
	w.p_max_hp = 1.0e6
	w.p_hp = 1.0e6
	var i := _elite(w, Vector2(250, 0), "volley")
	for k in int(12.0 / DT):
		w.step(DT, Vector2.ZERO)
		check(not (w.e_aphase[i] != 0 and w.rush_phase(i) != World.RUSH_READY), "one windup at a time")
	w._damage(i, 1.0e6, Vector2.ZERO)
	w._process_dead()
	check(w._rush.is_empty())


func test_other_builds_and_modes_have_no_dash() -> void:
	var w := _world(0, false)
	check(w.rush_cfg.is_empty())
	_elite(w, Vector2(250, 0))
	for k in 90:
		w.step(DT, Vector2.ZERO)
	check(w._rush.is_empty())
