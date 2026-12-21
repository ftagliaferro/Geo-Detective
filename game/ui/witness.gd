## The witness (ADR-0019): pick two of three questions; catch a lie by presenting a piece
## of evidence that contradicts it. Who it is changes from city to city (ADR-0022): the café
## waiter face to face, a taxi driver on chat, or a wary newsstand seller who answers one
## more question if you talk to her the right way. Emits `closed`. setup() after adding to
## the tree.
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
var style := "cafe"
var _you_row: Control        # taxi chat: your last question, on the right
var _you: Label
var _approach_box: VBoxContainer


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
	style = state.source_style("contact") if state.has_method("source_style") else "cafe"
	var ps := 64.0 if (narrow or short) else 92.0
	# The scene: a drawing of where you meet them, with the witness in front.
	var scene := PanelContainer.new()
	scene.name = "WitnessScene"
	scene.add_theme_stylebox_override("panel", Style.box(Color("0f1a2b"), 16, 0, Color.TRANSPARENT, 0, false))
	scene.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	col.add_child(scene)
	var bg := TextureRect.new()
	bg.texture = load("res://assets/sources/witness_%s.svg" % style)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scene.add_child(bg)
	var pad := MarginContainer.new()
	for side in ["left", "top", "right", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 8)
	scene.add_child(pad)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	pad.add_child(head)
	var por := SuspectPortrait.new()
	var wid := "witness_%s_%d" % [state.current, state.stop]
	# The look fits the role: the waiter, the driver in a cap, the seller with long hair.
	var looks := {"cafe": {"hair_style": 0, "hat": false, "coat": 0}, "taxi": {"hat": true},
		"kiosk": {"hair_style": 2, "hat": false, "coat": 5}}
	por.setup({"id": wid, "traits": {}, "look": looks.get(style, {})})
	por.custom_minimum_size = Vector2(ps, ps * 1.15)
	head.add_child(por)
	var card := PanelContainer.new()
	# On wider screens the card leaves the right of the drawing visible.
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL if narrow else Control.SIZE_SHRINK_BEGIN
	if not narrow:
		card.custom_minimum_size = Vector2(320, 0)
	card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	card.add_theme_stylebox_override("panel", Style.box(Color(1, 1, 1, 0.9), 12, 8 if (narrow or short) else 10, Color.TRANSPARENT, 0, false))
	head.add_child(card)
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 2)
	card.add_child(hv)
	var role_key := "witness_role_%d" % (abs(hash(wid)) % 2)
	if style != "cafe":
		role_key = "witness_role_" + style
	_text(hv, main.loc.s(role_key), "display", 22 if narrow else 24, Style.INK)
	if style == "taxi":
		_text(hv, "● " + main.loc.s("witness_chat_online"), "ui_bold", 13, Style.GREEN.darkened(0.15))
	else:
		_text(hv, main.loc.s("witness_where", {"city": main._city(state.current)}), "ui_bold", 13, Style.CORAL)
	_status = _text(hv, "", "ui_bold", 13, Style.INK2)
	var talk: Control = col
	if style == "taxi":
		# A chat on your phone: their messages on the left, yours on the right.
		var chat := PanelContainer.new()
		chat.name = "WitnessChat"
		chat.add_theme_stylebox_override("panel", Style.box(Color("e7f0e9"), 16, 10, Color.TRANSPARENT, 0, false))
		col.add_child(chat)
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 6)
		chat.add_child(cv)
		talk = cv
		var yr := HBoxContainer.new()
		yr.alignment = BoxContainer.ALIGNMENT_END
		cv.add_child(yr)
		var yp := PanelContainer.new()
		yp.add_theme_stylebox_override("panel", Style.box(Color("d6f5c9"), 14, 10, Color.TRANSPARENT, 0, false))
		yr.add_child(yp)
		_you = _text(yp, "", "ui_bold", 15, Style.INK)
		_you.autowrap_mode = TextServer.AUTOWRAP_OFF
		_you_row = yr
		yr.visible = false
	var bubble := PanelContainer.new()
	bubble.add_theme_stylebox_override("panel", Style.box(Color.WHITE if style == "taxi" else Style.SURFACE2, 16, 12, Style.LINE, 1, false))
	talk.add_child(bubble)
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 6)
	bubble.add_child(bv)
	var hello := "witness_hello" if style == "cafe" else "witness_hello_" + style
	if style == "kiosk" and state.approached != "":
		hello = "witness_approach_ok" if state.approached == "right" else "witness_approach_bad"
	_bubble = _text(bv, main.loc.s(hello), "ui", 16, Style.INK)
	_bubble.name = "WitnessBubble"
	_extra = VBoxContainer.new()
	_extra.add_theme_constant_override("separation", 6)
	bv.add_child(_extra)
	_approach_box = VBoxContainer.new()
	_approach_box.name = "ApproachBox"
	_approach_box.add_theme_constant_override("separation", 6)
	col.add_child(_approach_box)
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
	_refresh_approach()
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


func _approach_pending() -> bool:
	return style == "kiosk" and state.approached == "" and state.asked.is_empty() and state.on_trail()


## The kiosk seller: read her mood and pick how to talk to her (questions wait meanwhile).
func _refresh_approach() -> void:
	for c in _approach_box.get_children():
		_approach_box.remove_child(c)
		c.queue_free()
	var pending := _approach_pending()
	_qbox.visible = not pending
	_approach_box.visible = pending
	if not pending:
		return
	var mood: String = state.witness_mood()
	_text(_approach_box, main.loc.s("witness_approach") + " " + main.loc.s("mood_" + mood), "ui_bold", 14, Style.INK2)
	var row: Container = VBoxContainer.new() if narrow else HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_approach_box.add_child(row)
	var moods: Array = Evidence.MOODS.duplicate()
	moods.sort_custom(func(a, b): return hash(state.current + a) < hash(state.current + b))
	for m in moods:
		var b := Button.new()
		b.name = "Approach_" + m
		b.text = main.loc.s("tone_" + m)
		b.focus_mode = Control.FOCUS_NONE
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(approach.bind(m))
		row.add_child(b)


func _find_approach(mood: String) -> Button:
	return _approach_box.find_child("Approach_" + mood, true, false) as Button


## Talk to the kiosk seller in one of the three tones (also used by tests).
func approach(mood: String) -> void:
	var r: Dictionary = state.approach(mood)
	if r.is_empty():
		return
	if r["right"]:
		Sfx.play("lock", -4.0)
		_bubble.text = main.loc.s("witness_approach_ok")
	else:
		Sfx.play("fail", -8.0)
		_bubble.text = main.loc.s("witness_approach_bad")
		Fx.shake(_bubble, 5)
	Fx.fade_in(_bubble, 0.2)
	_refresh()


## Ask a question (also used by tests).
func ask(q: String) -> void:
	var r: Dictionary = state.ask(q)
	if r.is_empty():
		return
	Sfx.play("pop", -6.0)
	for c in _extra.get_children():
		c.queue_free()
	if _you_row:
		var key: String = "witness_q_" + q
		if q == "where" and (state.is_final() or not state.on_trail()):
			key = "witness_q_where_final"
		_you.text = main.loc.s(key)
		_you_row.visible = true
		Fx.fade_in(_you_row, 0.15)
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
				_bubble.text = main.loc.s("witness_a_pay_taxi" if style == "taxi" else "witness_a_pay")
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
