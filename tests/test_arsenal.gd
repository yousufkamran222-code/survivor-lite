extends TestCase
## The weapon deck (crazygamesv2 V3): Arsenal rules, Profile v9 (bought
## weapons), GameData.apply_deck and the World's offer pool.


## Today's data plus one weapon that costs gold behind a challenge (a test
## stand-in for the new weapons that come later).
func _d() -> Dictionary:
	var d := data().duplicate(true)
	var extra: Dictionary = Arsenal.def_of(d.upgrades, "chain").duplicate(true)
	extra.id = "testgun"
	extra.name = "Test Gun"
	extra["arsenal"] = {"gold": 500, "stat": "bosses", "goal": 3, "text": "Defeat the Mother Cell 3 times"}
	d.upgrades.append(extra)
	return d


func test_the_four_weapons_are_free_and_equipped() -> void:
	var d := data()
	var p := Profile.new()
	var free := Arsenal.weapons(d.upgrades).filter(func(u: Dictionary) -> bool: return Arsenal.is_free(u))
	check_eq(free.size(), 4, "the original four are free")
	for u in Arsenal.weapons(d.upgrades):
		check(Arsenal.owns(d.upgrades, p, u.id) == Arsenal.is_free(u), "%s owned from the start only if free" % u.id)
	var deck := Arsenal.deck(d.upgrades, p, str(d.balance.start_weapon), 4)
	check_eq(deck.size(), 4, "default deck: everything")
	check_eq(deck[0], str(d.balance.start_weapon), "starting weapon first")


func test_toggle_keeps_one_to_four() -> void:
	var d := data()
	var p := Profile.new()
	var s := str(d.balance.start_weapon)
	check(Arsenal.toggle(d.upgrades, p, "orbit", s, 4), "remove orbit")
	check_eq(Arsenal.deck(d.upgrades, p, s, 4), ["bolt", "nova", "chain"], "orbit removed")
	check(Arsenal.toggle(d.upgrades, p, "nova", s, 4))
	check(Arsenal.toggle(d.upgrades, p, "chain", s, 4))
	check_eq(Arsenal.deck(d.upgrades, p, s, 4), ["bolt"])
	check(not Arsenal.toggle(d.upgrades, p, "bolt", s, 4), "never empty")
	check(Arsenal.toggle(d.upgrades, p, "orbit", s, 4))
	check(Arsenal.set_start(d.upgrades, p, "orbit", s, 4))
	check_eq(Arsenal.deck(d.upgrades, p, s, 4), ["orbit", "bolt"], "orbit starts")
	check(not Arsenal.toggle(d.upgrades, p, "nope", s, 4), "unknown weapon")


func test_place_swaps_moves_and_replaces() -> void:
	var d := _d()
	var p := Profile.new()
	p.weapons["testgun"] = 1
	var s := "bolt"
	check_eq(Arsenal.deck(d.upgrades, p, s, 4), ["bolt", "orbit", "nova", "chain"])
	check(Arsenal.place(d.upgrades, p, "chain", 0, s, 4), "equipped: moves to START")
	check_eq(Arsenal.deck(d.upgrades, p, s, 4), ["chain", "orbit", "nova", "bolt"], "the two swap")
	check(Arsenal.place(d.upgrades, p, "testgun", 1, s, 4), "full deck: replaces that slot")
	check_eq(Arsenal.deck(d.upgrades, p, s, 4), ["chain", "testgun", "nova", "bolt"], "orbit left the deck")
	check(not Arsenal.place(d.upgrades, p, "chain", 0, s, 4), "already there")
	check(Arsenal.toggle(d.upgrades, p, "nova", s, 4))
	check(Arsenal.place(d.upgrades, p, "orbit", 3, s, 4), "an empty slot past the end: appended")
	check_eq(Arsenal.deck(d.upgrades, p, s, 4), ["chain", "testgun", "bolt", "orbit"])
	check(Arsenal.toggle(d.upgrades, p, "orbit", s, 4))
	check(Arsenal.place(d.upgrades, p, "chain", 3, s, 4), "equipped onto an empty slot: moves to the end")
	check_eq(Arsenal.deck(d.upgrades, p, s, 4), ["bolt", "testgun", "chain"])
	check(not Arsenal.place(d.upgrades, p, "lash", 0, s, 4), "not owned")
	check(not Arsenal.place(d.upgrades, p, "bolt", 4, s, 4), "no such slot")


func test_slots_cap() -> void:
	var d := _d()
	var p := Profile.new()
	p.weapons["testgun"] = 1
	check_eq(Arsenal.deck(d.upgrades, p, "bolt", 4).size(), 4)
	check(not Arsenal.toggle(d.upgrades, p, "testgun", "bolt", 4), "deck full")


func test_buy_needs_challenge_and_gold() -> void:
	var d := _d()
	var p := Profile.new()
	p.gold = 1000
	check_eq(Arsenal.status(d.upgrades, p, "testgun"), "locked")
	check(not Arsenal.buy(d.upgrades, p, "testgun", 4, 1), "challenge not met")
	p.stats.bosses = 3
	check_eq(Arsenal.status(d.upgrades, p, "testgun"), "buyable")
	p.gold = 100
	check(not Arsenal.buy(d.upgrades, p, "testgun", 4, 1), "not enough gold")
	p.gold = 600
	check(Arsenal.toggle(d.upgrades, p, "chain", "bolt", 4), "make room")
	check(Arsenal.buy(d.upgrades, p, "testgun", 4, 7))
	check_eq(p.gold, 100)
	check_eq(Arsenal.status(d.upgrades, p, "testgun"), "owned")
	check(Arsenal.deck(d.upgrades, p, "bolt", 4).has("testgun"), "equipped when there is room")
	check(not Arsenal.buy(d.upgrades, p, "testgun", 4, 8), "only once")


func test_save_keeps_bought_weapons() -> void:
	var p := Profile.new()
	p.weapons["testgun"] = 5
	p.settings["deck"] = ["testgun", "bolt"]
	var q := Profile.from_dict(JSON.parse_string(JSON.stringify(p.to_dict())))
	check_eq(int(q.weapons.get("testgun", 0)), 5)
	check_eq(q.settings.deck, ["testgun", "bolt"])
	var old := p.to_dict()
	old.erase("weapons")
	old.version = 8
	check(Profile.from_dict(old).weapons.is_empty(), "v8 saves: nothing bought, the free four still owned")
	var other := Profile.new()
	other.updated_at = p.updated_at + 10
	check(Profile.merge(p, other).weapons.has("testgun"), "a merge never loses a bought weapon")


func test_run_offers_only_the_deck() -> void:
	var d := GameData.apply_mode(data(), "classic")
	GameData.apply_deck(d, ["nova", "chain"])
	var w := World.new(d, 3)
	check(w.owned.has("nova") and not w.owned.has("bolt"), "starts with the first deck weapon")
	for k in 40:
		w.xp = w.xp_next
		w.pending_levelups = 1
		w.open_banked()
		for o in w.offers:
			var def: Dictionary = w.upgrade_defs.get(str(o), {})
			check(def.get("type", "") != "weapon" or str(o) in ["nova", "chain"], "offered %s" % str(o))
		if w.state == "levelup":
			w.choose_upgrade(str(w.offers[0]))
	for id in w.owned:
		if w.upgrade_defs[id].type == "weapon":
			check(id in ["nova", "chain"], "owned only deck weapons: %s" % id)


func test_no_deck_means_no_change() -> void:
	var a := GameData.apply_mode(data(), "classic")
	var b := a.duplicate(true)
	GameData.apply_deck(b, [])
	check_eq(a.balance.hash(), b.balance.hash(), "empty deck leaves the run alone")


func test_validation() -> void:
	check(GameData.validate(_d()).is_empty(), str(GameData.validate(_d())))
	var d := _d()
	Arsenal.def_of(d.upgrades, "testgun").arsenal = {"gold": 0, "stat": "nope", "goal": 3}
	var text := str(GameData.validate(d))
	check(text.contains("gold must be"), text)
	check(text.contains("challenge needs"), text)


# ------------------------------------------------ V4: Phago Lash

func _lash_world() -> World:
	var d := GameData.apply_mode(data(), "classic")
	GameData.apply_deck(d, ["lash"])
	var w := World.new(d, 5)
	w.emit_events = false
	w.bal.debug["invincible"] = true
	return w


func test_lash_never_offered_without_a_deck() -> void:
	var w := World.new(GameData.apply_mode(data(), "classic"), 9)
	check(not w.upgrade_list.any(func(u: Dictionary) -> bool: return u.id == "lash"), "a bought-only weapon stays out of deckless runs")


func test_lash_hits_in_front_not_behind() -> void:
	var w := _lash_world()
	check(w.owned.has("lash"), "the deck's first weapon starts")
	w._add_enemy("brute", w.p_pos + Vector2(80, 0))
	w._add_enemy("brute", w.p_pos + Vector2(-80, 0))
	w._rebuild_grid()
	var hp_front := w.e_hp[0]
	var hp_back := w.e_hp[1]
	w._fire_lash(w.wstats.lash, Vector2.RIGHT)
	check(w.e_hp[0] < hp_front, "front germ hit")
	check_eq(w.e_hp[1], hp_back, "behind the sweep: untouched")
	check(w.e_knock[0].x > 0.0, "shoved away")


func test_maw_bites_all_around_twice() -> void:
	var w := _lash_world()
	w.owned["lash"] = Upgrades.max_level(w.upgrade_defs.lash)
	w.owned["magnet"] = 5
	w.evolved["lash"] = "maw"
	w._recompute_stats()
	check(float(w.wstats.lash.arc) >= 360.0, "full circle")
	w._add_enemy("brute", w.p_pos + Vector2(-90, 0))
	w._rebuild_grid()
	var hp0 := w.e_hp[0]
	w.cooldowns["lash"] = 0.0
	w._update_weapons(1.0 / 60.0)
	var hp1 := w.e_hp[0]
	check(hp1 < hp0, "the germ behind is bitten")
	for k in 12:
		w._update_weapons(1.0 / 60.0)
	check(w.e_hp[0] < hp1, "and bitten again (second snap)")


# ------------------------------------------------ V5: Interferon Mines

func _mine_world() -> World:
	var d := GameData.apply_mode(data(), "classic")
	GameData.apply_deck(d, ["mines"])
	var w := World.new(d, 7)
	w.emit_events = false
	w.bal.debug["invincible"] = true
	return w


func test_mines_drop_arm_and_burst_on_touch() -> void:
	var w := _mine_world()
	check(w.owned.has("mines"))
	w.cooldowns["mines"] = 0.0
	w._update_weapons(1.0 / 60.0)
	check_eq(w.mine_pos.size(), 1, "a mine dropped where you stand")
	var at := w.mine_pos[0]
	w._add_enemy("brute", at + Vector2(10, 0))
	w._rebuild_grid()
	var hp0 := w.e_hp[0]
	w._update_mines(w.wstats.mines, 0.1)
	check_eq(w.mine_pos.size(), 1, "not armed yet: no burst")
	w._update_mines(w.wstats.mines, 0.6)
	check_eq(w.mine_pos.size(), 0, "armed and touched: burst")
	check(w.e_hp[0] < hp0, "the germ was hurt")


func test_mines_cap_drops_the_oldest() -> void:
	var w := _mine_world()
	var cap := int(w.wstats.mines.count)
	for k in cap + 3:
		w.p_pos = Vector2(k * 50.0, 0)
		w.cooldowns["mines"] = 0.0
		w._update_weapons(1.0 / 60.0)
	check_eq(w.mine_pos.size(), cap, "never more than count")
	check(w.mine_pos[0].x > 100.0, "the oldest went first")


func test_cytokine_field_chains() -> void:
	var w := _mine_world()
	w.owned["mines"] = Upgrades.max_level(w.upgrade_defs.mines)
	w.owned["swift"] = 5
	w.evolved["mines"] = "cytokine"
	w._recompute_stats()
	var wm: Dictionary = w.wstats.mines
	for k in 3:
		w.mine_pos.append(Vector2(k * 60.0, 0))
		w.mine_t.append(1.0)
	w.mine_pos.append(Vector2(900, 0))  # far away: stays
	w.mine_t.append(1.0)
	w._mine_burst(wm, 0)
	check_eq(w.mine_pos.size(), 1, "the burst set off the mines it covered, in a chain")
	check_eq(w.mine_pos[0].x, 900.0)


# ------------------------------------------------ V6: Killer T-Cells

func _tc_world() -> World:
	var d := GameData.apply_mode(data(), "classic")
	GameData.apply_deck(d, ["tcells"])
	var w := World.new(d, 11)
	w.emit_events = false
	w.bal.debug["invincible"] = true
	return w


func test_tcells_dart_hit_and_return() -> void:
	var w := _tc_world()
	w._add_enemy("brute", w.p_pos + Vector2(250, 0))
	w._rebuild_grid()
	var hp0 := w.e_hp[0]
	var darted := false
	for k in 90:
		w._update_tcells(w.wstats.tcells, 1.0 / 60.0)
		darted = darted or w.tc_state.has(1)
	check_eq(w.tc_pos.size(), int(w.wstats.tcells.count), "one helper per count")
	check(darted, "a helper darted")
	check(w.e_hp[0] < hp0, "and hit the germ")
	for k in 120:
		w._update_tcells(w.wstats.tcells, 1.0 / 60.0)
	check(w.tc_pos[0].distance_to(w.p_pos) < 120.0, "back beside you")


func test_squadron_pierces() -> void:
	var w := _tc_world()
	w.owned["tcells"] = Upgrades.max_level(w.upgrade_defs.tcells)
	w.owned["multishot"] = 3
	w.evolved["tcells"] = "squadron"
	w._recompute_stats()
	check(int(w.wstats.tcells.count) >= 6, "more helpers")
	for k in 3:
		w._add_enemy("brute", w.p_pos + Vector2(200 + k * 20, 0))
	w._rebuild_grid()
	w._update_tcells(w.wstats.tcells, 0.0)
	w.tc_state[0] = 1
	w.tc_pos[0] = w.p_pos + Vector2(150, 0)
	w.tc_tgt[0] = w.p_pos + Vector2(320, 0)
	for k in 20:
		w._update_tcells(w.wstats.tcells, 1.0 / 60.0)
		if w.tc_state[0] != 1:
			break
	check((w.tc_hit[0] as Array).size() >= 3, "one dart went through the line (%d)" % (w.tc_hit[0] as Array).size())


func test_tcells_clone_does_not_double_step() -> void:
	var w := _tc_world()
	w._update_weapons(1.0 / 60.0)
	var before := w.tc_pos.duplicate()
	w._cloning = true
	w._update_weapons(1.0 / 60.0)
	w._cloning = false
	check_eq(w.tc_pos, before, "the clone's pass leaves the helpers alone")


# ------------------------------------------------ V7: Complement Ray

func _ray_world() -> World:
	var d := GameData.apply_mode(data(), "classic")
	GameData.apply_deck(d, ["ray"])
	var w := World.new(d, 13)
	w.emit_events = false
	w.bal.debug["invincible"] = true
	return w


func test_ray_charges_then_pierces_a_line() -> void:
	var w := _ray_world()
	for k in 3:
		w._add_enemy("brute", w.p_pos + Vector2(150 + k * 120, 0))
	w._add_enemy("brute", w.p_pos + Vector2(250, 200))  # off the line
	w._rebuild_grid()
	var hp := w.e_hp.duplicate()
	w.cooldowns["ray"] = 0.0
	w._update_weapons(1.0 / 60.0)
	check(w.ray_charge > 0.0, "charging first")
	check_eq(w.e_hp, hp, "nothing hit while charging")
	for k in 40:
		w._update_weapons(1.0 / 60.0)
	for k in 3:
		check(w.e_hp[k] < hp[k], "germ %d on the line was hit" % k)
	check_eq(w.e_hp[3], hp[3], "the germ off the line was not")


func test_membrane_attack_fans_three_beams() -> void:
	var w := _ray_world()
	w.owned["ray"] = Upgrades.max_level(w.upgrade_defs.ray)
	w.owned["might"] = 5
	w.evolved["ray"] = "mac"
	w._recompute_stats()
	var fan := deg_to_rad(float(w.wstats.ray.get("fan_deg", 18.0)))
	for a in [-fan, 0.0, fan]:
		w._add_enemy("brute", w.p_pos + Vector2.RIGHT.rotated(a) * 400.0)
	w._rebuild_grid()
	var hp := w.e_hp.duplicate()
	w.ray_dir = Vector2.RIGHT
	w._fire_ray(w.wstats.ray)
	for k in 3:
		check(w.e_hp[k] < hp[k], "beam %d hit its germ" % k)


## Balance pass 1 (2026-11-30): with the overhaul every evolution upgrade has
## 10 tiers to buy, the first free tiers are everyone's (Storm 1, others 2),
## and the new weapons' upgrades show once the weapon is bought.
func test_overhaul_evolution_shop() -> void:
	var base := data()
	var d := data().duplicate(true)
	GameData.apply_overhaul(d, true)
	var evo: Array = d.meta.filter(func(m: Dictionary) -> bool: return str(m.stat).begins_with("evo_"))
	check_eq(evo.size(), 8, "an evolution upgrade per weapon")
	var pw := {}
	for ev in d.evolutions:
		pw[ev.weapon] = float(ev.base_power)
	var old := {}
	for ev in base.evolutions:
		old[ev.weapon] = float(ev.base_power)
	for m in evo:
		var w := str(m.stat).trim_prefix("evo_")
		check_eq(m.costs.size(), 10, "%s: 10 tiers to buy" % w)
		var free := 1 if w == "bolt" else 2
		check_near(pw[w], old[w] + 0.08 * free, 0.0001, "%s: free tiers in the base" % w)
		check(Upgrades.GLOBAL_STATS.has(str(m.stat)), "%s is a known stat" % m.stat)
	check_near(pw.bolt + 0.8, 1.32, 0.0001, "Storm maxes one tier lower than before")
	check_near(pw.orbit + 0.8, 1.56, 0.0001, "the others max where they did")
	check_eq(int(d.meta.filter(func(m: Dictionary) -> bool: return m.id == "meta_evo_orbit")[0].costs[0]), 70, "the two cheapest tiers are the free ones")
	# Old saves: a level above the cap counts as the cap.
	check_near(float(Progression.meta_bonus(d.meta, {"meta_evo_orbit": 12}).evo_orbit), 0.8, 0.0001)
	# Visibility: new weapons' upgrades wait for the weapon.
	var p := Profile.new()
	var ids: Array = GameData.shop_items(d, p).map(func(m: Dictionary) -> String: return str(m.id))
	check(not ids.has("meta_evo_bolt") and not ids.has("meta_evo_lash"), "campaign: hidden until that evolution has happened once")
	p.stats["weapon_stats"] = {"bolt": {"evolutions": 1}, "lash": {"evolutions": 1}}
	ids = GameData.shop_items(d, p).map(func(m: Dictionary) -> String: return str(m.id))
	check(ids.has("meta_evo_bolt") and ids.has("meta_evo_lash"), "seen: shown (a stage weapon counts)")
	# Off: today's shop.
	var off := data().duplicate(true)
	GameData.apply_overhaul(off, false)
	check_eq(off.meta.size(), base.meta.size())
	check_eq(GameData.shop_items(off, p).size(), base.meta.size())


## Balance pass B2 (2026-11-30): with the overhaul a maxed weapon evolves on
## its own; without it the partner passive is still needed.
func test_overhaul_evolves_without_partner() -> void:
	for on in [false, true]:
		var d := data().duplicate(true)
		GameData.apply_overhaul(d, on)
		var w := World.new(d, 3)
		w.emit_events = false
		w.owned["orbit"] = Upgrades.max_level(w.upgrade_defs["orbit"])
		w._recompute_stats()
		check_eq(w.ready_evolutions().has("orbit"), on, "overhaul %s: maxed Antibodies alone is ready" % on)
		w.owned["vitality"] = 1
		check(w.ready_evolutions().has("orbit"), "with the partner it is always ready")
		var opts := Onboarding.prologue_opts(d, Profile.new())
		var t := Tutorial.new([], opts)
		var row: Array = t._resolve(["showcase", "partner", "might"])
		check(not row.has("") and row.size() == 3, "Patient Zero never offers an empty card: %s" % [row])
		if on:
			check(w.offer_bias().is_empty() or not w.offer_bias().has(""), "no partner bias")


## Balance pass B3 (2026-11-30): overhaul weapon numbers patch upgrades.json /
## evolutions.json; the patched data still validates and other builds keep theirs.
func test_overhaul_weapon_tuning() -> void:
	var base := data()
	var d := data().duplicate(true)
	GameData.apply_overhaul(d, true)
	check_eq(GameData.validate(d), [], "overhaul data validates")
	var wt: Dictionary = d.balance.overhaul.weapon_tuning
	for id in wt.upgrades:
		var u := Arsenal.def_of(d.upgrades, id)
		check_eq(u.levels, wt.upgrades[id].levels, "%s levels patched" % id)
		if wt.upgrades[id].has("desc"):
			check_eq(u.desc.size(), u.levels.size(), "%s: one line per level" % id)
	check(float(Arsenal.def_of(d.upgrades, "orbit").levels[0].damage) > float(Arsenal.def_of(base.upgrades, "orbit").levels[0].damage), "Antibodies buffed")
	var off := data().duplicate(true)
	GameData.apply_overhaul(off, false)
	check_eq(Arsenal.def_of(off.upgrades, "orbit").levels, Arsenal.def_of(base.upgrades, "orbit").levels, "other builds unchanged")


## 2026-11-30: with the overhaul Disinfection is the default and open from
## the start; Classic unlocks later. Other builds keep Classic first.
func test_overhaul_disinfection_first() -> void:
	var p := Profile.new()
	p.onboarding["prologue_done"] = true
	var on := data().duplicate(true)
	GameData.apply_overhaul(on, true)
	check_eq(GameData.default_mode(on), "infection")
	check(Onboarding.unlocked(on, p, "infection"), "Disinfection open at 0 runs")
	check(not Onboarding.unlocked(on, p, "classic"), "Classic waits")
	p.stats.runs = 3
	check(Onboarding.unlocked(on, p, "classic"), "Classic after 3 runs")
	var off := data().duplicate(true)
	GameData.apply_overhaul(off, false)
	check_eq(GameData.default_mode(off), "classic")
	p.stats.runs = 0
	check(Onboarding.unlocked(off, p, "classic") and not Onboarding.unlocked(off, p, "infection"), "other builds unchanged")


## First toy (2026-11-30): the bought weapons form a cheap ladder (Mines after
## 2 runs for 200 gold first); buying always equips (a full deck swaps out its
## last weapon, never START) and marks it for the next run's first card.
func test_first_toy() -> void:
	var d := data()
	var p := Profile.new()
	check_eq(Arsenal.next_toy(d.upgrades, p), "mines", "the cheapest weapon is the first toy")
	check_eq(Arsenal.status(d.upgrades, p, "mines"), "locked")
	p.stats.runs = 2
	p.gold = 250
	check_eq(Arsenal.status(d.upgrades, p, "mines"), "buyable", "after 2 runs")
	check(Arsenal.buy(d.upgrades, p, "mines", 4, 5))
	var deck := Arsenal.deck(d.upgrades, p, "bolt", 4)
	check_eq(deck.size(), 4)
	check(deck.has("mines") and deck[0] == "bolt", "swapped in, START kept: %s" % [deck])
	check_eq(str(p.settings.get("fresh_weapon", "")), "mines")
	check_eq(Arsenal.next_toy(d.upgrades, p), "tcells", "then the next cheapest")


## The deck bonus (balance.deck_bonus, Yousuf 2026-12-04): fewer equipped
## weapons, more gold; a tier's stats ride on the run bonus like the shop's.
func test_deck_bonus_tiers() -> void:
	var d := data()
	var bal: Dictionary = d.balance
	var g := []
	for n in range(1, int(bal.upgrades.max_weapons) + 1):
		g.append(float(Arsenal.bonus_stats(bal, n).get("gold_gain", 0.0)))
	for k in range(1, g.size()):
		check(g[k] < g[k - 1], "fewer weapons pay more gold: %s" % str(g))
	check_eq(g[g.size() - 1], 0.0, "a full deck has no bonus")
	check_eq(Arsenal.bonus_text(bal, {"gold_gain": 0.4}), "+40% gold")
	check_eq(Arsenal.bonus_text(bal, {}), "")
	check_eq(Arsenal.bonus_text(bal, {"gold_gain": 0.6, "free_rerolls": 2}), "+60% gold, +2 rerolls")
	check_eq(Arsenal.bonus_text(bal, {"free_rerolls": 1}), "+1 reroll")
	check_eq(int(Arsenal.bonus_stats(bal, 1).get("free_rerolls", 0)), 2, "a solo deck: 2 free rerolls")
	var d1 := GameData.apply_mode(d, "classic")
	check_eq(World.new(d1, 1, Arsenal.add_bonus({}, d1.balance, 1)).free_rerolls, 2, "and the run has them")
	var run := {"gold_gain": 0.1, "might": 0.05}
	Arsenal.add_bonus(run, bal, 1)
	check(is_equal_approx(float(run.gold_gain), 0.1 + g[0]), "added on top of the shop's gold")
	check_eq(float(run.might), 0.05, "other stats untouched")
	check(Arsenal.bonus_tier({}, 1).is_empty(), "no deck_bonus data: no bonus")


## It reaches the run's gold: a 1-weapon run pays its tier more than a full deck.
func test_deck_bonus_pays_in_the_run() -> void:
	var d := GameData.apply_mode(data(), "classic")
	var solo := World.new(d, 3, Arsenal.add_bonus({}, d.balance, 1))
	var full := World.new(d, 3, Arsenal.add_bonus({}, d.balance, 4))
	for w in [solo, full]:
		w.kills = 300
		w.time = 180.0
	var gs := solo.run_gold_now()
	var gf := full.run_gold_now()
	check(gs > gf, "solo deck %d gold vs full %d" % [gs, gf])


func test_deck_bonus_validation() -> void:
	var d := data().duplicate(true)
	d.balance.deck_bonus.tiers.append({"weapons": 2, "stats": {"nonsense": 1.0}})
	var errs := GameData.validate(d)
	check(errs.any(func(e: String) -> bool: return e.contains("repeated")), "a repeated tier is caught")
	check(errs.any(func(e: String) -> bool: return e.contains("unknown stat")), "an unknown stat is caught")


## Decks of 1-2 weapons (deck_bonus weapon_offers, hidden): their weapons are
## offered more often, so a solo weapon isn't buried under the passives.
func test_small_deck_offers_its_weapons_more() -> void:
	var base := GameData.apply_mode(data(), "classic")
	var counts := {}
	for n in [1, 2, 4]:
		var d := base.duplicate(true)
		var all := ["bolt", "orbit", "nova", "chain"]
		GameData.apply_deck(d, all.slice(0, n))
		var w := World.new(d, 11)
		var mult := float(w.offer_bias().get("bolt", 1.0))
		check_eq(mult, float(Arsenal.bonus_tier(d.balance, n).get("weapon_offers", 1.0)), "%d weapons: bolt offer weight" % n)
		var hit := 0
		for k in 400:
			if w._roll().has("bolt"):
				hit += 1
		counts[n] = hit
	check(counts[1] > counts[4] * 1.8, "solo bolt offered far more often: %s" % str(counts))
	check(counts[2] > counts[4], "duo too: %s" % str(counts))
