extends TestCase
## Virulence curveballs (crazygamesv3 W6; difficulty.json "curveballs"): from
## V4 each level adds one new rule and they stack. Overhaul builds only
## (GameData.apply_overhaul sets difficulty.curveballs_on).


func _d(mode: String = "classic", overhaul: bool = true) -> Dictionary:
	var d := data().duplicate(true)
	GameData.apply_overhaul(d, overhaul)
	return GameData.apply_mode(d, mode)


## A V1 world with only the given curveballs on.
func _w(ids: Array, seed_value: int = 1) -> World:
	var d := GameData.apply_virulence(_d(), 1)
	var cb := {}
	for id in ids:
		cb[id] = data().difficulty.curveballs[id].duplicate(true)
	d.balance["curveballs"] = cb
	return World.new(d, seed_value)


func test_none_below_v4_and_all_seven_stack_at_v10() -> void:
	for lv in [1, 2, 3]:
		check(GameData.apply_virulence(_d(), lv).balance.get("curveballs", {}).is_empty(), "V%d has none" % lv)
	check_eq(GameData.apply_virulence(_d(), 4).balance.curveballs.keys(), ["fragments"])
	check_eq(GameData.apply_virulence(_d(), 10).balance.curveballs.size(), 7)
	check_eq(GameData.curveballs_at(data(), 10, "classic").size(), 7)
	for id in GameData.curveballs_at(data(), 10, "classic"):
		check(id in World.CURVEBALLS, id)


func test_off_without_the_overhaul() -> void:
	var off := GameData.apply_virulence(_d("classic", false), 10)
	check(not off.balance.has("curveballs"), "no curveballs outside the overhaul")
	check_near(float(off.balance.difficulty.damage_taken_mult), float(GameData.apply_virulence(GameData.apply_mode(data(), "classic"), 10).balance.difficulty.damage_taken_mult), 0.0001, "ramp unchanged")


func test_curveball_damage_offset_only_eases_the_ramp() -> void:
	var d := data().duplicate(true)
	GameData.apply_overhaul(d, true)
	var on := float(GameData.apply_virulence(GameData.apply_mode(d, "classic"), 10).balance.difficulty.damage_taken_mult)
	d.difficulty["curveballs_on"] = false
	var off := float(GameData.apply_virulence(GameData.apply_mode(d, "classic"), 10).balance.difficulty.damage_taken_mult)
	check(on <= off + 0.0001, "the offset never adds damage")


func test_fragments_burst_into_tiny_germs_without_xp() -> void:
	var w := _w(["fragments"])
	w._cb_frag["chance"] = 1.0
	w._add_enemy("grunt", Vector2(300, 0))
	w._damage(0, 1000.0, Vector2.ZERO, false)
	w._process_dead()
	check_eq(w.e_pos.size(), 2, "two fragments")
	var gems := w.g_pos.size()
	for i in w.e_pos.size():
		check_eq(w.enemy_defs[w.e_type[i]].id, "swarm")
		check(w.e_cb[i] & World.CB_FRAG != 0, "flagged")
	w._damage(0, 1000.0, Vector2.ZERO, false)
	w._process_dead()
	check_eq(w.e_pos.size(), 1, "fragments never fragment again")
	check_eq(w.g_pos.size(), gems, "fragments drop no XP")


func test_big_germs_and_elites_do_not_fragment() -> void:
	var w := _w(["fragments"])
	w._cb_frag["chance"] = 1.0
	w._add_enemy("brute", Vector2(300, 0))
	w._add_enemy("grunt", Vector2(-300, 0), true)
	w._damage(0, 1.0e4, Vector2.ZERO, false)
	w._damage(1, 1.0e4, Vector2.ZERO, false)
	w._process_dead()
	check_eq(w.hostile_count(), 0)


func test_shield_blocks_the_first_hit_only() -> void:
	var w := _w(["shielded"])
	w._cb_shield["chance"] = 1.0
	w._add_enemy("brute", Vector2(300, 0))
	check(w.e_cb[0] & World.CB_SHIELD != 0, "spawned shielded")
	var hp := w.e_hp[0]
	w._damage(0, 10.0, Vector2.ZERO, false)
	check_near(w.e_hp[0], hp, 0.001, "bubble took the hit")
	check_eq(w.shields_popped, 1)
	w._damage(0, 10.0, Vector2.ZERO, false)
	check_near(w.e_hp[0], hp - 10.0, 0.001, "second hit lands")


func test_elites_and_bosses_never_shielded() -> void:
	var w := _w(["shielded"])
	w._cb_shield["chance"] = 1.0
	w._add_enemy("grunt", Vector2(300, 0), true)
	w._add_enemy("boss", Vector2(-300, 0))
	check_eq(w.e_cb[0] & World.CB_SHIELD, 0)
	check_eq(w.e_cb[1] & World.CB_SHIELD, 0)


func test_twin_affixes_are_two_and_never_two_windups() -> void:
	var w := _w(["twin"], 7)
	for k in 40:
		w._add_enemy("grunt", Vector2(300 + k, 0), true)
	for i in w.e_pos.size():
		var a1 := w.affix_id(i)
		var a2 := w.affix2_id(i)
		check(a2 != "" and a1 != a2, "two different affixes")
		check(not (a2 in ["charge", "volley"]), "the windup affix is always in slot 0")
	w.step(1.0 / 30.0, Vector2.ZERO)  # both run without errors


func test_regrowth_heals_only_after_a_quiet_spell() -> void:
	var w := _w(["regrowth"])
	w.cheat_god = true
	w.cheat_no_spawn = true
	w._add_enemy("brute", Vector2(1500, 0))
	w._damage(0, 40.0, Vector2.ZERO, false)
	var hp := w.e_hp[0]
	for k in 30:  # 1 s
		w.step(1.0 / 30.0, Vector2.ZERO)
	check_near(w.e_hp[0], hp, 0.001, "no healing right after a hit")
	for k in 120:  # 4 more s
		w.step(1.0 / 30.0, Vector2.ZERO)
	check(w.e_hp[0] > hp + 1.0, "heals once left alone")
	check(w.e_hp[0] <= w.e_maxhp[0], "never above max")


func test_commander_speeds_and_armours_nearby_germs() -> void:
	var w := _w(["commander"])
	w.cheat_god = true
	w.cheat_no_spawn = true
	w._add_enemy("grunt", Vector2(1500, 0), true)
	w._add_enemy("grunt", Vector2(1560, 0))
	w._add_enemy("grunt", Vector2(-1500, 0))
	w.step(1.0 / 30.0, Vector2.ZERO)
	check(w.e_cb[1] & World.CB_CMD != 0, "near the elite")
	check_eq(w.e_cb[2] & World.CB_CMD, 0, "far away")
	var hp1 := w.e_hp[1]
	var hp2 := w.e_hp[2]
	w._damage(1, 5.0, Vector2.ZERO, false)
	w._damage(2, 5.0, Vector2.ZERO, false)
	check_near(hp1 - w.e_hp[1], 5.0 * (1.0 - float(w._cb_cmd.armor)), 0.001, "armoured")
	check_near(hp2 - w.e_hp[2], 5.0, 0.001)


func test_resistance_adapts_to_the_top_weapon() -> void:
	var w := _w(["resistance"])
	var c: Dictionary = w._cb_resist
	var wid: String = w.wstats.keys()[0]
	for k in 10:
		w.damage_by[wid] = float(w.damage_by.get(wid, 0.0)) + 100.0
		w._update_resist(float(c.check_s))
	check_near(float(w.resist[wid]), float(c.max), 0.0001, "capped")
	check_eq(w.resist_top, wid)
	w._add_enemy("brute", Vector2(300, 0))
	var hp := w.e_hp[0]
	w._src = wid
	w._damage(0, 10.0, Vector2.ZERO, false)
	check_near(hp - w.e_hp[0], 10.0 * (1.0 - float(c.max)), 0.001)
	w._src = "other"
	# Another weapon takes over: the first one's resistance wears off.
	w.wstats["_test_weapon"] = {}
	for k in 10:
		w.damage_by["_test_weapon"] = float(w.damage_by.get("_test_weapon", 0.0)) + 100.0
		w._update_resist(float(c.check_s))
	check(not w.resist.has(wid), "worn off")
	check_eq(w.resist_top, "_test_weapon")


func test_daughter_cell_splits_once_at_half_hp() -> void:
	var w := _w(["daughter"])
	w.cheat_god = true
	w.cheat_no_spawn = true
	w._add_enemy("boss", Vector2(600, 0))
	w.step(1.0 / 30.0, Vector2.ZERO)
	check_eq(w.e_pos.size(), 1)
	w.e_hp[0] = w.e_maxhp[0] * 0.45
	w.step(1.0 / 30.0, Vector2.ZERO)
	w.step(1.0 / 30.0, Vector2.ZERO)
	var daughters := 0
	for i in w.e_pos.size():
		if w.e_cb[i] & World.CB_DAUGHTER:
			daughters += 1
			check_eq(w.e_elite[i], 1, "an elite")
			check(w.e_maxhp[i] >= w.e_maxhp[0] * 0.39, "a real share of the mother's HP")
			check_eq(w.affix_id(i), str(w._cb_daughter.affix))
	check_eq(daughters, 1, "exactly one")


func test_v10_runs_are_deterministic() -> void:
	var d := GameData.apply_virulence(_d(), 10)
	d.balance["start_weapon"] = "nova"  # hits many germs at once (shields pop)
	var a := World.new(d, 42)
	var b := World.new(d, 42)
	for w in [a, b]:
		w.emit_events = false
		w.cheat_god = true
		for k in 30 * 90:
			w.step(1.0 / 30.0, Vector2(cos(k * 0.01), sin(k * 0.013)))
			if w.state == "levelup":
				w.choose_upgrade(w.offers[0])
	check_eq(a.kills, b.kills)
	check_eq(a.e_pos.size(), b.e_pos.size())
	check_eq(a.e_hp, b.e_hp)
	check_eq(a.e_cb, b.e_cb)
	check_eq(a.shields_popped, b.shields_popped)
	check(a.e_pos.size() > 0, "germs spawned")
