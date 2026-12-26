extends TestCase
## crazygamesv3 W9: the overhaul's Lab rework (balance.overhaul.lab, merged by
## GameData.apply_overhaul): new numbers, Inflammation (replaces Feed, refunded),
## Recoil damage, Biofilm shockwave, Thick Skin ram, Second Wind Inflammation,
## the MUTATION rhythm and the Mother Cell Gene. Builds without the overhaul
## keep the old Lab.

const DT := 1.0 / 60.0


func _data() -> Dictionary:
	var d := GameData.load_all()
	GameData.apply_overhaul(d, true)
	return d


func _world(ids: Array, seed_value: int = 3) -> World:
	var d := GameData.apply_mode(_data(), "classic")
	var owned := {}
	for id in ids:
		owned[id] = Lab.max_level(Lab.find(d.lab, id))
	var w := World.new(d, seed_value, Progression.run_bonus(d, {}, owned))
	w.emit_events = false
	return w


func test_overhaul_lab_numbers() -> void:
	var cfg: Dictionary = _data().lab
	check_near(float(Lab.find(cfg, "tox_burst").effects.crit), 0.10)
	check_near(float(Lab.find(cfg, "tox_streak").effects.streak_dmg), 0.03)
	check_near(float(Lab.find(cfg, "tox_overkill").effects.overkill), 0.3334, 0.001, "Overkill: a third of the excess per level")
	check_near(float(Lab.find(cfg, "tox_arsenal").effects.arsenal), 0.04)
	check_near(float(Lab.find(cfg, "tox_overclock").effects.haste), 0.2)
	check_near(float(Lab.find(cfg, "tox_overclock").effects.max_hp_pct), -0.1)
	check_near(float(Lab.find(cfg, "tox_precision").effects.elite_damage), 0.25, 0.001, "Precision unchanged")
	check_near(float(Lab.find(cfg, "tox_lysis").effects.lysis), 0.10)
	check_near(float(Lab.find(cfg, "mem_last_stand").effects.last_stand), 0.20)
	check_near(float(Lab.find(cfg, "mem_clot").effects.clot), 0.20)
	check_near(float(Lab.find(cfg, "mem_biofilm").effects.shield), 15.0)
	check_near(float(Lab.find(cfg, "mem_second_wind").effects.second_wind), 0.4)
	check(Lab.find(cfg, "mem_feed").is_empty(), "Feed is replaced")
	check_eq(int(Lab.find(cfg, "mem_inflame").tier), 3)
	check(GameData.validate(_data()).is_empty(), "overhaul data validates: %s" % str(GameData.validate(_data())))


func test_plain_builds_keep_the_old_lab() -> void:
	var cfg: Dictionary = GameData.load_all().lab
	check_near(float(Lab.find(cfg, "tox_burst").effects.crit), 0.05)
	check(not Lab.find(cfg, "mem_feed").is_empty())
	check(Lab.find(cfg, "mem_inflame").is_empty())


func test_feed_refunded_on_load() -> void:
	var cfg: Dictionary = _data().lab
	var p := Profile.new()
	p.lab = {"mem_feed": 2, "mem_last_stand": 1}
	var back := p.migrate_lab(cfg, 1)
	check_eq(back, 5, "Feed Lv 2 cost 2 + 3")
	check(not p.lab.has("mem_feed"))
	check_eq(p.lab_level("mem_last_stand"), 1)


func test_inflammation_levels() -> void:
	var d := GameData.apply_mode(_data(), "classic")
	for lv in [1, 2, 3]:
		var w := World.new(d, 3, Progression.run_bonus(d, {}, {"mem_inflame": lv}))
		w.emit_events = false
		var base := w.skill_damage_mult()
		w._hurt(5.0, "grunt")
		check_near(w.inflame_mult, [0.4, 0.5, 0.6][lv - 1])
		check_near(w.inflame_t, [3.0, 4.0, 5.0][lv - 1])
		check_near(w.skill_damage_mult(), base * (1.0 + w.inflame_mult))
		for k in int(6.0 / DT):
			w.p_iframes = 99.0  # nothing else hurts us while it runs out
			w.step(DT, Vector2.ZERO)
		check_eq(w.inflame_t, 0.0, "it runs out")
		check_near(w.skill_damage_mult(), base)


func test_recoil_hurts() -> void:
	var w := _world(["mem_recoil"])
	w._add_enemy("brute", Vector2(60, 0))
	w._rebuild_grid()
	w._hurt(5.0, "grunt")
	check(w.e_knock[0].x > 500.0, "still pushes")
	check(w.e_hp[0] < w.e_maxhp[0], "and hurts")


func test_biofilm_breaking_fires_a_shockwave() -> void:
	var w := _world(["mem_biofilm"])
	w._add_enemy("brute", Vector2(80, 0))
	w._rebuild_grid()
	var hp := w.p_hp
	w._hurt(30.0, "grunt")
	check_near(w.p_hp, hp, 0.001, "shield ate the hit")
	check(w.e_hp[0] < w.e_maxhp[0], "shockwave hurt the germ")
	check_near(w.shield_cd, 15.0, 0.001)


func test_thick_skin_rams_while_invulnerable() -> void:
	var w := _world(["mem_thick"])
	w._add_enemy("brute", Vector2(w.p_radius + 20.0, 0))
	w._rebuild_grid()
	w.p_iframes = 0.0
	w.step(DT, Vector2.ZERO)
	var touched := w.e_hp[0]
	w._hurt(5.0, "grunt")
	check(w.p_iframes > 0.0)
	w.step(DT, Vector2.ZERO)
	check(w.e_hp[0] < touched, "rammed while invulnerable")


func test_second_wind_gives_inflammation() -> void:
	var w := _world(["mem_second_wind"])
	w.p_hp = w.p_max_hp * 0.3  # below the V1 safety net's guard line, so the hit is lethal
	w._hurt(1.0e5, "grunt")
	check_eq(w.state, "playing")
	check_near(w.p_hp, w.p_max_hp * 0.4, 0.01)
	check_near(w.inflame_t, 5.0)
	check_near(w.inflame_mult, 0.6)


func test_mutation_every_third_level_up() -> void:
	var w := _world(["gen_mutation"])
	var mutated := []
	for k in 6:
		w.pending_levelups = 1
		w.open_banked()
		check_eq(w.mutated_offer, "", "no single mutated card any more")
		mutated.append(w.mutation_all)
		if w.mutation_all:
			for id in w.offers:
				check(w.is_mutated(id))
			var id: String = w.offers[0]
			var before := int(w.owned.get(id, 0))
			var room := Upgrades.max_level(w.upgrade_defs[id]) - before
			w.choose_upgrade(id)
			check_eq(int(w.owned[id]), before + mini(2, room), "a mutated pick gives 2 levels")
		else:
			w.choose_upgrade(w.offers[0])
	check_eq(mutated, [false, false, true, false, false, true])


func test_mutation_survives_a_reroll() -> void:
	var w := _world(["gen_mutation"])
	for k in 2:
		w.pending_levelups = 1
		w.open_banked()
		w.choose_upgrade(w.offers[0])
	w.pending_levelups = 1
	w.open_banked()
	check(w.mutation_all)
	w.reroll_offers()
	check(w.mutation_all, "a reroll keeps the MUTATION")


func test_mother_cell_gene() -> void:
	var genes: Dictionary = _data().lab.genes
	var p := Profile.new()
	var s := {"mode": "classic", "won": false, "time": 200.0, "kills": 300, "level": 20, "elites": 1, "chests": 1,
		"evolved_ids": [], "conversions": 0, "dashes": 10, "boss_killed": true, "kills_by_type": {}, "infected_pct": 0,
		"score": 100, "virulence": 1}
	p.record_run(s, [], 10, genes)
	check_eq(p.last_genes, 1, "a V1 loss that killed the Mother Cell")
	check_eq(p.genes, 1)
	var q := Profile.new()
	q.record_run(s, [], 10, GameData.load_all().lab.genes)
	check_eq(q.last_genes, 0, "plain builds: no Gene for her")


func test_mutation_kept_through_later() -> void:
	var w := _world(["gen_mutation"])
	for k in 2:
		w.pending_levelups = 1
		w.open_banked()
		w.choose_upgrade(w.offers[0])
	w.pending_levelups = 1
	w.open_banked()
	check(w.mutation_all)
	w.close_levelup()
	check(w.open_banked())
	check(w.mutation_all, "LATER keeps the MUTATION")
	w.choose_upgrade(w.offers[0])
	w.pending_levelups = 1
	w.open_banked()
	check(not w.mutation_all, "the next one is a normal level-up")
