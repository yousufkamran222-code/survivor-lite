extends TestCase
## Trophy Room: medals cover every achievement, a tier pays once, claims
## survive a save round trip and a cloud merge, and the in-run numbers match
## what record_run adds.


func _all() -> Array:
	return Trophies.list(data().online)


func test_medals_cover_every_achievement_once() -> void:
	var online: Dictionary = data().online
	var seen := {}
	for t in _all():
		for tier in t.tiers:
			check(not seen.has(tier.id), "%s twice" % tier.id)
			seen[tier.id] = true
			check(int(tier.gold) > 0, "%s pays nothing" % tier.id)
	check_eq(seen.size(), (online.achievements as Array).size(), "achievements without a medal")


func test_campaign_drops_unreachable_tiers_and_medals() -> void:
	var d := data()
	GameData.apply_campaign_wording(d)
	var medals := Trophies.list(d.online)
	check_eq(medals.size(), 12, "campaign medals")
	var p := Profile.new()
	check_eq(int(Trophies.counts(p, medals)[1]), (d.online.achievements as Array).size(), "campaign tiers")


func test_a_tier_pays_once_and_only_when_earned() -> void:
	var medals := _all()
	var p := Profile.new()
	check(Trophies.claim(p, medals, "first_blood", 1).is_empty(), "claimed a locked tier")
	p.achievements["first_blood"] = 1
	check_eq(Trophies.state(p, "first_blood"), "ready")
	check_eq(Trophies.ready_gold(p, medals), 100)
	var got := Trophies.claim(p, medals, "first_blood", 2)
	check_eq(int(got.get("gold", 0)), 100)
	check_eq(p.gold, 100)
	check_eq(Trophies.state(p, "first_blood"), "claimed")
	check(Trophies.claim(p, medals, "first_blood", 3).is_empty(), "claimed twice")
	check_eq(p.gold, 100, "paid twice")


func test_claim_all_and_medal_level() -> void:
	var medals := _all()
	var p := Profile.new()
	p.achievements = {"first_blood": 1, "exterminator": 1, "rich": 1}
	var germ: Dictionary = medals[0]
	check_eq(Trophies.level(p, germ), 2)
	check_eq(str(Trophies.next_tier(p, germ).id), "pandemic")
	check_eq(Trophies.claim_all(p, medals, 5).size(), 3)
	check_eq(p.gold, 100 + 200 + 100)
	check_eq(Trophies.ready_tiers(p, medals).size(), 0)


func test_claims_survive_save_and_merge() -> void:
	var medals := _all()
	var a := Profile.new()
	a.achievements = {"first_blood": 1, "rich": 1}
	Trophies.claim(a, medals, "first_blood", 10)
	var b := Profile.from_dict(JSON.parse_string(JSON.stringify(a.to_dict())))
	check(Trophies.is_claimed(b, "first_blood"), "claim lost in the save")
	Trophies.claim(b, medals, "rich", 20)
	a.updated_at = 30  # the newer copy, which never claimed "rich"
	var m := Profile.merge(a, b)
	check(Trophies.is_claimed(m, "rich") and Trophies.is_claimed(m, "first_blood"), "a merge forgot a claim")


func test_prizes_are_the_cosmetics_on_the_same_number() -> void:
	var d := data()
	var names := []
	var medals := _all()
	for id in ["exterminator", "veteran", "dasher", "streak_100"]:
		var pz := Trophies.prizes(d.cosmetics, Trophies.find(medals, id).tier.def)
		check(not pz.is_empty(), "%s has no prize" % id)
		names.append(str(pz[0].name))
	check_eq(names, ["Pixels", "Candy", "Hearts", "Melody"])
	check(Trophies.prizes(d.cosmetics, Trophies.find(medals, "first_blood").tier.def).is_empty())


func test_closest_is_the_furthest_along_unearned_tier() -> void:
	var medals := _all()
	var p := Profile.new()
	check(Trophies.closest(p, medals).is_empty(), "a new player is close to nothing")
	p.stats.kills = 60
	p.stats.dashes = 900
	var c := Trophies.closest(p, medals)
	check_eq(str(c.tier.id), "dasher")
	check_eq([c.have, c.goal], [900, 1000])


func test_live_numbers_match_what_the_run_records() -> void:
	var d := data()
	var medals := _all()
	var p := Profile.new()
	p.stats.kills = 90
	p.stats.dashes = 995
	p.stats.evolved_ids = {"a": true}
	p.stats.kills_by_type = {"charger": 195}
	var run := {"kills": 20, "elites": 1, "bosses": 1, "dashes": 3, "conversions": 0, "level": 12, "best_streak": 101,
		"evolved": ["b"], "kills_by_type": {"charger": 5}}
	var live := Trophies.live_flat(p.flat(), p.stats.evolved_ids, run)
	var reached := Trophies.reached(p, medals, live)
	for id in ["first_blood", "mother_slayer", "evolved", "lancer_bane", "streak_100"]:
		check(reached.has(id), "%s not seen in the run" % id)
	check(not reached.has("dasher"), "998 dashes is not 1,000")
	# The same run recorded unlocks exactly those.
	var summary := {"won": false, "mode": "classic", "time": 100.0, "kills": 20, "elites": 1, "chests": 0, "evolved_ids": ["b"],
		"conversions": 0, "dashes": 3, "boss_killed": true, "level": 12, "best_streak": 101, "kills_by_type": {"charger": 5},
		"score": 0, "infected_pct": 0, "virulence": 1}
	var fresh := p.record_run(summary, d.online.achievements, 100)
	var ids := fresh.map(func(a: Dictionary) -> String: return a.id)
	ids.sort()
	reached.sort()
	check_eq(ids, reached, "the run's banner and the record disagree")
