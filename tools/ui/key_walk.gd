extends SceneTree
## Keyboard check (Phase S7): opens every screen and popup, then walks it the
## way KeyNav does (arrows only, from where the ring starts) and reports
## buttons the arrows can't reach and screens Back can't leave.
##   godot --headless --path . -s res://tools/ui/key_walk.gd -- --crazygames
##   xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1600x900 -s res://tools/ui/key_walk.gd -- --crazygames --out DIR
## (--out saves a screenshot of each screen with the ring on its first button.)
## Exit code 1 if any screen fails. Uses the local save with everything open.

var main: Node
var nav  # KeyNav (untyped: a typed reference compiles before the autoloads exist)
var f := 0
var out := ""
var steps: Array = []
var _i := 0
var _wait := 0
var fails := 0
var _extra := 0

const DIRS := [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var at := args.find("--out")
	if at >= 0 and at + 1 < args.size():
		out = args[at + 1]
		DirAccess.make_dir_recursive_absolute(out)
	main = load("res://scenes/main.tscn").instantiate()
	main.name = "Main"
	root.add_child(main)
	main.intro_enabled = false  # the pre-round screen would cover what this checks
	# [name, open it, Back should leave it (true) or it has no Back (false)]
	steps = [
		["menu", func() -> void: main._show_menu(), true],
		["modes", func() -> void: main._open_mode_picker(), true],
		["mode_select", func() -> void:  # W2: the desktop Mode Select
			main._mode_pick[0].visible = false
			main._show_mode_select(), true],
		["stage_details", func() -> void:
			main._show_menu()
			main._open_stage_details(), true],
		["start_picker", func() -> void:  # the campaign's starting-weapon picker
			main._show_menu()
			main._open_start_picker(), true],
		["shop", func() -> void: main._show_shop(), true],
		["shop_popup", func() -> void: _open_first_shop_item(), true],
		["lab", func() -> void:
			nav._back()  # Backspace closes the shop popup
			main._show_lab(), true],
		["abilities", func() -> void: main._show_abilities(), true],
		["arsenal", func() -> void: main._show_arsenal(), true],
		["style", func() -> void: main._show_style(), true],
		["handbook", func() -> void: main._show_handbook(), true],
		["trophies", func() -> void: main._show_trophies(), true],
		["trophy_popup", func() -> void: main._trophy_screen.open("germ_slayer"), true],
		["profile", func() -> void: main._show_profile(), true],
		["missions", func() -> void: main._show_missions(), true],
		["strain", func() -> void: main._show_strain() if main.stages_build else main._show_missions(), true],
		["items", func() -> void:
			if main.stages_build:
				Items.give(main.get_node("/root/Save").profile, main.data, "soda", 1, 1)
				main._show_items(), true],
		["victory_chest", func() -> void:
			main._show_menu()
			if main.stages_build:
				main._open_victory_chest(0, main._show_menu), true],
		["settings", func() -> void:
			if main._chest_pop != null:
				main._chest_pop[0].visible = false
			main._show_settings(), true],
		["quit", func() -> void:
			main._show_menu()
			main._ask_quit(), true],
		["run_pause", func() -> void:
			main._quit_pop[0].visible = false
			main._start_run(false)
			main._pause_run(), true],
		["pause_settings", func() -> void: _press_text("SETTINGS"), true],
		["levelup", func() -> void:
			main._hide_all()
			main._set_screen("playing")
			main.world.pending_levelups = maxi(main.world.pending_levelups, 1)
			main._open_banked(), true],
		["build", func() -> void:
			main._later()
			main._show_build(), true],
		["chest", func() -> void:
			main._close_build()
			main.world._open_chest(1)
			main._show_chest(), false],
		["results", func() -> void:
			main._close_chest()
			main._show_results(false), false],
	]


func _open_first_shop_item() -> void:
	var b := _find_button(main._menu[0], func(c: Control) -> bool: return c is Button and c.get_parent() is GridContainer)
	if b != null:
		b.pressed.emit()


func _press_text(t: String) -> void:
	var b := _find_button(main.ui_root, func(c: Control) -> bool: return c is Button and (c as Button).text == t and c.is_visible_in_tree())
	if b != null:
		b.pressed.emit()


func _find_button(n: Node, ok: Callable) -> Control:
	for ch in n.get_children():
		if ch is Control and ok.call(ch):
			return ch
		var r := _find_button(ch, ok)
		if r != null:
			return r
	return null


func _process(_d: float) -> bool:
	f += 1
	if f == 3:
		var sv := root.get_node("Save")
		sv.profile.onboarding["all"] = true
		sv.profile.onboarding["prologue_done"] = true
		nav = main.nav
	if f < 10:
		return false
	if _wait > 0:
		_wait -= 1
		if _wait == 12:
			_key(KEY_DOWN)  # shows the ring (the first key only shows it)
		if _wait == 0 and _extra < 300 and nav._top_scope() != null and nav.candidates(nav._top_scope()).is_empty():
			_extra += 20  # its buttons come in after an animation (the chest's CONTINUE)
			_wait = 20
			return false
		if _wait == 0:
			_extra = 0
			_check(steps[_i][0], steps[_i][2])
			_i += 1
		return false
	if _i >= steps.size():
		print("KEY WALK: %d screen(s) failed" % fails)
		quit(1 if fails > 0 else 0)
		return true
	steps[_i][1].call()
	_wait = 100
	return false


func _key(k: int) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = true
	Input.parse_input_event(e)


func _check(name: String, has_back: bool) -> void:
	var scope: Control = nav._top_scope()
	if scope == null:
		print("%-15s FAIL no key scope (screen %s)" % [name, main.screen])
		fails += 1
		return
	var cands: Array = nav.candidates(scope)
	var rects: Array = []
	for c: Control in cands:
		rects.append(nav._grect(c))
	var start: int = cands.find(nav.cur)
	var seen := {}
	var todo: Array = []
	if start >= 0:
		seen[start] = true
		todo.append(start)
	while not todo.is_empty():
		var i: int = todo.pop_back()
		for d: Vector2 in DIRS:
			var n: int = nav.pick(rects[i], rects, d)
			if n < 0 and d.x != 0.0:
				n = nav.wrap_pick(rects[i], rects, d)
			if n >= 0 and not seen.has(n):
				seen[n] = true
				todo.append(n)
	var missed: Array = []
	for i in cands.size():
		if not seen.has(i):
			var c: Control = cands[i]
			missed.append((c as Button).text if c is Button and (c as Button).text != "" else c.get_class())
	var back_ok: bool = not has_back or scope.has_meta("nav_back") or main._nav_back_known()
	var line := "%-15s %-8s %2d buttons, ring on %-14s" % [name, main.screen, cands.size(), _label(nav.cur)]
	if start < 0:
		line += "  FAIL ring not on a button"
		fails += 1
	elif not missed.is_empty():
		line += "  FAIL unreachable: %s" % ", ".join(PackedStringArray(missed))
		fails += 1
	elif not back_ok:
		line += "  FAIL no Back"
		fails += 1
	else:
		line += "  ok"
	print(line)
	if out != "":
		root.get_texture().get_image().save_png("%s/%s.png" % [out, name])


func _label(c: Variant) -> String:
	if not is_instance_valid(c):
		return "none"
	if c is Button and (c as Button).text != "":
		return "\"%s\"" % (c as Button).text.left(12)
	return str(c.get_meta("nav_id", (c as Control).get_class()))
