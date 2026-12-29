class_name GameData
extends RefCounted
## Loads the JSON tables in res://data and validates cross-references.
## Every tunable number lives in data/, never in code.

const FILES := ["balance", "enemies", "upgrades", "waves", "meta", "evolutions", "modes", "online", "towers", "hints", "difficulty", "lab", "cosmetics", "onboarding", "missions", "guide", "stages", "daily", "items"]
const VIRULENCE_MODS := ["enemy_speed_mult", "knock_resist_add", "budget_mult", "ranged_weight_mult", "shot_speed_mult", "iframes_mult",
	"final_minute_s", "breather_mult", "boss_time_s", "boss_burst_mult", "damage_taken_mult", "enemy_hp_mult"]


static func load_all(dir: String = "res://data") -> Dictionary:
	var out := {}
	for f in FILES:
		out[f] = load_json("%s/%s.json" % [dir, f])
	return out


static func load_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		push_error("GameData: missing %s" % path)
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed == null:
		push_error("GameData: invalid JSON in %s" % path)
		return {}
	return parsed


## A copy of the game data with a game mode's overrides deep-merged into
## balance. Unknown mode ids return an unmodified copy.
static func apply_mode(d: Dictionary, mode_id: String) -> Dictionary:
	var out := d.duplicate(true)
	for m in d.get("modes", []):
		if m.id == mode_id:
			_merge(out.balance, m.get("overrides", {}))
			out.balance["mode_id"] = mode_id
			# Per-mode spawn mix: {"spitter": 3.75} sets that enemy's weight in
			# the timed-mode spawn pool (waves.pool).
			var sw: Dictionary = m.get("spawn_weights", {})
			for row in out.waves.get("pool", []):
				if sw.has(row.enemy):
					row["weight"] = float(sw[row.enemy])
	return out


## Experimental overhaul campaign (data/stages.json): true when the build
## plays stages instead of modes + Virulence (overhaul builds only).
static func campaign_on(d: Dictionary) -> bool:
	return bool(d.balance.get("overhaul_on", false)) and bool(d.get("stages", {}).get("enabled", false)) and not stage_list(d).is_empty()


## The campaign's wording: stage-worded unlock texts and achievements (ones it
## can't reach, "campaign": false, are dropped), and "Difficulty" for the side
## modes' levels.
static func apply_campaign_wording(d: Dictionary) -> void:
	d.difficulty.name = "Difficulty"  # the side modes' levels
	for it in d.cosmetics.get("items", []):
		var u: Dictionary = it.get("unlock", {})
		if it.has("unlock") and u.has("campaign_text"):
			u["text"] = u.campaign_text
		if u.has("campaign_goal"):  # stages are crowded: a first run chained 700 kills, so all three streak prizes fell at once
			if u.has("campaign_stat"):  # B-020: a goal the campaign can't reach (one-weapon decks, the old tutorial's medal) becomes one it can
				u["or_stat"] = u.stat
				u["or_goal"] = u.goal
				u["stat"] = u.campaign_stat
			u["goal"] = u.campaign_goal
		if it.has("campaign_desc"):
			it["desc"] = it.campaign_desc
	var out := []
	for a in d.online.achievements:
		if not bool(a.get("campaign", true)):
			continue
		var c: Dictionary = a.duplicate()
		c["name"] = a.get("campaign_name", a.name)
		c["desc"] = a.get("campaign_desc", a.desc)
		c["goal"] = a.get("campaign_goal", a.goal)
		out.append(c)
	d.online.achievements = out


static func stage_list(d: Dictionary) -> Array:
	var base: Array = d.get("stages", {}).get("stages", [])
	var rl: Dictionary = d.get("stages", {}).get("relapse", {})
	if rl.is_empty() or not bool(rl.get("enabled", true)):
		return base
	return base + relapse_list(d)


## Round 2 (replay): after the last organ, each organ again as a RELAPSE
## (stages.json relapse): the same stage with ramp_add more steps on the
## difficulty ladder, gold x gold_mult, no weapon unlock. Stage indices go on
## from the base list (the Wound's Relapse is stage 6 = Classic Virulence 6).
static func relapse_list(d: Dictionary) -> Array:
	var cmp: Dictionary = d.get("stages", {})
	var rl: Dictionary = cmp.get("relapse", {})
	var out := []
	var base: Array = cmp.get("stages", [])
	for k in base.size():
		var st: Dictionary = base[k].duplicate(true)
		st["id"] = "relapse_" + str(st.id)
		st["name"] = str(rl.get("prefix", "RELAPSE")) + ": " + str(st.name).trim_prefix("THE ")
		if rl.has("ramp_base"):  # a gentle climb from just past the Brain (ramp steps compound)
			st["ramp"] = float(rl.ramp_base) + float(rl.get("ramp_step", 0.5)) * k
		else:
			st["ramp"] = float(st.get("ramp", 0.0)) + float(rl.get("ramp_add", 4.0))
		st["unlock_weapon"] = ""
		st["relapse"] = true
		st["base_index"] = k
		st["desc"] = str(rl.get("desc", "The infection is back, and stronger."))
		if rl.has("germs"):
			st["germs"] = rl.germs.duplicate(true)
		if rl.has("boss_s_add"):
			st["boss_s"] = float(st.get("boss_s", 240)) + float(rl.boss_s_add)
		var cbs: Array = st.get("curveballs", []).duplicate()
		for id in rl.get("curveballs_add", []):
			if not cbs.has(id):
				cbs.append(id)
		st["curveballs"] = cbs
		out.append(st)
	return out


static func stage_def(d: Dictionary, idx: int) -> Dictionary:
	var l := stage_list(d)
	if l.is_empty():
		return {}
	return l[clampi(idx, 0, l.size() - 1)]


## A copy of the game data set up for one campaign stage (0-based): Classic,
## the campaign's and the stage's own overrides, its spawn mix, the shared
## difficulty ladder (ramp steps + mods + curveballs), its boss (name,
## colour, arrival time). balance.stage = idx.
static func apply_stage(d: Dictionary, idx: int) -> Dictionary:
	var st := stage_def(d, idx)
	idx = clampi(idx, 0, maxi(stage_list(d).size() - 1, 0))
	var out := apply_mode(d, str(st.get("mode", "classic")))
	var cmp: Dictionary = d.get("stages", {})
	_merge(out.balance, cmp.get("overrides", {}).duplicate(true))
	_merge(out.balance, st.get("overrides", {}).duplicate(true))
	if not bool(st.get("relapse", false)):  # the first pass is gentler than the Relapse of the same organ
		_merge(out.balance, st.get("first_overrides", {}).duplicate(true))
	else:  # the second pass keeps some cushion (a bare jump was a wall: sweep B1)
		_merge(out.balance, cmp.get("relapse", {}).get("overrides", {}).duplicate(true))
	if cmp.has("budget_curve"):
		out.waves["budget_curve"] = cmp.budget_curve.duplicate(true)
	if st.has("budget_curve"):  # a stage's own curve (critic round 7: the Wound's first 30 s outgrew a fresh kit)
		out.waves["budget_curve"] = st.budget_curve.duplicate(true)
	_merge(out.waves, cmp.get("waves_overrides", {}).duplicate(true))  # e.g. no final minute: a stage ends on its boss
	for ev in cmp.get("opening", []):  # a ring right away, so the first kill comes in seconds
		out.waves.events.append(ev.duplicate(true))
	var sw: Dictionary = st.get("spawn_weights", {})
	for row in out.waves.get("pool", []):
		if sw.has(row.enemy):
			row["weight"] = float(sw[row.enemy])
	for g in st.get("germs", []):  # the stage's special germs: one alone first, then in the mix
		if g.has("at"):
			out.waves.events.append({"t": float(g.at), "enemy": g.enemy, "count": 1, "pattern": "single"})
		out.waves.get_or_add("timed", []).append({"enemy": g.enemy, "from": float(g.from), "every_s": float(g.every_s)})
	for id in cmp.get("elite_affixes", {}):  # elite powers only the campaign has
		if idx + 1 >= int(cmp.elite_affixes[id].get("from_stage", 1)) and out.waves.has("elites"):
			out.waves.elites.affixes[id] = cmp.elite_affixes[id].duplicate(true)
	var ids := []
	for id in st.get("curveballs", []):
		if d.get("difficulty", {}).get("curveballs", {}).has(str(id)):
			ids.append(str(id))
	_apply_ladder(d, out, idx + 1, st.get("mods", {}), float(st.get("ramp", 0.0)), ids, float(st.get("cb_dmg", 1.0)))
	var bs: Dictionary = st.get("boss", {})
	for e in out.enemies:
		if e.behavior == "boss":
			if bs.has("name"):
				e["name"] = str(bs.name)
			if bs.has("color"):
				e["color"] = str(bs.color)
			if bs.has("min_life_s"):
				e["min_life_s"] = float(bs.min_life_s)  # the boss's HP floor in seconds of your single-target DPS
			if cmp.has("boss_radius"):
				e["radius"] = float(cmp.boss_radius)  # campaign: a boss reads as a boss next to elites
			if bs.has("sprite"):
				e["sprite"] = str(bs.sprite)  # her own silhouette (assets/processed/overhaul/boss_df_<sprite>.png)
			if bs.has("intro"):
				e["intro"] = str(bs.intro)  # the line under her name card
			if bs.has("sig"):
				e["sig"] = bs.sig.duplicate(true)  # her signature move (World._boss_signature)
	if st.get("trait") is Dictionary:
		out.balance["trait"] = st.trait.duplicate(true)  # the organ's own germ (World "Organ traits")
	if st.get("hazard") is Dictionary:
		out.balance["hazard"] = st.hazard.duplicate(true)  # the organ's arena hazard (World "Organs")
	if out.balance.has("overhaul") and bs.has("color"):
		out.balance.overhaul.get("enemy_colors", {})["boss"] = str(bs.color)
	if st.has("boss_s"):
		out.balance.economy["distance_s"] = float(st.boss_s)
		for ev in out.waves.events:
			if str(ev.enemy) == "boss":
				ev["t"] = float(st.boss_s)
	if bool(st.get("relapse", false)):
		var gm := float(cmp.get("relapse", {}).get("gold_mult", 1.0))
		out.balance.economy["mode_gold_mult"] = float(out.balance.economy.get("mode_gold_mult", 1.0)) * gm
	out.balance["stage"] = idx
	out.balance["stage_id"] = str(st.get("id", ""))
	return out


## Today's Strain (data/daily.json): a copy of the game data for the day's
## endless match (`plan` = Daily.plan). Built like a stage: Classic, the
## campaign's shared overrides, the daily's own, then the organ (hazard and
## trait), the two rules and the power. World reads balance.daily.
static func apply_daily(d: Dictionary, plan: Dictionary) -> Dictionary:
	var cfg: Dictionary = d.daily
	var out := apply_mode(d, "classic")
	var cmp: Dictionary = d.stages
	var st: Dictionary = cmp.stages[int(plan.organ)]
	_merge(out.balance, cmp.get("overrides", {}).duplicate(true))
	_merge(out.balance, cfg.overrides.duplicate(true))
	out.waves["budget_curve"] = cfg.budget_curve.duplicate(true)
	_merge(out.waves, cmp.get("waves_overrides", {}).duplicate(true))
	_merge(out.waves, cfg.waves_overrides.duplicate(true))
	var sw: Dictionary = st.get("spawn_weights", {})
	for row in out.waves.pool:
		row["from"] = float(cfg.pool_from.get(row.enemy, 0.0))
		if sw.has(row.enemy):
			row["weight"] = float(sw[row.enemy])
	out.waves["timed"] = cfg.timed.duplicate(true)
	for id in cmp.get("elite_affixes", {}):
		out.waves.elites.affixes[id] = cmp.elite_affixes[id].duplicate(true)
	var cbs := []
	var symptoms := []
	for r in plan.rules:
		_merge(out.balance, r.get("balance", {}).duplicate(true))
		_merge(out.waves, r.get("waves", {}).duplicate(true))
		if r.has("curveball"):
			cbs.append(str(r.curveball))
		if r.has("symptom"):
			symptoms.append(str(r.symptom))
		if r.has("timed"):
			out.waves.timed = out.waves.timed.filter(func(t: Dictionary) -> bool: return t.enemy != r.timed.enemy)
			out.waves.timed.append(r.timed.duplicate(true))
	_apply_ladder(d, out, int(cfg.level), {}, float(cfg.ramp), cbs, 1.0)
	if symptoms.is_empty():
		out.balance.symptoms["from_virulence"] = 99
	else:
		out.balance.symptoms["from_virulence"] = 0
		out.balance.symptoms["events"] = out.balance.symptoms.events.filter(func(e: Dictionary) -> bool: return symptoms.has(str(e.id)))
	if st.get("trait") is Dictionary:
		out.balance["trait"] = st.trait.duplicate(true)
	if st.get("hazard") is Dictionary:
		out.balance["hazard"] = st.hazard.duplicate(true)
	var power: Dictionary = plan.power
	_merge(out.balance, power.get("balance", {}).duplicate(true))
	_merge(out.lab.tuning, power.get("tuning", {}).duplicate(true))
	apply_deck(out, plan.deck)
	for e in out.enemies:
		if e.behavior == "boss" and cmp.has("boss_radius"):
			e["radius"] = float(cmp.boss_radius)
	var bosses := []
	for k in plan.bosses:
		bosses.append(cmp.stages[int(k)].get("boss", {}).duplicate(true))
	out.balance["daily"] = {"seed": int(plan.seed), "power": power, "second": str(plan.second), "second_level": int(cfg.cell.second_level),
		"free_rerolls": int(cfg.cell.free_rerolls), "script": cfg.script, "pieces": cfg.pieces, "timeline": Daily.timeline(cfg, int(plan.seed)),
		"boss_every_s": float(cfg.boss_every_s), "bosses": bosses, "speed": cfg.speed, "growth": cfg.growth}
	out.balance["stage"] = int(plan.organ)
	out.balance["stage_id"] = "daily"
	return out


## The weapons a campaign run may offer: the base four, each cleared stage's
## unlock, and any weapon bought in the old Arsenal (owned stays owned).
static func stage_weapons(d: Dictionary, cleared: int, bought: Array) -> Array:
	var out: Array = d.get("stages", {}).get("base_weapons", []).duplicate()
	var l := stage_list(d)
	for k in mini(cleared, l.size()):
		var w := str(l[k].get("unlock_weapon", ""))
		if w != "" and not out.has(w):
			out.append(w)
	for w in bought:
		if not out.has(str(w)):
			out.append(str(w))
	return out


## The weapon deck (crazygamesv2 V3, Arsenal): a run offers only these
## weapons and starts with the first. Empty = no change (every weapon).
static func apply_deck(d: Dictionary, deck: Array) -> void:
	if deck.is_empty():
		return
	d.balance["deck"] = deck.duplicate()
	d.balance["start_weapon"] = str(deck[0])


## Store builds (the Play AAB is exported with the custom feature "store"):
## developer tools, the perf readout and test invincibility are forced off,
## whatever balance.json says, so a playtest setting can never ship.
static func apply_store_build(d: Dictionary, store: bool) -> void:
	if not store:
		return
	var dbg: Dictionary = d.balance.get("debug", {})
	dbg["dev_tools"] = false
	dbg["show_perf"] = false
	dbg["invincible"] = false
	d.balance["debug"] = dbg


## The CrazyGames web build (export preset "CrazyGames", custom feature
## "crazygames"): the same debug flags as a store build are forced off, so the
## portal never gets dev tools. Its own settings live in balance.crazygames
## (read by Main only on that build). docs/CRAZYGAMES_PLAN.md.
static func apply_crazygames_build(d: Dictionary, crazygames: bool) -> void:
	apply_store_build(d, crazygames)


## The overhaul toggle (balance.overhaul, docs/CRAZYGAMES_PLAN.md Phase Q/R):
## on in the CrazyGames build, and in every build once
## balance.overhaul.all_builds is true (Yousuf: one switch after approval).
## Anything the overhaul changes must be gated on this, not on `crazygames`.
static func overhaul_on(d: Dictionary, crazygames: bool) -> bool:
	return crazygames or bool(d.balance.get("overhaul", {}).get("all_builds", false))


## With the overhaul on: balance.overhaul.presentation (juice + palette:
## bigger shots and kill pops, colours; never gameplay) is merged into the
## balance and overhaul.enemy_colors replace the germ colours (visual only).
## Sets balance.overhaul_on, which the view reads to pick the overhaul art.
## The sims never call this.
static func apply_overhaul(d: Dictionary, on: bool) -> void:
	d.balance["overhaul_on"] = on
	if not on:
		return
	if d.has("difficulty"):
		d.difficulty["curveballs_on"] = true  # crazygamesv3 W6: Virulence curveballs (apply_virulence)
	var ov: Dictionary = d.balance.get("overhaul", {})
	_merge(d.balance, ov.get("presentation", {}).duplicate(true))
	# crazygamesv2 V2: gameplay changes per mode (merged into that mode's
	# overrides, so apply_mode picks them up; the sims use --overhaul).
	var mo: Dictionary = ov.get("mode_overrides", {})
	for m in d.get("modes", []):
		if mo.has(m.id):
			if not m.has("overrides"):
				m["overrides"] = {}
			_merge(m.overrides, mo[m.id].duplicate(true))
	# crazygamesv2 V3: staged unlocks that only exist with the overhaul (the
	# ARSENAL tile), so other builds never announce them.
	for u in ov.get("unlocks", []):
		if not d.onboarding.unlocks.any(func(x: Dictionary) -> bool: return x.id == u.id):
			d.onboarding.unlocks.append(u.duplicate(true))
	# Disinfection first (2026-11-30): unlock patches ({id: {key: value}}, null
	# removes a key) and the mode a fresh player starts in.
	var up: Dictionary = ov.get("unlock_patch", {})
	for u in d.onboarding.unlocks:
		for k in up.get(u.id, {}):
			if up[u.id][k] == null:
				u.erase(k)
			else:
				u[k] = up[u.id][k]
	# 2026-12-09: the low-health safety net (balance.safety_net, World._hurt).
	if ov.has("devour") and d.balance.has("devour"):
		_merge(d.balance.devour, ov.devour.duplicate(true))
	if ov.has("safety_net") and d.balance.has("safety_net"):
		_merge(d.balance.safety_net, ov.safety_net.duplicate(true))
	# WF: a simple first session (hidden locks, compact results, see Onboarding).
	var fs: Dictionary = ov.get("first_session", {})
	d.onboarding["hide_locked"] = bool(fs.get("hide_locked", false))
	d.onboarding["first_session_runs"] = int(fs.get("runs", 0))
	if ov.has("default_mode"):
		d.balance["default_mode"] = str(ov.default_mode)
	_overhaul_evolutions(d, ov.get("evolution", {}))
	var steps := int(d.get("stages", {}).get("shop_steps", 0))
	if steps > 0 and bool(d.get("stages", {}).get("enabled", false)):
		for m in d.get("meta", []):
			if not m.has("tier_text") and m.costs.size() > steps:
				m["bundle"] = ceili(m.costs.size() / float(steps))
		var cheap: Dictionary = d.get("stages", {}).get("shop_costs", {})  # {shop id: its first tiers' prices}
		for m in d.get("meta", []):
			var first: Array = cheap.get(str(m.id), [])
			for k in mini(first.size(), m.costs.size()):
				m.costs[k] = first[k]
	_overhaul_lab(d, ov.get("lab", {}))
	# Balance pass B3: weapon numbers ({upgrade id: patch}, {evolution id: patch};
	# deep-merged, so a "levels" / "desc" list replaces the whole list).
	var wt: Dictionary = ov.get("weapon_tuning", {})
	for u in d.upgrades:
		if wt.get("upgrades", {}).has(u.id):
			_merge(u, wt.upgrades[u.id].duplicate(true))
	for ev in d.evolutions:
		if wt.get("evolutions", {}).has(ev.id):
			_merge(ev, wt.evolutions[ev.id].duplicate(true))
	var cols: Dictionary = ov.get("enemy_colors", {})
	for e in d.get("enemies", []):
		if cols.has(e.id):
			e["color"] = cols[e.id]
	# crazygamesv2 V0: the white-cell wording. overhaul.text maps an exact
	# player-facing string to its replacement, in every data file (the
	# overhaul's own blocks included) and, via text(), in code-built labels.
	var txt: Dictionary = ov.get("text", {})
	if not txt.is_empty():
		d.balance["ui_text"] = txt
		var scoped: Dictionary = ov.get("text_in", {})  # {data file: {string: new}} for words that differ by file
		for k in d:
			var t := txt
			if scoped.has(k):
				t = txt.duplicate()
				t.merge(scoped[k], true)
			_retext(d[k], t)


## crazygamesv3 W9: the Lab rework (balance.overhaul.lab): node patches
## (deep-merged), replacement nodes (the old node is refunded through
## lab.retired by Profile.migrate_lab), tuning and Gene changes.
static func _overhaul_lab(d: Dictionary, cfg: Dictionary) -> void:
	if cfg.is_empty() or not d.has("lab"):
		return
	var patches: Dictionary = cfg.get("nodes", {})
	var repl: Dictionary = cfg.get("replace", {})
	if not d.lab.has("retired"):
		d.lab["retired"] = {}
	for b in d.lab.branches:
		for k in b.nodes.size():
			var n: Dictionary = b.nodes[k]
			if repl.has(n.id):
				d.lab.retired[n.id] = n.costs.duplicate()
				b.nodes[k] = repl[n.id].duplicate(true)
			elif patches.has(n.id):
				_merge(n, patches[n.id].duplicate(true))
	_merge(d.lab.tuning, cfg.get("tuning", {}).duplicate(true))
	_merge(d.lab.genes, cfg.get("genes", {}).duplicate(true))
	_merge(d.lab.abilities, cfg.get("abilities", {}).duplicate(true))


## crazygamesv2 balance pass 1: the new weapons' evolution upgrades join the
## shop, and every evolution upgrade keeps shop_tiers tiers to buy: the first
## free_tiers of the old list are everyone's (moved into base_power). A save's
## level still counts bought tiers, so old overhaul saves keep (or gain) power;
## levels above the new cap count as the cap (Progression.meta_bonus clamps).
static func _overhaul_evolutions(d: Dictionary, cfg: Dictionary) -> void:
	if cfg.is_empty():
		return
	for m in cfg.get("shop", []):
		if not d.meta.any(func(x: Dictionary) -> bool: return x.id == m.id):
			d.meta.append(m.duplicate(true))
	if not bool(cfg.get("needs_partner", true)):  # balance pass B2: the maxed weapon alone evolves
		for ev in d.evolutions:
			ev["requires"] = ""
	var free_cfg: Dictionary = cfg.get("free_tiers", {})
	var tiers := int(cfg.get("shop_tiers", 0))
	for m in d.meta:
		if not str(m.stat).begins_with("evo_"):
			continue
		var w := str(m.stat).trim_prefix("evo_")
		var free := int(free_cfg.get(w, free_cfg.get("default", 0)))
		var costs: Array = m.costs
		m["costs"] = costs.slice(free, free + tiers if tiers > 0 else costs.size())
		for ev in d.evolutions:
			if ev.weapon == w:
				ev["base_power"] = float(ev.get("base_power", 1.0)) + float(m.per_level) * free


## Shop items the player can see: an item tied to a bought weapon ("weapon",
## the overhaul's evolution upgrades) shows once that weapon is owned.
## The mode a fresh player starts in and the fallback while the saved one is
## locked: Classic, or Disinfection with the overhaul (overhaul.default_mode).
static func default_mode(d: Dictionary) -> String:
	return str(d.balance.get("default_mode", "classic"))


static func shop_items(d: Dictionary, p: Profile) -> Array:
	var camp := campaign_on(d)
	var cut := []  # campaign: items for a side mode that isn't open yet
	if camp:
		var needs: Dictionary = d.get("stages", {}).get("shop_with", {})
		for id in needs:
			if not Campaign.feature_open(d, p, str(needs[id]), p.virulence_cleared("classic")):
				cut.append(id)
	return d.meta.filter(func(m: Dictionary) -> bool:
		if camp and str(m.stat).begins_with("evo_"):
			# Campaign: an evolution's upgrade shows once you have seen that evolution (critic
			# round 2), whether the weapon came from a stage or the old Arsenal.
			var wid := str(m.stat).trim_prefix("evo_")
			return not cut.has(str(m.id)) and (int(p.meta_levels.get(m.id, 0)) > 0 or int(p.stats.get("weapon_stats", {}).get(wid, {}).get("evolutions", 0)) > 0)
		return not cut.has(str(m.id)) and (not m.has("weapon") or Arsenal.owns(d.upgrades, p, str(m.weapon))))


static func _retext(x, txt: Dictionary) -> void:
	if x is Dictionary:
		for k in x.keys():  # wording used as a key (crazygames.desktop_text) follows too
			if k is String and txt.has(k) and not x.has(txt[k]):
				x[txt[k]] = x[k]
				x.erase(k)
		for k in x:
			var v = x[k]
			if v is String:
				if txt.has(v) and not (k is String and str(k).begins_with("_")):
					x[k] = txt[v]
			elif (v is Dictionary or v is Array) and not is_same(v, txt) and not (k is String and k in ["text", "text_in", "ui_text"]):
				_retext(v, txt)
	elif x is Array:
		for i in x.size():
			var v = x[i]
			if v is String:
				if txt.has(v):
					x[i] = txt[v]
			elif v is Dictionary or v is Array:
				_retext(v, txt)


## A code-built label with the overhaul's wording (balance.ui_text, set by
## apply_overhaul); the string itself everywhere else.
static func text(b: Dictionary, s: String) -> String:
	return str(b.get("ui_text", {}).get(s, s))


## True on the CrazyGames build (custom feature "crazygames"), or when the game
## is started with the user argument `-- --crazygames` (desktop playtests and
## tools/ui_shots.gd; exported builds never get user arguments).
static func is_crazygames() -> bool:
	return OS.has_feature("crazygames") or "--crazygames" in OS.get_cmdline_user_args()


## The web build (OS feature "web"): balance.web is merged in (lower visual
## caps only; gameplay numbers are never in it).
static func apply_web_build(d: Dictionary, web: bool) -> void:
	if web and d.balance.has("web"):
		_merge(d.balance, d.balance.web)


## The Patient Zero prologue (data/onboarding.json): its base mode, then its
## own balance overrides and waves overrides (no scripted events, no
## timed elites: its beats spawn those). mode_id = "prologue".
## `extra` (with the overhaul on, Main passes balance.overhaul.prologue) adds its
## own overrides / waves_overrides on top; every other caller passes nothing.
static func apply_prologue(d: Dictionary, extra: Dictionary = {}) -> Dictionary:
	var pc: Dictionary = d.get("onboarding", {}).get("prologue", {})
	var out := apply_mode(d, str(pc.get("base_mode", "classic")))
	_merge(out.balance, pc.get("overrides", {}).duplicate(true))
	_merge(out.waves, pc.get("waves_overrides", {}).duplicate(true))
	_merge(out.balance, extra.get("overrides", {}).duplicate(true))
	_merge(out.waves, extra.get("waves_overrides", {}).duplicate(true))
	out.balance["mode_id"] = "prologue"
	return out


## The prologue's beat list, with `extra.beats` ({beat id: fields}) merged
## into the matching beats (CrazyGames: silent beats, shorter lines, bigger
## spawns). A copy: data.onboarding is never changed.
## The overhaul's hot start (balance.overhaul.hot_start, Phase R4): a short
## action opening played on a first launch instead of Patient Zero. A copy.
static func hot_start_beats(d: Dictionary) -> Array:
	return d.get("balance", {}).get("overhaul", {}).get("hot_start", {}).get("beats", []).duplicate(true)


static func prologue_beats(d: Dictionary, extra: Dictionary = {}) -> Array:
	var out: Array = d.get("onboarding", {}).get("prologue", {}).get("beats", []).duplicate(true)
	var over: Dictionary = extra.get("beats", {})
	for b in out:
		if over.has(str(b.get("id", ""))):
			_merge(b, over[str(b.id)].duplicate(true))
	return out


## Virulence (data/difficulty.json): level N stacks the modifiers of levels
## 2..N on a mode-applied copy of the data. *_mult multiply, *_add add, and
## the *_s times take the earliest. Also sets balance.virulence and the
## gold/score multipliers. Level 1 changes nothing.
static func virulence_mods(d: Dictionary, level: int) -> Dictionary:
	var m := {}
	var levels: Array = d.get("difficulty", {}).get("levels", [])
	for k in range(1, mini(level, levels.size())):
		var mods: Dictionary = levels[k].get("mods", {})
		for key in mods:
			var v := float(mods[key])
			if key.ends_with("_mult"):
				m[key] = float(m.get(key, 1.0)) * v
			elif key.ends_with("_add"):
				m[key] = float(m.get(key, 0.0)) + v
			else:
				m[key] = minf(float(m.get(key, INF)), v)
	return m


static func apply_virulence(d: Dictionary, level: int) -> Dictionary:
	var out := d.duplicate(true)
	var levels: Array = d.get("difficulty", {}).get("levels", [])
	level = clampi(level, 1, maxi(levels.size(), 1))
	var m := virulence_mods(d, level)
	var steps := (level - 1) * float(d.difficulty.get("ramp_scale", {}).get(str(out.balance.get("mode_id", "")), 1.0))
	var cb_ids := []
	var cb_dmg := 1.0
	if bool(d.difficulty.get("curveballs_on", false)):
		cb_ids = curveballs_at(d, level, str(out.balance.get("mode_id", "")))
		for k in range(1, level):
			cb_dmg *= float(levels[k].get("curveball_dmg_mult", 1.0))
	_apply_ladder(d, out, level, m, steps, cb_ids, cb_dmg)
	return out


## The shared difficulty step (Virulence levels and campaign stages): `m` =
## the modifiers (VIRULENCE_MODS keys), `steps` = how many compounding HP /
## damage ramp steps, `cb_ids` = the curveball rules, `cb_dmg` = their damage
## offset. Changes `out` in place.
static func _apply_ladder(d: Dictionary, out: Dictionary, level: int, m: Dictionary, steps: float, cb_ids: Array, cb_dmg: float) -> void:
	var b: Dictionary = out.balance
	var w: Dictionary = out.waves
	if not b.has("difficulty"):
		b["difficulty"] = {}
	var diff: Dictionary = b.difficulty
	var mode_hp := float(diff.get("enemy_hp_mult", 1.0))
	b["virulence"] = level
	diff["gold_mult"] = 1.0 + float(d.difficulty.get("gold_per_level", 0.0)) * (level - 1)
	diff["score_mult"] = 1.0 + float(d.difficulty.get("score_per_level", 0.0)) * (level - 1)
	for key in ["enemy_speed_mult", "shot_speed_mult", "damage_taken_mult", "enemy_hp_mult"]:
		if m.has(key):
			diff[key] = float(diff.get(key, 1.0)) * float(m[key])
	# The base ramp under every level's own modifier: tougher, harder-hitting
	# germs (and Mother Cell), compounding per level (gentle early, steep late).
	# Per-mode strength (Nucleus already scales enemies per wave, so it ramps less).
	var hp_ramp := pow(float(d.difficulty.get("hp_growth", 1.0)), steps)
	var dmg_ramp := pow(float(d.difficulty.get("damage_growth", 1.0)), steps)
	if steps > 0.0:
		diff["enemy_hp_mult"] = float(diff.get("enemy_hp_mult", 1.0)) * hp_ramp
		diff["damage_taken_mult"] = float(diff.get("damage_taken_mult", 1.0)) * dmg_ramp
		diff["boss_hp_mult"] = float(diff.get("boss_hp_mult", 1.0)) * hp_ramp
	# The part of enemy HP that Virulence added (the dash family divides it
	# back out: it keeps up with in-run growth, not with the ladder).
	diff["virulence_hp_mult"] = float(diff.get("enemy_hp_mult", 1.0)) / maxf(mode_hp, 0.0001)
	if m.has("knock_resist_add"):
		diff["knock_resist_add"] = float(m.knock_resist_add)
	if m.has("budget_mult"):
		for p in w.budget_curve:
			p[1] = float(p[1]) * float(m.budget_mult)
		for wv in w.get("defense", {}).get("waves", []):
			wv["budget"] = float(wv.budget) * float(m.budget_mult)
	if m.has("ranged_weight_mult"):
		var ranged := {}
		for e in out.enemies:
			if e.behavior == "ranged":
				ranged[e.id] = true
		for p in w.pool:
			if ranged.has(p.enemy):
				p["weight"] = float(p.weight) * float(m.ranged_weight_mult)
	if m.has("iframes_mult"):
		b.player["iframes_s"] = float(b.player.iframes_s) * float(m.iframes_mult)
	if m.has("final_minute_s"):
		w["final_minute_s"] = minf(float(w.get("final_minute_s", INF)), float(m.final_minute_s))
		if w.has("elites"):
			w.elites["final_from_s"] = minf(float(w.elites.get("final_from_s", INF)), float(m.final_minute_s))
	if m.has("breather_mult") and b.has("defense"):
		for key in ["breather_s", "boss_breather_s", "first_breather_s"]:
			if b.defense.has(key):
				b.defense[key] = float(b.defense[key]) * float(m.breather_mult)
	if m.has("boss_time_s"):
		for ev in w.events:
			if ev.enemy == "boss":
				ev["t"] = minf(float(ev.t), float(m.boss_time_s))
	if m.has("boss_burst_mult"):
		for e in out.enemies:
			if e.behavior == "boss":
				e["burst_count"] = int(round(float(e.burst_count) * float(m.boss_burst_mult)))
	# crazygamesv3 W6: curveballs (new rules; overhaul only). balance.curveballs
	# = {id: config} is what World reads; cb_dmg eases the germ damage ramp
	# to offset the stack.
	if not cb_ids.is_empty() or bool(d.difficulty.get("curveballs_on", false)):
		var cb := {}
		for id in cb_ids:
			cb[id] = d.difficulty.curveballs[id].duplicate(true)
		b["curveballs"] = cb
		if cb_dmg != 1.0:
			diff["damage_taken_mult"] = float(diff.get("damage_taken_mult", 1.0)) * cb_dmg


static func elite_cfg_has(d: Dictionary, affix: String) -> bool:
	return d.waves.get("elites", {}).get("affixes", {}).has(affix)


## The curveball ids active at a Virulence level in a mode (levels 2..level
## that name one; a curveball with "modes" only runs there).
static func curveballs_at(d: Dictionary, level: int, mode_id: String) -> Array:
	var out := []
	var levels: Array = d.get("difficulty", {}).get("levels", [])
	var table: Dictionary = d.get("difficulty", {}).get("curveballs", {})
	for k in range(1, mini(level, levels.size())):
		var id := str(levels[k].get("curveball", ""))
		if id != "" and table.has(id) and (not table[id].has("modes") or table[id].modes.has(mode_id)):
			out.append(id)
	return out


static func _merge(base: Dictionary, over: Dictionary) -> void:
	for k in over:
		if over[k] is Dictionary and base.get(k) is Dictionary:
			_merge(base[k], over[k])
		else:
			base[k] = over[k]


static func color(hex: String) -> Color:
	return Color.from_string(hex, Color.MAGENTA)


## Returns a list of human-readable problems. Empty list = data is consistent.
## Trophy Room medals: every achievement sits in exactly one, each tier has a
## metal that pays gold, and the emblem is one the screen can draw. (A tier
## may name an achievement this build dropped.)
static func _validate_trophies(d: Dictionary, ach_ids: Dictionary, enemy_ids: Variant, errors: Array) -> void:
	var cfg: Dictionary = d.online.get("trophies", {})
	if cfg.is_empty():
		return
	var seen := {}
	for t in cfg.get("list", []):
		if (t.tiers as Array).size() != (t.get("metals", []) as Array).size():
			errors.append("trophy %s: tiers and metals differ in length" % t.id)
		for m in t.get("metals", []):
			if int(cfg.get("gold", {}).get(str(m), 0)) <= 0:
				errors.append("trophy %s: metal '%s' pays nothing" % [t.id, m])
		for id in t.tiers:
			if seen.has(id):
				errors.append("achievement %s is in two trophies" % id)
			seen[id] = true
		var emblem := str(t.get("emblem", "")).split(":")
		if not (emblem[0] in ["germ", "boss", "hero", "champion", "dash", "pickup", "chest", "gem", "antibody", "calendar"]):
			errors.append("trophy %s: unknown emblem '%s'" % [t.id, t.get("emblem", "")])
		elif emblem[0] == "germ" and not enemy_ids.has(emblem[1]):
			errors.append("trophy %s: unknown germ '%s'" % [t.id, emblem[1]])
	for id in ach_ids:
		if not seen.has(id):
			errors.append("achievement %s is in no trophy" % id)


static func validate(d: Dictionary) -> Array:
	var errors := []
	var enemy_ids := {}
	for e in d.enemies:
		for key in ["id", "name", "behavior", "hp", "speed", "damage", "radius", "xp", "cost", "color"]:
			if not e.has(key):
				errors.append("enemy %s missing '%s'" % [e.get("id", "?"), key])
		enemy_ids[e.get("id", "")] = e
	for e in d.enemies:
		if not World.BEHAVIORS.has(e.get("behavior", "")):
			errors.append("enemy %s has unknown behavior '%s'" % [e.id, e.get("behavior", "")])
		if e.has("hatch_into") and not enemy_ids.has(e.hatch_into):
			errors.append("enemy %s hatches unknown '%s'" % [e.id, e.hatch_into])
		if e.has("split_into") and not enemy_ids.has(e.split_into):
			errors.append("enemy %s splits into unknown '%s'" % [e.id, e.split_into])
		if float(e.get("radius", 0)) > float(d.balance.perf.max_enemy_radius):
			errors.append("enemy %s radius exceeds perf.max_enemy_radius" % e.id)
	for p in d.waves.pool:
		if not enemy_ids.has(p.enemy):
			errors.append("waves.pool references unknown enemy '%s'" % p.enemy)
	for ev in d.waves.events:
		if not enemy_ids.has(ev.enemy):
			errors.append("waves.events references unknown enemy '%s'" % ev.enemy)
	var up_ids := {}
	for u in d.upgrades:
		up_ids[u.id] = true
		if not (u.type in ["weapon", "passive"]):
			errors.append("upgrade %s has bad type '%s'" % [u.id, u.type])
		if u.levels.is_empty():
			errors.append("upgrade %s has no levels" % u.id)
		if u.get("desc", []).is_empty() and (u.type == "weapon" or u.get("says", {}).is_empty()):
			errors.append("upgrade %s has no desc" % u.id)
		for l in range(1, u.levels.size()):  # every level's card must have something to say
			if Upgrades.card_lines(u, l, l + 1).is_empty():
				errors.append("upgrade %s level %d has no card text (says)" % [u.id, l + 1])
	var flat_keys := Profile.new().flat()
	for u in d.upgrades:  # crazygamesv2 V3: weapons bought for the deck (Arsenal)
		if u.has("arsenal"):
			var a: Dictionary = u.arsenal
			if u.type != "weapon":
				errors.append("upgrade '%s': only weapons can have an arsenal price" % u.id)
			if int(a.get("gold", 0)) <= 0:
				errors.append("upgrade '%s': arsenal gold must be > 0" % u.id)
			if a.has("stat") and (not flat_keys.has(str(a.stat)) or int(a.get("goal", 0)) <= 0):
				errors.append("upgrade '%s': arsenal challenge needs a Profile stat and a goal > 0" % u.id)
	if not up_ids.has(d.balance.start_weapon):
		errors.append("balance.start_weapon '%s' is not an upgrade" % d.balance.start_weapon)
	for m in d.meta:
		if m.costs.is_empty():
			errors.append("meta %s has no costs" % m.id)
		if str(m.get("label", "")) == "":
			errors.append("meta %s needs a short 'label' for the shop" % m.id)
		if not Upgrades.GLOBAL_STATS.has(m.stat):
			errors.append("meta %s uses unknown stat '%s'" % [m.id, m.stat])
		for k in range(1, m.costs.size()):
			if int(m.costs[k]) <= int(m.costs[k - 1]):
				errors.append("meta %s costs must increase" % m.id)
	var evolved_weapons := {}
	for ev in d.evolutions:
		var w: Variant = null
		for u in d.upgrades:
			if u.id == ev.weapon:
				w = u
		if w == null or w.type != "weapon":
			errors.append("evolution %s: '%s' is not a weapon" % [ev.id, ev.weapon])
		if str(ev.requires) != "" and not up_ids.has(ev.requires):  # "" = no partner (overhaul B2)
			errors.append("evolution %s requires unknown upgrade '%s'" % [ev.id, ev.requires])
		if evolved_weapons.has(ev.weapon):
			errors.append("weapon %s has more than one evolution" % ev.weapon)
		evolved_weapons[ev.weapon] = true
	var mode_ids := {}
	for m in d.get("modes", []):
		mode_ids[m.id] = true
	for u in d.upgrades:
		for mid in u.get("modes", []):
			if not mode_ids.has(mid):
				errors.append("upgrade %s lists unknown mode '%s'" % [u.id, mid])
	mode_ids = {}
	for m in d.get("modes", []):
		if mode_ids.has(m.id):
			errors.append("duplicate mode id '%s'" % m.id)
		mode_ids[m.id] = true
		for k in m.get("overrides", {}):
			if not d.balance.has(k):
				errors.append("mode %s overrides unknown balance key '%s'" % [m.id, k])
	if d.has("online") and d.online is Dictionary and d.online.has("leaderboards"):
		var ach_ids := {}
		for lb in d.online.leaderboards:
			if not mode_ids.has(lb.mode):
				errors.append("leaderboard %s uses unknown mode '%s'" % [lb.id, lb.mode])
			if not (lb.metric in ["score", "infected_pct", "conversions", "kills", "time"]):
				errors.append("leaderboard %s has unknown metric '%s'" % [lb.id, lb.metric])
		for a in d.online.achievements:
			if ach_ids.has(a.id):
				errors.append("duplicate achievement '%s'" % a.id)
			ach_ids[a.id] = true
			if float(a.goal) <= 0.0:
				errors.append("achievement %s needs a positive goal" % a.id)
		_validate_trophies(d, ach_ids, enemy_ids, errors)
	_validate_defense(d, enemy_ids, errors)
	_validate_hints(d, errors)
	_validate_lab(d, errors)
	_validate_cosmetics(d, errors)
	_validate_onboarding(d, errors)
	_validate_missions(d, errors)
	_validate_strain(d, enemy_ids, errors)
	Items.validate(d, errors)
	_validate_deck_bonus(d, errors)
	_validate_guide(d, errors)
	for m in d.get("modes", []):  # per-mode spawn weights name known enemies
		for k in m.get("spawn_weights", {}):
			if not d.enemies.any(func(e: Dictionary) -> bool: return e.id == k):
				errors.append("mode %s: spawn_weights names unknown enemy '%s'" % [m.id, k])
	for ev in d.balance.get("symptoms", {}).get("events", []):  # Symptoms: known event ids and enemies
		if not ["fever", "antibiotics", "burst", "bloom"].has(str(ev.get("id", ""))):
			errors.append("symptom: unknown event '%s'" % ev.get("id", "?"))
		if ev.has("enemy") and not d.enemies.any(func(e: Dictionary) -> bool: return e.id == ev.enemy):
			errors.append("symptom %s: unknown enemy '%s'" % [ev.id, ev.enemy])
	for c in d.balance.get("side_effects", {}).get("cards", []):  # Side Effects: known stats only
		for k in c.get("stats", {}):
			if not Upgrades.GLOBAL_STATS.has(k):
				errors.append("side effect %s: unknown stat '%s'" % [c.get("id", "?"), k])
	# Virulence: 10 levels, known modifiers only.
	var diffd: Dictionary = d.get("difficulty", {})
	if diffd.get("levels", []).size() != 10:
		errors.append("difficulty.json needs 10 levels")
	for lv in diffd.get("levels", []):
		for key in lv.get("mods", {}):
			if not (key in VIRULENCE_MODS):
				errors.append("difficulty level '%s': unknown modifier '%s'" % [lv.get("name", "?"), key])
		var cbid := str(lv.get("curveball", ""))
		if cbid != "" and not (cbid in World.CURVEBALLS and diffd.get("curveballs", {}).has(cbid)):
			errors.append("difficulty level '%s': unknown curveball '%s'" % [lv.get("name", "?"), cbid])
	for cbid in diffd.get("curveballs", {}):
		var cbc: Dictionary = diffd.curveballs[cbid]
		if not (cbc.has("name") and cbc.has("desc")):
			errors.append("curveball %s needs name and desc" % cbid)
		for key in ["spawn", "enemy"]:
			if cbc.has(key) and not d.enemies.any(func(e: Dictionary) -> bool: return e.id == cbc[key]):
				errors.append("curveball %s: unknown enemy '%s'" % [cbid, cbc[key]])
		if cbc.has("affix") and not elite_cfg_has(d, str(cbc.affix)):
			errors.append("curveball %s: unknown affix '%s'" % [cbid, cbc.affix])
	# Boss Rift: every weapon maps to a known power with its numbers.
	var rift: Dictionary = d.balance.get("rift", {})
	if rift.get("enabled", false):
		var weapon_ids := {}
		for u in d.upgrades:
			if u.type == "weapon":
				weapon_ids[u.id] = true
		for wid in rift.get("weapon_power", {}):
			if not weapon_ids.has(wid):
				errors.append("rift.weapon_power: unknown weapon '%s'" % wid)
			var pw: String = rift.weapon_power[wid]
			if not (pw in ["lance", "barrage", "phalanx", "heatwave"]) or not rift.get("powers", {}).has(pw):
				errors.append("rift.weapon_power: unknown power '%s'" % pw)
		for key in ["boss", "powers", "arena_radius", "duration_s", "eject_grace_s"]:
			if not rift.has(key):
				errors.append("rift missing '%s'" % key)
	# Kill streak: ascending milestones and tiers; rewards use known kinds.
	var stk: Dictionary = d.balance.get("streak", {})
	for key in ["window_s", "milestones", "tiers"]:
		if not stk.has(key):
			errors.append("balance.streak missing '%s'" % key)
	var prev := 0
	for m in stk.get("milestones", []):
		if int(m) <= prev:
			errors.append("balance.streak.milestones must increase")
		prev = int(m)
	prev = 0
	for t in stk.get("tiers", []):
		if int(t.at) <= prev or not t.has("name") or not t.has("color"):
			errors.append("balance.streak.tiers: each needs an increasing 'at', a name and a color")
		prev = int(t.at)
	for r in stk.get("rewards", []):
		if not r.has("at"):
			errors.append("balance.streak.rewards entry needs 'at'")
		if r.has("pickup") and not (str(r.pickup) in World.PICKUP_KINDS):
			errors.append("balance.streak.rewards: unknown pickup '%s'" % r.pickup)
		if not (r.has("pickup") or r.has("outbreak")):
			errors.append("balance.streak.rewards entry needs 'pickup' or 'outbreak'")
	# Swarm orders: World needs every order id, and Hunt/Harvest a radius.
	var orders: Dictionary = d.balance.get("conversion", {}).get("orders", {})
	for oid in World.ORDER_IDS:
		if not orders.has(oid):
			errors.append("conversion.orders is missing '%s'" % oid)
			continue
		for key in ["name", "desc", "color"] + (["radius"] if oid != "guard" else []) + (["grab"] if oid == "harvest" else []):
			if not orders[oid].has(key):
				errors.append("conversion.orders.%s missing '%s'" % [oid, key])
	for kind in d.balance.get("outbreak", {}).get("pickups", []):
		if not (kind in World.PICKUP_KINDS):
			errors.append("outbreak.pickups: unknown pickup '%s'" % kind)
	if d.waves.has("elites"):
		for t in d.waves.elites.types:
			if not enemy_ids.has(t):
				errors.append("waves.elites references unknown enemy '%s'" % t)
			elif float(enemy_ids[t].radius) * float(d.waves.elites.radius_mult) > float(d.balance.perf.max_enemy_radius):
				errors.append("elite %s radius exceeds perf.max_enemy_radius" % t)
	# Experimental overhaul campaign (data/stages.json).
	var cb_table: Dictionary = d.get("difficulty", {}).get("curveballs", {})
	var weapon_ids := {}
	for u in d.upgrades:
		if str(u.get("type", "")) == "weapon":
			weapon_ids[u.id] = true
	for w in d.get("stages", {}).get("base_weapons", []):
		if not weapon_ids.has(w):
			errors.append("stages.base_weapons: unknown weapon '%s'" % w)
	for st in stage_list(d):
		for key in ["id", "name", "desc", "ramp"]:
			if not st.has(key):
				errors.append("stage %s missing '%s'" % [st.get("id", "?"), key])
		for id in st.get("curveballs", []):
			if not cb_table.has(id):
				errors.append("stage %s: unknown curveball '%s'" % [st.get("id", "?"), id])
		for k in st.get("mods", {}):
			if not VIRULENCE_MODS.has(k):
				errors.append("stage %s: unknown mod '%s'" % [st.get("id", "?"), k])
		for k in st.get("spawn_weights", {}):
			if not enemy_ids.has(k):
				errors.append("stage %s: spawn_weights names unknown enemy '%s'" % [st.get("id", "?"), k])
		for g in st.get("germs", []):
			if not enemy_ids.has(g.get("enemy", "")) or not g.has("from") or float(g.get("every_s", 0)) <= 0.0:
				errors.append("stage %s: bad germs entry %s" % [st.get("id", "?"), g])
		var uw := str(st.get("unlock_weapon", ""))
		if uw != "" and not weapon_ids.has(uw):
			errors.append("stage %s: unlock_weapon '%s' is not a weapon" % [st.get("id", "?"), uw])
	return errors


## Nucleus (tower defence) mode: towers and the wave table.
static func _validate_defense(d: Dictionary, enemy_ids: Dictionary, errors: Array) -> void:
	var tower_ids := {}
	for t in d.get("towers", []):
		if tower_ids.has(t.id):
			errors.append("duplicate tower '%s'" % t.id)
		tower_ids[t.id] = true
		if not (t.get("weapon", "") in ["bolt", "orbit", "nova", "chain"]):
			errors.append("tower %s uses unsupported weapon '%s'" % [t.id, t.get("weapon", "")])
		if t.levels.is_empty():
			errors.append("tower %s has no levels" % t.id)
		for k in t.levels.size():
			var need: Array = {"bolt": ["speed", "count", "pierce", "size", "knockback"], "orbit": ["count", "size", "orbit_radius", "spin", "hit_interval", "knockback"],
				"nova": ["area", "knockback"], "chain": ["jumps", "jump_range"]}.get(t.get("weapon", ""), [])
			for key in ["cost", "damage", "cooldown", "range"] + need:
				if not t.levels[k].has(key):
					errors.append("tower %s level %d missing '%s'" % [t.id, k + 1, key])
			if k > 0 and int(t.levels[k].cost) <= int(t.levels[k - 1].cost):
				errors.append("tower %s costs must increase" % t.id)
	if not d.waves.has("defense"):
		return
	var pool_ids := {}
	for p in d.waves.pool:
		pool_ids[p.enemy] = true
	var vents := int(d.balance.get("defense", {}).get("vents", 0))
	var waves: Array = d.waves.defense.waves
	if waves.is_empty():
		errors.append("waves.defense has no waves")
	if d.get("towers", []).is_empty():
		errors.append("the Nucleus mode needs at least one tower")
	for k in waves.size():
		var wv: Dictionary = waves[k]
		for e in wv.enemies:
			if not pool_ids.has(e):
				errors.append("defense wave %d: '%s' is not in waves.pool" % [k + 1, e])
		if wv.vents.is_empty():
			errors.append("defense wave %d has no vents" % [k + 1])
		for v in wv.vents:
			if int(v) < 0 or int(v) >= vents:
				errors.append("defense wave %d uses vent %d (only %d)" % [k + 1, int(v), vents])
		if float(wv.duration) <= 0.0 or float(wv.budget) <= 0.0:
			errors.append("defense wave %d needs a positive duration and budget" % [k + 1])


## First-run hints: a "shared" list plus one per mode, each with an id, text
## and either "at" (run seconds) or "event" (a World event type).
static func _validate_hints(d: Dictionary, errors: Array) -> void:
	var h: Variant = d.get("hints", {})
	if not (h is Dictionary):
		errors.append("hints.json must be an object")
		return
	var mode_ids := {}
	for m in d.get("modes", []):
		mode_ids[m.id] = true
	var seen := {}
	for key in h:
		if key != "shared" and not mode_ids.has(key):
			errors.append("hints: unknown mode '%s'" % key)
		for hint in h[key]:
			var id := str(hint.get("id", ""))
			if id == "" or str(hint.get("text", "")) == "":
				errors.append("hints.%s: every hint needs an id and text" % key)
			if seen.has(id):
				errors.append("hints: duplicate id '%s'" % id)
			seen[id] = true
			if not hint.has("at") and not hint.has("event"):
				errors.append("hints: '%s' needs 'at' or 'event'" % id)


## The Lab (data/lab.json): known stats, unique ids, rising tiers that start
## at 1, a fork pair per branch and costs > 0.
static func _validate_lab(d: Dictionary, errors: Array) -> void:
	if not d.has("lab") or d.lab.is_empty():
		return
	var ids := {}
	for b in d.lab.branches:
		var tiers := {}
		var forks := {}
		for n in b.nodes:
			if ids.has(n.id):
				errors.append("lab node %s is duplicated" % n.id)
			ids[n.id] = true
			tiers[int(n.tier)] = true
			if n.costs.is_empty():
				errors.append("lab node %s has no costs" % n.id)
			for c in n.costs:
				if int(c) <= 0:
					errors.append("lab node %s has a cost <= 0" % n.id)
			if n.has("ability"):
				var ab: Dictionary = d.lab.get("abilities", {}).get(str(n.ability), {})
				if ab.is_empty():
					errors.append("lab node %s unlocks unknown ability '%s'" % [n.id, n.ability])
				elif ab.levels.size() < n.costs.size():  # (more is fine: the campaign's free Stasis sits under its Lab levels)
					errors.append("lab node %s has more levels than %s" % [n.id, n.ability])
			elif n.effects.is_empty():
				errors.append("lab node %s has no effects" % n.id)
			for k in n.effects:
				if not Upgrades.GLOBAL_STATS.has(k):
					errors.append("lab node %s uses unknown stat '%s'" % [n.id, k])
			if not n.has("desc") and str(n.get("label", "")) == "":
				errors.append("lab node %s needs a 'desc' or a 'label'" % n.id)
			if n.has("fork"):
				forks[n.fork] = int(forks.get(n.fork, 0)) + 1
		for t in range(1, tiers.size() + 1):
			if not tiers.has(t):
				errors.append("lab branch %s skips tier %d" % [b.id, t])
		for f in forks:
			if int(forks[f]) != 2:
				errors.append("lab fork %s needs exactly 2 nodes" % f)
	for id in d.lab.get("abilities", {}):
		var ab: Dictionary = d.lab.abilities[id]
		if Lab.ability_node(d.lab, id).is_empty():
			errors.append("ability %s has no Lab node that unlocks it" % id)
		for row in ab.levels:
			if float(row.get("duration_s", 0)) <= 0.0 or float(row.get("kills", 0)) <= 0.0:
				errors.append("ability %s levels need duration_s and kills > 0" % id)
	if d.lab.genes.first_clear.size() != Profile.MAX_VIRULENCE:
		errors.append("lab.genes.first_clear needs one entry per Virulence level")


## Cosmetics (data/cosmetics.json): unique ids, known categories and unlock
## types, a free default per category, gold costs > 0, stat goals > 0.
static func _validate_cosmetics(d: Dictionary, errors: Array) -> void:
	var cfg: Dictionary = d.get("cosmetics", {})
	if cfg.is_empty():
		return
	var cats := {}
	for c in cfg.get("categories", []):
		cats[c.id] = true
	var ids := {}
	for it in cfg.get("items", []):
		if ids.has(it.id):
			errors.append("cosmetic %s is duplicated" % it.id)
		ids[it.id] = true
		if not cats.has(it.get("cat", "")):
			errors.append("cosmetic %s has unknown category '%s'" % [it.id, it.get("cat", "")])
		var u: Dictionary = it.get("unlock", {})
		match str(u.get("type", "")):
			"free":
				pass
			"gold":
				if int(u.get("cost", 0)) <= 0:
					errors.append("cosmetic %s needs a gold cost > 0" % it.id)
			"challenge", "prestige":
				if str(u.get("stat", "")) == "" or float(u.get("goal", 0)) <= 0.0 or str(u.get("text", "")) == "":
					errors.append("cosmetic %s needs stat, goal > 0 and text" % it.id)
			_:
				errors.append("cosmetic %s has unknown unlock type '%s'" % [it.id, u.get("type", "")])
	# WD D3: per-weapon styles name a known weapon (and an old set, if split from one).
	var wids := {}
	for u in d.get("upgrades", []):
		if str(u.get("type", "")) == "weapon":
			wids[str(u.id)] = true
	for it in cfg.get("items", []):
		if str(it.get("cat", "")) == "shape" and not (str(it.get("look", {}).get("shape", "")) in Cosmetics.SHAPES):
			errors.append("cosmetic %s: unknown shape '%s'" % [it.id, it.get("look", {}).get("shape", "")])
		if str(it.get("cat", "")) == "intro" and not (str(it.get("look", {}).get("intro", "")) in Cosmetics.INTROS):
			errors.append("cosmetic %s: unknown intro '%s'" % [it.id, it.get("look", {}).get("intro", "")])
		if it.has("weapon") and not (wids.has(str(it.weapon)) and Cosmetics.ALL_WEAPONS.has(str(it.weapon))):
			errors.append("cosmetic %s: unknown weapon '%s'" % [it.id, it.weapon])
		if it.has("set") and not cfg.get("retired_sets", []).has(str(it.set)):
			errors.append("cosmetic %s: unknown set '%s'" % [it.id, it.set])
	for c in cats:
		var def := Cosmetics.find(cfg, str(cfg.get("defaults", {}).get(c, "")))
		if def.is_empty() or def.cat != c or Cosmetics.unlock_type(def) != "free":
			errors.append("cosmetics: category %s needs a free default item" % c)


## Daily missions (data/missions.json): known stats and aggregations, known
## modes, positive goals and rewards, unique ids, every tier filled.
const MISSION_STATS := ["runs", "won", "boss_killed", "evolutions", "kills", "dashes", "chests", "time", "elites", "level", "best_streak", "outbreaks", "perfect_dodges", "infected_pct", "conversions"]


## balance.deck_bonus: tiers by weapon count (1..max_weapons, no repeats),
## stats that a run understands, each with an ARSENAL label.
static func _validate_deck_bonus(d: Dictionary, errors: Array) -> void:
	var db: Dictionary = d.balance.get("deck_bonus", {})
	var seen := {}
	for t in db.get("tiers", []):
		var n := int(t.get("weapons", 0))
		if n < 1 or n > int(d.balance.upgrades.max_weapons) or seen.has(n):
			errors.append("deck_bonus: bad or repeated tier for %d weapons" % n)
		seen[n] = true
		if float(t.get("weapon_offers", 1.0)) <= 0.0:
			errors.append("deck_bonus: weapon_offers must be above 0")
		for k in t.get("stats", {}):
			if not Upgrades.GLOBAL_STATS.has(k):
				errors.append("deck_bonus: unknown stat '%s'" % k)
			if not db.get("labels", {}).has(k):
				errors.append("deck_bonus: stat '%s' has no label" % k)


static func _validate_missions(d: Dictionary, errors: Array) -> void:
	var cfg: Dictionary = d.get("missions", {})
	if cfg.is_empty():
		return
	var mode_ids := []
	for m in d.modes:
		mode_ids.append(str(m.id))
	var seen := {}
	for m in cfg.get("pool", []):
		var where := "missions %s" % m.get("id", "?")
		if seen.has(m.get("id", "")):
			errors.append("%s: duplicate id" % where)
		seen[m.get("id", "")] = true
		if not MISSION_STATS.has(str(m.get("stat", ""))):
			errors.append("%s: unknown stat '%s'" % [where, m.get("stat", "")])
		if not ["sum", "best"].has(str(m.get("agg", "sum"))):
			errors.append("%s: agg must be sum or best" % where)
		if int(m.get("n", 0)) <= 0 or int(m.get("reward", 0)) <= 0:
			errors.append("%s: needs a positive n and reward" % where)
		if m.has("requires") and not mode_ids.has(str(m.requires)):
			errors.append("%s: requires unknown mode '%s'" % [where, m.requires])
	_validate_daily(cfg.get("daily", {}), mode_ids, errors)
	_validate_daily(cfg.get("daily_campaign", {}), mode_ids, errors)


## WD D2: the grouped dailies (missions.daily): known groups with a count,
## every group able to fill its count, weapon stats only on "weapon": "*"
## templates, known modes in conditions, non-negative Genes.
static func _validate_daily(cfg: Dictionary, mode_ids: Array, errors: Array) -> void:
	if cfg.is_empty():
		return
	var groups := {}
	for g in cfg.get("groups", []):
		if int(g.get("count", 0)) <= 0 or not g.has("name"):
			errors.append("daily group %s: needs a name and a positive count" % g.get("id", "?"))
		groups[str(g.get("id", ""))] = 0
	var seen := {}
	for m in cfg.get("pool", []):
		var where := "daily %s" % m.get("id", "?")
		if seen.has(m.get("id", "")) or str(m.get("id", "")).contains(":"):
			errors.append("%s: duplicate id or ':' in it" % where)
		seen[m.get("id", "")] = true
		var mine: Array = cfg.get("groups", []).filter(func(gr: Dictionary) -> bool: return Missions._in_group(m, gr))
		if mine.is_empty() and not bool(m.get("first_day_only", false)):
			errors.append("%s: in no group" % where)
		elif not m.has("requires") and not m.has("virulence_min"):
			for gr in mine:
				groups[str(gr.get("id", ""))] += 1
		var st := str(m.get("stat", ""))
		if not MISSION_STATS.has(st) and not Missions.V2_STATS.has(st):
			errors.append("%s: unknown stat '%s'" % [where, st])
		if Missions.V2_STATS.has(st) != (str(m.get("weapon", "")) == "*"):
			errors.append("%s: weapon stats need \"weapon\": \"*\" (and only they)" % where)
		if not ["sum", "best"].has(str(m.get("agg", "sum"))):
			errors.append("%s: agg must be sum or best" % where)
		if int(m.get("n", 0)) <= 0 or int(m.get("reward", 0)) <= 0 or int(m.get("genes", 0)) < 0:
			errors.append("%s: needs a positive n and reward (genes >= 0)" % where)
		for mid in m.get("not_modes", []) + ([m.requires] if m.has("requires") else []):
			if not mode_ids.has(str(mid)):
				errors.append("%s: unknown mode '%s'" % [where, mid])
		if m.has("mode") and str(m.mode) != "*":
			errors.append("%s: mode must be \"*\" (use requires for a fixed mode)" % where)
	for g in cfg.get("groups", []):
		if int(groups.get(str(g.get("id", "")), 0)) < int(g.get("count", 0)):
			errors.append("daily group %s: fewer always-open missions than its count" % g.get("id", "?"))
	for id in cfg.get("first_day_ids", []):
		if Missions.find(cfg, str(id)).is_empty():
			errors.append("daily first_day_ids: unknown '%s'" % id)


## The Handbook (data/guide.json): unique entry ids with a title and body,
## known auto pages, unlocks that name a Profile stat or an onboarding unlock,
## and a hand-written line for every germ and elite affix.
static func _validate_guide(d: Dictionary, errors: Array) -> void:
	var cfg: Dictionary = d.get("guide", {})
	if cfg.is_empty():
		return
	var ids := {}
	var features := {}
	for u in d.get("onboarding", {}).get("unlocks", []):
		features[str(u.id)] = true
	var stats := Profile.new().flat()
	for c in cfg.get("categories", []):
		var where := "guide %s" % c.get("id", "?")
		for k in ["id", "name", "icon", "color"]:
			if not c.has(k):
				errors.append("%s: missing %s" % [where, k])
		var autos: Variant = c.get("auto", [])
		for a in (autos if autos is Array else [autos]):
			if not Handbook.AUTOS.has(str(a)):
				errors.append("%s: unknown auto '%s'" % [where, a])
			if str(a) == "germs":
				for e in d.enemies:
					if not c.get("germ_text", {}).has(e.id):
						errors.append("%s: no germ_text for '%s'" % [where, e.id])
			if str(a) == "affixes":
				for k in d.waves.get("elites", {}).get("affixes", {}).keys() + d.get("stages", {}).get("elite_affixes", {}).keys():
					if not c.get("affix_text", {}).has(k):
						errors.append("%s: no affix_text for '%s'" % [where, k])
		for e in c.get("entries", []):
			var w := "%s entry %s" % [where, e.get("id", "?")]
			if ids.has(e.get("id", "")):
				errors.append("%s: duplicate id" % w)
			ids[e.get("id", "")] = true
			if str(e.get("title", "")) == "" or str(e.get("body", "")) == "":
				errors.append("%s: needs a title and a body" % w)
			var u: Dictionary = e.get("unlock", {})
			if u.has("stat") and not stats.has(str(u.stat)):
				errors.append("%s: unknown stat '%s'" % [w, u.stat])
			if u.has("feature") and not features.has(str(u.feature)):
				errors.append("%s: unknown feature '%s'" % [w, u.feature])


## Onboarding (data/onboarding.json): known beat conditions, prompt targets,
## spawned enemy ids and offer ids; unlock entries name a known mode/feature.
static func _validate_onboarding(d: Dictionary, errors: Array) -> void:
	var cfg: Dictionary = d.get("onboarding", {})
	if cfg.is_empty():
		return
	var conds := ["moved", "kills", "picks", "dashes", "chests", "evolved", "streak", "outbreaks", "boss_killed", "claims", "conversions", "orders", "on_pad", "towers", "time", "banked", "lunge"]
	var targets := ["none", "move", "upgrade", "dash", "outbreak", "orders", "loop", "pad", "elite", "lancer"]
	var enemy_ids := {}
	for e in d.enemies:
		enemy_ids[e.id] = true
	var lists := {"prologue": cfg.get("prologue", {}).get("beats", []), "overhaul hot_start": hot_start_beats(d)}
	for m in cfg.get("coaches", {}):
		lists["coach " + str(m)] = cfg.coaches[m]
	for name in lists:
		for b in lists[name]:
			var where := "onboarding %s beat %s" % [name, b.get("id", "?")]
			for k in b.get("until", {}):
				if not conds.has(k):
					errors.append("%s: unknown condition '%s'" % [where, k])
			if not targets.has(str(b.get("target", "none"))):
				errors.append("%s: unknown target '%s'" % [where, b.target])
			if b.get("until", {}).is_empty() and not b.has("max_s"):
				errors.append("%s never ends (needs until or max_s)" % where)
			var st: Dictionary = b.get("start", {})
			var spawns: Array = st.get("spawn", []).duplicate()
			spawns.append_array(b.get("repeat", {}).get("spawn", []))
			for sp in spawns:
				if not enemy_ids.has(sp.get("id", "")):
					errors.append("%s spawns unknown enemy '%s'" % [where, sp.get("id", "")])
			for row in st.get("offers", []):
				for id in row:
					if id != "showcase" and id != "partner" and not d.upgrades.any(func(u: Dictionary) -> bool: return u.id == id):
						errors.append("%s offers unknown upgrade '%s'" % [where, id])
	var pc: Dictionary = cfg.get("prologue", {})
	for w in pc.get("showcases", []):
		if not d.evolutions.any(func(e: Dictionary) -> bool: return e.weapon == w):
			errors.append("onboarding: showcase '%s' has no evolution" % w)
	for a in pc.get("affixes", []):
		if not World.AFFIX_IDS.has(a) or a == "":
			errors.append("onboarding: unknown elite affix '%s'" % a)
	for id in cfg.get("card_hints", {}):
		if not d.upgrades.any(func(u: Dictionary) -> bool: return u.id == id):
			errors.append("onboarding card hint for unknown upgrade '%s'" % id)
	var mode_ids := []
	for m in d.modes:
		mode_ids.append(m.id)
	for u in cfg.get("unlocks", []):
		if u.kind == "mode" and not mode_ids.has(u.id):
			errors.append("onboarding unlock '%s' is not a mode" % u.id)
	for m in mode_ids:
		if not cfg.get("unlocks", []).any(func(u: Dictionary) -> bool: return u.id == m):
			errors.append("onboarding: mode '%s' has no unlock rule" % m)


## Today's Strain (data/daily.json): every id it names exists.
static func _validate_strain(d: Dictionary, enemy_ids: Dictionary, errors: Array) -> void:
	var cfg: Dictionary = d.get("daily", {})
	if cfg.is_empty():
		return
	var organs: Array = d.stages.stages.map(func(s: Dictionary) -> String: return str(s.id))
	for o in cfg.organs:
		if not organs.has(str(o)):
			errors.append("daily: unknown organ '%s'" % o)
	var weapons := {}
	for u in d.upgrades:
		if str(u.type) == "weapon":
			weapons[str(u.id)] = true
	for w in cfg.weapons:
		if not weapons.has(str(w)):
			errors.append("daily: unknown weapon '%s'" % w)
	var events: Array = d.balance.symptoms.events.map(func(e: Dictionary) -> String: return str(e.id))
	var rule_ids := {}
	for r in cfg.rules:
		rule_ids[str(r.id)] = true
		if r.has("curveball") and not d.difficulty.curveballs.has(str(r.curveball)):
			errors.append("daily rule %s: unknown curveball '%s'" % [r.id, r.curveball])
		if r.has("symptom") and not events.has(str(r.symptom)):
			errors.append("daily rule %s: unknown symptom '%s'" % [r.id, r.symptom])
		if r.has("timed") and not enemy_ids.has(r.timed.enemy):
			errors.append("daily rule %s: unknown germ '%s'" % [r.id, r.timed.enemy])
	for q in cfg.powers:
		for a in q.get("avoid", []):
			if not rule_ids.has(str(a)):
				errors.append("daily power %s avoids unknown rule '%s'" % [q.id, a])
	for pc in cfg.pieces:
		for key in ["enemy", "elite"]:
			if pc.has(key) and not enemy_ids.has(pc[key]):
				errors.append("daily set piece %s: unknown germ '%s'" % [pc.id, pc[key]])
	var last := 0.0
	for rw in cfg.rewards:
		if float(rw.t) <= last:
			errors.append("daily rewards must be in order of time: %s" % rw.id)
		last = float(rw.t)
