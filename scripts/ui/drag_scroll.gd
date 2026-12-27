class_name DragScroll
extends ScrollContainer
## Vertical list you scroll by dragging anywhere on it (finger or mouse),
## with a little momentum, like a phone list. The plain ScrollContainer only
## drag-scrolls on touch devices and only if no button swallows the press,
## so lists of buttons could only be moved with the thin scroll bar.
## Buttons inside must use MOUSE_FILTER_PASS so presses reach this container,
## and should ignore their press when `was_dragged()` is true.

const DEADZONE := 12.0
const FRICTION := 4.0  # momentum decay per second (lower = longer glide)

var _pressing := false
var _dragging := false
var _last_y := 0.0
var _start_y := 0.0
var _vel := 0.0  # px/s, positive = content moves down
var _last_us := 0  # time of the last drag event (fling speed from real event timing)
var _fade: Control


func _init() -> void:
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# Keep a slim bar as a "there's more" hint, not as the way to scroll.
	var grab := StyleBoxFlat.new()
	grab.bg_color = Color(1, 1, 1, 0.28)
	grab.set_corner_radius_all(3)
	grab.content_margin_left = 3
	grab.content_margin_right = 3
	var bar := get_v_scroll_bar()
	for s in ["grabber", "grabber_highlight", "grabber_pressed"]:
		bar.add_theme_stylebox_override(s, grab)
	bar.add_theme_stylebox_override("scroll", StyleBoxEmpty.new())
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_watch(self)
	# While there is more below, the last rows melt away instead of being
	# sliced mid-card (an internal child: the scroll container doesn't lay it out).
	_fade = Fade.new()
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade, false, Node.INTERNAL_MODE_BACK)


class Fade extends Control:
	const H := 56.0

	func _draw() -> void:
		var bg := Color(0.05, 0.09, 0.15, 0.94)
		draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(size.x, 0), Vector2(size.x, H), Vector2(0, H)]),
			PackedColorArray([Color(bg, 0.0), Color(bg, 0.0), bg, bg]))


func _place_fade() -> void:
	var bar := get_v_scroll_bar()
	var more := bar.max_value - bar.page - bar.value > 8.0
	_fade.visible = more
	if more:
		var at := Rect2(0, size.y - Fade.H, size.x - (bar.size.x if bar.visible else 0.0), Fade.H)
		if _fade.position != at.position or _fade.size != at.size:
			_fade.position = at.position
			_fade.size = at.size
			_fade.queue_redraw()


## Cards built from panels (PanelContainer, Panel, icons) stop presses by
## default, so a finger on them never reached this list (ARSENAL and
## Abilities couldn't be scrolled on phones). Every non-interactive control
## added anywhere inside lets presses through; buttons, sliders and text
## fields keep theirs (buttons already use PASS).
func _watch(n: Node) -> void:
	if n != self:
		_let_through(n)
	if not n.child_entered_tree.is_connected(_watch):
		n.child_entered_tree.connect(_watch)
	for c in n.get_children():
		_watch(c)


static func _let_through(n: Node) -> void:
	if not (n is Control) or n is BaseButton or n is Range or n is LineEdit or n is TextEdit or n is ScrollContainer:
		return
	if n.mouse_filter == Control.MOUSE_FILTER_STOP:
		n.mouse_filter = Control.MOUSE_FILTER_PASS


## True while a press that moved far enough to count as a scroll is being released.
func was_dragged() -> bool:
	return _dragging


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_pressing = true
			_dragging = false
			_start_y = e.global_position.y
			_last_y = _start_y
			_last_us = Time.get_ticks_usec()
			_vel = 0.0
		else:
			_pressing = false
			set_deferred("_dragging", false)  # after this release's own `pressed`: Enter on a tile is no drag (B-032)
			# A finger that stopped before lifting shouldn't fling.
			if (Time.get_ticks_usec() - _last_us) > 80000:
				_vel = 0.0
		accept_event()  # handled here, so the built-in touch drag doesn't double up
	elif e is InputEventMouseMotion and _pressing:
		var y: float = e.global_position.y
		if not _dragging and absf(y - _start_y) > DEADZONE:
			_dragging = true
			_last_y = y
		if _dragging:
			var dy := y - _last_y
			_last_y = y
			_scroll_by(-dy)
			var now := Time.get_ticks_usec()
			var dt := clampf((now - _last_us) / 1000000.0, 1.0 / 240.0, 0.1)
			_last_us = now
			_vel = lerpf(_vel, dy / dt, 0.35)
		accept_event()
	elif e is InputEventScreenDrag or e is InputEventScreenTouch:
		accept_event()  # emulated mouse events above do the work


func _process(delta: float) -> void:
	if is_visible_in_tree():
		_place_fade()
	if _pressing or absf(_vel) < 20.0:
		return
	_scroll_by(-_vel * delta)
	_vel *= exp(-FRICTION * delta)


func _scroll_by(px: float) -> void:
	var bar := get_v_scroll_bar()
	var before := bar.value
	bar.value = clampf(bar.value + px, bar.min_value, maxf(bar.min_value, bar.max_value - bar.page))
	if is_equal_approx(before, bar.value):
		_vel = 0.0
