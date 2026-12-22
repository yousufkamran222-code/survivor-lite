extends TestCase
## W1 automatic quality (AutoQuality): steps down when frames stay over
## budget, back up after a long stretch of headroom, ignores hitches.


func _cfg() -> Dictionary:
	return data().balance.perf.auto_quality


func _run(q: AutoQuality, ms: float, seconds: float, target: float = 1000.0 / 60.0) -> int:
	var changes := 0
	var n := int(seconds * 1000.0 / ms)
	for i in n:
		if q.feed(ms, target):
			changes += 1
	return changes


func test_tier_zero_is_the_full_look() -> void:
	var q := AutoQuality.new(_cfg())
	check(q.knobs().is_empty(), "tier 0 has no knobs: today's look and sound")
	check(q.tiers().size() >= 2)


func test_steady_60_never_drops() -> void:
	var q := AutoQuality.new(_cfg())
	_run(q, 16.7, 60.0)
	check_eq(q.tier, 0)
	_run(q, 18.0, 60.0)  # a little over, within the margin
	check_eq(q.tier, 0)


func test_slow_frames_step_down_one_tier_at_a_time() -> void:
	var q := AutoQuality.new(_cfg())
	_run(q, 30.0, float(_cfg().down_s) * 0.5)
	check_eq(q.tier, 0, "not before down_s")
	_run(q, 30.0, float(_cfg().down_s) * 1.5)
	check_eq(q.tier, 1, "one step")
	_run(q, 30.0, 30.0)
	check_eq(q.tier, q.tiers().size() - 1, "bottoms out at the last tier")
	var k := q.knobs()
	check(float(k.get("fx", 1.0)) < 1.0 and float(k.get("bolt_tail", 1.0)) < 1.0, "lower tiers trim effects")


func test_headroom_steps_back_up() -> void:
	var q := AutoQuality.new(_cfg())
	_run(q, 30.0, 10.0)
	var low := q.tier
	check(low > 0)
	_run(q, 10.0, float(_cfg().up_s) * 0.5)
	check_eq(q.tier, low, "not before up_s")
	_run(q, 10.0, float(_cfg().up_s) * 1.2)
	check_eq(q.tier, low - 1, "one step up")


func test_recovers_on_a_screen_synced_browser() -> void:
	var q := AutoQuality.new(_cfg())
	_run(q, 30.0, float(_cfg().down_s) * 1.5)
	check_eq(q.tier, 1)
	_run(q, 16.7, float(_cfg().up_s) * 1.5)  # never faster than the screen
	check_eq(q.tier, 0, "a steady 60 is headroom enough")


func test_a_step_up_that_does_not_hold_is_not_retried() -> void:
	var q := AutoQuality.new(_cfg())
	_run(q, 30.0, float(_cfg().down_s) * 1.5)
	_run(q, 16.7, float(_cfg().up_s) * 1.2)
	check_eq(q.tier, 0)
	_run(q, 30.0, float(_cfg().down_s) * 1.5)
	check_eq(q.tier, 1)
	_run(q, 16.7, float(_cfg().up_s) * 3.0)
	check_eq(q.tier, 1, "no ping-pong within a run")
	q.reset()
	check_eq(q.tier, 0, "a new run starts over")


func test_hitches_and_background_tabs_are_ignored() -> void:
	var q := AutoQuality.new(_cfg())
	for i in 200:
		q.feed(500.0, 1000.0 / 60.0)  # a tab in the background
	check_eq(q.tier, 0)


func test_disabled_does_nothing() -> void:
	var c := _cfg().duplicate(true)
	c.enabled = false
	var q := AutoQuality.new(c)
	_run(q, 40.0, 30.0)
	check_eq(q.tier, 0)


## W8: the web build's sound budget: the frequent sounds share one gap, so a
## burst of hits and pickups in the same moment starts one sound, not several.
func test_sound_budget_shares_one_gap() -> void:
	var sfx: Node = Engine.get_main_loop().root.get_node_or_null("Sfx")
	if sfx == null:
		return  # no autoloads in this runner
	var web: Dictionary = data().balance.web.sfx
	sfx.configure(web)
	sfx._last.clear()
	sfx._budget_last = -100000
	var p0: int = sfx.plays
	sfx.play("hit")
	sfx.play("pickup")
	sfx.play("storm")
	check_eq(sfx.plays - p0, 1, "one start for three frequent sounds at once")
	sfx.play("boss")
	check_eq(sfx.plays - p0, 2, "rare sounds are never budgeted")
	sfx.configure({})
	check_eq(sfx.base_budget_ms, 0, "native: no shared gap")
	check_eq(sfx.gap_mult, 1.0, "native: today's per-sound gaps")
