extends Node
## Game flow: menu -> run -> level-ups -> death/victory -> results -> menu.
## Owns the World (simulation), WorldView (rendering) and all UI screens.
## Everything is built in code so this file plus data/ describes the game.

var data: Dictionary
var bal: Dictionary
var pal := {}
var world: World
var view: WorldView
var hud_layer: CanvasLayer
var hud: HudOverlay
var ui_root: Control
var pause_btn: Button
var skip_btn: Button  # CrazyGames build only: SKIP TUTORIAL during a first Patient Zero
var crazygames := GameData.is_crazygames()  # the CrazyGames web build (docs/CRAZYGAMES_PLAN.md)
var _cloud_wait: Profile = null  # a CrazyGames cloud save that arrived mid-run (merged at the next menu)
var _hot_start := false  # this run is the overhaul's hot start (balance.overhaul.hot_start), not Patient Zero
var campaign := false  # experimental overhaul: stages (data/stages.json) instead of modes + Virulence
var stages_build := false  # the campaign build (never toggled; `campaign` is off during a side mode run)
var _side := ""  # the side mode being played from the campaign menu ("" = none)
var overhaul := false  # the CrazyGames overhaul (balance.overhaul): CrazyGames build, or every build with all_builds
var autopilot := Callable()  # tools/footage/showcase.gd steers the cell (unset in the game)
var _hud_hand := false  # the mouse is on a HUD button (pointing-hand cursor)
var landscape := false  # CrazyGames build in a wide window: landscape layout (_apply_orientation)
var screen := "menu"  # menu | playing | levelup | chest | dead | results | paused
var hitstop := 0.0
var _claim_chain := 0  # crazygamesv2 V2: claims in quick succession (pitch ladder)
var _claim_last_t := -99.0
var _screen_since := 0  # ms when the current screen was set (_key_grace)
var _death_beat := -1.0  # overhaul: real seconds left of the death beat (-1 = none running)
var _stage_clear_t := -99.0  # crazygamesv2 V8: run time of the last STAGE CLEAR
var _neural_stop_t := -100.0  # run time of the last Neural Storm freeze (rate limit)
const MAX_STEP_DT := 1.0 / 30.0

var _menu: Array
var _levelup: Array
var _dead: Array
var _results: Array
var _pause: Array
var _chest: Array
var _build: Array  # in-run BUILD overlay (paused)
var _victory: Array  # Nucleus: COLLECT or KEEP GOING
var _countdown := 0
var _bench: Benchmark = null  # on-device benchmark in progress
var _bench_bot: BalanceBot
var _bench_perf := false
var _bench_taps := 0
var _bench_tap_ms := 0
var bench_result := ""  # last benchmark line (also read by tools/sim/bench_render.gd)
var _picking := false  # a level-up pick is animating
var _cards: Array[Button] = []  # the level-up cards on screen
var _chest_cont: Button = null  # the chest's CONTINUE once it shows (Space/Enter/E press it)
var _chest_show: ChestShow = null  # the opening animation (a tap or key skips ahead)
var _chest_fast := false  # a second tap: every reward at once
var _pick_keys: Array[Button] = []  # level-up cards in key order (1-4 pick, any build)
var _evo_by_passive := {}  # passive id -> evolution def
var _evo_by_weapon := {}  # weapon id -> evolution def
var _results_gold := 0
var _results_doubled := false
var _summary := {}
var _menu_bg: MenuBackground
var _new_achievements: Array = []
var _trophy_screen: TrophyScreen = null
var _trophy_watch: Array = []  # medals, while a run can still earn one of their tiers (the banner)
var _trophy_seen := {}  # tier ids already announced this run
var _trophy_flat := {}  # lifetime numbers at run start
var _trophy_wait := 0.0
var _new_cosmetics: Array = []  # cosmetic items this run unlocked (results screen)
var _daily_page: DailiesScreen
var _chest_pop: Variant
var _missions_done: Array = []  # daily missions this run completed ({id, text, reward}; results screen)
var _pop_sound := {}  # the equipped pop style's look (kill sound + pitch)
var _menu_toast_node: Control = null
var _menu_hero: Control = null
var _mode_box: VBoxContainer  # the menu carousel card + Virulence pill + dots (rebuilt in place)
var _play_btn: Button
var _browse := ""  # carousel page shown (a mode id or "prologue")
var _swipe_from := -9999.0
var _menu_page := "home"  # which menu page is open (Android Back goes up one level)
var _quit_pop = null  # "Quit?" confirm (UiKit.overlay array)
var _mode_pick = null  # the mode list overlay (UiKit.overlay array), built on demand  # the hero cell spacer on the menu (toasts sit over it)
var _prologue := false  # this run is the Patient Zero prologue (data/onboarding.json)
var _ui_warm := false  # the level-up/chest widgets were drawn once this session (first-open hitch)
var _coached_mode := ""  # this run carries a mode's first-run coach (marked done when it finishes)
var _new_best := false
var _quality: AutoQuality  # W1 automatic quality (created on the first run frame)
var _virulence_cleared := 0  # results: the Virulence level this win cleared for the first time (0 = none)
var _touch_index := -1
var _evo_moments: Array = []  # evolutions from the open chest, celebrated on close
var _evo_seq: Dictionary = {}  # the evolution sequence playing now (empty = none)
var _results_wallet: Control  # results: wallet pill the gold flies into
var _results_gold_icon: Control
var _results_gold_label: Label
var _pbs: Array = []  # W7: personal bests set this run (results fanfare)
var _moments: Array = []  # W7: [run time, kind] for the results timeline
var _mega_best := 0  # W7: biggest MEGA KILL this run
var _boss_warn_at := -1.0  # W7: run time of the Mother Cell warning (-1 = none / done)
var _menu_gold_seen := -1  # W7: the gold the menu pill last showed (it counts from here)
var _results_gold_tween: Tween
var _collecting := false
var _results_flown := false  # this results screen's coins have already flown in
var _pickup_chain := 0  # gems collected in quick succession (pitch ladder)
var _pickup_ms := 0
var _life_best_streak := 0  # lifetime best at run start (for the NEW BEST STREAK call-out)
var _streak_best_called := false
var _slowmo := 0.0  # boss-kill / mega-kill slow motion left (real seconds)
var _slowmo_scale := 1.0  # time scale while _slowmo runs
var _mega_kills := PackedFloat32Array()  # world times of recent kills (mega-kill window)
var _mega_ready_t := 0.0  # world time when the next mega kill may fire
var _hints: Array = []  # this run's not-yet-seen hints (data/hints.json)
var _hint_queue: Array = []
# TEMPORARY playtest cheats (balance.crazygames.cheats on the CrazyGames build; CheatMenu, Cheats)
var cheats_on := false
var _cheat_btn: Button
var _cheat_menu: CheatMenu = null
var _cheat_from := ""  # the screen the cheat menu was opened from
var intro_enabled := true  # the screen before a round (test tools turn it off)
var _intro: RoundIntro = null
var _intro_layer: CanvasLayer = null
var _intro_seen := {}  # stages whose full intro has played this session
var _skip_intro := false  # the next run starts at once (a first launch)
var nav: KeyNav  # keyboard menus (arrows/WASD, Enter/Space, Backspace): every build, shows only after a key


func _ready() -> void:
	data = GameData.load_all()
	var errors := GameData.validate(data)
	for e in errors:
		push_error("data: " + e)
	bal = data.balance
	GameData.apply_store_build(data, OS.has_feature("store"))
	GameData.apply_crazygames_build(data, crazygames)
	overhaul = GameData.overhaul_on(data, crazygames)
	UiKit.motion = overhaul  # W7 polish: screen slides, hover ticks, display-font item names
	GameData.apply_overhaul(data, overhaul)
	campaign = GameData.campaign_on(data)
	stages_build = campaign
	if stages_build:
		GameData.apply_campaign_wording(data)
	else:
		data.online.achievements = data.online.achievements.filter(func(a: Dictionary) -> bool: return not bool(a.get("campaign_only", false)))
	GameData.apply_web_build(data, OS.has_feature("web"))
	MedalArt.enemies = data.enemies
	Sfx.configure(data.balance.get("sfx", {}))  # W8: the web starts fewer frequent sounds (balance.web.sfx)
	# The Lab was reshaped (2026-11-05): refund Genes for removed/repriced nodes.
	var lab_back := Save.profile.migrate_lab(data.lab, Save.now())
	Save.write()
	if lab_back > 0:
		Analytics.event("lab_migrated", {"genes": lab_back})
	if int(Save.profile.stats.runs) == 0:
		Save.mode = GameData.default_mode(data)  # a fresh player starts in the default mode
	if campaign:
		Save.mode = "classic"  # the campaign's progress lives in Classic's Virulence records
	Portal.cloud_profile.connect(_on_cloud_profile)
	for k in bal.palette:
		pal[k] = GameData.color(bal.palette[k])
	RenderingServer.set_default_clear_color(pal.background)
	get_tree().root.size_changed.connect(_apply_graphics)  # Fast depends on the window's pixel count
	if crazygames:
		get_tree().root.size_changed.connect(_apply_orientation)

	view = WorldView.new()
	add_child(view)
	view.setup(data)
	view.boss_broke.connect(_on_boss_broke)

	hud_layer = CanvasLayer.new()
	add_child(hud_layer)
	ui_root = Control.new()
	ui_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# CrazyGames checks text in an 800x450 frame: 11 px minimum (their rule).
	UiKit.min_fs = int(bal.get("crazygames", {}).get("min_font", 0)) if crazygames else 0
	WorldView.min_fs = UiKit.min_fs
	ui_root.theme = UiKit.make_theme(pal)
	hud_layer.add_child(ui_root)

	hud = HudOverlay.new()
	hud.pal = pal
	hud.stick_radius = float(bal.juice.stick_radius)
	hud.dash_radius = float(bal.juice.dash_button_radius)
	hud.dash_margin = float(bal.juice.dash_button_margin)
	hud.elite_color = GameData.color(data.waves.elites.color)
	for ev in data.evolutions:
		if str(ev.requires) != "":  # overhaul: the weapon alone evolves
			_evo_by_passive[ev.requires] = ev
		_evo_by_weapon[ev.weapon] = ev
	hud.show_perf = bool(bal.get("debug", {}).get("show_perf", false))
	hud.juice = bal.juice
	hud.streak_show = int(bal.juice.get("streak_show", 10))
	ui_root.add_child(hud)
	# Bake every upgrade icon (and evolved weapon icon) once for the HUD strip.
	var atlas := IconAtlas.new()
	add_child(atlas)
	var entries := []
	for u in data.upgrades:
		entries.append([u.id, IconArt.color_for(u), false])
		if _evo_by_weapon.has(u.id):
			entries.append([u.id, IconArt.color_for(u), true])
	entries.append(["outbreak", Color.WHITE, false])
	for oid in World.ORDER_IDS:
		entries.append(["order_" + oid, GameData.color(bal.conversion.orders[oid].color), false])
	atlas.bake(entries)
	hud.icon_atlas = atlas
	var digits := DigitAtlas.new()
	add_child(digits)
	digits.bake()
	view.digits = digits

	pause_btn = UiKit.button("II", _pause_run, 72)
	pause_btn.custom_minimum_size = Vector2(72, 72)
	pause_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	pause_btn.position = Vector2(-90, 28)
	ui_root.add_child(pause_btn)
	if crazygames:
		# Desktop hover on every button made from now on (a real mouse only: a
		# tap would leave a phone's button stuck "hovered"). Not
		# is_touchscreen_available(): mouse-to-touch emulation makes it true.
		UiKit.hover = _fine_pointer()
		UiKit.azerty = _guess_keyboard()
		if UiKit.hover and campaign:
			hud.dash_radius *= 0.72  # desktop plays with SPACE: a smaller button hides less of the dish (critic round 1)
		if UiKit.hover:
			get_tree().node_added.connect(func(n: Node) -> void:
				if n is BaseButton:
					_hover_later.call_deferred(n.get_instance_id()))
		_apply_orientation()  # needs view + hud
		var pk := UiKit.label("P", 16, Color("#2a1f52"))  # a key chip like the HUD's
		pk.name = "Key"
		var chip := UiKit._box(Color(0.93, 0.92, 1.0), 7, 0)
		chip.set_border_width_all(2)
		chip.border_color = UiKit.OUTLINE
		pk.add_theme_stylebox_override("normal", chip)
		pk.position = Vector2(22, 76)
		pk.size = Vector2(28, 24)
		pk.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pk.visible = landscape and UiKit.hover  # _apply_orientation ran before this chip existed
		pause_btn.add_child(pk)
	if crazygames:
		skip_btn = _text_button("SKIP TUTORIAL", _quit_prologue)
		skip_btn.add_theme_font_size_override("font_size", UiKit.fs(22))
		skip_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		skip_btn.position = Vector2(-230, 104)
		skip_btn.size = Vector2(210, 48)
		skip_btn.visible = false
		ui_root.add_child(skip_btn)

	_menu = UiKit.overlay(ui_root, 0.0)
	_menu_bg = MenuBackground.new()
	_menu_bg.setup(pal, data.enemies, overhaul and str(bal.overhaul.get("art", "")) == "darkfield")
	_menu[0].add_child(_menu_bg)
	_menu[0].move_child(_menu_bg, 0)
	_levelup = UiKit.overlay(ui_root)
	_levelup[0].set_meta("nav_pass", [KEY_TAB])  # Tab = later there (Main._levelup_key)
	_dead = UiKit.overlay(ui_root)
	_results = UiKit.overlay(ui_root)
	_results[0].set_meta("nav_pass", [KEY_SPACE])  # a player still tapping DASH must not skip the results (Enter or click)
	_pause = UiKit.overlay(ui_root, 0.9)  # "PAUSED" printed over the HUD's clock
	_chest = UiKit.overlay(ui_root, 0.8)
	_chest[0].set_meta("nav_pass", [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_E])  # Main handles these: skip, then continue
	_chest[0].gui_input.connect(func(e: InputEvent) -> void:  # tap to skip the chest animation
		if e is InputEventMouseButton and e.pressed:
			_chest_skip())
	_build = UiKit.overlay(ui_root, 0.82)
	if Save.muted:
		# The old SOUND button was a mute toggle; the Settings sliders replace
		# it, so carry "muted" over as both volumes at 0 (visible, fixable).
		Save.muted = false
		Save.music_volume = 0.0
		Save.sfx_volume = 0.0
		Save.write()
	_apply_settings()
	_victory = UiKit.overlay(ui_root, 0.8)
	cheats_on = crazygames and bool(bal.get("crazygames", {}).get("cheats", false))
	if cheats_on:
		_cheat_btn = UiKit.button("CHEATS (F2)", _open_cheats, 48, "danger")
		_cheat_btn.add_theme_font_size_override("font_size", UiKit.fs(18))
		_cheat_btn.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
		_cheat_btn.position = Vector2(12, -60)
		_cheat_btn.size = Vector2(150, 48)
		_cheat_btn.modulate.a = 0.75
		ui_root.add_child(_cheat_btn)
	nav = KeyNav.new()
	nav.accent = pal.ui_accent
	nav.esc_back = not crazygames  # Esc leaves fullscreen there
	nav.enabled_fn = func() -> bool: return screen in ["menu", "results", "paused", "dead", "defense_won", "cheats", "levelup", "chest", "build"] and _evo_seq.is_empty() and not _picking and not _key_grace()
	nav.back_fn = _nav_back
	ui_root.add_child(nav)
	pause_btn.focus_mode = Control.FOCUS_NONE
	var auto_bench := _bench_arg()
	if auto_bench != "-":  # W8: `--bench` / `--bench=late` (also the web export's args) runs the benchmark at once
		start_benchmark(auto_bench)
		_web_loaded()
		return
	if not Onboarding.prologue_done(Save.profile) and Portal.state == "pending":
		await Portal.resolved  # CrazyGames: a cloud save may say this isn't a first launch (≤ Portal.TIMEOUT_S, usually < 1 s)
		_merge_cloud()
	if campaign and not Onboarding.prologue_done(Save.profile):
		_campaign_first_launch()
	elif Onboarding.prologue_done(Save.profile):
		_show_menu()
	else:
		_start_run(true)  # first launch: straight into the prologue, no menu
	_web_loaded()


## Web: tells the loading screen (tools/web_loading) that the first screen is
## drawn, so its ring can fill and it can fade out over the game.
func _web_loaded() -> void:
	if not OS.has_feature("web"):
		return
	for i in 2:
		await RenderingServer.frame_post_draw
	JavaScriptBridge.eval("window.ocReady && window.ocReady()", true)


## W8: "-" unless the game was launched with --bench ("" = the standard
## fight) or --bench=late (the late-game fight). For measuring builds from a
## script (e.g. the web build in a throttled browser).
func _bench_arg() -> String:
	for a in OS.get_cmdline_args() + OS.get_cmdline_user_args():
		if a == "--bench":
			return ""
		if a == "--bench=late":
			return "classic"
	return "-"


# ------------------------------------------------------------------ input

func _input(event: InputEvent) -> void:
	if crazygames and event is InputEventMouseMotion:
		hud.hover_pos = event.position  # desktop: HUD button hover rings
	elif crazygames and event is InputEventKey and event.pressed:
		_learn_keyboard(event)


func _unhandled_input(event: InputEvent) -> void:
	if cheats_on and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode in [KEY_F2, KEY_QUOTELEFT]:
		if _cheat_menu != null:
			_close_cheats()
		else:
			_open_cheats()
		return
	if _cheat_menu != null:
		return
	if _intro != null and event is InputEventKey:
		if event.pressed and not event.echo:
			_intro.skip()
		get_viewport().set_input_as_handled()
		return
	if screen == "menu" and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F9:
		start_benchmark("classic" if event.shift_pressed else "")  # Shift+F9: the late-game fight (W1)
		return
	if screen == "build" and event is InputEventKey and event.pressed and not event.echo and (event.physical_keycode == KEY_B or (crazygames and event.physical_keycode == KEY_P)):
		_close_build()
		get_viewport().set_input_as_handled()
		return
	if crazygames and screen == "paused" and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_P:
		_resume()  # P pauses and unpauses
		get_viewport().set_input_as_handled()
		return
	if screen == "levelup" and event is InputEventKey and event.pressed and not event.echo:
		_levelup_key(event.physical_keycode)
		return
	if screen == "chest" and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_E]:
		if is_instance_valid(_chest_cont) and _chest_cont.is_visible_in_tree() and not _chest_cont.disabled:
			_chest_cont = null
			_close_chest()  # keyboard players need no mouse for the chest (any build)
		else:
			_chest_skip()
		return
	if screen != "playing" or not _evo_seq.is_empty():
		return
	if hud.orders_open and event is InputEventKey and event.pressed and not event.echo and not (event.physical_keycode >= KEY_1 and event.physical_keycode <= KEY_3):
		if event.physical_keycode == KEY_ESCAPE and not crazygames:  # Esc is reserved there (it leaves fullscreen)
			hud.set_orders_open(false)
		return  # paused in the order fan: only 1-3 (pick) and Esc (close)
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_SPACE:
		world.dash()
		return
	if crazygames and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_P:
		_pause_run()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_B:
		_show_build()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode in [KEY_E, KEY_TAB]:
		_knows_upgrade()
		_open_banked()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F:
		_use_rift_power()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_R:
		_use_ability()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_Q:
		_trigger_outbreak()
		return
	if event is InputEventKey and event.pressed and not event.echo and world.def_on and event.physical_keycode >= KEY_1 and event.physical_keycode <= KEY_4:
		_build_tower(event.physical_keycode - KEY_1)
		return
	if event is InputEventKey and event.pressed and not event.echo and world.conv_on and event.physical_keycode >= KEY_1 and event.physical_keycode <= KEY_3:
		_set_order(event.physical_keycode - KEY_1)
		return
	if event is InputEventKey and event.pressed and not event.echo and world.items != null and event.physical_keycode in [KEY_1, KEY_2]:
		_use_item(event.physical_keycode - KEY_1)
		return
	if event is InputEventScreenTouch:
		# Nucleus tower bar first (any finger), so a build tap never dashes.
		if event.pressed and world.def_on:
			var tb := hud.tower_button_at(event.position)
			if tb >= 0:
				_build_tower(tb)
				return
		# Swarm orders: the button opens the fan, an option switches.
		if event.pressed and world.conv_on:
			var ob := hud.order_button_at(event.position)
			if ob == -2:
				hud.set_orders_open(not hud.orders_open)
				Sfx.play("click", 0.05)
				return
			if ob >= 0:
				_set_order(ob)
				return
			if hud.orders_open:
				hud.set_orders_open(false)  # tap anywhere else: close and resume
				return
		if event.pressed and hud.in_build_button(event.position):
			_show_build()
			return
		# Dash: tap the DASH button, or tap with a second finger while steering.
		if event.pressed and hud.in_upgrade_button(event.position):
			_knows_upgrade()
			_open_banked()
			return
		if event.pressed and hud.in_outbreak_button(event.position):
			_trigger_outbreak()
			return
		if event.pressed and hud.in_ability_button(event.position):
			_use_ability()
			return
		if event.pressed and hud.item_button_at(event.position) >= 0:
			_use_item(hud.item_button_at(event.position))
			return
		if event.pressed and hud.in_power_button(event.position):
			_use_rift_power()
			return
		if event.pressed and (hud.in_dash_button(event.position) or (_touch_index != -1 and event.index != _touch_index)):
			world.dash()
			return
		if event.pressed and _touch_index == -1:
			_touch_index = event.index
			hud.stick_active = true
			hud.stick_origin = event.position
			hud.stick_pos = event.position
		elif not event.pressed and event.index == _touch_index:
			_touch_index = -1
			hud.stick_active = false
	elif event is InputEventScreenDrag and event.index == _touch_index:
		hud.stick_pos = event.position
		# The base appears where you touch and stays put while you hold
		# (juice.stick_follow = true restores the old drag-along base).
		if bal.juice.get("stick_follow", false):
			var off: Vector2 = hud.stick_pos - hud.stick_origin
			if off.length() > hud.stick_radius:
				hud.stick_origin = hud.stick_pos - off.normalized() * hud.stick_radius


func _move_input() -> Vector2:
	if _bench != null:
		return _bench_bot.move(world)
	if autopilot.is_valid():
		return autopilot.call(world)  # tools/footage: a scripted or bot driver
	var v := Vector2.ZERO
	if hud.stick_active:
		v = (hud.stick_pos - hud.stick_origin) / hud.stick_radius
		# Rescale past the dead zone so speed starts from 0 at its edge (no
		# jump), with a gentle curve for fine control at small tilts.
		var dz := float(bal.juice.stick_deadzone)
		var l := v.length()
		if l < dz:
			v = Vector2.ZERO
		else:
			var k := clampf((l - dz) / (1.0 - dz), 0.0, 1.0)
			v = v / l * pow(k, float(bal.juice.get("stick_curve", 1.0)))
	var k := Vector2(
		float(Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)) - float(Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT)),
		float(Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN)) - float(Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)))
	if k != Vector2.ZERO:
		v = k.normalized()
	return v.limit_length(1.0)


## Android Back on the menu: close the mode list or quit prompt, go up from
## a sub-screen (Abilities → Lab, others → menu), else ask before quitting.
func _menu_back() -> void:
	if _quit_pop != null and is_instance_valid(_quit_pop[0]) and _quit_pop[0].visible:
		_quit_pop[0].visible = false
	elif _mode_pick != null and is_instance_valid(_mode_pick[0]) and _mode_pick[0].visible:
		_mode_pick[0].visible = false
	elif _start_pop != null and is_instance_valid(_start_pop[0]) and _start_pop[0].visible:
		_start_pop[0].visible = false
	elif _stage_pop != null and is_instance_valid(_stage_pop[0]) and _stage_pop[0].visible:
		_stage_pop[0].visible = false
	elif _chest_pop != null and is_instance_valid(_chest_pop[0]) and _chest_pop[0].visible:
		_close_victory_chest()
	elif _menu_page == "trophies" and is_instance_valid(_trophy_screen) and _trophy_screen.popup_open():
		_trophy_screen.close_popup()
	elif _menu_page == "profile" and overhaul:
		Save.write()
		_show_trophies()
	elif _menu_page == "abilities":
		_show_lab()
	elif _menu_page == "lab" and _lab_go_up():
		pass  # a phone's Lab: branch → overview first
	elif _menu_page == "arsenal" and _arsenal_holding():
		pass  # Back first drops the weapon in hand
	elif _menu_page != "home":
		Save.write()
		_show_menu()
	elif not OS.has_feature("web"):  # a browser tab has nothing to quit to (portals frame the game)
		_ask_quit()


## Backspace (and Esc off CrazyGames) on keyboard menus, when the topmost
## scope has no Back of its own (KeyNav).
func _nav_back() -> void:
	match screen:
		"menu":
			_menu_back()
		"paused":
			for c in _pause[1].get_children():
				if c is SettingsScreen:
					Save.write()
					(c as SettingsScreen).on_back.call()  # pause → settings → back to pause
					return
			_resume()
		"cheats":
			_close_cheats()
		"levelup":
			_later()  # keep the level-ups banked (like Android Back)
		"build":
			_close_build()


## True if Backspace does something on this screen (tools/ui/key_walk.gd).
func _nav_back_known() -> bool:
	return screen in ["menu", "paused", "cheats", "levelup", "build"]


func _ask_quit() -> void:
	if _quit_pop == null or not is_instance_valid(_quit_pop[0]):
		_quit_pop = UiKit.overlay(ui_root, 0.8)
	var col: VBoxContainer = _quit_pop[1]
	UiKit.clear(col)
	var body := UiKit.modal(col, "QUIT?", pal.ui_accent, 520)
	body.add_child(UiKit.label("Your progress is saved.", 24, Color(pal.text, 0.75)))
	body.add_child(KeyNav.first(UiKit.button("KEEP PLAYING", func() -> void: _quit_pop[0].visible = false, 110, "primary")))
	var quit := UiKit.button("QUIT", func() -> void:
		Save.write()
		get_tree().quit(), 76)
	body.add_child(quit)
	UiKit.reveal(_quit_pop)


func _release_stick() -> void:
	_touch_index = -1
	hud.stick_active = false


func _notification(what: int) -> void:
	# The web build only sends WM_WINDOW_FOCUS_OUT (the canvas lost focus: a
	# tab switch, a click outside the game's iframe), never APPLICATION_*
	# (QA Q5, B-008).
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		if screen == "playing":
			_pause_run()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if screen == "playing" and hud.orders_open:
			hud.set_orders_open(false)  # Back closes the order fan first
		elif screen == "playing":
			_pause_run()
		elif screen == "paused":
			_nav_back()  # from Settings back to the pause menu (saved), else resume
		elif screen == "build":
			_close_build()
		elif screen == "levelup":
			_later()  # keep the level-ups banked
		elif screen == "chest":
			_close_chest()
		elif screen == "menu":
			_menu_back()


# -------------------------------------------------------------- game loop

## One simulation step per rendered frame, with dt clamped. If the phone
## can't keep up, the game slows slightly instead of running extra catch-up
## steps (which made slow frames slower: the "spiral").
func _process(delta: float) -> void:
	_fit_overlays()  # every build: a long results screen on a phone must still show its buttons
	if crazygames:
		Portal.set_playing(screen == "playing" and world != null and _intro == null)  # CrazyGames SDK: gameplayStart / Stop on changes only
		var hand := hud.show_keys and screen == "playing" and hud.hovering_button()
		if hand != _hud_hand:  # pointing hand over the HUD's drawn buttons
			_hud_hand = hand
			Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if hand else Input.CURSOR_ARROW)
	if screen != "playing" or world == null:
		# Not stepping: drop the CPU timers so the perf readout stays honest.
		view.cpu_ms = 0.0
		hud.cpu_ms = 0.0
		SpriteBatch.draw_ms = 0.0
		if _intro != null:
			_end_intro()  # paused (focus lost) or left the run
		return
	if _intro != null:
		view.cpu_ms = 0.0
		hud.cpu_ms = 0.0
		SpriteBatch.draw_ms = 0.0
		return  # the round starts when the intro is over
	if not _evo_moments.is_empty():
		_play_evolution_moments()  # back in play after the evolution chest
	if not _evo_seq.is_empty():
		_tick_evolution(delta)
		view.cpu_ms = 0.0
		hud.cpu_ms = 0.0
		return  # the world is frozen for the whole sequence
	_update_heartbeat(delta)
	_update_skip_btn()
	if hud.orders_open:
		# The Swarm order fan pauses the run while it's open.
		view.cpu_ms = 0.0
		hud.cpu_ms = 0.0
		SpriteBatch.draw_ms = 0.0
		return
	if hitstop > 0.0:
		hitstop -= delta
		return
	_feed_quality(delta)
	var t0 := Time.get_ticks_usec()
	var dt := minf(delta, MAX_STEP_DT)
	if _slowmo > 0.0:
		_slowmo -= delta
		dt *= _slowmo_scale
	if world.items != null:  # the soda and the gumball bounce off the edges of what you see
		world.items.view_half = get_viewport().get_visible_rect().size / view.cam_zoom * 0.5
	if world.tut != null and world.tut.slowmo():
		dt *= float(world.tut.prompt.get("slowmo_scale", data.onboarding.prologue.get("slowmo_scale", 0.25)))  # a beat waits for you
	if world.tut != null and world.tut.paused():
		world.tut.poll(world, delta)  # a tap beat: the run stands still until you tap (D-044), at most Tutorial.FREEZE_MAX_S
	elif Cheats.speed > 1.0:
		for k in int(Cheats.speed):  # cheat game speed: whole extra steps (dt stays clamped)
			world.step(dt, _move_input())
	else:
		world.step(dt * Cheats.speed, _move_input())
	if _army_rec != null:
		_army_rec.rec_step(world)
	hud.coach = world.coach()
	if hud.show_keys and hud.coach.has("text"):
		hud.coach = hud.coach.duplicate()
		hud.coach["text"] = _desk(str(hud.coach.text))
	if _coached_mode != "" and world.tut != null and world.tut.done:
		Onboarding.mark_coached(Save.profile, _coached_mode)
		_coached_mode = ""
		Save.write()
	hud.sim_ms = lerpf(hud.sim_ms, (Time.get_ticks_usec() - t0) / 1000.0, 0.1)
	hud.cam_pos = view.cam.position
	hud.cam_zoom = view.cam_zoom
	hud.fx_count = view.fx_count()
	var te := Prof.t()
	_handle_events(world.events)
	_watch_trophies(delta)
	Prof.add("ev.handle", te)
	var tc := Prof.t()
	view.consume(world.events)
	Prof.add("ev.consume", tc)
	world.events.clear()
	Sfx.set_boss(world.boss_index >= 0)
	_auto_upgrade(delta)
	Prof.add("main.events", te)
	Prof.add_ms("view.batches", SpriteBatch.draw_ms)
	view.cpu_ms += SpriteBatch.draw_ms  # batched sprite layers count as view too
	SpriteBatch.draw_ms = 0.0
	hud.view_ms = lerpf(hud.view_ms, view.cpu_ms, 0.1)
	if _bench != null:
		_bench_frame(delta, (Time.get_ticks_usec() - t0) / 1000.0)
		view.cpu_ms = 0.0
		hud.cpu_ms = 0.0
		return
	view.cpu_ms = 0.0
	hud.cpu_ms = 0.0
	if world.def_on:
		_tick_countdown()
	_update_hints()
	_boss_warning()
	if not _daily.is_empty():
		_pay_daily()
	if world.items != null and hud.item_hint:
		_tell_items()
	if (campaign or _side != "") and world.ability != "" and world.ability_ready() and not bool(Save.profile.settings.get("seen_ability", false)):
		Save.profile.settings["seen_ability"] = true
		Save.write()
		hud.toast("%s READY: %s" % [str(data.lab.abilities[world.ability].get("name", world.ability)).to_upper(), "press R" if hud.show_keys else "tap it"], Color("#8ef0ff"), 3.0, 34.0)
	match world.state:
		"defense_won":
			_show_defense_won()
		"levelup":
			_show_levelup()
		"chest":
			_show_chest()
		"dead":
			# Overhaul: a beat to see the cell burst before the results (real time).
			var beat := float(bal.get("overhaul", {}).get("death_beat_s", 0.0)) if overhaul and not world.def_on else 0.0
			if beat > 0.0 and _death_beat < 0.0:
				_death_beat = beat
				view.player_burst(world.p_pos)
				view.float_text(world.p_pos + Vector2(0, -90), "POPPED!", pal.player_hurt, 62)
				hud.visible = false  # nothing over the moment
				pause_btn.visible = false
				return
			if _death_beat > 0.0:
				_death_beat -= delta
				if _death_beat > 0.0:
					return
			_death_beat = -1.0
			_on_death()
		"won":
			if _prologue:
				_show_prologue_results()
			else:
				Portal.happytime()
				_show_results(true)


func _handle_events(events: Array) -> void:
	var kills := 0
	var kill_sum := Vector2.ZERO
	for ev in events:
		_hint_event(ev.type)
		if ev.has("army") or (ev.type == "hit" and str(ev.get("src", "")) == "army"):
			continue  # your past selves fight quietly: the sounds are for your own weapons
		match ev.type:
			"army_fall":
				Sfx.play("thump", 0.0, 0.8)
				Sfx.play("dash", 0.0, 0.6)
			"perfect_dodge":
				_start_slowmo(0.32, 0.3)
				Sfx.play("crit", 0.0, 1.3)
				Sfx.play("upgrade", 0.0, 1.5)
				Sfx.vibrate(60)
				hud.pop("PERFECT!", Color("#e8fbff"), 1.0)
				Analytics.event("perfect_dodge", {"cause": ev.cause})
			"overdrive":
				Sfx.play("evolve", 0.0, 1.6)
				Sfx.play("dash", 0.0, 0.7)
				Sfx.vibrate(110)
				hud.pop("OVERDRIVE!", Color("#7af0ff"), 1.4)
				Analytics.event("overdrive", {"t": int(world.time)})
			"streak_buff":
				Sfx.play("level_up", 0.0, 1.1 + 0.08 * int(ev.tier))  # the power shows under the streak counter
				hud.streak_burst()
			"perfect_loop":
				Sfx.play("upgrade", 0.0, 1.2)
				Sfx.vibrate(50)
				hud.toast("PERFECT LOOP!  x2 XP", pal.ui_accent, 1.5)  # no hits while drawing it
				Analytics.event("perfect_loop", {"tiles": int(ev.tiles)})
			"clutch_claim":
				Sfx.play("boss", 0.0, 1.5)
				Sfx.play("claim", 0.0, 1.4)
				Sfx.vibrate(90)
				_start_slowmo(0.25, 0.4)
				hud.pop("CLUTCH!  %d STUNNED" % int(ev.stunned), Color("#9be7ff"), 1.6)
				Analytics.event("clutch_claim", {"stunned": int(ev.stunned)})
			"coach":
				if str(ev.text) != "":
					Sfx.play("chest", 0.0, 1.6)
				Analytics.event("tutorial_step", {"id": ev.id, "mode": "prologue" if _prologue else str(_current_mode().id)})
			"shoot":
				if overhaul and not ev.has("tower") and world.evolved.has("bolt"):
					Sfx.play("storm", 0.05)  # S5: Cytotoxic Storm volleys sound heavy
				else:
					Sfx.play("shoot")
			"hit":
				if ev.get("crit", false):
					Sfx.play("crit", 0.06)
				elif overhaul and str(ev.get("src", "")) == "orbit" and world.evolved.has("orbit"):
					Sfx.play("wall", 0.06)  # S5: Immune Wall's antibodies bonk (and heal)
				else:
					Sfx.play("hit")
			"kill":
				if ev.get("quiet", false):
					continue  # her landing's shockwave: no MEGA KILL or streak sounds on top of her entrance
				kills += 1
				kill_sum += ev.pos
				_on_kill_streak(float(ev.radius))
				if ev.get("gilded", false):
					Sfx.play("pickup", 0.05, 1.6)
			"pickup":
				# Gems collected in quick succession climb in pitch.
				var j: Dictionary = bal.juice
				var now := Time.get_ticks_msec()
				_pickup_chain = _pickup_chain + 1 if now - _pickup_ms < int(float(j.get("pickup_chain_s", 0.35)) * 1000.0) else 0
				_pickup_ms = now
				Sfx.play("pickup", 0.03, 1.0 + minf(_pickup_chain * float(j.get("pickup_pitch_step", 0.0)), float(j.get("pickup_pitch_max", 0.0))))
			"nova":
				if overhaul and ev.get("weapon", false) and not ev.get("tower", false) and world.evolved.has("nova"):
					Sfx.play("fever2" if int(ev.get("pulse", 1)) >= 2 else "fever", 0.04)  # S3: Fever Spike has its own two-part sound
					Sfx.vibrate(18)
				else:
					Sfx.play("nova")
			"ray":  # crazygamesv2 V7
				Sfx.play("chain", 0.04, 0.7 if not ev.get("evolved", false) else 0.6)
				Sfx.play("thump", 0.05, 1.5)
			"tcell_hit":  # crazygamesv2 V6
				Sfx.play("hit", 0.1, 1.35)
			"mine_boom":  # crazygamesv2 V5
				Sfx.play("nova", 0.08, 1.45 if not ev.get("evolved", false) else 1.2)
			"lash":  # crazygamesv2 V4: Phago Lash swish; Engulfing Maw's bites thump
				Sfx.play("dash", 0.08, 1.35 if int(ev.get("bite", 1)) == 1 else 1.6)
				if ev.get("evolved", false):
					Sfx.play("thump", 0.05, 1.25)
			"chain":
				if overhaul and ev.get("evolved", false):  # S4: Neural Storm crackles, higher the further it jumps
					if int(ev.get("fork", 0)) == 0:
						Sfx.play("neural", 0.03, 0.92 + 0.04 * minf(float((ev.points as PackedVector2Array).size()), 7.0))
						var nc: Dictionary = bal.overhaul.weapon_fx.get("neural", {})
						if float(nc.get("thump_pitch", 0.0)) > 0.0:
							Sfx.play("thump", 0.0, float(nc.thump_pitch))  # weight under the crackle
						# A tiny freeze as it strikes, at most once per hitstop_gap_s and never in an
						# Outbreak frenzy: fast weapon speed would otherwise make it a steady stutter.
						if world.time - _neural_stop_t >= float(nc.get("hitstop_gap_s", 0.0)) and world.outbreak_t <= 0.0:
							_neural_stop_t = world.time
							hitstop = maxf(hitstop, float(nc.get("hitstop_s", 0.0)))
						Sfx.vibrate(30)
				else:
					Sfx.play("chain")
			"shield_block":
				Sfx.play("deny", 0.0, 1.4)
				Sfx.vibrate(25)
			"safety_net":  # a hit from a healthy bar was softened (balance.safety_net)
				Sfx.play("deny", 0.0, 1.1)
				Sfx.vibrate(60)
				hitstop = maxf(hitstop, 0.06)
			"second_wind":
				Sfx.play("evolve", 0.0, 0.8)
				Sfx.vibrate(150)
				hud.toast("SECOND WIND!", pal.ui_accent, 2.0)
				hitstop = maxf(hitstop, 0.12)
			"slipstream":
				Sfx.play("dash", 0.0, 1.3)
			"dodge":
				Sfx.play("dash", 0.0, 1.6)
				hud.pop("DODGE", Color("#5ce1e6"), 0.6)
			"mutation":  # W9: every 3rd level-up with Mutation Lab
				Sfx.play("evolve", 0.0, 1.3)
				Sfx.vibrate(60)
			"inflamed":  # W9 overhaul Lab: Inflammation
				Sfx.play("crit", 0.0, 0.8)
				hud.pop("INFLAMED!", Color("#ff5a7a"), 0.9)
			"recoil":
				Sfx.play("nova", 0.0, 1.3)
			"ability_used":
				var ad: Dictionary = data.lab.abilities[ev.ability]
				Sfx.play({"stasis": "boss", "engulf": "convert", "cloak": "vacuum", "mitosis": "evolve"}.get(ev.ability, "nova"), 0.0, 1.1)
				Sfx.vibrate(60)
				hud.toast(str(ad.name).to_upper() + "!", GameData.color(ad.color), 1.4)
				Analytics.event("ability_used", {"id": ev.ability, "t": int(world.time)})
			"ability_end":
				if ev.ability == "cloak":
					hud.toast("AMBUSH!", GameData.color(data.lab.abilities.cloak.color), 1.2)
			"stasis_shock":
				Sfx.play("bomb", 0.0, 0.9)
				Sfx.vibrate(120)
				hitstop = maxf(hitstop, 0.08)
			"engulfed":
				Sfx.play("pickup", 0.03, 0.7)
			"hurt":
				# (the campaign names only what isn't obvious: a plain germ
				# touching you read as a stray "GERM" on the dish)
				if not (_prologue and overhaul and bool(bal.overhaul.prologue.get("hide_hurt_label", false))) \
						and not (stages_build and _plain_germ(str(ev.get("cause", "")))):
					hud.hurt_by(_cause_name(str(ev.get("cause", ""))))
				var from: Vector2 = ev.get("from", Vector2.INF)
				if from != Vector2.INF and from != world.p_pos:
					hud.hit_from((from - world.p_pos).normalized())
				Sfx.play("hurt")
				hitstop = maxf(hitstop, float(bal.juice.hitstop_hurt_s))
				Sfx.vibrate(40)
			"level_gained":
				Sfx.play("level_up", 0.0)
				hud.notice("LEVEL %d  +1 upgrade" % ev.level)
				hud.flash_xp()
			"upgrade":
				var def: Dictionary = world.upgrade_defs[ev.id]
				hud.notice("%s  Lv %d" % [def.name, ev.level])
			"set_piece":  # the daily: what's coming, and how to live through it
				Sfx.play("boss", 0.0, 1.5)
				hud.toast(str(ev.name), pal.player_hurt, 2.0, 44.0)
				hud.toast(str(ev.tip), Color(pal.text, 0.95), 2.0, 24.0)
			"boss_incoming":  # campaign: where she will land (the view rings the spot)
				Sfx.play("boss", 0.0, 1.2)
				Sfx.vibrate(60)
				view.glance(ev.pos)
				hud.clear_hint()  # her arrival owns the screen (critic round 4: a tip sat over her telegraph)
			"boss_spawn":
				if ev.get("landing", false):  # she lands: a beat of slow motion and a shockwave through the crowd
					_start_slowmo(0.45, 0.3)
					Sfx.play("bomb", 0.0, 0.6)
					Sfx.play("mega", 0.0, 0.8)
					hitstop = maxf(hitstop, 0.08)
				_moments.append([world.time, "boss"])
				Sfx.play("boss", 0.0)
				Analytics.event("boss_spawn", {"t": int(world.time)})
				if overhaul and not _prologue:  # W7: she arrives like a boss (name card + the camera glances at her)
					view.glance(ev.get("pos", world.p_pos))
					view.add_shake(8.0)
					Sfx.vibrate(120)
					var bn := str(world.boss_def.get("name", "Mother Cell")).to_upper()
					hud.clear_toasts()  # her card picks its own lane (critic round 7: it inherited the warning's)
					hud.toast(bn if bn.begins_with("THE ") else "THE " + bn, pal.ui_accent, 2.6, 64.0)  # gold on a solid plate: her own colour vanished over her
					hud.toast("Boss  ·  " + str(world.boss_def.get("intro", "hunts you, pulls you in, slams where you stand")), Color(pal.text, 0.85), 2.6, 24.0)
			"boss_killed":
				_moments.append([world.time, "boss_down"])
				Sfx.play("boss", 0.0)
				hitstop = maxf(hitstop, float(bal.juice.hitstop_boss_kill_s))
				_start_slowmo(float(bal.juice.get("slowmo_boss_s", 0.0)), float(bal.juice.get("slowmo_scale", 1.0)))
				Analytics.event("boss_killed", {"t": int(world.time)})
				if not _daily.is_empty():
					hud.clear_toasts()
					hud.toast("BOSS DOWN!" if world.bosses_down < 2 else "%d BOSSES DOWN!" % world.bosses_down, pal.ui_accent, 2.0, 56.0)
				if campaign and bool(world.bal.get("boss_kill_wins", false)):  # the stage is won: say so in the dish
					hud.clear_toasts()  # her last "ENRAGES!" doesn't sit under it
					view.boss_die(ev.pos)  # she breaks apart a second later (_on_boss_broke)
					Sfx.vibrate(80)
			"death":
				Sfx.play("death", 0.0)
				Sfx.vibrate(200)
			"dash":
				Sfx.play("dash")
			"item_use", "item_found", "item_back", "gum_land", "gum_stick", "gum_kick", "gum_bounce", "gum_pop", "gum_full", "soda_bounce", "soda_end", "coin_heads", "coin_tails", "coin_elite":
				_on_item_event(ev)
			"devour":
				var n := int(ev.n)
				Sfx.play("gulp", 0.04, minf(1.0 + 0.07 * (n - 1), 1.9))  # each gulp of one dash climbs
				if n >= 2:
					hud.pop("GULP x%d" % n, Color("#a8ffd0"), 0.9, "gulp")
				if n == 1:
					Sfx.vibrate(20)
			"claim":
				# crazygamesv2 V2: claims in quick succession climb in pitch.
				var lad: Dictionary = bal.get("overhaul", {}).get("land", {}) if overhaul else {}
				if not lad.is_empty() and world.time - _claim_last_t <= float(lad.get("ladder_gap_s", 4.0)):
					_claim_chain = mini(_claim_chain + 1, int(lad.get("ladder_steps", 6)))
				else:
					_claim_chain = 0
				_claim_last_t = world.time
				Sfx.play("claim", 0.0 if not lad.is_empty() else 0.05, 1.0 + _claim_chain * float(lad.get("ladder_step", 0.0)))
				Sfx.vibrate(30)
				if lad.is_empty() and ev.tiles >= 25:  # overhaul: a +N% tag where the land was claimed (WorldView)
					hud.toast(GameData.text(bal, "CLAIMED +%d%%") % maxi(1, roundi(float(ev.tiles) / world.terr.dish_count * 100.0)), pal.player_nucleus, 1.2)
			"convert":
				Sfx.play("convert", 0.1)
			"ally_order":
				var od: Dictionary = world.bal.conversion.orders[ev.order]
				Sfx.play("convert", 0.0, 1.3)
				Sfx.vibrate(20)
				hud.toast(str(od.name).to_upper(), GameData.color(od.color), 1.0)
				Analytics.event("swarm_order", {"order": ev.order, "t": int(world.time), "allies": world.ally_count})
			"swarm_feed":
				Sfx.play("convert", 0.0)
				var feeds := roundi(float(ev.power) / float(world.bal.conversion.feed_power))
				if feeds == 1 or feeds % 5 == 0:
					hud.toast("SWARM FED +%d%%" % roundi(ev.power * 100.0), pal.player_nucleus, 1.2)
			"trail_lost":
				Sfx.play("hurt", 0.0)
				hud.toast("Trail lost", pal.player_hurt, 1.0)
			"stage_start":  # crazygamesv2 V8: the opening's stages
				Sfx.play("level_up", 0.0, 0.9)
				hud.toast("STAGE %d" % int(ev.n), pal.ui_accent, 2.2, 64.0)
				if str(ev.name) != "":
					hud.toast(str(ev.name), Color.WHITE, 2.2, 34.0)
			"stage_clear":
				Sfx.play("evolve", 0.0, 1.1)
				Sfx.vibrate(120)
				view.add_shake(8.0)
				view.milestone(world.p_pos, false)
				_stage_clear_t = world.time
				_start_slowmo(0.6, 0.35)
				hud.toast("STAGE %d CLEAR!" % int(ev.n), pal.ui_accent, 2.4, 64.0)
				if int(ev.n) < int(ev.of):
					hud.toast("%d / %d" % [int(ev.n), int(ev.of)], Color("#ffd166"), 2.4, 40.0)
			"clean_milestone":  # crazygamesv2 V2: Disinfection milestones
				var m: Dictionary = world.bal.territory.objective.milestones[int(ev.index)]
				Sfx.play("boss" if ev.boss else "evolve", 0.0, 1.0 if ev.boss else 1.2)
				Sfx.vibrate(90)
				view.add_shake(6.0 if not ev.boss else 10.0)
				view.milestone(world.p_pos, bool(ev.boss))
				hud.toast(str(m.get("name", "")), pal.player_nucleus if not ev.boss else pal.player_hurt, 2.4)
				hud.toast(str(m.get("reward", "")), Color(pal.text, 0.95), 2.4)
				Analytics.event("clean_milestone", {"i": int(ev.index), "t": int(world.time)})
			"final_minute":
				Sfx.play("boss", 0.0, 1.15)
				Sfx.vibrate(120)
				view.add_shake(8.0)
				hud.toast("FINAL MINUTE!", pal.player_hurt, 2.2)
				hud.toast("Survive the surge", Color(pal.text, 0.9), 2.2)
			"streak":
				_on_streak_milestone(ev)
			"rift_open":
				Sfx.play("evolve", 0.0, 0.6)
				Sfx.vibrate(60)
				hud.toast("A RIFT OPENED!", GameData.color(bal.rift.boss.color), 2.0)
			"rift_closed":
				hud.toast("The rift closed", Color(pal.text, 0.8), 1.2)
			"rift_enter":
				Sfx.play("boss", 0.0, 1.2)
				Sfx.vibrate(80)
				hud.toast(str(bal.rift.boss.name).to_upper(), GameData.color(bal.rift.boss.color), 2.0)
				Analytics.event("rift_enter", {"t": int(world.time), "level": world.level})
			"missile_launch":
				Sfx.play("shoot", 0.0, 0.55)
			"missile_lock":
				Sfx.play("click", 0.0, 1.9)
				Sfx.vibrate(25)
			"missile_fire":
				Sfx.play("dash", 0.0, 0.7)
			"missile_hit_boss":
				Sfx.play("bomb", 0.0, 1.1)
				Sfx.vibrate(90)
				hud.pop("DIRECT HIT!", Color.WHITE, 1.0)
			"missile_hit_player":
				Sfx.play("hurt", 0.0, 0.7)
				Sfx.vibrate(140)
			"rift_power":
				var pd: Dictionary = bal.rift.powers[ev.power]
				hud.toast("%s%s" % [str(pd.name).to_upper(), "" if int(ev.level) <= 1 else "  LV %d" % int(ev.level)], GameData.color(bal.rift.boss.color), 2.4)
				hud.toast(str(pd.desc), Color(pal.text, 0.9), 2.4)
			"rift_exit":
				match str(ev.reason):
					"won":
						Sfx.play("evolve", 0.0, 1.0)
						Sfx.vibrate(160)
						_start_slowmo(float(bal.juice.get("slowmo_boss_s", 0.0)), float(bal.juice.get("slowmo_scale", 1.0)))
					"timeout":
						Sfx.play("deny", 0.0, 0.8)
						hud.toast("TIME'S UP", Color(pal.text, 0.9), 1.6)
					"eject":
						Sfx.play("death", 0.0, 1.3)
						Sfx.vibrate(200)
				Analytics.event("rift_exit", {"reason": ev.reason, "t": int(world.time), "power": ev.power})
			"rift_power_used":
				Sfx.play("nova", 0.0, 0.8)
				Sfx.vibrate(50)
			"symptom_warn":
				Sfx.play("boss", 0.0, 1.3)
				Sfx.vibrate(60)  # the HUD shows a big banner for the whole warning
				Analytics.event("symptom", {"id": str(ev.id), "t": int(world.time)})
			"symptom_start":
				Sfx.play("elite", 0.0, 1.2)
				Sfx.vibrate(40)
			"elite_spawn":
				Sfx.play("elite", 0.0)
				var affs: Dictionary = world.elite_cfg.get("affixes", {})  # (the run's own: the campaign has more than the rest)
				var an := str(affs.get(str(ev.get("affix", "")), {}).get("name", ""))
				var an2 := str(affs.get(str(ev.get("affix2", "")), {}).get("name", ""))  # W6 Twin affixes
				if an2 != "":
					an += " " + an2
				hud.toast("ELITE %s!" % an.to_upper() if an != "" else "ELITE GERM!", hud.elite_color, 1.8)
			"daughter_spawn":  # W6 curveball: the Mother Cell splits
				Sfx.play("boss", 0.0, 1.1)
				Sfx.vibrate(150)
				hitstop = maxf(hitstop, 0.06)
				var dn := str(world.boss_def.get("name", "Mother Cell")).to_upper()
				hud.toast((dn if dn.begins_with("THE ") else "THE " + dn) + " SPLITS!", pal.player_hurt, 2.2)
			"shield_pop":
				Sfx.play("hit", 0.05, 1.7)
			"resist":  # W6 curveball: germs adapt to your strongest weapon
				if str(ev.weapon) != "":
					var wn := str(world.upgrade_defs.get(str(ev.weapon), {}).get("name", ev.weapon))
					hud.toast("GERMS ADAPT: %s -%d%%" % [GameData.text(bal, wn).to_upper(), roundi(float(ev.pct) * 100.0)], Color("#ff9f43"), 1.6)
			"elite_windup":
				Sfx.play("deny", 0.0, 0.6 if ev.kind in ["charge", "rush"] else 0.8)
			"elite_rush":
				Sfx.play("dash", 0.0, 0.6)
			"elite_tired":
				if int(ev.n) == 1:  # once a run: what the stars mean
					hud.toast("IT'S OUT OF BREATH: HIT IT!", hud.elite_color, 1.6)
			"boss_windup":
				Sfx.play("boss", 0.0, 1.3)
				Sfx.vibrate(40)
			"boss_slam":
				Sfx.play("bomb", 0.0, 0.7)
				Sfx.vibrate(120)
				hitstop = maxf(hitstop, 0.06)
			"boss_phase":
				Sfx.play("boss", 0.0, 0.8)
				Sfx.vibrate(150)
				var bn := str(world.boss_def.get("name", "Mother Cell")).to_upper()
				bn = bn if bn.begins_with("THE ") else "THE " + bn  # campaign: each stage's boss by name
				hud.toast(bn + (" ENRAGES!" if int(ev.phase) == 3 else " STIRS!"), pal.player_hurt, 2.0)
				if campaign:  # a phase break: a beat of hit-stop and a shove of the camera (she sheds fodder + a chest)
					hitstop = maxf(hitstop, 0.12)
					view.add_shake(10.0)
			"boss_opening":  # round 8: you dodged her move cleanly: she's dazed, hit her now
				view.float_text(ev.pos + Vector2(0, -world.e_rad[world.boss_index] - 50.0) if world.boss_index >= 0 else ev.pos, "OPENING!", Color("#ffd166"), 30)
				Sfx.play("crit", 0.0, 0.8)
				view.add_shake(5.0)
				if not bool(Save.profile.settings.get("seen_opening", false)):  # once: what just happened (critic round 8: nothing taught it)
					Save.profile.settings["seen_opening"] = true
					Save.write()
					hud.toast("Clean dodge! She's dazed: hit her", Color("#ffd166"), 2.6, 30.0)
			"boss_shrug":  # her move caught you: no opening (said the first few times, critic round 9)
				var ns := int(Save.profile.settings.get("seen_shrug", 0))
				if ns < 3 and world.boss_index >= 0:
					Save.profile.settings["seen_shrug"] = ns + 1
					view.float_text(ev.pos + Vector2(0, -world.e_rad[world.boss_index] - 50.0), "SHRUGGED IT OFF", Color(0.8, 0.8, 0.85), 28)
			"boss_sig_windup":
				Sfx.play("boss", 0.0, 1.45)
				Sfx.vibrate(30)
			"boss_blink":
				Sfx.play("neural", 0.0, 0.7)
				Sfx.vibrate(80)
			"hazard_warn":
				if int(ev.kind) == World.HZ_ZAP or int(ev.kind) == World.HZ_BURST:
					Sfx.play("deny", 0.0, 1.25)
			"hazard_fire":
				if int(ev.kind) == World.HZ_ZAP:
					Sfx.play("neural", 0.0, 1.2)
				else:
					Sfx.play("bomb", 0.0, 1.4)
			"germ_seen":  # a special germ: the same card, the first time you ever meet it
				_new_germ_card(str(ev.id), str(ev.name), str(ev.card))
			"leech_on":
				Sfx.play("gulp", 0.05, 0.6)
				Sfx.vibrate(35)
				var nl := int(Save.profile.settings.get("seen_leech", 0))
				if nl < 4 and int(ev.n) == 1:  # what to do about it, the first few times
					Save.profile.settings["seen_leech"] = nl + 1
					view.float_text(world.p_pos + Vector2(0, -world.p_radius - 60.0), "DASH TO SHAKE IT OFF", Color("#b8ff2e"), 32)
			"borer_warn":
				Sfx.play("chest_rattle", 0.05, 0.6)
			"borer_dig":
				Sfx.play("chest_rattle", 0.05, 0.85)
			"borer_up":
				Sfx.play("crunch", 0.05, 0.75)
				Sfx.vibrate(40)
			"mimic_wake":
				Sfx.play("clank", 0.05, 1.3)
				Sfx.vibrate(40)
				view.float_text(ev.pos + Vector2(0, -56), "IT'S A MIMIC!", Color("#d9a6ff"), 32)
			"hoarder_eat":
				Sfx.play("gulp", 0.1, 1.7)
			"hoarder_leave":
				view.float_text(ev.pos + Vector2(0, -60), "BYE BYE!", Color("#ffd166"), 30)
				Sfx.play("deny", 0.0, 1.3)
			"hoarder_gone":
				Sfx.play("vacuum", 0.0, 1.5)
				if float(ev.xp) >= 1.0:
					hud.toast("The Hoarder got away with your gems", Color("#ffb3a0"), 1.8, 26.0)
			"hoarder_caught":
				Sfx.play("pop_coin", 0.0, 0.8)
				Sfx.play("chest_burst", 0.0, 1.1)
				Sfx.vibrate(80)
				hitstop = maxf(hitstop, 0.07)
				view.float_text(ev.pos + Vector2(0, -60), "CAUGHT! +%d XP" % roundi(float(ev.xp)), Color("#ffd166"), 36)
			"elite_blink":
				Sfx.play("neural", 0.0, 0.85)
				Sfx.vibrate(40)
			"sac_hatch":
				Sfx.play("bomb", 0.05, 1.7)
				Sfx.vibrate(50)
			"germ_burst":
				Sfx.play("crunch" if ev.big else "gulp", 0.08, 1.35 if ev.big else 1.5)
			"trait_seen":  # an organ's own germ: introduced the first time you ever meet it
				_new_germ_card(str(ev.id), str(world.trait_cfg.get("name", ev.id)), str(world.trait_cfg.get("desc", "")))
			"flow_shift":
				hud.toast("THE CURRENT TURNS", Color("#ffb3c1"), 1.6)
			"lull":
				if not (campaign and world.boss_due_t() > 0.0 and world.boss_due_t() - world.time < 12.0):  # (her own warning follows: one line, critic round 6)
					hud.toast("It goes quiet...", Color(pal.text, 0.8), 2.5)
			"surge":
				Sfx.play("elite", 0.0, 0.8)
				Sfx.vibrate(80)
				hud.toast("HORDE INCOMING!" if campaign else "SURGE!", pal.player_hurt, 1.8)
			"elite_killed":
				_moments.append([world.time, "elite"])
				Sfx.play("crunch", 0.06)
				Sfx.vibrate(60)
				hitstop = maxf(hitstop, float(bal.juice.get("hitstop_elite_s", 0.0)))
			"evolution":
				_evo_moments.append(ev)  # played when the chest closes
				_moments.append([world.time, "evolution"])
			"evolution_ready":
				if campaign and world.boss_index >= 0:  # her phases drop the chests: a short card, up top
					hud.toast("EVOLUTION READY", pal.ui_accent, 1.4)
				else:
					hud.toast("EVOLUTION READY", pal.ui_accent, 2.4)
					var boss_near := campaign and (world.boss_arrive_t > 0.0 or (world.boss_due_t() > 0.0 and world.boss_due_t() - world.time < 10.0))
					if world.c_pos.is_empty() and not boss_near:  # (a chest on the floor holds it; her phases drop them, critic round 5)
						hud.toast("Kill an elite for a chest", Color(pal.text, 0.9), 2.4)
			"outbreak_ready":
				Sfx.play("chest", 0.0, 1.2)
				Sfx.vibrate(40)
				if not bool(world.bal.get("outbreak", {}).get("auto", false)):  # it fires itself next frame in the campaign and its side modes
					hud.toast(GameData.text(bal, "OUTBREAK READY"), pal.outbreak, 1.6)
			"outbreak_start":
				_moments.append([world.time, "outbreak"])
				Sfx.play("evolve", 0.0)
				Sfx.vibrate(120)
				hud.drop_toast(GameData.text(bal, "OUTBREAK READY"))
				hud.toast(GameData.text(bal, "OUTBREAK!  %d GILDED") % int(ev.get("gilded", 0)), pal.ui_accent, 1.6)
				Analytics.event("outbreak", {"t": int(world.time), "mode": world.bal.get("mode_id", "")})
			"volatile":
				Sfx.play("nova", 0.1, 1.5)
			"wave_start":
				if ev.boss:
					Sfx.play("boss", 0.0)
					Sfx.vibrate(120)
					view.add_shake(10.0)
					hud.toast("MOTHER CELL!", pal.player_hurt, 2.2)
				else:
					Sfx.play("elite", 0.0)
					hud.toast("WAVE %d" % ev.wave, pal.core, 1.6)
			"free_mode":
				hud.toast("FREE MODE", pal.core, 2.0)
				hud.toast("Endless waves. How far can you go?", Color(pal.text, 0.9), 2.4)
				Analytics.event("free_mode_start", {"t": int(world.time)})
			"wave_clear":
				Sfx.play("level_up", 0.0)
				hud.toast("WAVE %d CLEARED  +%d biomass" % [ev.wave, ev.bonus], pal.pad, 1.6)
				Analytics.event("wave_clear", {"wave": ev.wave, "t": int(world.time), "core": roundi(world.core_hp)})
			"core_hit":
				Sfx.play("hurt", 0.2, 0.7)
			"tower_built", "tower_upgraded":
				Sfx.play("upgrade", 0.0, 1.0 + 0.08 * ev.level)
				Sfx.vibrate(40)
				hud.toast("%s %s" % [str(ev.name).to_upper(), "BUILT" if ev.type == "tower_built" else "LV %d" % ev.level], GameData.color(ev.color), 1.4)
				Analytics.event("tower_build", {"level": ev.level, "wave": world.wave})
			"player_down":
				Sfx.play("death", 0.0)
				Sfx.vibrate(200)
			"respawn":
				Sfx.play("heal", 0.0)
			"pickup_item":
				match ev.kind:
					"vacuum":
						Sfx.play("vacuum", 0.0)
						hud.pop("VACUUM!", pal.gem_small, 1.2)
					"heal":
						Sfx.play("heal", 0.0)
						hud.pop("+HEALTH", pal.gem_medium, 1.2)
					"bomb":
						Sfx.play("bomb", 0.0)
						hud.pop("BOOM!", pal.enemy_shot, 1.2)
						Sfx.vibrate(120)
				Analytics.event("pickup", {"kind": ev.kind, "t": int(world.time)})
	if kills > 0:
		_on_kills(kills, kill_sum / kills)


## Many germs dying in one frame get a deep thump under the pops; a burst of
## `juice.mega_kill_count` kills within `mega_kill_window_s` is a MEGA KILL:
## slow motion, a shockwave across the screen and an explosion boom (with a
## cooldown so it stays special). Presentation only: World doesn't know.
func _on_kills(n: int, at: Vector2) -> void:
	var j: Dictionary = bal.juice
	if n >= int(j.get("multikill_min", 6)):
		Sfx.play("thump", 0.05, clampf(1.1 - n * 0.01, 0.8, 1.1))
	var need := int(j.get("mega_kill_count", 0))
	if need <= 0:
		return
	var now := world.time
	var window := float(j.get("mega_kill_window_s", 0.3))
	for k in n:
		_mega_kills.append(now)
	var cut := 0
	while cut < _mega_kills.size() and _mega_kills[cut] < now - window:
		cut += 1
	if cut > 0:
		_mega_kills = _mega_kills.slice(cut)
	if _mega_kills.size() < need or now < _mega_ready_t:
		return
	var count := _mega_kills.size()
	_mega_kills.clear()
	_mega_best = maxi(_mega_best, count)
	_mega_ready_t = now + float(j.get("mega_kill_cooldown_s", 8.0))
	_start_slowmo(float(j.get("mega_slowmo_s", 0.0)), float(j.get("mega_slowmo_scale", 1.0)))
	hitstop = maxf(hitstop, float(j.get("mega_hitstop_s", 0.0)))
	Sfx.play("mega", 0.03)
	Sfx.vibrate(140)
	view.mega_kill(at)
	if world.time - _stage_clear_t > 1.5:  # a stage clear already has its banner
		hud.pop("MEGA KILL  x%d" % count, pal.ui_accent, 1.4)


## Slow motion for `secs` real seconds at `scale` (the stronger one wins).
func _start_slowmo(secs: float, scale: float) -> void:
	if secs <= 0.0:
		return
	if _slowmo > 0.0:
		scale = minf(scale, _slowmo_scale)
	_slowmo = maxf(_slowmo, secs)
	_slowmo_scale = scale


## Kill pop: one of six squelches, pitched by germ size (small = higher) and
## climbing while the streak (World.streak) keeps going; beating your
## lifetime best streak gets a call-out once per run.
func _on_kill_streak(radius: float = 18.0) -> void:
	var n := world.streak
	var j: Dictionary = bal.juice
	var pitch := 1.0 + minf(n * float(j.get("kill_pitch_step", 0.0)), float(j.get("kill_pitch_max", 0.0)))
	pitch *= clampf(sqrt(float(j.get("kill_pitch_radius", 18.0)) / maxf(radius, 1.0)), 0.75, 1.25)
	# Cosmetics: the pop style's sound. Melody plays the streak as a tune
	# (note n of its scale, no streak/size pitch, no random detune).
	var ps := CosmeticArt.pop_sound(_pop_sound, maxi(n - 1, 0))
	if not ps[2]:
		pitch = 1.0
	pitch *= float(ps[1])
	var snd := str(ps[0])
	Sfx.play(Sfx.KILLS[randi() % Sfx.KILLS.size()] if snd == "kill" else snd, 0.05 if ps[2] else 0.0, pitch)
	if not _streak_best_called and _life_best_streak >= 25 and n > _life_best_streak:
		_streak_best_called = true
		Sfx.play("level_up", 0.0, 1.2)
		hud.pop("NEW BEST STREAK!", pal.ui_accent, 1.6)


## Streak milestone (balance.streak.milestones): a chime that climbs with
## the tier, a buzz, a shake, and the HUD burst (ring + swelling tier name).
func _on_streak_milestone(ev: Dictionary) -> void:
	var t := int(ev.tier)
	Sfx.play("chest", 0.0, 1.0 + 0.08 * maxi(t, 0))
	if t >= 3:
		Sfx.play("evolve", 0.0, 1.0 + 0.05 * t)
	Sfx.vibrate(30 + 15 * maxi(t, 0))
	view.add_shake(3.0 + 1.5 * maxi(t, 0))
	hud.streak_burst()


## Starts a run in the selected mode, or the Patient Zero prologue (a
## scripted run with no shop bonuses, so medals are fair). The first real run
## of a mode with a coach (data/onboarding.json coaches) carries its beats.
# ---------------------------------------------------------------- campaign

## Experimental overhaul: a first launch goes straight into Stage 1 (no
## scripted tutorial; the coach lines teach moving and dashing), and the
## staged menu unlocks are skipped (the campaign menu is small).
func _campaign_first_launch() -> void:
	Save.profile.onboarding["prologue_done"] = true
	Save.profile.onboarding["all"] = true
	Save.write()
	_skip_intro = true  # they just watched the game load
	_start_run(false)


func _stage_count() -> int:
	return GameData.stage_list(data).size()


## Stages cleared so far (Classic's Virulence cleared, Profile v4).
func _stages_cleared() -> int:
	return mini(Save.profile.virulence_cleared("classic"), _stage_count())


## Stages you may play: every cleared one and the next (all with the
## developer's "All Virulence levels").
func _stages_open() -> int:
	return mini(Save.profile.virulence_unlocked("classic"), _stage_count())


## The stage PLAY starts (0-based): the selected one, never past the open ones.
func _stage_idx() -> int:
	var sel := Save.profile.virulence_selected("classic") - 1
	return clampi(sel, 0, _stages_open() - 1)


## The campaign's weapon pool, the chosen starting weapon first (critic
## round 3: every run opened on Pulse Bolt). settings.start_weapon, no save change.
func _campaign_pool() -> Array:
	var pool := GameData.stage_weapons(data, _stages_cleared(), Save.profile.weapons.keys())
	var sw := str(Save.profile.settings.get("start_weapon", ""))
	if sw != "" and pool.has(sw):
		pool.erase(sw)
		pool.push_front(sw)
	return pool


func _select_stage(idx: int) -> void:
	idx = clampi(idx, 0, _stages_open() - 1)
	Save.profile.set_virulence("classic", idx + 1)
	Save.write()


## PROTOTYPE switches (CHEATS menu, playtest builds): fewer weapons or evolutions a run.
func _apply_limits(b: Dictionary) -> void:
	if not cheats_on:
		return
	var s := Save.profile.settings
	if int(s.get("proto_weapons", 0)) > 0:
		b.upgrades["max_weapons"] = int(s.proto_weapons)
	if int(s.get("proto_evos", 0)) > 0:
		b.upgrades["max_evolutions"] = int(s.proto_evos)


var _army_rec: Army = null  # records this run (null = the Army is off)


## PROTOTYPE (balance.army): your last runs join this one, and this one is recorded.
## A playtest build records even while it's off, so turning it on works at once.
func _muster_army(stage: int) -> void:
	_army_rec = null
	var cfg: Dictionary = bal.get("army", {})
	if not (bool(cfg.get("enabled", false)) or cheats_on):
		return
	_army_rec = Army.new()
	_army_rec.stage = stage
	var n := int(Save.profile.settings.get("proto_army", int(cfg.cells) if cfg.enabled else 0))
	if n > 0:
		world.set_army(Army.squad(Army.cells(Save.profile.settings), mini(n, int(cfg.get("max_cells", 3))), str(world.bal.start_weapon)), cfg)


func _start_run(prologue: bool = false) -> void:
	hud.clear_toasts()
	if campaign:
		prologue = false  # the campaign has no prologue
	_death_beat = -1.0
	if _quality != null and _quality.tier != 0:  # each run starts at the full look
		_quality.reset()
		_apply_quality()
	elif _quality != null:
		_quality.reset()
	_claim_chain = 0
	_claim_last_t = -99.0
	_stage_clear_t = -99.0
	var first_launch := prologue and not Onboarding.prologue_done(Save.profile)
	_prologue = prologue
	_coached_mode = ""
	_daily = {}
	var mode_id: String = "prologue" if prologue else str(_current_mode().id)
	if prologue:
		var cgp: Dictionary = bal.overhaul.get("prologue", {}) if overhaul else {}
		# Overhaul (R4): a first launch gets the short hot start instead of Patient Zero.
		_hot_start = first_launch and overhaul and bool(bal.overhaul.get("hot_start", {}).get("enabled", false))
		world = World.new(_landscape_run(GameData.apply_prologue(data, cgp)), randi(), {})
		world.start_tutorial(GameData.hot_start_beats(data) if _hot_start else GameData.prologue_beats(data, cgp), Onboarding.prologue_opts(data, Save.profile))
	elif campaign:
		mode_id = "classic"
		_daily = _daily_ask
		_daily_ask = {}
		var sk := _stage_idx()
		var sd := GameData.apply_stage(data, sk) if _daily.is_empty() else GameData.apply_daily(data, _daily)
		if _daily.is_empty():
			GameData.apply_deck(sd, _campaign_pool())
			_apply_limits(sd.balance)
			world = World.new(_landscape_run(sd), randi(), Progression.run_bonus(data, Save.meta_levels, Save.profile.lab))  # shop + Lab
			_equip_campaign_ability()
			_muster_army(sk)
		else:  # Today's Strain: the same cell for everyone, nothing of your own
			mode_id = "daily"
			world = World.new(_landscape_run(sd), randi(), Daily.cell(data, _daily))
			world.equip_ability("stasis", int(data.daily.cell.stasis_level))
			_army_rec = null
			_daily_got = []
			hud.daily_gold = 0
			_daily_ladder()
		if _daily.is_empty() and int(Save.profile.stats.runs) == 0 and not data.stages.get("coach", []).is_empty():
			world.start_tutorial(data.stages.coach)  # a few coach lines on the very first run
		var fresh_c := str(Save.profile.settings.get("fresh_weapon", "")) if _daily.is_empty() else ""
		if fresh_c != "":  # a stage's new weapon is the next run's first level-up card
			Save.profile.settings.erase("fresh_weapon")
			if world.upgrade_defs.has(fresh_c) and not world.owned.has(fresh_c):
				world.forced_offers.push_front([fresh_c])
	else:
		var meta := Progression.run_bonus(data, Save.meta_levels, Save.profile.lab)
		var rd := GameData.apply_virulence(GameData.apply_mode(data, mode_id), Save.profile.virulence_selected(mode_id))
		if _side != "":  # a side mode: your campaign weapons, the Surge fires itself
			GameData.apply_deck(rd, _campaign_pool())
			rd.balance.outbreak["auto"] = true
			rd.balance.side_effects["enabled"] = false  # off in the campaign, so off here too
			rd.balance["floor_tex"] = str(Campaign.feature(data, _side).get("floor", ""))
		elif overhaul:  # crazygamesv2 V3: the weapon deck (ARSENAL)
			var dk := Arsenal.deck(data.upgrades, Save.profile, str(bal.start_weapon), int(bal.upgrades.max_weapons))
			GameData.apply_deck(rd, dk)
			Arsenal.add_bonus(meta, bal, dk.size())  # a smaller deck pays more (balance.deck_bonus)
		var se_from := int(bal.get("overhaul", {}).get("first_session", {}).get("side_effects_from_runs", 0))
		if overhaul and se_from > 0 and not bool(Save.profile.onboarding.get("all", false)) and int(Save.profile.stats.runs) < se_from:
			rd.balance.side_effects["enabled"] = false  # WF: no trade-off cards in a new player's first runs
		world = World.new(_landscape_run(rd), randi(), meta)
		if _side != "":
			_equip_campaign_ability()
		else:
			var ab_id := Save.profile.equipped_ability(data.lab)
			world.equip_ability(ab_id, Lab.ability_level(data.lab, Save.profile.lab, ab_id))
		Onboarding.mark_opened(Save.profile, mode_id)
		var side_new: bool = _side != "" and data.onboarding.get("coaches", {}).has(mode_id) and not bool(Save.profile.onboarding.get("coached", {}).get(mode_id, false))
		if Onboarding.coach_due(data, Save.profile, mode_id) or side_new:
			world.start_tutorial(data.onboarding.coaches[mode_id])
			_coached_mode = mode_id
		var fresh := str(Save.profile.settings.get("fresh_weapon", ""))
		if overhaul and fresh != "":  # first toy: a just-bought weapon is the first level-up's first card
			Save.profile.settings.erase("fresh_weapon")
			if world.upgrade_defs.has(fresh) and not world.owned.has(fresh):
				world.forced_offers.push_front([fresh])
	_bring_items()
	hud.title_t = 0.0 if first_launch else -1.0
	hud.title_text = str(bal.title).to_upper()
	hud.title_sub = _tagline()
	if campaign:  # every stage opens on its title card
		var st := GameData.stage_def(data, _stage_idx())
		hud.title_t = 0.0
		hud.title_text = str(st.get("name", ""))
		var rule := str(st.get("rule", ""))
		if not _daily.is_empty():
			hud.title_text = str(_daily.power.name)
			hud.title_sub = "TODAY'S POWER\n%s" % str(_daily.power.text)
		else:
			hud.title_sub = "STAGE %d%s\n%s" % [_stage_idx() + 1, "  ·  NEW RULE" if rule != "" else "", rule if rule != "" else str(st.get("desc", ""))]
	view.set_world(world)
	view.set_look(Cosmetics.look(data.cosmetics, Save.profile))
	_pop_sound = Cosmetics.look(data.cosmetics, Save.profile).get("pop", {})
	hud.world = world
	hud.level_word = str(data.difficulty.name).to_upper()
	hud.lean = campaign or _side != ""
	hitstop = 0.0
	_slowmo = 0.0
	_mega_kills.clear()
	_mega_ready_t = 0.0
	_neural_stop_t = -100.0
	hud.set_orders_open(false)
	_evo_moments.clear()
	_evo_seq = {}
	hud.evo_seq = {}
	Sfx.play_music("run")
	_life_best_streak = int(Save.profile.stats.get("best_streak", 0))
	_streak_best_called = false
	_trophy_watch = Trophies.list(data.online) if overhaul and not prologue and _daily.is_empty() else []  # (the daily starts evolved: its trophies show on the results)
	_trophy_seen = {}
	_trophy_flat = Save.profile.flat()
	_trophy_wait = 0.0
	MedalArt.look = Cosmetics.look(data.cosmetics, Save.profile)
	Analytics.event("run_start", {"run": Save.runs + 1, "mode": mode_id})
	_load_hints(mode_id)
	_moments = []
	_mega_best = 0
	_boss_warn_at = -1.0
	if overhaul and not prologue:  # W7: timed modes warn a few seconds before the Mother Cell
		for e in world.data.waves.events:
			if str(e.enemy) == "boss" and world.dm.is_empty():
				_boss_warn_at = float(e.t) - 5.0
	if cheats_on:
		Cheats.apply_flags(world)
	if not world.army.is_empty():
		var names: Array = world.army.map(func(g: Dictionary) -> String: return str(world.upgrade_defs[g.weapon].name))
		hud.toast("YOUR ARMY: " + ", ".join(names), GameData.color(str(world.army_cfg.color)), 4.0, 30.0)
	_hide_all()
	_set_screen("playing")
	if not _ui_warm:
		_warm_up_ui()
	_play_intro(prologue)


# ---------------------------------------------------------------- round intro

## What the intro (and its Style preview) shows: the stage and its boss, or
## the side mode's name and the Mother Cell.
func _intro_info(stage: int) -> Dictionary:
	if stage < 0:
		return {"boss": {"name": "Mother Cell"}, "stage_name": str(_current_mode().name).to_upper(), "stage_label": ""}
	var st := GameData.stage_def(data, stage)
	var boss: Dictionary = st.get("boss", {}).duplicate()
	if str(boss.get("name", "")) == "":
		boss["name"] = "Mother Cell"
	return {"boss": boss, "stage_name": str(st.get("name", "")).to_upper(), "stage_label": "STAGE %d" % (stage + 1)}


## The world waits while it plays; a tap or any key skips it.
func _play_intro(prologue: bool) -> void:
	var cfg: Dictionary = bal.get("overhaul", {}).get("intro", {})
	var skip := _skip_intro
	_skip_intro = false
	_end_intro()
	if skip or prologue or not overhaul or not intro_enabled or not bool(cfg.get("enabled", false)):
		return
	var stage := _stage_idx() if campaign else -1
	var info := _intro_info(stage)
	if not _daily.is_empty():
		info = _intro_info(int(_daily.bosses[0]))
		info.stage_name = str(data.daily.name)
		info.stage_label = "DAILY #%d" % int(_daily.number)
	var mine := Cosmetics.look(data.cosmetics, Save.profile)
	_intro = RoundIntro.new()
	_intro.style = str(mine.get("intro", {}).get("intro", "versus"))
	var again := _intro_seen.has(info.stage_name)
	_intro.duration = float(cfg.get("retry_seconds" if again else "seconds", 1.5))
	_intro_seen[info.stage_name] = true
	_intro.boss = info.boss
	_intro.stage_name = info.stage_name
	_intro.stage_label = info.stage_label
	_intro.look = mine
	_intro.hint = "CLICK OR PRESS A KEY TO SKIP" if UiKit.hover else "TAP TO SKIP"
	_intro.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_intro.finished.connect(_end_intro)
	if _intro_layer == null:
		_intro_layer = CanvasLayer.new()
		_intro_layer.layer = 8  # over the HUD and every overlay
		add_child(_intro_layer)
	_intro_layer.add_child(_intro)


func _end_intro() -> void:
	if _intro == null:
		return
	_intro.queue_free()
	_intro = null
	if hud.title_t > 0.0:
		hud.title_t = 0.0  # the stage's title card starts from the top


## The first level-up (or chest) of a session used to hang for 1-2 s on the
## phone: every new font size/outline renders its glyphs and the GPU builds
## its draw state on first use. At the first run start, draw the same widgets
## (a level-up card per kind, the titles, chips, text buttons, a chest card
## and every glyph at each size those screens use) hidden under the dish for
## a few frames, so that cost is paid before anything is on screen.
func _warm_up_ui() -> void:
	_ui_warm = true
	# Drawn on a layer below the dish: the opaque floor hides it, but the
	# renderer still draws it (a see-through copy on top showed faintly, and
	# fully transparent items are skipped).
	var layer := CanvasLayer.new()
	layer.layer = -10
	add_child(layer)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = ui_root.theme
	layer.add_child(root)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.position = Vector2(0, 40)
	col.custom_minimum_size = Vector2(600, 0)
	root.add_child(col)
	const GLYPHS := "ABCDEFGHIJKLMNOPQRSTUVWXYZ abcdefghijklmnopqrstuvwxyz 0123456789 +-%()/:.,!?'×"
	for sz in [66, 64, 32, 30, 26, 23, 22, 21, 20, 18, 17, 15, 14]:
		var l := UiKit.label(GLYPHS, sz, Color.WHITE)
		if sz == 30 or sz == 26:
			UiKit.display(l)
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		col.add_child(l)
	var chest_title := UiKit.label("CHEST!", 64, pal.gem_large)
	chest_title.add_theme_constant_override("outline_size", 12)
	chest_title.add_theme_color_override("font_outline_color", Color(0.15, 0.08, 0.02))
	col.add_child(chest_title)
	col.add_child(UiKit.chip("2 picks", pal.ui_accent, Color(0.1, 0.06, 0.15), 20))
	col.add_child(UiKit.chip(GLYPHS, pal.ui_accent, Color(0.1, 0.06, 0.15), 17))
	col.add_child(UiKit.chip(GLYPHS, pal.ui_accent, Color(0.1, 0.06, 0.15), 15))
	col.add_child(_text_button("Later (keep 1)", func() -> void: pass))
	col.add_child(UiKit.panel(Color("#2f2357"), Color(1, 1, 1, 0.15), 22, 16))
	col.add_child(UiKit.glow_icon(str(data.upgrades[0].id), pal.ui_accent, 112))
	var cards := VBoxContainer.new()  # a second column: everything must overlap the screen to be drawn
	cards.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cards.position = Vector2(100, 60)
	cards.custom_minimum_size = Vector2(600, 0)
	root.add_child(cards)
	var kinds := {}
	for u in data.upgrades:  # one card per card kind (weapon, passive, dash, ...)
		var k := str(_card_kind(u)[0])
		if not kinds.has(k) and world.upgrade_defs.has(u.id):
			kinds[k] = true
			var card := _upgrade_card(str(u.id))
			card.custom_minimum_size.x = 600
			card.disabled = true
			cards.add_child(card)
	for i in 3:
		await get_tree().process_frame
	layer.queue_free()


## Keys are ignored for a moment after a run ends (death / results), so a
## Space still held or spammed for dashes can't press PLAY AGAIN.
const KEY_GRACE_MS := 900


func _key_grace() -> bool:
	return screen in ["dead", "results"] and Time.get_ticks_msec() - _screen_since < KEY_GRACE_MS


func _set_screen(s: String) -> void:
	if s != screen:
		_screen_since = Time.get_ticks_msec()
	screen = s
	if s != "menu":
		UiKit.forget_screen()
	get_viewport().gui_release_focus()  # no clicked button keeps Godot focus (Space/Enter in a run)
	_apply_fps()
	var in_run := s in ["playing", "levelup", "chest", "dead", "paused", "defense_won", "build", "cheats"]
	hud.visible = in_run
	hud.quiet = s != "playing"  # banners and titles never show through an overlay (the level-up cards sat on a stage's title)
	if s != "playing":
		hud.coach = {}  # the coach line must not show through an overlay (it comes back next frame in play)
	pause_btn.visible = s == "playing"
	if _cheat_btn != null:
		_cheat_btn.visible = s in ["menu", "paused"]  # overhaul: never over gameplay (F2 still opens it)
	_update_skip_btn()
	view.visible = s != "menu"
	if s != "playing":
		_release_stick()


## Battery: gameplay runs at the Frame rate setting (Max = the screen's
## full 90/120 Hz); menus and pickers at most 60; pause barely moves.
func _apply_fps() -> void:
	var cap := Save.fps_cap  # 0 = max
	var limit := cap
	if screen == "paused" or screen == "build":
		limit = int(bal.perf.get("pause_max_fps", 30))
	elif screen != "playing":
		var menu_cap := int(bal.perf.get("menu_max_fps", 0))  # 0 = the display's refresh rate (a 60 cap judders on 90/120 Hz phones)
		limit = menu_cap if cap == 0 else (cap if menu_cap == 0 else mini(cap, menu_cap))
	Engine.max_fps = limit


## Re-applies everything the Settings screen controls.
func _apply_settings() -> void:
	Sfx.apply_settings()
	hud.show_perf = Save.show_fps == 1 or (Save.show_fps == -1 and bool(bal.get("debug", {}).get("show_perf", false)))
	view.shake_setting = Save.shake
	_apply_fps()
	_apply_graphics()


## W1 auto quality: real frame times in a run (never the benchmark, so its
## numbers stay comparable); a tier change sets the view's and Sfx's knobs.
func _feed_quality(delta: float) -> void:
	if _quality == null:
		_quality = AutoQuality.new(bal.perf.get("auto_quality", {"enabled": false}))
	if _bench != null or not Save.auto_quality:
		if _quality.tier != 0:
			_quality.reset()
			_apply_quality()
		return
	var cap := Engine.max_fps
	if cap <= 0:
		var hz := DisplayServer.screen_get_refresh_rate()
		cap = roundi(hz) if hz > 0.0 else 60
	if _quality.feed(delta * 1000.0, 1000.0 / float(cap)):
		_apply_quality()
		Analytics.event("auto_quality", {"tier": _quality.tier})


func _apply_quality() -> void:
	var k := _quality.knobs()
	view.set_quality(k)
	hud.quality_tier = _quality.tier
	Sfx.budget_ms = int(k.get("sound_gap_ms", 0))


## Settings → Graphics. Sharp draws at the screen's own resolution
## (canvas_items stretch). Fast draws the game at its 720x1280 design size
## and scales the picture up (viewport stretch): ~2.8x fewer pixels on a
## typical phone browser (measured 33 → 53 fps at 1080x1920 in the software
## renderer), slightly softer edges. Default Fast on web, Sharp elsewhere.
## Fast only applies when the screen has more pixels than the design size:
## on a small window (a desktop browser) it would draw more, not less.
func _apply_graphics() -> void:
	if _cap_web_resolution():
		return
	var px := DisplayServer.window_get_size()
	var big := px.x * px.y > int(720 * 1280 * 1.15)
	if landscape:
		var lg := _logical_size(px)  # the landscape canvas is wider: only Fast when it really draws less
		big = px.x * px.y > int(lg.x * lg.y * 1.15)
	var mode := Window.CONTENT_SCALE_MODE_VIEWPORT if Save.graphics == 1 and big else Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	if get_tree().root.content_scale_mode != mode:
		get_tree().root.content_scale_mode = mode


## A phone browser in Fast: instead of drawing into a 720-wide texture and
## stretching it onto a 2x canvas (a second full-screen pass every frame),
## make the canvas itself about 720 wide (the page's devicePixelRatio, see the
## export's head_include) and draw straight into it; the browser scales it up
## for free. True = handled; false = not a phone browser (or Sharp).
func _cap_web_resolution() -> bool:
	if not OS.has_feature("web"):
		return false
	var cap := 0.0
	if Save.graphics == 1 and not UiKit.hover:
		var css: Variant = JavaScriptBridge.eval("window.innerWidth + 'x' + window.innerHeight", true)
		var wh := str(css).split("x")
		if wh.size() == 2 and int(wh[0]) > 0 and int(wh[1]) > 0:
			var lg := _logical_size(Vector2i(int(wh[0]), int(wh[1])))
			cap = clampf(lg.x / float(int(wh[0])), 1.0, 2.0)
	JavaScriptBridge.eval("window.ppDpr=%.8f" % cap, true)
	if cap <= 0.0:
		return false
	if get_tree().root.content_scale_mode != Window.CONTENT_SCALE_MODE_CANVAS_ITEMS:
		get_tree().root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	return true


## CrazyGames build only (desktop must be playable in landscape): in a window
## wider than tall the canvas becomes balance.crazygames.landscape_ui_height
## tall (screens keep their 720-wide column, centred) and the camera zooms so
## the dish on screen has the same diagonal as the portrait view: germs still
## spawn off-screen and nothing about the balance changes. Phones stay
## portrait (CrazyGames locks mobile orientation), and other builds never call
## this. docs/CRAZYGAMES_PLAN.md A2.
func _apply_orientation() -> void:
	var px := DisplayServer.window_get_size()
	landscape = crazygames and px.x > px.y
	var cfg: Dictionary = bal.get("crazygames", {})
	var h := int(cfg.get("landscape_ui_height", 1280))
	var base := Vector2i(h, h) if landscape else Vector2i(720, 1280)
	if get_tree().root.content_scale_size != base:
		get_tree().root.content_scale_size = base
	UiKit.trim = maxf(0.0, 1280.0 - h) if landscape else 0.0
	hud.show_keys = landscape and UiKit.hover  # a wide window with a real mouse (a sideways tablet keeps touch hints)
	if UiKit.wide != landscape:
		UiKit.wide = landscape
		if screen == "menu" and _menu_page in ["home", "modes"] and _menu is Array and _menu.size() > 0 and _menu[0].visible:
			_show_menu.call_deferred()  # the menu has its own landscape layout (R3)
	if pause_btn != null and pause_btn.has_node("Key"):
		pause_btn.get_node("Key").visible = hud.show_keys
	var lg := _logical_size(px)
	# landscape_view_height world units top to bottom (more dish than the old
	# portrait-diagonal view), but never so wide that the view's corners reach
	# the landscape spawn ring (crazygames.landscape.perf.spawn_min_distance).
	var spawn_min := float(cfg.get("landscape", {}).get("perf", {}).get("spawn_min_distance", 760.0))
	var by_h := lg.y / maxf(float(cfg.get("landscape_view_height", 960)), 1.0)
	var by_corner := (lg.length() / 2.0) / maxf(spawn_min - 20.0, 1.0)
	view.base_zoom = maxf(by_h, by_corner) if landscape else 1.0
	_apply_graphics()


## An overlay whose column is taller than the canvas (landscape: screens
## built for 1280 px; phones: a long results screen) is shrunk around its
## centre until it fits; everything else stays at scale 1. Scales the CenterContainer, not the
## column, so entrance tweens (which animate the column's children) still work.
func _fit_overlays() -> void:
	var all := [_menu, _levelup, _dead, _results, _pause, _chest, _victory, _build]
	if _mode_pick != null and is_instance_valid(_mode_pick[0]):
		all.append(_mode_pick)
	if _start_pop != null and is_instance_valid(_start_pop[0]):
		all.append(_start_pop)
	if _stage_pop != null and is_instance_valid(_stage_pop[0]):
		all.append(_stage_pop)
	if _chest_pop != null and is_instance_valid(_chest_pop[0]):
		all.append(_chest_pop)
	if _menu_page == "trophies" and is_instance_valid(_trophy_screen) and not _trophy_screen.popup().is_empty():
		all.append(_trophy_screen.popup())
	if _menu_hero != null and is_instance_valid(_menu_hero) and _menu_bg.size.x > 0.0:
		var hc := _menu_hero.get_global_rect().get_center()  # the hero follows its slot (also in the two-column menu)
		_menu_bg.hero_x = hc.x / _menu_bg.size.x
		_menu_bg.hero_y = hc.y / _menu_bg.size.y
	var quiet := Rect2()
	if _menu_left != null and is_instance_valid(_menu_left) and _menu_left.is_visible_in_tree() and _menu_bg.size.x > 0.0:
		var lr := _menu_left.get_global_rect().grow(36.0)
		quiet = Rect2(lr.position / _menu_bg.size, lr.size / _menu_bg.size)
	_menu_bg.quiet = quiet
	for o in all:
		var center: Control = o[1].get_parent()
		var s := 1.0
		var need_v: Vector2 = o[1].get_combined_minimum_size()
		var need: float = need_v.y
		var full: float = o[0].size.y
		if o[0].visible and need > full - 24.0:
			s = (full - 24.0) / need
		if o[0].visible and need_v.x > o[0].size.x - 24.0:
			# A two-column screen in a narrow window, or one built in the desktop
			# layout when the window turned portrait mid-run (QA Q4).
			s = minf(s, (o[0].size.x - 24.0) / need_v.x)
		# A too-tall column grows the CenterContainer down from the top; this
		# pivot puts the shrunk column's middle back at the screen's middle.
		# Kept current every frame: after a resize the same scale needs a new
		# pivot (QA Q4: the column sat off-centre after desktop -> portrait).
		var py := full / 2.0 if (s >= 1.0 or need <= full - 24.0) else (full - s * need) / (2.0 * (1.0 - s))
		# Same for x: a column wider than the window widens the container from
		# the left, so the pivot that centres it on screen isn't its middle.
		var fw: float = o[0].size.x
		var px := center.size.x / 2.0 if (s >= 1.0 or center.size.x <= fw + 0.5) else (fw - s * center.size.x) / (2.0 * (1.0 - s))
		var pv := Vector2(px, py)
		if not center.pivot_offset.is_equal_approx(pv):
			center.pivot_offset = pv
		if not is_equal_approx(center.scale.x, s):
			center.scale = Vector2(s, s)


## CrazyGames desktop layout (R3): a screen built as one portrait column is
## laid out as two columns side by side. The first `keep_top` children stay
## above, full width; then [keep_top, split) go left and the rest right.
## Nothing happens outside the landscape layout.
func _two_columns(col: VBoxContainer, split: int, keep_top: int = 0, left_w: float = 600.0, right_w: float = 560.0) -> void:
	if not landscape:
		return
	var kids := col.get_children()
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 56)
	var sep := col.get_theme_constant("separation")
	var l := VBoxContainer.new()
	var r := VBoxContainer.new()
	for c: VBoxContainer in [l, r]:
		c.alignment = BoxContainer.ALIGNMENT_CENTER
		c.add_theme_constant_override("separation", sep)
	l.custom_minimum_size.x = left_w
	r.custom_minimum_size.x = right_w
	for i in kids.size():
		if i < keep_top:
			continue
		col.remove_child(kids[i])
		(l if i < split else r).add_child(kids[i])
	row.add_child(l)
	row.add_child(r)
	col.add_child(row)


## A mouse that can hover: the browser's own media query on web (phones and
## tablets say no), any non-mobile OS elsewhere.
func _fine_pointer() -> bool:
	if OS.has_feature("web"):
		return bool(JavaScriptBridge.eval("window.matchMedia('(hover: hover) and (pointer: fine)').matches", true))
	return not OS.has_feature("mobile")


## The title card / menu subtitle (balance.overhaul.tagline with the overhaul on).
func _tagline() -> String:
	return str(bal.overhaul.get("tagline", "You are the infection.")) if overhaul else "You are the infection."


## Desktop wording (keys instead of taps) for a tutorial/hint line, when the
## HUD shows keys (CrazyGames landscape); balance.crazygames.desktop_text.
func _desk(txt: String) -> String:
	if not hud.show_keys:
		return txt
	return UiKit.key_text(str(bal.get("crazygames", {}).get("desktop_text", {}).get(txt, txt)))


## AZERTY keyboards print Z Q S D on the movement keys. The browser only says
## which language it runs in, so that is the first guess; _learn_keyboard
## corrects it from the first movement key pressed.
func _guess_keyboard() -> bool:
	if not OS.has_feature("web"):
		return false
	return bool(JavaScriptBridge.eval("/^(fr(-FR|-BE)?|nl-BE)$/i.test(navigator.language || '')", true))


func _learn_keyboard(e: InputEventKey) -> void:
	match e.physical_keycode:
		KEY_W:
			if e.keycode in [KEY_W, KEY_Z]:
				UiKit.azerty = e.keycode == KEY_Z
		KEY_A:
			if e.keycode in [KEY_A, KEY_Q]:
				UiKit.azerty = e.keycode == KEY_Q


## A run started in the landscape layout sees more dish, so germs must spawn
## (and despawn) further out: balance.crazygames.landscape is merged into that
## run's own copy of the balance. Portrait runs and other builds: unchanged.
func _landscape_run(d: Dictionary) -> Dictionary:
	if landscape:
		GameData._merge(d.balance, bal.get("crazygames", {}).get("landscape", {}))
		# The spawn box must sit just outside what this window shows: an
		# ultrawide one is wider than the data's 16:9 box.
		var half := _logical_size(DisplayServer.window_get_size()) / maxf(view.base_zoom, 0.01) / 2.0
		var perf: Dictionary = d.balance.perf
		perf.spawn_box_x = maxf(float(perf.get("spawn_box_x", 0.0)), half.x + 60.0)
		perf.spawn_box_y = maxf(float(perf.get("spawn_box_y", 0.0)), half.y + 60.0)
	return d


## The canvas size (canvas_items/expand stretch) for a window of `px` pixels.
func _logical_size(px: Vector2i) -> Vector2:
	var base := Vector2(get_tree().root.content_scale_size)
	var k := minf(float(px.x) / base.x, float(px.y) / base.y)
	return Vector2(px) / maxf(k, 0.0001)


func _hide_all() -> void:
	for o in [_menu, _levelup, _dead, _results, _pause, _chest, _victory, _build]:
		o[0].visible = false


# ------------------------------------------------------------------- menu

func _show_menu() -> void:
	_daily = {}
	if _side != "":  # back from a side mode: the campaign again
		_side = ""
		campaign = true
		Save.mode = "classic"
	Sfx.play_music("menu")
	if _mode_pick != null and is_instance_valid(_mode_pick[0]):
		_mode_pick[0].visible = false
	if _start_pop != null and is_instance_valid(_start_pop[0]):
		_start_pop[0].visible = false
	if _stage_pop != null and is_instance_valid(_stage_pop[0]):
		_stage_pop[0].visible = false
	if _chest_pop != null and is_instance_valid(_chest_pop[0]):
		_chest_pop[0].visible = false
	_hide_all()
	_set_screen("menu")
	_merge_cloud()  # a CrazyGames cloud save waiting to be merged (Portal)
	_menu_bg.visible = true
	_menu_bg.show_hero = true
	_menu_bg.look = Cosmetics.look(data.cosmetics, Save.profile)
	MedalArt.look = _menu_bg.look
	if overhaul and not Save.profile.check_achievements(data.online.achievements, Save.now()).is_empty():
		Save.write()  # a goal the numbers already meet (an older save)
	_menu_page = "home"
	var col: VBoxContainer = _menu[1]
	UiKit.clear(col)
	col.add_theme_constant_override("separation", 14 if UiKit.trim <= 0.0 else 8)
	_menu_bg.deck_colors = []
	if campaign:  # experimental overhaul: the stage map menu (both layouts)
		_build_campaign_menu(col)
		_menu[0].visible = true
		UiKit.screen_in(col, "menu")
		return
	if landscape and overhaul:  # crazygamesv3 W2: the desktop menu hub
		_build_hub(col)
		_menu[0].visible = true
		UiKit.screen_in(col, "menu")
		_announce_next()
		return
	# Top bar: settings (gear) left, gold right.
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	top.add_child(_icon_button("settings", pal.player_nucleus, _show_settings))
	if overhaul and Onboarding.prologue_done(Save.profile) and Onboarding.unlocked(data, Save.profile, "handbook"):  # W5: the Handbook beside the gear
		var hb := _icon_button("handbook", HANDBOOK_COL, _show_handbook)
		hb.set_meta("nav_id", "handbook")
		_handbook_badge(hb)
		top.add_child(hb)
	if _dailies_open():
		top.add_child(_missions_pill())
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(gap)
	var gold_pill := _gold_pill()
	var ad_chip := _menu_ad_chip(gold_pill)
	if ad_chip != null:
		top.add_child(ad_chip)
	top.add_child(gold_pill)
	col.add_child(top)
	var title := UiKit.display(UiKit.label(str(bal.title).to_upper(), 96 if landscape else 78, pal.ui_accent), 14)
	col.add_child(title)
	if UiKit.trim <= 0.0 or landscape:  # the one-column landscape layout needed the height for the hero
		col.add_child(UiKit.label(_tagline(), 28 if landscape else 22, Color(pal.text, 0.7)))
	# Room for the animated hero cell drawn by the background.
	var hero := Control.new()
	_menu_hero = hero
	hero.custom_minimum_size = Vector2(0, 380 if landscape else UiKit.tall(200, 0.3))
	_menu_bg.hero_scale = 1.6 if landscape else 1.0
	hero.item_rect_changed.connect(func() -> void:
		if _menu_bg.size.y > 0.0:
			_menu_bg.hero_y = (hero.global_position.y + hero.size.y / 2.0) / _menu_bg.size.y)
	col.add_child(hero)
	# The mode carousel (one card at a time) and PLAY: rebuilt in place when
	# you swipe or change Virulence, so the rest of the menu never re-animates.
	var ids := _carousel()
	if not ids.has(_browse):
		_browse = str(_current_mode().id)
	_mode_box = VBoxContainer.new()
	_mode_box.add_theme_constant_override("separation", 10)
	col.add_child(_mode_box)
	_play_btn = Button.new()
	KeyNav.first(_play_btn).set_meta("nav_no_bump", true)  # PLAY has its own pulse
	_play_btn.set_meta("nav_lr", _step_mode)  # keyboard: left/right on PLAY flip the mode too
	_play_btn.custom_minimum_size = Vector2(0, 128)
	_play_btn.pressed.connect(_on_play)
	col.add_child(_play_btn)
	_play_btn.resized.connect(func() -> void: _play_btn.pivot_offset = _play_btn.size / 2.0)
	var pulse := _play_btn.create_tween().set_loops()
	pulse.tween_property(_play_btn, "scale", Vector2(1.03, 1.03), 0.7).set_trans(Tween.TRANS_SINE)
	pulse.tween_property(_play_btn, "scale", Vector2.ONE, 0.7).set_trans(Tween.TRANS_SINE)
	_build_mode_panel(0)
	# Bottom row: progression and you.
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 12)
	if overhaul and Onboarding.visible(data, Save.profile, "arsenal"):  # crazygamesv2 V3: the weapon deck
		var at := _gated_tile("arsenal", "bolt", Color("#9be7ff"), "ARSENAL", _show_arsenal)
		var toy := Arsenal.next_toy(data.upgrades, Save.profile)
		if toy != "" and Onboarding.unlocked(data, Save.profile, "arsenal") and not Onboarding.is_new(Save.profile, "arsenal") \
				and Arsenal.status(data.upgrades, Save.profile, toy) == "buyable" and Save.gold >= Arsenal.price(data.upgrades, toy):
			_badge(at, "BUY")  # a new weapon is ready to buy
		bottom.add_child(at)
	for g in [["shop", "gold", pal.ui_accent, "UPGRADES", _show_shop], ["lab", "lab", LabScreen.GENE, "LAB", _show_lab],
			["style", "style", Color("#ff7ac8"), "STYLE", _show_style]]:
		if Onboarding.visible(data, Save.profile, str(g[0])):  # WF: locked tiles hidden in the first session
			bottom.add_child(_shop_nudge(_gated_tile(g[0], g[1], g[2], g[3], g[4]), str(g[0])))
	if Onboarding.unlocked(data, Save.profile, "profile"):
		bottom.add_child(_tile_button("trophy", pal.ui_accent, "TROPHIES" if overhaul else "PROFILE", _show_trophies if overhaul else _show_profile))
	col.add_child(bottom)
	var teaser := _next_teaser()
	if teaser != null:
		col.add_child(teaser)
	# The build label doubles as the hidden benchmark trigger (tap 5 times).
	var build := UiKit.label(_build_label(), 15, Color(pal.text, 0.3))
	build.mouse_filter = Control.MOUSE_FILTER_STOP
	build.gui_input.connect(_on_build_label_input)
	col.add_child(build)
	# Desktop (R3): top bar above; title, tagline and a big hero left; the mode
	# card, PLAY and the tiles right.
	_two_columns(col, col.get_children().find(_mode_box), 1, 600.0, 600.0)
	_menu[0].visible = true
	UiKit.screen_in(col, "menu")
	_announce_next()


# ------------------------------------------- campaign menu (experimental overhaul)

var _stage_art: StageArt = null  # the boss and your cell
var _stage_name: Label = null
var _stage_line: Label = null  # "Stage 2 · Boss: X", or the next star to earn
var _stage_nodes: Array = []  # the level tiles
var _stage_start: VBoxContainer = null  # the start-weapon button beside PLAY
var _stage_play: Button = null
var _stage_shown := 0
var _stage_pop = null  # the stage's DETAILS (a UiKit.overlay), built on demand


## The whole menu in the campaign, one column on every screen (his notes,
## 2026-12-24: simple and good looking, not overwhelming): title, the chosen
## stage's boss with your cell (tap it for the details), its name, the five
## levels with their stars, PLAY, and a row of round buttons for what you've
## opened.
func _build_campaign_menu(menu_col: VBoxContainer) -> void:
	_menu_bg.show_hero = false  # it stands in the picture
	_stage_shown = _stage_idx()
	var wide := landscape
	var view_h := get_viewport().get_visible_rect().size.y
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6 if wide else 10)
	col.custom_minimum_size.x = 900.0 if wide else 670.0
	col.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	menu_col.add_child(col)
	if wide:
		_menu_left = col  # the drifting germs keep clear of it
	var gear := _icon_button("settings", pal.player_nucleus, _show_settings)
	gear.set_meta("nav_id", "settings")
	if _feature_open("handbook"):
		_handbook_badge(gear)  # the guide lives in Settings
	var title := Logo.new()
	title.word = str(bal.title).to_upper()
	title.fs = 56 if wide else 82
	title.centred = true
	title.gold = pal.ui_accent
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	gear.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	top.add_child(gear)
	var mid: Control = title if wide else Control.new()  # a phone's title has its own row
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(mid)
	var gold := _gold_pill()
	gold.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	top.add_child(gold)
	col.add_child(top)
	if not wide:
		col.add_child(title)
	var relapse_open := _stages_cleared() >= _base_stage_count() and _stage_count() > _base_stage_count()
	# The picture takes what's left.
	var next := _next_opening()
	var extra := (60.0 if relapse_open else 0.0) + (36.0 if next != "" else 0.0)
	var art_h := clampf(view_h - (615.0 if wide else 865.0) - extra, 190.0, 520.0)
	_stage_art = StageArt.new()
	_stage_art.look = _menu_bg.look
	_stage_art.custom_minimum_size = Vector2(0, art_h)
	_stage_art.set_meta("nav_id", "stage_details")
	_stage_art.pressed.connect(func() -> void:
		Sfx.play("click", 0.0)
		_open_stage_details())
	col.add_child(_stage_art)
	_menu_hero = _stage_art
	var loot := _waiting_chest_button()
	if loot != null:
		_stage_art.add_child(loot)
		_stage_art.resized.connect(func() -> void: loot.position = Vector2(_stage_art.size.x - loot.size.x - 6.0, _stage_art.size.y - loot.size.y - 4.0 if wide else -14.0))
	_stage_line = UiKit.label(" ", 21, Color.WHITE)
	_stage_line.autowrap_mode = TextServer.AUTOWRAP_OFF
	col.add_child(_stage_line)
	_stage_name = UiKit.display(UiKit.label(" ", 40 if wide else 46, Color.WHITE), 10)
	_stage_name.autowrap_mode = TextServer.AUTOWRAP_OFF
	col.add_child(_stage_name)
	if relapse_open:
		var tabs := HBoxContainer.new()
		tabs.alignment = BoxContainer.ALIGNMENT_CENTER
		tabs.add_theme_constant_override("separation", 10)
		for t: Button in _relapse_tabs():
			tabs.add_child(t)
		col.add_child(tabs)
	# The levels.
	var levels := HBoxContainer.new()
	levels.alignment = BoxContainer.ALIGNMENT_CENTER
	levels.add_theme_constant_override("separation", 10)
	col.add_child(levels)
	_stage_nodes = []
	var nb := _base_stage_count()
	var from := nb if _stage_shown >= nb else 0
	for k in range(from, mini(from + nb, _stage_count())):
		var tile := _level_tile(k, 126.0, 108.0 if wide else 136.0)
		levels.add_child(tile)
		_stage_nodes.append(tile)
	# PLAY, with the starting weapon beside it.
	_stage_play = _play_button()
	_stage_play.custom_minimum_size = Vector2(440, 110 if wide else 132)
	var play_row := HBoxContainer.new()
	play_row.alignment = BoxContainer.ALIGNMENT_CENTER
	play_row.add_theme_constant_override("separation", 10)
	play_row.add_child(_stage_play)
	_stage_start = VBoxContainer.new()
	play_row.add_child(_stage_start)
	KeyNav.first(_stage_play)
	col.add_child(play_row)
	# What you've opened.
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 4)
	col.add_child(row)
	row.add_child(_round_button("shop", "gold", "Upgrades", _show_shop))
	row.add_child(_round_button("style", "style", "Style", _show_style))
	if int(Save.profile.stats.get("runs", 0)) > 0:  # trophies (records inside), once there's something in them
		row.add_child(_round_button("trophies", "trophy", "Trophies", _show_trophies))
	for f in [["dailies", "chest", "Daily", _show_daily_page], ["infection", "mode_swarm", "Modes", _show_side_modes], ["lab", "lab", "Lab", _show_lab]]:
		if _feature_open(f[0]):  # locked ones are the line below, not padlocked buttons
			row.add_child(_round_button(f[0], f[1], f[2], f[3]))
	if next != "":
		col.add_child(UiKit.label(next, 17, Color(pal.text, 0.6)))
	var build := UiKit.label(_build_label(), 14, Color(pal.text, 0.3))
	build.mouse_filter = Control.MOUSE_FILTER_STOP
	build.gui_input.connect(_on_build_label_input)
	col.add_child(build)
	_refresh_stage_card()


## One level: its boss, its number and your stars (a lock while you can't play it).
func _level_tile(k: int, w: float, h: float) -> Button:
	var st := GameData.stage_def(data, k)
	var open := k < _stages_open()
	var b := Button.new()
	b.custom_minimum_size = Vector2(w, h)
	b.set_meta("nav_id", "stage_%d" % k)
	b.set_meta("stage", k)
	b.disabled = not open
	var fz := h * 0.78  # the sprite keeps a wide margin of its own
	var face := _boss_portrait(st, open, fz)
	face.position = Vector2((w - fz) / 2.0, h * 0.02)
	b.add_child(face)
	var n := UiKit.display(UiKit.label(str(k + 1), 24, Color.WHITE if open else Color(1, 1, 1, 0.45)), 7)
	n.autowrap_mode = TextServer.AUTOWRAP_OFF
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	n.position = Vector2(10, 2)
	b.add_child(n)
	var foot: Control
	if open:
		foot = StarRow.make(Campaign.stars_of(Save.profile, str(st.id)), h * 0.19)
	else:
		foot = UpgradeIcon.make("lock", Color(0.6, 0.55, 0.75), int(h * 0.24))
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fm := foot.get_combined_minimum_size()
	foot.size = fm
	foot.position = Vector2((w - fm.x) / 2.0, h - fm.y - 6.0)
	b.add_child(foot)
	UiKit.press_feedback(b)
	b.pressed.connect(func() -> void:
		Sfx.play("click", 0.0)
		_select_stage(k)
		_stage_shown = k
		_refresh_stage_card())
	return b


## The tile's frame: gold = the chosen level, green = cleared, dim = locked.
func _style_level(b: Button, open: bool, done: bool, selected: bool) -> void:
	var sb := UiKit._box(Color("#4a3a86") if selected else (Color("#2a2150") if open else Color(0.1, 0.08, 0.18, 0.85)), 20, 0)
	sb.set_border_width_all(6 if selected else 3)
	sb.border_color = Color("#ffd166") if selected else (Color("#3cc96b") if done else (Color("#6a54c8") if open else Color("#3b3358")))
	for st in ["normal", "hover", "focus", "pressed", "hover_pressed", "disabled"]:
		b.add_theme_stylebox_override(st, sb)


## A round button with its name under it (the menu's feature row).
func _round_button(id: String, icon_key: String, text: String, on_press: Callable) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	box.custom_minimum_size.x = 108
	var b := Button.new()
	b.custom_minimum_size = Vector2(84, 84)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	for st in ["normal", "hover", "focus", "pressed", "hover_pressed", "disabled"]:
		b.add_theme_stylebox_override(st, UiKit.orb(Color("#6a54c8"), Color(0, 0, 0, 0)))
	UiKit.press_feedback(b)
	b.set_meta("nav_id", "feature_%s" % id)
	var ic := UpgradeIcon.make(icon_key, pal.ui_accent, 50)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ic.position = Vector2(17, 15)
	ic.size = Vector2(50, 50)
	b.add_child(ic)
	var seen: Array = Save.profile.settings.get("seen_features", [])
	b.pressed.connect(func() -> void:
		Sfx.play("click", 0.0)
		if id in ["lab", "dailies", "infection"] and not seen.has(id):
			var s: Array = Save.profile.settings.get("seen_features", []).duplicate()
			s.append(id)
			Save.profile.settings["seen_features"] = s
			Save.write()
		on_press.call())
	box.add_child(b)
	var l := UiKit.label(text, 18, Color(1, 1, 1, 0.85))
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	box.add_child(l)
	match id:
		"shop":
			_shop_nudge(b, "shop")
		"trophies":
			var waiting := Trophies.ready_tiers(Save.profile, Trophies.list(data.online)).size()
			if waiting > 0:
				_badge(b, str(waiting))
		"dailies":
			var claim := Missions.unclaimed(_missions_today()).size()
			if claim > 0:
				_badge(b, str(claim))
			elif _strain_open() and int(_daily_state().tries) == 0:  # today's match is still unplayed
				_badge(b, "NEW")
		"lab", "infection":
			if not seen.has(id) or (id == "infection" and _side_modes_open().any(func(x: Variant) -> bool: return not seen.has("side_" + str(x)))):
				_badge(b, "NEW")
	return box


## "Clear Stage 2: STASIS + SIDE MODES", the nearest things still locked.
func _next_opening() -> String:
	var at := 999
	var names: Array = []
	for f in data.get("stages", {}).get("features", []):
		if _feature_open(str(f.id)):
			continue
		var st := int(f.get("stage", 1))
		if st < at:
			at = st
			names = []
		if st == at:
			var nm := "SIDE MODES" if str(f.id) == "infection" else str(f.get("name", f.id))
			names.append(nm.replace(" ", "\u00a0"))  # a wrap never splits a name
	return "" if names.is_empty() else "Clear Stage %d to open %s" % [at, " + ".join(names)]


## Each feature tile has its own colour.
const TILE_FACES := {"shop": Color("#a8761c"), "lab": Color("#1f8a57"), "dailies": Color("#bd5f22"), "infection": Color("#1a7f94"), "style": Color("#a83a7c")}
var _menu_left: Control  # the desktop hub's title column
var _start_pop = null  # the starting-weapon picker (a UiKit.overlay), built on demand


## The weapon you start with, beside PLAY: its icon, tap to change.
func _start_button(pool: Array) -> Button:
	var wd := Arsenal.def_of(data.upgrades, str(pool[0]))
	var b := Button.new()
	b.custom_minimum_size = Vector2(132, _stage_play.custom_minimum_size.y)
	UiKit.style_button(b, "secondary")
	UiKit.press_feedback(b)
	b.set_meta("nav_id", "start_pick")
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_bottom = -6.0
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var ic := UpgradeIcon.make(str(pool[0]), IconArt.color_for(wd), 68)
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(ic)
	var l := UiKit.display(UiKit.label("WEAPON", 18, pal.ui_accent), 5)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(l)
	UiKit.tip(b, "You start with %s. Tap to change" % str(wd.get("name", pool[0])))
	b.pressed.connect(func() -> void:
		Sfx.play("click", 0.0)
		_open_start_picker())
	return b


func _open_start_picker() -> void:
	if _start_pop == null or not is_instance_valid(_start_pop[0]):
		_start_pop = UiKit.overlay(ui_root, 0.86)
	var col: VBoxContainer = _start_pop[1]
	UiKit.clear(col)
	var wide := UiKit.wide
	var body := UiKit.modal(col, "STARTING WEAPON", pal.ui_accent, 1140 if wide else 660)  # beside PLAY on the menu
	body.add_child(UiKit.label("The weapon your cell begins each stage with.", 20, Color(pal.text, 0.7)))
	var grid := HFlowContainer.new()  # an unfinished last row sits in the middle
	grid.alignment = FlowContainer.ALIGNMENT_CENTER
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	body.add_child(grid)
	var pool := _campaign_pool()
	var ids := pool.duplicate()
	ids.sort_custom(func(a: String, b: String) -> bool:  # the same places whatever is picked
		return _weapon_order(a) < _weapon_order(b))
	for wid in ids:
		var wd := Arsenal.def_of(data.upgrades, str(wid))
		var sel: bool = wid == pool[0]
		var b := Button.new()
		b.custom_minimum_size = Vector2(252, 214) if wide else Vector2(286, 196)
		UiKit.style_button(b, "primary" if sel else "secondary")
		b.set_meta("nav_id", "start_%s" % str(wid))
		var v := VBoxContainer.new()
		v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		v.offset_left = 10.0
		v.offset_right = -10.0
		v.offset_bottom = -8.0
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_theme_constant_override("separation", 6)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(v)
		var ic := UpgradeIcon.make(str(wid), IconArt.color_for(wd), 84 if wide else 62)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		v.add_child(ic)
		var nm := UiKit.display(UiKit.label(GameData.text(bal, str(wd.get("name", wid))), 26, Color("#2a1a00") if sel else Color.WHITE), 0 if sel else 5)
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(nm)
		var d := UiKit.label(GameData.text(bal, str(wd.get("short", ""))), 17, Color("#3a2600") if sel else Color(pal.text, 0.85))
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d.custom_minimum_size.x = 232 if wide else 264
		d.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(d)
		b.pressed.connect(func() -> void:
			Sfx.play("click", 0.0)
			Save.profile.settings["start_weapon"] = str(wid)
			Save.write()
			_start_pop[0].visible = false
			_refresh_stage_card())
		grid.add_child(KeyNav.first(b) if sel else b)
	var close := UiKit.button("CLOSE", func() -> void: _start_pop[0].visible = false, 76)
	close.custom_minimum_size.x = 320
	close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.add_child(close)
	UiKit.reveal(_start_pop)


func _weapon_order(id: String) -> int:
	for i in data.upgrades.size():
		if str(data.upgrades[i].id) == id:
			return i
	return data.upgrades.size()


## The first infection and its Relapse: a tab each above the levels.
func _relapse_tabs() -> Array:
	var nb := _base_stage_count()
	var tabs := []
	for half in [[false, "STAGES 1-%d" % nb, "tab_first"], [true, "RELAPSE %d-%d" % [nb + 1, _stage_count()], "tab_relapse"]]:
		var rel: bool = half[0]
		var on := (_stage_shown >= nb) == rel
		var b := UiKit.button(str(half[1]), func() -> void:
			if (_stage_shown >= nb) == rel:
				return
			_select_stage(clampi(_stages_open() - 1, nb, _stage_count() - 1) if rel else mini(_stages_open(), nb) - 1)
			_show_menu(), 56)
		b.add_theme_font_size_override("font_size", UiKit.fs(22))
		if on:
			UiKit.style_button(b, "danger" if rel else "positive")
		b.custom_minimum_size = Vector2(250, 56)
		b.set_meta("nav_id", str(half[2]))
		tabs.append(b)
	return tabs


## The Brain, and the last Relapse.
func _is_final_stage(k: int) -> bool:
	return k == _base_stage_count() - 1 or k == _stage_count() - 1


## Cut content coming back as the campaign goes on (data/stages.json features).
func _feature_open(id: String) -> bool:
	return Campaign.feature_open(data, Save.profile, id, maxi(_stages_cleared(), _stages_open() - 1))


## The Lab ability you equipped, or the free Stasis once stage 2 is cleared.
func _equip_campaign_ability() -> void:
	var id := Save.profile.equipped_ability(data.lab)
	var free := _free_abilities()
	if id == "" and not free.is_empty():
		id = str(free.keys()[0])
	world.equip_ability(id, Lab.ability_level(data.lab, Save.profile.lab, id) + int(free.get(id, 0)))


## Abilities the campaign hands out ({id: levels}); a Lab level adds on top.
func _free_abilities() -> Dictionary:
	if stages_build and _feature_open("stasis"):
		return {"stasis": 1}  # (its 4th level row, overhaul.lab.abilities, is there so the last Lab level still adds one: B-017)
	return {}


## The side modes this save has opened.
func _side_modes_open() -> Array:
	return Campaign.features(data).filter(func(f: Dictionary) -> bool: return str(f.kind) == "mode" and _feature_open(str(f.id))).map(func(f: Dictionary) -> String: return str(f.id))


## Stages in the data before the Relapses.
func _base_stage_count() -> int:
	return data.get("stages", {}).get("stages", []).size()


## The campaign's PLAY: a play triangle, the word, and a slow breath so it's
## the first thing the eye finds.
func _play_button() -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 132)
	UiKit.style_button(b, "primary")
	b.set_meta("nav_id", "hub_play")
	b.set_meta("nav_no_bump", true)
	b.pressed.connect(func() -> void:
		Sfx.play("click", 0.0)
		_start_run())
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.offset_bottom = -8.0
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 22)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	var tri := Control.new()
	tri.custom_minimum_size = Vector2(54, 62)
	tri.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tri.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tri.draw.connect(func() -> void:
		var pts := PackedVector2Array([Vector2(6, 4), Vector2(52, 31), Vector2(6, 58)])
		tri.draw_colored_polygon(pts, Color("#3a2200"))
		tri.draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[0]]), Color("#3a2200"), 6.0, true))
	h.add_child(tri)
	var l := UiKit.display(UiKit.label("PLAY", 68, Color("#2a1a00")), 0)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(l)
	b.resized.connect(func() -> void: b.pivot_offset = b.size / 2.0)
	var pulse := b.create_tween().set_loops()
	pulse.tween_property(b, "scale", Vector2(1.025, 1.025), 0.8).set_trans(Tween.TRANS_SINE)
	pulse.tween_property(b, "scale", Vector2.ONE, 0.8).set_trans(Tween.TRANS_SINE)
	b.set_meta("_hover_fb", true)  # its own feedback: the grow would fight the breath
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.mouse_entered.connect(func() -> void:
		Sfx.play("click", 0.0, 1.8)
		b.self_modulate = Color(1.12, 1.12, 1.12))
	b.mouse_exited.connect(func() -> void: b.self_modulate = Color.WHITE)
	return b


## A stage boss's face for the map: her campaign sprite (the dark-field boss
## atlas, facing down) in her colour, or a dark silhouette while locked.
func _boss_portrait(st: Dictionary, open: bool, sz: float) -> Control:
	var boss: Dictionary = st.get("boss", {})
	var spr := str(boss.get("sprite", ""))
	var tex: Texture2D = load("res://assets/processed/overhaul/boss_df%s.png" % ("_" + spr if spr != "" else ""))
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.size = Vector2(sz, sz)
	root.custom_minimum_size = root.size
	if tex == null:
		return root
	var cell := tex.get_width() / 16
	for row in (2 if open else 1):
		var at := AtlasTexture.new()
		at.atlas = tex
		at.region = Rect2(4 * cell, row * cell, cell, cell)  # direction 4 of 16: facing down, at you
		var tr := TextureRect.new()
		tr.texture = at
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.size = Vector2(sz, sz)
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var bc := GameData.color(str(boss.get("color", "#ff2d55")))
		tr.modulate = (bc if open else Color(0.46, 0.4, 0.62, 0.95)) if row == 0 else Color.WHITE
		root.add_child(tr)
	return root


## The selected stage: its picture, name and one line under it (the next star
## to earn once you've cleared it), the tiles' frames, and PLAY's line.
func _refresh_stage_card() -> void:
	if _stage_art == null or not is_instance_valid(_stage_art):
		return
	var k := _stage_shown
	var st := GameData.stage_def(data, k)
	for tile: Button in _stage_nodes:
		if is_instance_valid(tile):
			var i := int(tile.get_meta("stage"))
			_style_level(tile, i < _stages_open(), i < _stages_cleared(), i == k)
	var floor_path := "res://assets/processed/overhaul/bg_%s.png" % str(st.get("organ", "")).to_lower()
	_menu_bg.floor_tex = load(floor_path) if ResourceLoader.exists(floor_path) else null
	var accent := GameData.color(str(st.get("accent", "#5ce1e6")))
	_stage_art.set_stage(_boss_portrait(st, true, _stage_art.boss_size()), accent)
	_stage_name.text = str(st.get("name", "")).to_upper()
	var boss: Dictionary = st.get("boss", {})
	var line := "Stage %d  ·  Boss: %s" % [k + 1, str(boss.get("name", "Mother Cell")).capitalize()]
	var tint := accent.lightened(0.3)
	if k < _stages_cleared():  # replaying: what's left to earn here
		var have := Campaign.stars_of(Save.profile, str(st.id))
		var goals := Campaign.goals(data)
		line = "Stage %d  ·  All three stars!" % (k + 1)
		for gi in goals.size():
			if gi >= have.size() or not have[gi]:
				line = "Next star: %s  +%d" % [str(goals[gi].get("short", goals[gi].text)), Campaign.star_gold(data, k)]
				tint = Color("#ffd166")
				break
	_stage_line.text = line
	_stage_line.add_theme_color_override("font_color", tint)
	if _stage_start != null and is_instance_valid(_stage_start):
		UiKit.clear(_stage_start)
		var pool := _campaign_pool()
		if pool.size() > 1 and _stages_cleared() > 0:  # round 3: pick what the run starts with (after a first clear)
			_stage_start.add_child(_start_button(pool))
		_stage_start.visible = _stage_start.get_child_count() > 0


## Everything about the selected stage: its story, what it throws at you, what
## clearing it opens and the three star goals.
func _open_stage_details() -> void:
	if _stage_pop == null or not is_instance_valid(_stage_pop[0]):
		_stage_pop = UiKit.overlay(ui_root, 0.86)
	var col: VBoxContainer = _stage_pop[1]
	UiKit.clear(col)
	var k := _stage_shown
	var st := GameData.stage_def(data, k)
	var accent := GameData.color(str(st.get("accent", "#5ce1e6")))
	var body := UiKit.modal(col, str(st.get("name", "")), accent, 660)
	body.add_child(UiKit.label(str(st.get("desc", "")), 22, Color(pal.text, 0.85)))
	if str(st.get("rule", "")) != "":
		body.add_child(UiKit.label("Rule: %s" % str(st.rule), 21, accent.lightened(0.25)))
	var chips := HFlowContainer.new()
	chips.alignment = FlowContainer.ALIGNMENT_CENTER
	chips.add_theme_constant_override("h_separation", 8)
	chips.add_theme_constant_override("v_separation", 8)
	body.add_child(chips)
	var boss: Dictionary = st.get("boss", {})
	var bcol := GameData.color(str(boss.get("color", "#ff2d55")))
	chips.add_child(UiKit.chip("BOSS: %s" % str(boss.get("name", "MOTHER CELL")), bcol, Color(0.1, 0.06, 0.15) if bcol.get_luminance() > 0.55 else Color.WHITE, 18))  # dark text on a light chip
	if st.get("trait") is Dictionary:
		chips.add_child(UiKit.chip(str(st.trait.get("chip", st.trait.get("name", ""))), Color("#6b2f55"), Color.WHITE, 18))
	var uw := str(st.get("unlock_weapon", ""))
	if uw != "":
		var u := Arsenal.def_of(data.upgrades, uw)
		var got := k < _stages_cleared()
		chips.add_child(UiKit.chip(("UNLOCKED: %s" if got else "CLEAR TO UNLOCK: %s") % str(u.get("name", uw)).to_upper(), Color("#7cff9b") if got else pal.ui_accent, Color(0.1, 0.06, 0.15), 18))
	elif _is_final_stage(k):
		chips.add_child(UiKit.chip("THE FINAL STAGE", pal.ui_accent, Color(0.1, 0.06, 0.15), 18))
	var newshape := _stage_shape(k + 1)
	if not newshape.is_empty() and not Cosmetics.is_unlocked(newshape, Save.profile):
		chips.add_child(UiKit.chip("NEW CELL: %s" % str(newshape.name).to_upper(), Color("#ff7ac8"), Color(0.1, 0.04, 0.1), 18))
	if bool(st.get("relapse", false)):
		chips.add_child(UiKit.chip("x%s GOLD" % str(data.stages.get("relapse", {}).get("gold_mult", 2)).trim_suffix(".0"), pal.ui_accent, Color(0.1, 0.06, 0.15), 18))
	var have := Campaign.stars_of(Save.profile, str(st.id))
	var goals := Campaign.goals(data)
	for gi in goals.size():
		var got: bool = gi < have.size() and have[gi]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var sr := StarRow.make([got], 34.0)
		sr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(sr)
		var l := UiKit.label(str(goals[gi].text), 21, Color("#ffd166") if got else Color.WHITE)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		var pay := UiKit.display(UiKit.label("DONE" if got else "+%d" % Campaign.star_gold(data, k), 21, Color("#7cff9b") if got else pal.ui_accent), 4)
		pay.autowrap_mode = TextServer.AUTOWRAP_OFF
		row.add_child(pay)
		body.add_child(row)
	if k < _stages_cleared():
		body.add_child(UiKit.label("CLEARED  ·  replay it for gold", 20, Color("#7cff9b")))
	var close := UiKit.button("CLOSE", func() -> void: _stage_pop[0].visible = false, 76)
	close.custom_minimum_size.x = 320
	close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.add_child(KeyNav.first(close))
	UiKit.reveal(_stage_pop)


## How many shop upgrades the wallet can buy right now (next tiers).
func _affordable_upgrades() -> int:
	var n := 0
	for md in GameData.shop_items(data, Save.profile):
		var c := Progression.meta_next_cost(md, Save.profile.meta_level(str(md.id)))
		if c > 0 and c <= Save.gold:
			n += 1
	return n


## The cheapest next tier in the gold shop (a big number when all are maxed).
func _cheapest_upgrade() -> int:
	var best := 1 << 30
	for m in data.meta:
		var lv := int(Save.meta_levels.get(m.id, 0))
		if m.has("costs") and lv < m.costs.size():
			best = mini(best, Progression.meta_next_cost(m, lv))
	return best


# ------------------------------------------- desktop menu hub (W2)

## crazygamesv3 W2 (landscape + overhaul only; phones keep the carousel):
## a game-style hub. Left: the title and a list of big buttons (PLAY opens
## Mode Select). Right: the hero cell with your equipped weapons orbiting
## it. Top: daily missions, gold, Genes.
func _build_hub(menu_col: VBoxContainer) -> void:
	# Its own wide box: setting the shared menu column's width here leaked into
	# every screen opened from the hub (the Lab came out stretched).
	var col := VBoxContainer.new()
	col.custom_minimum_size.x = minf(get_viewport().get_visible_rect().size.x - 120.0, 1480.0)
	col.add_theme_constant_override("separation", 6)
	menu_col.add_child(col)
	# Top bar.
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	if _dailies_open():
		top.add_child(_missions_pill())
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(gap)
	if Onboarding.unlocked(data, Save.profile, "lab"):
		top.add_child(_genes_pill())
	top.add_child(_gold_pill())
	col.add_child(top)
	# Body: menu list left, hero right.
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 40)
	col.add_child(body)
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 470
	left.add_theme_constant_override("separation", 10)
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_child(left)
	var title := UiKit.display(UiKit.label(str(bal.title).to_upper(), 92, pal.ui_accent), 14)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	left.add_child(title)
	var tag := UiKit.label(_tagline(), 24, Color(pal.text, 0.7))
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	left.add_child(tag)
	var pad := Control.new()
	pad.custom_minimum_size.y = 14
	left.add_child(pad)
	var m := _current_mode()
	var sub := str(m.get("name", ""))
	if Onboarding.unlocked(data, Save.profile, "virulence"):
		sub += "  ·  %s %d" % [str(data.difficulty.name), Save.profile.virulence_selected(str(m.id))]
	var play := _hub_button(str(m.get("icon", "mode_classic")), Color("#3a2a00"), "PLAY", _hub_play, "primary", sub)
	left.add_child(KeyNav.first(play))
	var teaser := _next_teaser()
	if teaser != null:
		left.add_child(teaser)
	if Onboarding.visible(data, Save.profile, "arsenal"):  # WF: locked tiles hidden in the first session
		var at := _hub_gated("arsenal", "bolt", Color("#9be7ff"), "ARSENAL", _show_arsenal)
		var toy := Arsenal.next_toy(data.upgrades, Save.profile)
		if toy != "" and Onboarding.unlocked(data, Save.profile, "arsenal") and not Onboarding.is_new(Save.profile, "arsenal") \
				and Arsenal.status(data.upgrades, Save.profile, toy) == "buyable" and Save.gold >= Arsenal.price(data.upgrades, toy):
			_badge(at, "BUY")
		left.add_child(at)
	for g in [["shop", "gold", pal.ui_accent, "UPGRADES", _show_shop], ["lab", "lab", LabScreen.GENE, "LAB", _show_lab],
			["style", "style", Color("#ff7ac8"), "STYLE", _show_style]]:
		if Onboarding.visible(data, Save.profile, str(g[0])):
			left.add_child(_shop_nudge(_hub_gated(g[0], g[1], g[2], g[3], g[4]), str(g[0])))
	if Onboarding.prologue_done(Save.profile) and Onboarding.unlocked(data, Save.profile, "handbook"):  # W5: the tips wiki
		var hb := _hub_button("handbook", HANDBOOK_COL, "HANDBOOK", _show_handbook)
		_handbook_badge(hb)
		left.add_child(hb)
	if Onboarding.unlocked(data, Save.profile, "profile"):
		left.add_child(_hub_button("trophy", pal.ui_accent, "TROPHIES" if overhaul else "PROFILE", _show_trophies if overhaul else _show_profile))
	left.add_child(_hub_button("settings", pal.player_nucleus, "SETTINGS", _show_settings))
	var build := UiKit.label(_build_label(), 15, Color(pal.text, 0.3))
	build.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	build.mouse_filter = Control.MOUSE_FILTER_STOP
	build.gui_input.connect(_on_build_label_input)
	left.add_child(build)
	# The hero's slot: MenuBackground draws the cell where this sits.
	var hero := Control.new()
	hero.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hero.custom_minimum_size.y = 720
	hero.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu_hero = hero
	body.add_child(hero)
	_menu_bg.hero_scale = 2.1
	var cols := []
	for wid in Arsenal.deck(data.upgrades, Save.profile, str(bal.start_weapon), int(bal.upgrades.max_weapons)):
		cols.append(IconArt.color_for(Arsenal.def_of(data.upgrades, wid)))
	_menu_bg.deck_colors = cols


## A big hub row: icon, label (and an optional small line under it). Hover
## slides the content right with a soft tick.
func _hub_button(icon_key: String, accent: Color, text: String, on_press: Callable, kind: String = "secondary", sub: String = "", face: Color = Color(0, 0, 0, 0)) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 118 if sub != "" else 64)  # 64 (was 72): HANDBOOK fits (W5)
	UiKit.style_button(b, kind, 0, face)
	UiKit.press_feedback(b)
	b.set_meta("nav_id", "hub_" + text.to_lower())
	b.pressed.connect(func() -> void:
		Sfx.play("click", 0.0)
		on_press.call())
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 22.0
	h.offset_bottom = -6.0  # above the 3D edge
	h.add_theme_constant_override("separation", 18)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	var ic := UpgradeIcon.make(icon_key, accent, 56 if sub != "" else 44)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(ic)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	var primary := kind == "primary"
	var l := UiKit.display(UiKit.label(text, 52 if primary else 34, Color("#2a1a00") if primary else Color.WHITE), 0 if primary else 7)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(l)
	if sub != "":
		var sl := UiKit.label(sub, 20, Color(0.16, 0.1, 0.0, 0.8) if primary else Color(1, 1, 1, 0.6))
		sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		sl.autowrap_mode = TextServer.AUTOWRAP_OFF  # in an HBox it has no width of its own: wrapping broke every word
		sl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(sl)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.mouse_entered.connect(func() -> void:
		if b.disabled:
			return
		Sfx.play("click", 0.0, 1.8)
		h.create_tween().tween_property(h, "offset_left", 36.0, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT))
	b.mouse_exited.connect(func() -> void:
		h.create_tween().tween_property(h, "offset_left", 22.0, 0.14).set_trans(Tween.TRANS_SINE))
	b.set_meta("_hover_fb", true)  # the slide replaces the generic grow
	return b


## A hub row that unlocks with play (locked: dim + lock, says why on press).
func _hub_gated(id: String, icon_key: String, accent: Color, text: String, on_press: Callable) -> Button:
	if not Onboarding.unlocked(data, Save.profile, id):
		var why := Onboarding.unlock_text(data, Save.profile, id)
		var b := _hub_button("lock", Color(0.6, 0.55, 0.75), text, func() -> void:
			Sfx.play("deny", 0.0)
			_menu_toast(why))
		b.modulate = Color(1, 1, 1, 0.5)
		return b
	var t := _hub_button(icon_key, accent, text, func() -> void:
		Onboarding.mark_opened(Save.profile, id)
		Save.write()
		on_press.call())
	if Onboarding.is_new(Save.profile, id):
		_badge(t, "NEW")
	return t


func _genes_pill() -> Control:
	var pill := PanelContainer.new()
	var sb := UiKit._box(Color(0.04, 0.1, 0.08, 0.9), 26, 14)
	sb.set_border_width_all(2)
	sb.border_color = Color(LabScreen.GENE, 0.7)
	pill.add_theme_stylebox_override("panel", sb)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.add_child(UpgradeIcon.make("gene", LabScreen.GENE, 36))
	var amount := UiKit.display(UiKit.label(str(Save.profile.genes), 28, LabScreen.GENE))
	amount.autowrap_mode = TextServer.AUTOWRAP_OFF
	h.add_child(amount)
	pill.add_child(h)
	return pill


## PLAY on the hub: every mode side by side + Virulence levels (ModeSelect).
func _show_mode_select() -> void:
	_menu_page = "modes"
	_menu_bg.show_hero = false
	var col: VBoxContainer = _menu[1]
	UiKit.clear(col)
	var ms := ModeSelect.new()
	var chosen := str(_current_mode().id)
	ms.setup(data, pal, _carousel(), chosen, _show_menu, func(id: String) -> void:
		Sfx.play("click", 0.0)
		if id == "prologue":
			_start_run(true)
		elif Onboarding.unlocked(data, Save.profile, id):
			Save.mode = id
			_start_run())
	col.add_child(ms)
	UiKit.screen_in(ms, "mode_select")


## Carousel pages: the modes in the order they unlock, then Patient Zero
## (once it's been played).
func _carousel() -> Array:
	var out := []
	for u in data.onboarding.get("unlocks", []):
		if u.kind == "mode":
			out.append(str(u.id))
	for m in data.modes:
		if not out.has(m.id):
			out.append(str(m.id))
	out = out.filter(func(id: String) -> bool: return Onboarding.visible(data, Save.profile, id))  # WF: only the next locked mode
	if Onboarding.prologue_done(Save.profile) and not Onboarding.first_session(data, Save.profile):
		out.append("prologue")
	return out


## WF: the hub's PLAY goes straight into the run while only one mode is
## open (a new player's first runs); Mode Select once there is a choice.
func _hub_play() -> void:
	var open := _open_modes()
	if open.size() == 1 and Onboarding.first_session(data, Save.profile):
		Sfx.play("click", 0.0)
		Save.mode = str(open[0])
		_start_run()
	else:
		_show_mode_select()


## WF: a new player's UPGRADES button says BUY while the cheapest upgrade
## is affordable (first session and a few runs after), so the loop "play,
## buy, play again" is obvious. Returns the button.
func _shop_nudge(b: Button, id: String) -> Button:
	if id != "shop" or not Onboarding.first_session(data, Save.profile, 3) or Onboarding.is_new(Save.profile, "shop") \
			or not Onboarding.unlocked(data, Save.profile, "shop"):
		return b
	var cheapest := 1 << 30
	for md in GameData.shop_items(data, Save.profile):
		var c := Progression.meta_next_cost(md, Save.profile.meta_level(str(md.id)))
		if c > 0:
			cheapest = mini(cheapest, c)
	if Save.gold >= cheapest:
		_badge(b, "BUY")
	return b


## Daily missions show on the menu (after the prologue; overhaul: after
## the `dailies` unlock, WF).
func _dailies_open() -> bool:
	if stages_build:
		return _feature_open("dailies")
	return Onboarding.prologue_done(Save.profile) and Onboarding.unlocked(data, Save.profile, "dailies")


## WF: one line on the menu naming what opens next ("NEXT: Arsenal in 2
## runs"), while anything run-based is still locked (overhaul only).
func _next_teaser() -> Control:
	if not overhaul or not bool(data.onboarding.get("hide_locked", false)) or not Onboarding.prologue_done(Save.profile):
		return null
	var batch := Onboarding.next_batch(data, Save.profile)
	if batch.is_empty():
		return null
	var u: Dictionary = batch[0]
	var names := []
	for b in batch.slice(0, 2):
		names.append(GameData.text(bal, str(b.name)))
	var what := ", ".join(names) + (" + %d more" % (batch.size() - 2) if batch.size() > 2 else "")
	var left := maxi(int(u.runs) - int(Save.profile.stats.runs), 1)
	var when := "AFTER THIS RUN" if left == 1 else "IN %d RUNS" % left
	var l := UiKit.label("%s:  %s" % [when, what], 22, Color(pal.text, 0.75))
	l.add_theme_font_override("font", UiKit.display_font())
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if landscape else HORIZONTAL_ALIGNMENT_CENTER
	l.tooltip_text = str(u.get("desc", ""))
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	return l


func _mode_def(id: String) -> Dictionary:
	for m in data.modes:
		if m.id == id:
			return m
	return {}


## Swipe / arrow: the next page. Picking an unlocked mode makes it the one
## PLAY starts (and clears its NEW badge).
func _step_mode(d: int) -> void:
	var ids := _carousel()
	var i := ids.find(_browse)
	_browse = str(ids[posmod(i + d, ids.size())])
	if _browse != "prologue" and Onboarding.unlocked(data, Save.profile, _browse):
		Save.mode = _browse
		Onboarding.mark_opened(Save.profile, _browse)
		Save.write()
	Sfx.play("click", 0.0, 1.0 + 0.05 * d)
	_build_mode_panel(d)


## The one big mode card (icon, name, line, record or lock), the Virulence
## pill under it, the page dots, and PLAY's state. `dir` slides it in from
## that side (0 = no animation).
func _build_mode_panel(dir: int) -> void:
	UiKit.clear(_mode_box)
	var id := _browse
	var prologue := id == "prologue"
	var m := _mode_def(id)
	var open := prologue or Onboarding.unlocked(data, Save.profile, id)
	var pc: Dictionary = data.onboarding.prologue
	var accent: Color = Color("#ff7ac8") if prologue else GameData.color(m.get("color", "#ffd166"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.add_child(_arrow_button("<", func() -> void: _step_mode(-1)))
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size = Vector2(0, 200)
	var sb := UiKit.card(Color("#2c2052") if open else Color("#1f1738"), Color(accent, 0.9) if open else Color(1, 1, 1, 0.1), 28, 20)
	sb.set_border_width_all(3)
	card.add_theme_stylebox_override("panel", sb)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.gui_input.connect(_on_card_input)
	card.set_meta("nav_press", _open_mode_picker)  # keyboard: Enter opens the list, left/right flip modes
	card.set_meta("nav_lr", _step_mode)
	card.set_meta("nav_id", "mode_card")
	if UiKit.hover:
		UiKit.hover_feedback(card)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 18)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(h)
	var ic := UpgradeIcon.make("trophy" if prologue else (str(m.get("icon", "")) if open else "lock"), accent if open else Color(0.55, 0.5, 0.7), 112)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(ic)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 4)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 10)
	name_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var nm := UiKit.display(UiKit.label(str(pc.get("name", "Patient Zero")).to_upper() if prologue else str(m.name).to_upper(), 40, Color.WHITE if open else Color(1, 1, 1, 0.5)), 8)
	nm.autowrap_mode = TextServer.AUTOWRAP_OFF
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_row.add_child(nm)
	if not prologue and Onboarding.is_new(Save.profile, id):
		var nb := UiKit.chip("NEW", Color("#ff5a7a"), Color.WHITE, 15)
		nb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		name_row.add_child(nb)
	v.add_child(name_row)
	var line := "Replay the intro. Beat your score for a medal." if prologue else str(m.get("desc", ""))
	var dl := UiKit.label(line, 19, Color(1, 1, 1, 0.75 if open else 0.45))
	dl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	dl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(dl)
	var sub := ""
	var sub_c := accent
	if prologue:
		var best := int(Save.profile.record("prologue").get("best_score", 0))
		var medal := Onboarding.medal(pc, best)
		sub = "%s medal  ·  best %d" % [str(medal.name), best] if not medal.is_empty() else "Best %d  ·  no medal yet" % best
		if not medal.is_empty():
			sub_c = GameData.color(medal.color)
	elif not open:
		sub = Onboarding.unlock_text(data, Save.profile, id)
		sub_c = Color("#ff9a9a")
	else:
		var rec := Save.profile.record(id)
		if int(rec.get("runs", 0)) == 0:
			sub = "Not played yet"
		else:
			sub = "Best %s" % UiKit.fmt_time(float(rec.get("best_time", 0.0)))
			if rec.has(m.get("special", "")) and int(rec[m.special]) > 0:
				sub = str(m.special_label) % int(rec[m.special])
			var cleared := Save.profile.virulence_cleared(id)
			if cleared > 0:
				sub += "  ·  V%d cleared" % cleared
	var sl := UiKit.label(sub, 18, sub_c)
	sl.add_theme_font_override("font", UiKit.display_font())
	sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	sl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(sl)
	row.add_child(card)
	row.add_child(_arrow_button(">", func() -> void: _step_mode(1)))
	_mode_box.add_child(row)
	if open and not prologue and Onboarding.unlocked(data, Save.profile, "virulence"):
		_mode_box.add_child(_virulence_pill(id))
	_mode_box.add_child(_page_dots())
	_refresh_play()
	if dir != 0:
		card.modulate.a = 0.0
		card.resized.connect(func() -> void: card.pivot_offset = card.size / 2.0, CONNECT_ONE_SHOT)
		card.scale = Vector2(0.94, 0.94)
		var tw := card.create_tween().set_parallel()
		tw.tween_property(card, "modulate:a", 1.0, 0.16)
		tw.tween_property(card, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Swipe the card left/right to change mode.
func _on_card_input(ev: InputEvent) -> void:
	if ev is InputEventScreenTouch or (ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT):
		if ev.pressed:
			_swipe_from = ev.position.x
		elif _swipe_from > -9000.0:
			var dx: float = ev.position.x - _swipe_from
			_swipe_from = -9999.0
			if absf(dx) > 60.0:
				_step_mode(-1 if dx > 0.0 else 1)
			elif absf(dx) < 14.0:
				_open_mode_picker()  # a tap (not a swipe) opens the full list


## Tap the mode card: a clean list of every mode (and Patient Zero) to
## pick from, locked ones dim with what opens them. Picking closes it and
## shows that mode on the card.
func _open_mode_picker() -> void:
	if _mode_pick == null or not is_instance_valid(_mode_pick[0]):
		_mode_pick = UiKit.overlay(ui_root, 0.86)
	var col: VBoxContainer = _mode_pick[1]
	UiKit.clear(col)
	col.add_theme_constant_override("separation", 14)
	col.custom_minimum_size = Vector2(640, 0)
	col.add_child(UiKit.display(UiKit.label("GAME MODE", 54, pal.ui_accent), 10))
	var k := 0
	for id in _carousel():
		var r := _mode_row(str(id))
		col.add_child(r)
		k += 1
	col.add_child(_text_button("Close", func() -> void: _mode_pick[0].visible = false))
	Sfx.play("click", 0.0)
	UiKit.reveal(_mode_pick)


func _mode_row(id: String) -> Button:
	var prologue := id == "prologue"
	var m := _mode_def(id)
	var open := prologue or Onboarding.unlocked(data, Save.profile, id)
	var chosen := id == _browse
	var accent: Color = Color("#ff7ac8") if prologue else GameData.color(m.get("color", "#ffd166"))
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 128)
	b.focus_mode = Control.FOCUS_NONE
	var sb := UiKit.card(Color("#33265f") if chosen else (Color("#2a1f4a") if open else Color("#1d1636")), accent if chosen else (Color(accent, 0.35) if open else Color(1, 1, 1, 0.08)), 24, 16)
	sb.set_border_width_all(4 if chosen else 2)
	var sbp := sb.duplicate()
	sbp.bg_color = sb.bg_color.lightened(0.08)
	for st in ["normal", "hover", "focus"]:
		b.add_theme_stylebox_override(st, sb)
	b.add_theme_stylebox_override("pressed", sbp)
	UiKit.press_feedback(b)
	b.pressed.connect(func() -> void:
		if not open:
			Sfx.play("deny", 0.0)
			return
		_mode_pick[0].visible = false
		var ids := _carousel()
		var d := signi(ids.find(id) - ids.find(_browse))
		_browse = id
		if not prologue:
			Save.mode = id
			Onboarding.mark_opened(Save.profile, id)
			Save.write()
		Sfx.play("upgrade", 0.0)
		_build_mode_panel(d if d != 0 else 1))
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 18.0
	h.offset_right = -18.0
	h.add_theme_constant_override("separation", 16)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	var ic := UpgradeIcon.make("trophy" if prologue else (str(m.get("icon", "")) if open else "lock"), accent if open else Color(0.55, 0.5, 0.7), 84)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(ic)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	var nm := UiKit.display(UiKit.label(str(data.onboarding.prologue.get("name", "Patient Zero")).to_upper() if prologue else str(m.name).to_upper(), 32, Color.WHITE if open else Color(1, 1, 1, 0.45)), 7)
	nm.autowrap_mode = TextServer.AUTOWRAP_OFF
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(nm)
	var line := "Replay the intro for a medal" if prologue else str(m.get("desc", ""))
	if not open:
		line = Onboarding.unlock_text(data, Save.profile, id)
	var dl := UiKit.label(line, 18, Color("#ff9a9a") if not open else Color(1, 1, 1, 0.7))
	dl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	dl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(dl)
	if chosen:
		var tick := UiKit.chip("SELECTED", accent, Color(0.1, 0.06, 0.15), 15)
		tick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(tick)
	return b


## Virulence for the shown mode as one compact pill: < VIRULENCE 3 > and a
## single line of what it adds. Stepping only rebuilds this panel.
func _virulence_pill(mode_id: String) -> Control:
	var prof := Save.profile
	var sel := prof.virulence_selected(mode_id)
	var top := prof.virulence_unlocked(mode_id)
	var accent: Color = Color("#ff5a7a") if sel > 1 else pal.ui_accent
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 14)
	var step := func(dl: int) -> void:
		prof.set_virulence(mode_id, sel + dl)
		Save.write()
		Sfx.play("click", 0.0, 1.0 + 0.04 * (sel + dl))
		_build_mode_panel(0)
	var left := _arrow_button("-", step.bind(-1), 70)
	left.disabled = sel <= 1
	h.add_child(left)
	var lab := UiKit.display(UiKit.label("%s %d" % [str(data.difficulty.name).to_upper(), sel], 30, accent), 8)
	lab.autowrap_mode = TextServer.AUTOWRAP_OFF
	lab.custom_minimum_size = Vector2(250, 0)
	h.add_child(lab)
	var right := _arrow_button("+", step.bind(1), 70)
	right.disabled = sel >= top
	h.add_child(right)
	box.add_child(h)
	var info := "Standard game"
	if sel > 1:
		var lv: Dictionary = data.difficulty.levels[sel - 1]
		var base_dd: Dictionary = GameData.apply_mode(data, mode_id).balance.get("difficulty", {})
		var dd: Dictionary = GameData.apply_virulence(GameData.apply_mode(data, mode_id), sel).balance.difficulty
		info = "%s  ·  germs x%.1f HP  ·  +%d%% gold" % [str(lv.name), float(dd.enemy_hp_mult) / float(base_dd.get("enemy_hp_mult", 1.0)), roundi((float(dd.gold_mult) - 1.0) * 100.0)]
		info += ModeSelect.curveball_text(data, mode_id, sel)
	if sel == top and top < Profile.MAX_VIRULENCE and prof.virulence_cleared(mode_id) < top:
		info += "  ·  win to unlock %d" % (top + 1)
	var il := UiKit.label(info, 17, Color(pal.text, 0.6))
	il.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART  # W6: the curveball line can be long
	il.custom_minimum_size = Vector2(520, 0)
	box.add_child(il)
	return box


## One dot per carousel page (the shown one wide and bright, locked dim).
func _page_dots() -> Control:
	var ids := _carousel()
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 10)
	for id in ids:
		var on: bool = id == _browse
		var open: bool = id == "prologue" or Onboarding.unlocked(data, Save.profile, id)
		var d := Panel.new()
		d.custom_minimum_size = Vector2(28 if on else 10, 10)
		d.mouse_filter = Control.MOUSE_FILTER_IGNORE
		d.add_theme_stylebox_override("panel", UiKit._box(Color(1, 1, 1, 0.95 if on else (0.4 if open else 0.15)), 5, 0))
		h.add_child(d)
	return h


## PLAY follows the shown page: start that mode, Patient Zero, or show
## what unlocks a locked one.
func _refresh_play() -> void:
	var open := _browse == "prologue" or Onboarding.unlocked(data, Save.profile, _browse)
	_play_btn.text = "PLAY" if open else "LOCKED"
	_play_btn.disabled = not open
	UiKit.style_button(_play_btn, "primary" if open else "secondary", 60)


func _on_play() -> void:
	Sfx.play("click", 0.0)
	if _browse == "prologue":
		_start_run(true)
	elif Onboarding.unlocked(data, Save.profile, _browse):
		Save.mode = _browse
		_start_run()


func _arrow_button(text: String, on_press: Callable, height: float = 200.0) -> Button:
	var b := UiKit.button(text, on_press, height, "secondary")
	b.custom_minimum_size = Vector2(60 if height > 100.0 else 76, height)
	b.add_theme_font_size_override("font_size", UiKit.fs(36))
	return b


## Small round icon button (the menu's settings gear).
func _icon_button(icon_key: String, accent: Color, on_press: Callable) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(76, 76)
	UiKit.style_button(b, "secondary")
	UiKit.press_feedback(b)
	b.pressed.connect(func() -> void:
		Sfx.play("click", 0.0)
		on_press.call())
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cc.offset_bottom = -6.0  # sit above the 3D edge
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ic := UpgradeIcon.make(icon_key, accent, 48)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cc.add_child(ic)
	b.add_child(cc)
	return b


## A phone's corner button: the icon with its name under it.
func _named_button(icon_key: String, accent: Color, text: String, on_press: Callable) -> Button:
	var b := _icon_button(icon_key, accent, on_press)
	b.custom_minimum_size = Vector2(112, 96)
	var cc: CenterContainer = b.get_child(b.get_child_count() - 1)
	var ic: Control = cc.get_child(0)
	cc.remove_child(ic)
	ic.custom_minimum_size = Vector2(46, 46)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -4)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cc.add_child(v)
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(ic)
	var l := UiKit.display(UiKit.label(text, 17, Color.WHITE), 5)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(l)
	return b


## A corner button with its name beside the icon (desktop).
func _corner_button(icon_key: String, accent: Color, text: String, on_press: Callable) -> Button:
	var b := _icon_button(icon_key, accent, on_press)
	if text == "":
		return b
	b.custom_minimum_size = Vector2(76 + 24 + text.length() * 17, 70)
	var cc: CenterContainer = b.get_child(b.get_child_count() - 1)
	var ic: Control = cc.get_child(0)
	cc.remove_child(ic)
	ic.custom_minimum_size = Vector2(40, 40)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cc.add_child(h)
	h.add_child(ic)
	var l := UiKit.display(UiKit.label(text, 24, Color.WHITE), 6)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(l)
	return b


## New unlocks (Onboarding.pending_announcements): no popup, just a banner
## over the hero area ("NEW MODE: Infection") that fades by itself, and a
## NEW badge on the card or tile until it's opened.
func _announce_next() -> void:
	var todo := Onboarding.pending_announcements(data, Save.profile)
	if todo.is_empty():
		return
	var names := []
	var mode_new := false
	for u in todo:
		Onboarding.mark_announced(Save.profile, str(u.id))
		names.append(str(u.name))
		mode_new = mode_new or u.kind == "mode"
		Analytics.event("unlock_shown", {"id": u.id})
	Save.write()
	var line := ("NEW MODE: " if mode_new and todo.size() == 1 else "UNLOCKED: ") + ", ".join(names)
	if todo.size() == 1:
		line += "\n" + str(todo[0].desc)
	Sfx.play("upgrade", 0.0)
	Sfx.vibrate(40)
	_show_menu()  # redraw with the NEW badges
	_menu_toast(line, 4.0, Color("#7cff9b"))


## A menu tile that unlocks with play (shop, Lab, Style): locked = dim with
## the requirement; just unlocked = a NEW badge until it's opened once.
func _gated_tile(id: String, icon_key: String, accent: Color, text: String, on_press: Callable) -> Button:
	if not Onboarding.unlocked(data, Save.profile, id):
		var why := Onboarding.unlock_text(data, Save.profile, id)
		var b := _tile_button("lock", Color(0.6, 0.55, 0.75), text, func() -> void:
			Sfx.play("deny", 0.0)
			_menu_toast(why))
		b.modulate = Color(1, 1, 1, 0.55)
		return b
	var t := _tile_button(icon_key, accent, text, func() -> void:
		Onboarding.mark_opened(Save.profile, id)
		Save.write()
		on_press.call())
	if Onboarding.is_new(Save.profile, id):
		_badge(t, "NEW")
	return t


## CrazyGames SDK cloud save arrived (Portal, once, a few frames after start):
## merge it with the local save (Profile.merge keeps the most of everything),
## write, and redraw the menu if it is showing. Never during a run: the merge
## then waits for the next menu.
func _on_cloud_profile(cloud: Profile) -> void:
	if cloud == null:
		return
	_cloud_wait = cloud
	if screen == "menu" and _menu is Array and _menu.size() > 0 and _menu[0].visible:
		_show_menu()  # merges it


func _merge_cloud() -> void:
	if _cloud_wait == null:
		return
	Save.profile = Profile.merge(Save.profile, _cloud_wait, data.lab)
	_cloud_wait = null
	Portal.cloud_merged()  # from here on saves may replace the cloud copy
	Save.write()
	Analytics.event("cloud_merged", {"runs": int(Save.profile.stats.runs)})


## A pulsing chip on a menu tile's top-right corner (NEW, BUY).
func _badge(t: Control, text: String) -> void:
	var badge: Control
	if text == "NEW" and stages_build:  # a red dot: three "NEW" words shouted over the labels
		var dot := PanelContainer.new()
		var sb := UiKit._box(Color("#ff4d6d"), 11, 0)
		sb.set_border_width_all(3)
		sb.border_color = Color("#140a24")
		dot.add_theme_stylebox_override("panel", sb)
		dot.custom_minimum_size = Vector2(22, 22)
		badge = dot
	else:
		badge = UiKit.chip(text, Color("#ff5a7a"), Color.WHITE, 15)
	badge.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	badge.grow_horizontal = Control.GROW_DIRECTION_BEGIN  # grows leftward from the button's corner (critic rounds 5-6: it ran off a phone's edge)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.add_child(badge)
	badge.offset_right = -6.0
	badge.offset_left = -6.0
	badge.offset_top = -10.0
	var tw := badge.create_tween().set_loops()  # brighter and back (a fade read as disabled)
	tw.tween_property(badge, "modulate", Color(1.3, 1.3, 1.3), 0.5)
	tw.tween_property(badge, "modulate", Color.WHITE, 0.5)


func _menu_toast(text: String, life: float = 1.8, border: Color = Color(0, 0, 0, 0)) -> void:
	if text == "":
		return
	# A just-rebuilt menu needs a few layout passes before the hero spacer
	# has its real position (containers sort deferred).
	for k in 6:
		await get_tree().process_frame
		if is_instance_valid(_menu_hero) and _menu_hero.global_position.y > 120.0:
			break
	if screen != "menu":
		return
	if is_instance_valid(_menu_toast_node):
		_menu_toast_node.queue_free()  # one at a time: a new tap replaces it
	# Full-width banner above the bottom tiles (anchored to the screen, so it
	# can never sit off an edge), wrapping if the text is long.
	var p := UiKit.panel(Color(0.08, 0.05, 0.14, 0.94), border if border.a > 0.0 else Color(pal.ui_accent, 0.7), 20, 14)
	# Over the top of the hero cell's space (between the tagline and the mode
	# cards), wherever the menu sits on this screen: never covers a button.
	var y := 260.0
	if is_instance_valid(_menu_hero):
		y = _menu_hero.global_position.y + 8.0
	p.set_anchors_preset(Control.PRESET_TOP_WIDE)
	p.offset_left = 50.0
	p.offset_right = -50.0
	p.offset_top = y
	p.offset_bottom = y + (110.0 if text.contains("\n") else 70.0)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := UiKit.label(text, 26, Color.WHITE)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(l)
	_menu[0].add_child(p)
	_menu_toast_node = p
	var tw := p.create_tween()
	tw.tween_interval(life)
	tw.tween_property(p, "modulate:a", 0.0, 0.4)
	tw.tween_callback(p.queue_free)


## A small optional "watch an ad for gold" chip beside the gold counter:
## only when an ad is ready, after the first runs, a few times a day
## (balance.ads.menu_gold). Never pops up or nags.
func _menu_ad_chip(gold_pill: Control) -> Control:
	var cfg: Dictionary = bal.ads.get("menu_gold", {})
	var today := Time.get_date_string_from_system()
	var per_day := int(cfg.get("per_day", 0))
	if per_day <= 0 or not Onboarding.ads_allowed(data, Save.profile) or not Ads.is_rewarded_available():
		return null
	if Save.profile.menu_ads_left(today, per_day) <= 0:
		return null
	var amount := int(cfg.get("amount", 50))
	var b := Button.new()
	b.text = "+%d" % amount
	b.custom_minimum_size = Vector2(0, 58)
	b.focus_mode = Control.FOCUS_NONE
	UiKit.style_button(b, "secondary", 22)
	UiKit.press_feedback(b)
	b.icon = _play_icon()
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(func() -> void:
		Sfx.play("click", 0.0)
		Ads.show_rewarded("menu_gold", func(ok: bool) -> void:
			if not ok or not is_instance_valid(b):
				return
			var paid := Save.profile.claim_menu_ad(Time.get_date_string_from_system(), per_day, amount, Save.now())
			if paid <= 0:
				return
			Save.write()
			Sfx.play("upgrade", 0.0)
			Analytics.event("menu_ad_gold", {"gold": paid})
			for l in gold_pill.find_children("*", "Label", true, false):
				l.text = str(Save.gold)
			if Save.profile.menu_ads_left(Time.get_date_string_from_system(), per_day) <= 0:
				b.queue_free()))
	return b


## A small white "play" triangle (the ad chip's icon).
func _play_icon() -> Texture2D:
	var img := Image.create(24, 24, false, Image.FORMAT_RGBA8)
	for y in 24:
		for x in 24:
			var inside := x >= 6 and x <= 20 and absf(y - 11.5) <= (x - 6) * 0.0 + (20 - x) * 0.62
			img.set_pixel(x, y, Color(1, 1, 1, 1) if inside else Color(0, 0, 0, 0))
	return ImageTexture.create_from_image(img)


func _gold_pill(shown: int = -1) -> Control:
	var pill := PanelContainer.new()
	var sb := UiKit._box(Color(0.08, 0.05, 0.14, 0.85), 26, 14)
	sb.set_border_width_all(2)
	sb.border_color = Color(pal.ui_accent, 0.7)
	pill.add_theme_stylebox_override("panel", sb)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.add_child(UpgradeIcon.make("gold", pal.ui_accent, 36))
	var start := Save.gold if shown >= 0 or _menu_gold_seen < 0 or not overhaul else _menu_gold_seen
	var amount := UiKit.display(UiKit.label(str(start if shown < 0 else shown), 28, pal.ui_accent))
	amount.autowrap_mode = TextServer.AUTOWRAP_OFF
	h.add_child(amount)
	pill.add_child(h)
	if shown < 0:
		if start != Save.gold:  # W7: gold spent or earned since the menu last showed it counts to the new total
			amount.ready.connect(func() -> void: UiKit.roll_to(amount, Save.gold, false, 0.6), CONNECT_ONE_SHOT)
		_menu_gold_seen = Save.gold
	return pill


## Up to two goals for the results screen, most useful first: the next
## unlock, a shop upgrade you can (almost) afford, a daily mission you're
## close to, or the time to beat.
func _next_goals(won: bool) -> Array:
	var out := []
	# 0. Overhaul: the next weapon to buy in ARSENAL (the first toy comes after 2 runs).
	if overhaul and not stages_build and Onboarding.unlocked(data, Save.profile, "arsenal"):
		var toy := Arsenal.next_toy(data.upgrades, Save.profile)
		if toy != "":
			var tname := str(Arsenal.def_of(data.upgrades, toy).name)
			var cost := Arsenal.price(data.upgrades, toy)
			var pr := Arsenal.progress(data.upgrades, Save.profile, toy)
			if Arsenal.status(data.upgrades, Save.profile, toy) == "locked":
				out.append("%s to unlock %s (%d / %d)" % [str(Arsenal.def_of(data.upgrades, toy).arsenal.get("text", "")), tname, pr[0], pr[1]])
			elif Save.gold >= cost:
				out.append("NEW WEAPON: buy %s in ARSENAL (%d gold)" % [tname, cost])
			else:
				out.append("%d more gold for %s (ARSENAL)" % [cost - Save.gold, tname])
	# 1. The next locked mode or menu tile (WF: the one that opens soonest).
	var soon := Onboarding.next_unlock(data, Save.profile) if bool(data.onboarding.get("hide_locked", false)) else {}
	for u in ([soon] if not soon.is_empty() else data.onboarding.get("unlocks", [])):
		var id := str(u.id)
		if not Onboarding.unlocked(data, Save.profile, id):
			var how := Onboarding.unlock_text(data, Save.profile, id, true)
			if how != "":
				out.append("%s to unlock %s" % [how.left(1).to_upper() + how.substr(1), str(u.name)])
			break
	# 2. The cheapest shop upgrade not maxed.
	if Onboarding.unlocked(data, Save.profile, "shop"):
		var best: Dictionary = {}
		var best_cost := 1 << 30
		for md in GameData.shop_items(data, Save.profile):
			var c := Progression.meta_next_cost(md, Save.profile.meta_level(str(md.id)))
			if c > 0 and c < best_cost:
				best_cost = c
				best = md
		if not best.is_empty():
			if Save.gold >= best_cost:
				out.append("You can buy %s now (%d gold)" % [str(best.name), best_cost])
			else:
				out.append("%d more gold for %s" % [best_cost - Save.gold, str(best.name)])
	# 3. The daily mission closest to done.
	if out.size() < 2 and _dailies_open():
		var st := _missions_today()
		var near := ""
		var near_k := -1.0
		for id in st.ids:
			if Missions.is_done(st, str(id)):
				continue
			var mdef := Missions.find(_missions_cfg(), str(id))
			if mdef.is_empty() or str(mdef.get("agg", "sum")) != "sum":
				continue
			var k := float(Missions.progress(st, mdef)) / maxf(float(mdef.n), 1.0)
			if k > near_k:
				near_k = k
				near = "Daily: %s (%d / %d)" % [Missions.title(st, _missions_cfg(), str(id)), Missions.progress(st, mdef), int(mdef.n)]
		if near != "":
			out.append(near)
	# 4. The time to beat in this mode.
	if out.size() < 2 and not won and not world.def_on:
		var bt := float(Save.profile.record(str(_current_mode().id)).get("best_time", 0.0))
		if bt > world.time + 1.0:
			out.append("Your best here: %s. Beat it!" % UiKit.fmt_time(bt))
	return out.slice(0, 2)


# ------------------------------------------------------- daily missions

func _today() -> String:
	return Time.get_date_string_from_system()


## Modes this player has open (daily missions skip ones for locked modes).
func _open_modes() -> Array:
	var out := []
	for md in data.modes:
		if Onboarding.unlocked(data, Save.profile, str(md.id)):
			out.append(str(md.id))
	return out


func _missions_today() -> Dictionary:
	return Missions.today(Save.profile, _missions_cfg(), _today(), _mission_modes(), _missions_ctx())


## WD D2: overhaul builds use the grouped dailies (missions.daily).
func _missions_cfg() -> Dictionary:
	if stages_build and data.missions.has("daily_campaign"):
		return data.missions.daily_campaign
	return data.missions.daily if overhaul and data.missions.has("daily") else data.missions


## Modes a daily may ask for (the campaign: only the side modes you've opened).
func _mission_modes() -> Array:
	return _side_modes_open() if stages_build else _open_modes()


## What the grouped dailies roll from: owned weapons, names, the highest
## Virulence unlocked anywhere, the cosmetics catalogue.
func _missions_ctx() -> Dictionary:
	var weapons := []
	var wnames := {}
	for u in Arsenal.weapons(data.upgrades):
		wnames[str(u.id)] = GameData.text(bal, str(u.name))
		if Arsenal.owns(data.upgrades, Save.profile, str(u.id)) or (stages_build and _campaign_pool().has(str(u.id))):
			weapons.append(str(u.id))
	var mnames := {}
	var vir := 1
	for md in data.modes:
		mnames[str(md.id)] = GameData.text(bal, str(md.name))
		vir = maxi(vir, Save.profile.virulence_cleared(str(md.id)) + 1)
	return {"weapons": weapons, "weapon_names": wnames, "mode_names": mnames, "virulence": mini(vir, Profile.MAX_VIRULENCE), "cosmetics": data.cosmetics,
		"new_player": Onboarding.first_session(data, Save.profile, 1) or (stages_build and int(Save.profile.stats.runs) < 6)}  # WF: a short first day of dailies


## Menu top bar: "DAILY 1/3" (glows green when all are done).
func _missions_pill() -> Button:
	var st := _missions_today()
	var n := Missions.done_count(st)
	var total: int = st.ids.size()
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 76)
	UiKit.style_button(b, "positive" if n >= total else "secondary")
	UiKit.press_feedback(b)
	b.text = "DAILY  %d/%d" % [n, total]
	b.add_theme_font_override("font", UiKit.display_font())
	b.add_theme_font_size_override("font_size", UiKit.fs(24))
	b.pressed.connect(func() -> void:
		Sfx.play("click", 0.0)
		_show_missions())
	var waiting := Missions.unclaimed(st).size()
	if waiting > 0:  # WD: rewards wait to be claimed on the Dailies page
		_badge(b, "%d TO CLAIM" % waiting)
	return b


## The day's three missions with progress bars and rewards.
func _show_missions() -> void:
	if Missions.is_v2(_missions_cfg()):
		_show_dailies()
		return
	_menu_page = "missions"
	_menu_bg.show_hero = false
	var col: VBoxContainer = _menu[1]
	UiKit.clear(col)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 16)
	page.add_child(UiKit.label("DAILY MISSIONS", 52, pal.ui_accent))
	var st := _missions_today()
	var now := Time.get_datetime_dict_from_system()
	var left_s := 86400 - (int(now.hour) * 3600 + int(now.minute) * 60 + int(now.second))
	page.add_child(UiKit.label("New missions in %dh %02dm. Progress counts from every run." % [left_s / 3600, (left_s % 3600) / 60], 20, Color(pal.text, 0.6)))
	for id in st.ids:
		var mdef := Missions.find(data.missions, str(id))
		if mdef.is_empty():
			continue
		var done := Missions.is_done(st, str(id))
		var card := UiKit.panel(Color("#2a1f52") if not done else Color("#1d3a2c"), Color(Color("#7cff9b") if done else pal.ui_accent, 0.5), 22, 18)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 8)
		var row := HBoxContainer.new()
		var name := UiKit.display(UiKit.label(Missions.text(mdef), 28, Color.WHITE))
		name.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name)
		row.add_child(UiKit.chip("DONE" if done else "+%d gold" % int(mdef.reward), Color("#7cff9b") if done else pal.ui_accent, Color(0.08, 0.05, 0.12), 20))
		v.add_child(row)
		var bar := ProgressBar.new()
		bar.max_value = float(mdef.n)
		bar.value = float(Missions.progress(st, mdef))
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 18)
		var fill := StyleBoxFlat.new()
		fill.bg_color = Color("#7cff9b") if done else pal.xp_bar
		fill.set_corner_radius_all(9)
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color(0, 0, 0, 0.35)
		bg.set_corner_radius_all(9)
		bar.add_theme_stylebox_override("fill", fill)
		bar.add_theme_stylebox_override("background", bg)
		v.add_child(bar)
		var hint := "%d / %d" % [Missions.progress(st, mdef), int(mdef.n)]
		if str(mdef.get("agg", "sum")) == "best":
			hint += "  (in one run)"
		var hl := UiKit.label(hint, 18, Color(pal.text, 0.6))
		hl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		v.add_child(hl)
		card.add_child(v)
		page.add_child(card)
	var bonus := int(data.missions.get("all_bonus", 0))
	if bonus > 0:
		page.add_child(UiKit.label(("Bonus collected: +%d gold" if bool(st.get("bonus", false)) else "Finish all three for +%d bonus gold") % bonus, 22, Color("#7cff9b")))
	page.add_child(UiKit.button("BACK", _show_menu, 96))
	col.add_child(page)
	UiKit.screen_in(page, "missions")


## WD D2: the grouped dailies; the campaign's three-a-day (with tiers) has its
## own screen (DailiesScreen).
func _show_dailies() -> void:
	_menu_page = "missions"
	_menu_bg.show_hero = false
	var cfg := _missions_cfg()
	var col: VBoxContainer = _menu[1]
	UiKit.clear(col)
	_load_weapon_names()  # the chest names the weapon its style dresses
	StyleScreen.darkfield = overhaul and str(bal.overhaul.get("art", "")) == "darkfield"
	var page := DailiesScreen.new()
	page.on_back = _show_menu
	page.on_claim = _claim_daily
	page.on_reroll = _reroll_daily
	page.show_genes = _feature_open("lab")
	page.wallet = _gold_pill(Save.gold)
	_daily_page = page
	page.build(cfg, _missions_today(), data.cosmetics, pal)
	if _strain_open():
		_add_daily_tabs(page, false)
	col.add_child(page)
	UiKit.screen_in(page, "missions")


## A free swap of one unfinished daily (a few a day).
func _reroll_daily(id: String) -> void:
	if Missions.reroll(Save.profile, _missions_cfg(), _missions_today(), id, _mission_modes(), _missions_ctx()):
		Save.write()
		Analytics.event("mission_swap", {"id": id.get_slice(":", 0)})
		_show_dailies()
	else:
		Sfx.play("deny", 0.0)


## Claims one daily ("all" = the bonus, "" = everything waiting) and
## redraws the page.
func _claim_daily(id: String) -> void:
	var cfg := _missions_cfg()
	var st := _missions_today()
	var ctx := _missions_ctx()
	var gold_before := Save.gold
	var from := _daily_page.claim_from if is_instance_valid(_daily_page) else Vector2.ZERO
	var got := []
	if id == "":
		got = Missions.claim_all(Save.profile, cfg, st, Save.now(), ctx)
	elif id == "all":
		got = [Missions.claim_bonus(Save.profile, cfg, st, Save.now(), ctx)]
	else:
		got = [Missions.claim(Save.profile, cfg, st, id, Save.now(), ctx)]
	got = got.filter(func(e: Dictionary) -> bool: return not e.is_empty())
	if got.is_empty():
		Sfx.play("deny", 0.0)
		return
	Save.write()
	Sfx.play("upgrade", 0.0)
	Sfx.vibrate(50)
	for e in got:
		Analytics.event("mission_claim", {"id": str(e.id).get_slice(":", 0), "reward": int(e.reward)})
	var paid := Missions.paid(got)
	var genes := int(paid[1]) if _feature_open("lab") else 0
	var week := got.any(func(e: Dictionary) -> bool: return bool(e.get("week", false)))
	if not Missions.is_v2(cfg) or not (stages_build and cfg.has("week")):
		var msg := "+%d gold" % int(paid[0]) + ("  +%d Genes" % genes if genes > 0 else "")
		_show_missions()
		_menu_toast(msg, 1.6, Color("#7cff9b"))
		return
	_show_dailies()
	var chest: Array = got.filter(func(e: Dictionary) -> bool: return str(e.id) == "all")
	if chest.is_empty():
		_gold_to_wallet(from, gold_before, int(paid[0]), genes)
	else:
		_open_daily_chest(chest[0], int(paid[0]), genes, week, gold_before)


func _load_weapon_names() -> void:
	for u in Arsenal.weapons(data.upgrades):
		StyleScreen.weapon_names[str(u.id)] = GameData.text(bal, str(u.name))


## Claimed gold flies from the button to the wallet, which counts up.
func _gold_to_wallet(from: Vector2, before: int, gold: int, genes: int) -> void:
	if not is_instance_valid(_daily_page) or gold <= 0:
		return
	var wallet := _daily_page.wallet
	var label: Label = wallet.find_children("*", "Label", true, false)[0]
	label.text = str(before)
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_instance_valid(wallet):
		return
	var root: Control = _menu[0]
	var origin := root.get_global_rect().position
	var dst := wallet.get_global_rect().get_center() - origin
	var n := clampi(gold / 25, 6, 16)
	for k in n:
		var coin := UpgradeIcon.make("gold", pal.ui_accent, 40)
		coin.position = from - origin - Vector2(20, 20) + Vector2(randf_range(-50, 50), randf_range(-16, 16))
		coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(coin)
		var tw := coin.create_tween()
		tw.tween_interval(0.035 * k)
		tw.tween_property(coin, "position", dst - Vector2(20, 20), 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		tw.tween_callback(func() -> void:
			Sfx.play("pickup", 0.0, 1.0 + 0.5 * k / float(n))
			coin.queue_free())
	var t := label.create_tween()
	t.tween_interval(0.5)
	t.tween_method(func(q: float) -> void: label.text = str(before + roundi(gold * q)), 0.0, 1.0, 0.035 * n)
	var gain := UiKit.display(UiKit.label("+%d%s" % [gold, "  +%d Genes" % genes if genes > 0 else ""], 34, Color("#7cff9b")), 8)
	gain.autowrap_mode = TextServer.AUTOWRAP_OFF
	gain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gain.position = dst + Vector2(-90, 34)
	root.add_child(gain)
	var g := gain.create_tween()
	g.tween_property(gain, "position:y", gain.position.y + 30.0, 1.4)
	g.parallel().tween_property(gain, "modulate:a", 0.0, 0.5).set_delay(0.9)
	g.tween_callback(gain.queue_free)


## The chest's own moment: it opens and shows what was inside.
func _open_daily_chest(e: Dictionary, gold: int, genes: int, week: bool, gold_before: int) -> void:
	if _chest_pop == null or not is_instance_valid(_chest_pop[0]):
		_chest_pop = UiKit.overlay(ui_root, 0.85)
	var col: VBoxContainer = _chest_pop[1]
	UiKit.clear(col)
	var body := UiKit.modal(col, "WEEK COMPLETE!" if week else "DAILY CHEST", pal.ui_accent, 620)
	var art := DailiesScreen.ChestOpen.new()
	art.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.add_child(art)
	var loot := HBoxContainer.new()
	loot.alignment = BoxContainer.ALIGNMENT_CENTER
	loot.add_theme_constant_override("separation", 28)
	loot.add_child(UiKit.amount("gold", "+%d" % gold, pal.ui_accent, 44))
	if genes > 0:
		loot.add_child(UiKit.amount("gene", "+%d" % genes, DailiesScreen.GENE, 44))
	body.add_child(loot)
	var cos := str(e.get("cosmetic", ""))
	var it: Dictionary = Cosmetics.find(data.cosmetics, cos) if cos != "" and bool(e.get("paid", true)) and Cosmetics.earned(Cosmetics.find(data.cosmetics, cos), Save.profile) else {}
	var shown: Array = [loot]
	var close := func() -> void:
		_chest_pop[0].visible = false
		_gold_to_wallet(get_viewport().get_visible_rect().size / 2.0, gold_before, gold, 0)
	if not it.is_empty():
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 16)
		var pic := StyleScreen.Swatch.new()
		pic.item = it
		pic.pal = pal
		pic.weapon = str(it.get("weapon", "bolt"))
		pic.custom_minimum_size = Vector2(200, 110)
		pic.clip_contents = true
		row.add_child(pic)
		var nm := UiKit.display(UiKit.label("NEW STYLE\n" + DailiesScreen.style_name(it).to_upper(), 24, DailiesScreen.STYLE_PINK), 6)
		nm.autowrap_mode = TextServer.AUTOWRAP_OFF
		row.add_child(nm)
		body.add_child(row)
		shown.append(row)
		var eq := UiKit.button("EQUIP", func() -> void: pass, 80, "secondary")
		eq.pressed.connect(func() -> void:
			if Cosmetics.equip(data.cosmetics, Save.profile, cos, str(it.get("weapon", ""))):
				Save.write()
				Sfx.play("upgrade", 0.0)
				eq.text = "EQUIPPED"
				eq.disabled = true)
		body.add_child(eq)
		shown.append(eq)
	var ok := KeyNav.first(UiKit.button("NICE!", close, 96, "primary"))
	body.add_child(ok)
	shown.append(ok)
	UiKit.reveal(_chest_pop)
	for k in shown.size():  # the loot comes out after the lid does
		var c: Control = shown[k]
		c.modulate.a = 0.0
		var tw := c.create_tween()
		tw.tween_interval(0.8 + 0.2 * k)
		tw.tween_property(c, "modulate:a", 1.0, 0.2)


## Square-ish button with an icon over a label (menu bottom row).
func _tile_button(icon_key: String, accent: Color, text: String, on_press: Callable, face: Color = Color(0, 0, 0, 0)) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 120)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiKit.style_button(b, "secondary", 0, face)
	UiKit.press_feedback(b)
	b.pressed.connect(func() -> void:
		Sfx.play("click", 0.0)
		on_press.call())
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.offset_bottom = -6.0  # sit above the 3D edge
	var ic := UpgradeIcon.make(icon_key, accent, 60 if face.a > 0.0 else 52)
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(ic)
	var l := UiKit.label(text, 17 if text.length() >= 8 else 20, Color.WHITE)
	l.add_theme_font_override("font", UiKit.display_font())
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_color_override("font_outline_color", UiKit.OUTLINE)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(l)
	b.add_child(v)
	return b


## Lifetime stats and per-mode records (ProfileScreen). Outside the overhaul
## it also lists the achievements; with it they are the Trophy Room.
func _show_profile() -> void:
	_menu_page = "profile"
	_menu_bg.show_hero = false
	var col: VBoxContainer = _menu[1]
	UiKit.clear(col)
	var ps := ProfileScreen.new()
	ps.setup(pal, data, _show_trophies if overhaul else _show_menu, not overhaul)
	col.add_child(ps)
	UiKit.screen_in(ps, "profile")


## The Trophy Room: the medal wall (TrophyScreen).
func _show_trophies() -> void:
	_menu_page = "trophies"
	_menu_bg.show_hero = false
	MedalArt.look = Cosmetics.look(data.cosmetics, Save.profile)
	if not Save.profile.check_achievements(data.online.achievements, Save.now()).is_empty():
		Save.write()
	var col: VBoxContainer = _menu[1]
	UiKit.clear(col)
	_trophy_screen = TrophyScreen.new()
	_trophy_screen.setup(pal, data, _menu[0], _show_menu, _show_profile)
	col.add_child(_trophy_screen)
	UiKit.screen_in(_trophy_screen, "trophies")


## A tier reached mid-run gets its banner at once (it is recorded with the
## run; Trophies.live_flat mirrors what record_run will add).
func _watch_trophies(delta: float) -> void:
	_trophy_wait -= delta
	if _trophy_wait > 0.0 or _trophy_watch.is_empty() or world == null or screen != "playing":
		return
	_trophy_wait = 0.5
	var numbers := Trophies.live_flat(_trophy_flat, Save.profile.stats.evolved_ids, {
		"kills": world.kills, "elites": world.elites_killed, "bosses": 1 if world.boss_killed else 0,
		"dashes": world.dashes, "conversions": world.conversions, "level": world.level,
		"best_streak": world.best_streak, "evolved": world.evolved.values(), "kills_by_type": world.kills_by_type})
	for id in Trophies.reached(Save.profile, _trophy_watch, numbers):
		if _trophy_seen.has(id):
			continue
		_trophy_seen[id] = true
		var f := Trophies.find(_trophy_watch, id)
		hud.trophy_toast(str(f.tier.def.name), {"emblem": f.trophy.emblem, "color": GameData.color(f.trophy.color), "metal": f.tier.metal})
		Sfx.play("evolve", 0.0, 1.25)
		Sfx.vibrate(60)


func _current_mode() -> Dictionary:
	for m in data.modes:
		if m.id == Save.mode and Onboarding.unlocked(data, Save.profile, m.id):
			return m
	for m in data.modes:  # the saved mode isn't open yet: the default (Classic, or Disinfection with the overhaul)
		if m.id == GameData.default_mode(data) or Onboarding.unlocked(data, Save.profile, m.id):
			return m
	return data.modes[0]


## Permanent upgrades bought with gold: tile grid + detail popup (MetaShop).
func _show_shop() -> void:
	_menu_page = "shop"
	_menu_bg.show_hero = false
	var col: VBoxContainer = _menu[1]
	UiKit.clear(col)
	var shop := MetaShop.new()
	shop.sections = campaign
	shop.tabs = _items_open()
	shop.setup(GameData.shop_items(data, Save.profile), pal, _menu[0], _show_menu)
	if shop.tabs:
		_page_tabs(shop, [["UPGRADES", true, _show_shop], ["ITEMS", false, _show_items]])
	col.add_child(shop)
	UiKit.screen_in(shop, "shop")


## The shop's second page (data/items.json), there once you've had an item.
func _items_open() -> bool:
	return campaign and not Items.list(data).is_empty() and Items.seen(Save.profile)


func _show_items() -> void:
	_menu_page = "items"
	_menu_bg.show_hero = false
	var col: VBoxContainer = _menu[1]
	UiKit.clear(col)
	var page := ItemsScreen.new()
	page.setup(data, pal, _gold_pill(), _show_menu)
	_page_tabs(page, [["UPGRADES", false, _show_shop], ["ITEMS", true, _show_items]])
	col.add_child(page)
	UiKit.screen_in(page, "shop")


## A stage's victory chest: gold, an item and a surprise. `done` runs when it closes.
func _open_victory_chest(k: int, done: Callable) -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var got := Items.open_chest(Save.profile, data, k, _feature_open("lab"), Save.now(), rng)
	if got.is_empty():
		done.call()
		return
	Save.write()
	Analytics.event("victory_chest", {"stage": k + 1})
	Sfx.play("chest_rattle", 0.0)
	if _chest_pop == null or not is_instance_valid(_chest_pop[0]):
		_chest_pop = UiKit.overlay(ui_root, 0.85)
	var col: VBoxContainer = _chest_pop[1]
	UiKit.clear(col)
	var body := UiKit.modal(col, "STAGE %d CHEST" % (k + 1), pal.ui_accent, 640)
	body.add_theme_constant_override("separation", 10)
	var art := DailiesScreen.ChestOpen.new()
	art.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.add_child(art)
	var money := HBoxContainer.new()
	money.alignment = BoxContainer.ALIGNMENT_CENTER
	money.add_theme_constant_override("separation", 28)
	money.add_child(UiKit.amount("gold", "+%d" % int(got.gold), pal.ui_accent, 40))
	if int(got.genes) > 0:
		money.add_child(UiKit.amount("gene", "+%d GENES" % int(got.genes), DailiesScreen.GENE, 40))
	body.add_child(money)
	var shown: Array = [money]
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	for id in got.items:
		var it := Items.find(data, id)
		var ic := GameData.color(str(it.color))
		var card := UiKit.panel(Color(ic.darkened(0.75), 0.95), Color(ic, 0.9), 18, 10)
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 2)
		var pic := ItemsScreen.Pic.make(id, 112.0)
		pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		cv.add_child(pic)
		cv.add_child(UiKit.display(UiKit.label("%s x%d" % [str(it.name), int(got.items[id])], 26, Color.WHITE), 5))
		var tx := UiKit.label(str(it.text), 18, Color(pal.text, 0.85))
		tx.custom_minimum_size.x = 250
		cv.add_child(tx)
		card.add_child(cv)
		row.add_child(card)
	if str(got.style) != "":
		var st := Cosmetics.find(data.cosmetics, str(got.style))
		var pink := DailiesScreen.STYLE_PINK
		var card := UiKit.panel(Color(pink.darkened(0.75), 0.95), Color(pink, 0.9), 18, 10)
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 2)
		var sw := StyleScreen.Swatch.new()
		sw.item = st
		sw.pal = pal
		sw.weapon = str(st.get("weapon", "bolt"))
		sw.custom_minimum_size = Vector2(200, 112)
		sw.clip_contents = true
		cv.add_child(sw)
		cv.add_child(UiKit.display(UiKit.label(str(st.name), 26, Color.WHITE), 5))
		cv.add_child(UiKit.label("New style", 18, Color(pal.text, 0.85)))
		var eq := UiKit.button("WEAR IT", func() -> void: pass, 56, "secondary")
		eq.pressed.connect(func() -> void:
			if Cosmetics.equip(data.cosmetics, Save.profile, str(got.style), str(st.get("weapon", ""))):
				Save.write()
				Sfx.play("upgrade", 0.0)
				eq.text = "WEARING IT"
				eq.disabled = true)
		cv.add_child(eq)
		card.add_child(cv)
		row.add_child(card)
	body.add_child(row)
	shown.append(row)
	_chest_done = done
	var ok := KeyNav.first(UiKit.button("NICE!", _close_victory_chest, 92, "primary"))
	body.add_child(ok)
	shown.append(ok)
	UiKit.reveal(_chest_pop)
	for i in shown.size():  # the loot comes out after the lid does
		var c: Control = shown[i]
		c.modulate.a = 0.0
		var tw := c.create_tween()
		tw.tween_interval(0.8 + 0.25 * i)
		tw.tween_property(c, "modulate:a", 1.0, 0.2)


var _chest_done := Callable()  # what follows once the victory chest closes (NICE! or Esc)


func _close_victory_chest() -> void:
	_chest_pop[0].visible = false
	var next := _chest_done
	_chest_done = Callable()
	if next.is_valid():
		next.call()


## Chests you haven't opened, on the menu's picture (a win left without
## opening it, or stages cleared before chests existed).
func _waiting_chest_button() -> Button:
	var due := Items.chests_waiting(Save.profile, data, _stages_cleared())
	if due.is_empty():
		return null
	var b := Button.new()
	b.set_meta("nav_id", "victory_chest")
	for st in ["normal", "hover", "focus", "pressed", "hover_pressed", "disabled"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	b.custom_minimum_size = Vector2(150, 150)
	b.size = Vector2(150, 150)
	var art := WaitingChest.new()
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(art)
	var l := UiKit.display(UiKit.label("OPEN ME!" if due.size() == 1 else "OPEN x%d" % due.size(), 24, pal.ui_accent), 7)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	b.add_child(l)
	b.pressed.connect(func() -> void:
		Sfx.play("click", 0.0)
		_open_victory_chest(int(due[0]), _show_menu))
	return b


## A closed chest that hops with light turning behind it.
class WaitingChest extends Control:
	var _t := 0.0
	var _chest: Texture2D = load(DailiesScreen.CHEST_TEX)
	var _rays: Texture2D = load("res://assets/processed/overhaul/chest_rays.png")

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var c := size / 2.0 - Vector2(0, 14)
		draw_set_transform(c, _t * 0.5, Vector2.ONE)
		draw_texture_rect(_rays, Rect2(-86, -86, 172, 172), false, Color(1.0, 0.86, 0.45, 0.55))
		var hop := maxf(0.0, sin(_t * 7.0)) * maxf(0.0, sin(_t * 1.6))
		draw_set_transform(c + Vector2(0, -12.0 * hop), 0.09 * sin(_t * 26.0) * hop, Vector2.ONE)
		draw_texture_rect_region(_chest, Rect2(-58, -58, 116, 116), Rect2(0, 0, 256, 256))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## The Lab: Genes-paid skill tree (LabScreen).
func _show_lab() -> void:
	_menu_page = "lab"
	_menu_bg.show_hero = false
	var col: VBoxContainer = _menu[1]
	UiKit.clear(col)
	var lab := LabScreen.new()
	LabScreen.stage_genes = stages_build
	AbilitiesScreen.free_levels = _free_abilities()  # the Lab shows real ability levels too
	lab.setup(data.lab, pal, _menu[0], _show_menu, _show_abilities)
	col.add_child(lab)
	UiKit.screen_in(lab, "lab")


func _lab_go_up() -> bool:
	for c in _menu[1].get_children():
		if c is LabScreen and not c.is_queued_for_deletion():
			return (c as LabScreen).go_up()
	return false


## Cosmetics: preview, buy and equip skins, weapon styles and pops (StyleScreen).
func _show_style() -> void:
	_menu_page = "style"
	_menu_bg.show_hero = false
	var col: VBoxContainer = _menu[1]
	UiKit.clear(col)
	StyleScreen.intro_info = _intro_info(_stage_idx() if campaign else -1)
	var scr := StyleScreen.new()
	var unreachable := []
	if stages_build:  # solo-deck masteries and the Patient Zero skin: no deck or prologue here
		for it in Cosmetics.items(data.cosmetics):
			if bool(it.get("mastery", false)) or str(it.id) == "prototype":
				unreachable.append(str(it.id))
	StyleScreen.hidden_ids = unreachable
	StyleScreen.darkfield = overhaul and str(bal.overhaul.get("art", "")) == "darkfield"
	StyleScreen.enemy_defs = data.enemies  # overhaul germ colours
	StyleScreen.weapons = Cosmetics.ALL_WEAPONS if overhaul else Cosmetics.WEAPONS  # WD D3: a tab per weapon
	_load_weapon_names()
	scr.setup(data.cosmetics, pal, _show_menu)
	col.add_child(scr)
	UiKit.screen_in(scr, "style")


## crazygamesv2 V3: the weapon deck (ArsenalScreen).
func _show_arsenal() -> void:
	_menu_page = "arsenal"
	_menu_bg.show_hero = false
	var col: VBoxContainer = _menu[1]
	UiKit.clear(col)
	var scr := ArsenalScreen.new()
	scr.setup(data, pal, _show_menu)
	col.add_child(scr)
	UiKit.screen_in(scr, "arsenal")


func _arsenal_holding() -> bool:
	for c in _menu[1].get_children():
		if c is ArsenalScreen:
			return (c as ArsenalScreen).cancel_hold()
	return false


## crazygamesv3 W5: the Handbook (HandbookScreen, data/guide.json).
const HANDBOOK_COL := Color("#8ef0a8")


func _show_handbook() -> void:
	_menu_page = "handbook"
	_menu_bg.show_hero = false
	var col: VBoxContainer = _menu[1]
	UiKit.clear(col)
	var scr := HandbookScreen.new()
	scr.setup(_guide_data(), pal, _show_menu, overhaul)
	col.add_child(scr)
	UiKit.screen_in(scr, "handbook")


## The Handbook's data: the campaign has no Arsenal or Mode Select to explain.
func _guide_data() -> Dictionary:
	if not stages_build:
		return data
	var d := data.duplicate()
	var g: Dictionary = data.guide.duplicate(true)
	g["categories"] = g.categories.filter(func(c: Dictionary) -> bool: return str(c.get("id", "")) != "arsenal")
	for c in g.categories:
		if str(c.get("id", "")) == "virulence":  # the side modes' levels
			c["name"] = str(data.difficulty.name)
			for e in c.get("entries", []):
				if str(e.id) == "virulence":
					e["title"] = str(data.difficulty.name)
				if e.has("locked"):
					e["locked"] = str(e.locked).replace("Virulence", str(data.difficulty.name))
	var over: Dictionary = data.stages.get("handbook", {})
	for c in g.categories:
		for e in c.get("entries", []):
			if over.has(str(e.id)):
				e["body"] = str(over[str(e.id)])
		c["entries"] = c.get("entries", []).filter(func(e: Dictionary) -> bool: return str(over.get(str(e.id), "-")) != "")
	d["guide"] = g
	return d


## NEW before the first open, then the number of new entries.
func _handbook_badge(b: Control) -> void:
	if not Handbook.opened(Save.profile):
		_badge(b, "NEW")
		return
	if stages_build:
		return
	var n := Handbook.new_count(Save.profile, Handbook.categories(_guide_data(), Save.profile, overhaul))
	if n > 0:
		_badge(b, str(n))


## Lab abilities: pick the one to equip (AbilitiesScreen).
func _show_abilities() -> void:
	_menu_page = "abilities"
	_menu_bg.show_hero = false
	var col: VBoxContainer = _menu[1]
	UiKit.clear(col)
	var scr := AbilitiesScreen.new()
	AbilitiesScreen.free_levels = _free_abilities()
	scr.setup(data.lab, pal, _show_lab)
	col.add_child(scr)
	UiKit.screen_in(scr, "abilities")


## "build abc1234 #12" from data/build_info.json (written by CI), else "dev build".
## A button made and freed in the same frame (a rebuilt screen) is gone by the
## time the deferred hover hookup runs, so it is looked up by id.
func _hover_later(id: int) -> void:
	var b := instance_from_id(id) as BaseButton
	if b != null:
		UiKit.hover_feedback(b, b == _play_btn)


func _build_label() -> String:
	if crazygames and not cheats_on:
		return ""  # no build id on the portal (playtest builds with cheats keep it)
	if not FileAccess.file_exists("res://data/build_info.json"):
		return "dev build"
	var info: Variant = GameData.load_json("res://data/build_info.json")
	if info is Dictionary and info.has("sha"):
		return "build %s  #%s" % [info.sha, str(info.get("run", "?"))]
	return "dev build"


# --------------------------------------------------------------- level-up

func _show_levelup() -> void:
	_set_screen("levelup")
	var col: VBoxContainer = _levelup[1]
	UiKit.clear(col)
	col.add_theme_constant_override("separation", 16)
	var title := UiKit.label("MUTATION!" if world.mutation_all else "LEVEL UP!", 66, LabScreen.GENE if world.mutation_all else pal.ui_accent)
	col.add_child(title)
	if world.mutation_all:  # W9 overhaul Lab: every card on this level-up gives 2 levels
		col.add_child(UiKit.label("Every card gives 2 levels", 24, LabScreen.GENE))
	var sub := HBoxContainer.new()
	sub.alignment = BoxContainer.ALIGNMENT_CENTER
	sub.add_theme_constant_override("separation", 10)
	var lv := UiKit.display(UiKit.label("Level %d" % world.level, 26, Color.WHITE))
	lv.autowrap_mode = TextServer.AUTOWRAP_OFF
	sub.add_child(lv)
	if world.pending_levelups > 1:
		sub.add_child(UiKit.chip("%d picks" % world.pending_levelups, pal.ui_accent, Color(0.1, 0.06, 0.15), 20))
	col.add_child(sub)
	var buttons: Array[Button] = []
	_cards = []
	_pick_keys = []
	var k := 0
	var row_box: HBoxContainer = null
	if _tall_cards():  # W7 desktop: cards side by side
		row_box = HBoxContainer.new()
		row_box.alignment = BoxContainer.ALIGNMENT_CENTER
		row_box.add_theme_constant_override("separation", 22)
		col.add_child(row_box)
	for id in world.offers:
		var b := _upgrade_card(id)
		var slot := _card_slot(b)
		if row_box != null:
			slot.custom_minimum_size.x = 330
			row_box.add_child(slot)
		else:
			col.add_child(slot)
		buttons.append(b)
		_cards.append(b)
		_pick_keys.append(b)
		_key_chip(b, str(k + 1))
		_slide_in(b, 0.06 + k * 0.08)
		k += 1
	if world.side_offer != "":  # Side Effects: a trade-off card under the normal three
		var sb := _side_card(world.side_offer)
		col.add_child(_card_slot(sb))
		buttons.append(sb)
		_pick_keys.append(sb)
		_key_chip(sb, str(k + 1))
		_slide_in(sb, 0.06 + k * 0.08)
	# Reroll / Later: small text buttons, so the cards stay the focus.
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 40)
	var reroll := _text_button("Reroll (%d free)" % world.free_rerolls if world.free_rerolls > 0 else "Reroll (ad)", _reroll)
	reroll.visible = world.free_rerolls > 0 or (_daily.is_empty() and Ads.is_rewarded_available() and Onboarding.ads_allowed(data, Save.profile) and not _prologue)
	row.add_child(reroll)
	buttons.append(reroll)
	var later := _text_button("Pick later (E)" if hud.show_keys else "Later (keep %d)" % world.pending_levelups, _later)
	row.add_child(later)
	buttons.append(later)
	col.add_child(row)
	if not _levelup[0].visible:
		var root: Control = _levelup[0]
		root.visible = true
		root.modulate.a = 0.0
		root.create_tween().tween_property(root, "modulate:a", 1.0, 0.16)
	UiKit._pop(title, 0.0, 0.7)
	# Ignore taps for a moment so a finger still dragging can't mis-pick.
	for b in buttons:
		b.disabled = true
	await get_tree().create_timer(float(bal.juice.levelup_input_delay_s)).timeout
	for b in buttons:
		if is_instance_valid(b):
			b.disabled = false


## Level-up picker keys (any build: plain keyboard support): 1-4 press that
## card (the same path as a click, so the input delay and the double-pick
## guard apply); on the CrazyGames desktop layout E/Tab also closes it (the
## key that opened it), like "Pick later".
func _levelup_key(code: int) -> void:
	var k := code - KEY_1
	if k < 0 and code >= KEY_KP_1 and code <= KEY_KP_4:
		k = code - KEY_KP_1
	if k >= 0 and k < _pick_keys.size():
		var b := _pick_keys[k]
		if is_instance_valid(b) and b.visible and not b.disabled:
			b.pressed.emit()
	elif hud.show_keys and code in [KEY_E, KEY_TAB] and not _picking:
		_later()


## A small key badge on a level-up card's top-left corner (CrazyGames
## desktop layout only, like the HUD's key chips).
func _key_chip(card: Button, key: String) -> void:
	if not hud.show_keys:
		return
	var c := UiKit.chip(key, Color(1, 1, 1, 0.9), Color(0.1, 0.06, 0.15), 20)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.position = Vector2(-12, -12)  # a badge on the top-left corner
	card.add_child(c)


## A flat text-only button (secondary actions under the level-up cards).
func _text_button(text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	# A quiet outlined pill: clearly a button, without competing with the big ones.
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 62)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	for st in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		var sb := UiKit._box(Color(0.1, 0.07, 0.2, 0.75), 31, 0)
		sb.content_margin_left = 30.0
		sb.content_margin_right = 30.0
		sb.set_border_width_all(2)
		sb.border_color = Color(1, 1, 1, 0.22)
		if st in ["hover", "hover_pressed", "pressed"]:
			sb.bg_color = Color(0.2, 0.15, 0.36, 0.9)
			sb.border_color = Color(1, 1, 1, 0.55)
		elif st == "disabled":
			sb.border_color = Color(1, 1, 1, 0.1)
		b.add_theme_stylebox_override(st, sb)
	b.add_theme_font_override("font", UiKit.display_font())
	b.add_theme_font_size_override("font_size", UiKit.fs(26))
	b.add_theme_constant_override("outline_size", 6)
	b.add_theme_color_override("font_outline_color", UiKit.OUTLINE)
	for c in ["font_color", "font_hover_color", "font_focus_color"]:
		b.add_theme_color_override(c, Color(pal.text, 0.8))
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color(pal.text, 0.35))
	b.pressed.connect(func() -> void:
		Sfx.play("click", 0.0)
		on_press.call())
	UiKit.press_feedback(b)
	return b


## Side Effect card: big power, a drawback (balance.side_effects). Darker,
## with a hazard-red frame, so it reads as a gamble, not a normal pick.
func _side_card(id: String) -> Button:
	var c := World.side_def(world.bal.side_effects, id)
	var hazard := Color("#ff5a7a")
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 150)
	b.focus_mode = Control.FOCUS_NONE
	var sb := UiKit.card(Color("#2a1430"), hazard, 22, 12)
	sb.set_border_width_all(4)
	sb.border_width_left = 12
	var sbp := sb.duplicate()
	sbp.bg_color = Color("#3d1c44")
	for st in ["normal", "hover", "disabled"]:
		b.add_theme_stylebox_override(st, sb)
	b.add_theme_stylebox_override("pressed", sbp)
	b.pressed.connect(func() -> void:
		Sfx.play("click", 0.0)
		if world.choose_side_effect():
			Sfx.play("boss", 0.0, 1.6)
			Sfx.vibrate(60)
			Analytics.event("side_effect", {"id": id, "t": int(world.time)})
			hud.toast("SIDE EFFECT: %s" % str(c.name).to_upper(), hazard, 1.6)
			if world.state == "levelup":
				_show_levelup()
			else:
				_levelup[0].visible = false
				_set_screen("playing"))
	UiKit.press_feedback(b)
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 14)
	m.add_theme_constant_override("margin_left", 24)
	b.add_child(m)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 4)
	m.add_child(v)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 8)
	var name := UiKit.display(UiKit.label(str(c.name), 30, Color.WHITE))
	name.autowrap_mode = TextServer.AUTOWRAP_OFF
	top.add_child(name)
	top.add_child(UiKit.chip("SIDE EFFECT", hazard, Color(0.1, 0.03, 0.06), 16))
	v.add_child(top)
	var good := UiKit.label("+  " + str(c.good), 21, Color("#7cff9b"))
	good.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	v.add_child(good)
	var bad := UiKit.label("-  " + str(c.bad), 21, hazard)
	bad.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	v.add_child(bad)
	for n in [top, good, bad, name]:
		n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b


## A plain slot in the column holding one card: the column lays out the
## slot, and the card can move inside it (slide-in, drop-away) without the
## container snapping it back. The slot is as tall as the card needs.
func _card_slot(card: Control) -> Control:
	var slot := Control.new()
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(card)
	card.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	slot.custom_minimum_size.y = card.custom_minimum_size.y
	# Keep the card exactly as wide as the slot (moving it while the slot was
	# still 0 wide baked its min width into the offsets: 24 px too wide), and
	# size its height from its content only once it has its real width: at
	# 0 width the wrapped text measured one word per line, so a second
	# level-up in a row got a 3,800 px column (off-centre, too high).
	slot.resized.connect(func() -> void:
		card.offset_left = 0.0
		card.offset_right = 0.0
		if slot.size.x > 1.0:
			_fit_card.call_deferred(card, slot))
	return slot


func _fit_card(card: Control, slot: Control) -> void:
	if not is_instance_valid(card) or not is_instance_valid(slot):
		return
	var content: Control = card.get_node_or_null("Content")
	if content == null:
		return
	var h := maxf(176.0, content.get_combined_minimum_size().y)
	var row := slot.get_parent()
	if row is HBoxContainer:  # desktop: cards side by side share one height (critic round 1: 236 / 200 / 178)
		for other in row.get_children():
			var oc: Node = other.get_child(0) if other.get_child_count() > 0 else null
			var ocon: Control = oc.get_node_or_null("Content") if oc != null else null
			if ocon != null:
				h = maxf(h, ocon.get_combined_minimum_size().y)
		for other in row.get_children():
			if other.get_child_count() > 0 and other.get_child(0) is Control:
				(other.get_child(0) as Control).custom_minimum_size.y = h
				(other as Control).custom_minimum_size.y = h
		return
	if absf(h - card.custom_minimum_size.y) > 0.5:
		card.custom_minimum_size.y = h
		slot.custom_minimum_size.y = h


## Cards slide up into place (inside their slot), one after another.
func _slide_in(c: Control, delay: float) -> void:
	c.modulate.a = 0.0
	c.position.y = 140.0
	var tw := c.create_tween().set_parallel(true)
	tw.tween_property(c, "modulate:a", 1.0, 0.16).set_delay(delay)
	tw.tween_property(c, "position:y", 0.0, 0.38).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Category of a card: [tag, colour].
func _card_kind(def: Dictionary) -> Array:
	var id := str(def.id)
	if def.type == "weapon":
		return ["WEAPON", IconArt.color_for(def)]
	if def.has("modes"):
		return ["SWARM", IconArt.COLORS.swarm]
	if id in ["flagella2", "lunge", "afterimage", "adrenaline", "volatile"]:
		return ["DASH", IconArt.COLORS.dash]
	return ["BOOST", IconArt.COLORS.passive]


## True if picking this card makes an evolution ready (max weapon + its partner).
func _completes_evolution(id: String, nl: int) -> bool:
	var cap := int(world.bal.upgrades.get("max_evolutions", 0))
	if cap > 0 and world.evolved.size() >= cap:
		return false
	if _evo_by_weapon.has(id):
		var ev: Dictionary = _evo_by_weapon[id]
		return nl == Upgrades.max_level(world.upgrade_defs[id]) and (str(ev.requires) == "" or world.owned.has(ev.requires)) and not world.evolved.has(id)
	if _evo_by_passive.has(id):
		var ev: Dictionary = _evo_by_passive[id]
		var w := str(ev.weapon)
		return nl == 1 and int(world.owned.get(w, 0)) >= Upgrades.max_level(world.upgrade_defs[w]) and not world.evolved.has(w)
	return false


## New styles for the results chips, one per set: a per-weapon set's pieces
## read "Candy (4 weapons)" instead of four "Candy" chips (critic round 7).
func _style_chip_names() -> Array:
	var order := []
	var count := {}
	for it in _new_cosmetics:
		if str(it.get("cat", "")) == "shape":
			continue  # its own card (stages); other builds have no cell shapes
		var key := str(it.get("set", it.get("id", it.name)))
		if not count.has(key):
			order.append([key, str(it.name)])
			count[key] = 0
		count[key] += 1
	var out := []
	for o in order:
		out.append(o[1] + (" (%d weapons)" % count[o[0]] if count[o[0]] > 1 else ""))
	return out


## One level-up offer: a chunky card framed in its category colour with a
## glowing icon, the name, one tag, a level bar, what the pick does in plain
## words (Upgrades.card_lines) and the evolution. Picking animates.
func _upgrade_card(id: String) -> Button:
	var def: Dictionary = world.upgrade_defs[id]
	var nl := world.next_level_of(id)
	var total := Upgrades.max_level(def)
	var kind := _card_kind(def)
	var accent: Color = kind[1]
	var mutated: bool = world.is_mutated(id) and nl < total  # x2 only shows with 2+ levels left
	var evo_ready := _completes_evolution(id, nl) or (mutated and _completes_evolution(id, nl + 1))
	var frame: Color = pal.ui_accent if evo_ready else (LabScreen.GENE if mutated else accent)
	var tall := _tall_cards()  # W7 desktop: three tall cards side by side
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 176)
	b.focus_mode = Control.FOCUS_NONE
	var sb := UiKit.card(Color("#2b2158"), frame, 22, 12)
	sb.set_border_width_all(5 if (evo_ready or mutated) else 4)
	if tall:
		sb.border_width_top = 12
	else:
		sb.border_width_left = 12
	var sbp := sb.duplicate()
	sbp.bg_color = Color("#3c2f7a")
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	b.add_theme_stylebox_override("pressed", sbp)
	b.add_theme_stylebox_override("disabled", sb)
	b.pressed.connect(func() -> void:
		Sfx.play("click", 0.0)
		_pick_animated(id, b))
	UiKit.press_feedback(b)
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 14)
	m.add_theme_constant_override("margin_left", 14 if tall else 22)
	b.add_child(m)
	var h: BoxContainer = VBoxContainer.new() if tall else HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_theme_constant_override("separation", 10 if tall else 16)
	m.add_child(h)
	var ic := UiKit.glow_icon(id, accent, 110 if tall else 100)
	ic.name = "Icon"
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	h.add_child(ic)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 6)
	h.add_child(v)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 8)
	var name := UiKit.display(UiKit.label(def.name, 30, Color.WHITE))
	name.autowrap_mode = TextServer.AUTOWRAP_OFF
	name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if tall:  # a tall card is narrow: the name takes its own line (it pushed "NEW DASH" off the card)
		name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(name)
	else:
		top.add_child(name)
	# One tag: what kind of card it is, then only its level (testers found the cards busy).
	if mutated:
		top.add_child(UiKit.chip("+2 LEVELS", LabScreen.GENE))
	elif nl == 1:
		top.add_child(UiKit.chip("NEW " + str(kind[0]), accent))
	else:
		top.add_child(UiKit.chip("MAX LEVEL" if nl == total else "LEVEL %d" % nl, Color(1, 1, 1, 0.9)))
	if tall:
		top.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(top)
	if total > 1:
		var bar := MetaShop.TierBar.new()
		bar.have = nl - 1
		bar.total = total
		bar.color = accent
		bar.pulse_index = nl - 1
		bar.custom_minimum_size = Vector2(0, 10)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(bar)
	var align := HORIZONTAL_ALIGNMENT_CENTER if tall else HORIZONTAL_ALIGNMENT_LEFT
	var lines := Upgrades.card_lines(def, nl - 1, nl + 1 if mutated else nl, Upgrades.extra_nouns(world.upgrade_defs, world.owned))
	var small := lines.slice(1)
	if small.is_empty():
		small = [_card_extra(def, nl + 1 if mutated else nl)]
	for k in 1 + small.size():
		var line := str(lines[0] if k == 0 else small[k - 1])
		if line == "":
			continue
		var l := UiKit.label(line, (23 if tall else 26) if k == 0 else 18, Color.WHITE if k == 0 else Color("#9dffc4"))
		l.horizontal_alignment = align
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(l)
	if tall:
		var path := _evo_path(id, accent)
		if path != null:
			v.add_child(path)
	if evo_ready:
		var ev: Dictionary = _evo_by_weapon.get(id, _evo_by_passive.get(id, {}))
		# The tall desktop card names the evolution just above; with the name the chip ran off the card.
		var chip := UiKit.chip("EVOLUTION READY!" if tall else "EVOLUTION READY: %s" % str(ev.get("name", "")).to_upper(), pal.ui_accent, Color(0.1, 0.06, 0.15), 17)
		v.add_child(chip)
		chip.resized.connect(func() -> void: chip.pivot_offset = chip.size / 2.0)
		var pulse := chip.create_tween().set_loops()
		pulse.tween_property(chip, "scale", Vector2(1.06, 1.06), 0.45).set_trans(Tween.TRANS_SINE)
		pulse.tween_property(chip, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_SINE)
	else:
		var goal: Control = null if tall else _evo_goal(id)
		var hint := "" if goal != null else _evolution_hint(id, nl)
		if goal != null:
			v.add_child(goal)
		elif hint != "":
			v.add_child(UiKit.chip(hint.replace("* ", ""), Color(pal.ui_accent, 0.75), Color(0.1, 0.06, 0.15), 15))
	m.name = "Content"  # _card_slot grows the card to fit this once it knows its width
	if tall:
		for c in v.get_children():
			if c is PanelContainer:
				c.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return b


## The small second line of a card whose level has only one thing to say: when
## it is good (new players, data/onboarding.json card_hints), else where a
## boost's total stands.
func _card_extra(def: Dictionary, to: int) -> String:
	if int(world.owned.get(def.id, 0)) == 0:
		var hint := Onboarding.card_hint(data, Save.profile, str(def.id), _prologue)
		if hint != "":
			return hint
		var top := Upgrades.total_text(def, Upgrades.max_level(def))
		return "Up to %s in total" % top if top != "" else ""
	var tot := Upgrades.total_text(def, to)
	return "%s in total" % tot if tot != "" else ""


## W7: overhaul desktop level-ups lay the cards side by side as tall cards.
func _tall_cards() -> bool:
	return overhaul and UiKit.wide


## W7: a card's evolution path as icons: weapon (+ partner) -> evolution, the
## pieces you already own lit (null if the card isn't part of one).
func _evo_path(id: String, accent: Color) -> Control:
	var ev: Dictionary = _evo_by_weapon.get(id, _evo_by_passive.get(id, {}))
	if ev.is_empty():
		return null
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 4)
	var parts := [str(ev.weapon)]
	if str(ev.get("requires", "")) != "":
		parts.append(str(ev.requires))
	for k in parts.size():
		var pid: String = parts[k]
		var pdef: Dictionary = world.upgrade_defs.get(pid, {})
		var got := world.owned.has(pid) or pid == id
		var ic := UiKit.glow_icon(pid, _card_kind(pdef)[1] if not pdef.is_empty() else accent, 46)
		ic.modulate.a = 1.0 if got else 0.4
		row.add_child(ic)
		var sep := UiKit.label("+" if k + 1 < parts.size() else ">", 22, Color(1, 1, 1, 0.6))
		sep.autowrap_mode = TextServer.AUTOWRAP_OFF
		sep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(sep)
	var eic := UiKit.glow_icon(str(ev.weapon), GameData.color(str(ev.get("color", "#ffd166"))), 58, true)
	row.add_child(eic)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 0)
	box.add_child(row)
	var nm := UiKit.label("Evolves into %s" % str(ev.name), 15, Color(pal.ui_accent, 0.85))
	nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(nm)
	return box


## Phone level-up cards: what this weapon turns into when maxed (the evolved
## icon and its name), so weapon cards don't all look alike. Null for other
## cards and for a weapon that has already evolved.
func _evo_goal(id: String) -> Control:
	if not _evo_by_weapon.has(id) or world.evolved.has(id):
		return null
	var ev: Dictionary = _evo_by_weapon[id]
	var col := GameData.color(str(ev.get("color", "#ffd166")))
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	var ic := UpgradeIcon.make(id, col, 40, true)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(ic)
	var need := str(ev.get("requires", ""))
	var text := "Evolves into %s" % str(ev.name) if need == "" else "With %s, evolves into %s" % [world.upgrade_defs[need].name, str(ev.name)]
	var l := UiKit.label(text, 18, pal.ui_accent)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.add_child(l)
	return row


## The pick: the chosen card pops, the others drop away, and its icon flies
## into the BUILD box before the next picker (or the run) continues.
func _pick_animated(id: String, card: Button) -> void:
	if _picking:
		return
	_picking = true
	var col: VBoxContainer = _levelup[1]
	for c in col.get_children():
		if c is HBoxContainer:
			for cc in c.get_children():
				if cc is Button:
					cc.disabled = true
	for c in _pick_keys:  # the cards and the Side Effect under them (B-033: it could still be taken mid-pick)
		if not is_instance_valid(c):
			continue
		c.disabled = true
		if c != card:
			var tw := c.create_tween().set_parallel(true)
			tw.tween_property(c, "modulate:a", 0.0, 0.16)
			tw.tween_property(c, "position:y", 60.0, 0.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	card.pivot_offset = card.size / 2.0
	var pop := card.create_tween()
	pop.tween_property(card, "scale", Vector2(1.06, 1.06), 0.1).set_trans(Tween.TRANS_SINE)
	pop.tween_property(card, "scale", Vector2.ONE, 0.12)
	Sfx.play("upgrade", 0.0, 1.05)
	Sfx.vibrate(25)
	# Icon flies to the BUILD box (HUD space = screen space).
	var icon_node: Control = card.find_child("Icon", true, false)
	var layer: Node = _levelup[0].get_parent()
	if icon_node != null and layer != null:
		var def: Dictionary = world.upgrade_defs[id]
		var fly := UpgradeIcon.make(id, _card_kind(def)[1], 108)
		fly.position = icon_node.get_global_rect().position
		fly.z_index = 10
		layer.add_child(fly)
		var dst := hud.build_rect().get_center() - Vector2(27, 27)
		var tw := fly.create_tween().set_parallel(true)
		tw.tween_property(fly, "position", dst, 0.34).set_delay(0.08).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		tw.tween_property(fly, "scale", Vector2(0.5, 0.5), 0.34).set_delay(0.08)
		tw.chain().tween_callback(fly.queue_free)
	await get_tree().create_timer(0.24).timeout
	_picking = false
	_pick(id)


## "Evolves with X" style hint for a level-up card, or "".
func _evolution_hint(id: String, next_level: int) -> String:
	if _evo_by_passive.has(id):
		var ev: Dictionary = _evo_by_passive[id]
		if not world.evolved.has(ev.weapon):
			return "* Max %s + this = %s" % [world.upgrade_defs[ev.weapon].name, ev.name]
	if _evo_by_weapon.has(id) and next_level == Upgrades.max_level(world.upgrade_defs[id]):
		var ev: Dictionary = _evo_by_weapon[id]
		if str(ev.requires) == "":
			return "* MAX: evolves into %s" % ev.name
		return "* MAX: + %s = %s" % [world.upgrade_defs[ev.requires].name, ev.name]
	return ""


# ------------------------------------------------------------------ chest

## The chest opening (ChestShow): it drops in, rattles, bursts, and throws
## each reward out to its card. A tap or a key skips ahead.
func _show_chest() -> void:
	_set_screen("chest")
	var rewards: Array = world.chest_rewards.duplicate()
	rewards.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.kind != "evolution" and b.kind == "evolution")  # the big one last
	_chest_fast = false
	_chest_cont = null
	Sfx.play("chest", 0.0)
	Sfx.vibrate(50)
	Analytics.event("chest_open", {"items": rewards.size(), "t": int(world.time)})
	var col: VBoxContainer = _chest[1]
	UiKit.clear(col)
	col.add_theme_constant_override("separation", 14)
	var rich := rewards.size() > 1
	for r in rewards:
		rich = rich or r.kind == "evolution"
	var title := UiKit.label("JACKPOT!" if rewards.size() >= 3 else "TREASURE!", 72 if rewards.size() >= 3 else 64, pal.gem_large)
	title.add_theme_constant_override("outline_size", 12)
	title.add_theme_color_override("font_outline_color", Color(0.15, 0.08, 0.02))
	title.z_index = 2  # the chest falls behind it
	col.add_child(title)
	var show := ChestShow.new()
	show.color = pal.ui_accent
	show.rich = rich
	show.custom_minimum_size = Vector2(600, 270 if UiKit.wide else 340)
	col.add_child(show)
	_chest_show = show
	var burst := MetaShop.Burst.new()
	burst.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	burst.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chest[0].add_child(burst)
	_chest[0].move_child(burst, 0)  # behind the cards: sparks never cover their text
	var side := UiKit.wide  # PC: the cards sit side by side under the chest
	var holder: BoxContainer = HBoxContainer.new() if side else VBoxContainer.new()
	holder.alignment = BoxContainer.ALIGNMENT_CENTER
	holder.add_theme_constant_override("separation", 16)
	col.add_child(holder)
	var cards: Array[PanelContainer] = []
	var icons: Array = []
	var accents: Array = []
	for r in rewards:
		var evo: bool = r.kind == "evolution"
		var key := "regen"
		var accent: Color = pal.gem_medium
		if evo:
			for ev in data.evolutions:
				if ev.id == r.id:
					key = ev.weapon
					accent = GameData.color(ev.color)
		elif r.kind == "upgrade":
			key = r.id
			accent = IconArt.color_for(world.upgrade_defs[r.id])
		elif r.kind == "item":
			accent = GameData.color(str(world.items.defs[r.id].color))
		var card := UiKit.panel(Color("#3a2a5e") if evo else Color("#2f2357"), Color.WHITE, 22, 16)
		var sb := UiKit._box(Color("#3a2a5e") if evo else Color("#2f2357"), 22, 16)
		sb.set_border_width_all(5 if evo else 3)
		sb.border_color = pal.ui_accent if evo else Color(accent, 0.85)
		card.add_theme_stylebox_override("panel", sb)
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var box: BoxContainer = VBoxContainer.new() if side else HBoxContainer.new()
		box.add_theme_constant_override("separation", 10 if side else 18)
		box.alignment = BoxContainer.ALIGNMENT_CENTER
		var ic: Control = ItemsScreen.Pic.make(str(r.id), 116.0) if r.kind == "item" else UiKit.glow_icon(key, accent, 104, evo)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		box.add_child(ic)
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		if evo:
			v.add_child(UiKit.chip("EVOLUTION!", pal.ui_accent, Color(0.1, 0.06, 0.15), 22))
		elif r.kind == "item":
			v.add_child(UiKit.chip("ITEM!", accent, Color(0.1, 0.06, 0.15), 22))
		var l := UiKit.label(("%s  Lv %d" % [r.name, r.level]) if r.kind == "upgrade" else str(r.name), 28 if side else 32, pal.ui_accent if evo else Color.WHITE)
		var sd := UiKit.label(str(r.desc), 20, Color(pal.text, 0.75))
		for text: Label in [l, sd]:
			text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if side else HORIZONTAL_ALIGNMENT_LEFT
			text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			text.custom_minimum_size = Vector2(270 if side else 390, 0)
			v.add_child(text)
		box.add_child(v)
		card.add_child(box)
		card.modulate.a = 0.0  # out of the chest one by one
		holder.add_child(card)
		cards.append(card)
		icons.append(ic)
		accents.append(pal.ui_accent if evo else accent)
	var cont := UiKit.button("CONTINUE  (SPACE)" if hud.show_keys else "CONTINUE", _close_chest, 110)
	cont.modulate.a = 0.0  # holds its place so nothing jumps when it appears
	cont.disabled = true
	col.add_child(cont)
	UiKit.fade_in(title)
	if not _chest[0].visible:
		_chest[0].visible = true
		_chest[0].modulate.a = 0.0
		_chest[0].create_tween().tween_property(_chest[0], "modulate:a", 1.0, 0.14)
	await show.opened
	await get_tree().create_timer(0.18).timeout
	for k in rewards.size():
		if not is_instance_valid(show) or not is_instance_valid(cards[k]) or not is_instance_valid(burst):
			return  # closed while it was still opening
		var card := cards[k]
		var evo: bool = rewards[k].kind == "evolution"
		if not _chest_fast:
			show.launch(card.get_global_rect().get_center(), accents[k])
			await get_tree().create_timer(ChestShow.ORB_S).timeout
		if not is_instance_valid(card) or not is_instance_valid(burst):
			return
		card.pivot_offset = card.size / 2.0
		card.scale = Vector2(0.4, 0.4)
		card.modulate.a = 1.0
		card.create_tween().tween_property(card, "scale", Vector2.ONE, 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		var ic: Control = icons[k]
		burst.emit(card.get_global_rect().get_center() - burst.global_position, accents[k], 44 if evo else 20, 1.4 if evo else 0.9)
		Sfx.play("chest_card", 0.0, 1.0 + 0.19 * k)
		Sfx.vibrate(40)
		ic.queue_redraw()
		if evo:
			Sfx.play("evolve", 0.0)
			Sfx.vibrate(150)
			view.add_shake(14.0)
			Analytics.event("evolution", {"id": rewards[k].id, "t": int(world.time)})
		await get_tree().create_timer(0.03 if _chest_fast else (0.55 if evo else 0.16)).timeout
	await get_tree().create_timer(0.35).timeout  # a mashed dash key must not close it unseen
	if is_instance_valid(cont) and is_instance_valid(show):
		cont.disabled = false
		cont.create_tween().tween_property(cont, "modulate:a", 1.0, 0.15)
		_chest_cont = cont
		KeyNav.first(cont)  # Enter/Space continue at once


## A tap or key while the chest opens: first to the burst, then everything.
func _chest_skip() -> void:
	if not is_instance_valid(_chest_show):
		return
	if _chest_show.is_open:
		_chest_fast = true
	else:
		_chest_show.skip()


func _close_chest() -> void:
	_chest[0].visible = false
	_chest_show = null
	UiKit.clear(_chest[1])  # the ChestShow stops with it (no sounds or work behind the run)
	for c in _chest[0].get_children():
		if c is MetaShop.Burst:
			c.queue_free()
	world.close_chest()
	if world.state == "levelup":
		_show_levelup()
	else:
		_set_screen("playing")


## Low HP (below juice.lowhp_frac): a heartbeat that speeds up as HP drops,
## each beat pulsing the HUD's red vignette.
var _hb_t := 0.0


func _update_heartbeat(delta: float) -> void:
	var j: Dictionary = bal.juice
	var frac := world.p_hp / maxf(world.p_max_hp, 1.0)
	var lim := float(j.get("lowhp_frac", 0.0))
	hud.low_hp = clampf(1.0 - frac / lim, 0.0, 1.0) if lim > 0.0 and world.p_hp > 0.0 and world.p_down <= 0.0 else 0.0
	if hud.low_hp <= 0.0:
		_hb_t = 0.0
		return
	_hb_t -= delta
	if _hb_t <= 0.0:
		_hb_t = lerpf(float(j.get("heartbeat_slow_s", 1.0)), float(j.get("heartbeat_fast_s", 0.5)), hud.low_hp)
		Sfx.play("heartbeat", 0.0)
		hud.beat()


## Evolution moment: a frozen ~1.8 s sequence (juice.evolution_seq_s). Charge:
## the screen dims, the camera pushes in, sparks rush into the glowing cell
## and a chime builds. Burst (juice.evolution_burst_s): white flash, rings,
## a spark explosion, heavy shake and impact. Then the evolution's icon, name
## and effect as a banner while the camera eases back. Input is ignored and
## the world doesn't step until it ends; several evolutions play in turn.
func _play_evolution_moments() -> void:
	if _evo_moments.is_empty() or not _evo_seq.is_empty():
		return
	var ev: Dictionary = _evo_moments.pop_front()
	var def: Dictionary = {}
	for e in data.evolutions:
		if e.id == ev.id:
			def = e
	_release_stick()
	_evo_seq = {"t": 0.0, "dur": float(bal.juice.get("evolution_seq_s", 1.8)), "burst": float(bal.juice.get("evolution_burst_s", 0.75)),
		"weapon": ev.weapon, "name": str(def.get("name", "EVOLVED")), "desc": str(def.get("desc", "")),
		"color": GameData.color(def.get("color", "#ffd166")), "fired": false}
	hud.evo_seq = _evo_seq
	hud.clear_toasts()  # nothing lingers behind the reveal (critic round 2)
	Sfx.play("upgrade", 0.0, 0.75)
	Sfx.vibrate(40)


func _tick_evolution(delta: float) -> void:
	var s := _evo_seq
	s.t = float(s.t) + delta
	view.evolution_seq(float(s.t), s)
	if not s.fired and s.t >= s.burst:
		s.fired = true
		view.evolution_moment(s.weapon)
		Sfx.play("evolve", 0.0, 0.9)
		if overhaul:  # S5: the reveal plays the new weapon's own sound too
			Sfx.play(str({"bolt": "storm", "orbit": "wall", "nova": "fever", "chain": "neural"}.get(s.weapon, "evolve")), 0.0)
		Sfx.play("bomb", 0.0, 0.8)
		Sfx.vibrate(220)
	if s.t >= s.dur:
		_evo_seq = {}
		hud.evo_seq = {}
		view.evolution_seq(-1.0, {})


## Level-ups wait behind the UPGRADE button (his call: popups annoy). A new
## player who never presses it levels and dies with one weapon, so until they
## have pressed it once, a waiting level-up opens by itself: the first few at
## once, after that (or after "Pick later") only when it has waited a while.
const AUTO_UPGRADE_S := 1.5  # the first one
const AUTO_UPGRADE_GAP_S := 5.0  # the next quick ones: time to play in between
const AUTO_UPGRADE_PATIENT_S := 15.0
const AUTO_UPGRADE_QUICK := 4
var _bank_wait := 0.0


func _knows_upgrade() -> void:
	if not bool(Save.profile.settings.get("used_upgrade", false)):
		Save.profile.settings["used_upgrade"] = true
		Save.write()


func _auto_upgrade(delta: float) -> void:
	if not campaign or screen != "playing" or world.pending_levelups <= 0 or not _evo_seq.is_empty() \
			or bool(Save.profile.settings.get("used_upgrade", false)):
		_bank_wait = 0.0
		return
	_bank_wait += delta
	var opened := int(Save.profile.settings.get("auto_upgrades", 0))
	var wait := AUTO_UPGRADE_S if opened == 0 else AUTO_UPGRADE_GAP_S
	if _bank_wait >= (wait if opened < AUTO_UPGRADE_QUICK else AUTO_UPGRADE_PATIENT_S):
		_bank_wait = 0.0
		Save.profile.settings["auto_upgrades"] = opened + 1
		_open_banked()


## Opens the picker for a banked level-up (UPGRADE button, E or Tab).
func _open_banked() -> void:
	if screen == "playing" and world.open_banked():
		_release_stick()
		_show_levelup()


func _later() -> void:
	if _picking:
		return  # a card is already on its way (Back/Esc during the pick animation applied it to a closed level-up; QA Q4)
	if not bool(Save.profile.settings.get("used_upgrade", false)):  # they asked for room: be patient from now
		Save.profile.settings["auto_upgrades"] = maxi(int(Save.profile.settings.get("auto_upgrades", 0)), AUTO_UPGRADE_QUICK)
	world.close_levelup()
	_levelup[0].visible = false
	_set_screen("playing")


## Card entrance: fade and scale in, staggered.
func _pop_in(c: Control, delay: float) -> void:
	c.modulate.a = 0.0
	c.scale = Vector2(0.9, 0.9)
	c.resized.connect(func() -> void: c.pivot_offset = c.size / 2.0)
	var tw := c.create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(c, "modulate:a", 1.0, 0.18).set_delay(delay)
	tw.tween_property(c, "scale", Vector2.ONE, 0.25).set_delay(delay)


func _pick(id: String) -> void:
	if world.state != "levelup" or not world.offers.has(id):
		return  # B-012: a card from an earlier set of offers (a second click as the next level-up opened)
	world.choose_upgrade(id)
	Analytics.event("upgrade_pick", {"id": id, "level": world.owned[id], "t": int(world.time)})
	if world.state == "levelup":
		_show_levelup()
	else:
		_levelup[0].visible = false
		_set_screen("playing")


func _reroll() -> void:
	if world.free_reroll():  # Lab: Free Rerolls
		_show_levelup()
		return
	Ads.show_rewarded("reroll", func(ok: bool) -> void:
		if ok:
			world.reroll_offers()
		_show_levelup())


# ------------------------------------------------------------ death / end

## The stage boss's body breaks apart: the moment the stage is won.
func _on_boss_broke() -> void:
	if screen in ["menu", "results"]:
		return  # (paused mid-beat: the banner waits for the dish to come back)
	hitstop = maxf(hitstop, 0.06)
	hud.toast("STAGE CLEARED!", pal.ui_accent, 2.0, 84.0)
	Sfx.play("mega", 0.0)
	Sfx.play("bomb", 0.0, 0.8)
	Sfx.play("chest", 0.0, 1.3)
	Sfx.vibrate(160)


func _on_death() -> void:
	_set_screen("dead")
	Analytics.event("death", {"t": int(world.time), "level": world.level, "cause": world.death_cause})
	# Nucleus mode: the run ends with the nucleus (the player respawns), so
	# there is nothing to revive (a nucleus-repair ad comes in step 3).
	var can_revive := _daily.is_empty() and not world.def_on and world.revives_used < int(bal.revive.max_per_run) and Ads.is_rewarded_available()
	if not can_revive:
		_show_results(world.free_mode)  # losing the nucleus in Free Mode is still a won run
		return
	var col: VBoxContainer = _dead[1]
	UiKit.clear(col)
	col.add_child(UiKit.label("YOU WERE CONSUMED", 48, pal.player_hurt))
	col.add_child(UiKit.label("Survived %s" % UiKit.fmt_time(world.time), 32))
	col.add_child(UiKit.button("REVIVE  (watch ad)", _revive, 130))
	col.add_child(UiKit.button("No thanks", func() -> void: _show_results(false), 80))
	UiKit.reveal(_dead)


func _revive() -> void:
	Ads.show_rewarded("revive", func(ok: bool) -> void:
		if not ok:
			return
		world.revive()
		view.player_popped = false
		view.consume(world.events)
		world.events.clear()
		_dead[0].visible = false
		_set_screen("playing"))


var _stars_new: Array = []  # round 2: stars this run earned (goal indices) and their gold
var _stars_gold := 0


func _show_results(won: bool) -> void:
	if not _daily.is_empty():
		_finish_daily()
		return
	_hide_all()
	_set_screen("results")
	if won:
		Sfx.play_music("ending")
	_results_gold = world.run_gold_now(won)
	_results_doubled = false
	_stars_new = []
	_stars_gold = 0
	if campaign and int(world.bal.get("stage", -1)) >= 0:  # round 2: stage stars (gold on top of the run's)
		var sr := Campaign.record(Save.profile, data, int(world.bal.stage), {"won": won, "hp_frac": world.p_hp / maxf(world.p_max_hp, 1.0),
			"boss_fight_s": world.boss_kill_t - world.boss_spawn_t if world.boss_kill_t >= 0.0 and world.boss_spawn_t >= 0.0 else -1.0})
		_stars_new = sr.new
		_stars_gold = int(sr.gold)
		_results_gold += _stars_gold
		for si in _stars_new:
			Analytics.event("stage_star", {"stage": int(world.bal.stage) + 1, "star": int(si) + 1})
	# Progress tracking: lifetime stats, per-mode records, achievements and
	# leaderboard submissions (local stub until Play Games is connected).
	var mid: String = _current_mode().id
	var prev_best := int(Save.profile.record(mid).get("best_score", 0))
	var prev_time := float(Save.profile.record(mid).get("best_time", 0.0))
	var prev_runs := int(Save.profile.record(mid).get("runs", 0))
	var prev_cleared := Save.profile.virulence_cleared(mid)
	_summary = Progression.run_summary(world, won, mid, data.online.score)
	var had_cosmetics := Cosmetics.earned_ids(data.cosmetics, Save.profile)
	_new_achievements = Save.profile.record_run(_summary, data.online.achievements, Save.now(), data.lab.genes)
	_new_cosmetics = Cosmetics.newly_earned(data.cosmetics, had_cosmetics, Cosmetics.earned_ids(data.cosmetics, Save.profile))
	# Daily missions: progress from this run; finished ones pay their gold now.
	_missions_done = [] if stages_build and not _feature_open("dailies") else Missions.record_run(Save.profile, _missions_cfg(), _summary, _today(), _mission_modes(), Save.now(), _missions_ctx())
	for md in _missions_done:
		Analytics.event("mission_done", {"id": str(md.id).get_slice(":", 0), "reward": int(md.reward)})
	if _missions_done.any(func(md: Dictionary) -> bool: return str(md.get("cosmetic", "")) != "" and bool(md.get("paid", true))):  # a daily's style shows as NEW STYLE too
		_new_cosmetics = Cosmetics.newly_earned(data.cosmetics, had_cosmetics, Cosmetics.earned_ids(data.cosmetics, Save.profile))
	_virulence_cleared = 0
	if won and Save.profile.virulence_cleared(mid) > prev_cleared:
		_virulence_cleared = Save.profile.virulence_cleared(mid)
		Save.profile.set_virulence(mid, _virulence_cleared + 1)  # next run defaults to the new level
		if campaign:
			var uw := str(GameData.stage_def(data, _virulence_cleared - 1).get("unlock_weapon", ""))
			if uw != "":
				Save.profile.settings["fresh_weapon"] = uw  # first card of the next run: try the new toy
	_new_best = int(_summary.score) > prev_best
	# W7: personal bests worth a fanfare (not on a mode's very first run: everything is a best then).
	_pbs = []
	if campaign:
		view.player_popped = true  # the cell doesn't float between the results columns (critic round 3)
	if overhaul and prev_runs > 0 and not campaign:  # (the campaign's measure is its stars; best times were Classic-wide)
		if _new_best:
			_pbs.append("BEST SCORE")
		if not world.def_on and world.time > prev_time + 0.5 and not won:
			_pbs.append("LONGEST RUN")
		if world.best_streak > _life_best_streak and world.best_streak >= 10:
			_pbs.append("BEST STREAK x%d" % world.best_streak)
	Online.report_run(_summary, data.online.leaderboards, _new_achievements)
	if _army_rec != null:
		Army.store(Save.profile.settings, _army_rec.finish(world, won, Cosmetics.look(data.cosmetics, Save.profile)), bal.army)
		_army_rec = null
	# The run's gold is credited and saved right away (the coin animation
	# later is only for show), so a killed app or an ad can't lose it.
	Save.profile.add_gold(_results_gold, Save.now())
	Save.write()
	Analytics.event("run_end", {"won": won, "t": int(world.time), "level": world.level, "kills": world.kills, "gold": _results_gold, "elites": world.elites_killed, "chests": world.chests_opened, "evolutions": world.evolved.size(), "dashes": world.dashes, "infected": snappedf(world.terr.infected_fraction(), 0.01) if world.terr != null else -1.0, "conversions": world.conversions, "mode": _current_mode().id, "virulence": int(world.bal.get("virulence", 1))})
	_build_results(won)


## Results: headline, a stats card, then score and gold counting up with
## ticks; NEW BEST stamps in and new achievements pop in one by one.
## `gold_from` lets the double-gold ad count from the old total.
func _build_results(won: bool, animate: bool = true, gold_from: int = 0) -> void:
	var col: VBoxContainer = _results[1]
	UiKit.clear(col)
	var t := 0.25 if animate else 0.0
	var unlocks := _unlock_items(campaign and _virulence_cleared > 0) if overhaul and not _prologue else []
	# A phone page with unlock cards keeps the rest short, so nothing shrinks.
	var tight := not landscape and not unlocks.is_empty()
	col.add_theme_constant_override("separation", 9 if tight else 12)
	# Outcome banner: a glossy ribbon (gold on a win, dark red on a loss).
	var head := ("DISH CURED!" if world.cured else "YOU SURVIVED!") if won else "RUN OVER"
	if world.def_on:
		head = "NUCLEUS DEFENDED!" if won and not world.free_mode else ("FREE MODE OVER" if world.free_mode else "NUCLEUS LOST")
	var vl := int(world.bal.get("virulence", 1))
	var stage_k := int(world.bal.get("stage", -1))
	if campaign and stage_k >= 0:
		head = ("FINAL STAGE CLEARED!" if _is_final_stage(stage_k) else "STAGE CLEARED!") if won else "RUN OVER"
	# A title, not a box: a filled banner read as one more button (critic).
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", -4)
	var title := UiKit.display(UiKit.label(head, 54 if tight else 62, pal.ui_accent if won else Color("#ff5a7a")), 14)  # (clear of the wallet)
	bv.add_child(title)
	var sub_text := "%s  ·  %s %d" % [str(_current_mode().name).to_upper(), str(data.difficulty.name).to_upper(), vl]
	if campaign and stage_k >= 0:
		sub_text = "STAGE %d  ·  %s" % [stage_k + 1, str(GameData.stage_def(data, stage_k).get("name", ""))]
	var sub := UiKit.display(UiKit.label(sub_text, 20, Color(1, 1, 1, 0.75)), 4)
	bv.add_child(sub)
	col.add_child(bv)
	if campaign and stage_k >= 0 and won and overhaul:  # critic round 6: the boss you beat, stamped CURED
		var holder := Control.new()
		holder.custom_minimum_size = Vector2(0, 132 if tight else 176)
		var face_px := 216.0 if tight else 280.0
		var face := _boss_portrait(GameData.stage_def(data, stage_k), true, face_px)
		holder.add_child(face)
		holder.resized.connect(func() -> void: face.position = Vector2(holder.size.x / 2.0 - face_px / 2.0, -34.0 if tight else -44.0))  # clear of the title above
		var stamp := PanelContainer.new()  # a rubber stamp slapped across her corner
		var ink := UiKit._box(Color(0.03, 0.14, 0.07, 0.94), 12, 12)
		ink.set_border_width_all(5)
		ink.border_color = Color("#7cff9b")
		stamp.add_theme_stylebox_override("panel", ink)
		var word := UiKit.display(UiKit.label("CURED", 40, Color("#7cff9b")), 4)
		word.autowrap_mode = TextServer.AUTOWRAP_OFF
		stamp.add_child(word)
		holder.add_child(stamp)
		stamp.rotation = -0.22
		holder.resized.connect(func() -> void: stamp.position = Vector2(holder.size.x / 2.0 + 36.0, 76.0 if tight else 108.0))  # below her eyes
		if animate:
			stamp.modulate.a = 0.0
			var stw := stamp.create_tween()
			stw.tween_interval(t + 0.35)
			stw.tween_callback(func() -> void:
				stamp.modulate.a = 1.0
				stamp.scale = Vector2(1.9, 1.9)
				Sfx.play("crunch", 0.0)
				Sfx.vibrate(40))
			stw.tween_property(stamp, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		col.add_child(holder)
	if campaign and stage_k >= 0 and won:  # round 2: the stage's stars, new ones popping in
		var stars := StarRow.make(Campaign.stars_of(Save.profile, str(GameData.stage_def(data, stage_k).id)), 46.0, _stars_new if animate else [], t + 0.5)
		stars.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		col.add_child(stars)
		var have := Campaign.stars_of(Save.profile, str(GameData.stage_def(data, stage_k).id))
		var goals := Campaign.goals(data)
		var grow := HBoxContainer.new()
		grow.alignment = BoxContainer.ALIGNMENT_CENTER
		grow.add_theme_constant_override("separation", 18)
		for gi in goals.size():  # which goals, and what the new ones paid (drawn stars: no glyph font needed)
			var got: bool = gi < have.size() and have[gi]
			var item := HBoxContainer.new()
			item.add_theme_constant_override("separation", 6)
			item.add_child(StarRow.make([got], 18.0))
			var gl := UiKit.label(str(goals[gi].get("short", goals[gi].text)) + (("  +%d" % Campaign.star_gold(data, stage_k)) if _stars_new.has(gi) else ""), 18, pal.ui_accent if _stars_new.has(gi) else Color(pal.text, 0.8 if got else 0.5))
			gl.autowrap_mode = TextServer.AUTOWRAP_OFF
			item.add_child(gl)
			grow.add_child(item)
		col.add_child(grow)
		if won and world.boss_kill_t >= 0.0 and world.boss_spawn_t >= 0.0:  # (critic round 5: the win said less than a loss)
			var bdn := str(GameData.stage_def(data, stage_k).get("boss", {}).get("name", "The boss")).capitalize()
			var bk := UiKit.display(UiKit.label("%s down in %s" % [bdn, UiKit.fmt_time(world.boss_kill_t - world.boss_spawn_t)], 22, Color("#7cff9b")), 4)
			col.add_child(bk)
	if animate and not _pbs.is_empty():  # W7: personal-best fanfare
		col.add_child(_pb_ribbon(t + 0.5))
	# Stat tiles: big numbers that count up.
	var tiles := [["TIME", world.time, "time"], ["KILLS", world.kills, "int"], ["LEVEL", world.level, "int"]]
	if world.terr != null:
		tiles.append([GameData.text(bal, "INFECTED"), roundi(world.terr.infected_fraction() * 100.0), "pct"])
	if world.conv_on:
		tiles.append(["CONVERTED", world.conversions, "int"])
	if world.def_on:
		if world.free_mode:
			tiles.append(["FREE WAVE", world.wave, "int"])
		else:
			tiles.append(["WAVES", world.waves_cleared, "int"])
		tiles.append(["TOWERS", world.towers_built, "int"])
	var grid := GridContainer.new()
	grid.columns = tiles.size() if tiles.size() <= 4 else 3
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	var ti := 0
	for tile in tiles:
		grid.add_child(_stat_tile(tile[0], float(tile[1]), tile[2], t + 0.08 * ti if animate else -1.0))
		ti += 1
	col.add_child(grid)
	if campaign and stage_k >= 0 and not won:
		col.add_child(_stage_progress_card(stage_k))  # how close you got to the boss (and her HP if you met her)
	var hl: Control = null if tight and won else _highlights_card(animate, tight)
	if hl != null:
		col.add_child(hl)
	var daily_bars := _dailies_open() and Missions.is_v2(_missions_cfg())
	if daily_bars and won and UiKit.wide:  # desktop: a win's right column is full of unlocks, the bars sit left
		var bars := _daily_progress_card(not unlocks.is_empty())  # (the full card shrank the page)
		if bars != null:
			col.add_child(bars)
	if overhaul and not stages_build:  # (not the campaign's side modes: too long for a phone)
		col.add_child(_story_card(won, animate))
	# Score (counts up), NEW BEST stamp.
	var score_row := HBoxContainer.new()
	score_row.alignment = BoxContainer.ALIGNMENT_CENTER
	score_row.add_theme_constant_override("separation", 14)
	var score := UiKit.label("", 44, Color.WHITE)
	score.autowrap_mode = TextServer.AUTOWRAP_OFF
	score_row.add_child(score)
	if not campaign:  # stars are the campaign's measure (critic round 2: a bare SCORE meant nothing)
		col.add_child(score_row)
	var score_v := int(_summary.score)
	if animate:
		UiKit.count_up(score, 0, score_v, 1.1, "SCORE %d", t, 1.0)
	else:
		score.text = "SCORE %d" % score_v
	if _new_best:
		var best := UiKit.chip("NEW BEST!", pal.ui_accent, Color(0.1, 0.06, 0.15), 24)
		score_row.add_child(best)
		if animate:
			best.modulate.a = 0.0
			best.resized.connect(func() -> void: best.pivot_offset = best.size / 2.0)
			var tw := best.create_tween()
			tw.tween_interval(t + 1.15)
			tw.tween_callback(func() -> void:
				best.modulate.a = 1.0
				best.scale = Vector2(1.8, 1.8)
				best.rotation = -0.15
				Sfx.play("upgrade", 0.0)
				Sfx.vibrate(40))
			tw.tween_property(best, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.parallel().tween_property(best, "rotation", 0.0, 0.25)
	# Rewards card: gold (counts up; flies to the wallet on collect), Genes,
	# and the Virulence result.
	var rewards := UiKit.panel(Color("#2a1f52"), Color(pal.ui_accent, 0.35), 22, 16)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 8)
	var cap := UiKit.display(UiKit.label("REWARDS", 18, Color(pal.text, 0.6)), 0)
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	rv.add_child(cap)
	var gold_row := HBoxContainer.new()
	gold_row.alignment = BoxContainer.ALIGNMENT_CENTER
	gold_row.add_theme_constant_override("separation", 10)
	var gold_icon := UpgradeIcon.make("gold", pal.gem_large, 52)
	gold_row.add_child(gold_icon)
	var gold := UiKit.label("", 52, pal.gem_large)
	gold.autowrap_mode = TextServer.AUTOWRAP_OFF
	# Fixed width = the widest the count-up gets, so the row stays centred and
	# never reflows while the number changes.
	var gw := gold.get_theme_font("font").get_string_size("+%d gold" % maxi(_results_gold * 2, 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 52).x
	gold.custom_minimum_size = Vector2(gw + 8.0, 0)
	gold.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	gold_row.add_child(gold)
	rv.add_child(gold_row)
	var extra := HBoxContainer.new()
	extra.alignment = BoxContainer.ALIGNMENT_CENTER
	extra.add_theme_constant_override("separation", 10)
	if Save.profile.last_genes > 0 and (not campaign or _feature_open("lab")):  # Genes feed the Lab
		extra.add_child(UiKit.chip("+%d GENES" % Save.profile.last_genes, LabScreen.GENE, Color(0.04, 0.12, 0.08), 22))
	if _virulence_cleared > 0 and not campaign:
		var txt := "V%d CLEARED!" % _virulence_cleared
		if _virulence_cleared < Profile.MAX_VIRULENCE:
			txt += "  V%d UNLOCKED" % (_virulence_cleared + 1)
		extra.add_child(UiKit.chip(txt, Color("#ff5a7a"), Color(0.1, 0.04, 0.08), 22))
	if extra.get_child_count() > 0:
		rv.add_child(extra)
	# Campaign: the small stuff (new menu pages, achievements) is one line, not a card each.
	if campaign:
		var also: Array = []
		if _virulence_cleared > 0:
			for f in Campaign.features_at(data, _virulence_cleared):
				if str(f.kind) == "menu":
					also.append(str(f.name).capitalize())
		if not also.is_empty():
			var al := UiKit.label("Also unlocked: " + " · ".join(also), 19, Color(pal.text, 0.75))
			rv.add_child(al)
	elif not overhaul and not _new_achievements.is_empty():
		var flow := HFlowContainer.new()
		flow.alignment = FlowContainer.ALIGNMENT_CENTER
		flow.add_theme_constant_override("h_separation", 8)
		flow.add_theme_constant_override("v_separation", 8)
		var k := 0
		for a in _new_achievements:
			var ach := UiKit.chip("Achievement: %s" % a.name, Color(pal.gem_medium, 0.9), Color(0.08, 0.05, 0.12), 19)
			flow.add_child(ach)
			if animate:
				UiKit.fade_in(ach, t + 1.3 + 0.2 * k)
			k += 1
		rv.add_child(flow)
	if not unlocks.is_empty():
		var few := campaign and int(Save.profile.stats.runs) <= 3
		if few:  # the most useful first: weapon and modes, cell, trophies (they pay gold), then styles
			unlocks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return UNLOCK_ORDER.find(str(a.kind)) < UNLOCK_ORDER.find(str(b.kind)))
		rv.add_child(_unlock_cards(unlocks, animate, t, few))
	if overhaul and not _prologue and _new_achievements.is_empty():
		var nt := _next_trophy_row()
		if nt != null:
			rv.add_child(nt)
	# New cosmetics (challenge/prestige unlocks): equip them in STYLE.
	if not _new_cosmetics.is_empty() and not overhaul:
		var cflow := HFlowContainer.new()
		cflow.alignment = FlowContainer.ALIGNMENT_CENTER
		cflow.add_theme_constant_override("h_separation", 8)
		cflow.add_theme_constant_override("v_separation", 8)
		var ck := 0
		for nm in _style_chip_names():
			var chip := UiKit.chip("NEW STYLE: %s" % nm, Color("#ff7ac8"), Color(0.1, 0.04, 0.1), 19)
			cflow.add_child(chip)
			if animate:
				UiKit.fade_in(chip, t + 1.5 + 0.2 * ck)
			ck += 1
		rv.add_child(cflow)
	# Daily missions this run finished (their gold is already in the wallet).
	if not _missions_done.is_empty() and _dailies_open() and not daily_bars:
		var mflow := HFlowContainer.new()
		mflow.alignment = FlowContainer.ALIGNMENT_CENTER
		mflow.add_theme_constant_override("h_separation", 8)
		mflow.add_theme_constant_override("v_separation", 8)
		var mk := 0
		for md in _missions_done:
			var label := "DAILY BONUS +%d gold" % int(md.reward) if str(md.id) == "all" else "MISSION: %s  +%d" % [md.text, int(md.reward)]
			if not bool(md.get("paid", true)):  # WD: claimed on the Dailies page
				label = "DAILY DONE: %s  (claim it in Dailies)" % (md.text if str(md.id) != "all" else "all of today's, bonus")
			if int(md.get("genes", 0)) > 0 and bool(md.get("paid", true)):
				label += "  +%d Genes" % int(md.genes)
			if str(md.get("cosmetic", "")) != "" and bool(md.get("paid", true)):
				label += "  +%s" % str(Cosmetics.find(data.cosmetics, str(md.cosmetic)).get("name", "style"))
			var mchip := UiKit.chip(label, Color("#7cff9b"), Color(0.03, 0.12, 0.06), 19)
			mflow.add_child(mchip)
			if animate:
				UiKit.fade_in(mchip, t + 1.6 + 0.2 * mk)
			mk += 1
		rv.add_child(mflow)
	rewards.add_child(rv)
	var after_rewards: Control = _daily_progress_card(tight or (landscape and unlocks.size() > 4)) if daily_bars and not (won and UiKit.wide) else null
	var split_at := col.get_child_count()  # desktop: rewards and what's next go in the right column
	col.add_child(rewards)
	if after_rewards != null:
		col.add_child(after_rewards)
	if not landscape:  # phone: the rewards come first (a win: right under the stars)
		var before: Control = grid if won else hl
		if before != null:
			col.move_child(rewards, before.get_index())
	# "What next": one or two concrete goals, so PLAY AGAIN has a reason.
	var goals := _next_goals(won) if not stages_build else []
	if not goals.is_empty():
		var gp := UiKit.panel(Color(0.08, 0.05, 0.14, 0.6), Color(1, 1, 1, 0.08), 18, 12)
		var gv := VBoxContainer.new()
		gv.add_theme_constant_override("separation", 4)
		var gcap := UiKit.display(UiKit.label("NEXT", 18, Color(pal.text, 0.55)), 0)
		gcap.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		gv.add_child(gcap)
		for gtxt in goals:
			var gl := UiKit.label(gtxt, 22, Color.WHITE)
			gl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			gv.add_child(gl)
		gp.add_child(gv)
		col.add_child(gp)
		if animate:
			UiKit.fade_in(gp, t + 1.8)
	_results_gold_icon = gold_icon
	# Wallet (top-right): the run's gold flies into it on collect.
	if is_instance_valid(_results_wallet):
		_results_wallet.queue_free()
	var wallet := _gold_pill(Save.gold - _results_gold)  # shows the wallet before this run's gold flies in
	_menu_gold_seen = Save.gold  # the results screen already counts this run's gold in
	wallet.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	wallet.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	wallet.offset_left = -28.0
	wallet.offset_right = -28.0
	wallet.offset_top = 30.0
	_results[0].add_child(wallet)
	_results_wallet = wallet
	_results_gold_label = gold
	_results_gold_tween = null
	_results_flown = false
	if _results_gold > 0:  # no press needed: "0" beside "+31 gold" read as not paid
		var wid := wallet.get_instance_id()  # (ids, not nodes: a lambda holding a freed node logs an error when you leave early)
		get_tree().create_timer(t + (2.0 if animate or gold_from > 0 else 0.2)).timeout.connect(func() -> void:
			if _results[0].visible and is_instance_valid(_results_wallet) and _results_wallet.get_instance_id() == wid and is_instance_valid(_results_gold_icon) and not _collecting and not _results_flown:
				_results_flown = true
				_gold_fly_in(_results_gold, false))
	if animate or gold_from > 0:
		_results_gold_tween = UiKit.count_up(gold, gold_from, _results_gold, 0.9, "+%d gold", t + (0.6 if animate else 0.0), 1.3)
	else:
		gold.text = "+%d gold" % _results_gold
	if not _results_doubled and Ads.is_rewarded_available() and Onboarding.ads_allowed(data, Save.profile):
		col.add_child(UiKit.button("DOUBLE GOLD  (watch ad)", func() -> void:
			Ads.show_rewarded("double_gold", func(ok: bool) -> void:
				if ok and not _results_doubled:
					_results_doubled = true
					var before := _results_gold
					_results_gold *= 2
					Save.profile.add_gold(_results_gold - before, Save.now())  # the bonus is saved at once too
					Save.write()
					_build_results(won, false, before)
				else:
					_build_results(won, false)), 96, "positive"))
	var again_text := "PLAY AGAIN"
	var again_fn := _collect.bind(true)
	if campaign and stage_k >= 0:
		if won and stage_k + 1 < _stages_open():
			again_text = "NEXT: %s" % str(GameData.stage_def(data, stage_k + 1).get("name", "STAGE")).to_upper()
			again_fn = func() -> void:
				_select_stage(stage_k + 1)
				_collect(true)
		elif not won:
			again_text = "TRY AGAIN"
	elif _side != "" and won:  # a side mode: name the level PLAY AGAIN starts
		again_text = "PLAY %s %d" % [str(data.difficulty.name).to_upper(), Save.profile.virulence_selected(_side)]
	var chest_due := campaign and won and stage_k >= 0 and Items.chests_waiting(Save.profile, data, _stages_cleared()).has(stage_k)
	var again := KeyNav.first(UiKit.button("OPEN YOUR CHEST" if chest_due else again_text, again_fn if not chest_due else func() -> void: pass, 120, "primary"))
	if chest_due:  # first the prize, then the way on: the same button
		var due := [true]
		again.pressed.connect(func() -> void:
			if _collecting or (_chest_pop != null and is_instance_valid(_chest_pop[0]) and _chest_pop[0].visible):
				return
			if not due[0]:
				again_fn.call()
				return
			due[0] = false
			_open_victory_chest(stage_k, func() -> void:
				if is_instance_valid(again):
					again.text = again_text
					KeyNav.first(again)
				if _results_flown and is_instance_valid(_results_wallet):
					(_results_wallet.find_children("*", "Label", true, false)[0] as Label).text = str(Save.gold)
				_menu_gold_seen = Save.gold))
	again.add_theme_font_size_override("font_size", UiKit.fs(44))
	col.add_child(again)
	if campaign and won:  # round 6: the way on glows (brightness, so it never fights the press squash)
		var glow := again.create_tween().set_loops()
		glow.tween_property(again, "modulate", Color(1.18, 1.18, 1.18), 0.55).set_trans(Tween.TRANS_SINE).set_delay(1.2)
		glow.tween_property(again, "modulate", Color.WHITE, 0.55).set_trans(Tween.TRANS_SINE)
	if campaign and Save.gold >= _cheapest_upgrade():  # spend the gold first (also after a win: the next stage is a wall without it)
		var ub := UiKit.button("UPGRADES", func() -> void:
			if _collecting:
				return  # a double click must not open the shop over the results
			_collect(false, _show_shop), 84, "secondary")
		col.add_child(ub)
		var ready := _affordable_upgrades()
		_badge(ub, "%d READY" % ready if ready <= 5 else "READY")  # (critic round 4: say what the gold buys; "12 READY" after one death read as homework)
	var menu := _text_button("Menu", _collect.bind(false))
	col.add_child(menu)
	_two_columns(col, split_at)
	if not _results[0].visible:
		UiKit.reveal(_results)


## Results: where today's three missions stand after this run.
## What this run unlocked, as picture cards (overhaul builds): the new weapon,
## cell, styles and trophy tiers. Each is {kind, name, icon, accent}.
const UNLOCK_ORDER := ["NEW WEAPON", "UNLOCKED", "NEW CELL", "TROPHY", "NEW STYLE"]


func _unlock_items(stage_clear: bool) -> Array:
	var out := []
	var px := 76.0 if landscape else 62.0
	if stage_clear:
		var uw := str(GameData.stage_def(data, _virulence_cleared - 1).get("unlock_weapon", ""))
		if uw != "":
			var wd := Arsenal.def_of(data.upgrades, uw)
			out.append({"kind": "NEW WEAPON", "name": str(wd.get("name", uw)), "accent": Color("#7cff9b"),
				"icon": UiKit.glow_icon(str(wd.get("icon", uw)), IconArt.color_for(wd), int(px))})
		for f in Campaign.features_at(data, _virulence_cleared):
			if str(f.kind) != "menu":
				var icons := {"dailies": "chest", "handbook": "handbook", "lab": "lab", "infection": "mode_swarm", "stasis": "stasis"}
				out.append({"kind": "UNLOCKED", "name": str(f.name), "accent": pal.ui_accent,
					"icon": UiKit.glow_icon(str(icons.get(str(f.id), "star")), pal.ui_accent, int(px))})
	var look := Cosmetics.look(data.cosmetics, Save.profile)
	var sets := {}
	for it in _new_cosmetics:
		var icon: Control
		if str(it.get("cat", "")) == "shape":
			var cell := CellIcon.new()
			cell.shape = str(it.look.get("shape", ""))
			cell.skin = look.get("skin", {})
			cell.custom_minimum_size = Vector2(px, px)
			icon = cell
		else:
			var key := str(it.get("set", it.get("id", it.name)))
			if sets.has(key):
				continue  # one card for a set of weapon styles
			sets[key] = true
			icon = TrophyScreen.swatch(it, px / 90.0, look, pal)
		var cell_card := str(it.get("cat", "")) == "shape"
		out.append({"kind": "NEW CELL" if cell_card else "NEW STYLE", "name": str(it.name), "accent": Color("#ff7ac8"), "icon": icon})
	var medals := Trophies.list(data.online)
	for a in _new_achievements:
		var f := Trophies.find(medals, str(a.id))
		if not f.is_empty():
			out.append({"kind": "TROPHY", "name": str(f.tier.def.name), "accent": MedalArt.metal_color(f.tier.metal), "gold": int(f.tier.gold),
				"icon": MedalArt.Medal.make(f.trophy.emblem, GameData.color(f.trophy.color), f.tier.metal, px - 2.0)})
	return out


## The cards, popping in one at a time, and where the trophy gold waits.
## `few`: a new player's first runs show three and count the rest (a wall of
## six cards after a first death hid the gold and the TRY AGAIN).
func _unlock_cards(items: Array, animate: bool, t: float, few: bool = false) -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	var flow := HFlowContainer.new()
	flow.alignment = FlowContainer.ALIGNMENT_CENTER
	flow.add_theme_constant_override("h_separation", 8)
	flow.add_theme_constant_override("v_separation", 8)
	# Up to five cards share one row; more wrap four to a row.
	var room := 484.0 if landscape else 552.0  # inside the rewards panel
	var width := floorf(minf(172.0, (room - 8.0 * (items.size() - 1)) / items.size())) if items.size() <= 5 else floorf((room - 24.0) / 4.0)
	var narrow := width < 125.0
	var shown := items.size() if items.size() <= 8 else 7
	if few and items.size() > 3:
		shown = 3
		width = 156.0
		narrow = false
	var gold := 0
	for it in items:
		gold += int(it.get("gold", 0))
	for k in items.size():
		var it: Dictionary = items[k]
		if k >= shown:
			it.icon.free()
			continue
		var card := PanelContainer.new()
		var sb := UiKit._box(Color(it.accent.darkened(0.78), 0.97), 16, 4 if narrow else 8)
		sb.set_border_width_all(3)
		sb.border_color = it.accent
		card.add_theme_stylebox_override("panel", sb)
		card.custom_minimum_size.x = width
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 0)
		card.add_child(cv)
		var art := CenterContainer.new()
		art.custom_minimum_size = Vector2(0, 94 if landscape else 78)
		art.add_child(it.icon)
		cv.add_child(art)
		var tag := UiKit.label(str(it.kind).replace("NEW ", "") if narrow else it.kind, 13, it.accent.lightened(0.25))
		tag.autowrap_mode = TextServer.AUTOWRAP_OFF
		cv.add_child(tag)
		var fsize := UiKit.fs(16 if narrow else 19)
		var room_x := width - (8.0 if narrow else 16.0)
		if UiKit.display_font().get_string_size(str(it.name), HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x > room_x and not str(it.name).contains(" "):
			var fit := SqueezedText.new()  # one long word ("Overgrowth"): narrowed, never cut or spilled
			fit.text = str(it.name)
			fit.font_size = fsize
			fit.custom_minimum_size = Vector2(room_x, UiKit.display_font().get_height(fsize))
			cv.add_child(fit)
		else:
			var nm := UiKit.display(UiKit.label(str(it.name), 16 if narrow else 19, Color.WHITE), 3)
			nm.autowrap_mode = TextServer.AUTOWRAP_WORD
			nm.custom_minimum_size = Vector2(room_x, 0)
			cv.add_child(nm)
		flow.add_child(card)
		if animate:
			_pop_card(card, t + 0.9 + 0.38 * k, k)
	if items.size() > shown:
		var more := UiKit.label("+%d more" % (items.size() - shown), 22, pal.ui_accent)
		more.custom_minimum_size.x = room if few else width
		flow.add_child(more)
	v.add_child(flow)
	if gold > 0:
		v.add_child(UiKit.label("Claim +%d gold in TROPHIES" % gold, 18, Color(pal.text, 0.7)))
	return v


func _pop_card(card: Control, at: float, k: int) -> void:
	card.modulate.a = 0.0
	card.resized.connect(func() -> void: card.pivot_offset = card.size / 2.0)
	var tw := card.create_tween()
	tw.tween_interval(at)
	tw.tween_callback(func() -> void:
		card.modulate.a = 1.0
		card.scale = Vector2(0.3, 0.3)
		Sfx.play("upgrade", 0.0, 1.0 + 0.09 * k)
		Sfx.vibrate(30))
	tw.tween_property(card, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## The trophy nearest to being earned, one line (null when none is under way).
func _next_trophy_row() -> Control:
	var c := Trophies.closest(Save.profile, Trophies.list(data.online))
	if c.is_empty():
		return null
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	var m := MedalArt.Medal.make(c.trophy.emblem, GameData.color(c.trophy.color), c.tier.metal, 56.0, float(c.have) / maxf(float(c.goal), 1.0), false)
	m.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(m)
	var l := UiKit.label("Next trophy: %s  %s / %s" % [c.tier.def.name, TrophyScreen._num(c.have), TrophyScreen._num(c.goal)], 20, Color(pal.text, 0.8))
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(l)
	return row


func _daily_progress_card(compact: bool = false) -> Control:
	var cfg := _missions_cfg()
	var st := _missions_today()
	if compact:  # a phone win is full of unlocks: one line
		var done := 0
		for id in st.ids:
			if Missions.is_done(st, str(id)) and not Missions.is_claimed(st, str(id)):
				done += 1
		var say := "%d daily mission%s done: claim in DAILIES" % [done, "" if done == 1 else "s"]
		if done == 0:
			return null
		var line := UiKit.label(say, 19, Color("#7cff9b"))
		return line
	var card := UiKit.panel(Color("#231a45"), Color(1, 1, 1, 0.1), 18, 14)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	card.add_child(v)
	var cap := UiKit.display(UiKit.label("TODAY'S MISSIONS", 17, Color(pal.text, 0.6)), 0)
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	v.add_child(cap)
	for id in st.ids:
		var m := Missions.find(cfg, str(id))
		var done := Missions.is_done(st, str(id))
		var col_g := Color("#7cff9b") if done else GameData.color(str(Missions.group_of(cfg, str(id)).get("color", "#5ce1e6")))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var name := UiKit.label(Missions.title(st, cfg, str(id)), 18, Color.WHITE)
		name.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		name.autowrap_mode = TextServer.AUTOWRAP_OFF
		name.clip_text = true
		name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name)
		var say := ("CLAIMED" if Missions.is_claimed(st, str(id)) else "DONE: CLAIM IN DAILIES") if done else DailiesScreen.progress_text(st, m)
		var num := UiKit.label(say, 18, col_g)
		num.autowrap_mode = TextServer.AUTOWRAP_OFF
		row.add_child(num)
		v.add_child(row)
		v.add_child(UiKit.bar(float(Missions.progress(st, m)), float(m.n), col_g, 14.0))
	card.custom_minimum_size.x = 460
	return card


## Campaign loss: a bar from 0:00 to the boss with where you fell, or her HP
## left if you reached her (critic round 1: show how close you got).
func _stage_progress_card(k: int) -> Control:
	var st := GameData.stage_def(data, k)
	var boss: Dictionary = st.get("boss", {})
	var bcol := GameData.color(str(boss.get("color", "#ff2d55")))
	var card := UiKit.panel(Color("#2a1f4a"), Color(bcol, 0.4), 18, 14)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	card.add_child(v)
	var boss_t := float(st.get("boss_s", 240.0))
	var f := clampf(world.time / boss_t, 0.0, 1.0)
	var txt := "You fell %s before %s arrived" % [UiKit.fmt_time(maxf(boss_t - world.time, 0.0)), str(boss.get("name", "the boss")).capitalize()]
	if world.boss_index >= 0 and world.boss_index < world.e_hp.size():
		var hp := world.e_hp[world.boss_index] / maxf(world.e_maxhp[world.boss_index], 1.0)
		txt = "%s had %d%% HP left" % [str(boss.get("name", "The boss")).capitalize(), ceili(hp * 100.0)]
	var l := UiKit.label(txt, 20, Color.WHITE)
	v.add_child(l)
	var fought := world.boss_index >= 0 and world.boss_index < world.e_hp.size()
	var boss_hp := world.e_hp[world.boss_index] / maxf(world.e_maxhp[world.boss_index], 1.0) if fought else 0.0
	var bar := UiKit.bar(boss_hp if fought else f, 1.0, bcol, 30.0,
		("BOSS HP %d%%" % ceili(boss_hp * 100.0)) if fought else ("%d%% OF THE WAY TO THE BOSS" % floori(f * 100.0)))
	bar.custom_minimum_size.x = 420
	v.add_child(bar)
	if world.death_cause != "":  # (critic round 4: a loss said nothing about why)
		var kb := UiKit.label("Popped by: %s" % _cause_name(world.death_cause).capitalize(), 18, Color("#ff8fa3"))
		v.add_child(kb)
	var tid := Handbook.run_tip({"time": world.time, "won": false, "dashes": world.dashes, "evolutions": world.evolved.size(),
		"chests": world.chests_opened, "outbreaks": 1, "deck": 0, "level": world.level})  # (the Surge is automatic here)
	var tip := Handbook.entry(_guide_data(), tid)
	if campaign:  # one short line: the Handbook paragraph went unread on a death screen
		var short := str(data.get("stages", {}).get("short_tips", {}).get(tid, ""))
		if short != "":
			v.add_child(UiKit.label(short, 18, Color(pal.text, 0.8)))
	elif not tip.is_empty():
		var opts := {"tap": "Click" if UiKit.hover else "Tap", "dash": "Press SPACE" if UiKit.hover else "Tap DASH",
			"outbreak": GameData.text(bal, "Outbreak"), "move": UiKit.key_text("Use WASD or the arrow keys") if UiKit.hover else "Drag anywhere",
			"slots": int(bal.upgrades.max_weapons)}
		var tb := UiKit.label("TIP · %s: %s" % [str(tip.title).to_upper(), Handbook.fill(str(tip.body), opts)], 16, Color(pal.text, 0.75))
		tb.custom_minimum_size.x = 440
		v.add_child(tb)
	return card


## CrazyGames build: a first-time Patient Zero can be skipped from the run
## itself after balance.crazygames.prologue_skip_after_s (portal players
## expect skippable onboarding). Other builds never create the button.
func _update_skip_btn() -> void:
	if skip_btn == null:
		return
	var after := float(bal.get("crazygames", {}).get("prologue_skip_after_s", 6.0))
	skip_btn.visible = screen == "playing" and _prologue and world != null and world.time >= after and not Onboarding.prologue_done(Save.profile)


## Leaving the prologue from the pause menu. The first time it counts as
## skipped (so nobody is stuck before the menu), with no score.
func _quit_prologue() -> void:
	if not Onboarding.prologue_done(Save.profile):
		Save.profile.onboarding["prologue_done"] = true
		Analytics.event("prologue_skip", {"t": int(world.time), "beat": str(world.tut.beat().get("id", "end")) if world.tut != null else ""})
		Save.write()
	_prologue = false
	_show_menu()


## Prologue results: INFECTION COMPLETE, kills / streak / boss time, the
## score counting up to a medal, the gold (paid straight into the wallet so
## nothing is lost), then CONTINUE to the menu (first time) or PLAY AGAIN.
func _show_prologue_results() -> void:
	_hide_all()
	_set_screen("results")
	Sfx.play_music("ending")
	var pc: Dictionary = data.onboarding.prologue
	var first := not Onboarding.prologue_done(Save.profile)
	var boss_s: float = world.tut.boss_s if world.tut != null else 0.0
	var score := Onboarding.prologue_score(pc, world.kills, world.best_streak, boss_s)
	var prev_medal := Onboarding.medal(pc, int(Save.profile.record("prologue").get("best_score", 0)))
	var best := Onboarding.record_prologue(Save.profile, score, world.kills, Save.now())
	var medal := Onboarding.medal(pc, score)
	var gold := world.run_gold_now(true) + (int(pc.get("gold_reward", 0)) if first else 0)
	var had_cosmetics := Cosmetics.earned_ids(data.cosmetics, Save.profile)
	Save.profile.add_gold(gold, Save.now())
	_new_cosmetics = Cosmetics.newly_earned(data.cosmetics, had_cosmetics, Cosmetics.earned_ids(data.cosmetics, Save.profile))
	Save.write()
	Analytics.event("prologue_end", {"first": first, "hot": _hot_start, "score": score, "medal": str(medal.get("id", "")), "kills": world.kills, "streak": world.best_streak, "boss_s": snappedf(boss_s, 0.1), "t": int(world.time)})
	var col: VBoxContainer = _results[1]
	UiKit.clear(col)
	if is_instance_valid(_results_wallet):  # a run's results wallet must not linger over the prologue's
		_results_wallet.queue_free()
	col.add_theme_constant_override("separation", 18)
	var title := UiKit.display(UiKit.label(GameData.text(bal, "INFECTION COMPLETE"), 58, pal.ui_accent), 10)
	col.add_child(title)
	col.add_child(UiKit.label(str(pc.get("name", "Patient Zero")), 26, Color(pal.text, 0.75)))
	var tiles := HBoxContainer.new()
	tiles.add_theme_constant_override("separation", 12)
	tiles.add_child(_stat_tile("KILLS", world.kills, "int", 0.3))
	tiles.add_child(_stat_tile("PEAK STREAK", world.best_streak, "int", 0.45))
	if _hot_start:  # the hot start has no boss: show how long it took
		tiles.add_child(_stat_tile("TIME", world.time, "time", 0.6))
	else:
		tiles.add_child(_stat_tile("BOSS TIME", boss_s, "time", 0.6))
	col.add_child(tiles)
	var sl := UiKit.display(UiKit.label("", 52, Color.WHITE), 8)
	col.add_child(sl)
	UiKit.count_up(sl, 0, score, 1.1, "SCORE %d", 0.8, 1.2)
	var chips := HFlowContainer.new()
	chips.alignment = FlowContainer.ALIGNMENT_CENTER
	chips.add_theme_constant_override("h_separation", 10)
	if not medal.is_empty():
		var mc := UiKit.chip("%s MEDAL" % str(medal.name).to_upper(), GameData.color(medal.color), Color(0.1, 0.06, 0.15), 28)
		chips.add_child(mc)
		UiKit.fade_in(mc, 2.0)
		if str(medal.get("id", "")) != str(prev_medal.get("id", "")) and not first:
			var up := UiKit.chip("NEW MEDAL!", Color("#ff7ac8"), Color(0.1, 0.04, 0.1), 22)
			chips.add_child(up)
			UiKit.fade_in(up, 2.2)
	if best and not first:
		var nb := UiKit.chip("NEW BEST", pal.ui_accent, Color(0.1, 0.06, 0.15), 22)
		chips.add_child(nb)
		UiKit.fade_in(nb, 2.3)
	for nm in _style_chip_names():
		var cc := UiKit.chip("NEW STYLE: %s" % nm, Color("#ff7ac8"), Color(0.1, 0.04, 0.1), 19)
		chips.add_child(cc)
		UiKit.fade_in(cc, 2.4)
	col.add_child(chips)
	var next_m := {}
	for m in pc.get("medals", []):
		if score < int(m.score):
			next_m = m
			break
	if not next_m.is_empty():
		col.add_child(UiKit.label("%s medal at %d" % [next_m.name, int(next_m.score)], 20, Color(pal.text, 0.6)))
	var gl := UiKit.display(UiKit.label("+%d gold" % gold, 40, pal.ui_accent), 6)
	var gold_at := col.get_child_count()  # desktop: gold and the buttons go right
	col.add_child(gl)
	if first and _hot_start:
		# Overhaul hot start: straight into a real run (the menu is one tap away).
		var dm := GameData.default_mode(data)
		var dname := str(data.modes.filter(func(m: Dictionary) -> bool: return m.id == dm)[0].name)
		col.add_child(UiKit.label(str(bal.overhaul.hot_start.get("next_text", "Now survive 5:00 for real. Upgrades and more modes unlock as you play.")), 21, Color(pal.text, 0.75)))
		var go := UiKit.button("PLAY %s" % dname.to_upper(), func() -> void:
			_prologue = false
			_hot_start = false
			Save.mode = dm
			_start_run(false), 120, "primary")
		KeyNav.first(go)
		go.add_theme_font_size_override("font_size", UiKit.fs(44))
		col.add_child(go)
		col.add_child(_text_button("Menu", func() -> void:
			_prologue = false
			_hot_start = false
			_show_menu()))
	elif first:
		col.add_child(UiKit.label("Spend it in UPGRADES. More modes unlock as you play.", 21, Color(pal.text, 0.75)))
		var cont := UiKit.button("CONTINUE", func() -> void:
			_prologue = false
			_show_menu(), 120, "primary")
		KeyNav.first(cont)
		cont.add_theme_font_size_override("font_size", UiKit.fs(44))
		col.add_child(cont)
	else:
		var again := KeyNav.first(UiKit.button("PLAY AGAIN", func() -> void: _start_run(true), 120, "primary"))
		again.add_theme_font_size_override("font_size", UiKit.fs(44))
		col.add_child(again)
		col.add_child(_text_button("Menu", func() -> void:
			_prologue = false
			_show_menu()))
	_two_columns(col, gold_at, 0, 600.0, 520.0)
	UiKit.reveal(_results)


## One results stat tile: a big number (counts up when `delay` >= 0) over a
## small caption. kind: "int", "time" (m:ss) or "pct".
func _stat_tile(caption: String, value: float, kind: String, delay: float) -> Control:
	var p := UiKit.panel(Color("#2a1f52"), Color(1, 1, 1, 0.1), 20, 10)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	var num := UiKit.label("", 36, Color.WHITE)
	num.autowrap_mode = TextServer.AUTOWRAP_OFF
	v.add_child(num)
	var cap := UiKit.display(UiKit.label(caption, 16, Color(pal.text, 0.6)), 0)
	cap.autowrap_mode = TextServer.AUTOWRAP_OFF
	v.add_child(cap)
	p.add_child(v)
	var show := func(f: float) -> void:
		match kind:
			"time":
				num.text = UiKit.fmt_time(f)
			"pct":
				num.text = "%d%%" % roundi(f)
			_:
				num.text = str(roundi(f))
	if delay < 0.0:
		show.call(value)
	else:
		show.call(0.0)
		var tw := num.create_tween()
		tw.tween_interval(delay)
		tw.tween_method(show, 0.0, value, 0.8).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	return p


## `to`: where to go instead of the menu (after the ad, if one is due).
func _collect(again: bool, to: Callable = Callable()) -> void:
	if _collecting:
		return
	if not again and not _results_flown and _results_gold > 0 and is_instance_valid(_results_wallet) and is_instance_valid(_results_gold_icon):  # retry is instant
		_collecting = true
		await _gold_fly_in(_results_gold)
		_collecting = false
	if is_instance_valid(_results_wallet):
		_results_wallet.queue_free()
	_results_gold = 0  # already in the wallet (credited in _show_results)
	Save.write()
	var next := _start_run if again else _show_menu
	if to.is_valid():
		next = func() -> void:
			_show_menu()
			to.call()
	var a: Dictionary = bal.ads
	var due := Save.deaths > 0 and Save.deaths % int(a.interstitial_every_deaths) == 0
	if due and Save.runs >= int(a.min_runs_before_interstitial) and not _results_doubled and Onboarding.ads_allowed(data, Save.profile):
		Ads.show_interstitial("between_runs", next)
	else:
		next.call()


## Collect: a stream of coins rises from the run's gold to the wallet pill.
## The run total counts down as each coin leaves, the wallet counts up as it
## lands (climbing chime, little punch), then the game moves on. Buttons are
## locked meanwhile, and a still-running count-up is stopped first.
func _gold_fly_in(amount: int, leaving: bool = true) -> void:
	if _results_gold_tween != null and _results_gold_tween.is_valid():
		_results_gold_tween.kill()
	if leaving:  # on the way out the run's total counts down and the buttons wait
		for c in _results[1].find_children("*", "BaseButton", true, false):  # (desktop: they sit in the right column)
			c.disabled = true
	var root: Control = _results[0]
	var origin := root.get_global_rect().position
	var src := _results_gold_icon.get_global_rect().get_center() - origin
	var wl: Label = _results_wallet.find_children("*", "Label", true, false)[0]
	wl.custom_minimum_size.x = maxf(wl.size.x, wl.get_theme_font("font").get_string_size(str(Save.gold), HORIZONTAL_ALIGNMENT_LEFT, -1, wl.get_theme_font_size("font_size")).x + 4.0)  # no reflow while it counts up
	var wicon: Control = _results_wallet
	for c in _results_wallet.find_children("*", "", true, false):
		if c is UpgradeIcon:
			wicon = c
			break
	var dst := wicon.get_global_rect().get_center() - origin
	var n := clampi(amount, 1, int(bal.juice.get("gold_fly_max_coins", 20)))
	var fly := float(bal.juice.get("gold_fly_s", 0.6))
	var gap := minf(float(bal.juice.get("gold_fly_gap_s", 0.06)), 1.0 / n)
	var left := [amount]
	var wallet := [Save.gold - amount]  # the gold is already saved: count up to it
	_results_gold_label.text = "+%d gold" % amount
	_results_wallet.pivot_offset = _results_wallet.size / 2.0
	var sent := 0
	for k in n:
		var part := int(round(float(amount) * (k + 1) / n)) - sent
		sent += part
		var coin := UpgradeIcon.make("gold", pal.ui_accent, 36)
		coin.pivot_offset = Vector2(18, 18)
		var jx := randf_range(-26.0, 26.0)
		var p0 := src - Vector2(18, 18) + Vector2(jx, 0)
		var p2 := dst - Vector2(18, 18)
		var c1 := Vector2(p0.x + jx * 2.0, lerpf(p0.y, p2.y, 0.55))  # rise first, then drift across
		coin.position = p0
		coin.modulate.a = 0.0
		root.add_child(coin)
		var tw := coin.create_tween()
		tw.tween_interval(gap * k)
		tw.tween_callback(func() -> void:
			coin.modulate.a = 1.0
			left[0] -= part
			if leaving and is_instance_valid(_results_gold_label):  # B-013: the results may have been rebuilt meanwhile
				_results_gold_label.text = "+%d gold" % maxi(left[0], 0))
		tw.tween_method(func(q: float) -> void:
			coin.position = p0.lerp(c1, q).lerp(c1.lerp(p2, q), q)
			coin.scale = Vector2.ONE * lerpf(1.0, 0.75, q), 0.0, 1.0, fly).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		var last := k == n - 1
		tw.tween_callback(func() -> void:
			wallet[0] += part
			if is_instance_valid(wl):
				wl.text = str(wallet[0])
			Sfx.play("pickup", 0.0, 1.0 + 0.6 * k / maxf(n - 1, 1))
			if is_instance_valid(_results_wallet):
				_results_wallet.scale = Vector2(1.12, 1.12)
				_results_wallet.create_tween().tween_property(_results_wallet, "scale", Vector2.ONE, 0.1)
			if last:
				Sfx.play("upgrade", 0.0, 1.1)
				Sfx.vibrate(30)
			coin.queue_free())
	await get_tree().create_timer(gap * (n - 1) + fly + 0.45).timeout


## Results highlights: damage share per weapon/source as animated bars, plus
## chips for the biggest hit, the best streak and the most-killed germ.
const DMG_LABELS := {"allies": ["Swarm allies", "mode_swarm"], "towers": ["Towers", "mode_nucleus"], "dash": ["Dash", "lunge"],
	"land": ["Infected land", "mode_infection"], "bomb": ["Bombs", "volatile"], "outbreak": ["Plague", "outbreak"], "symptom": ["Antibiotics", "outbreak"],
	"devour": ["Swallowed", "lunge"], "army": ["Your Army", "tcells"], "lysis": ["Lysis", "lysis"], "overkill": ["Overkill", "volatile"], "lab": ["Lab perks", "lab"]}


func _dmg_label(src: String) -> Array:
	if world.upgrade_defs.has(src):
		var nm: String = world.upgrade_defs[src].name
		if world.evolved.has(src) and _evo_by_weapon.has(src):
			nm = _evo_by_weapon[src].name
		return [nm, src, world.evolved.has(src)]
	if src == "ability" and world.ability != "":
		return [str(data.lab.abilities[world.ability].get("name", world.ability)), world.ability, false]
	var l: Array = DMG_LABELS.get(src, [src.capitalize(), "outbreak"])
	return [GameData.text(bal, l[0]), l[1], false]


## W7: "NEW PERSONAL BEST" ribbon: stamps in with a fanfare after `delay`.
func _pb_ribbon(delay: float) -> Control:
	var rib := PanelContainer.new()
	rib.add_theme_stylebox_override("panel", UiKit.gloss(Color("#7cff9b")))
	rib.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	# Phones: two lines (three bests on one line were wider than the screen; QA Q1).
	var l := UiKit.label("NEW PERSONAL BEST" + ("  ·  " if UiKit.wide else "\n") + "  ·  ".join(_pbs), 26, Color("#0b2a14"))
	l.add_theme_font_override("font", UiKit.display_font())
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	rib.add_child(l)
	rib.modulate.a = 0.0
	rib.resized.connect(func() -> void: rib.pivot_offset = rib.size / 2.0)
	var tw := rib.create_tween()
	tw.tween_interval(delay)
	tw.tween_callback(func() -> void:
		rib.modulate.a = 1.0
		rib.scale = Vector2(1.6, 1.6)
		rib.rotation = 0.08
		Sfx.play("evolve", 0.0, 1.15)
		Sfx.vibrate(80))
	tw.tween_property(rib, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(rib, "rotation", 0.0, 0.3)
	return rib


## W7: the run as a story: a timeline of its moments, the best moment, and
## a Handbook tip that fits how it went.
func _story_card(won: bool, animate: bool) -> Control:
	var card := UiKit.panel(Color("#2a1f4a"), Color(pal.ui_accent, 0.25), 22, 14)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	card.add_child(v)
	var simple := Onboarding.first_session(data, Save.profile, 1)  # WF: results of the first runs stay short
	if UiKit.wide and not simple:  # the strip needs the width (and portrait results are already tall)
		var tl := RunTimeline.new()
		tl.moments = _moments + [[world.time, "end_win" if won else "end_loss"]]
		tl.length = maxf(world.time, 1.0)
		v.add_child(tl)
		if animate:
			tl.play(0.6)
	var best := ""
	if _mega_best > 0:
		best = "Biggest MEGA KILL: %d germs at once" % _mega_best
	elif world.best_streak >= 10:
		best = "Best streak: x%d" % world.best_streak
	elif world.biggest_hit > 0.0:
		best = "Biggest hit: %s" % DigitAtlas.compact(roundi(world.biggest_hit))
	if best != "":
		var bl := UiKit.display(UiKit.label(best, 22, Color.WHITE), 4)
		v.add_child(bl)
	var tip := Handbook.entry(_guide_data(), Handbook.run_tip({"time": world.time, "won": won, "dashes": world.dashes,
		"evolutions": world.evolved.size(), "chests": world.chests_opened, "outbreaks": world.outbreaks,
		"deck": world.bal.get("deck", []).size(), "level": world.level}))
	if not tip.is_empty():
		var opts := {"tap": "Click" if UiKit.hover else "Tap", "dash": "Press SPACE" if UiKit.hover else "Tap DASH",
			"outbreak": GameData.text(bal, "Outbreak"), "move": UiKit.key_text("Use WASD or the arrow keys") if UiKit.hover else "Drag anywhere",
			"slots": int(bal.upgrades.max_weapons)}
		var tt := UiKit.label("%s: %s" % ["HANDBOOK TIP" if Onboarding.unlocked(data, Save.profile, "handbook") else "TIP", str(tip.title).to_upper()], 16, Color("#c8b8ff"))
		tt.add_theme_font_override("font", UiKit.display_font())
		v.add_child(tt)
		var body := UiKit.label(Handbook.fill(str(tip.body), opts), 17, Color(pal.text, 0.8))
		body.custom_minimum_size.x = 520
		v.add_child(body)
	return card


func _highlights_card(animate: bool, compact: bool = false) -> Control:
	var card := UiKit.panel(Color("#2a1f4a"), Color(pal.ui_accent, 0.25), 22, 16)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	card.add_child(v)
	if not compact:
		var head := UiKit.label("HIGHLIGHTS", 22, pal.ui_accent)
		head.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		v.add_child(head)
	var rows := []
	var total := 0.0
	for src in world.damage_by:
		if src in ["revive", "other", "hazard"]:  # organ hazards are not your weapons
			continue
		total += float(world.damage_by[src])
		rows.append([src, float(world.damage_by[src])])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	if rows.is_empty():
		card.queue_free()
		return null  # nothing to show: no empty box
	var k := 0
	for r in rows:
		var share: float = r[1] / maxf(total, 1.0)
		if share < 0.01 or k >= (0 if compact else 5):
			continue
		var lab := _dmg_label(r[0])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		row.add_child(UpgradeIcon.make(lab[1], IconArt.color_for(world.upgrade_defs.get(r[0], {"id": r[0]})), 34, lab[2]))
		var nm := UiKit.label(lab[0], 20, pal.text)
		nm.autowrap_mode = TextServer.AUTOWRAP_OFF
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		nm.custom_minimum_size = Vector2(190, 0)
		nm.clip_text = true
		row.add_child(nm)
		var bar := Control.new()
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.custom_minimum_size = Vector2(0, 16)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var bg := ColorRect.new()
		bg.color = Color(0, 0, 0, 0.35)
		bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		bar.add_child(bg)
		var fill := ColorRect.new()
		fill.color = _wcolor_ui(r[0])
		fill.anchor_bottom = 1.0
		fill.anchor_right = 0.0 if animate else share
		bar.add_child(fill)
		row.add_child(bar)
		var pct := UiKit.label("%d%%" % roundi(share * 100.0), 20, pal.text)
		pct.autowrap_mode = TextServer.AUTOWRAP_OFF
		pct.custom_minimum_size = Vector2(56, 0)
		pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(pct)
		v.add_child(row)
		if animate:
			var tw := fill.create_tween()
			tw.tween_interval(0.3 + 0.12 * k)
			tw.tween_property(fill, "anchor_right", share, 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		k += 1
	var chips := HFlowContainer.new()
	chips.add_theme_constant_override("h_separation", 8)
	chips.add_theme_constant_override("v_separation", 8)
	if world.biggest_hit > 0.0:
		chips.add_child(UiKit.chip("Biggest hit %s  (%s)" % [DigitAtlas.compact(roundi(world.biggest_hit)), _dmg_label(world.biggest_src)[0]], Color("#ff5a7a"), Color(0.1, 0.05, 0.1), 18))
	if world.best_streak > 0:
		chips.add_child(UiKit.chip("Best streak x%d" % world.best_streak, Color("#5ce1e6"), Color(0.05, 0.08, 0.12), 18))
	var top := ""
	var top_n := 0
	for e in world.kills_by_type:
		if int(world.kills_by_type[e]) > top_n:
			top_n = int(world.kills_by_type[e])
			top = e
	if top != "":
		var ename := top
		for e in data.enemies:
			if e.id == top:
				ename = e.name
		chips.add_child(UiKit.chip("Most killed: %s x%d" % [ename, top_n], Color("#7bd389"), Color(0.05, 0.1, 0.06), 18))
	v.add_child(chips)
	if animate:
		UiKit.fade_in(chips, 0.9)
	return card


func _wcolor_ui(src: String) -> Color:
	if world.upgrade_defs.has(src):
		if world.evolved.has(src) and _evo_by_weapon.has(src):
			return GameData.color(_evo_by_weapon[src].get("color", "#ffd166"))
		return IconArt.color_for(world.upgrade_defs[src])
	return {"allies": pal.player_nucleus, "towers": pal.core, "dash": IconArt.COLORS.dash, "land": pal.player_nucleus, "bomb": pal.enemy_shot, "outbreak": pal.outbreak}.get(src, Color.WHITE)


# ------------------------------------------------------------------ pause

## TEMPORARY cheat menu (cheats_on). From a run it pauses the run; from the
## menu only the account cheats show and the menu is rebuilt on close.
func _open_cheats() -> void:
	if not cheats_on or _cheat_menu != null or not (screen in ["playing", "menu", "paused"]):
		return
	var in_run := screen != "menu" and world != null
	if screen == "paused":
		_pause[0].visible = false
	_cheat_from = "playing" if in_run else "menu"
	if in_run:
		_set_screen("cheats")
	_cheat_btn.visible = false
	_cheat_menu = CheatMenu.new()
	ui_root.add_child(_cheat_menu)
	_cheat_menu.setup(pal, data, world if in_run else null, _close_cheats)


func _close_cheats() -> void:
	if _cheat_menu == null:
		return
	_cheat_menu.queue_free()
	_cheat_menu = null
	_apply_settings()
	if _cheat_from == "playing":
		_set_screen("playing")
	else:
		_cheat_btn.visible = true
		_show_menu()


func _pause_run() -> void:
	if screen != "playing":
		return
	_set_screen("paused")
	_build_pause()


func _build_pause() -> void:
	var col: VBoxContainer = _pause[1]
	UiKit.clear(col)
	col.add_child(UiKit.label("PAUSED", 56, pal.ui_accent))
	# W7 desktop (overhaul): two panes, your build and the rules | the buttons.
	var panes := overhaul and UiKit.wide and world != null and not _prologue
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 14)
	var btns := VBoxContainer.new()
	btns.add_theme_constant_override("separation", 18)
	if panes:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 32)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		info.custom_minimum_size.x = 560
		btns.custom_minimum_size.x = 420
		btns.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(info)
		row.add_child(btns)
		col.add_child(row)
		info.add_child(_pause_build_card())
	else:
		col.add_child(info)
		col.add_child(btns)
		if overhaul and world != null and not _prologue and not world.owned.is_empty():
			info.add_child(_pause_build_card())  # the phone's pause shows your build too
	var run_rules: Array = [] if world == null else world.cb.values()  # crazygamesv3 W6: this run's Virulence curveballs
	if not _daily.is_empty():
		run_rules = _daily.rules.map(func(r: Dictionary) -> Dictionary: return {"icon": r.icon, "name": "", "desc": r.text})
	if not run_rules.is_empty():
		var panel := PanelContainer.new()
		panel.add_theme_stylebox_override("panel", UiKit.card(Color("#1f1738", 0.95), Color("#ff5a7a", 0.5), 18, 14))
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 8)
		var rules_head := "TODAY'S RULES" if not _daily.is_empty() else "STAGE RULE" if world.bal.has("stage") else "%s %d RULES" % [str(data.difficulty.name).to_upper(), int(world.bal.get("virulence", 1))]
		box.add_child(UiKit.label(rules_head, 20, Color("#ff5a7a")))
		var grid := GridContainer.new()  # two columns: seven rules still fit
		grid.columns = 2 if run_rules.size() > 1 else 1
		grid.add_theme_constant_override("h_separation", 16)
		grid.add_theme_constant_override("v_separation", 10)
		grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		for rule: Dictionary in run_rules:
			grid.add_child(_rule_row(rule))
		box.add_child(grid)
		panel.add_child(box)
		info.add_child(panel)
	btns.add_child(KeyNav.first(UiKit.button("RESUME", _resume, 120, "primary")))
	if cheats_on:
		btns.add_child(UiKit.button("CHEATS", _open_cheats, 80, "danger"))
	btns.add_child(UiKit.button("SETTINGS", func() -> void:
		UiKit.clear(col)
		col.add_child(_settings_screen(_build_pause)), 90))
	if _prologue:
		btns.add_child(UiKit.button("QUIT TO MENU", _quit_prologue, 80))
	else:  # ending a run takes two presses
		var quit := UiKit.button("QUIT RUN", func() -> void: pass, 80)
		quit.pressed.connect(func() -> void:
			if quit.text == "QUIT RUN":
				quit.text = "%s AGAIN TO QUIT" % ("CLICK" if UiKit.hover else "TAP")
			else:
				_show_results(world.boss_kill_t >= 0.0 and world.cure_running()))  # quitting while her body still breaks apart is a win
		btns.add_child(quit)
	if not _pause[0].visible:
		UiKit.reveal(_pause)
	else:
		UiKit.fade_in(col)


## A stage or difficulty rule on the pause screen: picture, name, what it does.
func _rule_row(rule: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var key := str(rule.get("icon", "skull"))
	key = {"split": "multishot", "shield": "armor", "star": "keystone", "heart": "vitality"}.get(key, key)
	var ic := UpgradeIcon.make(key, Color("#ff8aa0"), 34)
	ic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(ic)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -2)
	row.add_child(v)
	var nm := UiKit.display(UiKit.label(str(rule.name), 18, Color.WHITE), 4)
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	nm.visible = str(rule.name) != ""
	v.add_child(nm)
	var d := UiKit.label(str(rule.desc), 15, Color(pal.text, 0.7))
	d.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.custom_minimum_size = Vector2(212, 0)
	v.add_child(d)
	return row


## W7: the pause screen's build card (desktop): the run so far and every
## weapon and passive you own, evolved ones glowing.
func _pause_build_card() -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.card(Color("#1f1738", 0.95), Color(pal.ui_accent, 0.45), 18, 14))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	box.add_child(UiKit.label("YOUR BUILD", 22, pal.ui_accent))
	box.add_child(UiKit.label("%s  ·  Level %d  ·  %d kills" % [UiKit.fmt_time(world.time), world.level, world.kills], 18, Color(pal.text, 0.8)))
	if not _daily.is_empty():
		var nr := Daily.next_reward(data.daily, _daily_state(), world.time)
		box.add_child(UiKit.label("%s  ·  %s" % [str(_daily.power.name).capitalize(), str(_daily.power.text)], 19, GameData.color(str(_daily.power.color))))
		if not nr.is_empty():
			box.add_child(UiKit.label("Next prize at %s: %s" % [UiKit.fmt_time(float(nr.t)), StrainScreen.reward_name(data, _daily_state(), nr, _feature_open("lab"))], 19, Color("#7cff9b")))
	elif campaign and world.bal.has("stage"):
		var sk := int(world.bal.stage)
		var st := GameData.stage_def(data, sk)
		var left := float(st.get("boss_s", 240.0)) - world.time
		var boss_name := str(st.get("boss", {}).get("name", "Boss")).capitalize()
		box.add_child(UiKit.label("Stage %d  ·  %s  ·  %s" % [sk + 1, str(st.get("name", "")).capitalize(),
			("%s in %s" % [boss_name, UiKit.fmt_time(left)]) if left > 0.0 else "%s is here" % boss_name], 19, pal.ui_accent))
	var many := world.owned.size() > 12  # a late build: icons and levels only, or it won't fit a phone
	var grid := GridContainer.new()
	grid.columns = 6 if many else 4
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 8)
	var ids: Array = world.owned.keys()
	ids.sort_custom(func(a: String, b: String) -> bool:
		var wa := str(world.upgrade_defs.get(a, {}).get("type", "")) == "weapon"
		var wb := str(world.upgrade_defs.get(b, {}).get("type", "")) == "weapon"
		return wa and not wb)
	for id in ids:
		var def: Dictionary = world.upgrade_defs.get(id, {})
		if def.is_empty():
			continue
		var cell := VBoxContainer.new()
		cell.add_theme_constant_override("separation", 0)
		var evolved := world.evolved.has(id)
		var ic := UiKit.glow_icon(id, _card_kind(def)[1], 66, evolved)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		cell.add_child(ic)
		if not many:
			var nm := UiKit.label(str(def.name), 15, Color.WHITE)
			nm.custom_minimum_size.x = 142  # long names take two lines rather than losing letters
			nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			cell.add_child(nm)
		var lv := UiKit.label("EVOLVED" if evolved else "Lv %d" % int(world.owned[id]), 15, pal.ui_accent if evolved else Color(pal.text, 0.75))
		lv.autowrap_mode = TextServer.AUTOWRAP_OFF
		cell.add_child(lv)
		UiKit.tip(cell, str(def.name))
		grid.add_child(cell)
	box.add_child(grid)
	return panel


func _settings_screen(back: Callable) -> SettingsScreen:
	var st := SettingsScreen.new()
	st.privacy_url = str(bal.get("links", {}).get("privacy_url", ""))
	st.setup(pal, _apply_settings, back, bool(bal.get("debug", {}).get("show_perf", false)), data.meta if bool(bal.get("debug", {}).get("dev_tools", false)) else [], str(bal.get("debug", {}).get("dev_password", "")))
	return st


func _show_settings() -> void:
	_menu_page = "settings"
	_menu_bg.show_hero = false
	var col: VBoxContainer = _menu[1]
	UiKit.clear(col)
	var st := _settings_screen(_show_menu)
	if campaign and _feature_open("handbook"):
		st.on_guide = _show_handbook
		st._build()
	col.add_child(st)
	UiKit.screen_in(st, "settings")


## The BUILD overlay: everything you own, paused (BuildScreen).
func _show_build() -> void:
	if screen != "playing":
		return
	Sfx.play("click", 0.0)
	_set_screen("build")
	var col: VBoxContainer = _build[1]
	UiKit.clear(col)
	var bs := BuildScreen.new()
	bs.setup(pal, world, _evo_by_weapon, _evo_by_passive, _close_build)
	col.add_child(bs)
	UiKit.reveal(_build)
	Analytics.event("build_view", {"t": int(world.time), "level": world.level})


func _close_build() -> void:
	_build[0].visible = false
	_set_screen("playing")


func _resume() -> void:
	_pause[0].visible = false
	_set_screen("playing")


# ------------------------------------------------------- Nucleus mode UI

## 3-2-1 ticks at the end of each breather (the HUD draws the big numbers).
func _tick_countdown() -> void:
	var n := ceili(world.wave_t) if world.wave_state == "breather" and world.state == "playing" else 0
	if n != _countdown:
		_countdown = n
		if n >= 1 and n <= 3:
			Sfx.play("click", 0.0, 1.6 - 0.15 * n)
			Sfx.vibrate(15)


## Tower bar tap (or keys 1-4): build on the empty pad you're standing on.
## The game keeps running.
func _build_tower(t: int) -> void:
	if not world.build_tower(t):
		Sfx.play("deny", 0.0)
		Sfx.vibrate(25)


## Wave 12 cleared: take the win or keep going into endless waves.
func _show_defense_won() -> void:
	_set_screen("defense_won")
	Sfx.play("evolve", 0.0)
	Sfx.vibrate(150)
	var col: VBoxContainer = _victory[1]
	UiKit.clear(col)
	var head := UiKit.label("NUCLEUS DEFENDED!", 56, pal.ui_accent)
	head.add_theme_constant_override("outline_size", 12)
	head.add_theme_color_override("font_outline_color", Color(0.08, 0.04, 0.14))
	col.add_child(head)
	col.add_child(UiKit.label("All %d waves cleared in %s" % [world.wave_count, UiKit.fmt_time(world.time)], 30))
	col.add_child(UiKit.label("Keep going for endless waves: bigger swarms, more elites, a Mother Cell every %d waves. The run already counts as a win." % int(bal.defense.free_boss_every), 24, Color(pal.text, 0.8)))
	var keep := UiKit.button("KEEP GOING  (Free Mode)", _keep_going, 130)
	var sb := UiKit._box(MetaShop.GREEN, 26)
	keep.add_theme_stylebox_override("normal", sb)
	keep.add_theme_stylebox_override("hover", sb)
	keep.add_theme_stylebox_override("pressed", UiKit._box(MetaShop.GREEN_DARK, 26))
	col.add_child(keep)
	col.add_child(UiKit.button("COLLECT", _collect_win, 100))
	UiKit.reveal(_victory)
	_pop_in(head, 0.0)


func _keep_going() -> void:
	world.start_free_mode()
	_victory[0].visible = false
	_set_screen("playing")


func _collect_win() -> void:
	world.collect_win()
	_victory[0].visible = false
	_show_results(true)


# ------------------------------------------------- on-device benchmark

func _on_build_label_input(e: InputEvent) -> void:
	if not (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT):
		return
	var now := Time.get_ticks_msec()
	_bench_taps = _bench_taps + 1 if now - _bench_tap_ms < 1500 else 1
	_bench_tap_ms = now
	if _bench_taps >= 5:
		_bench_taps = 0
		start_benchmark()


## Fixed, bot-driven, invincible Classic fight at a high-load moment, 45 s.
## Nothing is saved or reported as a run. See Benchmark and docs/POLISH_PLAN.md.
func start_benchmark(late: String = "", stage: int = -1) -> void:
	var d := GameData.apply_mode(data, Benchmark.MODE) if stage < 0 else GameData.apply_stage(data, stage)  # stage: tools/sim/bench_cost.gd --stage
	d.balance.debug.invincible = true
	world = World.new(d if stage < 0 else _landscape_run(d), Benchmark.SEED, {})  # (the standard fight stays as it always was: perf_guard compares it)
	world.time = Benchmark.START_TIME
	if late == "":
		for id in Benchmark.LOADOUT:
			world.owned[id] = int(Benchmark.LOADOUT[id])
	else:  # W1: final minute, maxed + evolved deck, maxed passives
		world.time = Benchmark.LATE_START_TIME
		for u in d.upgrades:
			if Benchmark.LATE[late].has(u.id) or Benchmark.LATE_PASSIVES.has(u.id):
				world.owned[u.id] = Upgrades.max_level(u)
		for wid in Benchmark.LATE[late]:
			if world.evolution_defs.has(wid):
				world.evolved[wid] = world.evolution_defs[wid].id
	world._recompute_stats()
	world.p_hp = world.p_max_hp
	view.set_world(world)
	hud.world = world
	hitstop = 0.0
	_bench = Benchmark.new()
	_bench.scenario = late
	_bench.platform = OS.get_name().to_lower()
	_bench.build = _build_label().replace("build ", "")
	_bench.refresh = DisplayServer.screen_get_refresh_rate()
	_bench_bot = BalanceBot.new(Benchmark.SEED)
	_hints = []  # no first-run tips during the benchmark
	_hint_queue = []
	_bench_perf = hud.show_perf
	hud.show_perf = false  # same HUD load on every device
	_hide_all()
	_set_screen("playing")


func _bench_frame(delta: float, sim_ms: float) -> void:
	# Upgrades and chests are applied silently so the scenario never stops.
	if world.pending_levelups > 0 and world.state == "playing":
		world.open_banked()
	while world.state == "levelup":
		world.choose_upgrade(_bench_bot.pick(world))
	if world.state == "chest":
		world.close_chest()
	var measuring := _bench.advance(delta)
	if measuring and not Prof.on:
		Prof.reset()
		Prof.on = true  # section timers (Benchmark v4): only while measuring
	if measuring:
		Prof.frame()
		_bench.add(delta * 1000.0, sim_ms, view.cpu_ms, hud.cpu_ms,
			int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), world.enemy_count(), view.fx_count())
	hud.bench_text = "BENCHMARK  %d" % _bench.seconds_left() if _bench.t > Benchmark.WARMUP_S else "BENCHMARK  warming up"
	if _bench.is_done():
		_finish_benchmark()


## Clipboard that also works on the web inside itch.io's iframe, where the
## async Clipboard API (DisplayServer.clipboard_set) is blocked: the old
## execCommand("copy") path still works during the tap. Returns false when
## the browser refused, so the caller can say so.
func _copy_text(text: String) -> bool:
	DisplayServer.clipboard_set(text)
	if not OS.has_feature("web"):
		return true
	var js := "(function(t){var a=document.createElement('textarea');a.value=t;a.setAttribute('readonly','');a.style.position='fixed';a.style.opacity='0';document.body.appendChild(a);a.select();var ok=false;try{ok=document.execCommand('copy');}catch(e){}document.body.removeChild(a);return ok;})(%s)" % JSON.stringify(text)
	return bool(JavaScriptBridge.eval(js, true))


func _finish_benchmark() -> void:
	Prof.on = false
	bench_result = _bench.line() + "\n" + Prof.line()
	print("PROFALL ", Prof.line(80))  # W8: every section in the log (the screen shows the top ones)
	print(bench_result)
	var s := _bench.summary()
	Analytics.event("benchmark", {"v": s.version, "fps": s.fps, "p95": s.frame_p95, "slow": s.slow_pct, "refresh": s.refresh, "sim": s.sim, "view": s.view})
	var was_late := _bench.scenario != ""
	_bench = null
	hud.show_perf = _bench_perf
	hud.bench_text = ""
	_set_screen("results")
	var col: VBoxContainer = _results[1]
	UiKit.clear(col)
	col.add_child(UiKit.label("BENCHMARK DONE", 52, pal.ui_accent))
	col.add_child(UiKit.label("%.0f fps average  (screen: %s)" % [s.fps, ("%d Hz" % s.refresh) if s.refresh > 0 else "rate unknown"], 30))
	# A read-only text box: if copying is blocked (itch.io's frame on the
	# web), long-press / double-click selects the line to copy by hand.
	var box := TextEdit.new()
	box.text = bench_result
	box.editable = false
	box.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	box.custom_minimum_size = Vector2(600, 260)
	box.add_theme_font_size_override("font_size", UiKit.fs(20))
	box.add_theme_color_override("font_readonly_color", Color(pal.text, 0.95))
	col.add_child(box)
	col.add_child(UiKit.label("Tap COPY and paste it to Claude (or select the text above).", 22, Color(pal.text, 0.6)))
	col.add_child(UiKit.button("COPY", func() -> void:
		var ok := _copy_text(bench_result)
		box.select_all()
		hud.toast("Copied" if ok else "Select the text and copy it", pal.ui_accent, 1.6), 100))
	if not was_late:  # W1: phones can't press Shift+F9
		col.add_child(UiKit.button("LATE-GAME TEST", func() -> void: start_benchmark("classic"), 80))
	col.add_child(UiKit.button("DONE", _show_menu, 80))
	_results[0].visible = true


# ------------------------------------------------------- first-run hints

## This run's hints: shared ones plus the mode's, minus those already seen.
func _load_hints(mode_id: String) -> void:
	_hints = []
	_hint_queue = []
	if mode_id == "prologue":
		return  # its beats teach everything
	var h: Dictionary = data.get("hints", {})
	var taught := Onboarding.prologue_done(Save.profile)  # the prologue covered moving, dash, upgrades, elites, Outbreak
	for hint in h.get("shared", []) + h.get(mode_id, []):
		var skill_tip: bool = hint.get("skill", false)  # skill-move tips: always shown once
		if taught and not skill_tip and h.get("shared", []).has(hint) and str(hint.id) != "build_menu":
			continue
		if not skill_tip and data.onboarding.get("coaches", {}).has(mode_id) and h.get(mode_id, []).has(hint):
			continue  # the mode's coach replaces its text tips
		if campaign and int(Save.profile.stats.runs) < 2 and (skill_tip or str(hint.id) == "build_menu"):
			continue  # the first two runs: only how to play; skill moves and the BUILD screen later
		if campaign and str(hint.id) == "skill_perfect":
			hint = hint.duplicate()
			hint["event"] = "hurt"  # the dodge tip right after a hit, when it means something
		if not Save.hints_seen.has(hint.id):
			_hints.append(hint)
	# Campaign organs: the first time you meet an organ's hazard, say what it does.
	var hz: Dictionary = world.org
	if str(hz.get("hint", "")) != "" and not Save.hints_seen.has("hz_" + str(hz.kind)):
		_hints.append({"id": "hz_" + str(hz.kind), "at": maxf(float(hz.get("first_s", 4.0)) - 1.0, 4.0), "text": str(hz.hint)})
	# crazygamesv3 W6: the first time you meet a Virulence curveball, say what it does.
	var k := 0
	for id in (world.cb if not campaign else {}):  # (the campaign names its rule on the stage's title card)
		if not Save.hints_seen.has("cb_" + str(id)):
			var c: Dictionary = world.cb[id]
			_hints.append({"id": "cb_" + str(id), "at": 1.5 + k, "text": "New rule: %s. %s." % [str(c.name), str(c.desc)]})
			k += 1


func _queue_hint(hint: Dictionary) -> void:
	_hints.erase(hint)
	_hint_queue.append(hint)


func _hint_event(type: String) -> void:
	for hint in _hints.duplicate():
		if hint.get("event", "") == type:
			_queue_hint(hint)


## W7: "something big is coming" a few seconds before the Mother Cell
## (timed modes; Nucleus has its own MOTHER CELL INCOMING).
func _boss_warning() -> void:
	if _boss_warn_at < 0.0 or world.def_on or world.state != "playing" or world.time < _boss_warn_at:
		return
	_boss_warn_at = -1.0
	if world.boss_index >= 0 or world.boss_killed:
		return
	Sfx.play("boss", 0.0, 1.3)
	Sfx.vibrate(60)
	hud.toast("The ground trembles... something big is coming", pal.player_hurt, 3.0, 30.0)


## Timed hints, and one hint on screen at a time (each shown once, ever).
func _update_hints() -> void:
	for hint in _hints.duplicate():
		if hint.has("at") and world.time >= float(hint.at):
			_queue_hint(hint)
	if _hint_queue.is_empty() or hud.hint_showing():
		return
	if campaign and (not world.coach().is_empty() or (world.tut != null and world.time < 24.0) or world.boss_index >= 0 or world.boss_arrive_t > 0.0 or world.time < 6.0 \
			or (world.boss_due_t() > 0.0 and world.boss_due_t() - world.time < 8.0)):
		return  # a first run's coach lines go first; tips wait their turn (round 3: 3 texts in the first 12 s)
	var next: Dictionary = _hint_queue.pop_front()
	hud.show_hint(_desk(str(next.text)))
	Save.hints_seen.append(next.id)
	Save.write()


## Outbreak button (or Q): start the frenzy if the meter is full.
## Swarm order from the fan-out menu (or keys 1-3).
func _set_order(o: int) -> void:
	if o == world.ally_order:
		hud.set_orders_open(false)
		return
	if not world.set_ally_order(o):
		Sfx.play("deny", 0.0)
		return
	hud.set_orders_open(false)


func _use_rift_power() -> void:
	if not world.use_rift_power():
		Sfx.play("deny", 0.0)


## The name card of a germ this player has never met.
func _new_germ_card(id: String, title: String, text: String) -> void:
	var seen: Array = Save.profile.settings.get("seen_traits", [])
	if seen.has(id):
		return
	var s2 := seen.duplicate()
	s2.append(id)
	Save.profile.settings["seen_traits"] = s2
	Save.write()
	hud.toast("NEW GERM: %s" % title.to_upper(), Color("#ffd166"), 3.6, 44.0)
	hud.toast(text, Color.WHITE, 3.6, 24.0)
	Sfx.play("elite", 0.0, 1.3)


## A hit from an ordinary germ's body (not a shot, an elite, a boss or a hazard).
func _plain_germ(cause: String) -> bool:
	for e in data.enemies:
		if e.id == cause:
			return str(e.behavior) != "boss"
	return false


## "elite_brute" -> "ELITE LUMP", "shot" -> "SHOT": what just hit you.
func _cause_name(cause: String) -> String:
	if cause == "wire":
		return "LIVE WIRE"
	var elite := cause.begins_with("elite_")
	var id := cause.trim_prefix("elite_")
	for e in data.enemies:
		if e.id == id:
			return ("ELITE " if elite else "") + str(e.name).to_upper()
	return id.to_upper().replace("_", " ")


func _use_ability() -> void:
	if not world.use_ability():
		Sfx.play("deny", 0.0)


func _use_item(k: int) -> void:
	if not world.use_item(k):
		Sfx.play("deny", 0.0)


## Your items for this run: two slots once you've ever had one; the daily
## brings its own (GameData, data/items.json). Side modes have none (their
## number keys are taken).
func _bring_items() -> void:
	hud.item_hint = false
	if not campaign or Items.list(data).is_empty():
		return
	if not _daily.is_empty():
		if str(_daily.get("item", "")) != "":
			world.set_items(data.items, [_daily.item], world.rng.seed, true, {_daily.item: int(data.items.max_uses)})
	elif Items.seen(Save.profile):
		world.set_items(data.items, Items.slots(Save.profile, data), world.rng.seed, false, Items.stock(Save.profile))
	hud.item_hint = world.items != null and not bool(Save.profile.settings.get("used_item", false))
	_item_told = false


var _item_told := false


## The first time: say what the glowing button is, once there are germs to use it on.
func _tell_items() -> void:
	if _item_told or not hud.item_hint or world.time < 12.0 or world.items.slots.is_empty() or not world.items.ready(world, 0) or world.hostile_count() < 15:
		return
	_item_told = true
	var d: Dictionary = world.items.defs[world.items.slots[0].id]
	hud.toast("%s: %s" % [str(d.name).to_upper(), "press 1" if hud.show_keys else "tap it"], GameData.color(str(d.color)), 3.5, 36.0)
	hud.toast(str(d.text), Color(pal.text, 0.95), 3.5, 24.0)


func _on_item_event(ev: Dictionary) -> void:
	match str(ev.type):
		"item_use":
			var d: Dictionary = world.items.defs[ev.id]
			if not bool(ev.free):  # gone from your stock at once, whatever happens to the run
				Items.spend(Save.profile, str(ev.id), Save.now())
			Save.profile.settings["used_item"] = true
			Save.write()
			hud.item_hint = false
			hud.pop(str(d.name).to_upper() + "!", GameData.color(str(d.color)), 1.1)
			Sfx.play({"gumball": "dash", "soda": "fizz", "coin": "coin_flip"}.get(ev.id, "upgrade"), 0.0)
			Sfx.vibrate(40)
			Analytics.event("item_use", {"id": ev.id, "t": int(world.time)})
		"item_found":
			Items.give(Save.profile, data, str(ev.id), 1, Save.now())
			Save.write()
			Analytics.event("item_found", {"id": ev.id})
		"item_back":
			hud.toast("+1 %s!" % str(world.items.defs[ev.id].name).to_upper(), GameData.color(str(world.items.defs[ev.id].color)), 2.0, 34.0)
			Sfx.play("upgrade", 0.0, 1.2)
		"gum_land":
			Sfx.play("thump", 0.0, 0.8)
			hud.toast(str(world.items.defs.gumball.tip), ItemArt.PINK, 2.2, 28.0)
		"gum_stick":
			Sfx.play("gum", 0.03, minf(0.85 + 0.03 * int(ev.n), 1.9))  # it climbs as the ball fills
		"gum_full":
			hud.pop("IT'S FULL!  KICK IT!", ItemArt.PINK, 2.0)
			Sfx.play("level_up", 0.0, 1.3)
		"gum_kick":
			Sfx.play("kick", 0.03)
			Sfx.vibrate(30)
		"gum_bounce":
			Sfx.play("kick", 0.05, 1.35)
		"gum_pop":
			Sfx.play("gum_pop", 0.0)
			Sfx.vibrate(90)
			hud.pop("GUMBALL x%d" % int(ev.n) if int(ev.n) > 0 else "POP!", ItemArt.PINK, 1.8)
			hitstop = maxf(hitstop, 0.05)
		"soda_bounce":
			Sfx.play("clank", 0.05)
			Sfx.vibrate(25)
		"soda_end":
			Sfx.play("gum_pop", 0.0, 0.8)
			if int(ev.bounces) > 0:
				hud.pop("%d BOUNCES" % int(ev.bounces), Color("#8fdcff"), 1.4)
		"coin_heads":
			Sfx.play("gold", 0.0)
			Sfx.vibrate(80)
			_start_slowmo(0.35, 0.4)
			hud.pop("HEADS!  %s" % ("SMASH THEM" if int(ev.n) > 0 else ""), pal.ui_accent, 1.6)
		"coin_tails":
			Sfx.play("boss", 0.0, 1.4)
			Sfx.vibrate(80)
			hud.pop("TAILS!  BEAT THE HOUSE", Color("#ff6a5a"), 1.8)
		"coin_elite":
			Sfx.play("bomb", 0.0, 0.8)


func _trigger_outbreak() -> void:
	if not world.trigger_outbreak():
		Sfx.play("deny", 0.0)


# ------------------------------------- content brought back into the campaign

## A menu button for a feature: locked ones are dim and say which stage opens
## them; a newly opened one wears NEW until it is pressed (settings.seen_features).
func _feature_button(id: String, icon_key: String, accent: Color, text: String, on_press: Callable, wide_btn: bool = false) -> Button:
	var open := _feature_open(id)
	var seen: Array = Save.profile.settings.get("seen_features", [])
	var act := func() -> void:
		if not open:
			Sfx.play("deny", 0.0)
			_menu_toast("Clear stage %d to open %s" % [int(Campaign.feature(data, id).get("stage", 1)), "the side modes" if id == "infection" else str(Campaign.feature(data, id).get("name", text))], 1.8, pal.ui_accent)
			return
		if not seen.has(id):
			var s: Array = Save.profile.settings.get("seen_features", []).duplicate()
			s.append(id)
			Save.profile.settings["seen_features"] = s
			Save.write()
		on_press.call()
	var label := text
	if not open and wide_btn:  # the half-width pair has no room for both
		var at_stage := int(Campaign.feature(data, id).get("stage", 1))
		label = ("%s  (STAGE %d)" % [text, at_stage]) if id == "infection" else ("STAGE %d" % at_stage)
	var face: Color = TILE_FACES.get(id, Color(0, 0, 0, 0)) if open else Color(0, 0, 0, 0)
	var b: Button = _hub_button(icon_key if open else "lock", accent if open else Color(0.6, 0.55, 0.75), label, act, "secondary", "", face) if wide_btn \
		else _tile_button(icon_key if open else "lock", accent if open else Color(0.6, 0.55, 0.75), text, act, face)
	b.set_meta("nav_id", "feature_%s" % id)
	if not open:
		b.modulate = Color(1, 1, 1, 0.55)
		if not wide_btn:
			_badge(b, "STAGE %d" % int(Campaign.feature(data, id).get("stage", 1)))
	elif id == "dailies":
		var waiting := Missions.unclaimed(_missions_today()).size()
		if waiting > 0:
			_badge(b, str(waiting))
	elif not seen.has(id) or (id == "infection" and _side_modes_open().any(func(x: Variant) -> bool: return not seen.has("side_" + str(x)))):
		_badge(b, "NEW")
	return b


## The cell shape that clearing stage `n` (1-based) opens, or {}.
func _stage_shape(n: int) -> Dictionary:
	for it in Cosmetics.items(data.cosmetics, "shape"):
		var u: Dictionary = it.get("unlock", {})
		if str(u.get("stat", "")) == "virulence_classic" and int(u.goal) == n:
			return it
	return {}


## A still cell (shape + colour), for unlock cards.
## A line of display text narrowed to fit its width (the font floor can't shrink).
class SqueezedText:
	extends Control
	var text := ""
	var font_size := 20

	func _draw() -> void:
		var f := UiKit.display_font()
		var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var at := Vector2(-w / 2.0, f.get_ascent(font_size))
		draw_set_transform(Vector2(size.x / 2.0, 0), 0.0, Vector2(minf(1.0, size.x / maxf(w, 1.0)), 1.0))
		draw_string_outline(f, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 3, UiKit.OUTLINE)
		draw_string(f, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.WHITE)


class CellIcon extends Control:
	var shape := ""
	var skin := {}

	func _draw() -> void:
		HeroArt.draw(self, size * 0.5 + Vector2(size.x * 0.06, 0), minf(size.x, size.y) * 0.34, shape, skin,
			{"head": Vector2.from_angle(-0.4), "ang": -0.4, "look": Vector2.from_angle(-0.4), "speed": 0.4})


## A side mode's picture: its organ's floor, the germs that live there and
## the mode's badge.
class ModeArt extends Control:
	var floor_key := ""
	var icon := ""
	var accent := Color.WHITE
	var locked := false
	var floor_tex: Texture2D  # held here: a texture loaded inside _draw is freed before it renders
	var germs: Texture2D

	func _ready() -> void:
		var path := "res://assets/processed/overhaul/bg_%s.png" % floor_key
		if ResourceLoader.exists(path):
			floor_tex = load(path)
		germs = load("res://assets/processed/overhaul/germs_df.png")

	func _draw() -> void:
		if floor_tex != null:
			draw_texture_rect_region(floor_tex, Rect2(Vector2.ZERO, size), Rect2(60, 60, minf(size.x, 440.0), minf(size.y, 440.0)), Color(1.6, 1.6, 1.6))
		var n := germs.get_width() / 16.0
		var rows := int(germs.get_height() / n) / 2
		for g in [[0, 0.16, 0.62, 92.0, 2], [1, 0.82, 0.3, 80.0, 5], [2, 0.86, 0.78, 66.0, 7], [6, 0.12, 0.22, 56.0, 3]]:
			var side: float = g[3] * size.y / 160.0
			var at := Rect2(Vector2(size.x * g[1], size.y * g[2]) - Vector2(side, side) / 2.0, Vector2(side, side))
			draw_texture_rect_region(germs, at, Rect2(int(g[4]) * n, int(g[0]) * n, n, n), accent)
			draw_texture_rect_region(germs, at, Rect2(int(g[4]) * n, (rows + int(g[0])) * n, n, n))
		var c := size / 2.0
		var r := size.y * 0.3
		draw_circle(c, r + 5.0, Color(0.05, 0.03, 0.11, 0.85))
		draw_arc(c, r + 5.0, 0, TAU, 40, accent, 4.0, true)
		IconArt.draw(self, icon, c, r * 2.0, accent)
		draw_rect(Rect2(Vector2.ONE, size - Vector2(2, 2)), Color(accent, 0.5), false, 2.0)
		if locked:
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.08, 0.05, 0.14, 0.6))


## The game's logo: deep letters with a side, and a hungry cell for the O.
## The title, two lines: all but the last word small on top, the last word big
## with your cell beside it, mouth open.
class Logo extends Control:
	const TOP := 0.66  # the top line's size, as a share of the big word's
	var word := ""
	var fs := 84
	var centred := false
	var gold := Color("#ffd166")

	func _get_minimum_size() -> Vector2:
		return Vector2(0, fs * 1.71)

	func _draw() -> void:
		var font := UiKit.display_font()
		var cut := word.rfind(" ")
		var top := word.substr(0, maxi(cut, 0))
		var big := word.substr(cut + 1)
		var z := fs
		var top_w := 0.0
		var big_w := 0.0
		var r := 0.0
		var row := 0.0
		var total := 0.0
		while true:  # as big as asked, or as wide as fits
			top_w = font.get_string_size(top, HORIZONTAL_ALIGNMENT_LEFT, -1, int(z * TOP)).x
			big_w = font.get_string_size(big, HORIZONTAL_ALIGNMENT_LEFT, -1, z).x
			r = z * 0.72 * 0.56  # a little taller than Lilita's capitals
			row = big_w + z * 0.14 + r * 2.0  # the word, a gap for its outline, the face
			total = maxf(top_w, row)
			if total <= size.x - 16.0 or z <= 40:
				break
			z -= 2
		var x0 := (size.x - total) / 2.0 if centred else 8.0
		var top_base := z * TOP * 0.95
		var base := top_base + z * 0.9
		_line(font, top, Vector2(x0 + (total - top_w) / 2.0, top_base), int(z * TOP), Color("#faf8ff"), Color("#786eaa"))
		var bx := x0 + (total - row) / 2.0
		_line(font, big, Vector2(bx, base), z, gold.lightened(0.12), Color("#c9602a"))
		_face(Vector2(bx + row - r, base - z * 0.36), r, z)

	## One line: outline, then the letters' side, then their face.
	func _line(font: Font, text: String, p: Vector2, z: int, face: Color, side: Color) -> void:
		draw_string_outline(font, p + Vector2(0, z * 0.09), text, HORIZONTAL_ALIGNMENT_LEFT, -1, z, int(z * 0.22), Color("#140a24"))
		draw_string_outline(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, z, int(z * 0.22), Color("#140a24"))
		for d in [0.09, 0.06, 0.03]:
			draw_string(font, p + Vector2(0, z * d), text, HORIZONTAL_ALIGNMENT_LEFT, -1, z, side)
		draw_string(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, z, face)

	func _face(c: Vector2, r: float, z: int) -> void:
		draw_circle(c + Vector2(0, z * 0.07), r + z * 0.07, Color("#140a24"))
		draw_circle(c, r + z * 0.07, Color("#140a24"))
		draw_circle(c + Vector2(0, z * 0.05), r, Color("#aab4e6"))
		draw_circle(c, r * 0.95, Color("#f4f6ff"))
		draw_line(c + Vector2(-r * 0.86, -r * 0.42), c + Vector2(r * 0.86, -r * 0.42), Color("#ff3d5e"), r * 0.34)
		for side in [-0.34, 0.34]:
			var e := c + Vector2(r * side, -r * 0.02)
			draw_circle(e, r * 0.23, Color("#140a24"))
			draw_circle(e + Vector2(r * 0.07, -r * 0.07), r * 0.08, Color.WHITE)
			draw_line(c + Vector2(r * side * 1.8, -r * 0.34), c + Vector2(r * side * 0.35, -r * 0.17), Color("#140a24"), r * 0.11)
		var mouth := PackedVector2Array([c + Vector2(-r * 0.42, r * 0.3)])
		for i in 9:
			var a := PI - PI * i / 8.0
			mouth.append(c + Vector2(cos(a) * r * 0.42, r * 0.3 + sin(a) * r * 0.45))
		draw_colored_polygon(mouth, Color("#140a24"))
		draw_circle(c + Vector2(0, r * 0.62), r * 0.14, Color("#ff6b8f"))


## The side modes: each with its own difficulty levels (the Virulence ladder
## these modes always had), or locked until its stage is cleared.
func _show_side_modes() -> void:
	var seen: Array = Save.profile.settings.get("seen_features", []).duplicate()
	for x in _side_modes_open():
		if not seen.has("side_" + str(x)):
			seen.append("side_" + str(x))
	Save.profile.settings["seen_features"] = seen
	Save.write()
	_menu_page = "side"
	_menu_bg.show_hero = false
	var col: VBoxContainer = _menu[1]
	UiKit.clear(col)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 14)
	page.add_child(UiKit.header("SIDE MODES", pal.ui_accent, _show_menu))
	page.add_child(UiKit.label("Different rules, same cell. They pay gold and Genes.", 22, Color(pal.text, 0.75)))
	var holder: BoxContainer = HBoxContainer.new() if landscape else VBoxContainer.new()
	holder.alignment = BoxContainer.ALIGNMENT_CENTER
	holder.add_theme_constant_override("separation", 14)
	page.add_child(holder)
	var first: Button = null
	for f in Campaign.features(data):
		if str(f.kind) != "mode":
			continue
		var id := str(f.id)
		var md: Dictionary = {}
		for x in data.modes:
			if str(x.id) == id:
				md = x
		var open := _feature_open(id)
		var accent := GameData.color(str(md.get("color", "#5ce1e6")))
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UiKit.card(Color("#221a40"), Color(accent, 0.85 if open else 0.3), 24, 16))
		card.custom_minimum_size.x = 400 if landscape else 620
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 8)
		card.add_child(v)
		var art := ModeArt.new()
		art.floor_key = str(f.get("floor", ""))
		art.icon = str(md.get("icon", "mode_classic"))
		art.accent = accent
		art.locked = not open
		art.custom_minimum_size = Vector2(0, 160 if landscape else 96)
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		art.clip_contents = true
		v.add_child(art)
		v.add_child(UiKit.display(UiKit.label(str(f.name), 36, accent if open else Color(accent, 0.5)), 6))
		var d := UiKit.label(str(f.desc), 19, Color(pal.text, 0.85 if open else 0.5))
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d.custom_minimum_size = Vector2(340, 112 if landscape else 0)  # desktop cards line up
		v.add_child(d)
		if not open:
			v.add_child(UiKit.chip("CLEAR STAGE %d TO OPEN" % int(f.stage), Color("#3a2f66"), Color.WHITE, 20))
		else:
			var play := UiKit.button("PLAY", _start_side.bind(id), 88 if landscape else 76, "primary")
			play.set_meta("nav_id", "side_play_%s" % id)
			if landscape:
				v.add_child(_difficulty_stepper(id))
				v.add_child(play)
			else:  # one row: three cards fit a phone without the page shrinking
				var row := HBoxContainer.new()
				row.add_theme_constant_override("separation", 16)
				row.add_child(_difficulty_stepper(id))
				play.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				row.add_child(play)
				v.add_child(row)
			if first == null:
				first = play
		holder.add_child(card)
	col.add_child(page)
	if first != null:
		KeyNav.first(first)
	UiKit.screen_in(page, "side")


## < DIFFICULTY n > for a side mode. A press changes the number where it is:
## nothing else on the page moves.
func _difficulty_stepper(id: String) -> Control:
	var step := HBoxContainer.new()
	step.alignment = BoxContainer.ALIGNMENT_CENTER
	step.add_theme_constant_override("separation", 12)
	var num := UiKit.display(UiKit.label("", 28 if landscape else 24, Color.WHITE), 4)
	num.custom_minimum_size.x = 180 if landscape else 156
	num.autowrap_mode = TextServer.AUTOWRAP_OFF
	var arrows: Array[Button] = []
	var refresh := func() -> void:
		var lv := Save.profile.virulence_selected(id)
		num.text = "%s %d" % [str(data.difficulty.name).to_upper(), lv]
		arrows[0].disabled = lv <= 1
		arrows[1].disabled = lv >= Save.profile.virulence_unlocked(id)
	for dir in [-1, 1]:
		var b := Button.new()
		b.custom_minimum_size = Vector2(72, 60)
		b.text = "<" if dir < 0 else ">"
		UiKit.style_button(b, "secondary")
		UiKit.press_feedback(b)
		b.set_meta("nav_id", "side_%s_%d" % [id, dir])
		b.pressed.connect(func() -> void:
			Sfx.play("click", 0.0)
			Save.profile.set_virulence(id, Save.profile.virulence_selected(id) + dir)
			Save.write()
			refresh.call())
		arrows.append(b)
	step.add_child(arrows[0])
	step.add_child(num)
	step.add_child(arrows[1])
	refresh.call()
	return step


# ------------------------------------------------------------ Today's Strain

var _daily := {}  # this run's plan (Daily.plan); {} = any other run
var _daily_ask := {}  # what the next _start_run plays
var _daily_got := []  # rewards paid during this try


func _strain_open() -> bool:
	return stages_build and bool(data.daily.get("enabled", false)) and _feature_open("strain")


func _daily_date() -> String:
	return Daily.today_utc(Cheats.daily_shift)


## Today's record; a match that runs past midnight keeps its own day.
func _daily_state() -> Dictionary:
	return Daily.state(Save.profile, data, _daily_date() if _daily.is_empty() else str(_daily.date))


func _daily_plan() -> Dictionary:
	var p := Daily.plan(data, _daily_date())
	if Cheats.daily_power != "":
		for q in data.daily.powers:
			if str(q.id) == Cheats.daily_power:
				p.power = q
	return p


func _start_daily() -> void:
	_daily = {}
	_daily_ask = _daily_plan()
	_daily_state()
	_start_run()


## The Daily button: the match first, or the missions when some wait to be claimed.
func _show_daily_page() -> void:
	if _strain_open() and Missions.unclaimed(_missions_today()).is_empty():
		_show_strain()
	else:
		_show_missions()


func _show_strain() -> void:
	_daily = {}
	_menu_page = "strain"
	_menu_bg.show_hero = false
	var col: VBoxContainer = _menu[1]
	UiKit.clear(col)
	var page := StrainScreen.new()
	page.custom_minimum_size.x = 1400 if UiKit.wide else 660
	page.add_child(UiKit.header(str(data.daily.name), pal.ui_accent, _show_menu, [_gold_pill(Save.gold)], 46 if UiKit.wide else 32))
	page.best_ever = int(Save.profile.records.get("daily", {}).get("best_time", 0))
	page.lab_open = _feature_open("lab")
	page.on_play = _start_daily
	page.build(data, _daily_plan(), _daily_state(), pal)
	_add_daily_tabs(page, true)
	col.add_child(page)
	Save.write()  # (today's record, with its style, is fixed from the first look)
	UiKit.screen_in(page, "missions")


## TODAY'S STRAIN | MISSIONS, under the page's header.
func _add_daily_tabs(page: VBoxContainer, strain: bool) -> void:
	var waiting := Missions.unclaimed(_missions_today()).size()
	_page_tabs(page, [["TODAY'S STRAIN", strain, _show_strain], ["MISSIONS", not strain, _show_missions, waiting if strain else 0]])


## Two pages behind one menu button: tabs in the header (wide) or under it.
## Each tab is [text, chosen, open it, badge count].
func _page_tabs(page: VBoxContainer, tabs: Array) -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	for f in tabs:
		var b := UiKit.button(f[0], func() -> void: pass, 58, "primary" if f[1] else "secondary")
		b.custom_minimum_size.x = 270 if UiKit.wide else 300
		b.add_theme_font_size_override("font_size", UiKit.fs(24))
		b.set_meta("nav_id", "daily_tab_%s" % str(f[0]).left(3))
		if not f[1]:
			b.pressed.connect(f[2])
		row.add_child(b)
		if f.size() > 3 and int(f[3]) > 0:
			_badge(b, str(f[3]))
	if UiKit.wide:  # in the header: the missions fill the page's height
		var head := page.get_child(0)
		head.add_child(row)
		head.move_child(row, 2)
	else:
		page.add_child(row)
		page.move_child(row, 1)


## Pays a reward the second it is reached (saved at once, so dying or closing
## the tab loses nothing).
func _pay_daily() -> void:
	if world.time < _daily_next_t or world.state != "playing":
		return
	var st := _daily_state()
	var got := Daily.pay(Save.profile, data, st, world.time, _feature_open("lab"), Save.now(), str(_daily.get("item", "")))
	_daily_got.append_array(got)
	_daily_ladder()
	if got.is_empty():
		return
	Save.write()
	Sfx.play("chest", 0.0)
	Sfx.vibrate(60)
	for g in got:
		hud.daily_gold += int(g.gold)
		var parts := []
		if int(g.gold) > 0:
			parts.append("+%d GOLD" % int(g.gold))
		if int(g.genes) > 0:
			parts.append("+%d GENES" % int(g.genes))
		if str(g.style) != "":
			parts.append("NEW STYLE: %s" % str(Cosmetics.find(data.cosmetics, str(g.style)).name).to_upper())
		if str(g.item) != "":
			parts.append("+1 %s TO KEEP" % str(Items.find(data, str(g.item)).name).to_upper())
		hud.toast("%s!" % UiKit.fmt_time(float(g.reward.t)), Color("#7cff9b"), 2.2, 50.0)
		hud.toast("  ".join(parts), pal.ui_accent, 2.2, 30.0)
		Analytics.event("daily_reward", {"id": str(g.reward.id), "day": int(_daily.number)})


var _daily_next_t := 0.0


func _daily_ladder() -> void:
	var next := Daily.next_reward(data.daily, _daily_state(), world.time)
	_daily_next_t = float(next.t) if not next.is_empty() else INF
	hud.daily_next = float(next.t) if not next.is_empty() else 0.0


## A finished try: your day's record, the lifetime counters, then the page.
func _finish_daily() -> void:
	_hide_all()
	_set_screen("results")
	_daily_next_t = 0.0
	var st := _daily_state()
	_daily_got.append_array(Daily.pay(Save.profile, data, st, world.time, _feature_open("lab"), Save.now(), str(_daily.get("item", ""))))
	var run := Daily.run_entry(world, int(_daily.number), int(_daily.rules_version))
	var best_before := int(st.best.get("time", 0))
	var ever_before := int(Save.profile.records.get("daily", {}).get("best_time", 0))
	var is_best := Daily.record(st, run)
	_summary = Progression.run_summary(world, false, "daily", data.online.score)
	_summary.boss_killed = world.bosses_down > 0
	var mine := _summary.duplicate(true)  # a borrowed cell: its own time and kills count, its level, streak and starting evolution don't
	mine.level = 0
	mine.best_streak = 0
	for id: String in [str(_daily.weapon), str(_daily.second)]:
		if id == str(_daily.weapon) or bool(_daily.power.get("both_evolved", false)):
			mine.evolved_ids.erase(world.evolved.get(id, ""))
			if mine.weapons.has(id):
				mine.weapons[id].evolved = false
	var had_cosmetics := Cosmetics.earned_ids(data.cosmetics, Save.profile)
	_new_achievements = Save.profile.record_run(mine, data.online.achievements, Save.now(), {})
	_new_cosmetics = Cosmetics.newly_earned(data.cosmetics, had_cosmetics, Cosmetics.earned_ids(data.cosmetics, Save.profile))
	_missions_done = Missions.record_run(Save.profile, _missions_cfg(), _summary, _today(), _mission_modes(), Save.now(), _missions_ctx()) if _feature_open("dailies") else []
	_virulence_cleared = 0
	_results_gold = 0
	_results_doubled = false
	view.player_popped = true
	Online.report_run(mine, data.online.leaderboards, _new_achievements)
	if is_best:
		Online.submit_score("daily_time", int(run.time))
	Save.write()
	Analytics.event("daily_end", {"day": int(_daily.number), "t": int(run.time), "kills": int(run.kills), "try": int(st.tries), "power": str(_daily.power.id), "cause": world.death_cause})
	_build_daily_results(run, st, best_before, ever_before)


func _build_daily_results(run: Dictionary, st: Dictionary, best_before: int, ever_before: int) -> void:
	var col: VBoxContainer = _results[1]
	UiKit.clear(col)
	if is_instance_valid(_results_wallet):
		_results_wallet.queue_free()
	col.add_theme_constant_override("separation", 14 if landscape else 10)
	var t := int(run.time)
	var record := t > ever_before and ever_before > 0
	var head := "NEW RECORD!" if record else ("BEST TODAY!" if best_before > 0 and t > best_before else str(data.daily.name))
	col.add_child(UiKit.display(UiKit.label(head, 54, pal.ui_accent), 12))
	col.add_child(UiKit.display(UiKit.label("DAILY #%d  ·  %s" % [int(run.day), str(_daily.power.name)], 20, GameData.color(str(_daily.power.color))), 4))
	var big := UiKit.display(UiKit.label("", 104, Color.WHITE), 14)
	col.add_child(big)
	var tw := big.create_tween()
	tw.tween_method(func(q: float) -> void: big.text = UiKit.fmt_time(t * q), 0.0, 1.0, 0.9).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var line := "%s kills" % Cosmetics._thousands(int(run.kills))
	if world.bosses_down > 0:
		line += "  ·  %d boss%s" % [world.bosses_down, "" if world.bosses_down == 1 else "es"]
	if world.death_cause != "":
		line += "  ·  popped by: %s" % _cause_name(world.death_cause).capitalize()
	col.add_child(UiKit.label(line, 21, Color(pal.text, 0.85)))
	var tiles := HBoxContainer.new()
	tiles.add_theme_constant_override("separation", 12)
	if landscape:
		tiles.add_child(_stat_tile("BEST TODAY", float(st.best.time), "time", -1.0))
		tiles.add_child(_stat_tile("BEST EVER", float(maxi(ever_before, t)), "time", -1.0))
		col.add_child(tiles)
	else:  # a phone needs the room for the rewards
		tiles.free()
		col.add_child(UiKit.label("Best today %s  ·  best ever %s" % [UiKit.fmt_time(float(st.best.time)), UiKit.fmt_time(float(maxi(ever_before, t)))], 21, Color(pal.text, 0.85)))
	var split_at := col.get_child_count()
	# What it paid, and what is next.
	var card := UiKit.panel(Color("#2a1f52"), Color("#7cff9b", 0.4), 22, 16)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	card.add_child(v)
	var lab := _feature_open("lab")
	v.add_child(UiKit.display(UiKit.label("YOU GOT" if not _daily_got.is_empty() else "NO NEW REWARD THIS TIME", 30 if not _daily_got.is_empty() else 25, Color("#7cff9b") if not _daily_got.is_empty() else Color(pal.text, 0.85)), 6))
	if not _daily_got.is_empty():
		v.add_child(_unlock_cards(_daily_cards(), true, 0.4))
	elif not st.claimed.is_empty():
		v.add_child(UiKit.label("Each reward is paid once a day. The ticked ones are already yours.", 18, Color(pal.text, 0.75)))
	var next := Daily.next_reward(data.daily, st)
	if not next.is_empty() or _daily_got.is_empty():
		v.add_child(StrainScreen.ladder(data, st, pal, lab, 520.0 if landscape else 580.0))
	if next.is_empty():
		v.add_child(UiKit.label("You have every reward for today.", 20, Color(pal.text, 0.8)))
	else:
		var short := int(next.t) - t
		v.add_child(UiKit.label("%d more second%s for: %s" % [short, "" if short == 1 else "s", StrainScreen.reward_name(data, st, next, lab)], 21, Color("#7cff9b")))
	col.add_child(card)
	var unlocks := _unlock_items(false)
	if not unlocks.is_empty():
		col.add_child(_unlock_cards(unlocks, true, 0.4))
	var again := KeyNav.first(UiKit.button("TRY AGAIN", _start_daily, 112, "primary"))
	again.add_theme_font_size_override("font_size", UiKit.fs(42))
	col.add_child(again)
	var say := Daily.share_line(str(bal.title), int(run.day), st.best)
	var copy := UiKit.button("COPY MY RESULT", func() -> void: pass, 76)
	copy.pressed.connect(func() -> void:
		copy.text = "COPIED!" if _copy_text(say) else "COULD NOT COPY"
		Analytics.event("daily_share", {"day": int(run.day)}))
	col.add_child(copy)
	if landscape:
		col.add_child(UiKit.label(say, 18, Color(pal.text, 0.6)))
	col.add_child(_text_button("Menu", func() -> void:
		_show_menu()
		_show_strain()))
	_two_columns(col, split_at)
	if not _results[0].visible:
		UiKit.reveal(_results)


## One card for each thing this daily run paid (UiKit cards, _unlock_cards).
func _daily_cards() -> Array:
	var px := 76.0 if landscape else 62.0
	var out := []
	for g in _daily_got:
		var at := UiKit.fmt_time(float(g.reward.t))
		if str(g.item) != "":
			out.append({"kind": at, "name": str(Items.find(data, str(g.item)).name), "accent": Color("#8fdcff"), "icon": ItemsScreen.Pic.make(str(g.item), px)})
		if str(g.style) != "":
			var it := Cosmetics.find(data.cosmetics, str(g.style))
			out.append({"kind": at, "name": "%s style" % it.name, "accent": Color("#ff7ac8"), "icon": TrophyScreen.swatch(it, px / 90.0, Cosmetics.look(data.cosmetics, Save.profile), pal)})
		if int(g.gold) > 0:
			var icon: String = {"chest": "chest", "badge": "trophy"}.get(str(g.reward.kind), "gold")
			var what := "+%d gold" % int(g.gold)
			if str(g.reward.kind) == "badge":
				what = "Badge " + what
			if int(g.genes) > 0:
				what += " +%d Genes" % int(g.genes)
			out.append({"kind": at, "name": what, "accent": pal.ui_accent, "icon": UiKit.glow_icon(icon, pal.ui_accent, int(px))})
		elif int(g.genes) > 0:
			out.append({"kind": at, "name": "+%d Genes" % int(g.genes), "accent": Color("#7cffc4"), "icon": UiKit.glow_icon("gene", Color("#7cffc4"), int(px))})
	return out


func _start_side(id: String) -> void:
	_side = id
	campaign = false
	Save.mode = id
	_start_run()
