extends TestCase
## Phagocytosis (balance.devour): the overhaul's signature dash.

const DT := 1.0 / 60.0


func _world(on: bool) -> World:
	var d := GameData.load_all()
	if on:
		GameData.apply_overhaul(d, true)
	var w := World.new(GameData.apply_mode(d, "classic"), 5)
	w.p_move = Vector2.RIGHT
	return w


func _dash_through(w: World) -> void:
	w._rebuild_grid()
	check(w.dash())
	while w.p_dash_t > 0.0:
		w._rebuild_grid()
		w._update_player(DT, Vector2.RIGHT)


func test_off_outside_the_overhaul() -> void:
	var w := _world(false)
	w._add_enemy("grunt", w.p_pos + Vector2(70, 0))
	_dash_through(w)
	check_eq(w.devoured, 0)


func test_swallows_small_germs_whatever_their_hp() -> void:
	var w := _world(true)
	w._add_enemy("grunt", w.p_pos + Vector2(70, 0))
	w._add_enemy("swarm", w.p_pos + Vector2(110, 6))
	w.e_hp[0] = 1.0e4  # late-game HP: still swallowed whole
	_dash_through(w)
	check_eq(w.devoured, 2)
	check(w.e_hp[0] <= 0.0 and w.e_hp[1] <= 0.0)


func test_big_germs_and_elites_are_too_large() -> void:
	var w := _world(true)
	w._add_enemy("brute", w.p_pos + Vector2(70, 0))
	w._add_enemy("grunt", w.p_pos + Vector2(120, 0))
	w.e_elite[1] = 1
	_dash_through(w)
	check_eq(w.devoured, 0)


func test_heals_and_recharges_up_to_a_cap_per_dash() -> void:
	var w := _world(true)
	for k in 30:
		w._add_enemy("swarm", w.p_pos + Vector2(30 + k * 4, 0))
	w.p_hp = 20.0
	_dash_through(w)
	var dv: Dictionary = w.bal.devour
	check(w.devoured >= 15, "a whole line goes down")
	check(absf(w.p_hp - (20.0 + float(dv.max_heal))) < 0.5, "heal capped per dash")
	check(w.p_dash_cd <= w.dash_cooldown() - float(dv.max_recharge) + 0.2, "the meal brings the dash back sooner")
