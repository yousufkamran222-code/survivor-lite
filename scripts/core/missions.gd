class_name Missions
extends RefCounted
## Daily missions (data/missions.json). Pure rules, no Nodes.
##
## Each day gets one mission per tier, picked from the pool with a seed made
## from the date (so everyone sees the same three that day). The day's
## missions and progress live in Profile.settings["missions"] (free-form
## settings: no save-format change), as
##   {"day": "2026-11-15", "ids": [...], "progress": {id: n}, "done": [ids], "bonus": bool}
## The ids are fixed the first time a day is opened, so unlocking a mode
## mid-day doesn't reshuffle them. Runs report through record_run(); gold is
## paid at once when a mission completes (and all_bonus for the third).
##
## WD D2 (overhaul builds pass data.missions.daily, which has "groups"):
## ~10 a day in groups, templates with a weapon/mode parameter ("w_win:lash"),
## run conditions (deck_max, mode, virulence_min), Genes rewards and a
## random gold cosmetic rolled onto the day's hardest mission(s), shown in
## advance. State: {"v": 2, "day", "ids", "labels" {id: text}, "progress",
## "done", "bonus", "cosmetics" {id: cosmetic id}}. `ctx` (see Main):
## weapons (owned ids), weapon_names, mode_names, virulence (highest level
## unlocked anywhere), cosmetics (data/cosmetics.json).
##
## The campaign (2026-12-23): groups with "tiers" make three a day (easy,
## medium, hard; no stat twice), one free reroll (`reroll`), and a Daily Chest:
## the all-bonus, carrying the day's style (cosmetic_in_bonus). Every chest
## stamps the weekly track (settings.daily_chests); the week.stamps-th pays the
## week reward on top. Stamps never reset on a missed day.

const V2_STATS := ["weapon_kills", "weapon_evolved", "weapon_won"]


## The pool entries open to this player (missions needing a locked mode are skipped).
static func pool(cfg: Dictionary, open_modes: Array) -> Array:
	var out := []
	for m in cfg.get("pool", []):
		if m.has("requires") and not open_modes.has(str(m.requires)):
			continue
		out.append(m)
	return out


## The day's mission ids: one per tier (1, 2, 3...), chosen by the date.
static func pick(cfg: Dictionary, day: String, open_modes: Array) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("missions:" + day)
	var by_tier := {}
	for m in pool(cfg, open_modes):
		var t := int(m.get("tier", 1))
		if not by_tier.has(t):
			by_tier[t] = []
		by_tier[t].append(m)
	var tiers := by_tier.keys()
	tiers.sort()
	var ids := []
	for t in tiers:
		var list: Array = by_tier[t]
		ids.append(str(list[rng.randi_range(0, list.size() - 1)].id))
		if ids.size() >= int(cfg.get("per_day", 3)):
			break
	return ids


## The pool entry for a mission id; a parameterised one ("w_win:lash")
## comes back as a copy with "param" set.
static func find(cfg: Dictionary, id: String) -> Dictionary:
	var base := id.get_slice(":", 0)
	for m in cfg.get("pool", []):
		if str(m.id) == base:
			if base == id:
				return m
			var c: Dictionary = m.duplicate()
			c["param"] = id.get_slice(":", 1)
			return c
	return {}


static func is_v2(cfg: Dictionary) -> bool:
	return cfg.has("groups")


## Today's state, created (and stored in settings) on first use of the day.
static func today(p: Profile, cfg: Dictionary, day: String, open_modes: Array, ctx: Dictionary = {}) -> Dictionary:
	var st: Variant = p.settings.get("missions", {})
	var v := 2 if is_v2(cfg) else 1
	if v == 2 and st is Dictionary and str(st.get("day", "")) == day and int(st.get("v", 1)) == 2:
		if not (st.get("ids") is Array) or st.ids.any(func(id: Variant) -> bool: return find(cfg, str(id)).is_empty()):
			st = {}  # a daily from an older pool (renamed/retuned): roll the day again
		elif not st.has("claimed"):
			st["claimed"] = st.get("done", []).duplicate()  # before claiming by hand: those were paid at once
	if not (st is Dictionary) or str(st.get("day", "")) != day or int(st.get("v", 1)) != v:
		if v == 2:
			st = roll(p, cfg, day, open_modes, ctx)
		else:
			st = {"day": day, "ids": pick(cfg, day, open_modes), "progress": {}, "done": [], "bonus": false}
		p.settings["missions"] = st
	return st


## WD D2: a fresh day of grouped dailies (see the header).
static func roll(p: Profile, cfg: Dictionary, day: String, open_modes: Array, ctx: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("daily:" + day)
	var weapons: Array = ctx.get("weapons", [])
	var modes := open_modes.filter(func(m: Variant) -> bool: return str(m) != "prologue")
	var ids := []
	var labels := {}
	var used := {}  # weapons/modes already used today (spread them out)
	# WF: a new player's first day of dailies rolls only `first_day_groups`.
	# The day is fixed at the first roll (settings.missions_first; "" for
	# anyone who wasn't new then, so veterans never get a short day).
	if (cfg.has("first_day_groups") or cfg.has("first_day_ids")) and not p.settings.has("missions_first"):
		p.settings["missions_first"] = day if bool(ctx.get("new_player", false)) else ""
	var day_one := first_day(p, cfg, day)
	var only: Array = cfg.get("first_day_groups", []) if day_one else []
	var fixed: Array = cfg.get("first_day_ids", []) if day_one else []
	for id in fixed:  # the campaign's first day: three set, easy goals
		ids.append(str(id))
		labels[str(id)] = label(find(cfg, str(id)), ctx)
	var stats_today := {}  # tier groups never ask the same thing twice
	for g in cfg.groups:
		if not fixed.is_empty() or (not only.is_empty() and not only.has(str(g.id))):
			continue
		var cands := []
		for m in cfg.pool:
			if not only.is_empty() and int(m.get("tier", 1)) > int(cfg.get("first_day_max_tier", 9)):
				continue  # WF: a first day of easy ones
			if only.is_empty() and bool(m.get("first_day_only", false)):
				continue
			if _in_group(m, g) and _possible(m, open_modes, modes, weapons, int(ctx.get("virulence", 1))):
				cands.append(m)
		_shuffle(cands, rng)
		if g.has("tiers"):
			cands = cands.filter(func(m: Dictionary) -> bool: return not stats_today.has(family(m)))
		var n := int(g.get("count", 1))
		var chosen := []
		for m in cands:  # at most one hard (tier 3) mission per group...
			if chosen.size() < n and not (int(m.get("tier", 1)) >= 3 and chosen.any(func(c: Dictionary) -> bool: return int(c.get("tier", 1)) >= 3)):
				chosen.append(m)
		for m in cands:  # ...unless nothing else is left
			if chosen.size() < n and not chosen.has(m):
				chosen.append(m)
		for m in chosen:
			stats_today[family(m) if g.has("tiers") else str(m.stat)] = true
			var id := _param_id(m, modes, weapons, used, rng)
			ids.append(id)
			labels[id] = label(find(cfg, id), ctx)
	# Cosmetic rewards: random gold items you don't own, on the hardest missions.
	var cos := {}
	var items := []
	for it in Cosmetics.items(ctx.get("cosmetics", {})):
		if Cosmetics.unlock_type(it) == "gold" and not bool(it.get("paid", false)) and not Cosmetics.earned(it, p):
			items.append(str(it.id))
	items.sort()
	var order := ids.duplicate()
	order.sort_custom(func(a: String, b: String) -> bool: return int(find(cfg, a).get("tier", 1)) > int(find(cfg, b).get("tier", 1)))
	if bool(cfg.get("cosmetic_in_bonus", false)):
		order = ["all"] if int(cfg.get("cosmetic_per_day", 0)) > 0 and not day_one else []
	for k in mini(int(cfg.get("cosmetic_per_day", 0)), mini(items.size(), order.size())):
		var pick_i := rng.randi_range(0, items.size() - 1)
		cos[order[k]] = items[pick_i]
		items.remove_at(pick_i)
	return {"v": 2, "day": day, "ids": ids, "labels": labels, "progress": {}, "done": [], "claimed": [], "bonus": false, "cosmetics": cos,
		"rerolls": int(cfg.get("free_rerolls", 0))}


## What a mission really asks: "kill germs" and "kill germs with Pulse Bolt"
## are one goal, and so are winning and killing the boss (the boss ends a
## stage). Tiered days never ask a family twice.
static func family(m: Dictionary) -> String:
	var s := str(m.get("stat", ""))
	return {"weapon_kills": "kills", "boss_killed": "won", "weapon_won": "won"}.get(s, s)


static func _in_group(m: Dictionary, g: Dictionary) -> bool:
	if g.has("tiers"):
		return g.tiers.any(func(t: Variant) -> bool: return int(t) == int(m.get("tier", 1)))
	return str(m.get("group", "")) == str(g.id)


## A template's id with its weapon or mode picked ("w_kills_1500:lash").
static func _param_id(m: Dictionary, modes: Array, weapons: Array, used: Dictionary, rng: RandomNumberGenerator) -> String:
	var id := str(m.id)
	if str(m.get("weapon", "")) == "*":
		id += ":" + _spread(weapons, used, rng)
	elif str(m.get("mode", "")) == "*":
		var ok := modes.filter(func(x: Variant) -> bool: return not m.get("not_modes", []).has(x))
		id += ":" + _spread(ok, used, rng)
	return id


## The group a day's mission belongs to (the card's difficulty).
static func group_of(cfg: Dictionary, id: String) -> Dictionary:
	var m := find(cfg, id)
	for g in cfg.get("groups", []):
		if _in_group(m, g):
			return g
	return {}


## Whether `id` can be swapped for another mission today (not the set
## first-day ones: they belong to no group, so there is nothing to swap in).
static func can_reroll(cfg: Dictionary, st: Dictionary, id: String) -> bool:
	return int(st.get("rerolls", 0)) > 0 and st.get("ids", []).has(id) and not is_done(st, id) and not group_of(cfg, id).is_empty()


## Swaps one unfinished mission for another of the same difficulty.
static func reroll(p: Profile, cfg: Dictionary, st: Dictionary, id: String, open_modes: Array, ctx: Dictionary) -> bool:
	if not can_reroll(cfg, st, id):
		return false
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("reroll:%s:%s" % [str(st.day), id])
	var g := group_of(cfg, id)
	var modes := open_modes.filter(func(m: Variant) -> bool: return str(m) != "prologue")
	var weapons: Array = ctx.get("weapons", [])
	var taken := {}
	for other in st.ids:
		var om := find(cfg, str(other))
		taken[family(om) if g.has("tiers") else str(om.get("stat", ""))] = true
	var cands: Array = cfg.pool.filter(func(m: Dictionary) -> bool: return (not bool(m.get("first_day_only", false)) and _in_group(m, g)
		and not taken.has(family(m) if g.has("tiers") else str(m.stat)) and _possible(m, open_modes, modes, weapons, int(ctx.get("virulence", 1)))))
	if cands.is_empty():
		return false
	var nid := _param_id(cands[rng.randi_range(0, cands.size() - 1)], modes, weapons, {}, rng)
	var at: int = st.ids.find(id)
	st.ids[at] = nid
	if not st.has("labels"):
		st["labels"] = {}
	st.labels[nid] = label(find(cfg, nid), ctx)
	st.progress.erase(id)
	st.rerolls = int(st.rerolls) - 1
	return true


## Daily Chests opened, ever (the weekly track).
static func chests(p: Profile) -> int:
	var v: Variant = p.settings.get("daily_chests", 0)
	return int(v) if v is int or v is float else 0


## WF: whether `day` is a new player's short first day of dailies.
static func first_day(p: Profile, cfg: Dictionary, day: String) -> bool:
	return not (cfg.get("first_day_groups", []).is_empty() and cfg.get("first_day_ids", []).is_empty()) and str(p.settings.get("missions_first", "")) == day


static func _possible(m: Dictionary, open_modes: Array, modes: Array, weapons: Array, vir: int) -> bool:
	if m.has("requires") and not open_modes.has(str(m.requires)):
		return false
	if int(m.get("virulence_min", 0)) > vir:
		return false
	if str(m.get("weapon", "")) == "*" and weapons.is_empty():
		return false
	if str(m.get("mode", "")) == "*":
		for x in modes:
			if not m.get("not_modes", []).has(x):
				return true
		return false
	return true


## Fisher-Yates with our own seeded RNG (Array.shuffle uses the global one).
static func _shuffle(a: Array, rng: RandomNumberGenerator) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t: Variant = a[i]
		a[i] = a[j]
		a[j] = t


## One of `from`, preferring ones not used yet today.
static func _spread(from: Array, used: Dictionary, rng: RandomNumberGenerator) -> String:
	var fresh := from.filter(func(x: Variant) -> bool: return not used.has(str(x)))
	var src := fresh if not fresh.is_empty() else from
	var v := str(src[rng.randi_range(0, src.size() - 1)])
	used[v] = true
	return v


## The mission's text with its weapon/mode named ("Win a run in Infection").
static func label(m: Dictionary, ctx: Dictionary) -> String:
	var t := text(m)
	var prm := str(m.get("param", ""))
	if prm != "":
		t = t.replace("{weapon}", str(ctx.get("weapon_names", {}).get(prm, prm.capitalize())))
		t = t.replace("{mode}", str(ctx.get("mode_names", {}).get(prm, prm.capitalize())))
	return t


## The text shown for a mission of today's state (v2 keeps its labels).
static func title(st: Dictionary, cfg: Dictionary, id: String) -> String:
	var l: Variant = st.get("labels", {}).get(id)
	return str(l) if l != null else text(find(cfg, id))


## Progress toward one mission (clamped to its goal).
static func progress(st: Dictionary, m: Dictionary) -> int:
	return mini(int(st.get("progress", {}).get(key(m), 0)), int(m.n))


## The id today's state keeps a mission under: "w_win:lash" for one with a
## weapon/mode parameter (B-014: the page used to read "w_win" and show 0).
static func key(m: Dictionary) -> String:
	return str(m.id) + (":" + str(m.param) if m.has("param") else "")


static func is_done(st: Dictionary, id: String) -> bool:
	return st.get("done", []).has(id)


## How much one run adds to a stat (won / boss_killed count as 1, the
## evolved list as its size, a run as 1).
static func run_value(s: Dictionary, stat: String) -> int:
	match stat:
		"runs":
			return 1
		"won", "boss_killed":
			return 1 if bool(s.get(stat, false)) else 0
		"evolutions":
			return s.get("evolved_ids", []).size()
	return int(s.get(stat, 0))


## v2: whether a run counts for a mission at all (deck size, mode, Virulence).
static func run_counts(s: Dictionary, m: Dictionary) -> bool:
	if m.has("deck_max"):
		var n := int(s.get("deck_size", 0))
		if n < 1 or n > int(m.deck_max):
			return false
	if str(m.get("mode", "")) == "*" and str(s.get("mode", "")) != str(m.get("param", "")):
		return false
	if m.has("requires") and str(s.get("mode", "")) != str(m.requires):
		return false
	if m.has("in_mode") and str(s.get("mode", "")) != str(m.in_mode):  # the campaign's stage goals (runs record "classic")
		return false
	if int(s.get("virulence", 1)) < int(m.get("virulence_min", 0)):
		return false
	return true


## v2: a run's value for a mission (the weapon stats read its param).
static func mission_value(s: Dictionary, m: Dictionary) -> int:
	if not run_counts(s, m):
		return 0
	var w: Dictionary = s.get("weapons", {}).get(str(m.get("param", "")), {})
	match str(m.stat):
		"weapon_kills":
			return int(w.get("kills", 0))
		"weapon_evolved":
			return 1 if bool(w.get("evolved", false)) else 0
		"weapon_won":
			return 1 if bool(s.get("won", false)) and not w.is_empty() else 0
	return run_value(s, str(m.stat))


## Applies a finished run. Returns the missions it completed, each as
## {id, text, reward}, plus a {"id": "all", ...} entry when the day is done;
## their gold is already paid into the profile.
static func record_run(p: Profile, cfg: Dictionary, s: Dictionary, day: String, open_modes: Array, now: int, ctx: Dictionary = {}) -> Array:
	if is_v2(cfg):
		return _record_v2(p, cfg, s, day, open_modes, now, ctx)
	var st := today(p, cfg, day, open_modes)
	var prog: Dictionary = st.progress
	var done: Array = st.done
	var out := []
	for id in st.ids:
		var m := find(cfg, str(id))
		if m.is_empty() or done.has(id):
			continue
		var v := run_value(s, str(m.stat))
		if str(m.get("agg", "sum")) == "best":
			prog[id] = maxi(int(prog.get(id, 0)), v)
		else:
			prog[id] = int(prog.get(id, 0)) + v
		if int(prog[id]) >= int(m.n):
			done.append(id)
			p.add_gold(int(m.reward), now)
			out.append({"id": id, "text": text(m), "reward": int(m.reward)})
	if not bool(st.get("bonus", false)) and done.size() >= st.ids.size() and not st.ids.is_empty():
		st.bonus = true
		var b := int(cfg.get("all_bonus", 0))
		if b > 0:
			p.add_gold(b, now)
			out.append({"id": "all", "text": "All daily missions", "reward": b})
	return out


## v2: progress, rewards (gold, Genes, the rolled cosmetic) and the bonus.
## Each completed entry: {id, text, reward (gold paid), genes, cosmetic (id or "")}.
static func _record_v2(p: Profile, cfg: Dictionary, s: Dictionary, day: String, open_modes: Array, now: int, ctx: Dictionary) -> Array:
	var st := today(p, cfg, day, open_modes, ctx)
	var prog: Dictionary = st.progress
	var done: Array = st.done
	var out := []
	for id in st.ids:
		var m := find(cfg, str(id))
		if m.is_empty() or done.has(id):
			continue
		var v := mission_value(s, m)
		if str(m.get("agg", "sum")) == "best":
			prog[id] = maxi(int(prog.get(id, 0)), v)
		else:
			prog[id] = int(prog.get(id, 0)) + v
		if int(prog[id]) < int(m.n):
			continue
		done.append(id)
		if bool(cfg.get("claim_by_hand", false)):
			var e := reward_of(st, cfg, str(id))
			e["paid"] = false  # waits on the Dailies page (claim)
			out.append(e)
		else:
			out.append(claim(p, cfg, st, str(id), now, ctx))
	if not bool(st.get("bonus", false)) and done.size() >= st.ids.size() and not st.ids.is_empty():
		if bool(cfg.get("claim_by_hand", false)):
			var e := bonus_of(cfg, st)
			e["paid"] = false
			out.append(e)
		else:
			out.append(claim_bonus(p, cfg, st, now, ctx))
	return out


## What a daily pays (before claiming): {id, text, reward, genes, cosmetic}.
static func reward_of(st: Dictionary, cfg: Dictionary, id: String) -> Dictionary:
	var m := find(cfg, id)
	return {"id": id, "text": title(st, cfg, id), "reward": int(m.get("reward", 0)), "genes": int(m.get("genes", 0)),
		"cosmetic": str(st.get("cosmetics", {}).get(id, ""))}


static func bonus_of(cfg: Dictionary, st: Dictionary = {}) -> Dictionary:
	var b: Dictionary = cfg.get("all_bonus", {})
	return {"id": "all", "text": "Daily Chest", "reward": int(b.get("gold", 0)), "genes": int(b.get("genes", 0)),
		"cosmetic": str(st.get("cosmetics", {}).get("all", ""))}


static func is_claimed(st: Dictionary, id: String) -> bool:
	return st.get("claimed", []).has(id)


## Done but not claimed yet (the bonus counts as one once every daily is done).
static func unclaimed(st: Dictionary) -> Array:
	var out := []
	for id in st.get("done", []):
		if not is_claimed(st, str(id)):
			out.append(str(id))
	if bonus_ready(st):
		out.append("all")
	return out


static func bonus_ready(st: Dictionary) -> bool:
	return not bool(st.get("bonus", false)) and not st.get("ids", []).is_empty() and st.get("done", []).size() >= st.ids.size()


## Pays one finished daily (gold, Genes, its style; a style you own by now
## pays its gold price instead). Returns the paid entry ({} if not claimable).
static func claim(p: Profile, cfg: Dictionary, st: Dictionary, id: String, now: int, ctx: Dictionary) -> Dictionary:
	if not st.get("done", []).has(id) or is_claimed(st, id):
		return {}
	var e := reward_of(st, cfg, id)
	_grant_cosmetic(p, e, ctx, now)
	_pay(p, int(e.reward), int(e.genes), now)
	if not st.has("claimed"):
		st["claimed"] = []
	st.claimed.append(id)
	e["paid"] = true
	return e


## A rolled style is added (or, if owned by now, paid as its gold price).
static func _grant_cosmetic(p: Profile, e: Dictionary, ctx: Dictionary, now: int) -> void:
	var cos := str(e.get("cosmetic", ""))
	if cos == "":
		return
	var cit := Cosmetics.find(ctx.get("cosmetics", {}), cos)
	if p.cosmetics.has(cos) or (not cit.is_empty() and Cosmetics.earned(cit, p)):
		e.reward = int(e.reward) + Cosmetics.cost(cit)
		e.cosmetic = ""
	else:
		p.cosmetics[cos] = now


static func claim_bonus(p: Profile, cfg: Dictionary, st: Dictionary, now: int, ctx: Dictionary = {}) -> Dictionary:
	if not bonus_ready(st):
		return {}
	st.bonus = true
	var e := bonus_of(cfg, st)
	_grant_cosmetic(p, e, ctx, now)
	var week: Dictionary = cfg.get("week", {})
	if not week.is_empty():
		var n := chests(p) + 1
		p.settings["daily_chests"] = n
		if n % maxi(int(week.get("stamps", 7)), 1) == 0:
			e.reward = int(e.reward) + int(week.get("gold", 0))
			e.genes = int(e.genes) + int(week.get("genes", 0))
			e["week"] = true
	_pay(p, int(e.reward), int(e.genes), now)
	e["paid"] = true
	return e


## Claims everything waiting (dailies, then the bonus). Returns the paid entries.
static func claim_all(p: Profile, cfg: Dictionary, st: Dictionary, now: int, ctx: Dictionary) -> Array:
	var out := []
	for id in st.get("done", []).duplicate():
		var e := claim(p, cfg, st, str(id), now, ctx)
		if not e.is_empty():
			out.append(e)
	var b := claim_bonus(p, cfg, st, now, ctx)
	if not b.is_empty():
		out.append(b)
	return out


static func _pay(p: Profile, gold: int, genes: int, now: int) -> void:
	if gold > 0:
		p.add_gold(gold, now)
	if genes > 0:
		p.genes += genes
		p.stats.genes_earned = int(p.stats.genes_earned) + genes
		p.updated_at = now


## Gold + Genes a list of record_run / claim entries paid (soak/tests;
## entries still waiting to be claimed count nothing).
static func paid(entries: Array) -> Array:
	var g := 0
	var n := 0
	for e in entries:
		if not bool(e.get("paid", true)):
			continue
		g += int(e.get("reward", 0))
		n += int(e.get("genes", 0))
	return [g, n]


## "Kill 300 germs" (the goal number goes into %d).
static func text(m: Dictionary) -> String:
	var t := str(m.get("text", m.id))
	if not t.contains("%d"):
		return t
	return t.replace("%d", Cosmetics._thousands(int(m.n))).replace("%%", "%")


## Missions done today / per day.
static func done_count(st: Dictionary) -> int:
	return st.get("done", []).size()
