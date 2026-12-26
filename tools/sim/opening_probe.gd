extends SceneTree
## What the first minutes of a stage look like to a new player: hostile germs
## in view every second, level-up times, and how often the screen is nearly empty.
##   godot --headless --path . -s res://tools/sim/opening_probe.gd -- --stage 1 --runs 12 [--player casual] [--view desktop|phone] [--until 120] [--set a.b=1,...]
## --set edits data/stages.json numbers in memory (lists by index). A fresh account
## (no shop). "Nearly empty" = fewer than 10 germs in view. Level-ups open at once.

const DT := 1.0 / 30.0


static func set_keys(root: Variant, spec: String) -> void:
	for pair in spec.split(",", false):
		var kv := pair.split("=")
		var keys := kv[0].split(".")
		var node: Variant = root
		for i in keys.size() - 1:
			node = node[int(keys[i])] if node is Array else node[keys[i]]
		if node is Array:
			node[int(keys[-1])] = float(kv[1])
		else:
			node[keys[-1]] = float(kv[1])


func _initialize() -> void:
	var args := {}
	var argv := OS.get_cmdline_user_args()
	for i in argv.size():
		if argv[i].begins_with("--"):
			args[argv[i].substr(2)] = argv[i + 1] if i + 1 < argv.size() else "1"
	var data := GameData.load_all()
	if args.has("set"):
		set_keys(data.stages, str(args.set))
	GameData.apply_crazygames_build(data, true)
	GameData.apply_overhaul(data, true)
	var desktop := str(args.get("view", "desktop")) == "desktop"
	var half := Vector2(498, 280) if desktop else Vector2(360, 640)
	var until := float(args.get("until", 120))
	var runs := int(args.get("runs", 12))
	var k := int(args.get("stage", 1)) - 1
	var bins := []  # 10 s bins: [sum, seconds, empty seconds]
	for i in int(until / 10.0):
		bins.append([0.0, 0, 0])
	var lv := {}  # level -> [times]
	var deaths := 0
	for r in runs:
		var sd := GameData.apply_stage(data, k)
		GameData.apply_deck(sd, GameData.stage_weapons(data, k, []))
		if desktop:
			GameData._merge(sd.balance, data.balance.get("crazygames", {}).get("landscape", {}))
		var w := World.new(sd, 500 + r, {})
		w.emit_events = false
		var bot := BalanceBot.new(500 + r)
		bot.skill = str(args.get("player", "casual"))
		var next := 1.0
		while w.state in ["playing", "levelup", "chest"] and w.time < until:
			if w.pending_levelups > 0 and w.state == "playing":
				w.open_banked()
				if not lv.has(w.level):
					lv[w.level] = []
				lv[w.level].append(w.time)
			if w.state == "levelup":
				w.choose_upgrade(bot.pick(w))
				continue
			if w.state == "chest":
				w.close_chest()
				continue
			w.step(DT, bot.move_as(w))
			if w.time >= next:
				next += 1.0
				var n := 0
				var view := Rect2(w.p_pos - half, half * 2.0)
				for i in w.e_pos.size():
					if w.e_team[i] == 0 and view.grow(w.e_rad[i]).has_point(w.e_pos[i]):
						n += 1
				var b: Array = bins[mini(int(w.time / 10.0), bins.size() - 1)]
				b[0] += n
				b[1] += 1
				b[2] += 1 if n < 10 else 0
		if w.state == "dead":
			deaths += 1
	print("in view per 10 s: ", " ".join(bins.map(func(b: Array) -> String: return "%.0f" % (b[0] / maxf(b[1], 1)))))
	print("% nearly empty:   ", " ".join(bins.map(func(b: Array) -> String: return "%d" % (100.0 * b[2] / maxf(b[1], 1)))))
	var ls := []
	for l in lv:
		var t: Array = lv[l]
		if t.size() * 2 >= runs:
			t.sort()
			ls.append("%d@%d" % [l, int(t[t.size() / 2])])
	print("level-ups (median s): ", " ".join(ls))
	print("dead before %d s: %d of %d" % [int(until), deaths, runs])
	quit()
