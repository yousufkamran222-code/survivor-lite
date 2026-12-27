extends SceneTree
## QA: does every permanent upgrade do something in the campaign? (B-015: the
## stages gave everyone the Lab's MUTATION level-ups, so its keystone was
## worthless; B-017: Stasis' last level added nothing.) Plays the same seeded
## fight with level n-1 and level n of every Lab node, shop item and level-up
## card and reports any step that changes nothing at all.
##   godot --headless --path . -s res://tools/qa/perk_audit.gd -- [--part 0/3] [--secs 24] [--only lab|shop|cards]
## Split over processes with --part k/n. Exit code 1 if a step does nothing.

const DT := 1.0 / 30.0
## Luck or a rare moment: a short fight often shows no difference. tests/test_lab.gd checks these.
const BY_TESTS := ["gen_treasure", "fla_phase"]
const STAGE := 6  # a Relapse stage: enough hits taken for the defensive perks to matter

var data := {}
var secs := 24.0
var _cache := {}


func _initialize() -> void:
	var argv := OS.get_cmdline_user_args()
	var args := {}
	for i in argv.size():
		if argv[i].begins_with("--"):
			args[argv[i].substr(2)] = argv[i + 1] if i + 1 < argv.size() else "1"
	secs = float(args.get("secs", 24.0))
	var part := str(args.get("part", "0/1")).split("/")
	var only := str(args.get("only", ""))
	data = GameData.load_all()
	GameData.apply_crazygames_build(data, true)
	GameData.apply_overhaul(data, true)
	var jobs := []  # [label, what it has at n - 1, what it has at n]
	for node in Lab.nodes(data.lab):
		if BY_TESTS.has(str(node.id)):
			continue
		for lv in range(1, Lab.max_level(node) + 1):
			jobs.append(["lab", "%s %d" % [node.id, lv], {"lab": {node.id: lv - 1}}, {"lab": {node.id: lv}}])
	for m in data.meta:
		if (data.stages.get("shop_with", {}) as Dictionary).has(str(m.id)):  # helps a side mode only
			continue
		var step := Progression.meta_step(m)
		for lv in range(step, m.costs.size() + step, step):
			jobs.append(["shop", "%s %d" % [m.id, mini(lv, m.costs.size())], {"meta": {m.id: lv - step}}, {"meta": {m.id: mini(lv, m.costs.size())}}])
	for u in data.upgrades:
		if u.has("modes"):
			continue
		for lv in range(1, Upgrades.max_level(u) + 1):
			jobs.append(["cards", "%s %d" % [u.id, lv], {"card": [u.id, lv - 1]}, {"card": [u.id, lv]}])
	var dead := 0
	var n := 0
	for i in jobs.size():
		var j: Array = jobs[i]
		if i % int(part[1]) != int(part[0]) or (only != "" and only != j[0]):
			continue
		n += 1
		var same := true
		for evolved in [false, true]:  # weak weapons, then everything evolved
			if _play(j[2], evolved) != _play(j[3], evolved):
				same = false
				break
		for sd in [78, 79, 80, 81, 82, 83] if same else []:  # luck and rare moments (Treasure Sense, Phase): longer fights, other seeds
			if _play(j[2], false, sd, 60.0) != _play(j[3], false, sd, 60.0):
				same = false
				break
		if same:
			dead += 1
			print("PERK does nothing: %s %s" % [j[0], j[1]])
	print("PERK AUDIT part %s: %d steps, %d do nothing" % [args.get("part", "0/1"), n, dead])
	quit(1 if dead > 0 else 0)


func _play(what: Dictionary, evolved: bool, seed_v: int = 77, len_s: float = 0.0) -> String:
	len_s = maxf(len_s, secs)
	var key := JSON.stringify([what, evolved, seed_v])
	if _cache.has(key):
		return _cache[key]
	var sd := GameData.apply_stage(data, STAGE)
	var all := GameData.stage_weapons(data, 5, [])
	GameData.apply_deck(sd, all)
	var lab: Dictionary = what.get("lab", {})
	var w := World.new(sd, seed_v, Progression.run_bonus(data, what.get("meta", {}), lab))
	w.emit_events = false
	for id in lab:
		var node := Lab.find(data.lab, id)
		var ab := str(node.get("ability", ""))
		if ab != "":  # as Main._equip_campaign_ability: Stasis is free after Stage 2
			w.equip_ability(ab, int(lab[id]) + (1 if ab == "stasis" else 0))
	var card: Array = what.get("card", ["", 0])
	for id in all if evolved else ["bolt", "nova"]:
		if id == card[0]:
			continue
		while int(w.owned.get(id, 0)) < (Upgrades.max_level(w.upgrade_defs[id]) if evolved else 2):
			w._apply_level(id)
	if evolved:
		w._apply_level("lunge")
		for id in w.ready_evolutions():
			w.evolved[id] = w.evolution_defs[id].id
	if card[0] != "":
		if int(card[1]) > 0:
			w.owned[card[0]] = int(card[1])
		else:
			w.owned.erase(card[0])
		if card[0] == "volatile" and not w.owned.has("lunge"):
			w.owned["lunge"] = 1
	w._recompute_stats()
	w.p_hp = w.p_max_hp * (1.0 if evolved else 0.29)
	w.time = 100.0
	var hp_sum := 0.0
	var bot := BalanceBot.new(5)
	bot.skill = "wander"  # walks into things: the defensive perks need hits
	var offers := 0
	var reroll := w.free_rerolls
	var deaths := 0
	var next_lv := 103.0
	while w.time < 100.0 + len_s:
		if w.state == "dead":  # up again at once: a perk needs the whole fight to show
			deaths += 1
			w.state = "playing"
			w.p_hp = w.p_max_hp * 0.6
			w.p_iframes = 0.5
		elif w.state == "won":
			break
		if w.time >= next_lv:
			next_lv += 3.0
			w.grant_level()
		if w.pending_levelups > 0 and w.state == "playing":
			w.open_banked()
		if w.state == "levelup":
			offers = maxi(offers, w.offers.size())
			var pick := ""
			for id in w.offers:  # never the card under test
				if id != card[0]:
					pick = id
			if pick == "":
				w.close_levelup()
				w.pending_levelups = 0
				continue
			w.choose_upgrade(pick)
			continue
		if w.state == "chest":
			w.close_chest()
			continue
		if w.ability_ready():
			w.use_ability()
		if w.can_dash() and not w.query(w.p_pos, 60.0).is_empty():
			w.dash()
		w.step(DT, bot.move_as(w))
		hp_sum += w.p_hp
	var sig := JSON.stringify([w.state, deaths, snappedf(hp_sum, 0.01), snappedf(w.time, 0.01), w.kills, w.level, snappedf(w.p_hp, 0.01), snappedf(w.p_max_hp, 0.01), snappedf(w.damage_dealt, 0.1), snappedf(w.xp, 0.1),
		w.outbreaks, w.dashes, offers, reroll, w.run_gold_now(false), w.picks, w.owned.size()])
	_cache[key] = sig
	return sig
