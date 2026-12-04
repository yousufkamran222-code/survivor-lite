extends TestCase
## The Handbook (data/guide.json, Handbook): pages built from game data,
## unlocks from profile stats, NEW markers, device tokens.


func _find(cats: Array, id: String) -> Dictionary:
	for c in cats:
		for e in c.entries:
			if e.id == id:
				return e
	return {}


func _cat(cats: Array, id: String) -> Dictionary:
	for c in cats:
		if c.id == id:
			return c
	return {}


func test_guide_data_is_valid() -> void:
	check(GameData.validate(data()).is_empty(), str(GameData.validate(data())))
	var bad := data().duplicate(true)
	bad.guide.categories[0].entries.append({"id": "move", "title": "x", "body": "y", "unlock": {"stat": "nope"}})
	var errs := GameData.validate(bad)
	check(errs.any(func(s: String) -> bool: return s.contains("duplicate id")), str(errs))
	check(errs.any(func(s: String) -> bool: return s.contains("unknown stat")), str(errs))


func test_every_weapon_has_a_page_with_its_evolution() -> void:
	var cats := Handbook.categories(data(), Profile.new(), true)
	var n := 0
	for u in data().upgrades:
		if str(u.get("type", "")) != "weapon":
			continue
		var e := _find(cats, "w_" + str(u.id))
		check(not e.is_empty(), "page for " + str(u.id))
		check(e.has("evo") and str(e.evo.name) != "", "evolution on " + str(u.id))
		check(e.has("status"), "overhaul shows how to get it")
		n += 1
	check(n >= 4)


func test_without_overhaul_bought_weapons_and_the_arsenal_are_hidden() -> void:
	var cats := Handbook.categories(data(), Profile.new(), false)
	check(_cat(cats, "arsenal").is_empty(), "Arsenal category is overhaul-only")
	check(_find(cats, "evolve_fast").is_empty())
	for u in data().upgrades:
		if u.has("arsenal"):
			check(_find(cats, "w_" + str(u.id)).is_empty(), str(u.id))
	check(not _find(cats, "w_bolt").is_empty())


func test_germs_unlock_when_killed() -> void:
	var p := Profile.new()
	var cats := Handbook.categories(data(), p, true)
	check(_find(cats, "g_grunt").locked, "unseen germ is ???")
	check(_find(cats, "a_charge").locked)
	p.stats.kills_by_type["grunt"] = 3
	p.stats.elites = 1
	cats = Handbook.categories(data(), p, true)
	check(not _find(cats, "g_grunt").locked)
	check(_find(cats, "g_grunt").body.contains("3"), "shows the kill count")
	check(_find(cats, "g_brute").locked)
	check(not _find(cats, "a_charge").locked)


func test_stat_and_feature_unlocks() -> void:
	var p := Profile.new()
	var cats := Handbook.categories(data(), p, true)
	check(not _find(cats, "move").locked, "no unlock = open")
	check(_find(cats, "perfect_dodge").locked)
	check(_find(cats, "genes").locked, "needs Virulence")
	check(_cat(cats, "virulence").entries.size() == 2, "no level pages before Virulence")
	p.stats.dashes = 10
	p.stats.wins = 1
	p.onboarding["prologue_done"] = true  # features open only after Patient Zero
	cats = Handbook.categories(data(), p, true)
	check(not _find(cats, "perfect_dodge").locked)
	check(not _find(cats, "genes").locked)
	check(not _find(cats, "v_1").locked, "level 1")
	check(_find(cats, "v_2").locked)
	p._record("classic").virulence = 1  # cleared V1
	cats = Handbook.categories(data(), p, true)
	check(not _find(cats, "v_2").locked, "the next level shows once V1 is cleared")
	check(_find(cats, "v_3").locked)


func test_new_markers() -> void:
	var p := Profile.new()
	var cats := Handbook.categories(data(), p, true)
	check(not Handbook.opened(p))
	check_eq(Handbook.new_count(p, cats), 0, "nothing is NEW before the first open")
	Handbook.open_book(p, cats)
	check_eq(Handbook.new_count(p, cats), 0, "the first open counts everything so far as seen")
	p.stats.dashes = 40
	cats = Handbook.categories(data(), p, true)
	check_eq(Handbook.new_count(p, cats), 2, "Perfect Dodge + Overdrive just unlocked")
	check(Handbook.is_new(p, _find(cats, "overdrive")))
	Handbook.mark_seen(p, "overdrive")
	check_eq(Handbook.new_count(p, cats), 1)
	var f := Handbook.found(cats)
	check(f[0] > 0 and f[0] < f[1])


func test_fill_tokens() -> void:
	var t := Handbook.fill("{Tap} it, {tap} UPGRADE. {dash}. {slots} slots", {"tap": "Click", "dash": "Press SPACE", "slots": 4})
	check_eq(t, "Click it, click UPGRADE. Press SPACE. 4 slots")
	for c in data().guide.categories:
		for e in c.get("entries", []):
			var b := Handbook.fill(str(e.body), {})
			check(not b.contains("{"), "unknown token in " + str(e.id))


func test_run_tip_fits_the_run() -> void:
	check_eq(Handbook.run_tip({"time": 40.0, "won": false, "dashes": 0}), "dash", "an early death without dashing")
	check_eq(Handbook.run_tip({"time": 200.0, "dashes": 20, "evolutions": 0, "deck": 4}), "evolve_fast", "a full deck and no evolution")
	check_eq(Handbook.run_tip({"time": 200.0, "dashes": 20, "evolutions": 0, "deck": 1, "chests": 0}), "chests")
	check_eq(Handbook.run_tip({"time": 200.0, "dashes": 20, "evolutions": 1, "outbreaks": 0}), "outbreak")
	check_eq(Handbook.run_tip({"time": 300.0, "won": true, "dashes": 20, "evolutions": 2, "outbreaks": 3}), "virulence")
	for id in ["dash", "evolve_fast", "evolve", "chests", "outbreak", "virulence", "perfect_dodge"]:
		check(not Handbook.entry(data(), id).is_empty(), "entry %s exists" % id)


func test_plain_entries_give_way_to_their_overhaul_version() -> void:
	# WD: the dailies entry says "three a day" in the plain build, "ten in groups, CLAIM" in the overhaul.
	var p := Profile.new()
	p.stats.runs = 3
	var ids := func(overhaul: bool) -> Array:
		var out := []
		for c in Handbook.categories(data(), p, overhaul):
			for e in c.entries:
				out.append(str(e.id))
		return out
	var plain: Array = ids.call(false)
	var over: Array = ids.call(true)
	check(plain.has("missions") and not plain.has("dailies"))
	check(over.has("dailies") and not over.has("missions"))
	check(over.has("weapon_styles") and not plain.has("weapon_styles"))
