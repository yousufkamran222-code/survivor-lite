class_name ModeSelect
extends VBoxContainer
## crazygamesv3 W2: the desktop Mode Select (PLAY on the landscape menu hub).
## Every mode as a big card side by side (locked ones say what opens them),
## Virulence as a row of 10 level buttons under the chosen mode with what the
## level adds, then BACK / START. Picking a card or a level saves it right
## away (Save.mode, Profile.set_virulence), like the phone carousel does.
## main.gd only creates this node and starts the run.

var data: Dictionary
var pal: Dictionary
var ids: Array = []  # modes in unlock order (+ "prologue" once played)
var sel := ""
var on_back: Callable
var on_start: Callable  # (id: String) -> void
var _body: VBoxContainer


func setup(game_data: Dictionary, palette: Dictionary, mode_ids: Array, chosen: String, back: Callable, start: Callable) -> void:
	data = game_data
	pal = palette
	ids = mode_ids
	sel = chosen if ids.has(chosen) else str(ids[0])
	on_back = back
	on_start = start
	add_theme_constant_override("separation", 22)
	alignment = BoxContainer.ALIGNMENT_CENTER
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 22)
	add_child(_body)
	_build(true)


func _open(id: String) -> bool:
	return id == "prologue" or Onboarding.unlocked(data, Save.profile, id)


func _mode(id: String) -> Dictionary:
	for m in data.modes:
		if m.id == id:
			return m
	return {}


func _accent(id: String) -> Color:
	return Color("#ff7ac8") if id == "prologue" else GameData.color(_mode(id).get("color", "#ffd166"))


func _build(animate: bool) -> void:
	UiKit.clear(_body)
	var title := UiKit.display(UiKit.label("CHOOSE YOUR MODE", 60, pal.ui_accent), 12)
	_body.add_child(title)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 18)
	var k := 0
	for id in ids:
		var c := _card(str(id))
		row.add_child(c)
		if animate:
			UiKit.fade_in(c, 0.05 * k)
		k += 1
	_body.add_child(row)
	var vir := _virulence()
	if vir != null:
		_body.add_child(vir)
	var bottom := HBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom.add_theme_constant_override("separation", 20)
	var back := UiKit.button("BACK", func() -> void: on_back.call(), 88)
	back.custom_minimum_size.x = 240
	bottom.add_child(back)
	var open := _open(sel)
	var go := UiKit.button("START" if open else "LOCKED", func() -> void:
		if _open(sel):
			on_start.call(sel)
		else:
			Sfx.play("deny", 0.0), 104, "primary" if open else "secondary")
	go.custom_minimum_size.x = 460
	go.add_theme_font_size_override("font_size", UiKit.fs(48))
	go.disabled = not open
	go.set_meta("nav_id", "mode_start")
	bottom.add_child(KeyNav.first(go))
	_body.add_child(bottom)
	if animate:
		UiKit.fade_in(bottom, 0.25)


func _card(id: String) -> Button:
	var prologue := id == "prologue"
	var m := _mode(id)
	var open := _open(id)
	var chosen := id == sel
	var accent := _accent(id)
	var b := Button.new()
	b.custom_minimum_size = Vector2(272, 330)
	b.set_meta("nav_id", "mode_" + id)
	var sb := UiKit.card(Color("#33265f") if chosen else (Color("#251c45") if open else Color("#1b1533")), accent if chosen else (Color(accent, 0.35) if open else Color(1, 1, 1, 0.08)), 26, 16)
	sb.set_border_width_all(5 if chosen else 2)
	var sbh := sb.duplicate()
	sbh.bg_color = sb.bg_color.lightened(0.06)
	for st in ["normal", "focus"]:
		b.add_theme_stylebox_override(st, sb)
	b.add_theme_stylebox_override("hover", sbh)
	b.add_theme_stylebox_override("pressed", sbh)
	UiKit.press_feedback(b)
	if UiKit.hover:
		UiKit.hover_feedback(b)
	b.pressed.connect(func() -> void: _pick(id))
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 14.0
	v.offset_right = -14.0
	v.offset_top = 18.0
	v.offset_bottom = -14.0
	v.add_theme_constant_override("separation", 8)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var ic := UpgradeIcon.make("trophy" if prologue else (str(m.get("icon", "")) if open else "lock"), accent if open else Color(0.55, 0.5, 0.7), 104)
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(ic)
	var name := str(data.onboarding.prologue.get("name", "Patient Zero")) if prologue else str(m.get("name", id))
	var nm := UiKit.display(UiKit.label(name.to_upper(), 34, Color.WHITE if open else Color(1, 1, 1, 0.5)), 8)
	nm.autowrap_mode = TextServer.AUTOWRAP_OFF
	nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(nm)
	var line := "Replay the intro. Beat your score for a medal." if prologue else str(m.get("desc", ""))
	var dl := UiKit.label(line if open else Onboarding.unlock_text(data, Save.profile, id), 18, Color(1, 1, 1, 0.75) if open else Color("#ff9a9a"))
	dl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(dl)
	var rec := _record_line(id)
	if rec != "":
		var rl := UiKit.label(rec, 18, accent)
		rl.add_theme_font_override("font", UiKit.display_font())
		rl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(rl)
	if not prologue and Onboarding.is_new(Save.profile, id):
		var nb := UiKit.chip("NEW", Color("#ff5a7a"), Color.WHITE, 15)
		nb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		nb.position = Vector2(14, 12)
		b.add_child(nb)
	return b


## Best time / medal / cleared Virulence, as on the phone card.
func _record_line(id: String) -> String:
	if id == "prologue":
		var pc: Dictionary = data.onboarding.prologue
		var best := int(Save.profile.record("prologue").get("best_score", 0))
		var medal := Onboarding.medal(pc, best)
		return "%s medal  ·  %d" % [str(medal.name), best] if not medal.is_empty() else "Best %d" % best
	if not _open(id):
		return ""
	var m := _mode(id)
	var rec := Save.profile.record(id)
	if int(rec.get("runs", 0)) == 0:
		return "Not played yet"
	var s := "Best %s" % UiKit.fmt_time(float(rec.get("best_time", 0.0)))
	if rec.has(m.get("special", "")) and int(rec[m.special]) > 0:
		s = str(m.special_label) % int(rec[m.special])
	var cleared := Save.profile.virulence_cleared(id)
	if cleared > 0:
		s += "  ·  V%d" % cleared
	return s


func _pick(id: String) -> void:
	if not _open(id):
		Sfx.play("deny", 0.0)
		sel = id  # show its lock and what opens it
		_build(false)
		return
	if id == sel:  # a second click on the chosen card starts it
		on_start.call(id)
		return
	sel = id
	if id != "prologue":
		Save.mode = id
		Onboarding.mark_opened(Save.profile, id)
		Save.write()
	Sfx.play("click", 0.0, 1.1)
	_build(false)


## The 10 Virulence levels as buttons (locked ones dim) and what the chosen
## level adds. Hidden for Patient Zero, locked modes and before the first win.
func _virulence() -> Control:
	if sel == "prologue" or not _open(sel) or not Onboarding.unlocked(data, Save.profile, "virulence"):
		return null
	var prof := Save.profile
	var cur := prof.virulence_selected(sel)
	var top := prof.virulence_unlocked(sel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	var head := UiKit.display(UiKit.label("%s %d" % [str(data.difficulty.name).to_upper(), cur], 36, Color("#ff5a7a") if cur > 1 else pal.ui_accent), 8)
	box.add_child(head)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	for lv in range(1, Profile.MAX_VIRULENCE + 1):
		var unlocked := lv <= top
		var b := Button.new()
		b.text = str(lv) if unlocked else ""
		b.custom_minimum_size = Vector2(64, 64)
		b.set_meta("nav_id", "vir_%d" % lv)
		UiKit.style_button(b, "primary" if lv == cur else "secondary", 28)
		UiKit.press_feedback(b)
		if not unlocked:
			b.modulate = Color(1, 1, 1, 0.4)
			var ic := UpgradeIcon.make("lock", Color(0.8, 0.75, 0.95), 30)
			ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			ic.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
			ic.position = Vector2(17, 13)
			b.add_child(ic)
		b.pressed.connect(func() -> void:
			if not unlocked:
				Sfx.play("deny", 0.0)
				return
			prof.set_virulence(sel, lv)
			Save.write()
			Sfx.play("click", 0.0, 1.0 + 0.04 * lv)
			_build(false))
		row.add_child(b)
	box.add_child(row)
	var info := UiKit.label(virulence_info(data, sel, cur, top), 20, Color(pal.text, 0.75))
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART  # W6: the curveball line can be long
	info.custom_minimum_size = Vector2(560, 0)
	box.add_child(info)
	return box


## crazygamesv3 W6: the curveball this level adds and how many stack ("" when none).
static func curveball_text(d: Dictionary, mode_id: String, sel: int) -> String:
	if not bool(d.difficulty.get("curveballs_on", false)):
		return ""
	var ids := GameData.curveballs_at(d, sel, mode_id)
	if ids.is_empty():
		return ""
	var lv_id := str(d.difficulty.levels[sel - 1].get("curveball", ""))
	var out := ""
	if ids.has(lv_id):
		out = "\nNew rule: %s (%s)" % [str(d.difficulty.curveballs[lv_id].name), str(d.difficulty.curveballs[lv_id].desc)]
	if ids.size() > 1:
		var names := []
		for id in ids:
			if id != lv_id:
				names.append(str(d.difficulty.curveballs[id].name))
		out += "  ·  also: " + ", ".join(names)
	return out


## One line on what a Virulence level adds (the phone pill has its own shorter line).
static func virulence_info(d: Dictionary, mode_id: String, sel: int, top: int) -> String:
	var info := "Standard game"
	if sel > 1:
		var lv: Dictionary = d.difficulty.levels[sel - 1]
		var base_dd: Dictionary = GameData.apply_mode(d, mode_id).balance.get("difficulty", {})
		var dd: Dictionary = GameData.apply_virulence(GameData.apply_mode(d, mode_id), sel).balance.difficulty
		info = "%s: %s  ·  germs x%.1f HP  ·  +%d%% gold" % [str(lv.name), str(lv.get("desc", "")), float(dd.enemy_hp_mult) / float(base_dd.get("enemy_hp_mult", 1.0)), roundi((float(dd.gold_mult) - 1.0) * 100.0)]
		info += curveball_text(d, mode_id, sel)
	if sel == top and top < Profile.MAX_VIRULENCE and Save.profile.virulence_cleared(mode_id) < top:
		info += "  ·  win to unlock %d" % (top + 1)
	return info
