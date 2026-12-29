class_name SpriteBatch
extends Node2D
## Draws many copies of one texture cheaply: every sprite is a textured rect
## from the same texture, which the Compatibility renderer merges into very
## few draw calls (far cheaper than draw_circle per shape). Per-sprite colour
## tints the white texture. Rotation is approximated by picking one of
## `directions` pre-rotated frames laid out horizontally in the texture.
## (MultiMesh was tried first but did not render in the WebGL build.)
## Each frame: begin(), add(...) per sprite, commit().

var tex: Texture2D
var directions := 1
var _frame_w := 0.0
var _frame_h := 0.0
var _pos := PackedVector2Array()
var _size := PackedFloat32Array()
var _col := PackedColorArray()
var _dir := PackedInt32Array()
var _asp := PackedFloat32Array()  # width/height stretch (1 = square); see add()
var _row := PackedInt32Array()  # atlas row per sprite (setup rows > 1: e.g. one row per germ type)
var _tail := PackedVector2Array()  # W8: streak entries (aspect < 0) run from _tail to _pos
var _qp := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
var _qc := PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE])
var _qu := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
var _n := 0
var _cap := 0
## > 0: every sprite is a pair (add_pair): the frame itself, then the one
## `pair_row` rows further down on top of it in its own colour (a germ's body,
## then its eyes). One set of maths for the two rects.
var pair_row := 0
var _col2 := PackedColorArray()


func setup(texture: Texture2D, capacity: int, dirs: int = 1, rows: int = 1) -> void:
	tex = texture
	directions = dirs
	_frame_w = texture.get_width() / float(dirs)
	_frame_h = texture.get_height() / float(maxi(rows, 1))
	_row.resize(capacity)
	_cap = capacity
	_pos.resize(capacity)
	_size.resize(capacity)
	_col.resize(capacity)
	_dir.resize(capacity)
	_asp.resize(capacity)
	_tail.resize(capacity)


func use_pairs(row: int) -> void:
	pair_row = row
	_col2.resize(_cap)


func begin() -> void:
	_n = 0


## size = on-screen width in pixels; rot = radians (frame 0 faces +x);
## aspect > 1 stretches the sprite wide and squashes it short (area kept),
## < 1 the other way (hit squash: axis-aligned, so it stays one rect).
func add(pos: Vector2, size: float, c: Color, rot: float = 0.0, aspect: float = 1.0, row: int = 0) -> void:
	if _n >= _cap:
		return
	_row[_n] = row
	_pos[_n] = pos
	_size[_n] = size
	_col[_n] = c
	_asp[_n] = aspect
	if directions > 1:
		_dir[_n] = posmod(roundi(rot / TAU * directions), directions)
	else:
		_dir[_n] = 0
	_n += 1


## A body and its details at once (after use_pairs; then every sprite of the
## batch must come through here).
func add_pair(pos: Vector2, size: float, c: Color, c2: Color, rot: float, aspect: float, row: int) -> void:
	if _n >= _cap:
		return
	_row[_n] = row
	_pos[_n] = pos
	_size[_n] = size
	_col[_n] = c
	_col2[_n] = c2
	_asp[_n] = aspect
	_dir[_n] = posmod(roundi(rot / TAU * directions), directions)
	_n += 1


## W8: one comet streak (a single quad) from `tail` to `head`, `width` wide,
## using the left half of the texture (a disc gives a round, bright head end
## that tapers to nothing at the tail), coloured `c` at the head and fading
## to clear at the tail. Replaces a chain of overlapping discs (one sprite
## instead of ~9 per evolved bolt). Order with add() is kept.
func add_streak(head: Vector2, tail: Vector2, width: float, c: Color) -> void:
	if _n >= _cap:
		return
	_pos[_n] = head
	_tail[_n] = tail
	_size[_n] = width
	_col[_n] = c
	_asp[_n] = -1.0
	_row[_n] = 0
	_dir[_n] = 0
	_n += 1


func commit() -> void:
	queue_redraw()


func count() -> int:
	return _n


func rects() -> int:
	return _n * (2 if pair_row > 0 else 1)


## CPU ms spent recording sprite draws since the view last read it (all
## batches together; added to the view's cost in the benchmark/readout).
static var draw_ms := 0.0


func _draw() -> void:
	var t0 := Time.get_ticks_usec()
	if pair_row > 0:
		_draw_pairs()
	else:
		_draw_sprites()
	draw_ms += (Time.get_ticks_usec() - t0) / 1000.0


func _draw_pairs() -> void:
	var fw := _frame_w
	var fh := _frame_h
	var down := pair_row * fh
	for i in _n:
		var s := _size[i]
		var a := _asp[i]
		var w := s * a
		var h := s / a
		var p := _pos[i]
		var at := Rect2(p.x - w * 0.5, p.y - h * 0.5, w, h)
		var src := Rect2(_dir[i] * fw, _row[i] * fh, fw, fh)
		draw_texture_rect_region(tex, at, src, _col[i])
		src.position.y += down
		draw_texture_rect_region(tex, at, src, _col2[i])


func _draw_sprites() -> void:
	for i in _n:
		var s := _size[i]
		var a := _asp[i]
		if a == 1.0:
			draw_texture_rect_region(tex, Rect2(_pos[i].x - s * 0.5, _pos[i].y - s * 0.5, s, s),
				Rect2(_dir[i] * _frame_w, _row[i] * _frame_h, _frame_w, _frame_h), _col[i])
			continue
		if a < 0.0:  # a streak (add_streak)
			var hd := _pos[i]
			var tl := _tail[i]
			var along := hd - tl
			var side := Vector2(-along.y, along.x).normalized() * (s * 0.5)
			_qp[0] = tl - side
			_qp[1] = hd - side
			_qp[2] = hd + side
			_qp[3] = tl + side
			var c := _col[i]
			var c0 := Color(c, 0.0)
			_qc[0] = c0
			_qc[1] = c
			_qc[2] = c
			_qc[3] = c0
			var u0 := 0.0
			var u1 := 0.5
			_qu[0] = Vector2(u0, 0.0)
			_qu[1] = Vector2(u1, 0.0)
			_qu[2] = Vector2(u1, 1.0)
			_qu[3] = Vector2(u0, 1.0)
			draw_primitive(_qp, _qc, _qu, tex)
			continue
		var w := s * a
		var h := s / a
		draw_texture_rect_region(tex, Rect2(_pos[i].x - w * 0.5, _pos[i].y - h * 0.5, w, h),
			Rect2(_dir[i] * _frame_w, _row[i] * _frame_h, _frame_w, _frame_h), _col[i])
