extends SceneTree
## QA step Q4 (docs/QA_PLAN.md), edge states through Main: double presses on
## every reward/continue button, focus loss and the Android back button on
## every screen, window resizes (desktop <-> phone layout) mid-run and on
## overlays, pause during an Outbreak, a save written mid-run read back.
##   xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1280x720 -s res://tools/qa/edges.gd -- [--crazygames]
## Prints one line per scenario; exit 1 on any failure.

const Profiles := preload("res://tools/qa/qa_profiles.gd")


class ErrorLog extends Logger:
	var lines: Array = []
	var _m := Mutex.new()

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _notify: bool, error_type: int, _bt: Array[ScriptBacktrace]) -> void:
		if error_type != ERROR_TYPE_SCRIPT and not file.begins_with("res://"):
			return
		_m.lock()
		lines.append("%s (%s:%d %s)" % [rationale if rationale != "" else code, file.get_file(), line, function])
		_m.unlock()

	func take() -> Array:
		_m.lock()
		var out := lines.duplicate()
		lines.clear()
		_m.unlock()
		return out


var main: Node
var save: Node
var errors := ErrorLog.new()
var fails := 0
var _started := false
var _probs: Array = []


func _initialize() -> void:
	OS.add_logger(errors)
	save = root.get_node("Save")
	Profiles.use(save, "rich", GameData.load_all())
	main = load("res://scenes/main.tscn").instantiate()
	main.name = "Main"
	root.add_child(main)
	main.intro_enabled = false  # the pre-round screen would cover what this checks


func _process(_d: float) -> bool:
	if not _started:
		_started = true
		Input.warp_mouse(Vector2(DisplayServer.window_get_size()) - Vector2(2, 2))
		_run_all.call_deferred()
	return false


func _run_all() -> void:
	await _frames(20)
	errors.take()
	print("EDGES %s, window %s" % ["crazygames" if main.crazygames else "plain", DisplayServer.window_get_size()])
	await _scenario("level-up card pressed twice", _double_card)
	await _scenario("two level-up cards in one frame", _two_cards)
	await _scenario("chest CONTINUE pressed twice", _double_chest)
	await _scenario("PLAY AGAIN pressed twice", _double_again)
	await _scenario("Menu pressed twice", _double_menu)
	await _scenario("DOUBLE GOLD pressed twice", _double_gold)
	await _scenario("focus lost on every screen", _focus_everywhere)
	await _scenario("back button on every screen", _back_everywhere)
	await _scenario("focus lost again and again in a run", _focus_spam)
	await _scenario("pause during an Outbreak", _pause_outbreak)
	await _scenario("resize mid-run and on overlays", _resizes)
	await _scenario("save written mid-run reads back", _save_midrun)
	print("EDGES %s: %d scenario(s) failed" % ["FAIL" if fails > 0 else "ok", fails])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(save.path))
	quit(1 if fails > 0 else 0)


func _scenario(name: String, f: Callable) -> void:
	_probs = []
	await f.call()
	await _frames(10)
	for e in errors.take():
		_probs.append("S1 SCRIPT ERROR " + str(e))
	_overlays_sane()
	if _probs.is_empty():
		print("%-38s ok" % name)
	else:
		fails += 1
		print("%-38s FAIL" % name)
		for p in _probs:
			print("    " + str(p))


func _bad(msg: String) -> void:
	_probs.append(msg)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _secs(s: float) -> void:
	var t := Time.get_ticks_msec() + int(s * 1000.0)
	while Time.get_ticks_msec() < t:
		await process_frame


func _overlays_sane() -> void:
	var n := 0
	for o in [main._menu, main._levelup, main._dead, main._results, main._pause, main._chest, main._victory, main._build]:
		if o[0].visible:
			n += 1
	if n > 1:
		_bad("S2 %d overlays visible at once (screen %s)" % [n, main.screen])
	if main.screen == "playing" and n > 0:
		_bad("S2 an overlay is visible while playing")


# ------------------------------------------------------------------ setup

func _run(mode: String = "classic") -> void:
	if main._quit_pop != null:
		main._quit_pop[0].visible = false
	main._hide_all()
	save.mode = mode
	main._start_run(false)
	main.world.time = 60.0
	await _frames(10)


func _levelup() -> void:
	main.world.pending_levelups = 1
	main._open_banked()
	await _secs(0.8)  # the cards slide in


func _levels() -> int:
	var n := 0
	for id in main.world.owned:
		n += int(main.world.owned[id])
	return n


func _end_run() -> void:
	main.world.p_iframes = 0.0
	main.world.stats["evasion"] = 0.0
	main.world.stats["shield"] = 0.0  # (Biofilm eats a hit)
	main.world.stats["second_wind"] = 0.0
	main.world.p_hp = 1.0  # the safety net saves a healthy bar from any one hit
	main.world._hurt(1e9, "qa")
	await _secs(0.5)
	if main.screen == "dead":
		_press(main._dead[1], "No thanks")
	# The death beat counts game frames: on a slow renderer they outlast a fixed wait.
	var until := Time.get_ticks_msec() + 15000
	while main.screen == "playing" and Time.get_ticks_msec() < until:
		await process_frame
	await _secs(1.0)


## Results → Menu, waiting out the gold fly-in and any ad until the menu shows.
func _to_menu() -> void:
	_press(main._results[1], "Menu")
	var t := Time.get_ticks_msec() + 15000
	while not (main.screen == "menu" and main._menu_page == "home") and Time.get_ticks_msec() < t:
		await process_frame
	await _frames(10)


func _find(n: Node, text: String) -> Button:
	for ch in n.get_children():
		if ch is Button and (ch as Button).visible and (ch as Button).text.to_upper().begins_with(text.to_upper()):
			return ch
		var r := _find(ch, text)
		if r != null:
			return r
	return null


func _press(n: Node, text: String) -> bool:
	var b := _find(n, text)
	if b == null or b.disabled:
		return false
	b.pressed.emit()
	return true


func _note(what: int) -> void:
	main.notification(what)


# -------------------------------------------------------------- scenarios

func _double_card() -> void:
	await _run()
	await _levelup()
	var before := _levels()
	var card: Button = main._pick_keys[0]
	var want := 2 if main.world.mutation_all else 1
	card.pressed.emit()
	card.pressed.emit()
	await _secs(1.0)
	if _levels() > before + want or _levels() == before:
		_bad("S2 one card pressed twice gave %d levels" % (_levels() - before))
	if main.screen != "playing":
		_bad("S2 not back in play (screen %s)" % main.screen)


func _two_cards() -> void:
	await _levelup()
	var before := _levels()
	main._pick_keys[0].pressed.emit()
	main._pick_keys[1].pressed.emit()
	var want := 2 if main.world.mutation_all else 1  # (the Lab's Mutation: 2 levels a card)
	await _secs(1.0)
	if _levels() > before + want or _levels() == before:
		_bad("S2 two cards in one frame gave %d levels" % (_levels() - before))


func _double_chest() -> void:
	var opened: int = main.world.chests_opened
	main.world._open_chest(1)
	main._show_chest()
	var t := 0
	while not (is_instance_valid(main._chest_cont) and main._chest_cont.is_visible_in_tree() and not main._chest_cont.disabled) and t < 600:
		await process_frame
		t += 1
	var b: Button = main._chest_cont
	if b == null:
		_bad("S2 the chest never showed CONTINUE")
		return
	b.pressed.emit()
	b.pressed.emit()
	await _secs(0.5)
	if main.world.chests_opened != opened + 1:
		_bad("S2 one chest counted %d times" % (main.world.chests_opened - opened))
	if not (main.screen in ["playing", "levelup"]):
		_bad("S2 after the chest: screen %s" % main.screen)


func _double_again() -> void:
	await _end_run()
	if main.screen != "results":
		_bad("S2 no results after the run (screen %s)" % main.screen)
		return
	var gold: int = save.profile.gold
	var b: Button = null
	for text in ["PLAY AGAIN", "TRY AGAIN", "NEXT:"]:  # the campaign words the button by what comes next
		if b == null:
			b = _find(main._results[1], text)
	if b == null:
		_bad("S2 no play-again button on the results")
		return
	b.pressed.emit()
	b.pressed.emit()
	await _secs(3.0)
	if main.screen != "playing":
		_bad("S2 PLAY AGAIN twice: screen %s" % main.screen)
	if save.profile.gold != gold:
		_bad("S2 PLAY AGAIN twice changed gold by %d" % (save.profile.gold - gold))
	if main.world.time > 5.0:
		_bad("S2 the new run isn't fresh (t %.1f)" % main.world.time)


func _double_menu() -> void:
	main.world.time = 60.0
	await _end_run()
	var gold: int = save.profile.gold
	var b := _find(main._results[1], "Menu")
	b.pressed.emit()
	b.pressed.emit()
	var t := Time.get_ticks_msec() + 15000
	while main.screen != "menu" and Time.get_ticks_msec() < t:
		await process_frame
	await _secs(2.0)  # a second _show_menu would land now
	if main.screen != "menu":
		_bad("S2 Menu twice: screen %s" % main.screen)
	if save.profile.gold != gold:
		_bad("S2 Menu twice changed gold by %d" % (save.profile.gold - gold))


func _double_gold() -> void:
	await _run()
	main.world.time = 120.0
	await _end_run()
	var b := _find(main._results[1], "DOUBLE GOLD")
	if b == null:
		print("    (no DOUBLE GOLD in this build: skipped)")
		await _to_menu()
		return
	var gold: int = save.profile.gold
	var run_gold: int = main._results_gold
	b.pressed.emit()
	b.pressed.emit()
	await _secs(8.0)  # the stub ad plays in real seconds
	if save.profile.gold - gold != run_gold:
		_bad("S2 DOUBLE GOLD twice added %d, expected %d" % [save.profile.gold - gold, run_gold])
	await _to_menu()


func _focus_everywhere() -> void:
	await _run()
	for what in [MainLoop.NOTIFICATION_APPLICATION_FOCUS_OUT, MainLoop.NOTIFICATION_APPLICATION_PAUSED, Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT]:  # the last is all the web build sends (B-008)
		_note(what)
		await _frames(5)
		if main.screen != "paused":
			_bad("S2 focus lost in play didn't pause (screen %s)" % main.screen)
		main._resume()
		await _frames(5)
	await _levelup()
	_note(MainLoop.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await _frames(5)
	if main.screen != "levelup":
		_bad("S2 focus lost on a level-up left it (screen %s)" % main.screen)
	main._pick_keys[0].pressed.emit()
	await _secs(1.0)
	main.world._open_chest(1)
	main._show_chest()
	await _frames(5)
	_note(MainLoop.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await _secs(1.5)
	if main.screen != "chest":
		_bad("S2 focus lost on a chest left it (screen %s)" % main.screen)
	main._close_chest()
	await _frames(5)
	main._show_build()
	_note(MainLoop.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await _frames(5)
	main._close_build()
	await _end_run()
	_note(MainLoop.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await _frames(5)
	if main.screen != "results":
		_bad("S2 focus lost on results left it (screen %s)" % main.screen)
	await _to_menu()
	_note(MainLoop.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await _frames(5)
	if main.screen != "menu":
		_bad("S2 focus lost on the menu left it (screen %s)" % main.screen)


func _back_everywhere() -> void:
	var back := Node.NOTIFICATION_WM_GO_BACK_REQUEST
	await _run()
	_note(back)
	_note(back)  # twice: pause, then resume
	await _frames(5)
	if main.screen != "playing":
		_bad("S2 back twice in play: screen %s (pause then resume expected)" % main.screen)
	await _levelup()
	_note(back)
	await _frames(5)
	if main.screen != "playing" or main.world.pending_levelups != 1:
		_bad("S2 back on a level-up should keep it banked (screen %s, banked %d)" % [main.screen, main.world.pending_levelups])
	main._open_banked()
	await _secs(0.8)
	main._pick_keys[0].pressed.emit()
	_note(back)  # back while the picked card animates
	await _secs(1.0)
	if main.world.state == "levelup" and main.screen == "playing":
		_bad("S2 world still in a level-up while the screen is playing")
	main.world._open_chest(1)
	main._show_chest()
	await _frames(3)
	_note(back)
	_note(back)
	await _secs(0.5)
	if main.screen == "chest" and main.world.state != "chest":
		_bad("S2 chest screen without a chest")
	main._show_build()
	_note(back)
	await _frames(5)
	if main.screen != "playing":
		_bad("S2 back on BUILD: screen %s" % main.screen)
	await _end_run()
	_note(back)
	await _frames(5)
	await _to_menu()
	for page in [main._show_shop, main._show_lab, main._show_arsenal, main._show_style, main._show_handbook, main._show_settings]:
		page.call()
		await _frames(10)
		_note(back)
		await _frames(10)
		if main._menu_page != "home":
			_bad("S3 back on menu page left it on '%s' (quit popup %s, mode picker %s, screen %s)" % [main._menu_page,
				main._quit_pop != null and is_instance_valid(main._quit_pop[0]) and main._quit_pop[0].visible,
				main._mode_pick != null and is_instance_valid(main._mode_pick[0]) and main._mode_pick[0].visible, main.screen])
			main._show_menu()


func _focus_spam() -> void:
	await _run()
	main.autopilot = func(w: World) -> Vector2: return Vector2.RIGHT.rotated(w.time)
	var t0: float = main.world.time
	for i in 12:
		await _secs(0.3)
		_note(MainLoop.NOTIFICATION_APPLICATION_FOCUS_OUT)
		await _frames(2)
		if main.screen == "paused":
			main._resume()
		elif main.screen == "levelup" and main._pick_keys.size() > 0:
			main._pick_keys[0].pressed.emit()
		elif main.screen == "chest":
			main._close_chest()
	main.autopilot = Callable()
	if main.world.time <= t0:
		_bad("S2 the run didn't advance between focus losses")


func _pause_outbreak() -> void:
	await _run()
	var w: World = main.world
	w.outbreak = 1.0
	main._trigger_outbreak()
	await _frames(3)
	var left: float = w.outbreak_t
	main._pause_run()
	await _secs(2.0)
	if absf(w.outbreak_t - left) > 0.05:
		_bad("S2 the Outbreak timer ran during pause (%.2f -> %.2f)" % [left, w.outbreak_t])
	main._resume()
	await _secs(1.0)
	if w.outbreak_t >= left:
		_bad("S2 the Outbreak didn't continue after resume")


func _resizes() -> void:
	if DisplayServer.get_name() == "headless":
		print("    (headless: no window to resize, skipped)")
		return
	var sizes := [Vector2i(720, 1280), Vector2i(1280, 720), Vector2i(1024, 600), Vector2i(1920, 1080)]
	await _run()
	var screens := [
		func() -> void: pass,
		func() -> void: await _levelup(),
		func() -> void:
			if main.screen == "levelup":
				main._pick_keys[0].pressed.emit()
				await _secs(1.0)
			main._pause_run(),
		func() -> void:
			main._resume()
			main._show_build(),
		func() -> void:
			main._close_build()
			await _end_run(),
	]
	for s in screens:
		await s.call()
		for sz in sizes:
			root.get_window().size = sz
			await _frames(12)
			_fits(sz)
	root.get_window().size = Vector2i(1280, 720)
	await _frames(10)
	await _to_menu()


## The visible overlay's column must be inside the window after a resize.
func _fits(sz: Vector2i) -> void:
	var vp := root.get_visible_rect()
	for o in [main._levelup, main._results, main._pause, main._build, main._chest]:
		if not o[0].visible:
			continue
		var col: Control = o[1]
		var r := col.get_global_transform() * Rect2(Vector2.ZERO, col.size)
		if not vp.grow(4.0).encloses(r):
			_bad("S2 at %s the %s column %s sticks out of %s" % [sz, main.screen, r, vp.size])


func _save_midrun() -> void:
	await _run()
	main.world.time = 90.0
	save.write()
	var sv2: Node = load("res://scripts/autoload/save_service.gd").new()
	sv2.path = save.path
	sv2.backup = save.backup
	sv2.legacy = save.legacy
	sv2.load_save()
	var a: Dictionary = JSON.parse_string(JSON.stringify(save.profile.to_dict()))
	var b: Dictionary = JSON.parse_string(JSON.stringify(sv2.profile.to_dict()))
	for k in a:
		if JSON.stringify(a[k]) == JSON.stringify(b.get(k)):
			continue
		if a[k] is Dictionary and b.get(k) is Dictionary:
			for kk in a[k]:
				if JSON.stringify(a[k][kk]) != JSON.stringify(b[k].get(kk)):
					_bad("S2 mid-run save reads back different: %s.%s %s -> %s" % [k, kk, JSON.stringify(a[k][kk]).left(80), JSON.stringify(b[k].get(kk)).left(80)])
		else:
			_bad("S2 mid-run save reads back different: %s" % k)
	sv2.free()
	await _end_run()
	await _to_menu()
