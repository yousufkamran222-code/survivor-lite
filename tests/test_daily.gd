extends TestCase
## Today's Strain (data/daily.json, Daily, GameData.apply_daily, World "Today's Strain").

const DT := 1.0 / 30.0
const D0 := "2026-12-29"


func _day(k: int) -> String:
	return Time.get_date_string_from_unix_time(int(Time.get_unix_time_from_datetime_string(D0)) + k * 86400)


func _world(d: Dictionary, k: int, run_seed: int, power: String = "") -> World:
	var p := Daily.plan(d, _day(k))
	for q in d.daily.powers:
		if str(q.id) == power:
			p.power = q
	var w := World.new(GameData.apply_daily(d, p), run_seed, Daily.cell(d, p))
	return w


func _speed(w: World) -> float:
	return float(w.bal.player.speed) * (1.0 + float(w.stats.move))


func _alive(w: World, id: String) -> int:
	var n := 0
	for i in w.e_type.size():
		n += 1 if w.e_type[i] == w.enemy_idx[id] else 0
	return n


## Plays on; collects the set pieces and the bosses that came.
func _drive(w: World, secs: float, turn: float) -> Dictionary:
	var out := {"pieces": [], "bosses": [], "offers": []}
	w.cheat_god = true
	var t1 := w.time + secs
	while w.time < t1 and w.state in ["playing", "levelup", "chest"]:
		if w.pending_levelups > 0 and w.state == "playing":
			w.open_banked()
		if w.state == "levelup":
			out.offers.append(w.offers.duplicate())
			w.choose_upgrade(w.offers[0])
			continue
		if w.state == "chest":
			w.close_chest()
			continue
		w.step(DT, Vector2.from_angle(w.time * turn))
		for ev in w.events:
			if ev.type == "set_piece":
				out.pieces.append([ev.id, snappedf(w.time, 0.1)])
			elif ev.type == "boss_incoming":
				out.bosses.append(str(w.boss_def.name))
		w.events.clear()
	return out


func test_a_day_is_the_same_for_everyone() -> void:
	var d := data()
	for k in 5:
		check_eq(JSON.stringify(Daily.plan(d, _day(k))), JSON.stringify(Daily.plan(data(), _day(k))))
	check_eq(int(Daily.plan(d, D0).number), 1)
	check_eq(int(Daily.plan(d, _day(11)).number), 12)
	check(JSON.stringify(Daily.timeline(d.daily, 5)) != JSON.stringify(Daily.timeline(d.daily, 6)))


func test_nothing_repeats_too_soon() -> void:
	var d := data()
	var n: int = d.daily.powers.size()
	var seen := {}
	var last := {}
	for k in 120:
		var p := Daily.plan(d, _day(k))
		check(p.weapon != p.second)
		check_eq(p.rules.size(), 2)
		check(p.rules[0].id != p.rules[1].id, "two different rules on day %d" % k)
		for r in p.rules:
			check(not p.power.get("avoid", []).has(r.id), "%s with %s" % [p.power.id, r.id])
		if not last.is_empty():
			check(last.power.id != p.power.id and last.weapon != p.weapon and last.organ != p.organ, "day %d repeats yesterday" % k)
		last = p
		if k < n:
			seen[p.power.id] = true
	check_eq(seen.size(), n, "every power comes once before any comes back")


## His rule: the shared cell must never feel like a downgrade.
func test_the_cell_is_never_weaker_than_a_finished_account() -> void:
	var d := data()
	var full := {}
	for m in d.meta:
		full[m.id] = m.costs.size()
	var home := World.new(GameData.apply_stage(d, 4), 1, Progression.run_bonus(d, full, Lab.full_owned(d.lab)))
	for q in d.daily.powers:
		var w := _world(d, 0, 1, str(q.id))
		check(_speed(w) >= _speed(home), "%s speed" % q.id)
		check(w.dash_cooldown() <= home.dash_cooldown() + 0.001, "%s dash" % q.id)
		check(w.dash_max_charges() >= home.dash_max_charges(), "%s dashes" % q.id)
		check(w.p_max_hp >= home.p_max_hp * 0.99, "%s health %s vs %s" % [q.id, w.p_max_hp, home.p_max_hp])
		check(not w.evolved.is_empty(), "%s starts evolved" % q.id)
		check(w.owned.size() >= 2)
	check_eq(_world(d, 0, 1, "dashes").dash_max_charges(), 5)
	check_eq(_world(d, 0, 1, "both").evolved.size(), 2)


func test_waves_and_offers_ignore_how_you_play() -> void:
	var d := data()
	var a := _drive(_world(d, 0, 11), 60.0, 0.9)
	var b := _drive(_world(d, 0, 99), 60.0, -0.4)
	check(a.pieces.size() >= 2, "set pieces came")
	check_eq(a.pieces, b.pieces)
	check_eq(a.offers[0], b.offers[0], "the same first cards")


func test_bosses_keep_coming_and_the_match_goes_on() -> void:
	var d := data()
	var w := _world(d, 0, 3)
	var got := []
	for k in 3:
		w.time = 180.0 * (k + 1) - 1.0
		w._tl_i = w.dm.timeline.size()  # only her
		var here := false
		for n in 50:  # (a strong build can finish her soon after she lands)
			got.append_array(_drive(w, 0.1, 0.7).bosses)
			here = here or w.boss_index >= 0
			if here:
				break
		check(here, "boss %d is here" % (k + 1))
		if not here:
			return
		w._damage(w.boss_index, 1.0e12, Vector2.ZERO)
		_drive(w, 0.5, 0.7)
		check_eq(w.bosses_down, k + 1)
		check_eq(w.state, "playing", "beating her doesn't end it")
	check_eq(got.size(), 3)
	check(got[0] != got[1] and got[1] != got[2], "a different boss each time")


func test_grown_germs_dont_one_shot_her() -> void:
	var w := _world(data(), 0, 3)
	w.time = 359.0
	w._tl_i = w.dm.timeline.size()
	while w.boss_index < 0 and w.time < 364.0:
		_drive(w, 0.1, 0.7)
	var hp := w.e_hp[w.boss_index]
	w._src = "overkill"  # what spills over from a germ grown 100 times over
	w._damage(w.boss_index, hp, Vector2.ZERO)
	w._src = "other"
	check(w.e_hp[w.boss_index] > hp * 0.9, "she shrugs it off")


func test_set_pieces_all_run() -> void:
	var d := data()
	for k in d.daily.pieces.size():
		var w := _world(d, 1, 5)
		w.time = 100.0
		w._tl_i = w.dm.timeline.size()
		var id: String = w.dm.pieces[k].enemy
		var before := _alive(w, id)
		var most := 0
		w.pieces.append({"def": w.dm.pieces[k], "t": -0.1, "a": 1.0, "b": 0.4, "c": 0.6, "at": w.p_pos, "sent": 0})
		for n in 240:
			w.cheat_god = true
			w.owned.clear()
			w.wstats.clear()
			w.step(DT, Vector2.ZERO)
			most = maxi(most, _alive(w, id))
			if w.state != "playing":
				break
		check(most >= before + int(w.dm.pieces[k].get("count", 40)) / 2, "%s sent germs (%d)" % [w.dm.pieces[k].id, most])
		check(w.pieces.is_empty(), "%s finished" % w.dm.pieces[k].id)


func test_rewards_pay_once_a_day() -> void:
	var d := data()
	var p := Profile.new()
	var st := Daily.state(p, d, D0)
	check_eq(Daily.pay(p, d, st, 59.0, false, 1).size(), 0)
	check_eq(Daily.pay(p, d, st, 125.0, false, 1).size(), 2)
	check_eq(p.gold, 180)
	check_eq(Daily.pay(p, d, st, 125.0, false, 1).size(), 0, "a second try to 2:05 pays nothing")
	check_eq(str(Daily.next_reward(d.daily, st).id), "item")
	var item := str(Daily.plan(d, D0).item)
	var got := Daily.pay(p, d, st, 700.0, true, 1, item)
	check_eq(got.size(), 5)
	check_eq(Items.count(p, item), 1, "one of the day's item to keep")
	check_eq(p.genes, 7)
	check_eq(int(st.badges), 1)
	check(st.style != "" and p.cosmetics.has(st.style), "the day's style is yours")
	check(Daily.next_reward(d.daily, st).is_empty())
	var st2 := Daily.state(p, d, _day(1))
	check(st2.claimed.is_empty() and st2.best.is_empty(), "a new day starts fresh")
	check_eq(int(st2.badges), 1, "badges stay")
	check(st2.style != st.style, "never a style you own")


func test_best_and_share_line() -> void:
	var d := data()
	var p := Profile.new()
	var st := Daily.state(p, d, D0)
	check(Daily.record(st, {"time": 277, "kills": 10}))
	check(not Daily.record(st, {"time": 200, "kills": 999}))
	check(Daily.record(st, {"time": 277, "kills": 11}), "kills break a tie")
	check_eq(int(st.tries), 3)
	check_eq(st.log.size(), 1)
	check_eq(Daily.share_line("One Cell Army", 12, st.best), "One Cell Army daily #12: 4:37")


func test_two_devices_never_pay_twice() -> void:
	var d := data()
	var a := Profile.new()
	var b := Profile.new()
	Daily.pay(a, d, Daily.state(a, d, D0), 130.0, false, 5)
	Daily.record(a.settings.daily_match, {"time": 130, "kills": 5})
	Daily.pay(b, d, Daily.state(b, d, D0), 70.0, false, 9)
	Daily.record(b.settings.daily_match, {"time": 70, "kills": 3})
	a.updated_at = 5
	b.updated_at = 9
	var m := Profile.merge(a, b, d.lab)
	check(m.settings.daily_match.claimed.has("g2"))
	check_eq(int(m.settings.daily_match.best.time), 130)


func test_other_runs_never_see_it() -> void:
	var w := World.new(GameData.apply_stage(data(), 0), 1, {})
	check(w.dm.is_empty() and w.dm_power.is_empty())
	check(w._wave_rng == w.rng and w._offer_rng == w.rng, "one set of dice")
	check_eq(w._daily_growth("hp_per_min"), 1.0)


func test_the_item_of_the_day() -> void:
	var d := data()
	var seen := {}
	for k in d.items.items.size():
		seen[str(Daily.plan(d, _day(k)).item)] = true
	check_eq(seen.size(), d.items.items.size(), "every item has its day")
	var w := _world(d, 0, 3)
	w.set_items(d.items, ["gumball"], 3, true)
	check(w.use_item(0))
	check(not w.use_item(0), "used up")
	w.items.boss_down(w)
	check_eq(str(w.items.slots[0].id), "gumball", "a boss brings one more")
	for k in 5:
		w.items.boss_down(w)
	check_eq(int(w.items.slots[0].n), int(d.items.max_uses), "never more than fit")
	check_eq(w.items.find_in_chest(), "", "nothing else is found in the daily")
