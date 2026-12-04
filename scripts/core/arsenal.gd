class_name Arsenal
extends RefCounted
## The weapon deck (crazygamesv2 V3): which weapons a run can offer. Pure
## rules, no Nodes. Weapons are the "weapon" entries of data/upgrades.json.
## A weapon without an "arsenal" block is free (owned from the start); one with
## {"gold": N, "stat": "bosses", "goal": 3, "text": "..."} must be bought for N
## gold once its challenge (a Profile.flat() stat reaching goal) is met.
## Bought ids live in Profile.weapons (saved, v9); the equipped deck lives in
## settings.deck (ordered: slot 1 is the run's starting weapon).
## A smaller deck = fewer weapons in the level-up pool = faster to max and evolve.


static func weapons(ups: Array) -> Array:
	return ups.filter(func(u: Dictionary) -> bool: return u.type == "weapon")


static func def_of(ups: Array, id: String) -> Dictionary:
	for u in ups:
		if u.id == id and u.type == "weapon":
			return u
	return {}


static func is_free(u: Dictionary) -> bool:
	return not u.has("arsenal")


static func owns(ups: Array, p: Profile, id: String) -> bool:
	var u := def_of(ups, id)
	if u.is_empty():
		return false
	return is_free(u) or p.weapons.has(id) or bool(p.settings.get("dev_all_weapons", false))


## "owned", "buyable" (challenge met, needs gold) or "locked" (challenge not met).
static func status(ups: Array, p: Profile, id: String) -> String:
	if owns(ups, p, id):
		return "owned"
	var a: Dictionary = def_of(ups, id).get("arsenal", {})
	if a.has("stat") and float(p.flat().get(str(a.stat), 0)) < float(a.get("goal", 0)):
		return "locked"
	return "buyable"


## Challenge progress for a locked weapon: [have, goal] (goal 0 = no challenge).
static func progress(ups: Array, p: Profile, id: String) -> Array:
	var a: Dictionary = def_of(ups, id).get("arsenal", {})
	if not a.has("stat"):
		return [0, 0]
	return [int(p.flat().get(str(a.stat), 0)), int(a.get("goal", 0))]


static func price(ups: Array, id: String) -> int:
	return int(def_of(ups, id).get("arsenal", {}).get("gold", 0))


## Buys a weapon: needs its challenge met and the gold. The new weapon is
## always equipped (a full deck swaps out its last weapon, never the START
## one), and it is offered at the next run's first level-up ("fresh_weapon",
## Main) so the new toy shows up straight away. True on success.
static func buy(ups: Array, p: Profile, id: String, slots: int, now: int) -> bool:
	if status(ups, p, id) != "buyable" or p.gold < price(ups, id):
		return false
	p.gold -= price(ups, id)
	p.weapons[id] = now
	var d := deck(ups, p, "", slots)
	if not d.has(id):
		if d.size() >= slots and d.size() > 1:
			d.pop_back()
		d.append(id)
		p.settings["deck"] = d
	p.settings["fresh_weapon"] = id
	return true


## The next weapon to buy (the cheapest one not owned), or "".
static func next_toy(ups: Array, p: Profile) -> String:
	var best := ""
	for u in weapons(ups):
		if not owns(ups, p, u.id) and not is_free(u) and (best == "" or price(ups, u.id) < price(ups, best)):
			best = u.id
	return best


## The equipped deck: settings.deck filtered to owned weapons (order kept), at
## most `slots`; never empty (falls back to every owned weapon, the start
## weapon first).
static func deck(ups: Array, p: Profile, start: String, slots: int) -> Array:
	var out := []
	for id in p.settings.get("deck", []):
		if owns(ups, p, str(id)) and not out.has(str(id)) and out.size() < slots:
			out.append(str(id))
	if not out.is_empty():
		return out
	if start != "" and owns(ups, p, start):
		out.append(start)
	for u in weapons(ups):
		if owns(ups, p, u.id) and not out.has(u.id) and out.size() < slots:
			out.append(u.id)
	return out


## Equip or unequip one weapon (at least 1, at most `slots`). True if changed.
static func toggle(ups: Array, p: Profile, id: String, start: String, slots: int) -> bool:
	if not owns(ups, p, id):
		return false
	var d := deck(ups, p, start, slots)
	if d.has(id):
		if d.size() <= 1:
			return false
		d.erase(id)
	else:
		if d.size() >= slots:
			return false
		d.append(id)
	p.settings["deck"] = d
	return true


## Makes an equipped weapon the starting one (slot 1).
static func set_start(ups: Array, p: Profile, id: String, start: String, slots: int) -> bool:
	var d := deck(ups, p, start, slots)
	if not d.has(id) or d[0] == id:
		return false
	d.erase(id)
	d.push_front(id)
	p.settings["deck"] = d
	return true


## crazygamesv3 W4 (the loadout screen): puts an owned weapon into deck slot
## `slot` (0 = START). Already equipped: it moves there and the two swap.
## Not equipped: it replaces that slot's weapon (which leaves the deck), or
## takes the first free slot when `slot` is past the end. True if changed.
static func place(ups: Array, p: Profile, id: String, slot: int, start: String, slots: int) -> bool:
	if not owns(ups, p, id) or slot < 0 or slot >= slots:
		return false
	var d := deck(ups, p, start, slots)
	var at := d.find(id)
	if at == slot:
		return false
	if at >= 0:
		if slot >= d.size():
			slot = d.size() - 1  # dropped on an empty slot: moves to the end
			if at == slot:
				return false
		d[at] = d[slot]
		d[slot] = id
	elif slot < d.size():
		d[slot] = id
	else:
		d.append(id)
	p.settings["deck"] = d
	return true


# ---------------------------------------------- deck bonus (small decks pay)

## The deck bonus tier for `n` equipped weapons (balance.deck_bonus.tiers:
## {weapons, name, stats}); the tier with the most weapons <= n, or {}.
static func bonus_tier(bal: Dictionary, n: int) -> Dictionary:
	var best := {}
	for t in bal.get("deck_bonus", {}).get("tiers", []):
		if int(t.weapons) <= n and (best.is_empty() or int(t.weapons) > int(best.weapons)):
			best = t
	return best


## The run stats a deck of `n` weapons adds ({stat: bonus}, merged like the shop's).
static func bonus_stats(bal: Dictionary, n: int) -> Dictionary:
	return bonus_tier(bal, n).get("stats", {}).duplicate()


## Adds the deck bonus into a run bonus ({stat: total}, e.g. Progression.run_bonus).
static func add_bonus(bonus: Dictionary, bal: Dictionary, n: int) -> Dictionary:
	var b := bonus_stats(bal, n)
	for k in b:
		bonus[k] = float(bonus.get(k, 0.0)) + float(b[k])
	return bonus


## A tier's stats in words: "+40% gold, +1 reroll" (joined with `sep`; "" = none).
## Stats listed in deck_bonus.flat are plain numbers, the rest percentages.
static func bonus_text(bal: Dictionary, stats: Dictionary, sep: String = ", ") -> String:
	var db: Dictionary = bal.get("deck_bonus", {})
	var labels: Dictionary = db.get("labels", {})
	var parts := []
	for k in stats:
		var v := float(stats[k])
		var label := str(labels.get(k, k))
		if db.get("flat", []).has(k):
			if absf(v) == 1.0 and label.ends_with("s"):
				label = label.left(label.length() - 1)  # "+1 reroll"
			parts.append("%s%d %s" % ["+" if v >= 0.0 else "", roundi(v), label])
		else:
			parts.append("%s%d%% %s" % ["+" if v >= 0.0 else "", roundi(v * 100.0), label])
	return sep.join(parts)
