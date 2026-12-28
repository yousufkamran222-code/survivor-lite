class_name SpawnDirector
extends RefCounted
## Decides what spawns when. A spawn budget accrues along waves.budget_curve and
## is spent on enemies from the pool (each has a cost). Scripted events (rings,
## boss) fire once at fixed times. Respects the on-screen cap (waves.max_alive).

var waves: Dictionary
var enemies: Dictionary  # id -> def
var rng: RandomNumberGenerator
var budget := 0.0
var _done_events := {}
var _next_pick: Dictionary = {}
var _next_elite_t := INF
## Extra pressure from outside (e.g. territory): multiplies the spawn budget.
var budget_mult := 1.0
## Lulls and surges (waves.lulls, set by World each step).
var lull_mult := 1.0
## Tutorial beats (World.tut) dial the ambient spawning up or down.
var script_mult := 1.0
## Campaign: while a stage boss lives, no timed elites (World sets it).
var no_elites := false


func _init(waves_data: Dictionary, enemies_by_id: Dictionary, random: RandomNumberGenerator) -> void:
	waves = waves_data
	enemies = enemies_by_id
	rng = random
	if waves.has("elites"):
		_next_elite_t = float(waves.elites.first_s)


func budget_rate(t: float) -> float:
	var curve: Array = waves.budget_curve
	if t <= float(curve[0][0]):
		return float(curve[0][1])
	for i in range(1, curve.size()):
		var t1 := float(curve[i][0])
		if t <= t1:
			var t0 := float(curve[i - 1][0])
			var f := (t - t0) / maxf(t1 - t0, 0.001)
			return lerpf(float(curve[i - 1][1]), float(curve[i][1]), f)
	return float(curve[-1][1])


func pool_at(t: float) -> Array:
	var out := []
	for p in waves.pool:
		if t >= float(p.from) and t < float(p.until):
			out.append(p)
	return out


func hp_mult(t: float) -> float:
	return 1.0 + float(waves.hp_growth_per_min) * t / 60.0


## Enemy contact and shot damage scale up over the run too.
func damage_mult(t: float) -> float:
	return 1.0 + float(waves.get("damage_growth_per_min", 0.0)) * t / 60.0


## Marks the first scripted event for `enemy` that hasn't fired as done (the
## Disinfection objective calls the Mother Cell early). False if none was left.
func skip_event(enemy: String) -> bool:
	for i in waves.events.size():
		if not _done_events.has(i) and str(waves.events[i].enemy) == enemy:
			_done_events[i] = true
			return true
	return false


## Returns spawn orders: [{id, count, pattern, elite?}] for this tick.
func update(dt: float, t: float, alive: int) -> Array:
	var out := []
	# Final minute: elites come twice as often (waves.elites.final_*).
	var final_from := float(waves.get("elites", {}).get("final_from_s", INF))
	if t >= final_from:
		_next_elite_t = minf(_next_elite_t, t + float(waves.elites.final_every_s))
	if no_elites and t >= _next_elite_t:
		_next_elite_t = t + float(waves.elites.every_s)  # held off until the boss fight ends
	if t >= _next_elite_t:
		_next_elite_t += float(waves.elites.final_every_s if t >= final_from else waves.elites.every_s)
		var choices := []
		for p in pool_at(t):
			if waves.elites.types.has(p.enemy):
				choices.append(p.enemy)
		if not choices.is_empty():
			out.append({"id": choices[rng.randi() % choices.size()], "count": 1, "pattern": "single", "elite": true})
	for i in waves.events.size():
		var ev: Dictionary = waves.events[i]
		if not _done_events.has(i) and t >= float(ev.t):
			_done_events[i] = true
			out.append({"id": ev.enemy, "count": int(ev.count), "pattern": ev.get("pattern", "ring"), "radius": float(ev.get("radius", 0.0))})
	budget = minf(budget + budget_rate(t) * budget_mult * lull_mult * script_mult * dt, float(waves.max_budget_bank))
	_spend(pool_at(t), alive, out)
	_fill_crowd(dt, t, alive, out)
	_timed(t, out)
	return out


var _timed_next := {}  # enemy -> when the next one comes


## Germs on their own clock (waves.timed [{enemy, from, every_s}], campaign
## only): one at a time, on top of the budget, and none during the boss fight.
func _timed(t: float, out: Array) -> void:
	for p in waves.get("timed", []):
		if t >= float(_timed_next.get(p.enemy, p.from)):
			_timed_next[p.enemy] = t + float(p.every_s) * rng.randf_range(0.8, 1.2)
			if not no_elites:
				out.append({"id": p.enemy, "count": 1, "pattern": "single"})


var _crowd_t := 0.0
var crowd_count := Callable()  # World: germs around the player (stragglers far off screen fill nothing)


## The smallest crowd a moment should have (waves.crowd: curve [[t, germs]]),
## so clearing the screen never leaves it empty: while fewer germs are alive,
## a small group of cheap ones joins every `every_s`, whatever the budget says.
## Off without `waves.crowd` (no RNG draws: other builds stay byte-identical),
## and while a stage boss lives.
func _fill_crowd(dt: float, t: float, alive: int, out: Array) -> void:
	var c: Dictionary = waves.get("crowd", {})
	if c.is_empty() or no_elites:
		return
	_crowd_t += dt
	if _crowd_t < float(c.get("every_s", 0.5)):
		return
	_crowd_t = 0.0
	var ordered := 0
	for o in out:
		ordered += int(o.count)
	var want := crowd_floor(t) * minf(lull_mult, 1.0) * script_mult * minf(budget_mult, 1.0)
	var near: int = crowd_count.call() if crowd_count.is_valid() else alive
	var miss := mini(ceili(want) - near - ordered, int(waves.max_alive) - alive - ordered)
	if miss <= 0:
		return
	var types: Array = c.types
	out.append({"id": types[rng.randi() % types.size()], "count": mini(miss, int(c.get("group", 6))), "pattern": "cluster"})


func crowd_floor(t: float) -> float:
	var curve: Array = waves.get("crowd", {}).get("curve", [])
	if curve.is_empty():
		return 0.0
	for i in range(1, curve.size()):
		if t <= float(curve[i][0]):
			return remap(maxf(t, float(curve[0][0])), float(curve[i - 1][0]), float(curve[i][0]), float(curve[i - 1][1]), float(curve[i][1]))
	return float(curve[-1][1])


# ------------------------------------------------- Nucleus mode: wave table

var _wave: Dictionary = {}
var _wave_pool: Array = []
var _wave_left := 0.0  # budget still to release this wave


## Starts a wave from waves.defense.waves: its budget is released evenly over
## its duration and spent on its enemies (weights and groups from waves.pool).
func start_wave(def: Dictionary) -> void:
	_wave = def
	_wave_left = float(def.budget)
	budget = 0.0
	_next_pick = {}
	_wave_pool = []
	for p in waves.pool:
		if def.enemies.has(p.enemy):
			_wave_pool.append(p)


## Spawn orders for this tick of the current wave.
func update_wave(dt: float, alive: int) -> Array:
	var out := []
	if _wave.is_empty():
		return out
	var rel := minf(_wave_left, float(_wave.budget) / maxf(float(_wave.duration), 0.1) * dt)
	_wave_left -= rel
	budget += rel
	_spend(_wave_pool, alive, out)
	return out


## True once the wave's budget is released and nothing more can be bought.
func wave_spawned() -> bool:
	if _wave_left > 0.0:
		return false
	# Spending waits for the enemy it already picked; if the leftover can't
	# pay for that one, the wave is done (else it would wait forever).
	if not _next_pick.is_empty():
		return float(enemies[_next_pick.enemy].cost) * int(_next_pick.get("group", 1)) > budget
	for p in _wave_pool:
		if float(enemies[p.enemy].cost) * int(p.get("group", 1)) <= budget:
			return false
	return true


func _spend(pool: Array, alive: int, out: Array) -> void:
	var cap := int(waves.max_alive)
	if pool.is_empty():
		return
	var guard := 0
	while alive < cap and guard < 64:
		guard += 1
		if _next_pick.is_empty() or not pool.has(_next_pick):
			_next_pick = _weighted(pool)
		var n := int(_next_pick.get("group", 1))
		var cost := float(enemies[_next_pick.enemy].cost) * n
		if cost > budget:
			break
		budget -= cost
		out.append({"id": _next_pick.enemy, "count": n, "pattern": "cluster"})
		alive += n
		_next_pick = {}


func _weighted(pool: Array) -> Dictionary:
	var total := 0.0
	for p in pool:
		total += float(p.weight)
	var r := rng.randf() * total
	for p in pool:
		r -= float(p.weight)
		if r <= 0.0:
			return p
	return pool[-1]
