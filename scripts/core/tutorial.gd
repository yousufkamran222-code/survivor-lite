class_name Tutorial
extends RefCounted
## Scripted beats inside a real run (data/onboarding.json): the Patient Zero
## prologue and the first-run coaches of each mode. Pure logic owned by the
## World (World.start_tutorial): each beat runs its start actions, an optional
## repeating spawn, shows a prompt, and waits for one condition (counted from
## the beat's start) or max_s. Gameplay effects (spawns, fixed offers, XP
## boosts, a full Outbreak meter, the boss, the finale) happen here; Main and
## the HUD only read `prompt` (text, target, slowmo) to present it.

## Conditions read as an absolute value instead of "since the beat started".
const ABSOLUTE := ["on_pad", "streak", "time", "banked", "lunge"]
const FREEZE_MAX_S := 10.0  # a tap beat never holds the run longer than this (real seconds)
const GUARD_HP := 1.0e6
const IMPACT_LEAD_PX := 90.0
const GUARD_NEAR_PX := 250.0  # the guarded Lancer hurries until this close (its lunge range is 300)  # "DASH NOW" freezes when the lunging Lancer is this close

var beats: Array = []
var showcase := "bolt"  # the weapon this prologue evolves (rotates on replays)
var partner := "multishot"  # its evolution partner
var affix := "charge"  # the prologue elite's affix
var elite_type := "grunt"
var index := -1  # current beat
var t := 0.0  # time in the current beat
var done := false
var prompt := {}  # {id, text, target, slowmo}; empty = nothing to show
var boss_t0 := -1.0  # run time the boss appeared
var boss_s := 0.0  # seconds the boss took to kill (prologue score)
var guard_uid := -1  # a spawn with "guard": can't die until its beat lets it go (the dash Lancer)
var _guard_spd := -1.0
var meter_lock := -1  # the Surge meter can't fill from kills before this beat (its outbreak_full beat)
var _frozen := 0.0  # real seconds the run has stood still in this beat
var _base := {}
var _rep_t := 0.0
var _moved := 0.0
var _last := Vector2.INF


func _init(beat_list: Array, opts: Dictionary = {}) -> void:
	beats = beat_list
	showcase = str(opts.get("showcase", showcase))
	partner = str(opts.get("partner", partner))
	affix = str(opts.get("affix", affix))
	elite_type = str(opts.get("elite_type", elite_type))
	for k in beats.size():
		if beats[k].get("start", {}).get("outbreak_full", false):
			meter_lock = k
			break


func beat() -> Dictionary:
	return beats[index] if index >= 0 and index < beats.size() else {}


## One step (World.step calls it while playing).
func update(w: World, dt: float) -> void:
	if done:
		return
	_hold_guard(w)
	if _last != Vector2.INF:
		_moved += w.p_pos.distance_to(_last)
	_last = w.p_pos
	if index < 0:
		_start(w, 0)
		if done:
			return
	t += dt
	var b := beat()
	if w.boss_killed and boss_t0 >= 0.0 and boss_s <= 0.0:
		boss_s = w.time - boss_t0
	var rep: Dictionary = b.get("repeat", {})
	if not rep.is_empty():
		_rep_t += dt
		if _rep_t >= float(rep.every_s):
			_rep_t = 0.0
			_spawn(w, rep.get("spawn", []))
	var met := _met(w, b)
	var timeout := t >= float(b.get("max_s", INF)) or _frozen >= float(b.get("freeze_max_s", FREEZE_MAX_S))
	if (met and t >= float(b.get("min_s", 0.0))) or timeout:
		_finish(w, b)
		_start(w, index + 1)
		return
	# Text fades after show_s (if set); slow motion / the pause only while
	# waiting. A "pause" beat freezes the run pause_after_s in (the prompt
	# pops first), or a beat with pause_after_s alone freezes only if the
	# player still hasn't acted by then (a missed dash).
	prompt.text = str(b.get("text", "")) if t < float(b.get("show_s", INF)) else ""
	if bool(b.get("only_when_ready", false)) and not can_act(w, str(b.get("target", ""))):
		prompt.text = ""  # "tap UPGRADE" waits until there is a level to spend
	prompt.slowmo = bool(b.get("slowmo", false)) and not met
	prompt.pause = not met and ((b.has("pause_after_s") and t >= float(b.pause_after_s)) or (str(b.get("freeze_on", "")) == "impact" and _impact(w)))
	if prompt.pause and not can_act(w, str(b.get("target", ""))):
		prompt.pause = false  # the action isn't possible yet: let the run go on (no deadlock)
	if prompt.pause and b.has("pause_text"):
		prompt.text = str(b.pause_text)  # "DASH NOW!" exactly when the run freezes


## The beat's button can be used right now. A tap beat only freezes the run
## while it can: a recharging dash, a meter in its frenzy or no banked level
## needs the run to keep going, or the game locks (B-010: Q pressed just
## before the IMMUNE SURGE beat froze the prologue for good).
func can_act(w: World, target: String) -> bool:
	if w.p_down > 0.0:
		return false
	match target:
		"dash":
			return w.p_dash_charges > 0
		"outbreak":
			return w.outbreak_ready()
		"upgrade":
			return w.pending_levelups > 0
	return true


## The run should crawl right now (a beat waits for the player to act).
func slowmo() -> bool:
	return not done and bool(prompt.get("slowmo", false))


## The run should stand still right now: a button-tap beat (UPGRADE,
## OUTBREAK, orders) waits for the tap. Main then only calls poll().
func paused() -> bool:
	return not done and bool(prompt.get("pause", false))


## While paused the World doesn't step; this checks the beat's condition
## (the tap happened outside step) and moves on. `real_dt` (wall-clock time
## frozen) lets a freeze end on its own after FREEZE_MAX_S: the beat moves on
## as if it timed out, so nothing can hold a player who doesn't find the button.
func poll(w: World, real_dt: float = 0.0) -> void:
	_frozen += real_dt
	update(w, 0.0)


## The Surge meter waits for its beat (a horde used to fill it early, B-010).
func meter_locked() -> bool:
	return not done and meter_lock >= 0 and index < meter_lock


## The guarded enemy's index (the dash Lancer), or -1.
func guard_index(w: World) -> int:
	if guard_uid < 0:
		return -1
	for i in w.e_uid.size():
		if w.e_uid[i] == guard_uid:
			return i
	return -1


## The guarded enemy can't die (auto-fire used to pop the Lancer before it lunged).
func _hold_guard(w: World) -> void:
	var i := guard_index(w)
	if i >= 0:
		w.e_hp[i] = GUARD_HP
		# It keeps up with you until it's in range to wind up, so the dash
		# moment comes even if you run (a fleeing player never saw a lunge).
		if _guard_spd < 0.0:
			_guard_spd = w.e_spd[i]
		var far := w.e_phase[i] == 0 and w.e_pos[i].distance_to(w.p_pos) > GUARD_NEAR_PX
		w.e_spd[i] = maxf(_guard_spd, float(w.bal.player.speed) * 1.25) if far else _guard_spd
	elif guard_uid >= 0:
		guard_uid = -1  # gone some other way (cleared)


## The guarded Lancer is mid-lunge and about to hit you: the moment to dash.
func _impact(w: World) -> bool:
	var i := guard_index(w)
	if i < 0 or w.e_phase[i] != 2:
		return false
	var to := w.p_pos - w.e_pos[i]
	var along := to.dot(w.e_dir[i])
	var reach := w.p_radius + w.enemy_radius(i) + 12.0
	return along > 0.0 and along < reach + IMPACT_LEAD_PX and absf(to.cross(w.e_dir[i])) < reach


func counters(w: World) -> Dictionary:
	return {
		"moved": _moved, "kills": w.kills, "picks": w.picks, "dashes": w.dashes, "chests": w.chests_opened,
		"evolved": w.evolved.size(), "streak": w.streak, "outbreaks": w.outbreaks, "boss_killed": 1 if w.boss_killed else 0,
		"claims": w.claims, "conversions": w.conversions, "orders": w.order_changes,
		"on_pad": 1 if w.def_on and w.empty_pad_under_player() >= 0 else 0, "towers": w.towers_built, "time": t,
		"banked": w.pending_levelups, "lunge": 1 if w.lancer_lunging() else 0,
	}


func _met(w: World, b: Dictionary) -> bool:
	var until: Dictionary = b.get("until", {})
	if until.is_empty():
		return false
	var c := counters(w)
	for k in until:
		var v := float(c.get(k, 0.0))
		if not ABSOLUTE.has(k):
			v -= float(_base.get(k, 0.0))
		if v < float(until[k]):
			return false
	return true


func _start(w: World, k: int) -> void:
	index = k
	t = 0.0
	_rep_t = 0.0
	_frozen = 0.0
	if k >= beats.size():
		done = true
		prompt = {}
		w.director.script_mult = 1.0
		return
	var b := beat()
	_base = counters(w)
	var s: Dictionary = b.get("start", {})
	if s.has("ambient"):
		w.director.script_mult = float(s.ambient)
	if s.has("xp_mult"):
		w.tut_xp_mult = float(s.xp_mult)
	if s.has("offers"):
		w.forced_offers = []
		for row in s.offers:
			w.forced_offers.append(_resolve(row))
	_spawn(w, s.get("spawn", []))
	if s.has("grant_levels"):
		while w.pending_levelups < int(s.grant_levels):
			w.grant_level()
	if s.get("elite", false):
		w._add_enemy(elite_type, w._valid_spawn(_ahead(w, float(s.get("elite_dist", 480.0)))), true)
		var last := w.e_pos.size() - 1
		var a := World.AFFIX_IDS.find(affix)
		if a > 0:
			w.e_affix[last] = a
		if float(s.get("elite_life_s", 0.0)) > 0.0:  # a tutorial elite: a short, readable fight
			var hp := maxf(30.0, w.player_dps_estimate() * float(s.elite_life_s))
			w.e_hp[last] = hp
			w.e_maxhp[last] = hp
		w._emit({"type": "elite_spawn", "id": elite_type, "affix": affix})
	if s.get("boss", false):
		w._add_enemy("boss", w._valid_spawn(_ahead(w, 520.0)))
		boss_t0 = w.time
		w._emit({"type": "boss_spawn"})
	if s.get("outbreak_full", false) and w.bal.get("outbreak", {}).get("enabled", false):
		if w.outbreak_t > 0.0:
			_base["outbreaks"] = w.outbreaks - 1  # already fired it (meter filled early): counts
		else:
			w.outbreak = 1.0
			w._emit({"type": "outbreak_ready"})
	if s.get("clear", false):
		for i in w.e_pos.size():
			if w.e_team[i] == 0:
				w._damage(i, 1.0e6, Vector2.ZERO, false)
		w._process_dead()
	# crazygamesv2 V8: the opening in short stages ("STAGE 1: FIRST CONTACT",
	# then "STAGE 1 CLEAR!"); Main/HUD present them.
	if s.has("stage"):
		w._emit({"type": "stage_start", "n": int(s.stage), "name": str(s.get("stage_name", ""))})
	if s.has("stage_clear"):
		w._emit({"type": "stage_clear", "n": int(s.stage_clear), "of": int(s.get("stages", 3))})
	prompt = {"id": str(b.id), "index": k, "text": str(b.get("text", "")), "target": str(b.get("target", "none")), "slowmo": bool(b.get("slowmo", false)), "pause": false}
	if b.has("slowmo_scale"):
		prompt.slowmo_scale = float(b.slowmo_scale)
	w._emit({"type": "coach", "id": str(b.id), "text": prompt.text, "target": prompt.target})


func _finish(w: World, b: Dictionary) -> void:
	var d: Dictionary = b.get("done", {})
	var g := guard_index(w)
	if d.get("pop_guard", false) and g >= 0:
		guard_uid = -1
		w._damage(g, GUARD_HP * 10.0, w.e_dir[g] * 200.0, false)  # the dash pops it
		w._process_dead()
	if d.get("bomb", false):
		w._apply_pickup("bomb", w.p_pos)
	if d.get("win", false):
		w.state = "won"
		w._emit({"type": "victory"})


## Offer tokens: "showcase" / "partner" become this prologue's weapon and its
## evolution partner; duplicates are swapped for another starter card.
func _resolve(row: Array) -> Array:
	var out := []
	var spare := ["orbit", "nova", "chain", "might", "swift", "haste"]
	for id in row:
		var real := showcase if id == "showcase" else (partner if id == "partner" else str(id))
		if real == "" or out.has(real):  # no partner (overhaul) or a duplicate
			for s in spare:
				if not out.has(s) and not row.has(s):
					real = s
					break
		out.append(real)
	return out


## A tougher spawn (hp_mult): the tutorial Lancer must live long enough to
## lunge instead of melting to auto-fire on the way in.
func _tough(w: World, mult: float) -> void:
	if mult == 1.0:
		return
	var last := w.e_pos.size() - 1
	w.e_hp[last] *= mult
	w.e_maxhp[last] *= mult


func _ahead(w: World, dist: float) -> Vector2:
	var dir := w.p_move.normalized() if w.p_move.length_squared() > 0.01 else w.p_facing.normalized()
	return w.p_pos + dir * dist


func _spawn(w: World, list: Array) -> void:
	for sp in list:
		var n := int(sp.get("n", 1))
		var dist := float(sp.get("dist", 420.0))
		match str(sp.get("pattern", "cluster")):
			"front":
				var dir := (_ahead(w, 1.0) - w.p_pos).normalized()
				var perp := dir.orthogonal()
				for k in n:
					w._add_enemy(sp.id, w._valid_spawn(w.p_pos + dir * dist + perp * (k - (n - 1) / 2.0) * 46.0))
					_tough(w, float(sp.get("hp_mult", 1.0)))
					if sp.get("guard", false):
						guard_uid = w.e_uid[w.e_uid.size() - 1]
			"ring":
				var a0 := w.rng.randf() * TAU
				for k in n:
					var a := a0 + TAU * k / n
					w._add_enemy(sp.id, w._valid_spawn(w.p_pos + Vector2(cos(a), sin(a)) * dist))
			_:
				var a := w.rng.randf() * TAU
				var c := w.p_pos + Vector2(cos(a), sin(a)) * dist
				for k in n:
					w._add_enemy(sp.id, w._valid_spawn(c + Vector2(w.rng.randf_range(-40, 40), w.rng.randf_range(-40, 40))))
