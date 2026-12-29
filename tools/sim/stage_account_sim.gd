extends SceneTree
## New accounts playing the stage campaign (experimental overhaul): always the
## next uncleared stage, stars paid, gold spent on the cheapest shop tier after
## every run, Genes on the cheapest Lab node once the Lab is open. Prints
## one line per run and one per account (tries per stage, minutes). Slow (~10 s a
## run): one account per process, several processes at once.
##   godot --headless --path . -s res://tools/sim/stage_account_sim.gd -- --accounts 4 --seed 1 --player casual [--runs 60] [--spend 1.0] [--set a.b=1,...]
## --items 1: opens each victory chest, brings what it holds and uses it (BalanceBot.use_item).
## --dump DIR: saves each account as it first arrives at every stage (DIR/<acct>_<stage>.json), for limits_sim.gd.
## --player bot|casual|wander (BalanceBot.move_as). --spend: share of accounts'
## gold that gets spent (0 = never opens the shop). Bots, not people: read shapes.

const DT := 1.0 / 30.0


func _initialize() -> void:
	var args := {}
	var argv := OS.get_cmdline_user_args()
	for i in argv.size():
		if argv[i].begins_with("--"):
			args[argv[i].substr(2)] = argv[i + 1] if i + 1 < argv.size() else "1"
	var seed0 := int(args.get("seed", 1))
	var skill := str(args.get("player", "casual"))
	var spend := float(args.get("spend", 1.0))
	var data := GameData.load_all()
	if args.has("set"):  # --set relapse.ramp_base=2.6,stages.2.overrides.xp.gain_mult=0.8: try stages.json numbers
		for pair in str(args.set).split(","):
			var kv := pair.split("=")
			var keys := kv[0].split(".")
			var node: Variant = data.stages
			for i in keys.size() - 1:
				node = node[int(keys[i])] if node is Array else node[keys[i]]
			node[keys[keys.size() - 1]] = float(kv[1])
	GameData.apply_crazygames_build(data, true)
	GameData.apply_overhaul(data, true)
	var n_st := GameData.stage_list(data).size()
	var all := []
	for a in int(args.get("accounts", 4)):
		var p := Profile.new()
		var tries := []
		tries.resize(n_st)
		tries.fill(0)
		var mins := 0.0
		var clear_at := []  # minutes played at each clear
		var losses := []
		var gold_total := 0
		var used_n := 0
		for r in int(args.get("runs", 60)):
			var k := mini(p.virulence_cleared("classic"), n_st - 1)
			if args.has("dump") and tries[k] == 0:
				var f := FileAccess.open("%s/%d_%d.json" % [args.dump, seed0 + a, k], FileAccess.WRITE)
				f.store_string(JSON.stringify(p.to_dict()))
				f.close()
			var sd := GameData.apply_stage(data, k)
			GameData.apply_deck(sd, GameData.stage_weapons(data, p.virulence_cleared("classic"), []))
			var w := World.new(sd, (seed0 + a) * 1000 + r, Progression.run_bonus(data, p.meta_levels, p.lab))
			w.emit_events = false
			if args.has("items") and Items.seen(p):
				w.set_items(data.items, Items.slots(p, data), (seed0 + a) * 1000 + r)
			if Campaign.feature_open(data, p, "stasis", p.virulence_cleared("classic")):
				var ab := p.equipped_ability(data.lab)
				w.equip_ability(ab if ab != "" else "stasis", maxi(Lab.ability_level(data.lab, p.lab, ab), 1))
			var had: Array = w.items.slots.map(func(s: Dictionary) -> String: return str(s.id)) if w.items != null else []
			var arrived := _play(w, skill)
			if w.items != null:  # what's gone is spent, what was found and not used is kept
				for id in w.items.defs:
					var left: int = w.items.slots.filter(func(s: Dictionary) -> bool: return s.id == id).size()
					var d_n: int = left - had.count(id)
					for q in absi(d_n):
						if d_n < 0:
							Items.spend(p, id, r)
						else:
							Items.give(p, data, id, 1, r)
				used_n += w.items.uses.values().reduce(func(x: int, y: int) -> int: return x + y, 0)
			var won := w.state == "won"
			tries[k] += 1
			mins += w.time / 60.0
			print("RUN acct=%d run=%d stage=%d won=%s t=%d boss=%s lv=%d cause=%s" % [seed0 + a, r + 1, k + 1, won, int(w.time), arrived >= 0.0, w.level, w.death_cause])
			var gold := w.run_gold_now(won)
			var stars := Campaign.record(p, data, k, {"won": won, "hp_frac": w.p_hp / w.p_max_hp, "boss_fight_s": w.time - arrived if won and arrived >= 0.0 else -1.0})
			gold += int(stars.gold)
			gold_total += gold
			p.add_gold(gold, r)
			p.record_run(Progression.run_summary(w, won, "classic", data.online.score), [], r, data.lab.genes)
			if won and args.has("items"):
				var ir := RandomNumberGenerator.new()
				ir.seed = seed0 * 77 + a * 13 + k
				for ck in Items.chests_waiting(p, data, p.virulence_cleared("classic")):
					Items.open_chest(p, data, ck, Campaign.feature_open(data, p, "lab", p.virulence_cleared("classic")), r, ir)
			if won:
				clear_at.append(snappedf(mins, 0.1))
				p.set_virulence("classic", p.virulence_unlocked("classic"))
			else:
				losses.append([k + 1, int(w.time), w.boss_index >= 0, w.death_cause])
			if spend > 0.0:
				_shop(p, GameData.shop_items(data, p))
			if Campaign.feature_open(data, p, "lab", p.virulence_cleared("classic")):
				_lab(p, data.lab)
			if p.virulence_cleared("classic") >= n_st:
				break
		var lv := 0
		var mx := 0
		for m in data.meta:
			lv += p.meta_level(m.id)
			mx += m.costs.size()
		var row := {"tries": tries, "cleared": p.virulence_cleared("classic"), "min_at_clear": clear_at, "minutes": snappedf(mins, 0.1),
			"gold": gold_total, "items_used": used_n, "shop_pct": roundi(100.0 * lv / mx), "losses": losses}
		print("ACCOUNT ", JSON.stringify(row))
		all.append(row)
	quit()


## Plays the run; returns when the boss arrived (seconds, -1 = never).
func _play(w: World, skill: String) -> float:
	var bot := BalanceBot.new(w.rng.seed)
	bot.skill = skill
	var arrived := -1.0
	while w.state in ["playing", "levelup", "chest"] and w.time < 1200.0:
		if w.pending_levelups > 0 and w.state == "playing":
			w.open_banked()
		if w.state == "levelup":
			w.choose_upgrade(bot.pick(w))
			continue
		if w.state == "chest":
			w.close_chest()
			continue
		w.step(DT, bot.move_as(w))
		if w.ability_ready() and w.p_hp < w.p_max_hp * 0.5:
			w.use_ability()
		bot.use_item(w)
		if arrived < 0.0 and w.boss_index >= 0:
			arrived = w.time
	return arrived


func _shop(p: Profile, defs: Array) -> void:
	while true:
		var best: Dictionary = {}
		var cost := 1 << 30
		for m in defs:
			var c := Progression.meta_next_cost(m, p.meta_level(m.id))  # campaign tiers are bundled (shop_steps)
			if c >= 0 and c < cost:
				best = m
				cost = c
		if best.is_empty() or p.gold < cost:
			return
		if not p.buy_meta(best, 0):
			push_error("could not buy " + str(best.id))
			return


func _lab(p: Profile, cfg: Dictionary) -> void:
	while true:
		var best: Dictionary = {}
		var cost := 1 << 30
		for node in Lab.nodes(cfg):
			if Lab.can_buy(cfg, node, p.lab, p.genes) and Lab.next_cost(node, p.lab) < cost:
				best = node
				cost = Lab.next_cost(node, p.lab)
		if best.is_empty():
			return
		if not p.buy_lab(cfg, best, 0):
			push_error("could not buy " + str(best.id))
			return
		if best.has("ability") and p.equipped_ability(cfg) == "":
			p.equip_ability(cfg, str(best.ability))
