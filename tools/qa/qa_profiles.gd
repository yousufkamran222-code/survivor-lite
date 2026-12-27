extends RefCounted
## Fixed profiles for the QA tools (docs/QA_PLAN.md), so a check never depends
## on whatever save happens to be on the machine (and never writes to it:
## `use()` points Save at scratch files first).
##   new:   a first launch (nothing played; Main starts Patient Zero).
##   fresh: a new player who has just finished Patient Zero (locked tiles,
##          0 gold, no Genes): the "empty state" screens.
##   rich:  everything open and owned, long records, big numbers: the
##          "worst case" for text widths and list lengths.


static func use(save: Node, kind: String, data: Dictionary) -> void:
	var pid := OS.get_process_id()  # parallel tool runs must not share a save file
	save.path = "user://qa_profile_%d.json" % pid
	save.backup = "user://qa_profile_%d.bak" % pid
	save.legacy = "user://qa_none.cfg"
	save.profile = make(kind, data)
	# Save's own _ready (load_save) runs after a tool's _initialize and reloads
	# from `path`: write this profile there, or the last tool run's comes back.
	save.write()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(save.backup))


static func make(kind: String, data: Dictionary) -> Profile:
	var p := Profile.new()
	if kind == "new":
		return p  # a first launch: Patient Zero starts by itself
	p.onboarding["prologue_done"] = true
	if kind == "fresh":
		return p
	p.onboarding["all"] = true
	p.gold = 987654
	p.genes = 4321
	for k in Profile.COUNTERS:
		p.stats[k] = 99999
	p.stats.time_played = 999999.0
	p.stats.best_level = 88
	p.stats.best_streak = 999
	for m in data.modes:
		p.records[m.id] = {"runs": 999, "wins": 321, "best_time": 3599.0, "best_score": 9999999, "best_kills": 99999,
			"best_level": 88, "best_infected_pct": 100.0, "best_conversions": 9999, "best_streak": 999, "virulence": 9}
		p.set_virulence(m.id, 10)
	for a in data.online.achievements:
		p.achievements[a.id] = 1
	for u in data.upgrades:
		if u.has("arsenal"):
			p.weapons[u.id] = 1
	for m in data.meta:
		p.meta_levels[m.id] = (m.costs as Array).size()
	for c in data.cosmetics.get("items", []):
		p.cosmetics[c.id] = 1
	p.lab = Lab.full_owned(data.lab)  # (2026-12-26: it owned no Lab, so no check ever ran with its perks on)
	p.settings["equipped_ability"] = "mitosis"
	p.updated_at = 1  # newer than a first launch's empty save, so as a cloud copy its settings win (as a real one's would)
	p.settings["used_upgrade"] = true  # (Early Bloom's level-ups must not open by themselves under a check)
	p.settings["dev_all_virulence"] = true
	return p
