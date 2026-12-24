extends TestCase
## Every icon the data names has its own drawing (not the fallback dot).


func _points(key: String, evolved: bool = false) -> PackedVector2Array:
	return IconArt.build("bare_" + key, 64.0, Color.WHITE, evolved)[0]


func test_every_named_icon_is_drawn() -> void:
	var fallback := _points("no_such_icon")
	var data := GameData.load_all()
	var keys := {}
	for u: Dictionary in data.upgrades:
		keys[str(u.id)] = true
	for m: Dictionary in data.meta:
		keys[str(IconArt.META_KEYS.get(m.stat, m.stat))] = true
	var re := RegEx.create_from_string("\"icon\": *\"([a-z0-9_]+)\"")
	for f in DirAccess.get_files_at("res://data"):
		if f.ends_with(".json"):
			for hit in re.search_all(FileAccess.get_file_as_string("res://data/" + f)):
				keys[hit.get_string(1)] = true
	keys.erase("weapon")  # a mission's "weapon" means the weapon it names
	keys.erase("germ")  # the Handbook draws germs itself
	for k: String in keys:
		check(_points(k) != fallback, "icon '%s' has no drawing" % k)


func test_every_evolution_has_its_own_glyph() -> void:
	var data := GameData.load_all()
	for e: Dictionary in data.evolutions:
		var w := str(e.weapon)
		var base := _points(w)
		var evo := _points(w, true)
		check(evo != base and evo != _points("no_such_icon"), "evolution of '%s' looks like its weapon" % w)
