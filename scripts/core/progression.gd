class_name Progression
extends RefCounted
## XP curve, gold rewards and the between-run (meta) upgrade shop.


static func xp_needed(balance: Dictionary, level: int) -> float:
	var x: Dictionary = balance.xp
	var l := float(level - 1)
	return floor(float(x.base) + float(x.linear) * l + float(x.quad) * l * l)


## `bonus_kills`: extra kill-equivalents (Outbreak frenzy kills pay more).
static func run_gold(balance: Dictionary, kills: int, time_s: float, boss_killed: bool, won: bool, gold_gain: float, bonus_kills: float = 0.0) -> int:
	var e: Dictionary = balance.economy
	var g := (kills + bonus_kills) * float(e.gold_per_kill) + time_s / 60.0 * float(e.gold_per_minute)
	if float(e.get("distance_gold", 0.0)) > 0.0:  # campaign: how far toward the stage's boss you got (a loss still pays)
		g += float(e.distance_gold) * clampf(time_s / maxf(float(e.get("distance_s", 240.0)), 1.0), 0.0, 1.0)
	if boss_killed:
		g += float(e.gold_boss_bonus)
	if won:
		g += float(e.gold_victory_bonus)
	g *= float(e.get("mode_gold_mult", 1.0))  # per mode (modes.json): evens out gold per run between modes
	return int(floor(g * (1.0 + gold_gain) * float(balance.get("difficulty", {}).get("gold_mult", 1.0))))


## meta_levels: { meta_id: level }. Returns { stat: total_bonus }.
static func meta_bonus(meta_defs: Array, meta_levels: Dictionary) -> Dictionary:
	var out := {}
	for m in meta_defs:
		var lv := mini(int(meta_levels.get(m.id, 0)), m.costs.size())
		if lv > 0:
			out[m.stat] = float(out.get(m.stat, 0.0)) + float(m.per_level) * lv
	return out


## Everything permanent a run starts with: the gold shop plus the Lab
## (data/lab.json, owned = {node id: level}), as one {stat: bonus}.
static func run_bonus(d: Dictionary, meta_levels: Dictionary, lab_owned: Dictionary) -> Dictionary:
	var out := meta_bonus(d.meta, meta_levels)
	var lb := Lab.bonus(d.get("lab", {}), lab_owned)
	for k in lb:
		out[k] = float(out.get(k, 0.0)) + float(lb[k])
	return out


## Human-readable current total, e.g. "+12%" or "+30" ("" at level 0).
static func meta_total_text(meta_def: Dictionary, level: int) -> String:
	if level <= 0:
		return ""
	var v := float(meta_def.per_level) * level
	if meta_def.get("fmt", "flat") == "pct":
		var pc := v * 100.0
		return "+%d%%" % roundi(pc) if is_equal_approx(pc, roundf(pc)) else "+%s%%" % str(snappedf(pc, 0.1))
	return "+%s" % (str(roundi(v)) if is_equal_approx(v, roundf(v)) else str(snappedf(v, 0.01)))


## What the upgrade gives at a level, in words: "+12% damage" ("None yet" at 0).
static func meta_effect_text(meta_def: Dictionary, level: int) -> String:
	if level <= 0:
		return "None yet"
	if meta_def.has("tier_text"):  # tiered upgrades (Pandemic Strain): every tier owned, one per line
		var lines := []
		for k in mini(level, meta_def.tier_text.size()):
			lines.append(str(meta_def.tier_text[k]))
		return "\n".join(lines)
	var one := is_equal_approx(float(meta_def.get("per_level", 0.0)) * level, 1.0)
	var label: String = meta_def.get("label_one", meta_def.get("label", "")) if one else meta_def.get("label", "")
	return "%s %s" % [meta_total_text(meta_def, level), label]


## What one tier adds (tiered upgrades), else the usual effect text.
static func meta_tier_text(meta_def: Dictionary, level: int) -> String:
	if meta_def.has("tier_text") and level >= 1 and level <= meta_def.tier_text.size():
		return str(meta_def.tier_text[level - 1])
	return meta_effect_text(meta_def, level)


## Everything about a finished run that profiles, leaderboards and analytics
## need (one dictionary, no references into the World).
static func run_summary(w: World, won: bool, mode_id: String, scoring: Dictionary) -> Dictionary:
	var evolved_ids := []
	for wid in w.evolved:
		evolved_ids.append(w.evolved[wid])
	var s := {
		"mode": mode_id, "won": won, "time": w.time, "kills": w.kills, "level": w.level,
		"elites": w.elites_killed, "chests": w.chests_opened, "evolved_ids": evolved_ids,
		"conversions": w.conversions, "dashes": w.dashes, "boss_killed": w.boss_killed, "best_streak": w.best_streak,
		"outbreaks": w.outbreaks, "perfect_dodges": w.perfect_dodges,
		"virulence": int(w.bal.get("virulence", 1)),
		"kills_by_type": w.kills_by_type.duplicate(),
		"infected_pct": roundi(w.terr.infected_fraction() * 100.0) if w.terr != null else 0,
	}
	# WD D1: what the run was built with (deck size 0 = no weapon deck), and
	# each weapon's share of it (only weapons the run actually had).
	var deck: Array = w.bal.get("deck", [])
	s["deck"] = deck.duplicate()
	s["deck_size"] = deck.size()
	var weapons := {}
	for wid in w.wstats:
		weapons[wid] = {"damage": int(w.damage_by.get(wid, 0.0)), "kills": int(w.kills_by.get(wid, 0)), "evolved": w.evolved.has(wid)}
	s["weapons"] = weapons
	s["score"] = int(run_score(s, scoring) * float(w.bal.get("difficulty", {}).get("score_mult", 1.0)))
	return s


## Leaderboard score: rewards killing, surviving and the mode's own goal.
static func run_score(s: Dictionary, k: Dictionary) -> int:
	var v := float(s.kills) * float(k.per_kill) + float(s.time) * float(k.per_second)
	v += float(s.elites) * float(k.per_elite) + float(s.evolved_ids.size()) * float(k.per_evolution)
	v += float(s.infected_pct) * float(k.per_infected_pct) + float(s.conversions) * float(k.per_conversion)
	if s.boss_killed:
		v += float(k.boss)
	if s.won:
		v += float(k.win)
	return int(v)


static func metric_value(s: Dictionary, metric: String) -> int:
	match metric:
		"score":
			return int(s.score)
		"infected_pct":
			return int(s.infected_pct)
		"conversions":
			return int(s.conversions)
		"kills":
			return int(s.kills)
		"time":
			return int(s.time)
	return 0


## Cost of the next level, or -1 if maxed.
static func meta_next_cost(meta_def: Dictionary, level: int) -> int:
	if level >= meta_def.costs.size():
		return -1
	var sum := 0
	for k in range(level, mini(level + meta_step(meta_def), meta_def.costs.size())):
		sum += int(meta_def.costs[k])
	return sum


## Tiers one purchase buys (the campaign shop sells each item in about five
## steps you can feel; `bundle` is set in GameData.apply_overhaul).
static func meta_step(meta_def: Dictionary) -> int:
	return maxi(int(meta_def.get("bundle", 1)), 1)
