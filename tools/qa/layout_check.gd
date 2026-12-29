extends SceneTree
## QA step Q1 (docs/QA_PLAN.md): opens every screen and overlay of the real
## game at one window size and FAILS on layout problems instead of only
## taking pictures. Run it once per size (tools/qa/layout_check.sh loops over
## all sizes and both builds):
##   xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1280x720 -s res://tools/qa/layout_check.gd -- --crazygames [--out DIR] [--only NAME]
## Uses fixed profiles (tools/qa/qa_profiles.gd: "fresh" then "rich"), never
## the machine's save. Checks on the top key scope of every screen (KeyNav's
## own list of pressable controls):
##   S1 SCRIPT ERROR  an error while the screen opened
##   S2 EMPTY      nothing pressable on the screen
##   S2 OFFSCREEN  a control (not in a scroll list) sticks out of the window
##   S2 BLOCKED    the mouse at the control's centre hits something else
##   S2 CUT        a control is cut off by a clipping parent that doesn't scroll
##   S3 OVERLAP    two pressable controls overlap
##   S3 SMALL      a control under 44 px tall on a touch screen (portrait)
##   S3 TEXT       a label sticks out of the window, or its text is truncated
##   S3 SHRUNK     an overlay had to be shrunk below 70% to fit
## Exit code 1 when any S1/S2 problem is found. --out saves a screenshot of
## every screen with a problem (--shots: every screen) and a report (layout_<size>.txt).

const Profiles := preload("res://tools/qa/qa_profiles.gd")


## Collects script errors (S1) while a screen opens and settles.
class ErrorLog extends Logger:
	var lines: Array = []
	var _m := Mutex.new()

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _notify: bool, error_type: int, _bt: Array[ScriptBacktrace]) -> void:
		if error_type != ERROR_TYPE_SCRIPT and not file.begins_with("res://"):
			return  # engine noise (no audio device in the sandbox, GL teardown)
		_m.lock()
		lines.append("%s (%s:%d %s)" % [rationale if rationale != "" else code, file.get_file(), line, function])
		_m.unlock()

	func take() -> Array:
		_m.lock()
		var out := lines.duplicate()
		lines.clear()
		_m.unlock()
		return out

const MIN_TOUCH := 44.0

var main: Node
var nav
var save: Node
var out := ""
var only := ""
var all_shots := false
var steps: Array = []
var _i := 0
var _since := 0.0
var _frames := 0
var _started := false
var fails := 0
var warns := 0
var report: Array = []
var tag := ""
var errors := ErrorLog.new()


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var at := args.find("--out")
	if at >= 0 and at + 1 < args.size():
		out = args[at + 1]
		DirAccess.make_dir_recursive_absolute(out)
	at = args.find("--only")
	if at >= 0 and at + 1 < args.size():
		only = args[at + 1]
	OS.add_logger(errors)
	all_shots = "--shots" in args
	save = root.get_node("Save")
	Profiles.use(save, "fresh", GameData.load_all())
	main = load("res://scenes/main.tscn").instantiate()
	main.name = "Main"
	root.add_child(main)
	main.intro_enabled = false  # the pre-round screen would cover what this checks


func _build_steps() -> void:
	var menus := func(prefix: String) -> Array:
		return [
			[prefix + "menu", func() -> void: main._show_menu()],
			[prefix + "modes", func() -> void:
				main._show_menu()
				if main.landscape:
					main._show_mode_select()
				else:
					main._open_mode_picker()],
			[prefix + "shop", func() -> void: _menu_screen(main._show_shop)],
			[prefix + "lab", func() -> void: _menu_screen(main._show_lab)],
			[prefix + "arsenal", func() -> void: _menu_screen(main._show_arsenal)],
			[prefix + "style", func() -> void: _menu_screen(main._show_style)],
			[prefix + "handbook", func() -> void: _menu_screen(main._show_handbook)],
			[prefix + "profile", func() -> void: _menu_screen(main._show_profile)],
			[prefix + "trophies", func() -> void: _menu_screen(main._show_trophies)],
			[prefix + "trophy_popup", func() -> void:
				_menu_screen(main._show_trophies)
				main._trophy_screen.open("streak")],
			[prefix + "missions", func() -> void: _menu_screen(main._show_missions)],
			[prefix + "style_lash", func() -> void:  # WD D3: a weapon tab (icon row + that weapon's styles)
				_menu_screen(main._show_style)
				var st: Node = main._menu[1].get_child(0)
				st._wsel = "lash"
				st._select_cat("weapon")],
			[prefix + "missions_claim", func() -> void:  # WD D4: finished dailies waiting to be claimed
				var ms: Dictionary = main._missions_today()
				var keep: Array = ms.done.duplicate()
				var kept_claims: Array = ms.get("claimed", []).duplicate()
				ms.done = ms.ids.slice(0, 4)
				ms.claimed = []
				_menu_screen(main._show_missions)
				ms.done = keep
				ms.claimed = kept_claims],
			[prefix + "settings", func() -> void: _menu_screen(main._show_settings)],
		]
	steps = menus.call("fresh_")
	steps.append(["@rich", func() -> void:
		Profiles.use(save, "rich", main.data)
		main._show_menu()])
	steps += menus.call("")
	steps += [
		["shop_popup", func() -> void:
			_menu_screen(main._show_shop)
			var b := _find(main._menu[0], func(c: Control) -> bool: return c is Button and c.get_parent() is GridContainer)
			if b != null:
				b.pressed.emit()],
		["lab_popup", func() -> void:
			_menu_screen(main._show_lab)
			var ls: Node = main._menu[1].get_child(main._menu[1].get_child_count() - 1)
			var cfg: Dictionary = main.data.lab
			var id := "mem_inflame" if not Lab.find(cfg, "mem_inflame").is_empty() else "mem_feed"
			ls.call("_open", Lab.find(cfg, id), Lab.branch_of(cfg, id))],
		["abilities", func() -> void: _menu_screen(main._show_abilities)],
		["arsenal_hold", func() -> void:
			_menu_screen(main._show_arsenal)
			var scr: Node = _find(main._menu[1], func(c: Control) -> bool: return _is(c, "arsenal_screen.gd"))
			if scr != null:
				var deck: Array = scr.call("_deck")
				for u in main.data.upgrades:
					if u.has("arsenal") and not deck.has(u.id):
						scr.call("_on_tile", u.id)
						break],
		["quit", func() -> void:
			main._show_menu()
			main._ask_quit()],
	]
	var gd := GameData.load_all()
	var cats: Array = Handbook.categories(main._guide_data(), Profiles.make("rich", gd), main.overhaul)  # the pages this build shows
	for ci in cats.size():
		steps.append(["handbook_%d" % ci, func() -> void:
			if main._quit_pop != null:
				main._quit_pop[0].visible = false
			_menu_screen(main._show_handbook)
			var scr: Node = _find(main._menu[1], func(c: Control) -> bool: return _is(c, "handbook_screen.gd"))
			if scr != null:
				scr.set("_cat", ci)
				scr.call("_pick_first")
				scr.call("_build_cats")
				scr.call("_build_list")
				scr.call("_build_page")])
	for id in ["tox_lysis", "tox_stasis", "mem_biofilm", "gen_mitosis"]:  # the Lab's tallest popups, with the buy button
		steps.append(["lab_pop_" + id, func() -> void: _lab_popup(id)])
	for id in ["meta_hp", "meta_outbreak", "meta_evo_orbit"]:
		steps.append(["shop_pop_" + id, func() -> void: _shop_popup(id)])
	if main.stages_build:  # 2026-12-26: the campaign's own pages and popups were never opened here
		steps += [
			["side_modes", func() -> void: _menu_screen(main._show_side_modes)],
			["strain", func() -> void: _menu_screen(main._show_strain)],  # Today's Strain: its page, its pause and its results
			["menu_chest", func() -> void:  # a victory chest waiting on the menu, opened, and the shop's items page
				_menu_screen(main._show_menu)],
			["victory_chest", func() -> void:
				_menu_screen(main._show_menu)
				save.profile.chests.clear()
				main._open_victory_chest(4, main._show_menu)],
			["items", func() -> void:
				main._chest_pop[0].visible = false
				for it in Items.list(main.data):
					Items.give(save.profile, main.data, str(it.id), 2, 1)
				_menu_screen(main._show_items)],
			["strain_pause", func() -> void:
				main._start_daily()
				main._pause_run()],
			["strain_results", func() -> void:
				main._start_daily()
				main.world.time = 372.0
				main.world.kills = 12345
				main.world.bosses_down = 2
				main._show_results(false)],
			["stage_details", func() -> void:
				main._show_menu()
				main._open_stage_details()],
			["start_picker", func() -> void:
				main._show_menu()
				main._open_start_picker()],
			["daily_chest", func() -> void:
				_menu_screen(main._show_missions)
				main._open_daily_chest({"cosmetic": "candy_lash", "paid": true}, 3300, 12, true, 100)],
		]
	if main.cheats_on:
		steps.append(["cheats", func() -> void:
			main._show_menu()
			main._open_cheats()])
	for m in ["classic", "infection", "swarm", "nucleus"]:
		steps += _run_steps(m)
	steps += [
		["dead", func() -> void:
			_fresh_run("classic")
			main._on_death()],
		["prologue_results", func() -> void:
			_fresh_run("classic")
			main._show_prologue_results()],
	]
	if only != "":
		steps = steps.filter(func(s: Array) -> bool: return s[0].begins_with("@") or s[0] == only or s[0].begins_with(only + "_"))


func _lab_popup(id: String) -> void:
	save.profile.lab = Lab.full_owned(main.data.lab)
	save.profile.lab.erase(id)
	_menu_screen(main._show_lab)
	var n := Lab.find(main.data.lab, id)
	if not n.is_empty():
		main._menu[1].get_child(main._menu[1].get_child_count() - 1).call("_open", n, Lab.branch_of(main.data.lab, id))


func _shop_popup(id: String) -> void:
	save.profile.meta_levels.erase(id)
	_menu_screen(main._show_shop)
	for m in main.data.meta:
		if str(m.id) == id:
			main._menu[1].get_child(main._menu[1].get_child_count() - 1).call("_open", m)


func _run_steps(m: String) -> Array:
	var r := [
		["run_" + m, func() -> void: _fresh_run(m)],
		["levelup_" + m, func() -> void:
			main._hide_all()
			main._set_screen("playing")
			main.world.pending_levelups = maxi(main.world.pending_levelups, 1)
			main._open_banked()],
		["pause_" + m, func() -> void:
			_back_to_play()
			main._pause_run()],
		["build_" + m, func() -> void:
			_back_to_play()
			main._show_build()],
		["chest_" + m, func() -> void:
			_back_to_play()
			main.world._open_chest(3)
			main._show_chest()],
		["results_" + m, func() -> void:
			_back_to_play()
			_worst_results(false)],
		["results_won_" + m, func() -> void:
			_fresh_run(m)
			_worst_results(true)],
	]
	if m == "classic":
		r.insert(2, ["mutation", func() -> void:
			_back_to_play()
			main.world.stats["mutation"] = 1.0
			main.world._lu_count = 2
			main.world.pending_levelups = maxi(main.world.pending_levelups, 1)
			main._open_banked()])
	if m == "nucleus":
		r.append(["defense_won", func() -> void:
			_fresh_run(m)
			main._show_defense_won()])
	return r


func _menu_screen(show: Callable) -> void:
	if main.screen != "menu" or main.stages_build:  # (the campaign's popups close with it)
		main._show_menu()
	for p in [main._quit_pop, main._mode_pick, main._stage_pop, main._start_pop, main._chest_pop]:
		if p != null and is_instance_valid(p[0]):
			p[0].visible = false
	show.call()


func _fresh_run(m: String) -> void:
	for p in [main._quit_pop, main._mode_pick, main._stage_pop, main._start_pop, main._chest_pop]:
		if p != null and is_instance_valid(p[0]):
			p[0].visible = false
	if main._cheat_menu != null:
		main._close_cheats()
	main._hide_all()
	save.mode = m
	main._start_run(false)
	main.world.time = 200.0  # past the opening stages


## Back in play from any overlay, closing a pending level-up/chest first.
func _back_to_play() -> void:
	if main.world == null:  # --only skipped the run's first step
		_fresh_run("classic")
	main._hide_all()
	if main.world.state == "levelup" and not main.world.offers.is_empty():
		main.world.choose_upgrade(main.world.offers[0])
	if main.world.state == "chest":
		main._close_chest()
		main._hide_all()
	main._set_screen("playing")


## The longest results screen: every list filled (personal bests,
## achievements, new styles, missions, a cleared Virulence level).
func _worst_results(won: bool) -> void:
	main._show_results(won)
	var d: Dictionary = main.data
	main._pbs = ["BEST SCORE", "LONGEST RUN", "BEST STREAK x999"]
	main._new_achievements = d.online.achievements.slice(0, 4)
	main._new_cosmetics = d.cosmetics.items.slice(1, 4)
	main._missions_done = []
	for mi in d.missions.pool.slice(0, 3):
		main._missions_done.append({"id": mi.id, "text": Missions.text(mi), "reward": int(mi.reward)})
	main._missions_done.append({"id": "all", "text": "All daily missions", "reward": 100})
	main._virulence_cleared = 5 if won else 0
	main._new_best = true
	main._moments = [[30.0, "elite"], [90.0, "evolution"], [120.0, "outbreak"], [200.0, "boss"], [260.0, "boss_down"]]
	main._build_results(won)


func _process(delta: float) -> bool:
	if not _started:
		_started = true
		nav = main.nav
		_build_steps()  # (not in _initialize: Main hasn't run _ready there, so it looked like the plain build)
		Input.warp_mouse(Vector2(DisplayServer.window_get_size()) - Vector2(2, 2))  # the sandbox's real cursor sits mid-window: its tooltip would cover controls
		tag = "%dx%d %s" % [DisplayServer.window_get_size().x, DisplayServer.window_get_size().y, "crazygames" if main.crazygames else "plain"]
		print("LAYOUT %s  canvas %s" % [tag, root.get_visible_rect().size])
		errors.take()  # startup is checked by the tests, not here
		_open()
		return false
	_since += delta
	_frames += 1
	var ready: bool = _since > 1.2 and _frames > 30
	if ready and _since < 4.0 and _needs_wait():
		ready = false  # its buttons come in after an animation (the chest's CONTINUE)
	if not ready:
		return false
	if not steps[_i][0].begins_with("@"):
		_check(steps[_i][0])
	_i += 1
	if _i >= steps.size():
		_finish()
		return true
	_open()
	return false


func _open() -> void:
	_since = 0.0
	_frames = 0
	_move_mouse(Vector2(-50, -50))
	steps[_i][1].call()


func _needs_wait() -> bool:
	var s: Control = nav._top_scope()
	return s != null and nav.candidates(s).is_empty()


func _finish() -> void:
	print("LAYOUT %s: %d screen problem(s) S1/S2, %d S3" % [tag, fails, warns])
	if out != "":
		var f := FileAccess.open("%s/layout_%s.txt" % [out, tag.replace(" ", "_")], FileAccess.WRITE)
		f.store_string("\n".join(PackedStringArray(report)) + "\n")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(save.path))
	quit(1 if fails > 0 else 0)


# ------------------------------------------------------------------ checks

func _check(name: String) -> void:
	var vp := root.get_visible_rect()
	var probs: Array = []  # [severity, text]
	for e in errors.take():
		probs.append([1, "SCRIPT ERROR " + str(e)])
	var in_run: bool = main.screen == "playing"
	var scope: Control = nav._top_scope()
	var cands: Array = []
	if in_run:
		cands = [main.pause_btn] if main.pause_btn.visible else []
	elif scope != null:
		cands = nav.candidates(scope)
	if cands.is_empty():
		probs.append([2, "EMPTY nothing pressable (screen %s)" % main.screen])
	var vis := {}
	for c: Control in cands:
		var r: Rect2 = nav._grect(c)
		var cl := _clip(c, vp)
		var v: Rect2 = r.intersection(cl[0])
		vis[c] = v
		var nm := _name(c)
		if not cl[1]:
			if not vp.grow(1.0).encloses(r):
				probs.append([2, "OFFSCREEN %s at %s" % [nm, _r(r)]])
				continue
			if v.get_area() < r.get_area() * 0.9:
				probs.append([2, "CUT %s (%d%% visible)" % [nm, int(100.0 * v.get_area() / maxf(r.get_area(), 1.0))]])
		if v.size.x <= 2.0 or v.size.y <= 2.0:
			continue  # scrolled out of view: reachable by scrolling
		if not main.landscape and r.size.y < MIN_TOUCH - 0.5 and v.get_area() >= r.get_area() * 0.99:
			probs.append([3, "SMALL %s is %d px tall" % [nm, int(r.size.y)]])
		_move_mouse(v.get_center())
		var h: Control = root.gui_get_hovered_control()
		if h != c and not (h != null and c.is_ancestor_of(h)):
			probs.append([2, "BLOCKED %s at %s (visible %s): the mouse hits %s%s" % [nm, _r(r), _r(v), _name(h) if h != null else "nothing", "" if h != null else " (under it: %s)" % _under(v.get_center())]])
	for a in cands.size():
		for b in range(a + 1, cands.size()):
			var ca: Control = cands[a]
			var cb: Control = cands[b]
			if ca.is_ancestor_of(cb) or cb.is_ancestor_of(ca):
				continue
			var x: Rect2 = (vis[ca] as Rect2).intersection(vis[cb])
			if x.size.x > 6.0 and x.size.y > 6.0:
				probs.append([3, "OVERLAP %s / %s by %dx%d px" % [_name(ca), _name(cb), int(x.size.x), int(x.size.y)]])
	if scope != null and not in_run:
		_labels(scope, vp, probs)
	if main.landscape:
		_tiny(main.ui_root, probs)
	for p: Control in main.ui_root.find_children("*", "PanelContainer", true, false):  # a popup's panel, its border included
		if p.get_parent() is CenterContainer and p.is_visible_in_tree() and not vp.grow(1.0).encloses(nav._grect(p)):
			probs.append([2, "POPUP bigger than the screen: %s" % _r(nav._grect(p))])
	for o in [main._menu, main._levelup, main._dead, main._results, main._pause, main._chest, main._victory, main._build]:
		var center: Control = o[1].get_parent()
		if o[0].visible and o[1].get_combined_minimum_size().x * center.scale.x > vp.size.x + 1.0:
			probs.append([2, "WIDE column needs %d px of %d: %s" % [int(o[1].get_combined_minimum_size().x * center.scale.x), int(vp.size.x), _widest(o[1], vp.size.x / center.scale.x)]])
		if o[0].visible and center.scale.x < 0.7:
			probs.append([3, "SHRUNK overlay to %d%%" % int(center.scale.x * 100.0)])
	_move_mouse(Vector2(-50, -50))
	var worst := 9
	for p in probs:
		worst = mini(worst, int(p[0]))
	if worst <= 2:
		fails += 1
	elif worst == 3:
		warns += 1
	var line := "%-22s %s" % [name, "ok" if probs.is_empty() else ("FAIL" if worst <= 2 else "warn")]
	print(line)
	report.append(line)
	for p in probs:
		var pl := "    S%d %s" % [p[0], p[1]]
		print(pl)
		report.append(pl)
	if out != "" and (all_shots or not probs.is_empty()):
		root.get_texture().get_image().save_png("%s/%s_%s.png" % [out, tag.replace(" ", "_"), name])


## [the visible area for c (window ∩ clipping parents), inside a scroll list?]
func _clip(c: Control, vp: Rect2) -> Array:
	var r := vp
	var scrolled := false
	var p := c.get_parent()
	while p != null and p is Control:
		var pc := p as Control
		if pc is ScrollContainer:
			scrolled = true
			r = r.intersection(nav._grect(pc))
		elif pc.clip_contents:
			r = r.intersection(nav._grect(pc))
		p = p.get_parent()
	return [r, scrolled]


func _labels(n: Node, vp: Rect2, probs: Array) -> void:
	for ch in n.get_children():
		if not (ch is Control) or not (ch as Control).visible:
			continue
		if ch is ScrollContainer:
			continue  # list contents scroll; the list itself is a control
		if ch is Label and (ch as Label).text.strip_edges() != "" and (ch as Label).modulate.a > 0.05:
			var l := ch as Label
			var r: Rect2 = nav._grect(l)
			var txt := l.text.left(24).replace("\n", " ")
			if r.size.x > 1.0 and not vp.grow(2.0).encloses(r):
				probs.append([3, "TEXT off-screen \"%s\" at %s" % [txt, _r(r)]])
			elif l.max_lines_visible > 0 and l.get_line_count() > l.max_lines_visible:
				probs.append([3, "TEXT truncated \"%s\" (%d of %d lines)" % [txt, l.max_lines_visible, l.get_line_count()]])
			elif (l.clip_text or l.text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING) and l.autowrap_mode == TextServer.AUTOWRAP_OFF:
				var w := l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x
				if w > l.size.x + 1.0:
					probs.append([3, "TEXT truncated \"%s\" (%d of %d px)" % [txt, int(l.size.x), int(w)]])
			elif l.autowrap_mode != TextServer.AUTOWRAP_OFF and l.size.x < 80.0 and l.get_line_count() > 3:
				probs.append([3, "TEXT squashed \"%s\" (%d px wide, %d lines)" % [txt, int(l.size.x), l.get_line_count()]])
		_labels(ch, vp, probs)


## CrazyGames asks for at least 11 px text in an 800x450 frame (desktop layout).
const MIN_PX := 10.9


func _tiny(n: Node, probs: Array) -> void:
	for ch in n.get_children():
		if not (ch is Control) or not (ch as Control).is_visible_in_tree():
			continue
		var c := ch as Control
		var txt := str(c.get("text")) if (c is Label or c is Button) else ""
		if txt.strip_edges() != "" and c.modulate.a > 0.05:
			var sc: float = (root.get_screen_transform() * c.get_global_transform_with_canvas()).get_scale().y
			var px := c.get_theme_font_size("font_size") * sc
			if px < MIN_PX:
				probs.append([3, "TINY text %.1f px \"%s\"" % [px, txt.left(24).replace("\n", " ")]])
		_tiny(c, probs)


## The chain of controls that forces a column wider than `limit` (deepest last).
func _widest(n: Control, limit: float) -> String:
	var path: Array = []
	var cur := n
	while cur != null:
		var next: Control = null
		for ch in cur.get_children():
			if ch is Control and (ch as Control).visible and (ch as Control).get_combined_minimum_size().x > limit - 40.0:
				if next == null or (ch as Control).get_combined_minimum_size().x > next.get_combined_minimum_size().x:
					next = ch
		if next == null:
			break
		cur = next
		var t := ""
		if cur is Label:
			t = " \"%s\"" % (cur as Label).text.left(30).replace("\n", " ")
		elif cur is Button:
			t = " \"%s\"" % (cur as Button).text.left(30).replace("\n", " ")
		path.append("%s%s %d" % [cur.get_class(), t, int(cur.get_combined_minimum_size().x)])
	return " > ".join(PackedStringArray(path.slice(maxi(0, path.size() - 3))))


## Debug for "hits nothing": the controls (and windows) whose rect holds p.
func _under(p: Vector2) -> String:
	var hits: Array = []
	_collect_under(root, p, hits)
	for w in root.get_children(true):
		if w is Window and (w as Window).visible:
			hits.append("Window %s %s" % [w.get_class(), (w as Window).position])
	return ", ".join(PackedStringArray(hits.slice(maxi(0, hits.size() - 6))))


func _collect_under(n: Node, p: Vector2, hits: Array) -> void:
	for ch in n.get_children():
		if ch is CanvasItem and not (ch as CanvasItem).visible:
			continue
		if ch is Control and (ch as Control).mouse_filter != Control.MOUSE_FILTER_IGNORE and nav._grect(ch).has_point(p):
			hits.append("%s(%s)" % [ch.get_class(), ["S", "P", "I"][(ch as Control).mouse_filter]])
		_collect_under(ch, p, hits)


func _move_mouse(p: Vector2) -> void:
	for w in root.get_children(true):  # a tooltip left by the last hover would sit over the next control (internal child)
		if w is Popup and (w as Window).visible:
			(w as Window).hide()
	var e := InputEventMouseMotion.new()
	e.position = p
	e.global_position = p
	root.push_input(e, true)


func _name(c: Control) -> String:
	if c is Button and (c as Button).text.strip_edges() != "":
		return "\"%s\"" % (c as Button).text.left(20).replace("\n", " ")
	if c.has_meta("nav_id"):
		return str(c.get_meta("nav_id"))
	return "%s(%s)" % [c.get_class(), c.name]


func _r(r: Rect2) -> String:
	return "(%d,%d %dx%d)" % [r.position.x, r.position.y, r.size.x, r.size.y]


func _is(c: Node, file: String) -> bool:
	var sc: Script = c.get_script()
	return sc != null and sc.resource_path.ends_with(file)


func _find(n: Node, ok: Callable) -> Control:
	for ch in n.get_children():
		if ch is Control and ok.call(ch):
			return ch
		var r := _find(ch, ok)
		if r != null:
			return r
	return null
