class_name Trophies
extends RefCounted
## Trophy Room rules (data/online.json "trophies"): achievements grouped into
## medals with bronze / silver / gold tiers, a one-time gold claim per earned
## tier (settings.trophies, so no save-version change), the cosmetic each tier
## unlocks, and which tiers a run has reached before it is recorded.
## Pure: no Nodes.

const CLAIMED := "trophies"
## Lifetime numbers that can rise during a run (the rest only at its end).
const LIVE_SUMS := ["kills", "elites", "bosses", "dashes", "conversions"]


## The medals this build shows: [{id, name, emblem, color, tiers: [{id, def,
## metal, gold}]}]. A tier whose achievement the build dropped is left out.
static func list(online: Dictionary) -> Array:
	var cfg: Dictionary = online.get("trophies", {})
	var defs := {}
	for a in online.get("achievements", []):
		defs[a.id] = a
	var out := []
	for t in cfg.get("list", []):
		var tiers := []
		for i in (t.tiers as Array).size():
			var id := str(t.tiers[i])
			if not defs.has(id):
				continue
			var metal := str(t.metals[i])
			tiers.append({"id": id, "def": defs[id], "metal": metal, "gold": int(cfg.get("gold", {}).get(metal, 0))})
		if not tiers.is_empty():
			out.append({"id": str(t.id), "name": str(t.name), "emblem": str(t.emblem), "color": str(t.color), "tiers": tiers})
	return out


static func is_claimed(p: Profile, id: String) -> bool:
	return (p.settings.get(CLAIMED, []) as Array).has(id)


## "claimed", "ready" (earned, gold waiting) or "locked".
static func state(p: Profile, id: String) -> String:
	if is_claimed(p, id):
		return "claimed"
	return "ready" if p.achievements.has(id) else "locked"


static func ready_tiers(p: Profile, trophies: Array) -> Array:
	var out := []
	for t in trophies:
		for tier in t.tiers:
			if state(p, tier.id) == "ready":
				out.append(tier)
	return out


static func ready_gold(p: Profile, trophies: Array) -> int:
	var sum := 0
	for tier in ready_tiers(p, trophies):
		sum += int(tier.gold)
	return sum


## [tiers earned, tiers in all].
static func counts(p: Profile, trophies: Array) -> Array:
	var done := 0
	var total := 0
	for t in trophies:
		total += (t.tiers as Array).size()
		done += level(p, t)
	return [done, total]


## How many of a medal's tiers are earned.
static func level(p: Profile, trophy: Dictionary) -> int:
	var n := 0
	for tier in trophy.tiers:
		if p.achievements.has(tier.id):
			n += 1
	return n


## The medal's first tier still to earn ({} when all are).
static func next_tier(p: Profile, trophy: Dictionary) -> Dictionary:
	for tier in trophy.tiers:
		if not p.achievements.has(tier.id):
			return tier
	return {}


## {trophy, tier} for an achievement id ({} if no medal holds it).
static func find(trophies: Array, id: String) -> Dictionary:
	for t in trophies:
		for tier in t.tiers:
			if tier.id == id:
				return {"trophy": t, "tier": tier}
	return {}


## Pays one earned tier's gold, once. {} if there is nothing to claim.
static func claim(p: Profile, trophies: Array, id: String, now: int) -> Dictionary:
	var f := find(trophies, id)
	if f.is_empty() or state(p, id) != "ready":
		return {}
	var done: Array = (p.settings.get(CLAIMED, []) as Array).duplicate()
	done.append(id)
	p.settings[CLAIMED] = done
	p.add_gold(int(f.tier.gold), now)
	return f.tier


static func claim_all(p: Profile, trophies: Array, now: int) -> Array:
	var out := []
	for tier in ready_tiers(p, trophies):
		var got := claim(p, trophies, str(tier.id), now)
		if not got.is_empty():
			out.append(got)
	return out


## The cosmetics that unlock on the same number as this achievement: its prize.
static func prizes(cosmetics_cfg: Dictionary, def: Dictionary) -> Array:
	var out := []
	for it in cosmetics_cfg.get("items", []):
		var u: Dictionary = it.get("unlock", {})
		if str(u.get("type", "")) in ["challenge", "prestige"] and str(u.get("stat", "")) == str(def.stat) and is_equal_approx(float(u.get("goal", 0)), float(def.goal)):
			out.append(it)
	return out


## The unearned tier closest to done, among those already started:
## {trophy, tier, have, goal} or {}.
static func closest(p: Profile, trophies: Array) -> Dictionary:
	var flat := p.flat()
	var best := {}
	var best_k := 0.0
	for t in trophies:
		var tier := next_tier(p, t)
		if tier.is_empty():
			continue
		var goal := float(tier.def.goal)
		var have := minf(float(flat.get(tier.def.stat, 0)), goal)
		var k := have / maxf(goal, 1.0)
		if k > best_k and k < 1.0:
			best_k = k
			best = {"trophy": t, "tier": tier, "have": int(have), "goal": int(goal)}
	return best


## The lifetime numbers as they will be if the run ends now (mirrors
## Profile.record_run). `run`: kills, elites, bosses, dashes, conversions,
## level, best_streak, evolved (ids), kills_by_type.
static func live_flat(flat: Dictionary, known_evolved: Dictionary, run: Dictionary) -> Dictionary:
	var out := flat.duplicate()
	for k in LIVE_SUMS:
		out[k] = int(flat.get(k, 0)) + int(run.get(k, 0))
	out["best_level"] = maxi(int(flat.get("best_level", 0)), int(run.get("level", 0)))
	out["best_streak"] = maxi(int(flat.get("best_streak", 0)), int(run.get("best_streak", 0)))
	var evolved: Array = run.get("evolved", [])
	out["evolutions"] = int(flat.get("evolutions", 0)) + evolved.size()
	var seen := known_evolved.duplicate()
	for e in evolved:
		seen[e] = true
	out["evolutions_distinct"] = seen.size()
	var by_type: Dictionary = run.get("kills_by_type", {})
	for e in by_type:
		out["kills_" + str(e)] = int(flat.get("kills_" + str(e), 0)) + int(by_type[e])
	return out


## Tier ids not yet recorded whose goal these numbers meet.
static func reached(p: Profile, trophies: Array, numbers: Dictionary) -> Array:
	var out := []
	for t in trophies:
		for tier in t.tiers:
			if not p.achievements.has(tier.id) and float(numbers.get(tier.def.stat, 0)) >= float(tier.def.goal):
				out.append(str(tier.id))
	return out
