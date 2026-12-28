extends SceneTree
## What a run limit does (weapons, evolutions, the Army): win rate and how much
## your own attacks cover the screen, from saved accounts, so every setup plays
## the same runs from the same shop. First make the accounts once:
##   godot --headless --path . -s res://tools/sim/stage_account_sim.gd -- --accounts 1 --seed 1 --dump DIR
## then, per setup (several processes at once):
##   godot --headless --path . -s res://tools/sim/limits_sim.gd -- --accounts-dir DIR [--weapons N] [--evos N] [--army N] [--power P]
##     [--stages 0,1,2] [--seeds 3] [--part k/n] [--player casual]
## Prints one LIM line (JSON) per run. The Army is the same account's runs just
## before on that stage (played first, not reported). Bots, not people: read shapes.

const DT := 1.0 / 30.0
const VIEW_AREA := 1707.0 * 960.0  # a desktop screen in world px (the camera zooms out a little on top)

var _c := {}  # this run's clarity sums


func _initialize() -> void:
	var args := {}
	var argv := OS.get_cmdline_user_args()
	for i in argv.size():
		if argv[i].begins_with("--"):
			args[argv[i].substr(2)] = argv[i + 1] if i + 1 < argv.size() else "1"
	var data := GameData.load_all()
	GameData.apply_crazygames_build(data, true)
	GameData.apply_overhaul(data, true)
	if args.has("weapons"):
		data.balance.upgrades["max_weapons"] = int(args.weapons)
	if args.has("evos"):
		data.balance.upgrades["max_evolutions"] = int(args.evos)
	var army_n := int(args.get("army", 0))
	var army_cfg: Dictionary = data.balance.army
	army_cfg["power"] = float(args.get("power", army_cfg.power))
	var part: PackedStringArray = str(args.get("part", "0/1")).split("/")
	var stages: Array = Array(str(args.get("stages", "0,1,2,3,4,5,6,7,8,9")).split(",")).map(func(x: String) -> int: return int(x))
	var files := []
	for f in DirAccess.get_files_at(str(args["accounts-dir"])):
		if f.ends_with(".json") and int(f.get_basename().get_slice("_", 1)) in stages:
			files.append(f)
	files.sort()
	for fi in files.size():
		if fi % int(part[1]) != int(part[0]):
			continue
		var f: String = files[fi]
		var k := int(f.get_basename().get_slice("_", 1))
		var acct := int(f.get_slice("_", 0))
		var p := Profile.from_dict(JSON.parse_string(FileAccess.get_file_as_string(str(args["accounts-dir"]) + "/" + f)))
		var cells := {}
		for r in range(-army_n, int(args.get("seeds", 3))):  # the runs before 0 only fill the Army
			var sd := GameData.apply_stage(data, k)
			GameData.apply_deck(sd, GameData.stage_weapons(data, p.virulence_cleared("classic"), []))
			var w := World.new(sd, acct * 100000 + k * 1000 + r + 50, Progression.run_bonus(data, p.meta_levels, p.lab))
			if Campaign.feature_open(data, p, "stasis", p.virulence_cleared("classic")):
				var ab := p.equipped_ability(data.lab)
				w.equip_ability(ab if ab != "" else "stasis", maxi(Lab.ability_level(data.lab, p.lab, ab), 1))
			var rec: Army = null
			if army_n > 0:
				w.set_army(Army.squad(Army.cells(cells), army_n, str(sd.balance.start_weapon)), army_cfg)
				rec = Army.new()
			_play(w, str(args.get("player", "casual")), rec)
			var won := w.state == "won"
			if rec != null:
				Army.store(cells, rec.finish(w, won), army_cfg)
			if r >= 0:
				_line(w, acct, k, r, won)
	quit()


func _play(w: World, skill: String, rec: Army) -> void:
	var bot := BalanceBot.new(w.rng.seed)
	bot.skill = skill
	_c = {"t": 0.0, "shots": 0, "hits": 0, "bolts": 0.0, "germs": 0.0, "area": 0.0, "by": {}, "evo_t": [], "army": 0.0}
	while w.state in ["playing", "levelup", "chest"] and w.time < 600.0:
		if w.pending_levelups > 0 and w.state == "playing":
			w.open_banked()
		if w.state == "levelup":
			w.choose_upgrade(bot.pick(w))
			continue
		if w.state == "chest":
			w.close_chest()
			continue
		w.step(DT, bot.move_as(w))
		if rec != null:
			rec.rec_step(w)
		if w.ability_ready() and w.p_hp < w.p_max_hp * 0.5:
			w.use_ability()
		_clarity(w)


## Adds up one step's attacks (from 2:00 on): how many go off, how many hits
## land, and the screen area they cover while they're drawn (WorldView's sizes
## and lifetimes: a pulse lives 0.3 s, a sweep 0.24, a beam 0.22, sparks 0.16-0.3).
func _clarity(w: World) -> void:
	if w.time < 120.0:
		for ev in w.events:
			if str(ev.type) == "evolution":
				_c.evo_t.append(roundi(w.time))
		w.events.clear()
		return
	_c.t += DT
	_c.bolts += w.b_pos.size()
	_c.germs += w._near_crowd()
	for ev in w.events:
		var mine: bool = not ev.has("army")
		match str(ev.type):
			"evolution":
				_c.evo_t.append(roundi(w.time))
			"hit":
				_c.hits += 1
			"shoot":
				_c.shots += 1
			"nova":
				_add("nova", PI * float(ev.radius) * float(ev.radius) * 0.3, mine)
			"lash":
				_add("lash", PI * float(ev.range) * float(ev.range) * minf(float(ev.arc), 360.0) / 360.0 * 0.24, mine)
			"ray":
				_add("ray", float(ev.len) * float(ev.width) * 0.22, mine)
			"mine_boom":
				_add("mines", PI * float(ev.radius) * float(ev.radius) * 0.3, mine)
			"tcell_dart":
				_c.shots += 1
			"chain":
				var len := 0.0
				for k in ev.points.size() - 1:
					len += (ev.points[k] as Vector2).distance_to(ev.points[k + 1])
				_add("chain", len * (26.0 if ev.evolved else 12.0) * (0.3 if ev.evolved else 0.16), mine)
	_add("bolt", w.b_pos.size() * (1400.0 if w.evolved.has("bolt") else 700.0) * DT, true, 0)
	_add("orbit", w.orbit_points.size() * PI * pow(w.orbit_size * 1.6, 2.0) * DT, true, 0)
	_add("mines", w.mine_pos.size() * PI * 256.0 * DT, true, 0)
	w.events.clear()


func _add(id: String, area_s: float, mine: bool, shots: int = 1) -> void:
	_c.shots += shots
	if mine:
		_c.area += area_s
		_c.by[id] = float(_c.by.get(id, 0.0)) + area_s
	else:
		_c.army += area_s


func _line(w: World, acct: int, k: int, r: int, won: bool) -> void:
	var t := maxf(float(_c.t), 0.001)
	var pct := func(a: float) -> float: return snappedf(100.0 * a / t / VIEW_AREA, 0.01)
	var by := {}
	for id in _c.by:
		by[id] = pct.call(float(_c.by[id]))
	var tot := 0.0
	for id in w.damage_by:
		tot += float(w.damage_by[id])
	var dmg := {}
	for id in w.damage_by:
		dmg[id] = snappedf(100.0 * float(w.damage_by[id]) / maxf(tot, 1.0), 0.1)
	print("LIM ", JSON.stringify({"acct": acct, "stage": k + 1, "r": r, "won": won, "t": roundi(w.time), "late_s": roundi(t), "lv": w.level,
		"weapons": w.wstats.size(), "evos": w.evolved.size(), "evo_t": _c.evo_t, "shots_s": snappedf(_c.shots / t, 0.1), "hits_s": snappedf(_c.hits / t, 0.1),
		"bolts": snappedf(_c.bolts / t * DT, 0.1), "germs": snappedf(_c.germs / t * DT, 0.1), "cover": pct.call(float(_c.area)), "cover_army": pct.call(float(_c.army)), "cover_by": by,
		"dmg": dmg, "boss_s": roundi(w.boss_kill_t - w.boss_spawn_t) if w.boss_kill_t >= 0.0 else -1, "hp": snappedf(w.p_hp / w.p_max_hp, 0.01),
		"army": w.army.map(func(g: Dictionary) -> String: return g.weapon + ("*" if g.evo else "") + ("" if g.alive else "+"))}))
