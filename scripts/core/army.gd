class_name Army
extends RefCounted
## The Army (prototype, 2026-12-28; balance.army, off by default): a finished
## run leaves a cell behind, and it fights in your next runs. One Army object
## records a run (`rec_step`, `finish`); a finished run is a small Dictionary
## (a "cell", about 3 KB in the save) that World.set_army() plays back.
##
## What comes back is how you moved, not where: the arena has no walls, so two
## runs drift far apart and a cell on its exact old path would fight off screen.
## `offsets` keeps your old dodges and dashes and drops the slow drift, and
## World adds them to a spot beside you.
##
## Cell: {v, stage, won, end (s), path (base64), shape, skin, weapons: {id:
## {lv: [[t, level], ...], evo: t or -1, dmg}}}. Pure logic, no Nodes.

const VERSION := 1
const STEP_S := 0.25  # one path sample
const UNIT := 2.0  # px per path unit: a sample holds -127..127 units a side

var stage := -1
var _t_next := 0.0
var _last := Vector2.ZERO  # where the packed path has got to (rounding never adds up)
var _path := PackedByteArray()
var _weapons := {}


# ------------------------------------------------------------- recording

## Call after every world step.
func rec_step(w: World) -> void:
	if _path.is_empty():
		_last = w.p_pos
		_path.append_array([128, 128])
	while w.time >= _t_next + STEP_S:
		_t_next += STEP_S
		var d := ((w.p_pos - _last) / UNIT).round().clamp(Vector2(-127, -127), Vector2(127, 127))
		_last += d * UNIT
		_path.append(int(d.x) + 128)
		_path.append(int(d.y) + 128)
	for id in w.wstats:
		var row: Dictionary = _weapons.get_or_add(id, {"lv": [], "evo": -1.0, "dmg": 0.0})
		var lv := int(w.owned.get(id, 0))
		if row.lv.is_empty() or int(row.lv[-1][1]) != lv:
			row.lv.append([snappedf(w.time, 0.1), lv])
		if float(row.evo) < 0.0 and w.evolved.has(id):
			row.evo = snappedf(w.time, 0.1)


## The finished run as a cell. `look` = Cosmetics.look (what it wore).
func finish(w: World, won: bool, look: Dictionary = {}) -> Dictionary:
	for id in _weapons:
		_weapons[id].dmg = roundf(float(w.damage_by.get(id, 0.0)))
	return {"v": VERSION, "stage": stage, "won": won, "end": snappedf(w.time, 0.1), "path": Marshalls.raw_to_base64(_path),
		"weapons": _weapons.duplicate(true), "shape": str(look.get("shape", "")), "skin": look.get("skin", {}).duplicate(true)}


# -------------------------------------------------------------- the squad

## Saved cells that can be played (older formats and damaged saves are skipped).
static func valid(cell: Variant) -> bool:
	if not (cell is Dictionary) or Profile._num(cell.get("v", 0)) != VERSION or not (cell.get("weapons") is Dictionary) or cell.weapons.is_empty():
		return false
	if not (cell.get("path") is String) or cell.path == "" or not (cell.get("skin", {}) is Dictionary) or Profile._num(cell.get("end", 0), true) <= 0.0:
		return false
	return cell.weapons.values().all(func(r: Variant) -> bool: return r is Dictionary and r.get("lv") is Array and not r.lv.is_empty() and r.has("evo") and r.has("dmg"))


static func cells(settings: Dictionary) -> Array:
	var a: Variant = settings.get("army_cells", [])
	return (a as Array).filter(func(c: Variant) -> bool: return valid(c)) if a is Array else []


## Newest first; keeps `keep`. Runs shorter than `min_s` leave nothing behind.
static func store(settings: Dictionary, cell: Dictionary, cfg: Dictionary) -> bool:
	if not valid(cell) or float(cell.end) < float(cfg.get("min_run_s", 30.0)):
		return false
	var a := cells(settings)
	a.push_front(cell)
	settings["army_cells"] = a.slice(0, int(cfg.get("keep", 5)))
	return true


## Which weapon each of the first `n` cells brings: the one it did the most
## damage with that no cell before it brings, so a squad is a mix. `start` = the
## weapon you begin with: brought only by a cell that had nothing else.
static func squad(all: Array, n: int, start: String = "") -> Array:
	var out := []
	var taken := {start: true}
	for c in all.slice(0, n):
		var ids: Array = c.weapons.keys()
		ids.sort_custom(func(a: String, b: String) -> bool: return float(c.weapons[a].dmg) > float(c.weapons[b].dmg))
		var pick: String = ids[0]
		for id in ids:
			if not taken.has(id) and float(c.weapons[id].dmg) > 0.0:
				pick = id
				break
		taken[pick] = true
		out.append({"cell": c, "weapon": pick})
	return out


# ------------------------------------------------------------- playback

## The old path in px, one point per STEP_S.
static func path(cell: Dictionary) -> PackedVector2Array:
	var raw := Marshalls.base64_to_raw(str(cell.path))
	var out := PackedVector2Array()
	var at := Vector2.ZERO
	for i in range(0, raw.size() - 1, 2):
		at += Vector2(int(raw[i]) - 128, int(raw[i + 1]) - 128) * UNIT
		out.append(at)
	return out


## Your old moves without the drift: each point minus a moving average that
## trails it by `tau` seconds, at most `reach` px long.
static func offsets(cell: Dictionary, tau: float, reach: float) -> PackedVector2Array:
	var pts := path(cell)
	var out := PackedVector2Array()
	if pts.is_empty():
		return out
	var avg := pts[0]
	var k := 1.0 - exp(-STEP_S / maxf(tau, 0.01))
	for p in pts:
		avg = avg.lerp(p, k)
		out.append((p - avg).limit_length(reach))
	return out


static func offset_at(offs: PackedVector2Array, t: float) -> Vector2:
	if offs.is_empty():
		return Vector2.ZERO
	var x := clampf(t / STEP_S, 0.0, offs.size() - 1.0)
	var i := int(x)
	return offs[i].lerp(offs[mini(i + 1, offs.size() - 1)], x - i)


## The weapon's level at `t` in the old run (0 = not picked up yet).
static func level_at(row: Dictionary, t: float) -> int:
	var lv := 0
	for e in row.lv:
		if float(e[0]) > t:
			break
		lv = int(e[1])
	return lv
