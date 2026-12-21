extends TestCase
## Experimental overhaul (2026-12-21): the stage campaign (data/stages.json,
## GameData.apply_stage, balance.boss_kill_wins, outbreak.auto).


func _ov() -> Dictionary:
	var d := data().duplicate(true)
	GameData.apply_overhaul(d, true)
	return d


func test_campaign_only_with_the_overhaul() -> void:
	var d := data().duplicate(true)
	GameData.apply_overhaul(d, false)
	check(not GameData.campaign_on(d), "other builds keep modes + Virulence")
	check(GameData.campaign_on(_ov()), "the overhaul plays the campaign")


func test_stages_ramp_up() -> void:
	var d := _ov()
	var n := GameData.stage_list(d).size()
	check(n >= 3, "a campaign of several stages")
	var prev_hp := 0.0
	for k in n:
		var sd := GameData.apply_stage(d, k)
		check_eq(int(sd.balance.stage), k, "stage index recorded")
		check(bool(sd.balance.boss_kill_wins), "the boss ends each stage")
		check(bool(sd.balance.outbreak.auto), "the Surge fires itself")
		var hp := float(sd.balance.difficulty.get("enemy_hp_mult", 1.0))
		check(hp >= prev_hp, "germs never get weaker stage to stage")
		prev_hp = hp
		var st := GameData.stage_def(d, k)
		for id in st.get("curveballs", []):
			check(sd.balance.get("curveballs", {}).has(id), "stage rule %s is on" % id)
		var boss_t := -1.0
		for ev in sd.waves.events:
			if str(ev.enemy) == "boss":
				boss_t = float(ev.t)
		check_near(boss_t, float(st.get("boss_s", boss_t)), 0.01, "boss arrives on the stage's schedule")
	check(GameData.validate(d).is_empty(), "stages validate: %s" % str(GameData.validate(d)))


func test_stage_weapons_unlock_by_clears() -> void:
	var d := _ov()
	var base: Array = d.stages.base_weapons
	check_eq(GameData.stage_weapons(d, 0, []).size(), base.size(), "a new player has the base weapons")
	var w1 := str(GameData.stage_def(d, 0).get("unlock_weapon", ""))
	check(w1 == "" or GameData.stage_weapons(d, 1, []).has(w1), "clearing stage 1 adds its weapon")
	check(GameData.stage_weapons(d, 0, ["ray"]).has("ray"), "a weapon bought before stays")


func test_killing_the_boss_clears_the_stage() -> void:
	var sd := GameData.apply_stage(_ov(), 0)
	var w := World.new(sd, 7)
	w.emit_events = false
	w.time = 60.0
	w._add_enemy("boss", w.p_pos + Vector2(400, 0))
	var bi := w.e_type.size() - 1
	w._damage(bi, w.e_hp[bi] + 1.0, Vector2.ZERO)
	for k in 200:
		w.step(1.0 / 60.0, Vector2.ZERO)
		if w.state != "playing":
			break
	check_eq(w.state, "won", "the stage is cleared shortly after the boss dies")
	check(w.time < 3600.0, "not by the clock")


func test_surge_fires_itself() -> void:
	var sd := GameData.apply_stage(_ov(), 0)
	var w := World.new(sd, 3)
	w.emit_events = false
	w.outbreak = 1.0
	w.step(1.0 / 60.0, Vector2.ZERO)
	check(w.outbreak_t > 0.0, "a full meter starts the Surge with no tap")
