extends SceneTree
## Phase S1 cost report: runs the benchmark fight and prints, per frame,
## where the work goes, in numbers that do not depend on this machine's
## (software) renderer:
##   - our code (sim / view / HUD ms, Prof sections), sounds started per second
##   - draw calls, canvas items, primitives
##   - FILL: screen pixels covered by each layer's quads (what a real GPU pays;
##     transparent quad corners count too), as a multiple of the screen area.
## Run with a fixed frame step so every run plays the identical fight:
##   xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1280x720 \
##     --fixed-fps 60 -s res://tools/sim/bench_cost.gd -- --crazygames
## Options after --: --frames N (measured frames, default 1200);
## --late classic|new runs the late-game fight (maxed, evolved deck; W1);
## --stage N plays campaign stage N (0-4) with its floor, germs and hazards;
## --quality N measures auto-quality tier N (balance.perf.auto_quality);
## --shots DIR saves a screenshot every 300 measured frames (identical fight,
## so before/after shots of a look-neutral change must match pixel for pixel);
## --json PATH also writes the numbers as JSON (QA Q6: tools/qa/perf_guard.py).

var main: Node
var f := 0
var n := 0
var frames := 1200
var wv: WorldView
var hud: Control
var fill := {}  # layer -> summed pixels
var cnt := {}  # layer -> summed sprites (W8)
var dc := 0.0
var objs := 0.0
var prims := 0.0
var sim := 0.0
var view := 0.0
var hudms := 0.0
var plays0 := 0
var labels := {}
var shots := ""
var late := ""
var stage := -1
var qtier := 0
var bullets := 0.0
var fx_kinds := {}  # W8: effects alive per frame, by kind
var fxn := 0.0
var enemies := 0.0
var json_out := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--frames")
	if i >= 0 and i + 1 < args.size():
		frames = int(args[i + 1])
	i = args.find("--late")
	if i >= 0 and i + 1 < args.size():
		late = args[i + 1]
	i = args.find("--stage")
	if i >= 0 and i + 1 < args.size():
		stage = int(args[i + 1])
	i = args.find("--quality")
	if i >= 0 and i + 1 < args.size():
		qtier = int(args[i + 1])
	i = args.find("--json")
	if i >= 0 and i + 1 < args.size():
		json_out = args[i + 1]
	i = args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		shots = args[i + 1]
	main = load("res://scenes/main.tscn").instantiate()
	main.name = "Main"
	root.add_child(main)


func _process(_d: float) -> bool:
	f += 1
	if f == 5:
		seed(77)  # the view's own effects use the global RNG
		main.start_benchmark(late, stage)
		if qtier > 0:
			var tiers: Array = main.bal.perf.auto_quality.tiers
			var k: Dictionary = tiers[mini(qtier, tiers.size() - 1)]
			main.view.set_quality(k)
			root.get_node("Sfx").budget_ms = int(k.get("sound_gap_ms", 0))
		wv = main.view
		hud = main.hud
		for k in ["_splats", "_plague", "_gems", "_shots", "_enemies", "_allies", "_streaks", "_bullets", "_bolt_core", "_bolt_heads", "_dots", "_pops", "_trails", "_rings"]:
			labels[wv.get(k)] = k.trim_prefix("_")
	# Measure once the warm-up is over (Benchmark.WARMUP_S at a fixed 60 fps).
	if f > 5 + int(Benchmark.WARMUP_S * 60) + 30 and n < frames:
		if n == 0:
			plays0 = root.get_node("Sfx").plays
			root.get_node("Sfx").count_names = true
			Prof.reset()
		n += 1
		_sample()
		if shots != "" and n % 300 == 0:
			root.get_viewport().get_texture().get_image().save_png("%s/shot_%04d.png" % [shots, n])
	if n >= frames:
		_report()
		return true
	return f > 60 * 600


func _sample() -> void:
	var screen := Vector2(root.size)
	var stretch := root.get_final_transform().get_scale().x
	var zs := wv.cam_zoom * stretch  # world units -> window pixels
	for b in labels:
		var sb: SpriteBatch = b
		var px := 0.0
		for i in sb.count():
			var s: float = sb._size[i] * zs
			px += s * s  # aspect keeps the area
		if sb.pair_row > 0:
			px *= 2.0  # body + eyes
		fill[labels[b]] = fill.get(labels[b], 0.0) + px
		cnt[labels[b]] = cnt.get(labels[b], 0.0) + sb.rects()
	fill["floor"] = fill.get("floor", 0.0) + screen.x * screen.y
	var bl: BakedLayer = hud._bars_layer
	fill["hud_panel"] = fill.get("hud_panel", 0.0) + bl.region.get_area() * stretch * stretch
	bullets += main.world.b_pos.size()
	fxn += wv.fx_count()
	fx_kinds["dot"] = int(fx_kinds.get("dot", 0)) + wv._pd_pos.size()
	for f in wv.fx:
		fx_kinds[f.kind] = int(fx_kinds.get(f.kind, 0)) + 1
	enemies += main.world.enemy_count()
	dc += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	objs += Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
	prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	var b: Benchmark = main._bench
	if b != null and b.sim_ms.size() > 0:
		sim += b.sim_ms[-1]
		view += b.view_ms[-1]
		hudms += b.hud_ms[-1]


func _report() -> void:
	var screen := float(root.size.x * root.size.y)
	print("COST frames %d at %dx%d | sim %.2f view %.2f hud %.2f ms | sounds %.1f/s | dc %.0f items %.0f prims %.0f" % [
		n, root.size.x, root.size.y, sim / n, view / n, hudms / n, (root.get_node("Sfx").plays - plays0) / (n / 60.0), dc / n, objs / n, prims / n])
	var keys := fill.keys()
	keys.sort_custom(func(a, c): return fill[a] > fill[c])
	var tot := 0.0
	var parts := []
	for k in keys:
		tot += fill[k] / n
		parts.append("%s %.2f" % [k, fill[k] / n / screen])
	print("FILL x screen (quads; immediate draws not counted) total %.2f | %s" % [tot / screen, " ".join(parts)])
	var cparts := []
	var ctot := 0.0
	for k in cnt:
		ctot += cnt[k] / maxf(n, 1)
		cparts.append("%s %d" % [k, roundi(cnt[k] / maxf(n, 1))])
	print("SPRITES per frame (batched layers) total %d | %s" % [roundi(ctot), " ".join(cparts)])
	print(Prof.line(60))
	var sn: Dictionary = root.get_node("Sfx").by_name
	var names := sn.keys()
	names.sort_custom(func(a, c): return sn[a] > sn[c])
	var sp := []
	for k in names:
		sp.append("%s %.1f" % [k, sn[k] / (n / 60.0)])
	var fk: Array = fx_kinds.keys()
	fk.sort_custom(func(a, b): return fx_kinds[a] > fx_kinds[b])
	var fs := PackedStringArray()
	for k in fk:
		fs.append("%s %.1f" % [k, fx_kinds[k] / n])
	print("FX per frame " + " ".join(fs))
	print("COUNTS enemies %.0f bullets %.0f fx %.0f | sounds/s %s" % [enemies / n, bullets / n, fxn / n, " ".join(sp)])
	if json_out != "":
		var out := {
			"frames": n, "size": [root.size.x, root.size.y], "late": late, "quality": qtier,
			"crazygames": main.crazygames,
			"ms": {"sim": sim / n, "view": view / n, "hud": hudms / n},
			"count": {"draw_calls": dc / n, "canvas_items": objs / n, "primitives": prims / n,
				"sprites": ctot, "fx": fxn / n, "enemies": enemies / n, "bullets": bullets / n,
				"sounds_per_s": (root.get_node("Sfx").plays - plays0) / (n / 60.0), "fill": tot / screen},
			"calib_ms": _calibrate(),
		}
		var fa := FileAccess.open(json_out, FileAccess.WRITE)
		fa.store_string(JSON.stringify(out, " "))
		fa.close()


## A fixed pure-GDScript workload (no engine calls): this machine's speed, so a
## guard can compare our code's ms across machines (ms / calib).
func _calibrate() -> float:
	var best := INF
	for r in 5:
		var t := Time.get_ticks_usec()
		var acc := 0.0
		var a := PackedFloat32Array()
		a.resize(4096)
		for k in 60:
			for j in 4096:
				a[j] = a[j] * 0.5 + float(j ^ k) * 0.25
				acc += a[j]
		if acc == -1.0:
			print(acc)
		best = minf(best, (Time.get_ticks_usec() - t) / 1000.0)
	return best
