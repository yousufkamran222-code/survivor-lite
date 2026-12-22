class_name RunTimeline
extends Control
## crazygamesv3 W7: the results screen's story strip. A line from 0:00 to the
## end of the run with a mark per moment (evolutions, elites, Outbreaks, the
## Mother Cell, the death or the win), drawn left to right as it appears.

const COLORS := {"evolution": Color("#ffd166"), "elite": Color("#ff9f43"), "outbreak": Color("#b06cff"),
	"boss": Color("#ff5a7a"), "boss_down": Color("#7cff9b"), "end_win": Color("#7cff9b"), "end_loss": Color("#ff5a7a")}
const LEGEND := [["evolution", "Evolution"], ["elite", "Elite"], ["outbreak", "Outbreak"], ["boss", "Mother Cell"]]

var moments: Array = []  # [time, kind]
var length := 300.0
var font: Font
var grow := 1.0  # 0..1: how much of the strip is drawn (animated)


func _init() -> void:
	custom_minimum_size = Vector2(0, 74)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font = ThemeDB.fallback_font


func play(delay: float) -> void:
	grow = 0.0
	var tw := create_tween()
	tw.tween_interval(delay)
	tw.tween_method(func(k: float) -> void:
		grow = k
		queue_redraw(), 0.0, 1.0, 0.9).set_trans(Tween.TRANS_SINE)


func _draw() -> void:
	var x0 := 16.0
	var x1 := size.x - 16.0
	var y := 22.0
	var xe := lerpf(x0, x1, grow)
	draw_line(Vector2(x0, y), Vector2(x1, y), Color(1, 1, 1, 0.15), 4.0)
	draw_line(Vector2(x0, y), Vector2(xe, y), Color(1, 1, 1, 0.5), 4.0)
	for m in moments:
		var x := lerpf(x0, x1, clampf(float(m[0]) / maxf(length, 1.0), 0.0, 1.0))
		if x > xe + 0.5:
			continue
		var c: Color = COLORS.get(str(m[1]), Color.WHITE)
		var r := 9.0 if str(m[1]).begins_with("end") or str(m[1]).begins_with("boss") else 6.0
		draw_circle(Vector2(x, y), r + 2.0, Color(0, 0, 0, 0.6))
		draw_circle(Vector2(x, y), r, c)
	draw_string(font, Vector2(x0, y + 26.0), "0:00", HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.fs(14), Color(1, 1, 1, 0.5))
	draw_string(font, Vector2(x1 - 60.0, y + 26.0), UiKit.fmt_time(length), HORIZONTAL_ALIGNMENT_RIGHT, 60.0, UiKit.fs(14), Color(1, 1, 1, 0.5))
	# Legend under the strip (only kinds that happened).
	var lx := x0 + 60.0
	for l in LEGEND:
		if not moments.any(func(m: Array) -> bool: return str(m[1]) == l[0]):
			continue
		draw_circle(Vector2(lx, y + 41.0), 5.0, COLORS[l[0]])
		draw_string(font, Vector2(lx + 10.0, y + 46.0), str(l[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.fs(14), Color(1, 1, 1, 0.7))
		lx += 24.0 + font.get_string_size(str(l[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.fs(14)).x
