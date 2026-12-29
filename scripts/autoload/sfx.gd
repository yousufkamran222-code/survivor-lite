extends Node
## Sound effects and music (autoload "Sfx"). Effects are built by
## tools/build_assets.py into assets/processed/sfx/ (synthesised, or from the
## CC0 recordings in assets/raw/sfx_cc0/); music is CC0 tracks. A small
## player pool plus per-sound rate limits keeps big fights from turning into
## noise. Volumes are applied per player (not with extra audio buses: buses
## created at runtime are silent in the web build's audio path). Also owns
## vibration (respects the Vibration setting).

const SOUNDS := {
	"shoot": preload("res://assets/processed/sfx/shoot.wav"),
	"hit": preload("res://assets/processed/sfx/hit.wav"),
	"chest_land": preload("res://assets/processed/sfx/chest_land.wav"),
	"chest_rattle": preload("res://assets/processed/sfx/chest_rattle.wav"),
	"chest_burst": preload("res://assets/processed/sfx/chest_burst.wav"),
	"chest_card": preload("res://assets/processed/sfx/chest_card.wav"),
	"kill1": preload("res://assets/processed/sfx/kill1.wav"),
	"kill2": preload("res://assets/processed/sfx/kill2.wav"),
	"kill3": preload("res://assets/processed/sfx/kill3.wav"),
	"kill4": preload("res://assets/processed/sfx/kill4.wav"),
	"kill5": preload("res://assets/processed/sfx/kill5.wav"),
	"kill6": preload("res://assets/processed/sfx/kill6.wav"),
	"thump": preload("res://assets/processed/sfx/thump.wav"),
	"gulp": preload("res://assets/processed/sfx/gulp.wav"),
	"crunch": preload("res://assets/processed/sfx/crunch.wav"),
	"crit": preload("res://assets/processed/sfx/crit.wav"),
	"mega": preload("res://assets/processed/sfx/mega.wav"),
	"pickup": preload("res://assets/processed/sfx/pickup.wav"),
	"level_up": preload("res://assets/processed/sfx/level_up.wav"),
	"hurt": preload("res://assets/processed/sfx/hurt.wav"),
	"nova": preload("res://assets/processed/sfx/nova.wav"),
	"chain": preload("res://assets/processed/sfx/chain.wav"),
	# Evolved weapons on the overhaul (Phase S3-S5, build_assets.build_evolution_sfx).
	"fever": preload("res://assets/processed/sfx/fever.wav"),
	"fever2": preload("res://assets/processed/sfx/fever2.wav"),
	"neural": preload("res://assets/processed/sfx/neural.wav"),
	"storm": preload("res://assets/processed/sfx/storm.wav"),
	"wall": preload("res://assets/processed/sfx/wall.wav"),
	"death": preload("res://assets/processed/sfx/death.wav"),
	"boss": preload("res://assets/processed/sfx/boss.wav"),
	"click": preload("res://assets/processed/sfx/click.wav"),
	"tick": preload("res://assets/processed/sfx/click.wav"),  # W7 hover tick: the click, quiet and high
	"dash": preload("res://assets/processed/sfx/dash.wav"),
	"elite": preload("res://assets/processed/sfx/elite.wav"),
	"vacuum": preload("res://assets/processed/sfx/vacuum.wav"),
	"heal": preload("res://assets/processed/sfx/heal.wav"),
	"bomb": preload("res://assets/processed/sfx/bomb.wav"),
	"chest": preload("res://assets/processed/sfx/chest.wav"),
	"evolve": preload("res://assets/processed/sfx/evolve.wav"),
	"claim": preload("res://assets/processed/sfx/claim.wav"),
	"convert": preload("res://assets/processed/sfx/convert.wav"),
	"upgrade": preload("res://assets/processed/sfx/upgrade.wav"),
	"deny": preload("res://assets/processed/sfx/deny.wav"),
	"heartbeat": preload("res://assets/processed/sfx/heartbeat.wav"),
	# Cosmetic pop styles (data/cosmetics.json "sound"); same group as the squelches.
	"pop_bubble": preload("res://assets/processed/sfx/pop_bubble.wav"),
	"pop_blip": preload("res://assets/processed/sfx/pop_blip.wav"),
	"pop_coin": preload("res://assets/processed/sfx/pop_coin.wav"),
	"pop_spark": preload("res://assets/processed/sfx/pop_spark.wav"),
	"pop_party": preload("res://assets/processed/sfx/pop_party.wav"),
	"pop_glass": preload("res://assets/processed/sfx/pop_glass.wav"),
	"pop_chime": preload("res://assets/processed/sfx/pop_chime.wav"),
	"pop_zap": preload("res://assets/processed/sfx/pop_zap.wav"),
	"pop_slime": preload("res://assets/processed/sfx/pop_slime.wav"),
	"pop_boom": preload("res://assets/processed/sfx/pop_boom.wav"),
	"pop_squeak": preload("res://assets/processed/sfx/pop_squeak.wav"),
	"gum": preload("res://assets/processed/sfx/gum.wav"),
	"gum_pop": preload("res://assets/processed/sfx/gum_pop.wav"),
	"kick": preload("res://assets/processed/sfx/kick.wav"),
	"fizz": preload("res://assets/processed/sfx/fizz.wav"),
	"clank": preload("res://assets/processed/sfx/clank.wav"),
	"coin_flip": preload("res://assets/processed/sfx/coin_flip.wav"),
	"gold": preload("res://assets/processed/sfx/gold.wav"),
}
## Variants that share one rate limit and volume (the six germ pops).
const GROUP := {"kill1": "kill", "kill2": "kill", "kill3": "kill", "kill4": "kill", "kill5": "kill", "kill6": "kill",
	"pop_bubble": "kill", "pop_blip": "kill", "pop_coin": "kill", "pop_spark": "kill", "pop_party": "kill",
	"pop_glass": "kill", "pop_chime": "kill", "pop_zap": "kill", "pop_slime": "kill", "pop_boom": "kill", "pop_squeak": "kill"}
const KILLS := ["kill1", "kill2", "kill3", "kill4", "kill5", "kill6"]
const MIN_GAP_MS := {"shoot": 70, "hit": 45, "kill": 40, "pickup": 35, "chain": 80, "click": 40, "tick": 70, "convert": 90, "nova": 60,
	"thump": 120, "crit": 60, "crunch": 60, "mega": 500, "fever": 150, "fever2": 150, "neural": 110, "storm": 70, "wall": 90, "gulp": 45, "gum": 45, "clank": 90}
const VOLUME_DB := {"tick": -20.0, "shoot": -14.0, "hit": -13.0, "kill": -8.0, "pickup": -13.0, "chain": -10.0,
	"thump": -5.0, "crunch": -4.0, "crit": -7.0, "mega": -2.0, "fever": -4.0, "fever2": -5.0, "neural": -6.0, "storm": -9.0, "wall": -11.0, "gulp": -6.0, "gum": -9.0, "gum_pop": -2.0, "kick": -4.0, "fizz": -7.0, "clank": -8.0, "coin_flip": -7.0, "gold": -4.0}

## Music: Juhani Junkala's "5 Chiptunes (Action)" (CC0, OpenGameArt; see
## assets/MANIFEST.md), re-encoded to OGG and imported as seamless loops.
## The web build leaves these out of its package and streams the files beside
## it (tools/web_music.sh): Godot's web audio decodes a whole song on the main
## thread the first time it plays (a freeze as the boss arrived) and keeps it
## all in memory.
const MUSIC := {
	"menu": "title_screen",
	"level_1": "level_1",
	"level_2": "level_2",
	"level_3": "level_3",
	"ending": "ending",
}
const MUSIC_DIR := "res://assets/raw/juhani_junkala_action_chiptunes/"
## The web player: one <audio> element per track, routed through a gain node
## (iOS ignores an element's volume), unlocked by the first tap or key,
## paused while the tab is hidden. Silent tracks are paused.
const WEB_MUSIC_JS := """
window.ppMusic = window.ppMusic || (function () {
	var ctx = null, els = {}, gains = {}, want = {}, primed = {};
	var ext = new Audio().canPlayType('audio/ogg; codecs="vorbis"') ? '.ogg' : '.mp3';
	function el(n) {
		if (els[n]) return els[n];
		var a = new Audio('music/' + n + ext);
		a.loop = true; a.preload = 'auto'; els[n] = a;
		try {
			ctx = ctx || new (window.AudioContext || window.webkitAudioContext)();
			var g = ctx.createGain(); g.gain.value = 0; g.connect(ctx.destination);
			ctx.createMediaElementSource(a).connect(g); gains[n] = g;
		} catch (e) {}
		return a;
	}
	function apply(n) {
		var a = els[n], v = want[n] || 0;
		if (!a) return;
		if (gains[n]) gains[n].gain.value = v; else a.volume = Math.min(1, v);
		if (v > 0.001 && !document.hidden) { if (a.paused) a.play().catch(function () {}); }
		else if (!a.paused) a.pause();
	}
	function unlock() {
		if (ctx && ctx.state !== 'running' && !document.hidden) ctx.resume();
		Object.keys(els).forEach(function (n) {
			var a = els[n];
			if ((want[n] || 0) > 0.001) apply(n);
			else if (!primed[n]) { a.play().then(function () { if (!((want[n] || 0) > 0.001)) a.pause(); }).catch(function () { primed[n] = false; }); }
			primed[n] = true;
		});
	}
	['pointerdown', 'touchend', 'keydown'].forEach(function (e) { window.addEventListener(e, unlock, true); });
	document.addEventListener('visibilitychange', function () {
		if (document.hidden) { Object.keys(els).forEach(function (n) { els[n].pause(); }); if (ctx) ctx.suspend(); }
		else { if (ctx) ctx.resume(); Object.keys(els).forEach(apply); }
	});
	return {
		load: function (n) { el(n); },
		start: function (n, v) { var a = el(n); try { a.currentTime = 0; } catch (e) {} want[n] = v; apply(n); },
		volume: function (n, v) { want[n] = v; apply(n); },
		stop: function (n) { delete want[n]; if (els[n]) els[n].pause(); }
	};
})();
"""
const LEVELS := ["level_1", "level_2", "level_3"]
const MUSIC_DB := -8.0  # music sits under the effects
const DUCK_DB := -7.0
const CROSSFADE_S := 1.5

var _players: Array[AudioStreamPlayer] = []
var _last := {}
var _next := 0
var plays := 0  # sounds actually started (perf tools count them: each costs ~0.4 ms on the web)
## W1 auto quality: hit / pickup / shoot share one minimum gap (0 = off,
## today's sound). The tier's sound_gap_ms; the other sounds are untouched.
const BUDGET_GROUPS := {"hit": true, "pickup": true, "shoot": true}
var budget_ms := 0
## W8: the build's own sound budget (balance.sfx, set by `configure`; the web
## build's comes from balance.web.sfx): starting a sound costs ~0.4-0.8 ms on
## a phone's browser, so the web starts fewer of the frequent ones. The
## shared gap is max(base_budget_ms, the auto-quality tier's budget_ms).
var base_budget_ms := 0
var budget_groups: Dictionary = BUDGET_GROUPS
var gap_mult := 1.0
var _budget_last := -100000
var count_names := false  # perf tools: also count plays per sound group in `by_name`
var by_name := {}
var _web: JavaScriptObject = null  # window.ppMusic on web (WEB_MUSIC_JS)
var _web_a := ""  # its current track and boss track (file names)
var _web_b := ""
var _web_b_on := false
var _music_a: AudioStreamPlayer  # the current track (menu, run level, ending)
var _music_b: AudioStreamPlayer  # the boss track, cross-faded in during a run
var _track := ""
var _boss := false  # boss alive: fade to the boss track
var _xf := 0.0  # cross-fade 0 (track A) .. 1 (boss track B)
var _duck := 0.0  # 0..1, decays
var _sfx_db := 0.0  # from the Effects volume
var _music_db := 0.0  # from the Music volume (+ MUSIC_DB)
var _sfx_on := true
var _music_on := true


## W8: the build's sound budget from balance.sfx ({budget_ms, budget_groups,
## gap_mult}); an empty dict restores the defaults.
func configure(cfg: Dictionary) -> void:
	base_budget_ms = int(cfg.get("budget_ms", 0))
	gap_mult = float(cfg.get("gap_mult", 1.0))
	budget_groups = BUDGET_GROUPS
	if cfg.has("budget_groups"):
		budget_groups = {}
		for g in cfg.budget_groups:
			budget_groups[str(g)] = true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 10:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_music_a = AudioStreamPlayer.new()
	_music_b = AudioStreamPlayer.new()
	add_child(_music_a)
	add_child(_music_b)
	if OS.has_feature("web"):
		JavaScriptBridge.eval(WEB_MUSIC_JS, true)
		_web = JavaScriptBridge.get_interface("ppMusic")
		for id in MUSIC.values():
			_web.load(id)  # all of them now (they fetch in the background), so the first tap unlocks every one: iOS does it per element
	apply_settings()


## Re-reads the Settings volumes (0..1) and the mute flag.
func apply_settings() -> void:
	_sfx_on = not Save.muted and Save.sfx_volume > 0.001
	_music_on = not Save.muted and Save.music_volume > 0.001
	_sfx_db = linear_to_db(maxf(Save.sfx_volume, 0.0001))
	_music_db = linear_to_db(maxf(Save.music_volume, 0.0001)) + MUSIC_DB
	_apply_music_volume()


func _apply_music_volume() -> void:
	var base := _music_db + DUCK_DB * _duck if _music_on else -80.0
	_music_a.volume_db = base + linear_to_db(maxf(1.0 - _xf, 0.001))
	_music_b.volume_db = base + linear_to_db(maxf(_xf, 0.001))
	if _web != null:
		var v := db_to_linear(base) if _music_on else 0.0
		if _web_a != "":
			_web.volume(_web_a, v * (1.0 - _xf))
		if _web_b_on:
			_web.volume(_web_b, v * _xf)


## "menu", "run" (a random level track per run), "ending" (won), or ""
## to stop. Restarting the same track is a no-op ("run" always restarts).
func play_music(track: String) -> void:
	if track == _track and track != "run":
		return
	_track = track
	_music_a.stop()
	_music_b.stop()
	_boss = false
	_xf = 0.0
	var a := ""
	var b := ""
	match track:
		"menu", "ending":
			a = MUSIC[track]
		"run":
			var i := randi() % LEVELS.size()
			a = MUSIC[LEVELS[i]]
			b = MUSIC[LEVELS[(i + 1) % LEVELS.size()]]  # boss: a different level
	if _web != null:
		if _web_a != "" and _web_a != a:
			_web.stop(_web_a)
		if _web_b_on:
			_web.stop(_web_b)
		_web_a = a
		_web_b = b
		_web_b_on = false
		if a != "":
			_web.start(a, 0.0)  # the volume follows below
		if b != "":
			_web.load(b)  # fetched now, so it starts at once when the boss lands
	else:
		if a != "":
			_music_a.stream = load(MUSIC_DIR + a + ".ogg")
			_music_a.play()
		if b != "":
			_music_b.stream = load(MUSIC_DIR + b + ".ogg")
	_apply_music_volume()


## While a boss is alive the run cross-fades to a different level track.
func set_boss(on: bool) -> void:
	if _track != "run" or on == _boss:
		return
	_boss = on
	if _web != null:
		if on and not _web_b_on and _web_b != "":
			_web_b_on = true
			_web.start(_web_b, 0.0)
	elif on and not _music_b.playing:
		_music_b.play()


## Briefly dips the music under a big sound (boss, bomb, death, ...).
func duck() -> void:
	_duck = 1.0


func _process(delta: float) -> void:
	var changed := false
	var target := 1.0 if _boss else 0.0
	if not is_equal_approx(_xf, target):
		_xf = move_toward(_xf, target, delta / CROSSFADE_S)
		changed = true
		if _xf <= 0.0 and _music_b.playing:
			_music_b.stop()
		if _xf <= 0.0 and _web_b_on:
			_web_b_on = false
			_web.stop(_web_b)
	if _duck > 0.0:
		_duck = maxf(0.0, _duck - delta * 2.5)
		changed = true
	if changed:
		_apply_music_volume()


func vibrate(ms: int) -> void:
	# Desktop browsers can't vibrate and log a console error for every call
	# made before the first click (R8: seen in the CrazyGames build).
	if Save.vibration and not (OS.has_feature("web") and UiKit.hover):  # UiKit.hover = a real mouse (Main)
		Input.vibrate_handheld(ms)


func play(name: String, pitch_jitter: float = 0.08, pitch: float = 1.0) -> void:
	if not _sfx_on or not SOUNDS.has(name):
		return
	if name in ["boss", "bomb", "death", "evolve", "mega", "chest_burst"]:
		duck()
	var key: String = GROUP.get(name, name)
	var now := Time.get_ticks_msec()
	if now - int(_last.get(key, -100000)) < int(float(MIN_GAP_MS.get(key, 0)) * gap_mult):
		return
	var budget := maxi(budget_ms, base_budget_ms)
	if budget > 0 and budget_groups.has(key):
		if now - _budget_last < budget:
			return
		_budget_last = now
	_last[key] = now
	plays += 1
	if count_names:
		by_name[key] = int(by_name.get(key, 0)) + 1
	if _players.is_empty():
		return  # not in the tree yet (the test runner calls before _ready)
	var tp := Prof.t()
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = SOUNDS[name]
	p.volume_db = float(VOLUME_DB.get(key, -6.0)) + _sfx_db
	p.pitch_scale = pitch + randf_range(-pitch_jitter, pitch_jitter)
	p.play()
	Prof.add("sfx.play", tp)
