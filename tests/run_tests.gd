extends SceneTree
## Headless test runner. Usage:
##   godot --headless --path . -s res://tests/run_tests.gd
## Runs every tests/test_*.gd file (except test_case.gd). Exit code 1 on failure.


## A script error inside a test aborts that test without a failed check: the
## runner used to count it as a pass (found 2026-12-26).
class ScriptErrors extends Logger:
	var lines: Array = []
	var _m := Mutex.new()

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _notify: bool, error_type: int, _bt: Array[ScriptBacktrace]) -> void:
		if error_type != ERROR_TYPE_SCRIPT:
			return
		_m.lock()
		lines.append("%s (%s:%d %s)" % [rationale if rationale != "" else code, file.get_file(), line, function])
		_m.unlock()


func _initialize() -> void:
	var errors := ScriptErrors.new()
	OS.add_logger(errors)
	var files := []
	for f in DirAccess.get_files_at("res://tests"):
		if f.begins_with("test_") and f.ends_with(".gd") and f != "test_case.gd":
			files.append(f)
	files.sort()
	var total := 0
	var failed: Array = []
	for f in files:
		var script: GDScript = load("res://tests/" + f)
		if script == null or not script.can_instantiate():  # a parse error: report it instead of hanging
			total += 1
			failed.append("%s: does not load (parse error above)" % f)
			continue
		var inst: Object = script.new()
		for m in inst.get_method_list():
			var name: String = m.name
			if not name.begins_with("test_"):
				continue
			total += 1
			inst._current = "%s::%s" % [f, name]
			var before: int = inst.failures.size()
			errors.lines.clear()
			inst.call(name)
			for e in errors.lines:
				inst.failures.append("%s: script error: %s" % [inst._current, e])
			if inst.failures.size() > before:
				failed.append_array(inst.failures.slice(before))
	for msg in failed:
		printerr("FAIL ", msg)
	print("%d tests, %d failure(s)" % [total, failed.size()])
	quit(1 if failed.size() > 0 else 0)
