extends SceneTree
## Writes one of the QA profiles (tools/qa/qa_profiles.gd: new / fresh / rich)
## as save JSON, e.g. to hand a web build a cloud save (tools/qa/web_check.py).
##   godot --headless --path . -s res://tools/qa/profile_json.gd -- rich OUT.json

const Profiles := preload("res://tools/qa/qa_profiles.gd")


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var kind: String = a[0] if a.size() > 0 else "rich"
	var out: String = a[1] if a.size() > 1 else "profile.json"
	var p: Profile = Profiles.make(kind, GameData.load_all())
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_string(JSON.stringify(p.to_dict()))
	f.close()
	print("wrote %s profile to %s" % [kind, out])
	quit(0)
