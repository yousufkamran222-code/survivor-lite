class_name Items
## Items (data/items.json): things the patient swallowed, used up in a run.
## This file is what you own: counts, the two slots, buying, finding, and the
## victory chests. What an item does is RunItems. Pure logic, no Nodes.
##
## Counts are kept as two numbers that only grow, got and used
## (Profile.items), so merging two saves can take the larger of each: a spent
## item never comes back and a bought one is never lost.


static func cfg(d: Dictionary) -> Dictionary:
	return d.get("items", {})


static func list(d: Dictionary) -> Array:
	return cfg(d).get("items", []) if bool(cfg(d).get("enabled", false)) else []


static func find(d: Dictionary, id: String) -> Dictionary:
	for it in list(d):
		if str(it.id) == id:
			return it
	return {}


static func count(p: Profile, id: String) -> int:
	var r: Dictionary = p.items.get(id, {})
	return maxi(0, int(r.get("got", 0)) - int(r.get("used", 0)))


## Has this player ever had an item? (The buttons and the shop's tab stay
## hidden until then.)
static func seen(p: Profile) -> bool:
	return not p.items.is_empty()


static func give(p: Profile, d: Dictionary, id: String, n: int, now: int) -> int:
	n = mini(n, int(cfg(d).get("max_owned", 99)) - count(p, id))
	if n <= 0 or find(d, id).is_empty():
		return 0
	if not p.items.has(id):
		p.items[id] = {"got": 0, "used": 0}
	p.items[id].got = int(p.items[id].got) + n
	p.updated_at = now
	return n


## One is gone (used in a run). False if you had none.
static func spend(p: Profile, id: String, now: int) -> bool:
	if count(p, id) <= 0:
		return false
	p.items[id].used = int(p.items[id].used) + 1
	p.updated_at = now
	return true


## Buys one for gold. False if the gold doesn't cover it or you hold the most.
static func buy(p: Profile, d: Dictionary, id: String, now: int) -> bool:
	var it := find(d, id)
	if it.is_empty() or p.gold < int(it.price) or give(p, d, id, 1, now) == 0:
		return false
	p.gold -= int(it.price)
	return true


# ---------------------------------------------------------------- the slots

## The items you bring (settings.item_slots), at most `slots` different ones
## you still own. Empty slots fill up with whatever else you have, so a new
## player never has to choose.
static func slots(p: Profile, d: Dictionary) -> Array:
	var n := int(cfg(d).get("slots", 2))
	var out := []
	var want: Variant = p.settings.get("item_slots", [])
	for id in (want if want is Array else []):
		if out.size() < n and not out.has(str(id)) and count(p, str(id)) > 0 and not find(d, str(id)).is_empty():
			out.append(str(id))
	for it in list(d):
		if out.size() < n and not out.has(str(it.id)) and count(p, str(it.id)) > 0:
			out.append(str(it.id))
	return out


## id -> how many you own, for RunItems.
static func stock(p: Profile) -> Dictionary:
	var out := {}
	for id in p.items:
		out[id] = count(p, id)
	return out


## Puts an item you own into the slots; with both taken it replaces the first
## (the one chosen longest ago).
static func bring(p: Profile, d: Dictionary, id: String) -> bool:
	if count(p, id) <= 0:
		return false
	var now := slots(p, d)
	now.erase(id)
	while now.size() >= int(cfg(d).get("slots", 2)):
		now.pop_front()
	now.append(id)
	p.settings["item_slots"] = now
	return true


# --------------------------------------------------------- victory chests

## Stages cleared whose chest is still closed (0-based stage indices).
static func chests_waiting(p: Profile, d: Dictionary, cleared: int) -> Array:
	var out := []
	if list(d).is_empty():
		return out
	var stages := GameData.stage_list(d)
	for k in mini(cleared, stages.size()):
		if not p.chests.has(str(stages[k].id)):
			out.append(k)
	return out


## Opens stage k's chest and pays it: {gold, genes, item, item_n, style}
## ({} if it was open already).
static func open_chest(p: Profile, d: Dictionary, k: int, lab_open: bool, now: int, rng: RandomNumberGenerator) -> Dictionary:
	var st := GameData.stage_def(d, k)
	var sid := str(st.get("id", ""))
	if sid == "" or p.chests.has(sid):
		return {}
	p.chests[sid] = maxi(now, 1)
	var c: Dictionary = cfg(d).chests
	var gold := int(c.gold) * (int(st.get("base_index", k)) + 1)
	if bool(st.get("relapse", false)):
		gold = int(round(gold * float(c.relapse_mult)))
	var out := {"stage": k, "gold": gold, "genes": 0, "style": "", "items": {}}
	var first: Array = c.first
	var ids := list(d).map(func(it: Dictionary) -> String: return str(it.id))
	var id := str(first[k]) if k < first.size() else str(ids[rng.randi() % ids.size()])
	out.items[id] = int(c.item_count)
	# The surprise.
	var styles := []
	for it in Cosmetics.items(d.get("cosmetics", {})):
		if Cosmetics.unlock_type(it) == "gold" and not Cosmetics.earned(it, p) and not it.has("set"):
			styles.append(str(it.id))
	var pool: Array = (c.surprise as Array).filter(func(s: Dictionary) -> bool:
		return not (str(s.kind) == "genes" and not lab_open) and not (str(s.kind) == "style" and styles.is_empty()))
	var total := 0.0
	for s in pool:
		total += float(s.weight)
	var roll := rng.randf() * total
	for s in pool:
		roll -= float(s.weight)
		if roll <= 0.0:
			match str(s.kind):
				"genes":
					out.genes = int(s.genes)
				"style":
					out.style = styles[rng.randi() % styles.size()]
				"items":
					var other := str(ids[rng.randi() % ids.size()])
					out.items[other] = int(out.items.get(other, 0)) + int(s.count)
			break
	p.add_gold(gold, now)
	if out.genes > 0:
		p.genes += int(out.genes)
		p.stats.genes_earned = int(p.stats.genes_earned) + int(out.genes)
	if out.style != "":
		p.cosmetics[out.style] = now
	for iid in out.items:
		out.items[iid] = give(p, d, iid, int(out.items[iid]), now)
	return out


# -------------------------------------------------------------- validation

static func validate(d: Dictionary, errors: Array) -> void:
	var c := cfg(d)
	if c.is_empty():
		return
	var ids := {}
	for it in c.items:
		if ids.has(it.id):
			errors.append("items: '%s' twice" % it.id)
		ids[it.id] = true
		if not RunItems.KINDS.has(str(it.id)):
			errors.append("items: '%s' does nothing in RunItems" % it.id)
		if int(it.price) <= 0 or str(it.text) == "":
			errors.append("items: '%s' needs a price and a text" % it.id)
	if int(c.get("max_uses", 0)) < 1 or float(c.get("cooldown_s", -1.0)) < 0.0:
		errors.append("items: needs max_uses and cooldown_s")
	for id in c.chests.first:
		if not ids.has(id):
			errors.append("items chests: unknown first item '%s'" % id)
	for s in c.chests.surprise:
		if not str(s.kind) in ["genes", "style", "items"]:
			errors.append("items chests: unknown surprise '%s'" % s.kind)
	for e in d.get("enemies", []):
		if str(e.id) == str(find(d, "coin").get("elite", e.id)):
			return
	errors.append("items: the coin's elite isn't a germ")
