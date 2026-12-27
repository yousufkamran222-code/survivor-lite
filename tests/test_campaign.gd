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


func test_every_hit_shows_a_number() -> void:
	# His call (2026-12-22 and 12-23): damage numbers on every hit, not only crits.
	var d := _ov()
	for k in GameData.stage_list(d).size():
		var j: Dictionary = GameData.apply_stage(d, k).balance.juice
		check(not bool(j.get("num_only_big", false)), "stage %d numbers every hit" % (k + 1))
		check(int(j.get("num_max", 999)) >= 28, "stage %d keeps a generous number cap" % (k + 1))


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


func test_features_open_with_stage_clears() -> void:
	var d := GameData.load_all()
	var p := Profile.new()
	check(not Campaign.feature_open(d, p, "lab", 0), "the Lab waits for stage 3")
	check(Campaign.feature_open(d, p, "lab", 3), "open after three clears")
	check(not Campaign.feature_open(d, p, "dailies", 0), "dailies not on the first launch")
	p.stats.runs = 3
	check(Campaign.feature_open(d, p, "dailies", 0), "a player stuck on stage 1 still gets dailies")
	check(not Campaign.feature_open(d, p, "swarm", 2), "Swarm after the Lungs")
	p.records["swarm"] = {"runs": 2}
	check(Campaign.feature_open(d, p, "swarm", 0), "a mode already played is never taken back")
	var opened := []
	for k in [1, 2, 3, 4, 5]:
		for f in Campaign.features_at(d, k):
			opened.append(f.id)
	check_eq(opened.size(), Campaign.features(d).size(), "every feature opens at one of the five stages")


func test_campaign_dailies_only_ask_for_reachable_things() -> void:
	var d := GameData.load_all()
	var cfg: Dictionary = d.missions.daily_campaign
	var p := Profile.new()
	var ctx := {"weapons": ["bolt", "orbit"], "weapon_names": {}, "mode_names": {}, "virulence": 1, "cosmetics": d.cosmetics}
	for day in ["2026-12-01", "2026-12-02", "2026-12-03"]:
		for id in Missions.roll(p, cfg, day, [], ctx).ids:
			check(not str(id).begins_with("m_"), "no side-mode goal before a side mode opens: %s" % id)
	var side := false
	for k in 14:
		var st := Missions.roll(p, cfg, "2026-12-%02d" % (k + 1), ["infection"], ctx)
		side = side or st.ids.any(func(i: Variant) -> bool: return str(i).ends_with(":infection"))
	check(side, "side-mode goals turn up once one is open")
	var clear := Missions.find(cfg, "c_clear_1")
	check_eq(Missions.mission_value({"won": true, "mode": "classic"}, clear), 1, "a stage win counts")
	check_eq(Missions.mission_value({"won": true, "mode": "swarm"}, clear), 0, "a side-mode win is not a stage clear")


func test_the_lab_stays_open_for_a_save_that_owns_nodes() -> void:
	var d := GameData.load_all()
	var p := Profile.new()
	p.lab["tox_burst"] = 1
	check(Campaign.feature_open(d, p, "lab", 0), "owned nodes are never locked away")


# 2026-12-23: the redesign: three a day (easy / medium / hard), a swap, and a
# chest that stamps the weekly track.
func test_campaign_dailies_three_tiers_swap_and_chest() -> void:
	var d := GameData.load_all()
	var cfg: Dictionary = d.missions.daily_campaign
	var ctx := {"weapons": ["bolt", "orbit"], "weapon_names": {}, "mode_names": {}, "virulence": 1, "cosmetics": d.cosmetics}
	var p := Profile.new()
	p.settings["missions_first"] = ""  # not a new player
	var st := Missions.today(p, cfg, "2026-12-23", [], ctx)
	check_eq(st.ids.size(), 3, "three a day")
	check_eq(st.ids.map(func(i: Variant) -> int: return int(Missions.find(cfg, str(i)).tier)), [1, 2, 3], "easy, medium, hard")
	check(st.cosmetics.has("all"), "the style waits in the chest")
	var old := str(st.ids[0])
	check(Missions.reroll(p, cfg, st, old, [], ctx), "one free swap")
	check(str(st.ids[0]) != old and int(Missions.find(cfg, str(st.ids[0])).tier) == 1, "another easy one")
	check(not Missions.reroll(p, cfg, st, str(st.ids[1]), [], ctx), "only one swap a day")
	st.done = st.ids.duplicate()
	for id in st.ids:
		st.claimed.append(id)
	var gold := p.gold
	var e := Missions.claim_bonus(p, cfg, st, 1, ctx)
	check_eq(Missions.chests(p), 1, "a stamp")
	check_eq(p.gold - gold, int(cfg.all_bonus.gold), "chest gold")
	check(p.cosmetics.has(str(st.cosmetics.all)), "and the style")
	check(not e.has("week"))
	p.settings["daily_chests"] = 6
	var q := Missions.today(p, cfg, "2026-12-24", [], ctx)
	q.done = q.ids.duplicate()
	var g2 := p.gold
	var w := Missions.claim_bonus(p, cfg, q, 1, ctx)
	check(bool(w.get("week", false)), "the 7th chest")
	check(p.gold - g2 >= int(cfg.all_bonus.gold) + int(cfg.week.gold), "pays the week prize")


func test_campaign_first_day_of_dailies_is_easy() -> void:
	var d := GameData.load_all()
	var cfg: Dictionary = d.missions.daily_campaign
	var p := Profile.new()
	var ctx := {"weapons": ["bolt"], "virulence": 1, "cosmetics": d.cosmetics, "new_player": true}
	var st := Missions.today(p, cfg, "2026-12-23", [], ctx)
	check_eq(st.ids, cfg.first_day_ids, "three easy ones")


# 2026-12-23: the Handbook covers every organ's germ and boss, has no Classic
# mode page, and the campaign never says "Virulence" for unlocks.
func test_campaign_handbook_and_wording() -> void:
	var d := GameData.load_all()
	GameData.apply_overhaul(d, true)
	GameData.apply_campaign_wording(d)
	var p := Profile.new()
	var ids := {}
	for c in Handbook.categories(d, p, true):
		for e in c.entries:
			ids[e.id] = e
	for want in ["g_t_worm", "g_t_puffer", "g_b_brain", "g_b_blood"]:
		check(ids.has(want), "handbook page %s" % want)
	check(bool(ids.get("g_b_brain", {}).get("locked", false)), "a later organ's boss is locked at the start")
	check(not ids.has("m_classic"), "no Classic page in the campaign")
	check_eq(str(d.difficulty.name), "Difficulty")
	for it in d.cosmetics.items:
		check(not str(it.get("unlock", {}).get("text", "")).contains("Virulence"), "stage wording: %s" % it.id)


func _fresh_stage(k: int) -> World:
	var d := GameData.load_all()
	GameData.apply_crazygames_build(d, true)
	GameData.apply_overhaul(d, true)
	var sd := GameData.apply_stage(d, k)
	GameData.apply_deck(sd, GameData.stage_weapons(d, k, []))
	var w := World.new(sd, 77, {})
	w.emit_events = false
	return w


func test_a_stage_opens_with_germs_around_you() -> void:
	var w := _fresh_stage(0)
	for i in 6:
		w.step(1.0 / 30.0, Vector2.ZERO)
	var close := 0
	for p in w.e_pos:
		close += 1 if p.distance_to(w.p_pos) < 460.0 else 0
	check(close >= 30, "the opening rings use their radius (%d germs close by)" % close)


func test_the_crowd_refills_after_a_clear() -> void:
	var w := _fresh_stage(0)
	w.bal.debug["invincible"] = true
	w.time = 60.0
	var want := w.director.crowd_floor(60.0)
	check(want >= 40.0, "minute two has a minimum crowd (%.0f)" % want)
	w.director.budget_mult = 1.0
	var n := 0
	for i in 8:  # orders only: nobody dies in between
		for o in w.director.update(0.3, 60.0, 0):
			n += int(o.count)
	check(n >= 30, "an empty screen gets a crowd in about 2 s (%d ordered)" % n)
	w.director.no_elites = true  # a boss is up
	w.director.budget = 0.0
	w.director._next_pick = {}
	var quiet := w.director.update(0.3, 60.0, 0).filter(func(o: Dictionary) -> bool: return int(o.count) == 7)
	check(quiet.is_empty(), "no refill during a boss fight")


func test_streak_prizes_are_spread_out_and_never_taken_back() -> void:
	var d := GameData.load_all()
	var rainbow := Cosmetics.find(d.cosmetics, "rainbow")
	var had := Profile.new()
	had.stats["best_streak"] = 667
	had.achievements["streak_500"] = 1  # earned at the old goal
	GameData.apply_overhaul(d, true)
	GameData.apply_campaign_wording(d)
	var goals: Array = d.online.achievements.filter(func(a: Dictionary) -> bool: return str(a.stat) == "best_streak").map(func(a: Dictionary) -> int: return int(a.goal))
	check_eq(goals, [300, 1500, 4000])
	rainbow = Cosmetics.find(d.cosmetics, "rainbow")
	check_eq(int(rainbow.unlock.goal), 4000, "the prize follows its trophy")
	check(Cosmetics.earned(rainbow, had), "a save that already had it keeps it")
	var fresh := Profile.new()
	fresh.stats["best_streak"] = 667
	check(not Cosmetics.earned(rainbow, fresh), "a new player still has it to chase")


func test_every_relapse_stage_has_symptoms() -> void:
	# B-027: Relapse Brain copied the first Brain's "off".
	var d := _ov()
	for k in GameData.stage_list(d).size():
		var w := World.new(GameData.apply_stage(d, k), 1)
		check_eq(w.sym_on, bool(GameData.stage_def(d, k).get("relapse", false)), "stage %d" % (k + 1))


func test_viral_memory_is_sold_once_swarm_is_open() -> void:
	var d := _ov()
	var p := Profile.new()
	var sold := func() -> bool: return GameData.shop_items(d, p).any(func(m: Dictionary) -> bool: return m.id == "meta_convert")
	check(not sold.call(), "not before Swarm")
	p._record("classic").virulence = int(Campaign.feature(d, "swarm").stage)
	check(sold.call(), "with Swarm")


func test_a_dead_boss_leaves_no_moves_behind() -> void:
	# B-029: her slam's warning ring stayed on the floor in modes that go on after her.
	var w := World.new(GameData.apply_mode(_ov(), "swarm"), 3)
	w._add_enemy("boss", w.p_pos + Vector2(200, 0))
	w.boss_slam = 1
	w.boss_phase = 3
	w.daughter_spawned = true
	w._damage(0, 1.0e6, Vector2.ZERO)
	w._process_dead()
	check(w.boss_killed, "she died")
	check_eq([w.boss_slam, w.boss_sig, w.boss_phase, w.daughter_spawned], [0, 0, 1, false])


func test_a_popped_germ_gets_no_last_shot() -> void:
	var w := World.new(GameData.apply_mode(_ov(), "classic"), 5)
	w._add_enemy("spitter", w.p_pos + Vector2(200, 0))
	w.e_timer[0] = 0.0
	w._damage(0, 1.0e6, Vector2.ZERO)
	w._rebuild_grid()
	w._update_enemies(1.0 / 60.0)
	check_eq(w.s_pos.size(), 0)
