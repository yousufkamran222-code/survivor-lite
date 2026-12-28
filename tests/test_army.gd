extends TestCase
## The Army (prototype, balance.army): recording a run, storing it, and its
## cell fighting in a later one. Also upgrades.max_evolutions.

const DT := 1.0 / 30.0


func _world(seed_value: int, cells: Array = []) -> World:
	var w := World.new(GameData.apply_mode(data(), "classic"), seed_value)
	w.emit_events = false
	if not cells.is_empty():
		w.set_army(Army.squad(cells, cells.size()), data().balance.army)
	return w


func _drive(w: World, secs: float, rec: Army = null, god: bool = true) -> void:
	w.cheat_god = god
	var t1 := w.time + secs
	while w.time < t1 and w.state in ["playing", "levelup", "chest"]:
		if w.pending_levelups > 0 and w.state == "playing":
			w.open_banked()
		if w.state == "levelup":
			w.choose_upgrade(w.offers[0])
			continue
		if w.state == "chest":
			w.close_chest()
			continue
		w.step(DT, Vector2.from_angle(w.time * 0.9))
		if rec != null:
			rec.rec_step(w)


func _cell(weapon: String, end: float, won: bool = false, lv: int = 3, evo: float = -1.0) -> Dictionary:
	var raw := PackedByteArray()
	for k in int(end / Army.STEP_S) + 1:
		raw.append(128 + int(20.0 * cos(k * 0.4)))
		raw.append(128 + int(20.0 * sin(k * 0.4)))
	return {"v": Army.VERSION, "stage": 0, "won": won, "end": end, "path": Marshalls.raw_to_base64(raw), "shape": "", "skin": {},
		"weapons": {weapon: {"lv": [[0.0, 1], [5.0, lv]], "evo": evo, "dmg": 100.0}}}


func test_off_by_default() -> void:
	check(not bool(data().balance.army.enabled), "the prototype ships off")
	check_eq(int(data().balance.upgrades.get("max_evolutions", 0)), 0, "no evolution limit by default")


func test_recording_follows_the_run_and_survives_the_save() -> void:
	var w := _world(3)
	var rec := Army.new()
	var start := w.p_pos
	_drive(w, 40.0, rec)
	var cell := rec.finish(w, false, {"shape": "visor", "skin": {"body": "#ffffff"}})
	var back: Dictionary = JSON.parse_string(JSON.stringify(cell))
	check(Army.valid(back), "still valid after JSON")
	check(JSON.stringify(cell).length() < 4000, "small enough for the save (%d)" % JSON.stringify(cell).length())
	var pts := Army.path(back)
	check(absf(pts.size() - 40.0 / Army.STEP_S) <= 2.0, "one point per step")
	check((start + pts[-1]).distance_to(w.p_pos) < 120.0, "the path ends where the run did")
	check_eq(int(back.weapons.bolt.lv[-1][1]), int(w.owned.bolt), "last weapon level")
	var s := {}
	check(Army.store(s, back, data().balance.army), "stored")
	cell.end = 10.0
	check(not Army.store(s, cell, data().balance.army), "a very short run leaves nothing")
	for k in 9:
		Army.store(s, back, data().balance.army)
	check_eq(Army.cells(s).size(), int(data().balance.army.keep), "only the last few are kept")


func test_damaged_saves_are_skipped() -> void:
	check_eq(Army.cells({"army_cells": "x"}).size(), 0)
	check_eq(Army.cells({"army_cells": [1, {}, {"v": 99}, {"v": 1, "end": 60, "path": "AAAA", "weapons": {"bolt": 3}}]}).size(), 0)
	var w := _world(1)
	w.set_army([{"cell": _cell("nope", 60.0), "weapon": "nope"}], data().balance.army)
	check_eq(w.army.size(), 0, "a weapon this build doesn't have")


func test_squad_brings_different_weapons() -> void:
	var a := _cell("bolt", 60.0)
	a.weapons["nova"] = {"lv": [[0.0, 1]], "evo": -1.0, "dmg": 50.0}
	var sq := Army.squad([a, a, a], 3)
	check_eq(sq.map(func(s: Dictionary) -> String: return s.weapon), ["bolt", "nova", "bolt"])
	sq = Army.squad([a, _cell("bolt", 60.0)], 2, "bolt")
	check_eq(sq.map(func(s: Dictionary) -> String: return s.weapon), ["nova", "bolt"], "not the weapon you start with, unless it's all it had")


## Every weapon works from an Army cell, counts as the Army's, and leaves the
## player's own weapon state alone.
func test_every_weapon_fights() -> void:
	for u in data().upgrades:
		if u.type != "weapon":
			continue
		for evo in [-1.0, 0.0]:
			var w := _world(11, [_cell(u.id, 60.0, false, Upgrades.max_level(u), evo)])
			w.cooldowns["bolt"] = 1.0e9  # the player's own bolt never fires
			_drive(w, 30.0)
			check(float(w.damage_by.get("army", 0.0)) > 0.0, "%s (evo %s) hurts germs" % [u.id, evo])
			check_eq(float(w.damage_by.get(u.id, 0.0)) if u.id == "bolt" else 0.0, 0.0, "%s counts as the Army's" % u.id)
			check(not w._army_on and w.evolved.is_empty(), "%s: state handed back" % u.id)
			check(w.army[0].pos.distance_to(w.p_pos) < 420.0, "%s stays with you" % u.id)


func test_a_cell_falls_when_its_run_ended_and_a_winner_stays() -> void:
	var w := _world(5, [_cell("bolt", 20.0), _cell("nova", 20.0, true)])
	_drive(w, 19.0)
	check(w.army[0].alive and w.army[1].alive, "both fight")
	w.emit_events = true
	_drive(w, 2.0)
	check(not w.army[0].alive, "died at 20 s in its run, dies at 20 s here")
	check(w.army[1].alive, "a winner starts over")
	check(w.events.any(func(e: Dictionary) -> bool: return e.type == "army_fall"), "and it shows")


func test_the_army_is_deterministic_and_absent_by_default() -> void:
	var a := _world(9, [_cell("bolt", 60.0)])
	var b := _world(9, [_cell("bolt", 60.0)])
	_drive(a, 30.0)
	_drive(b, 30.0)
	check_eq(a.kills, b.kills)
	check_eq(a.p_pos, b.p_pos)
	check(a.army[0].pos.distance_to(a.p_pos) >= 79.0, "never hidden under you")
	var c := _world(9)
	_drive(c, 30.0)
	check_eq(c.army_kills, 0)
	check(not c.damage_by.has("army"), "no Army, no Army damage")


func test_boss_health_counts_the_army() -> void:
	var w := _world(4, [_cell("bolt", 60.0)])
	var alone := w.player_dps_estimate()  # before its first step: no script error
	_drive(w, 1.0)
	check(w.player_dps_estimate() > alone, "elites and bosses get health for the Army too")


func test_evolution_limit() -> void:
	var w := _world(2)
	for id in ["bolt", "nova", "orbit"]:
		w.owned[id] = Upgrades.max_level(w.upgrade_defs[id])
	for id in ["multishot", "vitality", "regen"]:
		w.owned[id] = 1
	w._recompute_stats()
	check_eq(w.ready_evolutions().size(), 3)
	w.bal.upgrades["max_evolutions"] = 1
	w._chest_reward()
	check_eq(w.evolved.size(), 1)
	check_eq(w.ready_evolutions().size(), 0, "one a run: the rest never get ready")
	w._chest_reward()
	check_eq(w.evolved.size(), 1)
