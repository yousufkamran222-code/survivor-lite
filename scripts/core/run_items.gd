class_name RunItems
extends RefCounted
## What items do in a run (data/items.json): the two slots and the objects
## they put into the fight. World owns one of these and steps it (null = a
## run without items, which plays exactly as before); it never keeps a
## reference to the World. Main tells the save when an item is used or found,
## from the events.
##
## - Gumball: germs that touch it stick to it (they count as kills; their XP
##   stays inside until it pops). A dash kicks it across the floor.
## - Shaken Soda: you ride the can inside the screen, steering only.
## - Lucky Coin: heads, the germs in view become gold statues; tails, a
##   mini boss (The House) lands with a big chest.

const KINDS := ["gumball", "soda", "coin"]
const SRC := "items"  # damage and kills are credited to this

var defs := {}  # id -> its numbers
var cfg: Dictionary = {}
var slots: Array = []  # {"id": "" = empty, "n": how many are left, "free": the daily's own}
var cool := {}  # id -> seconds until the next one
var view_half := Vector2(360, 640)  # half of what the screen shows, in world px (Main)
var refill := ""  # the daily: this item comes back each time a boss falls
var found := 0
var uses := {}  # id -> times used this run
var rng := RandomNumberGenerator.new()  # its own dice: the run's other rolls never move

# Gumball
const BALL_DROP := 1
const BALL_SIT := 2
const BALL_ROLL := 3
var ball := 0  # 0 = none
var ball_pos := Vector2.ZERO
var ball_vel := Vector2.ZERO
var ball_t := 0.0  # time in this state
var ball_r := 0.0
var ball_spin := 0.0  # for the view
var ball_xp := 0.0
var stuck: Array = []  # {type, a, d, rad}: the germs in it, for the view
var held := {}  # uids eaten this step: World keeps their XP and splits out of the dish
var _ball_hits := {}  # uid -> next time it may hit an elite or a boss
var _kicked := false  # this dash has kicked already

# Shaken Soda
var ride_t := 0.0
var ride_dir := Vector2.RIGHT
var ride_at := Vector2.ZERO  # the middle of the screen while you ride (the camera holds here)
var bounces := 0
var _ride_hits := {}
var _spray_t := 0.0

# Lucky Coin
const COIN_FLIP := 1
const COIN_LAND := 2  # tails: the elite is on its way down
var coin := 0
var coin_t := 0.0
var coin_heads := false
var coin_at := Vector2.ZERO
var statue_t := 0.0
var statues := {}  # uid -> true
var hunters := {}  # uids of the elites that carry a big chest (The House)


## `have` = id -> how many you own (one of each when it isn't given).
func _init(items_cfg: Dictionary, bring: Array, seed_value: int, free: bool = false, have: Dictionary = {}) -> void:
	cfg = items_cfg
	for it in cfg.items:
		defs[str(it.id)] = it
	rng.seed = seed_value * 49979687 + 13
	for id in bring:
		slots.append({"id": str(id), "n": clampi(int(have.get(id, 1)), 1, int(cfg.max_uses)), "free": free})
	while slots.size() < int(cfg.slots) and not free:
		slots.append({"id": "", "n": 0, "free": false})
	if free and not bring.is_empty():
		refill = str(bring[0])


func riding() -> bool:
	return ride_t > 0.0


func has_empty() -> bool:
	return slots.any(func(s: Dictionary) -> bool: return s.id == "")


func slot_of(id: String) -> int:
	for k in slots.size():
		if slots[k].id == id:
			return k
	return -1


## Room for one more of this item: this run's uses and what's in the pocket
## never pass max_uses.
func room_for(id: String) -> bool:
	var k := slot_of(id)
	return int(uses.get(id, 0)) + (int(slots[k].n) if k >= 0 else 0) < int(cfg.max_uses) and (k >= 0 or has_empty())


## Can this slot be used now? One of each kind at a time, cooldown_s apart.
func ready(w: World, k: int) -> bool:
	if k < 0 or k >= slots.size() or slots[k].id == "" or w.state != "playing" or w.p_down > 0.0 or w._cure_t >= 0.0 or cool.has(slots[k].id):
		return false
	match str(slots[k].id):
		"gumball":
			return ball == 0
		"soda":
			return ride_t <= 0.0
		"coin":
			return coin == 0 and statue_t <= 0.0
	return true


func use(w: World, k: int) -> bool:
	if not ready(w, k):
		return false
	var id := str(slots[k].id)
	var free := bool(slots[k].free)
	slots[k].n = int(slots[k].n) - 1
	if slots[k].n <= 0:
		slots[k].id = ""
	cool[id] = float(cfg.cooldown_s)
	uses[id] = int(uses.get(id, 0)) + 1
	match id:
		"gumball":
			_drop_ball(w)
		"soda":
			_start_ride(w)
		"coin":
			coin = COIN_FLIP
			coin_t = 0.0
			coin_heads = rng.randf() < float(defs.coin.heads)
	w._emit({"type": "item_use", "id": id, "slot": k, "free": free, "pos": w.p_pos})
	return true


## An elite's chest: sometimes an item for a pocket with room ("" = not this time).
func find_in_chest() -> String:
	if refill != "" or found >= int(cfg.find_max) or not defs.keys().any(room_for) or rng.randf() >= float(cfg.find_chance):
		return ""
	var pool := defs.keys().filter(room_for)
	var id := str(pool[rng.randi() % pool.size()])
	_add(id)
	found += 1
	return id


func _add(id: String) -> void:
	var k := slot_of(id)
	if k < 0:
		k = slot_of("")
	slots[k].id = id
	slots[k].n = int(slots[k].n) + 1


## The daily: one more of its item when a boss falls.
func boss_down(w: World) -> void:
	if refill == "" or slots.is_empty() or int(slots[0].n) >= int(cfg.max_uses):
		return
	_add(refill)
	w._emit({"type": "item_back", "id": refill, "slot": 0})


func step(w: World, dt: float) -> void:
	held.clear()
	for id in cool.keys():
		cool[id] -= dt
		if cool[id] <= 0.0:
			cool.erase(id)
	if ball > 0:
		_step_ball(w, dt)
	if coin > 0:
		_step_coin(w, dt)
	if statue_t > 0.0:
		_step_statues(w, dt)


## A hit that keeps up with germ health; bosses and elites lose at most a
## share of their health to one.
func _hit(w: World, i: int, base: float, knock: Vector2, show: bool = true) -> void:
	var dmg := w._ability_power(base)
	if w._tbeh[w.e_type[i]] == World.BEH_BOSS:
		dmg = minf(dmg, w.e_maxhp[i] * float(cfg.boss_max))
	elif w.e_elite[i] == 1:
		dmg = minf(dmg, w.e_maxhp[i] * float(cfg.boss_max if hunters.has(w.e_uid[i]) else cfg.elite_max))
	var prev := w._src
	w._src = SRC
	w._damage(i, dmg, knock, show)
	w._src = prev


static func _tough(w: World, i: int) -> bool:
	return w.e_elite[i] == 1 or w._tbeh[w.e_type[i]] == World.BEH_BOSS


## The screen's walls around `mid`: a little inside the edges, lower at the
## top where the health panel sits.
func walls(mid: Vector2, pad: float) -> Rect2:
	var half := view_half - Vector2(pad, pad)
	return Rect2(mid - half + Vector2(0, 60), half * 2.0 - Vector2(0, 60))


## Turns `dir` back at a wall. Returns the wall's normal (ZERO = no hit).
static func _bounce(r: Rect2, at: Vector2, dir: Vector2) -> Vector2:
	if at.x < r.position.x and dir.x < 0.0:
		return Vector2.RIGHT
	if at.x > r.end.x and dir.x > 0.0:
		return Vector2.LEFT
	if at.y < r.position.y and dir.y < 0.0:
		return Vector2.DOWN
	if at.y > r.end.y and dir.y > 0.0:
		return Vector2.UP
	return Vector2.ZERO


# ---------------------------------------------------------------- Gumball

func _drop_ball(w: World) -> void:
	var g: Dictionary = defs.gumball
	var dir := w.p_facing if w.p_facing != Vector2.ZERO else Vector2.RIGHT
	ball = BALL_DROP
	ball_t = 0.0
	ball_pos = w._in_dish(w.p_pos + dir * float(g.ahead), float(g.radius))
	ball_vel = Vector2.ZERO
	ball_r = float(g.radius)
	ball_spin = 0.0
	ball_xp = 0.0
	stuck = []
	_ball_hits = {}
	_kicked = false


func _step_ball(w: World, dt: float) -> void:
	var g: Dictionary = defs.gumball
	ball_t += dt
	if ball == BALL_DROP:
		if ball_t < float(g.drop_s):
			return
		ball = BALL_SIT
		ball_t = 0.0
		w._emit({"type": "gum_land", "pos": ball_pos, "radius": ball_r})
	ball_r = float(g.radius) + float(g.grow) * sqrt(float(stuck.size()))
	# A dash (or the soda can) through it kicks it, again and again.
	var pushing := w.p_dash_t > 0.0 or ride_t > 0.0
	if not pushing:
		_kicked = false
	elif not _kicked and w.p_pos.distance_to(ball_pos) < ball_r + w.p_radius + 14.0:
		_kicked = true
		var dir := ride_dir if ride_t > 0.0 else w.p_dash_dir
		dir = (dir + (ball_pos - w.p_pos).normalized() * 0.5).normalized()  # off-centre kicks go a little sideways
		ball_vel = dir * float(g.kick_speed)
		ball = BALL_ROLL
		ball_t = 0.0
		w._emit({"type": "gum_kick", "pos": ball_pos, "dir": dir})
	if ball == BALL_ROLL:
		var k := clampf(ball_t / float(g.roll_s), 0.0, 1.0)
		var spd := float(g.kick_speed) * lerpf(1.0, float(g.slow_to), k)
		ball_vel = ball_vel.normalized() * spd
		ball_pos += ball_vel * dt
		ball_spin += signf(ball_vel.x if absf(ball_vel.x) > 1.0 else 1.0) * spd * dt / maxf(ball_r, 1.0)
		var n := _bounce(walls(w.p_pos, ball_r), ball_pos, ball_vel)
		if n != Vector2.ZERO:
			ball_vel = ball_vel.bounce(n)
			w._emit({"type": "gum_bounce", "pos": ball_pos - n * ball_r})
		if w.dish_r > 0.0:
			ball_pos = w._in_dish(ball_pos, ball_r)
	var max_r := float(g.stick_max_r)
	var lure := float(g.lure) if ball == BALL_SIT else 0.0
	for i: int in w.query(ball_pos, maxf(ball_r, lure)):
		if w.e_hp[i] <= 0.0 or w.e_uid[i] == w.rift_uid:
			continue
		var off := w.e_pos[i] - ball_pos
		var d := off.length()
		if d > ball_r + w.e_rad[i] * 0.6:
			if not _tough(w, i) and w._tbeh[w.e_type[i]] != World.BEH_SAC:
				w.e_pos[i] -= off / maxf(d, 1.0) * float(g.lure_pull) * dt  # it smells sweet
			continue
		if _tough(w, i) or w.e_rad[i] > max_r:
			if ball == BALL_ROLL and w.time >= float(_ball_hits.get(w.e_uid[i], 0.0)):
				_ball_hits[w.e_uid[i]] = w.time + float(g.hit_every_s)
				_hit(w, i, float(g.hit) + float(g.burst_per) * stuck.size(), (off / maxf(d, 1.0) + ball_vel.normalized()).normalized() * float(g.knock))
			continue
		if stuck.size() < int(g.max_stuck):
			_stick(w, i, off, d)
			if ball == BALL_SIT and stuck.size() == int(g.max_stuck):  # full: a few seconds left to kick it
				ball_t = maxf(ball_t, float(g.sit_s) - float(g.full_s))
				w._emit({"type": "gum_full", "pos": ball_pos})
	if (ball == BALL_ROLL and ball_t >= float(g.roll_s)) or (ball == BALL_SIT and ball_t >= float(g.sit_s)):
		_pop_ball(w)


func _stick(w: World, i: int, off: Vector2, d: float) -> void:
	stuck.append({"type": w.e_type[i], "a": off.angle() - ball_spin, "d": minf(d, ball_r) * 0.94, "rad": w.e_rad[i], "col": w.enemy_defs[w.e_type[i]].color})
	ball_xp += float(w.enemy_defs[w.e_type[i]].xp) if w.e_cb[i] & World.CB_FRAG == 0 else 0.0
	held[w.e_uid[i]] = true
	var prev := w._src
	w._src = SRC
	w._damage(i, 1.0e6, Vector2.ZERO, false, false)  # (>= 1e5: past shields and armour)
	w._src = prev
	w._emit({"type": "gum_stick", "pos": w.e_pos[i], "n": stuck.size()})


func _pop_ball(w: World) -> void:
	var g: Dictionary = defs.gumball
	var n := stuck.size()
	var reach := ball_r + float(g.burst_r)
	ball = 0
	for i: int in w.query(ball_pos, reach):
		if w.e_hp[i] > 0.0:
			_hit(w, i, float(g.burst) + float(g.burst_per) * n, (w.e_pos[i] - ball_pos).normalized() * float(g.knock))
	var drops := mini(n, int(g.gems))
	for k in drops:  # everything it held, thrown out and drawn to you
		w._drop_gem(ball_pos + Vector2.from_angle(TAU * k / drops) * rng.randf_range(20.0, ball_r + 40.0), ball_xp / drops)
		w.g_pull[w.g_pull.size() - 1] = 1
	w._emit({"type": "gum_pop", "pos": ball_pos, "radius": reach, "n": n, "stuck": stuck, "r": ball_r})
	stuck = []


# ------------------------------------------------------------ Shaken Soda

func _start_ride(w: World) -> void:
	ride_t = float(defs.soda.ride_s)
	ride_dir = w.p_move.normalized() if w.p_move.length_squared() > 0.01 else w.p_facing
	ride_at = w.p_pos
	bounces = 0
	_ride_hits = {}
	_spray_t = 0.0
	w.p_dash_t = 0.0


## Replaces your movement while you ride (World._update_player).
func ride(w: World, dt: float, move: Vector2) -> void:
	var s: Dictionary = defs.soda
	ride_t -= dt
	if move.length_squared() > 0.04:
		var turn := clampf(ride_dir.angle_to(move), -float(s.turn) * dt, float(s.turn) * dt)
		ride_dir = ride_dir.rotated(turn)
	w.p_vel = ride_dir * float(s.speed)
	w.p_pos += w.p_vel * dt
	w.p_facing = ride_dir
	w.p_iframes = maxf(w.p_iframes, float(s.grace_s) if ride_t <= 0.0 else 0.15)
	var box := walls(ride_at, w.p_radius + float(s.edge))
	var n := _bounce(box, w.p_pos, ride_dir)
	if n != Vector2.ZERO:
		w.p_pos = w.p_pos.clamp(box.position, box.end)
		_turn_back(w, n, true)
	if w.dish_r > 0.0:
		w.p_pos = w._in_dish(w.p_pos, w.p_radius)
	for i: int in w.query(w.p_pos, w.p_radius + float(s.hit_r)):
		if w.e_hp[i] <= 0.0 or w.time < float(_ride_hits.get(w.e_uid[i], 0.0)):
			continue
		_ride_hits[w.e_uid[i]] = w.time + float(s.hit_every_s)
		if w.e_phase[i] == 3 and w._tbeh[w.e_type[i]] == World.BEH_LEECH:
			w.e_phase[i] = 0  # nothing holds on at this speed
			w.e_timer[i] = 2.0
		var out := (w.e_pos[i] - w.p_pos).normalized()
		_hit(w, i, float(s.hit), (out + ride_dir * 0.8).normalized() * float(s.knock))
		if _tough(w, i) and w.e_hp[i] > 0.0 and ride_dir.dot(out) > 0.1:
			_turn_back(w, -out, false)
	_spray_t -= dt
	if _spray_t <= 0.0:
		_spray_t = float(s.spray_every_s)
		var tail := w.p_pos - ride_dir * (w.p_radius + float(s.spray_r))
		for i: int in w.query(tail, float(s.spray_r)):
			if w.e_hp[i] > 0.0:
				_hit(w, i, float(s.spray), (w.e_pos[i] - w.p_pos).normalized() * float(s.knock) * 0.4)
	if ride_t <= 0.0:
		ride_t = 0.0
		_blast(w, w.p_pos, float(s.end_r), float(s.end), float(s.knock) * 0.6)
		w._emit({"type": "soda_end", "pos": w.p_pos, "radius": float(s.end_r), "bounces": bounces})


func _turn_back(w: World, n: Vector2, wall: bool) -> void:
	var s: Dictionary = defs.soda
	ride_dir = ride_dir.bounce(n).normalized()
	bounces += 1
	_blast(w, w.p_pos, float(s.wall_r), float(s.wall), float(s.knock) * 0.6)
	w._emit({"type": "soda_bounce", "pos": w.p_pos - n * w.p_radius, "radius": float(s.wall_r), "wall": wall})


func _blast(w: World, at: Vector2, r: float, base: float, knock: float) -> void:
	for i: int in w.query(at, r):
		if w.e_hp[i] > 0.0:
			_hit(w, i, base, (w.e_pos[i] - at).normalized() * knock)


# ------------------------------------------------------------- Lucky Coin

func _step_coin(w: World, dt: float) -> void:
	var c: Dictionary = defs.coin
	coin_t += dt
	if coin == COIN_FLIP:
		if coin_t < float(c.flip_s):
			return
		if coin_heads:
			coin = 0
			_heads(w)
		else:
			coin = COIN_LAND
			coin_t = 0.0
			var a := rng.randf() * TAU
			coin_at = w._valid_spawn(w.p_pos + Vector2(cos(a), sin(a) * 0.75) * float(c.land_dist))
			w._emit({"type": "coin_tails", "pos": coin_at, "radius": float(c.land_r)})
	elif coin_t >= float(c.land_s):
		coin = 0
		_blast(w, coin_at, float(c.land_r), float(c.land_hit), 520.0)
		w._add_enemy(str(c.elite), coin_at, true)
		var i := w.e_pos.size() - 1
		w.e_spd[i] *= float(c.elite_speed)
		w.e_rad[i] *= float(c.elite_radius)
		w.e_hp[i] = maxf(w.e_hp[i] * float(c.elite_hp), w.player_dps_estimate() * float(c.elite_life_s))
		w.e_maxhp[i] = w.e_hp[i]
		w.start_rush(w.e_uid[i], c.rush)
		hunters[w.e_uid[i]] = true
		w._emit({"type": "coin_elite", "pos": coin_at, "radius": float(c.land_r)})


## Every ordinary germ on the screen is a gold statue now.
func _heads(w: World) -> void:
	statues = {}
	var box := Rect2(w.p_pos - view_half, view_half * 2.0).grow(20.0)
	for i in w.e_pos.size():
		if w.e_team[i] != 0 or w.e_hp[i] <= 0.0 or _tough(w, i) or w.e_uid[i] == w.rift_uid or not box.has_point(w.e_pos[i]):
			continue
		if w._tbeh[w.e_type[i]] == World.BEH_LEECH and w.e_phase[i] == 3:
			w.e_phase[i] = 0  # it lets go
		w.e_gild[i] = 1
		w.e_cb[i] &= ~World.CB_SHIELD
		w.e_hp[i] = minf(w.e_hp[i], 1.0)
		w.e_stun[i] = float(defs.coin.statue_s)
		w.e_knock[i] = Vector2.ZERO
		statues[w.e_uid[i]] = true
	statue_t = float(defs.coin.statue_s)
	w._emit({"type": "coin_heads", "pos": w.p_pos, "n": statues.size()})


func _step_statues(w: World, dt: float) -> void:
	statue_t -= dt
	if statue_t <= 0.0:
		statue_t = 0.0
		statues = {}
		return
	for i: int in w.query(w.p_pos, w.p_radius + 10.0):  # run through them
		if w.e_hp[i] > 0.0 and statues.has(w.e_uid[i]):
			var prev := w._src
			w._src = SRC
			w._damage(i, 1.0e6, (w.e_pos[i] - w.p_pos).normalized() * 200.0, false)
			w._src = prev


## A germ died: a statue pays more than an ordinary gilded germ.
func on_kill(w: World, uid: int) -> void:
	if statues.erase(uid):
		w.gilded_kills += int(defs.coin.statue_worth) - 1
