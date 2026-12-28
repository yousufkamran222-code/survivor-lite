extends TestCase
## New-player start (data/onboarding.json): the Patient Zero prologue (a
## scripted run the bot can finish), mode coaches, staged unlocks, Profile v8.

const DT := 1.0 / 60.0


func _prologue(seed_value: int, p: Profile = null) -> World:
	var d := data()
	var w := World.new(GameData.apply_prologue(d), seed_value)
	w.emit_events = false
	w.start_tutorial(d.onboarding.prologue.beats, Onboarding.prologue_opts(d, p if p != null else Profile.new()))
	return w


## Plays a run the way a player would answer the prompts: open banked
## level-ups, dash / Outbreak when asked, close chests. Returns seconds.
func _play(w: World, max_s: float, seed_value: int) -> float:
	var bot := BalanceBot.new(seed_value)
	var t := 0.0
	while t < max_s:
		if w.pending_levelups > 0 and w.state == "playing":
			w.open_banked()
		if w.state == "levelup":
			w.choose_upgrade(bot.pick(w))
		elif w.state == "chest":
			w.close_chest()
		elif w.state != "playing":
			break
		var c := w.coach()
		if c.get("target", "") == "dash":
			w.dash()
		elif c.get("target", "") == "outbreak":
			w.trigger_outbreak()
		w.step(DT, bot.move(w))
		t += DT
	return t


func test_data_is_valid() -> void:
	var errors := GameData.validate(data())
	check(errors.is_empty(), str(errors))


func test_validation_catches_bad_beats() -> void:
	var d := data().duplicate(true)
	d.onboarding.prologue.beats.append({"id": "bad", "until": {"vibes": 1}, "target": "moon", "start": {"spawn": [{"id": "dragon"}], "offers": [["laser"]]}})
	var text := str(GameData.validate(d))
	for want in ["unknown condition", "unknown target", "unknown enemy", "unknown upgrade"]:
		check(text.contains(want), want + " in " + text)


func test_prologue_mode_is_scripted() -> void:
	var pd := GameData.apply_prologue(data())
	check_eq(str(pd.balance.mode_id), "prologue")
	check(pd.waves.events.is_empty(), "no timed events: the beats spawn things")
	check(float(pd.waves.elites.first_s) > 9000.0, "no timed elites")
	check(float(pd.balance.run_length_s) > 9000.0, "the finale ends it, not the clock")
	check(float(data().waves.elites.first_s) < 100.0, "normal waves untouched")


func test_bot_finishes_the_prologue_with_an_evolution() -> void:
	var w := _prologue(5)
	var t := _play(w, 360.0, 5)
	check_eq(w.state, "won", "finished in %.0f s at beat %s" % [t, w.tut.beat().get("id", "end")])
	check(w.evolved.has("bolt"), "first prologue evolves Pulse Bolt")
	check(w.boss_killed, "the Mother Cell died")
	check(w.picks >= 3, "picked upgrades")
	check(w.dashes >= 1 and w.outbreaks >= 1, "dashed and used Outbreak")
	check(t > 90.0 and t < 330.0, "about 4 minutes, took %.0f s" % t)
	check(w.tut.boss_s > 0.0)


## Overhaul Patient Zero (balance.overhaul.prologue, Phase Q): its
## overrides and beat changes apply only when passed in, the beat ids it names
## exist, the hidden HP floor stays above the low-HP warning, and the bot still
## finishes it.
func test_crazygames_prologue() -> void:
	var d := data()
	var cg: Dictionary = d.balance.overhaul.prologue
	var ids := []
	for b in d.onboarding.prologue.beats:
		ids.append(str(b.id))
	for id in cg.beats:
		check(ids.has(id), "overhaul.prologue.beats names a real beat: %s" % id)
	var plain := GameData.prologue_beats(d)
	check_eq(plain, d.onboarding.prologue.beats, "no extra: the normal beats")
	var beats := GameData.prologue_beats(d, cg)
	check_eq(str(beats[ids.find("fire")].text), "", "fire is silent here")
	check(str(d.onboarding.prologue.beats[ids.find("fire")].text) != "", "the data itself is untouched")
	var pd := GameData.apply_prologue(d, cg)
	check(float(pd.balance.hp_floor) > float(d.balance.juice.lowhp_frac), "floor above the low-HP warning")
	check(float(pd.balance.player.regen) > 0.0 and float(d.balance.player.regen) == 0.0, "regen only in this prologue")
	check_eq(float(pd.balance.difficulty.boss_hp_mult), float(d.onboarding.prologue.overrides.difficulty.boss_hp_mult), "nested overrides merge")
	check_eq(GameData.apply_prologue(d).balance.hp_floor, d.onboarding.prologue.overrides.hp_floor, "other builds: the normal prologue")
	var w := World.new(pd, 5)
	w.emit_events = false
	w.start_tutorial(beats, Onboarding.prologue_opts(d, Profile.new()))
	var t := _play(w, 360.0, 5)
	check_eq(w.state, "won", "finished in %.0f s at beat %s" % [t, w.tut.beat().get("id", "end")])
	check(w.boss_killed and w.evolved.has("bolt"))


## The overhaul's hot start (balance.overhaul.hot_start, Phase R4): valid
## beats, much shorter than Patient Zero, and the bot (answering prompts like a
## player) finishes it with an evolution and an Outbreak.
func test_hot_start() -> void:
	var d := data()
	var beats := GameData.hot_start_beats(d)
	check(beats.size() >= 5, "hot start has beats")
	check(bool(d.balance.overhaul.hot_start.enabled))
	var w := World.new(GameData.apply_prologue(d, d.balance.overhaul.prologue), 5)
	w.emit_events = false
	w.start_tutorial(beats, Onboarding.prologue_opts(d, Profile.new()))
	var t := _play(w, 240.0, 5)
	check_eq(w.state, "won", "finished in %.0f s at beat %s" % [t, w.tut.beat().get("id", "end")])
	check(w.evolved.has("bolt"), "an evolution inside the opening")
	check(w.outbreaks >= 1 and w.dashes >= 1)
	check(t < 120.0, "short: %.0f s (Patient Zero is ~3 min)" % t)
	var full := _prologue(5)
	var tf := _play(full, 360.0, 5)
	check(tf > t + 5.0, "shorter than Patient Zero (%.0f s vs %.0f s; both end on the Mother Cell since V8)" % [t, tf])


func test_prologue_cannot_kill_you() -> void:
	var w := _prologue(9)
	w.p_iframes = 0.0
	for k in 50:
		w.p_iframes = 0.0
		w._hurt(500.0, "test")
	check(w.state == "playing" and w.p_hp > 0.0, "HP floor holds")


func test_replays_rotate_the_showcase() -> void:
	var d := data()
	var p := Profile.new()
	var seen := []
	for k in 4:
		var o := Onboarding.prologue_opts(d, p)
		seen.append(o.showcase)
		Onboarding.record_prologue(p, 100, 50, k)
	check_eq(seen, ["bolt", "orbit", "nova", "chain"])
	check_eq(str(Onboarding.prologue_opts(d, Profile.new()).partner), "multishot")
	var w := _prologue(21, p)  # 5th run: bolt again; a 2nd-run profile would be orbit
	check_eq(w.showcase, "bolt")


func test_orbit_showcase_also_evolves() -> void:
	var d := data()
	var p := Profile.new()
	Onboarding.record_prologue(p, 1, 1, 1)
	var w := _prologue(8, p)
	check_eq(w.showcase, "orbit")
	_play(w, 360.0, 8)
	check(w.evolved.has("orbit"), "Immune Wall shown on the 2nd prologue")


func test_forced_offers_and_granted_levels() -> void:
	var w := World.new(GameData.apply_prologue(data()), 3)
	w.forced_offers = [["orbit", "nova", "might"]]
	w.grant_level()
	check(w.open_banked())
	check_eq(w.offers, ["orbit", "nova", "might"])
	w.choose_upgrade("nova")
	check_eq(w.picks, 1)
	w.grant_level()
	w.open_banked()
	check_eq(w.offers.size(), 3, "back to normal rolls")


func test_score_and_medals() -> void:
	var pc: Dictionary = data().onboarding.prologue
	var slow := Onboarding.prologue_score(pc, 300, 50, 60.0)
	var fast := Onboarding.prologue_score(pc, 300, 50, 10.0)
	check(fast > slow, "a quick boss kill scores more")
	check(Onboarding.medal(pc, 0).is_empty())
	check_eq(str(Onboarding.medal(pc, 999999).id), "gold")


func test_prologue_never_counts_as_a_run_or_a_mode() -> void:
	var p := Profile.new()
	check(not Onboarding.prologue_done(p))
	check(Onboarding.record_prologue(p, 500, 200, 7), "first score is a best")
	check(Onboarding.prologue_done(p))
	check_eq(int(p.stats.runs), 0)
	check_eq(int(p.flat().modes_won), 0)
	check_eq(int(p.flat().best_virulence), 0)
	check_eq(int(p.flat().best_score_prologue), 500)
	check(not Onboarding.record_prologue(p, 100, 10, 8))
	check_eq(Onboarding.prologue_runs(p), 2)


func test_unlocks_follow_runs_and_wins() -> void:
	var d := data()
	var p := Profile.new()
	check(not Onboarding.unlocked(d, p, "classic"), "nothing before the prologue")
	Onboarding.record_prologue(p, 1, 1, 1)
	check(Onboarding.unlocked(d, p, "classic") and Onboarding.unlocked(d, p, "shop"))
	for id in ["style", "infection", "swarm", "nucleus", "virulence", "lab"]:
		check(not Onboarding.unlocked(d, p, id), id + " locked at first")
	p.stats.runs = 2
	check(Onboarding.unlocked(d, p, "style"))
	check(not Onboarding.unlocked(d, p, "infection"))
	p.stats.wins = 1
	check(Onboarding.unlocked(d, p, "infection"), "a win opens Infection early")
	check(Onboarding.unlocked(d, p, "virulence"))
	check(not Onboarding.unlocked(d, p, "lab"), "the Lab needs Genes")
	p.stats.genes_earned = 4
	check(Onboarding.unlocked(d, p, "lab"))
	p.stats.runs = 7
	check(Onboarding.unlocked(d, p, "nucleus"))
	check_eq(Onboarding.unlock_text(d, Profile.new(), "swarm"), "Play 5 more runs to unlock")
	check_eq(Onboarding.unlock_text(d, Profile.new(), "infection"), "Play 3 more runs or win a run to unlock")
	check_eq(Onboarding.unlock_text(d, Profile.new(), "lab"), "Win a run (it earns Genes) to unlock")
	check_eq(Onboarding.unlock_text(d, Profile.new(), "infection", true), "3 more runs or a win")
	check_eq(Onboarding.unlock_text(d, Profile.new(), "virulence", true), "Win a run")


func test_announcements_once_and_free_style_pick() -> void:
	var d := data()
	var p := Profile.new()
	check(Onboarding.pending_announcements(d, p).is_empty(), "nothing before the prologue")
	Onboarding.record_prologue(p, 1, 1, 1)
	var ids := []
	for u in Onboarding.pending_announcements(d, p):
		ids.append(u.id)
		Onboarding.mark_announced(p, u.id)
	check_eq(ids, ["classic", "shop"])
	check(Onboarding.pending_announcements(d, p).is_empty())
	check(Onboarding.is_new(p, "shop"))
	Onboarding.mark_opened(p, "shop")
	check(not Onboarding.is_new(p, "shop"))
	p.stats.runs = 2
	check(not Onboarding.free_pick(p))
	Onboarding.mark_announced(p, "style")
	check(Onboarding.free_pick(p), "Style comes with one free item")


func test_coaches_and_ads() -> void:
	var d := data()
	var p := Profile.new()
	check(Onboarding.coach_due(d, p, "infection"))
	check(not Onboarding.coach_due(d, p, "classic"), "Classic has no coach (the prologue taught it)")
	Onboarding.mark_coached(p, "infection")
	check(not Onboarding.coach_due(d, p, "infection"))
	check(not Onboarding.ads_allowed(d, p))
	p.stats.runs = 3
	check(Onboarding.ads_allowed(d, p))


func test_veteran_saves_keep_everything() -> void:
	var d := data()
	var old := Profile.from_dict({"version": 7, "gold": 900, "stats": {"runs": 40, "wins": 0}})
	check(Onboarding.prologue_done(old), "no forced prologue for existing players")
	for u in d.onboarding.unlocks:
		check(Onboarding.unlocked(d, old, u.id), u.id + " stays open")
	check(Onboarding.pending_announcements(d, old).is_empty(), "no unlock banner for veterans")
	check(not Onboarding.coach_due(d, old, "swarm"))
	check(Onboarding.ads_allowed(d, old))
	var fresh := Profile.from_dict({"version": 7, "gold": 0})
	check(not Onboarding.prologue_done(fresh), "a save that never played gets the new start")
	var q := Profile.from_dict(JSON.parse_string(JSON.stringify(old.to_dict())))
	check(bool(q.onboarding.all), "survives a round trip")
	check_eq(Profile.new().settings.mode, "classic", "new players start in Classic")


func test_merge_keeps_onboarding_progress() -> void:
	var a := Profile.new()
	a.onboarding = {"prologue_done": true, "coached": {"swarm": true}}
	a.updated_at = 1
	var b := Profile.new()
	b.onboarding = {"announced": {"shop": true}}
	b.updated_at = 2
	var m := Profile.merge(a, b)
	check(bool(m.onboarding.get("prologue_done", false)))
	check(m.onboarding.coached.has("swarm") and m.onboarding.announced.has("shop"))


func test_coach_beats_finish_in_their_modes() -> void:
	var d := data()
	for mode in ["infection", "swarm", "nucleus"]:
		var w := World.new(GameData.apply_mode(d, mode), 4)
		w.emit_events = false
		w.start_tutorial(d.onboarding.coaches[mode])
		_play(w, 150.0, 4)
		check(w.tut.done or w.state != "playing", "%s coach reached the end (at %s)" % [mode, w.tut.beat().get("id", "end")])


func test_free_style_pick() -> void:
	var cfg: Dictionary = data().cosmetics
	var p := Profile.new()
	check(not Cosmetics.take_free(cfg, p, "mint", 2500, 1), "no pick before the Style unlock")
	Onboarding.mark_announced(p, "style")
	check(not Cosmetics.take_free(cfg, p, "royal", 2500, 1), "too pricey for the free pick")
	check(not Cosmetics.take_free(cfg, p, "golden", 2500, 1), "prestige items aren't free")
	check(Cosmetics.take_free(cfg, p, "ember", 2500, 1))
	check(p.cosmetics.has("ember") and p.gold == 0)
	check(not Onboarding.free_pick(p), "only one")
	check(not Cosmetics.take_free(cfg, p, "mint", 2500, 2))


func test_gold_medal_skin_matches_the_gold_medal() -> void:
	var d := data()
	var gold := 0
	for m in d.onboarding.prologue.medals:
		if m.id == "gold":
			gold = int(m.score)
	var it := Cosmetics.find(d.cosmetics, "prototype")
	check_eq(int(it.unlock.goal), gold)
	check_eq(str(it.unlock.stat), "best_score_prologue")
	var p := Profile.new()
	Onboarding.record_prologue(p, gold, 300, 1)
	check(Cosmetics.earned(it, p))


func test_card_hints_for_new_players_only() -> void:
	var d := data()
	var p := Profile.new()
	check(Onboarding.card_hint(d, p, "lunge", false).begins_with("Dash through"))
	check_eq(Onboarding.card_hint(d, p, "nope", false), "")
	p.stats.runs = int(d.onboarding.card_hint_runs)
	check_eq(Onboarding.card_hint(d, p, "lunge", false), "", "gone after the early runs")
	check(Onboarding.card_hint(d, p, "lunge", true) != "", "always in Patient Zero")
	var vet := Profile.from_dict({"version": 7, "stats": {"runs": 3}})
	check_eq(Onboarding.card_hint(d, vet, "lunge", false), "", "veterans don't get them")
	for u in d.upgrades:
		var h := str(d.onboarding.card_hints.get(u.id, ""))
		check(h != "", "%s has a card hint" % u.id)
		check(h.length() <= 44, "%s hint fits a card (%d chars)" % [u.id, h.length()])


## Plays the prologue (answering prompts) until beat `id` starts.
func _until_beat(w: World, id: String, seed_value: int) -> bool:
	var bot := BalanceBot.new(seed_value)
	var t := 0.0
	while t < 200.0:
		var bid := str(w.tut.beat().get("id", ""))
		if bid == id:
			return true
		if w.pending_levelups > 0 and w.state == "playing" and not bid in ["move", "fire", "gems"]:
			w.open_banked()  # a new player doesn't know about UPGRADE before it is pointed out
		if w.state == "levelup":
			w.choose_upgrade(bot.pick(w))
		elif w.state == "chest":
			w.close_chest()
		var c := w.coach()
		if c.get("target", "") == "dash":
			w.dash()
		elif c.get("target", "") == "outbreak":
			w.trigger_outbreak()
		w.step(DT, bot.move(w))
		t += DT
	return false


## Pass B (2026-11-14): the UPGRADE prompt came at level 3-4 because early
## level-ups were banked silently. It now comes on the first level-up.
func test_upgrade_prompt_on_the_first_level_up() -> void:
	for s in [2, 4, 9]:
		var w := _prologue(s)
		check(_until_beat(w, "upgrade", s), "reaches the upgrade beat")
		check_eq(w.level, 2, "seed %d: the first level-up is the one you're asked to spend" % s)


## Tap beats freeze the run (Main only polls) until the tap, then move on.
func test_tap_beats_pause_until_tapped() -> void:
	var w := _prologue(4)
	check(_until_beat(w, "upgrade", 4))
	check(not w.tut.paused(), "the prompt pops before the pause")
	for i in 30:
		w.step(DT, Vector2.ZERO)
	check(w.tut.paused(), "then the run stands still")
	var t0 := w.time
	for i in 60:
		w.tut.poll(w)
	check_eq(w.time, t0, "polling doesn't move the run")
	check(w.open_banked())
	w.choose_upgrade(w.offers[0])
	w.tut.poll(w)
	check(not w.tut.paused(), "the tap ends the pause")
	check_eq(str(w.tut.beat().id), "lancer")


## The dash prompt waits for the Lancer's real lunge (it used to fire on a
## timer while the Lancer was far away and harmless).
func test_dash_prompt_waits_for_the_lunge() -> void:
	for s in [3, 4, 9]:
		var w := _prologue(s)
		check(_until_beat(w, "dash", s))
		check(w.lancer_lunging(), "seed %d: a Lancer is winding up or lunging when DASH NOW shows" % s)


## A missed dash pauses with a pointer, but never while the dash recharges
## (the cooldown needs the run to keep going).
func test_missed_dash_pause_never_deadlocks() -> void:
	var w := _prologue(4)
	check(_until_beat(w, "dash", 4))
	w.p_dash_charges = 0
	for i in 200:
		w.step(DT, Vector2.ZERO)
		check(not w.tut.paused() or w.p_dash_charges > 0, "no pause without a charge")
		if str(w.tut.beat().id) != "dash":
			break


## crazygamesv2 V8: the hot start runs in three stages, each announced and cleared.
func test_hot_start_stages() -> void:
	var d := data()
	var w := World.new(GameData.apply_prologue(d, d.balance.overhaul.prologue), 6)
	w.start_tutorial(GameData.hot_start_beats(d), Onboarding.prologue_opts(d, Profile.new()))
	var starts := []
	var clears := []
	var t := 0.0
	var bot := BalanceBot.new(6)
	while w.state != "won" and t < 240.0:
		if w.pending_levelups > 0 and w.state == "playing":
			w.open_banked()
		if w.state == "levelup":
			w.choose_upgrade(str(w.offers[0]))
		if w.state == "chest":
			w.close_chest()
		var c := w.coach()
		if c.get("target", "") == "dash":
			w.dash()
		if c.get("target", "") == "outbreak":
			w.trigger_outbreak()
		w.step(1.0 / 30.0, bot.move(w))
		t += 1.0 / 30.0
		for ev in w.events:
			if ev.type == "stage_start":
				starts.append(int(ev.n))
			elif ev.type == "stage_clear":
				clears.append(int(ev.n))
		w.events.clear()
	check_eq(starts, [1, 2, 3], "three stages announced (stopped at beat %s)" % str(w.tut.beat().get("id", "end")))
	check_eq(clears, [1, 2, 3], "and each cleared")
	check_eq(w.state, "won")
	check(w.boss_killed, "ends on the Mother Cell")


## B-010: IMMUNE SURGE fired just before its beat (the horde filled the meter)
## froze the opening for good: the beat refilled a meter that can't be used
## mid-frenzy, then paused the run, so the frenzy never ran out. Now the
## frenzy in progress counts, and a tap beat never freezes an unusable button.
func test_surge_fired_before_its_beat_never_locks() -> void:
	for early in [true, false]:
		var d := data()
		var w := World.new(GameData.apply_prologue(d, d.balance.overhaul.prologue), 7)
		w.emit_events = false
		w.start_tutorial(GameData.hot_start_beats(d), Onboarding.prologue_opts(d, Profile.new()))
		check(_until_beat(w, "horde", 7), "reaches the horde")
		var before := w.outbreaks
		w.outbreak = 1.0
		check(w.trigger_outbreak(), "Q pressed during the horde")
		if not early:  # the frenzy still running when a later beat asks again
			w.tut._start(w, w.tut.index)
		var frames := 0
		while frames < 60 * 40 and str(w.tut.beat().get("id", "")) in ["horde", "outbreak"]:
			if w.tut.paused():
				w.tut.poll(w)  # what Main does: no step while paused
			else:
				if w.pending_levelups > 0 and w.state == "playing":
					w.open_banked()
				if w.state == "levelup":
					w.choose_upgrade(str(w.offers[0]))
				elif w.state == "chest":
					w.close_chest()
				w.step(DT, Vector2.ZERO)
			frames += 1
		check_eq(str(w.tut.beat().get("id", "")), "frenzy", "moved on without a second tap (early=%s)" % early)
		check_eq(w.outbreaks, before + 1, "one Surge, not a forced second one")


## Tap beats only freeze buttons that work right now.
func test_tap_beats_never_freeze_an_unusable_button() -> void:
	var w := _prologue(4)
	check(_until_beat(w, "upgrade", 4))
	for i in 30:
		w.step(DT, Vector2.ZERO)
	check(w.tut.paused())
	w.pending_levelups = 0  # nothing to spend (opened some other way)
	w.tut.poll(w)
	check(not w.tut.paused(), "no banked level: the run goes on")
	check(not w.tut.can_act(w, "outbreak"), "an empty meter can't be tapped")


# ------------------------------------------------- QT: the opening tutorial

func _hot(seed_value: int) -> World:
	var d := data()
	var w := World.new(GameData.apply_prologue(d, d.balance.overhaul.prologue), seed_value)
	w.emit_events = false
	w.start_tutorial(GameData.hot_start_beats(d), Onboarding.prologue_opts(d, Profile.new()))
	return w


## One frame the way Main runs it: frozen → poll with real time, else step.
func _frame(w: World, move: Vector2) -> void:
	if w.tut != null and w.tut.paused():
		w.tut.poll(w, DT)
	else:
		w.step(DT * (0.4 if w.tut != null and w.tut.slowmo() else 1.0), move)


## DASH NOW freezes exactly when the Lancer's lunge is about to hit (it used
## to freeze 2 s after the wind-up began, with the lunge long over), and the
## Lancer can't die to auto-fire before that; the dash pops it.
func test_dash_now_freezes_at_the_impact() -> void:
	for opening in ["hot", "zero"]:
		for s in [3, 4, 9, 12]:
			var w := _hot(s) if opening == "hot" else _prologue(s)
			check(_until_beat(w, "lancer", s), "%s %d: reaches the Lancer" % [opening, s])
			var g := w.tut.guard_index(w)
			check(g >= 0, "the Lancer is guarded")
			var frames := 0
			while not w.tut.paused() and frames < 60 * 30:
				if w.pending_levelups > 0 and w.state == "playing":
					w.open_banked()
				if w.state == "levelup":
					w.choose_upgrade(str(w.offers[0]))
				_frame(w, Vector2.ZERO)  # standing still in its lane, never dashing
				frames += 1
			g = w.tut.guard_index(w)
			check(w.tut.paused(), "%s %d: the run froze" % [opening, s])
			check_eq(str(w.tut.beat().id), "dash")
			check(g >= 0 and w.e_phase[g] == 2, "%s %d: frozen mid-lunge" % [opening, s])
			if g >= 0:
				check(w.e_pos[g].distance_to(w.p_pos) < 200.0, "%s %d: and close (%.0f px)" % [opening, s, w.e_pos[g].distance_to(w.p_pos)])
			check_eq(str(w.tut.prompt.text), "DASH NOW!")
			check(w.dash(), "the dash works while frozen")
			w.tut.poll(w, DT)
			check(str(w.tut.beat().id) != "dash", "and ends the beat")
			check_eq(w.tut.guard_index(w), -1, "the dash popped the Lancer")


## The Surge meter can't fill before its beat (B-010's horde filled it early).
func test_surge_meter_waits_for_its_beat() -> void:
	var w := _hot(8)
	var bot := BalanceBot.new(8)
	var t := 0.0
	while str(w.tut.beat().get("id", "")) != "outbreak" and t < 200.0:
		check(w.outbreak < 1.0, "meter not full before its beat (beat %s)" % str(w.tut.beat().get("id", "")))
		if w.outbreak >= 1.0:
			return
		if w.pending_levelups > 0 and w.state == "playing":
			w.open_banked()
		if w.state == "levelup":
			w.choose_upgrade(bot.pick(w))
		elif w.state == "chest":
			w.close_chest()
		if w.coach().get("target", "") == "dash":
			w.dash()
		_frame(w, bot.move(w))
		t += DT
	check_eq(str(w.tut.beat().get("id", "")), "outbreak")
	check(w.outbreak_ready(), "its beat hands it over full")


## A frozen tap beat lets go on its own after FREEZE_MAX_S real seconds.
func test_freeze_never_holds_longer_than_the_cap() -> void:
	var w := _prologue(4)
	check(_until_beat(w, "upgrade", 4))
	var frames := 0
	while str(w.tut.beat().id) == "upgrade" and frames < 60 * 30:
		_frame(w, Vector2.ZERO)  # never taps UPGRADE
		frames += 1
	check(frames < 60 * (Tutorial.FREEZE_MAX_S + 2.0), "moved on after %.1f s" % (frames * DT))


## Real players press early, late, mash everything or never press: every
## style finishes both openings with no beat holding the run for long.
func test_every_player_style_finishes_the_opening() -> void:
	for opening in ["hot", "zero"]:
		for style in ["cue", "mash", "late", "never"]:
			var s := 21
			var w := _hot(s) if opening == "hot" else _prologue(s)
			var bot := BalanceBot.new(s)
			var rng := RandomNumberGenerator.new()
			rng.seed = s
			var t := 0.0
			var frozen := 0.0
			var worst := 0.0
			var worst_beat := ""
			while w.state != "won" and t < 420.0:
				var c := w.coach()
				var tgt := str(c.get("target", ""))
				frozen = frozen + DT if w.tut.paused() else 0.0
				if frozen > worst:
					worst = frozen
					worst_beat = str(w.tut.beat().get("id", ""))
				var act := false
				match style:
					"cue":
						act = tgt != ""
					"mash":
						act = rng.randf() < 0.08
					"late":
						act = frozen > 3.0
					"never":
						act = false
				if w.state == "levelup":
					w.choose_upgrade(str(w.offers[rng.randi() % w.offers.size()]))
				elif w.state == "chest":
					w.close_chest()
				elif act:
					if style == "mash" or tgt == "dash":
						w.dash()
					if style == "mash" or tgt == "outbreak":
						w.trigger_outbreak()
					if (style == "mash" or tgt == "upgrade") and w.pending_levelups > 0:
						w.open_banked()
				_frame(w, bot.move(w))
				t += DT
			check_eq(w.state, "won", "%s/%s: finished (stuck at %s after %.0f s)" % [opening, style, str(w.tut.beat().get("id", "end")), t])
			check(worst <= Tutorial.FREEZE_MAX_S + 0.1, "%s/%s: longest freeze %.1f s (%s)" % [opening, style, worst, worst_beat])
