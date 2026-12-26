extends TestCase
## The bug sweep of 2026-12-26 (docs/BUGS.md B-015..): what the campaign
## promises, sells or unlocks must do something there. The slow version, every
## step of every perk played out, is tools/qa/perk_audit.gd.


func _camp() -> Dictionary:
	var d := GameData.load_all()
	GameData.apply_crazygames_build(d, true)
	GameData.apply_overhaul(d, true)
	return d


func _world(d: Dictionary, stage: int, lab: Dictionary = {}, meta: Dictionary = {}) -> World:
	var sd := GameData.apply_stage(d, stage)
	GameData.apply_deck(sd, GameData.stage_weapons(d, 5, []))
	var w := World.new(sd, 9, Progression.run_bonus(d, meta, lab))
	w.emit_events = false
	return w


## Which of the first `n` level-ups are MUTATIONs.
func _mutations(w: World, n: int) -> Array:
	var out := []
	for k in n:
		w.grant_level()
		if not w.open_banked():
			break
		if w.mutation_all or w.mutated_offer != "":
			out.append(k + 1)
		w.choose_upgrade(w.offers[0])
	return out


func test_mutations_come_only_from_the_lab() -> void:
	var d := _camp()
	for k in GameData.stage_list(d).size():
		check_eq(_mutations(_world(d, k), 8), [], "stage %d gives nobody free MUTATIONs (B-015)" % (k + 1))
	check_eq(_mutations(_world(d, 0, {"gen_mutation": 1}), 7), [3, 6], "the keystone: every 3rd level-up")


func test_respec_removes_every_perk() -> void:
	var d := _camp()
	var p := Profile.new()
	p.lab = Lab.full_owned(d.lab)
	p.gold = 100000
	var spent := Lab.spent(d.lab, p.lab)
	check_eq(p.respec_lab(d.lab, 50), spent, "every Gene back")
	check_eq(Progression.run_bonus(d, {}, p.lab), {}, "and no bonus left")
	check(Campaign.feature_open(d, p, "lab", 0), "the Lab stays open with the Genes in it")


func test_an_older_copy_cannot_undo_a_respec() -> void:
	var d := _camp()
	var old := Profile.new()  # the cloud copy, saved before the respec
	old.lab = {"gen_mutation": 1, "tox_burst": 3}
	old.updated_at = 100
	var mine := Profile.from_dict(old.to_dict())
	mine.gold = 100000
	mine.respec_lab(d.lab, 200)
	var genes := mine.genes
	var m := Profile.merge(mine, old, d.lab)
	check_eq(m.lab, {}, "refunded nodes don't come back (B-019)")
	check_eq(m.genes, genes)
	old.updated_at = 300  # played on the other device after the respec here
	check_eq(int(Profile.merge(mine, old, d.lab).lab.get("tox_burst", 0)), 3, "a newer copy's nodes count")


func test_merge_keeps_stars_from_both_copies() -> void:
	var a := Profile.new()
	var b := Profile.new()
	a.updated_at = 2
	a.settings["stage_stars"] = {"wound": [true, false, false]}
	b.settings["stage_stars"] = {"wound": [true, true, false], "blood": [true, false, true]}
	var got: Dictionary = Profile.merge(a, b).settings.stage_stars
	check_eq(got.wound, [true, true, false])
	check_eq(got.blood, [true, false, true])


func test_every_stasis_level_adds_something() -> void:
	var d := _camp()
	var last := ""
	for lab_lv in range(0, 4):  # the campaign's free level sits under the Lab's (Main._free_abilities)
		var t := Lab.ability_text(d.lab, "stasis", lab_lv + 1)
		check(t != last, "Lab level %d of Stasis changes it (B-017): %s" % [lab_lv, t])
		last = t


func test_overclock_helps_past_the_cap() -> void:
	check_near(World.haste_mult(0.3), 0.7, 0.0001)
	check_near(World.haste_mult(0.65), 0.35, 0.0001, "the shop and the cards reach the old cap")
	check(World.haste_mult(0.85) < 0.3, "Overclock on top still speeds weapons up (B-018)")


func test_mitosis_does_not_age_mines() -> void:
	var d := _camp()
	var ages := []
	for clone in [false, true]:
		var w := _world(d, 0)
		w._apply_level("mines")
		w.cheat_no_spawn = true
		w.equip_ability("mitosis", 1)
		w.mine_pos.append(Vector2(5000, 0))
		w.mine_t.append(0.0)
		if clone:
			w.ab_kills = w.ability_cost()
			check(w.use_ability())
		for i in 30:
			w.step(1.0 / 30.0, Vector2.ZERO)
		ages.append(w.mine_t[0])
	check_near(ages[1], ages[0], 0.0001, "the clone doesn't run your mines a second time (B-016)")


## Every goal a player is shown can be met: no one-weapon decks, no old tutorial.
func test_every_unlock_can_be_earned_in_the_campaign() -> void:
	var d := _camp()
	GameData.apply_campaign_wording(d)
	var goals := []
	for it in d.cosmetics["items"]:
		if it.get("unlock", {}).has("stat"):
			goals.append([it.id, str(it.unlock.stat)])
	for a in d.online.achievements:
		goals.append([a.id, str(a.stat)])
	for g in goals:
		for bad in ["w_solo", "solo_", "deck_wins", "_prologue"]:
			check(not str(g[1]).contains(bad), "%s asks for %s, which the campaign can't give (B-020)" % g)
	var p := Profile.new()
	var it := Cosmetics.find(d.cosmetics, "bolt_mastery")
	p.weapon_stat("bolt").solo_wins = 1
	check(Cosmetics.earned(it, p), "won by its old goal: stays yours")
	p.weapon_stat("bolt").solo_wins = 0
	check(not Cosmetics.earned(it, p))
	p.weapon_stat("bolt").wins = 5
	check(Cosmetics.earned(it, p))


func test_lab_texts_read_right() -> void:
	var d := _camp()
	check_eq(Lab.effect_text(Lab.find(d.lab, "mem_last_stand"), 1), "20% less damage below 30% HP")
	check(Lab.effect_text(Lab.find(d.lab, "tox_overkill"), 3).begins_with("100%"), "not 102%")
	check_eq(Lab.effect_text(Lab.find(d.lab, "gen_reroll"), 1), "+1 free level-up reroll per run")
	check(Lab.effect_text(Lab.find(d.lab, "gen_reroll"), 2).begins_with("+2 free level-up rerolls"))


func test_quitting_as_the_boss_breaks_apart_is_a_win() -> void:
	var d := _camp()
	var w := _world(d, 0)
	check(not w.cure_running())
	w._cure_t = 1.0
	check(w.cure_running())


func test_guide_matches_the_campaign() -> void:
	var d := _camp()
	var p := Profile.new()
	p.onboarding = {"prologue_done": true, "all": true}
	var locked_modes := 0
	for c in Handbook.categories(d, p, true):
		for e in c.entries:
			if str(c.id) == "weapons":
				check(not str(e.get("status", "")).contains("Arsenal"), "%s: no Arsenal to buy it in (B-021)" % e.title)
			check(not (str(e.body) + str(e.locked_text)).to_lower().contains("the the "), "%s reads right" % e.title)
			if str(e.kind) == "mode":
				locked_modes += 1 if e.locked else 0
			if str(e.id) == "w_lash":
				check_eq(str(e.status), "Clear Stage 1 (the Wound) to unlock it")
	check_eq(locked_modes, 3, "side modes are locked until their stage")
	p._record("classic").virulence = 4
	for c in Handbook.categories(d, p, true):
		for e in c.entries:
			if str(e.kind) in ["mode", "weapon"]:
				check(not e.locked and str(e.get("status", "Owned")) == "Owned", "%s is open after Stage 4" % e.title)
