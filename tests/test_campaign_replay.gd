extends TestCase
## Experimental overhaul round 2: stage stars (Campaign) and Relapse stages.


func _ov() -> Dictionary:
	var d := data().duplicate(true)
	GameData.apply_overhaul(d, true)
	return d


func test_relapse_stages_follow_the_organs() -> void:
	var d := _ov()
	var base: Array = d.stages.stages
	var all := GameData.stage_list(d)
	check_eq(all.size(), base.size() * 2, "each organ comes back as a Relapse")
	check(all.size() <= Profile.MAX_VIRULENCE, "stage progress still fits Classic's Virulence levels")
	var last_brain := GameData.apply_stage(d, base.size() - 1)
	var r0 := GameData.apply_stage(d, base.size())
	check(bool(GameData.stage_def(d, base.size()).relapse), "stage 6 is a Relapse")
	check(float(r0.balance.difficulty.get("enemy_hp_mult", 1.0)) > float(last_brain.balance.difficulty.get("enemy_hp_mult", 1.0)), "the first Relapse is tougher than the Brain")
	check_near(float(r0.balance.economy.mode_gold_mult), float(GameData.apply_stage(d, 0).balance.economy.mode_gold_mult) * float(d.stages.relapse.gold_mult), 0.001, "Relapse pays more gold")
	check_eq(GameData.stage_weapons(d, all.size(), []).size(), GameData.stage_weapons(d, base.size(), []).size(), "Relapses unlock no weapons")
	check(GameData.validate(d).is_empty(), "still validates")


func test_stars_are_earned_once_and_pay_gold() -> void:
	var d := _ov()
	var p := Profile.new()
	var run := {"won": true, "hp_frac": 0.8, "boss_fight_s": 12.0}
	var r := Campaign.record(p, d, 1, run)
	check_eq(r.new.size(), 3, "a perfect clear earns all three")
	check_eq(int(r.gold), 3 * Campaign.star_gold(d, 1), "each new star pays")
	check_eq(Campaign.count(p, str(GameData.stage_def(d, 1).id)), 3, "stored")
	var again := Campaign.record(p, d, 1, run)
	check(again.new.is_empty() and int(again.gold) == 0, "stars pay only the first time")
	var lost := Campaign.record(p, d, 2, {"won": false, "hp_frac": 1.0, "boss_fight_s": 5.0})
	check(lost.new.is_empty(), "a loss earns no stars")
	var slow := Campaign.met(d, {"won": true, "hp_frac": 0.2, "boss_fight_s": 90.0})
	check(slow[0] and not slow[1] and not slow[2], "a scraped clear is one star")
	check(Campaign.star_gold(d, 5) > Campaign.star_gold(d, 0), "a Relapse star pays more than its organ's")


func test_world_times_the_boss_fight() -> void:
	var w := World.new(GameData.apply_stage(_ov(), 0), 2)
	w.emit_events = false
	w.bal.debug["invincible"] = true
	w.time = float(GameData.stage_def(_ov(), 0).boss_s) - 0.5
	for n in 120:
		w.step(1.0 / 60.0, Vector2.ZERO)
		if w.state == "levelup":
			w.choose_upgrade(w.offers[0])
	check(w.boss_spawn_t > 0.0, "her arrival is timed")
	check(w.boss_index >= 0, "she is here")
	w.e_hp[w.boss_index] = 1.0
	w._damage(w.boss_index, 999999.0, Vector2.ZERO)
	for n in 5:
		w.step(1.0 / 60.0, Vector2.ZERO)
	check(w.boss_kill_t >= w.boss_spawn_t, "and her death")
