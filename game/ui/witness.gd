## The café witness (ADR-0019): pick two of three questions; catch a lie by presenting
## a piece of evidence that contradicts it. Emits `closed`. setup() after adding to the tree.
extends PanelContainer

signal closed
signal answered(result: Dictionary)

const Style = preload("res://ui/style.gd")
const Fx = preload("res://ui/fx.gd")
const Sfx = preload("res://ui/sfx.gd")
const SuspectPortrait = preload("res://ui/suspect_portrait.gd")
const Evidence = preload("res://core/evidence.gd")
const EvidenceView = preload("res://ui/evidence_view.gd")

var main
var state
var narrow := false
var short := false
var _bubble: Label
var _extra: VBoxContainer
var _qbox: Container
var _status: Label
var _object_box: VBoxContainer


func setup(p_main, p_state) -> void:
	main = p_main
	state = p_state
	var vp := get_viewport().get_visible_rect().size
	narrow = vp.x < 600.0
	short = vp.y < 520.0
	custom_minimum_size = Vector2(minf(640.0, vp.x - 16.0) if narrow else 680.0, 0)
	add_theme_stylebox_override("panel", Style.box(Style.SURFACE, 22, 12 if narrow else 20))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8 if (narrow or short) else 12)
	add_child(col)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	col.add_child(head)
	var por := SuspectPortrait.new()
	var wid := "witness_%s_%d" % [state.current, state.stop]
	por.setup({"id": wid, "traits": {}})
	var ps := 64.0 if (narrow or short) else 92.0
	por.custom_minimum_size = Vector2(ps, ps * 1.15)
	head.add_child(por)
	var hv := VBoxContainer.new()
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hv.add_theme_constant_override("separation", 2)
	head.add_child(hv)
	var role: int = abs(hash(wid)) % 4
	_text(hv, main.loc.s("witness_role_%d" % role), "display", 22 if narrow else 24, Style.INK)
	_text(hv, main.loc.s("witness_where", {"city": main._city(state.current)}), "ui_bold", 13, Style.CORAL)
	_status = _text(hv, "", "ui_bold", 13, Style.INK2)
	var bubble := PanelContainer.new()
	bubble.add_theme_stylebox_override("panel", Style.box(Style.SURFACE2, 16, 12, Style.LINE, 1, false))
	col.add_child(bubble)
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 6)
	bubble.add_child(bv)
	_bubble = _text(bv, main.loc.s("witness_hello"), "ui", 16, Style.INK)
	_bubble.name = "WitnessBubble"
	_extra = VBoxContainer.new()
	_extra.add_theme_constant_override("separation", 6)
	bv.add_child(_extra)
	_qbox = VBoxContainer.new() if narrow else GridContainer.new()
	if _qbox is GridContainer:
		(_qbox as GridContainer).columns = 2
	_qbox.add_theme_constant_override("separation", 8)
	_qbox.add_theme_constant_override("h_separation", 8)
	_qbox.add_theme_constant_override("v_separation", 8)
	col.add_child(_qbox)
	_object_box = VBoxContainer.new()
	_object_box.add_theme_constant_override("separation", 6)
	col.add_child(_object_box)
	var leave := Button.new()
	leave.name = "LeaveWitness"
	leave.text = main.loc.s("witness_leave")
	leave.focus_mode = Control.FOCUS_NONE
	Style.primary(leave, Style.NAVY)
	leave.pressed.connect(func(): closed.emit())
	col.add_child(leave)
	_refresh()


func _text(parent: Control, s: String, f: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = s
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_override("font", Style.font(Style.for_text(s, f)))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l


func _refresh() -> void:
	for c in _qbox.get_children():
		_qbox.remove_child(c)
		c.queue_free()
	var left: int = state.questions_left()
	_status.text = main.loc.s("witness_left_one" if left == 1 else "witness_left", {"n": left}) if left > 0 else main.loc.s("witness_none_left")
	var final_city: bool = state.is_final() or not state.on_trail()
	for q in Evidence.QUESTION_IDS:
		var b := Button.new()
		b.name = "Ask_" + q
		var key: String = "witness_q_" + q
		if q == "where" and final_city:
			key = "witness_q_where_final"
		b.text = main.loc.s(key)
		b.focus_mode = Control.FOCUS_NONE
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.disabled = q in state.asked or left <= 0
		if q in state.asked:
			b.text = "✓ " + b.text
		b.pressed.connect(ask.bind(q))
		_qbox.add_child(b)
	for c in _object_box.get_children():
		_object_box.remove_child(c)
		c.queue_free()
	if state.can_object():
		var ob := Button.new()
		ob.name = "ObjectButton"
		ob.text = main.loc.s("witness_object")
		ob.focus_mode = Control.FOCUS_NONE
		Style.primary(ob, Style.ROSE)
		ob.disabled = state.found_items().is_empty()
		ob.pressed.connect(_show_objection)
		_object_box.add_child(ob)
		if state.found_items().is_empty():
			_text(_object_box, main.loc.s("witness_object_none"), "ui", 13, Style.MUTED)


## Ask a question (also used by tests).
func ask(q: String) -> void:
	var r: Dictionary = state.ask(q)
	if r.is_empty():
		return
	Sfx.play("pop", -6.0)
	for c in _extra.get_children():
		c.queue_free()
	match q:
		"where":
			var clue: Dictionary = r["clue"]
			if clue.get("kind", "") in ["dest", "fact"]:
				_bubble.text = main.loc.s("witness_a_where", {"text": main._card_text(clue)})
			elif clue.get("kind", "") in ["trait", "hide"]:
				_bubble.text = main._card_text(clue)
			else:
				_bubble.text = main.loc.s("witness_a_nothing")
		"pay":
			if r.get("none", false):
				_bubble.text = main.loc.s("witness_a_card")
			else:
				var it: Dictionary = r["item"]
				_bubble.text = main.loc.s("witness_a_pay")
				var ev := EvidenceView.new()
				ev.custom_minimum_size = Vector2(0, 96 if (narrow or short) else 118)
				_extra.add_child(ev)
				ev.setup(it, main.ev_texts(it))
				_text(_extra, main.ev_line(it), "ui_bold", 14, Style.INK)
		"look":
			var tr: Dictionary = r["trait"]
			if tr.is_empty():
				_bubble.text = main.loc.s("witness_a_look_none")
			else:
				_bubble.text = main.loc.s("witness_a_look", {"what": main.trait_seen(tr)})
	Fx.fade_in(_bubble, 0.2)
	answered.emit(r)
	_refresh()


func _show_objection() -> void:
	for c in _object_box.get_children():
		_object_box.remove_child(c)
		c.queue_free()
	_text(_object_box, main.loc.s("witness_object_pick"), "ui_bold", 13, Style.ROSE)
	var grid := GridContainer.new()
	grid.columns = 1 if narrow else 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	_object_box.add_child(grid)
	for it in state.found_items():
		var b := Button.new()
		b.name = "Present_" + str(it["id"])
		b.text = main.ev_line(it)
		if Style.for_text(b.text) != "ui":
			b.add_theme_font_override("font", Style.font("script"))
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(present.bind(str(it["id"])))
		grid.add_child(b)


## Present a piece of evidence against the statement (also used by tests).
func present(id: String) -> void:
	var r: Dictionary = state.object(id)
	if r.is_empty():
		return
	for c in _extra.get_children():
		c.queue_free()
	if r.get("right", false):
		Sfx.play("stamp", -4.0)
		_bubble.text = main.loc.s("witness_confess", {"text": main._card_text(r["clue"])})
		_bubble.add_theme_color_override("font_color", Style.GREEN.darkened(0.3))
	else:
		Sfx.play("fail", -6.0)
		_bubble.text = main.loc.s("witness_object_wrong")
		Fx.shake(self)
	answered.emit(r)
	_refresh()
