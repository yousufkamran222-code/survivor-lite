extends SceneTree
## QT: screenshots of the opening's dash moment through the real game (a new
## profile's first launch): the Lancer appearing, its wind-up, and the
## DASH NOW freeze. Run under xvfb:
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 --resolution 1280x720 -s res://tools/qa/tutorial_shots.gd -- [--crazygames] --out DIR

const Profiles := preload("res://tools/qa/qa_profiles.gd")

var main: Node
var out := "build/qa/tutorial"
var _shots := {}
var _t := 0.0
var _frozen_t := 0.0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var at := args.find("--out")
	if at >= 0 and at + 1 < args.size():
		out = args[at + 1]
	DirAccess.make_dir_recursive_absolute(out)
	Profiles.use(root.get_node("Save"), "new", GameData.load_all())
	main = load("res://scenes/main.tscn").instantiate()
	main.name = "Main"
	root.add_child(main)
	main.autopilot = func(_w: World) -> Vector2: return Vector2.ZERO  # stand in the Lancer's lane


func _process(delta: float) -> bool:
	_t += delta
	if _t > 240.0:
		print("TUTORIAL_SHOTS timeout, got %s" % str(_shots.keys()))
		return true
	var w: World = main.world
	if w == null or w.tut == null:
		return false
	if w.state == "levelup" and main.screen == "levelup":
		w.choose_upgrade(str(w.offers[0]))  # the shots are about the dash, not the cards
		main._hide_all()
		main.screen = "playing"
	var id := str(w.tut.beat().get("id", ""))
	var g := w.tut.guard_index(w)
	if id == "lancer" and not _shots.has("1_lancer") and w.tut.t > 0.4:
		_shot("1_lancer")
	elif id == "dash" and g >= 0 and w.e_phase[g] == 1 and not _shots.has("2_windup") and w.tut.t > 0.5:
		_shot("2_windup")
	elif id == "dash" and w.tut.paused():
		_frozen_t += delta
		if _frozen_t > 0.6 and not _shots.has("3_dash_now"):
			_shot("3_dash_now")
			print("DASH NOW at %.0f px from the Lancer" % w.e_pos[g].distance_to(w.p_pos))
			w.dash()
	elif _shots.has("3_dash_now") and not _shots.has("4_popped"):
		_frozen_t += delta
		if _frozen_t > 1.0:
			_shot("4_popped")
			print("TUTORIAL_SHOTS done: %s" % out)
			return true
	return false


func _shot(name: String) -> void:
	_shots[name] = true
	var img := root.get_viewport().get_texture().get_image()
	img.save_png("%s/%s.png" % [out, name])
