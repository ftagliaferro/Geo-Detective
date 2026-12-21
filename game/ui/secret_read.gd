## The hidden message of a room (ADR-0021) and the four ways to read it:
##   rub    — the notepad keeps the marks of the torn-off page: rub it with the pencil;
##   pieces — a torn note: drag the four pieces back into place;
##   uv     — invisible ink on the chart: sweep it with the UV torch;
##   phone  — a locked phone: the grease smudges give away the pattern, trace it.
## Each emits `revealed` once; reveal() finishes it at once (tests).
extends RefCounted

const Style = preload("res://ui/style.gd")
const Fx = preload("res://ui/fx.gd")
const Sfx = preload("res://ui/sfx.gd")


static func make(kind: String, text: String, compact: bool) -> Control:
	var c: Control
	match kind:
		"pieces":
			c = TornNote.new()
			c.custom_minimum_size = Vector2(0, 150 if compact else 176)
		"uv":
			c = UvChart.new()
			c.custom_minimum_size = Vector2(0, 112 if compact else 132)
		"phone":
			c = PhoneLock.new()
			c.custom_minimum_size = Vector2(0, 190 if compact else 210)
		_:
			c = RubPad.new()
			c.custom_minimum_size = Vector2(0, 96 if compact else 120)
	c.set("text", text)
	return c


static func _pointer(event: InputEvent) -> Dictionary:
	# Mouse events only: on phones Godot turns touches into mouse events too.
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		return {"pos": event.position, "down": event.pressed, "up": not event.pressed}
	if event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		return {"pos": event.position, "drag": true}
	return {}


## Notepad: the page under the one the thief tore off keeps the marks. Rub it to read.
class RubPad extends Control:
	signal revealed
	const COLS := 14
	const ROWS := 4
	var text := ""
	var _done := false
	var _cells := {}

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		size_flags_horizontal = Control.SIZE_EXPAND_FILL

	func _gui_input(event: InputEvent) -> void:
		if _done:
			return
		var p := Vector2.INF
		if event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			p = event.position
		elif event is InputEventScreenDrag or (event is InputEventMouseButton and event.pressed) or (event is InputEventScreenTouch and event.pressed):
			p = event.position
		if p == Vector2.INF:
			return
		accept_event()
		var cw := size.x / COLS
		var ch := size.y / ROWS
		for dx in range(-1, 2):
			for dy in range(-1, 1):
				var cx := int(p.x / cw) + dx
				var cy := int(p.y / ch) + dy
				if cx >= 0 and cx < COLS and cy >= 0 and cy < ROWS:
					_cells[Vector2i(cx, cy)] = true
		queue_redraw()
		if _cells.size() >= int(COLS * ROWS * 0.6):
			reveal()

	func reveal() -> void:
		if _done:
			return
		_done = true
		queue_redraw()
		revealed.emit()

	func _draw() -> void:
		var paper := Color("fff8c8")
		draw_rect(Rect2(Vector2.ZERO, size), paper)
		var cw := size.x / COLS
		var ch := size.y / ROWS
		if not _done:
			for k in _cells:
				draw_rect(Rect2(Vector2(k.x * cw, k.y * ch), Vector2(cw + 1, ch + 1)), Color(0.55, 0.55, 0.58, 0.55))
		var f := Style.font("mono")
		draw_multiline_string(f, Vector2(10, 22), text, HORIZONTAL_ALIGNMENT_LEFT, size.x - 20, 15, 4, Color("2a2a2a") if _done else Color("f7f7f7"))
		if not _done:
			for x in range(COLS):
				for y in range(ROWS):
					if not _cells.has(Vector2i(x, y)):
						draw_rect(Rect2(Vector2(x * cw, y * ch), Vector2(cw + 1, ch + 1)), paper)
		for i in range(1, 5):
			draw_line(Vector2(0, size.y * i / 5.0), Vector2(size.x, size.y * i / 5.0), Color(0.4, 0.5, 0.8, 0.25), 1.0)
		if not _done:
			var covered := _cells.size() / float(COLS * ROWS)
			draw_string(Style.font("ui_bold"), Vector2(8, size.y - 8), "✎ %d%%" % mini(100, int(covered * 100 / 0.6)), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.3, 0.3, 0.3, 0.7))


## A note torn in four: drag each piece back into the dashed frame.
class TornNote extends Control:
	signal revealed
	var text := ""
	var _done := false
	var _pieces: Array = []      # {poly (note coords), pos (offset from home), rot, placed}
	var _grab := -1
	var _note := Rect2()
	var _vp: SubViewport
	var _bg: ColorRect
	var _label: Label

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		resized.connect(_layout)

	func _ready() -> void:
		_vp = SubViewport.new()
		_vp.transparent_bg = false
		_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(_vp)
		_bg = ColorRect.new()
		_bg.color = Color("fbf6ea")
		_vp.add_child(_bg)
		_label = Label.new()
		_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_label.add_theme_font_override("font", Style.font("mono"))
		_label.add_theme_font_size_override("font_size", 14)
		_label.add_theme_color_override("font_color", Color("23324a"))
		_vp.add_child(_label)
		_layout()

	func _layout() -> void:
		if _vp == null or size.x < 10:
			return
		var w := minf(size.x * 0.56, 300.0)
		_note = Rect2(Vector2(6, 6), Vector2(w, size.y - 12))
		_vp.size = Vector2i(int(_note.size.x), int(_note.size.y))
		_bg.position = Vector2.ZERO
		_bg.size = _note.size
		_label.position = Vector2(12, 8)
		_label.size = _note.size - Vector2(24, 16)
		_label.text = text
		_cut()
		queue_redraw()

	## Four pieces along two zigzag tears that cross in the middle.
	func _cut() -> void:
		var w := _note.size.x
		var h := _note.size.y
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(text)
		var vu: Array = []    # vertical tear, top half (top -> centre)
		var vl: Array = []    # bottom half (centre -> bottom)
		for i in range(4):
			vu.append(Vector2(w / 2.0 + (rng.randf_range(-9, 9) if i > 0 else rng.randf_range(-6, 6)), h / 2.0 * i / 3.0))
		vu[3] = Vector2(w / 2.0, h / 2.0)
		vl.append(vu[3])
		for i in range(1, 4):
			vl.append(Vector2(w / 2.0 + rng.randf_range(-9, 9), h / 2.0 + h / 2.0 * i / 3.0))
		vl[3].y = h
		var hl: Array = []    # horizontal tear, left half (left -> centre)
		var hr: Array = []    # right half (centre -> right)
		for i in range(4):
			hl.append(Vector2(w / 2.0 * i / 3.0, h / 2.0 + rng.randf_range(-7, 7)))
		hl[3] = Vector2(w / 2.0, h / 2.0)
		hr.append(hl[3])
		for i in range(1, 4):
			hr.append(Vector2(w / 2.0 + w / 2.0 * i / 3.0, h / 2.0 + rng.randf_range(-7, 7)))
		hr[3].x = w
		var polys: Array = []
		var hl_rev := hl.duplicate()
		hl_rev.reverse()
		polys.append([Vector2(0, 0)] + vu + hl_rev.slice(1))                       # top left
		polys.append(vu + hr.slice(1) + [Vector2(w, 0)])                          # top right
		polys.append(hl + vl.slice(1) + [Vector2(0, h)])                          # bottom left
		var vl_rev := vl.duplicate()
		vl_rev.reverse()
		polys.append(hr + [Vector2(w, h)] + vl_rev.slice(0, vl_rev.size() - 1))  # bottom right
		var spots := [Vector2(0.80, 0.28), Vector2(0.70, 0.74), Vector2(0.92, 0.66), Vector2(0.86, 0.22)]
		var order := [2, 0, 3, 1]
		var keep_placed := _pieces.size() == 4
		var old := _pieces.duplicate()
		_pieces.clear()
		for k in range(4):
			var poly := PackedVector2Array(polys[k])
			var c := _centroid(poly)
			var target: Vector2 = spots[order[k]] * size
			var pc := {"poly": poly, "pos": target - (_note.position + c), "rot": rng.randf_range(-0.5, 0.5), "placed": false}
			if keep_placed and old[k]["placed"]:
				pc["pos"] = Vector2.ZERO
				pc["rot"] = 0.0
				pc["placed"] = true
			_pieces.append(pc)

	func _centroid(poly: PackedVector2Array) -> Vector2:
		var c := Vector2.ZERO
		for p in poly:
			c += p
		return c / poly.size()

	func _world(k: int) -> PackedVector2Array:
		var pc: Dictionary = _pieces[k]
		var poly: PackedVector2Array = pc["poly"]
		var c := _centroid(poly)
		var out := PackedVector2Array()
		for p in poly:
			out.append(_note.position + pc["pos"] + c + (p - c).rotated(pc["rot"]))
		return out

	func _gui_input(event: InputEvent) -> void:
		if _done or _pieces.is_empty():
			return
		var e := _pointer_of(event)
		if e.is_empty():
			return
		accept_event()
		if e.get("down", false):
			_grab = -1
			for k in range(_pieces.size() - 1, -1, -1):
				if not _pieces[k]["placed"] and Geometry2D.is_point_in_polygon(e["pos"], _world(k)):
					_grab = k
					break
			if _grab >= 0:
				# The grabbed piece comes to the top and straightens up.
				var pc: Dictionary = _pieces[_grab]
				_pieces.remove_at(_grab)
				_pieces.append(pc)
				_grab = _pieces.size() - 1
				var c: Vector2 = _note.position + pc["pos"] + _centroid(pc["poly"])
				pc["rot"] = 0.0
				pc["pos"] += e["pos"] - c if (e["pos"] - c).length() > 40 else Vector2.ZERO
				Sfx.play("tick", -12.0)
		elif e.get("drag", false) and _grab >= 0:
			_pieces[_grab]["pos"] += event.relative
		elif e.get("up", false) and _grab >= 0:
			var pc: Dictionary = _pieces[_grab]
			if (pc["pos"] as Vector2).length() < minf(_note.size.x, _note.size.y) * 0.22:
				pc["pos"] = Vector2.ZERO
				pc["placed"] = true
				Sfx.play("lock", -10.0)
				# Placed pieces go under the loose ones.
				_pieces.remove_at(_grab)
				_pieces.push_front(pc)
				if _pieces.all(func(p): return p["placed"]):
					reveal()
			_grab = -1
		queue_redraw()

	func _pointer_of(event: InputEvent) -> Dictionary:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			return {"pos": event.position, "down": event.pressed, "up": not event.pressed}
		if event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			return {"pos": event.position, "drag": true}
		return {}

	func placed_count() -> int:
		return _pieces.filter(func(p): return p["placed"]).size()

	func reveal() -> void:
		if _done:
			return
		_done = true
		for pc in _pieces:
			pc["pos"] = Vector2.ZERO
			pc["rot"] = 0.0
			pc["placed"] = true
		queue_redraw()
		revealed.emit()

	func _draw() -> void:
		draw_rect(_note, Color(0.23, 0.18, 0.16, 0.06))
		draw_rect(_note, Color(0.23, 0.18, 0.16, 0.35), false, 2.0)
		if _vp == null:
			return
		var tex := _vp.get_texture()
		for k in range(_pieces.size()):
			var pc: Dictionary = _pieces[k]
			var pts := _world(k)
			var uvs := PackedVector2Array()
			for p in (pc["poly"] as PackedVector2Array):
				uvs.append(p / _note.size)
			if not pc["placed"]:
				var sh := PackedVector2Array()
				for p in pts:
					sh.append(p + Vector2(3, 4))
				draw_colored_polygon(sh, Color(0, 0, 0, 0.18))
			draw_colored_polygon(pts, Color.WHITE, uvs, tex)
			var outline := pts.duplicate()
			outline.append(pts[0])
			draw_polyline(outline, Color(0.45, 0.38, 0.3, 0.9 if not _done else 0.35), 1.5)
		if not _done:
			draw_string(Style.font("ui_bold"), Vector2(_note.position.x + 6, _note.end.y - 6), "%d / 4" % placed_count(), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.3, 0.3, 0.3, 0.7))


## A nautical chart with invisible ink: sweep the UV torch over it.
class UvChart extends Control:
	signal revealed
	const COLS := 16
	const ROWS := 5
	const NEED := 0.55
	var text := ""
	var _done := false
	var _cells := {}
	var _lamp := Vector2(-999, -999)

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		size_flags_horizontal = Control.SIZE_EXPAND_FILL

	func _gui_input(event: InputEvent) -> void:
		if _done:
			return
		var p := Vector2.INF
		if event is InputEventMouseMotion:
			# A torch: it lights wherever it goes, pressed or not.
			_lamp = event.position
			p = event.position
		elif event is InputEventMouseButton and event.pressed:
			p = event.position
			_lamp = p
		if p == Vector2.INF:
			return
		accept_event()
		var r := _radius()
		var cw := size.x / COLS
		var ch := size.y / ROWS
		for x in range(COLS):
			for y in range(ROWS):
				var cc := Vector2((x + 0.5) * cw, (y + 0.5) * ch)
				if cc.distance_to(p) <= r:
					_cells[Vector2i(x, y)] = true
		queue_redraw()
		if _cells.size() >= int(COLS * ROWS * NEED):
			reveal()

	func _radius() -> float:
		return clampf(size.y * 0.42, 30.0, 60.0)

	func reveal() -> void:
		if _done:
			return
		_done = true
		queue_redraw()
		revealed.emit()

	func _draw() -> void:
		var paper := Color("f3ead2")
		var lit := Color("3a2266")
		var ink := Color("d9b8ff")
		draw_rect(Rect2(Vector2.ZERO, size), paper)
		var cw := size.x / COLS
		var ch := size.y / ROWS
		# The lit part turns violet and the ink glows.
		if _done:
			draw_rect(Rect2(Vector2.ZERO, size), lit)
		else:
			for k in _cells:
				draw_rect(Rect2(Vector2(k.x * cw, k.y * ch), Vector2(cw + 1, ch + 1)), lit)
		var f := Style.font("mono")
		draw_multiline_string(f, Vector2(12, 24), text, HORIZONTAL_ALIGNMENT_LEFT, size.x - 24, 15, 4, ink)
		if not _done:
			for x in range(COLS):
				for y in range(ROWS):
					if not _cells.has(Vector2i(x, y)):
						draw_rect(Rect2(Vector2(x * cw, y * ch), Vector2(cw + 1, ch + 1)), paper)
			# Chart details on the untouched paper.
			var sea := Color(0.5, 0.7, 0.85, 0.6)
			for i in range(3):
				var y := size.y * (0.3 + 0.22 * i)
				var pts := PackedVector2Array()
				for s in range(13):
					pts.append(Vector2(size.x * s / 12.0, y + sin(s * 1.3 + i) * 5.0))
				draw_polyline(pts, sea, 1.5)
			draw_arc(Vector2(size.x - 34, 30), 18, 0, TAU, 24, Color(0.6, 0.45, 0.3, 0.6), 1.5)
			draw_line(Vector2(size.x - 34, 8), Vector2(size.x - 34, 52), Color(0.6, 0.45, 0.3, 0.6), 1.5)
			draw_line(Vector2(size.x - 56, 30), Vector2(size.x - 12, 30), Color(0.6, 0.45, 0.3, 0.6), 1.5)
			if _lamp.x > -100:
				draw_circle(_lamp, _radius(), Color(0.55, 0.3, 1.0, 0.18))
				draw_arc(_lamp, _radius(), 0, TAU, 40, Color(0.6, 0.4, 1.0, 0.7), 2.0)
			var covered := _cells.size() / float(COLS * ROWS)
			draw_string(Style.font("ui_bold"), Vector2(8, size.y - 8), "UV %d%%" % mini(100, int(covered * 100 / NEED)), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.3, 0.25, 0.4, 0.8))


## A locked phone. Grease smudges show which dots the pattern uses: join them in one stroke.
class PhoneLock extends Control:
	signal revealed
	signal wrong
	var text := ""
	var _done := false
	var _pattern: Array = []    # dot indices 0..8, in order
	var _path: Array = []
	var _tracing := false
	var _cursor := Vector2.INF
	var _flash := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		size_flags_horizontal = Control.SIZE_EXPAND_FILL

	func _ready() -> void:
		# A 4-dot path where each step goes to a neighbouring dot (no dot skipped).
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(text) ^ 0x5eed
		var cur := rng.randi_range(0, 8)
		_pattern = [cur]
		while _pattern.size() < 4:
			var nb: Array = []
			for d in range(9):
				if not d in _pattern and absi(d % 3 - cur % 3) <= 1 and absi(d / 3 - cur / 3) <= 1:
					nb.append(d)
			if nb.is_empty():
				cur = rng.randi_range(0, 8)
				_pattern = [cur]
				continue
			cur = nb[rng.randi_range(0, nb.size() - 1)]
			_pattern.append(cur)

	func pattern() -> Array:
		return _pattern

	func _screen() -> Rect2:
		var h := size.y - 8
		var w := minf(h * 0.56, size.x - 8)
		return Rect2(Vector2(10 if _done else (size.x - w) / 2.0, 4), Vector2(w, h))

	func _dot(i: int) -> Vector2:
		var s := _screen()
		var g := s.size.x * 0.27
		var c := Vector2(s.get_center().x, s.position.y + s.size.y * 0.58)
		return c + Vector2((i % 3 - 1) * g, (i / 3 - 1) * g)

	func _dot_at(p: Vector2) -> int:
		var r := _screen().size.x * 0.11
		for i in range(9):
			if _dot(i).distance_to(p) <= r:
				return i
		return -1

	func _gui_input(event: InputEvent) -> void:
		if _done:
			return
		var down: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed
		var up: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed
		var drag: bool = event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0
		if not (down or up or drag):
			return
		accept_event()
		if down:
			_tracing = true
			_path.clear()
		if _tracing and (down or drag):
			_cursor = event.position
			var d := _dot_at(event.position)
			if d >= 0 and not d in _path:
				_path.append(d)
				Sfx.play("tick", -14.0)
		if up and _tracing:
			_tracing = false
			_cursor = Vector2.INF
			try_path(_path.duplicate())
		queue_redraw()

	## The phone opens with the smudged dots, traced in either direction.
	func try_path(path: Array) -> bool:
		if _done:
			return true
		var rev := _pattern.duplicate()
		rev.reverse()
		if path == _pattern or path == rev:
			reveal()
			return true
		if path.size() >= 2:
			_flash = 1.0
			Sfx.play("fail", -10.0)
			wrong.emit()
			create_tween().tween_property(self, "_flash", 0.0, 0.5).finished.connect(queue_redraw)
		_path.clear()
		queue_redraw()
		return false

	func reveal() -> void:
		if _done:
			return
		_done = true
		_path = _pattern.duplicate()
		queue_redraw()
		revealed.emit()

	func _process(_d: float) -> void:
		if _flash > 0.0:
			queue_redraw()

	func _draw() -> void:
		var s := _screen()
		draw_rect(Rect2(s.position - Vector2(6, 6), s.size + Vector2(12, 12)), Color("1d2229"))
		draw_rect(s, Color("2c3e5c") if not _done else Color("eef2f6"))
		draw_rect(Rect2(s.get_center().x - 14, s.position.y - 3, 28, 3), Color("0d1014"))
		var f := Style.font("ui_bold")
		if _done:
			# Unlocked: the chat opens; the last message, large, beside the phone.
			for k in range(3):
				var yy := s.position.y + 22 + k * 30
				draw_rect(Rect2(s.position.x + 8, yy, s.size.x * (0.7 - k * 0.12), 20), Color("d6e4f0"))
			var b := Rect2(Vector2(s.end.x + 14, s.position.y + 6), Vector2(size.x - s.end.x - 22, s.size.y - 12))
			var tail := PackedVector2Array([Vector2(b.position.x, b.position.y + 24), Vector2(b.position.x - 10, b.position.y + 32), Vector2(b.position.x, b.position.y + 40)])
			draw_colored_polygon(tail, Color("dff3d6"))
			draw_rect(b, Color("dff3d6"))
			draw_multiline_string(Style.font("ui"), b.position + Vector2(10, 22), text, HORIZONTAL_ALIGNMENT_LEFT, b.size.x - 20, 14, -1, Color("1c2333"))
			return
		draw_string(f, Vector2(s.position.x, s.position.y + s.size.y * 0.16), "12:47", HORIZONTAL_ALIGNMENT_CENTER, s.size.x, int(s.size.x * 0.16), Color(1, 1, 1, 0.9))
		var r := s.size.x * 0.05
		# Grease smudges: the dots the pattern goes through, and a faint trail between them.
		for k in range(_pattern.size() - 1):
			draw_line(_dot(_pattern[k]), _dot(_pattern[k + 1]), Color(1, 1, 1, 0.09), r * 2.2)
		for d in _pattern:
			draw_circle(_dot(d) + Vector2(1.5, -1), r * 2.1, Color(1, 1, 1, 0.13))
			draw_circle(_dot(d) + Vector2(-1, 1.5), r * 1.5, Color(1, 1, 1, 0.10))
		for i in range(9):
			draw_circle(_dot(i), r, Color(1, 1, 1, 0.85))
		var col := Color(1, 0.45, 0.4) if _flash > 0.0 else Color("8fd0ff")
		for k in range(_path.size() - 1):
			draw_line(_dot(_path[k]), _dot(_path[k + 1]), col, r * 0.9)
		if _tracing and not _path.is_empty() and _cursor != Vector2.INF:
			draw_line(_dot(_path[-1]), _cursor, col, r * 0.7)
		for d in _path:
			draw_circle(_dot(d), r * 1.3, col)
		if _flash > 0.0:
			draw_rect(s, Color(1, 0.3, 0.3, 0.25 * _flash))
