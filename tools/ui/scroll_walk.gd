extends SceneTree
## Phone check: on every screen with a scrolling list, drag a finger up the
## middle of the list (emulated mouse events, which is what a touch becomes)
## and report whether the list moved. Catches cards that swallow the press so
## a list can't be scrolled on a phone (ARSENAL, 2026-11-30).
##   xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 720x1558 -s res://tools/ui/scroll_walk.gd -- --crazygames
## Exit code 1 if a list that has more content than fits didn't move.

var main: Node
var f := 0
var steps: Array = []
var _i := 0
var _phase := 0
var _t := 0
var _lists: Array = []
var _before: Array = []
var _fails := 0


func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.name = "Main"
	root.add_child(main)
	steps = [
		["shop", func() -> void: main._show_shop()],
		["lab", func() -> void: main._show_lab()],
		["abilities", func() -> void: main._show_abilities()],
		["arsenal", func() -> void: main._show_arsenal()],
		["style", func() -> void: main._show_style()],
		["profile", func() -> void: main._show_profile()],
		["missions", func() -> void: main._show_missions()],
		["settings", func() -> void: main._show_settings()],
		["modes", func() -> void:
			main._show_menu()
			main._open_mode_picker()],
	]


func _process(_delta: float) -> bool:
	f += 1
	if f == 3:
		var sv := root.get_node("Save")
		sv.profile.onboarding["all"] = true
		sv.profile.onboarding["prologue_done"] = true
		sv.profile.settings["dev_all_weapons"] = true
	if f < 10:
		return false
	if _i >= steps.size():
		print("scroll_walk: %d list(s) did not scroll" % _fails)
		quit(1 if _fails > 0 else 0)
		return true
	_t += 1
	match _phase:
		0:
			steps[_i][1].call()
			_phase = 1
			_t = 0
		1:
			if _t >= 40:  # let the screen's pop-in finish
				_lists = _scrolls(main)
				_lists.sort_custom(func(a: ScrollContainer, b: ScrollContainer) -> bool: return a.get_v_scroll_bar().max_value - a.get_v_scroll_bar().page > b.get_v_scroll_bar().max_value - b.get_v_scroll_bar().page)
				_lists = _lists.slice(0, 1)  # the main list (one finger at a time)
				_before = _lists.map(func(s: ScrollContainer) -> float: return float(s.scroll_vertical))
				_phase = 2
				_t = 0
		2:
			for s in _lists:
				_drag(s, _t)
			if _t >= 14:
				_phase = 3
				_t = 0
		3:
			if _t >= 20:
				for k in _lists.size():
					var s: ScrollContainer = _lists[k]
					var bar := s.get_v_scroll_bar()
					var room := bar.max_value - bar.page
					var moved := float(s.scroll_vertical) - float(_before[k])
					var ok := moved >= minf(room, 20.0) - 1.0
					if not ok:
						_fails += 1
					print("%-10s %-28s room %5d moved %5d  %s" % [steps[_i][0], s.get_path().get_name(s.get_path().get_name_count() - 1), room, moved, "ok" if ok else "STUCK"])
				_i += 1
				_phase = 0
	return false


func _scrolls(n: Node) -> Array:
	var out := []
	for c in n.get_children():
		if c is ScrollContainer and c.is_visible_in_tree() and c.get_v_scroll_bar().max_value > 0:
			out.append(c)
		out.append_array(_scrolls(c))
	return out


## One drag at a time: press at the list's middle, move up 300 px, release.
func _drag(s: ScrollContainer, t: int) -> void:
	var r := s.get_global_rect()
	var tf := root.get_final_transform()  # canvas -> window pixels (the stretch scale)
	r = Rect2(tf * r.position, tf.basis_xform(r.size))
	var x := r.position.x + r.size.x * 0.5
	var y0 := r.position.y + r.size.y * 0.7
	var y := y0 - 300.0 * clampf((t - 1) / 10.0, 0.0, 1.0)
	if t == 1:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = true
		e.position = Vector2(x, y0)
		e.global_position = e.position
		root.push_input(e)
	elif t <= 11:
		var m := InputEventMouseMotion.new()
		m.button_mask = MOUSE_BUTTON_MASK_LEFT
		m.position = Vector2(x, y)
		m.global_position = m.position
		root.push_input(m)
	elif t == 12:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = false
		e.position = Vector2(x, y)
		e.global_position = e.position
		root.push_input(e)
