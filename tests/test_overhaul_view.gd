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
