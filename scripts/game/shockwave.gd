class_name Shockwave
## Soft rings: a bright lip with a band fading inwards (and, on small ones, a
## faint fill), instead of a thin stroke that read as a debug circle. Each
## look is a unit mesh built once; drawing one is a single tinted draw call,
## and only the band is filled (a full-screen ring stays cheap on phones).

const SEGMENTS := 48
const BANDS: Array[float] = [0.1, 0.18, 0.3, 0.45]  # band width as a share of the radius

static var _meshes := {}  # band index * 2 + filled -> ArrayMesh


## `r` is the outer edge. `width` is the line width a plain stroke would have
## had (it picks the band); `filled` adds the faint inside (small rings only).
static func draw(ci: CanvasItem, c: Vector2, r: float, col: Color, width: float = 6.0, filled: bool = false) -> void:
	if r <= 1.0 or col.a <= 0.01:
		return
	var want := width * 3.0 / r
	var best := 0
	for i in BANDS.size():
		if absf(BANDS[i] - want) < absf(BANDS[best] - want):
			best = i
	var id := best * 2 + int(filled)
	var m: ArrayMesh = _meshes.get(id)
	if m == null:
		m = _build(BANDS[best], filled)
		_meshes[id] = m
	ci.draw_mesh(m, null, Transform2D(Vector2(r, 0), Vector2(0, r), c), col)


static func _build(band: float, filled: bool) -> ArrayMesh:
	# [radius, alpha] from the inside out.
	var profile := [[1.0 - band, 0.0], [1.0 - band * 0.55, 0.22], [1.0 - band * 0.22, 0.6], [1.0 - band * 0.1, 1.0], [1.0 - band * 0.03, 0.85], [1.0 + band * 0.08, 0.0]]
	if filled:
		profile = [[0.0, 0.03], [(1.0 - band) * 0.6, 0.06], [1.0 - band, 0.16]] + profile.slice(1)
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var n := profile.size()
	for s in SEGMENTS:
		var d := Vector2.from_angle(TAU * s / SEGMENTS)
		for p in profile:
			pts.append(d * float(p[0]))
			cols.append(Color(1, 1, 1, float(p[1])))
	for s in SEGMENTS:
		var a := s * n
		var b := ((s + 1) % SEGMENTS) * n
		for q in n - 1:
			idx.append_array([a + q, a + q + 1, b + q + 1, a + q, b + q + 1, b + q])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = pts
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
