extends SceneTree
## QA step Q5 (docs/QA_PLAN.md), input through Godot's real input pipeline
## (Input.parse_input_event: touch → emulated mouse → GUI → Main), not
## `pressed.emit()`: the joystick with a second finger on DASH / UPGRADE /
## pause, a drag that starts on a HUD button, very fast taps on level-up
## cards / chest CONTINUE / Nucleus COLLECT (one reward, no tap leaking into
## play), a finger held through an overlay; desktop: the mouse alone through
## every menu screen and back (its BACK button), Backspace (and Esc outside
## CrazyGames) leaving every screen, hover tooltips never covering their button.
##   godot --headless --path . -s res://tools/qa/input.gd -- [--crazygames]
##   xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1280x720 -s res://tools/qa/input.gd -- --crazygames
## (tooltips need a real window: they are skipped headless.) Exit 1 on any failure.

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
var _headless := false


func _initialize() -> void:
	OS.add_logger(errors)
	_headless = DisplayServer.get_name() == "headless"
	save = root.get_node("Save")
	Profiles.use(save, "rich", GameData.load_all())
	main = load("res://scenes/main.tscn").instantiate()
	main.name = "Main"
	root.add_child(main)
	main.intro_enabled = false  # the pre-round screen would cover what this checks


func _process(_d: float) -> bool:
	if not _started:
		_started = true
		_run_all.call_deferred()
	return false


func _run_all() -> void:
	await _frames(20)
	errors.take()
	print("INPUT %s, window %s%s" % ["crazygames" if main.crazygames else "plain", DisplayServer.window_get_size(), " (headless)" if _headless else ""])
	await _scenario("round intro: a tap or a key skips it", _intro_skip)
	await _scenario("touch lands where it is aimed", _calibrate)
	await _scenario("stick + DASH with a second finger", _stick_dash)
	await _scenario("stick + second finger anywhere dashes", _stick_second)
	await _scenario("drag that starts on DASH", _drag_from_dash)
	await _scenario("stick + UPGRADE, finger held through it", _stick_upgrade)
	await _scenario("stick + pause button", _stick_pause)
	await _scenario("fast taps on a level-up card", _fast_card)
	await _scenario("fast taps on chest CONTINUE", _fast_chest)
	await _scenario("fast taps on Nucleus COLLECT", _fast_collect)
	await _scenario("mouse only: every screen and back", _mouse_screens)
	await _scenario("Backspace / Esc leaves every screen", _keys_back)
	await _scenario("tooltips never cover their button", _tooltips)
	await _scenario("a closing shop / Lab popup can't be bought from", _fading_popup)
	await _scenario("Enter opens a tile after a mouse drag", _drag_then_enter)
	await _scenario("Side Effect card locked while a pick flies", _side_mid_pick)
	await _scenario("Android Back: pause settings -> pause", _back_from_settings)
	await _scenario("results UPGRADES still opens after an ad", _upgrades_after_ad)
	print("INPUT %s: %d scenario(s) failed" % ["FAIL" if fails > 0 else "ok", fails])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(save.path))
	quit(1 if fails > 0 else 0)


func _scenario(name: String, f: Callable) -> void:
	_probs = []
	await f.call()
	await _frames(10)
	for e in errors.take():
		_probs.append("S1 SCRIPT ERROR " + str(e))
	if _probs.is_empty():
		print("%-44s ok" % name)
	else:
		fails += 1
		print("%-44s FAIL" % name)
		for p in _probs:
			print("    " + str(p))


func _bad(msg: String) -> void:
	_probs.append(msg)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


## Real seconds and as many frames: animations count frames under --fixed-fps,
## so on a busy machine a wall-clock wait alone tapped cards still sliding in.
func _secs(s: float) -> void:
	var t := Time.get_ticks_msec() + int(s * 1000.0)
	var left := ceili(s * 60.0)
	while Time.get_ticks_msec() < t or left > 0:
		left -= 1
		await process_frame


func _until(cond: Callable, s: float = 5.0) -> bool:
	var t := Time.get_ticks_msec() + int(s * 1000.0)
	var left := ceili(s * 60.0)  # frames too, like _secs
	while Time.get_ticks_msec() < t or left > 0:
		if cond.call():
			return true
		left -= 1
		await process_frame
	return cond.call()


# --------------------------------------------------------------- events

## Viewport (game) position → window pixels, the space real events arrive in.
func _win(p: Vector2) -> Vector2:
	return root.get_final_transform() * p


func _touch(i: int, p: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = _win(p)
	e.pressed = down
	Input.parse_input_event(e)


func _drag(i: int, p: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = i
	e.position = _win(p)
	Input.parse_input_event(e)


func _tap(i: int, p: Vector2) -> void:
	_touch(i, p, true)
	await _frames(2)
	_touch(i, p, false)
	await _frames(2)


func _move_mouse(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = _win(p)
	e.global_position = e.position
	Input.parse_input_event(e)


func _click(p: Vector2) -> void:
	_move_mouse(p)
	await _frames(1)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = _win(p)
		e.global_position = e.position
		e.pressed = down
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		Input.parse_input_event(e)
		await _frames(2)


func _key(k: int) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = k
		e.keycode = k
		e.pressed = down
		Input.parse_input_event(e)
		await _frames(2)


func _arg(k: String) -> String:
	var a := OS.get_cmdline_user_args()
	var i := a.find(k)
	return a[i + 1] if i >= 0 and i + 1 < a.size() else ""


func _center(c: Control) -> Vector2:
	return c.get_global_rect().get_center()


func _intro_skip() -> void:
	if not main.overhaul:
		return
	main.intro_enabled = true
	for how in ["tap", "key"]:
		main._hide_all()
		main._intro_seen = {}
		main._start_run(false)
		await _frames(20)
		if main._intro == null:
			_bad("S2 no intro at the start of a run")
			break
		if main.world.time > 0.01:
			_bad("S2 the world ran under the intro (%.2f s)" % main.world.time)
		if how == "tap":
			await _tap(0, root.get_visible_rect().size / 2.0)
		else:
			await _key(KEY_SPACE)
		await _frames(14)
		if main._intro != null:
			_bad("S2 a %s did not skip the intro" % how)
		elif main.world.time <= 0.0:
			_bad("S2 the round did not start after a %s" % how)
	main.intro_enabled = false
	main._show_menu()
	await _frames(10)


# ---------------------------------------------------------------- setup

func _run(mode: String = "classic") -> void:
	main._hide_all()
	save.mode = mode
	if main.stages_build:  # the campaign: a mode other than the stages is a side mode
		main._side = "" if mode == "classic" else mode
		main.campaign = mode == "classic"
	main._start_run(false)
	main.world.time = 60.0
	main.world.p_dash_charges = 9
	main.world.stats["dash_charges"] = 9.0
	await _frames(10)


func _levels() -> int:
	var n := 0
	for id in main.world.owned:
		n += int(main.world.owned[id])
	return n


func _stick_check(where: String) -> void:
	if main.hud.stick_active or main._touch_index != -1:
		_bad("S2 the joystick is still held %s (no finger down): the cell drifts" % where)


func _find(n: Node, text: String) -> Button:
	for ch in n.get_children():
		if ch is Button and (ch as Button).is_visible_in_tree() and (ch as Button).text.to_upper().begins_with(text.to_upper()):
			return ch
		var r := _find(ch, text)
		if r != null:
			return r
	return null


func _all_buttons(n: Node, out: Array) -> Array:
	for ch in n.get_children():
		if ch is BaseButton and (ch as Control).is_visible_in_tree():
			out.append(ch)
		_all_buttons(ch, out)
	return out


# ------------------------------------------------------------- scenarios

func _calibrate() -> void:
	await _run()
	var p := Vector2(main.hud.size.x * 0.3, main.hud.size.y * 0.6)
	_touch(0, p, true)
	await _frames(2)
	if not main.hud.stick_active:
		_bad("S1 a touch in the open field did not grab the joystick")
	elif main.hud.stick_origin.distance_to(p) > 2.0:
		_bad("S2 touch landed at %s, aimed at %s" % [main.hud.stick_origin, p])
	_touch(0, p, false)
	await _frames(2)
	_stick_check("after lifting the finger")


func _stick_dash() -> void:
	await _run()
	var p := Vector2(main.hud.size.x * 0.3, main.hud.size.y * 0.6)
	var start: Vector2 = main.world.p_pos
	_touch(0, p, true)
	await _frames(2)
	_drag(0, p + Vector2(0, -main.hud.stick_radius))  # full tilt up
	await _frames(4)
	var d0: int = main.world.dashes
	await _tap(1, main.hud.dash_center())
	if main.world.dashes != d0 + 1:
		_bad("S2 DASH tapped with a second finger while steering: %d dashes" % (main.world.dashes - d0))
	await _frames(10)
	if not main.hud.stick_active:
		_bad("S2 the second finger let go of the joystick")
	if main.world.p_pos.y >= start.y - 5.0:
		_bad("S2 the cell did not move up while the stick was held (%s → %s)" % [start, main.world.p_pos])
	_touch(0, p, false)
	await _frames(2)
	_stick_check("after both fingers lifted")


func _stick_second() -> void:
	await _run()
	var p := Vector2(main.hud.size.x * 0.3, main.hud.size.y * 0.6)
	_touch(0, p, true)
	await _frames(2)
	var d0: int = main.world.dashes
	await _tap(1, Vector2(main.hud.size.x * 0.6, main.hud.size.y * 0.4))
	if main.world.dashes != d0 + 1:
		_bad("S3 a second finger in the field while steering gave %d dashes (1 by design)" % (main.world.dashes - d0))
	if not main.hud.stick_active or main.hud.stick_origin.distance_to(p) > 2.0:
		_bad("S2 the second finger moved or released the joystick")
	_touch(0, p, false)
	await _frames(2)
	_stick_check("after both fingers lifted")


func _drag_from_dash() -> void:
	await _run()
	var c: Vector2 = main.hud.dash_center()
	var d0: int = main.world.dashes
	var start: Vector2 = main.world.p_pos
	_touch(0, c, true)
	await _frames(2)
	for k in 8:
		_drag(0, c + Vector2(-40.0 * (k + 1), -30.0 * (k + 1)))
		await _frames(1)
	if main.world.dashes != d0 + 1:
		_bad("S3 a drag that starts on DASH gave %d dashes" % (main.world.dashes - d0))
	if main.hud.stick_active:
		_bad("S3 a drag that starts on DASH grabbed the joystick")
	_touch(0, c + Vector2(-320, -240), false)
	await _frames(2)
	_stick_check("after the drag from DASH")
	# The next finger must steer as normal.
	var p := Vector2(main.hud.size.x * 0.3, main.hud.size.y * 0.6)
	_touch(0, p, true)
	await _frames(2)
	if not main.hud.stick_active:
		_bad("S2 after a drag from DASH the next touch does not steer")
	_touch(0, p, false)
	await _frames(2)
	if start == Vector2.INF:
		pass


func _stick_upgrade() -> void:
	await _run()
	main.world.pending_levelups = 1
	main.world.stats["mutation"] = 0.0  # one card = one level here, or a double pick could hide behind the Lab's MUTATION
	main.hud.queue_redraw()
	await _frames(4)
	var p := Vector2(main.hud.size.x * 0.3, main.hud.size.y * 0.6)
	_touch(0, p, true)
	await _frames(2)
	_drag(0, p + Vector2(main.hud.stick_radius, 0))
	await _frames(2)
	await _tap(1, main.hud.upgrade_center())
	if main.screen != "levelup":
		_bad("S2 UPGRADE tapped with a second finger while steering did not open the level-up (screen %s)" % main.screen)
		_touch(0, p, false)
		return
	_stick_check("while the level-up is open")
	await _secs(0.8)  # the cards slide in
	# The steering finger is still down; the other finger picks a card.
	var before := _levels()
	await _tap(1, _center(main._pick_keys[0]))
	await _secs(1.0)
	if _levels() != before + 1:
		_bad("S2 a card tapped by a second finger (first still down) gave %d levels" % (_levels() - before))
	if main.screen == "levelup":
		# Only finger 0 emulates the mouse: lift it and tap with it.
		_touch(0, p, false)
		await _frames(2)
		await _tap(0, _center(main._pick_keys[0]))
		await _secs(1.0)
	if main.screen != "playing":
		_bad("S2 not back in play after the pick (screen %s)" % main.screen)
	_touch(0, p, false)
	_touch(1, p, false)
	await _frames(4)
	_stick_check("after the level-up")
	await _frames(20)
	# (p_vel is your input only: currents and Magnet elites may still move the cell)
	if main.world.p_vel.length() > 1.0:
		_bad("S2 the cell keeps swimming after the level-up with no finger down")


func _stick_pause() -> void:
	await _run()
	var p := Vector2(main.hud.size.x * 0.3, main.hud.size.y * 0.6)
	_touch(0, p, true)
	await _frames(2)
	_drag(0, p + Vector2(0, main.hud.stick_radius))
	await _frames(2)
	# Finger 1 does not emulate the mouse, so the pause button (a GUI Button)
	# only answers finger 0: tap it with finger 1 and note what happens.
	await _tap(1, _center(main.pause_btn))
	var by_second: bool = main.screen == "paused"
	if not by_second:
		_touch(0, p, false)
		await _frames(2)
		await _tap(0, _center(main.pause_btn))
	if main.screen != "paused":
		_bad("S2 the pause button did not pause (screen %s)" % main.screen)
		return
	if not by_second:
		print("    note: pause needs the first finger (a second finger while steering dashes instead)")
	_touch(0, p, false)
	await _frames(2)
	main._resume()
	await _frames(4)
	_stick_check("after pause → resume")
	var pos: Vector2 = main.world.p_pos
	await _frames(20)
	if main.world.p_pos.distance_to(pos) > 1.0:
		_bad("S2 the cell drifts after resuming with no finger down")


## Taps every frame on one spot for `n` taps; returns once all are sent.
func _spam(p: Vector2, n: int) -> void:
	for k in n:
		_touch(0, p, true)
		await _frames(1)
		_touch(0, p, false)
		await _frames(1)


func _fast_card() -> void:
	await _run()
	main.world.pending_levelups = 1
	main.world.stats["mutation"] = 0.0  # one card = one level here, or a double pick could hide behind the Lab's MUTATION
	main._open_banked()
	await _secs(0.8)
	var before := _levels()
	var d0: int = main.world.dashes
	var p := _center(main._pick_keys[0])
	await _spam(p, 8)
	await _secs(1.0)
	if _levels() != before + 1:
		_bad("S2 8 fast taps on a card gave %d levels" % (_levels() - before))
	if main.world.dashes != d0:
		_bad("S3 taps on a card leaked into play: %d dashes" % (main.world.dashes - d0))
	await _frames(2)
	_stick_check("after fast taps on a card")


func _fast_chest() -> void:
	await _run()
	var opened: int = main.world.chests_opened
	main.world._open_chest(1)
	main._show_chest()
	var ok := await _until(func() -> bool: return is_instance_valid(main._chest_cont) and main._chest_cont.is_visible_in_tree() and not main._chest_cont.disabled, 10.0)
	if not ok:
		_bad("S2 the chest never showed CONTINUE")
		return
	await _secs(0.4)  # its fade-in
	var d0: int = main.world.dashes
	await _spam(_center(main._chest_cont), 8)
	await _secs(0.5)
	if main.world.chests_opened != opened + 1:
		_bad("S2 one chest counted %d times" % (main.world.chests_opened - opened))
	if main.screen != "playing":
		_bad("S2 after fast taps on CONTINUE: screen %s" % main.screen)
	if main.world.dashes != d0:
		_bad("S3 taps on CONTINUE leaked into play: %d dashes" % (main.world.dashes - d0))
	_stick_check("after fast taps on CONTINUE")


func _fast_collect() -> void:
	await _run("nucleus")
	if not main.world.def_on:
		_bad("S2 could not start Nucleus")
		return
	main.world.state = "defense_won"
	main._show_defense_won()
	await _secs(1.0)
	var b := _find(main._victory[1], "COLLECT")
	if b == null:
		_bad("S2 no COLLECT button")
		return
	var gold: int = save.profile.gold
	var runs: int = int(save.profile.stats.get("runs", 0))
	await _spam(_center(b), 8)
	await _secs(1.0)
	if main.screen != "results":
		_bad("S2 after fast taps on COLLECT: screen %s" % main.screen)
	if int(save.profile.stats.get("runs", 0)) != runs + 1:
		_bad("S2 fast taps on COLLECT recorded %d runs" % (int(save.profile.stats.get("runs", 0)) - runs))
	print("    note: gold %d → %d" % [gold, save.profile.gold])
	await _secs(3.0)
	var m := _find(main._results[1], "Menu")
	if m != null:
		await _click(_center(m))
	await _until(func() -> bool: return main.screen == "menu", 15.0)


# ---------------------------------------------------------------- desktop

## [label, open with] for every menu screen with a BACK button.
func _screens() -> Array:
	return [
		["shop", func() -> void: main._show_shop()],
		["lab", func() -> void: main._show_lab()],
		["abilities", func() -> void: main._show_abilities()],
		["arsenal", func() -> void: main._show_arsenal()],
		["style", func() -> void: main._show_style()],
		["handbook", func() -> void: main._show_handbook()],
		["profile", func() -> void: main._show_profile()],
		["missions", func() -> void: main._show_missions()],
		["settings", func() -> void: main._show_settings()],
	]


func _home() -> void:
	main._hide_all()
	main._show_menu()
	await _frames(20)


## The mouse alone: each menu screen opened from its hub button (when the hub
## has one) and left with a click on its BACK button.
func _mouse_screens() -> void:
	await _home()
	var left := 0
	for s in _screens():
		await _home()
		s[1].call()
		await _secs(0.6)  # screen slide-in
		var page: String = main._menu_page
		var back := _find(main._menu[0], "BACK")
		if back == null:
			back = _find(main._menu[0], "< BACK")
		if back == null:
			back = _find(main._menu[0], "DONE")
		if back == null:
			_bad("S2 %s: no BACK button for a mouse player" % s[0])
			continue
		var r := back.get_global_rect()
		var vp := Rect2(Vector2.ZERO, root.get_visible_rect().size)
		if not vp.encloses(r):
			_bad("S2 %s: BACK is outside the window (%s)" % [s[0], r])
			continue
		await _click(r.get_center())
		await _secs(0.6)
		if main._menu_page == page and main.screen == "menu":
			_bad("S2 %s: clicking BACK did not leave the screen" % s[0])
		else:
			left += 1
	print("    %d screen(s) left by a mouse click on BACK (%s)" % [left, ", ".join(_screens().map(func(x: Array) -> String: return x[0]))])


func _keys_back() -> void:
	var keys := [KEY_BACKSPACE]
	if not main.crazygames:
		keys.append(KEY_ESCAPE)  # CrazyGames: Esc leaves fullscreen, the page keeps it
	for k in keys:
		for s in _screens():
			await _home()
			s[1].call()
			await _secs(0.6)
			var page: String = main._menu_page
			await _key(k)
			await _secs(0.4)
			if main._menu_page == page:
				_bad("S2 %s: %s did not leave the screen" % [s[0], OS.get_keycode_string(k)])
		# In a run: pause → Back resumes, level-up → Back = Later.
		await _run()
		main._pause_run()
		await _secs(0.5)
		await _key(k)
		await _secs(0.4)
		if main.screen != "playing":
			_bad("S2 pause: %s did not resume (screen %s)" % [OS.get_keycode_string(k), main.screen])
		main._hide_all()
		main._set_screen("playing")


## Hovers every button that has a tooltip on the screens that use them (Upgrades,
## the Lab, the Arsenal, Profile) and checks the tooltip popup does not overlap
## the button under the mouse.
func _tooltips() -> void:
	if _headless:
		print("    skipped: needs a window (xvfb)")
		return
	if not load("res://scripts/ui/ui_kit.gd").hover:
		print("    skipped: no hover in this build (tooltips are desktop only)")
		return
	var checked := 0
	for s in [["shop", func() -> void: main._show_shop()], ["lab", func() -> void: main._show_lab()],
			["arsenal", func() -> void: main._show_arsenal()], ["profile", func() -> void: main._show_profile()]]:
		await _home()
		s[1].call()
		await _secs(0.8)
		var with_tip: Array = []
		for b in _all_buttons(main._menu[0], []):
			if (b as Control).has_meta("ui_tip") and Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(b.get_global_rect()):
				with_tip.append(b)
		var n := 0
		for b in with_tip:
			if n >= 3:
				break
			n += 1
			var r: Rect2 = b.get_global_rect()
			var at := r.position + Vector2(r.size.x * 0.5, r.size.y * 0.4)
			_move_mouse(at)
			await _frames(1)
			_move_mouse(at + Vector2(1, 0))
			var tip := Rect2()
			for k in 10:  # up to 4 s: on a busy machine few frames pass in the usual 0.9
				await _secs(0.4)
				tip = _tooltip_rect()
				if tip.size != Vector2.ZERO:
					break
			await _secs(0.5)  # settled
			tip = _tooltip_rect()
			if tip.size == Vector2.ZERO:
				_bad("S3 %s: no tooltip appeared over '%s'" % [s[0], str((b as Control).get_meta("ui_tip")).get_slice("\n", 0)])
				continue
			checked += 1
			var shot := _arg("--shot")
			if shot != "" and checked <= 3:
				root.get_texture().get_image().save_png("%s/tip_%s_%d.png" % [shot, s[0], n])
			if tip.intersects(r.grow(-2)):
				_bad("S3 %s: the tooltip %s covers its button %s ('%s')" % [s[0], tip, r, str((b as Control).get_meta("ui_tip")).get_slice(":", 0)])
			if not Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(tip):
				_bad("S3 %s: the tooltip %s sticks out of the window" % [s[0], tip])
			_move_mouse(Vector2(2, 2))
			await _frames(4)
	print("    %d tooltip(s) checked" % checked)


## The visible tooltip, in viewport coordinates (embedded popup or custom panel).
func _tooltip_rect() -> Rect2:
	for w in root.get_embedded_subwindows():
		if w.visible and w is PopupPanel or (w.visible and w.get_class() == "PopupPanel"):
			return Rect2(Vector2(w.position), Vector2(w.size))
	var t := root.find_child("UiTip", true, false)
	if t is Control and (t as Control).visible:
		return (t as Control).get_global_rect()
	return Rect2()


# ---------------------------------------------- the 2026-12-27 audit's fixes

func _screen_of(n: Node, cls: String) -> Node:
	for ch in n.get_children():
		if ch is Control and ch.is_visible_in_tree() and ch.get_script() != null and ch.get_script().get_global_name() == cls:
			return ch
		var r := _screen_of(ch, cls)
		if r != null:
			return r
	return null


func _fading_popup() -> void:  # B-031
	main._hide_all()
	main._show_menu()
	await _frames(10)
	for which in ["MetaShop", "LabScreen"]:
		save.profile.meta_levels.clear()
		save.profile.lab.clear()
		var scr: Node
		if which == "MetaShop":
			main._show_shop()
			await _frames(10)
			scr = _screen_of(main, which)
			scr._open(GameData.shop_items(main.data, save.profile)[0])
		else:
			main._show_lab()
			await _frames(10)
			scr = _screen_of(main, which)
			var br: Dictionary = main.data.lab.branches[0]
			scr._open(br.nodes[0], br)
		await _secs(0.4)
		var buy: Button = _all_buttons(scr._popup, []).filter(func(b: Button) -> bool: return b.size.y > 100.0).back()
		var had := [save.gold, save.profile.genes]
		var at := _center(buy)
		scr._close_popup(true)
		await _click(at)
		if had != [save.gold, save.profile.genes]:
			_bad("S2 %s: its fading popup still spent %s -> %s" % [which, had, [save.gold, save.profile.genes]])
		await _secs(0.3)
	main._show_menu()


func _drag_then_enter() -> void:  # B-032
	await _frames(10)
	main._show_shop()
	await _secs(0.4)
	var scr := _screen_of(main, "MetaShop")
	var from := _center(scr._scroll)
	for k in 5:  # press, three moves, release
		var e: InputEventMouse
		if k in [0, 4]:
			e = InputEventMouseButton.new()
			(e as InputEventMouseButton).button_index = MOUSE_BUTTON_LEFT
			(e as InputEventMouseButton).pressed = k == 0
		else:
			e = InputEventMouseMotion.new()
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if k < 4 else 0
		e.position = _win(from + Vector2(0, -30.0 * mini(k, 3)))
		e.global_position = e.position
		Input.parse_input_event(e)
		await _frames(2)
	if scr._popup != null:
		_bad("S2 letting go of a drag opened the tile under it")
	for k in 8:
		if main.nav.cur != null and scr._scroll.is_ancestor_of(main.nav.cur):
			break
		await _key(KEY_DOWN)
	await _key(KEY_ENTER)
	await _frames(5)
	if scr._popup == null:
		_bad("S2 Enter on a shop tile did nothing after a drag")
	else:
		scr._close_popup()
	main._show_menu()


func _side_mid_pick() -> void:  # B-033
	await _run("swarm")
	var w: World = main.world
	w.pending_levelups = 1
	w._open_levelup()
	w.side_offer = "glass"
	main._show_levelup()
	await _secs(1.0)
	var n := _levels()
	main._cards[0].pressed.emit()
	await _frames(2)
	await _key(KEY_1 + main._cards.size())
	await _secs(0.6)
	if not w.side_taken.is_empty() or _levels() <= n:
		_bad("S2 the Side Effect replaced the card already picked (levels %d -> %d, sides %s)" % [n, _levels(), w.side_taken])
	main._hide_all()
	main._show_menu()


func _back_from_settings() -> void:
	await _run()
	main._pause_run()
	await _frames(5)
	_find(main._pause[1], "SETTINGS").pressed.emit()
	await _frames(5)
	main._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frames(5)
	if main.screen != "paused" or _screen_of(main._pause[0], "SettingsScreen") != null:
		_bad("S3 Back in the pause settings went to '%s'" % main.screen)
	main._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	if main.screen != "playing":
		_bad("S3 a second Back did not resume")
	main._hide_all()
	main._show_menu()


func _upgrades_after_ad() -> void:
	await _run()
	main.world.state = "dead"
	if not await _until(func() -> bool: return main.screen in ["results", "dead"], 6.0):
		_bad("S2 no results after dying")
		return
	await _secs(0.5)
	save.profile.stats.deaths = int(main.bal.ads.interstitial_every_deaths) * 3
	save.profile.stats.runs = 99
	main._collect(false, main._show_shop)
	if not await _until(func() -> bool: return main._menu_page == "shop" and not root.get_node("Ads").busy, 8.0):
		_bad("S3 the shop did not open (page '%s')" % main._menu_page)
	await _secs(0.5)
	if main._menu_page != "shop":
		_bad("S3 the ad's end left the shop for '%s'" % main._menu_page)
	main._show_menu()
