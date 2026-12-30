extends TestCase
## Items and victory chests (data/items.json, Items, RunItems, Profile v11).

const DT := 1.0 / 30.0


func _world(bring: Array, k: int = 0, seed_value: int = 5) -> World:
	var d := data().duplicate(true)
	GameData.apply_overhaul(d, true)
	var w := World.new(GameData.apply_stage(d, k), seed_value)
	w.bal.debug["invincible"] = false
	w.cheat_no_spawn = true
	w.wstats.clear()  # no weapons: only the item does anything
	w.set_items(d.items, bring, seed_value)
	return w


func _run(w: World, secs: float, move: Vector2 = Vector2.ZERO) -> void:
	var t1 := w.time + secs
	while w.time < t1 and w.state == "playing":
		w.step(DT, move)


func _seen(w: World, type: String) -> Array:
	return w.events.filter(func(e: Dictionary) -> bool: return e.type == type)


# ---------------------------------------------------------------- owning

func test_buying_and_spending() -> void:
	var d := data()
	var p := Profile.new()
	check(not Items.seen(p) and Items.slots(p, d).is_empty())
	check(not Items.buy(p, d, "soda", 1), "no gold")
	p.gold = 400
	check(Items.buy(p, d, "soda", 1))
	check_eq(p.gold, 400 - int(Items.find(d, "soda").price))
	check_eq(Items.count(p, "soda"), 1)
	check_eq(Items.slots(p, d), ["soda"], "an empty slot takes what you have")
	check(Items.spend(p, "soda", 2) and not Items.spend(p, "soda", 2))
	check_eq(Items.count(p, "soda"), 0)
	check(Items.seen(p), "the shop's tab stays once you've had one")
	check_eq(Items.give(p, d, "nonsense", 5, 1), 0)
	Items.give(p, d, "coin", 500, 1)
	check_eq(Items.count(p, "coin"), int(d.items.max_owned))
	p.gold = 9999
	check(not Items.buy(p, d, "coin", 1), "a full stock buys nothing")
	check_eq(p.gold, 9999)


func test_choosing_what_to_bring() -> void:
	var d := data()
	var p := Profile.new()
	for id in ["gumball", "soda", "coin"]:
		Items.give(p, d, id, 1, 1)
	check_eq(Items.slots(p, d).size(), 2)
	check(Items.bring(p, d, "coin"))
	check_eq(Items.slots(p, d), ["soda", "coin"], "the one chosen longest ago makes room")
	Items.spend(p, "coin", 1)
	check(not Items.slots(p, d).has("coin"))
	p.settings["item_slots"] = "junk"
	check_eq(Items.slots(p, d).size(), 2, "a damaged setting falls back")


func test_two_devices_never_lose_or_copy_items() -> void:
	var d := data()
	var a := Profile.new()
	Items.give(a, d, "gumball", 3, 5)
	a.chests["blood"] = 5
	var b := Profile.from_dict(a.to_dict())
	Items.spend(a, "gumball", 6)
	Items.spend(a, "gumball", 7)
	Items.give(b, d, "soda", 1, 9)
	b.chests["lungs"] = 9
	var m := Profile.merge(a, b, d.lab)
	check_eq(Items.count(m, "gumball"), 1, "spent ones stay spent")
	check_eq(Items.count(m, "soda"), 1)
	check_eq(m.chests.size(), 2)


func test_old_and_damaged_saves() -> void:
	var old := Profile.from_dict({"version": 10.0, "gold": 50.0})
	check(old.items.is_empty() and old.chests.is_empty() and old.gold == 50)
	var bad := Profile.from_dict({"version": 11.0, "items": {"soda": 4, "coin": {"got": "3", "used": -2}, "gumball": {}}, "chests": []})
	check_eq(Items.count(bad, "coin"), 3)
	check_eq(Items.count(bad, "soda"), 0)
	var round_trip := Profile.from_dict(JSON.parse_string(JSON.stringify(bad.to_dict())))
	check_eq(Items.count(round_trip, "coin"), 3)


# -------------------------------------------------------- victory chests

func test_each_stage_pays_one_chest() -> void:
	var d := data().duplicate(true)
	GameData.apply_overhaul(d, true)
	var n := GameData.stage_list(d).size()
	check_eq(n, 10)
	var p := Profile.new()
	check(Items.chests_waiting(p, d, 0).is_empty())
	check_eq(Items.chests_waiting(p, d, 3), [0, 1, 2], "an old save's chests are waiting")
	var rng := RandomNumberGenerator.new()
	var last := 0
	var surprises := {}
	for s in 40:
		rng.seed = s
		p = Profile.new()
		last = 0
		for k in n:
			var got := Items.open_chest(p, d, k, k > 1, 7, rng)
			check(int(got.gold) > 0 and not got.items.is_empty(), "stage %d: gold and an item" % (k + 1))
			if k < 5:
				check(int(got.gold) > last, "later stages pay more")
				last = int(got.gold)
			if k < d.items.chests.first.size():
				check(got.items.has(d.items.chests.first[k]), "the first chests introduce the items")
			check(k > 1 or int(got.genes) == 0, "no Genes before the Lab is open")
			if got.style != "":
				check(p.cosmetics.has(got.style))
			surprises["genes" if got.genes > 0 else ("style" if got.style != "" else "items")] = true
			check(Items.open_chest(p, d, k, true, 7, rng).is_empty(), "only once")
		check(Items.chests_waiting(p, d, n).is_empty())
	check_eq(surprises.size(), 3)


func test_three_of_a_kind_with_a_cooldown() -> void:
	var d := data()
	var w := _world([])
	w.set_items(d.items, ["coin", "soda"], 5, false, {"coin": 7, "soda": 2})
	check_eq(int(w.items.slots[0].n), 3, "at most three of yours come along")
	check_eq(int(w.items.slots[1].n), 2)
	for k in 3:
		check(w.use_item(0), "use %d" % (k + 1))
		check(not w.use_item(0), "not twice in a row")
		w.items.coin = 0  # no flip: only the clock counts
		if k == 0:
			check(w.use_item(1), "the other pocket has its own cooldown")
			w.items.ride_t = 0.0
		_run(w, float(d.items.cooldown_s) - 0.5)
		check(not w.use_item(0), "still cooling down")
		_run(w, 0.6)
	check_eq(str(w.items.slots[0].id), "", "all three used")
	check(not w.items.room_for("coin"), "and none can be found on top")
	check(w.items.room_for("soda"))


func test_finds_fill_an_empty_slot_only() -> void:
	var w := _world(["soda"])
	var got := {}
	for k in 200:
		var id := w.items.find_in_chest()
		if id != "":
			got[id] = true
	check_eq(w.items.found, int(data().items.find_max), "a stage gives only so many")
	for s in w.items.slots:
		check(int(s.n) <= int(data().items.max_uses))
	var full := _world([])
	full.set_items(data().items, ["soda", "coin"], 5, false, {"soda": 3, "coin": 3})
	for k in 100:
		check_eq(full.items.find_in_chest(), "", "no room, no find")


# --------------------------------------------------------------- Gumball

func test_gumball_collects_and_pops() -> void:
	var w := _world(["gumball"])
	w.p_facing = Vector2.RIGHT
	check(w.use_item(0))
	check(not w.use_item(0))
	for k in 12:
		w._add_enemy("grunt", Vector2(160, 0).rotated(0.12 * k))
	w._add_enemy("colony", Vector2(200, -40))
	_run(w, 4.0)
	check(w.items.stuck.size() >= 8, "germs stuck to it: %d" % w.items.stuck.size())
	check_eq(w.kills, w.items.stuck.size(), "each is a kill")
	check_eq(w.g_pos.size(), 0, "their XP is inside")
	check(w.items.ball_r > float(w.items.defs.gumball.radius))
	var xp := w.items.ball_xp
	w.items.ball = RunItems.BALL_SIT
	w.items.ball_t = 99.0
	w.events.clear()
	w.step(DT, Vector2.ZERO)
	check_eq(w.items.ball, 0, "popped")
	check_eq(_seen(w, "gum_pop").size(), 1)
	var left := 0.0
	for v in w.g_val:
		left += v
	check(xp > 0.0 and left >= xp * 0.95, "it gives the XP back: %.1f of %.1f" % [left, xp])


func test_a_dash_kicks_the_gumball() -> void:
	var w := _world(["gumball"])
	w.p_facing = Vector2.RIGHT
	w.use_item(0)
	_run(w, 0.6)
	w._add_enemy("brute", w.items.ball_pos + Vector2(300, 0), true)
	var i := w.e_pos.size() - 1
	w.e_stun[i] = 9.0
	var hp := w.e_hp[i]
	w.dash()
	_run(w, 0.8, Vector2.RIGHT)
	check_eq(_seen(w, "gum_kick").size(), 1, "one kick a dash")
	check_eq(w.items.ball, RunItems.BALL_ROLL)
	check(w.e_hp[i] < hp and w.e_hp[i] > hp * 0.5, "it rams an elite, never melts it")
	var half := w.items.view_half
	for k in 60:
		w.step(DT, Vector2.ZERO)
		if w.items.ball == RunItems.BALL_ROLL:
			var off := w.items.ball_pos - w.p_pos
			check(absf(off.x) < half.x + 40.0 and absf(off.y) < half.y + 40.0, "it stays on the screen")
	_run(w, 3.0)
	check_eq(w.items.ball, 0, "and pops in the end")


# ----------------------------------------------------------- Shaken Soda

func test_soda_rides_inside_the_screen() -> void:
	var w := _world(["soda"])
	for k in 30:
		w._add_enemy("grunt", Vector2(220, 0).rotated(TAU * k / 30.0))
	var hp := w.p_hp
	check(w.use_item(0))
	check(not w.dash(), "no dash on the can")
	var from := w.p_pos
	var far := 0.0
	while w.items.riding():
		w.step(DT, Vector2(1, 0.4))
		far = maxf(far, absf(w.p_pos.x - from.x))
		check(absf(w.p_pos.x - from.x) <= w.items.view_half.x and absf(w.p_pos.y - from.y) <= w.items.view_half.y, "inside")
	check(far > w.items.view_half.x * 0.7, "it crosses the screen")
	check(_seen(w, "soda_bounce").size() >= 3)
	check(w.kills > 5, "germs in the way die: %d" % w.kills)
	check_eq(w.p_hp, hp, "nothing hurts you")
	check(w.p_iframes > 0.5, "a moment of grace at the end")
	check(w.time < 7.0)


# ------------------------------------------------------------ Lucky Coin

func _flip(heads: bool) -> World:
	var w := _world(["coin"])
	w.items.defs.coin = w.items.defs.coin.duplicate()
	w.items.defs.coin.heads = 1.0 if heads else 0.0
	for k in 8:
		w._add_enemy("brute", Vector2(200, 0).rotated(TAU * k / 8.0))
	w._add_enemy("brute", Vector2(0, -260), true)
	w.use_item(0)
	_run(w, 1.3)
	return w


func test_heads_turns_germs_to_gold() -> void:
	var w := _flip(true)
	check_eq(_seen(w, "coin_heads").size(), 1)
	check_eq(w.items.statues.size(), 8, "every ordinary germ, not the elite")
	_run(w, 1.0, Vector2.RIGHT)  # through one
	check(w.kills >= 1, "statues shatter when you walk into them")
	check_eq(w.gilded_kills, w.kills * int(w.items.defs.coin.statue_worth))
	_run(w, 8.0)
	check(w.items.statues.is_empty())


func test_tails_brings_a_hunter_with_a_chest() -> void:
	var w := _flip(false)
	check_eq(_seen(w, "coin_tails").size(), 1)
	_run(w, 1.2)
	check_eq(_seen(w, "coin_elite").size(), 1)
	var i := w.e_uid.find(w.items.hunters.keys()[0])
	check(i >= 0 and w.e_elite[i] == 1)
	if i < 0:
		return
	var c: Dictionary = w.items.defs.coin
	w._add_enemy(str(c.elite), Vector2(900, 900), true)
	var plain := w.e_pos.size() - 1
	check(w.e_maxhp[i] > w.e_maxhp[plain] * 1.4 and w.e_rad[i] > w.e_rad[plain] * 1.2, "The House is a mini boss, not another elite")
	check(w._rush_dashes(w.rush_of(i).cfg) >= 3, "it dashes again and again")
	w.items._hit(w, i, 1.0e5, Vector2.ZERO)
	check(w.e_hp[i] >= w.e_maxhp[i] * (1.0 - float(w.items.cfg.boss_max)) * 0.99, "items only chip it, like a boss")
	w._damage(i, 1.0e6, Vector2.ZERO)
	w._process_dead()
	check_eq(w.c_items.size(), 1)
	check_eq(w.c_items[0], int(w.items.defs.coin.chest_items), "it drops a big chest")


func test_coin_is_about_even() -> void:
	var heads := 0
	for s in 300:
		var it := RunItems.new(data().items, ["coin"], s)
		heads += 1 if it.rng.randf() < 0.5 else 0
	check(heads > 110 and heads < 190, "%d of 300" % heads)


func test_runs_without_items_have_none() -> void:
	var w := _world([])
	check(not w.use_item(0) and not w.use_item(1))
	w.items = null
	check(not w.use_item(0))
	_run(w, 0.5)
