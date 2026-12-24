class_name ProfileScreen
extends VBoxContainer
## Profile: lifetime stat tiles, a best-run card per mode, and achievements
## with progress bars. Same visual language as the upgrades shop. Read-only;
## everything comes from Save.profile and the data tables.

const TILE_BG := Color("#2a1f4a")

var pal: Dictionary
var data: Dictionary


func setup(palette: Dictionary, game_data: Dictionary, back: Callable, achievements: bool = true) -> void:
	pal = palette
	data = game_data
	var wide := UiKit.wide
	custom_minimum_size = Vector2(1400 if wide else 660, 0)
	add_theme_constant_override("separation", 12)
	var who := "Local profile" if not Online.is_signed_in() else Online.player_name()
	# Where the save lives (no promise of features that aren't built: Play Games comes with M3 step 4).
	var sync := "saved in this browser" if OS.has_feature("web") or GameData.is_crazygames() else "saved on this device"
	add_child(UiKit.header("RECORDS", pal.ui_accent, back, [UiKit.pill("%s  ·  %s" % [who, sync], Color(1, 1, 1, 0.2), 18)] if wide else []))
	# Desktop: numbers and best runs on the left, achievements on the right.
	var lists: Array[VBoxContainer] = []
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	add_child(row)
	for i in (2 if wide and achievements else 1):
		var scroll := DragScroll.new()
		scroll.custom_minimum_size = Vector2(690 if achievements else 1400, 730) if wide else Vector2(660, UiKit.tall(1000, 0.7))
		var list := VBoxContainer.new()
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		list.add_theme_constant_override("separation", 12)
		scroll.add_child(list)
		row.add_child(scroll)
		lists.append(list)
	_lifetime(lists[0])
	_best_runs(lists[0])
	if achievements:
		_achievements(lists[-1])


func _section(text: String) -> Label:
	var l := UiKit.label(text, 24, pal.ui_accent)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	return l


func _fixed(text: String, size: int, col: Color, align: int = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := UiKit.label(text, size, col)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.horizontal_alignment = align
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _lifetime(list: VBoxContainer) -> void:
	var st: Dictionary = Save.profile.stats
	list.add_child(_section("LIFETIME"))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	var tiles := [
		["Runs", str(st.runs)], ["Wins", str(st.wins)], ["Germs killed", str(st.kills)],
		["Time played", UiKit.fmt_time(float(st.time_played))], ["Elites", str(st.elites)], ["Bosses", str(st.bosses)],
		["Evolutions", "%d / %d" % [st.evolved_ids.size(), data.evolutions.size()]], ["Converted", str(st.conversions)], ["Dashes", str(st.dashes)],
		["Gold earned", str(st.gold_earned)], ["Best level", str(st.best_level)], ["Best streak", "x%d" % int(st.get("best_streak", 0))],
	]
	for t in tiles:
		var p := UiKit.panel(TILE_BG, Color(1, 1, 1, 0.06), 16, 10)
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 0)
		v.add_child(_fixed(str(t[1]), 30, pal.text, HORIZONTAL_ALIGNMENT_CENTER))
		v.add_child(_fixed(str(t[0]), 17, Color(pal.text, 0.6), HORIZONTAL_ALIGNMENT_CENTER))
		p.add_child(v)
		grid.add_child(p)
	list.add_child(grid)


func _best_runs(list: VBoxContainer) -> void:
	list.add_child(_section("BEST RUNS"))
	var campaign := GameData.campaign_on(data)
	var modes: Array = data.modes.duplicate()
	if campaign:  # the campaign leads, side modes follow
		modes = modes.filter(func(x: Dictionary) -> bool: return x.id == "classic") + modes.filter(func(x: Dictionary) -> bool: return x.id != "classic")
	for m in modes:
		var r := Save.profile.record(m.id)
		if campaign and m.id != "classic" and int(r.get("runs", 0)) == 0:
			continue  # side modes show once played
		var accent := GameData.color(m.get("color", "#ffd166"))
		var played := int(r.get("runs", 0)) > 0
		var p := UiKit.panel(TILE_BG, Color(accent, 0.6 if played else 0.2), 18, 12)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 14)
		var ic := UpgradeIcon.make(m.get("icon", ""), accent if played else Color(accent, 0.4), 60)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(ic)
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_theme_constant_override("separation", 2)
		v.add_child(_fixed("CAMPAIGN" if campaign and m.id == "classic" else str(m.name).to_upper(), 24, pal.text))
		if played:
			var line := "Score %d  ·  %d kills  ·  %d %s" % [int(r.get("best_score", 0)), int(r.get("best_kills", 0)), int(r.runs), "run" if int(r.runs) == 1 else "runs"]
			if int(r.get(m.get("special", ""), 0)) > 0 and m.special != "best_kills":
				line += "  ·  " + (str(m.special_label) % int(r[m.special])).to_lower()
			var ll := _fixed(line, 18, Color(pal.text, 0.65))
			ll.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART  # big numbers made the row wider than a phone (QA Q1)
			v.add_child(ll)
		else:
			v.add_child(_fixed("Not played yet", 18, Color(pal.text, 0.45)))
		h.add_child(v)
		if played:
			var best := _fixed(UiKit.fmt_time(float(r.get("best_time", 0.0))), 32, accent, HORIZONTAL_ALIGNMENT_RIGHT)
			best.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			h.add_child(best)
		p.add_child(h)
		list.add_child(p)


func _achievements(list: VBoxContainer) -> void:
	var achs: Array = data.online.achievements
	var done_n := achs.filter(func(a: Dictionary) -> bool: return Save.profile.achievements.has(a.id)).size()
	list.add_child(_section("ACHIEVEMENTS  %d / %d" % [done_n, achs.size()]))
	var total := Bar.new()
	total.value = float(done_n) / maxf(achs.size(), 1)
	total.color = pal.ui_accent
	total.custom_minimum_size = Vector2(0, 12)
	list.add_child(total)
	# Done ones first, then by progress.
	var rows := []
	for a in achs:
		rows.append([Save.profile.achievements.has(a.id), Save.profile.achievement_progress(a), a, rows.size()])
	rows.sort_custom(func(x: Array, y: Array) -> bool:  # ties keep the list's own order: easy goals first
		if x[0] != y[0]:
			return x[0]
		return x[1] > y[1] if not is_equal_approx(x[1], y[1]) else x[3] < y[3])
	var flat := Save.profile.flat()
	for row in rows:
		var done: bool = row[0]
		var a: Dictionary = row[2]
		var p := UiKit.panel(TILE_BG, Color(pal.ui_accent, 0.7) if done else Color(1, 1, 1, 0.05), 16, 12)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		var ic := UpgradeIcon.make("trophy", pal.ui_accent if done else Color(1, 1, 1, 0.25), 48)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(ic)
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_theme_constant_override("separation", 4)
		var top := HBoxContainer.new()
		var nm := _fixed(a.name, 22, pal.ui_accent if done else pal.text)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(nm)
		var have := minf(float(flat.get(a.stat, 0)), float(a.goal))
		top.add_child(_fixed("DONE" if done else "%d / %d" % [int(have), int(a.goal)], 18, pal.ui_accent if done else Color(pal.text, 0.6), HORIZONTAL_ALIGNMENT_RIGHT))
		v.add_child(top)
		var ds := UiKit.label(a.desc, 18, Color(pal.text, 0.6))
		ds.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		v.add_child(ds)
		if not done:
			var bar := Bar.new()
			bar.value = float(row[1])
			bar.color = Color(pal.player_nucleus, 0.9)
			bar.custom_minimum_size = Vector2(0, 8)
			v.add_child(bar)
		h.add_child(v)
		p.add_child(h)
		list.add_child(p)


## Rounded progress bar (ignores input so it never blocks drag-scrolling).
class Bar:
	extends Control
	var value := 0.0
	var color := Color.WHITE

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r := size.y / 2.0
		_pill(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.1), r)
		if value > 0.0:
			_pill(Rect2(Vector2.ZERO, Vector2(maxf(size.x * clampf(value, 0.0, 1.0), size.y), size.y)), color, r)

	func _pill(rc: Rect2, c: Color, r: float) -> void:
		draw_rect(Rect2(rc.position + Vector2(r, 0), rc.size - Vector2(r * 2.0, 0)), c)
		draw_circle(rc.position + Vector2(r, r), r, c)
		draw_circle(rc.position + Vector2(rc.size.x - r, r), r, c)
