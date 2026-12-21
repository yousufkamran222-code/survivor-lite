extends TestCase


## Every game/UI/autoload script compiles (the other tests never load main.gd
## or the view, so a parse error there used to pass the suite: 2026-11-27).
func test_game_scripts_compile() -> void:
	for dir in ["res://scripts/game", "res://scripts/ui", "res://scripts/autoload"]:
		for f in DirAccess.get_files_at(dir):
			if not f.ends_with(".gd"):
				continue
			var s: Script = load(dir + "/" + f)
			check(s != null and s.can_instantiate(), "compiles: %s/%s" % [dir, f])


## Generated discs fade out inside their square: a disc touching the border
## stretched into a rounded square when drawn big (R5, the "teal square").
func test_disc_border_is_transparent() -> void:
	for size: int in [32, 64, 256]:
		var img := (ShapeTextures.disc(size) as ImageTexture).get_image()
		var h: int = size / 2
		for p in [Vector2i(0, h), Vector2i(size - 1, h), Vector2i(h, 0), Vector2i(h, size - 1)]:
			check(img.get_pixelv(p).a < 0.05, "disc %d edge %s alpha %.2f" % [size, p, img.get_pixelv(p).a])
		check(img.get_pixel(h, h).a > 0.99, "disc %d centre is solid" % size)


func test_weapon_fx_is_overhaul_only() -> void:
	var d := data()
	check(d.balance.overhaul.has("weapon_fx"), "overhaul.weapon_fx exists")
	for w in ["bolt", "orbit", "nova", "chain"]:
		check(d.balance.overhaul.weapon_fx.has(w), "weapon_fx.%s" % w)
	check(not d.balance.has("weapon_fx"), "weapon_fx stays inside balance.overhaul")


func test_data_validates() -> void:
	var errors := GameData.validate(data())
	check(errors.is_empty(), "data errors: %s" % str(errors))


func test_scope_caps() -> void:
	var d := data()
	check(d.enemies.size() <= 8, "v1 scope: at most 8 enemy types")
	var general := 0
	var weapons := 0
	for u in d.upgrades:
		if u.type == "weapon":
			weapons += 1
		elif not u.has("modes"):
			general += 1
	check(weapons <= 8, "crazygamesv2 scope: at most 8 weapons (4 free + 4 from the weapon deck)")
	check(general <= 12, "scope: about 16 shared upgrades (4 free weapons + ~12 passives incl. 5 dash cards)")


func test_budget_curve_increases() -> void:
	var curve: Array = data().waves.budget_curve
	for i in range(1, curve.size()):
		check(float(curve[i][1]) >= float(curve[i - 1][1]), "budget curve should not drop at t=%s" % curve[i][0])


func test_modes_apply_overrides() -> void:
	var d := data()
	check(d.modes.size() >= 2, "at least two game modes")
	var classic := GameData.apply_mode(d, "classic")
	var infection := GameData.apply_mode(d, "infection")
	check(not classic.balance.territory.enabled, "classic: no territory")
	check(infection.balance.territory.enabled, "infection: territory on")
	check_eq(classic.balance.territory.dish_radius, d.balance.territory.dish_radius, "deep merge keeps other keys")
	check(World.new(classic, 1).terr == null)
	check(World.new(infection, 1).terr != null)
	# apply_mode must not mutate the shared data.
	d.balance.territory.enabled = true
	GameData.apply_mode(d, "classic")
	check(d.balance.territory.enabled, "original data untouched")


func test_hint_events_exist_in_the_world() -> void:
	# An event-triggered hint with a typo would silently never show.
	var src := FileAccess.get_file_as_string("res://scripts/core/world.gd")
	var h: Dictionary = data().hints
	var n := 0
	for key in h:
		for hint in h[key]:
			if hint.has("event"):
				n += 1
				check(('"type": "%s"' % hint.event) in src, "hint '%s' waits for unknown event '%s'" % [hint.id, hint.event])
	check(n > 0, "some hints are event-triggered")


func test_store_builds_force_debug_off() -> void:
	var d := data()
	d.balance.debug.dev_tools = true
	d.balance.debug.show_perf = true
	d.balance.debug.invincible = true
	GameData.apply_store_build(d, false)
	check(d.balance.debug.dev_tools, "playtest builds keep the dev tools")
	GameData.apply_store_build(d, true)
	check(not d.balance.debug.dev_tools and not d.balance.debug.show_perf and not d.balance.debug.invincible)


## The CrazyGames build (feature "crazygames") forces the debug flags off;
## every other build is untouched by it.
func test_crazygames_build_forces_debug_off() -> void:
	var d := data().duplicate(true)
	d.balance.debug.dev_tools = true
	d.balance.debug.show_perf = true
	d.balance.debug.invincible = true
	GameData.apply_crazygames_build(d, false)
	check(d.balance.debug.dev_tools and d.balance.debug.show_perf, "other builds keep their debug flags")
	GameData.apply_crazygames_build(d, true)
	check(not d.balance.debug.dev_tools and not d.balance.debug.show_perf and not d.balance.debug.invincible)
	check(float(d.balance.crazygames.prologue_skip_after_s) >= 0.0, "balance.crazygames.prologue_skip_after_s")



## The overhaul toggle (balance.overhaul, Yousuf 2026-11-27): on in the
## CrazyGames build, off elsewhere until all_builds is flipped, and its
## presentation block is juice only (visual).
func test_overhaul_toggle() -> void:
	var d := data().duplicate(true)
	check(not bool(d.balance.overhaul.all_builds), "ships off for other builds until CrazyGames approves")
	check(GameData.overhaul_on(d, true), "on in the CrazyGames build")
	check(not GameData.overhaul_on(d, false), "off in other builds")
	d.balance.overhaul.all_builds = true
	check(GameData.overhaul_on(d, false), "all_builds turns it on everywhere")
	var pres: Dictionary = d.balance.overhaul.presentation
	for sec in pres:
		check(sec in ["juice", "palette"], "presentation is visual only (juice/palette), got %s" % sec)
	for k in pres.get("palette", {}):
		check(data().balance.palette.has(k), "presentation palette key exists: %s" % k)
	var ov: Dictionary = d.balance.overhaul
	check(ov.art in ["", "darkfield"], "overhaul.art")
	for id in ov.enemy_colors:
		check(data().enemies.any(func(e: Dictionary) -> bool: return e.id == id), "enemy_colors names a real enemy: %s" % id)
	# The overhaul atlas has a body row and a detail row (eyes + gloss) per enemy type (tools/build_assets.py --overhaul).
	var atlas: Texture2D = load("res://assets/processed/overhaul/germs_df.png")
	check_eq(atlas.get_height(), 64 * data().enemies.size() * 2, "germ atlas rows = 2 x enemy types (re-run build_assets.py --overhaul)")
	check_eq(atlas.get_width(), 64 * 16, "germ atlas: 16 facings of 64 px")
	check_eq(atlas.get_width(), 64 * 16, "16 facings")
	GameData.apply_overhaul(d, false)
	check_eq(float(d.balance.juice.bullet_scale), 1.0, "off: bolts at their real size")
	check(not bool(d.balance.overhaul_on), "the view sees it off")
	GameData.apply_overhaul(d, true)
	check(bool(d.balance.overhaul_on), "the view sees it on")
	check_eq(str(d.enemies[0].color), str(ov.enemy_colors.get(d.enemies[0].id, d.enemies[0].color)), "germ colours replaced")
	check(data().enemies[0].color != d.enemies[0].color or not ov.enemy_colors.has(d.enemies[0].id), "the loaded data is untouched")
	for k in pres.juice:
		check(data().balance.juice.has(k), "presentation juice key exists in balance.juice: %s" % k)
		check_eq(d.balance.juice[k], pres.juice[k], "merged with the overhaul on: %s" % k)
	var cg := data().duplicate(true)
	GameData.apply_crazygames_build(cg, true)
	check_eq(float(cg.balance.juice.bullet_scale), 1.0, "the portal flag alone changes no overhaul numbers")


## The CrazyGames landscape run overrides only move spawning out of the wider
## view (balance.crazygames.landscape), and every desktop wording line still
## matches a real tutorial/hint line (else it silently stops applying).
func test_crazygames_landscape_data() -> void:
	var d := data()
	var cg: Dictionary = d.balance.crazygames
	var allowed := ["spawn_min_distance", "spawn_max_distance", "despawn_distance", "spawn_box_x", "spawn_box_y"]
	for sec in cg.landscape:
		check(sec == "perf", "landscape overrides only perf, got %s" % sec)
		for k in cg.landscape[sec]:
			check(allowed.has(k), "landscape override perf.%s" % k)
	var lp: Dictionary = cg.landscape.perf
	check(float(lp.spawn_min_distance) < float(lp.spawn_max_distance) and float(lp.spawn_max_distance) < float(lp.despawn_distance), "spawn < despawn")
	# The box must stay outside the widest landscape view: height <= landscape_view_height,
	# and Main caps the zoom so the view's corners stay inside spawn_min_distance.
	check(float(lp.spawn_box_y) > float(cg.landscape_view_height) / 2.0, "box below/above the view")
	check(float(lp.spawn_box_x) >= float(lp.spawn_min_distance) - 20.0, "box beside the widest view")
	check(Vector2(float(lp.spawn_box_x), float(lp.spawn_box_y)).length() + float(lp.spawn_max_distance) - float(lp.spawn_min_distance) < float(lp.despawn_distance), "box spawns never despawn at once")
	var src := FileAccess.get_file_as_string("res://data/onboarding.json") + FileAccess.get_file_as_string("res://data/hints.json") + FileAccess.get_file_as_string("res://data/stages.json")
	for line in cg.desktop_text:
		check(src.contains(JSON.stringify(line)), "desktop_text line not found in onboarding/hints: %s" % line)


## Basic Launch on CrazyGames: no ads, so nothing is ever ready (every ad
## button hides) and a stray call never rewards.
func test_no_ad_backend_never_rewards() -> void:
	var b := NoAdBackend.new()
	check(not b.is_rewarded_ready() and not b.is_interstitial_ready())
	var got := [true, false]
	b.show_rewarded("revive", func(ok: bool) -> void: got[0] = ok)
	b.show_interstitial("between_runs", func() -> void: got[1] = true)
	check(not got[0], "no reward")
	check(got[1], "interstitial finishes at once")
	b.free()


## Only the CrazyGames preset carries the "crazygames" feature, so the itch
## web build, the APK and the store AAB never take that path.
func test_crazygames_preset_is_separate() -> void:
	var cfg := ConfigFile.new()
	check(cfg.load("res://export_presets.cfg") == OK, "export_presets.cfg loads")
	var found := false
	for sec in cfg.get_sections():
		if not sec.begins_with("preset.") or sec.ends_with(".options"):
			continue
		var feats := str(cfg.get_value(sec, "custom_features", ""))
		if str(cfg.get_value(sec, "name", "")) == "CrazyGames":
			found = true
			check(feats == "crazygames", "CrazyGames preset feature")
			check(str(cfg.get_value(sec, "platform", "")) == "Web", "CrazyGames is a web export")
			check(not bool(cfg.get_value(sec + ".options", "variant/thread_support", true)), "no threads (no COOP/COEP headers on portals)")
		else:
			check(not feats.contains("crazygames"), "preset %s must not carry crazygames" % cfg.get_value(sec, "name", sec))
	check(found, "a CrazyGames preset exists")


## The web build's overrides (balance.web) may only lower visual caps:
## never a gameplay number (perf 2026-11-14).
func test_web_overrides_are_visual_only() -> void:
	var d := data().duplicate(true)
	var allowed := {"perf": ["max_effects", "max_damage_numbers"], "juice": ["hit_sparks_per_frame", "splat_max"],
		"sfx": ["_doc", "budget_ms", "budget_groups", "gap_mult"]}  # W8: fewer sound starts (presentation only)
	for sec in d.balance.web:
		if str(sec).begins_with("_"):
			continue
		check(allowed.has(sec), "web overrides section %s" % sec)
		for k in d.balance.web[sec]:
			check(allowed.get(sec, []).has(k), "web override %s.%s must be visual" % [sec, k])
	var before: Dictionary = d.balance.perf.duplicate()
	GameData.apply_web_build(d, true)
	check(int(d.balance.perf.max_effects) < int(before.max_effects), "fewer effects on web")
	check_eq(int(d.balance.perf.max_projectiles), int(before.max_projectiles), "gameplay caps untouched")
	var d2 := data().duplicate(true)
	GameData.apply_web_build(d2, false)
	check_eq(int(d2.balance.perf.max_effects), int(before.max_effects), "native builds unchanged")
	check(not d2.balance.has("sfx"), "native builds keep today's sound budget")
	check(int(d.balance.sfx.budget_ms) > 0, "web shares one gap for the frequent sounds")


## Web builds have no system-font fallback: a character missing from both
## fonts shows as a box (a "→" did on the level-up card, 2026-11-26). Every
## non-ASCII character in a script or data string must be in both fonts.
func test_text_glyphs_exist_in_fonts() -> void:
	var lilita: Font = load("res://assets/raw/lilita_one/LilitaOne-Regular.ttf")
	var files: Array[String] = []
	for dir in ["res://scripts", "res://data"]:
		_collect_text_files(dir, files)
	var re := RegEx.create_from_string("\"[^\"]*\"")
	for f in files:
		var lines := FileAccess.get_file_as_string(f).split("\n")
		for i in lines.size():
			var line := lines[i]
			if f.ends_with(".gd"):
				line = line.split("#")[0]
			for m in re.search_all(line):
				for ch in m.get_string():
					var cp := ch.unicode_at(0)
					if cp > 126:
						check(ThemeDB.fallback_font.has_char(cp) and lilita.has_char(cp),
							"%s:%d uses '%s' (U+%04X), missing from a font" % [f, i + 1, ch, cp])


func _collect_text_files(dir: String, out: Array[String]) -> void:
	for sub in DirAccess.get_directories_at(dir):
		_collect_text_files(dir + "/" + sub, out)
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd") or f.ends_with(".json"):
			out.append(dir + "/" + f)


## crazygamesv2 V0: the white-cell wording (balance.overhaul.text).
func test_overhaul_text() -> void:
	var txt: Dictionary = data().balance.overhaul.text
	var found := {}
	var code := ""
	for p in ["res://scripts/game/main.gd", "res://scripts/ui/hud_overlay.gd"]:
		code += FileAccess.get_file_as_string(p)
	var walk := func(x, me: Callable) -> void:
		if x is Dictionary:
			for k in x:
				me.call(x[k], me)
		elif x is Array:
			for v in x:
				me.call(v, me)
		elif x is String and txt.has(x):
			found[x] = true
	var plain := data().duplicate(true)
	plain.balance.overhaul.erase("text")
	plain.balance.overhaul.erase("text_in")
	plain.balance.crazygames.desktop_text = plain.balance.crazygames.desktop_text.values()  # keys are wording too
	walk.call(plain, walk)
	for s in txt:
		check(found.has(s) or code.contains("GameData.text(") and code.contains('"%s"' % s), "overhaul.text key is a real string: %s" % s)
	var off := data().duplicate(true)
	GameData.apply_overhaul(off, false)
	check_eq(str(off.modes[0].name), "Infection", "off: old wording")
	check_eq(GameData.text(off.balance, "INFECTED"), "INFECTED", "off: code labels unchanged")
	var on := data().duplicate(true)
	GameData.apply_overhaul(on, true)
	var inf: Dictionary = on.modes.filter(func(m: Dictionary) -> bool: return m.id == "infection")[0]
	check_eq(str(inf.name), "Disinfection", "on: the mode reads Disinfection")
	check_eq(str(inf.id), "infection", "ids never change (saves, records)")
	check_eq(GameData.text(on.balance, "INFECTED %d%%"), "CLEAN %d%%", "on: HUD readout")
	check(str(data().modes[0].name) == "Infection", "the loaded data is untouched")
	# Germ words for your own powers (Outbreak, Pandemic Strain, streak tiers).
	check_eq(str(on.meta.filter(func(m: Dictionary) -> bool: return m.id == "meta_outbreak")[0].name), "Surge Strain", "shop")
	check(on.balance.streak.tiers.all(func(t: Dictionary) -> bool: return not (t.name in ["PLAGUE", "PANDEMIC", "EPIDEMIC", "CONTAGIOUS"])), "streak tiers renamed")
	check_eq(str(on.difficulty.levels[9].name), "Pandemic", "Virulence 10 keeps the germs' word (text_in is per file)")
	check(on.online.achievements.any(func(a: Dictionary) -> bool: return a.name == "Eradicator"), "the 50,000-kill achievement renamed")
	var desk: Dictionary = on.balance.crazygames.desktop_text
	check(desk.has("IMMUNE SURGE is ready! Tap it") and not desk.has("OUTBREAK is ready! Tap it"), "desktop wording keys follow the new beat text")
	check_eq(str(desk.get("IMMUNE SURGE is ready! Tap it", "")), "IMMUNE SURGE is ready! Press Q", "and their values")
	for f in data().balance.overhaul.text_in:
		for w in data().balance.overhaul.text_in[f]:
			var hit := [false]
			var look := func(x, me: Callable) -> void:
				if x is Dictionary:
					for k in x:
						me.call(x[k], me)
				elif x is Array:
					for v in x:
						me.call(v, me)
				elif x is String and x == w:
					hit[0] = true
			look.call(data()[f], look)
			check(hit[0], "text_in %s: %s is a real string there" % [f, w])
