extends SceneTree
## QA step Q2 (docs/QA_PLAN.md): a "monkey" that plays the real game by
## random input (clicks on visible buttons, keys, movement, taps) with a fixed
## seed, and checks after every action that the game is still in a sane state:
##   S1 SCRIPT ERROR  any script error
##   S1 EMPTY         a menu screen with nothing pressable for > 4 s
##   S2 OVERLAYS      two of Main's overlays visible at once, or an overlay
##                    showing while the run is "playing"
##   S2 STUCK         the same non-run screen for > 90 s of actions
## Runs are shortened: now and then the monkey jumps the run clock forward or
## ends the run (death, win, nucleus lost), so it reaches results and menus.
##   xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 720x1280 -s res://tools/qa/monkey.gd -- [--crazygames] --seed 1 --steps 2000 [--profile fresh|rich|new] [--out DIR]
## A failure prints the seed, the step and the last actions (replay with the
## same arguments) and saves a screenshot. Exit code 1 on any failure.

const Profiles := preload("res://tools/qa/qa_profiles.gd")
const SETTLE_S := 0.35  # wait between actions (game time keeps running)
const KEYS := [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_ENTER, KEY_SPACE, KEY_BACKSPACE, KEY_ESCAPE, KEY_TAB,
	KEY_1, KEY_2, KEY_3, KEY_4, KEY_E, KEY_P, KEY_B, KEY_Q, KEY_R, KEY_F2]
const MOVE := [KEY_W, KEY_A, KEY_S, KEY_D]


class ErrorLog extends Logger:
	var lines: Array = []
	var _m := Mutex.new()

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _notify: bool, error_type: int, _bt: Array[ScriptBacktrace]) -> void:
		if error_type != ERROR_TYPE_SCRIPT and not file.begins_with("res://"):
			return
		if rationale.begins_with("Parse JSON") or code.begins_with("Parse JSON"):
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
var nav
var save: Node
var rng := RandomNumberGenerator.new()
var seed_v := 1
var max_steps := 2000
var out := ""
var errors := ErrorLog.new()
var step := 0
var _actions: Array = []
var fails := 0
var _t := 0.0
var _started := false
var _empty_s := 0.0
var _screen_s := 0.0
var _last_screen := ""
var _held := -1
var _counts := {}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	seed_v = int(_arg(args, "--seed", "1"))
	max_steps = int(_arg(args, "--steps", "2000"))
	out = _arg(args, "--out", "")
	if out != "":
		DirAccess.make_dir_recursive_absolute(out)
	rng.seed = seed_v
	OS.add_logger(errors)
	save = root.get_node("Save")
	var kind := _arg(args, "--profile", "fresh")
	if kind == "new":
		Profiles.use(save, "new", GameData.load_all())  # first launch: straight into Patient Zero
	else:
		Profiles.use(save, kind, GameData.load_all())
	main = load("res://scenes/main.tscn").instantiate()
	main.name = "Main"
	root.add_child(main)


func _arg(args: PackedStringArray, k: String, d: String) -> String:
	var at := args.find(k)
	return args[at + 1] if at >= 0 and at + 1 < args.size() else d


func _process(delta: float) -> bool:
	if not _started:
		_started = true
		nav = main.nav
		Input.warp_mouse(Vector2(DisplayServer.window_get_size()) - Vector2(2, 2))  # the sandbox's real cursor sits mid-window: its tooltip would cover controls
		errors.take()
		print("MONKEY seed %d, %d steps, %s, window %s" % [seed_v, max_steps, "crazygames" if main.crazygames else "plain", DisplayServer.window_get_size()])
		return false
	_t += delta
	_watch(delta)
	if _t < SETTLE_S:
		return false
	_t = 0.0
	_check()
	if fails > 0 or step >= max_steps:
		_release()
		var c := []
		for k in _counts:
			c.append("%s %d" % [k, _counts[k]])
		print("MONKEY seed %d: %s after %d steps (%s)" % [seed_v, "FAIL" if fails > 0 else "ok", step, ", ".join(PackedStringArray(c))])
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save.path))
		quit(1 if fails > 0 else 0)
		return true
	step += 1
	_act()
	return false


# ------------------------------------------------------------------ actions

func _act() -> void:
	var s: String = main.screen
	_counts[s] = int(_counts.get(s, 0)) + 1
	if s == "playing" and main.world != null:
		var r := rng.randf()
		if r < 0.04:
			_end_run()
		elif r < 0.10:
			main.world.time += 40.0
			_log("time +40 -> %d" % int(main.world.time))
		elif r < 0.16 and main.world.state == "playing":
			main.world.pending_levelups += 1  # a banked level-up, opened like the HUD button does
			main._open_banked()
			_log("level-up")
		elif r < 0.19 and main.world.state == "playing":
			main.world._open_chest(1 + rng.randi() % 3)
			main._show_chest()
			_log("chest")
		elif r < 0.23 and main.world.ability != "":
			main.world.ab_kills = main.world.ability_cost()
			main._use_ability()
			_log("ability %s" % main.world.ability)
		elif r < 0.40:
			_move()
		elif r < 0.65:
			_key(KEYS[rng.randi() % KEYS.size()])
		elif r < 0.85:
			_tap_random()
		else:
			_click_any()
		return
	var r2 := rng.randf()
	if r2 < 0.70:
		_click_any()
	elif r2 < 0.92:
		_key(KEYS[rng.randi() % KEYS.size()])
	else:
		_tap_random()


func _end_run() -> void:
	var w = main.world
	var k := rng.randi() % 3
	if w.def_on:
		w._hurt_core(1e9)
		_log("end: nucleus lost")
	elif bool(w.bal.get("boss_kill_wins", false)) and k < 2 and w.state == "playing":  # the campaign: beat the stage's boss
		var b: int = w.boss_index
		if b < 0:
			for e in w.enemy_defs:
				if str(e.behavior) == "boss":
					w._add_enemy(str(e.id), w.p_pos + Vector2(0, -260))
			w.boss_arrive_t = -9.0
			w.boss_spawn_t = w.time
			b = w.e_pos.size() - 1
			w._rebuild_grid()
		w._damage(b, 1.0e9, Vector2.ZERO)
		w._process_dead()
		_log("end: boss killed")
	elif k == 0:
		w.time = w.run_length - 0.5
		_log("end: clock to 5:00")
	else:
		w.p_iframes = 0.0
		w.stats["evasion"] = 0.0
		w.stats["shield"] = 0.0
		w.stats["second_wind"] = 0.0
		w.p_hp = 1.0  # past the safety net
		w._hurt(1e9, "qa")
		_log("end: death")


func _move() -> void:
	_release()
	_held = MOVE[rng.randi() % MOVE.size()]
	var e := InputEventKey.new()
	e.physical_keycode = _held
	e.keycode = _held
	e.pressed = true
	Input.parse_input_event(e)
	_log("hold %s" % OS.get_keycode_string(_held))


func _release() -> void:
	if _held < 0:
		return
	var e := InputEventKey.new()
	e.physical_keycode = _held
	e.keycode = _held
	e.pressed = false
	Input.parse_input_event(e)
	_held = -1


func _key(k: int) -> void:
	if k == KEY_ESCAPE and main.screen == "menu" and main._menu_page == "home":
		k = KEY_DOWN  # Esc on the home menu asks to quit the app; the monkey would only press QUIT
	for p in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = k
		e.keycode = k
		e.pressed = p
		Input.parse_input_event(e)
	_log("key %s" % OS.get_keycode_string(k))


func _click_any() -> void:
	var cands := _pressables()
	if cands.is_empty():
		_log("click: nothing")
		return
	var c: Control = cands[_weighted(cands)]
	var p: Vector2 = c.get_meta("_qa_pt")
	_log("click %s" % _name(c))
	_click(p)


## Buttons that move the game on (PLAY, START, CONTINUE...) are picked more
## often, so the monkey reaches runs instead of circling the menus.
func _weighted(cands: Array) -> int:
	var ws: Array = []
	var total := 0.0
	for c: Control in cands:
		var t: String = (c as Button).text.to_upper() if c is Button else ""
		var w := 6.0 if (t.contains("PLAY") or t.contains("START") or t.contains("CONTINUE") or t.contains("COLLECT")) else 1.0
		ws.append(w)
		total += w
	var x := rng.randf() * total
	for i in ws.size():
		x -= ws[i]
		if x <= 0.0:
			return i
	return ws.size() - 1


func _tap_random() -> void:
	var vp := root.get_visible_rect().size
	var p := Vector2(rng.randf() * vp.x, rng.randf() * vp.y)
	_log("tap (%d,%d)" % [p.x, p.y])
	_click(p)


func _click(p: Vector2) -> void:
	var m := InputEventMouseMotion.new()
	m.position = p
	m.global_position = p
	root.push_input(m, true)
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = p
		e.global_position = p
		e.pressed = pressed
		root.push_input(e, true)


## Visible pressable controls of the top screen (KeyNav's list), with a
## click point inside their visible part; never the button that quits the app.
func _pressables() -> Array:
	var out_a: Array = []
	var cands: Array = []
	if main.screen == "playing":
		cands = [main.pause_btn]
	else:
		var scope: Control = nav._top_scope()
		if scope == null:
			return out_a
		cands = nav.candidates(scope)
	var vp := root.get_visible_rect()
	for c: Control in cands:
		if not c.is_visible_in_tree():
			continue
		if c is Button and (c as Button).text.strip_edges().to_upper() in ["QUIT", "QUIT GAME", "EXIT"]:
			continue
		var r: Rect2 = nav._grect(c)
		var p := c.get_parent()
		while p != null and p is Control:
			if p is ScrollContainer or (p as Control).clip_contents:
				r = r.intersection(nav._grect(p))
			p = p.get_parent()
		r = r.intersection(vp)
		if r.size.x > 4.0 and r.size.y > 4.0:
			c.set_meta("_qa_pt", r.get_center())
			out_a.append(c)
	return out_a


# ------------------------------------------------------------------ checks

func _watch(delta: float) -> void:
	var s: String = main.screen
	if s != _last_screen:
		_last_screen = s
		_screen_s = 0.0
	else:
		_screen_s += delta
	var menuish: bool = not (s in ["playing", "levelup", "chest"])
	if menuish and _pressables().is_empty() and main._cheat_menu == null:
		_empty_s += delta
	else:
		_empty_s = 0.0


func _check() -> void:
	for e in errors.take():
		_fail("S1 SCRIPT ERROR %s" % e)
	var w = main.world
	if w != null:
		if (w.mutation_all or w.mutated_offer != "") and float(w.stats.get("mutation", 0.0)) <= 0.0:
			_fail("S2 MUTATION level-up without the Lab's keystone")
		if not is_finite(w.p_hp) or not w.p_pos.is_finite() or w.p_hp > w.p_max_hp + 0.01:
			_fail("S2 HP %f of %f at %s" % [w.p_hp, w.p_max_hp, w.p_pos])
	if save.profile.gold < 0 or save.profile.genes < 0:
		_fail("S2 WALLET gold %d genes %d" % [save.profile.gold, save.profile.genes])
	if _empty_s > 4.0:
		_fail("S1 EMPTY screen '%s' has nothing pressable for %.1f s" % [main.screen, _empty_s])
	var vis: Array = []
	var names := ["menu", "levelup", "dead", "results", "pause", "chest", "victory", "build"]
	var all := [main._menu, main._levelup, main._dead, main._results, main._pause, main._chest, main._victory, main._build]
	for i in all.size():
		if all[i][0].visible:
			vis.append(names[i])
	if vis.size() > 1:
		_fail("S2 OVERLAYS %s visible together (screen %s)" % [vis, main.screen])
	if main.screen == "playing" and not vis.is_empty() and main._cheat_menu == null:
		_fail("S2 OVERLAYS %s visible while playing" % [vis])
	if main.screen == "menu" and not main._menu[0].visible:
		_fail("S2 OVERLAYS screen is menu but the menu is hidden")
	if not (main.screen in ["playing", "menu"]) and _screen_s > 90.0:
		_fail("S2 STUCK on '%s' for %d s" % [main.screen, int(_screen_s)])


func _fail(msg: String) -> void:
	fails += 1
	print("MONKEY FAIL seed %d step %d: %s" % [seed_v, step, msg])
	print("  last actions:")
	for l in _actions.slice(maxi(0, _actions.size() - 25)):
		print("    " + l)
	if out != "":
		root.get_texture().get_image().save_png("%s/monkey_%d_%d.png" % [out, seed_v, step])


func _log(t: String) -> void:
	var where: String = main.screen + ("/" + str(main._menu_page) if main.screen == "menu" else "")
	_actions.append("%4d [%s] %s" % [step, where, t])


func _name(c: Control) -> String:
	if c is Button and (c as Button).text.strip_edges() != "":
		return "\"%s\"" % (c as Button).text.left(20).replace("\n", " ")
	if c.has_meta("nav_id"):
		return str(c.get_meta("nav_id"))
	return "%s(%s)" % [c.get_class(), c.name]
