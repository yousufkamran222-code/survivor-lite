extends TestCase
## 2026-12-09: the low-health safety net (balance.safety_net, World._hurt) and
## faster early levels in Classic (overhaul.mode_overrides.classic.xp), both
## overhaul only.


func _world(overhaul: bool, virulence: int = 1, mode: String = "classic") -> World:
	var d := data().duplicate(true)
	GameData.apply_overhaul(d, overhaul)
	var rd := GameData.apply_virulence(GameData.apply_mode(d, mode), virulence)
	var w := World.new(rd, 3)
	w.emit_events = false
	return w


func _net(w: World) -> Dictionary:
	return w.bal.safety_net


func test_off_without_the_overhaul() -> void:
	var w := _world(false)
	check(not bool(_net(w).enabled))
	w._hurt(w.p_max_hp * 5.0, "test")
	check_eq(w.state, "dead", "no net in other builds")
	check_eq(w.big_hits, 1, "but the sims still count the one-shot")


func test_a_healthy_bar_survives_one_huge_hit() -> void:
	var w := _world(true)
	var sn := _net(w)
	w._hurt(w.p_max_hp * 5.0, "test")
	check_eq(w.state, "playing")
	check(absf(w.p_hp - w.p_max_hp * float(sn.leave_frac)) < 0.01, "left at the floor: %s" % w.p_hp)
	check(w.p_iframes >= float(sn.iframes_s) - 0.001, "a moment of grace")
	check_eq(w.net_saves, 1)
	check(w.max_hit_frac >= 4.9, "the raw hit is recorded")
	# Not healthy any more: the next big hit kills.
	w.p_iframes = 0.0
	w._hurt(w.p_max_hp * 5.0, "test")
	check_eq(w.state, "dead", "only a healthy bar is protected")


func test_small_hits_are_untouched_above_the_low_band() -> void:
	var w := _world(true)
	var before := w.p_hp
	w._hurt(10.0, "test")
	var plain := _world(false)
	plain._hurt(10.0, "test")
	check(absf((before - w.p_hp) - (plain.p_max_hp - plain.p_hp)) < 0.01, "same damage as without the net")
	check_eq(w.net_saves, 0)


func test_the_last_sliver_is_tougher() -> void:
	var w := _world(true)
	var plain := _world(false)
	var sn := _net(w)
	for x in [w, plain]:
		x.p_hp = x.p_max_hp * 0.2
	w._hurt(5.0, "test")
	plain._hurt(5.0, "test")
	var lost := w.p_max_hp * 0.2 - w.p_hp
	var lost_plain := plain.p_max_hp * 0.2 - plain.p_hp
	check(absf(lost - lost_plain * float(sn.low_hp_mult)) < 0.01, "%s vs %s" % [lost, lost_plain])


func test_only_up_to_its_virulence() -> void:
	var w := _world(true, 2)
	w._hurt(w.p_max_hp * 5.0, "test")
	check_eq(w.state, "dead", "V2: no net")
	check_eq(w.net_saves, 0)
	check_eq(w.big_hits, 1)


func test_classic_levels_faster_early_and_the_same_late() -> void:
	var on := _world(true).bal
	var off := _world(false).bal
	var cum_on := 0.0
	var cum_off := 0.0
	for lv in range(1, 41):
		cum_on += Progression.xp_needed(on, lv)
		cum_off += Progression.xp_needed(off, lv)
		if lv == 10:
			check(cum_on < cum_off * 0.75, "level 10 is at least 25%% cheaper: %s vs %s" % [cum_on, cum_off])
	check(absf(cum_on - cum_off) / cum_off < 0.1, "level 40 within 10%%: %s vs %s" % [cum_on, cum_off])
	check_eq(_world(true, 1, "infection").bal.xp.linear, _world(false, 1, "infection").bal.xp.linear, "Infection's curve unchanged")
