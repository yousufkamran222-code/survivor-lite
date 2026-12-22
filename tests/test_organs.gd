extends TestCase
## Experimental overhaul round 1 (2026-12-21): each campaign organ's arena
## hazard (stages.json `hazard` -> balance.hazard, World "Organs") and each
## stage boss's signature move (boss.sig -> World._boss_signature).


func _ov() -> Dictionary:
	var d := data().duplicate(true)
	GameData.apply_overhaul(d, true)
	return d


func _stage_world(k: int, seed_value: int = 5) -> World:
	var w := World.new(GameData.apply_stage(_ov(), k), seed_value)
	w.bal.debug["invincible"] = false
	return w


func _id(k: int) -> String:
	return str(GameData.stage_def(_ov(), k).get("id", ""))


func test_stages_carry_hazards_and_signatures() -> void:
	var d := _ov()
	var kinds := {}
	var sigs := {}
	for k in d.stages.stages.size():  # the base organs (Relapses copy them)
		var sd := GameData.apply_stage(d, k)
		var boss: Dictionary = {}
		for e in sd.enemies:
			if e.behavior == "boss":
				boss = e
		if k == 0:
			check(not sd.balance.has("hazard"), "the first stage stays plain")
			check(not boss.has("sig"), "the Mother Cell keeps her slam")
			continue
		check(sd.balance.has("hazard"), "stage %d has a hazard" % (k + 1))
		check(boss.has("sig"), "stage %d's boss has a signature" % (k + 1))
		check(str(boss.get("intro", "")) != "", "stage %d's boss says what she does" % (k + 1))
		kinds[str(sd.balance.hazard.kind)] = true
		sigs[str(boss.sig.id)] = true
	check_eq(kinds.size(), 4, "four different organ hazards")
	check_eq(sigs.size(), 4, "four different boss moves")
	var plain := World.new(data(), 3)
	check(plain.org.is_empty(), "modes outside the campaign have no hazards")


func test_bloodstream_current_carries_you() -> void:
	var w := _stage_world(1)
	w.emit_events = false
	w.cheat_no_spawn = true
	var start := w.p_pos
	for n in 600:
		w.step(1.0 / 60.0, Vector2.ZERO)
	check(w.flow.length() > 10.0, "a current flows")
	check(w.p_pos.distance_to(start) > 100.0, "standing still, the current moves you (%.0f px)" % w.p_pos.distance_to(start))


func test_mucus_slows_you() -> void:
	var w := _stage_world(2)
	w.emit_events = false
	w.cheat_no_spawn = true
	w.step(1.0 / 60.0, Vector2.ZERO)
	var a := w.p_pos
	for n in 60:
		w.step(1.0 / 60.0, Vector2.RIGHT)
	var free_run := w.p_pos.distance_to(a)
	w.add_hazard(World.HZ_SLOW, w.p_pos + Vector2(200, 0), w.p_pos, 400.0, 0.0, 20.0, 0.0, 0.5)
	var b := w.p_pos
	for n in 60:
		w.step(1.0 / 60.0, Vector2.RIGHT)
	check(w.p_pos.distance_to(b) < free_run * 0.7, "slower inside mucus (%.0f vs %.0f)" % [w.p_pos.distance_to(b), free_run])


func test_acid_hurts_you_and_germs() -> void:
	var w := _stage_world(3)
	w.emit_events = false
	w.cheat_no_spawn = true
	w._add_enemy("brute", w.p_pos + Vector2(30, 0))
	var hp0 := w.p_hp
	var ehp0 := w.e_hp[0]
	w.add_hazard(World.HZ_ACID, w.p_pos, w.p_pos, 120.0, 0.0, 5.0, 6.0, 0.08)
	for n in 70:
		w.e_pos[0] = w.p_pos + Vector2(30, 0)
		w.step(1.0 / 60.0, Vector2.ZERO)
	check(w.p_hp < hp0, "acid hurts you")
	check(w.e_hp.size() == 0 or w.e_hp[0] < ehp0, "acid hurts germs too")


func test_burst_and_zap_go_off_once() -> void:
	var w := _stage_world(4)
	w.cheat_no_spawn = true
	var hp0 := w.p_hp
	w.add_hazard(World.HZ_ZAP, w.p_pos - Vector2(300, 0), w.p_pos + Vector2(300, 0), 30.0, 0.3, 0.0, 16.0, 0.3)
	var fired := 0
	for n in 60:
		w.step(1.0 / 60.0, Vector2.ZERO)
		for ev in w.events:
			if ev.type == "hazard_fire":
				fired += 1
		w.events.clear()
	check_eq(fired, 1, "the line fires once")
	check(w.p_hp < hp0, "standing on it hurts")
	check(w.hz_kind.is_empty(), "then it is gone")
	# Out of the way: no damage.
	var w2 := _stage_world(2)
	w2.cheat_no_spawn = true
	w2.emit_events = false
	var hp1 := w2.p_hp
	w2.add_hazard(World.HZ_BURST, w2.p_pos + Vector2(400, 0), w2.p_pos, 80.0, 0.2, 0.0, 16.0, 0.5)
	for n in 30:
		w2.step(1.0 / 60.0, Vector2.ZERO)
	check_eq(w2.p_hp, hp1, "a burst you are not in misses")


func test_every_boss_uses_her_signature() -> void:
	for k in range(1, _ov().stages.stages.size()):
		var w := _stage_world(k, 11)
		w.bal.debug["invincible"] = true
		w.cheat_no_spawn = true
		w._add_enemy("boss", w.p_pos + Vector2(260, 0))
		var used := false
		var made_hazard := false
		for n in 60 * 14:
			w.step(1.0 / 60.0, Vector2.ZERO)
			for ev in w.events:
				if ev.type == "boss_sig_windup":
					used = true
				if ev.type == "hazard_warn":
					made_hazard = true
			w.events.clear()
			if w.state == "levelup":
				w.choose_upgrade(w.offers[0])
		check(used, "%s: the boss winds up her move" % _id(k))
		check(made_hazard, "%s: her move leaves something to dodge" % _id(k))


func test_hazards_are_deterministic() -> void:
	var a := _stage_world(3, 9)
	var b := _stage_world(3, 9)
	a.emit_events = false
	b.emit_events = false
	a.bal.debug["invincible"] = true
	b.bal.debug["invincible"] = true
	var seen := 0
	for n in 60 * 40:
		a.step(1.0 / 60.0, Vector2(1, 0.3))
		b.step(1.0 / 60.0, Vector2(1, 0.3))
		if a.state == "levelup":
			a.choose_upgrade(a.offers[0])
		if b.state == "levelup":
			b.choose_upgrade(b.offers[0])
		seen = maxi(seen, a.hz_kind.size())
	check(seen > 0, "acid pools appeared")
	check_eq(a.hz_a, b.hz_a, "same seed, same hazards")
	check_eq(a.p_pos, b.p_pos, "same seed, same run")


func test_boss_fight_is_the_event() -> void:
	var sd := GameData.apply_stage(_ov(), 1)
	check(float(sd.waves.final_minute_s) > 3000.0, "no final minute in a stage (it ends on its boss)")
	var bf: Dictionary = sd.balance.get("boss_fight", {})
	check(not bool(bf.get("elites", true)), "no timed elites while the boss lives")
	var w := World.new(sd, 4)
	w.emit_events = false
	w.bal.debug["invincible"] = true
	w._add_enemy("boss", w.p_pos + Vector2(400, 0))
	w.time = 100.0
	w.step(1.0 / 60.0, Vector2.ZERO)  # she is found on her first step (an overdue elite may come with her)
	var before := {}
	for i in w.e_pos.size():
		if w.e_elite[i] == 1:
			before[w.e_uid[i]] = true
	var elites := 0
	for n in 60 * 50:
		w.e_hp[w.boss_index if w.boss_index >= 0 else 0] = maxf(w.e_hp[maxi(w.boss_index, 0)], 1.0)
		w.step(1.0 / 60.0, Vector2.ZERO)
		if w.state == "levelup":
			w.choose_upgrade(w.offers[0])
		for i in w.e_pos.size():
			if w.e_elite[i] == 1 and not before.has(w.e_uid[i]):
				elites += 1
	check(w.boss_index >= 0, "she is still alive")
	check_eq(elites, 0, "no elite joined the boss fight in 50 s")
	check(w.director.budget_mult < 1.0, "the crowd thins while she lives")
	var plain := GameData.apply_stage(_ov(), 0)
	check(not plain.balance.has("hazard"), "the Wound stays plain")


func test_boss_sprites_exist() -> void:
	for k in GameData.stage_list(_ov()).size():
		var bs: Dictionary = GameData.stage_def(_ov(), k).get("boss", {})
		if bs.has("sprite"):
			check(ResourceLoader.exists("res://assets/processed/overhaul/boss_df_%s.png" % str(bs.sprite)), "boss sprite %s exists" % str(bs.sprite))


func test_boss_lands_near_you_and_clears_the_crowd() -> void:
	var sd := GameData.apply_stage(_ov(), 2)  # (not Bloodstream: its Fragments rule splits the popped germs)
	var w := World.new(sd, 8)
	w.bal.debug["invincible"] = true
	w.time = w.boss_due_t() - 0.1
	for k in 20:
		w._add_enemy("grunt", w.p_pos + Vector2.from_angle(k) * 250.0)
	var incoming := false
	var landed := false
	for n in 60 * 3:
		w.step(1.0 / 60.0, Vector2.ZERO)
		for ev in w.events:
			if ev.type == "boss_incoming":
				incoming = true
			if ev.type == "boss_spawn" and ev.get("landing", false):
				landed = true
		w.events.clear()
		if w.state == "levelup":
			w.choose_upgrade(w.offers[0])
		if landed:
			w.cheat_no_spawn = true
			w.step(1.0 / 60.0, Vector2.ZERO)  # (boss_index is refreshed on the next step)
			break
	check(incoming, "her landing spot is announced")
	check(landed, "she lands")
	check(w.boss_index >= 0 and w.e_pos[w.boss_index].distance_to(w.p_pos) < 420.0, "near you, on screen")
	var near := 0
	for i in w.e_pos.size():
		if w._tbeh[w.e_type[i]] != World.BEH_BOSS and w.e_hp[i] > 0.0 and w.e_pos[i].distance_to(w.p_pos) < 300.0:
			near += 1
	check_eq(near, 0, "her landing pops the germs around you")
	var loose := 0
	for g in range(w._land_g0, w.g_pos.size()):
		if w.g_pull[g] == 0:
			loose += 1
	check_eq(loose, 0, "the gems her shockwave dropped fly to you (critic round 4: the pulse ran before the drops)")
	check(w.e_pos[w.boss_index].distance_to(w.p_pos) > w.e_rad[w.boss_index] + w.p_radius, "she never lands on top of you")


func test_landing_kills_give_part_xp_and_elites_are_capped() -> void:
	var sd := GameData.apply_stage(_ov(), 1)
	var w := World.new(sd, 9)
	w._landing_clear = true
	w._drop_gem(w.p_pos + Vector2(400, 0), 10.0)
	check_near(w.g_val[w.g_val.size() - 1], 10.0 * float(sd.balance.boss_entrance.xp_mult), 0.001, "her landing's drops are worth part XP")
	w._landing_clear = false
	w.cheat_no_spawn = false
	var cap := int(sd.balance.elite_cap)
	check(cap > 0, "the campaign caps live elites")
	w.time = 120.0  # (elite types are in the pool by now)
	var spawned := 0
	for k in cap + 3:
		w.director._next_elite_t = w.time  # an elite is due every step
		w.step(1.0 / 60.0, Vector2.ZERO)
		for ev in w.events:
			if ev.type == "elite_spawn":
				spawned += 1
		w.events.clear()
		if w.state == "levelup":
			w.choose_upgrade(w.offers[0])
	check_eq(spawned, cap, "elites came until the cap")
	check(w._elites_alive() <= cap, "never more than %d elites at once (%d)" % [cap, w._elites_alive()])


func test_loose_gems_drift_to_you() -> void:
	var sd := GameData.apply_stage(_ov(), 0)
	var w := World.new(sd, 10)
	w.cheat_no_spawn = true
	var drift := float(sd.balance.xp.drift_after_s)
	check(drift > 0.0, "the campaign pulls in old gems")
	w._drop_gem(w.p_pos + Vector2(1500, 0), 1.0)
	var g := w.g_pos.size() - 1
	w.step(1.0 / 60.0, Vector2.ZERO)
	check_eq(int(w.g_pull[g]), 0, "a fresh far gem waits")
	w.time += drift + 0.1
	w.step(1.0 / 60.0, Vector2.ZERO)
	check_eq(int(w.g_pull[g]), 1, "after %ss it flies to you" % drift)


func test_boss_death_purges_the_dish() -> void:
	var sd := GameData.apply_stage(_ov(), 0)
	var w := World.new(sd, 11)
	w.bal.debug["invincible"] = true
	w.cheat_no_spawn = true
	var boss_id := ""
	for e in w.enemy_defs:
		if e.behavior == "boss":
			boss_id = str(e.id)
	w._add_enemy(boss_id, w.p_pos + Vector2(300, 0))
	for k in 30:
		w._add_enemy("grunt", w.p_pos + Vector2.from_angle(k * 0.7) * (200.0 + 40.0 * k))
	w.step(1.0 / 60.0, Vector2.ZERO)
	var bi := w.boss_index
	check(bi >= 0, "the boss is up")
	var kills0 := w.kills
	w._damage(bi, 1.0e7, Vector2.ZERO, false)
	var hostiles := 99
	for n in 90:
		w.step(1.0 / 60.0, Vector2.ZERO)
		if w.state != "playing":
			break
		hostiles = w.hostile_count()
	check(w.boss_killed, "she died")
	check_eq(hostiles, 0, "her death wave popped every germ")
	check(w.kills <= kills0 + 1 + 2, "the purge doesn't pad the kill count")


func test_landing_spawns_no_fragments_and_phases_shed_fodder() -> void:
	var sd := GameData.apply_stage(_ov(), 1)  # Bloodstream: the Fragments rule
	var w := World.new(sd, 12)
	w.bal.debug["invincible"] = true
	w.cheat_no_spawn = true
	w._cb_frag["chance"] = 1.0  # every small kill would burst
	for k in 20:
		w._add_enemy("swarm", w.p_pos + Vector2.from_angle(k) * 300.0)
	w.boss_arrive_at = w.p_pos + Vector2(340, 0)
	w.boss_arrive_t = 0.001
	w._update_boss_arrival(0.01)  # (cheat_no_spawn skips the spawn block that calls it)
	w.step(1.0 / 60.0, Vector2.ZERO)
	w.step(1.0 / 60.0, Vector2.ZERO)
	check_eq(w.hostile_count(), 1, "her landing leaves only her (no fragments)")
	var bi := w.boss_index
	check(bi >= 0, "she landed")
	var ps: Dictionary = w._boss_fight.get("phase_spawn", {})
	check(not ps.is_empty(), "campaign phases shed fodder")
	w.e_hp[bi] = w.e_maxhp[bi] * 0.5
	w.step(1.0 / 60.0, Vector2.ZERO)
	check(w.hostile_count() >= 1 + int(ps.count) - 2, "a phase break sheds a ring of %d germs (%d alive)" % [int(ps.count), w.hostile_count()])


func test_wound_has_its_own_opening_curve_and_a_landing_wave() -> void:
	var sd := GameData.apply_stage(_ov(), 0)
	check_near(float(sd.waves.budget_curve[0][1]), float(sd.stages.stages[0].budget_curve[0][1]), 0.001, "the Wound uses its own (gentler) opening budget")
	var sd2 := GameData.apply_stage(_ov(), 1)
	check(float(sd2.waves.budget_curve[0][1]) > float(sd.waves.budget_curve[0][1]), "other stages keep the shared curve")
	var w := World.new(sd, 13)
	w.bal.debug["invincible"] = true
	var lw: Dictionary = w._boss_fight.landing_wave
	w.time = w.boss_due_t() - 0.05
	var landed := -1.0
	var before := 0
	for n in 60 * 8:
		w.step(1.0 / 60.0, Vector2.ZERO)
		if w.state == "levelup":
			w.choose_upgrade(w.offers[0])
		if landed < 0.0 and w.boss_landed_t >= 0.0:
			landed = w.time
		if landed >= 0.0 and w.time - landed < float(lw.delay_s) - 0.1:
			before = w.hostile_count()
		if landed >= 0.0 and w.time - landed > float(lw.delay_s) + 0.05:
			break
	check(landed >= 0.0, "she landed")
	check(w._land_wave_done, "a fodder ring follows her landing")
	check(w.hostile_count() >= before + int(lw.count) - 4, "the ring arrived (%d -> %d)" % [before, w.hostile_count()])


func test_boss_staggers_after_her_signature_move() -> void:
	var sd := GameData.apply_stage(_ov(), 1)  # the Clot Queen's rush
	var w := World.new(sd, 14)
	w.bal.debug["invincible"] = true
	w.cheat_no_spawn = true
	w.boss_arrive_at = w.p_pos + Vector2(340, 0)
	w.boss_arrive_t = 0.001
	w._update_boss_arrival(0.01)
	var opened := false
	for n in 60 * 20:
		w.step(1.0 / 60.0, Vector2.ZERO)
		for ev in w.events:
			if ev.type == "boss_opening":
				opened = true
		w.events.clear()
		if w.state == "levelup":
			w.choose_upgrade(w.offers[0])
		if opened:
			break
	check(opened, "a signature move ends in an opening")
	check_eq(w.boss_sig, 3, "she is staggered")
	var bi := w.boss_index
	var p0 := w.e_pos[bi]
	var hp0 := w.e_hp[bi]
	w._damage(bi, 100.0, Vector2.ZERO, false)
	check(hp0 - w.e_hp[bi] >= 100.0 * float(w._boss_fight.stagger_dmg_mult) - 0.5, "she takes extra damage while open")
	var shots0 := w.s_pos.size()
	w.e_timer[bi] = 0.0  # her ring burst is due
	w.step(1.0 / 60.0, Vector2.ZERO)
	check(w.e_pos[bi].distance_to(p0) < 2.0, "and doesn't move")
	check(w.s_pos.size() <= shots0, "and doesn't fire her ring while dazed")


func test_no_opening_if_her_move_hit_you_and_it_waits_for_the_spores() -> void:
	var sd := GameData.apply_stage(_ov(), 2)  # the Spore Mother
	var w := World.new(sd, 15)
	w.bal.debug["invincible"] = true
	w.cheat_no_spawn = true
	w.boss_arrive_at = w.p_pos + Vector2(340, 0)
	w.boss_arrive_t = 0.001
	w._update_boss_arrival(0.01)
	var sg: Dictionary = w.boss_def.sig
	var resolve := w._sig_resolve_s(sg, 1)
	check(resolve > 0.5, "spores take a while to land (%.2f s)" % resolve)
	var act_t := -1.0
	var open_t := -1.0
	for n in 60 * 20:
		w.step(1.0 / 60.0, Vector2.ZERO)
		if act_t < 0.0 and w.boss_sig == 2:
			act_t = w.time
		for ev in w.events:
			if ev.type == "boss_opening":
				open_t = w.time
		w.events.clear()
		if w.state == "levelup":
			w.choose_upgrade(w.offers[0])
		if open_t >= 0.0:
			break
	check(open_t >= 0.0, "a clean dodge opens her")
	check(open_t - act_t >= resolve - 0.05, "after her spores landed (%.2f s after acting)" % (open_t - act_t))
	# A move that catches you: no opening.
	w.boss_sig = 1
	w.boss_sig_t = 0.01
	w._sig_hp0 = w.p_hp + w.p_max_hp * 0.3  # as if her move hit you hard (past the slack)
	var shrug := false
	var opened := false
	for n in 60 * 4:
		w.step(1.0 / 60.0, Vector2.ZERO)
		for ev in w.events:
			if ev.type == "boss_shrug":
				shrug = true
			if ev.type == "boss_opening":
				opened = true
		w.events.clear()
		if shrug or opened:
			break
	check(shrug and not opened, "a move that hit you leaves no opening")


func test_mother_cell_is_open_after_a_dodged_slam() -> void:
	var sd := GameData.apply_stage(_ov(), 0)
	var w := World.new(sd, 16)
	w.bal.debug["invincible"] = true
	w.cheat_no_spawn = true
	w.boss_arrive_at = w.p_pos + Vector2(340, 0)
	w.boss_arrive_t = 0.001
	w._update_boss_arrival(0.01)
	w.step(1.0 / 60.0, Vector2.ZERO)
	var bi := w.boss_index
	w.e_hp[bi] = w.e_maxhp[bi] * 0.5  # phase 2: she slams
	var opened := false
	for n in 60 * 20:
		w.step(1.0 / 60.0, Vector2.ZERO)
		for ev in w.events:
			if ev.type == "boss_opening":
				opened = true
		w.events.clear()
		if w.state == "levelup":
			w.choose_upgrade(w.offers[0])
		if opened:
			break
	check(opened, "a dodged slam leaves her open")
	check_eq(w.boss_sig, 3, "she is dazed")


func test_stage_win_beat_is_not_hijacked() -> void:
	var sd := GameData.apply_stage(_ov(), 0)
	var w := World.new(sd, 17)
	w.bal.debug["invincible"] = true
	w.cheat_no_spawn = true
	var boss_id := ""
	for e in w.enemy_defs:
		if e.behavior == "boss":
			boss_id = str(e.id)
	w._add_enemy(boss_id, w.p_pos + Vector2(200, 0))
	w.step(1.0 / 60.0, Vector2.ZERO)
	var chests0 := w.c_pos.size()
	w._damage(w.boss_index, 1.0e7, Vector2.ZERO, false)
	w.step(1.0 / 60.0, Vector2.ZERO)
	check_eq(w.c_pos.size(), chests0, "no boss or phase chest when her death wins the stage")
	w._drop_chest(w.p_pos, 1)  # a phase chest left lying, under your feet
	w.step(1.0 / 60.0, Vector2.ZERO)
	check(w.state != "chest", "a leftover chest can't cut into the win beat")
	w.outbreak = 1.0  # a full Surge meter during the win beat
	w.step(1.0 / 60.0, Vector2.ZERO)
	check(w.outbreak_t <= 0.0, "no auto-Surge in the win beat")
	# And no lull/horde around her fight.
	var w2 := World.new(sd, 18)
	w2.time = w2.boss_due_t() - 5.0
	w2._update_lull()
	check_eq(w2.lull, 0, "no lull or horde just before she's due")


func test_boss_index_never_points_at_the_germ_swapped_into_her_slot() -> void:
	var w := _stage_world(1, 21)
	w.cheat_no_spawn = true
	var boss_id := ""
	for e in w.enemy_defs:
		if e.behavior == "boss":
			boss_id = str(e.id)
	w._add_enemy(boss_id, w.p_pos + Vector2(300, 0))
	w._add_enemy("grunt", w.p_pos + Vector2(-300, 0))
	w.step(1.0 / 60.0, Vector2.ZERO)
	check_eq(w.boss_index, 0, "she is in slot 0")
	w._damage(0, 1.0e8, Vector2.ZERO, false)
	w._process_dead()
	check_eq(w.boss_index, -1, "no boss index once she's gone, even before the next step")


func _trait_world(k: int) -> World:
	var w := _stage_world(k, 31)
	w.cheat_no_spawn = true
	w.time = 60.0
	return w


func test_each_later_organ_has_its_own_germ_trait() -> void:
	var d := GameData.load_all()
	var ids := []
	for k in range(1, 5):
		ids.append(str(GameData.apply_stage(_ov(), k).balance.get("trait", {}).get("id", "")))
	check_eq(ids, ["clot", "puffer", "worm", "linked"], "Blood, Lungs, Gut, Brain")
	check(not GameData.apply_stage(_ov(), 0).balance.has("trait"), "the Wound has none (it teaches the basics)")


func test_popping_a_platelet_leaves_a_clot_and_a_puffer_arms_a_burst() -> void:
	for k in [1, 2]:
		var w := _trait_world(k)
		w._add_enemy("grunt", w.p_pos + Vector2(300, 0))
		var i := w.e_pos.size() - 1
		w.e_cb[i] = World.CB_CLOT if k == 1 else World.CB_PUFF
		var before := w.hz_kind.size()
		w._damage(i, 1.0e8, Vector2.ZERO, false)
		w._process_dead()
		check_eq(w.hz_kind.size(), before + 1, "a hazard where it popped")
		check_eq(int(w.hz_kind[before]), World.HZ_SLOW if k == 1 else World.HZ_BURST, "clot or burst")


func test_a_worm_is_a_chain_and_a_linked_wire_hurts() -> void:
	var w := _trait_world(3)
	w.cheat_no_spawn = false
	w.bal["trait"]["every_s"] = 100.0
	w._trait_t = 0.0
	w.cheat_no_spawn = false
	w._update_trait(1.0 / 60.0)
	var segs := 0
	for f in w.e_cb:
		if f & World.CB_WORM:
			segs += 1
	check_eq(segs, int(w.trait_cfg.count), "every segment")
	check_eq(w.e_lead.size(), segs - 1, "each follows the one ahead")
	var b := _trait_world(4)
	b._add_enemy("grunt", b.p_pos + Vector2(-60, 0))
	var a1 := b.e_pos.size() - 1
	b._add_enemy("grunt", b.p_pos + Vector2(60, 0))
	var a2 := b.e_pos.size() - 1
	b.e_cb[a1] = World.CB_LINK
	b.e_cb[a2] = World.CB_LINK
	b.e_link[b.e_uid[a1]] = b.e_uid[a2]
	b.e_link[b.e_uid[a2]] = b.e_uid[a1]
	var hp := b.p_hp
	b.p_iframes = 0.0
	b._wire_damage()
	check(b.p_hp < hp, "standing on the wire hurts")
	b.e_cb[a2] = 0
	b.p_iframes = 0.0
	var hp2 := b.p_hp
	b._wire_damage()
	check_eq(b.p_hp, hp2, "no wire once a partner is gone")


func test_a_linked_wire_snaps_when_a_partner_is_left_far_behind() -> void:
	var w := _trait_world(4)
	w._add_enemy("grunt", w.p_pos + Vector2(-60, 0))
	var a := w.e_pos.size() - 1
	w._add_enemy("grunt", w.p_pos + Vector2(900, 0))
	var b := w.e_pos.size() - 1
	w.e_cb[a] = World.CB_LINK
	w.e_cb[b] = World.CB_LINK
	w.e_link[w.e_uid[a]] = w.e_uid[b]
	w.e_link[w.e_uid[b]] = w.e_uid[a]
	w.p_iframes = 0.0
	var hp := w.p_hp
	w._wire_damage()
	check_eq(w.p_hp, hp, "no wire across the screen")
	check(w.e_link.is_empty(), "the pair is cut")
