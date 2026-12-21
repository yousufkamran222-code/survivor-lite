extends TestCase
## Experimental overhaul (2026-12-20): gameplay knobs.


func _dish(on: bool) -> Dictionary:
	var d := data().duplicate(true)
	GameData.apply_overhaul(d, on)
	return GameData.apply_mode(d, "infection")


func test_dish_budget_base_scales_spawns() -> void:
	var plain := World.new(_dish(false), 5)
	plain.emit_events = false
	var ov := World.new(_dish(true), 5)
	ov.emit_events = false
	plain.step(1.0 / 60.0, Vector2.ZERO)
	ov.step(1.0 / 60.0, Vector2.ZERO)
	check_near(float(plain.bal.territory.get("budget_base", 1.0)), 1.0, 0.001, "other builds: unchanged spawn budget in the dish")
	var base := float(ov.bal.territory.get("budget_base", 1.0))
	check(base > 1.0, "the overhaul's Disinfection has a bigger crowd")
	# Both start on the same home land, so the land pressure part is the same.
	check_near(ov.director.budget_mult / plain.director.budget_mult, base, 0.001, "budget_base multiplies the spawn budget")


func test_dish_budget_base_fades_with_virulence() -> void:
	var d := _dish(true)
	var until := int(d.balance.territory.get("budget_base_until_v", 0))
	check(until > 1, "the overhaul fades the bigger crowd out by Virulence")
	var base := float(d.balance.territory.budget_base)
	var w1 := World.new(GameData.apply_virulence(d, 1), 5)
	check_near(w1.dish_budget_base(), base, 0.001, "V1: the whole boost")
	var wu := World.new(GameData.apply_virulence(d, until), 5)
	check_near(wu.dish_budget_base(), 1.0, 0.001, "none from V%d" % until)
	var w2 := World.new(GameData.apply_virulence(d, 2), 5)
	check(w2.dish_budget_base() < base and w2.dish_budget_base() > 1.0, "V2: part of it")
