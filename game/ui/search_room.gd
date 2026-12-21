## Where the thief slept (ADR-0019, ADR-0021): a hotel room, a night-train compartment, a
## boat cabin, a hostel dorm or a rented flat, drawn, with ten places to search and a
## limited number of looks. Places that hide something show small signs (paler and smaller
## in later cases). The hidden message is read by hand: rub the notepad, put a torn note
## together, sweep invisible ink with a UV torch, or unlock a phone from its smudges.
## Mouse: hover names a place, click searches it. Touch: the first tap names it, the second
## searches it (a mis-tap never wastes a look). "Names" shows every name at once.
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
const RoomArt = preload("res://ui/room_art.gd")
const SecretRead = preload("res://ui/secret_read.gd")

var main          # ui/main.gd (texts, notebook, room_names)
var state         # core/case_state.gd
var scene := "hotel"
var narrow := false
var short := false
var _room: Control
var _tex: Texture2D
var _status: Label
var _result: VBoxContainer
var _leave: Button
var _names_btn: Button
var _hover := ""
var _picked := ""      # touch: named by the first tap, searched by the second
var _last := {}        # spot -> "empty" | "item" | "notepad" (searched this visit)
var _pad: Control      # the hidden message while it is being read
var _t := 0.0


func setup(p_main, p_state) -> void:
	main = p_main
	state = p_state
	scene = state.room_scene()
	_tex = RoomArt.texture(scene)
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
	_text(hv, main.loc.s("room_title_" + scene), "display", 20 if narrow else 24, Style.INK)
	_status = _text(hv, "", "ui_bold", 13, Style.SKY.darkened(0.2))
	_names_btn = Button.new()
	_names_btn.name = "NamesButton"
	_names_btn.focus_mode = Control.FOCUS_NONE
	_names_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_names_btn.add_theme_font_size_override("font_size", 13 if narrow else 14)
	_names_btn.add_theme_stylebox_override("normal", Style.pill(Style.SURFACE, 12, 7, Style.LINE, 1))
	_names_btn.add_theme_stylebox_override("hover", Style.pill(Style.SURFACE2, 12, 7, Style.INK2, 1))
	_names_btn.add_theme_stylebox_override("pressed", Style.pill(Style.BG2, 12, 7, Style.INK2, 1))
	_names_btn.pressed.connect(func():
		main.room_names = not _names_on()
		_update_status())
	head.add_child(_names_btn)
	var row: BoxContainer = VBoxContainer.new() if narrow else HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	col.add_child(row)
	_room = Control.new()
	_room.name = "Room"
	_room.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var rh: float
	if narrow:
		rh = (w - 24.0) * 0.75
		_room.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_room.custom_minimum_size = Vector2(0, rh)
	else:
		rh = 236.0 if short else 400.0
		_room.custom_minimum_size = Vector2(rh * 4.0 / 3.0, rh)
	_room.mouse_filter = Control.MOUSE_FILTER_STOP
	_room.draw.connect(_draw_room)
	_room.gui_input.connect(_room_input)
	_room.mouse_exited.connect(func():
		_hover = ""
		_room.queue_redraw())
	row.add_child(_room)
	_result = VBoxContainer.new()
	_result.name = "RoomResult"
	_result.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_result.add_theme_constant_override("separation", 6)
	if narrow:
		_result.custom_minimum_size = Vector2(0, 150 if not short else 120)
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


func _names_on() -> bool:
	if main.room_names == null:
		return Evidence.level(state.case_number()) == 1
	return bool(main.room_names)


func _spot_name(spot: String) -> String:
	return main.loc.s("room_spot_" + spot)


func _update_status() -> void:
	var n: int = state.looks_left()
	if _picked != "" and n > 0:
		_status.text = main.loc.s("room_tap_again", {"name": _spot_name(_picked)})
	else:
		_status.text = main.loc.s("room_looks_one" if n == 1 else "room_looks", {"n": n}) if n > 0 else main.loc.s("room_no_looks")
	_names_btn.text = main.loc.s("room_names_hide" if _names_on() else "room_names_show")
	_room.queue_redraw()


func _process(delta: float) -> void:
	_t += delta
	if Evidence.level(state.case_number()) == 1:
		_room.queue_redraw()   # early cases: the signs twinkle


## Where the illustration is drawn inside the room control (kept at 4:3, centred).
func _art_rect() -> Rect2:
	var s := _room.size
	var k := minf(s.x / RoomArt.SIZE.x, s.y / RoomArt.SIZE.y)
	var sz := RoomArt.SIZE * k
	return Rect2((s - sz) / 2.0, sz)


func _to_room(r: Rect2) -> Rect2:
	var a := _art_rect()
	var k := a.size.x / RoomArt.SIZE.x
	return Rect2(a.position + r.position * k, r.size * k)


func _spot_rect(spot: String) -> Rect2:
	return _to_room(RoomArt.SCENES[scene][spot][0])


func _spot_at(p: Vector2) -> String:
	for spot in RoomArt.hit_order(scene):
		if _spot_rect(spot).grow(6.0 if narrow else 2.0).has_point(p):
			return spot
	return ""


func _room_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		var h := _spot_at(event.position)
		if h != _hover:
			_hover = h
			_room.queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var spot := _spot_at(event.position)
		_room.accept_event()
		if spot == "":
			return
		if event.device == InputEvent.DEVICE_ID_EMULATION and spot != _picked and not _last.has(spot):
			# Touch: the first tap only names the place.
			pick(spot)
			return
		search(spot)


## Touch: name a place without searching it (also used by tests).
func pick(spot: String) -> void:
	_picked = spot
	Sfx.play("tick", -16.0)
	_update_status()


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
	_picked = ""
	_last[spot] = r["type"]
	_update_status()
	for c in _result.get_children():
		c.queue_free()
	var name_s: String = _spot_name(spot)
	var compact := narrow or short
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
			ev.custom_minimum_size = Vector2(0, 104 if compact else 132)
			_result.add_child(ev)
			ev.setup(it, main.ev_texts(it))
			_text(_result, main.ev_line(it), "ui_bold", 14, Style.INK)
			Fx.pop_in(ev)
			found.emit(r)
		"notepad":
			Sfx.play("pop", -6.0)
			var kind: String = Evidence.READ[scene]
			_text(_result, name_s, "ui_bold", 13, Style.SKY.darkened(0.2))
			var prompt := _text(_result, main.loc.s("room_read_" + scene), "ui", 13 if compact else 14, Style.INK2)
			var blank: bool = r["clue"].get("kind", "deadend") == "deadend"
			var msg: String = main._card_text(r["clue"]) if not blank else main.loc.s("room_phone_blank" if kind == "phone" else "room_pad_blank")
			_pad = SecretRead.make(kind, msg, compact)
			_pad.name = "RubPad"
			_result.add_child(_pad)
			if _pad.has_signal("wrong"):
				_pad.wrong.connect(func():
					prompt.text = main.loc.s("room_phone_wrong")
					Fx.shake(prompt))
			_pad.revealed.connect(func():
				Sfx.play("success", -6.0)
				prompt.text = main.loc.s("room_read_done")
				_pad = null
				found.emit(r))
	if state.looks_left() <= 0 and _pad == null:
		Fx.pulse(_leave, 1)


## Tests: finish reading the hidden message.
func debug_finish() -> void:
	if _pad:
		_pad.reveal()


func _draw_room() -> void:
	var a := _art_rect()
	if _tex:
		_room.draw_texture_rect(_tex, a, false)
	var k := a.size.x / RoomArt.SIZE.x
	var lv: int = Evidence.level(state.case_number())
	var room_plan: Dictionary = state.room()
	for spot in RoomArt.SCENES[scene]:
		if room_plan.has(spot) and not _last.has(spot):
			_draw_sign(spot, a.position + RoomArt.SCENES[scene][spot][1] * k, lv, k)
	var active := _picked if _picked != "" else _hover
	if active != "" and not _last.has(active) and state.looks_left() > 0:
		var r := _spot_rect(active)
		_room.draw_rect(r.grow(3), Color(Style.SKY, 0.16))
		_room.draw_rect(r.grow(3), Color(Style.SKY, 0.95), false, 3.0)
	for spot in _last:
		_draw_mark(_spot_rect(spot).get_center(), _last[spot] != "empty", k)
	# Names: all of them (button), or the one under the pointer / picked by a tap.
	var taken: Array = []
	if _names_on():
		for spot in RoomArt.hit_order(scene):
			if spot != active:
				taken.append(_draw_tag(spot, false, taken))
	if active != "":
		_draw_tag(active, true, taken)


## The name of a place in a small pill over it (moved down if another name is there).
func _draw_tag(spot: String, strong: bool, taken: Array) -> Rect2:
	var f := Style.font("ui_bold")
	var fs := 13 if strong else (10 if narrow or short else 12)
	var txt := _spot_name(spot)
	var tw := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var r := _spot_rect(spot)
	var a := _art_rect()
	var box := Rect2(Vector2(r.get_center().x - tw / 2.0 - 6, r.position.y + 4), Vector2(tw + 12, fs + 8))
	box.position.x = clampf(box.position.x, a.position.x + 2, a.end.x - box.size.x - 2)
	if not strong:
		for _i in range(8):
			var hit := false
			for t in taken:
				if (t as Rect2).grow(2).intersects(box):
					hit = true
			if not hit:
				break
			box.position.y += box.size.y + 2
	box.position.y = clampf(box.position.y, a.position.y + 2, a.end.y - box.size.y - 2)
	var bg := Color(0.11, 0.14, 0.2, 0.92) if strong else Color(0.11, 0.14, 0.2, 0.72)
	if strong:
		_room.draw_rect(box.grow(2), Color(Style.SKY, 0.95))
	_room.draw_rect(box, bg)
	_room.draw_string(f, box.position + Vector2(6, fs + 2), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
	return box


## Searched: a green tick where something was found, a grey cross where nothing was.
func _draw_mark(c: Vector2, good: bool, k: float) -> void:
	var r := clampf(16.0 * k * 1.5, 9.0, 16.0)
	_room.draw_circle(c, r + 2, Color.WHITE)
	_room.draw_circle(c, r, Style.GREEN if good else Color("8f99a3"))
	if good:
		_room.draw_polyline(PackedVector2Array([c + Vector2(-r * 0.45, 0), c + Vector2(-r * 0.1, r * 0.38), c + Vector2(r * 0.5, -r * 0.35)]), Color.WHITE, maxf(2.0, r * 0.22))
	else:
		_room.draw_line(c + Vector2(-r * 0.38, -r * 0.38), c + Vector2(r * 0.38, r * 0.38), Color.WHITE, maxf(2.0, r * 0.2))
		_room.draw_line(c + Vector2(r * 0.38, -r * 0.38), c + Vector2(-r * 0.38, r * 0.38), Color.WHITE, maxf(2.0, r * 0.2))


## An honest sign that something is there: a corner of paper (and a glint in early cases).
## Smaller and paler as the cases get harder (observation, never luck).
func _draw_sign(spot: String, a: Vector2, lv: int, k: float) -> void:
	var scale: float = [1.0, 0.75, 0.55][lv - 1]
	var alpha: float = [1.0, 0.85, 0.65][lv - 1]
	var sz: float = 15.0 * scale * clampf(k * 1.6, 0.7, 1.3)
	var paper := Color(1, 1, 1, alpha)
	var pts := PackedVector2Array([a + Vector2(-sz, 0), a + Vector2(sz * 0.6, -sz * 0.7), a + Vector2(sz * 0.3, sz * 0.6)])
	_room.draw_colored_polygon(pts, paper)
	pts.append(pts[0])
	_room.draw_polyline(pts, Color(0.2, 0.2, 0.2, alpha * 0.75), 1.5)
	if lv == 1:
		var tw := 0.5 + 0.5 * sin(_t * 4.0 + float(hash(spot) % 7))
		var g := a + Vector2(sz * 1.2, -sz * 1.2)
		var gs: float = sz * (0.6 + 0.5 * tw)
		_room.draw_line(g + Vector2(-gs, 0), g + Vector2(gs, 0), Color(1, 0.8, 0.2, 0.95), 2.5)
		_room.draw_line(g + Vector2(0, -gs), g + Vector2(0, gs), Color(1, 0.8, 0.2, 0.95), 2.5)
