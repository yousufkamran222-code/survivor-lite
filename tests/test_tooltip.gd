extends TestCase
## QA Q5: a desktop hover tip opens beside its control, never over it (Godot's
## own tooltip opened at the mouse, on top of the hovered tile), and inside
## the window, wherever the control sits.


func test_tip_never_covers_its_control() -> void:
	for vp in [Vector2(1280, 720), Vector2(1920, 1080), Vector2(720, 1280)]:
		for ts in [Vector2(300, 58), Vector2(560, 89)]:
			for sz in [Vector2(190, 240), Vector2(150, 96), Vector2(180, vp.y * 0.6)]:
				for spot in [Vector2(10, 10), Vector2(vp.x - sz.x - 10, 10), Vector2((vp.x - sz.x) / 2, (vp.y - sz.y) / 2),
						Vector2(10, vp.y - sz.y - 10), Vector2(vp.x - sz.x - 10, vp.y - sz.y - 10)]:
					var r := Rect2(spot, sz)
					var tip := Rect2(UiKit.tip_pos(r, ts, vp), ts)
					check(not tip.intersects(r.grow(-1)), "tip %s covers its control %s (window %s)" % [tip, r, vp])
					check(Rect2(Vector2.ZERO, vp).encloses(tip), "tip %s outside the window %s" % [tip, vp])


func test_tip_prefers_below_then_above() -> void:
	var vp := Vector2(1280, 720)
	var ts := Vector2(300, 58)
	var below := UiKit.tip_pos(Rect2(500, 100, 190, 240), ts, vp)
	check(below.y >= 340.0, "under a tile with room below: %s" % below)
	var above := UiKit.tip_pos(Rect2(500, 450, 190, 240), ts, vp)
	check(above.y + ts.y <= 450.0, "above a tile at the bottom: %s" % above)
	var side := UiKit.tip_pos(Rect2(20, 15, 180, 690), ts, vp)
	check(side.x >= 208.0, "beside a window-tall tile: %s" % side)


func test_no_tip_on_touch() -> void:
	var h := UiKit.hover
	UiKit.hover = false
	var c := Button.new()
	UiKit.tip(c, "x")
	check(not c.has_meta("ui_tip"), "no tip without a mouse")
	c.free()
	UiKit.hover = h
