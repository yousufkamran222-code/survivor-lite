extends SceneTree
## Today's Strain: plays the daily match of several dates with the bots.
##   godot --headless --path . -s res://tools/sim/daily_sim.gd -- --days 6 --from 0 --runs 2 --player casual [--power id] [--weapon id] [--set ramp=2,...]
##   ... -- --feel 1   : the daily's cell beside a finished account's in Stage 5 (speed, dash, kills in the first minute)
## Prints one line per run and the spread of survival times.

const DT := 1.0 / 30.0
var _lv60 := 0


func _initialize() -> void:
	var args := {}
	var argv := OS.get_cmdline_user_args()
	for i in argv.size():
		if argv[i].begins_with("--"):
			args[argv[i].substr(2)] = argv[i + 1] if i + 1 < argv.size() else "1"
	var data := GameData.load_all()
	GameData.apply_crazygames_build(data, true)
	GameData.apply_overhaul(data, true)
	if args.has("set"):  # --set ramp=2,waves_overrides.hp_growth_per_min=1.5: try daily.json numbers
		for pair in str(args.set).split(","):
			var kv := pair.split("=")
			var keys := kv[0].split(".")
			var node: Variant = data.daily
			for i in keys.size() - 1:
				node = node[int(keys[i])] if node is Array else node[keys[i]]
			node[keys[keys.size() - 1]] = float(kv[1])
	if args.has("feel"):
		_feel(data, args)
		quit()
		return
	var times := []
	for k in int(args.get("days", 4)):
		var date := Time.get_date_string_from_unix_time(int(Time.get_unix_time_from_datetime_string(str(data.daily.launch))) + (int(args.get("from", 0)) + k) * 86400)
		var plan := _plan(data, date, args)
		for r in int(args.get("runs", 2)):
			var w := make(data, plan, r)
			var bot := BalanceBot.new(1000 + k * 17 + r)
			bot.skill = str(args.get("player", "casual"))
			var one := _play(w, bot, float(args.get("max", 720)))
			times.append(w.time)
			print("RUN day=%s organ=%s weapon=%s+%s power=%s rules=%s,%s t=%d kills=%d k60=%d lv60=%d lv=%d bosses=%d cause=%s alive=%d" % [date, data.stages.stages[plan.organ].id, plan.weapon, plan.second,
				plan.power.id, plan.rules[0].id, plan.rules[1].id, int(w.time), w.kills, one, _lv60, w.level, w.bosses_down, w.death_cause, w.hostile_count()])
	times.sort()
	print("TIMES n=%d p10=%d p25=%d p50=%d p75=%d p90=%d max=%d over8=%d%%" % [times.size(), times[int(times.size() * 0.1)], times[int(times.size() * 0.25)], times[times.size() / 2],
		times[int(times.size() * 0.75)], times[int(times.size() * 0.9)], times[-1], roundi(100.0 * times.filter(func(t: float) -> bool: return t >= 480.0).size() / times.size())])
	quit()


func _plan(data: Dictionary, date: String, args: Dictionary) -> Dictionary:
	var plan := Daily.plan(data, date)
	if args.has("power"):
		for p in data.daily.powers:
			if p.id == args.power:
				plan.power = p
	if args.has("weapon"):
		plan.weapon = str(args.weapon)
		plan.deck = plan.deck.filter(func(x: Variant) -> bool: return str(x) != plan.weapon)
		plan.deck.push_front(plan.weapon)
		plan.second = str(plan.deck[1])
	return plan


static func make(data: Dictionary, plan: Dictionary, r: int) -> World:
	var w := World.new(GameData.apply_daily(data, plan), 500 + r, Daily.cell(data, plan))
	w.equip_ability("stasis", int(data.daily.cell.stasis_level))
	w.emit_events = false
	if str(plan.get("item", "")) != "":
		w.set_items(data.items, [plan.item], 500 + r, true, {plan.item: int(data.items.max_uses)})
	return w


## Plays until death; returns the kills in the first minute.
func _play(w: World, bot: BalanceBot, max_s: float) -> int:
	var one := 0
	while w.state in ["playing", "levelup", "chest"] and w.time < max_s:
		if w.pending_levelups > 0 and w.state == "playing":
			w.open_banked()
		if w.state == "levelup":
			w.choose_upgrade(bot.pick(w))
			continue
		if w.state == "chest":
			w.close_chest()
			continue
		w.step(DT, bot.move_as(w))
		bot.use_item(w)
		if w.ability_ready() and w.p_hp < w.p_max_hp * 0.5:
			w.use_ability()
		if w.time <= 60.0:
			one = w.kills
			_lv60 = w.level
	return one


## The daily's cell against a finished account at home.
func _feel(data: Dictionary, args: Dictionary) -> void:
	var meta := {}
	for m in data.meta:
		meta[m.id] = m.costs.size()
	for st in [0, 2, 4]:
		var sd := GameData.apply_stage(data, st)
		GameData.apply_deck(sd, GameData.stage_weapons(data, 9, []))
		var w := World.new(sd, 77, Progression.run_bonus(data, meta, Lab.full_owned(data.lab)))
		w.emit_events = false
		_line("finished account, stage %d" % (st + 1), w, _play(w, BalanceBot.new(5), 61.0))
	for p in data.daily.powers:
		var plan := Daily.plan(data, str(data.daily.launch))
		plan.power = p
		var w := make(data, plan, 1)
		_line("daily, " + str(p.id), w, _play(w, BalanceBot.new(5), 61.0))


func _line(who: String, w: World, one: int) -> void:
	print("%-28s move %.0f px/s  dash every %.2f s x%d  pickup %.0f px  weapon speed x%.2f  extra shots +%d  kills in 1:00 %d  level %d" % [who,
		float(w.bal.player.speed) * (1.0 + float(w.stats.move)), w.dash_cooldown(), w.dash_max_charges(), float(w.bal.player.pickup_radius) * (1.0 + float(w.stats.magnet)),
		w._frenzy_speed() / World.haste_mult(float(w.stats.haste)), int(w.stats.amount), one, w.level])
