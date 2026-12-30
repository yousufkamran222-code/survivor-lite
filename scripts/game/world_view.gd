class_name WorldView
extends Node2D
## Draws the World. Performance matters most here on phones, so anything that
## exists in large numbers (enemies, gems, bullets, shots, particles) is drawn
## through SpriteBatch (same-texture rects the renderer merges, using generated
## white textures tinted per sprite). The background is one tiled texture. Only a handful of
## things (player, orbit, nova rings, chain sparks, damage numbers, boss bar)
## use immediate _draw calls on the top layer.
## Also owns short-lived effects and camera shake, driven by World events and
## data/balance.json "juice".

const BG_TILE := preload("res://assets/processed/bg_tile.png")
const ENEMY_DIRS := 16  # eye directions baked into the enemy atlas
const DF_BODY := 0.6  # overhaul germ atlas: body radius / frame half-width (tools/build_assets.py DF_BODY)

var world: World
var bal: Dictionary
var juice: Dictionary
var _boss_type := -1  # overhaul: the boss's enemy index (drawn from its own hi-res atlas)
var _boss_batch: SpriteBatch
var _detail_row0 := 0  # overhaul atlas: first detail row (eyes + gloss), 0 = no detail layer
var _player_eyes := false  # overhaul: googly eyes on the player cell (balance.overhaul.player_eyes)
var _player_scale := 1.0  # overhaul: the player cell drawn bigger than its hit circle (balance.overhaul.player_draw_scale)
var _germ_scale := 1.0  # overhaul: germs drawn a little bigger than their hit circle (balance.overhaul.germ_draw_scale)
var _darkfield := false  # overhaul art on (balance.overhaul.art "darkfield" with the overhaul on)
var _bg_tex: Texture2D = BG_TILE
var _bg_default: Texture2D = null  # the overhaul's own floor (stages swap theirs in)
var _floor: Node2D  # draws the tiled floor (the only repeat-enabled node)
var _cut: Texture2D  # stage 1's gash (null elsewhere)
## The text legibility floor (Main sets it with UiKit.min_fs). Kept here: the
## view must not reference UiKit, which needs the Sfx autoload that tool
## scripts (the benchmarks) compile without.
static var min_fs := 0


static func _fs(size: int) -> int:
	return maxi(size, min_fs)

var _flow: SpriteBatch  # the current's cells and streaks (node rotated to the flow)
var _props: Node2D  # drifting organ scenery behind everything
var _prop_kinds: Array = []  # [atlas cell, ...] for this floor
var _prop_tint := Color.WHITE
var _land_tex: Texture2D  # this organ's floor landmarks (null: the old faint scenery)
var _land_key := ""
var _land_cfg: Dictionary = {}  # balance.overhaul.landmarks
var _land_off := Vector2.ZERO  # each run lays them out differently
var _land_order: Array = [0, 1, 2, 3, 4, 5]
var _props_tex: Texture2D
var _ab_tex: Texture2D  # the antibody (overhaul orbit orbs)
var _type_scale := PackedFloat32Array()  # per germ type draw size (balance.overhaul.germ_type_scale)
var _chest_tex: Texture2D  # the overhaul chest (CHEST_ATLAS)
var _pickup_tex: Texture2D  # the overhaul pickups: heal, bomb, vacuum
var _rays_tex: Texture2D
const CHEST_ATLAS := "res://assets/processed/overhaul/chest.png"
var _bullet_scale := 1.0  # juice.bullet_scale: bolts drawn bigger than their hit radius
var pal := {}
var enemy_colors: Array = []
var cam: Camera2D
var cam_zoom := 1.0  # current zoom (HUD arrows need it)
var base_zoom := 1.0  # landscape (CrazyGames build): keeps the portrait view's diagonal of dish on screen
var _hold_k := 0.0  # 0..1: the camera holds still for the soda ride (RunItems.ride_at)
var _gum_sq := 0.0  # the gumball's squash after a landing, a kick or a wall
var _coin_show := {}  # the coin's side, shown for a moment
var _look := Vector2.ZERO  # camera look-ahead offset (juice.cam_lead_s)
var _glance_at := Vector2.ZERO  # W7: the camera glances toward a point (the Mother Cell's entrance)
var _glance_t := 0.0
const GLANCE_S := 1.4
var _zoom_crowd := 1.0  # eases out as the crowd grows (juice.cam_crowd_zoom)
var _zoom_punch := 0.0  # short zoom-in on big moments
var _nova_flash := 0.0  # weapon auras: brief flashes when the weapon fires
var _seq_zoom := 0.0  # evolution sequence: extra camera push-in
var _seq_glow := 0.0  # evolution sequence: glow on the cell (0..1)
var _seq_color := Color.WHITE
var _chain_flash := 0.0
var _army_ev := false  # drawing an attack of the Army (_army_event)
var _army_col := Color("#9fdcff")
var _army_fx_a := 0.4
var _spark_ang := 0.0  # where the Nerve Spark crackle shows on the rim
var _spark_t := 0.0
var font: Font
var fx: Array = []
## W8: plain "dot" particles (most effects late game: ~100 a frame) live in
## packed arrays instead of `fx` dictionaries: same motion and look, but the
## effects loops no longer walk them. `fx_count()` = both.
var _pd_pos := PackedVector2Array()
var _pd_vel := PackedVector2Array()
var _pd_col := PackedColorArray()
var _pd_r := PackedFloat32Array()
var _pd_t := PackedFloat32Array()
var _pd_life := PackedFloat32Array()
var _pd_grav := PackedFloat32Array()
var _pd_drag := PackedFloat32Array()  # 0 = no drag
var shake := 0.0
var _damage_numbers := 0

var _gems: SpriteBatch
var _shots: SpriteBatch
var _enemies: SpriteBatch
var _allies: SpriteBatch
var _bullets: SpriteBatch
var _bolt_core: SpriteBatch  # W8: own bolts' glow + head + core baked into one sprite (darkfield, disc style)
var _bolt_core_key := ""
var _streaks: SpriteBatch  # W8: bolt tails as one quad each, drawn under _bullets (own batch: mixing quads into _bullets broke its batching)
var _dots: SpriteBatch
var _top: Node2D
var _view_rect := Rect2()  # the visible dish this frame (+80 px), for culling
var evo_colors := {}  # weapon id -> Color of its evolution
var elite_color := Color("#ffd166")
var _hurt_t := 0.0  # blink only after real hits, not during dash iframes
var _terr_img: Image
var _terr_tex: ImageTexture
var _land_color := Color(0.36, 0.88, 0.9, 0.3)
# Animated claim fill (Infection): newly claimed tiles appear in a wave that
# spreads from where the loop closed (juice.claim_fill_speed px/s, capped at
# claim_fill_max_s), each flashing white as the wave reaches it.
var _claim_pending := {}  # tile -> view time it appears
var _claim_wave: Array = []  # [tile, age] of tiles that just appeared (flash)
var _land := {}  # crazygamesv2 V2 land look (balance.overhaul.land with the overhaul on; empty = old look)
var _shown := PackedByteArray()  # 1 = tile drawn as land (follows the claim wave)
var _edge := PackedVector2Array()  # land outline segments (marching squares), rebuilt when land changes
var _edge_dirty := false
var _edge_t := -1.0
var _lost: Array = []  # [pos, age] of land just eaten back (red flash)
var _view_t := 0.0
var _blob_scale := 1.0
var _core_flash := 0.0
var digits: DigitAtlas  # set by Main; baked digits for damage numbers
var _splats: SpriteBatch  # goo left on the floor by kills (under everything)
var _plague: SpriteBatch  # Outbreak's toxic trail
var _rings: SpriteBatch  # kill rings (batched ring texture)
var _bubbles: SpriteBatch  # W6 Shielded curveball: one bubble ring per shielded germ
var _sp_pos := PackedVector2Array()
var _sp_size := PackedFloat32Array()
var _sp_col := PackedColorArray()
var _sp_t := PackedFloat32Array()
var _sp_next := 0
var _num_by_uid := {}  # enemy uid -> its live damage number (merging)
var _sparks_left := 0  # hit sparks still allowed this frame
var _kills_this_frame := 0  # multi-kill punch (juice.multikill_*)
var _kill_sum := Vector2.ZERO
var _shake_t := 0.0
var shake_setting := 1.0  # Settings → Screen shake (0, 0.5, 1, 1.5)
var _cell_tex: Texture2D
var _disc_tex: Texture2D
var _glow_tex: Texture2D  # soft radial glow (under elites, the boss and the player)
var _face := 0.0  # smoothed facing angle (visual only; World's aim snaps)
var _head := Vector2.RIGHT  # the hero's face direction, eased (length drops as it turns right round)
var _squash := 0.0  # current stretch along the movement direction
var _move_ang := 0.0
var _hurt_squish := 0.0
var _cell_t := 0.0
# Telegraph data per enemy type (from enemies.json): Lancer dash lane length
# and wind-up, Spitter fire range.
var _dash_len := PackedFloat32Array()
var _windup := PackedFloat32Array()
var _fire_range := PackedFloat32Array()
## CPU ms spent in this view since Main last read it (fill + draw recording);
## Main resets it each frame (benchmark and perf readout).
var cpu_ms := 0.0
## Cosmetics (data/cosmetics.json via Cosmetics.look; set by Main with
## set_look). Visual only.
var _skin := {}
var _shape := HeroArt.DEFAULT_SHAPE  # the cell's shape (overhaul; HeroArt)
var _wstyle := {}
var _pop := {}
var _trail := {}  # dash trail look
var _trails: SpriteBatch  # dash-trail particles (the trail's shape texture)
var _pops: SpriteBatch  # pop-style particles (the style's shape texture)
var _elite_rings: SpriteBatch  # one ring sprite per elite (a segmented arc was ~28 draw commands each)
var _elites := PackedInt32Array()  # this frame's elite germs (collected by _fill_enemies)
var _telegraphers := PackedInt32Array()  # ... and every germ with something to telegraph
var _splat_frame := 0
var _bolt_heads: SpriteBatch  # weapon-style bolt shapes (stars, hearts, ...)
var _shaped := false  # the bolt's weapon style has its own head shape
var _orb_shape := "disc"  # Antibodies' style shape (WD D3)
var _zapped := {}  # S4 Neural Storm: uid -> seconds left of the electric crackle on a germ it hit
var _forks_now := 0  # S4: Neural Storm forks seen this frame (each starts a little later)
var _heat: Array = []  # S3 Fever Spike: [pos, radius², time left, life] per pulse, germs inside glow hot
var _inhale := 0.0  # S3: seconds left of the heat drawn back in between Fever Spike's pulses
var _inhale_r := 0.0
var _wfx := {}  # R5 weapon spectacle on the dark slide (balance.overhaul.weapon_fx; empty = old look)
var q_fx := 1.0  # W1 auto quality (AutoQuality tier knobs, set by Main): share of perf.max_effects
var q_sparks := 1.0  # share of juice.hit_sparks_per_frame
var q_tail := 1.0  # share of the bolt tail discs (a shorter tail)
var q_glow := true  # false: skip the faint wide glow under chains, Neural Storm, Fever rings, the Lash and the Ray


var _num_big := false
var _num_cap := 999


func setup(game_data: Dictionary) -> void:
	bal = game_data.balance
	juice = bal.juice
	_bullet_scale = float(juice.get("bullet_scale", 1.0))
	var ov: Dictionary = bal.get("overhaul", {})
	_wfx = ov.get("weapon_fx", {}) if bool(bal.get("overhaul_on", false)) and str(ov.get("art", "")) == "darkfield" else {}
	_land = ov.get("land", {}) if bool(bal.get("overhaul_on", false)) else {}
	for k in bal.palette:
		pal[k] = GameData.color(bal.palette[k])
	enemy_colors.clear()
	_dash_len.clear()
	_windup.clear()
	_fire_range.clear()
	for e in game_data.enemies:
		enemy_colors.append(GameData.color(e.color))
		_dash_len.append(float(e.get("dash_speed", 0.0)) * float(e.get("dash_s", 0.0)))
		_windup.append(float(e.get("windup_s", 1.0)))
		_fire_range.append(float(e.get("keep_distance", 0.0)) + 220.0)
	font = ThemeDB.fallback_font
	if bool(bal.get("overhaul_on", false)):  # the game's own chunky face for words in the dish (not UiKit: benchmarks compile this without autoloads)
		var df: FontFile = load("res://assets/raw/lilita_one/LilitaOne-Regular.ttf")
		if df != null:
			df.fallbacks = [ThemeDB.fallback_font]
			font = df
	for ev in game_data.get("evolutions", []):
		evo_colors[ev.weapon] = GameData.color(ev.color)
	elite_color = GameData.color(game_data.waves.elites.color)
	if cam != null:
		return
	# Only the floor tiles. A repeat-enabled CanvasItem draws every other
	# small texture shifted by half a tile (round glows, auras and halos came
	# out as squares), so the tile gets its own node behind everything.
	texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
	_floor = Node2D.new()
	_floor.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_floor.show_behind_parent = true
	_floor.draw.connect(_draw_floor)
	add_child(_floor)
	var perf: Dictionary = bal.perf
	var disc := ShapeTextures.disc(64)  # big pops/halos stay round
	# The Bloodstream current: one batch turned to the current's angle, behind
	# this node's own drawing (drawing it shape by shape cost 70 draw calls,
	# and his phone ran that stage at 30-40 fps).
	_props = Node2D.new()
	_props.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
	_props.show_behind_parent = true
	_props.draw.connect(_draw_props)
	add_child(_props)
	_flow = SpriteBatch.new()
	_flow.setup(disc, 520)
	_flow.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
	_flow.show_behind_parent = true
	add_child(_flow)
	_splats = _batch(ShapeTextures.splat(), int(juice.get("splat_max", 50)))
	_plague = _batch(ShapeTextures.splat(), 200)
	var faceted := str(bal.get("overhaul", {}).get("art", "")) == "darkfield" and bool(bal.get("overhaul_on", false))
	_gems = _batch(load("res://assets/processed/overhaul/gem.png") if faceted else ShapeTextures.diamond(), int(bal.xp.max_gems) * 3)
	_shots = _batch(disc, int(perf.max_enemy_shots) * 3)
	_darkfield = bool(bal.get("overhaul_on", false)) and str(bal.get("overhaul", {}).get("art", "")) == "darkfield"
	if _darkfield:  # R1: one atlas row per germ type, so each type has its own shape
		ShapeTextures.goo(0)  # the hazard puddles: built while loading, not mid-fight
		ShapeTextures.goo(1)
		_bg_tex = load("res://assets/processed/overhaul/bg_df.png")
		var atlas: Texture2D = load("res://assets/processed/overhaul/germs_df.png")
		# Two sprites per germ (tinted body, then untinted eyes + gloss from the detail rows below).
		_enemies = _batch(atlas, (int(game_data.waves.max_alive) + 120) * 2, ENEMY_DIRS, game_data.enemies.size() * 2)
		_detail_row0 = game_data.enemies.size()
		_enemies.use_pairs(_detail_row0)
		# The Mother Cell: her own 192 px atlas (row 0 body, row 1 detail) in a batch right after the germs.
		for k in game_data.enemies.size():
			if str(game_data.enemies[k].get("behavior", "")) == "boss":
				_boss_type = k
		if _boss_type >= 0 and ResourceLoader.exists("res://assets/processed/overhaul/boss_df.png"):
			_boss_batch = _batch(load("res://assets/processed/overhaul/boss_df.png"), 16, ENEMY_DIRS, 3)
		_germ_scale = float(bal.get("overhaul", {}).get("germ_draw_scale", 1.0))
		var ts: Dictionary = bal.get("overhaul", {}).get("germ_type_scale", {})
		_type_scale.clear()
		for e in game_data.enemies:
			_type_scale.append(float(ts.get(str(e.id), 1.0)))
		_player_scale = float(bal.get("overhaul", {}).get("player_draw_scale", 1.0))
		_player_eyes = bool(bal.get("overhaul", {}).get("player_eyes", false))
	else:
		_enemies = _batch(ShapeTextures.blob(64, ENEMY_DIRS), int(game_data.waves.max_alive) + 120, ENEMY_DIRS)
	_allies = _batch(ShapeTextures.ally_cell(), 64)
	_streaks = _batch(disc, int(perf.max_projectiles))
	_bullets = _batch(disc, int(perf.max_projectiles) * 2)
	_bolt_core = _batch(disc, int(perf.max_projectiles))
	_bolt_heads = _batch(disc, int(perf.max_projectiles))
	_dots = _batch(disc, int(perf.max_effects) + 40)
	_pops = _batch(disc, int(perf.max_effects) + 40)
	_trails = _batch(disc, 120)
	_rings = _batch(ShapeTextures.ring(), 48)
	_bubbles = _batch(ShapeTextures.ring(), int(game_data.waves.max_alive) + 120)
	_elite_rings = _batch(ShapeTextures.ring(128, 0.9), 64)
	_blob_scale = 2.0 / (DF_BODY if _darkfield else ShapeTextures.BLOB_BODY)  # body radius -> quad width
	_cell_tex = load("res://assets/processed/overhaul/player_df.png") if _darkfield else ShapeTextures.player_cell()
	_chest_tex = load(CHEST_ATLAS) if _darkfield else null
	_pickup_tex = load("res://assets/processed/overhaul/pickups.png") if _darkfield else null
	_props_tex = load("res://assets/processed/overhaul/props.png") if _darkfield else null
	_ab_tex = load("res://assets/processed/overhaul/antibody.png") if _darkfield else null
	_rays_tex = load("res://assets/processed/overhaul/chest_rays.png") if _darkfield else null
	if _darkfield:
		# Light on a dark slide: shots, particles, rings and gems add up and glow.
		var glow_mat := CanvasItemMaterial.new()
		glow_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		for b in [_streaks, _bullets, _bolt_core, _bolt_heads, _dots, _pops, _rings, _shots, _gems, _trails]:
			b.material = glow_mat
	_disc_tex = disc
	_glow_tex = ShapeTextures.glow(64)
	_top = Node2D.new()
	_top.draw.connect(_draw_top)
	add_child(_top)
	cam = Camera2D.new()
	add_child(cam)
	cam.make_current()


func _batch(tex: Texture2D, cap: int, dirs: int = 1, rows: int = 1) -> SpriteBatch:
	var b := SpriteBatch.new()
	b.setup(tex, cap, dirs, rows)
	b.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
	add_child(b)
	return b


func set_world(w: World) -> void:
	world = w
	_army_col = GameData.color(str(w.army_cfg.get("color", "#9fdcff")))
	_army_fx_a = float(w.army_cfg.get("fx_alpha", 0.4))
	var wj: Dictionary = w.bal.get("juice", {})
	_num_big = bool(wj.get("num_only_big", false))  # campaign: numbers only for crits, elites and bosses (critic round 4)
	_num_cap = int(wj.get("num_max", juice.get("num_max", 999)))
	_num_strength = bool(juice.get("num_strength", false))
	_num_ref = 0.0
	if _boss_batch != null:  # campaign: each stage boss has her own silhouette (stages.json boss.sprite)
		var spr := str(w.boss_def.get("sprite", ""))
		var path := "res://assets/processed/overhaul/boss_df%s.png" % ("_" + spr if spr != "" else "")
		if ResourceLoader.exists(path):
			_boss_batch.tex = load(path)
	if w.data.has("enemies") and w.data.enemies.size() == enemy_colors.size():  # a run's own colours (campaign bosses)
		for k in w.data.enemies.size():
			enemy_colors[k] = GameData.color(w.data.enemies[k].color)
	if _darkfield:  # campaign: each organ stage has its own floor (data/stages.json floor_tex)
		if _bg_default == null:
			_bg_default = _bg_tex
		_bg_tex = _bg_default
		var ft := str(w.bal.get("floor_tex", ""))  # a side mode's own floor
		if w.bal.has("stage") and w.data.has("stages"):
			ft = str(GameData.stage_def(w.data, int(w.bal.stage)).get("floor_tex", ""))
		if ft != "":
			var path := "res://assets/processed/overhaul/bg_%s.png" % ft
			if ft != "" and ResourceLoader.exists(path):
				_bg_tex = load(path)
		_cut = load("res://assets/processed/overhaul/cut.png") if ft == "wound" else null
		var fg := float(w.bal.get("overhaul", {}).get("floor_gain", 1.0))  # the dark-field floors lifted out of the murk
		_floor.self_modulate = Color(fg, fg, fg)
		_floor.queue_redraw()
		var key := str(w.bal.get("floor_tex", ""))
		if w.bal.has("stage") and w.data.has("stages"):
			key = str(GameData.stage_def(w.data, int(w.bal.stage)).get("floor_tex", ""))
			if key == "":
				key = "wound"
		var look: Array = PROPS.get(key, PROPS[""])
		_prop_kinds = look[0]
		_prop_tint = GameData.color(look[1])
		_setup_landmarks(key)
	else:
		_prop_kinds = []
		_land_tex = null
	_dying = {}
	_death_t = 0.0
	_seq_zoom = 0.0
	_seq_glow = 0.0
	_claim_pending.clear()
	_claim_wave.clear()
	_terr_tex = null
	if w.terr != null:
		# One pixel per tile; linear filtering softens edges into a "culture".
		var n := w.terr.n
		_terr_img = Image.create(n, n, false, Image.FORMAT_RGBA8)
		_land_color = Color(pal.player_nucleus, float(_land.get("fill_alpha", 0.3)))
		_shown = PackedByteArray()
		_shown.resize(n * n)
		_lost.clear()
		for i in n * n:
			_set_land(i, w.terr.tiles[i] == Territory.OWNED)
		_terr_tex = ImageTexture.create_from_image(_terr_img)
		w.terr.dirty.clear()
	fx.clear()
	_pd_clear()
	shake = 0.0
	_num_by_uid.clear()
	_last_nums.clear()
	_elites.clear()
	_telegraphers.clear()
	_damage_numbers = 0
	_sp_pos.clear()
	_sp_size.clear()
	_sp_col.clear()
	_sp_t.clear()
	_sp_next = 0
	player_popped = false
	# Short effects tied to the last run's germs or places.
	_zapped.clear()
	_heat.clear()
	_inhale = 0.0
	_hurt_t = 0.0
	_swell = 0.0
	_chomp = 0.0
	_zoom_punch = 0.0
	_zoom_crowd = 1.0
	_glance_t = 0.0
	_look = Vector2.ZERO
	_hold_k = 0.0
	_coin_show = {}
	_edge = PackedVector2Array()
	_lost.clear()
	_gh_pos.clear()
	_gh_type.clear()
	_gh_size.clear()
	_gh_t0.clear()
	_gh_face.clear()
	_gh_next = 0


## Applies the equipped cosmetics ({skin, weapon, pop} looks, see
## Cosmetics.look). Call after setup().
func set_look(look: Dictionary) -> void:
	_skin = look.get("skin", {})
	_shape = HeroArt.shape_of(look.get("shape", {}))
	_wstyle = look.get("weapon", {})
	_pop = look.get("pop", {})
	_trail = look.get("trail", {})
	_trails.setup(CosmeticArt.tex(str(_trail.get("shape", "disc"))), 120)
	_shaped = CosmeticArt.weapon_shape(_wstyle, "bolt") != "disc"  # bolt heads (WD D3: shapes are per weapon)
	_orb_shape = CosmeticArt.weapon_shape(_wstyle, "orbit")
	var cap := int(bal.perf.max_effects) + 40
	_pops.setup(CosmeticArt.tex(str(_pop.get("shape", "disc"))), cap)
	_bolt_heads.setup(CosmeticArt.tex(CosmeticArt.weapon_shape(_wstyle, "bolt")), int(bal.perf.max_projectiles))


## W1: the effect cap at the current quality tier.
func _fx_cap() -> int:
	return int(float(bal.perf.max_effects) * q_fx)


## W1 auto quality: a tier's knobs (missing = full look).
func set_quality(k: Dictionary) -> void:
	q_fx = float(k.get("fx", 1.0))
	q_sparks = float(k.get("sparks", 1.0))
	q_tail = float(k.get("bolt_tail", 1.0))
	q_glow = bool(k.get("glow", true))


func add_shake(amount: float) -> void:
	shake = maxf(shake, amount)


## Turns simulation events into effects. Called by Main after every step.
func consume(events: Array) -> void:
	var max_fx := _fx_cap()
	if not _army_ev:  # (_army_event comes back in here for one event)
		_kills_this_frame = 0
		_kill_sum = Vector2.ZERO
		_forks_now = 0
	for ev in events:
		if ev.has("army"):
			_army_event(ev)
			continue
		match ev.type:
			"hit":
				_on_hit(ev, max_fx)
			"army_fall":  # a past self dies where its own run did
				_add_fx({"kind": "ring", "pos": ev.pos, "r": float(ev.radius), "life": 0.45, "color": _army_col, "w": 8.0, "a": 0.8}, max_fx + 6)
				for k in 14:
					_add_fx({"kind": "dot", "pos": ev.pos, "vel": Vector2.from_angle(TAU * k / 14.0) * randf_range(160, 320), "drag": 3.0, "color": _army_col, "r": 5.0, "life": 0.5}, max_fx + 20)
				float_text(ev.pos, "PAST SELF FELL", _army_col, 26)
			"devour":
				_swallow(ev)
			"item_use", "gum_land", "gum_stick", "gum_kick", "gum_bounce", "gum_pop", "soda_bounce", "soda_end", "coin_heads", "coin_tails", "coin_elite", "item_back":
				_item_event(ev, max_fx)
			"kill":
				if ev.get("quiet", false) and str(ev.get("src", "")) == RunItems.SRC:
					continue  # it stuck to the gumball: gum_stick shows it
				var c := GameData.color(ev.color)
				_kills_this_frame += 1
				if _detail_row0 > 0 and ev.has("etype") and str(ev.get("src", "")) != "devour":  # overhaul: the germ pops like a balloon (swells + fades)
					_add_ghost(ev.pos, int(ev.etype), float(ev.radius))
				_kill_sum += ev.pos
				if _wfx.has("kill_flavor") and _kills_this_frame <= int(_wfx.kill_flavor.get("per_frame", 6)):
					_evo_kill(ev, max_fx)
				if not CosmeticArt.is_default_pop(_pop):
					_styled_pop(ev, c, max_fx)
					continue
				# White flash where it died, then a fast burst that slows down
				# (drag), a couple of white sparks among the coloured bits.
				_add_fx({"kind": "dot", "pos": ev.pos, "vel": Vector2.ZERO, "color": Color(1, 1, 1, 0.95), "r": ev.radius * float(juice.get("kill_flash_scale", 1.3)), "life": 0.08}, max_fx + 10)
				var sp := float(juice.get("kill_burst_speed", 1.0))
				for k in int(juice.kill_burst_particles):
					var a := randf() * TAU
					_add_fx({"kind": "dot", "pos": ev.pos, "vel": Vector2(cos(a), sin(a)) * randf_range(140, 380) * sp, "drag": float(juice.get("kill_burst_drag", 0.0)),
						"color": Color(1, 0.97, 0.9) if k < 2 else c, "r": randf_range(3.0, 6.0), "life": 0.4}, max_fx)
				_mark_killing_blow(int(ev.get("uid", -1)))
				_add_fx({"kind": "pop", "pos": ev.pos, "color": c, "r": ev.radius, "life": 0.18}, max_fx)
				_add_fx({"kind": "kring", "pos": ev.pos, "color": c, "r": ev.radius, "life": 0.22}, max_fx + 10)
				if not ev.get("quiet", false):  # (her landing / death wave: no carpet of stains, critic round 5)
					_add_splat(ev.pos, ev.radius * (3.4 if ev.elite else 2.6), c)
				if ev.get("gilded", false):
					# Gold coin sparkle: the germ paid out.
					for n in 6:
						var a := -PI / 2.0 + randf_range(-1.2, 1.2)
						_add_fx({"kind": "dot", "pos": ev.pos, "vel": Vector2(cos(a), sin(a)) * randf_range(140, 260), "grav": 520.0, "color": pal.ui_accent, "r": 4.0, "life": 0.45}, max_fx + 20)
			"germ_burst":  # a Colony, a clump, an Egg Sac or a Burster comes apart
				var gc := GameData.color(ev.color)
				var big := bool(ev.get("big", false))
				_add_fx({"kind": "ring", "pos": ev.pos, "r": float(ev.radius) * (2.6 if big else 1.8), "life": 0.3 if big else 0.2, "color": gc, "w": 7.0 if big else 4.0, "a": 0.7}, max_fx + 4)
				if big:
					add_shake(3.0)
			"sac_in":
				_add_fx({"kind": "ring", "pos": ev.pos, "r": 60.0, "life": 0.35, "color": Color("#ff9dbb"), "w": 5.0, "a": 0.6}, max_fx + 4)
			"sac_hatch":
				var hc := GameData.color(ev.color)
				_add_ghost(ev.pos, int(ev.etype), float(ev.radius))
				_add_splat(ev.pos, float(ev.radius) * 3.4, hc)
				_add_fx({"kind": "ring", "pos": ev.pos, "r": 150.0, "life": 0.35, "color": Color("#ff4a5e"), "w": 8.0, "a": 0.7}, max_fx + 4)
				add_shake(4.0)
			"borer_up":  # out of the floor in a spray of tissue
				var uc := GameData.color(ev.color)
				_add_fx({"kind": "ring", "pos": ev.pos, "r": float(ev.radius) * 1.25, "life": 0.3, "color": uc.lightened(0.3), "w": 9.0, "a": 0.85}, max_fx + 6)
				_add_splat(ev.pos, float(ev.radius) * 1.6, uc.darkened(0.3))
				for n in 9:
					var ua := -PI / 2.0 + randf_range(-1.3, 1.3)
					_add_fx({"kind": "dot", "pos": ev.pos, "vel": Vector2(cos(ua), sin(ua)) * randf_range(180, 360), "grav": 700.0, "color": uc, "r": randf_range(4.0, 7.0), "life": 0.5}, max_fx + 12)
				add_shake(4.0)
			"borer_dig":
				_add_splat(ev.pos, 46.0, Color(0.25, 0.14, 0.08))
			"mimic_wake":
				_add_fx({"kind": "ring", "pos": ev.pos, "r": 70.0, "life": 0.25, "color": Color("#b56bff"), "w": 7.0, "a": 0.8}, max_fx + 4)
			"hoarder_eat":
				_add_fx({"kind": "dot", "pos": ev.pos, "vel": Vector2(0, -90), "color": Color("#ffd166"), "r": 4.0, "life": 0.25}, max_fx)
			"hoarder_gone":
				_add_fx({"kind": "ring", "pos": ev.pos, "r": 60.0, "life": 0.35, "color": Color("#ffd166"), "w": 5.0, "a": 0.6}, max_fx + 4)
				_add_splat(ev.pos, 60.0, Color(0.2, 0.12, 0.1))
			"hoarder_caught":
				_add_fx({"kind": "ring", "pos": ev.pos, "r": 150.0, "life": 0.4, "color": Color("#ffd166"), "w": 9.0, "a": 0.9}, max_fx + 6)
				for n in 10:
					var ga := TAU * n / 10.0
					_add_fx({"kind": "dot", "pos": ev.pos, "vel": Vector2.from_angle(ga) * randf_range(160, 300), "color": Color("#ffd166"), "r": 5.0, "life": 0.4}, max_fx + 12)
				add_shake(4.0)
			"elite_rush":  # a kick of dust behind it as it goes
				_add_fx({"kind": "ring", "pos": ev.pos, "r": float(ev.radius) * 2.2, "life": 0.28, "color": elite_color}, max_fx + 4)
				for n in 5:
					var dv: Vector2 = -ev.dir.rotated((n - 2) * 0.35)
					_add_fx({"kind": "dot", "pos": ev.pos + dv * float(ev.radius), "vel": dv * (150.0 + 40.0 * (n % 3)), "color": elite_color, "r": 6.0, "life": 0.35}, max_fx)
			"elite_blink":
				_add_ghost(ev.pos, int(ev.etype), float(ev.radius))
				for at: Vector2 in [ev.pos, ev.to]:
					_add_fx({"kind": "ring", "pos": at, "r": float(ev.r) * (1.2 if at == ev.to else 0.7), "life": 0.28, "color": Color("#c77dff"), "w": 9.0, "a": 0.9}, max_fx + 6)
				add_shake(3.0)
			"leech_drink":  # red drops leave you
				for k in mini(int(ev.n) * 2, 5):
					var da := randf() * TAU
					_add_fx({"kind": "dot", "pos": world.p_pos + Vector2.from_angle(da) * world.p_radius, "vel": Vector2.from_angle(da) * randf_range(70, 150), "grav": 260.0,
						"color": pal.player_hurt, "r": randf_range(3.0, 5.0), "life": 0.4}, max_fx + 6)
			"nova":
				if _wfx.has("fever") and _evo("nova") and ev.get("weapon", false) and not ev.get("tower", false):
					_fever_pulse(ev, max_fx)
					continue
				_add_fx({"kind": "ring", "pos": ev.pos, "r": ev.radius, "life": 0.3, "color": _wcolor("nova", pal.nova), "w": 8.0 if _evo("nova") and not ev.get("tower", false) else 6.0, "a": 0.55}, max_fx + 4)
				var nfx: Dictionary = _wfx.get("nova", {})
				if not nfx.is_empty() and not ev.get("tower", false):  # R5: an additive shock fill
					var ne := _evo("nova")
					_add_fx({"kind": "nfill", "pos": ev.pos, "r": float(ev.radius), "life": float(nfx.get("life_s", 0.24)),
						"color": _wcolor("nova", pal.nova), "a": float(nfx.get("alpha_evo" if ne else "alpha", 0.16))}, max_fx + 4)
				if _evo("nova") and not ev.get("tower", false):
					_add_fx({"kind": "ring", "pos": ev.pos, "r": ev.radius * 0.72, "life": 0.3, "color": Color.WHITE, "w": 3.0, "a": 0.4}, max_fx + 4)
				_nova_flash = 1.0
				if not ev.get("tower", false):
					add_shake(float(juice.shake_nova))
			"ray":  # crazygamesv2 V7: the beam flashes and narrows away
				_add_fx({"kind": "beamfx", "pos": ev.from, "dir": ev.dir, "len": float(ev.len), "width": float(ev.width), "life": 0.22,
					"color": _wcolor("ray", IconArt.COLORS.ray), "evo": ev.get("evolved", false)}, max_fx + 4)
				add_shake(2.0 if ev.get("evolved", false) else 1.2)
			"tcell_hit":  # crazygamesv2 V6
				var tcol := _wcolor("tcells", IconArt.COLORS.tcells)
				_add_fx({"kind": "pop", "pos": ev.pos, "color": tcol, "r": 22.0 if ev.get("evolved", false) else 16.0, "life": 0.12}, max_fx)
			"mine_boom":  # crazygamesv2 V5
				var mc := _wcolor("mines", IconArt.COLORS.mines)
				var me: bool = ev.get("evolved", false)
				_add_fx({"kind": "pop", "pos": ev.pos, "color": Color.WHITE if me else mc, "r": float(ev.radius) * 0.55, "life": 0.16}, max_fx + 4)
				_add_fx({"kind": "ring", "pos": ev.pos, "r": float(ev.radius), "life": 0.3, "color": mc, "w": 8.0 if me else 6.0, "a": 0.6}, max_fx + 4)
				_add_fx({"kind": "ring", "pos": ev.pos, "r": float(ev.radius) * 0.6, "life": 0.22, "color": Color.WHITE, "w": 3.0, "a": 0.45}, max_fx + 4)
				add_shake(3.0 if me else 1.5)
			"lash":  # crazygamesv2 V4: the sweep draws itself across, then fades
				var lc := _wcolor("lash", IconArt.COLORS.lash)
				_add_fx({"kind": "lash", "pos": ev.pos, "dir": ev.dir, "arc": float(ev.arc), "r": float(ev.range), "life": 0.24,
					"color": lc, "evo": ev.get("evolved", false), "flip": int(ev.get("bite", 1)) == 2}, max_fx + 4)
				if ev.get("evolved", false):
					add_shake(2.5)
			"chain":
				if _wfx.has("neural") and ev.get("evolved", false):
					_neural_storm(ev, max_fx)
					continue
				_add_fx({"kind": "chain", "points": ev.points, "life": 0.16, "color": _wcolor("chain", pal.chain), "evo": _evo("chain") and not ev.get("tower", false)}, max_fx + 4)
				_chain_flash = 1.0
			"convert":
				_add_fx({"kind": "ring", "pos": ev.pos, "r": 60.0, "life": 0.35, "color": pal.player_nucleus}, max_fx + 4)
			"swarm_feed":
				_add_fx({"kind": "ring", "pos": world.p_pos, "r": 170.0, "life": 0.35, "color": pal.player_nucleus}, max_fx + 4)
			"ally_order":
				var oc := GameData.color(world.bal.conversion.orders[ev.order].color)
				_add_fx({"kind": "ring", "pos": ev.pos, "r": 150.0, "life": 0.35, "color": oc}, max_fx + 4)
			"ally_lost":
				_add_fx({"kind": "pop", "pos": ev.pos, "color": pal.player_nucleus, "r": 14.0, "life": 0.25}, max_fx)
			"shot_blocked":
				_add_fx({"kind": "pop", "pos": ev.pos, "color": _wcolor("orbit", pal.orbit), "r": 10.0, "life": 0.2}, max_fx)
			"dash":
				_add_fx({"kind": "ring", "pos": ev.pos, "r": 46.0, "life": 0.2, "color": pal.player}, max_fx + 4)
			"perfect_dodge":
				_add_fx({"kind": "ring", "pos": ev.pos, "r": float(ev.radius), "life": 0.35, "color": Color("#e8fbff"), "w": 8.0}, max_fx + 6)
				_add_fx({"kind": "ring", "pos": ev.pos, "r": float(ev.radius) * 0.6, "life": 0.28, "color": pal.ui_accent, "w": 5.0}, max_fx + 6)
				add_zoom_punch(0.06)
				add_shake(6.0)
			"overdrive":
				_add_fx({"kind": "ring", "pos": ev.pos, "r": 150.0, "life": 0.4, "color": Color("#7af0ff"), "w": 10.0}, max_fx + 6)
				add_zoom_punch(0.08)
				add_shake(9.0)
			"clutch_claim":
				_add_fx({"kind": "ring", "pos": world.p_pos, "r": 260.0, "life": 0.45, "color": Color("#9be7ff"), "w": 8.0}, max_fx + 6)
				add_shake(7.0)
			"perfect_loop":
				_add_fx({"kind": "ring", "pos": world.p_pos, "r": 220.0, "life": 0.45, "color": pal.ui_accent, "w": 8.0}, max_fx + 6)
			"shield_pop":  # W6 Shielded: the bubble bursts
				_add_fx({"kind": "kring", "pos": ev.pos, "r": float(ev.radius) * 1.3, "life": 0.25, "color": GameData.color(str(world.cb.get("shielded", {}).get("color", "#8fd8ff")))}, max_fx)
			"daughter_spawn":
				add_shake(12.0)
				_add_fx({"kind": "ring", "pos": ev.pos, "r": 180.0, "life": 0.5, "color": pal.player_hurt, "w": 8.0}, max_fx + 6)
			"elite_killed":
				add_shake(10.0)
				add_zoom_punch(float(juice.get("cam_punch_elite", 0.0)))
				_add_fx({"kind": "ring", "pos": ev.pos, "r": 150.0, "life": 0.4, "color": elite_color}, max_fx + 4)
				# Gold shower: sparks burst up and fall.
				for n in 18:
					var a := -PI / 2.0 + randf_range(-1.1, 1.1)
					_add_fx({"kind": "dot", "pos": ev.pos, "vel": Vector2(cos(a), sin(a)) * randf_range(220, 420), "grav": 700.0, "color": elite_color, "r": randf_range(3.0, 6.0), "life": 0.7}, max_fx + 30)
			"pickup_item":
				match ev.kind:
					"vacuum":
						_add_fx({"kind": "ring", "pos": world.p_pos, "r": 900.0, "life": 0.6, "color": pal.gem_small}, max_fx + 4)
					"heal":
						_add_fx({"kind": "ring", "pos": world.p_pos, "r": 90.0, "life": 0.45, "color": pal.gem_medium}, max_fx + 4)
					"bomb":
						add_shake(float(juice.shake_bomb))
						_add_fx({"kind": "ring", "pos": world.p_pos, "r": float(bal.pickups.bomb_radius), "life": 0.5, "color": pal.enemy_shot}, max_fx + 4)
			"claim":
				var t := world.terr
				var speed := maxf(float(juice.get("claim_fill_speed", 1600.0)), 1.0)
				var cap := float(juice.get("claim_fill_max_s", 0.7))
				var far := 1.0
				for i: int in ev.cells:
					far = maxf(far, t.center_of(i).distance_to(world.p_pos))
				var k_scale := minf(1.0, cap * speed / far)  # big loops: same wave, a bit faster
				for i: int in ev.cells:
					_claim_pending[i] = _view_t + t.center_of(i).distance_to(world.p_pos) * k_scale / speed
				if not _land.is_empty() and ev.cells.size() > 0:  # crazygamesv2 V2: +N% where the land was claimed
					var mid := Vector2.ZERO
					for i: int in ev.cells:
						mid += t.center_of(i)
					mid /= ev.cells.size()
					var pct := maxi(1, roundi(float(ev.tiles) / t.dish_count * 100.0))
					_add_fx({"kind": "tag", "pos": mid, "text": "+%d%%" % pct, "life": float(_land.get("tag_s", 1.1)),
						"size": 34 if pct < 5 else 48, "color": pal.player_nucleus}, max_fx + 4)
				add_shake(minf(3.0 + ev.tiles * 0.05, 12.0))
			"level_gained":
				_add_fx({"kind": "ring", "pos": world.p_pos, "r": 70.0, "life": 0.35, "color": pal.ui_accent}, max_fx + 4)
				add_zoom_punch(float(juice.get("cam_punch_level", 0.0)))
			"missile_hit_boss":
				var rc := GameData.color(world.bal.rift.boss.color)
				add_shake(14.0)
				add_zoom_punch(0.05)
				_add_fx({"kind": "ring", "pos": ev.pos, "r": 200.0, "life": 0.45, "color": Color.WHITE, "w": 9.0}, max_fx + 10)
				for n in 20:
					var a := TAU * n / 20.0
					_add_fx({"kind": "dot", "pos": ev.pos, "vel": Vector2(cos(a), sin(a)) * randf_range(260, 480), "drag": 3.0, "color": rc if n % 2 else Color.WHITE, "r": 6.0, "life": 0.6}, max_fx + 30)
			"missile_hit_player":
				add_shake(16.0)
				_add_fx({"kind": "ring", "pos": ev.pos, "r": 120.0, "life": 0.35, "color": pal.player_hurt, "w": 8.0}, max_fx + 10)
			"missile_lock":
				_add_fx({"kind": "ring", "pos": ev.pos, "r": 60.0, "life": 0.3, "color": Color.WHITE, "w": 4.0}, max_fx + 10)
			"rift_open":
				_add_fx({"kind": "ring", "pos": ev.pos, "r": 160.0, "life": 0.6, "color": GameData.color(world.bal.rift.boss.color), "w": 8.0}, max_fx + 10)
			"rift_enter", "rift_exit":
				add_zoom_punch(0.12)
				_add_fx({"kind": "ring", "pos": ev.pos, "r": 260.0, "life": 0.55, "color": GameData.color(world.bal.rift.boss.color), "w": 10.0}, max_fx + 10)
				_add_fx({"kind": "dot", "pos": ev.pos, "vel": Vector2.ZERO, "color": Color(1, 1, 1, 0.9), "r": 70.0, "life": 0.25}, max_fx + 10)
			"power_lance":
				var pts := PackedVector2Array()
				var a: Vector2 = ev.from
				var b: Vector2 = ev.to
				var n := 14
				for k in n + 1:
					var q := float(k) / n
					var j := 0.0 if k == 0 or k == n else randf_range(-22.0, 22.0)
					pts.append(a.lerp(b, q) + (b - a).orthogonal().normalized() * j)
				_add_fx({"kind": "lance", "points": pts, "width": float(ev.width), "life": 0.35, "color": _wcolor("chain", pal.chain)}, max_fx + 10)
				add_shake(10.0)
			"power_barrage", "power_phalanx":
				_add_fx({"kind": "ring", "pos": ev.pos, "r": 140.0, "life": 0.35, "color": Color.WHITE, "w": 6.0}, max_fx + 10)
				add_shake(5.0)
			"levelup_wave":
				# The shove ring: fast, bright, sized to the push radius.
				_add_fx({"kind": "ring", "pos": ev.pos, "r": float(ev.radius), "life": 0.32, "color": Color(pal.xp_bar.lightened(0.4), 0.95)}, max_fx + 4)
				_add_fx({"kind": "pop", "pos": ev.pos, "color": pal.xp_bar, "r": float(ev.radius) * 0.35, "life": 0.25}, max_fx + 4)
			"streak":
				add_zoom_punch(float(juice.get("cam_punch_streak", 0.0)))
			"upgrade":
				# Pick burst in the upgrade's colour, right on the player.
				var uc := IconArt.color_for(world.upgrade_defs[ev.id])
				_add_fx({"kind": "ring", "pos": world.p_pos, "r": 130.0, "life": 0.45, "color": uc}, max_fx + 4)
				for n in 10:
					var a := TAU * n / 10.0
					_add_fx({"kind": "dot", "pos": world.p_pos, "vel": Vector2(cos(a), sin(a)) * 240.0, "color": uc, "r": 6.0, "life": 0.45}, max_fx + 14)
			"evolution":
				pass  # played by Main via evolution_moment() once the chest closes
			"hurt":
				add_shake(float(juice.shake_hurt))
				_hurt_t = float(bal.player.iframes_s)
				_hurt_squish = 1.0
			"core_hit":
				_core_flash = 0.2
				add_shake(2.5)
			"tower_built", "tower_upgraded":
				var tc := GameData.color(ev.color)
				_add_fx({"kind": "ring", "pos": ev.pos, "r": 110.0, "life": 0.45, "color": tc}, max_fx + 4)
				for n in 12:
					var a := TAU * n / 12.0
					_add_fx({"kind": "dot", "pos": ev.pos, "vel": Vector2(cos(a), sin(a)) * 260.0, "color": tc, "r": 6.0, "life": 0.45}, max_fx + 16)
				add_shake(5.0)
			"volatile":
				_add_fx({"kind": "ring", "pos": ev.pos, "r": ev.radius, "life": 0.25, "color": IconArt.COLORS.dash}, max_fx + 4)
			# The Lab (data/lab.json): forks and keystones.
			"lysis":
				_add_fx({"kind": "ring", "pos": ev.pos, "r": ev.radius, "life": 0.22, "color": Color("#ff6b8a"), "w": 3.0}, max_fx)
			"shield_block":
				_add_fx({"kind": "ring", "pos": ev.pos, "r": world.p_radius * 2.4, "life": 0.3, "color": Color("#7cc6ff"), "w": 6.0}, max_fx + 4)
				for n in 8:
					var a := TAU * n / 8.0
					_add_fx({"kind": "dot", "pos": ev.pos + Vector2(cos(a), sin(a)) * world.p_radius * 1.6, "vel": Vector2(cos(a), sin(a)) * 200.0, "color": Color("#7cc6ff"), "r": 4.0, "life": 0.3}, max_fx + 12)
				add_shake(4.0)
			"safety_net":
				_add_fx({"kind": "ring", "pos": ev.pos, "r": world.p_radius * 2.8, "life": 0.4, "color": Color("#ffd166"), "w": 7.0}, max_fx + 4)
				add_shake(6.0)
			"second_wind":
				_add_fx({"kind": "ring", "pos": ev.pos, "r": ev.radius * 0.6, "life": 0.5, "color": Color.WHITE, "w": 8.0}, max_fx + 4)
				add_shake(14.0)
				add_zoom_punch(float(juice.get("cam_punch_elite", 0.0)))
			"ability_used":
				var acol := GameData.color(str(world.ab.get("color", "#ffffff")))
				_add_fx({"kind": "ring", "pos": ev.pos, "r": 140.0, "life": 0.35, "color": acol, "w": 6.0}, max_fx + 4)
				add_shake(5.0)
			"engulfed":
				_add_fx({"kind": "pop", "pos": ev.pos, "color": GameData.color(str(world.ab.get("color", "#ffffff"))), "r": 12.0, "life": 0.18}, max_fx)
			"boss_slam":
				_add_fx({"kind": "ring", "pos": ev.pos, "r": ev.radius * 1.6, "life": 0.35, "color": pal.player_hurt, "w": 9.0}, max_fx + 10)
				add_shake(12.0)
			"hazard_fire":  # campaign organs: a spore burst or a synapse line goes off
				var hc := hazard_color(int(ev.kind))
				if int(ev.kind) == World.HZ_BURST:
					_add_fx({"kind": "ring", "pos": ev.a, "r": float(ev.radius) * 1.35, "life": 0.3, "color": hc, "w": 8.0}, max_fx + 10)
					for n in 8:
						var sa := randf() * TAU
						_add_fx({"kind": "dot", "pos": ev.a, "vel": Vector2.from_angle(sa) * randf_range(140, 320), "color": hc, "r": 5.0, "life": 0.35, "drag": 3.0}, max_fx + 20)
					add_shake(4.0)
				else:
					var zp := PackedVector2Array()
					for n in 9:
						zp.append(Vector2(ev.a).lerp(ev.b, n / 8.0))
					_add_fx({"kind": "zap", "points": zp, "life": 0.3, "delay": 0.0, "color": hc, "jag": PackedVector2Array(), "shape": -1}, max_fx + 10)
					add_shake(5.0)
			"boss_incoming":
				_dress_daily_boss()
			"boss_spawn":
				if ev.get("landing", false):
					var lc := GameData.color(str(world.boss_def.get("color", "#ff2d55")))
					_add_fx({"kind": "ring", "pos": ev.pos, "r": float(ev.radius), "life": 0.6, "color": lc, "w": 16.0}, max_fx + 20)
					_add_fx({"kind": "ring", "pos": ev.pos, "r": float(ev.radius) * 0.6, "life": 0.45, "color": Color.WHITE, "w": 8.0}, max_fx + 20)
					add_shake(18.0)
			"boss_blink":
				var bc := GameData.color(str(world.boss_def.get("color", "#ff3df0")))
				_add_fx({"kind": "ring", "pos": ev.from, "r": 150.0, "life": 0.35, "color": bc, "w": 8.0}, max_fx + 10)
				_add_fx({"kind": "ring", "pos": ev.to, "r": 220.0, "life": 0.4, "color": bc, "w": 10.0}, max_fx + 10)
				add_shake(9.0)
			"boss_phase":
				_add_fx({"kind": "ring", "pos": ev.pos, "r": 260.0, "life": 0.5, "color": pal.player_hurt, "w": 10.0}, max_fx + 10)
				add_shake(10.0)
			"elite_brood":
				_add_fx({"kind": "pop", "pos": ev.pos, "color": elite_color, "r": 24.0, "life": 0.25}, max_fx)
			"recoil":
				_add_fx({"kind": "ring", "pos": ev.pos, "r": ev.radius, "life": 0.25, "color": Color("#7cc6ff"), "w": 5.0}, max_fx + 4)
			"dodge":
				_add_fx({"kind": "ring", "pos": ev.pos, "r": 40.0, "life": 0.2, "color": IconArt.COLORS.dash, "w": 3.0}, max_fx + 4)
			"slipstream":
				_add_fx({"kind": "ring", "pos": ev.pos, "r": 60.0, "life": 0.25, "color": IconArt.COLORS.dash, "w": 3.0}, max_fx + 4)
				for n in 6:
					var a := randf() * TAU
					_add_fx({"kind": "dot", "pos": ev.pos, "vel": Vector2(cos(a), sin(a)) * randf_range(200, 360), "color": IconArt.COLORS.dash, "r": 4.0, "life": 0.3}, max_fx + 20)
				add_shake(3.0)
			"outbreak_start":
				add_shake(6.0)
				_add_fx({"kind": "ring", "pos": world.p_pos, "r": maxf(float(ev.get("radius", 0.0)), 200.0), "life": 0.55, "color": pal.ui_accent}, max_fx + 4)
				_add_fx({"kind": "ring", "pos": world.p_pos, "r": 160.0, "life": 0.4, "color": pal.outbreak}, max_fx + 4)
			"respawn":
				_add_fx({"kind": "ring", "pos": ev.pos, "r": 120.0, "life": 0.5, "color": pal.player}, max_fx + 4)
			"player_down":
				_add_fx({"kind": "pop", "pos": world.p_pos, "color": pal.player_hurt, "r": 40.0, "life": 0.4}, max_fx + 4)
				add_shake(8.0)
			"wave_start":
				for v in world.vents_active:
					_add_fx({"kind": "ring", "pos": world.vent_pos[v], "r": 150.0, "life": 0.5, "color": pal.vent}, max_fx + 4)
			"boss_killed":
				add_shake(float(juice.shake_boss_kill))
				add_zoom_punch(float(juice.get("cam_punch_boss", 0.0)))
				_add_fx({"kind": "ring", "pos": ev.pos, "r": 260.0, "life": 0.6}, max_fx + 4)
	# Many kills in one frame (a nova or bomb clearing a crowd): a small shake
	# and a ring sized by how many died.
	if _army_ev:
		return
	var mk := int(juice.get("multikill_min", 0))
	if mk > 0 and _kills_this_frame >= mk:
		add_shake(minf(float(_kills_this_frame) * float(juice.get("multikill_shake", 0.0)), float(juice.get("multikill_shake_max", 0.0))))
		_add_fx({"kind": "ring", "pos": _kill_sum / _kills_this_frame, "r": minf(60.0 + 12.0 * _kills_this_frame, 320.0), "life": 0.3, "color": Color(1, 1, 1, 0.8)}, max_fx + 4)


## Per-weapon touches on the cell, one per owned weapon, each in its own
## zone so any combination stacks cleanly (1-3 cheap draws each):
##   Fever Pulse: a warm glow behind the cell that swells as it charges
##   Antibodies:  three thin arcs turning just outside the cilia
##   Pulse Bolt:  the nucleus charges up and flashes on each shot
##   Nerve Spark: a tiny zig-zag crackle on the rim every few frames
## Evolved weapons use their evolution colour and a little more intensity.
func _wcharge(id: String) -> float:
	if not world.wstats.has(id):
		return -1.0
	var cd := float(world.wstats[id].get("cooldown", 1.0))
	return clampf(1.0 - float(world.cooldowns.get(id, 0.0)) / maxf(cd, 0.01), 0.0, 1.0)


func _evo(id: String) -> bool:
	if _army_ev:
		return false  # (your evolution, not theirs)
	return world.evolved.has(id)


func _draw_weapon_auras_back(ci: CanvasItem, p: Vector2, r: float) -> void:
	if _seq_glow > 0.0:  # evolution sequence: the cell lights up in its colour
		var g := r * (1.6 + 1.6 * _seq_glow)
		ci.draw_texture_rect(_disc_tex, Rect2(p - Vector2(g, g), Vector2(g, g) * 2.0), false, Color(_seq_color, 0.55 * _seq_glow))
		var g2 := r * (1.2 + 0.5 * _seq_glow)
		ci.draw_texture_rect(_disc_tex, Rect2(p - Vector2(g2, g2), Vector2(g2, g2) * 2.0), false, Color(1, 1, 1, 0.5 * _seq_glow))
	var nova := _wcharge("nova")
	if nova >= 0.0:
		var c := _wcolor("nova", pal.nova)
		var gr := r * (1.25 + 0.55 * nova * nova) * (1.0 + 0.25 * _nova_flash)
		var a := (0.07 + 0.16 * nova * nova + 0.25 * _nova_flash) * (1.4 if _evo("nova") else 1.0)
		ci.draw_texture_rect(_disc_tex, Rect2(p - Vector2(gr, gr), Vector2(gr, gr) * 2.0), false, Color(c, a))
		if _wfx.has("fever") and _evo("nova"):
			var fc: Dictionary = _wfx.fever
			# S3: the cell runs hot as the next spike charges (a flickering white-hot core).
			var hot := nova * nova * nova
			if hot > 0.05:
				var hr := r * (1.05 + 0.25 * hot + 0.06 * sin(_cell_t * 23.0))
				ci.draw_texture_rect(_disc_tex, Rect2(p - Vector2(hr, hr), Vector2(hr, hr) * 2.0), false,
					Color(GameData.color(str(fc.get("core", "#fff1c2"))), 0.25 * hot))
			# Between the pulses the heat is drawn back in: a bright ring shrinking onto the cell.
			if _inhale > 0.0:
				var ik := 1.0 - _inhale / maxf(float(fc.get("inhale_s", 0.3)), 0.01)  # 0 -> 1
				var ir := lerpf(_inhale_r * 0.6, r * 1.2, ik * ik)
				Shockwave.draw(ci, p, ir, Color(GameData.color(str(fc.get("front2", "#ffe27a"))), 0.3 + 0.65 * ik), 4.0 + 8.0 * ik)
				var g := r * (1.4 + 0.8 * ik)
				ci.draw_texture_rect(_disc_tex, Rect2(p - Vector2(g, g), Vector2(g, g) * 2.0), false, Color(GameData.color(str(fc.get("core2", "#ffffff"))), 0.3 * ik))
	if world.wstats.has("orbit"):
		var c := _wcolor("orbit", pal.orbit)
		var rr := r * 1.62
		var a0 := -world.orbit_angle * 0.5
		var w := 3.0 if _evo("orbit") else 2.0
		for k in 3:
			var s := a0 + TAU * k / 3.0
			Strokes.arc(ci, p, rr, s, s + 0.9, 8, Color(c, 0.3), w)


func _draw_weapon_auras_front(ci: CanvasItem, p: Vector2, r: float, nc: Vector2, nr: float) -> void:
	var bolt := _wcharge("bolt")
	if bolt >= 0.0:
		var c := _wcolor("bolt", _bolt_base())
		var fire := clampf(1.0 - bolt * 6.0, 0.0, 1.0)  # just fired: flash
		var cr := nr * (0.25 + 0.3 * bolt + 0.35 * fire)
		var cp := p + nc
		ci.draw_texture_rect(_disc_tex, Rect2(cp - Vector2(cr, cr), Vector2(cr, cr) * 2.0), false, Color(c.lightened(0.4), 0.35 + 0.5 * bolt + 0.4 * fire))
	if _wfx.has("neural") and _evo("chain"):
		# S4: static crackles around the cell once the next storm is mostly charged.
		var ch := _wcharge("chain")
		var from := float(_wfx.neural.get("aura_from", 0.6))
		if ch > from and fmod(_cell_t, 0.09) < 0.05:
			var sc := _wcolor("chain", pal.chain).lightened(0.35)
			var ak := (ch - from) / maxf(1.0 - from, 0.01)
			for n in 2:
				var ang := randf() * TAU
				var d := Vector2.from_angle(ang)
				var o := d.orthogonal()
				var b0 := p + d * r * 1.15
				Strokes.polyline(ci, PackedVector2Array([b0, b0 + d * 7.0 + o * randf_range(-6, 6), b0 + d * 13.0 + o * randf_range(-6, 6), b0 + d * (18.0 + 8.0 * ak)]),
					Color(sc, 0.5 + 0.45 * ak), 2.0)
	if world.wstats.has("chain") and (_chain_flash > 0.0 or fmod(_cell_t, 0.22 if _evo("chain") else 0.4) < 0.07):
		var c := _wcolor("chain", pal.chain)
		var a := _spark_ang
		var d := Vector2.from_angle(a)
		var o := d.orthogonal()
		var b := p + d * r * 1.05
		var pts := PackedVector2Array([b, b + d * 6.0 + o * 5.0, b + d * 11.0 - o * 4.0, b + d * 17.0 + o * 2.0])
		Strokes.polyline(ci, pts, Color(c.lightened(0.3), 0.9), 2.5 if _evo("chain") else 2.0)


## Evolution sequence driven by Main every frame (t < 0 ends it): the camera
## pushes in and the cell glows while sparks rush inward until the burst,
## then everything eases back. Main calls evolution_moment() at the burst.
func evolution_seq(t: float, s: Dictionary) -> void:
	if t < 0.0:
		_seq_zoom = 0.0
		_seq_glow = 0.0
		return
	var burst := float(s.burst)
	var dur := float(s.dur)
	_seq_color = _wcolor(s.weapon, s.color)
	var push := float(juice.get("evolution_zoom", 0.35))
	if t < burst:
		var k := t / burst
		_seq_zoom = push * (1.0 - pow(1.0 - k, 3.0))
		_seq_glow = k * k
		# Sparks rushing into the cell (a couple per frame, cheap dots).
		var p := world.p_pos
		for n in 2:
			var a := randf() * TAU
			var d := randf_range(170.0, 260.0)
			var from := p + Vector2(cos(a), sin(a)) * d
			var life := 0.22
			_add_fx({"kind": "dot", "pos": from, "vel": (p - from) / life, "color": _seq_color if n == 0 else Color.WHITE, "r": 4.0, "life": life}, _fx_cap() + 40)
		add_shake(1.5 * k)
	else:
		var k := clampf((t - burst) / maxf(dur - burst, 0.01), 0.0, 1.0)
		if k < 0.15:  # punch in at the burst...
			_seq_zoom = push * (1.0 + 0.4 * (1.0 - k / 0.15))
		else:  # ...then ease back out
			_seq_zoom = push * pow(1.0 - (k - 0.15) / 0.85, 2.0)
		_seq_glow = maxf(0.0, 1.0 - k * 2.5)


## The evolution moment (Main calls it at the burst of the sequence): white flash, two rings and a burst in the evolution's colour, and
## a big zoom punch.
func evolution_moment(weapon: String) -> void:
	var c := _wcolor(weapon, pal.ui_accent)
	var max_fx := _fx_cap() + 40
	var p := world.p_pos
	_add_fx({"kind": "dot", "pos": p, "vel": Vector2.ZERO, "color": Color(1, 1, 1, 0.9), "r": 90.0, "life": 0.25}, max_fx)
	_add_fx({"kind": "ring", "pos": p, "r": 150.0, "life": 0.45, "color": Color.WHITE, "w": 8.0}, max_fx)
	_add_fx({"kind": "ring", "pos": p, "r": 340.0, "life": 0.8, "color": c, "w": 10.0}, max_fx)
	for n in 24:
		var a := TAU * n / 24.0
		_add_fx({"kind": "dot", "pos": p, "vel": Vector2(cos(a), sin(a)) * randf_range(300, 520), "drag": 3.0, "color": c if n % 3 else Color.WHITE, "r": 6.0, "life": 0.8}, max_fx)
	add_zoom_punch(float(juice.get("cam_punch_evolution", 0.0)))
	add_shake(8.0)
	# S5: the reveal shows the new weapon's own effect right away.
	if weapon == "nova" and _wfx.has("fever") and world.wstats.has("nova"):
		_fever_pulse({"pos": p, "radius": float(world.wstats.nova.area), "pulse": 1, "pulses": 2}, max_fx)
	elif weapon == "chain" and _wfx.has("neural"):
		_forks_now = 0
		for k in 3:
			var a := TAU * k / 3.0 + randf() * 0.6
			var pts := PackedVector2Array([p])
			for j in 3:
				pts.append(pts[-1] + Vector2.from_angle(a + randf_range(-0.5, 0.5)) * randf_range(110, 170))
			_neural_storm({"points": pts, "uids": PackedInt32Array()}, max_fx)


## Boss Rift: the portal while it's open (a swirl whose outer ring shows the
## time left), the Seeker Phage and its telegraphs (faint tracking line ->
## bright locked lane -> streak), and the Phalanx power's orbs.
func _draw_rift(ci: CanvasItem, now: float) -> void:
	var rc := GameData.color(world.bal.rift.boss.color) if world.rift_on else Color.WHITE
	if world.rift_state == World.RIFT_OPEN:
		var p := world.rift_pos
		var left := world.rift_timer / float(world.bal.rift.open_s)
		ci.draw_texture_rect(_disc_tex, Rect2(p - Vector2(90, 90), Vector2(180, 180)), false, Color(rc, 0.18 + 0.08 * sin(now * 4.0)))
		for k in 3:
			var s := now * (2.0 + k) + TAU * k / 3.0
			Strokes.arc(ci, p, 34.0 + 14.0 * k, s, s + 2.2, 16, Color(rc.lightened(0.2 * k), 0.85), 5.0 - k)
		_dot(ci, p, 16.0 + 3.0 * sin(now * 8.0), Color(1, 1, 1, 0.9))
		Strokes.arc(ci, p, 82.0, -PI / 2.0, -PI / 2.0 + TAU * left, 48, Color(1, 1, 1, 0.6), 4.0)
	if world.rift_state == World.RIFT_ACTIVE and world.m_state > 0:
		var mc: Dictionary = world.bal.rift.boss.missile
		var m := world.m_pos
		match world.m_state:
			1:
				var k := clampf(world.m_t / float(mc.track_s), 0.0, 1.0)
				ci.draw_line(m, world.p_pos, Color(pal.player_hurt, 0.12 + 0.35 * k), 2.0 + 2.0 * k)
			2:
				var flash := 0.6 + 0.4 * sin(now * 40.0)
				ci.draw_line(m, m + world.m_dir * 1400.0, Color(1, 1, 1, 0.25 * flash), 30.0)
				ci.draw_line(m, m + world.m_dir * 1400.0, Color(1, 1, 1, 0.9 * flash), 4.0)
			3:
				ci.draw_line(m - world.m_dir * 90.0, m, Color(rc, 0.7), 14.0)
		ci.draw_texture_rect(_disc_tex, Rect2(m - Vector2(26, 26), Vector2(52, 52)), false, Color(rc, 0.4))
		_dot(ci, m, float(mc.radius), Color(1, 1, 1) if world.m_state >= 2 else rc.lightened(0.3))
	if not world.phalanx_points.is_empty():
		var oc := _wcolor("orbit", pal.orbit)
		var sz := float(world.bal.rift.powers.phalanx.size)
		for p in world.phalanx_points:
			_dot(ci, p, sz + 4.0, Color(oc, 0.35))
			_dot(ci, p, sz, Color(1, 1, 1, 0.9))


## The claim wave's front: each tile flashes white for a moment as it appears.
func _draw_claim_wave(ci: CanvasItem) -> void:
	if _claim_wave.is_empty() or world.terr == null:
		return
	var t := world.terr
	var half := Vector2.ONE * t.cell * 0.5
	for w in _claim_wave:
		var k: float = w[1] / 0.3
		ci.draw_rect(Rect2(t.center_of(w[0]) - half, half * 2.0), Color(1, 1, 1, 0.55 * (1.0 - k)))


## MEGA KILL (Main decides when): a white flash where the crowd died and a
## shockwave racing out across the screen (outline rings only: no big fills).
func float_text(at: Vector2, text: String, c: Color, size: int = 40) -> void:
	_add_fx({"kind": "tag", "pos": at, "text": text, "life": 1.2, "size": size, "color": c}, _fx_cap() + 8)


## The stage boss dies (campaign): her body stays, flashing, swelling and
## shaking while bits burst off it, then breaks into chunks with a shower of
## gems and coins (`boss_broke`). Presentation only; the win waits
## stages.json boss_kill_delay_s for it.
signal boss_broke

const BOSS_DIE_S := 1.1
const GOLD := Color("#ffd166")
const INK := Color("#140a24")

var _dying := {}  # pos, t, size, face, color, next (the next small burst)


func boss_die(at: Vector2) -> void:
	var r := 60.0
	if _boss_type >= 0 and _boss_type < world.enemy_defs.size():
		r = float(world.enemy_defs[_boss_type].get("radius", r))
	var size := r * _blob_scale * _germ_scale * (_type_scale[_boss_type] if _boss_type >= 0 and _boss_type < _type_scale.size() else 1.0)
	var col: Color = enemy_colors[_boss_type] if _boss_type >= 0 else Color("#ff2d55")
	_dying = {"pos": at, "t": 0.0, "sz": size, "face": (world.p_pos - at).angle(), "color": col, "next": 0.0}
	add_shake(14.0)
	glance(at)


func _update_dying(delta: float) -> void:
	_dying.t += delta
	_dying.next -= delta
	var at: Vector2 = _dying.pos
	var half: float = float(_dying.sz) * 0.3
	if _dying.next <= 0.0:  # something bursts off her, faster and faster
		_dying.next = lerpf(0.17, 0.06, _dying.t / BOSS_DIE_S)
		var p := at + Vector2(randf_range(-half, half), randf_range(-half, half))
		var max_fx := _fx_cap() + 90
		add_shake(6.0)
		_add_fx({"kind": "pop", "pos": p, "color": Color.WHITE, "r": 30.0, "life": 0.2}, max_fx)
		for n in 3:
			_add_fx({"kind": "coin", "pos": p, "vel": Vector2.from_angle(randf() * TAU) * randf_range(180, 380), "grav": 620.0, "r": randf_range(7.0, 10.0), "life": 0.8}, max_fx)
	if _dying.t >= BOSS_DIE_S:
		_break_boss()


func _break_boss() -> void:
	var at: Vector2 = _dying.pos
	var size: float = _dying.sz
	var col: Color = _dying.color
	_dying = {}
	var max_fx := _fx_cap() + 130
	add_shake(26.0)
	add_zoom_punch(0.12)
	_add_fx({"kind": "pop", "pos": at, "color": Color.WHITE, "r": size * 0.45, "life": 0.4}, max_fx)
	_add_fx({"kind": "ring", "pos": at, "r": size * 1.5, "life": 0.5, "color": GOLD, "w": 16.0}, max_fx)
	_add_fx({"kind": "ring", "pos": at, "r": size * 1.0, "life": 0.35, "color": Color.WHITE, "w": 10.0}, max_fx)
	for n in 16:  # pieces of her
		var a := TAU * n / 16.0 + randf_range(-0.2, 0.2)
		_add_fx({"kind": "chunk", "pos": at + Vector2.from_angle(a) * size * 0.15, "vel": Vector2.from_angle(a) * randf_range(260, 620) + Vector2(0, -160),
			"grav": 760.0, "r": randf_range(0.05, 0.11) * size, "color": col if n % 3 else col.darkened(0.3), "life": randf_range(0.9, 1.3)}, max_fx)
	for n in 30:
		var a := randf() * TAU
		_add_fx({"kind": "coin", "pos": at, "vel": Vector2.from_angle(a) * randf_range(200, 640) + Vector2(0, -320), "grav": 820.0,
			"r": randf_range(9.0, 13.0), "life": randf_range(1.0, 1.5)}, max_fx)
		_add_fx({"kind": "shard", "pos": at, "vel": Vector2.from_angle(a + 0.5) * randf_range(160, 520) + Vector2(0, -240), "grav": 700.0,
			"r": randf_range(6.0, 10.0), "color": pal.gem_large if n % 2 else pal.gem_small, "life": randf_range(0.9, 1.4)}, max_fx)
	boss_broke.emit()


func _draw_dying(ci: CanvasItem) -> void:
	if _dying.is_empty() or _boss_batch == null:
		return
	var k: float = clampf(_dying.t / BOSS_DIE_S, 0.0, 1.0)
	var tex: Texture2D = _boss_batch.tex
	var cell := tex.get_width() / float(ENEMY_DIRS)
	var dir := posmod(roundi(float(_dying.face) / TAU * ENEMY_DIRS), ENEMY_DIRS)
	var s: float = float(_dying.sz) * (1.0 + 0.28 * k * k)
	var jit := Vector2(sin(_view_t * 71.0), cos(_view_t * 93.0)) * float(_dying.sz) * (0.012 + 0.05 * k)
	var p: Vector2 = _dying.pos + jit
	var rect := Rect2(p - Vector2(s, s) * 0.5, Vector2(s, s))
	var flash := sin(_dying.t * (18.0 + 50.0 * k)) > 0.35
	var body: Color = Color.WHITE if flash else _dying.color
	_dot(ci, p, s * 0.34, Color(1, 1, 1, 0.1 + 0.3 * k))  # she lights up from inside
	ci.draw_texture_rect_region(tex, rect, Rect2(dir * cell, 0, cell, cell), body)
	ci.draw_texture_rect_region(tex, rect, Rect2(dir * cell, 2 * cell, cell, cell))  # her furious face


func _draw_burst_piece(ci: CanvasItem, f: Dictionary, k: float) -> void:
	var fade := 1.0 - maxf(0.0, (k - 0.7) / 0.3)
	var p: Vector2 = f.pos
	var r: float = f.r
	match f.kind:
		"coin":  # flips as it flies
			var w := maxf(absf(cos(f.t * 9.0 + r)), 0.25)
			ci.draw_set_transform(p, 0.0, Vector2(w, 1.0))
			_dot(ci, Vector2.ZERO, r + 2.5, Color(INK, fade))
			_dot(ci, Vector2.ZERO, r, Color(GOLD, fade))
			_dot(ci, Vector2.ZERO, r * 0.55, Color(1.0, 0.93, 0.62, fade))
			ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"shard":
			ci.draw_set_transform(p, f.t * 7.0 + r, Vector2(0.62, 1.0))
			ci.draw_rect(Rect2(-r, -r, r * 2.0, r * 2.0), Color(INK, fade))
			ci.draw_rect(Rect2(-r * 0.68, -r * 0.68, r * 1.36, r * 1.36), Color(f.color.lightened(0.25), fade))
			ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"eye":
			_dot(ci, p, r + 3.0, Color(INK, fade))
			_dot(ci, p, r, Color(1, 1, 1, fade))
			_dot(ci, p + Vector2.from_angle(f.t * 8.0 + r) * r * 0.3, r * 0.45, Color(INK, fade))
		"ribbon":  # the bandana flutters down
			ci.draw_set_transform(p, sin(f.t * 9.0) * 0.8, Vector2(1.0, 0.7 + 0.3 * cos(f.t * 13.0)))
			ci.draw_rect(Rect2(-r - 3.0, -r * 0.3 - 3.0, r * 2.0 + 6.0, r * 0.6 + 6.0), Color(INK, fade))
			ci.draw_rect(Rect2(-r, -r * 0.3, r * 2.0, r * 0.6), Color(f.color, fade))
			ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		_:  # "chunk": a gooey piece that tumbles and wobbles, with a blob stuck to it
			var sq: float = 0.24 * sin(f.t * 11.0 + r)
			ci.draw_set_transform(p, f.t * 5.0 + r, Vector2(1.0 + sq, 0.82 - sq * 0.6))
			var nub := Vector2(r * 0.72, r * 0.35)
			_dot(ci, Vector2.ZERO, r + 3.5, Color(INK, fade))
			_dot(ci, nub, r * 0.52 + 3.5, Color(INK, fade))
			_dot(ci, Vector2.ZERO, r, Color(f.color, fade))
			_dot(ci, nub, r * 0.52, Color(f.color, fade))
			_dot(ci, Vector2(-0.3, -0.34) * r, r * 0.3, Color(1, 1, 1, 0.7 * fade))
			ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func mega_kill(at: Vector2) -> void:
	var max_fx := _fx_cap() + 10
	add_shake(float(juice.get("mega_shake", 12.0)))
	add_zoom_punch(float(juice.get("cam_punch_mega", 0.0)))
	_add_fx({"kind": "pop", "pos": at, "color": Color.WHITE, "r": 70.0, "life": 0.3}, max_fx)
	_add_fx({"kind": "ring", "pos": at, "r": float(juice.get("mega_ring_r", 700.0)), "life": 0.6, "color": Color.WHITE, "w": 14.0}, max_fx)
	_add_fx({"kind": "ring", "pos": at, "r": float(juice.get("mega_ring_r", 700.0)) * 0.6, "life": 0.5, "color": pal.ui_accent, "w": 8.0}, max_fx)


## Experimental overhaul: the white cell bursts when the run ends in death
## (Main holds the results for balance.overhaul.death_beat_s). Presentation only.
var player_popped := false
var _death_t := 0.0  # seconds since the cell burst (wash, camera push, slow pieces)


func player_burst(at: Vector2) -> void:
	player_popped = true
	_death_t = 0.0
	var max_fx := _fx_cap() + 90
	var r := world.p_radius * _player_scale
	var body := CosmeticArt.body_color(_skin, pal.player, _cell_t)
	add_shake(20.0)
	add_zoom_punch(float(juice.get("cam_punch_mega", 0.0)) * 1.4)
	_add_fx({"kind": "pop", "pos": at, "color": Color.WHITE, "r": 80.0, "life": 0.4}, max_fx)
	_add_fx({"kind": "ring", "pos": at, "r": 330.0, "life": 0.6, "color": pal.player_hurt, "w": 14.0}, max_fx)
	_add_fx({"kind": "ring", "pos": at, "r": 190.0, "life": 0.45, "color": Color.WHITE, "w": 8.0}, max_fx)
	for k in 9:  # the membrane breaks into pieces
		var a := TAU * k / 9.0 + randf_range(-0.2, 0.2)
		_add_fx({"kind": "chunk", "pos": at + Vector2.from_angle(a) * r * 0.5, "vel": Vector2.from_angle(a) * randf_range(150, 440), "drag": 1.6,
			"grav": 260.0, "r": r * randf_range(0.34, 0.58), "color": body, "life": randf_range(1.8, 2.4)}, max_fx)
	for k in 2:
		_add_fx({"kind": "eye", "pos": at + Vector2(-10.0 + 20.0 * k, -6.0), "vel": Vector2(-170.0 + 340.0 * k, randf_range(-430, -340)),
			"grav": 700.0, "r": r * 0.5, "life": 2.4}, max_fx)
	if _player_eyes and _shape == "bandana":
		var band := GameData.color(str(_skin.get("band", "#ff2d55")))
		_add_fx({"kind": "ribbon", "pos": at + Vector2(0, -r * 0.6), "vel": Vector2(-120.0, -360.0), "grav": 420.0, "drag": 1.4,
			"r": r * 1.5, "color": band, "life": 2.4}, max_fx)
	for k in 26:
		var a := TAU * k / 26.0 + randf_range(-0.12, 0.12)
		var c: Color = body if k % 3 else pal.player_nucleus
		_add_fx({"kind": "dot", "pos": at, "vel": Vector2(cos(a), sin(a)) * randf_range(220, 560), "drag": 3.2,
			"color": c, "r": randf_range(4.0, 9.0), "life": randf_range(0.6, 1.0)}, max_fx)


## The colour drains out of the dish while your pieces fly (drawn under them).
func _draw_death_wash(ci: CanvasItem) -> void:
	var k := clampf(_death_t / 0.7, 0.0, 1.0)
	ci.draw_rect(_view_rect.grow(400.0), Color(0.11, 0.10, 0.15, 0.62 * k))


## crazygamesv2 V2: a Disinfection milestone (or the Mother Cell called):
## two expanding rings from the player (outline rings only).
func milestone(at: Vector2, boss: bool) -> void:
	var max_fx := _fx_cap() + 10
	var c: Color = pal.player_hurt if boss else pal.player_nucleus
	_add_fx({"kind": "ring", "pos": at, "r": 520.0, "life": 0.7, "color": c, "w": 12.0}, max_fx)
	_add_fx({"kind": "ring", "pos": at, "r": 300.0, "life": 0.5, "color": Color.WHITE, "w": 6.0}, max_fx)
	add_zoom_punch(float(juice.get("cam_punch_level", 0.0)) * 1.5)


## W7: the camera drifts a little toward `at` and back over GLANCE_S
## (presentation only: the Mother Cell's entrance).
func glance(at: Vector2) -> void:
	_glance_at = at
	_glance_t = GLANCE_S


## Short zoom-in for a big moment (decays at juice.cam_punch_decay per s).
func add_zoom_punch(amount: float) -> void:
	_zoom_punch = maxf(_zoom_punch, amount * float(juice.get("cam_punch_mult", 1.0)))


## Weapon colour, switched to its evolution colour once evolved.
## The unstyled bolt's colour: near-white read as a pill on the dark slide.
func _bolt_base() -> Color:
	var bfx: Dictionary = _wfx.get("bolt", {})
	return GameData.color(str(bfx.color)) if bfx.has("color") else pal.bolt


func _wcolor(weapon: String, base: Color) -> Color:
	var evolved := world != null and world.evolved.has(weapon)
	return CosmeticArt.weapon_color(_wstyle, weapon, base, evolved, evo_colors.get(weapon))


## A kill under a non-default pop style (Cosmetics): the style's burst, ring
## and splat; the killing-blow mark and gold sparkle stay the same.
func _styled_pop(ev: Dictionary, c: Color, max_fx: int) -> void:
	var sp := float(juice.get("kill_burst_speed", 1.0))
	var k := 0
	for f in CosmeticArt.pop_burst(_pop, ev.pos, ev.radius, c, sp):
		_add_fx(f, max_fx + (10 if k == 0 or f.kind == "kring" else 0))
		k += 1
	_mark_killing_blow(int(ev.get("uid", -1)))
	var sc: Variant = CosmeticArt.splat_color(_pop, c)
	if sc != null and not ev.get("quiet", false):
		_add_splat(ev.pos, ev.radius * (3.4 if ev.elite else 2.6) * float(_pop.get("splat_scale", 1.0)), sc)
	if ev.get("gilded", false):
		for n in 6:
			var a := -PI / 2.0 + randf_range(-1.2, 1.2)
			_add_fx({"kind": "dot", "pos": ev.pos, "vel": Vector2(cos(a), sin(a)) * randf_range(140, 260), "grav": 520.0, "color": pal.ui_accent, "r": 4.0, "life": 0.45}, max_fx + 20)


## S5: a kill by an evolved weapon leaves that weapon's mark on top of the
## pop: Fever Spike embers rise, Neural Storm a zap crackle, Cytotoxic Storm
## pink shards, Immune Wall green motes drifting to the cell (the heal).
func _evo_kill(ev: Dictionary, max_fx: int) -> void:
	var src := str(ev.get("src", ""))
	if not _evo(src):
		return
	var kf: Dictionary = _wfx.kill_flavor
	var p: Vector2 = ev.pos
	var n := int(kf.get("n", 4))
	match src:
		"nova":
			var fc: Dictionary = _wfx.get("fever", {})
			for k in n:
				_add_fx({"kind": "dot", "pos": p + Vector2(randf_range(-8, 8), randf_range(-8, 8)), "vel": Vector2(randf_range(-60, 60), randf_range(-260, -140)),
					"drag": 1.5, "color": GameData.color(str(fc.get("front" if k % 2 else "core", "#ff8a2a"))), "r": randf_range(3.0, 5.5), "life": 0.6}, max_fx + 20)
		"chain":
			var cc := _wcolor("chain", pal.chain)
			_add_fx({"kind": "kring", "pos": p, "color": cc, "r": float(ev.radius) * 0.9, "life": 0.18}, max_fx + 10)
			for k in n:
				var a := randf() * TAU
				_add_fx({"kind": "dot", "pos": p, "vel": Vector2(cos(a), sin(a)) * randf_range(300, 560), "drag": 7.0,
					"color": Color.WHITE if k % 2 else cc.lightened(0.4), "r": 2.5, "life": 0.2}, max_fx + 20)
		"bolt":
			var bc := _wcolor("bolt", _bolt_base())
			for k in n:
				var a := randf() * TAU
				_add_fx({"kind": "dot", "pos": p, "vel": Vector2(cos(a), sin(a)) * randf_range(220, 420), "drag": 4.0,
					"color": bc.lightened(0.25 * (k % 2)), "r": randf_range(3.0, 5.0), "life": 0.32}, max_fx + 20)
		"orbit":
			var oc := _wcolor("orbit", pal.orbit)
			for k in n:
				var to := (world.p_pos - p).normalized()
				_add_fx({"kind": "dot", "pos": p + Vector2(randf_range(-10, 10), randf_range(-10, 10)), "vel": to.rotated(randf_range(-0.6, 0.6)) * randf_range(120, 220),
					"drag": 1.0, "color": oc.lightened(0.3), "r": randf_range(3.0, 4.5), "life": 0.55}, max_fx + 20)


## S4: one fork of Neural Storm (evolved chain on the dark slide): a jagged
## bolt that lingers and crackles (drawn as kind "zap"), a flash and sparks
## at every germ it hit, and those germs crackle for a moment. The forks of
## one storm start stagger_s apart. Numbers in balance.overhaul.weapon_fx.neural.
func _neural_storm(ev: Dictionary, max_fx: int) -> void:
	var nc: Dictionary = _wfx.neural
	var col := _wcolor("chain", pal.chain)
	var pts: PackedVector2Array = ev.points
	var delay := float(nc.get("stagger_s", 0.05)) * _forks_now
	_forks_now += 1
	_add_fx({"kind": "zap", "points": pts, "life": float(nc.get("life_s", 0.32)) + delay, "delay": delay, "color": col,
		"jag": PackedVector2Array(), "shape": -1}, max_fx + 8)
	var sp: Array = nc.get("spark_speed", [180, 460])
	var core := GameData.color(str(nc.get("core", "#ffffff")))
	var ring_r := float(nc.get("ring_r", 0.0))
	for j in range(1, pts.size()):
		_add_fx({"kind": "pop", "pos": pts[j], "color": core, "r": float(nc.get("node_r", 16.0)), "life": 0.16}, max_fx + 20)
		if ring_r > 0.0:  # the strike lands: a shock ring at every germ it hits
			_add_fx({"kind": "ring", "pos": pts[j], "r": ring_r, "life": float(nc.get("ring_life", 0.26)), "color": col.lightened(0.5),
				"w": float(nc.get("ring_w", 5.0))}, max_fx + 24)
		for k in int(nc.get("sparks", 4)):
			var a := randf() * TAU
			_add_fx({"kind": "dot", "pos": pts[j], "vel": Vector2(cos(a), sin(a)) * randf_range(float(sp[0]), float(sp[1])),
				"drag": 5.0, "color": col.lightened(0.4) if k % 2 == 0 else core, "r": randf_range(2.0, 4.0), "life": 0.25}, max_fx + 30)
	var zs := float(nc.get("zap_s", 0.4))
	for u in ev.get("uids", PackedInt32Array()):
		_zapped[u] = zs
	_chain_flash = 1.0
	if _forks_now == 1:
		add_zoom_punch(float(nc.get("punch", 0.012)))
		add_shake(float(nc.get("shake", 0.0)))
		if pts.size() > 0:  # the cell discharges
			_add_fx({"kind": "pop", "pos": pts[0], "color": core, "r": float(nc.get("node_r", 16.0)) * 0.8, "life": 0.14}, max_fx + 20)


## S4: the jagged path of a Neural Storm bolt: every jump gets `kinks` bends
## pushed sideways up to `jag` x its length, plus (sometimes) a short twig.
## Returns [path, twigs] (twigs: pairs of points, one segment each).
func _jag_path(pts: PackedVector2Array, nc: Dictionary) -> Array:
	var path := PackedVector2Array([pts[0]])
	var twigs := PackedVector2Array()
	var kinks := int(nc.get("kinks", 4))
	var jag := float(nc.get("jag", 0.16))
	for j in range(1, pts.size()):
		var a := pts[j - 1]
		var b := pts[j]
		var side := (b - a).orthogonal().normalized()
		var length := a.distance_to(b)
		for k in kinks:
			var q := a.lerp(b, float(k + 1) / float(kinks + 1)) + side * randf_range(-jag, jag) * length
			path.append(q)
			if randf() < float(nc.get("branch_p", 0.35)) / kinks:
				twigs.append(q)
				twigs.append(q + (b - a).normalized().rotated(randf_range(-1.2, 1.2)) * length * randf_range(0.15, 0.3))
		path.append(b)
	return [path, twigs]


## S3: one pulse of Fever Spike (evolved nova on the dark slide). Pulse 1 is
## an orange heat front, pulse 2 (the echo) a white-hot one; both throw
## embers, scorch the floor and make the germs inside glow. Numbers in
## balance.overhaul.weapon_fx.fever.
func _fever_pulse(ev: Dictionary, max_fx: int) -> void:
	var fc: Dictionary = _wfx.fever
	var two := int(ev.get("pulse", 1)) >= 2
	var pos: Vector2 = ev.pos
	var r := float(ev.radius)
	var front := GameData.color(str(fc.get("front2" if two else "front", "#ff8a2a")))
	var core := GameData.color(str(fc.get("core2" if two else "core", "#fff1c2")))
	var life := float(fc.get("life2_s" if two else "life_s", 0.4))
	_add_fx({"kind": "heat", "pos": pos, "r": r, "life": life, "color": front, "core": core,
		"w": float(fc.get("front_w", 20.0)) * (1.25 if two else 1.0)}, max_fx + 8)
	_add_fx({"kind": "nfill", "pos": pos, "r": r, "life": life * 0.7, "color": front,
		"a": float(fc.get("fill2_a" if two else "fill_a", 0.22))}, max_fx + 8)
	var sp: Array = fc.get("ember_speed", [260, 640])
	var ember_cols := [front, core, GameData.color(str(fc.get("heat_col", "#ff7a2a")))]
	for k in int(fc.get("embers2" if two else "embers", 16)):
		var a := randf() * TAU
		var d := Vector2(cos(a), sin(a))
		_add_fx({"kind": "dot", "pos": pos + d * r * randf_range(0.15, 0.4), "vel": d * randf_range(float(sp[0]), float(sp[1])),
			"drag": float(fc.get("ember_drag", 2.6)), "color": ember_cols[k % 3], "r": randf_range(3.5, 7.0),
			"life": float(fc.get("ember_life", 0.55)) * randf_range(0.7, 1.1)}, max_fx + 30)
	if not two:
		if float(fc.get("scorch", 0.0)) > 0.0:
			_add_splat(pos, r * float(fc.get("scorch", 0.0)), GameData.color(str(fc.get("scorch_col", "#ff6a1a"))))
		if int(ev.get("pulses", 1)) > 1:
			_inhale = float(fc.get("inhale_s", 0.3))
			_inhale_r = r
	var hs := float(fc.get("heat_s", 0.45))
	_heat.append([pos, r * r, hs, hs])
	if _heat.size() > 4:
		_heat.pop_front()
	_nova_flash = 1.0
	add_zoom_punch(float(fc.get("punch2" if two else "punch", 0.03)))
	add_shake(float(fc.get("shake2" if two else "shake", 4.0)))


## One of the Army's attacks: the same drawing as yours, faint and in the Army's
## colour, without the shake and the flash on your own cell.
func _army_event(ev: Dictionary) -> void:
	var keep := [_nova_flash, _chain_flash, shake]
	ev.erase("army")
	_army_ev = true
	consume([ev])
	_army_ev = false
	_nova_flash = keep[0]
	_chain_flash = keep[1]
	shake = keep[2]


func _add_fx(f: Dictionary, cap: int) -> void:
	if _army_ev and f.has("color") and f.kind != "num":
		f.color = Color(_army_col, (f.color as Color).a * _army_fx_a)
	if fx.size() + _pd_pos.size() >= cap:
		return
	if f.kind == "dot":
		_pd_pos.append(f.pos)
		_pd_vel.append(f.vel)
		_pd_col.append(f.color)
		_pd_r.append(f.r)
		_pd_t.append(0.0)
		_pd_life.append(f.life)
		_pd_grav.append(float(f.get("grav", 0.0)))
		_pd_drag.append(float(f.get("drag", 0.0)))
		return
	f["t"] = 0.0
	fx.append(f)


## Effects alive (dictionaries + packed dots).
func fx_count() -> int:
	return fx.size() + _pd_pos.size()


func _pd_clear() -> void:
	_pd_resize(0)


func _pd_resize(n: int) -> void:  # (packed arrays are values: resize each one itself)
	_pd_pos.resize(n)
	_pd_vel.resize(n)
	_pd_col.resize(n)
	_pd_r.resize(n)
	_pd_t.resize(n)
	_pd_life.resize(n)
	_pd_grav.resize(n)
	_pd_drag.resize(n)


## Ages and moves the packed dots (swap-remove: they draw additively on the
## overhaul, so order doesn't change the picture).
func _update_dots(delta: float) -> void:
	var n := _pd_pos.size()
	var i := 0
	while i < n:
		var t := _pd_t[i] + delta
		if t >= _pd_life[i]:
			n -= 1
			_pd_pos[i] = _pd_pos[n]
			_pd_vel[i] = _pd_vel[n]
			_pd_col[i] = _pd_col[n]
			_pd_r[i] = _pd_r[n]
			_pd_t[i] = _pd_t[n]
			_pd_life[i] = _pd_life[n]
			_pd_grav[i] = _pd_grav[n]
			_pd_drag[i] = _pd_drag[n]
			continue
		_pd_t[i] = t
		var v := _pd_vel[i]
		if _pd_grav[i] != 0.0:
			v.y += _pd_grav[i] * delta
		if _pd_drag[i] != 0.0:
			v *= exp(-_pd_drag[i] * delta)
		_pd_vel[i] = v
		_pd_pos[i] += v * delta
		i += 1
	if n != _pd_pos.size():
		_pd_resize(n)


func _process(delta: float) -> void:
	if world == null:
		return
	var t0 := Time.get_ticks_usec()
	_process_view(delta)
	cpu_ms += (Time.get_ticks_usec() - t0) / 1000.0


func _process_view(delta: float) -> void:
	var tf := Prof.t()
	var real_delta := delta
	if player_popped:
		_death_t += delta
		if _death_t < 0.55:
			delta *= 0.4  # the moment hangs
	var i := 0
	while i < fx.size():
		var f: Dictionary = fx[i]
		f.t += delta
		if f.t >= f.life:
			if f.kind == "num":
				_damage_numbers -= 1
				if _num_by_uid.get(f.uid) == f:
					_num_by_uid.erase(f.uid)
			fx.remove_at(i)
			continue
		if f.has("vel"):
			if f.has("grav"):
				f.vel.y += f.grav * delta
			if f.has("drag"):
				f.vel *= exp(-float(f.drag) * delta)
			f.pos += f.vel * delta
		i += 1
	_update_dots(delta)
	if not _dying.is_empty():
		_update_dying(real_delta)
	Prof.add("view.fx_update", tf)
	tf = Prof.t()
	_hurt_t = maxf(0.0, _hurt_t - delta)
	_view_t += delta
	var wi := 0
	while wi < _claim_wave.size():
		_claim_wave[wi][1] += delta
		if _claim_wave[wi][1] >= 0.3:
			_claim_wave.remove_at(wi)
		else:
			wi += 1
	_nova_flash = maxf(0.0, _nova_flash - delta * 4.0)
	_inhale = maxf(0.0, _inhale - delta)
	if not _zapped.is_empty():
		for u in _zapped.keys():
			_zapped[u] -= delta
			if _zapped[u] <= 0.0:
				_zapped.erase(u)
	var hi := 0
	while hi < _heat.size():
		_heat[hi][2] -= delta
		if _heat[hi][2] <= 0.0:
			_heat.remove_at(hi)
		else:
			hi += 1
	_chain_flash = maxf(0.0, _chain_flash - delta * 8.0)
	_spark_t -= delta
	if _spark_t <= 0.0:
		_spark_t = 0.11
		_spark_ang = randf() * TAU
	_update_cell_pose(delta)
	_core_flash = maxf(0.0, _core_flash - delta)
	if world.p_dash_t > 0.0 or world.overdrive_t > 0.0:  # dash trail (Cosmetics: afterimage and/or particles); Overdrive keeps it on
		var bc := CosmeticArt.body_color(_skin, pal.player, _cell_t)
		if _trail.is_empty() or _trail.get("afterimage", false):
			_add_fx({"kind": "dot", "pos": world.p_pos, "vel": Vector2.ZERO, "color": Color(bc, 0.6), "r": world.p_radius, "life": 0.22}, _fx_cap() + 8)
		for f in CosmeticArt.trail_burst(_trail, world.p_pos, bc, _cell_t, delta):
			_add_fx(f, _fx_cap() + 30)
	_sparks_left = int(float(juice.get("hit_sparks_per_frame", 6)) * q_sparks)
	_age_splats(delta)
	# Smooth shake: layered sines instead of a new random offset every frame
	# (which buzzes at 90/120 fps), scaled by the shake setting.
	shake = maxf(0.0, shake - float(juice.shake_decay) * delta)
	_shake_t += delta
	var off := Vector2(sin(_shake_t * 47.0) * 0.6 + sin(_shake_t * 21.0 + 1.7) * 0.4,
		cos(_shake_t * 43.0) * 0.6 + sin(_shake_t * 19.0 + 0.4) * 0.4) * shake * float(juice.get("shake_mult", 1.0)) * shake_setting
	# Camera: leads a little where you're heading, eases out as the crowd
	# grows, and punches in on big moments (add_zoom_punch). Knobs in juice.
	var lead := world.p_vel * float(juice.get("cam_lead_s", 0.0))
	var bi := world.boss_index
	if bi >= 0 and bi < world.e_pos.size() and world.bal.has("stage"):  # campaign: lean toward her so she stays in view (critic round 3)
		lead += (0.45 * (world.e_pos[bi] - world.p_pos)).limit_length(240.0)
	_look = _look.lerp(lead, 1.0 - exp(-float(juice.get("cam_lead_rate", 4.0)) * delta))
	var crowd_k := clampf((float(world.hostile_count()) - float(juice.get("cam_crowd_from", 60))) / maxf(float(juice.get("cam_crowd_span", 100)), 1.0), 0.0, 1.0)
	_zoom_crowd = lerpf(_zoom_crowd, 1.0 - float(juice.get("cam_crowd_zoom", 0.0)) * crowd_k, 1.0 - exp(-0.8 * delta))
	_zoom_punch = maxf(0.0, _zoom_punch - delta * float(juice.get("cam_punch_decay", 0.25)))
	var push := 0.34 * (1.0 - pow(1.0 - clampf(_death_t / 1.2, 0.0, 1.0), 3.0)) if player_popped else 0.0
	cam_zoom = base_zoom * _zoom_crowd * (1.0 + _zoom_punch) * (1.0 + _seq_zoom) * (1.0 + push)
	cam.zoom = Vector2.ONE * cam_zoom
	var focus := world.core_pos if world.p_down > 0.0 else world.p_pos + _look
	if _glance_t > 0.0:
		_glance_t = maxf(0.0, _glance_t - delta)
		var gk := sin(PI * (1.0 - _glance_t / GLANCE_S))  # out and back
		var to := _glance_at - focus
		focus += to.limit_length(minf(to.length() * 0.45, 260.0)) * gk
	if world.items != null:
		_tick_items(delta)
		if _hold_k > 0.0:
			focus = focus.lerp(world.items.ride_at, smoothstep(0.0, 1.0, _hold_k))
	cam.position = focus + off
	var vp := get_viewport_rect().size / cam_zoom
	var view := Rect2(cam.position - vp / 2.0, vp).grow(80)
	_view_rect = view
	Prof.add("view.misc", tf)
	tf = Prof.t()
	_fill_gems(view)
	_fill_shots()
	Prof.add("view.gems_shots", tf)
	tf = Prof.t()
	_fill_enemies(view)
	Prof.add("view.enemies", tf)
	tf = Prof.t()
	_fill_bullets()
	_fill_dots()
	Prof.add("view.bullets_dots", tf)
	tf = Prof.t()
	_splat_frame += 1
	if _splat_frame % 3 == 0:  # floor stains fade slowly: 20 times a second is plenty
		_fill_splats()
	_fill_plague()
	Prof.add("view.splats", tf)
	_fill_flow()
	queue_redraw()
	_floor.queue_redraw()
	_props.queue_redraw()
	_top.queue_redraw()


# ------------------------------------------------------------ batched layers

func _draw() -> void:
	if world == null:
		return
	var t0 := Time.get_ticks_usec()
	var tp := Prof.t()
	_draw_world()
	Prof.add("view.floor_glows", tp)
	cpu_ms += (Time.get_ticks_usec() - t0) / 1000.0


## The floor: one tiled texture, anchored to the world grid so it scrolls
## correctly (on its own repeat-enabled node, drawn behind the view).
func _draw_floor() -> void:
	if world == null:
		return
	var vp := get_viewport_rect().size / cam_zoom
	var tile := float(_bg_tex.get_width())
	var tl := cam.position - vp / 2.0 - Vector2(64, 64)
	var origin := Vector2(floorf(tl.x / tile), floorf(tl.y / tile)) * tile
	var size := Vector2(ceilf((vp.x + 128.0) / tile) + 1.0, ceilf((vp.y + 128.0) / tile) + 1.0) * tile
	_floor.draw_texture_rect(_bg_tex, Rect2(origin, size), true)
	if _cut != null:  # the Wound: the gash you start on
		_floor.draw_set_transform(Vector2(0, 30), -0.12, Vector2.ONE)
		_floor.draw_texture_rect(_cut, Rect2(-460, -172, 920, 345), false)
		_floor.draw_set_transform(Vector2.ZERO)


func _draw_world() -> void:
	if world.terr != null:
		_draw_territory()
	elif world.dish_r > 0.0:
		_draw_rim(world.dish_r)
	if world.def_on:
		_draw_defense()
	if world.rift_state == World.RIFT_ACTIVE:
		# The arena: dark outside, a glowing pink membrane.
		var ar := float(world.bal.rift.arena_radius)
		var rc := GameData.color(world.bal.rift.boss.color)
		Strokes.arc(self, World.RIFT_CENTER, ar + 700.0, 0, TAU, 96, Color(0.04, 0.02, 0.08, 0.92), 1400.0)
		Strokes.arc(self, World.RIFT_CENTER, ar, 0, TAU, 128, Color(rc, 0.5 + 0.2 * sin(_view_t * 3.0)), 12.0)
		Strokes.arc(self, World.RIFT_CENTER, ar - 18.0, 0, TAU, 128, Color(rc, 0.15), 22.0)
	if world.flow != Vector2.ZERO:
		_draw_flow_turn()
	if not world.hz_kind.is_empty():
		_draw_pools()
	_draw_glows()


## Soft glows on the floor under the player, elites and the boss (drawn by
## this node, so under the sprite batches). A handful of quads per frame.
func _draw_glows() -> void:
	if world.p_down <= 0.0:
		var pr := world.p_radius * 3.2
		draw_texture_rect(_glow_tex, Rect2(world.p_pos - Vector2(pr, pr), Vector2(pr, pr) * 2.0), false, Color(pal.player_nucleus, 0.22))
	for i in _elites:
		if i < world.e_pos.size():
			var r := world.e_rad[i] * 2.6
			draw_texture_rect(_glow_tex, Rect2(world.e_pos[i] - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(elite_color, 0.3))
	var bi := world.boss_index
	if bi >= 0 and bi < world.e_pos.size():
		var r := world.e_rad[bi] * 2.4
		var bc := GameData.color(str(world.boss_def.get("color", "#ff2d55")))
		draw_texture_rect(_glow_tex, Rect2(world.e_pos[bi] - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(bc, 0.35))
		# A pulsing ground ring in her colour (critic round 1: bosses blended into the crowd).
		var pr := world.e_rad[bi] * (1.35 + 0.08 * sin(_view_t * 4.0))
		Shockwave.draw(self, world.e_pos[bi], pr * 1.12, Color(bc, 0.7), pr * 0.12, true)
		Shockwave.draw(self, world.e_pos[bi], pr * (1.1 + 0.4 * fmod(_view_t, 1.0)), Color(bc, 0.45 * (1.0 - fmod(_view_t, 1.0))), 6.0)
	if not world.trait_cfg.is_empty():
		_draw_trait_marks()


## Organ traits, under the germs so each reads at a glance: a platelet sits on
## a red star, a puffer in a pulsing sac, a worm is a fat body through its
## segments.
func _draw_trait_marks() -> void:
	for i in world.e_pos.size():
		var fl := world.e_cb[i]
		if fl < World.CB_CLOT:
			continue
		var p := world.e_pos[i]
		if not _view_rect.has_point(p):
			continue
		var r := world.e_rad[i]
		if fl & World.CB_CLOT and _props_tex != null:
			draw_set_transform(p, _view_t * 1.4 + float(i), Vector2.ONE)
			var s := r * 4.2
			draw_texture_rect_region(_props_tex, Rect2(-s / 2.0, -s / 2.0, s, s), Rect2(256, 128, 128, 128), Color(1.0, 0.2, 0.3, 0.9))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if fl & World.CB_PUFF:
			var k := 0.5 + 0.5 * sin(_view_t * 5.0 + float(i))
			_dot(self, p, r * (1.8 + 0.35 * k), Color(1.0, 0.6, 0.75, 0.3))
			Strokes.arc(self, p, r * (1.8 + 0.35 * k), 0, TAU, 20, Color(1.0, 0.75, 0.85, 0.85), 3.0)
		if fl & World.CB_WORM:
			var lead: int = world._uid_at.get(world.e_lead.get(world.e_uid[i], -1), -1)
			if lead >= 0 and lead < world.e_pos.size() and world.e_uid[lead] == world.e_lead.get(world.e_uid[i], -1) and world.e_pos[lead].distance_squared_to(p) < 6400.0:
				draw_line(p, world.e_pos[lead], Color(1.0, 0.72, 0.55, 0.85), r * 1.7)
			_dot(self, p, r * 1.15, Color(1.0, 0.72, 0.55, 0.85))


## The linked pairs' live wires, over the germs: a jittering bright line you
## mustn't touch.
func _draw_wires(ci: CanvasItem) -> void:
	for uid in world.e_link:
		var other: int = world.e_link[uid]
		if uid > other:
			continue
		var a: int = world._uid_at.get(uid, -1)
		var b: int = world._uid_at.get(other, -1)
		if a < 0 or b < 0 or a >= world.e_pos.size() or b >= world.e_pos.size() or world.e_uid[a] != uid or world.e_uid[b] != other:
			continue
		var from := world.e_pos[a]
		var to := world.e_pos[b]
		var side := (to - from).orthogonal().normalized()
		var pts := PackedVector2Array([from])
		for k in range(1, 6):
			pts.append(from.lerp(to, k / 6.0) + side * sin(_view_t * 23.0 + k * 2.7 + uid) * 9.0)
		pts.append(to)
		Strokes.polyline(ci, pts, Color(0.35, 0.95, 1.0, 0.4), 12.0)
		Strokes.polyline(ci, pts, Color(0.95, 1.0, 1.0, 0.95), 3.0)


func _draw_territory() -> void:
	var t := world.terr
	var changed := false
	if not t.dirty.is_empty():
		for i in t.dirty:
			var owned := t.tiles[i] == Territory.OWNED
			if owned and _claim_pending.has(i):
				continue  # shown when the claim wave reaches it
			_claim_pending.erase(i)
			if not owned and _shown[i] == 1 and not _land.is_empty() and _lost.size() < 80:
				_lost.append([t.center_of(i), 0.0])  # eaten back: a red flash
			_set_land(i, owned)
		t.dirty.clear()
		changed = true
	if not _claim_pending.is_empty():
		for i: int in _claim_pending.keys():
			if _claim_pending[i] > _view_t:
				continue
			_claim_pending.erase(i)
			if t.tiles[i] == Territory.OWNED:
				_set_land(i, true)
				if _claim_wave.size() < 400:
					_claim_wave.append([i, 0.0])
				changed = true
	if changed:
		_terr_tex.update(_terr_img)
	draw_texture_rect(_terr_tex, Rect2(t.origin, Vector2.ONE * t.cell * t.n), false)
	if not _land.is_empty():
		_draw_land_edge(t)
	_draw_rim(t.radius)


func _set_land(i: int, owned: bool) -> void:
	var n := world.terr.n
	_terr_img.set_pixel(i % n, i / n, _land_color if owned else Color(0, 0, 0, 0))
	var v := 1 if owned else 0
	if _shown[i] != v:
		_shown[i] = v
		_edge_dirty = true


## crazygamesv2 V2: a crisp glowing outline around the land (marching squares
## over tile centres, rebuilt only when land changes; drawn as two multilines),
## and a red flash where germs eat land back. Numbers in balance.overhaul.land.
func _draw_land_edge(t: Territory) -> void:
	if _edge_dirty and _view_t - _edge_t >= 0.12:  # at most ~8 rebuilds/s while land changes (0.77 ms each on desktop at 35% land)
		_edge_dirty = false
		_edge_t = _view_t
		_rebuild_edge(t)
	if _edge.size() >= 2:
		var pulse := 0.85 + 0.15 * sin(_view_t * float(_land.get("pulse_hz", 1.6)) * TAU)
		var c: Color = pal.player_nucleus
		draw_multiline(_edge, Color(c, float(_land.get("glow_alpha", 0.22)) * pulse), float(_land.get("glow_w", 18.0)))
		draw_multiline(_edge, Color(c.lightened(0.35), float(_land.get("edge_alpha", 0.9)) * pulse), float(_land.get("edge_w", 4.0)))
	if not _lost.is_empty():
		var life := float(_land.get("lost_flash_s", 0.5))
		var half := Vector2.ONE * t.cell * 0.5
		var hurt: Color = pal.player_hurt
		var dt := get_process_delta_time()
		for k in range(_lost.size() - 1, -1, -1):
			var l: Array = _lost[k]
			l[1] += dt
			if l[1] >= life:
				_lost.remove_at(k)
				continue
			draw_rect(Rect2(l[0] - half, half * 2.0), Color(hurt, 0.5 * (1.0 - l[1] / life)))


const _MS := [[], [3, 0], [0, 1], [3, 1], [1, 2], [3, 0, 1, 2], [0, 2], [3, 2], [2, 3], [0, 2], [0, 1, 2, 3], [1, 2], [1, 3], [0, 1], [3, 0], []]


func _rebuild_edge(t: Territory) -> void:
	_edge = PackedVector2Array()
	var n := t.n
	var c := t.cell
	for y in n - 1:
		for x in n - 1:
			var i := y * n + x
			var k := _shown[i] | (_shown[i + 1] << 1) | (_shown[i + n + 1] << 2) | (_shown[i + n] << 3)
			if k == 0 or k == 15:
				continue
			var o := t.center_of(i)
			# edge midpoints: 0 top, 1 right, 2 bottom, 3 left
			var mids := [o + Vector2(c * 0.5, 0), o + Vector2(c, c * 0.5), o + Vector2(c * 0.5, c), o + Vector2(0, c * 0.5)]
			var seg: Array = _MS[k]
			for e in seg:
				_edge.append(mids[e])


## Darken everything outside the dish and draw the glass rim.
func _draw_rim(radius: float) -> void:
	Strokes.arc(self, Vector2.ZERO, radius + 700.0, 0, TAU, 96, Color(0.04, 0.02, 0.08, 0.9), 1400.0)
	Strokes.arc(self, Vector2.ZERO, radius, 0, TAU, 128, Color(0.75, 0.85, 1.0, 0.35), 10.0)


## Nucleus mode: vents, build pads and towers, and the nucleus itself. Drawn
## under the enemies (only a handful of shapes).
func _draw_defense() -> void:
	var w := world
	var now := Time.get_ticks_msec() / 1000.0
	var pulse := 0.5 + 0.5 * sin(now * (7.0 if w.wave_state == "breather" else 3.0))
	for v in w.vents_active:
		var vp := w.vent_pos[v]
		_dot(self, vp, 70.0 + 12.0 * pulse, Color(pal.vent, 0.10 + 0.12 * pulse))
		Strokes.arc(self, vp, 52.0, 0, TAU, 32, Color(pal.vent, 0.5 + 0.4 * pulse), 5.0)
	var on := w.pad_under_player()
	var ps := float(w.dcfg.pad_size)
	for k in w.pad_pos.size():
		var pos := w.pad_pos[k]
		var cost := w.pad_next_cost(k)
		var afford := cost >= 0 and w.biomass >= float(cost)
		var lv := w.pad_level[k]
		if w.pad_tower[k] < 0:
			_dot(self, pos, ps, Color(pal.pad, 0.10 if afford else 0.05))
			Strokes.arc(self, pos, ps, 0, TAU, 32, Color(pal.pad, 0.75 if afford else 0.3), 4.0)
			draw_string(font, pos + Vector2(-40, 9), str(cost), HORIZONTAL_ALIGNMENT_CENTER, 80, _fs(26), Color(1, 1, 1, 0.9 if afford else 0.45))
		else:
			var t: Dictionary = w.tower_defs[w.pad_tower[k]]
			var tc := GameData.color(t.get("color", "#ffffff"))
			var maxed := cost < 0
			_dot(self, pos, ps * 0.78, Color(0, 0, 0, 0.35))
			_dot(self, pos, ps * 0.66, Color("#3d2d6b"))
			Strokes.arc(self, pos, ps * 0.66, 0, TAU, 28, pal.ui_accent if maxed else tc, 4.0)
			IconArt.draw(self, t.weapon, pos, ps * (0.85 + 0.1 * lv), tc)
			for j in lv:
				_dot(self, pos + Vector2((j - (lv - 1) / 2.0) * 13.0, ps * 0.66 + 12.0), 4.5, pal.ui_accent if maxed else tc)
			if k == on or w.p_pos.distance_squared_to(pos) < 160.0 * 160.0:
				var label := "MAX" if maxed else "UP %d" % cost
				draw_string(font, pos + Vector2(-60, -ps - 10), label, HORIZONTAL_ALIGNMENT_CENTER, 120, _fs(22), Color(pal.pad if afford else Color(1, 1, 1, 0.5)) if not maxed else pal.ui_accent)
		if w.pad_progress[k] > 0.0:
			Strokes.arc(self, pos, ps + 8.0, -PI / 2.0, -PI / 2.0 + TAU * minf(w.pad_progress[k], 1.0), 32, pal.pad, 7.0)
	# The nucleus: soft glow, membrane, nucleus; flashes when hit.
	var c := w.core_pos
	var r := w.core_r * (1.0 + 0.025 * sin(now * 2.0))
	var hpf := w.core_hp / maxf(w.core_max, 1.0)
	var body: Color = pal.core.lerp(pal.player_hurt, clampf(_core_flash * 5.0, 0.0, 1.0))
	_dot(self, c, r + 22.0, Color(pal.core, 0.10))
	if _darkfield:  # overhaul: a shaded cell (the hero's membrane texture) with a glossy nucleus that looks at you
		var q := r / ShapeTextures.CELL_BODY
		draw_texture_rect(_cell_tex, Rect2(c - Vector2(q, q), Vector2(q, q) * 2.0), false, body)
		var look := (w.p_pos - c).limit_length(r * 0.18) if w.p_pos != c else Vector2.ZERO
		var nc := c + look + Vector2(cos(now * 0.6), sin(now * 0.8)) * 3.0
		var nr := r * 0.45
		_dot(self, nc, nr * 1.12, pal.core_nucleus.darkened(0.55))
		_dot(self, nc, nr, pal.core_nucleus.darkened(0.4 * (1.0 - hpf)))
		_dot(self, nc + Vector2(-0.35, -0.4) * nr, nr * 0.3, Color(1, 1, 1, 0.7))
		return
	_dot(self, c, r + 8.0, Color(body, 0.35))
	_dot(self, c, r, body)
	_dot(self, c + Vector2(cos(now * 0.6), sin(now * 0.8)) * 5.0, r * 0.45, pal.core_nucleus.darkened(0.4 * (1.0 - hpf)))


func _fill_gems(view: Rect2) -> void:
	_gems.begin()
	var hop_s := float(juice.get("gem_hop_s", 0.0))
	var hop_h := float(juice.get("gem_hop_h", 0.0))
	var gem_k := float(juice.get("gem_scale", 1.0))
	for i in world.g_pos.size():
		var p := world.g_pos[i]
		if not view.has_point(p):
			continue
		var v := world.g_val[i]
		# Pop out of the kill: a short hop with a squash on landing (view only).
		var age := world.time - world.g_born[i] if i < world.g_born.size() else 1.0
		var sz := 1.0
		if age < hop_s:
			var k := age / hop_s
			p.y -= sin(k * PI) * hop_h
			sz = 0.4 + 0.8 * k if k < 0.5 else 1.0 + 0.25 * sin((k - 0.5) * 2.0 * PI)
		sz *= gem_k * (1.0 + 0.08 * sin(_view_t * 6.0 + float(i)))  # overhaul: bigger gems that twinkle
		var base := 10.0
		var col: Color = pal.gem_small
		if v >= 10.0:
			base = 18.0
			col = pal.gem_large
		elif v >= 3.0:
			base = 14.0
			col = pal.gem_medium
		if _darkfield:  # a faceted crystal in a halo, bobbing; a streak while it flies to you
			p.y += sin(_view_t * 3.5 + float(i) * 0.7) * 2.5
			base *= 2.3  # (the texture's halo)
			if i < world.g_pull.size() and world.g_pull[i] != 0:
				var back := (p - world.p_pos).normalized()
				_gems.add(p + back * 22.0, base * sz * 0.55, Color(col, 0.35))
				_gems.add(p + back * 11.0, base * sz * 0.75, Color(col, 0.6))
		_gems.add(p, base * sz, col)
	_gems.commit()


func _fill_shots() -> void:
	_shots.begin()
	var c: Color = pal.enemy_shot
	var dark := c.darkened(0.3)
	if _darkfield:  # overhaul: a hot halo with a white core, so a shot never reads as a coin or gem (critic round 6)
		var halo := Color(c, 0.5)
		for i in world.s_pos.size():
			_shots.add(world.s_pos[i], 20.0, halo)
			_shots.add(world.s_pos[i], 12.0, c)
			_shots.add(world.s_pos[i], 6.0, Color.WHITE)
		_shots.commit()
		return
	for i in world.s_pos.size():
		_shots.add(world.s_pos[i], 16.0, dark)
		_shots.add(world.s_pos[i], 10.0, c)
	_shots.commit()


## Overhaul kill pop: a dead germ's own sprite swells and fades for
## juice.pop_ghost_s (ring buffer of POP_GHOSTS, drawn in the enemy batch).
const POP_GHOSTS := 48
var _gh_pos := PackedVector2Array()
var _gh_type := PackedInt32Array()
var _gh_size := PackedFloat32Array()
var _gh_t0 := PackedFloat32Array()
var _gh_face := PackedFloat32Array()
var _gh_next := 0


func _add_ghost(pos: Vector2, t: int, r: float) -> void:
	if t < 0 or t >= enemy_colors.size():
		return
	if t < _type_scale.size():
		r *= _type_scale[t]
	if _gh_pos.size() < POP_GHOSTS:
		_gh_pos.append(pos)
		_gh_type.append(t)
		_gh_size.append(r * _blob_scale * _germ_scale)
		_gh_t0.append(_view_t)
		_gh_face.append((world.p_pos - pos).angle())
		return
	_gh_pos[_gh_next] = pos
	_gh_type[_gh_next] = t
	_gh_size[_gh_next] = r * _blob_scale * _germ_scale
	_gh_t0[_gh_next] = _view_t
	_gh_face[_gh_next] = (world.p_pos - pos).angle()
	_gh_next = (_gh_next + 1) % POP_GHOSTS


## Phagocytosis: the swallowed germ is pulled into the cell, shrinking as it
## goes, and the cell swells (visual only) for a moment per germ.
const SWALLOW_S := 0.22
const SWELL_MAX := 0.45
var _swell := 0.0
const CHOMP_S := 0.32  # the mouth opens this long after a gulp
var _chomp := 0.0
var _sw_from := PackedVector2Array()
var _sw_type := PackedInt32Array()
var _sw_t0 := PackedFloat32Array()


func _swallow(ev: Dictionary) -> void:
	_swell = minf(SWELL_MAX, _swell + 0.07)
	_chomp = CHOMP_S
	_squash = maxf(_squash, 0.16)
	if _detail_row0 <= 0 or int(ev.etype) >= enemy_colors.size():
		return
	if _sw_from.size() >= 24:
		_sw_from.remove_at(0)
		_sw_type.remove_at(0)
		_sw_t0.remove_at(0)
	_sw_from.append(ev.pos)
	_sw_type.append(int(ev.etype))
	_sw_t0.append(_view_t)


func _fill_swallows() -> void:
	for i in _sw_from.size():
		var k := (_view_t - _sw_t0[i]) / SWALLOW_S
		if k < 0.0 or k >= 1.0:
			continue
		var t := _sw_type[i]
		var at := _sw_from[i].lerp(world.p_pos, k * k)
		var sz := 18.0 * _blob_scale * _germ_scale * (1.0 - 0.75 * k)
		var face := (world.p_pos - _sw_from[i]).angle()
		_enemies.add_pair(at, sz, Color(enemy_colors[t].lerp(Color.WHITE, 0.3), 1.0 - 0.5 * k), Color(1, 1, 1, 1.0 - 0.6 * k), face, 1.0, t)


func _fill_ghosts() -> void:
	var life := float(juice.get("pop_ghost_s", 0.0))
	if life <= 0.0:
		return
	var swell := float(juice.get("pop_ghost_swell", 0.45))
	for i in _gh_pos.size():
		var k := (_view_t - _gh_t0[i]) / life
		if k < 0.0 or k >= 1.0:
			continue
		var t := _gh_type[i]
		var a := 1.0 - k * k
		var sz := _gh_size[i] * (1.0 + swell * sqrt(k))
		_enemies.add_pair(_gh_pos[i], sz, Color(enemy_colors[t].lerp(Color.WHITE, 0.55), a), Color(1, 1, 1, a), _gh_face[i], 1.0, t)


func _fill_enemies(view: Rect2) -> void:
	var flash_mix := float(juice.get("flash_mix", 1.0))  # overhaul: hit flash tints toward white, keeps the germ's colour
	_enemies.begin()
	if _boss_batch != null:
		_boss_batch.begin()
	_allies.begin()
	var white := Color.WHITE
	var pp := world.p_pos
	var pulse_k := float(juice.get("hit_pulse", 0.0)) / maxf(float(juice.flash_s), 0.001)
	# Hit squash: a germ being knocked back squashes along the push (axis-
	# aligned, so it stays one rect) and springs back as the knock decays.
	var sq_max := float(juice.get("hit_squash", 0.0))
	var sq_ref := 1.0 / maxf(float(juice.get("hit_squash_ref", 350.0)), 1.0)
	var wobble := 0.0 if world.stasis_on() else float(juice.get("germ_wobble", 0.0))
	var wob_t := _view_t * TAU * float(juice.get("germ_wobble_hz", 0.9))
	# Allies wear the current order's colour (Guard = our plain colour) and
	# shimmer during an Outbreak frenzy (they're boosted too).
	var ally_base: Color = pal.player_nucleus
	if world.conv_on:
		if world.ally_order != World.ORDER_GUARD:
			ally_base = GameData.color(world.bal.conversion.orders[World.ORDER_IDS[world.ally_order]].color)
		if world.outbreak_t > 0.0:
			ally_base = ally_base.lerp(white, 0.25 + 0.15 * sin(world.time * 14.0))
	# Perf: the packed arrays as locals (member lookups through `world` on
	# every germ were a big share of the view's CPU on WebAssembly).
	var e_pos := world.e_pos
	var e_rad := world.e_rad
	var e_type := world.e_type
	var e_team := world.e_team
	var e_flash := world.e_flash
	var e_phase := world.e_phase
	var e_stun := world.e_stun
	var e_gild := world.e_gild
	var e_plague := world.e_plague
	var e_knock := world.e_knock
	var tbeh := world._tbeh
	var rift_uid := world.rift_uid
	var fever := world.sym_state == 2 and world.sym_id == "fever"
	var fever_col := Color("#ff7a3d")
	var zap_on := not _zapped.is_empty()
	var e_uid := world.e_uid
	var zap_col := GameData.color(str(_wfx.get("neural", {}).get("zap_col", "#9ff4ff"))) if zap_on else white
	var heat_on := not _heat.is_empty()
	var heat_col := GameData.color(str(_wfx.get("fever", {}).get("heat_col", "#ff7a2a"))) if heat_on else white
	var heat_mix := float(_wfx.get("fever", {}).get("heat_mix", 0.7)) if heat_on else 0.0
	var vx0 := view.position.x
	var vy0 := view.position.y
	var vx1 := view.end.x
	var vy1 := view.end.y
	# W6 Virulence curveballs (empty dictionaries below V4: nothing extra per germ).
	_bubbles.begin()
	_elite_rings.begin()
	_elites.clear()
	_telegraphers.clear()
	var e_elite := world.e_elite
	var ring_wob := 4.0 * sin(Time.get_ticks_msec() / 125.0)
	var ring_col := Color(elite_color, 0.9)
	var statues: Dictionary = {} if world.items == null else world.items.statues  # Lucky Coin: germs of solid gold
	var stat_on := not statues.is_empty()
	var cbs := world.cb
	var cb_on := not cbs.is_empty()
	var e_cb := world.e_cb
	var shield_col := GameData.color(str(cbs.get("shielded", {}).get("color", "#8fd8ff")))
	var cmd_col := GameData.color(str(cbs.get("commander", {}).get("color", "#ffb347")))
	var regrow := cbs.has("regrowth")
	var regrow_col := GameData.color(str(cbs.get("regrowth", {}).get("color", "#7dff9a")))
	var size_k := PackedFloat32Array()  # per germ type: drawn size / radius
	for t in tbeh.size():
		size_k.append(_blob_scale * _germ_scale * (_type_scale[t] if t < _type_scale.size() else 1.0))
	var regrow_after := world.time - float(cbs.get("regrowth", {}).get("delay_s", 3.0))
	for i in e_pos.size():
		var p := e_pos[i]
		var r := e_rad[i]
		if e_team[i] != 1:  # (before the cull: a Lancer's lane reaches in from off screen)
			if e_elite[i] == 1:
				_elites.append(i)
				_telegraphers.append(i)
			elif tbeh[e_type[i]] != World.BEH_CHASE:
				_telegraphers.append(i)
		if p.x < vx0 - r or p.x > vx1 + r or p.y < vy0 - r or p.y > vy1 + r or e_team[i] == World.TEAM_HIDDEN:
			continue
		if e_elite[i] == 1 and e_team[i] == 0:
			_elite_rings.add(p, (r * 1.25 + ring_wob + 2.0) * 2.0, ring_col)
		var t := e_type[i]
		var c: Color = enemy_colors[t]
		if cb_on and e_team[i] == 0:
			var fl := e_cb[i]
			if fl & World.CB_SHIELD:
				_bubbles.add(p, r * 2.7, Color(shield_col, 0.75 + 0.2 * sin(_view_t * 5.0 + float(i))))
			if fl & World.CB_CMD:
				c = c.lerp(cmd_col, 0.35)
			if regrow and world.e_hp[i] < world.e_maxhp[i] and world.e_hit_t[i] < regrow_after:
				c = c.lerp(regrow_col, 0.3 + 0.2 * sin(_view_t * 8.0 + float(i)))
		if rift_uid >= 0 and world.e_uid[i] == rift_uid:
			c = GameData.color(world.bal.rift.boss.color)  # the Phage Carrier
			if world.rb_stun > 0.0:
				c = c.lerp(Color.WHITE, 0.4 + 0.3 * sin(_view_t * 30.0))
		if e_team[i] == 1:
			# Allies: our own cell shape in our colour (type faintly hinted).
			c = ally_base.lerp(c, 0.2)
			if e_flash[i] > 0.0:
				c = white
			if world.e_life[i] < 3.0 and fmod(world.time, 0.3) < 0.15:
				c.a = 0.35
			if _detail_row0 > 0:  # overhaul: the converted germ keeps its shape, in our colour, with eyes and a soft ring
				var asz := r * _blob_scale * _germ_scale
				var af := (pp - p).angle() if world.e_dir[i].length_squared() < 0.01 else world.e_dir[i].angle()
				_bubbles.add(p, r * 2.5, Color(ally_base, 0.35 * c.a))
				_enemies.add_pair(p, asz, c.lerp(white, 0.35), Color(1, 1, 1, c.a), af, 1.0, t)
				continue
			_allies.add(p, r * 2.0 / ShapeTextures.BLOB_OUTER, c)
			continue
		var eyes := white
		if stat_on and statues.has(e_uid[i]):
			var shine := 0.5 + 0.5 * sin(_view_t * 6.0 - (p.x + p.y) * 0.02)  # a glint sweeps across them all
			c = GOLD.lerp(white, 0.55 * shine * shine)
			eyes = GOLD.lerp(white, 0.2)
			if world.items.statue_t < 1.0 and fmod(_view_t, 0.2) < 0.1:
				c = c.darkened(0.3)  # about to wake up
		elif e_flash[i] > 0.0:
			c = white if flash_mix >= 1.0 else c.lerp(white, flash_mix * (0.6 if world.e_elite[i] == 1 or t == _boss_type else 1.0))
		elif e_phase[i] == 1 and (tbeh[t] == World.BEH_DASH or tbeh[t] == World.BEH_LEECH or tbeh[t] == World.BEH_MIMIC):
			c = c.lerp(white, 0.5 + 0.5 * sin(world.time * 40.0))
		elif e_stun[i] > 0.0:
			c = Color("#bdf3ff").lerp(c, 0.15 + 0.15 * sin(_view_t * 18.0))  # Clutch Claim stun: icy flicker
		elif e_gild[i] == 1:
			c = c.lerp(pal.ui_accent, 0.7)  # coated in gold by an Outbreak
		elif e_plague[i] > 0.0:
			c = c.lerp(pal.outbreak, 0.7)  # infected by the Plague Trail
		elif world.def_on and world.e_slow[i] > 0.0:
			c = c.lerp(pal.nova, 0.5)  # Fever Node slow
		if fever:  # Symptoms: Fever turns the germs hot
			c = c.lerp(fever_col, 0.45 + 0.15 * sin(_view_t * 9.0 + float(i)))
		if zap_on and _zapped.has(e_uid[i]):  # S4 Neural Storm: germs it hit crackle (an electric flicker)
			c = c.lerp(zap_col if fmod(_view_t * 30.0 + float(i), 2.0) < 1.0 else white, 0.55)
		if heat_on:  # S3 Fever Spike: germs it hit glow white-hot, then orange, then cool
			for h in _heat:
				if p.distance_squared_to(h[0]) <= h[1]:
					var hk: float = h[2] / h[3]  # 1 = just hit
					c = c.lerp(heat_col.lerp(white, hk * hk), heat_mix * hk)
					break
		var pulse := 1.0 + pulse_k * maxf(e_flash[i], 0.0)  # pops a little when hit
		var asp := 1.0
		var kn := e_knock[i]
		if sq_max > 0.0 and kn != Vector2.ZERO:
			var m := minf(kn.length() * sq_ref, 1.0) * sq_max
			var kl := absf(kn.x) + absf(kn.y)
			asp = 1.0 - m * (absf(kn.x) - absf(kn.y)) / kl  # pushed sideways = narrower and taller
		if wobble > 0.0 and e_stun[i] <= 0.0:  # alive even when it isn't hit: each germ breathes on its own beat
			asp *= 1.0 + (wobble * 0.4 if t == _boss_type else wobble) * sin(wob_t + float(e_uid[i]) * 2.4)
		var face := (pp - p).angle()
		if e_elite[i] == 1 and world.rush_phase(i) != World.RUSH_READY:  # crouches as it aims, swells as it goes, sags when it's out of breath
			match world.rush_phase(i):
				World.RUSH_AIM:
					pulse *= 0.88 + 0.05 * sin(_view_t * 40.0)
				World.RUSH_GO:
					pulse *= 1.14
				World.RUSH_TIRED:
					asp *= 1.12 + 0.08 * sin(_view_t * 14.0)
		if tbeh[t] >= World.BEH_LEECH:
			if tbeh[t] == World.BEH_LEECH:  # crouches before the leap, stretches in it, gulps while it drinks
				if e_phase[i] == 1:
					pulse *= 0.86 + 0.05 * sin(_view_t * 34.0)
				elif e_phase[i] == 2:
					pulse *= 1.18
				elif e_phase[i] == 3:
					pulse *= 1.12 + 0.12 * sin(_view_t * 15.0 + float(e_uid[i]))
			elif tbeh[t] == World.BEH_BORER:  # corkscrews into the floor
				if e_phase[i] == World.BORE_DIG:
					pulse *= maxf(0.1, world.e_timer[i] / 0.45)
				elif e_phase[i] == World.BORE_UP and e_stun[i] > 0.0:
					face += _view_t * 7.0  # dizzy: it spins
					pulse *= 1.0 + 0.35 * e_stun[i]
			elif tbeh[t] == World.BEH_MIMIC:
				if e_phase[i] == World.MIMIC_WAKE:
					pulse *= 1.12 + 0.06 * sin(_view_t * 45.0)
				elif e_phase[i] == World.MIMIC_BITE:
					pulse *= 1.35
				else:
					pulse *= 1.0 + 0.09 * sin(_view_t * 13.0)  # panting
			elif tbeh[t] == World.BEH_HOARDER:
				if e_phase[i] == 1:  # squeezing out through the floor
					pulse *= clampf(1.0 + world.e_atimer[i] / 1.3, 0.05, 1.0)
				asp *= 1.0 + 0.1 * sin(_view_t * 16.0)  # waddles
			else:  # an Egg Sac grows in, then shivers when it is about to hatch
				var hd: Dictionary = world.enemy_defs[t]
				var left := world.e_timer[i]
				pulse *= smoothstep(0.0, 0.35, float(hd.hatch_s) - left) * (1.0 + 0.04 * sin(_view_t * 5.0))
				if left < float(hd.warn_s):
					p += Vector2(sin(_view_t * 61.0), cos(_view_t * 53.0)) * 3.0
		var sz := r * pulse * size_k[t]
		if t == _boss_type and _boss_batch != null:
			var rage := world.boss_phase >= 2 and i == world.boss_index  # her face turns with her HP phases
			if rage and world.boss_phase >= 3:
				c = c.lerp(Color(1.0, 0.22, 0.2, c.a), 0.22 + 0.14 * sin(world.time * 9.0))
			_boss_batch.add(p, sz, c, face, asp, 0)
			_boss_batch.add(p, sz, Color(1, 1, 1, c.a), face, asp, 2 if rage else 1)
			continue
		if _detail_row0 > 0:
			_enemies.add_pair(p, sz, c, Color(eyes, c.a), face, asp, t)
		else:
			_enemies.add(p, sz, c, face, asp, t if _darkfield else 0)
	if _detail_row0 > 0:
		_fill_ghosts()
		_fill_swallows()
	_enemies.commit()
	if _boss_batch != null:
		_boss_batch.commit()
	_allies.commit()
	_bubbles.commit()
	_elite_rings.commit()


func _fill_bullets() -> void:
	_bullets.begin()
	_streaks.begin()
	_bolt_core.begin()
	_bolt_heads.begin()
	var bc: Color = _wcolor("bolt", _bolt_base())
	var trail := Color(bc, 0.35)
	var evo := _evo("bolt")
	var glow := Color(bc, 0.1 if _darkfield else 0.22)  # additive on the dark slide: far less needed
	var faint := Color(bc, 0.15)
	var glow_r := 2.8 if _darkfield else 4.2
	var white := Color(1, 1, 1, 0.9)
	var b_pos := world.b_pos
	var b_rad := world.b_rad
	var b_vel := world.b_vel
	var b_ally := world.b_ally
	var bfx: Dictionary = _wfx.get("bolt", {})
	if not bfx.is_empty():
		_fill_bolts_df(bfx, bc, evo)
		return
	for i in b_pos.size():
		var p := b_pos[i]
		var r := b_rad[i] * _bullet_scale  # drawn size only (CrazyGames: juice.bullet_scale)
		var back := b_vel[i].normalized() * r
		var own := b_ally[i] == 0
		if evo and own:
			# Evolved: a soft glow, a longer comet tail and a white-hot core.
			_bullets.add(p, r * glow_r, glow)
			_bullets.add(p - back * 3.2, r * 1.6, faint)
		_bullets.add(p - back * 1.6, r * 2.2, trail)
		if _shaped and own:  # weapon style: star/heart/... heads
			_bolt_heads.add(p, r * 3.0, bc)
		else:
			_bullets.add(p, r * 2.0, bc)
		if evo and own:
			_bullets.add(p, r * 0.9, white)
	_bullets.commit()
	_bolt_heads.commit()


## R5 (overhaul, dark slide): every bolt is a comet: a fading tail of
## additive discs behind a white-hot core; evolved bolts are bigger with a
## longer tail and a soft glow. Numbers in balance.overhaul.weapon_fx.bolt.
func _fill_bolts_df(fx_cfg: Dictionary, bc: Color, evo: bool) -> void:
	var n0 := int(fx_cfg.get("tail_evo" if evo else "tail", 3))
	var n := maxi(1, roundi(n0 * q_tail)) if q_tail < 1.0 else n0  # W1 auto quality: fewer discs = a shorter tail (spreading them out reads as beads)
	var scale := float(fx_cfg.get("evo_scale", 1.3)) if evo else 1.0
	var gap := float(fx_cfg.get("tail_gap_evo" if evo else "tail_gap", 1.3))  # evolved: close discs = a smooth streak, not beads
	var tail_a := float(fx_cfg.get("tail_alpha_evo" if evo else "tail_alpha", 0.45)) if fx_cfg.has("tail_alpha_evo") else float(fx_cfg.get("tail_alpha", 0.45))
	var sw := float(fx_cfg.get("streak_w_evo" if evo else "streak_w", 0.95)) if fx_cfg.has("streak_w_evo") else 0.95  # streak width / head width
	var core := Color(1, 1, 1, float(fx_cfg.get("core_alpha_evo" if evo else "core_alpha", 0.7)))
	var glow := Color(bc, float(fx_cfg.get("glow_alpha", 0.12) if evo else fx_cfg.get("glow_base", 0.0)))
	var white := Color(1, 1, 1, 0.9)
	var b_pos := world.b_pos
	var b_rad := world.b_rad
	var b_vel := world.b_vel
	var b_ally := world.b_ally
	var b_life := world.b_life
	# A bolt's age (its life starts at range / speed + 0.15, World._spawn_bullet):
	# its tail only covers the way it has flown and its glow fades in, so a
	# volley leaves the pods cleanly instead of a cloud over the cell.
	var bw: Dictionary = world.wstats.get("bolt", {})
	var life0 := float(bw.get("range", 0.0)) / maxf(float(bw.get("speed", 1.0)), 1.0) + 0.15 if not bw.is_empty() else -1.0
	var fade_s := float(fx_cfg.get("fade_in_s", 0.0))
	var glow_k := float(fx_cfg.get("glow_r_evo", 3.2) if evo else fx_cfg.get("glow_r_base", 3.0))
	var streak_k := float(fx_cfg.get("streak_alpha_k", 1.8))  # the old overlapping discs added up brighter than one disc
	var core_out := _bake_bolt_core(bc, evo, glow_k, glow.a, core.a)
	for i in b_pos.size():
		var p := b_pos[i]
		var own := b_ally[i] == 0
		var r := b_rad[i] * _bullet_scale * (scale if own else 1.0)
		var back := b_vel[i].normalized() * r
		if b_ally[i] == 4:  # the Army's: a plain faint bolt
			_streaks.add_streak(p, p - back * 3.0, r * 1.6, Color(_army_col, _army_fx_a * 0.7))
			_bullets.add(p, r * 1.7, Color(_army_col, _army_fx_a * 1.4))
			continue
		var nt := n
		var fin := 1.0
		if own and life0 > 0.0 and fade_s > 0.0:
			var flown := maxf(life0 - b_life[i], 0.0) * b_vel[i].length()
			nt = mini(n, int(flown / maxf(r * gap, 0.01)))
			fin = clampf((life0 - b_life[i]) / fade_s, 0.0, 1.0)
		if own and not _shaped:  # W8: glow + head + core as one baked sprite (was three)
			if nt > 0:
				_streaks.add_streak(p, p - back * (gap * float(nt) + 1.0), r * 2.0 * sw, Color(bc, minf(tail_a * streak_k, 1.0)))
			_bolt_core.add(p, r * 2.0 * core_out, Color.WHITE)
			continue
		if own and evo:
			_bullets.add(p, r * glow_k, Color(glow, glow.a * fin))
		if nt > 0:  # W8: one streak quad instead of nt overlapping discs (same length and taper)
			_streaks.add_streak(p, p - back * (gap * float(nt) + 1.0), r * 2.0 * 0.95, Color(bc, minf(tail_a * streak_k, 1.0)))
		if _shaped and own:
			_bolt_heads.add(p, r * 3.0, bc)
		else:
			_bullets.add(p, r * 2.0, bc)
			_bullets.add(p, r * (1.0 if evo and own else 0.8), core if own else white)
	_bolt_core.commit()
	_streaks.commit()
	_bullets.commit()
	_bolt_heads.commit()


## W8: bakes an own bolt's look (additive: a soft glow, the coloured head and
## the white-hot core, as _fill_bolts_df used to draw them as three discs)
## into one texture, rebuilt only when the colour or evolution changes.
## Returns the texture's outer radius in head radii (the quad's size factor).
func _bake_bolt_core(bc: Color, evo: bool, glow_k: float, glow_a: float, core_a: float) -> float:
	var halo := evo or glow_a > 0.0
	var out := maxf(glow_k * 0.5, 1.0) if halo else 1.0
	var key := "%s|%s|%.3f|%.3f|%.3f" % [bc.to_html(), evo, glow_k, glow_a, core_a]
	if key == _bolt_core_key:
		return out
	_bolt_core_key = key
	var n := 64
	var h := n / 2.0
	var edge := h / out  # texture pixels per head radius
	var core_r := 0.5 if evo else 0.4
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var d := Vector2(x + 0.5 - h, y + 0.5 - h).length() / edge  # in head radii
			var head := clampf((1.0 - d) * edge + 0.5, 0.0, 1.0)  # ~1 px soft edges
			var cw := core_a * clampf((core_r - d) * edge + 0.5, 0.0, 1.0)
			var gw := glow_a * clampf(1.0 - d / (glow_k * 0.5), 0.0, 1.0) * (1.6 if not evo else 1.0) if halo else 0.0
			var k := head + gw
			img.set_pixel(x, y, Color(minf(bc.r * k + cw, 1.0), minf(bc.g * k + cw, 1.0), minf(bc.b * k + cw, 1.0), 1.0))
	_bolt_core.setup(ImageTexture.create_from_image(img), int(bal.perf.max_projectiles))
	return out


func _fill_dots() -> void:
	# One pass over the effects for all four particle batches (it was four
	# passes; each batch keeps its own order, so the picture is the same).
	_dots.begin()
	_pops.begin()
	_trails.begin()
	_rings.begin()
	for j in _pd_pos.size():
		var k := _pd_t[j] / _pd_life[j]
		_dots.add(_pd_pos[j], _pd_r[j] * 2.0 * (1.0 - k), Color(_pd_col[j], 1.0 - k))
	for f in fx:
		match f.kind:
			"pop":
				var k: float = f.t / f.life
				_dots.add(f.pos, f.r * 2.0 * (1.0 + k), Color(f.color, 0.45 * (1.0 - k)))
			"pdot":
				var lk := CosmeticArt.pdot_look(f)
				_pops.add(f.pos, lk[0], lk[1], 0.0, lk[2])
			"tdot":
				var lk := CosmeticArt.pdot_look(f)
				_trails.add(f.pos, lk[0], lk[1])
			"nfill":  # R5 nova shock: grows to the nova radius and fades (additive)
				var k: float = f.t / f.life
				_dots.add(f.pos, f.r * 2.0 * (0.55 + 0.45 * k), Color(f.color, float(f.a) * (1.0 - k) * (1.0 - k)))
			"kring":
				var k: float = f.t / f.life
				_rings.add(f.pos, f.r * 2.0 * (1.0 + 1.6 * k), Color(f.color.lightened(0.3), 0.9 * (1.0 - k)))
	_dots.commit()
	_pops.commit()
	_trails.commit()
	_rings.commit()


# ------------------------------------------------- immediate top layer (few)

## Lightning: the thin strokes are gathered into one batch per kind (chain
## body, chain core, storm core, storm twigs) instead of a draw call per stroke
## (one 10-jump arc was ~30 draw calls, each dear in a phone's browser). Wide
## strokes (glows, the storm's body) stay joined polylines: as separate quads
## they showed as blocks.
var _bolt_pts := [PackedVector2Array(), PackedVector2Array(), PackedVector2Array(), PackedVector2Array()]
var _bolt_cols := [PackedColorArray(), PackedColorArray(), PackedColorArray(), PackedColorArray()]
var _bolt_w := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])


func _bolt_seg(layer: int, a: Vector2, b: Vector2, w: float, c: Color) -> void:
	_bolt_pts[layer].append(a)
	_bolt_pts[layer].append(b)
	_bolt_cols[layer].append(c)
	_bolt_w[layer] = maxf(_bolt_w[layer], w)  # one width per kind


func _bolt_path(layer: int, pts: PackedVector2Array, w: float, c: Color) -> void:
	for j in pts.size() - 1:
		_bolt_seg(layer, pts[j], pts[j + 1], w, c)


func _flush_bolts(ci: CanvasItem) -> void:
	for layer in 4:
		if _bolt_pts[layer].is_empty():
			continue
		ci.draw_multiline_colors(_bolt_pts[layer], _bolt_cols[layer], _bolt_w[layer])
		_bolt_pts[layer] = PackedVector2Array()
		_bolt_cols[layer] = PackedColorArray()
		_bolt_w[layer] = 0.0


func _draw_top() -> void:
	if world == null:
		return
	var t0 := Time.get_ticks_usec()
	_draw_top_layer()
	cpu_ms += (Time.get_ticks_usec() - t0) / 1000.0


func _draw_top_layer() -> void:
	var ci := _top
	var now := Time.get_ticks_msec() / 1000.0
	var tp := Prof.t()
	if world._purge_r > 0.0 and _darkfield:  # the cure: the ring is where germs are popping right now
		var fade := clampf(1.0 - world._purge_r / 2200.0, 0.0, 1.0)
		var pr := world._purge_r + 30.0
		Shockwave.draw(ci, world._purge_at, pr, Color(0.55, 1.0, 0.75, 0.95 * fade), pr * 0.1)
		Shockwave.draw(ci, world._purge_at, pr, Color(1, 1, 1, 0.8 * fade), 8.0)
	_draw_trail(ci, now)
	if not world.e_link.is_empty():
		_draw_wires(ci)
	_draw_loot(ci, now)
	if world.items != null:
		_draw_items_back(ci, now)
	_draw_mines(ci, now)
	if not player_popped:
		_draw_tcells(ci)
		_draw_ray_charge(ci)
	# Elite aura: pulsing ring so they read as "big target, big reward".
	# Ally ring: thin outline in our colour so the swarm reads as ours.
	# Perf: one tight pass over the packed arrays (no per-germ function
	# calls), skipping plain chasers (nothing to draw) and anything well off
	# screen (a Lancer's lane can reach in from ~300 px outside).
	var epos := world.e_pos
	var elite := world.e_elite
	var vr := _view_rect.grow(300.0)
	var wob := 4.0 * sin(now * 8.0)
	var n_e := epos.size()
	for i in _telegraphers:
		if i >= n_e:
			continue
		var p := epos[i]
		if not vr.has_point(p):
			continue
		if elite[i] == 1:
			_dot(ci, p, world.e_rad[i] * 1.25 + wob + 10.0, Color(elite_color, 0.12))
		_draw_telegraph(ci, i)
	for j in world.tower_orbs.size():
		var tc := GameData.color(world.tower_defs[world.tower_orb_type[j]].get("color", "#ffffff"))
		_dot(ci, world.tower_orbs[j], world.tower_orb_r[j] + 3.0, Color(tc, 0.35))
		_dot(ci, world.tower_orbs[j], world.tower_orb_r[j], tc)
		if _darkfield:  # overhaul: glossy beads like the cell's own orbs
			var tr := world.tower_orb_r[j]
			_dot(ci, world.tower_orbs[j] + Vector2(0.18, 0.22) * tr, tr * 0.72, Color(tc.darkened(0.25), 0.5))
			_dot(ci, world.tower_orbs[j] + Vector2(-0.32, -0.36) * tr, tr * 0.3, Color(1, 1, 1, 0.8))
	var orbs := PackedVector2Array() if player_popped else world.orbit_points  # nothing circles a burst cell
	var oc: Color = _wcolor("orbit", pal.orbit)
	var orbit_evo := _evo("orbit")
	var orb_tex := CosmeticArt.tex(_orb_shape) if _orb_shape != "disc" else null
	var ofx: Dictionary = _wfx.get("orbit", {})
	if not ofx.is_empty() and orbs.size() > 0:  # R5: a faint glowing track the orbs ride
		var orad := orbs[0].distance_to(world.p_pos)
		var ow := world.orbit_size * float(ofx.get("track_w", 1.2)) * (1.5 if orbit_evo else 1.0)
		Strokes.arc(ci, world.p_pos, orad, 0, TAU, 48, Color(oc, float(ofx.get("track_alpha", 0.1)) * (1.6 if orbit_evo else 1.0)), ow)
	var antibody := _darkfield and orb_tex == null and _ab_tex != null  # the default look: real Y antibodies
	if antibody:  # all the glows and trails first, then every Y: two batches, not two per orb
		for p in orbs:
			var out: Vector2 = p - world.p_pos
			for k in [3, 2, 1]:  # a short trail behind the way it flies
				_dot(ci, world.p_pos + out.rotated(-0.17 * k), world.orbit_size * (1.0 - 0.18 * k), Color(oc, 0.26 - 0.06 * k))
			_dot(ci, p, world.orbit_size * 1.6, Color(oc, 0.16 if orbit_evo else 0.14))
		var sz := world.orbit_size * (3.9 if orbit_evo else 3.4)
		for k in orbs.size():
			var p: Vector2 = orbs[k]
			var out: Vector2 = p - world.p_pos
			ci.draw_set_transform(p, out.angle() + PI / 2.0 + sin(_view_t * 9.0 + k * 2.1) * 0.18, Vector2.ONE)
			ci.draw_texture_rect(_ab_tex, Rect2(-sz / 2.0, -sz / 2.0, sz, sz), false, oc.lightened(0.15))
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if orbit_evo:  # Immune Wall: white cores
			for p in orbs:
				_dot(ci, p, world.orbit_size * 0.4, Color(1, 1, 1, 0.9))
	for p in ([] if antibody else Array(orbs)):
		if not ofx.is_empty() and not orbit_evo:
			_dot(ci, p, world.orbit_size * float(ofx.get("halo", 1.9)), Color(oc, float(ofx.get("halo_alpha", 0.16))))
		if orbit_evo:  # evolved: a wide soft halo and a white core
			_dot(ci, p, world.orbit_size + 12.0, Color(oc, 0.3))  # W8: same texture as the orb's own discs, so they batch (was a second texture per orb)
		_dot(ci, p, world.orbit_size + 3.0, Color(oc, 0.35))
		if orb_tex != null:  # weapon style shape
			var os := world.orbit_size * 1.5
			ci.draw_texture_rect(orb_tex, Rect2(p - Vector2(os, os), Vector2(os, os) * 2.0), false, oc)
		else:
			_dot(ci, p, world.orbit_size, oc)
			if _darkfield and not orbit_evo:  # overhaul: a glossy bead (shade + glint), like the germs
				_dot(ci, p + Vector2(0.18, 0.22) * world.orbit_size, world.orbit_size * 0.72, Color(oc.darkened(0.25), 0.5))
				_dot(ci, p + Vector2(-0.32, -0.36) * world.orbit_size, world.orbit_size * 0.3, Color(1, 1, 1, 0.8))
		if orbit_evo:
			_dot(ci, p, world.orbit_size * 0.45, Color(1, 1, 1, 0.85))
	Prof.add("view.top_loop", tp)
	tp = Prof.t()
	_draw_rift(ci, now)
	_draw_beam(ci, now)
	_draw_threats(ci)
	if not world.hz_kind.is_empty() or world.boss_sig == 1 or world.boss_sig == 3 or world.boss_arrive_t > 0.0:
		_draw_hazard_tells(ci, now)
	_draw_dying(ci)
	if player_popped:
		_draw_death_wash(ci)
	else:
		_draw_clone(ci)
		_draw_decoy(ci)
	if not world.army.is_empty():
		_draw_army(ci)
	_draw_player(ci)
	if world.items != null and (world.items.coin == RunItems.COIN_FLIP or not _coin_show.is_empty()):
		ItemArt.draw_coin(ci, world.items, world.p_pos, _coin_show)
	Prof.add("view.player_threats", tp)
	tp = Prof.t()
	_draw_claim_wave(ci)
	for f in fx:
		var k: float = f.t / f.life
		match f.kind:
			"chunk", "coin", "shard", "eye", "ribbon":
				_draw_burst_piece(ci, f, k)
			"ring":
				var c: Color = f.get("color", pal.nova)
				# The faint fill is only for small rings: a big one (Fever
				# Spike, vacuum, bomb) covers the screen and costs phones a lot
				# of fill rate, which showed up as frame-time spikes.
				var out := 1.0 - (1.0 - k) * (1.0 - k)  # a wave: fast out, then easing
				Shockwave.draw(ci, f.pos, f.r * (0.35 + 0.65 * out), Color(c, 0.95 * (1.0 - k) * float(f.get("a", 1.0))), float(f.get("w", 5.0)) * 1.4, f.r < 160.0)
			"zap":  # S4 Neural Storm: a lingering, crackling, jagged bolt
				var zt: float = f.t - float(f.delay)
				if zt < 0.0:
					continue
				var nc: Dictionary = _wfx.get("neural", {})
				var shape := int(zt / float(nc.get("reshape_s", 0.045)))
				if shape != int(f.shape):  # a new crackle: reshape and pick this frame's flicker
					f.shape = shape
					var jp := _jag_path(f.points, nc)
					f.jag = jp[0]
					f.twigs = jp[1]
					f.flick = 1.0 - randf() * float(nc.get("flicker", 0.35))
				var zk: float = zt / maxf(float(f.life) - float(f.delay), 0.01)
				var za: float = (1.0 - zk * zk) * float(f.flick)
				var zc: Color = f.color
				var zcore := GameData.color(str(nc.get("core", "#ffffff")))
				var jagp: PackedVector2Array = f.jag
				if q_glow:  # W1 auto quality: the lowest tier drops the faint wide under-glow
					Strokes.polyline(ci, jagp, Color(zc, float(nc.get("glow_a", 0.28)) * za), float(nc.get("glow_w", 18.0)))
				Strokes.polyline(ci, jagp, Color(zc, za), float(nc.get("body_w", 5.0)))  # wide: stays one joined line
				var fs := float(nc.get("flash_s", 0.0))
				if zt < fs:  # the first instant of the strike: a thick white-hot flash
					Strokes.polyline(ci, jagp, Color(1, 1, 1, 1.0 - zt / fs), float(nc.get("body_w", 5.0)) * float(nc.get("flash_w", 1.6)))
				_bolt_path(2, jagp, float(nc.get("core_w", 2.2)), Color(zcore, za))
				var tw: PackedVector2Array = f.twigs
				var twc := Color(zc.lightened(0.3), 0.8 * za)
				for j in range(0, tw.size() - 1, 2):
					_bolt_seg(3, tw[j], tw[j + 1], 2.0, twc)
			"heat":  # S3 Fever Spike front: haze band, hot front, white-hot edge, trailing echo
				var hr: float = f.r * (0.25 + 0.75 * (1.0 - pow(1.0 - k, 3.0)))
				var hw: float = f.w
				var hc: Color = f.color
				var fade := 1.0 - k
				Shockwave.draw(ci, f.pos, hr + hw * 0.5, Color(hc, 0.95 * (1.0 - k * k)), hw * (2.2 if q_glow else 1.2))
				Shockwave.draw(ci, f.pos, hr + hw * 0.5, Color(f.core, 0.8 * fade), maxf(2.0, hw * 0.3))
			"chain":
				var pts: PackedVector2Array = f.points
				var c: Color = f.get("color", pal.chain)
				var fade := 1.0 - k
				var glow_w := 0.0  # 0 = no under-glow
				var glow_a := 0.0
				var body_w := 4.0
				var core_w := 0.0
				if not _wfx.is_empty() and _wfx.has("chain"):  # R5: every arc glows, evolved ones are thicker
					var cw := float(_wfx.chain.get("evo_width" if f.get("evo", false) else "width", 1.0))
					glow_w = 14.0 * cw
					glow_a = 0.22
					body_w = 4.5 * cw
					core_w = 1.8 * cw
				elif f.get("evo", false):  # evolved: wide glow + white-hot core
					glow_w = 12.0
					glow_a = 0.3
					body_w = 5.0
					core_w = 2.0
				if not q_glow:  # W1 auto quality: the lowest tier drops the faint wide under-glow
					glow_w = 0.0
				var path := PackedVector2Array([pts[0]]) if not pts.is_empty() else PackedVector2Array()
				for j in pts.size() - 1:
					var a := pts[j]
					var b := pts[j + 1]
					var mid := (a + b) / 2.0 + (b - a).orthogonal().normalized() * randf_range(-14, 14)
					path.append(mid)
					path.append(b)
					var bcol := Color(c, fade)
					_bolt_seg(0, a, mid, body_w, bcol)
					_bolt_seg(0, mid, b, body_w, bcol)
					if core_w > 0.0:
						var wc := Color(1, 1, 1, fade)
						_bolt_seg(1, a, mid, core_w, wc)
						_bolt_seg(1, mid, b, core_w, wc)
				if glow_w > 0.0 and path.size() > 1:  # the wide glow stays one joined line (separate segments showed as blocks)
					Strokes.polyline(ci, path, Color(c, glow_a * fade), glow_w)
			"lance":
				var lp: PackedVector2Array = f.points
				var lc: Color = f.color
				if q_glow:  # W1 auto quality: the lowest tier drops the faint wide under-glow
					Strokes.polyline(ci, lp, Color(lc, 0.3 * (1.0 - k)), float(f.width) * 2.2)
				Strokes.polyline(ci, lp, Color(lc, 1.0 - k), float(f.width) * 0.6)
				Strokes.polyline(ci, lp, Color(1, 1, 1, 1.0 - k), 4.0)
			"beamfx":
				var bw: float = f.width * (1.0 - 0.7 * k)
				var a2 := 1.0 - k
				var end: Vector2 = f.pos + f.dir * f.len
				if q_glow:  # W1 auto quality: the lowest tier drops the faint wide under-glow
					ci.draw_line(f.pos, end, Color(f.color, 0.3 * a2), bw * 2.2)
				ci.draw_line(f.pos, end, Color(f.color, 0.9 * a2), bw)
				ci.draw_line(f.pos, end, Color(1, 1, 1, 0.9 * a2), maxf(2.0, bw * 0.3))
			"lash":  # a crescent blade: thick in the middle, thin at the tips
				var full: bool = f.arc >= 360.0
				var half := PI if full else deg_to_rad(f.arc) * 0.5
				var a0: float = f.dir.angle() - half
				var sweep := minf(1.0, k / 0.3)  # the blade crosses in the first 30%, then fades
				var span := 2.0 * half * sweep
				var fade := 1.0 - maxf(0.0, (k - 0.3) / 0.7)
				var lr: float = f.r * (0.8 + 0.2 * k)
				var thick: float = (34.0 if f.evo else 26.0) * (1.0 - 0.4 * k)
				var from := a0 + 2.0 * half - span if f.flip else a0
				var n := 24 if full else 14
				var outer := PackedVector2Array()
				var inner := PackedVector2Array()
				for q in n + 1:
					var t := float(q) / n
					var ang := from + span * t
					var dv := Vector2(cos(ang), sin(ang))
					outer.append(f.pos + dv * lr)
					inner.append(f.pos + dv * (lr - thick * (sin(PI * t) if not full else 1.0)))
				var poly := outer.duplicate()
				inner.reverse()
				poly.append_array(inner)
				if span > 0.05:
					ci.draw_colored_polygon(poly, Color(f.color.lightened(0.3), (0.6 if f.evo else 0.75) * fade))
					Strokes.polyline(ci, outer, Color(1, 1, 1, 0.9 * fade), 3.0)
			"tag":  # crazygamesv2 V2: claim +N% (fixed font size; rises and fades)
				var tp2: Vector2 = f.pos + Vector2(0, -50.0 * k)
				var a := 1.0 - maxf(0.0, (k - 0.6) / 0.4)
				var sz := int(f.size)
				var tw2 := maxf(200.0, sz * maxf(7.0, f.text.length() * 0.75))  # wide enough for the whole text
				ci.draw_string_outline(font, tp2 + Vector2(-tw2 / 2.0, 0), f.text, HORIZONTAL_ALIGNMENT_CENTER, tw2, _fs(sz), 8, Color(0, 0, 0, 0.7 * a))
				ci.draw_string(font, tp2 + Vector2(-tw2 / 2.0, 0), f.text, HORIZONTAL_ALIGNMENT_CENTER, tw2, _fs(sz), Color(f.color.lightened(0.4), a))
			"num":
				if digits == null or not digits.baked:
					var pos: Vector2 = f.pos + Vector2(0, -40.0 * k)
					ci.draw_string(font, pos + Vector2(-20, 0), f.text, HORIZONTAL_ALIGNMENT_CENTER, 40, _fs(22), Color(1, 1, 1, 1.0 - k * k))
	_flush_bolts(ci)
	# Damage numbers last, from the baked digit texture: one batch, no text
	# layout per frame (same look: rise 40 px and fade).
	if digits != null and digits.baked:
		var gold: Color = pal.ui_accent
		var pop := float(juice.get("num_pop", 0.0))
		var big_k := float(juice.get("num_big_scale", 0.0))
		var kill_k := float(juice.get("num_kill_scale", 0.0))
		var crit_k := float(juice.get("num_crit_scale", 0.0))
		var base_px := float(juice.get("num_base_px", 26.0))
		var small_k := float(juice.get("num_small_scale", 1.0))
		var huge_k := float(juice.get("num_huge_scale", 2.1))
		var small_a := float(juice.get("num_small_alpha", 1.0))  # ordinary chip hits sit back a little
		var shown: Array = []  # [number, height, colour], oldest first
		for f in fx:
			if f.kind == "num":
				var k: float = f.t / f.life
				var big := clampf(float(f.frac), 0.0, 1.0)
				# Springy pop: starts big, squashes a little below size, settles.
				var x: float = f.t / 0.22
				var punch := pop * exp(-5.0 * x) * cos(9.0 * x)
				if _num_strength:
					var p := num_power(float(f.value), _num_ref, f.crit or f.get("gold", false), f.get("boss", false))
					var ph := base_px * lerpf(small_k, huge_k, p) * (1.0 + punch * (0.4 + 0.6 * p))
					ph *= 1.0 - 0.6 * maxf(0.0, (k - 0.75) / 0.25)
					var pc := gold if f.crit or f.get("gold", false) else num_power_color(p, f.killed)
					if f.has("army"):
						ph *= 0.75
						pc = _army_col
					pc.a = (1.0 - maxf(0.0, (k - 0.75) / 0.25)) * lerpf(small_a, 1.0, minf(p * 3.0, 1.0))
					shown.append([f, ph, pc, p])
					continue
				var h := base_px * (1.0 + big_k * big) * (1.0 + punch)
				if f.killed:
					h *= 1.0 + kill_k
				h *= 1.0 - 0.6 * maxf(0.0, (k - 0.75) / 0.25)  # shrink away at the end
				if big < 0.2 and not f.killed and not f.crit and not f.get("boss", false):
					h *= float(juice.get("num_small_scale", 1.0))  # chip hits: smaller, never fainter
				var col := _num_color(big, f.killed)
				if f.crit:  # Lab crit: a big gold number
					h *= 1.0 + crit_k
					col = gold
				elif f.get("gold", false):
					col = gold
				col.a = 1.0 - maxf(0.0, (k - 0.75) / 0.25)
				if big < 0.2 and not f.killed and not f.crit and not f.get("boss", false):
					col.a *= small_a
				shown.append([f, h, col])
		_space_numbers(shown)
		if _num_strength:  # the strongest on top
			shown.sort_custom(func(a: Array, b: Array) -> bool: return a[3] < b[3])
		for e in shown:
			var f: Dictionary = e[0]
			digits.draw_number(ci, int(f.value), f.pos - Vector2(0, f.get("lift", 0.0)), e[1], e[2])
	Prof.add("view.fx_draw", tp)
	var bi := world.boss_index
	if bi >= 0 and bi < world.e_pos.size() and not _darkfield:  # (the overhaul shows her health on the HUD only)
		var p := world.e_pos[bi]
		var r := world.enemy_radius(bi)
		var f := world.e_hp[bi] / world.e_maxhp[bi]
		ci.draw_rect(Rect2(p + Vector2(-r, -r - 18), Vector2(r * 2, 8)), Color(0, 0, 0, 0.5))
		ci.draw_rect(Rect2(p + Vector2(-r, -r - 18), Vector2(r * 2 * f, 8)), pal.hp_bar)


## Smoothed pose for the player cell: the nucleus swings toward where you
## steer instead of snapping, the body stretches along the movement (more
## in a dash), breathes when idle, and squishes when hurt. Visual only.
func _update_cell_pose(delta: float) -> void:
	_cell_t += delta
	var target := world.p_facing.angle()
	var turn := float(juice.get("turn_rate", 14.0)) * delta
	_face = rotate_toward(_face, target, turn)
	_head = _head.lerp(world.p_facing.normalized(), 1.0 - exp(-float(juice.get("head_rate", 11.0)) * delta))
	var spd := float(bal.player.speed)
	var v := world.p_vel
	var stretch := 0.0
	if world.p_dash_t > 0.0:
		stretch = float(juice.get("dash_stretch", 0.3))
		_move_ang = world.p_dash_dir.angle()
	elif v.length_squared() > 1.0:
		stretch = float(juice.get("cell_squash", 0.1)) * clampf(v.length() / spd, 0.0, 1.0)
		_move_ang = rotate_toward(_move_ang, v.angle(), turn)
	_squash = lerpf(_squash, stretch, 1.0 - exp(-14.0 * delta))
	_hurt_squish = maxf(0.0, _hurt_squish - delta * 5.0)
	_swell = maxf(0.0, _swell - delta * 0.22)  # digesting
	_chomp = maxf(0.0, _chomp - delta)


# ------------------------------------------------------------------ items

func _tick_items(delta: float) -> void:
	var it := world.items
	_hold_k = move_toward(_hold_k, 1.0 if it.riding() else 0.0, delta * (5.0 if it.riding() else 1.6))
	_gum_sq = lerpf(_gum_sq, 0.0, 1.0 - exp(-9.0 * delta))
	if not _coin_show.is_empty():
		_coin_show.t = float(_coin_show.t) + delta
		if _coin_show.t >= 1.0:
			_coin_show = {}
	if it.riding() and world.state == "playing":  # foam left hanging where you were
		for k in 2:
			var back := -it.ride_dir.rotated(randf_range(-0.5, 0.5))
			_add_fx({"kind": "dot", "pos": world.p_pos + back * 90.0, "vel": back * randf_range(60, 260), "drag": 4.0, "color": Color(ItemArt.FOAM, 0.75), "r": randf_range(7.0, 15.0), "life": randf_range(0.35, 0.7)}, _fx_cap() + 30)


## Behind you: the gumball, and the ring where the coin's elite comes down.
func _draw_items_back(ci: CanvasItem, now: float) -> void:
	var it := world.items
	if it.ball > 0:
		var rows := _detail_row0
		ItemArt.draw_ball(ci, it, _disc_tex, _enemies.tex if rows > 0 else null, ENEMY_DIRS, rows, enemy_colors, _blob_scale * _germ_scale * 0.92, _gum_sq * sin(now * 38.0), now)
	if it.coin == RunItems.COIN_LAND:
		var k := clampf(it.coin_t / float(it.defs.coin.land_s), 0.0, 1.0)
		var rr := float(it.defs.coin.land_r)
		_dot(ci, it.coin_at, rr * k, Color(1.0, 0.2, 0.25, 0.22))
		Shockwave.draw(ci, it.coin_at, rr, Color(1.0, 0.3, 0.3, 0.9), 8.0)
		ItemArt.draw(ci, "tails", it.coin_at + Vector2(0, -420.0 * (1.0 - k * k)), 120.0, Color(1, 1, 1, 0.9))


func _burst(at: Vector2, n: int, c: Color, speed: float, size: float, cap: int, life: float = 0.5) -> void:
	for k in n:
		var a := TAU * k / n + randf() * 0.6
		_add_fx({"kind": "dot", "pos": at, "vel": Vector2.from_angle(a) * randf_range(0.35, 1.0) * speed, "drag": 3.0, "color": c if k % 4 > 0 else c.lerp(Color.WHITE, 0.6), "r": randf_range(0.5, 1.0) * size, "life": life * randf_range(0.7, 1.2)}, cap)


func _item_event(ev: Dictionary, max_fx: int) -> void:
	var at: Vector2 = ev.get("pos", world.p_pos)
	var pink := ItemArt.PINK
	match str(ev.type):
		"item_use":
			add_zoom_punch(0.03)
			if ev.id == "soda":
				_burst(at, 22, ItemArt.FOAM, 420.0, 13.0, max_fx + 30)
				add_shake(6.0)
		"gum_land":
			_gum_sq = 0.35
			_add_fx({"kind": "ring", "pos": at, "r": float(ev.radius) * 2.4, "life": 0.3, "color": pink, "w": 8.0, "a": 0.8}, max_fx + 6)
			_burst(at, 10, pink, 260.0, 7.0, max_fx + 16)
			add_shake(5.0)
		"gum_stick":
			_gum_sq = maxf(_gum_sq, 0.07)
			_burst(at, 3, pink, 150.0, 5.0, max_fx, 0.3)
		"gum_kick":
			_gum_sq = 0.4
			_add_fx({"kind": "ring", "pos": at, "r": 120.0, "life": 0.25, "color": Color.WHITE, "w": 9.0, "a": 0.9}, max_fx + 6)
			_burst(at, 12, pink, 380.0, 8.0, max_fx + 20)
			add_shake(7.0)
			add_zoom_punch(0.04)
		"gum_bounce":
			_gum_sq = 0.3
			_burst(at, 8, pink, 260.0, 8.0, max_fx + 10)
			add_shake(4.0)
		"gum_pop":
			var n := int(ev.n)
			_add_fx({"kind": "ring", "pos": at, "r": float(ev.radius), "life": 0.4, "color": pink, "w": 14.0, "a": 0.95}, max_fx + 6)
			_add_fx({"kind": "ring", "pos": at, "r": float(ev.radius) * 0.7, "life": 0.28, "color": Color.WHITE, "w": 9.0, "a": 0.8}, max_fx + 6)
			_burst(at, 34, pink, 620.0, 17.0, max_fx + 60, 0.7)
			_add_splat(at, float(ev.r) * 2.6, pink)
			for s in ev.stuck:
				_add_ghost(at + Vector2.from_angle(float(s.a) + world.items.ball_spin) * float(s.d) * 1.25, int(s.type), float(s.rad))
			add_shake(8.0 + minf(n * 0.3, 8.0))
			add_zoom_punch(0.06)
		"soda_bounce":
			_add_fx({"kind": "ring", "pos": at, "r": float(ev.radius), "life": 0.28, "color": Color("#8fdcff"), "w": 9.0, "a": 0.85}, max_fx + 6)
			_burst(at, 14, ItemArt.FOAM, 420.0, 13.0, max_fx + 30)
			add_shake(7.0)
		"soda_end":
			_add_fx({"kind": "ring", "pos": at, "r": float(ev.radius), "life": 0.35, "color": Color("#8fdcff"), "w": 12.0, "a": 0.9}, max_fx + 6)
			_burst(at, 26, ItemArt.FOAM, 480.0, 15.0, max_fx + 40, 0.7)
			add_shake(8.0)
		"coin_heads":
			_coin_show = {"heads": true, "t": 0.0}
			_add_fx({"kind": "ring", "pos": at, "r": 620.0, "life": 0.5, "color": GOLD, "w": 16.0, "a": 0.95}, max_fx + 6)
			_add_fx({"kind": "ring", "pos": at, "r": 420.0, "life": 0.4, "color": Color.WHITE, "w": 9.0, "a": 0.7}, max_fx + 6)
			_burst(at, 24, GOLD, 520.0, 9.0, max_fx + 40, 0.6)
			add_zoom_punch(0.06)
		"coin_tails":
			_coin_show = {"heads": false, "t": 0.0}
			glance(at)
			add_shake(5.0)
		"coin_elite":
			_add_fx({"kind": "ring", "pos": at, "r": float(ev.radius) * 1.3, "life": 0.35, "color": Color("#ff5a50"), "w": 12.0, "a": 0.95}, max_fx + 6)
			_burst(at, 18, Color("#ff8a5a"), 420.0, 10.0, max_fx + 30)
			add_shake(11.0)


func _draw_player(ci: CanvasItem) -> void:
	if world.p_down > 0.0 or player_popped:
		return  # reforming at the nucleus / burst at death
	var p := world.p_pos
	var r := world.p_radius * _player_scale * (1.0 + _swell)  # drawn bigger than the hit circle in the overhaul (visual only); fuller after a gulp
	var body: Color = CosmeticArt.body_color(_skin, pal.player, _cell_t)
	if _hurt_t > 0.0 and fmod(_hurt_t, 0.12) < 0.06:
		body = pal.player_hurt
	if world.ability == "cloak" and world.ab_t > 0.0:
		body = Color(body, 0.3 + 0.08 * sin(_cell_t * 9.0))  # Lab ability: Cloak
	var breathe := float(juice.get("cell_breathe", 0.03)) * float(_skin.get("breathe", 1.0)) * sin(_cell_t * 2.4) * (1.0 - clampf(_squash * 8.0, 0.0, 1.0))
	var squish := 0.18 * _hurt_squish
	var sx := 1.0 + _squash + breathe - squish
	var sy := 1.0 - _squash * 0.6 + breathe * 0.5 + squish * 0.6
	# Cilia: short hairs around the membrane that wave faster with speed.
	var speed_k := clampf(world.p_vel.length() / float(bal.player.speed), 0.0, 1.0)
	if world.items != null and world.items.riding():
		ItemArt.draw_can(ci, world.items, p, r, _disc_tex, _view_t)
	CosmeticArt.draw_glow(ci, _glow_tex, p, r, _skin, _cell_t)
	_draw_weapon_auras_back(ci, p, r)
	if not _player_eyes:
		CosmeticArt.draw_glitch(ci, _cell_tex, p, r / ShapeTextures.CELL_BODY, _skin, _cell_t)
	ci.draw_set_transform(p, _move_ang, Vector2(sx, sy))
	if not _player_eyes:
		CosmeticArt.draw_cilia(ci, r, _skin, body, _cell_t, speed_k, int(juice.get("cilia", 12)))
	if world.perfect_t > 0.0:  # Perfect Dodge buff: a gold halo while it lasts
		var pr := r * (1.7 + 0.12 * sin(_cell_t * 12.0))
		ci.draw_texture_rect(_disc_tex, Rect2(-pr, -pr, pr * 2.0, pr * 2.0), false, Color(pal.ui_accent, 0.22 + 0.1 * minf(world.perfect_t, 1.0)))
	if world.overdrive_t > 0.0:  # Overdrive: a bright cyan core glow
		var orr := r * (2.0 + 0.2 * sin(_cell_t * 30.0))
		ci.draw_texture_rect(_disc_tex, Rect2(-orr, -orr, orr * 2.0, orr * 2.0), false, Color("#7af0ff", 0.35))
	if world.outbreak_t > 0.0:
		# Frenzy aura: a pulsing glow behind the cell.
		var gr := r * (1.9 + 0.15 * sin(_cell_t * 14.0))
		ci.draw_texture_rect(_disc_tex, Rect2(-gr, -gr, gr * 2.0, gr * 2.0), false, Color(pal.outbreak, 0.35))
	var q := r / ShapeTextures.CELL_BODY
	# Late in a run germs, orbs and rays bury the cell: a dark-and-white rim finds it.
	var busy := maxf(clampf((world.enemy_count() - 50) / 60.0, 0.0, 1.0), 0.6 if not world.evolved.is_empty() else 0.0)
	var nc := Vector2.from_angle(_face) * r * 0.28 + CosmeticArt.nucleus_jitter(_skin, _cell_t, r)
	var nr := r * 0.44
	if _player_eyes:  # overhaul: your shape in your colour
		var moving := world.p_vel.length_squared() > 1.0
		var pose := {"head": _head, "ang": _face, "move_ang": _move_ang,
			"look": world.p_vel.normalized() if moving else _head, "speed": speed_k,
			"chomp": _chomp / CHOMP_S, "t": _cell_t, "scale": Vector2(sx, sy), "rim": busy,
			"tint": pal.player_hurt if body == pal.player_hurt else Color(1, 1, 1, body.a / CosmeticArt.body_color(_skin, pal.player, _cell_t).a)}
		HeroArt.draw(ci, p, r, _shape, _skin, pose)
		var at: Array = HeroArt.nucleus(_shape, pose, r)
		nc = at[0]
		nr = at[1]
		ci.draw_set_transform(p, _move_ang, Vector2(sx, sy))
	else:
		ci.draw_texture_rect(_cell_tex, Rect2(-q, -q, q * 2.0, q * 2.0), false, body)
		CosmeticArt.draw_pattern(ci, _disc_tex, r, _skin, _cell_t)
	if float(world.stats.get("shield", 0.0)) > 0.0 and world.shield_cd <= 0.0:
		Shockwave.draw(ci, Vector2.ZERO, r * 1.55, Color("#7cc6ff", 0.75 + 0.2 * sin(_cell_t * 3.0)), r * 0.1, true)  # Lab: Biofilm is up
	if world.slip_t > 0.0:
		Shockwave.draw(ci, Vector2.ZERO, r * 1.4, Color(IconArt.COLORS.dash, 0.7), 4.0)  # Lab: Slipstream
	if not _player_eyes:  # the classic look's nucleus leads the turn, with a small highlight
		ci.draw_set_transform(p, 0.0, Vector2(sx * 0.5 + 0.5, sy * 0.5 + 0.5))
		ci.draw_texture_rect(_disc_tex, Rect2(nc - Vector2(nr, nr), Vector2(nr, nr) * 2.0), false, CosmeticArt.nucleus_color(_skin, pal.player_nucleus))
		var hl := nc + Vector2(-0.35, -0.35) * nr
		ci.draw_texture_rect(_disc_tex, Rect2(hl - Vector2(nr, nr) * 0.3, Vector2(nr, nr) * 0.6), false, Color(1, 1, 1, 0.55))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_weapon_auras_front(ci, p, r, nc, nr)
	if busy > 0.0 and not _player_eyes:
		Strokes.arc(ci, p, r * 1.22, 0, TAU, 32, Color(0.02, 0.02, 0.08, 0.45 * busy), 8.0)
		Strokes.arc(ci, p, r * 1.22, 0, TAU, 32, Color(1, 1, 1, 0.55 * busy), 3.0)
	if world.p_hp < world.p_max_hp:
		var hf := world.p_hp / world.p_max_hp
		var low := _num_strength and hf < float(juice.get("lowhp_frac", 0.3))  # nearly dead: a big bar right under your cell, blinking
		var w := 84.0 if low else 48.0
		var bh := 11.0 if low else 6.0
		var pos := p + Vector2(-w / 2.0, r + 10.0)
		if low:
			ci.draw_rect(Rect2(pos - Vector2(3, 3), Vector2(w + 6.0, bh + 6.0)), Color.WHITE if fmod(_view_t, 0.5) < 0.25 else Color("#7a0f22"))
		ci.draw_rect(Rect2(pos, Vector2(w, bh)), Color(0, 0, 0, 0.9 if low else 0.55))
		ci.draw_rect(Rect2(pos, Vector2(w * hf, bh)), Color("#ff2e4d") if low else Color(pal.hp_bar))


## A filled circle as one textured quad (perf: draw_circle builds a polygon
## every call). The 256 px disc for big ones keeps their edge crisp.
## A disc, or the weapon style's shape for that weapon (WD D3; drawn a bit
## bigger so the shape reads).
func _shape_dot(ci: CanvasItem, weapon: String, c: Vector2, r: float, col: Color) -> void:
	var sh := CosmeticArt.weapon_shape(_wstyle, weapon)
	if sh == "disc":
		_dot(ci, c, r, col)
		return
	var h := r * 1.45
	ci.draw_texture_rect(CosmeticArt.tex(sh), Rect2(c.x - h, c.y - h, h * 2.0, h * 2.0), false, col)


## A Borer under the floor: a moving mound with ripples running out of it;
## before it bursts up, a red ring fills where it will.
func _draw_borer(ci: CanvasItem, i: int, p: Vector2, r: float) -> void:
	if world.e_team[i] != World.TEAM_HIDDEN:
		return
	var d: Dictionary = world.enemy_defs[world.e_type[i]]
	var c: Color = enemy_colors[world.e_type[i]]
	if world.e_phase[i] == World.BORE_WARN:
		var k := clampf(1.0 - world.e_timer[i] / float(d.warn_s), 0.0, 1.0)
		var at := world.e_dir[i]
		var red: Color = pal.player_hurt
		_dot(ci, at, float(d.burst_r) * k, Color(red, 0.3))
		Shockwave.draw(ci, at, float(d.burst_r), Color(red, 0.75 + 0.25 * sin(_view_t * 24.0)), 7.0, true)
		p += Vector2(sin(_view_t * 61.0), cos(_view_t * 53.0)) * 3.0 * k
	for n in 2:
		var ph := fmod(_view_t * 1.5 + n * 0.5 + float(world.e_uid[i]) * 0.37, 1.0)
		Strokes.arc(ci, p, r * (0.9 + 1.7 * ph), 0, TAU, 24, Color(c.lightened(0.35), 0.75 * (1.0 - ph)), 4.0)
	_dot(ci, p + Vector2(0, 4), r * 1.15, Color(0, 0, 0, 0.35))
	_dot(ci, p, r * 0.95, Color(c.darkened(0.35), 0.95))
	_dot(ci, p + Vector2(-0.25, -0.3) * r, r * 0.42, Color(c.lightened(0.2), 0.9))


## A Mimic in disguise: a pickup, except that its glow is purple, it blinks
## now and then, and it hops.
func _draw_disguise(ci: CanvasItem, i: int, p: Vector2) -> void:
	if _pickup_tex == null:
		return
	var kind: String = World.PICKUP_KINDS[world.mimic_kind(i)]
	var cell: int = {"heal": 0, "bomb": 1, "vacuum": 2}[kind]
	var hop := world.e_timer[i] < 0.0 and p.distance_to(world.p_pos) > float(world.enemy_defs[world.e_type[i]].wake_r) * 1.6
	var q := p + Vector2(0, -12.0 if hop else -4.0 * sin(_view_t * 5.0 + i))
	var w := 58.0
	_dot(ci, q, 36.0, Color(enemy_colors[world.e_type[i]], 0.34 + 0.1 * sin(_view_t * 3.0)))
	_dot(ci, p + Vector2(0, 22), 17.0, Color(0, 0, 0, 0.28))
	ci.draw_texture_rect_region(_pickup_tex, Rect2(q - Vector2(w, w) / 2.0, Vector2(w, w)), Rect2(cell * 128, 0, 128, 128))
	if fmod(_view_t + float(world.e_uid[i]) * 0.7, 2.6) < 0.5:  # two eyes open for a moment
		var look := (world.p_pos - p).normalized() * 2.2
		for side: float in [-1.0, 1.0]:
			_dot(ci, q + Vector2(side * 8.0, -3.0), 6.5, Color.WHITE)
			_dot(ci, q + Vector2(side * 8.0, -3.0) + look, 3.4, Color(0.05, 0.02, 0.08))


func _dot(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	if r <= 0.0:
		return
	ci.draw_texture_rect(ShapeTextures.disc_shared(128 if r < 48.0 else 256), Rect2(c.x - r, c.y - r, r * 2.0, r * 2.0), false, col)


## Symptoms in the dish: Fever = a hot pulsing aura on you (the germs turn
## orange in _fill_enemies); Swarm Burst = a red ring where the germs will
## pour in; Nutrient Bloom = a green ring blooming outward; Antibiotics = the
## beam (a faint outline while announced).
func _draw_beam(ci: CanvasItem, now: float) -> void:
	if world.sym_state == 0:
		return
	var p0 := world.p_pos
	match world.sym_id:
		"fever":
			var fr := world.p_radius * (2.4 + 0.3 * sin(now * 10.0))
			var fa := 0.18 if world.sym_state == 1 else 0.32
			_dot(ci, p0, fr, Color("#ff7a3d", fa * (0.7 + 0.3 * sin(now * 6.0))))
			return
		"burst":
			var dist := 420.0
			for e in world.bal.symptoms.events:
				if str(e.id) == "burst":
					dist = float(e.get("dist", 420.0))
			Strokes.arc(ci, p0, dist, 0, TAU, 64, Color("#ff5a7a", 0.35 + 0.3 * sin(now * 12.0)), 6.0)
			return
		"bloom":
			var k := fmod(now * 0.8, 1.0)
			Strokes.arc(ci, p0, 80.0 + 360.0 * k, 0, TAU, 64, Color("#7cff9b", 0.6 * (1.0 - k)), 5.0)
			return
	if world.sym_id != "antibiotics":
		return
	var along := world.beam_dir.orthogonal()
	var half := world.beam_w / 2.0
	var p := world.beam_pos
	var col := Color("#9be7ff")
	var a := 0.18 + 0.12 * sin(now * 10.0) if world.sym_state == 1 else 0.32
	var pts := PackedVector2Array([p - along * 1600.0 - world.beam_dir * half, p + along * 1600.0 - world.beam_dir * half,
		p + along * 1600.0 + world.beam_dir * half, p - along * 1600.0 + world.beam_dir * half])
	ci.draw_colored_polygon(pts, Color(col, a * 0.6))
	ci.draw_line(p - along * 1600.0 + world.beam_dir * half, p + along * 1600.0 + world.beam_dir * half, Color(col, 0.9), 4.0)
	ci.draw_line(p - along * 1600.0 - world.beam_dir * half, p + along * 1600.0 - world.beam_dir * half, Color(col, 0.5), 2.0)


## Afterimage decoy (World decoy_pos/decoy_t): a see-through copy of the
## cell where you dashed, with a fuse ring closing in on the burst radius, so
## the lure and the pop read as one thing (it used to be invisible).
func _draw_decoy(ci: CanvasItem) -> void:
	if world.decoy_t <= 0.0:
		return
	var p := world.decoy_pos
	var r := world.p_radius
	var life := maxf(float(bal.player.decoy_s), 0.01)
	var k := clampf(1.0 - world.decoy_t / life, 0.0, 1.0)  # 0 = just left, 1 = bursting
	var body: Color = CosmeticArt.body_color(_skin, pal.player, _cell_t)
	var blink := 0.5 + 0.5 * sin(_cell_t * (10.0 + 30.0 * k))  # blinks faster as it is about to pop
	var q := r / ShapeTextures.CELL_BODY * (1.0 + 0.12 * k)
	ci.draw_texture_rect(_disc_tex, Rect2(p - Vector2(r, r) * 1.8, Vector2(r, r) * 3.6), false, Color(body, 0.12 + 0.1 * blink))
	ci.draw_texture_rect(_cell_tex, Rect2(p - Vector2(q, q), Vector2(q, q) * 2.0), false, Color(body, 0.38 + 0.12 * blink))
	if _player_eyes:  # (critic: a faceless grey disc read as an unknown enemy)
		ci.draw_set_transform(p, 0.0, Vector2.ONE)
		CosmeticArt.draw_eyes(ci, _disc_tex, Vector2.ZERO, Vector2.UP, Vector2.UP, r)
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var br := float(bal.player.decoy_blast_radius)
	Shockwave.draw(ci, p, br, Color(body, 0.22), 5.0)  # where the burst will reach
	Shockwave.draw(ci, p, lerpf(br, r * 1.2, k), Color(pal.ui_accent, 0.45 + 0.45 * k), 8.0 + 4.0 * k)  # the fuse


## Elite and boss telegraphs (state read from World each frame): a Rammer's
## charge lane, a Spiker's windup ring, a Magnet's pull radius, and the
## Mother Cell's slam target filling up.
func _draw_threats(ci: CanvasItem) -> void:
	var t := _cell_t
	var red: Color = pal.player_hurt
	var aff: Dictionary = world.elite_cfg.get("affixes", {})
	var elite := world.e_elite
	var team := world.e_team
	var cmd_r := float(world.cb.get("commander", {}).get("radius", 0.0))
	var cmd_col := GameData.color(str(world.cb.get("commander", {}).get("color", "#ffb347")))
	# Only elites carry affixes and health bars: one cheap pass finds them.
	for i in elite.size():
		if elite[i] != 1 or team[i] != 0:
			continue
		var p := world.e_pos[i]
		var r := world.e_rad[i]
		# Elite health bar (the boss has its own bar and the HUD one).
		var f := clampf(world.e_hp[i] / maxf(world.e_maxhp[i], 1.0), 0.0, 1.0)
		var bw := maxf(r * 2.0, 44.0)
		var at := p + Vector2(-bw / 2.0, -r - 16.0)
		ci.draw_rect(Rect2(at - Vector2(2, 2), Vector2(bw + 4, 10)), Color(0, 0, 0, 0.6))
		ci.draw_rect(Rect2(at, Vector2(bw * f, 6)), elite_color)
		var pd := p.distance_to(world.p_pos)  # critic round 1: big aura rings only when they concern you
		if cmd_r > 0.0 and pd < cmd_r:  # W6 Commander: the aura it rallies germs in
			Shockwave.draw(ci, p, cmd_r, Color(cmd_col, 0.34 + 0.1 * sin(t * 3.0)), cmd_r * 0.06, true)  # a soft zone
		if cmd_r > 0.0 and not (world.items != null and world.items.hunters.has(world.e_uid[i])):  # what that crown is (critic round 4: unexplained circles)
			ci.draw_string_outline(font, at + Vector2(bw / 2.0 - 90.0, -8.0), "COMMANDER", HORIZONTAL_ALIGNMENT_CENTER, 180, _fs(22), 7, Color(0, 0, 0, 0.75))
			ci.draw_string(font, at + Vector2(bw / 2.0 - 90.0, -8.0), "COMMANDER", HORIZONTAL_ALIGNMENT_CENTER, 180, _fs(22), cmd_col)
		if world.affix_id(i) == "burst" or world.affix2_id(i) == "burst":  # Burster: what it is full of squirms at its skin
			var sc := GameData.color(world.enemy_defs[world.enemy_idx.swarm].color)
			for n in 7:
				var a := TAU * n / 7.0 + t * 0.9
				var q := p + Vector2.from_angle(a) * r * (0.92 + 0.13 * sin(t * 6.0 + n * 2.1))
				_dot(ci, q, r * 0.24, Color(0.05, 0.02, 0.08, 0.85))
				_dot(ci, q, r * 0.18, sc)
		if world.rush_phase(i) != World.RUSH_READY:
			_draw_rush(ci, i, p, r, red, t)
		if world.items != null and world.items.hunters.has(world.e_uid[i]):  # the Lucky Coin's mini boss
			var hy := at + Vector2(bw / 2.0 - 90.0, -8.0)
			ci.draw_string_outline(font, hy, "THE HOUSE", HORIZONTAL_ALIGNMENT_CENTER, 180, _fs(24), 7, Color(0, 0, 0, 0.75))
			ci.draw_string(font, hy, "THE HOUSE", HORIZONTAL_ALIGNMENT_CENTER, 180, _fs(24), Color("#ff6a5a"))
		if world.affix2_id(i) == "magnet" and pd < float(aff.magnet.radius):  # W6 Twin affixes: a passive second affix
			_draw_pull(ci, p, float(aff.magnet.radius), t)
		if world.e_affix[i] == World.AFFIX_NONE:
			continue
		match world.affix_id(i):
			"charge":
				if world.e_aphase[i] == 1:
					var c: Dictionary = aff.charge
					var k := 1.0 - world.e_atimer[i] / maxf(float(c.windup_s), 0.01)
					var len := float(c.dash_speed) * float(c.dash_s)
					var end := p + world.e_adir[i] * len
					ci.draw_line(p, end, Color(red, 0.18 + 0.25 * k), r * 1.6)
					ci.draw_line(p, p + world.e_adir[i] * len * k, Color(red, 0.55), 4.0)
			"volley":
				if world.e_aphase[i] == 1:
					var k := 1.0 - world.e_atimer[i] / maxf(float(aff.volley.windup_s), 0.01)
					Shockwave.draw(ci, p, r * (2.3 - 0.9 * k), Color(1.0, 0.85, 0.3, 0.5 + 0.5 * k), 7.0)
			"blink":  # thinning out here, and the ring where it will be
				if world.e_aphase[i] == 1:
					var k := 1.0 - world.e_atimer[i] / maxf(float(aff.blink.windup_s), 0.01)
					var to := world.e_adir[i]
					var hr := float(aff.blink.hit_r)
					var vc := Color("#c77dff")
					_dot(ci, to, hr * k, Color(vc, 0.28))
					Shockwave.draw(ci, to, hr, Color(vc, 0.75 + 0.25 * sin(t * 24.0)), 7.0, true)
					Shockwave.draw(ci, p, r * (2.4 - 1.6 * k), Color(vc, 0.8), 6.0)
			"magnet":
				if pd < float(aff.magnet.radius):  # only while it pulls you (critic round 3)
					_draw_pull(ci, p, float(aff.magnet.radius), t)
	if world.boss_slam == 1:
		var d := world.boss_def
		var k := 1.0 - world.boss_slam_t / maxf(float(d.slam_windup_s), 0.01)
		var sr := float(d.slam_radius)
		_dot(ci, world.boss_slam_at, sr * k, Color(red, 0.22))
		Shockwave.draw(ci, world.boss_slam_at, sr, Color(red, 0.7 + 0.3 * sin(t * 18.0)), sr * 0.07, true)
	for pc in world.pieces:  # the daily: the lane a stampede is about to run down
		if str(pc.def.id) == "stampede" and float(pc.t) < 0.55 * float(pc.def.over_s):
			_draw_lane(ci, pc, red, t)
	var bi := world.boss_index
	if bi >= 0 and bi < world.e_pos.size() and world.boss_def.has("pull_radius") and world.bal.get("stage", -1) == -1:  # (the campaign skips it: too many big rings)
		Strokes.arc(ci, world.e_pos[bi], float(world.boss_def.pull_radius), 0, TAU, 64, Color(red, 0.05 + 0.03 * sin(t * 3.0)), 2.0)


## An elite's dash: the lane it is about to run down (filling up, chevrons
## racing along it), the streak it leaves, and stars while it is out of breath.
func _draw_rush(ci: CanvasItem, i: int, p: Vector2, r: float, red: Color, t: float) -> void:
	var ru: Dictionary = world.rush_of(i)
	var c: Dictionary = ru.cfg
	var dir: Vector2 = ru.dir
	match int(ru.ph):
		World.RUSH_AIM:
			var len := float(c.speed) * float(c.dash_s) + r
			var k := 1.0 - clampf(float(ru.t) / float(ru.wind), 0.0, 1.0)
			ci.draw_line(p + dir * r, p + dir * len, Color(red, 0.2 + 0.22 * k), r * 1.9)
			var sd := dir.orthogonal() * r * 0.55
			for n in 3:
				var f := fmod(n / 3.0 + t * 1.8, 1.0)
				var q := p + dir * (r + (len - r) * f)
				Strokes.polyline(ci, PackedVector2Array([q - dir * 20.0 + sd, q, q - dir * 20.0 - sd]), Color(red.lightened(0.25), 0.85 * (1.0 - f * 0.5)), 7.0)
		World.RUSH_GO:
			ci.draw_line(p, p - dir * r * 3.4, Color(elite_color, 0.22), r * 1.5)
			ci.draw_line(p, p - dir * r * 2.2, Color(elite_color, 0.35), r * 0.9)
		World.RUSH_TIRED:
			for n in 3:
				var a := t * 5.0 + TAU * n / 3.0
				_dot(ci, p + Vector2(cos(a) * r * 0.95, -r * 0.85 + sin(a) * r * 0.28), maxf(6.0, r * 0.17), Color(1.0, 0.95, 0.5))


## A stampede's lane: a red band with chevrons running the way it will.
func _draw_lane(ci: CanvasItem, pc: Dictionary, red: Color, t: float) -> void:
	var len := float(pc.def.dist)
	var wide := float(pc.def.width)
	var k := clampf(1.0 + float(pc.t) / maxf(float(pc.def.warn_s), 0.01), 0.0, 1.0)
	ci.draw_set_transform(pc.at, float(pc.a))
	ci.draw_rect(Rect2(-len, -wide * 0.5, len * 2.0, wide), Color(red, 0.1 + 0.16 * k))
	for side: float in [-0.5, 0.5]:
		ci.draw_rect(Rect2(-len, wide * side - 3.0, len * 2.0, 6.0), Color(red, 0.35 + 0.4 * k))
	var step := 150.0
	for n in int(len * 2.0 / step):
		var x := -len + fposmod(n * step + t * 420.0, len * 2.0)
		for side: float in [-1.0, 1.0]:
			ci.draw_line(Vector2(x, 0), Vector2(x - 42.0, side * 52.0), Color(red, 0.5 * k), 14.0)
	ci.draw_set_transform(Vector2.ZERO)


## The daily sends a different stage boss each time: her own picture and colour.
func _dress_daily_boss() -> void:
	if world.dm.is_empty() or _boss_batch == null:
		return
	var spr := str(world.boss_def.get("sprite", ""))
	_boss_batch.tex = load("res://assets/processed/overhaul/boss_df%s.png" % ("_" + spr if spr != "" else ""))
	if _boss_type >= 0:
		enemy_colors[_boss_type] = GameData.color(str(world.boss_def.get("color", "#ff2d55")))


## A magnet elite's pull: soft waves drawn inwards.
func _draw_pull(ci: CanvasItem, p: Vector2, radius: float, t: float) -> void:
	for n in 2:
		var ph := fmod(t * 0.6 + n * 0.5, 1.0)
		Shockwave.draw(ci, p, radius * (1.0 - 0.65 * ph), Color(0.75, 0.55, 1.0, 0.4 * sin(PI * ph)), 5.0)


## Mitosis clone (Lab ability): a paler copy of the cell beside you.
## The Army: see-through cells in the shape and colour you wore in that run,
## with their own orbs, T-cells, mines and charging ray in the Army's colour.
func _draw_army(ci: CanvasItem) -> void:
	var a := float(world.army_cfg.get("alpha", 0.6))
	var r := world.p_radius * _player_scale * 0.88
	for g in world.army:
		if not g.alive:
			continue
		var p: Vector2 = g.pos
		var c := Color(_army_col, _army_fx_a)
		for o in g.orbit_points:
			_dot(ci, o, g.orbit_size, c)
		for q in g.tc_pos:
			_dot(ci, q, 9.0, c)
		for q in g.mine_pos:
			_dot(ci, q, 12.0, Color(c, c.a * 0.5))
			_dot(ci, q, 5.0, c)
		if g.ray_charge >= 0.0:
			ci.draw_line(p, p + g.ray_dir * float(g.w.range), Color(c, c.a * 0.4), 4.0)
		_dot(ci, p, r * 1.5, Color(_army_col, 0.16))
		if _player_eyes:
			var face: Vector2 = g.face
			HeroArt.draw(ci, p, r, g.shape if g.shape != "" else _shape, g.skin if not g.skin.is_empty() else _skin,
				{"head": face, "ang": face.angle(), "move_ang": face.angle(), "look": face, "speed": clampf(g.vel.length() / 200.0, 0.0, 1.0), "t": _cell_t, "tint": Color(_army_col.lightened(0.4), a)})
		else:
			var cq := r / ShapeTextures.CELL_BODY
			ci.draw_texture_rect(_cell_tex, Rect2(p - Vector2(cq, cq), Vector2(cq, cq) * 2.0), false, Color(_army_col, a))


func _draw_clone(ci: CanvasItem) -> void:
	if not world.clone_on():
		return
	if world.dm_power.has("clone"):  # the daily's TWO OF YOU: the same cell, all match
		var dc := GameData.color(str(world.dm_power.color))
		var dr := world.p_radius * _player_scale * 0.92
		_dot(ci, world.clone_pos, dr * 1.5, Color(dc, 0.18))
		if _player_eyes:
			HeroArt.draw(ci, world.clone_pos, dr, _shape, _skin, {"head": _head, "ang": _face, "move_ang": _move_ang, "look": _head,
				"speed": clampf(world.p_vel.length() / float(bal.player.speed), 0.0, 1.0), "t": _cell_t + 0.4, "tint": Color(dc.lightened(0.55), 0.9)})
			return
	var r := world.p_radius * 0.9
	var q := r / ShapeTextures.CELL_BODY
	var fade := clampf(world.ab_t / 0.4, 0.0, 1.0)
	var col := GameData.color(str(world.ab.get("color", "#7cff9b")))
	ci.draw_texture_rect(_disc_tex, Rect2(world.clone_pos - Vector2(r, r) * 1.5, Vector2(r, r) * 3.0), false, Color(col, 0.18 * fade))
	ci.draw_texture_rect(_cell_tex, Rect2(world.clone_pos - Vector2(q, q), Vector2(q, q) * 2.0), false, Color(pal.player.lerp(col, 0.35), 0.75 * fade))
	_dot(ci, world.clone_pos, r * 0.3, Color(col, 0.9 * fade))


## crazygamesv2 V7: Complement Ray charging: a thin line that thickens.
func _draw_ray_charge(ci: CanvasItem) -> void:
	if world.ray_charge < 0.0 or not world.wstats.has("ray"):
		return
	var w: Dictionary = world.wstats.ray
	var k := 1.0 - world.ray_charge / maxf(float(w.charge_s), 0.01)
	var col := _wcolor("ray", IconArt.COLORS.ray)
	var n := int(w.get("beams", 1.0))
	for b in n:
		var dir := world.ray_dir.rotated(deg_to_rad(float(w.get("fan_deg", 18.0))) * (b - (n - 1) / 2.0))
		ci.draw_line(world.p_pos, world.p_pos + dir * float(w.range), Color(col, 0.15 + 0.35 * k), 2.0 + 4.0 * k)
	_dot(ci, world.p_pos + world.ray_dir * world.p_radius, 6.0 + 8.0 * k, Color(1, 1, 1, 0.5 + 0.5 * k))


## crazygamesv2 V6: Killer T-Cells (a few small cells; a streak while darting).
func _draw_tcells(ci: CanvasItem) -> void:
	if world.tc_pos.is_empty() or not world.wstats.has("tcells"):
		return
	var evo := world.evolved.has("tcells")
	var col := _wcolor("tcells", IconArt.COLORS.tcells)
	var r := 11.0 if evo else 9.0
	for k in world.tc_pos.size():
		var p := world.tc_pos[k]
		if world.tc_state[k] == 1:
			var back := (world.tc_tgt[k] - p).normalized() * -34.0
			ci.draw_line(p + back, p, Color(col, 0.45), r * 1.4)
		_dot(ci, p, r * 1.9, Color(col, 0.18))
		_shape_dot(ci, "tcells", p, r, col)
		_dot(ci, p + Vector2(r * 0.25, -r * 0.25), r * 0.42, Color(1, 1, 1, 0.9))


## crazygamesv2 V5: Interferon Mines on the floor (a handful): dim while
## arming, then a pulsing armed core with a ring showing the trigger.
func _draw_mines(ci: CanvasItem, now: float) -> void:
	if world.mine_pos.is_empty():
		return
	var evo := world.evolved.has("mines")
	var col := _wcolor("mines", IconArt.COLORS.mines)
	var w: Dictionary = world.wstats.get("mines", {})
	var arm := float(w.get("arm_s", 0.5))
	var life := float(w.get("life", 9.0))
	for k in world.mine_pos.size():
		var p := world.mine_pos[k]
		var t := world.mine_t[k]
		var armed := t >= arm
		var blink := 0.5 + 0.5 * sin(now * (14.0 if t > life - 1.5 else 6.0) + k)
		_dot(ci, p, 20.0 if evo else 16.0, Color(col, 0.16 + 0.1 * blink if armed else 0.08))
		Strokes.arc(ci, p, 13.0 if evo else 11.0, 0, TAU, 14, Color(col, 0.9 if armed else 0.35), 3.0)
		_shape_dot(ci, "mines", p, 5.0, Color(1, 1, 1, 0.55 + 0.45 * blink) if armed else Color(col, 0.5))


## Chests (gold, bobbing, glowing) and rare pickups (simple icons).
func _draw_loot(ci: CanvasItem, now: float) -> void:
	var gold: Color = pal.gem_large
	if _chest_tex != null:
		for k in world.c_pos.size():
			_draw_chest(ci, world.c_pos[k], now + k * 1.7)
	for k in world.c_pos.size() if _chest_tex == null else 0:
		var p := world.c_pos[k] + Vector2(0, -6.0 * sin(now * 4.0 + k))
		_dot(ci, p, 38.0 + 4.0 * sin(now * 6.0), Color(gold, 0.18))
		ci.draw_rect(Rect2(p - Vector2(20, 14), Vector2(40, 28)), gold.darkened(0.25))
		ci.draw_rect(Rect2(p - Vector2(20, 14), Vector2(40, 10)), gold)
		ci.draw_rect(Rect2(p - Vector2(4, 6), Vector2(8, 10)), Color(0.25, 0.15, 0.05))
	for k in world.i_pos.size():
		var p := world.i_pos[k] + Vector2(0, -4.0 * sin(now * 5.0 + k))
		var kind: String = World.PICKUP_KINDS[world.i_kind[k]]
		if _pickup_tex != null:
			var cell: int = {"heal": 0, "bomb": 1, "vacuum": 2}[kind]
			var tint: Color = [Color("#ff6b8f"), Color("#ff9a3c"), Color("#7fe3ff")][cell]
			var w := 58.0 * (1.0 + 0.06 * sin(now * 6.0 + k))
			_dot(ci, p, 34.0, Color(tint, 0.2))
			_dot(ci, world.i_pos[k] + Vector2(0, 22), 17.0, Color(0, 0, 0, 0.28))
			ci.draw_texture_rect_region(_pickup_tex, Rect2(p - Vector2(w, w) / 2.0, Vector2(w, w)), Rect2(cell * 128, 0, 128, 128))
			continue
		match kind:
			"vacuum":
				var c: Color = pal.gem_small
				_dot(ci, p, 22.0, Color(c, 0.2))
				Strokes.arc(ci, p, 14.0, 0, TAU, 24, c, 4.0)
				_dot(ci, p, 5.0, c)
			"heal":
				var c: Color = pal.gem_medium
				_dot(ci, p, 22.0, Color(c, 0.2))
				ci.draw_rect(Rect2(p - Vector2(12, 4), Vector2(24, 8)), c)
				ci.draw_rect(Rect2(p - Vector2(4, 12), Vector2(8, 24)), c)
			"bomb":
				var c: Color = pal.enemy_shot
				_dot(ci, p, 22.0, Color(c, 0.2))
				_dot(ci, p, 13.0, Color(0.15, 0.1, 0.12))
				_dot(ci, p + Vector2(7, -11), 5.0 + 2.0 * sin(now * 20.0), c)


## The overhaul's treasure chest on the floor: turning light rays, a glow, the
## chest hopping now and then, and glints around it.
func _draw_chest(ci: CanvasItem, at: Vector2, now: float) -> void:
	var gold: Color = pal.ui_accent
	var hop := maxf(0.0, sin(now * 3.2)) * pow(maxf(0.0, sin(now * 0.8)), 4.0)
	_dot(ci, at + Vector2(0, -6), 62.0 + 5.0 * sin(now * 5.0), Color(gold, 0.13))
	_dot(ci, at + Vector2(0, -6), 40.0, Color(gold, 0.16))
	var lit := Color(1.0, 0.86, 0.45, 0.3)  # a pillar of light you can spot from across the dish
	var dim := Color(1.0, 0.86, 0.45, 0.0)
	ci.draw_polygon(PackedVector2Array([at + Vector2(-16, 0), at + Vector2(16, 0), at + Vector2(28, -200), at + Vector2(-28, -200)]), PackedColorArray([lit, lit, dim, dim]))
	ci.draw_set_transform(at + Vector2(0, -8), now * 0.7, Vector2.ONE)
	ci.draw_texture_rect(_rays_tex, Rect2(-100, -100, 200, 200), false, Color(1.0, 0.88, 0.5, 0.55))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_dot(ci, at + Vector2(0, 20), 24.0 - 6.0 * hop, Color(0, 0, 0, 0.3))
	var w := 88.0 * (1.0 + 0.05 * sin(now * 6.4))
	var p := at + Vector2(0, -16.0 * hop)
	ci.draw_texture_rect_region(_chest_tex, Rect2(p.x - w / 2.0, p.y + 22.0 - w * 107.0 / 128.0, w, w), Rect2(256, 256, 128, 128))
	for k in 3:  # glints
		var ph := fmod(now * 0.9 + k * 0.37, 1.0)
		var g := at + Vector2(cos(k * 2.4 + floorf(now * 0.9 + k * 0.37)) * 40.0, sin(k * 1.9 + floorf(now * 0.9 + k * 0.37) * 2.0) * 28.0 - 10.0)
		var r := 11.0 * sin(PI * ph)
		ci.draw_texture_rect_region(_chest_tex, Rect2(g - Vector2(r, r), Vector2(r, r) * 2.0), Rect2(384, 256, 128, 128), Color(1, 1, 0.9))


## The trail you're drawing outside your land; blinks when about to fade.
func _draw_trail(ci: CanvasItem, now: float) -> void:
	var t := world.terr
	if t == null or t.trail_points.is_empty():
		return
	var pts := t.trail_points.duplicate()
	pts.append(world.p_pos)
	var c: Color = pal.player_nucleus
	var left := t.trail_time_left()
	if _land.is_empty():
		if left < 2.5 and fmod(now, 0.25) < 0.12:
			c = pal.player_hurt
		Strokes.polyline(ci, pts, Color(c, 0.85), 7.0)
		return
	# crazygamesv2 V2: a thick glowing trail; in its last seconds it flashes
	# red, faster and faster (the risk of the loop you're drawing).
	var warn := float(_land.get("trail_warn_s", 3.0))
	if left < warn:
		var hz := lerpf(3.0, 10.0, 1.0 - left / warn)
		if fmod(now * hz, 1.0) < 0.5:
			c = pal.player_hurt
	Strokes.polyline(ci, pts, Color(c, 0.22), float(_land.get("trail_glow_w", 26.0)))
	Strokes.polyline(ci, pts, Color(c, 0.9), float(_land.get("trail_w", 10.0)))
	Strokes.polyline(ci, pts, Color(1, 1, 1, 0.75), 3.0)


## Damage numbers merge per enemy while hits keep landing (one growing total
## instead of a spray), and each hit throws a couple of sparks (budgeted per
## frame).
func _on_hit(ev: Dictionary, max_fx: int) -> void:
	var amt := maxf(float(ev.get("amount", 0.0)), 1.0)
	var theirs := str(ev.get("src", "")) == "army"
	if theirs:  # small, in the Army's colour, and never in the way of your own numbers
		ev["big"] = false
	else:
		_num_ref = amt if _num_ref <= 0.0 else _num_ref * pow(amt / _num_ref, 0.02)  # what a usual hit is right now
	if world != null and world.boss_sig == 3 and world.boss_index >= 0 and world.boss_index < world.e_uid.size() and int(ev.get("uid", -1)) == world.e_uid[world.boss_index]:
		ev["gold"] = true  # her opening: hits on her read gold (size by damage, like any hit)
	if juice.damage_numbers and (not _num_big or ev.get("crit", false) or ev.get("gold", false) or ev.get("big", false)):
		var uid := int(ev.get("uid", -1))
		var bi := world.boss_index if world != null else -1
		var on_boss: bool = bi >= 0 and bi < world.e_uid.size() and world.e_uid[bi] == uid
		# Where the hit lands: the ordinary spot over a germ, but on a boss the side of her body it came
		# from (B-028: all her numbers sat over her head, wherever you were shooting her).
		var at: Vector2 = boss_hit_spot(ev.pos, ev.get("dir", Vector2.ZERO), world.e_rad[bi]) if on_boss else ev.pos
		var old: Variant = _num_by_uid.get(uid)
		if old == null or not _num_open(old):
			old = _number_near(at)
			if old != null and on_boss and not old.get("boss", false):
				old = null  # her hits never adopt a germ's number (it would sit on her face)
			if old != null:
				if _num_by_uid.size() > 300:
					_num_by_uid.clear()
				_num_by_uid[uid] = old  # so this germ's killing blow still marks it
		if old != null and _num_open(old):
			if not theirs:
				old.erase("army")  # yours now
			old.value += roundi(ev.amount)
			if int(old.uid) == uid:  # back onto the germ, which has moved since (B-028)
				old.pos = ev.pos + old.off
			if ev.get("crit", false):
				old.crit = true
			if ev.get("gold", false):
				old.gold = true
			old.frac += float(ev.get("frac", 0.0))
			old.t = 0.0
			old.vel = Vector2(old.vel.x * 0.5, -float(juice.get("num_rise", 0.0)) * 0.6)  # hop again
		elif _damage_numbers < mini(int(juice.get("num_cap", bal.perf.max_damage_numbers)), mini(int(juice.get("num_max", 999)), _num_cap)) / (2 if theirs else 1) and fx_count() < max_fx:  # a refused number must not be registered
			_damage_numbers += 1
			# Numbers hop out sideways and fall back under gravity (instead of
			# a straight rise), so a burst of hits sprays instead of stacking.
			var spread := float(juice.get("num_spread", 0.0))
			var spot := _free_number_spot(at + (Vector2(randf_range(-14, 14), randf_range(-14, 14)) if on_boss else Vector2(randf_range(-10, 10), randf_range(-24, -8))))
			var f := {"kind": "num", "pos": spot, "off": spot - ev.pos, "born": _view_t, "boss": on_boss, "text": str(roundi(ev.amount)),
				"value": roundi(ev.amount), "frac": float(ev.get("frac", 0.0)), "uid": uid, "life": float(juice.get("num_life_s", 0.55)),
				"vel": Vector2(randf_range(-spread, spread), -float(juice.get("num_rise", 0.0))), "grav": float(juice.get("num_grav", 0.0)), "killed": false,
				"crit": ev.get("crit", false), "gold": ev.get("gold", false)}
			if theirs:
				f["army"] = true
			if _num_strength:  # ordinary hits clear the view sooner, big ones linger
				f.life = float(f.life) * lerpf(0.75, 1.25, num_power(float(f.value), _num_ref, bool(f.crit) or bool(f.gold), on_boss))
			_add_fx(f, max_fx)
			_num_by_uid[uid] = f
			_last_nums.append(f)
			if _last_nums.size() > 14:
				_last_nums.pop_front()
	if ev.get("crit", false):  # Lab: Toxic Burst big hit
		for n in 3:
			var a := randf() * TAU
			_add_fx({"kind": "dot", "pos": ev.pos, "vel": Vector2(cos(a), sin(a)) * randf_range(200, 340), "color": Color("#ff6b8a"), "r": 3.5, "life": 0.2}, max_fx)
	if _sparks_left > 0 and not theirs:
		_sparks_left -= 1
		# Sparks fly on along the shot (a cone around the push), or anywhere.
		var dir: Vector2 = ev.get("dir", Vector2.ZERO)
		for n in 2:
			var a := dir.angle() + randf_range(-0.7, 0.7) if dir != Vector2.ZERO else randf() * TAU
			_add_fx({"kind": "dot", "pos": ev.pos, "vel": Vector2(cos(a), sin(a)) * randf_range(180, 320), "color": Color(1, 0.95, 0.75), "r": 2.5, "life": 0.14}, max_fx + 20)


## A live number still takes hits: the last one was a moment ago, and it hasn't been
## adding up for long. Without the second limit steady fire kept one number alive for
## the whole fight, hopping a little higher each hit until it was far from the germ (B-028).
func _num_open(f: Dictionary) -> bool:
	return not f.killed and f.t < float(juice.get("num_merge_s", 0.0)) and _view_t - float(f.born) < float(juice.get("num_merge_max_s", 0.6))


## Where a hit shows on a boss: on her rim, on the side it came from (`dir` = the way
## the hit pushes), so never over her face; above her when it has no direction.
static func boss_hit_spot(centre: Vector2, dir: Vector2, radius: float) -> Vector2:
	return centre + (Vector2.UP if dir == Vector2.ZERO else -dir) * (radius + 6.0)


var _num_ref := 0.0  # a usual hit (slow geometric average of this run's hits)
var _num_strength := false  # juice.num_strength: size and colour by how hard the hit was


## How big a number reads, 0 (a usual hit) .. 1 (huge): its size against the
## run's usual hit, so it means the same at 10 damage as at 10,000. (Share of
## the germ's health put every popped speck at full size and a boss hit at the
## smallest.)
static func num_power(value: float, ref: float, special: bool, on_boss: bool) -> float:
	var p := clampf(log(maxf(value, 1.0) / maxf(ref, 1.0) / 1.5) / log(8.0), 0.0, 1.0)
	if special:
		p = maxf(p, 0.65)
	return maxf(p, 0.2) if on_boss else p


## Pale for usual hits, then yellow, orange, red-orange.
static func num_power_color(p: float, killed: bool) -> Color:
	if p < 0.3:
		return Color("#ffffff").lerp(Color("#ffe066"), maxf(p / 0.3, 0.25 if killed else 0.0))
	if p < 0.65:
		return Color("#ffe066").lerp(Color("#ffa52e"), (p - 0.3) / 0.35)
	return Color("#ffa52e").lerp(Color("#ff5a2a"), (p - 0.65) / 0.35)


## A number that only just appeared on this spot (a packed crowd used to print
## "4848484848" on top of itself): the new hit adds to it instead.
var _last_nums: Array = []


func _number_near(at: Vector2) -> Variant:
	for f in _last_nums:
		if f.t < 0.12 and _num_open(f) and f.t < f.life and absf(f.pos.x - at.x) < 34.0 and absf(f.pos.y - at.y) < 26.0:
			return f
	return null


## Keeps live numbers from piling into an unreadable block: the newest stays
## where it is and an older one it would cover steps up above it (eased, never
## back down, and never hidden). `shown`: [number, height, colour], oldest first.
const NUMBER_LIFT_MAX := 130.0
var _num_boxes: Array[Rect2] = []


func _space_numbers(shown: Array) -> void:
	_num_boxes.clear()
	for i in range(shown.size() - 1, -1, -1):
		var f: Dictionary = shown[i][0]
		var h: float = shown[i][1]
		var w := digits.number_width(int(f.value), h)
		var lift := float(f.get("lift", 0.0))
		var box := Rect2(f.pos.x - w * 0.5 - 4.0, f.pos.y - h * 0.34 - lift, w + 8.0, h * 0.68)  # the glyphs, plus a gap beside them
		var want := lift
		for pass_i in 3:
			var moved := false
			for other in _num_boxes:
				if box.intersects(other):
					var up := box.end.y - other.position.y + 1.0
					box.position.y -= up
					want += up
					moved = true
			if not moved:
				break
		want = minf(want, NUMBER_LIFT_MAX)
		if want > lift:
			f["lift"] = minf(want, lift + 9.0)  # slides up over a few frames
		box.position.y = f.pos.y - h * 0.34 - float(f.get("lift", 0.0))
		_num_boxes.append(box)


## The first spot near `at` where a new number doesn't cover a live one:
## here, above, to either side, then further up.
const NUMBER_SPOTS: Array[Vector2] = [Vector2.ZERO, Vector2(0, -30), Vector2(52, -8), Vector2(-52, -8), Vector2(40, -40), Vector2(-40, -40), Vector2(0, -60)]


func _free_number_spot(at: Vector2) -> Vector2:
	for off in NUMBER_SPOTS:
		var p := at + off
		var clear: bool = world == null or p.distance_to(world.p_pos) > world.p_radius + 22.0  # not on your face
		for f in _last_nums:
			if f.t < f.life * 0.75 and absf(f.pos.x - p.x) < 42.0 and absf(f.pos.y - p.y) < 26.0:
				clear = false
				break
		if clear:
			return p
	return at + Vector2(0, -88)


## Damage number colour by how big the hit was (share of the germ's max HP):
## white -> yellow -> orange -> hot pink; the killing blow is always hot.
func _num_color(big: float, killed: bool) -> Color:
	if killed:
		if _darkfield:  # gold, not hot pink: that's the enemy shots' colour now
			return Color("#ffd166").lerp(Color("#ff9a3d"), big)
		return Color("#ff5a7a").lerp(Color("#ffd166"), 0.25 * (1.0 - big))
	if big < 0.25:
		return Color.WHITE.lerp(Color("#fff07a"), big / 0.25)
	if big < 0.6:
		return Color("#fff07a").lerp(Color("#ffab4d"), (big - 0.25) / 0.35)
	return Color("#ffab4d").lerp(Color("#ff8a3d" if _darkfield else "#ff5a7a"), clampf((big - 0.6) / 0.4, 0.0, 1.0))


## The number on a germ that just died becomes the killing blow: hot colour,
## a fresh pop, a bit bigger, and it hangs on a little longer.
func _mark_killing_blow(uid: int) -> void:
	var f: Variant = _num_by_uid.get(uid)
	if f == null or f.killed:
		return
	f.killed = true
	f.t = 0.0
	f.life = float(f.life) + 0.15
	f.vel = Vector2(f.vel.x * 0.4, -float(juice.get("num_rise", 0.0)) * 0.8)


## Floor goo: a fixed-size ring buffer, faded out over juice.splat_s.
func _add_splat(pos: Vector2, size: float, c: Color) -> void:
	var cap := int(juice.get("splat_max", 0))
	if cap <= 0:
		return
	var dk := float(juice.get("splat_darken", 0.15))  # < 0 = lighter (the overhaul's dark floor hides dark goo)
	var col := Color(c.darkened(dk) if dk >= 0.0 else c.lightened(-dk), float(juice.get("splat_alpha", 0.6)))
	if _sp_pos.size() < cap:
		_sp_pos.append(pos)
		_sp_size.append(size)
		_sp_col.append(col)
		_sp_t.append(0.0)
	else:
		_sp_pos[_sp_next] = pos
		_sp_size[_sp_next] = size
		_sp_col[_sp_next] = col
		_sp_t[_sp_next] = 0.0
		_sp_next = (_sp_next + 1) % cap


func _age_splats(delta: float) -> void:
	for i in _sp_t.size():
		_sp_t[i] += delta


func _fill_splats() -> void:
	_splats.begin()
	var life := float(juice.get("splat_s", 3.0))
	for i in _sp_pos.size():
		var k := _sp_t[i] / life
		if k < 1.0:
			var c := _sp_col[i]
			c.a *= 1.0 - k * k
			_splats.add(_sp_pos[i], _sp_size[i] * (1.0 + 0.15 * minf(_sp_t[i] * 8.0, 1.0)), c)
	_splats.commit()


## Warnings before enemy attacks (visual only; timings come from the World):
## a Lancer's dash lane fills during its wind-up, a Spitter's mouth glows as
## its shot charges (and stays lit while ready), and the Mother Cell shows a
## closing ring before its burst.
func _draw_telegraph(ci: CanvasItem, i: int) -> void:
	var t := world.e_type[i]
	var beh := world._tbeh[t]
	if beh == World.BEH_CHASE:
		return
	var p := world.e_pos[i]
	var r := world.enemy_radius(i)
	match beh:
		World.BEH_SAC:  # a clock around it: when the ring closes, it hatches
			var hd: Dictionary = world.enemy_defs[t]
			var left := world.e_timer[i]
			var k := clampf(1.0 - left / float(hd.hatch_s), 0.0, 1.0)
			var hot := left < float(hd.warn_s)
			var c := Color("#ff4a5e") if hot else Color("#ffd2df")
			var rr := r * _germ_scale + 13.0
			Strokes.arc(ci, p, rr, 0, TAU, 32, Color(0, 0, 0, 0.35), 7.0)
			Strokes.arc(ci, p, rr, -PI / 2.0, -PI / 2.0 + TAU * k, 32, Color(c, 0.75 + 0.25 * sin(_view_t * 22.0) if hot else 0.8), 5.0)
		World.BEH_BORER:
			_draw_borer(ci, i, p, r)
		World.BEH_HOARDER:  # the chest on its back, and how long it stays
			if world.e_adir[i].y == 0.0 and _chest_tex != null:
				var cw := 46.0
				var ca := p + Vector2(0, -r * _germ_scale * 1.2 + 3.0 * sin(_view_t * 16.0))
				ci.draw_texture_rect_region(_chest_tex, Rect2(ca - Vector2(cw, cw) * 0.5, Vector2(cw, cw)), Rect2(256, 256, 128, 128))
			var stay := clampf(world.e_atimer[i] / float(world.enemy_defs[t].stay_s), 0.0, 1.0)
			Strokes.arc(ci, p, r * _germ_scale + 14.0, -PI / 2.0, -PI / 2.0 + TAU * stay, 32, Color(Color("#ffd166") if stay > 0.3 else Color("#ff4a5e"), 0.8), 4.0)
		World.BEH_DASH, World.BEH_LEECH, World.BEH_MIMIC:
			if world.e_team[i] == World.TEAM_HIDDEN:
				_draw_disguise(ci, i, p)
				return
			if world.e_phase[i] != 1:
				return
			var k := clampf(1.0 - world.e_timer[i] / maxf(_windup[t], 0.01), 0.0, 1.0)
			var d := world.e_dir[i]
			var end := p + d * _dash_len[t]
			var warn: Color = pal.player_hurt
			ci.draw_line(p, end, Color(warn, 0.10 + 0.18 * k), r * 2.0)
			ci.draw_line(p, p + (end - p) * k, Color(warn, 0.55), 4.0)
			var side := d.orthogonal() * r * 0.8
			ci.draw_colored_polygon(PackedVector2Array([end + d * r, end - side, end + side]), Color(warn, 0.25 + 0.5 * k))
		World.BEH_RANGED:
			if world.e_team[i] != 0:
				return
			var tele := float(juice.get("spit_telegraph_s", 0.5))
			var k := clampf(1.0 - world.e_timer[i] / tele, 0.0, 1.0)
			if k <= 0.0:
				return
			var target := world.p_pos
			if world.def_on and (world.p_down > 0.0 or p.distance_squared_to(world.p_pos) > float(world.dcfg.aggro_radius) ** 2):
				target = world.core_pos
			if p.distance_squared_to(target) > _fire_range[t] * _fire_range[t]:
				return
			var mouth := p + (target - p).normalized() * r * 0.9
			var c: Color = pal.enemy_shot
			_dot(ci, mouth, 4.0 + 8.0 * k, Color(c, 0.3 + 0.4 * k))
			_dot(ci, mouth, 2.5 + 4.0 * k, Color(1, 1, 0.85, 0.35 + 0.6 * k))
			Strokes.arc(ci, p, r + 4.0 + 10.0 * (1.0 - k), 0, TAU, 24, Color(c, 0.6 * k), 2.5)
		World.BEH_BOSS:
			var tele := float(juice.get("boss_telegraph_s", 0.7))
			if world.e_timer[i] > tele:
				return
			var k := clampf(1.0 - world.e_timer[i] / tele, 0.0, 1.0)
			Shockwave.draw(ci, p, r * (2.7 - 1.4 * k), Color(pal.enemy_shot, 0.35 + 0.65 * k), 4.0 + 5.0 * k)


## The Plague Trail: soft green blobs that fade as they age (one batch).
func _fill_plague() -> void:
	_plague.begin()
	var life := float(bal.get("outbreak", {}).get("trail_life_s", 3.0))
	var r := float(bal.get("outbreak", {}).get("trail_radius", 30.0))
	var c: Color = pal.outbreak
	for k in world.pt_pos.size():
		var f := 1.0 - world.pt_age[k] / life
		_plague.add(world.pt_pos[k], r * 2.6 * (0.7 + 0.3 * f), Color(c, 0.45 * f))
	_plague.commit()

# ---------------------------------------------------------- campaign organs

## Organ scenery: floor key -> [props atlas cells (build_organ_props), tint].
const PROPS := {"wound": [[0, 0, 0, 1], "#ff8a7a"], "blood": [[1], "#e0485e"], "lungs": [[2, 2, 5], "#ffb3b0"],
	"gut": [[3, 3, 5, 7], "#c9d46a"], "brain": [[4, 4, 4, 7], "#b9a2ff"], "": [[], "#7fd8ff"]}
const PROP_CELL := 560.0  # one piece of scenery per this square of the dish


## Big, faint shapes of the organ drifting and slowly turning under the fight:
## placed from the square they sit in, so they stay put as you move.
func _draw_props() -> void:
	if world != null and _land_tex != null:
		_draw_landmarks()
		return
	if world == null or _prop_kinds.is_empty() or _props_tex == null:
		return
	var vp := get_viewport_rect().size / cam_zoom
	var tl := cam.position - vp / 2.0 - Vector2(PROP_CELL, PROP_CELL) * 0.5
	var x0 := int(floorf(tl.x / PROP_CELL))
	var y0 := int(floorf(tl.y / PROP_CELL))
	for ty in range(y0, y0 + int(ceilf((vp.y + PROP_CELL) / PROP_CELL)) + 1):
		for tx in range(x0, x0 + int(ceilf((vp.x + PROP_CELL) / PROP_CELL)) + 1):
			var h := fposmod(sin(tx * 127.1 + ty * 311.7) * 43758.5453, 1.0)
			var h2 := fposmod(sin(tx * 269.5 + ty * 183.3) * 23421.631, 1.0)
			var kind: int = _prop_kinds[int(h * 97.0) % _prop_kinds.size()]
			var at := Vector2(tx + 0.15 + 0.7 * h, ty + 0.15 + 0.7 * h2) * PROP_CELL
			at += Vector2(sin(_view_t * 0.21 + h * 6.0), cos(_view_t * 0.17 + h2 * 6.0)) * 18.0
			var sz := 130.0 + 150.0 * h2
			if not _view_rect.grow(sz * 0.5).has_point(at):
				continue
			var rot := h * TAU + _view_t * 0.05 * (1.0 if h2 > 0.5 else -1.0) if kind != 3 else (h - 0.5) * 0.5 + sin(_view_t * 0.6 + h * 9.0) * 0.08
			_props.draw_set_transform(at, rot, Vector2.ONE)
			_props.draw_texture_rect_region(_props_tex, Rect2(-sz / 2.0, -sz / 2.0, sz, sz),
				Rect2((kind % 4) * 128, (kind / 4) * 128, 128, 128), Color(_prop_tint, (0.13 + 0.08 * h) * (0.6 if kind in [2, 3] else 1.0)))  # (sacs and villi read as walls when strong)
	_props.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Floor landmarks (tools/build_landmarks.py): painted pieces of the organ, fixed
## to the ground, one big piece or a scatter of bits per square of a jittered grid,
## over soft light and dark patches that hide the tile's repeat. The layout
## comes from the run's seed. One texture, so one draw call.
func _setup_landmarks(key: String) -> void:
	_land_cfg = world.bal.get("overhaul", {}).get("landmarks", {})
	var path := "res://assets/processed/overhaul/land_%s.png" % key
	_land_tex = load(path) if bool(_land_cfg.get("enabled", false)) and key != "" and ResourceLoader.exists(path) else null
	_land_key = key
	var g: float = float(_land_cfg.get("gain", {}).get(key, 1.0)) if _land_tex != null else 1.0  # the floors are lifted too (floor_gain)
	_props.self_modulate = Color(g, g, g)
	var r := RandomNumberGenerator.new()  # its own: the run's rng must not move
	r.seed = world.rng.seed
	_land_off = Vector2(r.randi_range(0, 997), r.randi_range(0, 997))
	_land_order = [0, 1, 2, 3, 4, 5]
	for i in range(5, 0, -1):
		var j := r.randi_range(0, i)
		var t: int = _land_order[i]
		_land_order[i] = _land_order[j]
		_land_order[j] = t
	if key == "brain":  # its two cortex pieces (2 and 5) look alike: half the cycle apart, never next to each other
		var far := (_land_order.find(2) + 3) % 6
		_land_order[_land_order.find(5)] = _land_order[far]
		_land_order[far] = 5


## The size of a landmark right now (x and y scale): every organ is alive in
## its own way. `ph` 0..1 sets neighbours apart.
static func land_pulse(key: String, t: float, ph: float) -> Vector2:
	match key:
		"blood":  # a heartbeat (lub-dub), everywhere at once
			var b := fmod(t, 1.1) / 1.1
			var k := 1.0 + 0.045 * exp(-pow((b - 0.12) / 0.06, 2.0)) + 0.03 * exp(-pow((b - 0.36) / 0.07, 2.0))
			return Vector2(k, k)
		"lungs":  # slow breathing
			var k := 1.0 + 0.035 * sin(t * 1.5 + ph * 1.2)
			return Vector2(k, k)
		"gut":  # squirming: wider as it gets shorter
			var k := 0.04 * sin(t * 1.3 + ph * TAU)
			return Vector2(1.0 + k, 1.0 - k)
	return Vector2.ONE * (1.0 + 0.012 * sin(t * 2.4 + ph * TAU))


func _draw_landmarks() -> void:
	var cell := float(_land_cfg.get("cell", 480.0))
	var sizes: Array = _land_cfg.get("size", [260.0, 380.0])
	var tint := Color(str(_land_cfg.get("tint", "#ffffff")), float(_land_cfg.get("alpha", 1.0)))
	var start := float(_land_cfg.get("start_size", 460.0))
	var opener := world.terr == null and not world.def_on  # the run opens on a big one (the Wound has its gash)
	var clear := 330.0 if opener or _cut != null else 0.0
	var big := 0.0 if world.def_on else float(_land_cfg.get("big_share", 0.7))  # Nucleus: big pieces hid its build pads
	var tl := cam.position - get_viewport_rect().size / cam_zoom / 2.0
	var vp := get_viewport_rect().size / cam_zoom
	var x0 := int(floorf(tl.x / cell)) - 1
	var y0 := int(floorf(tl.y / cell)) - 1
	var x1 := int(floorf((tl.x + vp.x) / cell)) + 1
	var y1 := int(floorf((tl.y + vp.y) / cell)) + 1
	var soft := Rect2(768, 256, 256, 256)
	for ty in range(y0, y1 + 1):  # light and shade first
		for tx in range(x0, x1 + 1):
			var h := _land_hash(tx, ty, 41.3)
			var at := Vector2(tx + h, ty + _land_hash(tx, ty, 7.7)) * cell
			var r := cell * (0.7 + 0.5 * h)
			var c := Color(_prop_tint, 0.1) if h > 0.6 else Color(0.0, 0.0, 0.02, 0.3)
			_props.draw_texture_rect_region(_land_tex, Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0), soft, c)
	for ty in range(y0, y1 + 1):
		for tx in range(x0, x1 + 1):
			var h := _land_hash(tx, ty, 0.0)
			var h2 := _land_hash(tx, ty, 19.1)
			var at := Vector2(tx + 0.2 + 0.6 * h, ty + 0.2 + 0.6 * h2) * cell
			var kind := 6
			var sz := cell * 0.7
			if fposmod(h * 7.0 + h2 * 3.0, 1.0) < big:
				kind = _land_order[posmod(tx + ty * 2, 6)]  # never the same piece next to itself or two squares up (tall phones)
				sz = lerpf(float(sizes[0]), float(sizes[1]), h2)
			if clear > 0.0 and absf(at.x) < clear + sz * 0.5 + (180.0 if _cut != null else 0.0) and absf(at.y) < clear * 0.75 + sz * 0.35:
				continue
			if not _view_rect.grow(sz * 0.7).has_point(at):
				continue
			_land_piece(kind, at, sz, h * TAU if kind != 1 or _land_key != "blood" else 0.0, h, tint)
	if opener and _cut == null:
		_land_piece(0 if _land_key == "brain" else 1, Vector2(0, 26), start, 0.0, 0.0, tint)
	_props.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _land_piece(kind: int, at: Vector2, sz: float, rot: float, ph: float, tint: Color) -> void:
	var src := Rect2((kind % 4) * 256, (kind / 4) * 256, 256, 256)
	if _land_key == "brain" and kind in [0, 1, 3, 4]:  # a signal passes: a glow behind the cell
		var k := pow(maxf(0.0, sin(_view_t * 1.7 + ph * TAU)), 6.0)
		if k > 0.02:
			_props.draw_set_transform(at, 0.0, Vector2.ONE)
			_props.draw_texture_rect_region(_land_tex, Rect2(-sz * 0.6, -sz * 0.6, sz * 1.2, sz * 1.2), Rect2(768, 256, 256, 256), Color(1.0, 0.45, 0.95, 0.3 * k))
	_props.draw_set_transform(at, rot, land_pulse(_land_key, _view_t, ph))
	_props.draw_texture_rect_region(_land_tex, Rect2(-sz / 2.0, -sz / 2.0, sz, sz), src, tint)


func _land_hash(x: int, y: int, k: float) -> float:
	return fposmod(sin((x + _land_off.x) * 127.1 + (y + _land_off.y) * 311.7 + k) * 43758.5453, 1.0)


const HZ_COLORS := {"clot": "#f4efe6", "mucus": "#cfe86a", "acid": "#f4ff3a", "spore": "#7cffc4", "zap": "#7df9ff"}  # critic round 1: never the floor hue


## The colour of a hazard kind in this run (clots vs mucus share a kind).
func hazard_color(kind: int) -> Color:
	match kind:
		World.HZ_SLOW:
			return GameData.color(HZ_COLORS.mucus if str(world.org.get("kind", "")) == "mucus" else HZ_COLORS.clot)
		World.HZ_ACID:
			return GameData.color(HZ_COLORS.acid)
		World.HZ_BURST:
			return GameData.color(HZ_COLORS.spore)
	return GameData.color(HZ_COLORS.zap)


## Bloodstream: faint streaks and flat red cells drifting with the current
## (anchored to the dish, so they read as the fluid moving, not the camera).
## All one batch: the node is turned to the current, positions are un-turned.
func _fill_flow() -> void:
	_flow.begin()
	if world.flow == Vector2.ZERO:
		_flow.commit()
		return
	var d := world.flow.normalized()
	var spd := world.flow.length()
	var ang := d.angle()
	_flow.rotation = ang
	var vp := get_viewport_rect().size / cam_zoom
	var tl := cam.position - vp / 2.0 - Vector2(80, 80)
	var shown := Rect2(tl, vp + Vector2(160, 160))
	const T := 640.0
	var drift := d * fmod(_view_t * spd * 2.4, T)
	var len := 26.0 + spd * 0.9
	var col := Color(1.0, 0.78, 0.84, 0.2)
	var cell := Color(0.95, 0.28, 0.36, 0.22)
	var x0 := floorf(tl.x / T)
	var y0 := floorf(tl.y / T)
	var nx := int(ceilf(shown.size.x / T)) + 1
	var ny := int(ceilf(shown.size.y / T)) + 1
	for ty in ny:
		for tx in nx:
			var base := Vector2(x0 + tx, y0 + ty) * T
			var tk := (x0 + tx) * 7.31 + (y0 + ty) * 3.17  # each tile scatters its own way (a repeat read as a grid)
			for k in 14:
				var h := Vector2(fposmod(sin(k * 12.9898 + tk) * 43758.5453, 1.0), fposmod(sin(k * 78.233 + 1.7 + tk * 1.3) * 23421.631, 1.0))
				var p := base + Vector2(fposmod(h.x * T + drift.x, T), fposmod(h.y * T + drift.y, T))
				if not shown.has_point(p):
					continue
				var q := p.rotated(-ang)
				if k < 5:  # red cells riding the current: flat, faint ellipses along it (critic round 7: discs with a pale centre looked like enemy shots)
					var cr := 9.0 + 6.0 * h.y
					_flow.add(q, 2.0 * cr * 1.13, cell, 0.0, 1.5)
				else:
					var l := len * (0.6 + 0.8 * h.x)
					_flow.add(q + Vector2(l * 0.5, 0.0), sqrt(l * 4.0), Color(col, col.a * (0.6 + 0.8 * h.y)), 0.0, sqrt(l / 4.0))
	_flow.commit()


func _draw_flow_turn() -> void:
	# The current is about to turn / turning: chevrons beside you show where to.
	var to := world.flow_target()
	if absf(angle_difference(world.flow_angle, to)) > 0.15:
		var td := Vector2.from_angle(to)
		for n in 3:
			var c := world.p_pos + td * (70.0 + 26.0 * n + 10.0 * sin(_view_t * 8.0))
			var side := td.orthogonal() * 14.0
			Strokes.polyline(self, PackedVector2Array([c - td * 12.0 + side, c, c - td * 12.0 - side]), Color(1.0, 0.75, 0.82, 0.75 - 0.2 * n), 5.0)


## Pools on the floor (under the germs): mucus / clots and acid. A ring grows
## while one is announced; live ones are a soft puddle with a rim, acid bubbles.
func _draw_pools() -> void:
	for k in world.hz_kind.size():
		var kind := world.hz_kind[k]
		if kind != World.HZ_SLOW and kind != World.HZ_ACID:
			continue
		var c := hazard_color(kind)
		if kind == World.HZ_SLOW and str(world.org.get("kind", "")) != "mucus":  # a clot: dark red gel
			c = Color(0.86, 0.1, 0.22)
		var a := world.hz_a[k]
		var r := world.hz_r[k]
		var spot := a.x * 0.013 + a.y * 0.007  # its shape and turn (stable while it lies there)
		var tex := ShapeTextures.goo(posmod(int(a.x + a.y), 2))
		var half := r / ShapeTextures.GOO_BODY
		draw_set_transform(a, spot, Vector2.ONE)
		if world.hz_warm[k] > 0.0:  # announced: it seeps in, inside a pulsing ring of its full size
			var g := 1.0 - world.hz_warm[k] / world.hz_warm0[k]
			var hg := half * (0.35 + 0.65 * g)
			draw_texture_rect(tex, Rect2(-hg, -hg, hg * 2.0, hg * 2.0), false, Color(c, 0.2 + 0.3 * g))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			Shockwave.draw(self, a, r, Color(c, 0.6 + 0.3 * sin(_view_t * 14.0)), 7.0)
			continue
		var fade := clampf(minf(world.hz_life[k] / 0.8, (world.hz_life0[k] - world.hz_life[k]) / 0.25), 0.0, 1.0)
		var breathe := half * (1.0 + 0.018 * sin(_view_t * 2.6 + spot))
		draw_texture_rect(tex, Rect2(-breathe, -breathe, breathe * 2.0, breathe * 2.0), false, Color(c, 0.9 * fade))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if kind == World.HZ_ACID:  # bubbles rising and popping
			for b in 3:
				var ph := fmod(_view_t * 0.9 + b * 0.37 + spot, 1.0)
				var bp := a + Vector2.from_angle(b * 2.1 + spot) * r * 0.55 * (0.3 + 0.7 * fposmod(sin(b * 3.3 + spot) * 91.7, 1.0))
				Shockwave.draw(self, bp, 5.0 + 10.0 * ph, Color(c.lightened(0.5), 0.8 * (1.0 - ph) * fade), 2.0)


## Telegraphs over the germs: spore bursts (a circle filling up), synapse
## lines (a band brightening), the Clot Queen's rush lane, the Overmind's
## landing spot.
func _draw_hazard_tells(ci: CanvasItem, now: float) -> void:
	for k in world.hz_kind.size():
		var kind := world.hz_kind[k]
		if world.hz_warm[k] <= 0.0 or (kind != World.HZ_BURST and kind != World.HZ_ZAP):
			continue
		var c := hazard_color(kind)
		var g := 1.0 - world.hz_warm[k] / world.hz_warm0[k]
		if kind == World.HZ_BURST:
			_dot(ci, world.hz_a[k], world.hz_r[k] * g, Color(c, 0.25))
			Shockwave.draw(ci, world.hz_a[k], world.hz_r[k], Color(c, 0.65 + 0.35 * sin(now * 18.0)), world.hz_r[k] * 0.07)
		else:
			# A crackling line of lightning that thickens as it charges (critic
			# round 2: the flat band read as debug drawing).
			var za := world.hz_a[k]
			var zb := world.hz_b[k]
			var seg := zb - za
			var nrm := seg.normalized().orthogonal()
			var n := 14
			var pts := PackedVector2Array()
			var seed_f := floorf(now * 18.0) + k * 7.0  # a new crackle shape 18 times a second
			for j in n + 1:
				var jit := 0.0 if j == 0 or j == n else (fposmod(sin((j + seed_f) * 12.9898) * 43758.5453, 1.0) - 0.5) * world.hz_r[k] * 1.6
				pts.append(za + seg * (j / float(n)) + nrm * jit)
			ci.draw_line(za, zb, Color(c, 0.06 + 0.1 * g), world.hz_r[k] * 2.0)
			Strokes.polyline(ci, pts, Color(c, 0.35 + 0.45 * g), 2.0 + 5.0 * g)
			Strokes.polyline(ci, pts, Color(1, 1, 1, 0.3 + 0.6 * g * (0.5 + 0.5 * sin(now * 30.0))), 1.0 + 2.0 * g)
	if world.boss_arrive_t > 0.0:  # campaign: where the boss will land
		var bc0 := GameData.color(str(world.boss_def.get("color", "#ff2d55")))
		var wn := float(world._entrance.get("warn_s", 1.2))
		var g0 := 1.0 - world.boss_arrive_t / maxf(wn, 0.01)
		var br := float(world.boss_def.get("radius", 84.0)) * 1.3
		_dot(ci, world.boss_arrive_at, br * g0, Color(bc0, 0.3))
		Shockwave.draw(ci, world.boss_arrive_at, br, Color(bc0, 0.65 + 0.35 * sin(now * 20.0)), br * 0.08)
		Shockwave.draw(ci, world.boss_arrive_at, br * (2.2 - 1.2 * g0), Color(bc0, 0.7 * g0), 8.0)
	if world.boss_sig == 3 and world.boss_index >= 0 and world.boss_index < world.e_pos.size():  # round 8: dazed and open (stars over her, a gold ring)
		var bp := world.e_pos[world.boss_index]
		var brr := world.e_rad[world.boss_index]
		var gold := Color("#ffd166")
		Shockwave.draw(ci, bp, brr + 22.0, Color(gold, 0.75 + 0.25 * sin(now * 14.0)), brr * 0.09, true)
		for n in 4:
			var a := now * 5.0 + TAU * n / 4.0
			var sp := bp + Vector2(cos(a) * brr * 0.8, -brr - 18.0 + sin(a) * 10.0)
			_dot(ci, sp, 7.0, gold)
			_dot(ci, sp, 3.0, Color.WHITE)
	if world.boss_sig == 1:
		var sg: Dictionary = world.boss_def.get("sig", {})
		var red: Color = pal.player_hurt
		var bc := GameData.color(str(world.boss_def.get("color", "#ff2d55")))
		var g := 1.0 - world.boss_sig_t / maxf(float(sg.get("windup_s", 1.0)), 0.01)
		match str(sg.get("id", "")):
			"rush":
				var len := float(sg.get("speed", 880.0)) * float(sg.get("s", 0.6))
				var p := world.boss_sig_at
				var bi := world.boss_index
				var w := world.e_rad[bi] * 1.8 if bi >= 0 and bi < world.e_rad.size() else 120.0
				var dd := world.boss_sig_dir
				ci.draw_line(p, p + dd * len, Color(bc, 0.16 + 0.2 * g), w)
				var sd := dd.orthogonal() * w * 0.35
				for n in 6:  # chevrons racing down the lane
					var f := fmod(n / 6.0 + now * 1.6, 1.0)
					var c := p + dd * len * f
					Strokes.polyline(ci, PackedVector2Array([c - dd * 24.0 + sd, c, c - dd * 24.0 - sd]), Color(bc, 0.75 * (1.0 - f * 0.5)), 6.0)
				ci.draw_line(p + sd * 1.43, p + sd * 1.43 + dd * len, Color(red, 0.5), 3.0)
				ci.draw_line(p - sd * 1.43, p - sd * 1.43 + dd * len, Color(red, 0.5), 3.0)
			"blink":
				var r := 90.0
				_dot(ci, world.boss_sig_at, r * g, Color(bc, 0.25))
				Shockwave.draw(ci, world.boss_sig_at, r * 1.05, Color(bc, 0.75 + 0.25 * sin(now * 18.0)), 8.0, true)
