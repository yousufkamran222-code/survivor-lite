class_name Profile
extends RefCounted
## The player's persistent progress, as plain data (pure logic, no I/O).
## SaveService loads/stores it as versioned JSON; the Online service will sync
## it with Play Games Saved Games later (see merge()).
##
## - stats: lifetime counters (runs, kills, kills_by_type, time_played, ...)
## - records: per game mode bests (best_time, best_score, best_infected_pct, ...)
## - achievements: id -> unix time unlocked (definitions in data/online.json)

const VERSION := 11  # 11: items ({id: {got, used}}) + victory chests opened (Items); 10: per-weapon stats ("weapon_stats") + small-deck records ("deck_wins", "solo_best_virulence"), WD D1; 9: weapons (bought for the weapon deck, crazygamesv2 V3; settings.deck = equipped); 3: best_streak; 4: per-mode "virulence" (highest level cleared) + settings.virulence (selected); 5: the Lab (genes, lab, abilities, stats.genes_earned); 6: shop tiers split in two; 7: cosmetics (bought) + settings.cosmetics (equipped); 8: onboarding (prologue/unlock flags; older saves that had played get everything unlocked). Older saves load 0 / empty
## v6 split these shop upgrades into twice as many tiers of half the bonus
## (same cap): a v5 level N becomes 2N, so nobody loses a bonus.
const META_SPLIT_V6 := ["meta_hp", "meta_might", "meta_haste", "meta_armor", "meta_regen", "meta_move", "meta_magnet", "meta_growth", "meta_greed", "meta_dash_cd", "meta_dash_dmg", "meta_dash_decoy", "meta_convert"]
const MAX_VIRULENCE := 10
## Lifetime counters that only ever grow (summed per run).
const COUNTERS := ["runs", "wins", "deaths", "kills", "time_played", "elites", "chests", "evolutions", "conversions", "dashes", "bosses", "gold_earned", "genes_earned"]
## Per-mode record fields (kept as maximums).
## WD D1: lifetime numbers kept per weapon (stats.weapon_stats[id]).
## kills/damage/runs/evolutions/wins are summed; solo_wins = wins with a
## one-weapon deck of it; best_solo_virulence = highest Virulence won so.
const WEAPON_FIELDS := ["kills", "damage", "runs", "evolutions", "wins", "solo_wins", "best_solo_virulence"]
const RECORD_FIELDS := ["runs", "wins", "best_time", "best_score", "best_kills", "best_level", "best_infected_pct", "best_conversions", "best_streak", "virulence"]

var version := VERSION
var gold := 0
var meta_levels := {}  # meta id -> level
var settings := {"muted": false, "mode": "classic"}
var stats := {}  # COUNTERS + "kills_by_type" {enemy: n} + "evolved_ids" {evo: true} + "best_level" + "best_streak" + (v10) "weapon_stats" {id: {WEAPON_FIELDS}} + "deck_wins" {"<size>": n}
var records := {}  # mode id -> {RECORD_FIELDS}
var achievements := {}  # achievement id -> unix time
var genes := 0  # Lab currency, earned on Virulence wins (data/lab.json genes)
var lab := {}  # Lab node id -> level
var abilities := {}  # reserved: ability levels live in `lab` (their unlock nodes); equipped one in settings.equipped_ability
var cosmetics := {}  # cosmetic id -> unix time bought with gold (challenge unlocks come from stats; see Cosmetics)
var weapons := {}  # weapon id -> unix time bought (the free weapons are never listed; see Arsenal)
var items := {}  # item id -> {"got": n, "used": n}: both only grow (Items.count = got - used)
var chests := {}  # campaign stage id -> unix time its victory chest was opened
var onboarding := {}  # new-player start flags (see Onboarding): prologue_done, all, announced, opened, coached, free_pick
var last_genes := 0  # Genes the last record_run() granted (results screen)
var updated_at := 0  # unix time of the last change (cloud conflict resolution)


func _init() -> void:
	for k in COUNTERS:
		stats[k] = 0
	stats["kills_by_type"] = {}
	stats["evolved_ids"] = {}
	stats["best_level"] = 0
	stats["best_streak"] = 0
	stats["weapon_stats"] = {}
	stats["deck_wins"] = {}


# ------------------------------------------------------------ serialisation

func to_dict() -> Dictionary:
	return {
		"version": version, "gold": gold, "meta_levels": meta_levels, "settings": settings,
		"stats": stats, "records": records, "achievements": achievements, "updated_at": updated_at,
		"genes": genes, "lab": lab, "abilities": abilities, "cosmetics": cosmetics, "weapons": weapons, "items": items, "chests": chests, "onboarding": onboarding,
	}


## Settings read as a typed container or string elsewhere (anything else in a
## loaded save is dropped, so the default applies).
const SETTING_TYPES := {"cosmetics": TYPE_DICTIONARY, "deck": TYPE_ARRAY, "lab_repriced": TYPE_DICTIONARY,
	"menu_ads": TYPE_DICTIONARY, "missions": TYPE_DICTIONARY, "virulence": TYPE_DICTIONARY,
	"hints_seen": TYPE_ARRAY, "mode": TYPE_STRING, "trophies": TYPE_ARRAY,
	"stage_stars": TYPE_DICTIONARY, "army_cells": TYPE_ARRAY, "seen_features": TYPE_ARRAY, "handbook_seen": TYPE_ARRAY, "start_weapon": TYPE_STRING, "item_slots": TYPE_ARRAY, "fresh_weapon": TYPE_STRING}


static func from_dict(d: Dictionary) -> Profile:
	var p := Profile.new()
	p.gold = _num(d.get("gold", 0))
	p.meta_levels = _int_values(_dict(d, "meta_levels"))
	if _num(d.get("version", 0)) < 6:
		_split_meta(p.meta_levels)
	var st := _dict(d, "settings")
	for k in st:
		if SETTING_TYPES.has(k) and typeof(st[k]) != SETTING_TYPES[k]:
			continue  # a damaged value: the default instead of a crash where it's read
		p.settings[k] = st[k]
	var s := _dict(d, "stats")
	# JSON turns every number into a float: restore ints for counters.
	for k in COUNTERS:
		p.stats[k] = float(_num(s.get(k, 0), true)) if k == "time_played" else _num(s.get(k, 0))
	p.stats["kills_by_type"] = _int_values(_dict(s, "kills_by_type"))
	p.stats["evolved_ids"] = _dict(s, "evolved_ids").duplicate()
	p.stats["best_level"] = _num(s.get("best_level", 0))
	p.stats["best_streak"] = _num(s.get("best_streak", 0))  # v2 saves: 0
	var ws := _dict(s, "weapon_stats")  # v9 saves: none yet (every weapon starts at 0)
	for id in ws:
		if ws[id] is Dictionary:
			p.stats.weapon_stats[str(id)] = _int_values(_pick(ws[id], WEAPON_FIELDS))
	p.stats["deck_wins"] = _int_values(_dict(s, "deck_wins"))
	var recs := _dict(d, "records")
	for mode in recs:
		if not (recs[mode] is Dictionary):
			continue
		var r := p._record(str(mode))
		var src: Dictionary = recs[mode]
		for f in src:
			r[f] = float(_num(src[f], true)) if f == "best_time" else _num(src[f])
	var achs := _dict(d, "achievements")
	for id in achs:
		p.achievements[str(id)] = _num(achs[id])
	p.updated_at = _num(d.get("updated_at", 0))
	p.genes = _num(d.get("genes", 0))  # v4 saves: no Lab yet
	p.lab = _int_values(_dict(d, "lab"))
	p.abilities = _int_values(_dict(d, "abilities"))
	p.cosmetics = _int_values(_dict(d, "cosmetics"))  # v6 saves: none bought yet
	p.weapons = _int_values(_dict(d, "weapons"))  # v8 saves: none bought yet (the free four stay owned)
	var its := _dict(d, "items")  # v10 saves: none yet, and every cleared stage's chest is waiting
	for id in its:
		if its[id] is Dictionary:
			p.items[str(id)] = {"got": maxi(0, _num(its[id].get("got", 0))), "used": maxi(0, _num(its[id].get("used", 0)))}
	p.chests = _int_values(_dict(d, "chests"))
	p.onboarding = _dict(d, "onboarding").duplicate(true)
	if _num(d.get("version", 0)) < 8 and int(p.stats.runs) > 0:
		p.onboarding = _veteran()  # played before the new-player start existed: nothing gets locked
	return p


## Onboarding for players who already know the game: everything open, no
## prologue forced, no coaches, no announcements.
static func _veteran() -> Dictionary:
	return {"prologue_done": true, "all": true}


## Builds a profile from the old ConfigFile-era fields (save.cfg, v1).
static func from_legacy(gold: int, meta_levels: Dictionary, best_time: float, runs: int, deaths: int, muted: bool, mode: String, best_times: Dictionary) -> Profile:
	var p := Profile.new()
	p.gold = gold
	p.meta_levels = _int_values(meta_levels)
	_split_meta(p.meta_levels)
	p.settings.muted = muted
	p.settings.mode = mode
	p.stats.runs = runs
	p.stats.deaths = deaths
	for m in best_times:
		p._record(str(m)).best_time = float(best_times[m])
	if best_times.is_empty() and best_time > 0.0:
		p._record("classic").best_time = best_time
	p.onboarding = _veteran()
	return p


static func _split_meta(levels: Dictionary) -> void:
	for id in levels:
		if META_SPLIT_V6.has(id):
			levels[id] = int(levels[id]) * 2


static func _int_values(d: Dictionary) -> Dictionary:
	var out := {}
	for k in d:
		out[str(k)] = _num(d[k])
	return out


## Only the listed keys of a dictionary (unknown keys in a save are dropped).
static func _pick(d: Dictionary, keys: Array) -> Dictionary:
	var out := {}
	for k in keys:
		if d.has(k):
			out[k] = d[k]
	return out


## A field that should be a dictionary; anything else (a damaged or
## hand-edited save, an odd cloud copy) reads as empty instead of crashing
## the load and with it the game's start (QA Q4).
static func _dict(d: Dictionary, key: String) -> Dictionary:
	var v: Variant = d.get(key, {})
	return v if v is Dictionary else {}


## A number from JSON (float, int, numeric string); anything else is 0.
static func _num(v: Variant, as_float: bool = false) -> Variant:
	var f := 0.0
	if v is float or v is int:
		f = float(v)
	elif v is String and (v as String).is_valid_float():
		f = (v as String).to_float()
	elif v is bool:
		f = 1.0 if v else 0.0
	return f if as_float else int(f)


# ---------------------------------------------------------------- queries

func meta_level(id: String) -> int:
	return int(meta_levels.get(id, 0))


## Developer tools (playtest builds only, balance.debug.dev_tools): free gold
## that doesn't count as earned, and a full refund of permanent upgrades.
func dev_grant_gold(amount: int, now: int) -> void:
	gold += amount
	updated_at = now


func refund_meta(defs: Array, now: int) -> int:
	var back := 0
	for d in defs:
		var lv := meta_level(d.id)
		for k in mini(lv, d.costs.size()):
			back += int(d.costs[k])
		meta_levels.erase(d.id)
	gold += back
	updated_at = now
	return back


## Buys the next level of a permanent upgrade if it isn't maxed and the gold
## covers it. Returns the gold spent (0 = nothing bought).
func buy_meta(def: Dictionary, now: int) -> int:
	var lv := meta_level(def.id)
	var cost := Progression.meta_next_cost(def, lv)
	if cost < 0 or gold < cost:
		return 0
	gold -= cost
	meta_levels[def.id] = mini(lv + Progression.meta_step(def), def.costs.size())
	updated_at = now
	return cost


# ------------------------------------------------------------------ the Lab

func lab_level(id: String) -> int:
	return int(lab.get(id, 0))


## Buys the next level of a Lab node if it's open, not maxed, not the other
## side of a taken fork, and the Genes cover it. Returns the Genes spent.
func buy_lab(cfg: Dictionary, node: Dictionary, now: int) -> int:
	if not Lab.can_buy(cfg, node, lab, genes):
		return 0
	var cost := Lab.next_cost(node, lab)
	genes -= cost
	lab[node.id] = lab_level(node.id) + 1
	updated_at = now
	return cost


## Resets the whole Lab for gold (cfg.respec_gold) and refunds every Gene.
## Returns the Genes refunded, or -1 if the gold doesn't cover it.
func respec_lab(cfg: Dictionary, now: int) -> int:
	var price := int(cfg.get("respec_gold", 0))
	if gold < price:
		return -1
	var back := Lab.spent(cfg, lab)
	gold -= price
	genes += back
	lab = {}
	settings["lab_reset_at"] = now  # merge(): an older copy must not bring the refunded nodes back
	updated_at = now
	return back


## The equipped ability (settings.equipped_ability), or "" if none is set or
## it's no longer unlocked (e.g. after a respec).
func equipped_ability(cfg: Dictionary) -> String:
	var id := str(settings.get("equipped_ability", ""))
	return id if id != "" and Lab.ability_level(cfg, lab, id) > 0 else ""


## Equips an unlocked ability ("" unequips). Returns false if it's locked.
func equip_ability(cfg: Dictionary, id: String) -> bool:
	if id != "" and Lab.ability_level(cfg, lab, id) <= 0:
		return false
	settings["equipped_ability"] = id
	return true


## Lab nodes that were removed (cfg.retired: id -> old costs) are refunded in
## full; nodes whose costs changed (cfg.repriced: id -> old costs) refund the
## difference. Safe to call on every load. Returns the Genes refunded.
func migrate_lab(cfg: Dictionary, now: int) -> int:
	var back := 0
	var retired: Dictionary = cfg.get("retired", {})
	var repriced: Dictionary = cfg.get("repriced", {})
	for id in lab.keys():
		var lv := lab_level(id)
		if retired.has(id) or Lab.find(cfg, id).is_empty():
			var old: Array = retired.get(id, [])
			for k in mini(lv, old.size()):
				back += int(old[k])
			lab.erase(id)
		elif repriced.has(id) and not settings.get("lab_repriced", {}).has(id):
			var old: Array = repriced[id]
			var node := Lab.find(cfg, id)
			for k in mini(lv, old.size()):
				back += int(old[k])
			lv = mini(lv, Lab.max_level(node))
			lab[id] = lv
			for k in lv:
				back -= int(node.costs[k])
	for id in repriced:
		if not settings.has("lab_repriced"):
			settings["lab_repriced"] = {}
		settings.lab_repriced[id] = true  # only once per node
	if back != 0:
		genes = maxi(0, genes + back)
		updated_at = now
	return back


## Developer tools: free Genes that don't count as earned.
func dev_grant_genes(amount: int, now: int) -> void:
	genes += amount
	updated_at = now


## Genes for winning `mode` at Virulence `level`: the first clear of a level
## pays genes_cfg.first_clear[level - 1], a repeat win genes_cfg.repeat_win.
## Call before record_run() updates the record.
func genes_for_win(genes_cfg: Dictionary, mode: String, level: int) -> int:
	if genes_cfg.is_empty():
		return 0
	if level > virulence_cleared(mode):
		var fc: Array = genes_cfg.first_clear
		return int(fc[clampi(level, 1, fc.size()) - 1])
	return int(genes_cfg.get("repeat_win", 0))


## Genes for time survived (won or lost) at Virulence per_minute_from_v+:
## per_minute per completed minute, at most per_minute_max per run. Keeps the
## Lab moving while a player is stuck below a new clear.
func genes_for_time(genes_cfg: Dictionary, level: int, time_s: float) -> int:
	if genes_cfg.is_empty() or level < int(genes_cfg.get("per_minute_from_v", 99)):
		return 0
	return mini(int(floor(time_s / 60.0)) * int(genes_cfg.get("per_minute", 0)), int(genes_cfg.get("per_minute_max", 0)))


func best_time_any() -> float:
	var best := 0.0
	for m in records:
		best = maxf(best, float(records[m].get("best_time", 0.0)))
	return best


func record(mode: String) -> Dictionary:
	return records.get(mode, {})


## One flat dictionary of every trackable number, for achievements and the
## profile screen: lifetime counters, "kills_<enemy>", "best_<field>_<mode>",
## "evolutions_distinct", "modes_won", "best_level", "best_streak".
func flat() -> Dictionary:
	var out := {}
	for k in COUNTERS:
		out[k] = stats[k]
	out["best_level"] = stats.best_level
	out["best_streak"] = stats.best_streak
	var vmax := 0
	for m in records:
		vmax = maxi(vmax, int(records[m].get("virulence", 0)))
	out["best_virulence"] = vmax
	for e in stats.kills_by_type:
		out["kills_" + str(e)] = stats.kills_by_type[e]
	out["evolutions_distinct"] = stats.evolved_ids.size()
	for id in stats.weapon_stats:  # WD D1: "w_<field>_<weapon>", e.g. w_solo_wins_lash
		for f in stats.weapon_stats[id]:
			out["w_%s_%s" % [f, id]] = stats.weapon_stats[id][f]
	var solo_v := 0
	for id in stats.weapon_stats:
		solo_v = maxi(solo_v, int(stats.weapon_stats[id].get("best_solo_virulence", 0)))
	out["solo_best_virulence"] = solo_v
	var solo_n := 0  # D4: how many different weapons have a solo-deck win
	for id in stats.weapon_stats:
		if int(stats.weapon_stats[id].get("solo_wins", 0)) > 0:
			solo_n += 1
	out["solo_weapons"] = solo_n
	for n in stats.deck_wins:  # "deck_wins_1" = wins with a one-weapon deck
		out["deck_wins_" + str(n)] = stats.deck_wins[n]
	var won := 0
	for m in records:
		var r: Dictionary = records[m]
		for f in r:
			out["%s_%s" % [f, m]] = r[f]
		if int(r.get("wins", 0)) > 0:
			won += 1
	out["modes_won"] = won
	out["best_time_daily"] = int(records.get("daily", {}).get("best_time", 0))  # Today's Strain (0 until you've played it)
	return out


func achievement_progress(def: Dictionary) -> float:
	return clampf(float(flat().get(def.stat, 0)) / maxf(float(def.goal), 0.0001), 0.0, 1.0)


# ---------------------------------------------------------------- updates

func _record(mode: String) -> Dictionary:
	if not records.has(mode):
		var r := {}
		for f in RECORD_FIELDS:
			r[f] = 0
		records[mode] = r
	return records[mode]


## Applies one finished run (see Progression.run_summary). Gold is NOT added
## here: the results screen adds it when collected (after a possible 2x ad).
## Genes from a win (genes_cfg = data/lab.json "genes") ARE added here; the
## amount is left in last_genes for the results screen.
## Returns the achievement definitions newly unlocked by this run.
func record_run(s: Dictionary, achievement_defs: Array, now: int, genes_cfg: Dictionary = {}) -> Array:
	# A win pays the clear (first or repeat); the per-minute Genes are the
	# consolation for a loss only (a win used to get both: +5 on every clear).
	if s.won:
		last_genes = genes_for_win(genes_cfg, str(s.mode), int(s.get("virulence", 1)))
	else:
		last_genes = genes_for_time(genes_cfg, int(s.get("virulence", 1)), float(s.time))
	if s.get("boss_killed", false):
		last_genes += int(genes_cfg.get("boss_kill", 0))  # W9 overhaul Lab: the Mother Cell drops Genes at any Virulence
	genes += last_genes
	stats.genes_earned = int(stats.genes_earned) + last_genes
	stats.runs += 1
	if s.won:
		stats.wins += 1
	else:
		stats.deaths += 1
	stats.kills += int(s.kills)
	stats.time_played = float(stats.time_played) + float(s.time)
	stats.elites += int(s.elites)
	stats.chests += int(s.chests)
	stats.evolutions += int(s.evolved_ids.size())
	stats.conversions += int(s.conversions)
	stats.dashes += int(s.dashes)
	if s.boss_killed:
		stats.bosses += 1
	stats.best_level = maxi(int(stats.best_level), int(s.level))
	stats.best_streak = maxi(int(stats.best_streak), int(s.get("best_streak", 0)))
	for e in s.kills_by_type:
		stats.kills_by_type[e] = int(stats.kills_by_type.get(e, 0)) + int(s.kills_by_type[e])
	for evo in s.evolved_ids:
		stats.evolved_ids[evo] = true
	_record_weapons(s)
	var r := _record(str(s.mode))
	r.runs = int(r.runs) + 1
	if s.won:
		r.wins = int(r.wins) + 1
	r.best_time = maxf(float(r.best_time), float(s.time))
	r.best_score = maxi(int(r.best_score), int(s.score))
	r.best_kills = maxi(int(r.best_kills), int(s.kills))
	r.best_level = maxi(int(r.best_level), int(s.level))
	r.best_infected_pct = maxi(int(r.best_infected_pct), int(s.infected_pct))
	r.best_conversions = maxi(int(r.best_conversions), int(s.conversions))
	r.best_streak = maxi(int(r.get("best_streak", 0)), int(s.get("best_streak", 0)))
	if s.won:
		r.virulence = maxi(int(r.get("virulence", 0)), int(s.get("virulence", 1)))
	updated_at = now
	return check_achievements(achievement_defs, now)


## WD D1: per-weapon totals and small-deck wins from a run summary.
func _record_weapons(s: Dictionary) -> void:
	var n := int(s.get("deck_size", 0))
	if s.won and n > 0:
		stats.deck_wins[str(n)] = int(stats.deck_wins.get(str(n), 0)) + 1
	var solo := str(s.deck[0]) if n == 1 else ""
	var weapons: Dictionary = s.get("weapons", {})
	for id in weapons:
		var w := weapon_stat(str(id))
		var src: Dictionary = weapons[id]
		w.runs += 1
		w.kills += int(src.get("kills", 0))
		w.damage += int(src.get("damage", 0))
		if bool(src.get("evolved", false)):
			w.evolutions += 1
		if s.won:
			w.wins += 1
			if str(id) == solo:
				w.solo_wins += 1
				w.best_solo_virulence = maxi(int(w.best_solo_virulence), int(s.get("virulence", 1)))


## One weapon's lifetime numbers (created at 0 on first use).
func weapon_stat(id: String) -> Dictionary:
	if not stats.weapon_stats.has(id):
		var w := {}
		for f in WEAPON_FIELDS:
			w[f] = 0
		stats.weapon_stats[id] = w
	var cur: Dictionary = stats.weapon_stats[id]
	for f in WEAPON_FIELDS:  # a loaded entry may miss a field
		if not cur.has(f):
			cur[f] = 0
	return cur


# ---------------------------------------------------------------- Virulence

## Highest Virulence level won in a mode (0 = none yet).
func virulence_cleared(mode: String) -> int:
	return int(records.get(mode, {}).get("virulence", 0))


## Highest level you may pick: one above the best cleared (1..10), or all of
## them with the developer toggle (which never touches the records).
func virulence_unlocked(mode: String) -> int:
	if dev_all_virulence():
		return MAX_VIRULENCE
	return clampi(virulence_cleared(mode) + 1, 1, MAX_VIRULENCE)


func dev_all_virulence() -> bool:
	return bool(settings.get("dev_all_virulence", false))


## Developer toggle: every cosmetic usable (nothing is bought or saved as
## owned, so turning it off restores the real collection).
func dev_all_cosmetics() -> bool:
	return bool(settings.get("dev_all_cosmetics", false))


## The level picked on the mode card (defaults to the highest unlocked; any
## unlocked level can be replayed).
func virulence_selected(mode: String) -> int:
	var sel: Dictionary = settings.get("virulence", {})
	return clampi(int(sel.get(mode, virulence_unlocked(mode))), 1, virulence_unlocked(mode))


func set_virulence(mode: String, level: int) -> void:
	if not settings.has("virulence") or not (settings.virulence is Dictionary):
		settings["virulence"] = {}
	settings.virulence[mode] = clampi(level, 1, virulence_unlocked(mode))


## The menu's "watch an ad for gold" chip: how many are left today (a day
## string like "2026-11-09"; settings only, no save-format change).
func menu_ads_left(today: String, per_day: int) -> int:
	var rec: Variant = settings.get("menu_ads", {})
	var used := int(rec.get("n", 0)) if rec is Dictionary and str(rec.get("day", "")) == today else 0
	return maxi(per_day - used, 0)


## Records a watched menu ad and pays its gold. Returns the gold paid (0 if
## today's cap is already used up).
func claim_menu_ad(today: String, per_day: int, amount: int, now: int) -> int:
	if menu_ads_left(today, per_day) <= 0:
		return 0
	var left := menu_ads_left(today, per_day)
	settings["menu_ads"] = {"day": today, "n": per_day - left + 1}
	add_gold(amount, now)
	return amount


func add_gold(amount: int, now: int) -> void:
	gold += amount
	stats.gold_earned = int(stats.gold_earned) + amount
	updated_at = now


## Unlocks every achievement whose goal is met; returns the new ones.
func check_achievements(defs: Array, now: int) -> Array:
	var f := flat()
	var fresh := []
	for a in defs:
		if achievements.has(a.id):
			continue
		if float(f.get(a.stat, 0)) >= float(a.goal):
			achievements[a.id] = now
			fresh.append(a)
	return fresh


## Combines two copies of a profile (e.g. this phone and the cloud save) so
## no progress is lost: counters, records and meta levels keep the larger
## value, achievements are unioned, and spendable gold/settings come from the
## more recently updated copy.
## lab_cfg (data/lab.json) lets it tell fork partners apart.
static func merge(a: Profile, b: Profile, lab_cfg: Dictionary = {}) -> Profile:
	var newer := a if a.updated_at >= b.updated_at else b
	var older := b if newer == a else a
	var m := Profile.from_dict(newer.to_dict())
	for k in COUNTERS:
		m.stats[k] = maxf(float(newer.stats[k]), float(older.stats[k])) if k == "time_played" else maxi(int(newer.stats[k]), int(older.stats[k]))
	m.stats.best_level = maxi(int(newer.stats.best_level), int(older.stats.best_level))
	m.stats.best_streak = maxi(int(newer.stats.best_streak), int(older.stats.best_streak))
	for e in older.stats.kills_by_type:
		m.stats.kills_by_type[e] = maxi(int(m.stats.kills_by_type.get(e, 0)), int(older.stats.kills_by_type[e]))
	for evo in older.stats.evolved_ids:
		m.stats.evolved_ids[evo] = true
	for id in older.stats.weapon_stats:  # WD D1: per-weapon numbers keep the larger value
		var dst := m.weapon_stat(str(id))
		for f in older.stats.weapon_stats[id]:
			dst[f] = maxi(int(dst.get(f, 0)), int(older.stats.weapon_stats[id][f]))
	for n in older.stats.deck_wins:
		m.stats.deck_wins[n] = maxi(int(m.stats.deck_wins.get(n, 0)), int(older.stats.deck_wins[n]))
	for id in older.meta_levels:
		m.meta_levels[id] = maxi(m.meta_level(id), int(older.meta_levels[id]))
	for mode in older.records:
		var r := m._record(mode)
		for f in older.records[mode]:
			r[f] = maxf(float(r.get(f, 0)), float(older.records[mode][f])) if f == "best_time" else maxi(int(r.get(f, 0)), int(older.records[mode][f]))
	# Lab: nodes keep the higher level, unless the older copy took the other
	# side of a fork (the newer copy's choice wins). Genes are spendable, so
	# they come from the newer copy like gold.
	var respecced := int(m.settings.get("lab_reset_at", 0)) >= older.updated_at and m.settings.has("lab_reset_at")
	for id in older.lab:
		if respecced:
			break  # the Lab was reset after that copy was saved: its nodes were refunded (B-019)
		var other_side := false
		for nid in m.lab:
			var na := Lab.find(lab_cfg, id)
			var nb := Lab.find(lab_cfg, nid)
			if nid != id and m.lab_level(nid) > 0 and na.has("fork") and nb.get("fork", "") == na.fork:
				other_side = true
		if not other_side:
			m.lab[id] = maxi(m.lab_level(id), int(older.lab[id]))
	for id in older.abilities:
		m.abilities[id] = maxi(int(m.abilities.get(id, 0)), int(older.abilities[id]))
	for k in ["prologue_done", "all"]:  # onboarding: what one copy unlocked stays unlocked
		if bool(older.onboarding.get(k, false)):
			m.onboarding[k] = true
	for k in ["announced", "opened", "coached"]:
		var dst: Dictionary = m.onboarding.get(k, {}).duplicate()
		for id in older.onboarding.get(k, {}):
			dst[id] = true
		if not dst.is_empty():
			m.onboarding[k] = dst
	var stars: Variant = older.settings.get("stage_stars", {})  # stage stars: earned on either copy
	if stars is Dictionary and not stars.is_empty():
		var mine: Dictionary = m.settings.stage_stars if m.settings.get("stage_stars") is Dictionary else {}
		for sid in stars:
			var a_got: Array = mine.get(sid, []) if mine.get(sid) is Array else []
			var b_got: Array = stars[sid] if stars[sid] is Array else []
			var both := []
			for k in maxi(a_got.size(), b_got.size()):
				both.append((k < a_got.size() and bool(a_got[k])) or (k < b_got.size() and bool(b_got[k])))
			mine[sid] = both
		m.settings["stage_stars"] = mine
	var chests := maxi(Missions.chests(m), Missions.chests(older))  # the Daily Chest track never goes backwards
	if chests > 0:
		m.settings["daily_chests"] = chests
	_merge_daily(m, older)
	for id in older.items:  # both numbers only grow: what either copy got or used counts
		var mine: Dictionary = m.items.get(id, {"got": 0, "used": 0})
		m.items[id] = {"got": maxi(int(mine.got), int(older.items[id].got)), "used": maxi(int(mine.used), int(older.items[id].used))}
	for id in older.chests:  # a victory chest opens once
		if not m.chests.has(id):
			m.chests[id] = older.chests[id]
	for id in older.weapons:  # bought weapons are never lost
		if not m.weapons.has(id):
			m.weapons[id] = older.weapons[id]
	for id in older.cosmetics:  # bought cosmetics are never lost
		if not m.cosmetics.has(id):
			m.cosmetics[id] = older.cosmetics[id]
	for id in older.achievements:
		if not m.achievements.has(id):
			m.achievements[id] = older.achievements[id]
	var claimed: Array = (m.settings.get(Trophies.CLAIMED, []) as Array).duplicate()
	for id in older.settings.get(Trophies.CLAIMED, []):  # a medal claimed on either copy stays claimed
		if not claimed.has(id):
			claimed.append(id)
	if not claimed.is_empty():
		m.settings[Trophies.CLAIMED] = claimed
	return m


## Today's Strain played on two devices: what either was paid today stays paid
## (no reward twice), the better try and the higher badge count win.
static func _merge_daily(m: Profile, older: Profile) -> void:
	var b: Variant = older.settings.get("daily_match")
	if not (b is Dictionary):
		return
	var a: Variant = m.settings.get("daily_match")
	if not (a is Dictionary):
		m.settings["daily_match"] = b.duplicate(true)
		return
	a["badges"] = maxi(int(a.get("badges", 0)), int(b.get("badges", 0)))
	if str(a.get("date", "")) != str(b.get("date", "")):
		return
	a["tries"] = maxi(int(a.get("tries", 0)), int(b.get("tries", 0)))
	for id in b.get("claimed", []):
		if not a.claimed.has(id):
			a.claimed.append(id)
	if not b.get("best", {}).is_empty() and Daily.beats(b.best, a.get("best", {})):
		a["best"] = b.best.duplicate(true)
