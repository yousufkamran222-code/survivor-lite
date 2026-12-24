extends TestCase
## Cosmetics (data/cosmetics.json, Cosmetics, Profile v7): unlock rules,
## buying, equipping, the developer toggle, saves and merges.


func cfg() -> Dictionary:
	return data().cosmetics


func test_data_is_valid_and_v1_sized() -> void:
	var errors := GameData.validate(data())
	check(errors.is_empty(), str(errors))
	var c := cfg()
	check_eq(c.categories.size(), 6)
	check_eq(Cosmetics.unlock_type(Cosmetics.find(c, str(c.defaults.shape))), "free")
	for cat in ["skin", "weapon", "pop", "trail"]:
		var n := Cosmetics.items(c, cat).size()
		if cat == "weapon":  # WD D3: counted per weapon tab
			for w in Cosmetics.ALL_WEAPONS:
				n = Cosmetics.weapon_items(c, w).size()
				check(n >= 5 and n <= 16, "%s has %d styles" % [w, n])
			continue
		check(n >= 6 and n <= 16, "%s has %d items" % [cat, n])
		check_eq(Cosmetics.unlock_type(Cosmetics.find(c, str(c.defaults[cat]))), "free")
	for it in c.items:
		check(not it.has("stats") and not it.get("look", {}).has("damage"), "cosmetics never carry stats")


func test_shape_and_colour_are_separate_choices() -> void:
	var p := Profile.new()
	check_eq(Cosmetics.equipped(cfg(), p, "shape"), "shape_bandana", "Bandana is the default")
	check(Cosmetics.equip(cfg(), p, "shape_original"), "Original is free")
	p.cosmetics["ember"] = 1
	check(Cosmetics.equip(cfg(), p, "ember"))
	check_eq(Cosmetics.equipped(cfg(), p, "shape"), "shape_original", "a colour keeps your shape")
	var look := Cosmetics.look(cfg(), p)
	check_eq(HeroArt.shape_of(look.shape), "original")
	check_eq(str(look.skin.body), str(Cosmetics.find(cfg(), "ember").look.body))


func test_shapes_open_with_stage_clears() -> void:
	var p := Profile.new()
	for id in ["shape_cover", "shape_visor", "shape_amoeba"]:
		check(not Cosmetics.equip(cfg(), p, id), "%s starts locked" % id)
	var k := 0
	for id in ["shape_cover", "shape_visor", "shape_amoeba"]:
		k += 1
		p._record("classic")["virulence"] = k  # stage k cleared
		check(Cosmetics.is_unlocked(Cosmetics.find(cfg(), id), p), "%s opens at stage %d" % [id, k])
		var next := ["shape_visor", "shape_amoeba", ""][k - 1] as String
		if next != "":
			check(not Cosmetics.is_unlocked(Cosmetics.find(cfg(), next), p))
	var side := Profile.new()
	side._record("swarm")["virulence"] = 5
	check(not Cosmetics.is_unlocked(Cosmetics.find(cfg(), "shape_cover"), side), "only stage clears open shapes")


func test_an_older_save_keeps_its_colour_and_gets_the_default_shape() -> void:
	var p := Profile.from_dict({"version": Profile.VERSION, "cosmetics": {"ember": 1}, "settings": {"cosmetics": {"skin": "ember"}}})
	check_eq(Cosmetics.equipped(cfg(), p, "skin"), "ember")
	check_eq(Cosmetics.equipped(cfg(), p, "shape"), "shape_bandana")


func test_every_shape_and_colour_has_what_it_is_drawn_with() -> void:
	var shapes := Cosmetics.items(cfg(), "shape")
	check_eq(shapes.size(), Cosmetics.SHAPES.size())
	for it in shapes:
		check_eq(HeroArt.shape_of(it.look), str(it.look.shape), str(it.id))
		var at: Array = HeroArt.nucleus(str(it.look.shape), {"head": Vector2.LEFT, "ang": PI}, 20.0)
		check((at[0] as Vector2).length() < 20.0 and float(at[1]) > 0.0, "%s keeps its nucleus inside" % it.id)
	for it in Cosmetics.items(cfg(), "skin"):
		for key in ["body", "nucleus", "band", "visor"]:
			check(Color.html_is_valid(str(it.look.get(key, ""))), "%s needs a %s colour" % [it.id, key])


func test_validation_catches_bad_items() -> void:
	var d := data().duplicate(true)
	d.cosmetics.items.append({"id": "white", "cat": "hat", "name": "x", "unlock": {"type": "gold", "cost": 0}})
	var errors := GameData.validate(d)
	var text := str(errors)
	check(text.contains("duplicated"), text)
	check(text.contains("unknown category"), text)
	check(text.contains("gold cost"), text)


func test_defaults_are_equipped_on_a_new_profile() -> void:
	var p := Profile.new()
	check_eq(Cosmetics.equipped(cfg(), p, "skin"), "white")
	check_eq(Cosmetics.equipped(cfg(), p, "weapon"), "standard")
	check_eq(Cosmetics.equipped(cfg(), p, "pop"), "goo")
	check_eq(Cosmetics.equipped(cfg(), p, "trail"), "afterimage")
	var look := Cosmetics.look(cfg(), p)
	check(look.has("skin") and look.has("weapon") and look.has("pop") and look.has("trail"))


func test_buy_with_gold() -> void:
	var p := Profile.new()
	p.gold = 1000
	check_eq(Cosmetics.buy(cfg(), p, "mint", 5), 0, "too poor")
	check_eq(p.gold, 1000)
	p.gold = 2000
	check_eq(Cosmetics.buy(cfg(), p, "mint", 5), 1200)
	check_eq(p.gold, 800)
	check(Cosmetics.is_unlocked(Cosmetics.find(cfg(), "mint"), p))
	check_eq(Cosmetics.buy(cfg(), p, "mint", 6), 0, "never twice")
	check_eq(Cosmetics.buy(cfg(), p, "golden", 6), 0, "prestige items can't be bought")
	check_eq(p.gold, 800)


func test_equip_only_unlocked() -> void:
	var p := Profile.new()
	check(not Cosmetics.equip(cfg(), p, "golden"), "locked")
	check_eq(Cosmetics.equipped(cfg(), p, "skin"), "white")
	p.gold = 5000
	Cosmetics.buy(cfg(), p, "ember", 1)
	check(Cosmetics.equip(cfg(), p, "ember"))
	check_eq(Cosmetics.equipped(cfg(), p, "skin"), "ember")
	check_eq(Cosmetics.equipped(cfg(), p, "pop"), "goo", "other categories untouched")


func test_challenges_and_prestige_come_from_stats() -> void:
	var p := Profile.new()
	var pix := Cosmetics.find(cfg(), "pixels")  # 5,000 kills
	check(not Cosmetics.earned(pix, p))
	p.stats.kills = 2500
	check_near(Cosmetics.progress(pix, p), 0.5)
	check_eq(Cosmetics.progress_text(pix, p), "2,500 / 5,000")
	p.stats.kills = 5000
	check(Cosmetics.earned(pix, p))
	var gold := Cosmetics.find(cfg(), "golden")  # Virulence 10 in any mode
	p._record("swarm").virulence = 9
	check(not Cosmetics.earned(gold, p))
	p._record("classic").virulence = 10
	check(Cosmetics.earned(gold, p))


func test_newly_earned_around_a_run() -> void:
	var p := Profile.new()
	p.stats.kills = 4990
	var before := Cosmetics.earned_ids(cfg(), p)
	p.record_run({"mode": "classic", "won": false, "time": 60.0, "kills": 20, "level": 3, "elites": 0, "chests": 0,
		"evolved_ids": [], "conversions": 0, "dashes": 0, "boss_killed": false, "kills_by_type": {}, "infected_pct": 0, "score": 1}, [], 1)
	var fresh := Cosmetics.newly_earned(cfg(), before, Cosmetics.earned_ids(cfg(), p))
	check_eq(fresh.size(), 1)
	check_eq(str(fresh[0].id), "pixels")


func test_dev_toggle_unlocks_all_and_turns_off_cleanly() -> void:
	var p := Profile.new()
	p.settings["dev_all_cosmetics"] = true
	for it in cfg().items:
		check(Cosmetics.is_unlocked(it, p), str(it.id))
	check(Cosmetics.equip(cfg(), p, "golden"))
	check(Cosmetics.equip(cfg(), p, "supernova"))
	check_eq(Cosmetics.equipped(cfg(), p, "skin"), "golden")
	check(p.cosmetics.is_empty(), "nothing is saved as bought")
	p.settings["dev_all_cosmetics"] = false
	check_eq(Cosmetics.equipped(cfg(), p, "skin"), "white", "falls back to the default")
	check_eq(Cosmetics.equipped(cfg(), p, "pop"), "goo")


func test_save_round_trip_and_old_saves() -> void:
	var p := Profile.new()
	p.gold = 3000
	Cosmetics.buy(cfg(), p, "confetti", 7)
	Cosmetics.equip(cfg(), p, "confetti")
	var q := Profile.from_dict(JSON.parse_string(JSON.stringify(p.to_dict())))
	check_eq(int(q.cosmetics.confetti), 7)
	check_eq(Cosmetics.equipped(cfg(), q, "pop"), "confetti")
	check_eq(int(q.to_dict().version), Profile.VERSION)
	var old := Profile.from_dict({"version": 6, "gold": 50})
	check(old.cosmetics.is_empty())
	check_eq(old.gold, 50)
	check_eq(Cosmetics.equipped(cfg(), old, "skin"), "white")


func test_merge_keeps_bought_cosmetics_from_both() -> void:
	var a := Profile.new()
	a.cosmetics["mint"] = 1
	a.updated_at = 10
	var b := Profile.new()
	b.cosmetics["confetti"] = 2
	b.updated_at = 20
	var m := Profile.merge(a, b)
	check(m.cosmetics.has("mint") and m.cosmetics.has("confetti"))


func test_thousands() -> void:
	check_eq(Cosmetics._thousands(0), "0")
	check_eq(Cosmetics._thousands(999), "999")
	check_eq(Cosmetics._thousands(20000), "20,000")
	check_eq(Cosmetics._thousands(1234567), "1,234,567")


func test_looks_use_known_sounds_and_shapes() -> void:
	var sounds: Dictionary = load("res://scripts/autoload/sfx.gd").get_script_constant_map().SOUNDS
	var shapes := ["disc", "square", "star", "heart", "coin", "diamond", "ring"]
	for it in cfg().items:
		var lk: Dictionary = it.get("look", {})
		if it.cat == "pop":
			var snd := str(lk.get("sound", "kill"))
			check(snd == "kill" or sounds.has(snd), "%s: sound %s" % [it.id, snd])
		if lk.has("shape") and it.cat != "shape":  # particle shapes; cell shapes are checked above
			check(shapes.has(str(lk.shape)), "%s: shape %s" % [it.id, lk.shape])
		for k in ["body", "nucleus", "glow", "pattern_color", "cilia_color", "band", "visor", "bolt", "orbit", "nova", "chain", "flash", "ring_color", "color", "evo"]:
			if lk.has(k):
				check(str(lk[k]).begins_with("#"), "%s.%s is a colour" % [it.id, k])


func test_pop_burst_follows_the_style() -> void:
	var pop: Dictionary = Cosmetics.find(cfg(), "confetti").look
	check(CosmeticArt.is_default_pop(Cosmetics.find(cfg(), "goo").look))
	check(not CosmeticArt.is_default_pop(pop))
	var fx := CosmeticArt.pop_burst(pop, Vector2(10, 20), 16.0, Color.RED)
	var n := 0
	for f in fx:
		if f.kind == "pdot":
			n += 1
			check(f.has("flutter"))
	check_eq(n, int(pop.count))
	check(CosmeticArt.splat_color(pop, Color.RED) == null, "confetti leaves no splat")


func test_melody_plays_its_scale_in_order() -> void:
	var pop: Dictionary = Cosmetics.find(cfg(), "melody").look
	var scale: Array = pop.scale
	for n in scale.size() + 2:
		var ps := CosmeticArt.pop_sound(pop, n)
		check_eq(str(ps[0]), "pop_chime")
		check_near(float(ps[1]), float(scale[n % scale.size()]))
		check(not ps[2], "no streak pitch on top of the tune")
	var goo := CosmeticArt.pop_sound(Cosmetics.find(cfg(), "goo").look, 5)
	check_eq(str(goo[0]), "kill")
	check(goo[2], "squelches keep the streak/size pitch")


func test_trails_emit_per_time_not_per_frame() -> void:
	seed(3)
	var flame: Dictionary = Cosmetics.find(cfg(), "flame").look
	var n60 := 0
	for k in 60:
		n60 += CosmeticArt.trail_burst(flame, Vector2.ZERO, Color.WHITE, 0.0, 1.0 / 60.0).size()
	var n120 := 0
	for k in 120:
		n120 += CosmeticArt.trail_burst(flame, Vector2.ZERO, Color.WHITE, 0.0, 1.0 / 120.0).size()
	check_eq(n60, 60 * int(flame.per_frame))
	check(absi(n120 - n60) <= 20, "same trail at 60 and 120 fps (%d vs %d)" % [n60, n120])
	check(CosmeticArt.trail_burst(Cosmetics.find(cfg(), "afterimage").look, Vector2.ZERO, Color.WHITE, 0.0, 0.016).is_empty(), "afterimage = no particles")
	for f in CosmeticArt.trail_burst(Cosmetics.find(cfg(), "sparkle").look, Vector2.ZERO, Color.WHITE, 0.0, 0.1):
		check_eq(str(f.kind), "tdot")


func test_rainbow_skin_changes_colour_over_time() -> void:
	var skin: Dictionary = Cosmetics.find(cfg(), "rainbow").look
	var a := CosmeticArt.body_color(skin, Color.WHITE, 0.0)
	var b := CosmeticArt.body_color(skin, Color.WHITE, 3.0)
	check(not a.is_equal_approx(b))
	var plain := CosmeticArt.body_color(Cosmetics.find(cfg(), "mint").look, Color.WHITE, 3.0)
	check(plain.is_equal_approx(CosmeticArt.body_color(Cosmetics.find(cfg(), "mint").look, Color.WHITE, 0.0)))



# ------------------------------------------------ WD D3: per-weapon styles

func test_old_sets_you_own_own_their_pieces() -> void:
	var p := Profile.new()
	p.cosmetics["frost"] = 3  # bought before D3
	for w in Cosmetics.WEAPONS:
		check(Cosmetics.is_unlocked(Cosmetics.find(cfg(), "frost_" + w), p), "frost_" + w)
	check(not Cosmetics.is_unlocked(Cosmetics.find(cfg(), "inferno_bolt"), p))
	p.gold = 99999
	check_eq(Cosmetics.buy(cfg(), p, "frost_orbit", 4), 0, "already owned through the set")


func test_an_old_equipped_set_still_dresses_its_weapons() -> void:
	var p := Profile.new()
	p.cosmetics["royal"] = 1
	p.settings["cosmetics"] = {"weapon": "royal"}
	check_eq(Cosmetics.equipped_weapon(cfg(), p, "bolt"), "royal_bolt")
	check_eq(Cosmetics.equipped_weapon(cfg(), p, "chain"), "royal_chain")
	check_eq(Cosmetics.equipped_weapon(cfg(), p, "lash"), "standard", "the newer weapons had no set")
	var lk: Dictionary = Cosmetics.look(cfg(), p).weapon
	check_eq(str(lk.bolt), str(Cosmetics.find(cfg(), "royal_bolt").look.color))
	check_eq(str(lk.shapes.bolt), "diamond")
	check(not lk.has("lash"))
	# Picking one weapon's style keeps the others on the old set.
	check(Cosmetics.equip(cfg(), p, "standard", "bolt"))
	check_eq(Cosmetics.equipped_weapon(cfg(), p, "bolt"), "standard")
	check_eq(Cosmetics.equipped_weapon(cfg(), p, "orbit"), "royal_orbit")


func test_styles_go_on_their_own_weapon_only() -> void:
	var p := Profile.new()
	p.gold = 5000
	check(Cosmetics.buy(cfg(), p, "lash_ember", 1) > 0)
	check(not Cosmetics.equip(cfg(), p, "lash_ember", "ray"), "not in another weapon's tab")
	check(Cosmetics.equip(cfg(), p, "lash_ember", "lash"))
	check_eq(Cosmetics.equipped_weapon(cfg(), p, "lash"), "lash_ember")
	check_eq(Cosmetics.equipped_weapon(cfg(), p, "ray"), "standard")
	var lk: Dictionary = Cosmetics.look(cfg(), p).weapon
	check_eq(CosmeticArt.weapon_color(lk, "lash", Color.BLACK, false), Color("#ff7b3a"))
	check_eq(CosmeticArt.weapon_color(lk, "lash", Color.BLACK, true), Color("#ffd166"), "its evolved look")
	check_eq(CosmeticArt.weapon_color(lk, "ray", Color.BLACK, false), Color.BLACK, "others keep their own colour")
	var q := Profile.from_dict(JSON.parse_string(JSON.stringify(p.to_dict())))
	check_eq(Cosmetics.equipped_weapon(cfg(), q, "lash"), "lash_ember", "kept over a save")


func test_shapes_are_per_weapon() -> void:
	var p := Profile.new()
	p.settings["dev_all_cosmetics"] = true
	Cosmetics.equip(cfg(), p, "mines_gilded")
	Cosmetics.equip(cfg(), p, "bolt_mastery")
	var lk: Dictionary = Cosmetics.look(cfg(), p).weapon
	check_eq(CosmeticArt.weapon_shape(lk, "mines"), "coin")
	check_eq(CosmeticArt.weapon_shape(lk, "bolt"), "star")
	check_eq(CosmeticArt.weapon_shape(lk, "orbit"), "disc")
	check_eq(CosmeticArt.weapon_shape({"shape": "heart"}, "orbit"), "heart", "an old single-shape look still works")


func test_mastery_styles_need_a_solo_win_with_that_weapon() -> void:
	for w in Cosmetics.ALL_WEAPONS:
		var it := Cosmetics.find(cfg(), w + "_mastery")
		check(not it.is_empty() and bool(it.get("mastery", false)), "%s has a mastery style" % w)
		check_eq(Cosmetics.unlock_type(it), "challenge")
	var p := Profile.new()
	var m := Cosmetics.find(cfg(), "lash_mastery")
	check(not Cosmetics.earned(m, p))
	p.record_run({"mode": "classic", "won": true, "time": 300.0, "kills": 1, "level": 1, "elites": 0, "chests": 0,
		"evolved_ids": [], "conversions": 0, "dashes": 0, "boss_killed": false, "kills_by_type": {}, "infected_pct": 0, "score": 1,
		"deck": ["lash", "bolt"], "deck_size": 2, "weapons": {"lash": {"kills": 1}}}, [], 1)
	check(not Cosmetics.earned(m, p), "a 2-weapon deck doesn't count")
	p.record_run({"mode": "classic", "won": true, "time": 300.0, "kills": 1, "level": 1, "elites": 0, "chests": 0,
		"evolved_ids": [], "conversions": 0, "dashes": 0, "boss_killed": false, "kills_by_type": {}, "infected_pct": 0, "score": 1,
		"deck": ["lash"], "deck_size": 1, "weapons": {"lash": {"kills": 1}}}, [], 2)
	check(Cosmetics.earned(m, p))
	check(not Cosmetics.earned(Cosmetics.find(cfg(), "ray_mastery"), p))


func test_weapon_styles_validate() -> void:
	var d := data().duplicate(true)
	d.cosmetics.items.append({"id": "x_bad", "cat": "weapon", "weapon": "laser", "name": "x", "unlock": {"type": "gold", "cost": 5}, "look": {}})
	d.cosmetics.items.append({"id": "y_bad", "cat": "weapon", "weapon": "bolt", "set": "nope", "name": "y", "unlock": {"type": "gold", "cost": 5}, "look": {}})
	var text := str(GameData.validate(d))
	check(text.contains("unknown weapon"), text)
	check(text.contains("unknown set"), text)


func test_intros_are_a_free_choice_of_two_and_two_to_earn() -> void:
	var intros := Cosmetics.items(cfg(), "intro")
	check_eq(intros.size(), Cosmetics.INTROS.size())
	var free := intros.filter(func(it: Dictionary) -> bool: return Cosmetics.unlock_type(it) == "free")
	check_eq(free.size(), 2, "Versus and Dive from the start")
	for it in intros:
		check(Cosmetics.INTROS.has(str(it.look.intro)), str(it.id))
	var p := Profile.from_dict({"version": Profile.VERSION})
	check_eq(str(Cosmetics.look(cfg(), p).intro.intro), "versus", "Versus is the default")
	check(not Cosmetics.equip(cfg(), p, "intro_casefile"), "Case File needs Stage 3")
	p.records["classic"] = {"virulence": 3}
	check(Cosmetics.equip(cfg(), p, "intro_casefile"))
	check_eq(str(Cosmetics.look(cfg(), p).intro.intro), "casefile")
