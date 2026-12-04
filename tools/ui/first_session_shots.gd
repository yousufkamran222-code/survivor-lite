extends SceneTree
## WF: what a new player's menu looks like after 0-4 real runs (and Mode
## Select / Dailies along the way), in memory only (nothing is saved):
##   xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1280x720 -s res://tools/ui/first_session_shots.gd -- --crazygames --out /tmp/fs
##   xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 720x1280 -s res://tools/ui/first_session_shots.gd -- --crazygames --out /tmp/fs_phone
## Prints which menu buttons each step shows.

var main: Node
var out := "/tmp/first_session"
var f := 0
var _i := 0
var _wait := 0
var steps := []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var at := args.find("--out")
	if at >= 0 and at + 1 < args.size():
		out = args[at + 1]
	DirAccess.make_dir_recursive_absolute(out)
	main = load("res://scenes/main.tscn").instantiate()
	main.name = "Main"
	root.add_child(main)
	for runs in [0, 1, 2, 3, 4]:
		steps.append(["menu_runs%d" % runs, _menu_at.bind(runs)])
	steps.append(["modes_runs3", func() -> void:
		_set_runs(3)
		main._show_mode_select()])
	steps.append(["dailies_runs2", func() -> void:
		_set_runs(2)
		main._show_missions()])


func _set_runs(runs: int) -> void:
	var p: Profile = root.get_node("Save").profile
	p.onboarding = {"prologue_done": true}
	p.stats.runs = runs
	p.stats.wins = 0
	p.stats.genes_earned = 0
	p.settings.erase("missions")
	p.settings.erase("missions_first")
	p.settings["mode"] = "infection"


func _menu_at(runs: int) -> void:
	_set_runs(runs)
	root.get_node("Save").profile.gold = 120 * runs
	main._show_menu()


func _process(_delta: float) -> bool:
	f += 1
	if f < 10:
		return false
	if _wait > 0:
		_wait -= 1
		if _wait == 0:
			_shot(steps[_i][0])
			_i += 1
		return false
	if _i >= steps.size():
		return true
	steps[_i][1].call()
	_wait = 60
	return false


func _buttons(n: Node, acc: Array) -> void:
	if n is Button and n.is_visible_in_tree() and str(n.text) != "":
		acc.append(str(n.text).replace("\n", " "))
	for c in n.get_children():
		_buttons(c, acc)


func _shot(name: String) -> void:
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
	var acc := []
	_buttons(main._menu[0], acc)
	print("%-14s %s" % [name, acc])
