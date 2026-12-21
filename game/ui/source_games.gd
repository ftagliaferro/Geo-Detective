## The ways the picture and the money trail are read, city by city (ADR-0022):
##   tiles   — metro camera: the footage arrives scrambled in nine pieces; tap two to swap;
##   post    — post office: six postcards, the suspect's was sent from this country: find
##             the stamp with its flag and turn it over (the front: the next city's picture);
##   pawn    — pawnshop: the ticket has a number; find the item with that tag on the shelf;
##   courier — parcel office: the parcel was forwarded; peel the labels down to the original.
## Each emits `solved(bonus)` once (bonus = done well: 1 h cheaper) and `changed` when its
## status line should be refreshed. debug_solve() finishes it at once (tests).
extends RefCounted

const Style = preload("res://ui/style.gd")
const Fx = preload("res://ui/fx.gd")
const Sfx = preload("res://ui/sfx.gd")


## Shared helpers (inner classes can't call the file's own static functions).
class Game extends Control:
	static func press(event: InputEvent) -> Vector2:
		# Mouse events only: on phones Godot turns touches into mouse events too.
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			return event.position
		return Vector2.INF

	static func font(f := "ui_bold") -> Font:
		return Style.font(f)

	## Cover crop of a texture into a rect: the part of the texture that is visible.
	static func cover(tex: Texture2D, r: Vector2) -> Rect2:
		var t := tex.get_size()
		var sc := maxf(r.x / t.x, r.y / t.y)
		var vis := r / sc
		return Rect2((t - vis) / 2.0, vis)


# ----------------------------------------------------------------- metro camera: tiles

class Tiles extends Game:
	signal solved(bonus: bool)
	signal changed
	const N := 3
	var tex: Texture2D
	var perm: Array = []      # cell -> tile id
	var swaps := 0
	var best := 0
	var picked := -1
	var done := false
	var _flash := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	## Shuffle so that at least five swaps are needed; `best` = the fewest swaps + 1.
	func setup(p_tex: Texture2D, rng: RandomNumberGenerator) -> void:
		tex = p_tex
		perm = range(N * N)
		while true:
			for i in range(perm.size() - 1, 0, -1):
				var j := rng.randi_range(0, i)
				var t = perm[i]
				perm[i] = perm[j]
				perm[j] = t
			if min_swaps() >= 5:
				break
		best = min_swaps() + 1

	func min_swaps() -> int:
		var seen := {}
		var cycles := 0
		for i in range(perm.size()):
			if seen.has(i):
				continue
			cycles += 1
			var k := i
			while not seen.has(k):
				seen[k] = true
				k = perm[k]
		return perm.size() - cycles

	func cell_at(p: Vector2) -> int:
		if p.x < 0 or p.y < 0 or p.x >= size.x or p.y >= size.y:
			return -1
		return int(p.y / (size.y / N)) * N + int(p.x / (size.x / N))

	func cell_rect(i: int) -> Rect2:
		var c := size / N
		return Rect2(Vector2(i % N, i / N) * c, c)

	func _gui_input(event: InputEvent) -> void:
		var p := press(event)
		if done or p == Vector2.INF:
			return
		accept_event()
		tap(cell_at(p))

	## Tap a cell (also used by tests): pick it, or swap it with the picked one.
	func tap(i: int) -> void:
		if done or i < 0:
			return
		if picked < 0:
			picked = i
			Sfx.play("tick", -10.0)
		elif picked == i:
			picked = -1
		else:
			var t = perm[picked]
			perm[picked] = perm[i]
			perm[i] = t
			picked = -1
			swaps += 1
			Sfx.play("pop", -8.0, 1.0 + 0.05 * (swaps % 5))
			if is_solved():
				_finish()
		changed.emit()
		queue_redraw()

	func is_solved() -> bool:
		for i in range(perm.size()):
			if perm[i] != i:
				return false
		return true

	func _finish() -> void:
		done = true
		picked = -1
		_flash = 1.0
		var tw := create_tween()
		tw.tween_method(func(v: float): _flash = v; queue_redraw(), 1.0, 0.0, 0.6)
		solved.emit(swaps <= best)

	## Test hook: solve it with the fewest swaps.
	func debug_solve() -> void:
		while not done:
			for i in range(perm.size()):
				if perm[i] != i:
					tap(i)
					tap(perm.find(i))
					break

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("0f1a2b"))
		if tex == null:
			return
		var vis := cover(tex, size)
		var piece := vis.size / N
		var gap := 0.0 if done else 2.0
		for i in range(perm.size()):
			var t: int = perm[i]
			var src := Rect2(vis.position + Vector2(t % N, t / N) * piece, piece)
			var dst := cell_rect(i).grow(-gap)
			draw_texture_rect_region(tex, dst, src)
			if not done:
				# Scanlines + a little noise keep it looking like broken footage.
				for y in range(int(dst.position.y), int(dst.end.y), 4):
					draw_line(Vector2(dst.position.x, y), Vector2(dst.end.x, y), Color(0, 0, 0, 0.12))
				if perm[i] == i:
					draw_rect(dst.grow(-1), Color(Style.GREEN, 0.0), false)
		if picked >= 0:
			draw_rect(cell_rect(picked).grow(-3), Style.GOLD, false, 4.0)
		if _flash > 0.0:
			draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.5 * _flash))
		if not done:
			var f := font("mono")
			draw_rect(Rect2(Vector2(6, 6), Vector2(104, 24)), Color(0, 0, 0, 0.55))
			draw_circle(Vector2(18, 18), 5.0, Color(1, 0.25, 0.2))
			draw_string(f, Vector2(28, 23), "REC CAM-%02d" % (3 + swaps % 7), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)


# ----------------------------------------------------------------- post office: postcards

class Postcards extends Game:
	signal solved(bonus: bool)
	signal changed
	const FlagView = preload("res://ui/flag_view.gd")
	var tex: Texture2D
	var codes: Array = []      # stamp flag (country code), one per card
	var names: Array = []      # country names, same order
	var right := 0
	var wrong: Array = []
	var done := false
	var _tilt: Array = []
	var _flags: Array = []
	var _flip := 0.0           # 0..1 while the right card turns and grows
	var last_wrong := ""

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		resized.connect(_layout)

	## `cards`: [[code, name], ...], this country first.
	func setup(p_tex: Texture2D, cards: Array, rng: RandomNumberGenerator) -> void:
		tex = p_tex
		var rest: Array = cards.slice(1, 6)
		right = rng.randi_range(0, rest.size())
		rest.insert(right, cards[0])
		for c in rest:
			codes.append(str(c[0]))
			names.append(str(c[1]))
			_tilt.append(rng.randf_range(-0.5, 0.5))
			var f := FlagView.new()
			f.setup(str(c[0]))
			add_child(f)
			_flags.append(f)
		_layout()

	func card_rect(i: int) -> Rect2:
		var c := 2 if size.x < 420.0 else 3   # phones: bigger cards, bigger stamps
		var rows := int(ceil(codes.size() / float(c)))
		var cell := Vector2(size.x / c, size.y / rows)
		return Rect2(Vector2(i % c, i / c) * cell, cell).grow(-5)

	func stamp_rect(i: int) -> Rect2:
		var r := card_rect(i)
		var w := minf(r.size.x * 0.36, r.size.y * 0.5 * 1.5)
		var h := w / 1.5
		return Rect2(Vector2(r.end.x - w - 8, r.position.y + 8), Vector2(w, h))

	func _layout() -> void:
		for i in range(_flags.size()):
			var sr := stamp_rect(i).grow(-3)
			_flags[i].position = sr.position
			_flags[i].size = sr.size
			_flags[i].visible = _flip < 0.01 or i != right
			_flags[i].modulate = Color(1, 1, 1, 0.45) if i in wrong else Color.WHITE
		queue_redraw()

	func card_at(p: Vector2) -> int:
		for i in range(codes.size()):
			if card_rect(i).has_point(p):
				return i
		return -1

	func _gui_input(event: InputEvent) -> void:
		var p := press(event)
		if done or p == Vector2.INF:
			return
		accept_event()
		pick(card_at(p))

	## Turn a postcard over (also used by tests).
	func pick(i: int) -> void:
		if done or i < 0 or i in wrong:
			return
		if i == right:
			done = true
			Sfx.play("lock")
			for f in _flags:
				f.visible = false
			var tw := create_tween()
			tw.tween_method(func(v: float): _flip = v; queue_redraw(), 0.0, 1.0, 0.55).set_trans(Tween.TRANS_SINE)
			solved.emit(wrong.is_empty())
		else:
			wrong.append(i)
			last_wrong = names[i]
			Sfx.play("fail", -8.0)
			_layout()
		changed.emit()
		queue_redraw()

	func debug_solve() -> void:
		pick(right)

	func _draw() -> void:
		if done:
			if tex == null:
				return
			# The right card turns and its picture fills the frame.
			var r0 := card_rect(right)
			var k := _flip
			var r := Rect2(r0.position.lerp(Vector2.ZERO, k), r0.size.lerp(size, k))
			draw_rect(r.grow(3), Color.WHITE)
			draw_texture_rect_region(tex, r, cover(tex, r.size))
			return
		for i in range(codes.size()):
			_draw_back(i, card_rect(i))

	func _draw_back(i: int, r: Rect2) -> void:
		var paper := Color("fbf5e6") if not i in wrong else Color("e6e1d6")
		draw_rect(Rect2(r.position + Vector2(2, 3), r.size), Color(0, 0, 0, 0.12))
		draw_rect(r, paper)
		draw_rect(r, Color("d9ceb4"), false, 1.0)
		# Address lines, the divider, a few handwritten lines.
		var mid := r.position.x + r.size.x * 0.52
		draw_line(Vector2(mid, r.position.y + 10), Vector2(mid, r.end.y - 10), Color("cfc3a8"), 1.0)
		for k in range(3):
			var y := r.position.y + r.size.y * (0.6 + k * 0.13)
			draw_line(Vector2(mid + 6, y), Vector2(r.end.x - 8, y), Color("cfc3a8"), 1.0)
		for k in range(4):
			var y2 := r.position.y + r.size.y * (0.25 + k * 0.16)
			draw_line(Vector2(r.position.x + 8, y2), Vector2(mid - 8 - (k * 9) % 23, y2), Color("8a93a6", 0.55), 1.5)
		# Stamp frame (the flag is a child drawn on top) and the postmark over its corner.
		var sr := stamp_rect(i)
		draw_rect(sr, Color.WHITE)
		draw_rect(sr, Color("c9bfa8"), false, 1.0)
		var c := Vector2(sr.position.x + 2, sr.end.y - 2)
		var rad := sr.size.y * 0.62
		var ink := Color("2b3a67", 0.55)
		draw_set_transform(c, _tilt[i], Vector2.ONE)
		draw_arc(Vector2.ZERO, rad, 0, TAU, 40, ink, 2.0)
		draw_arc(Vector2.ZERO, rad * 0.7, 0, TAU, 40, ink, 1.0)
		for k in range(3):
			var pts := PackedVector2Array()
			for x in range(0, 9):
				pts.append(Vector2(rad + 4 + x * rad * 0.22, -rad * 0.4 + k * rad * 0.4 + sin(x * 1.3) * 3.0))
			draw_polyline(pts, ink, 1.5)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if i in wrong:
			draw_line(r.position + Vector2(8, 8), r.end - Vector2(8, 8), Color(Style.ROSE, 0.7), 3.0)
			draw_line(Vector2(r.end.x - 8, r.position.y + 8), Vector2(r.position.x + 8, r.end.y - 8), Color(Style.ROSE, 0.7), 3.0)


# ----------------------------------------------------------------- pawnshop: the shelf

class PawnShelf extends Game:
	signal solved(bonus: bool)
	signal changed
	## Items on the drawing (800x500): [rect, tag anchor].
	const ITEMS := [
		[Rect2(40, 40, 150, 170), Vector2(170, 70)],    # guitar
		[Rect2(220, 105, 140, 105), Vector2(345, 120)], # camera
		[Rect2(390, 95, 160, 115), Vector2(540, 110)],  # radio
		[Rect2(585, 60, 175, 150), Vector2(745, 90)],   # trumpet
		[Rect2(40, 300, 175, 140), Vector2(200, 315)],  # typewriter
		[Rect2(245, 290, 120, 150), Vector2(350, 305)], # lamp
		[Rect2(400, 320, 150, 120), Vector2(540, 335)], # binoculars
		[Rect2(590, 315, 170, 125), Vector2(745, 330)], # clock
	]
	const ART := Vector2(800, 500)
	var tex: Texture2D
	var tags: Array = []
	var right := 0
	var wrong: Array = []
	var done := false
	var last_wrong := -1

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		tex = load("res://assets/sources/pawn.svg")

	## Tags: the ticket's number and look-alikes (digits swapped, one digit off).
	func setup(rng: RandomNumberGenerator) -> void:
		var n := rng.randi_range(12, 98)
		while n % 10 == n / 10 or n % 10 == 0:
			n = rng.randi_range(12, 98)
		var pool: Array = [(n % 10) * 10 + n / 10, n + 1, n - 1, n + 10, n - 10, (n / 10) * 10 + (n % 10 + 3) % 10]
		var out: Array = []
		for v in pool:
			if v >= 10 and v <= 99 and v != n and not v in out:
				out.append(v)
		while out.size() < ITEMS.size() - 1:
			var v2 := rng.randi_range(10, 99)
			if v2 != n and not v2 in out:
				out.append(v2)
		out = out.slice(0, ITEMS.size() - 1)
		right = rng.randi_range(0, ITEMS.size() - 1)
		out.insert(right, n)
		tags = out

	func ticket() -> int:
		return tags[right]

	func _art() -> Rect2:
		var sc := minf(size.x / ART.x, size.y / ART.y)
		var s := ART * sc
		return Rect2((size - s) / 2.0, s)

	func _to_screen(r: Rect2) -> Rect2:
		var a := _art()
		var sc := a.size.x / ART.x
		return Rect2(a.position + r.position * sc, r.size * sc)

	func tag_rect(i: int) -> Rect2:
		var a := _art()
		var sc := a.size.x / ART.x
		var p: Vector2 = a.position + (ITEMS[i][1] as Vector2) * sc
		var w := maxf(44.0, 70.0 * sc)
		return Rect2(p - Vector2(w * 0.5, 0), Vector2(w, w * 0.52))

	func item_at(p: Vector2) -> int:
		for i in range(ITEMS.size()):
			if tag_rect(i).has_point(p):
				return i
		for i in range(ITEMS.size()):
			if _to_screen(ITEMS[i][0]).has_point(p):
				return i
		return -1

	func _gui_input(event: InputEvent) -> void:
		var p := press(event)
		if done or p == Vector2.INF:
			return
		accept_event()
		pick(item_at(p))

	## Choose an item (also used by tests).
	func pick(i: int) -> void:
		if done or i < 0 or i in wrong:
			return
		if i == right:
			done = true
			Sfx.play("lock")
			solved.emit(wrong.is_empty())
		else:
			wrong.append(i)
			last_wrong = tags[i]
			Sfx.play("fail", -8.0)
		changed.emit()
		queue_redraw()

	func debug_solve() -> void:
		pick(right)

	func _draw() -> void:
		var a := _art()
		draw_rect(Rect2(Vector2.ZERO, size), Color("3b2a20"))
		if tex:
			draw_texture_rect(tex, a, false)
		var f := font("mono")
		for i in range(ITEMS.size()):
			var tr := tag_rect(i)
			var anchor: Vector2 = tr.position + Vector2(tr.size.x * 0.5, 0)
			draw_line(anchor - Vector2(0, 8), anchor, Color("6b5a44"), 1.5)
			var col := Color("fffbe9")
			if i in wrong:
				col = Color("e2d9c6")
			if done and i == right:
				col = Color("dff5e3")
			draw_rect(tr, col)
			draw_rect(tr, Color("8b7355"), false, 1.0)
			draw_circle(tr.position + Vector2(8, tr.size.y * 0.5), 3.0, Color("8b7355"))
			var txt := "%d" % tags[i]
			var fs := int(clampf(tr.size.y * 0.62, 12.0, 22.0))
			var w := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			draw_string(f, Vector2(tr.position.x + (tr.size.x - w) * 0.5 + 4, tr.position.y + tr.size.y * 0.5 + fs * 0.36), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("2a2a2a"))
			if i in wrong:
				draw_line(tr.position, tr.end, Color(Style.ROSE, 0.8), 2.5)
		if done:
			draw_rect(_to_screen(ITEMS[right][0]).grow(4), Style.GREEN, false, 4.0)


# ----------------------------------------------------------------- parcel office: labels

class Courier extends Game:
	signal solved(bonus: bool)
	signal changed
	var labels: Array = []     # [{from, to}] forwarding labels, top first
	var peeled := 0
	var done := false
	var head_from := "FROM"
	var head_to := "TO"
	var head_orig := "ORIGINAL"
	var contents := ""
	var _drag := Vector2.ZERO
	var _dragging := false
	var _press := Vector2.ZERO
	var _fly: Array = []       # [label index, offset]
	var _tilt: Array = []

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_default_cursor_shape = Control.CURSOR_DRAG

	func setup(p_labels: Array, rng: RandomNumberGenerator) -> void:
		labels = p_labels
		for i in range(labels.size() + 1):
			_tilt.append(rng.randf_range(-0.07, 0.07))

	func total() -> int:
		return labels.size()

	func _box() -> Rect2:
		var w := minf(size.x * 0.9, size.y * 1.9)
		return Rect2(Vector2((size.x - w) * 0.5, 6), Vector2(w, size.y - 12))

	func label_rect() -> Rect2:
		var b := _box()
		var s := Vector2(b.size.x * 0.62, b.size.y * 0.62)
		return Rect2(b.get_center() - s * 0.5, s)

	func _gui_input(event: InputEvent) -> void:
		if done:
			return
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed and label_rect().grow(10).has_point(event.position):
				_dragging = true
				_press = event.position
				accept_event()
			elif not event.pressed and _dragging:
				_dragging = false
				accept_event()
				if _drag.length() > label_rect().size.x * 0.35:
					peel(_drag)
				else:
					_drag = Vector2.ZERO
				queue_redraw()
		elif event is InputEventMouseMotion and _dragging:
			_drag = event.position - _press
			accept_event()
			queue_redraw()

	## Peel the top label off (also used by tests); `dir` = the way it flies.
	func peel(dir := Vector2(1, -0.3)) -> void:
		if done or peeled >= labels.size():
			return
		var off := _drag
		_drag = Vector2.ZERO
		var k := peeled
		_fly.append([k, off])
		peeled += 1
		Sfx.play("paper", -4.0)
		var tw := create_tween()
		tw.tween_method(func(t: float): _fly_to(k, off + dir.normalized() * size.x * 1.2 * t), 0.0, 1.0, 0.35)
		tw.tween_callback(func(): _fly = _fly.filter(func(e): return e[0] != k); queue_redraw())
		if peeled >= labels.size():
			done = true
			solved.emit(false)
		changed.emit()
		queue_redraw()

	func _fly_to(k: int, off: Vector2) -> void:
		for e in _fly:
			if e[0] == k:
				e[1] = off
		queue_redraw()

	func debug_solve() -> void:
		while not done:
			peel()

	func _draw() -> void:
		var b := _box()
		# The parcel: cardboard, tape, a "fragile" stamp.
		draw_rect(Rect2(b.position + Vector2(4, 6), b.size), Color(0, 0, 0, 0.18))
		draw_rect(b, Color("c99a62"))
		draw_rect(b, Color("9c7442"), false, 2.0)
		draw_rect(Rect2(Vector2(b.position.x, b.get_center().y - 9), Vector2(b.size.x, 18)), Color("e3c58f", 0.85))
		var f := font("ui_bold")
		draw_string(f, b.position + Vector2(14, b.size.y - 14), "FRAGILE ▲▲", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("b2412f", 0.8))
		# Labels from the bottom (original) up to the top one still on.
		var r := label_rect()
		_draw_label(labels.size(), r, Vector2.ZERO)
		for i in range(labels.size() - 1, peeled - 1, -1):
			_draw_label(i, r, _drag if i == peeled else Vector2.ZERO)
		for e in _fly:
			_draw_label(e[0], r, e[1])

	func _draw_label(i: int, r: Rect2, off: Vector2) -> void:
		var c := r.get_center() + off + Vector2(i * 3, -i * 2)
		draw_set_transform(c, _tilt[i] if i < _tilt.size() else 0.0, Vector2.ONE)
		var rr := Rect2(-r.size * 0.5, r.size)
		draw_rect(Rect2(rr.position + Vector2(3, 4), rr.size), Color(0, 0, 0, 0.15))
		var orig := i >= labels.size()
		draw_rect(rr, Color("fffdf6") if not orig else Color("fff3c9"))
		draw_rect(rr, Color("b9ad93"), false, 1.0)
		var f := font("ui_bold")
		var fm := font("mono")
		var fs := int(clampf(r.size.y * 0.13, 10.0, 16.0))
		var x := rr.position.x + 10
		var y := rr.position.y + fs + 6
		if orig:
			draw_string(f, Vector2(x, y), head_orig, HORIZONTAL_ALIGNMENT_LEFT, rr.size.x - 20, fs, Color("8a6d1d"))
			# What was really in the parcel: the clue, handwritten on the original label.
			var fh := font("ui_bold")
			draw_multiline_string(fh, Vector2(x, y + fs * 1.9), contents, HORIZONTAL_ALIGNMENT_LEFT, rr.size.x - 20, fs + 2, 4, Color("1f2a44"))
		else:
			var l: Dictionary = labels[i]
			draw_string(f, Vector2(x, y), head_from, HORIZONTAL_ALIGNMENT_LEFT, -1, fs - 2, Color("8a93a6"))
			draw_string(fm, Vector2(x, y + fs * 1.15), str(l.get("from", "")).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, rr.size.x - 20, fs, Color("2a2a2a"))
			draw_string(f, Vector2(x, y + fs * 2.5), head_to, HORIZONTAL_ALIGNMENT_LEFT, -1, fs - 2, Color("8a93a6"))
			draw_string(fm, Vector2(x, y + fs * 3.65), str(l.get("to", "")).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, rr.size.x - 20, fs, Color("2a2a2a"))
			# Barcode.
			var bx := rr.end.x - 14
			for k in range(14):
				var w := 1.0 + float((k * 7 + i * 3) % 3)
				draw_rect(Rect2(Vector2(bx - k * 5, rr.end.y - 26), Vector2(w, 18)), Color("2a2a2a"))
		if i == peeled and not orig and not done:
			# The lifted corner you grab.
			var corner := rr.end
			draw_colored_polygon(PackedVector2Array([corner, corner - Vector2(22, 0), corner - Vector2(0, 22)]), Color("e8e0cc"))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
