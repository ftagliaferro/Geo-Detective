## The thief's hotel room (ADR-0019): search places with a limited number of looks.
## Places that hide something show small signs (paler and smaller in later cases).
## The notepad must be rubbed with a pencil to read what was written on the page above.
## Emits `closed` when the player leaves. setup() after adding it to the tree.
extends PanelContainer

signal closed
signal found(result: Dictionary)

const Style = preload("res://ui/style.gd")
const Fx = preload("res://ui/fx.gd")
const Sfx = preload("res://ui/sfx.gd")
const IconView = preload("res://ui/icon_view.gd")
const Evidence = preload("res://core/evidence.gd")
const EvidenceView = preload("res://ui/evidence_view.gd")

## Places in the room, as rectangles in 0..1 room coordinates.
const RECTS := {
	"wardrobe": Rect2(0.02, 0.10, 0.15, 0.64),
	"coat": Rect2(0.19, 0.14, 0.08, 0.36),
	"nightstand": Rect2(0.28, 0.52, 0.08, 0.22),
	"pillow": Rect2(0.38, 0.41, 0.11, 0.10),
	"bed": Rect2(0.37, 0.51, 0.30, 0.23),
	"desk": Rect2(0.70, 0.44, 0.17, 0.30),
	"bathroom": Rect2(0.89, 0.08, 0.10, 0.58),
	"safe": Rect2(0.19, 0.78, 0.09, 0.16),
	"suitcase": Rect2(0.42, 0.79, 0.17, 0.15),
	"bin": Rect2(0.89, 0.76, 0.07, 0.16),
}

var main          # ui/main.gd (texts, notebook)
var state         # core/case_state.gd
var narrow := false
var short := false
var _room: Control
var _status: Label
var _result: VBoxContainer
var _leave: Button
var _hover := ""
var _last := {}        # spot -> "empty" | "item" | "notepad" (searched this visit)
var _pad: Control      # the rubbing pad while it is being read
var _t := 0.0


func setup(p_main, p_state) -> void:
	main = p_main
	state = p_state
	var vp := get_viewport().get_visible_rect().size
	narrow = vp.x < 600.0
	short = vp.y < 520.0
	var w: float = minf(720.0, vp.x - 16.0) if narrow else (1000.0 if not short else 760.0)
	if not narrow and not short:
		w = minf(1000.0, vp.x - 60.0)
	custom_minimum_size = Vector2(w, 0)
	add_theme_stylebox_override("panel", Style.box(Style.SURFACE, 22, 12 if narrow else 18))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8 if (narrow or short) else 10)
	add_child(col)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	col.add_child(head)
	var ic := IconView.new()
	ic.setup("room", Style.SKY, 30)
	head.add_child(ic)
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 0)
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(hv)
	_text(hv, main.loc.s("room_title"), "display", 22 if narrow else 24, Style.INK)
	_status = _text(hv, "", "ui_bold", 13, Style.SKY.darkened(0.2))
	var row: BoxContainer = VBoxContainer.new() if narrow else HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	col.add_child(row)
	_room = Control.new()
	_room.name = "Room"
	_room.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var rh: float = (w - 24.0) * 0.56 if narrow else (230.0 if short else 330.0)
	_room.custom_minimum_size = Vector2(0, rh)
	_room.mouse_filter = Control.MOUSE_FILTER_STOP
	_room.draw.connect(_draw_room)
	_room.gui_input.connect(_room_input)
	_room.mouse_exited.connect(func():
		_hover = ""
		_room.queue_redraw())
	row.add_child(_room)
	_result = VBoxContainer.new()
	_result.name = "RoomResult"
	_result.add_theme_constant_override("separation", 6)
	if narrow:
		_result.custom_minimum_size = Vector2(0, 150 if not short else 120)
	else:
		_result.custom_minimum_size = Vector2(300 if not short else 260, 0)
	row.add_child(_result)
	_text(_result, main.loc.s("room_hint"), "ui", 14, Style.INK2)
	_leave = Button.new()
	_leave.name = "LeaveRoom"
	_leave.text = main.loc.s("room_leave")
	_leave.focus_mode = Control.FOCUS_NONE
	Style.primary(_leave, Style.NAVY)
	_leave.pressed.connect(func(): closed.emit())
	col.add_child(_leave)
	for spot in state.searched:
		var c: Dictionary = state.room().get(spot, {})
		_last[spot] = c.get("type", "empty")
	_update_status()


func _text(parent: Control, s: String, f: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = s
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_override("font", Style.font(Style.for_text(s, f)))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l


func _update_status() -> void:
	var n: int = state.looks_left()
	_status.text = main.loc.s("room_looks_one" if n == 1 else "room_looks", {"n": n}) if n > 0 else main.loc.s("room_no_looks")
	_room.queue_redraw()


func _process(delta: float) -> void:
	_t += delta
	if Evidence.level(state.case_number()) == 1:
		_room.queue_redraw()   # early cases: the signs twinkle


func _spot_rect(spot: String) -> Rect2:
	var r: Rect2 = RECTS[spot]
	var s := _room.size
	return Rect2(r.position * s, r.size * s)


func _spot_at(p: Vector2) -> String:
	# Smaller places first (the pillow sits on the bed).
	for spot in ["pillow", "coat", "bin", "safe", "nightstand", "suitcase", "desk", "bed", "bathroom", "wardrobe"]:
		if _spot_rect(spot).grow(10.0 if narrow else 4.0).has_point(p):
			return spot
	return ""


func _room_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var h := _spot_at(event.position)
		if h != _hover:
			_hover = h
			_room.queue_redraw()
	elif (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) or (event is InputEventScreenTouch and event.pressed):
		var spot := _spot_at(event.position)
		if spot != "":
			search(spot)
			_room.accept_event()


## Search a place (also called by tests).
func search(spot: String) -> void:
	if _last.has(spot) or _pad != null:
		return
	if state.looks_left() <= 0:
		Fx.shake(_status)
		Sfx.play("fail", -8.0)
		return
	var r: Dictionary = state.search(spot)
	if r.is_empty():
		return
	_last[spot] = r["type"]
	_update_status()
	for c in _result.get_children():
		c.queue_free()
	var name_s: String = main.loc.s("room_spot_" + spot)
	match r["type"]:
		"empty":
			Sfx.play("tick", -8.0)
			_text(_result, name_s, "ui_bold", 13, Style.MUTED)
			_text(_result, main.loc.s("room_empty_%d" % (abs(hash(spot + str(state.stop))) % 3)), "ui", 15, Style.INK2)
		"item":
			Sfx.play("success", -6.0)
			var it: Dictionary = r["item"]
			_text(_result, name_s, "ui_bold", 13, Style.SKY.darkened(0.2))
			var ev := EvidenceView.new()
			ev.custom_minimum_size = Vector2(0, 104 if (narrow or short) else 132)
			_result.add_child(ev)
			ev.setup(it, main.ev_texts(it))
			_text(_result, main.ev_line(it), "ui_bold", 14, Style.INK)
			Fx.pop_in(ev)
			found.emit(r)
		"notepad":
			Sfx.play("pop", -6.0)
			_text(_result, name_s, "ui_bold", 13, Style.SKY.darkened(0.2))
			_text(_result, main.loc.s("room_rub"), "ui", 14, Style.INK2)
			_pad = RubPad.new()
			_pad.name = "RubPad"
			_pad.custom_minimum_size = Vector2(0, 96 if (narrow or short) else 120)
			_pad.text = main._card_text(r["clue"]) if r["clue"].get("kind", "deadend") != "deadend" else main.loc.s("room_pad_blank")
			_result.add_child(_pad)
			_pad.revealed.connect(func():
				Sfx.play("success", -6.0)
				_pad = null
				found.emit(r))
	if state.looks_left() <= 0 and _pad == null:
		Fx.pulse(_leave, 1)


## Tests: finish reading the notepad.
func debug_finish() -> void:
	if _pad:
		_pad.reveal()


func _draw_room() -> void:
	var s := _room.size
	var lv: int = Evidence.level(state.case_number())
	# Walls and floor
	_room.draw_rect(Rect2(Vector2.ZERO, s), Color("f3e9dc"))
	_room.draw_rect(Rect2(0, s.y * 0.76, s.x, s.y * 0.24), Color("c8a987"))
	for i in range(1, 9):
		var x := s.x * i / 9.0
		_room.draw_line(Vector2(x, s.y * 0.76), Vector2(x - s.x * 0.03, s.y), Color(0, 0, 0, 0.06), 1.0)
	_room.draw_rect(Rect2(s.x * 0.45, s.y * 0.06, s.x * 0.17, s.y * 0.26), Color("bfe0f5"))
	_room.draw_rect(Rect2(s.x * 0.45, s.y * 0.06, s.x * 0.17, s.y * 0.26), Color("8a6b4e"), false, 3.0)
	_room.draw_line(Vector2(s.x * 0.535, s.y * 0.06), Vector2(s.x * 0.535, s.y * 0.32), Color("8a6b4e"), 2.0)
	var room_plan: Dictionary = state.room()
	for spot in RECTS:
		var r := _spot_rect(spot)
		_draw_spot(spot, r)
		if room_plan.has(spot) and not _last.has(spot):
			_draw_sign(spot, r, lv)
		if _last.has(spot):
			_room.draw_rect(r, Color(1, 1, 1, 0.45))
			var mark := "✓" if _last[spot] != "empty" else "✕"
			var f := Style.font("ui_bold")
			var fs := int(clampf(r.size.y * 0.45, 12, 26))
			_room.draw_string(f, r.get_center() + Vector2(-fs * 0.3, fs * 0.35), mark, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
				Style.GREEN.darkened(0.2) if _last[spot] != "empty" else Style.MUTED)
		elif spot == _hover and state.looks_left() > 0:
			_room.draw_rect(r.grow(2), Color(Style.SKY, 0.9), false, 2.0)


func _draw_spot(spot: String, r: Rect2) -> void:
	var wood := Color("9b6b43")
	var dark := Color("6e4a2f")
	match spot:
		"wardrobe":
			_room.draw_rect(r, wood)
			_room.draw_line(Vector2(r.get_center().x, r.position.y + 4), Vector2(r.get_center().x, r.end.y - 4), dark, 2.0)
			_room.draw_circle(Vector2(r.get_center().x - 5, r.get_center().y), 2.5, Color("e8c37a"))
			_room.draw_circle(Vector2(r.get_center().x + 5, r.get_center().y), 2.5, Color("e8c37a"))
		"coat":
			_room.draw_circle(Vector2(r.get_center().x, r.position.y + 3), 3, dark)
			var pts := PackedVector2Array([Vector2(r.get_center().x, r.position.y + 6), Vector2(r.end.x, r.position.y + r.size.y * 0.3),
				Vector2(r.end.x, r.end.y), Vector2(r.position.x, r.end.y), Vector2(r.position.x, r.position.y + r.size.y * 0.3)])
			_room.draw_colored_polygon(pts, Color("5c6f8a"))
			_room.draw_rect(Rect2(r.position.x + r.size.x * 0.15, r.position.y + r.size.y * 0.62, r.size.x * 0.32, r.size.y * 0.16), Color("4b5c74"))
		"nightstand":
			_room.draw_rect(r, wood)
			_room.draw_rect(Rect2(r.position.x + 3, r.position.y + r.size.y * 0.25, r.size.x - 6, r.size.y * 0.3), dark, false, 1.5)
			_room.draw_rect(Rect2(r.get_center().x - 6, r.position.y - r.size.y * 0.35, 12, r.size.y * 0.35), Color("f0c75e"))
		"bed":
			_room.draw_rect(Rect2(r.position.x, r.position.y - r.size.y * 0.5, r.size.x * 0.04, r.size.y * 1.5), dark)
			_room.draw_rect(r, Color("e9eef6"))
			_room.draw_rect(Rect2(r.position.x + r.size.x * 0.4, r.position.y, r.size.x * 0.6, r.size.y), Color("7d9cc4"))
			_room.draw_rect(Rect2(r.position.x, r.end.y - 4, r.size.x, 4), dark)
		"pillow":
			_room.draw_rect(r, Color("ffffff"))
			_room.draw_rect(r, Color("d6dde8"), false, 1.0)
		"desk":
			_room.draw_rect(Rect2(r.position, Vector2(r.size.x, r.size.y * 0.12)), wood)
			_room.draw_rect(Rect2(r.position.x + 2, r.position.y + r.size.y * 0.12, r.size.x * 0.4, r.size.y * 0.88), wood.darkened(0.1))
			_room.draw_rect(Rect2(r.end.x - 4, r.position.y + r.size.y * 0.12, 4, r.size.y * 0.88), wood.darkened(0.1))
			_room.draw_rect(Rect2(r.position.x + 6, r.position.y + r.size.y * 0.35, r.size.x * 0.4 - 8, 2), dark)
			_room.draw_rect(Rect2(r.end.x - r.size.x * 0.45, r.position.y - r.size.y * 0.28, r.size.x * 0.32, r.size.y * 0.28), Color("3b4a5e"))
		"bathroom":
			_room.draw_rect(r, Color("dfe7ee"))
			_room.draw_rect(r, Color("a9b7c4"), false, 2.0)
			_room.draw_circle(Vector2(r.position.x + r.size.x * 0.2, r.get_center().y), 3, Color("8f9eae"))
		"safe":
			_room.draw_rect(r, Color("5f6670"))
			_room.draw_circle(r.get_center(), minf(r.size.x, r.size.y) * 0.25, Color("2f343a"))
			_room.draw_circle(r.get_center(), minf(r.size.x, r.size.y) * 0.08, Color("c9ced4"))
		"suitcase":
			_room.draw_rect(r, Color("b8463a"))
			_room.draw_rect(Rect2(r.get_center().x - r.size.x * 0.15, r.position.y - r.size.y * 0.18, r.size.x * 0.3, r.size.y * 0.18), Color("7a2c24"), false, 3.0)
			_room.draw_line(Vector2(r.position.x + 4, r.position.y + r.size.y * 0.3), Vector2(r.end.x - 4, r.position.y + r.size.y * 0.3), Color("7a2c24"), 2.0)
		"bin":
			var pts2 := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), Vector2(r.end.x - r.size.x * 0.12, r.end.y), Vector2(r.position.x + r.size.x * 0.12, r.end.y)])
			_room.draw_colored_polygon(pts2, Color("7f8a96"))


## An honest sign that something is there: a corner of paper, a glint.
## Smaller and paler as the cases get harder (observation, never luck).
func _draw_sign(spot: String, r: Rect2, lv: int) -> void:
	var scale: float = [1.0, 0.75, 0.55][lv - 1]
	var alpha: float = [1.0, 0.8, 0.6][lv - 1]
	var a := Vector2(r.end.x - r.size.x * 0.22, r.position.y + r.size.y * 0.18)
	match spot:
		"bin":
			a = Vector2(r.get_center().x, r.position.y - 3)
		"pillow":
			a = Vector2(r.end.x - 2, r.end.y - 2)
		"suitcase":
			a = Vector2(r.end.x - r.size.x * 0.3, r.position.y + r.size.y * 0.3)
		"coat":
			a = Vector2(r.position.x + r.size.x * 0.3, r.position.y + r.size.y * 0.62)
		"nightstand", "desk":
			a = Vector2(r.get_center().x, r.position.y + r.size.y * (0.4 if spot == "nightstand" else 0.32))
	var sz: float = 9.0 * scale * clampf(_room.size.x / 700.0, 0.7, 1.4)
	var paper := Color(1, 1, 1, alpha)
	_room.draw_colored_polygon(PackedVector2Array([a + Vector2(-sz, 0), a + Vector2(sz * 0.6, -sz * 0.7), a + Vector2(sz * 0.3, sz * 0.6)]), paper)
	_room.draw_polyline(PackedVector2Array([a + Vector2(-sz, 0), a + Vector2(sz * 0.6, -sz * 0.7), a + Vector2(sz * 0.3, sz * 0.6), a + Vector2(-sz, 0)]), Color(0.3, 0.3, 0.3, alpha * 0.6), 1.0)
	if lv == 1:
		var tw := 0.5 + 0.5 * sin(_t * 4.0 + float(hash(spot) % 7))
		var g := a + Vector2(sz * 1.2, -sz * 1.2)
		var gs: float = sz * (0.6 + 0.5 * tw)
		_room.draw_line(g + Vector2(-gs, 0), g + Vector2(gs, 0), Color(1, 0.85, 0.3, 0.9), 2.0)
		_room.draw_line(g + Vector2(0, -gs), g + Vector2(0, gs), Color(1, 0.85, 0.3, 0.9), 2.0)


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
			# Paper still covers what wasn't rubbed.
			for x in range(COLS):
				for y in range(ROWS):
					if not _cells.has(Vector2i(x, y)):
						draw_rect(Rect2(Vector2(x * cw, y * ch), Vector2(cw + 1, ch + 1)), paper)
		for i in range(1, 5):
			draw_line(Vector2(0, size.y * i / 5.0), Vector2(size.x, size.y * i / 5.0), Color(0.4, 0.5, 0.8, 0.25), 1.0)
		if not _done:
			var covered := _cells.size() / float(COLS * ROWS)
			draw_string(Style.font("ui_bold"), Vector2(8, size.y - 8), "✎ %d%%" % mini(100, int(covered * 100 / 0.6)), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.3, 0.3, 0.3, 0.7))
