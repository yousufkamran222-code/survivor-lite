extends SceneTree
## Trailer footage: plays one scripted "shot" of the real game (Main, real
## rendering, a bot or a scripted path at the controls, invincible) at a fixed
## 60 fps and saves the frames of its recording window as PNGs.
##
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --rendering-driver opengl3 \
##     --resolution 1920x1080 --fixed-fps 60 -s res://tools/footage/showcase.gd -- \
##     --shot horde --out /tmp/shots/horde [--crazygames] [--seed 11] [--every 1]
##
## CrazyGames footage always uses --crazygames, in both orientations (without it
## you record the old pre-campaign build): landscape 16:9 gets the desktop
## layout, portrait 2:3 (1080x1620) the phone layout. --every N keeps every Nth
## frame (quick previews). Prints "SHOT <name> frames N" when done. Visual only: nothing
## here changes the game, and the save it touches is the sandbox's.

const FPS := 60.0

var main: Node
var f := 0
var out := ""
var shot := "horde"
var seed_value := 11
var every := 1
var cfg := {}
var t := 0.0  # seconds since the shot started (after setup)
var saved := 0
var started := false
var bot: BalanceBot
var _fired := {}
var _path_i := 0
var _zoom0 := 1.0  # the layout's own camera zoom (landscape), before cfg.zoom


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	for i in a.size():
		match a[i]:
			"--shot": shot = a[i + 1]
			"--out": out = a[i + 1]
			"--seed": seed_value = int(a[i + 1])
			"--every": every = maxi(1, int(a[i + 1]))
	DirAccess.make_dir_recursive_absolute(out)
	cfg = _shot_cfg(shot)
	main = load("res://scenes/main.tscn").instantiate()
	main.name = "Main"
	main.intro_enabled = false
	root.add_child(main)


func _process(_delta: float) -> bool:
	f += 1
	if f == 4:
		_prepare_profile()
	if f == 12:
		_setup()
		started = true
	if not started:
		return false
	t += 1.0 / FPS
	_direct()
	if cfg.get("hide_hud", false):
		main.hud.visible = false
		main.pause_btn.visible = false
	var rec_from := float(cfg.warm)
	if t >= rec_from:
		var k := int(round((t - rec_from) * FPS))
		if k % every == 0:
			var img := root.get_texture().get_image()
			img.save_jpg("%s/%05d.jpg" % [out, saved], 0.95)  # PNG took seconds a frame at 1080p
			saved += 1
	if t >= float(cfg.warm) + float(cfg.dur):
		print("SHOT %s frames %d" % [shot, saved])
		return true
	return false


# ------------------------------------------------------------ shot list

## Campaign shots (stage = organ index; needs --crazygames): the current game.
func _campaign_cfg(name: String) -> Dictionary:
	var strong := {"bolt": 5, "multishot": 2, "orbit": 5, "nova": 5, "chain": 4, "haste": 4, "might": 4, "magnet": 3}
	var dashy := {"bolt": 3, "orbit": 2, "flagella2": 2, "might": 2}
	match name:
		"c_devour":  # the signature move: dash through the crowd, swallow, swell
			return {"stage": 0, "time": 40.0, "shop": 0.2, "loadout": dashy, "evolve": [], "warm": 4.0, "dur": 7.0, "devour": true}
		"c_blood":  # a full late-stage fight on the Bloodstream
			return {"stage": 1, "time": 170.0, "shop": 0.4, "loadout": strong, "evolve": ["bolt", "orbit"], "warm": 7.0, "dur": 7.0}
		"c_gut":
			return {"stage": 3, "time": 180.0, "shop": 0.6, "loadout": strong, "evolve": ["nova", "chain"], "warm": 7.0, "dur": 7.0}
		"c_evolution":  # a chest that evolves Pulse Bolt, mid-fight
			return {"stage": 0, "time": 120.0, "shop": 0.3, "loadout": {"bolt": 5, "multishot": 2, "nova": 3, "orbit": 3}, "evolve": [], "warm": 8.0, "dur": 9.0, "chest": true}
		"c_boss1":  # the Mother Cell arrives
			return {"stage": 0, "time": 178.0, "shop": 0.4, "loadout": strong, "evolve": ["bolt"], "warm": 3.0, "dur": 9.0}
		"c_boss3":  # the Spore Mother
			return {"stage": 2, "time": 258.0, "shop": 0.6, "loadout": strong, "evolve": ["bolt", "nova"], "warm": 3.0, "dur": 9.0}
		"c_cover":  # cover art: the big hero mid-meal, germs crowding in (no HUD)
			return {"stage": 0, "time": 8.0, "shop": 0.0, "loadout": {"orbit": 2}, "evolve": [], "warm": 1.0, "dur": 2.0,
				"hide_hud": true, "zoom": 2.4, "no_numbers": true, "cover": true}
	return {}


func _shot_cfg(name: String) -> Dictionary:
	if name.begins_with("c_"):
		return _campaign_cfg(name)
	var strong := {"bolt": 5, "multishot": 2, "orbit": 5, "vitality": 5, "nova": 5, "regen": 3, "chain": 5, "haste": 5, "might": 5, "magnet": 3}
	match name:
		"fever":  # Phase S3/S5 review: Fever Spike on its own in a busy dish (bolt kept low so the pulses read)
			return {"mode": "classic", "time": 230.0, "vir": 3, "shop": 0.5, "loadout": {"bolt": 2, "nova": 5, "regen": 5, "might": 3}, "evolve": ["nova"], "warm": 6.0, "dur": 4.0}
		"neural":  # Phase S4/S5 review: Neural Storm on its own
			return {"mode": "classic", "time": 230.0, "vir": 3, "shop": 0.5, "loadout": {"bolt": 2, "chain": 5, "haste": 5, "might": 3}, "evolve": ["chain"], "warm": 6.0, "dur": 4.0}
		"storm":  # Phase S5 review: Cytotoxic Storm on its own
			return {"mode": "classic", "time": 230.0, "vir": 3, "shop": 0.5, "loadout": {"bolt": 5, "multishot": 5, "might": 3}, "evolve": ["bolt"], "warm": 6.0, "dur": 4.0}
		"wall":  # Phase S5 review: Immune Wall on its own
			return {"mode": "classic", "time": 230.0, "vir": 3, "shop": 0.5, "loadout": {"bolt": 2, "orbit": 5, "vitality": 5, "might": 3}, "evolve": ["orbit"], "warm": 6.0, "dur": 4.0}
		"horde":  # final minute, everything evolved, the bot kiting through a full dish
			return {"mode": "classic", "time": 246.0, "vir": 4, "shop": 0.5, "loadout": strong, "evolve": ["bolt", "orbit", "nova", "chain"], "warm": 8.0, "dur": 12.0}
		"outbreak":  # a ring of germs closes in, then OUTBREAK: frenzy + gold blast (+ MEGA KILL)
			return {"mode": "classic", "time": 244.0, "vir": 4, "shop": 0.5, "loadout": {"bolt": 5, "multishot": 2, "nova": 5, "regen": 3, "orbit": 4, "might": 4}, "evolve": ["nova", "bolt"], "warm": 7.0, "dur": 6.5,
				"look": {"pop": "jackpot"}}
		"evolution":  # a chest that evolves Pulse Bolt into Cytotoxic Storm, mid-fight
			return {"mode": "classic", "time": 236.0, "vir": 3, "shop": 0.5, "loadout": {"bolt": 5, "multishot": 2, "nova": 4, "orbit": 3, "might": 3}, "evolve": [], "warm": 8.0, "dur": 9.0}
		"dash":  # four quick dashes through the crowd: Perfect Dodge + Overdrive
			return {"mode": "classic", "time": 250.0, "vir": 4, "shop": 0.5, "loadout": {"bolt": 5, "orbit": 4, "nova": 4, "chain": 3, "afterimage": 3, "lunge": 3, "flagella2": 2, "might": 3}, "evolve": [], "warm": 8.0, "dur": 6.0,
				"look": {"trail": "comet", "skin": "galaxy"}}
		"swarm":  # an ally army on Hunt
			return {"mode": "swarm", "time": 230.0, "vir": 3, "shop": 0.5, "loadout": {"bolt": 4, "nova": 3, "viral": 5, "hive": 5, "incubate": 3, "might": 3}, "evolve": [], "warm": 25.0, "dur": 8.0}
		"audit_infection":  # crazygamesv2 V1 review: a fresh Disinfection run from 0:00, the bot playing (use --every 60)
			return {"mode": "infection", "time": 0.0, "vir": 1, "shop": 0.0, "loadout": {}, "evolve": [], "warm": 0.5, "dur": 150.0}
		"hotstart":  # crazygamesv2 V8 review: the first-launch opening (three stages), prompts answered like a player
			return {"mode": "classic", "time": 0.0, "loadout": {}, "evolve": [], "warm": 0.5, "dur": 110.0, "hot": true}
		"ray":  # crazygamesv2 V7 review: Complement Ray
			return {"mode": "classic", "time": 150.0, "vir": 2, "shop": 0.5, "loadout": {"ray": 5, "bolt": 1, "might": 2}, "evolve": [], "warm": 6.0, "dur": 4.0}
		"mac":  # crazygamesv2 V7 review: Membrane Attack (evolved ray)
			return {"mode": "classic", "time": 220.0, "vir": 2, "shop": 0.5, "loadout": {"ray": 5, "might": 5, "bolt": 1}, "evolve": ["ray"], "warm": 6.0, "dur": 4.0}
		"tcells":  # crazygamesv2 V6 review: Killer T-Cells hunting
			return {"mode": "classic", "time": 150.0, "vir": 2, "shop": 0.5, "loadout": {"tcells": 5, "bolt": 1, "might": 2}, "evolve": [], "warm": 6.0, "dur": 4.0}
		"squadron":  # crazygamesv2 V6 review: T-Cell Squadron
			return {"mode": "classic", "time": 220.0, "vir": 2, "shop": 0.5, "loadout": {"tcells": 5, "multishot": 3, "bolt": 1, "might": 3}, "evolve": ["tcells"], "warm": 6.0, "dur": 4.0}
		"mines":  # crazygamesv2 V5 review: Interferon Mines behind a kiting cell
			return {"mode": "classic", "time": 150.0, "vir": 2, "shop": 0.5, "loadout": {"mines": 5, "bolt": 1, "might": 2}, "evolve": [], "warm": 6.0, "dur": 4.0}
		"cytokine":  # crazygamesv2 V5 review: Cytokine Field (evolved mines) chaining
			return {"mode": "classic", "time": 200.0, "vir": 2, "shop": 0.5, "loadout": {"mines": 5, "swift": 5, "bolt": 1, "might": 3}, "evolve": ["mines"], "warm": 6.0, "dur": 4.0}
		"lash":  # crazygamesv2 V4 review: Phago Lash in a crowd
			return {"mode": "classic", "time": 150.0, "vir": 2, "shop": 0.5, "loadout": {"lash": 5, "bolt": 1, "might": 2}, "evolve": [], "warm": 5.0, "dur": 4.0}
		"maw":  # crazygamesv2 V4 review: Engulfing Maw (evolved Phago Lash)
			return {"mode": "classic", "time": 200.0, "vir": 2, "shop": 0.5, "loadout": {"lash": 5, "magnet": 5, "bolt": 1, "might": 3}, "evolve": ["lash"], "warm": 5.0, "dur": 4.0}
		"audit_milestone":  # crazygamesv2 V2 review: the 10% and 40% Disinfection milestones on screen
			return {"mode": "infection", "time": 60.0, "vir": 1, "shop": 0.0, "loadout": {"bolt": 3, "orbit": 2}, "evolve": [], "warm": 1.0, "dur": 7.0}
		"infection":  # leave your land, loop round, claim a big slice of the dish
			return {"mode": "infection", "time": 150.0, "vir": 3, "shop": 0.5, "loadout": {"bolt": 4, "orbit": 3, "nova": 3, "swift": 4}, "evolve": [], "warm": 6.0, "dur": 9.0}
		"boss":  # the Mother Cell: slam telegraphs, phases, the bot dodging
			return {"mode": "classic", "time": 226.0, "vir": 3, "shop": 0.5, "loadout": strong, "evolve": ["bolt", "nova"], "warm": 5.0, "dur": 12.0}
		"cover":  # key art: no HUD, camera pushed in, everything evolved, a ring of germs bursting
			return {"mode": "classic", "time": 200.0, "vir": 4, "shop": 0.5, "loadout": strong, "evolve": ["bolt", "orbit", "nova", "chain"], "warm": 8.0, "dur": 2.0,
				"hide_hud": true, "zoom": 1.45, "no_numbers": true}
		"keyart":  # experimental overhaul cover: the hero with its eyes, a few orbs, a colourful crowd closing in (no HUD, close camera)
			return {"mode": "classic", "time": 150.0, "vir": 2, "shop": 0.3, "loadout": {"bolt": 2, "orbit": 3, "might": 2}, "evolve": [], "warm": 0.5, "dur": 1.2,
				"hide_hud": true, "zoom": 2.3, "no_numbers": true}
		"nucleus":  # towers holding the line on a late wave
			return {"mode": "nucleus", "time": 0.0, "vir": 2, "shop": 0.5, "loadout": {"bolt": 4, "nova": 3, "orbit": 3}, "evolve": [], "warm": 12.0, "dur": 8.0, "wave": 8}
	return {"mode": "classic", "time": 120.0, "loadout": {}, "evolve": [], "warm": 3.0, "dur": 5.0}


# ---------------------------------------------------------------- setup

func _prepare_profile() -> void:
	var sv := root.get_node("Save")
	sv.profile.onboarding["all"] = true
	sv.profile.onboarding["prologue_done"] = true
	var meta := {}
	for m in main.data.meta:  # a part-upgraded shop (cfg.shop: share of every tier)
		meta[m.id] = int(round((m.costs as Array).size() * float(cfg.get("shop", 0.5))))
	sv.meta_levels = meta
	sv.profile.stats["runs"] = maxi(int(sv.profile.stats.get("runs", 0)), 5)  # no first-run coach lines
	if cfg.has("stage"):
		sv.profile.settings["dev_all_virulence"] = false
		if not sv.profile.records.has("classic"):
			sv.profile._record("classic")
		sv.profile.records.classic["virulence"] = int(cfg.stage)
		sv.mode = "classic"
	else:
		sv.mode = str(cfg.mode)
		sv.profile.settings["dev_all_virulence"] = true
		sv.profile.set_virulence(str(cfg.mode), int(cfg.get("vir", 1)))
	sv.profile.settings["dev_all_cosmetics"] = true
	sv.profile.settings["cosmetics"] = {}
	var look: Dictionary = cfg.get("look", {})
	for cat in look:
		Cosmetics.equip(main.data.cosmetics, sv.profile, str(look[cat]))


func _setup() -> void:
	seed(seed_value)  # Main seeds its World from randi()
	if cfg.get("hot", false):
		Onboarding.reset(root.get_node("Save").profile)
		main._start_run(true)
	else:
		if cfg.has("stage"):
			main._select_stage(int(cfg.stage))
		main._start_run(false)
	var w: World = main.world
	w.bal.debug["invincible"] = true
	w.time = float(cfg.time)
	for id in cfg.loadout:
		w.owned[id] = int(cfg.loadout[id])
	for wid in cfg.evolve:
		w.evolved[wid] = w.evolution_defs[wid].id
	w._recompute_stats()
	w.p_hp = w.p_max_hp
	main.hud.show_perf = false  # the playtest FPS readout never goes in footage
	_zoom0 = main.view.base_zoom
	if cfg.get("no_numbers", false):
		main.view.bal.perf["max_damage_numbers"] = 0  # clean key art
	bot = BalanceBot.new(seed_value)
	main.autopilot = _steer
	main._hints = []
	main._hint_queue = []
	match shot:
		"c_cover":  # germs crowding the hero from all sides, small ones close enough to eat
			var ids := ["grunt", "swarm", "grunt", "swarm", "spitter", "swarm", "runner", "grunt"]
			for ring in 3:
				var n := 8 + ring * 5
				for k in n:
					var a := TAU * k / n + ring * 0.37
					var id: String = "swarm" if ring == 0 else ids[(k + ring * 3) % ids.size()]
					w._add_enemy(id, w.p_pos + Vector2(cos(a), sin(a)) * (105.0 + ring * 80.0 + (k % 3) * 14.0))
		"keyart":  # a colourful crowd in rings around the hero (cover art)
			var ids := ["grunt", "runner", "spitter", "charger", "splitter", "brute", "grunt", "swarm"]
			for ring in 3:
				var n := 9 + ring * 4
				for k in n:
					var a := TAU * k / n + ring * 0.4
					var id: String = ids[(k + ring * 3) % ids.size()]
					w._add_enemy(id, w.p_pos + Vector2(cos(a), sin(a)) * (250.0 + ring * 120.0 + (k % 2) * 25.0))
		"swarm":
			w.set_ally_order(0)  # Guard: a visible bodyguard ring
		"nucleus":
			_build_towers(w)
			w.wave = int(cfg.get("wave", 0))
			w.wave_t = 0.5


func _build_towers(w: World) -> void:
	for k in w.pad_pos.size():
		w.pad_tower[k] = k % w.tower_defs.size()
		w.pad_level[k] = (w.tower_defs[w.pad_tower[k]].levels as Array).size()
		w.towers_built += 1


# ---------------------------------------------------------------- driving

func _steer(w: World) -> Vector2:
	var warm := float(cfg.warm)
	match shot:
		"infection":
			if t >= warm - 0.3:
				return _follow_loop(w)
		"cover", "c_cover":
			return Vector2.ZERO
		"outbreak":
			if t >= warm and t < warm + 3.5:
				return Vector2.ZERO  # hold still while the ring closes in and bursts
	if cfg.get("devour", false) and t >= warm - 0.5:
		return _hunt(w)
	return bot.move(w)


## Toward the thickest knot of small germs, dashing into it.
func _hunt(w: World) -> Vector2:
	var best := Vector2.ZERO
	var best_n := 0
	for i in w.e_pos.size():
		var d := w.e_pos[i].distance_to(w.p_pos)
		if d < 90.0 or d > 320.0 or w.e_team[i] != 0:
			continue
		var n := 0
		for j in w.e_pos.size():
			if w.e_pos[i].distance_squared_to(w.e_pos[j]) < 80.0 * 80.0:
				n += 1
		if n > best_n:
			best_n = n
			best = w.e_pos[i]
	if best_n == 0:
		return bot.move(w)
	var dir := (best - w.p_pos).normalized()
	if best_n >= 3 and w.p_pos.distance_to(best) < 170.0 and w.p_dash_t <= 0.0:
		w.p_move = dir
		w.dash()
	return dir


## Infection: out of the start land, round a wide loop, back in to claim.
func _follow_loop(w: World) -> Vector2:
	var pts := [Vector2(0, -80), Vector2(380, -260), Vector2(560, 60), Vector2(420, 420), Vector2(60, 520), Vector2(-260, 360), Vector2(-120, 60), Vector2(0, 0)]
	if _path_i >= pts.size():
		return bot.move(w)
	var target: Vector2 = pts[_path_i]
	if w.p_pos.distance_to(target) < 30.0:
		_path_i += 1
	return (target - w.p_pos).normalized()


func _once(key: String, at: float) -> bool:
	if _fired.has(key) or t < at:
		return false
	_fired[key] = true
	return true


func _direct() -> void:
	var w: World = main.world
	if w == null:
		return
	# Level-ups and chests resolve silently (the evolution shot keeps its chest).
	if w.pending_levelups > 0 and w.state == "playing" and main.screen == "playing":
		w.open_banked()
		while w.state == "levelup":
			w.choose_upgrade(bot.pick(w))
	if main.screen == "chest" and shot != "evolution" and not cfg.get("chest", false):
		main._close_chest()
	w.p_hp = w.p_max_hp
	var warm := float(cfg.warm)
	if cfg.has("zoom"):
		main.view.base_zoom = _zoom0 * float(cfg.zoom)
	if cfg.get("chest", false):
		if _once("chest", warm + 0.8):
			w._open_chest(1)
		if main.screen == "chest" and t > warm + 3.0:
			main._close_chest()
	if cfg.get("devour", false):
		for k in 9:
			if _once("feed%d" % k, warm - 1.5 + k * 0.9):
				var at := w.p_pos + Vector2.from_angle(k * 2.3) * 230.0
				for j in 14:
					w._add_enemy("swarm" if j % 3 else "grunt", at + Vector2.from_angle(j * 2.4) * (8.0 + 5.0 * j))
	match shot:
		"hotstart":
			var c := w.coach()
			if c.get("target", "") == "dash" and w.p_dash_charges > 0:
				w.dash()
			if c.get("target", "") == "outbreak" and w.outbreak >= 1.0:
				main._trigger_outbreak()
		"audit_milestone":
			if _once("m10", warm + 0.3):
				_clean_to(w, 0.10)
				w._check_objective()
			if _once("m40", warm + 3.5):
				_clean_to(w, 0.40)
				w._check_objective()
		"outbreak":
			if _once("ring", warm + 0.2):
				for k in 96:
					var a := TAU * k / 96.0
					w._add_enemy("swarm" if k % 4 else "runner", w.p_pos + Vector2(cos(a), sin(a)) * (390.0 + 40.0 * (k % 3)))
			if _once("fill", warm + 0.6):
				w.outbreak = 1.0
			if _once("go", warm + 1.6):
				main._trigger_outbreak()
		"cover":
			if _once("ring", warm - 0.5):
				for k in 84:
					var a := TAU * k / 84.0
					w._add_enemy(["swarm", "runner", "grunt", "spitter"][k % 4], w.p_pos + Vector2(cos(a), sin(a)) * (380.0 + 36.0 * (k % 3)))
		"evolution":
			if _once("chest", warm + 0.8):
				w._open_chest(1)
			if main.screen == "chest" and t > warm + 3.0:
				main._close_chest()
		"dash":
			for k in 4:
				if _once("dash%d" % k, warm + 0.8 + k * 0.5):
					w.dash()


## Marks dish tiles clean (nearest the player first) until `f` of the dish is.
func _clean_to(w: World, f: float) -> void:
	var t := w.terr
	var order := []
	for i in t.tiles.size():
		if t.tiles[i] == Territory.NEUTRAL:
			order.append([t.center_of(i).distance_squared_to(w.p_pos), i])
	order.sort()
	for o in order:
		if t.infected_fraction() >= f:
			break
		t.tiles[o[1]] = Territory.OWNED
		t.owned_count += 1
		t.dirty.append(o[1])
