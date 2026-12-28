class_name Upgrades
extends RefCounted
## Upgrade maths. Each upgrade's "levels" array holds stat deltas; the stats at
## level N are the sum of the first N entries.

const GLOBAL_STATS := ["might", "haste", "move", "max_hp", "magnet", "amount", "regen", "xp_gain", "gold_gain", "armor", "convert", "ally_power", "ally_cap", "hive", "convert_heal", "dash_charges", "dash_damage", "dash_decoy", "dash_cd", "dash_reset", "dash_volatile",
	# The Lab (data/lab.json) forks and keystones
	"crit", "max_hp_pct", "elite_damage", "lysis", "shield", "iframes_pct", "second_wind", "dash_cd_pen", "dash_phase", "slipstream", "head_start", "extra_offers", "mutation",
	"streak_dmg", "overkill", "arsenal", "last_stand", "recoil", "feed", "clot", "momentum", "refuel", "evasion", "wake",
	"free_rerolls", "start_levels", "start_meters", "treasure",
	# crazygamesv3 W9 (overhaul Lab): Inflammation, Biofilm shockwave, Thick Skin ram
	"inflame", "shield_nova", "ram",
	# Shop: evolution strength per weapon (World._recompute_stats)
	"evo_bolt", "evo_orbit", "evo_nova", "evo_chain", "evo_lash", "evo_mines", "evo_tcells", "evo_ray",
	# Shop: Outbreak tiers (balance.outbreak.shop_tiers); Side Effect cards' drawbacks
	"outbreak_tier", "enemy_speed", "enemy_hp", "dmg_taken"]


static func max_level(def: Dictionary) -> int:
	return def.levels.size()


static func stats_at(def: Dictionary, level: int) -> Dictionary:
	var out := {}
	for l in mini(level, def.levels.size()):
		var row: Dictionary = def.levels[l]
		for k in row:
			out[k] = float(out.get(k, 0.0)) + float(row[k])
	return out


## Passive stats that are fractions: 0.12 reads "12%".
const PCT_STATS := ["might", "haste", "move", "magnet", "xp_gain", "gold_gain", "armor", "dash_cd", "convert", "ally_power", "hive"]
## Passives whose running total means something to a player: stat -> its unit.
const TOTAL_UNITS := {"might": "", "haste": "", "move": "", "magnet": "", "max_hp": " health", "amount": " shots", "regen": " health a second", "ally_cap": " allies"}


## What going from level `from` to level `to` does, in plain words, most
## important line first. A new item says what it does (`short`). Everything
## else is built from the numbers in `levels` through the item's `says`
## templates ({n} = amount, {p} = percent, {r} = percent faster, for a shorter
## cooldown; [one, many] picks by {n}), so the words can't drift from the data.
## `nouns` = extra_nouns(): what an extra shot adds for the weapons you own.
static func card_lines(def: Dictionary, from: int, to: int, nouns: Array = []) -> Array:
	var out := []
	to = mini(to, max_level(def))
	if from <= 0 and def.has("short"):
		out.append(str(def.short))
		from = 1
	var base := stats_at(def, from)
	var weapon: bool = def.type == "weapon"
	for key in def.get("says", {}):
		var add := 0.0
		for l in range(from, to):
			add += float(def.levels[l].get(key, 0.0))
		if is_zero_approx(add):
			continue
		var tpl: Variant = def.says[key]
		var text := str(tpl[0 if is_equal_approx(add, 1.0) else 1]) if tpl is Array else str(tpl)
		var b := float(base.get(key, 0.0))
		var pct := add * 100.0
		if weapon and b > 0.0:
			pct = add / b * 100.0
		if weapon and add < 0.0 and b + add > 0.0:
			text = text.replace("{r}", str(roundi((b / (b + add) - 1.0) * 100.0)))
		out.append(text.replace("{p}", str(roundi(pct))).replace("{n}", _num(add)).replace("{extras}", _extras(roundi(add), nouns)))
	if not def.has("says") and to > from:
		var desc: Array = def.desc
		out.append(str(desc[mini(to - 1, desc.size() - 1)]))
	return out


## The same as one text: the item's level `level` (chest rewards, build screen).
static func describe(def: Dictionary, level: int, nouns: Array = []) -> String:
	return "\n".join(card_lines(def, level - 1, level, nouns))


## What one extra shot adds to each owned weapon: [["bolt", "bolts"], ...].
static func extra_nouns(defs_by_id: Dictionary, owned: Dictionary) -> Array:
	var out := []
	for id in owned:
		if defs_by_id.get(id, {}).has("extra"):
			out.append(defs_by_id[id].extra)
	return out


static func _extras(n: int, nouns: Array) -> String:
	if nouns.is_empty():
		return "More bolts, antibodies, spark jumps, T-cells and mines"
	var parts := []
	for w in nouns:
		parts.append("+%d %s" % [n, str(w[0 if n == 1 else 1])])
	if parts.size() == 1:
		return parts[0]
	return ", ".join(parts.slice(0, -1)) + " and " + parts[-1]


static func _num(v: float) -> String:
	return str(snappedf(v, 0.1)).trim_suffix(".0")


## A passive's running total at a level, e.g. "+36%" or "+60 health" ("" when
## a total would say nothing: several stats, dash cards, level 0).
static func total_text(def: Dictionary, level: int) -> String:
	if def.type != "passive" or level < 1 or (def.levels[0] as Dictionary).size() != 1:
		return ""
	var key: String = (def.levels[0] as Dictionary).keys()[0]
	if not TOTAL_UNITS.has(key):
		return ""
	var v := float(stats_at(def, level)[key])
	if key in PCT_STATS:
		return "+%d%%" % roundi(v * 100.0)
	var unit: String = TOTAL_UNITS[key]
	return "+%s%s" % [_num(v), unit.trim_suffix("s") if is_equal_approx(v, 1.0) else unit]


## Global stats from owned passives plus meta-progression bonuses.
static func global_stats(defs_by_id: Dictionary, owned: Dictionary, meta_bonus: Dictionary) -> Dictionary:
	var s := {}
	for k in GLOBAL_STATS:
		s[k] = 0.0
	for id in owned:
		var def: Dictionary = defs_by_id[id]
		if def.type != "passive":
			continue
		var st := stats_at(def, owned[id])
		for k in st:
			s[k] = float(s.get(k, 0.0)) + st[k]
	for k in meta_bonus:
		s[k] = float(s.get(k, 0.0)) + float(meta_bonus[k])
	return s


## Picks up to `count` distinct upgrade ids, weighted, skipping maxed ones and
## new weapons once the weapon slots are full. Owned items are weighted up so
## builds can come together.
## `bias`: optional id -> weight multiplier (the shop's evolution upgrades
## make their weapon, and its evolution partner, show up more often).
static func roll_offers(defs: Array, owned: Dictionary, rng: RandomNumberGenerator, count: int, max_weapons: int, owned_mult: float, bias: Dictionary = {}) -> Array:
	var weapons_owned := 0
	for d in defs:
		if d.type == "weapon" and owned.has(d.id):
			weapons_owned += 1
	var pool := []
	var weights := []
	for d in defs:
		var lv := int(owned.get(d.id, 0))
		if lv >= max_level(d):
			continue
		if lv == 0 and d.type == "weapon" and weapons_owned >= max_weapons:
			continue
		var w := float(d.get("weight", 1.0))
		if lv > 0:
			w *= owned_mult
		w *= float(bias.get(d.id, 1.0))
		pool.append(d.id)
		weights.append(w)
	var out := []
	while out.size() < count and not pool.is_empty():
		var total := 0.0
		for w in weights:
			total += w
		var r := rng.randf() * total
		var pick := pool.size() - 1
		for i in pool.size():
			r -= weights[i]
			if r <= 0.0:
				pick = i
				break
		out.append(pool[pick])
		pool.remove_at(pick)
		weights.remove_at(pick)
	return out
