extends TestCase
## Pulse Bolt (balance.bolt_rim): a volley's bolts all leave at once, in the
## 11-degree fan, from the cell's membrane rather than from inside the cell.


func test_bolts_start_at_the_membrane() -> void:
	var d := GameData.apply_mode(data(), "classic")
	var w := World.new(d, 3)
	w.emit_events = false
	w.owned["bolt"] = 3  # 2 bolts
	w._recompute_stats()
	w.cooldowns["bolt"] = 0.0
	w._add_enemy("brute", w.p_pos + Vector2(300, 0))
	w._update_weapons(1.0 / 60.0)
	check_eq(w.b_pos.size(), int(w.wstats.bolt.count), "the whole volley at once")
	for i in w.b_pos.size():
		check_near(w.b_pos[i].distance_to(w.p_pos), w.p_radius * float(d.balance.bolt_rim), 0.01, "on the rim")
		check(w.b_vel[i].normalized().dot((w.b_pos[i] - w.p_pos).normalized()) > 0.999, "flying straight out from there")
