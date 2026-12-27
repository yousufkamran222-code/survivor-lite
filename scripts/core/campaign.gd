class_name Campaign
## Experimental overhaul round 2: replay value for the stage campaign.
## Stars: three goals per stage (data/stages.json `stars`), each paying gold
## the first time (stars.gold x stage number, x relapse.gold_mult on a
## Relapse stage). Stored in Profile.settings.stage_stars ({stage id: [bool,
## bool, bool]}): settings, so no save-format change. Pure logic, no Nodes.


## The goals: [{id, text}].
static func goals(d: Dictionary) -> Array:
	return d.get("stages", {}).get("stars", {}).get("goals", [])


## Which goals a finished run met. `run`: won, hp_frac (left at the end),
## boss_fight_s (seconds from her arrival to her death, < 0 if she lived).
static func met(d: Dictionary, run: Dictionary) -> Array:
	var out := []
	for g in goals(d):
		var ok := false
		if bool(run.get("won", false)):
			match str(g.id):
				"clear":
					ok = true
				"healthy":
					ok = float(run.get("hp_frac", 0.0)) >= float(g.get("hp_frac", 0.5))
				"fast":
					var bf := float(run.get("boss_fight_s", -1.0))
					ok = bf >= 0.0 and bf <= float(g.get("boss_s", 45.0))
		out.append(ok)
	return out


## Content that opens with stage clears (data/stages.json `features`).
static func features(d: Dictionary) -> Array:
	return d.get("stages", {}).get("features", [])


static func feature(d: Dictionary, id: String) -> Dictionary:
	for f in features(d):
		if str(f.id) == id:
			return f
	return {}


## Open once `cleared` stages reach its `stage`, after `or_runs` runs, or if
## this save already played that mode (never take back what a player had).
static func feature_open(d: Dictionary, p: Profile, id: String, cleared: int) -> bool:
	var f := feature(d, id)
	if f.is_empty():
		return false
	if cleared >= int(f.get("stage", 0)):
		return true
	if f.has("or_runs") and int(p.stats.runs) >= int(f.or_runs):
		return true
	if id == "lab" and (not p.lab.is_empty() or p.settings.has("lab_reset_at")):  # (a respec must not close it with your Genes inside)
		return true
	return str(f.kind) == "mode" and int(p.record(id).get("runs", 0)) > 0


## The features a first clear of stage number `cleared` (1-based) opens.
static func features_at(d: Dictionary, cleared: int) -> Array:
	return features(d).filter(func(f: Dictionary) -> bool: return int(f.get("stage", 0)) == cleared)


static func stars_of(p: Profile, stage_id: String) -> Array:
	var all: Dictionary = p.settings.get("stage_stars", {})
	var got: Array = all[stage_id] if all.get(stage_id) is Array else []
	var out := []
	for k in 3:
		out.append(k < got.size() and bool(got[k]))
	return out


static func count(p: Profile, stage_id: String) -> int:
	return stars_of(p, stage_id).count(true)


static func total(p: Profile, d: Dictionary) -> int:
	var n := 0
	for st in GameData.stage_list(d):
		n += count(p, str(st.id))
	return n


## Gold for one new star on stage k (0-based).
static func star_gold(d: Dictionary, k: int) -> int:
	var cfg: Dictionary = d.get("stages", {}).get("stars", {})
	var st := GameData.stage_def(d, k)
	var base := int(cfg.get("gold", 50)) * (int(st.get("base_index", k)) + 1)
	return int(round(base * (float(d.stages.get("relapse", {}).get("gold_mult", 1.0)) if bool(st.get("relapse", false)) else 1.0)))


## Records a run's stars on stage k. Returns {new: [goal index...], gold}
## (the gold is not paid here: the caller adds it to the run's gold).
static func record(p: Profile, d: Dictionary, k: int, run: Dictionary) -> Dictionary:
	var st := GameData.stage_def(d, k)
	var sid := str(st.get("id", ""))
	var have := stars_of(p, sid)
	var now := met(d, run)
	var new := []
	for i in mini(have.size(), now.size()):
		if now[i] and not have[i]:
			have[i] = true
			new.append(i)
	if not new.is_empty():
		if not (p.settings.get("stage_stars") is Dictionary):
			p.settings["stage_stars"] = {}
		p.settings.stage_stars[sid] = have
	return {"new": new, "gold": new.size() * star_gold(d, k)}
