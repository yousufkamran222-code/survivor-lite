extends TestCase
## QA Q4 (docs/QA_PLAN.md): every save version loads and keeps its progress;
## damaged saves (wrong types, empty, truncated, garbage) never crash the load
## and never lose what can be read; cloud merges never lose progress.


func _full_v9() -> Dictionary:
	var p := Profile.new()
	p.gold = 1234
	p.genes = 56
	p.meta_levels = {"meta_hp": 4}
	p.stats.runs = 30
	p.stats.kills = 9000
	p.records = {"classic": {"runs": 12, "wins": 3, "best_time": 300.0, "best_score": 5000, "virulence": 4}}
	p.achievements = {"first_win": 100}
	p.lab = {"tox_burst": 2}
	p.cosmetics = {"neon": 5}
	p.weapons = {"lash": 7}
	p.onboarding = {"prologue_done": true, "all": true}
	p.settings["deck"] = ["bolt", "lash"]
	p.settings["virulence"] = {"classic": 3}
	p.updated_at = 999
	return JSON.parse_string(JSON.stringify(p.to_dict()))  # as it comes off disk: floats


func test_every_version_loads_and_keeps_progress() -> void:
	for v in range(2, Profile.VERSION + 1):
		var d := {"version": v, "gold": 500.0, "meta_levels": {"meta_hp": 2.0}, "stats": {"runs": 7.0, "kills": 800.0},
			"records": {"classic": {"best_time": 200.5, "runs": 7.0}}}
		if v >= 4:
			d.records.classic["virulence"] = 2.0
		if v >= 5:
			d["genes"] = 9.0
			d["lab"] = {"tox_burst": 1.0}
		if v >= 7:
			d["cosmetics"] = {"neon": 1.0}
		if v >= 8:
			d["onboarding"] = {"prologue_done": true}
		if v >= 9:
			d["weapons"] = {"lash": 1.0}
		var p := Profile.from_dict(d)
		check(p != null, "v%d loads" % v)
		check_eq(p.gold, 500, "v%d gold" % v)
		check_eq(p.meta_level("meta_hp"), 4 if v < 6 else 2, "v%d shop tiers (split in v6)" % v)
		check_eq(int(p.stats.runs), 7, "v%d runs" % v)
		check_near(float(p.record("classic").best_time), 200.5, 0.01, "v%d best time" % v)
		if v < 8:
			check(bool(p.onboarding.get("all", false)), "v%d veteran: nothing locked" % v)
		if v >= 5:
			check_eq(p.genes, 9, "v%d genes" % v)
			check_eq(p.lab_level("tox_burst"), 1, "v%d lab" % v)
		if v >= 9:
			check(p.weapons.has("lash"), "v%d bought weapons" % v)


func test_wrong_types_never_crash_and_keep_the_rest() -> void:
	var bad_values: Array = [null, "x", [1, 2], 5, true, {"a": "b"}, "12"]
	var base := _full_v9()
	for key in base:
		for bad in bad_values:
			var d: Dictionary = base.duplicate(true)
			d[key] = bad
			var p := Profile.from_dict(d)
			check(p != null, "%s = %s loads" % [key, str(bad)])
			if p == null:
				continue
			if key != "gold":
				check_eq(p.gold, 1234, "%s = %s keeps gold" % [key, str(bad)])
			if key != "weapons":
				check(p.weapons.has("lash"), "%s = %s keeps bought weapons" % [key, str(bad)])
			# Readers that used to assume types must still work.
			p.flat()
			p.virulence_selected("classic")
			p.to_dict()


func test_wrong_typed_settings_fall_back() -> void:
	var d := _full_v9()
	d.settings = {"deck": "bolt", "virulence": [3], "cosmetics": 7, "missions": "x", "mode": 4, "music_volume": 0.3}
	var p := Profile.from_dict(d)
	check(not p.settings.has("deck"), "a broken deck is dropped (the default deck applies)")
	check(not p.settings.has("virulence"))
	check_eq(p.virulence_selected("classic"), p.virulence_unlocked("classic"), "virulence reads the default")
	check_near(float(p.settings.music_volume), 0.3, 0.001, "good settings stay")
	check_eq(p.records.classic.virulence, 4, "records untouched")


func test_nested_wrong_types() -> void:
	var d := _full_v9()
	d.stats = {"runs": "40", "kills": null, "kills_by_type": [1], "evolved_ids": 3}
	d.records = {"classic": "broken", "swarm": {"runs": "3", "best_time": null}}
	d.achievements = {"first_win": "nope"}
	var p := Profile.from_dict(d)
	check_eq(int(p.stats.runs), 40, "numeric strings still read")
	check_eq(int(p.stats.kills), 0)
	check(not p.records.has("classic") or p.records.classic is Dictionary, "a broken record is skipped")
	check_eq(int(p.record("swarm").runs), 3)
	check(p.achievements.has("first_win"), "the achievement stays earned")


func _service(tag: String, content: Variant) -> Node:
	var sv: Node = load("res://scripts/autoload/save_service.gd").new()
	sv.path = "user://test_dmg_%s.json" % tag
	sv.backup = "user://test_dmg_%s.bak" % tag
	sv.legacy = "user://test_dmg_%s.cfg" % tag
	for f in [sv.path, sv.backup, sv.legacy, sv.path.get_basename() + ".corrupt", sv.path.get_basename() + ".newer"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)
	if content != null:
		var f := FileAccess.open(sv.path, FileAccess.WRITE)
		if content is PackedByteArray:
			f.store_buffer(content)
		else:
			f.store_string(str(content))
		f.close()
	return sv


func test_damaged_files_never_crash() -> void:
	var good := JSON.stringify(_full_v9())
	var cases := {
		"empty": "",
		"truncated": good.left(good.length() / 2),
		"garbage": PackedByteArray([0, 255, 13, 7, 200, 1, 0, 0, 66]),
		"array": "[1, 2, 3]",
		"number": "42",
		"null": "null",
		"wrong_types": JSON.stringify({"version": "nine", "gold": "lots", "stats": [], "records": 5}),
	}
	for tag in cases:
		var sv := _service(tag, cases[tag])
		sv.load_save()
		check(sv.profile != null, "%s: a profile" % tag)
		check_eq(sv.profile.gold, 0, "%s: a fresh profile when nothing is readable" % tag)
		sv.write()  # and it can save again
		check(FileAccess.file_exists(sv.path), "%s: writes again" % tag)
		sv.free()


func test_damaged_main_file_falls_back_to_the_backup() -> void:
	var sv := _service("fallback", JSON.stringify(_full_v9()))
	sv.load_save()
	sv.write()  # the good file becomes the backup
	var f := FileAccess.open(sv.path, FileAccess.WRITE)
	f.store_string("")  # a write that died half way
	f.close()
	var sv2: Node = load("res://scripts/autoload/save_service.gd").new()
	sv2.path = sv.path
	sv2.backup = sv.backup
	sv2.legacy = sv.legacy
	sv2.load_save()
	check_eq(sv2.profile.gold, 1234, "the backup is used")
	check(sv2.profile.weapons.has("lash"))
	sv.free()
	sv2.free()


func test_merge_never_loses_progress() -> void:
	var a := Profile.from_dict(_full_v9())
	var b := Profile.from_dict(_full_v9())
	b.updated_at = 2000  # b is newer (e.g. the cloud)
	b.gold = 10  # spent on another device
	b.weapons = {"mines": 1}
	b.cosmetics = {}
	b.records.classic.best_time = 250.0
	b.stats.runs = 31
	var m := Profile.merge(a, b)
	check_eq(m.gold, 10, "spendable gold from the newer copy")
	check(m.weapons.has("lash") and m.weapons.has("mines"), "bought weapons from both copies")
	check(m.cosmetics.has("neon"), "bought cosmetics are never lost")
	check_near(float(m.record("classic").best_time), 300.0, 0.01, "the best record wins")
	check_eq(int(m.stats.runs), 31)
	# A fresh copy (a new device, an empty cloud) never takes anything away.
	var fresh := Profile.new()
	fresh.updated_at = 5000
	var m2 := Profile.merge(a, fresh)
	check_eq(int(m2.stats.runs), 30)
	check(m2.weapons.has("lash") and m2.cosmetics.has("neon"))
	check_eq(m2.meta_level("meta_hp"), 4, "shop levels keep the max")
	check(bool(m2.onboarding.get("prologue_done", false)), "what one copy unlocked stays unlocked")


func test_damaged_settings_never_reach_the_screens() -> void:
	var d := GameData.load_all()
	GameData.apply_overhaul(d, true)
	var cfg: Dictionary = d.missions.daily
	var p := Profile.from_dict({"version": Profile.VERSION, "settings": {"handbook_seen": 5, "stage_stars": {"wound": 7}, "missions": {"day": "2026-12-27", "v": 2, "ids": 7}}})
	check(not p.settings.has("handbook_seen"))
	check_eq(Campaign.stars_of(p, "wound"), [false, false, false])
	var st := Missions.today(p, cfg, "2026-12-27", ["classic"], {"weapons": ["bolt"]})
	check(st.ids is Array and not st.ids.is_empty(), "a fresh day of dailies")
