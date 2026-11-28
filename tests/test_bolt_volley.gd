extends TestCase
## Pulse Bolt volleys (balance.bolt_volley): the bolts leave one after another
## from the two pods beside the cell, left and right in turn, not all at once
## from its centre.

const DT := 1.0 / 60.0


func test_volley_leaves_the_pods_in_turn() -> void:
	var w := World.new(GameData.apply_mode(data(), "classic"), 3)
	w.emit_events = false
	w.owned["bolt"] = 3  # 2 bolts
	w._recompute_stats()
	w.cooldowns["bolt"] = 0.0
	w._add_enemy("brute", w.p_pos + Vector2(300, 0))
	var n := int(w.wstats.bolt.count)
	check(n >= 2, "test needs a volley")
	w._update_weapons(DT)
	check_eq(w.b_pos.size(), 1, "only the first bolt leaves at once")
	check(w.b_pos[0].distance_to(w.p_pos) > 10.0, "it leaves a pod, not the cell's centre")
	check(w.b_pos[0].is_equal_approx(w.bolt_pod(0)), "the left pod first")
	for k in 12:
		w._update_weapons(DT)
	check_eq(w.b_pos.size() >= n, true, "the rest follow")
	check(w.b_pos[1].distance_to(w.bolt_pod(1)) < w.b_pos[1].distance_to(w.bolt_pod(0)) + 60.0, "then the right pod")


func test_bolts_still_reach_the_target() -> void:
	var w := World.new(GameData.apply_mode(data(), "classic"), 4)
	w.emit_events = false
	w._add_enemy("grunt", w.p_pos + Vector2(250, 40))
	var hp := w.e_hp[0]
	for k in 90:
		w._rebuild_grid()
		w._update_weapons(DT)
		w._update_bullets(DT)
		w._process_dead()
	check(w.e_pos.size() == 0 or w.e_hp[0] < hp, "a lone germ in range gets hit")
