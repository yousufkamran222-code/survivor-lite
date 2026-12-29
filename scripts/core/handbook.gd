class_name Handbook
extends RefCounted
## The Handbook (crazygamesv3 W5): a small in-game wiki. Hand-written entries
## come from data/guide.json; pages for weapons, germs, elite affixes, modes
## and Virulence levels are built from the game data, so they stay right when
## numbers or names change. Entries unlock as they become relevant (a
## Profile.flat() stat or an onboarding unlock); locked ones show as ???.
## Seen ids live in settings.handbook_seen (no save bump). Pure logic: no Nodes.

const AUTOS := ["weapons", "germs", "affixes", "modes", "virulence"]
const SEEN := "handbook_seen"


## [{id, name, icon, color, entries: [{id, title, icon, body, locked,
## locked_text, kind, color?, weapon?, evo?}]}] for this profile.
static func categories(d: Dictionary, p: Profile, overhaul: bool) -> Array:
	var out := []
	var flat := p.flat()
	for c in d.get("guide", {}).get("categories", []):
		if bool(c.get("overhaul", false)) and not overhaul:
			continue
		var entries := []
		for e in c.get("entries", []):
			if bool(e.get("overhaul", false)) and not overhaul:
				continue
			if bool(e.get("plain", false)) and overhaul:  # WD: the plain build's version of an entry the overhaul rewrites
				continue
			if e.has("campaign") and bool(e.campaign) != GameData.campaign_on(d):
				continue
			var open := _open(d, p, flat, e.get("unlock", {}))
			entries.append({"id": str(e.id), "title": str(e.title), "icon": str(e.get("icon", c.icon)), "body": str(e.body),
				"locked": not open, "locked_text": str(e.get("locked", "Keep playing to unlock this.")), "kind": "tip"})
		var autos: Variant = c.get("auto", [])
		for a in (autos if autos is Array else [autos]):
			entries.append_array(_auto(d, p, flat, str(a), c, overhaul))
		out.append({"id": str(c.id), "name": str(c.name), "icon": str(c.icon), "color": str(c.color), "entries": entries})
	return out


static func _open(d: Dictionary, p: Profile, flat: Dictionary, u: Dictionary) -> bool:
	if u.has("stat"):
		return float(flat.get(str(u.stat), 0)) >= float(u.get("min", 1))
	if u.has("feature"):
		return Onboarding.unlocked(d, p, str(u.feature))
	return true


static func _auto(d: Dictionary, p: Profile, flat: Dictionary, kind: String, c: Dictionary, overhaul: bool) -> Array:
	var out := []
	match kind:
		"weapons":
			for u in d.upgrades:
				if str(u.get("type", "")) != "weapon" or (u.has("arsenal") and not overhaul):
					continue
				var ev := {}
				for x in d.evolutions:
					if x.weapon == u.id:
						ev = x
				var body := str(u.desc[0])
				body += "\nMax level: %d." % Upgrades.max_level(u)
				var e := {"id": "w_" + str(u.id), "title": str(u.name), "icon": str(u.id), "body": body,
					"locked": false, "locked_text": "", "kind": "weapon", "weapon": str(u.id)}
				if not ev.is_empty():
					var partner := ""
					if str(ev.requires) != "":
						for x in d.upgrades:
							if x.id == ev.requires:
								partner = str(x.name)
					e.evo = {"name": str(ev.name), "desc": str(ev.desc), "color": str(ev.color), "partner": partner, "partner_id": str(ev.requires),
						"done": (p.stats.get("evolved_ids", {}) as Dictionary).has(str(ev.id))}
				if overhaul:
					e.status = _weapon_status(d, p, u)
				out.append(e)
		"germs":
			var txt: Dictionary = c.get("germ_text", {})
			for g in d.enemies:
				if g.has("part_of") or (bool(g.get("campaign", false)) and not GameData.campaign_on(d)):
					continue  # a Colony's pieces share its page; stage germs only live in the campaign
				var n := int(flat.get("kills_" + str(g.id), 0))
				if str(g.id) == "boss":
					n = maxi(n, int(flat.get("bosses", 0)))
				out.append({"id": "g_" + str(g.id), "title": str(g.name), "icon": "germ", "color": str(g.color),
					"body": str(txt.get(g.id, "")) + ("\nDefeated: %d" % n if n > 0 else ""),
					"locked": n <= 0, "locked_text": "Defeat one to learn about it.", "kind": "germ", "germ": str(g.id),
					"art": {"boss": ""} if str(g.id) == "boss" else {"row": _enemy_row(d, str(g.id))}})
			if GameData.campaign_on(d):
				out.append_array(_organ_germs(d, p))
		"affixes":
			var txt2: Dictionary = c.get("affix_text", {})
			var affixes: Dictionary = d.waves.get("elites", {}).get("affixes", {}).duplicate()
			if GameData.campaign_on(d):
				affixes.merge(d.stages.get("elite_affixes", {}))
			for k in affixes:
				out.append({"id": "a_" + str(k), "title": "Elite: %s" % str(affixes[k].get("name", k)), "icon": "keystone", "color": "#ffd166",
					"body": str(txt2.get(k, "")), "locked": int(flat.get("elites", 0)) <= 0,
					"locked_text": "Defeat your first elite.", "kind": "affix"})
		"modes":
			for m in d.modes:
				if str(m.id) == "classic" and GameData.campaign_on(d):
					continue  # the campaign has no Classic mode
				var open := Onboarding.unlocked(d, p, str(m.id))
				var how := Onboarding.unlock_text(d, p, str(m.id)) + "."
				if GameData.campaign_on(d):  # the side modes open with the stages
					open = Campaign.feature_open(d, p, str(m.id), p.virulence_cleared("classic"))
					how = "Clear Stage %d to open it." % int(Campaign.feature(d, str(m.id)).get("stage", 0))
				var w := int(flat.get("wins_" + str(m.id), 0))
				var r := int(flat.get("runs_" + str(m.id), 0))
				out.append({"id": "m_" + str(m.id), "title": str(m.name), "icon": str(m.get("icon", "mode_classic")),
					"body": str(m.get("desc", "")) + ("\nRuns: %d  ·  Wins: %d" % [r, w] if r > 0 else ""),
					"locked": not open, "locked_text": how, "kind": "mode"})
		"virulence":
			if not Onboarding.unlocked(d, p, "virulence"):
				return out
			var best := int(flat.get("best_virulence", 0))
			var levels: Array = d.difficulty.get("levels", [])
			for i in levels.size():
				var lv: Dictionary = levels[i]
				out.append({"id": "v_%d" % (i + 1), "title": "%s %d: %s" % [str(d.difficulty.name), i + 1, str(lv.name)], "icon": "outbreak",
					"body": str(lv.get("desc", "")) + ("." if not str(lv.get("desc", "")).ends_with(".") else "") + _curveball_line(d, lv) + ("\nEvery level also makes germs tougher." if i > 0 else ""),
					"locked": i + 1 > best + 1, "locked_text": "Clear %s %d to see this level." % [str(d.difficulty.name), i], "kind": "virulence"})
	return out


## crazygamesv3 W6: the level's curveball (overhaul builds), kept for every level above.
static func _curveball_line(d: Dictionary, lv: Dictionary) -> String:
	var id := str(lv.get("curveball", ""))
	if id == "" or not bool(d.difficulty.get("curveballs_on", false)):
		return ""
	var c: Dictionary = d.difficulty.curveballs.get(id, {})
	return "\nNew rule: %s. %s. It stays on at every level above." % [str(c.get("name", id)), str(c.get("desc", ""))]


static func _weapon_status(d: Dictionary, p: Profile, u: Dictionary) -> String:
	if GameData.campaign_on(d):  # weapons come from the stages, there is no Arsenal to buy them in (B-021)
		if GameData.stage_weapons(d, p.virulence_cleared("classic"), p.weapons.keys()).has(str(u.id)):
			return "Owned"
		var stages: Array = d.stages.get("stages", [])
		for i in stages.size():
			if str(stages[i].get("unlock_weapon", "")) == str(u.id):
				return "Clear Stage %d (%s) to unlock it" % [i + 1, _place(stages[i])]
		return ""
	var st := Arsenal.status(d.upgrades, p, str(u.id))
	match st:
		"owned":
			return "Owned"
		"buyable":
			return "Unlocked: buy it in the Arsenal for %d gold" % Arsenal.price(d.upgrades, str(u.id))
		"locked":
			var pr := Arsenal.progress(d.upgrades, p, str(u.id))
			return "%s (%d/%d)" % [str(u.get("arsenal", {}).get("text", "Locked")), mini(pr[0], pr[1]), pr[1]]
	return ""


## A stage's name inside a sentence: "the Lungs", "the Bloodstream".
static func _place(st: Dictionary) -> String:
	return "the " + str(st.get("name", "")).capitalize().trim_prefix("The ")


static func _sentence(s: String) -> String:
	return s.left(1).to_upper() + s.substr(1)


## Campaign: each organ's own germ and boss, opening as you reach the organ.
static func _organ_germs(d: Dictionary, p: Profile) -> Array:
	var out := []
	var reached := p.virulence_unlocked("classic")  # 1-based: the furthest stage open
	var stages: Array = d.get("stages", {}).get("stages", [])
	for i in stages.size():
		var st: Dictionary = stages[i]
		var open := reached > i
		var locked_text := "Reach %s to learn about it." % _place(st)
		var color := str(st.get("boss", {}).get("color", "#ff2d55"))
		var tr: Dictionary = st.get("trait", {})
		if not tr.is_empty():
			out.append({"id": "g_t_" + str(tr.id), "title": str(tr.name).capitalize(), "icon": "germ", "color": str(st.get("accent", color)),
				"body": "%s. Lives in %s." % [str(tr.get("desc", "")), _place(st)], "locked": not open, "locked_text": locked_text, "kind": "germ",
				"art": {"row": _enemy_row(d, str(tr.get("enemy", {"clot": "swarm", "puffer": "brute"}.get(str(tr.id), "grunt"))))}})
		if i > 0:  # stage 1's boss is the Mother Cell above
			var boss: Dictionary = st.get("boss", {})
			out.append({"id": "g_b_" + str(st.id), "title": str(boss.get("name", "Boss")).capitalize(), "icon": "germ", "color": color,
				"body": "The boss of %s. %s." % [_place(st), _sentence(str(boss.get("intro", "")))], "locked": not open, "locked_text": locked_text, "kind": "germ",
				"art": {"boss": str(boss.get("sprite", ""))}})
	return out


## The germ atlas row of an enemy (enemies.json order).
static func _enemy_row(d: Dictionary, id: String) -> int:
	for i in (d.enemies as Array).size():
		if str(d.enemies[i].id) == id:
			return i
	return 0


## W7: the Handbook entry id that best fits how a run went (results screen).
## `r`: time, won, dashes, evolutions, chests, outbreaks, deck (weapons in the
## deck), level. First match wins; "" when nothing fits.
static func run_tip(r: Dictionary) -> String:
	var t := float(r.get("time", 0.0))
	if not bool(r.get("won", false)) and t < 90.0 and int(r.get("dashes", 0)) < 3:
		return "dash"
	if int(r.get("evolutions", 0)) == 0 and t >= 150.0:
		if int(r.get("deck", 0)) >= 3:
			return "evolve_fast"
		return "evolve" if int(r.get("chests", 0)) > 0 else "chests"
	if int(r.get("outbreaks", 0)) == 0 and t >= 120.0:
		return "outbreak"
	if bool(r.get("won", false)):
		return "virulence"
	return "perfect_dodge"


## The entry with that id (any category), or {}.
static func entry(d: Dictionary, id: String) -> Dictionary:
	for c in d.get("guide", {}).get("categories", []):
		for e in c.get("entries", []):
			if str(e.get("id", "")) == id:
				return e
	return {}


## Replaces {tap} {Tap} {dash} {move} {slots} {outbreak} {OUTBREAK} in a body
## for this device and build.
static func fill(text: String, opts: Dictionary) -> String:
	var tap := str(opts.get("tap", "Tap"))
	return text.replace("{tap}", tap.to_lower()).replace("{Tap}", tap) \
		.replace("{dash}", str(opts.get("dash", "Tap DASH"))).replace("{slots}", str(opts.get("slots", 4))) \
		.replace("{move}", str(opts.get("move", "Drag anywhere"))) \
		.replace("{outbreak}", str(opts.get("outbreak", "Outbreak"))).replace("{OUTBREAK}", str(opts.get("outbreak", "Outbreak")).to_upper())


# ------------------------------------------------------------------ seen / NEW

## True once the Handbook has been opened (before that the whole book is new).
static func opened(p: Profile) -> bool:
	return p.settings.has(SEEN)


## First open: everything unlocked so far counts as seen, so NEW marks only
## what unlocks later.
static func open_book(p: Profile, cats: Array) -> void:
	if opened(p):
		return
	var ids := []
	for c in cats:
		for e in c.entries:
			if not e.locked:
				ids.append(e.id)
	p.settings[SEEN] = ids


static func is_new(p: Profile, e: Dictionary) -> bool:
	return opened(p) and not e.locked and not (p.settings[SEEN] as Array).has(e.id)


static func mark_seen(p: Profile, id: String) -> void:
	if not opened(p):
		p.settings[SEEN] = []
	if not (p.settings[SEEN] as Array).has(id):
		(p.settings[SEEN] as Array).append(id)


static func new_count(p: Profile, cats: Array) -> int:
	var n := 0
	for c in cats:
		for e in c.entries:
			if is_new(p, e):
				n += 1
	return n


## [unlocked, total] over every entry.
static func found(cats: Array) -> Array:
	var a := 0
	var t := 0
	for c in cats:
		for e in c.entries:
			t += 1
			if not e.locked:
				a += 1
	return [a, t]
