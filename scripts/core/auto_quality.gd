class_name AutoQuality
extends RefCounted
## crazygamesv3 W1: automatic quality. Fed the real time between frames in a
## run; when the game can't keep its frame rate for `down_s` it steps one
## tier down (fewer effect particles, hit sparks, shorter evolved-bolt tails,
## fewer repeated hit/pickup sounds), and when there is clear headroom for
## `up_s` it steps back up. Tier 0 = the full look (what every machine that
## keeps up sees). "Headroom" is within a few percent of the budget: a
## screen-synced browser never runs faster than its refresh, so waiting for
## faster frames meant one bad patch stuck for the whole session. If stepping
## up doesn't hold, it stays down until the next run. Presentation only: World and the sims never read it.
## Numbers in balance.perf.auto_quality.

var cfg: Dictionary
var tier := 0
var ema := 0.0  # smoothed frame time (ms)
var _over := 0.0  # seconds the smoothed frame time has been over budget
var _under := 0.0  # seconds with clear headroom
var _since_up := INF  # seconds since it last stepped back up
var _held := false  # stepping up didn't hold: stay down for this run


func _init(config: Dictionary) -> void:
	cfg = config


func tiers() -> Array:
	return cfg.get("tiers", [{}])


## The knobs of the current tier (missing keys = 1.0 / today's look).
func knobs() -> Dictionary:
	var t: Array = tiers()
	return t[clampi(tier, 0, t.size() - 1)]


## One rendered frame of `frame_ms` with a budget of `target_ms` (1000 / the
## frame cap). Returns true when the tier changed.
func feed(frame_ms: float, target_ms: float) -> bool:
	if not bool(cfg.get("enabled", true)) or target_ms <= 0.0:
		return false
	if frame_ms <= 0.0 or frame_ms > float(cfg.get("ignore_ms", 100.0)):
		return false  # a hitch or a background tab: not the steady load
	var a := float(cfg.get("ema", 0.05))
	ema = frame_ms if ema <= 0.0 else lerpf(ema, frame_ms, a)
	var s := frame_ms / 1000.0
	_since_up += s
	if ema > target_ms * float(cfg.get("over", 1.2)):
		_over += s
		_under = 0.0
	elif ema < target_ms * float(cfg.get("under", 0.8)):
		_under += s
		_over = 0.0
	else:
		_over = 0.0
		_under = 0.0
	if _over >= float(cfg.get("down_s", 2.0)) and tier < tiers().size() - 1:
		tier += 1
		if _since_up < float(cfg.get("bounce_s", 30.0)):
			_held = true
		_over = 0.0
		ema = target_ms  # judge the new tier on its own frames
		return true
	if _under >= float(cfg.get("up_s", 10.0)) and tier > 0 and not _held:
		_since_up = 0.0
		tier -= 1
		_under = 0.0
		return true
	return false


func reset() -> void:
	tier = 0
	ema = 0.0
	_over = 0.0
	_under = 0.0
	_since_up = INF
	_held = false
