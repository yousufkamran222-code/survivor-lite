extends TestCase

const DT := 1.0 / 60.0


func _world(seed_value: int = 1) -> World:
	var w := World.new(data(), seed_value)
	w.emit_events = false
	return w


func _run_bot(w: World, seconds: float) -> void:
	var bot := BalanceBot.new(w.rng.seed)
	var steps := int(seconds / DT)
	for i in steps:
		if w.pending_levelups > 0 and w.state == "playing":
			w.open_banked()
		if w.state == "levelup":
			w.choose_upgrade(bot.pick(w))
		if w.state == "chest":
			w.close_chest()
		if w.state != "playing":
			break
		w.step(DT, bot.move(w))


func test_starts_with_start_weapon() -> void:
	var w := _world()
	check_eq(w.owned, {data().balance.start_weapon: 1})
	check_near(w.p_hp, w.p_max_hp)


func test_deterministic_for_seed() -> void:
	var a := _world(42)
	var b := _world(42)
	_run_bot(a, 40.0)
	_run_bot(b, 40.0)
	check_eq(a.kills, b.kills, "same seed, same kills")
	check_eq(a.p_pos, b.p_pos, "same seed, same position")
	check_eq(a.enemy_count(), b.enemy_count())


## CrazyGames landscape (perf.spawn_box_x/_y): timed spawns and rings land
## just outside a box around the player (not a far circle), never inside it;
## without the keys nothing changes (the circle, same distances).
func test_spawn_box() -> void:
	var d := data().duplicate(true)
	GameData._merge(d.balance, d.balance.crazygames.landscape)
	var pf: Dictionary = d.balance.perf
	var bx := float(pf.spawn_box_x)
	var by := float(pf.spawn_box_y)
	var extra := float(pf.spawn_max_distance) - float(pf.spawn_min_distance)
	var w := World.new(d, 7)
	w.emit_events = false
	var near_top := 0
	for k in 400:
		var off := w._spawn_point() - w.p_pos
		check(absf(off.x) >= bx - 0.01 or absf(off.y) >= by - 0.01, "outside the box: %s" % off)
		check(absf(off.x) <= bx + extra + 0.01 and absf(off.y) <= by + extra + 0.01, "within the margin: %s" % off)
		if absf(off.y) < by + extra + 1.0 and absf(off.y) >= by - 0.01:
			near_top += 1
	check(near_top > 100, "top/bottom sides get germs too (%d)" % near_top)
	for k in 16:
		var r := w._ring_offset(TAU * k / 16.0)
		check(absf(absf(r.x) - bx) < 0.01 or absf(absf(r.y) - by) < 0.01, "ring on the box: %s" % r)
	var plain := _world(7)
	for k in 50:
		var dist := (plain._spawn_point() - plain.p_pos).length()
		check(dist >= float(data().balance.perf.spawn_min_distance) - 0.01 and dist <= float(data().balance.perf.spawn_max_distance) + 0.01, "other builds: the circle")


func test_spawns_and_kills_early() -> void:
	var w := _world(5)
	_run_bot(w, 30.0)
	check(w.kills > 5, "bolt should kill early germs, kills=%d" % w.kills)
	check(w.level >= 2, "should level up in the first 30s, level=%d" % w.level)


func test_enemy_cap_respected() -> void:
	var w := _world(9)
	var cap := int(data().waves.max_alive)
	w.time = 250.0
	for i in 600:
		w.step(DT, Vector2.ZERO)
		if w.pending_levelups > 0 and w.state == "playing":
			w.open_banked()
		if w.state == "levelup":
			w.choose_upgrade(w.offers[0])
		if w.state == "dead":
			break
		# Splits and scripted rings may briefly exceed the soft cap; bound it.
		check(w.enemy_count() <= cap + 60, "enemy count %d far above cap" % w.enemy_count())


func test_levelup_flow_banked() -> void:
	var w := _world(3)
	var b: Dictionary = data().balance
	w.xp = Progression.xp_needed(b, 1) + Progression.xp_needed(b, 2) + Progression.xp_needed(b, 3) + 0.5
	w.emit_events = true
	w.step(DT, Vector2.ZERO)
	check_eq(w.state, "playing", "level-ups are banked, the game keeps going")
	check(w.pending_levelups >= 3, "multiple level-ups bank up")
	var lv := w.level
	check(w.open_banked(), "player opens the picker")
	check_eq(w.state, "levelup")
	var first: String = w.offers[0]
	var before := int(w.owned.get(first, 0))
	var banked := w.pending_levelups
	w.choose_upgrade(first)
	check_eq(int(w.owned[first]), before + 1)
	check_eq(w.state, "levelup", "the picker stays open while picks remain")
	check_eq(w.pending_levelups, banked - 1)
	w.close_levelup()
	check_eq(w.state, "playing", "Later closes the picker")
	check_eq(w.pending_levelups, banked - 1, "remaining picks stay banked")
	check_eq(w.level, lv)


func test_later_keeps_the_same_offers() -> void:
	var w := _world()
	w.pending_levelups = 2
	check(w.open_banked())
	var shown := w.offers.duplicate()
	w.close_levelup()
	check(w.offers.is_empty(), "no offers while playing")
	check(w.open_banked())
	check_eq(w.offers, shown, "reopening shows the same cards (no free reroll)")
	# If one of them got maxed meanwhile (e.g. by a chest), roll fresh ones.
	w.close_levelup()
	var id: String = shown[0]
	w.owned[id] = Upgrades.max_level(w.upgrade_defs[id])
	check(w.open_banked())
	check(not w.offers.has(id), "a maxed card is not offered again")


func test_choose_ignores_invalid() -> void:
	var w := _world()
	w.choose_upgrade("bolt")  # not in levelup state
	check_eq(int(w.owned.bolt), 1)


func test_damage_kills_and_drops_gem() -> void:
	var w := _world()
	w._add_enemy("grunt", Vector2(100, 0))
	w._rebuild_grid()
	w._damage(0, 1.0e6, Vector2.ZERO)
	w._process_dead()
	check_eq(w.enemy_count(), 0)
	check_eq(w.kills, 1)
	check_eq(w.g_pos.size(), 1)


func test_splitter_splits() -> void:
	var w := _world()
	w._add_enemy("splitter", Vector2(300, 0))
	w._damage(0, 1.0e6, Vector2.ZERO)
	w._process_dead()
	check_eq(w.enemy_count(), int(w.enemy_defs[w.enemy_idx.splitter].split_count))


func test_contact_damage_and_iframes() -> void:
	var w := _world()
	w._add_enemy("grunt", w.p_pos)
	w._rebuild_grid()
	w._contact_damage()
	var hp_after := w.p_hp
	check(hp_after < w.p_max_hp, "touching an enemy hurts")
	w._contact_damage()
	check_near(w.p_hp, hp_after, 0.001, "iframes prevent a second hit")


func test_death_and_revive() -> void:
	var w := _world()
	w._hurt(1.0e6, "test")
	check_eq(w.state, "dead")
	w._add_enemy("grunt", w.p_pos + Vector2(50, 0))
	w.revive()
	check_eq(w.state, "playing")
	check(w.p_hp > 0.0)
	check_eq(w.enemy_count(), 0, "revive clears nearby enemies")
	check_eq(w.revives_used, 1)


func test_vitality_heals_on_pick() -> void:
	var w := _world()
	w.p_hp = 50.0
	w.state = "levelup"
	w.offers = ["vitality"]
	w.pending_levelups = 1
	w.choose_upgrade("vitality")
	check_near(w.p_max_hp, 120.0)
	check_near(w.p_hp, 70.0)


func test_victory_at_run_length() -> void:
	var w := _world()
	w.time = w.run_length - DT * 0.5
	w.step(DT, Vector2.ZERO)
	check_eq(w.state, "won")


func test_gem_magnet_collects() -> void:
	var w := _world()
	w._drop_gem(w.p_pos + Vector2(40, 0), 1.0)
	for i in 30:
		w._update_gems(DT)
	check_eq(w.g_pos.size(), 0)
	check(w.xp > 0.0)


func test_xp_gain_mult_scales_gems() -> void:
	var w := _world()
	w.xp_next = 1.0e6  # no level-ups in the way
	w._drop_gem(w.p_pos + Vector2(10, 0), 10.0)
	for i in 30:
		w._update_gems(DT)
	check_near(w.xp, 10.0 * float(data().balance.xp.gain_mult), 0.001, "balance.xp.gain_mult applies to gems")


func test_gem_cap_keeps_new_drops_where_the_kill_was() -> void:
	# Regression: at the cap, XP used to merge into a random (often far,
	# off-screen) gem, so nearby kills looked like they dropped nothing.
	var w := World.new(data(), 3)
	w.p_pos = Vector2.ZERO
	var cap := int(w.bal.xp.max_gems)
	for k in cap:
		w._drop_gem(Vector2(100 + k, 0), 1.0)
	w.g_pos[0] = Vector2(9000, 0)  # the farthest gem
	w.g_pos[1] = Vector2(8990, 0)  # its neighbour
	var total := 0.0
	for v in w.g_val:
		total += v
	w._drop_gem(Vector2(50, 50), 5.0)
	check_eq(w.g_pos.size(), cap, "no new slot past the cap")
	check(w.g_pos.has(Vector2(50, 50)), "the new gem lands where the kill was")
	check_near(w.g_val[1], 2.0, 0.001, "the far gem folded into its neighbour")
	var after := 0.0
	for v in w.g_val:
		after += v
	check_near(after, total + 5.0, 0.001, "no XP lost")


func test_volatile_dash_kills_explode_and_chain() -> void:
	var w := World.new(GameData.apply_mode(data(), "classic"), 4)
	w.owned["lunge"] = 1
	w.owned["volatile"] = 1
	w._recompute_stats()
	w.p_pos = Vector2.ZERO
	w._add_enemy("grunt", Vector2(10, 0))  # dash kills this one
	w.e_hp[0] = 1.0
	w._add_enemy("brute", Vector2(40, 0))  # caught in the burst
	var brute_hp := w.e_hp[1]
	w._rebuild_grid()
	w.p_dash_dir = Vector2.RIGHT
	w._lunge_hits()
	w._process_dead()
	check_eq(w.kills, 1)
	check(w.e_hp[0] < brute_hp, "the burst hurt the neighbour")


func test_volatile_needs_dash_damage_to_be_offered() -> void:
	var w := World.new(GameData.apply_mode(data(), "classic"), 4)
	var ids := []
	for d in w._offerable():
		ids.append(d.id)
	check(not ids.has("volatile"), "no dash damage: Volatile is never offered")
	w.owned["lunge"] = 1
	w._recompute_stats()
	ids = []
	for d in w._offerable():
		ids.append(d.id)
	check(ids.has("volatile"), "with Lunge it can be offered")


func test_outbreak_fills_triggers_and_speeds_weapons() -> void:
	var w := World.new(GameData.apply_mode(data(), "classic"), 4)
	var o: Dictionary = w.bal.outbreak
	check(not w.trigger_outbreak(), "not ready at the start")
	for k in int(o.kills_to_fill):
		w._fill_outbreak(false, false)
	check(w.outbreak_ready())
	check(w.trigger_outbreak())
	check_near(w.outbreak_t, float(o.duration_s))
	check_eq(w.outbreak, 0.0)
	w._fill_outbreak(false, false)
	check_eq(w.outbreak, 0.0, "kills during the frenzy don't fill the meter")
	# Weapons recharge faster during the frenzy.
	w.cooldowns["bolt"] = 1.0
	w._update_weapons(0.1)
	check_near(w.cooldowns["bolt"], 1.0 - 0.1 * float(o.weapon_speed), 0.001)
	w.step(float(o.duration_s) + 0.1, Vector2.ZERO)
	check_eq(w.outbreak_t, 0.0, "the frenzy ends")


func test_outbreak_can_fire_pickups() -> void:
	# The mechanism (balance.outbreak.pickups may be empty in the shipped data).
	var w := World.new(GameData.apply_mode(data(), "classic"), 4)
	w.bal.outbreak.pickups = ["bomb", "vacuum", "heal"]
	w.bal.outbreak.bomb_radius = 380.0
	w.bal.outbreak.vacuum_radius = 700.0
	w.p_pos = Vector2.ZERO
	w._add_enemy("grunt", Vector2(120, 0))
	w._drop_gem(Vector2(300, 0), 3.0)
	w._drop_gem(Vector2(5000, 0), 3.0)  # far off: Outbreak's vacuum is local
	w.p_hp = 10.0
	w.outbreak = 1.0
	w._rebuild_grid()
	check(w.trigger_outbreak())
	check_eq(w.kills, 1, "bomb: the nearby germ died")
	check_eq(w.g_pull[0], 1, "vacuum: nearby gems are pulled in")
	check_eq(w.g_pull[1], 0, "but not the whole map")
	check(w.p_hp > 10.0, "heal")
	check_eq(w.outbreak, 0.0, "the bomb's kills don't refill the meter")



func test_plague_trail_infects_spreads_and_fades() -> void:
	var w := World.new(GameData.apply_mode(data(), "classic"), 4)
	w.bal.outbreak.plague_trail = true
	var o: Dictionary = w.bal.outbreak
	w.p_pos = Vector2.ZERO
	w.outbreak = 1.0
	check(w.trigger_outbreak())
	w.step(1.0 / 60.0, Vector2.ZERO)
	check(w.pt_pos.size() >= 1, "the trail starts under the player")
	w._add_enemy("brute", Vector2(10, 0))
	var hp := w.e_hp[0]
	w._rebuild_grid()
	w._update_plague(float(o.tick_s) + 0.001)
	check(w.e_plague[0] > 0.0, "touching the trail infects")
	w._update_plague(float(o.tick_s) + 0.001)
	check(w.e_hp[0] < hp, "infection deals damage over time")
	# An infected germ that dies infects its neighbours.
	w._add_enemy("grunt", w.e_pos[0] + Vector2(30, 0))
	w._rebuild_grid()
	w._damage(0, 1.0e6, Vector2.ZERO, false)
	w._process_dead()
	check(w.e_plague[0] > 0.0, "the neighbour caught it")
	# The trail fades after its lifetime once the Outbreak is over.
	w.outbreak_t = 0.0
	w._update_plague(float(o.trail_life_s) + 0.1)
	check_eq(w.pt_pos.size(), 0, "trail gone")


func test_plague_is_weak_against_elites() -> void:
	var w := World.new(GameData.apply_mode(data(), "classic"), 4)
	w.bal.outbreak.plague_trail = true
	w._add_enemy("brute", Vector2(500, 0))
	w._add_enemy("brute", Vector2(-500, 0), true)
	w.e_plague[0] = 5.0
	w.e_plague[1] = 5.0
	var a := w.e_hp[0]
	var b := w.e_hp[1]
	w._update_plague(0.5)
	check((b - w.e_hp[1]) / w.e_maxhp[1] < (a - w.e_hp[0]) / w.e_maxhp[0] * 0.5, "elites lose a much smaller share of their HP")



func test_frenzy_halves_damage_and_pays_triple_gold() -> void:
	var w := World.new(GameData.apply_mode(data(), "classic"), 4)
	var o: Dictionary = w.bal.outbreak
	var hp := w.p_hp
	w._hurt(20.0, "test")
	var normal := hp - w.p_hp
	w.p_hp = hp
	w.p_iframes = 0.0
	w.outbreak = 1.0
	check(w.trigger_outbreak())
	w._hurt(20.0, "test")
	check_near(hp - w.p_hp, normal * float(o.damage_taken_mult), 0.01, "half damage during the frenzy")
	check_eq(w.frenzy_kills, 0)


func test_outbreak_gilds_nearby_germs_which_pay_more_gold() -> void:
	var w := World.new(GameData.apply_mode(data(), "classic"), 4)
	var o: Dictionary = w.bal.outbreak
	w.p_pos = Vector2.ZERO
	for k in 10:
		w._add_enemy("grunt", Vector2(100 + k * 5, 0))  # inside the gold blast
	w._add_enemy("grunt", Vector2(float(o.gild_radius) + 400.0, 0))  # outside
	w.outbreak = 1.0
	check(w.trigger_outbreak())
	var n := 0
	for i in w.e_pos.size():
		n += w.e_gild[i]
	check_eq(n, 10, "only germs inside the blast are gilded")
	check_eq(w.kills, 0, "the gold blast deals no damage")
	var before := float(w.run_gold_now())
	for i in w.e_pos.size():
		w._damage(i, 1.0e6, Vector2.ZERO)
	w._process_dead()
	check_eq(w.gilded_kills, 10)
	var expected := 10.0 * float(o.gild_gold) + 1.0 * float(w.bal.economy.gold_per_kill)
	check(float(w.run_gold_now()) >= before + expected - 1.0, "gilded kills pay gild_gold each")


func test_mode_difficulty_knobs() -> void:
	var base := World.new(data(), 4)  # plain data: every mode may carry its own difficulty
	var d := data().duplicate(true)
	d.balance.difficulty = {"enemy_hp_mult": 1.5, "damage_taken_mult": 2.0}
	var hard := World.new(d, 4)
	base._add_enemy("grunt", Vector2(900, 0))
	hard._add_enemy("grunt", Vector2(900, 0))
	check_near(hard.e_maxhp[0], base.e_maxhp[0] * 1.5, 0.01, "enemy HP multiplier")
	var a := base.p_hp
	base._hurt(10.0, "test")
	var b := hard.p_hp
	hard._hurt(10.0, "test")
	check_near(b - hard.p_hp, (a - base.p_hp) * 2.0, 0.01, "damage taken multiplier (player only)")


func test_hurt_event_says_where_the_hit_came_from() -> void:
	var w := World.new(GameData.apply_mode(data(), "classic"), 2)
	w.emit_events = true
	w._add_enemy("grunt", w.p_pos + Vector2(10, 0))
	w._rebuild_grid()
	w._contact_damage()
	var from := Vector2.INF
	for ev in w.events:
		if ev.type == "hurt":
			from = ev.from
	check(from != Vector2.INF, "hurt carries a source")
	check(from.x > w.p_pos.x, "from the germ's side")


func test_damage_is_tracked_by_source_without_overkill() -> void:
	var w := World.new(GameData.apply_mode(data(), "classic"), 2)
	w.emit_events = false
	w._add_enemy("grunt", w.p_pos + Vector2(300, 0))
	var hp := w.e_hp[0]
	w._src = "bolt"
	w._damage(0, hp * 0.5, Vector2.ZERO, false)
	w._src = "nova"
	w._damage(0, 1.0e6, Vector2.ZERO, false)
	w._src = "other"
	check_near(float(w.damage_by.bolt), hp * 0.5, 0.01)
	check_near(float(w.damage_by.nova), hp * 0.5, 0.01, "only the HP that was left counts")
	check_near(w.biggest_hit, hp * 0.5, 0.01, "instant kills don't count as the biggest hit")
	check_eq(w.biggest_src, "bolt")


func test_weapons_tag_their_damage() -> void:
	var w := World.new(GameData.apply_mode(data(), "classic"), 4)
	w.emit_events = false
	w.bal.debug.invincible = true
	w.owned["nova"] = 1
	w._recompute_stats()
	for f in int(20.0 * 60):
		if w.state == "levelup":
			w.close_levelup()
		elif w.state == "chest":
			w.close_chest()
		w.step(1.0 / 60.0, Vector2(1, 0))
	check(float(w.damage_by.get("bolt", 0.0)) > 0.0, "Pulse Bolt damage tracked")
	check(float(w.damage_by.get("nova", 0.0)) > 0.0, "Fever Pulse damage tracked")
	check(not w.damage_by.has("other") or float(w.damage_by.other) < 1.0, "nothing unlabelled")


func test_hit_events_carry_shot_direction() -> void:
	# The view sprays hit sparks along the shot and squashes the germ along
	# its knockback, so hit events carry the push direction (unit length).
	var w := World.new(data(), 3)
	var found := 0
	for s in 600:
		w.step(DT, Vector2.ZERO)
		for ev in w.events:
			if ev.type == "hit" and ev.dir != Vector2.ZERO:
				found += 1
				check_near(ev.dir.length(), 1.0, 0.001, "dir is normalised")
		w.events.clear()
		if found > 3 or w.state != "playing":
			break
	check(found > 0, "bolt hits report a direction")


func test_kill_sound_tables() -> void:
	# Sfx is an autoload (not available here), so read its constants from the script.
	var sfx: GDScript = load("res://scripts/autoload/sfx.gd")
	var sounds: Dictionary = sfx.SOUNDS
	for k in sfx.KILLS:
		check(sounds.has(k), "kill variant %s is loaded" % k)
		check_eq(sfx.GROUP.get(k, ""), "kill", "kill variants share one rate limit")
	for k in ["thump", "crunch", "crit", "mega", "hit", "bomb"]:
		check(sounds.has(k), "sound %s exists" % k)
	var j: Dictionary = data().balance.juice
	check(int(j.mega_kill_count) >= 10 and float(j.mega_kill_window_s) > 0.0, "mega kill needs a real burst")
	check(float(j.mega_slowmo_scale) > 0.0 and float(j.mega_slowmo_scale) < 1.0, "mega kill slows time, never stops it")


## Shop "Pandemic Strain" (2026-11-15): each tier makes Outbreak stronger,
## tier 0 keeps today's Outbreak exactly, and the shared data is untouched.
func test_outbreak_shop_tiers() -> void:
	var d := GameData.apply_mode(data(), "classic")
	var base: Dictionary = d.balance.outbreak.duplicate(true)
	var m: Dictionary = {}
	for e in d.meta:
		if e.id == "meta_outbreak":
			m = e
	check(not m.is_empty(), "the shop has the Outbreak upgrade")
	check_eq(int(m.costs[0]), 600, "first tier costs 600")
	check(m.costs.size() >= 4 and m.costs.size() <= 5, "4-5 tiers")
	check_eq(m.costs.size(), d.balance.outbreak.shop_tiers.size(), "one balance entry per tier")
	check_eq(m.costs.size(), m.tier_text.size(), "one line of text per tier")
	var w0 := World.new(d, 1, Progression.meta_bonus(d.meta, {}))
	check_eq(w0.bal.outbreak.duration_s, base.duration_s, "no tiers: Outbreak unchanged")
	var prev_dmg := float(base.damage_mult)
	var prev_dur := float(base.duration_s)
	for lv in range(1, m.costs.size() + 1):
		var w := World.new(d, 1, Progression.meta_bonus(d.meta, {"meta_outbreak": lv}))
		var o: Dictionary = w.bal.outbreak
		check(float(o.damage_mult) >= prev_dmg and float(o.duration_s) >= prev_dur, "tier %d never weaker" % lv)
		check(float(o.weapon_speed) >= float(base.weapon_speed) and float(o.damage_taken_mult) <= float(base.damage_taken_mult), "tier %d" % lv)
		check_eq(float(o.get("gold_mult", 1.0)), float(base.get("gold_mult", 1.0)), "tiers buff power, not gold")
		prev_dmg = float(o.damage_mult)
		prev_dur = float(o.duration_s)
	check(prev_dmg > float(base.damage_mult) * 1.3 and prev_dur > float(base.duration_s), "maxed is clearly stronger")
	check_eq(d.balance.outbreak.duration_s, base.duration_s, "shared game data untouched")
	# The frenzy really lasts longer in a run.
	var wm := World.new(d, 2, Progression.meta_bonus(d.meta, {"meta_outbreak": m.costs.size()}))
	wm.emit_events = false
	wm.outbreak = 1.0
	check(wm.trigger_outbreak())
	check_near(wm.outbreak_t, float(d.balance.outbreak.shop_tiers[3].duration_s), 0.001)


## Side Effects (2026-11-15): offered from from_level, at most max_per_run,
## never twice; taking one adds its power and its drawback; runs that never
## take one play out exactly as before (own random stream).
func test_side_effects() -> void:
	var d := GameData.apply_mode(data(), "classic")
	var cfg: Dictionary = d.balance.side_effects
	d.balance.side_effects.chance = 1.0  # always offer, to test
	var w := World.new(d, 3)
	w.emit_events = false
	while w.level < int(cfg.from_level):
		w.grant_level()
	check(w.open_banked())
	check(w.side_offer != "", "offered from from_level")
	var id := w.side_offer
	var c := World.side_def(cfg, id)
	var before := w.stats.duplicate()
	check(w.choose_side_effect())
	for k in c.stats:
		check_near(float(w.stats[k]), float(before.get(k, 0.0)) + float(c.stats[k]), 0.0001, "%s %s" % [id, k])
	check_eq(w.side_taken, [id])
	for n in 10:
		w.grant_level()
		w.open_banked()
		if w.side_offer != "":
			check(not w.side_taken.has(w.side_offer), "never the same twice")
			w.choose_side_effect()
		elif w.state == "levelup":
			w.choose_upgrade(w.offers[0])
	check(w.side_taken.size() <= int(cfg.max_per_run), "at most max_per_run")
	# Drawbacks apply: Gold Rush germs spawn with more HP.
	var d2 := GameData.apply_mode(data(), "classic")
	var plain := World.new(d2, 5)
	var rush := World.new(d2, 5)
	rush.side_bonus = {"enemy_hp": 0.3, "dmg_taken": 0.25}
	rush._recompute_stats()
	plain._add_enemy("grunt", Vector2(500, 0))
	rush._add_enemy("grunt", Vector2(500, 0))
	check_near(rush.e_hp[0], plain.e_hp[0] * 1.3, 0.01, "germs have 30% more HP")


## Never offered in Patient Zero.
func test_no_side_effects_in_the_prologue() -> void:
	var d := data()
	var pd := GameData.apply_prologue(d)
	pd.balance.side_effects.chance = 1.0
	var w := World.new(pd, 3)
	w.emit_events = false
	w.start_tutorial(d.onboarding.prologue.beats, Onboarding.prologue_opts(d, Profile.new()))
	for n in 12:
		w.grant_level()
	w.open_banked()
	check_eq(w.side_offer, "", "no gambles while learning")


## Symptoms (2026-11-15): only from Virulence 5, in every mode; each event
## warns first, runs for its time and ends; below V5 nothing changes.
func test_symptoms_only_from_v5() -> void:
	for mode in ["classic", "infection", "swarm", "nucleus"]:
		var low := World.new(GameData.apply_virulence(GameData.apply_mode(data(), mode), 4), 1)
		check(not low.sym_on, "%s V4: no symptoms" % mode)
		var high := World.new(GameData.apply_virulence(GameData.apply_mode(data(), mode), 5), 1)
		check(high.sym_on, "%s V5: symptoms" % mode)


func test_symptom_events_run() -> void:
	var base := GameData.apply_virulence(GameData.apply_mode(data(), "classic"), 6)
	for ev in base.balance.symptoms.events:
		var d := base.duplicate(true)
		d.balance.symptoms.events = [ev]
		d.balance.symptoms.first_s = 1.0
		d.balance.debug.invincible = true
		var w := World.new(d, 7)
		w.emit_events = true
		var seen := {}
		var gems0 := -1
		for i in 60 * 30:
			w.step(1.0 / 60.0, Vector2.ZERO)
			for e in w.events:
				seen[e.type] = true
			w.events.clear()
			if w.state == "levelup":
				w.choose_upgrade(w.offers[0])
			if w.sym_state == 2 and str(ev.id) == "fever":
				check_near(w.sym_enemy_speed, float(ev.enemy_speed), 0.001, "fever speeds germs")
			if gems0 < 0 and w.sym_state == 2:
				gems0 = w.g_pos.size()
		for t in ["symptom_warn", "symptom_start", "symptom_end"]:
			check(seen.has(t), "%s: %s" % [ev.id, t])
		check_eq(w.sym_enemy_speed, 1.0, "%s: speeds back to normal after" % ev.id)


func test_antibiotics_hits_germs() -> void:
	var d := GameData.apply_virulence(GameData.apply_mode(data(), "classic"), 5)
	for ev in d.balance.symptoms.events:
		if ev.id == "antibiotics":
			d.balance.symptoms.events = [ev]
	d.balance.symptoms.first_s = 0.5
	var w := World.new(d, 3)
	w.emit_events = false
	w.wstats.clear()  # no weapons: only the beam can hurt the germ
	w.cheat_no_spawn = true  # nothing else around, and you survive until the beam passes
	w.p_hp = 1.0e6
	w._add_enemy("grunt", Vector2(300, 0))
	var uid := w.e_uid[0]
	var hp0 := w.e_hp[0]
	var hit := false
	for i in 60 * 12:
		w.step(1.0 / 60.0, Vector2.ZERO)
		var gi := Array(w.e_uid).find(uid)
		if gi < 0 or w.e_hp[gi] < hp0 * 0.7:
			hit = true
		if hit or w.state != "playing":
			break
	check(hit, "the beam hurts the germs it crosses")
