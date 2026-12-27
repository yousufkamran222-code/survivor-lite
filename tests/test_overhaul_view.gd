extends TestCase
## Experimental overhaul (2026-12-20): view helpers that the unit tests can
## reach without a renderer.


func test_damage_numbers_are_compact() -> void:
	check_eq(DigitAtlas.compact(0), "0", "zero")
	check_eq(DigitAtlas.compact(9999), "9999", "four digits stay exact")
	check_eq(DigitAtlas.compact(10000), "10.0K", "ten thousand")
	check_eq(DigitAtlas.compact(26890), "26.9K", "one decimal under 100K")
	check_eq(DigitAtlas.compact(123456), "123K", "no decimal from 100K")
	check_eq(DigitAtlas.compact(3140000), "3.1M", "millions")
	for v in [5, 42, 9999, 10000, 26890, 123456, 999999, 3140000, 250000000]:
		for ch in DigitAtlas.compact(v):
			check(DigitAtlas.GLYPHS.contains(ch), "every glyph is baked: %s in %d" % [ch, v])


func test_overhaul_presentation_knobs_are_visual() -> void:
	var ov: Dictionary = data().balance.overhaul
	check(float(ov.get("germ_draw_scale", 1.0)) >= 1.0, "germs are never drawn smaller than their hit circle")
	check(float(ov.get("player_draw_scale", 1.0)) >= 1.0, "the player is never drawn smaller than its hit circle")


func test_key_names_follow_an_azerty_keyboard() -> void:
	var kit: Variant = load("res://scripts/ui/ui_kit.gd")
	var was: bool = kit.azerty
	kit.azerty = false
	check_eq(kit.key_text("WASD or arrow keys to move"), "WASD or arrow keys to move")
	kit.azerty = true
	check_eq(kit.key_text("WASD or arrow keys to move"), "ZQSD or arrow keys to move")
	check_eq(["W", "A", "S", "D", "Q", "E"].map(func(k: String) -> String: return kit.key_name(k)), ["Z", "Q", "S", "D", "A", "E"])
	kit.azerty = was


func test_every_stage_floor_has_its_landmarks() -> void:
	var d := GameData.load_all()
	for st in d.stages.stages:
		var key := str(st.get("floor_tex", ""))
		var tex: Texture2D = load("res://assets/processed/overhaul/land_%s.png" % key)
		check(tex != null, "%s has a landmark sheet (tools/build_landmarks.py)" % st.id)
		if tex != null:
			check_eq(Vector2i(tex.get_size()), Vector2i(1024, 512), "%s: 4x2 cells of 256 px" % st.id)
		check(d.balance.overhaul.landmarks.gain.has(key), "%s has a brightness" % key)


func test_numbers_grow_with_the_strength_of_the_hit() -> void:
	var v: Variant = load("res://scripts/game/world_view.gd")
	check_near(v.num_power(20, 20, false, false), 0.0, 0.001, "a usual hit is small")
	check(v.num_power(80, 20, false, false) > 0.4, "four usual hits at once stand out")
	check_near(v.num_power(400, 20, false, false), 1.0, 0.001, "twenty is huge")
	check_near(v.num_power(4000, 200, false, false), v.num_power(400, 20, false, false), 0.001, "the same late in a run")
	check(v.num_power(20, 20, true, false) > 0.6, "a crit always stands out")
	check(v.num_power(20, 20, false, true) > 0.1, "a boss hit is never the smallest")
	var j: Dictionary = GameData.load_all().balance.overhaul.presentation.juice
	check(bool(j.num_strength) and float(j.num_small_scale) >= 1.0, "usual hits keep a readable size (his rule: every hit shows)")


## B-028: under steady fire a boss's number used to live on, hop by hop, until it
## floated far from her. Every number must appear, and stay, by the hits.
func test_boss_numbers_stay_where_she_is_hit() -> void:
	var d := GameData.load_all()
	GameData.apply_overhaul(d, true)
	var sd := GameData.apply_stage(d, 4)
	var w := World.new(sd, 7)
	w._add_enemy("boss", Vector2(400, 0))
	w.boss_index = 0
	var v: Variant = load("res://scripts/game/world_view.gd").new()
	v.setup(sd)
	v.set_world(w)
	seed(5)
	var far := 0.0
	var newest := 0.0
	var made := 0
	var last: Variant = null
	for i in 300:  # 5 s: a hit every 0.1 s from her left while she walks away
		w.e_pos[0] += Vector2(2, 0)
		if i % 6 == 0:
			v._on_hit({"type": "hit", "pos": w.e_pos[0], "amount": 40.0, "uid": w.e_uid[0], "frac": 0.01, "dir": Vector2.RIGHT, "big": true}, 100)
			var hit: Vector2 = v.boss_hit_spot(w.e_pos[0], Vector2.RIGHT, w.e_rad[0])
			var f: Dictionary = v._num_by_uid[w.e_uid[0]]
			newest = maxf(newest, f.pos.distance_to(hit))
			if not is_same(f, last):
				made += 1
				last = f
		for f in v.fx:
			if f.kind == "num":
				far = maxf(far, f.pos.distance_to(w.e_pos[0]))
		v._process_view(1.0 / 60.0)
	check(newest < 90.0, "a hit's number shows where it landed (%d px off)" % newest)
	check(far < w.e_rad[0] + 260.0, "no number drifts away from her (%d px)" % far)
	check(made >= 5, "steady fire makes new numbers (%d)" % made)
	check(v.boss_hit_spot(Vector2.ZERO, Vector2.RIGHT, 80.0).x < -80.0, "on the side the shot came from")
	v.free()
