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
