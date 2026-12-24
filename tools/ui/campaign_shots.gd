extends SceneTree
## Screenshots of the campaign (experimental overhaul part 2): the menu with
## 0 and 2 stages cleared, each stage's title card, mid-run crowd and boss,
## a level-up, and both results screens. Real GL under xvfb:
##   xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1280x720 \
##     --fixed-fps 60 -s res://tools/ui/campaign_shots.gd -- --out /tmp/cshots [--stages 0,4] [--only menu]
## Uses the sandbox save (in memory changes only, written by Main as it goes).

var main: Node
var f := 0
var out := "user://campaign_shots"
var plan: Array = []  # [frame, callable]
var stages: Array = [0, 1, 2, 3, 4]
var only := ""
var bot: BalanceBot
var _end := 0
var auto_pick := true  # level-ups resolve themselves (off for the level-up shot)


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	for i in a.size():
		match a[i]:
			"--out": out = a[i + 1]
			"--only": only = a[i + 1]
			"--stages":
				stages = []
				for s in a[i + 1].split(","):
					stages.append(int(s))
	DirAccess.make_dir_recursive_absolute(out)
	main = load("res://scenes/main.tscn").instantiate()
	main.name = "Main"
	root.add_child(main)
	main.intro_enabled = false  # the pre-round screen would cover what this checks
	bot = BalanceBot.new(7)
	var at := 20
	if only == "" or only == "menu":
		plan.append([at, func() -> void: _profile(0); main._show_menu()])
		plan.append([at + 40, func() -> void: _shot("menu_0")])
		plan.append([at + 50, func() -> void: _profile(2); main._show_menu()])
		plan.append([at + 90, func() -> void: _shot("menu_2")])
		plan.append([at + 92, func() -> void:
			_profile(6)
			var sv := root.get_node("Save")
			sv.profile.settings["stage_stars"] = {"wound": [true, true, true], "blood": [true, false, true], "lungs": [true, true, false], "gut": [true], "brain": [true, false, false], "relapse_wound": [true, false, false]}
			main._select_stage(6)
			main._show_menu()])
		plan.append([at + 135, func() -> void: _shot("menu_relapse")])
		plan.append([at + 140, func() -> void: main._show_shop()])
		plan.append([at + 180, func() -> void: _shot("shop")])
		at += 200
	if only == "" or only == "run":
		for s in stages:
			var k: int = s
			plan.append([at, func() -> void: _profile(k); main._select_stage(k); seed(11 + k); main._start_run(false); _setup_run(0.0)])
			plan.append([at + 70, func() -> void: _shot("s%d_title" % k)])
			plan.append([at + 80, func() -> void: _jump(110.0, 0.35); main.world._hz_t = 0.5])
			plan.append([at + 260, func() -> void: _shot("s%d_mid0" % k)])
			plan.append([at + 320, func() -> void: _shot("s%d_mid" % k)])
			plan.append([at + 330, func() -> void: _jump(float(GameData.stage_def(main.data, k).boss_s) - 1.0, 0.6)])
			for n in 6:
				var nn := n
				plan.append([at + 420 + nn * 55, func() -> void: _shot("s%d_boss%d" % [k, nn])])
			plan.append([at + 700, func() -> void: _shot("s%d_boss" % k)])
			for n in 4:  # later in her fight: her signature move, an opening, the fodder ring (critic round 8: frames stopped 4 s after she landed)
				var nn := n
				plan.append([at + 800 + nn * 110, func() -> void: _shot("s%d_fight%d" % [k, nn])])
			at += 1260
	if only == "fresh":  # a brand-new player's first launch: straight into Stage 1 with the coach
		plan.append([at, func() -> void:
			var sv := root.get_node("Save")
			sv.profile = Profile.new()
			sv.meta_levels = {}
			seed(5)
			main._campaign_first_launch()
			main.hud.show_perf = false
			main.autopilot = func(ww: World) -> Vector2:
				var c := ww.coach()
				if str(c.get("target", "")) == "dash" and ww.can_dash():
					ww.dash()
				return bot.move(ww)])
		for n in 24:
			var nn := n
			plan.append([at + 30 + nn * 90, func() -> void: _shot("fresh_%02d" % nn)])
		at += 30 + 24 * 90 + 10
	if only == "" or only == "end":
		plan.append([at, func() -> void: _profile(1); main._select_stage(1); seed(3); main._start_run(false); _setup_run(0.0); main.world.time = 20.0])
		plan.append([at + 60, func() -> void: auto_pick = false; main.world.xp = main.world.xp_next + 1.0])
		plan.append([at + 85, func() -> void: main._open_banked()])
		plan.append([at + 110, func() -> void: _shot("levelup")])
		plan.append([at + 120, func() -> void:
			while main.world.state == "levelup":
				main._pick(bot.pick(main.world))  # (Main hides the cards)
			auto_pick = true
			main.world.bal.debug["invincible"] = false
			main.world.p_hp = 0.0
			main.world._hurt(99999.0, "test")])
		plan.append([at + 260, func() -> void: _shot("results_loss")])
		plan.append([at + 270, func() -> void: _profile(0); main._select_stage(0); seed(4); main._start_run(false); _setup_run(0.0); main.world.time = 200.0; main.world.kills = 1800; main.world.state = "won"])
		plan.append([at + 420, func() -> void: _shot("results_win")])
		at += 440
	_end = at + 10


func _process(_delta: float) -> bool:
	f += 1
	for p in plan:
		if p[0] == f:
			p[1].call()
	var w: World = main.world if main.screen in ["playing", "levelup", "chest"] else null
	if w != null and main.autopilot.is_valid():
		if w.state == "chest" or main.screen == "chest":
			main._close_chest()
		if auto_pick and w.state == "playing" and w.pending_levelups > 0:
			w.open_banked()  # level-ups bank behind the UPGRADE button
		if auto_pick and w.state == "levelup":
			while w.state == "levelup":
				w.choose_upgrade(bot.pick(w))
			main._levelup[0].visible = false
			main._set_screen("playing")
		w.p_hp = maxf(w.p_hp, w.p_max_hp * 0.6) if bool(w.bal.debug.get("invincible", false)) else w.p_hp
	return f >= _end


func _profile(cleared: int) -> void:
	var sv := root.get_node("Save")
	sv.profile.onboarding["all"] = true
	sv.profile.onboarding["prologue_done"] = true
	sv.profile.stats["runs"] = maxi(int(sv.profile.stats.get("runs", 0)), 3)
	sv.profile.settings["dev_all_virulence"] = false
	if not sv.profile.records.has("classic"):
		sv.profile._record("classic")
	sv.profile.records.classic["virulence"] = cleared
	var meta := {}
	for m in main.data.meta:
		meta[m.id] = int(round((m.costs as Array).size() * 0.1 * cleared))
	sv.meta_levels = meta


func _setup_run(_t: float) -> void:
	var w: World = main.world
	w.bal.debug["invincible"] = true
	main.hud.show_perf = false
	main.autopilot = func(ww: World) -> Vector2: return bot.move(ww)


## Jumps the run to time `t` with a mid build (share of every weapon's max).
func _jump(t: float, power: float) -> void:
	var w: World = main.world
	w.time = t
	var pool: Array = w.bal.get("deck", [])
	var ids: Array = []
	for id in w.owned:
		if w.upgrade_defs.has(id) and w.upgrade_defs[id].type == "weapon":
			ids.append(id)
	for id in pool:
		if ids.size() < 4 and not ids.has(id) and w.upgrade_defs.has(id):
			ids.append(id)
	for id in ids:
		var d: Dictionary = w.upgrade_defs[id]
		w.owned[id] = maxi(int(w.owned.get(id, 0)), int(ceil(int(d.get("max", 5)) * power)))
	w._recompute_stats()
	w.p_hp = w.p_max_hp


func _shot(name: String) -> void:
	var img := root.get_texture().get_image()
	img.save_png("%s/%s.png" % [out, name])
	print("SHOT ", name)
