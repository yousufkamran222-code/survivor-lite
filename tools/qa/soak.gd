extends SceneTree
## QA step Q3 (docs/QA_PLAN.md): the bot plays full runs THROUGH Main (the
## real level-up cards, chests, revive offer, Nucleus COLLECT / KEEP GOING,
## results, PLAY AGAIN / Menu, the double-gold ad) and checks after each run:
##   S1 SCRIPT ERROR   any script error
##   S2 REWARD         the gold credited at results isn't exactly the run's gold
##                     + finished missions; Genes aren't exactly last_genes;
##                     leaving results (or the double-gold ad) changes gold by
##                     anything but the shown amount
##   S2 NO END         a run that hasn't ended after 25 game minutes
##   S2 STUCK          an overlay the soak can't get past for 30 s
##   S3 LEAK           nodes/objects at results grow steadily over the runs
## It also prints each run's frame time (real ms per frame).
##   godot --headless --path . -s res://tools/qa/soak.gd -- [--crazygames] [--profile rich|new] [--modes classic,swarm] [--virulence 1,5,10] [--decks free,bought,mixed] [--runs N] [--seed S] [--speed 4]
## rich (default): every mode × Virulence × deck. new: a first launch (Patient Zero, then
## the unlocked modes in turn, with their coaches) for --runs runs.
## Exit code 1 on any S1/S2.

const Profiles := preload("res://tools/qa/qa_profiles.gd")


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
var save: Node
var errors := ErrorLog.new()
var rng := RandomNumberGenerator.new()
var plan: Array = []  # [{mode, v, deck}] (profile "new": {mode: ""} = whatever is open)
var kind := "rich"
var speed := 4.0
var fails := 0
var warns := 0
var _i := 0  # next plan entry
var _cur := {}
var _bot: BalanceBot
var _started := false
var _settle := 0
var _gold0 := 0
var _genes0 := 0
var _phase := ""  # "" | run | results | leaving
var _res_t := 0.0
var _res_gold := 0
var _doubled := false
var _leave_gold := 0
var _stuck_s := 0.0
var _stuck_on := ""
var _act_cd := 0.0
var _run_frames := 0
var _run_ms := 0.0
var _free_since := -1.0
var _nodes: Array = []
var _objs: Array = []
var _log: Array = []
var _revives := 0
var _is_prologue := false
var _runs := 0
var _ad_before := 0
var _ad_t := 0.0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	kind = _arg(args, "--profile", "rich")
	speed = float(_arg(args, "--speed", "4"))
	rng.seed = int(_arg(args, "--seed", "1"))
	OS.add_logger(errors)
	save = root.get_node("Save")
	var gd := GameData.load_all()
	if kind == "new":
		Profiles.use(save, "new", gd)
	else:
		Profiles.use(save, "rich", gd)
	save.profile.settings["fps_cap"] = 0  # as fast as the machine goes
	var modes := _arg(args, "--modes", "classic,infection,swarm,nucleus").split(",")
	var vs := _arg(args, "--virulence", "1,5,10").split(",")
	var decks := _arg(args, "--decks", "free,bought,mixed").split(",")
	if kind == "new":
		for k in int(_arg(args, "--runs", "9")):
			plan.append({"mode": "", "v": 1, "deck": ""})
	else:
		for m in modes:
			for v in vs:
				for dk in decks:
					plan.append({"mode": m, "v": int(v), "deck": dk})
		var n := int(_arg(args, "--runs", "0"))
		if n > 0:
			plan = plan.slice(0, n)
	main = load("res://scenes/main.tscn").instantiate()
	main.name = "Main"
	root.add_child(main)


func _arg(args: PackedStringArray, k: String, d: String) -> String:
	var at := args.find(k)
	return args[at + 1] if at >= 0 and at + 1 < args.size() else d


func _process(delta: float) -> bool:
	if not _started:
		_started = true
		Engine.time_scale = speed
		main.autopilot = func(w: World) -> Vector2: return _bot.move(w) if _bot != null else Vector2.ZERO
		errors.take()
		print("SOAK %s, profile %s, %d runs planned, speed x%.0f" % ["crazygames" if main.crazygames else "plain", kind, plan.size(), speed])
		return false
	for e in errors.take():
		_fail("S1 SCRIPT ERROR %s" % e)
	Engine.max_fps = 0  # Main caps menus/pause/runs; the soak runs flat out
	var real_dt := delta / maxf(Engine.time_scale, 0.001)
	_act_cd -= real_dt
	if main.screen == _stuck_on and not (main.screen in ["playing", "menu"]):
		_stuck_s += real_dt
		if _stuck_s > 30.0:
			_fail("S2 STUCK on '%s' for 30 s" % main.screen)
			_stuck_s = -1e9
	else:
		_stuck_on = main.screen
		_stuck_s = 0.0
	if _phase == "run":
		_run_frames += 1
		_run_ms += real_dt * 1000.0
	match main.screen:
		"menu":
			if _phase == "leaving":
				_check_left()
			_settle += 1
			if _settle < 20:
				return false
			if _i >= plan.size():
				_finish()
				return true
			_start_next()
		"playing":
			if _phase == "" and main.world != null:
				_cur = plan[mini(_i, plan.size() - 1)]
				_i += 1
				_begin_run()  # a first launch: Main started Patient Zero by itself
				_gold0 = save.profile.gold
				_genes0 = save.profile.genes
			if _phase == "leaving":
				_check_left()  # PLAY AGAIN: the next run started
				_begin_run()
			_drive()
		"levelup":
			if _act_cd <= 0.0 and not main._picking and main.world.state == "levelup":
				var idx: int = main.world.offers.find(_bot.pick(main.world))
				main._levelup_key(KEY_1 + maxi(idx, 0))
				_act_cd = 0.25
		"chest":
			if _act_cd <= 0.0 and is_instance_valid(main._chest_cont) and main._chest_cont.is_visible_in_tree() and not main._chest_cont.disabled:
				main._chest_cont.pressed.emit()
				_act_cd = 0.2
		"dead":
			if _act_cd <= 0.0:
				_revives += 1
				_press(main._dead[1], "REVIVE" if _revives % 2 == 1 else "No thanks")
				_act_cd = 3.0
		"defense_won":
			if _act_cd <= 0.0:
				var keep := rng.randf() < 0.3
				_press(main._victory[1], "KEEP" if keep else "COLLECT")
				_free_since = main.world.time if keep else -1.0
				_act_cd = 1.0
		"results":
			_results(real_dt)
		"paused":
			main._resume()
		"build":
			main._close_build()
	return false


func _start_next() -> void:
	_cur = plan[_i]
	_i += 1
	_settle = 0
	if kind == "new" and not Onboarding.prologue_done(save.profile):
		_log_line("start Patient Zero")
		_gold0 = save.profile.gold
		_genes0 = save.profile.genes
		main._start_run(true)
		_begin_run()
		return
	_configure()
	_gold0 = save.profile.gold
	_genes0 = save.profile.genes
	main._start_run(false)
	_begin_run()


func _configure() -> void:
	var p: Profile = save.profile
	var m: String = _cur.mode
	if m == "":  # the "new" profile: rotate through what's open
		var open: Array = []
		for md in main.data.modes:
			if Onboarding.unlocked(main.data, p, md.id):
				open.append(md.id)
		m = open[_i % open.size()]
		_cur.mode = m
	save.mode = m
	if kind != "new":
		p.set_virulence(m, int(_cur.v))
		var ups: Array = main.data.upgrades
		var free: Array = []
		var bought: Array = []
		for u in Arsenal.weapons(ups):
			(free if Arsenal.is_free(u) else bought).append(u.id)
		var deck: Array = free.slice(0, 4)
		if _cur.deck == "bought":
			deck = bought.slice(0, 4)
		elif _cur.deck == "mixed":
			deck = [bought[0], free[0], bought[1], free[1]]
		p.settings["deck"] = deck


func _begin_run() -> void:
	_phase = "run"
	_bot = BalanceBot.new(rng.randi())
	_run_frames = 0
	_run_ms = 0.0
	_free_since = -1.0
	_doubled = false
	_is_prologue = main._prologue
	_runs += 1
	_log_line("run %d (plan %d/%d) %s V%d deck %s" % [_runs, _i, plan.size(), "prologue" if _is_prologue else main._current_mode().id, int(main.world.bal.get("virulence", 1)), str(_cur.get("deck", ""))])


## In play: what a player does besides steering (the autopilot steers).
func _drive() -> void:
	var w: World = main.world
	if w == null:
		return
	var c := w.coach()
	match str(c.get("target", "")):
		"dash":
			w.dash()
		"outbreak":
			main._trigger_outbreak()
	if w.pending_levelups > 0 and w.state == "playing" and _act_cd <= 0.0:
		main._open_banked()
		_act_cd = 0.15
	if _free_since >= 0.0 and w.time > _free_since + 60.0:
		w._hurt_core(1e9)  # a minute of Free Mode is enough
	if w.time > 1500.0 and _phase == "run":
		_fail("S2 NO END: %s still running at %d s" % [main._current_mode().id, int(w.time)])
		w.p_iframes = 0.0
		w.p_hp = 1.0  # past the safety net
		w._hurt(1e9, "qa")
		if w.def_on:
			w._hurt_core(1e9)


func _results(real_dt: float) -> void:
	if _phase == "ad":
		_ad_t += real_dt
		if main._results_doubled or _ad_t > 15.0:
			if save.profile.gold - _ad_before != _res_gold:
				_fail("S2 REWARD double gold added %d, expected %d" % [save.profile.gold - _ad_before, _res_gold])
			_phase = "results"
			_res_t = 0.0
		return
	if _phase == "run":  # the first frame on results: check the rewards
		_phase = "results"
		_res_t = 0.0
		var w: World = main.world
		var gold_now: int = save.profile.gold
		var prologue := _is_prologue
		var expect: int = _gold0 + int(main._results_gold)
		expect += int(Missions.paid(main._missions_done)[0])  # WD: dailies may wait to be claimed
		var line := "  end %s at %s, %s: gold +%d (run %d), genes +%d, %d frames at %.1f ms" % [
			"prologue" if prologue else main._current_mode().id, "%d:%02d" % [int(w.time) / 60, int(w.time) % 60], w.state,
			gold_now - _gold0, int(main._results_gold), save.profile.genes - _genes0, _run_frames, _run_ms / maxf(_run_frames, 1)]
		_log_line(line)
		if not prologue and gold_now != expect:
			_fail("S2 REWARD gold %d, expected %d (start %d + run %d + missions)" % [gold_now, expect, _gold0, int(main._results_gold)])
		var m_genes := int(Missions.paid(main._missions_done)[1])  # WD D2: dailies can pay Genes too
		if not prologue and save.profile.genes - _genes0 != save.profile.last_genes + m_genes:
			_fail("S2 REWARD genes +%d but last_genes %d + dailies %d" % [save.profile.genes - _genes0, save.profile.last_genes, m_genes])
		_res_gold = int(main._results_gold)
		_nodes.append(int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))
		_objs.append(int(Performance.get_monitor(Performance.OBJECT_COUNT)))
		return
	if _phase != "results":
		return
	_res_t += real_dt
	if _res_t < 1.5 / speed + 0.5:
		return
	if not _doubled and rng.randf() < 0.35 and _find(main._results[1], "DOUBLE GOLD") != null:
		_doubled = true
		_ad_before = save.profile.gold
		_ad_t = 0.0
		_phase = "ad"  # the ad covers the screen: nothing else is pressed until it ends
		_press(main._results[1], "DOUBLE GOLD")
		return
	_leave_gold = save.profile.gold
	_phase = "leaving"
	var again := rng.randf() < 0.35 and _i < plan.size()
	if again:
		_configure_next_for_again()
	var b := _find(main._results[1], "PLAY AGAIN" if again else "Menu")
	if b == null:
		b = _find(main._results[1], "CONTINUE")
	if b == null:
		b = _find(main._results[1], "Menu")
	if b == null:
		_fail("S2 STUCK results has no PLAY AGAIN / Menu / CONTINUE")
		main._show_menu()
		return
	b.pressed.emit()


## PLAY AGAIN starts the next run from Save: set it up first.
func _configure_next_for_again() -> void:
	_cur = plan[_i]
	_i += 1
	_configure()
	_gold0 = -1  # set when the run starts (after the collect)


func _check_left() -> void:
	if save.profile.gold != _leave_gold:
		_fail("S2 REWARD leaving results changed gold by %d" % (save.profile.gold - _leave_gold))
	_phase = ""
	if _gold0 == -1:
		_gold0 = save.profile.gold
		_genes0 = save.profile.genes


func _press(n: Node, text: String) -> void:
	var b := _find(n, text)
	if b != null and not b.disabled:
		b.pressed.emit()


func _find(n: Node, text: String) -> Button:
	for ch in n.get_children():
		if ch is Button and (ch as Button).visible and (ch as Button).text.to_upper().begins_with(text.to_upper()):
			return ch
		var r := _find(ch, text)
		if r != null:
			return r
	return null


func _finish() -> void:
	var leak := ""
	if _nodes.size() >= 4:
		var base: int = _nodes[1]
		var last: int = _nodes[_nodes.size() - 1]
		leak = "nodes at results %s; objects %s" % [_nodes, _objs]
		if last > base * 1.15 + 50 and _nodes[_nodes.size() - 2] > base * 1.1:
			warns += 1
			print("SOAK S3 LEAK nodes grew %d -> %d over the runs" % [base, last])
	print("SOAK " + leak)
	print("SOAK %s: %d run(s), %d S1/S2 problem(s), %d S3" % ["FAIL" if fails > 0 else "ok", _runs, fails, warns])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(save.path))
	Engine.time_scale = 1.0
	quit(1 if fails > 0 else 0)


func _fail(msg: String) -> void:
	fails += 1
	print("SOAK FAIL run %d (%s): %s" % [_i, str(_cur), msg])
	for l in _log.slice(maxi(0, _log.size() - 6)):
		print("    " + l)


func _log_line(t: String) -> void:
	_log.append(t)
	print(t)
