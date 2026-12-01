extends SceneTree
## Screenshots of the Arsenal's placing states (idle, holding a weapon with the
## pointer on a slot, dragging a slot, right after a swap). Real GL under xvfb:
##   xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1280x720 -s res://tools/ui/arsenal_shots.gd -- --crazygames --out /tmp/shots
## Uses the local save in memory only (all weapons owned, nothing written).

var main: Node
var f := 0
var out := "user://arsenal_shots"
var scr: Node  # ArsenalScreen (untyped: autoload-using classes can't compile in a SceneTree script)


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var at := args.find("--out")
	if at >= 0 and at + 1 < args.size():
		out = args[at + 1]
	DirAccess.make_dir_recursive_absolute(out)
	main = load("res://scenes/main.tscn").instantiate()
	main.name = "Main"
	root.add_child(main)


func _move(p: Vector2) -> void:
	var m := InputEventMouseMotion.new()
	m.position = p
	m.global_position = p
	root.warp_mouse(p)
	root.push_input(m, true)


## A control's centre in viewport coordinates.
func _at(c: Control) -> Vector2:
	return c.get_global_rect().get_center()


func _slot(i: int) -> Control:
	return scr._slot_row.get_child(i) as Control


func _tile(id: String) -> Control:
	for c in scr._grid.get_children():
		if c.get("id") == id:
			return c
	return null


func _process(_delta: float) -> bool:
	f += 1
	var sv := root.get_node("Save")
	match f:
		3:
			sv.profile.onboarding["all"] = true
			sv.profile.onboarding["prologue_done"] = true
			sv.profile.settings["dev_all_weapons"] = true
			sv.profile.settings["deck"] = ["bolt", "orbit", "nova", "chain"]
		10:
			load("res://scripts/ui/ui_kit.gd").hover = not args_phone()
			main._show_arsenal()
		60:
			for c in main._menu[1].get_children():
				if c.has_method("cancel_hold"):
					scr = c
			_shot("ars_idle")
			scr._on_tile("lash")  # deck full: picks it up
		75:
			_move(_at(_slot(2)))
		95:
			_shot("ars_held_hover")
			_move(Vector2(40, 40))
		110:
			_shot("ars_held")
			scr.cancel_hold()
			var s := _slot(1)
			s.force_drag({"arsenal_weapon": s.weapon, "from_slot": 1}, load("res://scripts/ui/arsenal_screen.gd").DragCard.make(s.weapon, Color.CYAN))
		115:
			_move(_at(_slot(3)))
		135:
			_shot("ars_drag")
			root.gui_cancel_drag()
		150:
			scr._on_tile("mines")
			scr._on_slot(0, "bolt")
		156:
			_shot("ars_swapped")
		200:
			_shot("ars_swapped_late")
			return true
	return false


func args_phone() -> bool:
	return OS.get_cmdline_user_args().has("--phone")


func _shot(name: String) -> void:
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
	var hs := []
	for c in scr.get_children() if scr != null else []:
		hs.append(int(c.size.y))
	print("shot ", name, " ", hs)
