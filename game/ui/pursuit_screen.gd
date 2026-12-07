## The pursuit screen (ADR-0017): plays one run of core/pursuit.gd in real time.
## Portrait phones: one column for one thumb (score, the road, clues, four destinations at
## the bottom). Landscape phones and PC: clues on the left, destinations on the right.
## Emits `finished` when the case is won or lost (or the player quits).
extends Control

signal finished(run, quit: bool)

const Style = preload("res://ui/style.gd")
const Fx = preload("res://ui/fx.gd")
const Sfx = preload("res://ui/sfx.gd")
const IconView = preload("res://ui/icon_view.gd")
const FlagView = preload("res://ui/flag_view.gd")
const SuspectPortrait = preload("res://ui/suspect_portrait.gd")
const Minigame = preload("res://ui/minigame.gd")
const Pursuit = preload("res://core/pursuit.gd")
const FitBox = preload("res://ui/fit_box.gd")
const RoofChase = preload("res://ui/roof_chase.gd")
const ChaseView = preload("res://ui/chase_view.gd")

const PIXELATE := """
shader_type canvas_item;
uniform float cells = 8.0;
void fragment() {
	vec2 uv = (floor(UV * cells) + 0.5) / cells;
	COLOR = texture(TEXTURE, uv);
}
"""

var main            # ui/main.gd (data, loc, layout helpers)
var run             # core/pursuit.gd
var tutorial := false
var portrait := true
var _paused := false
var _busy := true           # countdowns, flights, mini-games: the clock does not run
var _ended := false
var _shown_d := 40.0
var _alarm := false
var _hint_step := ""
var _hint_target: Control = null
var _t_flash := 0.0

# nodes
var _root: BoxContainer
var _left: VBoxContainer
var _score: Label
var _progress: Label
var _combo: PanelContainer
var _combo_label: Label
var _track: Control
var _suspect_row: HFlowContainer
var _question: Label
var _photo: TextureRect
var _photo_mat: ShaderMaterial
var _tag_label: Label
var _tag_icon: Control
var _msg_box: VBoxContainer          # intercepted-message rounds: the lines
var _msg_wrap: Control               # the message layer inside the big card
var _msg_lines: Array = []           # [{label, text, shown, jammed}]
var _taunt: PanelContainer
var _msg_hint_done := false
var _cards: Array = []      # [{panel, content, veil, bar, index}]
var _options: GridContainer
var _play_area: Control      # cards + options (hidden at the arrest)
var _arrest: Control
var _arrest_bar: ProgressBar
var _layer: Control          # floating texts, flashes, overlays
var _hint: PanelContainer
var _hint_label: Label
var _hint_ok: Button


func setup(p_main, p_run, p_tutorial := false) -> void:
	main = p_main
	run = p_run
	tutorial = p_tutorial
	set_anchors_preset(Control.PRESET_FULL_RECT)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var vp: Vector2 = main._vp()
	portrait = vp.y >= vp.x
	_shown_d = run.d
	_build()
	_start_round_ui()
	_countdown()


func _s(key: String, args := {}) -> String:
	return main.loc.s(key, args)


func _city(id: String) -> String:
	return main.loc.t(main.data.cities[id]["name"])


func _country(id: String) -> String:
	return main.loc.t(main.data.cities[id]["country"])


# ======================================================================
# Layout
# ======================================================================

func _build() -> void:
	_root = VBoxContainer.new() if portrait else HBoxContainer.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_theme_constant_override("separation", 8 if portrait else 14)
	add_child(_root)
	_left = _vb(_root, 8)
	_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_hud(_left)
	_track_view(_left)
	_suspects(_left)
	if portrait:
		# One column: question, photo, the three cards, the four destinations at the thumb.
		_play_area = _vb(_left, 8)
		_play_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_question_row(_play_area)
		_photo_card(_play_area)
		_card_row(_play_area)
		_option_grid(_play_area)
	else:
		# Wide: the photo under the road; question, cards and destinations on the right.
		_photo_card(_left)
		_play_area = _vb(_root, 10)
		_play_area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_play_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_play_area.size_flags_stretch_ratio = 0.9
		_question_row(_play_area)
		_card_row(_play_area)
		_option_grid(_play_area)
	_layer = Control.new()
	_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_layer)
	_layer.draw.connect(_draw_layer)


func _vb(parent: Control, sep: int) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	parent.add_child(v)
	return v


func _lbl(parent: Control, text: String, px: int, col: Color, font := "ui") -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", col)
	if font != "ui":
		l.add_theme_font_override("font", Style.font(font))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _panel(parent: Control, bg: Color, pad := 10, radius := 16, border := Color.TRANSPARENT) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Style.box(bg, radius, pad, border, 1 if border != Color.TRANSPARENT else 0, false))
	parent.add_child(p)
	return p


func _hud(parent: Control) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	parent.add_child(h)
	var pause := Button.new()
	pause.name = "PauseButton"
	pause.focus_mode = Control.FOCUS_NONE
	pause.custom_minimum_size = Vector2(46, 46)
	pause.pressed.connect(_pause)
	var pi := IconView.new()
	pi.setup("pause", Style.INK, 22)
	pi.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause.add_child(pi)
	h.add_child(pause)
	var info := _vb(h, 0)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_progress = _lbl(info, "", 13, Style.MUTED, "ui_bold")
	_score = _lbl(info, "0", 26, Style.INK, "display")
	_combo = _panel(h, Style.CORAL, 8, 14)
	_combo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var ch := HBoxContainer.new()
	ch.add_theme_constant_override("separation", 4)
	_combo.add_child(ch)
	var fl := IconView.new()
	fl.setup("flame", Color.WHITE, 20)
	ch.add_child(fl)
	_combo_label = _lbl(ch, "x1", 20, Color.WHITE, "display")
	_combo.visible = false


func _track_view(parent: Control) -> void:
	_track = Control.new()
	_track.name = "Track"
	_track.custom_minimum_size = Vector2(0, 66 if portrait else 74)
	_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_track.draw.connect(_draw_track)
	parent.add_child(_track)


func _suspects(parent: Control) -> void:
	_suspect_row = HFlowContainer.new()
	_suspect_row.name = "SuspectRow"
	_suspect_row.add_theme_constant_override("h_separation", 6)
	_suspect_row.add_theme_constant_override("v_separation", 4)
	parent.add_child(_suspect_row)
	_refresh_suspects()


func _refresh_suspects() -> void:
	if run.mode == "endless":
		_suspect_row.visible = false
		return
	for c in _suspect_row.get_children():
		_suspect_row.remove_child(c)
		c.queue_free()
	_lbl(_suspect_row, _s("p_suspect"), 13, Style.INK2, "ui_bold").size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for i in range(run.features.size()):
		var known: bool = i < run.known
		var chip := _panel(_suspect_row, Color(Style.ROSE, 0.12) if known else Style.BG2, 5, 10)
		_lbl(chip, _s("feat_" + str(run.features[i])) if known else "?", 13, Style.ROSE.darkened(0.15) if known else Style.MUTED, "ui_bold")


func _question_row(parent: Control) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	parent.add_child(h)
	_question = _lbl(h, "", 22 if portrait else 24, Style.INK, "display")
	_question.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _photo_card(parent: Control) -> void:
	var p := _panel(parent, Color("0f1a2b"), 0, 18)
	p.name = "PhotoCard"
	p.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	p.custom_minimum_size = Vector2(0, 150 if portrait else 170)
	_photo = TextureRect.new()
	_photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var sh := Shader.new()
	sh.code = PIXELATE
	_photo_mat = ShaderMaterial.new()
	_photo_mat.shader = sh
	_photo.material = _photo_mat
	p.add_child(_photo)
	var tag := _panel(p, Color(0, 0, 0, 0.55), 6, 8)
	tag.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	tag.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var th := HBoxContainer.new()
	th.add_theme_constant_override("separation", 6)
	tag.add_child(th)
	var ic := IconView.new()
	ic.setup("cctv", Color.WHITE, 16)
	th.add_child(ic)
	_tag_icon = ic
	_tag_label = _lbl(th, _s("p_card_photo").to_upper(), 11, Color.WHITE, "ui_bold")
	# Intercepted-message rounds use the same slot: three lines on a dark screen.
	var mm := MarginContainer.new()
	for side in ["left", "right", "bottom"]:
		mm.add_theme_constant_override("margin_" + side, 16)
	mm.add_theme_constant_override("margin_top", 44)
	p.add_child(mm)
	_msg_wrap = mm
	# The lines never push the screen: if long, they shrink to fit the card (ui/fit_box.gd).
	var fit := FitBox.new()
	fit.name = "MessageFit"
	mm.add_child(fit)
	_msg_box = _vb(fit, 12 if portrait else 14)
	_msg_box.name = "MessageCard"
	for i in range(3):
		var l := _lbl(_msg_box, "", 15 if main.compact else 21, Color("d7f5e3"), "mono")
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_msg_lines.append({"label": l, "text": "", "shown": false, "jammed": false})
	mm.visible = false


func _card_row(parent: Control) -> void:
	var row := HBoxContainer.new()
	row.name = "ClueCards"
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	for i in range(1, 4):
		var p := _panel(row, Style.SURFACE, 8, 14, Style.LINE)
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		p.custom_minimum_size = Vector2(0, 92 if portrait else 100)
		var v := _vb(p, 2)
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		var content := _vb(v, 2)
		content.alignment = BoxContainer.ALIGNMENT_CENTER
		content.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var veil := _vb(v, 4)
		veil.alignment = BoxContainer.ALIGNMENT_CENTER
		veil.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var q := _lbl(veil, "?", 30, Style.LINE.darkened(0.15), "display")
		q.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 5)
		bar.max_value = 1.0
		bar.add_theme_stylebox_override("fill", Style.box(Style.CORAL, 3, 0, Color.TRANSPARENT, 0, false))
		bar.add_theme_stylebox_override("background", Style.box(Style.BG2, 3, 0, Color.TRANSPARENT, 0, false))
		veil.add_child(bar)
		_cards.append({"panel": p, "content": content, "veil": veil, "bar": bar, "index": i})


func _option_grid(parent: Control) -> void:
	_options = GridContainer.new()
	_options.name = "Options"
	_options.columns = 2
	_options.add_theme_constant_override("h_separation", 8)
	_options.add_theme_constant_override("v_separation", 8)
	_options.size_flags_vertical = Control.SIZE_SHRINK_END if portrait else Control.SIZE_EXPAND_FILL
	parent.add_child(_options)


# ======================================================================
# Rounds
# ======================================================================

func _start_round_ui() -> void:
	var lg: Dictionary = run.current()
	if lg.is_empty():
		return
	_question.text = _s("p_where")
	_progress.text = (_s("p_endless_n", {"n": run.leg + 1}) if run.mode == "endless" else _s("p_city_n", {"n": run.leg + 1, "total": run.legs.size()})) + "  ·  " + _s("p_from", {"city": _city(lg["from"])})
	# Big card: the street camera, or an intercepted message
	var msg: bool = lg.get("type") == "wiretap"
	_photo.visible = not msg
	_msg_wrap.visible = msg
	_tag_icon.call("setup", "wiretap" if msg else "cctv", Color.WHITE, 16)
	_tag_label.text = _s("p_card_message" if msg else "p_card_photo").to_upper()
	if msg:
		var lines: Array = lg["cards"][0]["lines"]
		for i in range(_msg_lines.size()):
			var ml: Dictionary = _msg_lines[i]
			ml["text"] = main.loc.t(lines[i]) if i < lines.size() else ""
			ml["shown"] = false
			ml["jammed"] = lg.get("twist") == "jam"
			(ml["label"] as Label).text = ""
	else:
		var path: String = lg["cards"][0]["image"]
		_photo.texture = load(path) if ResourceLoader.exists(path) else null
		_photo_mat.set_shader_parameter("cells", 6.0)
	# Small cards (hidden until their time)
	for c in _cards:
		for n in (c["content"] as Control).get_children():
			(c["content"] as Control).remove_child(n)
			n.queue_free()
		var card: Dictionary = lg["cards"][c["index"]]
		_fill_card(c["content"], card)
		(c["content"] as Control).visible = false
		(c["veil"] as Control).visible = true
		(c["panel"] as Control).modulate = Color.WHITE
		(c["panel"] as Control).visible = card["type"] != "none"
	# Options
	for b in _options.get_children():
		_options.remove_child(b)   # now, so the new buttons keep their names (Option_<city>)
		b.queue_free()
	var k := 0
	for o in lg["options"]:
		k += 1
		_options.add_child(_option_button(o, k))
	_update_cards()
	_maybe_taunt()


func _fill_card(parent: Control, card: Dictionary) -> void:
	match card["type"]:
		"info":
			var cat: String = card["cat"]
			var head := HBoxContainer.new()
			head.alignment = BoxContainer.ALIGNMENT_CENTER
			head.add_theme_constant_override("separation", 4)
			parent.add_child(head)
			var ic := IconView.new()
			ic.setup({"language": "wiretap", "currency": "money", "continent": "globe"}.get(cat, "globe"), Style.SKY, 16)
			head.add_child(ic)
			_lbl(head, _s("p_card_" + cat).to_upper(), 11, Style.MUTED, "ui_bold")
			var raw: String = main.loc.t(main.data.facts["values"][cat][card["value"]])
			var val := _lbl(parent, raw.left(1).to_upper() + raw.substr(1), 17, Style.INK, "display")
			val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			val.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		"flag":
			var f := FlagView.new()
			f.custom_minimum_size = Vector2(0, 54 if portrait else 60)
			f.size_flags_vertical = Control.SIZE_EXPAND_FILL
			parent.add_child(f)
			f.setup(card["cc"])
		"sea":
			var sh := HBoxContainer.new()
			sh.alignment = BoxContainer.ALIGNMENT_CENTER
			sh.add_theme_constant_override("separation", 4)
			parent.add_child(sh)
			var si := IconView.new()
			si.setup("plane", Style.SKY, 16)
			sh.add_child(si)
			_lbl(sh, _s("p_card_sea").to_upper(), 11, Style.MUTED, "ui_bold")
			var sl := _lbl(parent, _s("p_card_sea_d"), 13, Style.INK, "ui_bold")
			sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		"landmark":
			var head2 := HBoxContainer.new()
			head2.alignment = BoxContainer.ALIGNMENT_CENTER
			head2.add_theme_constant_override("separation", 4)
			parent.add_child(head2)
			var st := IconView.new()
			st.setup("star", Style.GOLD.darkened(0.1), 16)
			head2.add_child(st)
			_lbl(head2, _s("p_card_landmark").to_upper(), 11, Style.MUTED, "ui_bold")
			var lm := _lbl(parent, main.loc.t(card["text"]), 15, Style.INK, "display")
			lm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			lm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _option_button(city_id: String, key := 0) -> Button:
	var b := Button.new()
	b.name = "Option_" + city_id
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.size_flags_vertical = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 66 if portrait else 72)
	for st in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(st, Style.box(Style.SURFACE if st != "pressed" else Style.SURFACE2, 16, 8, Style.NAVY if st == "hover" else Style.LINE, 2, true))
	b.add_theme_stylebox_override("disabled", Style.box(Color("fbe4e4"), 16, 8, Color(Style.ROSE, 0.5), 2, false))
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var n := _lbl(v, _city(city_id), 19, Style.INK, "display")
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var c := _lbl(v, _country(city_id), 13, Style.INK2)
	c.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if key > 0 and not main.compact:
		_key_badge(b, key)   # PC: keys 1-4 pick a destination
	b.pressed.connect(_on_option.bind(city_id, b))
	return b


func _update_cards() -> void:
	var shown: int = run.cards_shown()
	_photo_mat.set_shader_parameter("cells", lerpf(6.0, 170.0, pow(run.photo_clarity(), 1.6)))
	if _msg_wrap.visible:
		for i in range(_msg_lines.size()):
			var ml: Dictionary = _msg_lines[i]
			var lab: Label = ml["label"]
			if i < shown and not ml["shown"]:
				ml["shown"] = true
				lab.text = _jam(ml["text"]) if ml["jammed"] else "› " + ml["text"]
				Fx.type_in(lab, 70.0)
				Sfx.play("static" if ml["jammed"] else "tick", -10.0)
			elif ml["shown"] and ml["jammed"] and run.t >= i * Pursuit.CARD_EVERY + 2.0:
				ml["jammed"] = false
				lab.text = "› " + ml["text"]
				lab.visible_ratio = 1.0
				Fx.pulse(lab, 1)
	for c in _cards:
		var i: int = c["index"]
		var visible_now: bool = i < shown
		if visible_now and (c["veil"] as Control).visible:
			(c["veil"] as Control).visible = false
			(c["content"] as Control).visible = true
			Fx.pop_in(c["panel"], 0.0, 6.0)
			Sfx.play("tick", -8.0, 1.0 + 0.08 * i)
		elif not visible_now:
			var start: float = (i - 1) * Pursuit.CARD_EVERY
			(c["bar"] as ProgressBar).value = clampf((run.t - start) / Pursuit.CARD_EVERY, 0.0, 1.0)


func _process(delta: float) -> void:
	if _ended:
		return
	_shown_d = lerpf(_shown_d, run.d, minf(1.0, delta * 6.0))
	_track.queue_redraw()
	if _hint_target:
		_layer.queue_redraw()
	if _paused or _busy:
		return
	match run.status:
		"playing":
			run.tick(delta)
			_update_cards()
			if run.d > 78.0 and not _alarm:
				_alarm = true
				Sfx.play("siren", -10.0)
			elif run.d < 70.0:
				_alarm = false
			if run.status == "lost":
				_end()
		"arrest":
			run.arrest_tick(delta)
			_arrest_bar.value = run.arrest_left
			if run.status == "lost":
				_end()


func _on_option(city_id: String, b: Button) -> void:
	if _busy or _paused or run.status != "playing":
		return
	var r: Dictionary = run.answer(city_id)
	if r.is_empty():
		return
	if not r["ok"]:
		b.disabled = true
		Fx.shake(b, 10.0)
		_flash(Color(Style.ROSE, 0.22))
		_float(_s("p_wrong"), b.get_global_rect().get_center() - global_position, Style.ROSE, 22)
		Sfx.play("fail", -4.0)
		_vibrate(70)
		_update_combo()
		if run.status == "lost":
			_end()
		return
	_hide_hint("options")
	# Right: celebrate, fly, next round.
	_busy = true
	var sb := Style.box(Color("e3f6ec"), 16, 8, Style.GREEN, 3, false)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	Fx.pulse(b, 1)
	Sfx.play("coin", -2.0, 1.0 + 0.06 * minf(run.streak, 6))
	_vibrate(25)
	var c := b.get_global_rect().get_center() - global_position
	_float("+%d" % r["points"], c, Style.GREEN, 26)
	if r["perfect"]:
		_float(_s("p_perfect"), c + Vector2(0, -44), Style.CORAL, 30)
	_count_score()
	_update_combo()
	await get_tree().create_timer(0.45).timeout
	if _ended:
		return
	if r.get("caught", false):
		await _banner(_s("p_endless_caught" if run.mode == "endless" else "p_corner", {"n": r.get("bonus", 0)}), Style.CORAL, "cuffs")
		_count_score()
		if r.get("revealed", false):
			_refresh_suspects()
			Fx.pulse(_suspect_row, 2)
	await _fly(r["to"])
	if run.status == "sighting":
		await _sighting()
	if run.status == "action":
		await _action()
	if run.status == "arrest":
		_show_arrest()
		return
	_start_round_ui()
	_busy = false
	if tutorial and run.leg == 1:
		_show_hint("track", _s("tut_p_track"), _track, false, 2.8)
	elif tutorial and run.current().get("type") == "wiretap" and not _msg_hint_done:
		_msg_hint_done = true
		_show_hint("message", _s("tut_p_message"), _find_child("PhotoCard"), false, 3.5)


func _update_combo() -> void:
	var m: float = run.combo()
	_combo.visible = m > 1.0
	_combo_label.text = _s("p_combo", {"n": ("%.1f" % m).trim_suffix(".0")})
	if m > 1.0:
		Fx.pulse(_combo, 1)


func _count_score() -> void:
	var from := int(_score.text) if _score.text.is_valid_int() else 0
	Fx.count(_score, from, run.score, "%d", 0.5)


# ======================================================================
# Transitions: countdown, flight, sighting
# ======================================================================

func _countdown() -> void:
	_busy = true
	var box := _overlay_box(Color(Style.NAVY, 0.92))
	var v := _vb(box, 10)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.custom_minimum_size.x = minf(560.0, main._vp().x - 40.0)   # wrapped text needs a width
	var title := ""
	var sub := ""
	match run.mode:
		"case":
			var cd: Dictionary = main.data.cases[run.case_id]
			title = main.loc.t(cd["title"])
			sub = main.loc.t(cd["crime"])
		"daily":
			title = _s("p_daily_title")
		"endless":
			title = _s("p_endless_title")
			sub = _s("p_endless_intro")
	var tl := _lbl(v, title, 28 if portrait else 34, Color.WHITE, "display")
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if sub != "":
		var sl := _lbl(v, sub, 15, Color(1, 1, 1, 0.8))
		sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if run.mode != "endless" and run.known > 0:
		var w := _lbl(v, _s("p_witness", {"f": _s("feat_" + str(run.features[0]))}), 17, Color("ffb59e"), "ui_bold")
		w.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		w.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var num := _lbl(v, "3", 72, Style.CORAL, "display")
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Fx.pop_in(box.get_child(0) if box.get_child_count() > 0 else box)
	var steps := ["3", "2", "1", _s("p_go")]
	var wait := 1.1 if run.mode == "case" and int(main.data.cases[run.case_id]["number"]) <= 1 else 0.6
	await get_tree().create_timer(wait).timeout
	for s in steps:
		if not is_inside_tree():
			return
		num.text = s
		num.pivot_offset = num.size / 2.0
		num.scale = Vector2(1.6, 1.6)
		num.create_tween().tween_property(num, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK)
		Sfx.play("tick" if s != steps[-1] else "whoosh", -4.0)
		await get_tree().create_timer(0.42).timeout
	_close(box)
	_busy = false
	if tutorial:
		_show_hint("cards", _s("tut_p_cards"), _find_child("PhotoCard"), true)


func _fly(to: String) -> void:
	Sfx.play("whoosh", -6.0)
	var box := _overlay_box(Color(Style.NAVY, 0.88))
	var v := _vb(box, 6)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	var ic := IconView.new()
	ic.setup("plane", Color.WHITE, 46)
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(ic)
	var n := _lbl(v, _city(to).to_upper(), 40 if portrait else 48, Color.WHITE, "display")
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var c := _lbl(v, _country(to), 17, Color(1, 1, 1, 0.75))
	c.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Fx.pop_in(ic, 0.0, -30.0)
	Fx.pop_in(n, 0.05, 20.0)
	await get_tree().create_timer(0.85).timeout
	_close(box)


func _sighting() -> void:
	var mg := Minigame.new()
	mg.name = "SightingGame"
	var holder := _overlay_box(Color(Style.INK, 0.55))
	holder.add_child(mg)
	var lg_city: String = run.legs[run.leg - 1]["to"]
	var next_f: String = str(run.features[run.known]) if run.mode != "endless" and run.known < run.features.size() else ""
	mg.setup("sighting", {"title": _s("p_sight_title"), "hint": _s("p_sight_hint", {"city": _city(lg_city)}),
		"status": main.loc.s("sighting_status"), "win": _s("p_sight_won", {"f": _s("feat_" + next_f)}) if next_f != "" else _s("p_sight_won", {"f": ""}),
		"lose": _s("p_sight_lost")}, run.seed_value + run.leg)
	var ok: bool = await mg.finished
	_close(holder)
	run.resolve_sighting(ok)
	_refresh_suspects()
	if ok:
		Fx.pulse(_suspect_row, 2)
	_count_score()


## The action chase (ADR-0018): rooftops, a car chase or a boat chase, by city.
func _action() -> void:
	var city: String = run.legs[run.leg - 1]["to"]
	var kind := "canal" if city in main.WATER_CITIES else ("roof" if run.leg % 2 == 0 else "street")
	var box := _overlay_box(Color(Style.NAVY, 0.94))
	var vp: Vector2 = main._vp()
	var v := _vb(box, 8)
	v.custom_minimum_size.x = minf(vp.x - 24.0, 900.0)
	var short: bool = vp.y < 500.0
	var t := _lbl(v, _s("p_action_title_" + kind, {"city": _city(city)}), 24 if portrait else (19 if short else 28), Color.WHITE, "display")
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var help := _lbl(v, main.loc.s("chase_help_" + kind), 12 if short else (13 if portrait else 14), Color(1, 1, 1, 0.8))
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var frame := _panel(v, Color("0f1a2b"), 4, 16)
	frame.name = "ActionFrame"
	var chase: Control = main._make_chase(kind, false)
	chase.name = "ActionChase"
	chase.custom_minimum_size = Vector2(v.custom_minimum_size.x - 8.0, clampf(vp.y * (0.55 if portrait else 0.6), 180.0, 430.0) if not short else vp.y - 200.0)
	frame.add_child(chase)
	if kind == "canal":
		chase.set_canal_theme()
	var go := _lbl(v, "3", 28 if short else 40, Style.CORAL, "display")
	go.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Sfx.play("siren", -6.0)
	for k in ["3", "2", "1", _s("p_action_go")]:
		if not is_inside_tree():
			return
		go.text = k
		Sfx.play("tick", -6.0)
		await get_tree().create_timer(0.55).timeout
	go.text = ""
	chase.start(run.seed_value + run.leg)
	var won: bool = await chase.finished
	_close(box)
	var before: int = run.score
	run.resolve_action(won)
	_refresh_suspects()
	if won:
		await _banner(_s("p_action_won", {"n": run.score - before}), Style.GREEN, "cuffs")
		Fx.pulse(_suspect_row, 2)
	else:
		await _banner(_s("p_action_lost"), Style.ROSE)
	_count_score()


## Now and then the thief taunts you (their messages from the story, far or close).
func _maybe_taunt() -> void:
	if run.leg == 0 or run.leg % 3 != 1:
		return
	var kind := "far" if run.d > 55.0 else ("close" if run.d < 30.0 else "")
	if kind == "":
		return
	var msgs: Array = main.data.story.get("messages", {}).get(kind, [])
	if msgs.is_empty():
		return
	if _taunt and is_instance_valid(_taunt):
		_taunt.queue_free()
	var text: String = main.loc.t(msgs[(run.leg + run.seed_value) % msgs.size()]).replace("{city}", _city(run.current()["from"]))
	_taunt = _panel(_layer, Style.NAVY, 8, 12)
	_taunt.name = "Taunt"
	_taunt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := _lbl(_taunt, text, 13, Color.WHITE, "mono")
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = minf(320.0, _track.size.x - 24.0)
	_taunt.reset_size()
	var tr := _track.get_global_rect()
	tr.position -= global_position
	var thief_x: float = tr.position.x + tr.size.x * (0.07 + 0.79 * clampf(run.d / 100.0, 0.0, 1.0))
	_taunt.position = Vector2(clampf(thief_x - _taunt.size.x / 2.0, 4.0, size.x - _taunt.size.x - 4.0), tr.end.y + 2.0)
	_taunt.modulate.a = 0.0
	var tw := _taunt.create_tween()
	tw.tween_property(_taunt, "modulate:a", 1.0, 0.2)
	tw.tween_interval(2.8)
	tw.tween_property(_taunt, "modulate:a", 0.0, 0.4)
	tw.tween_callback(_taunt.queue_free)


## Zero Signal interference: every third word blacked out (the line clears after 2 s).
func _jam(text: String) -> String:
	var words := text.split(" ")
	for i in range(words.size()):
		if i % 3 == 1:
			words[i] = "▮".repeat(clampi(words[i].length(), 2, 8))
	return "› " + " ".join(words)


func _key_badge(b: Control, key: int) -> void:
	var kb := Label.new()
	kb.text = str(key)
	kb.add_theme_font_override("font", Style.font("ui_bold"))
	kb.add_theme_font_size_override("font_size", 12)
	kb.add_theme_color_override("font_color", Style.MUTED)
	kb.position = Vector2(12, 8)
	kb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(kb)


## PC: 1-4 pick a destination (1-6 a suspect at the arrest), Esc or P pauses.
func _unhandled_input(event: InputEvent) -> void:
	if _ended or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var key: int = (event as InputEventKey).keycode
	if key in [KEY_ESCAPE, KEY_P]:
		if not _paused and not _busy:
			_pause()
		get_viewport().set_input_as_handled()
		return
	var n := -1
	if key >= KEY_1 and key <= KEY_9:
		n = key - KEY_1
	elif key >= KEY_KP_1 and key <= KEY_KP_9:
		n = key - KEY_KP_1
	if n < 0 or _paused or _busy:
		return
	var holder: Node = null
	if run.status == "playing":
		holder = _options
	elif run.status == "arrest" and _arrest:
		holder = _arrest.find_child("Lineup", true, false)
	if holder and n < holder.get_child_count():
		var b := holder.get_child(n) as Button
		if b and not b.disabled:
			b.pressed.emit()
			get_viewport().set_input_as_handled()


func _banner(text: String, col: Color, icon := "") -> void:
	var box := _overlay_box(Color(0, 0, 0, 0))
	var p := _panel(box, col, 18, 22)
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	p.add_child(h)
	if icon != "":
		var ic := IconView.new()
		ic.setup(icon, Color.WHITE, 34)
		h.add_child(ic)
	_lbl(h, text, 26, Color.WHITE, "display")
	Fx.pop_in(p)
	Sfx.play("success", -4.0)
	await get_tree().create_timer(1.1).timeout
	_close(box)


## A full-screen layer for transitions (blocks taps on the game below). Returns the
## centre box to put things in; close it with _close().
func _overlay_box(bg: Color) -> CenterContainer:
	var dim := ColorRect.new()
	dim.color = bg
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.add_child(cc)
	return cc


func _close(box: Control) -> void:
	if is_instance_valid(box) and is_instance_valid(box.get_parent()):
		box.get_parent().queue_free()


# ======================================================================
# Arrest
# ======================================================================

func _show_arrest() -> void:
	_busy = true
	_alarm = false
	Sfx.play("siren", -6.0)
	if tutorial:
		run.arrest_left += 5.0
		run.arrest_limit += 5.0
	_play_area.visible = false
	var photo := _find_child("PhotoCard")
	if photo:
		photo.visible = false
	_arrest = _vb(_left, 10)
	_arrest.name = "Arrest"
	_arrest.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_arrest.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var t := _lbl(_arrest, _s("p_arrest_title"), 32 if portrait else (26 if main._vp().y < 500.0 else 38), Style.CORAL, "display")
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var hint := _lbl(_arrest, _s("p_arrest_hint"), 15, Style.INK2)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_arrest_bar = ProgressBar.new()
	_arrest_bar.show_percentage = false
	_arrest_bar.custom_minimum_size = Vector2(0, 10)
	_arrest_bar.max_value = run.arrest_limit
	_arrest_bar.value = run.arrest_left
	_arrest_bar.add_theme_stylebox_override("fill", Style.box(Style.CORAL, 5, 0, Color.TRANSPARENT, 0, false))
	_arrest_bar.add_theme_stylebox_override("background", Style.box(Style.BG2, 5, 0, Color.TRANSPARENT, 0, false))
	_arrest.add_child(_arrest_bar)
	var short: bool = main._vp().y < 500.0
	var grid := GridContainer.new()
	grid.name = "Lineup"
	grid.columns = 6 if short else 3   # short landscape screens: one row of six
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_arrest.add_child(grid)
	for sid in run.lineup:
		grid.add_child(_suspect_button(sid))
	Fx.pop_in(_arrest)
	await get_tree().create_timer(0.5).timeout
	_busy = false
	if tutorial:
		_show_hint("arrest", _s("tut_p_arrest"), grid, false)


func _suspect_button(sid: String) -> Button:
	var b := Button.new()
	b.name = "Suspect_" + sid
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.size_flags_vertical = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 112 if portrait else (96 if main._vp().y < 500.0 else 120))
	for st in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(st, Style.box(Style.SURFACE, 14, 6, Style.NAVY if st == "hover" else Style.LINE, 2, true))
	b.add_theme_stylebox_override("disabled", Style.box(Color("f1ebe3"), 14, 6, Style.LINE, 2, false))
	var portrait_view := SuspectPortrait.new()
	portrait_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	portrait_view.offset_left = 6
	portrait_view.offset_top = 6
	portrait_view.offset_right = -6
	portrait_view.offset_bottom = -6
	portrait_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(portrait_view)
	portrait_view.setup(main.data.suspects[sid], false)
	if not main.compact:
		_key_badge(b, run.lineup.find(sid) + 1)
	b.pressed.connect(_on_suspect.bind(sid, b, portrait_view))
	return b


func _on_suspect(sid: String, b: Button, pv: Control) -> void:
	if _busy or _paused or run.status != "arrest":
		return
	_hide_hint("arrest")
	if run.arrest_pick(sid):
		var sb := Style.box(Color("e3f6ec"), 14, 6, Style.GREEN, 4, false)
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", sb)
		_vibrate(40)
		_count_score()
		_end()
		return
	b.disabled = true
	pv.setup(main.data.suspects[sid], true)
	Fx.shake(b, 10.0)
	_flash(Color(Style.ROSE, 0.22))
	Sfx.play("fail", -4.0)
	_vibrate(70)
	if run.status == "lost":
		_end()


# ======================================================================
# End, pause
# ======================================================================

func _end() -> void:
	if _ended:
		return
	_ended = true
	_busy = true
	_hide_hint("")
	var won: bool = run.status == "won"
	var text := _s("r_caught") if won else (_s("r_endless", {"n": run.leg}) if run.mode == "endless" else _s("r_escaped"))
	if won:
		Sfx.play("success", 0.0)
		_confetti()
	else:
		Sfx.play("fail", -2.0)
	var box := _overlay_box(Color(Style.NAVY if won else Style.INK, 0.6))
	var p := _panel(box, Style.GREEN if won else Style.ROSE, 22, 24)
	var l := _lbl(p, text, 40 if portrait else 48, Color.WHITE, "display")
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Fx.pop_in(p)
	await get_tree().create_timer(1.6).timeout
	finished.emit(run, false)


func _pause() -> void:
	if _paused or _ended:
		return
	_paused = true
	var box := _overlay_box(Color(Style.INK, 0.6))
	box.name = "PauseMenu"
	var p := _panel(box, Style.SURFACE, 22, 22)
	p.custom_minimum_size = Vector2(280, 0)
	var v := _vb(p, 10)
	var t := _lbl(v, _s("p_pause"), 30, Style.INK, "display")
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var resume: Button = main._button(v, _s("p_resume"), func():
		_close(box)
		_paused = false, "primary")
	resume.name = "ResumeButton"
	var snd: Button = main._button(v, main.loc.s("sound_off") if Sfx.muted else main.loc.s("sound_on"), func(): pass)
	snd.name = "PauseSound"
	snd.pressed.connect(func():
		Sfx.muted = not Sfx.muted
		snd.text = main.loc.s("sound_off") if Sfx.muted else main.loc.s("sound_on"))
	main._button(v, _s("p_restart"), func():
		_close(box)
		_ended = true
		finished.emit(null, false)).name = "RestartButton"
	main._button(v, _s("p_quit"), func():
		_close(box)
		_ended = true
		finished.emit(run, true)).name = "QuitButton"


func _notification(what: int) -> void:
	# Phones: leaving the app pauses the chase.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and not _ended and not _busy:
		_pause()


# ======================================================================
# Juice
# ======================================================================

func _float(text: String, at: Vector2, col: Color, px: int) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", Style.font("display"))
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color.WHITE)
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(l)
	l.reset_size()
	l.position = at - l.size / 2.0
	var tw := l.create_tween().set_parallel(true)
	tw.tween_property(l, "position:y", l.position.y - 60, 0.8).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 0.0, 0.8).set_delay(0.35)
	tw.chain().tween_callback(l.queue_free)


func _flash(col: Color) -> void:
	var r := ColorRect.new()
	r.color = col
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(r)
	var tw := r.create_tween()
	tw.tween_property(r, "modulate:a", 0.0, 0.35)
	tw.tween_callback(r.queue_free)
	Fx.shake(_root, 6.0)


func _vibrate(ms: int) -> void:
	if OS.has_feature("mobile") or OS.has_feature("web"):
		Input.vibrate_handheld(ms)


func _confetti() -> void:
	var cols := [Style.CORAL, Style.GOLD, Style.SKY, Style.GREEN, Style.ROSE]
	for i in range(48):
		var r := ColorRect.new()
		r.color = cols[i % cols.size()]
		r.size = Vector2(8, 12)
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.position = Vector2(randf() * size.x, -20.0)
		r.rotation = randf() * TAU
		_layer.add_child(r)
		var tw := r.create_tween().set_parallel(true)
		var dur := randf_range(1.0, 1.8)
		tw.tween_property(r, "position", Vector2(r.position.x + randf_range(-80, 80), size.y + 20), dur).set_delay(randf() * 0.3)
		tw.tween_property(r, "rotation", r.rotation + randf_range(-6, 6), dur)
		tw.chain().tween_callback(r.queue_free)


func _draw_track() -> void:
	var w := _track.size.x
	var h := _track.size.y
	var road := Rect2(0, h * 0.42, w, h * 0.46)
	var sb := Style.box(Color("2b3242"), 14, 0, Color.TRANSPARENT, 0, false)
	_track.draw_style_box(sb, road)
	# Escape zone
	var zone := Rect2(w * 0.86, road.position.y, w * 0.14, road.size.y)
	_track.draw_style_box(Style.box(Color(Style.ROSE, 0.55 + 0.25 * sin(Time.get_ticks_msec() / 160.0) if _shown_d > 75.0 else 0.45), 14, 0, Color.TRANSPARENT, 0, false), zone)
	var x := 18.0
	while x < w * 0.84:
		_track.draw_line(Vector2(x, road.get_center().y), Vector2(x + 14, road.get_center().y), Color(1, 1, 1, 0.35), 2.0)
		x += 30.0
	var y := road.get_center().y
	var det_x := w * 0.07
	var thief_x := det_x + (w * 0.86 - det_x) * clampf(_shown_d / 100.0, 0.0, 1.0)
	# Detective
	_track.draw_circle(Vector2(det_x, y), h * 0.3, Style.SKY)
	_track.draw_arc(Vector2(det_x, y), h * 0.3, 0, TAU, 24, Color.WHITE, 2.5)
	_badge(Vector2(det_x, y), h * 0.3, "cuffs")
	# Thief (bobbing)
	var bob := sin(Time.get_ticks_msec() / 110.0) * 2.0
	_track.draw_circle(Vector2(thief_x, y + bob), h * 0.3, Style.INK)
	_track.draw_arc(Vector2(thief_x, y + bob), h * 0.3, 0, TAU, 24, Style.CORAL, 2.5)
	_badge(Vector2(thief_x, y + bob), h * 0.3, "contact")
	var f := Style.font("ui_bold")
	var msg := ""
	var mcol := Style.INK2
	if _shown_d > 75.0:
		msg = _s("p_escaping")
		mcol = Style.ROSE
	elif _shown_d < 20.0:
		msg = _s("p_close")
		mcol = Style.GREEN
	if msg != "":
		var tw := f.get_string_size(msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		_track.draw_string(f, Vector2(clampf(thief_x - tw / 2.0, 4.0, w - tw - 4.0), h * 0.3), msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, mcol)


func _badge(c: Vector2, r: float, kind: String) -> void:
	# Tiny pictogram inside a token on the road (detective's cuffs, thief's hat).
	var col := Color.WHITE
	if kind == "cuffs":
		_track.draw_arc(c + Vector2(-r * 0.25, r * 0.1), r * 0.25, 0, TAU, 12, col, 2.0)
		_track.draw_arc(c + Vector2(r * 0.25, r * 0.1), r * 0.25, 0, TAU, 12, col, 2.0)
	else:
		_track.draw_rect(Rect2(c + Vector2(-r * 0.5, -r * 0.1), Vector2(r, r * 0.14)), Style.CORAL)
		_track.draw_rect(Rect2(c + Vector2(-r * 0.3, -r * 0.5), Vector2(r * 0.6, r * 0.42)), Style.CORAL)
		_track.draw_circle(c + Vector2(0, r * 0.32), r * 0.22, col)


# ======================================================================
# Hints (first case)
# ======================================================================

func _show_hint(step: String, text: String, target: Control, needs_ok: bool, auto_hide := 0.0) -> void:
	_hide_hint("")
	_hint_step = step
	_hint_target = target
	if needs_ok:
		_paused = true
	_hint = _panel(_layer, Style.NAVY, 14, 16)
	_hint.mouse_filter = Control.MOUSE_FILTER_STOP
	_hint.name = "Hint"
	var v := _vb(_hint, 8)
	_hint_label = _lbl(v, text, 16, Color.WHITE)
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_label.custom_minimum_size.x = minf(340.0, size.x - 48.0)
	if needs_ok:
		_hint_ok = main._button(v, _s("tut_p_ok"), func():
			_hide_hint(step)
			_paused = false
			if step == "cards":
				_show_hint("options", _s("tut_p_options"), _options, false), "primary")
		_hint_ok.name = "HintOk"
	_place_hint.call_deferred()
	if auto_hide > 0.0:
		get_tree().create_timer(auto_hide).timeout.connect(func():
			if _hint_step == step:
				_hide_hint(step))


func _place_hint() -> void:
	if _hint == null or not is_instance_valid(_hint) or _hint_target == null or not is_instance_valid(_hint_target):
		return
	_hint.reset_size()
	var tr := _hint_target.get_global_rect()
	tr.position -= global_position
	var hs := _hint.size
	var x := clampf(tr.get_center().x - hs.x / 2.0, 8.0, size.x - hs.x - 8.0)
	var y := tr.position.y - hs.y - 12.0
	if y < 8.0:
		y = minf(tr.end.y + 12.0, size.y - hs.y - 8.0)
	_hint.position = Vector2(x, y)


func _hide_hint(step: String) -> void:
	if step != "" and step != _hint_step:
		return
	if _hint and is_instance_valid(_hint):
		if _hint.get_parent():
			_hint.get_parent().remove_child(_hint)   # now, so the next hint can be "Hint" too
		_hint.queue_free()
	_hint = null
	_hint_target = null
	_hint_step = ""
	_layer.queue_redraw()


func _draw_layer() -> void:
	if _hint_target == null or not is_instance_valid(_hint_target):
		return
	var r := _hint_target.get_global_rect()
	r.position -= global_position
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 200.0)
	var sb := StyleBoxFlat.new()
	sb.draw_center = false
	sb.set_corner_radius_all(18)
	sb.set_border_width_all(3)
	sb.border_color = Style.CORAL
	sb.shadow_color = Color(Style.CORAL, 0.25 + 0.35 * pulse)
	sb.shadow_size = int(6 + 10 * pulse)
	_layer.draw_style_box(sb, r.grow(6.0))


func _find_child(n: String) -> Control:
	var found := find_child(n, true, false)
	return found as Control


# ======================================================================
# Test hooks
# ======================================================================

func debug_busy() -> bool:
	return _busy or _paused


func debug_option(correct: bool) -> Button:
	var lg: Dictionary = run.current()
	for b in _options.get_children():
		if b.is_queued_for_deletion() or (b as Button).disabled:
			continue
		var id := str(b.name).trim_prefix("Option_")
		if (id == lg.get("to", "")) == correct:
			return b
	return null
