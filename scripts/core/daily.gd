class_name Daily
extends RefCounted
## Today's Strain (data/daily.json): one endless match a day, the same for
## everyone. Pure rules, no Nodes: the UTC date picks the day's plan and the
## wave script, the reward ladder pays each step once a day, and your best is
## stored ready for a leaderboard ({day, rules, time, kills, build}).
## Kept in settings.daily_match (no save bump).


static func today_utc(shift_days: int = 0) -> String:
	return Time.get_date_string_from_unix_time(int(Time.get_unix_time_from_system()) + shift_days * 86400)


## Seconds until the next strain (midnight UTC).
static func seconds_left() -> int:
	return 86400 - int(Time.get_unix_time_from_system()) % 86400


## Days since launch, 1 on the first day ("daily #12"). Never below 1.
static func number(cfg: Dictionary, date: String) -> int:
	return maxi(1, _index(cfg, date) + 1)


static func _index(cfg: Dictionary, date: String) -> int:
	return floori((Time.get_unix_time_from_datetime_string(date) - Time.get_unix_time_from_datetime_string(str(cfg.launch))) / 86400.0)


static func _rng(key: String) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = key.hash() * 6364136223846793005 + 1442695040888963407
	for k in 3:
		r.randi()  # dates differ by one letter: let the streams drift apart
	return r


## Item `idx` of a list that is reshuffled every time it runs out, so nothing
## comes back before everything else has had its day (and never two days in a row).
static func _cycle(list: Array, idx: int, salt: String) -> Variant:
	var n := list.size()
	var lap := floori(float(idx) / n)
	var order := _lap(list, lap, salt)
	if n > 2 and order[0] == _lap(list, lap - 1, salt)[n - 1]:
		var t: Variant = order[0]  # (a swap at the front: the lap's last item must stay where the next lap looks for it)
		order[0] = order[1]
		order[1] = t
	return order[posmod(idx, n)]


static func _lap(list: Array, lap: int, salt: String) -> Array:
	var out := list.duplicate()
	var r := _rng("%s:%d" % [salt, lap])
	for i in range(out.size() - 1, 0, -1):
		var j := r.randi() % (i + 1)
		var t: Variant = out[i]
		out[i] = out[j]
		out[j] = t
	return out


## Everything the date decides: {date, number, seed, organ (stage index),
## weapon, second, deck, power, rules, bosses}.
static func plan(d: Dictionary, date: String) -> Dictionary:
	var cfg: Dictionary = d.daily
	var idx := _index(cfg, date)
	var r := _rng("strain:%s:%d" % [date, int(cfg.rules_version)])
	var seed_v := int(r.randi())
	var organ := str(_cycle(cfg.organs, idx, "organ"))
	var stage := 0
	var stages: Array = d.stages.stages
	for k in stages.size():
		if str(stages[k].id) == organ:
			stage = k
	var first := str(_cycle(cfg.weapons, idx, "weapon"))
	var rest: Array = cfg.weapons.filter(func(w: Variant) -> bool: return str(w) != first)
	_shuffle(rest, r)
	var deck := [first]
	for k in 1 + int(cfg.extra_weapons):
		deck.append(str(rest[k]))
	var power: Dictionary = _cycle(cfg.powers, idx, "power")
	var rules := []
	for k in 2:
		var at := idx * 2 + k
		var rule: Dictionary = _cycle(cfg.rules, at, "rules")
		while rules.has(rule) or power.get("avoid", []).has(rule.id):  # a pair that doesn't work together: the next one along
			at += 1
			rule = _cycle(cfg.rules, at, "rules")
		rules.append(rule)
	var bosses := range(stages.size())
	_shuffle(bosses, r)
	return {"date": date, "item": item_of(d, date), "number": number(cfg, date), "seed": seed_v, "organ": stage, "weapon": first, "second": deck[1], "deck": deck,
		"power": power, "rules": rules, "bosses": bosses, "rules_version": int(cfg.rules_version)}


## The item of the day: free in the match, the same for everyone.
static func item_of(d: Dictionary, date: String) -> String:
	var its := Items.list(d).map(func(it: Dictionary) -> String: return str(it.id))
	return "" if its.is_empty() or date == "" else str(_cycle(its, _index(d.daily, date), "item"))


static func _shuffle(a: Array, r: RandomNumberGenerator) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := r.randi() % (i + 1)
		var t: Variant = a[i]
		a[i] = a[j]
		a[j] = t


## The wave script: [{t, piece (index), a (angle), b, c (0..1 rolls the piece
## uses for its gaps)}], the same all day whatever you do.
static func timeline(cfg: Dictionary, seed_v: int) -> Array:
	var sc: Dictionary = cfg.script
	var r := RandomNumberGenerator.new()
	r.seed = seed_v * 48271 + 11
	var out := []
	var t := float(sc.first_s)
	var every := float(cfg.boss_every_s)
	var last := -1
	while t < float(sc.until_s):
		var into := fposmod(t, every)  # seconds since the last boss was due
		if t > every - float(sc.boss_quiet_s) and into > every - float(sc.boss_quiet_s):
			t += every - into + float(sc.boss_after_s)
		elif t >= every and into < float(sc.boss_after_s):
			t += float(sc.boss_after_s) - into
		var total := 0.0
		for k in cfg.pieces.size():
			total += _weight(cfg.pieces[k], t, k == last)
		var roll := r.randf() * total
		var pick := 0
		for k in cfg.pieces.size():
			var w := _weight(cfg.pieces[k], t, k == last)
			roll -= w
			if w > 0.0:
				pick = k
				if roll <= 0.0:
					break
		out.append({"t": t, "piece": pick, "a": r.randf() * TAU, "b": r.randf(), "c": r.randf()})
		last = pick
		t += lerpf(float(sc.gap_s[0]), float(sc.gap_s[1]), clampf(t / float(sc.shrink_s), 0.0, 1.0))
	return out


static func _weight(p: Dictionary, t: float, again: bool) -> float:
	return 0.0 if again or t < float(p.get("from", 0.0)) else float(p.get("weight", 1.0))


## The shared cell's permanent bonuses: everything a finished account has,
## without `drop`, plus `extra` and the power's own stats. Your own upgrades
## never count.
static func cell(d: Dictionary, p: Dictionary) -> Dictionary:
	var c: Dictionary = d.daily.cell
	var full := {}
	for m in d.meta:
		full[m.id] = m.costs.size()
	var out := Progression.run_bonus(d, full, Lab.full_owned(d.get("lab", {})))
	for k in c.drop:
		out.erase(k)
	for add: Dictionary in [c.extra, p.power.get("stats", {})]:
		for k in add:
			out[k] = float(out.get(k, 0.0)) + float(add[k])
	return out


# ---------------------------------------------------------- your day

## Today's record in the settings, made fresh when the day (or the rules) changed.
static func state(p: Profile, d: Dictionary, date: String) -> Dictionary:
	var st: Variant = p.settings.get("daily_match")
	if st is Dictionary and str(st.get("date", "")) == date and int(st.get("rules", 0)) == int(d.daily.rules_version):
		return st
	var old: Dictionary = st if st is Dictionary else {}
	var out := {"date": date, "rules": int(d.daily.rules_version), "tries": 0, "claimed": [], "best": {}, "style": _roll_style(p, d, date),
		"badges": int(old.get("badges", 0)), "log": old.get("log", []) if old.get("log") is Array else []}
	if str(old.get("date", "")) == date:  # the rules changed mid-day: what was paid stays paid
		out.claimed = old.get("claimed", [])
	p.settings["daily_match"] = out
	return out


## A gold-priced style you don't own yet ("" = you have them all).
static func _roll_style(p: Profile, d: Dictionary, date: String) -> String:
	var ids := []
	for it in Cosmetics.items(d.get("cosmetics", {})):
		if Cosmetics.unlock_type(it) == "gold" and not Cosmetics.earned(it, p) and not it.has("set"):
			ids.append(str(it.id))
	if ids.is_empty():
		return ""
	return str(ids[_rng("style:" + date).randi() % ids.size()])


## The first reward today that a run of `t` seconds hasn't reached and you
## haven't had ({} = you've had them all).
static func next_reward(cfg: Dictionary, st: Dictionary, t: float = 0.0) -> Dictionary:
	for rw in cfg.rewards:
		if float(rw.t) > t and not st.claimed.has(str(rw.id)):
			return rw
	return {}


## Pays every reward a run has now reached: [{reward, gold, genes, style}].
static func pay(p: Profile, d: Dictionary, st: Dictionary, t: float, lab_open: bool, now: int, item: String = "") -> Array:
	var out := []
	for rw in d.daily.rewards:
		if t < float(rw.t) or st.claimed.has(str(rw.id)):
			continue
		st.claimed.append(str(rw.id))
		var got := {"reward": rw, "gold": int(rw.get("gold", 0)), "genes": int(rw.get("genes", 0)), "style": "", "item": ""}
		if got.genes > 0 and not lab_open:
			got.gold += int(rw.get("gold_if_locked", got.genes * 60))
			got.genes = 0
		match str(rw.kind):
			"style":
				var id := str(st.get("style", ""))
				if id == "" or Cosmetics.earned(Cosmetics.find(d.cosmetics, id), p):
					got.gold += int(rw.get("gold_if_none", 0))
				else:
					p.cosmetics[id] = now
					got.style = id
			"item":  # the one you just played with, to take home
				if Items.give(p, d, item, int(rw.get("count", 1)), now) > 0:
					got.item = item
				else:
					got.gold += int(rw.get("gold_if_full", 0))
			"badge":
				st.badges = int(st.get("badges", 0)) + 1
		p.add_gold(got.gold, now)
		if got.genes > 0:
			p.genes += got.genes
			p.stats.genes_earned = int(p.stats.genes_earned) + got.genes
		out.append(got)
	return out


## Longer wins, then more kills.
static func beats(a: Dictionary, b: Dictionary) -> bool:
	if b.is_empty():
		return true
	var ta := int(a.time)
	var tb := int(b.time)
	return ta > tb or (ta == tb and int(a.kills) > int(b.kills))


## Stores a finished try. True when it is today's best.
static func record(st: Dictionary, run: Dictionary) -> bool:
	st.tries = int(st.tries) + 1
	if not beats(run, st.best):
		return false
	st.best = run
	var log: Array = st.log
	for k in range(log.size() - 1, -1, -1):
		if str(log[k].get("date", "")) == str(st.date):
			log.remove_at(k)
	log.append({"date": st.date, "rules": st.rules, "time": run.time, "kills": run.kills})
	while log.size() > 14:
		log.pop_front()
	return true


## What goes on a leaderboard later: the build as {weapon: level, evolved}.
static func run_entry(w: World, number_: int, rules: int) -> Dictionary:
	var build := []
	for id in w.wstats:
		build.append("%s%s" % [id, "*" if w.evolved.has(id) else str(int(w.owned[id]))])
	return {"day": number_, "rules": rules, "time": int(w.time), "kills": w.kills, "level": w.level, "build": build}


static func share_line(title: String, number_: int, best: Dictionary) -> String:
	var s := int(best.get("time", 0))
	return "%s daily #%d: %d:%02d%s" % [title, number_, s / 60, s % 60, " \u2605" if s >= 600 else ""]
