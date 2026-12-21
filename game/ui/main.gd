## Game UI. Presentation only: all rules live in res://core (ADR-0002, ADR-0006..0011).
## Layout: top bar · body (each screen builds its own layout) · ad banner · overlay layer
## (clue reveals, cutscenes and action events are shown in the overlay).
extends Control

const GameData = preload("res://core/game_data.gd")
const CaseState = preload("res://core/case_state.gd")
const CaseGen = preload("res://core/case_gen.gd")
const EscapeState = preload("res://core/escape_state.gd")
const Geo = preload("res://core/geo.gd")
const Loc = preload("res://core/loc.gd")
const Progress = preload("res://core/progress.gd")
const Style = preload("res://ui/style.gd")
const Fx = preload("res://ui/fx.gd")
const GlobeView = preload("res://ui/globe_view.gd")
const ChaseView = preload("res://ui/chase_view.gd")
const SuspectPortrait = preload("res://ui/suspect_portrait.gd")
const IconView = preload("res://ui/icon_view.gd")
const StarRow = preload("res://ui/star_row.gd")
const CityBanner = preload("res://ui/city_banner.gd")
const ClueReveal = preload("res://ui/clue_reveal.gd")
const Cutscene = preload("res://ui/cutscene.gd")
const Minigame = preload("res://ui/minigame.gd")
const Sfx = preload("res://ui/sfx.gd")
const RoofChase = preload("res://ui/roof_chase.gd")
const Coach = preload("res://ui/coach.gd")
const Gadgets = preload("res://core/gadgets.gd")
const FitBox = preload("res://ui/fit_box.gd")
const CityMap = preload("res://ui/city_map.gd")
const EventCard = preload("res://ui/event_card.gd")
const StoryScene = preload("res://ui/story_scene.gd")
const SearchRoom = preload("res://ui/search_room.gd")
const Witness = preload("res://ui/witness.gd")
const EvidenceView = preload("res://ui/evidence_view.gd")
const Evidence = preload("res://core/evidence.gd")
const FlagView = preload("res://ui/flag_view.gd")
const WATER_CITIES := ["amsterdam", "stockholm", "sydney", "istanbul", "hong_kong", "singapore", "rio", "cape_town", "lisbon"]

const BG_SHADER := """
shader_type canvas_item;
void fragment() {
	vec2 uv = UV;
	vec3 col = mix(vec3(0.973, 0.957, 0.929), vec3(0.925, 0.902, 0.863), uv.y);
	vec2 g = fract(FRAGCOORD.xy / 26.0) - 0.5;
	float dotm = 1.0 - smoothstep(0.04, 0.09, length(g));
	col -= dotm * 0.025;
	COLOR = vec4(col, 1.0);
}
"""

const SPOT_QUESTION := {"wiretap": "q_where", "cctv": "q_where", "contact": "q_where", "money": "q_who"}
const ESC_ICON := {"message": "wiretap", "package": "room", "clean": "notebook", "decoy": "board"}

var data
var loc
var state
var esc
var progress
var current_case := "case_01"
var room_names = null    # the room's "Names" button (ADR-0021); null = default for the case
var endless_run := {}    # {"seed", "level", "solved"} while an endless run is on (ADR-0020)
var current_escape := "escape_01"
var notebook: Array = []
var evidence: Array = []
var known_traits: Dictionary = {}   # trait id -> value learned from evidence
var leg_notes: Array = []           # clues about the current leg's destination (travel screen)
var case_seed := 1
var loadout: Array = []             # gear taken into the current case
var outro_played := false
var map_selected := ""              # place highlighted on the city map
var _pending_tip := ""              # first-time explanation waiting to be shown
var _tip_screen := ""               # screen the waiting tip belongs to
var city_note := ""                 # one-line feedback on the city screen (raid miss, detector)
var last_flight: Dictionary = {}
var crossed: Dictionary = {}
var pin: Vector2 = Vector2.INF
var board_pick := ""                # flight selected on the departures board (city id)
var board_struck: Dictionary = {}   # city id -> crossed out on the departures board
var chase_result := ""
var recorded := false
var promoted := false
var flying := false
var busy := false
var screen := "menu"
var hours_before := -1

var title_label: Label
var clock_box: PanelContainer
var clock_label: Label
var clock_bar: ProgressBar
var lang_btn: Button
var body: MarginContainer
var ad_bar: PanelContainer
var ad_label: Label
var overlay: Control
var overlay_center: CenterContainer
var overlay_scroll: ScrollContainer
var coach: Control

# Guided tutorial (ADR-0014): "" = off, "detective" or "fugitive".
var tutorial := ""
var force_tutorial := false
var _tut_seen := {}            # "read this" steps already acknowledged

# Phone layout (ADR-0013): one logical pixel ~ one CSS pixel, single-column screens.
var compact := false
var page: Control              # where the current screen builds (a scroll page on phones)
var layout_override := ""      # "phone" / "desktop" from the command line (tests), "" = auto
var _layout_pending := false
var _layout_key := ""
const DESKTOP_SIZE := Vector2i(1280, 720)
const PHONE_MAX_CSS := Vector2(820, 520)   # narrower OR shorter than this (CSS px) = phone
# Touch drag-to-scroll state
var _touch_start := Vector2.INF
var _touch_id := -1            # finger being followed (iOS numbers touches arbitrarily, not 0, 1, 2)
var _touch_scroll: ScrollContainer = null
var _touch_scrolling := false
var _touch_velocity := 0.0
var _touch_last_us := 0
var _fling: ScrollContainer = null
const DRAG_START_PX := 12.0


func _ready() -> void:
	data = GameData.new()
	data.load_all()
	progress = Progress.new()
	progress.load_file()
	loc = Loc.new(data.strings, "es" if OS.get_locale_language() == "es" else "en")
	theme = Style.make_theme()
	var sfx := Sfx.new()
	sfx.name = "Sfx"
	add_child(sfx)
	for a in OS.get_cmdline_user_args():
		if a in ["--phone", "--desktop"]:
			layout_override = a.substr(2)
	_update_layout_mode()
	_build_layout()
	get_tree().root.size_changed.connect(_on_window_resized)
	show_menu()


# ---------------------------------------------------------------- phone / desktop

## Window size in CSS-like pixels (web: devicePixelRatio, mobile: 160 dpi = 1).
func _css_size() -> Vector2:
	var win := Vector2(DisplayServer.window_get_size())
	var s := DisplayServer.screen_get_scale()
	if OS.has_feature("android") or OS.has_feature("ios"):
		s = DisplayServer.screen_get_dpi() / 160.0
	return win / maxf(s, 1.0)


## Decide phone vs desktop and set the content scale. Returns true if the layout must be rebuilt.
func _update_layout_mode() -> bool:
	var css := _css_size()
	var phone := false
	if layout_override != "":
		phone = layout_override == "phone"
	elif css.x > 1.0 and css.y > 1.0:
		phone = css.x < PHONE_MAX_CSS.x or css.y < PHONE_MAX_CSS.y
	var win := get_window()
	var size := DESKTOP_SIZE
	if phone:
		if css.x < 2.0 or css.y < 2.0:
			css = Vector2(390, 844)
		size = Vector2i(maxi(320, int(css.x)), maxi(320, int(css.y)))
	win.content_scale_size = size
	compact = phone
	var key := "%s/%s" % [phone, "portrait" if size.y >= size.x else "landscape"]
	var changed := key != _layout_key
	_layout_key = key
	if changed:
		print("Geo Detective layout: %s, window %s, css %s, logical %s" % ["phone" if phone else "desktop", DisplayServer.window_get_size(), css, size])
	return changed


## Logical viewport size the layout is built for.
func _vp() -> Vector2:
	return get_viewport().get_visible_rect().size


func _portrait() -> bool:
	var v := _vp()
	return v.y >= v.x


func _on_window_resized() -> void:
	if _update_layout_mode():
		_layout_pending = true
	if compact and overlay_center and overlay_scroll:
		overlay_center.custom_minimum_size = _vp()
	_try_relayout()


## Rebuild for the new orientation/mode, but never in the middle of an overlay,
## a flight or a chase (their coroutines own the current nodes).
func _try_relayout() -> void:
	if not _layout_pending:
		return
	if (overlay and overlay.visible) or busy or flying or screen in ["chase", "esc_chase"]:
		return
	_layout_pending = false
	for c in get_children():
		if c.name != "Sfx":
			remove_child(c)
			c.queue_free()
	_build_layout()
	_refresh()


# ---------------------------------------------------------------- touch scrolling

## Phones: drag anywhere on a page (even starting on a card or button) to scroll it.
## Once the finger has moved, the button under it is not pressed on release. The globe,
## the chases and sliders keep their own drags. Taps are untouched.
func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			if _touch_id != -1 and t.index != _touch_id and _touch_scrolling:
				# A second finger while scrolling (pinch): stop scrolling.
				_touch_scroll = null
				_touch_scrolling = false
				return
			_touch_id = t.index
			_fling = null
			_touch_start = t.position
			_touch_scrolling = false
			_touch_velocity = 0.0
			_touch_last_us = Time.get_ticks_usec()
			_touch_scroll = _scroll_target_at(t.position)
		elif t.index == _touch_id:
			if _touch_scrolling and is_instance_valid(_touch_scroll):
				_fling = _touch_scroll
			_touch_scroll = null
			_touch_scrolling = false
			_touch_id = -1
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index != _touch_id or _touch_scroll == null or not is_instance_valid(_touch_scroll):
			return
		if not _touch_scrolling:
			var moved := d.position - _touch_start
			if absf(moved.y) > DRAG_START_PX and absf(moved.y) > absf(moved.x):
				_touch_scrolling = true
				_cancel_touch_press()
		if _touch_scrolling:
			_touch_scroll.scroll_vertical -= int(round(d.relative.y))
			var now := Time.get_ticks_usec()
			var dt := maxf(0.001, (now - _touch_last_us) / 1000000.0)
			_touch_last_us = now
			_touch_velocity = clampf(lerpf(_touch_velocity, d.relative.y / dt, 0.5), -3000.0, 3000.0)
			get_viewport().set_input_as_handled()
	elif _touch_scrolling and event is InputEventMouseMotion and event.device == InputEvent.DEVICE_ID_EMULATION:
		get_viewport().set_input_as_handled()   # the page is scrolling: nothing else drags


## Move the (emulated) pointer off whatever button is held, so releasing doesn't press it.
func _cancel_touch_press() -> void:
	var mm := InputEventMouseMotion.new()
	mm.device = 0   # not DEVICE_ID_EMULATION, or _input would swallow it like the finger's motion
	mm.position = Vector2(-10000, -10000)
	mm.global_position = mm.position
	mm.button_mask = MOUSE_BUTTON_MASK_LEFT
	get_viewport().push_input.call_deferred(mm, true)


## The innermost scrollable container under a point, or null where the touch belongs
## to something else (globe, chase, slider).
func _scroll_target_at(p: Vector2) -> ScrollContainer:
	var scope: Node = overlay if overlay.visible else body
	for n in scope.find_children("*", "", true, false):
		if not (n is Control) or not n.is_visible_in_tree() or not n.get_global_rect().has_point(p):
			continue
		if (n is GlobeView and n.interactive) or n is ChaseView or n is RoofChase or n is HSlider:
			return null
	var best: ScrollContainer = null
	var candidates: Array = scope.find_children("*", "ScrollContainer", true, false)
	if overlay.visible and overlay_scroll:
		candidates.push_front(overlay_scroll)
	for sc in candidates:
		if sc.is_visible_in_tree() and sc.get_global_rect().has_point(p):
			var bar: VScrollBar = sc.get_v_scroll_bar()
			if bar.max_value - bar.page > 1.0:
				best = sc   # find_children is depth-first: later = deeper
	return best


func _process(delta: float) -> void:
	if _layout_pending:
		_try_relayout()
	if _fling and not _touch_scrolling:
		if not is_instance_valid(_fling) or absf(_touch_velocity) < 20.0:
			_fling = null
		else:
			_fling.scroll_vertical -= int(_touch_velocity * delta)
			_touch_velocity *= pow(0.04, delta)


# ======================================================================
# Layout & helpers
# ======================================================================

func _build_layout() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	var sh := Shader.new()
	sh.code = BG_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	bg.material = m
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 8 if compact else 10)
	add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8 if compact else 10)
	margin.add_child(root)

	var top := PanelContainer.new()
	top.add_theme_stylebox_override("panel", Style.box(Style.SURFACE, 14 if compact else 16, 8 if compact else 6))
	root.add_child(top)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 6)
	top.add_child(tv)
	var th := HBoxContainer.new()
	th.add_theme_constant_override("separation", 8 if compact else 14)
	tv.add_child(th)
	var logo := HBoxContainer.new()
	logo.add_theme_constant_override("separation", 8)
	th.add_child(logo)
	logo.add_child(_icon("globe", Style.CORAL, 24 if compact else 28))
	if not compact:
		_label(logo, "GEO DETECTIVE", 20, Style.INK, "display")
		var sep := ColorRect.new()
		sep.color = Style.LINE
		sep.custom_minimum_size = Vector2(1, 28)
		th.add_child(sep)
	title_label = _label(th, "", 15 if compact else 18, Style.INK2, "display_md")
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.clip_text = true
	title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	clock_box = PanelContainer.new()
	clock_box.add_theme_stylebox_override("panel", Style.pill(Style.SURFACE2, 14, 6, Style.LINE, 1))
	if compact and _portrait():
		tv.add_child(clock_box)   # own row on portrait phones
	else:
		th.add_child(clock_box)
	var ch := HBoxContainer.new()
	ch.add_theme_constant_override("separation", 8)
	clock_box.add_child(ch)
	ch.add_child(_icon("clock", Style.CORAL, 22))
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 2)
	cv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ch.add_child(cv)
	clock_label = _label(cv, "", 15, Style.INK, "ui_bold")
	clock_label.autowrap_mode = TextServer.AUTOWRAP_OFF   # "Hours: 29 / 130" stays on one line
	clock_bar = ProgressBar.new()
	clock_bar.custom_minimum_size = Vector2(110 if compact else 150, 6)
	clock_bar.show_percentage = false
	clock_bar.add_theme_stylebox_override("fill", Style.box(Style.CORAL, 4, 0, Color.TRANSPARENT, 0, false))
	clock_bar.add_theme_stylebox_override("background", Style.box(Style.BG2, 4, 0, Color.TRANSPARENT, 0, false))
	cv.add_child(clock_bar)

	var snd := Button.new()
	snd.focus_mode = Control.FOCUS_NONE
	snd.name = "SoundButton"
	if compact:
		snd.add_theme_font_size_override("font_size", 13)
	snd.pressed.connect(func():
		Sfx.muted = not Sfx.muted
		snd.text = loc.s("sound_off") if Sfx.muted else loc.s("sound_on")
		Sfx.play("click"))
	th.add_child(snd)
	lang_btn = Button.new()
	lang_btn.focus_mode = Control.FOCUS_NONE
	if compact:
		lang_btn.add_theme_font_size_override("font_size", 13)
	lang_btn.pressed.connect(func():
		loc.toggle()
		_refresh())
	th.add_child(lang_btn)

	body = MarginContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)

	ad_bar = PanelContainer.new()
	ad_bar.custom_minimum_size = Vector2(0, (40 if _portrait() else 30) if compact else 34)
	ad_bar.add_theme_stylebox_override("panel", Style.box(Style.SURFACE, 14, 8, Style.LINE, 1, false))
	ad_label = Label.new()
	ad_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ad_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ad_label.add_theme_color_override("font_color", Style.MUTED)
	ad_label.add_theme_font_size_override("font_size", 14)
	ad_bar.add_child(ad_label)
	root.add_child(ad_bar)

	coach = Coach.new()
	coach.name = "Coach"
	add_child(coach)
	coach.ok_pressed.connect(_on_coach_ok)
	coach.skip_pressed.connect(_end_tutorial)

	overlay = Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.visible = false
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(overlay)
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.106, 0.141, 0.2, 0.55)
	overlay.add_child(dim)
	overlay_center = CenterContainer.new()
	overlay_scroll = null
	if compact:
		# Phones: overlays can be taller than a landscape screen, so they scroll.
		overlay_scroll = ScrollContainer.new()
		overlay_scroll.name = "OverlayScroll"
		overlay_scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
		overlay_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		overlay.add_child(overlay_scroll)
		overlay_center.custom_minimum_size = _vp()
		overlay_center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		overlay_scroll.add_child(overlay_center)
	else:
		# PC: an overlay taller than the window is scaled to fit, never cut (ADR-0016).
		var ofit := FitBox.new()
		ofit.name = "OverlayFit"
		ofit.set_anchors_preset(Control.PRESET_FULL_RECT)
		overlay.add_child(ofit)
		ofit.add_child(overlay_center)


func _show_overlay(node: Control) -> void:
	for c in overlay_center.get_children():
		c.queue_free()
	overlay.visible = true
	if coach:
		coach.hide_step()
	overlay_center.add_child(node)
	var ofit := overlay_center.get_parent()
	if ofit is FitBox:
		ofit.reset()   # each overlay is measured from full size
	if overlay_scroll:
		overlay_scroll.scroll_vertical = 0
	_fit_overlay.call_deferred(node)
	Sfx.play("pop", -4.0)
	Fx.fade_in(overlay, 0.18)


## Phones: overlays (clue mini-games, events, cutscenes) never wider than the screen.
func _fit_overlay(node: Control) -> void:
	if not compact or not is_instance_valid(node):
		return
	var w := _vp().x - 16.0
	if node.custom_minimum_size.x > w:
		node.custom_minimum_size.x = w


func _close_overlay() -> void:
	overlay.visible = false
	for c in overlay_center.get_children():
		c.queue_free()
	if _layout_pending:
		_try_relayout.call_deferred()


## Drop the current screen. Nodes stay in the tree (hidden) until the end of the frame:
## on touch screens the finger-up event for the button that triggered the change
## arrives after its press, and must still find that button in the tree.
func _clear() -> void:
	for c in body.get_children():
		if not c.is_queued_for_deletion():
			c.name = "Old%d" % c.get_instance_id()   # free the name for the new screen
			c.hide()
			c.queue_free()


func _chrome(title: String, show_ad: bool, scroll := true) -> void:
	_clear()
	page = body
	if not compact:
		# PC: the whole screen always fits the window; no scrolling (ADR-0016).
		var fit := FitBox.new()
		fit.name = "PageFit"
		body.add_child(fit)
		page = fit
	if compact and scroll:
		var sc := ScrollContainer.new()
		sc.name = "PageScroll"
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		body.add_child(sc)
		var pv := VBoxContainer.new()
		pv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pv.add_theme_constant_override("separation", 10)
		sc.add_child(pv)
		page = pv
	title_label.text = title
	lang_btn.text = loc.s("lang_button")
	var snd := find_child("SoundButton", true, false) as Button
	if snd:
		snd.text = loc.s("sound_off") if Sfx.muted else loc.s("sound_on")
	clock_box.visible = state != null or esc != null
	if state:
		clock_bar.max_value = state.budget
		clock_bar.value = maxi(0, state.hours_left())
		var fmt: String = loc.s("hours", {"used": "%d", "budget": state.budget})
		if hours_before >= 0 and hours_before != state.hours_used:
			Fx.count(clock_label, hours_before, state.hours_used, fmt)
			Fx.pulse(clock_box, 1)
		else:
			clock_label.text = fmt % state.hours_used
		hours_before = state.hours_used
		if state.hours_left() < state.budget * 0.2:
			clock_label.add_theme_color_override("font_color", Style.ROSE)
			clock_bar.add_theme_stylebox_override("fill", Style.box(Style.ROSE, 4, 0, Color.TRANSPARENT, 0, false))
		else:
			clock_bar.add_theme_stylebox_override("fill", Style.box(Style.CORAL, 4, 0, Color.TRANSPARENT, 0, false))
	elif esc:
		var lead: float = maxf(0.0, esc.lead())
		clock_label.text = loc.s("lead_short", {"h": int(floor(lead))})
		clock_bar.max_value = 30
		clock_bar.value = clampf(lead, 0.0, 30.0)
		clock_label.add_theme_color_override("font_color", _lead_color(lead))
	if not esc and not (state and state.hours_left() < state.budget * 0.2):
		clock_label.add_theme_color_override("font_color", Style.INK)
	ad_bar.visible = show_ad
	ad_label.text = loc.s("ad_placeholder")
	_coach_update.call_deferred()
	body.modulate.a = 0.0
	body.create_tween().tween_property(body, "modulate:a", 1.0, 0.22)


func _refresh() -> void:
	match screen:
		"menu": show_menu()
		"cases": show_cases()
		"howto": show_howto()
		"briefing": show_briefing()
		"city": show_city()
		"notebook": show_notebook()
		"travel": show_travel()
		"board": show_board()
		"chase": show_chase()
		"results": show_results()
		"escapes": show_escapes()
		"esc_briefing": show_escape_briefing()
		"esc_city": show_escape_city()
		"esc_travel": show_escape_travel()
		"esc_chase": show_escape_chase()
		"esc_results": show_escape_results()


func _label(parent: Control, text: String, size := 17, color := Style.INK, font := "ui") -> Label:
	var l := Label.new()
	l.text = text
	if not (parent is HBoxContainer or parent is HFlowContainer):
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", _fs(size))
	l.add_theme_color_override("font_color", color)
	font = Style.for_text(text, font)
	if font != "ui":
		l.add_theme_font_override("font", Style.font(font))
	parent.add_child(l)
	return l


## Font size for the current layout: phones shrink big titles and lift tiny captions.
func _fs(size: int) -> int:
	if not compact:
		return size
	if size > 24:
		return int(24 + (size - 24) * 0.5)
	return maxi(size, 12)


func _title(parent: Control, text: String, size := 30, color := Style.INK) -> Label:
	return _label(parent, text, size, color, "display")


func _wrap(l: Label) -> Label:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


func _button(parent: Control, text: String, cb: Callable, kind := "secondary", disabled := false, icon_kind := "") -> Button:
	var b := Button.new()
	b.text = text
	b.disabled = disabled
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func(): Sfx.play("click", -6.0))
	b.pressed.connect(cb)
	if compact:
		b.custom_minimum_size.y = 44   # comfortable touch target
		if parent is VBoxContainer and icon_kind == "":
			b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # full width: long labels wrap
		elif parent is VBoxContainer:
			b.clip_text = true   # icon on the left: trim instead of wrapping under it
			b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if kind == "primary":
		Style.primary(b)
	elif kind == "dark":
		Style.primary(b, Style.NAVY)
	if icon_kind != "":
		var col: Color = Color.WHITE if kind in ["primary", "dark"] else Style.CORAL
		var ic := _icon(icon_kind, col, 22)
		ic.set_anchors_preset(Control.PRESET_CENTER_LEFT)
		ic.offset_left = 16
		ic.offset_right = 38
		ic.offset_top = -11
		ic.offset_bottom = 11
		b.add_child(ic)
		b.text = "      " + text
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	parent.add_child(b)
	return b


func _icon(kind: String, color: Color, px := 36.0) -> Control:
	var ic := IconView.new()
	ic.setup(kind, color, px)
	return ic


func _icon_badge(kind: String, color: Color, px := 44.0) -> Control:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", Style.box(Color(color, 0.12), int(px / 2), int(px * 0.18), Color.TRANSPARENT, 0, false))
	p.add_child(_icon(kind, color, px * 0.64))
	return p


func _card(parent: Control, pad := 18, bg := Style.SURFACE, border := Color.TRANSPARENT) -> VBoxContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Style.box(bg, 18, pad, border, 1 if border != Color.TRANSPARENT else 0))
	parent.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	return v


func _hbox(parent: Control, sep := 12) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	parent.add_child(h)
	return h


func _vbox(parent: Control, sep := 10) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	parent.add_child(v)
	return v


## A column for a long page. Phones: the whole page already scrolls. PC: no scrolling
## at all; the page's FitBox keeps it inside the window (ADR-0016).
func _scroll(parent: Control) -> VBoxContainer:
	if compact:
		return _vbox(parent, 14)
	var v := _vbox(parent, 10)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return v


func _chip(parent: Control, text: String, color := Style.INK2) -> void:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", Style.pill(Color(color, 0.12), 12, 5))
	parent.add_child(p)
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", Style.font("ui_bold"))
	l.add_theme_font_size_override("font_size", 13)
	l.add_theme_color_override("font_color", color.darkened(0.1))
	p.add_child(l)


func _side(parent: Control, width := 380.0) -> VBoxContainer:
	var v := _card(parent, 14 if compact else 18)
	if compact and parent is VBoxContainer:
		(v.get_parent() as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	else:
		(v.get_parent() as Control).custom_minimum_size = Vector2(minf(width, 300.0) if compact else width, 0)
	return v


## Two-column row on desktop; stacked on phones (portrait or landscape).
func _row(parent: Control, sep := 14) -> BoxContainer:
	if compact:
		return _vbox(parent, 10)
	return _hbox(parent, sep)


## Give a node a name (the tutorial points at buttons by name) and return it.
func _named(n, n_name: String):
	n.name = n_name
	return n


## A button that shares a row on phones: takes the free width and trims its label
## with "…" instead of pushing the row past the screen edge.
func _shrinkable(b: Button) -> Button:
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return b


## Row of action buttons: right-aligned on desktop, full-width stack on phones.
func _btn_row(parent: Control) -> BoxContainer:
	if compact:
		var v := _vbox(parent, 8)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		return v
	var h := _hbox(parent, 10)
	h.alignment = BoxContainer.ALIGNMENT_END
	return h


## Container for a list of cards: `desktop_cols` per row, fewer on narrow phones.
func _grid(parent: Control, desktop_cols: int, sep := 14) -> Container:
	var g := GridContainer.new()
	g.columns = desktop_cols
	if compact:
		var w := _vp().x
		g.columns = mini(desktop_cols, 1 if w < 560 else (2 if w < 900 else 3))
	g.add_theme_constant_override("h_separation", 10 if compact else sep)
	g.add_theme_constant_override("v_separation", 10 if compact else sep)
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(g)
	return g


## Wrapping row for chips.
func _flow(parent: Control, sep := 8) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", sep)
	f.add_theme_constant_override("v_separation", sep)
	parent.add_child(f)
	return f


func _spacer(parent: Control, vertical := true) -> void:
	var s := Control.new()
	if vertical:
		s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	else:
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(s)


func _stagger(nodes: Array, step := 0.06) -> void:
	await get_tree().process_frame
	for i in range(nodes.size()):
		if is_instance_valid(nodes[i]):
			Fx.pop_in(nodes[i], i * step)


func _city(id: String) -> String:
	return loc.t(data.cities[id]["name"])


func _max_stars() -> int:
	return (data.cases.size() + data.escapes.size()) * 3


func _rank_line() -> String:
	return loc.s("rank_line", {"rank": loc.t(progress.rank()), "stars": progress.total_stars(), "max": _max_stars()})


func _lead_color(h: float) -> Color:
	if h < 6.0:
		return Style.ROSE
	if h < 12.0:
		return Style.GOLD.darkened(0.15)
	return Style.GREEN


func _paper(parent: Control, width := 880.0) -> VBoxContainer:
	var p := PanelContainer.new()
	if compact:
		p.add_theme_stylebox_override("panel", Style.box(Style.SURFACE, 18, 16))
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		parent.add_child(p)
	else:
		var center := CenterContainer.new()
		center.size_flags_vertical = Control.SIZE_EXPAND_FILL
		parent.add_child(center)
		p.custom_minimum_size = Vector2(width, 0)
		p.add_theme_stylebox_override("panel", Style.box(Style.SURFACE, 22, 30))
		center.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)
	Fx.pop_in(p)
	return v


## Looping animated banner with the thief (cases / escapes screens).
func _hero_strip(parent: Control, kind: String, caption_key: String) -> void:
	var wrap := PanelContainer.new()
	wrap.add_theme_stylebox_override("panel", Style.box(Style.SURFACE, 20, 0))
	wrap.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	parent.add_child(wrap)
	var cs := Cutscene.new()
	cs.custom_minimum_size = Vector2(0, 130 if compact else 170)
	cs.loop = true
	cs.setup(kind, loc.s(caption_key), kind + "_hero")
	cs.duration = 6.0
	cs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cs._caption_label.visible_ratio = 1.0
	wrap.add_child(cs)


## Play a cutscene in the overlay and wait until it ends (or is skipped).
func _cutscene(kind: String, caption: String, seed_key: String) -> void:
	var cs := Cutscene.new()
	cs.custom_minimum_size = Vector2(980, 460)
	if compact:
		var w := _vp().x - 16.0
		cs.custom_minimum_size = Vector2(w, clampf(w * 0.75, 260.0, minf(460.0, _vp().y - 40.0)))
	_show_overlay(cs)
	cs.setup(kind, caption, seed_key)
	await cs.finished
	_close_overlay()


# ======================================================================
# Menu, cases, how to play
# ======================================================================

func show_menu() -> void:
	screen = "menu"
	state = null
	esc = null
	hours_before = -1
	_chrome(loc.s("menu_title"), true)
	var row := _row(page, 22)
	var hero := GlobeView.new()
	hero.interactive = false
	hero.auto_spin = 0.18
	hero.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if compact:
		hero.custom_minimum_size = Vector2(0, clampf(_vp().y * 0.26, 150.0, 240.0))
		row.add_child(hero)
	var left := _vbox(row, 12)
	if not compact:
		left.custom_minimum_size = Vector2(690, 0)
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	var logo := _hbox(left, 8)
	_title(logo, "Geo Detective", 58, Style.INK)
	var dot := _label(logo, ".", 58, Style.CORAL, "display")
	dot.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_label(left, loc.s("tagline"), 17, Style.INK2)
	var rank := _card(left, 14)
	var rh := _hbox(rank, 12)
	rh.add_child(_icon_badge("cuffs", Style.CORAL, 42))
	var rv := _vbox(rh, 0)
	rv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(rv, loc.s("your_rank"), 12, Style.MUTED, "ui_bold")
	_title(rv, loc.t(progress.rank()), 24)
	var stars := _label(rh, loc.s("stars_total", {"stars": progress.total_stars(), "max": _max_stars()}), 14, Style.INK2, "ui_bold")
	stars.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	if not progress.flag("tutorial_detective_done") and progress.total_stars() == 0:
		var ft := _card(left, 16, Color("fff4e6"), Color("ffd8b0"))
		var fh2 := _hbox(ft, 10)
		fh2.add_child(_icon_badge("notebook", Style.CORAL, 38))
		var fv := _vbox(fh2, 2)
		fv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_title(fv, loc.s("first_time_title"), 20, Style.CORAL)
		_wrap(_label(fv, loc.s("first_time_text"), 14, Style.INK))
		_named(_button(ft, loc.s("first_time_button"), _start_guided, "primary", false, "cuffs"), "FirstTimeButton")
	var modes := _row(left, 12)
	var det := _card(modes, 16)
	(det.get_parent() as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var dh := _hbox(det, 10)
	dh.add_child(_icon_badge("cuffs", Style.CORAL, 38))
	_title(dh, loc.s("mode_detective_name"), 22)
	_label(det, loc.s("mode_detective_desc"), 14, Style.INK2)
	var next := _next_case()
	if next != "":
		_button(det, loc.s("play_detective"), func():
			current_case = next
			_start_case(), "primary")
	_button(det, loc.s("cases"), show_cases)
	var fug := _card(modes, 16)
	(fug.get_parent() as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var fh := _hbox(fug, 10)
	fh.add_child(_icon_badge("money", Style.NAVY, 38))
	_title(fh, loc.s("mode_fugitive_name"), 22)
	_label(fug, loc.s("mode_fugitive_desc"), 14, Style.INK2)
	_button(fug, loc.s("play_fugitive"), show_escapes, "dark")
	_button(fug, loc.s("howto"), show_howto)
	var more := _card(modes, 16)
	(more.get_parent() as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var mh := _hbox(more, 10)
	mh.add_child(_icon_badge("calendar", Style.SKY, 34))
	var mv := _vbox(mh, 0)
	mv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title(mv, loc.s("more_title"), 22)
	var open := extras_unlocked()
	var today := _today()
	var sub: String = loc.s("more_locked") if not open else loc.s("more_sub", {"streak": progress.streak_now(today), "best": progress.endless_best})
	_wrap(_label(more, sub, 14 if open else 13, Style.INK2 if open else Style.MUTED))
	var mb := _vbox(more, 8)
	var played: bool = progress.daily.has(today) and int(progress.daily[today]) > 0
	_named(_button(mb, loc.s("daily_done") if played else loc.s("daily_btn"), start_daily, "secondary" if played else "primary", not open), "DailyButton")
	_named(_button(mb, loc.s("endless_btn"), start_endless, "secondary", not open), "EndlessButton")
	_named(_button(mb, loc.s("collection_btn"), show_collection), "CollectionButton")
	_stagger([rank.get_parent(), det.get_parent(), fug.get_parent(), more.get_parent()])

	if not compact:
		row.add_child(hero)
	hero.focus(25.0, -20.0)
	hero.camera.position.z = 3.5
	hero.home_marker.visible = false


## Play the first case with the step-by-step guide (also from "How to play").
func _start_guided() -> void:
	force_tutorial = true
	current_case = _first_id(data.cases)
	_start_case()


# ----------------------------------------------------------- daily / endless (ADR-0020)

## The daily case and the endless run open once the first gang (cases 1-3) is solved.
func extras_unlocked() -> bool:
	var by := _cases_by_number()
	return by.has(3) and progress.is_solved(by[3]["id"])


func _today() -> String:
	return Time.get_date_string_from_system()


func start_daily() -> void:
	var def: Dictionary = CaseGen.daily(data, _today())
	data.generated[def["id"]] = def
	endless_run = {}
	current_case = def["id"]
	_start_case()


func start_endless() -> void:
	endless_run = {"seed": randi() % 1000000 + 1, "level": 1, "solved": 0}
	_endless_case()


func _endless_case() -> void:
	var def: Dictionary = CaseGen.endless(data, int(endless_run["level"]), int(endless_run["seed"]))
	data.generated[def["id"]] = def
	current_case = def["id"]
	_start_case()


func _kind() -> String:
	return str(state.case_def.get("kind", "")) if state else ""


func _cases_by_number() -> Dictionary:
	var by := {}
	for cid in data.cases:
		by[int(data.cases[cid]["number"])] = data.cases[cid]
	return by


func _next_case() -> String:
	var by := _cases_by_number()
	var nums: Array = by.keys()
	nums.sort()
	for n in nums:
		if progress.is_unlocked(n, by) and not progress.is_solved(by[n]["id"]):
			return by[n]["id"]
	return by[nums[-1]]["id"] if not nums.is_empty() else ""


func _case_card(parent: Control, title: String, sub: String, meta: String, best: int, unlocked: bool, accent: Color, cb: Callable, small := false) -> Control:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.disabled = not unlocked
	b.custom_minimum_size = Vector2(0, 124 if small else 150)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var st := Style.box(Style.SURFACE, 18, 0)
	b.add_theme_stylebox_override("normal", st)
	var hv := Style.box(Style.SURFACE, 18, 0, accent, 2)
	b.add_theme_stylebox_override("hover", hv)
	b.add_theme_stylebox_override("pressed", hv)
	b.add_theme_stylebox_override("disabled", Style.box(Color(Style.SURFACE, 0.55), 18, 0, Color.TRANSPARENT, 0, false))
	b.pressed.connect(func(): Sfx.play("click", -6.0))
	b.pressed.connect(cb)
	parent.add_child(b)
	var stripe := ColorRect.new()
	stripe.color = accent if unlocked else Style.LINE
	stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stripe.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	stripe.offset_right = 6
	b.add_child(stripe)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 18 if small else 22
	v.offset_top = 12 if small else 14
	v.offset_right = -12 if small else -16
	v.offset_bottom = -10 if small else -12
	v.add_theme_constant_override("separation", 3 if small else 4)
	b.add_child(v)
	if not small:   # small cards sit under their gang's name
		_label(v, sub.to_upper(), 12, accent if unlocked else Style.MUTED, "ui_bold")
	_title(v, title, 17 if small else 22, Style.INK if unlocked else Style.MUTED)
	_label(v, meta, 12 if small else 13, Style.MUTED)
	if unlocked:
		var stars := StarRow.new()
		stars.star_color = Style.GOLD
		stars.setup(best, 18 if small else 20)
		stars.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(stars)
	else:
		_label(v, loc.s("locked"), 13, Style.MUTED, "ui_bold")
	return b


const GANG_COLOR := {"paper_saints": Color("2b7fff"), "blue_harbour": Color("1f9d6b"), "zero_signal": Color("0e9f9a"), "velvet_hands": Color("e5484d"), "glass_serpent": Color("ff5a3c")}


func show_cases() -> void:
	screen = "cases"
	state = null
	esc = null
	_chrome(loc.s("cases"), true)
	if not compact:
		_cases_desktop()
		return
	var col := _scroll(page)
	_hero_strip(col, "plane", "hero_cases")
	_label(col, _rank_line() + "  ·  " + loc.s("cases_help"), 15, Style.INK2)
	var by := _cases_by_number()
	var nums: Array = by.keys()
	nums.sort()
	var row: Container
	var last_net := ""
	var cards: Array = []
	for n in nums:
		var cd: Dictionary = by[n]
		if cd["network"] != last_net:
			last_net = cd["network"]
			_title(col, loc.t(cd["network_name"]), 24, Style.INK)
			row = _grid(col, 3) if compact else _hbox(col, 14)
		var unlocked: bool = progress.is_unlocked(n, by)
		var meta: String = loc.s("obj_" + str(cd.get("objective", "pursuit"))) + "  ·  " + loc.s("case_meta", {"stops": cd["route"].size()}) + ("  ·  " + loc.s("boss") if n % 3 == 0 else "")
		cards.append(_case_card(row, loc.t(cd["title"]), loc.t(cd["network_name"]), meta, progress.best(cd["id"]), unlocked, GANG_COLOR.get(cd["network"], Style.CORAL), func():
			current_case = cd["id"]
			_start_case()))
	_button(col, loc.s("menu"), show_menu)
	_stagger(cards, 0.03)


## PC case list (ADR-0016): one column per gang, all 15 cases on one screen.
func _cases_desktop() -> void:
	var col := _vbox(page, 10)
	_wrap(_label(col, _rank_line() + "  ·  " + loc.s("cases_help"), 14, Style.INK2))
	var cols := _hbox(col, 10)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var by := _cases_by_number()
	var nums: Array = by.keys()
	nums.sort()
	var gang_col: VBoxContainer = null
	var last_net := ""
	var cards: Array = []
	for n in nums:
		var cd: Dictionary = by[n]
		var accent: Color = GANG_COLOR.get(cd["network"], Style.CORAL)
		if cd["network"] != last_net:
			last_net = cd["network"]
			gang_col = _vbox(cols, 8)
			gang_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var gl := _label(gang_col, loc.t(cd["network_name"]).to_upper(), 13, accent, "ui_bold")
			gl.custom_minimum_size.y = 34
			gl.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
			_wrap(gl)
		var unlocked: bool = progress.is_unlocked(n, by)
		var meta: String = loc.s("obj_" + str(cd.get("objective", "pursuit"))) + "  ·  " + loc.s("case_meta", {"stops": cd["route"].size()}) + ("  ·  " + loc.s("boss") if n % 3 == 0 else "")
		cards.append(_case_card(gang_col, loc.t(cd["title"]), loc.t(cd["network_name"]), meta, progress.best(cd["id"]), unlocked, accent, func():
			current_case = cd["id"]
			_start_case(), true))
	var bar := _hbox(col, 10)
	_button(bar, loc.s("menu"), show_menu).custom_minimum_size = Vector2(160, 0)
	_stagger(cards, 0.03)


func show_howto() -> void:
	screen = "howto"
	state = null
	esc = null
	_chrome(loc.s("howto"), true)
	var col := _scroll(page)
	var top: Container = col
	if not compact:
		# PC: intro and the guided-case button side by side, then the six cards in a 3x2 grid.
		top = _hbox(col, 16)
	var intro := _wrap(_label(top, loc.s("howto_intro"), 17 if compact else 15, Style.INK2))
	intro.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not compact:
		intro.custom_minimum_size.x = 640   # wrapped text in a row needs a width to wrap at
	var learn: Button = _named(_button(top, loc.s("learn_play"), _start_guided, "primary", false, "cuffs"), "LearnButton")
	if not compact:
		learn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var icons := ["notebook", "room", "globe", "board", "cuffs", "money"]
	var cards: Array = []
	var holder: Container = col if compact else _grid(col, 3, 10)
	for i in range(1, 7):
		var p := _card(holder, 18 if compact else 14)
		var h := _hbox(p, 16 if compact else 12)
		h.add_child(_icon_badge(icons[i - 1], Style.CORAL if i < 6 else Style.NAVY, 40 if compact else 42))
		var v := _vbox(h, 4)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_title(v, loc.s("howto_%d_title" % i), 22 if compact else 18)
		_label(v, loc.s("howto_%d" % i), 16 if compact else 14, Style.INK2)
		if not compact:
			(p.get_parent() as Control).size_flags_vertical = Control.SIZE_EXPAND_FILL
			(p.get_parent() as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cards.append(p.get_parent())
	var mb := _button(col, loc.s("menu"), show_menu)
	if not compact:
		mb.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		mb.custom_minimum_size = Vector2(160, 0)
	_stagger(cards)


# ======================================================================
# Detective mode
# ======================================================================

func _start_case() -> void:
	tutorial = ""
	if current_case == _first_id(data.cases) and (force_tutorial or not progress.flag("tutorial_detective_done")):
		tutorial = "detective"
	force_tutorial = false
	_tut_seen = {}
	esc = null
	case_seed = randi() % 100000 + 1
	var cdef: Dictionary = data.case_def(current_case)
	if cdef.get("kind", "") != "endless":
		endless_run = {}
	if cdef.get("kind", "") == "daily":
		case_seed = absi(hash(str(cdef["date"]))) % 100000 + 1   # the same case for everyone today
	state = CaseState.new(data, current_case, case_seed)
	hours_before = -1
	notebook.clear()
	evidence.clear()
	known_traits.clear()
	leg_notes.clear()
	last_flight = {}
	crossed = {}
	chase_result = ""
	recorded = false
	promoted = false
	outro_played = false
	pin = Vector2.INF
	loadout = _valid_loadout()
	show_briefing()
	_play_story("intro")


## Gear the player may take into this case (remembered choice, trimmed to what is unlocked).
func _valid_loadout() -> Array:
	if tutorial != "":
		return []
	var stars: int = progress.total_stars()
	var out: Array = progress.loadout.filter(func(g): return Gadgets.is_unlocked(g, stars))
	while out.size() > Gadgets.slots(stars):
		out.pop_back()
	return out


func show_briefing() -> void:
	screen = "briefing"
	var cd: Dictionary = state.case_def
	_chrome(loc.s("briefing"), false)
	if not compact:
		_briefing_desktop()
		return
	var v := _paper(page)
	_briefing_info(v)
	if tutorial == "":
		_gear_picker(v)
		if not Gadgets.unlocked(progress.total_stars()).is_empty():
			_tip("gear")
	var bh := _btn_row(v)
	_named(_button(bh, loc.s("accept_case"), _accept_case, "primary", false, "cuffs"), "AcceptButton")
	_button(bh, loc.s("back"), _briefing_back)


func _briefing_back() -> void:
	if _kind() != "":
		show_menu()
	else:
		show_cases()


## PC briefing (ADR-0016): one card, two columns, all on screen. Left: the case.
## Right: the gear and the buttons.
func _briefing_desktop() -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Style.box(Style.SURFACE, 22, 22))
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(p)
	Fx.pop_in(p)
	var row := _hbox(p, 26)
	var left := _vbox(row, 9)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_briefing_info(left)
	var right := _vbox(row, 10)
	right.custom_minimum_size.x = clampf(_vp().x * 0.42, 500.0, 680.0)
	if tutorial == "":
		_gear_picker(right)
		if not Gadgets.unlocked(progress.total_stars()).is_empty():
			_tip("gear")
	_spacer(right)
	var bh := _hbox(right, 10)
	_button(bh, loc.s("back"), _briefing_back).custom_minimum_size = Vector2(150, 0)
	var acc: Button = _named(_button(bh, loc.s("accept_case"), _accept_case, "primary", false, "cuffs"), "AcceptButton")
	acc.size_flags_horizontal = Control.SIZE_EXPAND_FILL


## The case file: gang, title, crime, chips, mission and (if any) the gang file.
func _briefing_info(v: VBoxContainer) -> void:
	var cd: Dictionary = state.case_def
	var head := _hbox(v, 12)
	var hv := _vbox(head, 2)
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(hv, loc.t(cd["network_name"]).to_upper(), 13, GANG_COLOR.get(cd["network"], Style.CORAL), "ui_bold")
	var stamp := _label(head, loc.s("confidential"), 13 if compact else 22, Style.CORAL, "display")
	stamp.rotation_degrees = -6
	if compact:
		stamp.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_title(v if compact else hv, loc.t(cd["title"]), 40 if compact else 34)   # phones: title gets the full width
	_wrap(_label(v, loc.t(cd["crime"]), 18 if compact else 16, Style.INK2))
	var chips := _flow(v, 8)
	var arc := int((int(cd["number"]) - 1) / 3) + 1
	_chip(chips, loc.s("obj_" + state.objective), Style.NAVY)
	_chip(chips, loc.s("chip_difficulty", {"n": arc}), Style.CORAL)
	_chip(chips, loc.s("chip_cities", {"n": cd["route"].size()}), Style.SKY)
	_chip(chips, loc.s("chip_hours", {"h": state.budget}), Style.GREEN)
	if _kind() == "endless":
		_chip(chips, loc.s("chip_endless", {"n": endless_run.get("solved", 0), "best": progress.endless_best}), Style.ROSE)
	elif _kind() == "daily":
		_chip(chips, loc.s("chip_streak", {"n": progress.streak_now(_today())}), Style.ROSE)
	_label(v, loc.s("objective"), 13, Style.MUTED, "ui_bold")
	var lines := [loc.s("objective_1"), loc.s("objective_2"), loc.s("objective_3") if state.objective == "pursuit" else loc.s("obj_%s_desc" % state.objective)]
	for i in range(3):
		var r := _hbox(v, 10)
		var num := _label(r, str(i + 1), 15, Color.WHITE, "ui_bold")
		num.custom_minimum_size = Vector2(26, 26)
		num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		num.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var nb := StyleBoxFlat.new()
		nb.bg_color = Style.CORAL
		nb.set_corner_radius_all(13)
		num.add_theme_stylebox_override("normal", nb)
		_wrap(_label(r, lines[i], 16 if compact else 15, Style.INK))
	if int(cd.get("twists", 0)) > 0:
		var gf := _card(v, 14 if compact else 11, Color("fdecec"), Color("f6c4c2"))
		gf.add_theme_constant_override("separation", 10 if compact else 4)
		_label(gf, loc.s("gang_file_title").to_upper(), 12, Style.ROSE, "ui_bold")
		_wrap(_label(gf, loc.t(data.story["gang_files"][cd["network"]]), 15 if compact else 14, Style.INK))


## Gear selection in the briefing (ADR-0015 §5).
func _gear_picker(parent: Control) -> void:
	var stars: int = progress.total_stars()
	var unlocked := Gadgets.unlocked(stars)
	var box := _card(parent, 14 if compact else 12, Style.SURFACE2, Style.LINE)
	box.get_parent().name = "GearPicker"
	box.add_theme_constant_override("separation", 10 if compact else 6)
	_label(box, loc.s("gear_title").to_upper(), 12, Style.NAVY, "ui_bold")
	if unlocked.is_empty():
		_wrap(_label(box, loc.s("gear_none_yet"), 14, Style.INK2))
		return
	_label(box, loc.s("gear_choose", {"n": Gadgets.slots(stars)}), 14, Style.INK2)
	var grid := _grid(box, 2, 8)
	for g in Gadgets.LIST:
		var id: String = g["id"]
		if not id in unlocked:
			continue
		var on: bool = id in loadout
		var b := Button.new()
		b.name = "Gear_" + id
		b.toggle_mode = true
		b.button_pressed = on
		b.focus_mode = Control.FOCUS_NONE
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 64 if compact else 50)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 14 if compact else 13)
		b.text = "%s %s  ·  %s\n%s" % ["✓" if on else "○", loc.s("gadget_%s_name" % id), loc.s("gear_" + str(g["kind"])), loc.s("gadget_%s_desc" % id)]
		var bpad := 12 if compact else 8
		if on:
			b.add_theme_stylebox_override("normal", Style.box(Color(Style.SKY, 0.1), 14, bpad, Style.SKY, 2, false))
			b.add_theme_stylebox_override("pressed", Style.box(Color(Style.SKY, 0.1), 14, bpad, Style.SKY, 2, false))
		else:
			b.add_theme_stylebox_override("normal", Style.box(Style.SURFACE, 14, bpad, Style.LINE, 1, false))
			b.add_theme_stylebox_override("pressed", Style.box(Style.SURFACE, 14, bpad, Style.LINE, 1, false))
		b.pressed.connect(_toggle_gear.bind(id))
		grid.add_child(b)
	var nxt: Dictionary = {}
	for g in Gadgets.LIST:
		if not g["id"] in unlocked:
			nxt = g
			break
	if not nxt.is_empty():
		_label(box, loc.s("gear_next", {"name": loc.s("gadget_%s_name" % nxt["id"]), "n": nxt["unlock"]}), 12, Style.MUTED)


func _toggle_gear(id: String) -> void:
	if id in loadout:
		loadout.erase(id)
	elif loadout.size() < Gadgets.slots(progress.total_stars()):
		loadout.append(id)
	progress.loadout = loadout.duplicate()
	progress.save_file()
	show_briefing.call_deferred()


func _accept_case() -> void:
	if busy:
		return
	busy = true
	if not loadout.is_empty():
		state = CaseState.new(data, current_case, case_seed, loadout)
		for t in state.known_traits:
			var c := {"kind": "trait", "trait": t, "value": state.known_traits[t], "text": data.traits[t]["values"][state.known_traits[t]]["clues"][0]}
			_note(c, "file")
	await _cutscene("heist", loc.s("cut_heist", {"city": _city(state.route()[0])}), state.route()[0])
	busy = false
	show_city()


## Play the case's story scene ("intro" / "outro") in the overlay, if it has one.
func _play_story(part: String) -> void:
	var case_id: String = state.case_def["id"] if state else ""
	var scene: Array = data.story.get("scenes", {}).get(case_id, {}).get(part, [])
	if scene.is_empty():
		return
	var lines: Array = []
	for ln in scene:
		var who: String = ln["who"]
		var name := ""
		var look: Dictionary = data.story.get("looks", {}).get(who, {})
		var portrait := {"id": "char_" + who, "traits": look.get("traits", {}), "look": look}
		if who == "culprit":
			who = state.culprit()
		if data.suspects.has(who):
			name = str(data.suspects[who]["name"])
			portrait = data.suspects[who]
		else:
			name = loc.t(data.story["characters"].get(who, {"es": who, "en": who}))
		var culprit_name := str(data.suspects[state.culprit()]["name"])
		lines.append({"id": who, "name": name, "portrait": portrait, "text": loc.t(ln).replace("{culprit}", culprit_name)})
	var sc := StoryScene.new()
	_show_overlay(sc)
	sc.setup(lines, loc.s("story_next"), loc.s("story_start") if part == "intro" else loc.s("story_end"), loc.s("story_skip"))
	await sc.finished
	_close_overlay()
	_coach_update.call_deferred()


func _banner(parent: Control, city_id: String, height := 136.0, title_px := 50) -> VBoxContainer:
	var c: Dictionary = data.cities[city_id]
	var wrap := PanelContainer.new()
	wrap.add_theme_stylebox_override("panel", Style.box(Style.SURFACE, 20, 0))
	wrap.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	parent.add_child(wrap)
	var banner := CityBanner.new()
	banner.custom_minimum_size = Vector2(0, height * (0.8 if compact else 1.0))
	banner.setup(c["lat"], c["lon"], (c.get("street") if c.get("street") else {}).get("image"))
	wrap.add_child(banner)
	var bv := VBoxContainer.new()
	bv.set_anchors_preset(Control.PRESET_FULL_RECT)
	bv.offset_left = 16 if compact else 26
	bv.offset_top = 10 if compact else (8 if height < 100.0 else 14)
	bv.add_theme_constant_override("separation", 2)
	bv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.add_child(bv)
	_title(bv, loc.t(c["name"]), title_px, Style.INK)
	return bv


func show_city() -> void:
	if state.status != "playing":
		show_results()
		return
	screen = "city"
	_chrome(loc.t(state.case_def["title"]), false)
	known_traits = state.known_traits
	if not compact:
		_city_desktop()
		return
	var col := _vbox(page, 10)
	var c: Dictionary = data.cities[state.current]
	var bv := _banner(col, state.current, 104)
	var sub: Container = _flow(bv, 8) if compact else _hbox(bv, 10)
	_label(sub, loc.t(c["country"]), 17, Style.INK2, "ui_bold")
	if state.is_final():
		_chip(sub, loc.s("status_final"), Style.ROSE)
	elif state.on_trail():
		_chip(sub, loc.s("status_trail", {"n": state.stop + 1}), Style.GREEN)
	else:
		_chip(sub, loc.s("status_cold"), Style.ROSE)
	if not last_flight.is_empty():
		var key := "flight_hit" if last_flight["hit"] else "flight_miss"
		_label(col, loc.s(key, {"city": _city(last_flight["city"]), "km": int(last_flight["km_off"])}), 14, Style.INK2)
	if city_note != "":
		_wrap(_label(col, city_note, 14, Style.ROSE, "ui_bold"))
	_lead_strip(col)
	_step_strip(col)
	if state.on_trail() and not state.is_final() and state.stop > 0:
		_tip("lead")
	if state.is_split_city():
		_tip("split")
		var sn := _card(col, 12, Color("fff6dd"), Color("f2d38a"))
		sn.get_parent().name = "SplitNote"
		_wrap(_label(sn, loc.s("split_note"), 14, Style.INK, "ui_bold"))
	if state.objective == "recover" and state.is_final():
		_raid_section(col)
		_city_buttons(col)
		return
	var map := _city_map(col)
	var list_parent: Control = col
	if not compact:
		# Desktop: map on the left, the places on the right.
		var row := _hbox(col, 12)
		row.size_flags_vertical = Control.SIZE_EXPAND_FILL
		col.remove_child(map.get_parent().get_parent())
		row.add_child(map.get_parent().get_parent())
		(map.get_parent().get_parent() as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var side := _vbox(row, 8)
		side.custom_minimum_size.x = 440
		list_parent = side
	_trail_meter(list_parent)
	var rows: Array = []
	for spot in CaseState.SPOTS:
		rows.append(_place_row(list_parent, spot))
	_gear_bar(list_parent, "city")
	_city_buttons(col)
	_stagger(rows, 0.04)


## PC city screen (ADR-0016): two columns that fill the window, nothing below the fold.
## Left: the city, the thief's lead, the next step, the map and the main buttons.
## Right: the four places (or, in a recover finale, the six hideouts).
func _city_desktop() -> void:
	var row := _hbox(page, 12)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var left := _vbox(row, 8)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var right := _vbox(row, 8)
	right.custom_minimum_size.x = clampf(_vp().x * 0.47, 520.0, 760.0)
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_city_head(left)
	var recover_final: bool = state.objective == "recover" and state.is_final()
	var rows: Array = []
	if recover_final:
		_known_hideout(left)
		var mcard := _hideout_map(left)
		mcard.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_city_buttons(left)
		_hideout_list(right)
	else:
		var map := _city_map(left)
		var card := map.get_parent().get_parent() as Control
		card.size_flags_vertical = Control.SIZE_EXPAND_FILL
		map.custom_minimum_size.y = 170.0
		_city_buttons(left)
		_trail_meter(right)
		for spot in CaseState.SPOTS:
			rows.append(_place_row(right, spot))
		_gear_bar(right, "city")
	_stagger(rows, 0.04)


## City name, country, status, flight result, notes, lead, next step (PC city screen).
func _city_head(col: Control) -> void:
	var c: Dictionary = data.cities[state.current]
	var bv := _banner(col, state.current, 78, 38)
	var sub := _hbox(bv, 10)
	_label(sub, loc.t(c["country"]), 16, Style.INK2, "ui_bold")
	if state.is_final():
		_chip(sub, loc.s("status_final"), Style.ROSE)
	elif state.on_trail():
		_chip(sub, loc.s("status_trail", {"n": state.stop + 1}), Style.GREEN)
	else:
		_chip(sub, loc.s("status_cold"), Style.ROSE)
	if not last_flight.is_empty():
		var key := "flight_hit" if last_flight["hit"] else "flight_miss"
		_wrap(_label(col, loc.s(key, {"city": _city(last_flight["city"]), "km": int(last_flight["km_off"])}), 13, Style.INK2))
	if city_note != "":
		_wrap(_label(col, city_note, 13, Style.ROSE, "ui_bold"))
	_lead_strip(col)
	_step_strip(col)
	if state.on_trail() and not state.is_final() and state.stop > 0:
		_tip("lead")
	if state.is_split_city():
		_tip("split")
		var sn := _card(col, 8, Color("fff6dd"), Color("f2d38a"))
		sn.get_parent().name = "SplitNote"
		_wrap(_label(sn, loc.s("split_note"), 14, Style.INK, "ui_bold"))


## Smaller button for rows on the PC city screen (same colours, less padding).
func _row_button(b: Button, color: Color) -> Button:
	for st in ["normal", "hover", "pressed", "disabled"]:
		var c2: Color = color
		match st:
			"hover": c2 = color.lightened(0.08)
			"pressed": c2 = color.darkened(0.1)
			"disabled": c2 = Color(color, 0.35)
		b.add_theme_stylebox_override(st, Style.pill(c2, 14, 7))
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_disabled_color"]:
		b.add_theme_color_override(k, Color.WHITE)
	b.add_theme_font_override("font", Style.font("display_md"))
	b.add_theme_font_size_override("font_size", 15)
	return b


func _city_map(parent: Control) -> Control:
	var c: Dictionary = data.cities[state.current]
	var card := _card(parent, 6, Color("eef3f8"))
	var map := CityMap.new()
	map.name = "CityMap"
	# Phone portrait: tall enough for the names and the landmark (tests/city_map_check.gd).
	map.custom_minimum_size = Vector2(0, (clampf(_vp().y * 0.32, 240.0, 290.0) if _vp().x < 600.0 else 200.0) if compact else 260.0)
	map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.add_child(map)
	var places: Array = []
	for spot in CaseState.SPOTS:
		places.append({"id": spot, "icon": "room" if spot == "wiretap" else spot, "label": _place_name(spot), "done": state.visited.has(spot), "disabled": state.is_burned(spot)})
	map.setup_sources(state.current, str(c.get("water", "none")), loc.t(c.get("landmark", {"es": "", "en": ""})), places, loc.s("place_airport"))
	map.set_selected(map_selected)
	map.place_pressed.connect(_on_map_place)
	return map


func _on_map_place(id: String) -> void:
	if id == "airport":
		if state.can_travel():
			show_travel()
		return
	map_selected = id
	var row := _find("Place_" + id)
	if row:
		var p := row.get_parent()
		while p != null and not (p is ScrollContainer):
			p = p.get_parent()
		if p is ScrollContainer:
			(p as ScrollContainer).ensure_control_visible(row)
		Fx.pulse(row, 1)
		for spot in CaseState.SPOTS:
			var r := _find("Place_" + spot)
			if r:
				r.modulate = Color.WHITE if spot == id else Color(1, 1, 1, 0.75)


## The thief's lead and any intercepted message (ADR-0015 §3).
func _lead_strip(parent: Control) -> void:
	if not state.on_trail():
		return
	var txt := ""
	var col: Color = Style.INK2
	if state.is_final():
		txt = loc.s("lead_final")
		col = Style.ROSE
	else:
		var l: float = state.lead()
		if l <= 0.0:
			txt = loc.s("lead_here")
			col = Style.ROSE
		else:
			txt = loc.s("lead_left", {"h": int(ceil(l))})
			col = Style.ROSE if l <= CaseState.REACT_LEAD else (Style.GOLD.darkened(0.2) if l <= 8.0 else Style.INK2)
	var strip := PanelContainer.new()
	strip.name = "LeadStrip"
	strip.add_theme_stylebox_override("panel", Style.box(Color(col, 0.08), 14, 10 if compact else 7, Color(col, 0.35), 1, false))
	parent.add_child(strip)
	var h := _hbox(strip, 10)
	h.add_child(_icon("clock", col, 22 if compact else 20))
	_wrap(_label(h, txt, 15 if compact else 14, col, "ui_bold"))
	if not state.message.is_empty():
		var msgs: Array = data.story.get("messages", {}).get(state.message["type"], [])
		if not msgs.is_empty():
			var m := PanelContainer.new()
			m.name = "ThiefMessage"
			m.add_theme_stylebox_override("panel", Style.box(Style.NAVY, 14, 12 if compact else 8, Color.TRANSPARENT, 0, false))
			parent.add_child(m)
			var mv := _vbox(m, 4 if compact else 1)
			_label(mv, loc.s("intercepted"), 11, Color("ffb59e"), "ui_bold")
			_wrap(_label(mv, loc.t(msgs[int(state.message["index"]) % msgs.size()]).replace("{city}", _city(state.current)), 15 if compact else 14, Color.WHITE, "mono"))


func _step_strip(parent: Control) -> void:
	var strip := PanelContainer.new()
	strip.add_theme_stylebox_override("panel", Style.box(Color("fff4e6"), 14, 12 if compact else 8, Color("ffd8b0"), 1, false))
	parent.add_child(strip)
	var sh := _hbox(strip, 12 if compact else 10)
	sh.add_child(_icon("notebook", Style.CORAL, 22 if compact else 20))
	var step_box: Control = _vbox(sh, 2) if compact else sh
	if compact:
		step_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(step_box, loc.s("next_step"), 15 if compact else 14, Style.CORAL, "ui_bold")
	_wrap(_label(step_box, loc.s(_next_step_key(), {"city": _city(state.route()[state.stop])}), 15 if compact else 14, Style.INK))


func _trail_meter(parent: Control) -> void:
	if not state.on_trail() or state.is_final():
		return
	var key := "trail_cold" if state.is_cold() else "trail_meter"
	_wrap(_label(parent, loc.s(key, {"used": state.actions_used, "limit": state.action_limit(), "x": CaseState.COLD_SURCHARGE}), 13,
		Style.ROSE if state.is_cold() else Style.INK2, "ui_bold")).name = "TrailMeter"


func _city_buttons(col: Control) -> void:
	var arrest_text: String = loc.s("rescue_button") if state.objective == "rescue" else loc.s("arrest")
	var show_arrest: bool = state.is_final() and state.objective != "recover"
	if compact:
		if show_arrest:
			_named(_button(col, arrest_text, show_chase, "primary", false, "cuffs"), "ArrestButton")
		elif state.can_travel():
			_named(_button(col, loc.s("travel"), show_travel, "primary", false, "globe"), "TravelButton")
		var bar2 := _hbox(col, 8)
		_shrinkable(_button(bar2, loc.s("notebook_btn", {"n": notebook.size()}), show_notebook, "secondary", false, "notebook"))
		_shrinkable(_named(_button(bar2, loc.s("board_hideout_title") if state.objective == "recover" else loc.s("board"), show_board, "secondary", false, "board"), "BoardButton"))
		return
	var bar := _hbox(col, 10)
	_button(bar, loc.s("notebook_btn", {"n": notebook.size()}), show_notebook, "secondary", false, "notebook").custom_minimum_size = Vector2(170, 0)
	_named(_button(bar, loc.s("board_hideout_title") if state.objective == "recover" else loc.s("board"), show_board, "secondary", false, "board"), "BoardButton").custom_minimum_size = Vector2(170, 0)
	_spacer(bar, false)
	if show_arrest:
		_named(_button(bar, arrest_text, show_chase, "primary", false, "cuffs"), "ArrestButton").custom_minimum_size = Vector2(240, 0)
	elif state.can_travel():
		_named(_button(bar, loc.s("travel"), show_travel, "primary", false, "globe"), "TravelButton").custom_minimum_size = Vector2(240, 0)


func _next_step_key() -> String:
	if not state.on_trail():
		return "step_deadend"
	if state.is_final():
		if state.objective == "recover":
			return "step_recover_final"
		if state.objective == "rescue" and state.warrant == "":
			return "step_rescue_final"
		return "step_final_warrant" if state.warrant == "" else "step_final_arrest"
	if state.visited.size() >= 2:
		return "step_travel"
	return "step_investigate"


## Clarity chip of a source before investigating (ADR-0015 §1).
func _clarity(spot: String) -> Array:
	var c: Dictionary = state.peek(spot)
	match c.get("kind", ""):
		"dest":
			var t := int(c.get("tier", 2))
			return [loc.s("clarity_%d" % t), [Style.GREEN, Style.GOLD.darkened(0.25), Style.ROSE][t - 1]]
		"fact":
			return [loc.s("clarity_fact"), Style.SKY]
		"street":
			return [loc.s("clarity_photo"), Style.NAVY]
		"trait", "hide":
			return [loc.s("clarity_who"), Style.ROSE]
	return []


func _place_row(parent: Control, spot: String) -> Control:
	var done: bool = state.visited.has(spot)
	var burned: bool = state.is_burned(spot)
	var who: bool = state.is_final() or spot == "money"
	var accent: Color = Style.ROSE if who else Style.SKY
	var p := PanelContainer.new()
	p.name = "Place_" + spot
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_theme_stylebox_override("panel", Style.box(Style.SURFACE, 16, 12 if compact else 9, accent if done else Color.TRANSPARENT, 2 if done else 0))
	parent.add_child(p)
	var v := _vbox(p, 6 if compact else 4)
	var head := _hbox(v, 10)
	head.add_child(_icon_badge("room" if spot == "wiretap" else spot, accent, 38 if compact else 32))
	var hv := _vbox(head, 0)
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title(hv, _place_name(spot), 17 if compact else 16)
	_label(hv, "%s · %s" % [_spot_label(spot), loc.s("q_who" if who else "q_where")], 12, accent, "ui_bold")
	if not done and not burned and state.on_trail():
		var cl := _clarity(spot)
		if not cl.is_empty():
			var chip := PanelContainer.new()
			chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			chip.add_theme_stylebox_override("panel", Style.pill(Color(cl[1], 0.12), 10, 4))
			head.add_child(chip)
			var cll := Label.new()
			cll.text = cl[0]
			cll.add_theme_font_override("font", Style.font("ui_bold"))
			cll.add_theme_font_size_override("font_size", _fs(12))
			cll.add_theme_color_override("font_color", (cl[1] as Color).darkened(0.1))
			chip.add_child(cll)
	if burned:
		_wrap(_label(v, loc.s("burned_note"), 14 if compact else 13, Style.ROSE, "ui_bold"))
		return p
	if not done:
		if not compact:
			p.tooltip_text = _place_desc(spot)   # PC: the long description on hover
		var cost: int = state.action_cost(spot)
		var txt: String = loc.s("investigate_free") if state.free_next else (loc.s("investigate_cold", {"h": cost}) if state.is_cold() else loc.s("investigate", {"h": cost}))
		var b := _button(v, txt, _investigate.bind(spot))
		b.name = "Investigate_" + spot
		var bcol: Color = accent if not state.is_cold() else Style.MUTED
		if compact:
			Style.primary(b, bcol)
		else:
			_row_button(b, bcol)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		return p
	if (spot == "wiretap" and not state.pad_read) or (spot == "contact" and not "where" in state.asked):
		_inside_row(v, spot)
		return p
	var clue: Dictionary = state.visited[spot]
	var text_parent: Control = v
	if clue.get("kind") == "street":
		var img_path = clue["street"].get("image")
		if img_path != null and ResourceLoader.exists(img_path):
			var frame := PanelContainer.new()
			frame.custom_minimum_size = Vector2(0, 140) if compact else Vector2(150, 92)
			if not compact:
				# PC: the photo beside its caption, so the row stays short.
				var ph := _hbox(v, 10)
				ph.add_child(frame)
				frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
				text_parent = _vbox(ph, 2)
				text_parent.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			frame.add_theme_stylebox_override("panel", Style.box(Color("0f1a2b"), 10, 0, Color.TRANSPARENT, 0, false))
			frame.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
			if frame.get_parent() == null:
				v.add_child(frame)
			var tr := TextureRect.new()
			tr.texture = load(img_path)
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			frame.add_child(tr)
	var note_px := 13 if compact else 12
	_wrap(_label(text_parent, _card_text(clue), 14 if compact else 13, Style.INK, "mono"))
	if clue.get("double", false) and state.has_gadget("lens"):
		_wrap(_label(text_parent, loc.s("double_note"), note_px, Style.ROSE, "ui_bold"))
	if state.detector_spot == spot:
		_wrap(_label(text_parent, loc.s("fake_note"), note_px, Style.ROSE, "ui_bold"))
	if clue.get("jammed", false):
		_wrap(_label(v, loc.s("jammed_note"), note_px, Style.GOLD.darkened(0.3), "ui_bold"))
		var db: Button = _named(_button(v, loc.s("decrypt"), _on_decrypt), "DecryptButton")
		db.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if not compact:
			_row_button(db, Style.GOLD.darkened(0.25))
	if clue.get("hint_locked", false):
		var eb: Button = _named(_button(v, loc.s("enhance"), _on_enhance), "EnhanceButton")
		eb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if not compact:
			_row_button(eb, Style.NAVY)
	if spot == "wiretap" or spot == "contact":
		_inside_row(v, spot)
	return p


## Room / witness row after entering: what you got there and the way back in.
func _inside_row(v: Control, spot: String) -> void:
	var line := ""
	var again := false
	if spot == "wiretap":
		var n: int = state.searched.filter(func(sp): return state.room().has(sp)).size()
		line = loc.s("room_row", {"n": n, "l": state.looks_left()})
		again = state.looks_left() > 0
	else:
		line = loc.s("witness_row", {"n": state.asked.size(), "l": state.questions_left()})
		again = state.questions_left() > 0 or state.can_object()
	_wrap(_label(v, line, 13 if compact else 12, Style.INK2, "ui_bold"))
	if again:
		var key := "room_again" if spot == "wiretap" else ("witness_again" if state.questions_left() > 0 else "witness_object_again")
		var b := _button(v, loc.s(key), _investigate.bind(spot))
		b.name = "Investigate_" + spot
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if compact:
			Style.primary(b, Style.SKY.darkened(0.1))
		else:
			_row_button(b, Style.SKY.darkened(0.1))


## Gear chips + "Use" for once-per-case gadgets that make sense on this screen.
func _gear_bar(parent: Control, where: String) -> void:
	if state.gadgets.is_empty():
		return
	var box := _flow(parent, 6)
	box.name = "GearBar"
	for id in state.gadgets:
		var g := Gadgets.get_def(id)
		var usable_here: bool = (where == "city" and id == "detector") or (where == "travel" and id in ["interpol", "jet"])
		if g["kind"] == "once" and usable_here and state.gadget_available(id):
			var b := _button(box, "%s: %s" % [loc.s("gear_use"), loc.s("gadget_%s_name" % id)], _use_gadget.bind(id))
			b.name = "UseGear_" + id
			b.add_theme_font_size_override("font_size", 13)
			if not compact:
				b.add_theme_stylebox_override("normal", Style.pill(Style.SURFACE, 12, 5, Style.LINE, 1))
				b.add_theme_stylebox_override("hover", Style.pill(Style.SURFACE2, 12, 5, Style.INK2, 1))
				b.add_theme_stylebox_override("pressed", Style.pill(Style.BG2, 12, 5, Style.INK2, 1))
		else:
			var used: bool = state.gadget_used.has(id)
			_chip(box, loc.s("gadget_%s_name" % id) + (" · " + loc.s("gear_used") if used else ""), Style.MUTED if used else Style.NAVY)


func _use_gadget(id: String) -> void:
	var r: Dictionary = state.use_gadget(id)
	if id == "detector":
		city_note = loc.s("detector_found", {"spot": _place_name(str(r.get("fake", "")))}) if str(r.get("fake", "")) != "" else loc.s("detector_none")
	Sfx.play("lock", -6.0)
	_refresh()


## Recover objective, final city: the six candidate hideouts.
func _raid_section(col: Control) -> void:
	_known_hideout(col)
	_hideout_map(col)
	_hideout_list(col)


## What the money trail said about the hideout.
func _known_hideout(col: Control) -> void:
	var known := _card(col, 12 if compact else 9, Color("eef4ff"), Color("c9dcff"))
	known.add_theme_constant_override("separation", 10 if compact else 3)
	_label(known, loc.s("known_hideout_title").to_upper(), 12, Style.NAVY, "ui_bold")
	if state.known_hideout.is_empty():
		_wrap(_label(known, loc.s("hideout_none"), 14 if compact else 13, Style.INK2))
	for a in state.hideout_order:
		if state.known_hideout.has(a):
			var lbl: Dictionary = data.hideout["values"][a][state.known_hideout[a]]["label"]
			_label(known, "• %s: %s" % [loc.s("hideout_" + a), loc.t(lbl)], 14 if compact else 13, Style.INK, "ui_bold")


## The six candidate hideouts on the city map. Returns the map's card.
func _hideout_map(col: Control) -> Control:
	var c: Dictionary = data.cities[state.current]
	var card := _card(col, 6, Color("eef3f8"))
	var map := CityMap.new()
	map.name = "CityMap"
	map.custom_minimum_size = Vector2(0, (300 if _vp().x < 600.0 else 240) if compact else 200)
	map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.add_child(map)
	var places: Array = []
	for pl in state.places:
		places.append({"id": pl["id"], "zone": pl["zone"], "label": loc.t(pl["name"]), "done": pl["id"] in state.raided, "disabled": pl["id"] in state.raided})
	map.setup_hideouts(state.current, str(c.get("water", "none")), loc.t(c.get("landmark", {"es": "", "en": ""})), places)
	map.place_pressed.connect(func(id):
		var row := _find("Hideout_" + id)
		if row:
			var p := row.get_parent()
			while p != null and not (p is ScrollContainer):
				p = p.get_parent()
			if p is ScrollContainer:
				(p as ScrollContainer).ensure_control_visible(row)
			Fx.pulse(row, 1))
	return card.get_parent()


## The six hideouts with their Raid buttons, then the places that can still tell more.
func _hideout_list(col: Control) -> void:
	_label(col, loc.s("places_title").to_upper(), 12, Style.MUTED, "ui_bold")
	var grid := _grid(col, 2, 10 if compact else 8)
	for k in range(state.places.size()):
		grid.add_child(_hideout_card(state.places[k], k, true))
	_label(col, loc.s("more_info_title").to_upper(), 12, Style.MUTED, "ui_bold")
	var more := _grid(col, 2, 10 if compact else 8)
	for spot in CaseState.SPOTS:
		_place_row(more, spot)


func _hideout_card(pl: Dictionary, k: int, raid_button: bool) -> Control:
	var raided: bool = pl["id"] in state.raided
	var out: bool = crossed.get(pl["id"], false)
	var p := PanelContainer.new()
	p.name = "Hideout_" + pl["id"]
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_theme_stylebox_override("panel", Style.box(Style.SURFACE if not (raided or out) else Color("efeae2"), 14, 12 if compact else 8, Style.LINE, 1, false))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4 if compact else 1)
	p.add_child(v)
	_wrap(_label(v, "%s · %s" % [char(65 + k), loc.t(pl["name"])], 15 if compact else 14, Style.INK if not (raided or out) else Style.MUTED, "ui_bold"))
	for a in ["zone", "kind", "detail"]:
		var lbl: Dictionary = data.hideout["values"][a][pl[a]]["label"]
		var mark := ""
		var colr: Color = Style.INK2
		if state.known_hideout.has(a):
			var ok: bool = state.known_hideout[a] == pl[a]
			mark = "  ✓" if ok else "  ✗"
			colr = Style.GREEN if ok else Style.ROSE
		_wrap(_label(v, "%s: %s%s" % [loc.s("hideout_" + a), loc.t(lbl), mark], 12, colr))
	if raided:
		_label(v, loc.s("raid_empty"), 13, Style.MUTED, "ui_bold")
	elif raid_button:
		var b := _button(v, loc.s("raid"), _raid.bind(pl["id"]), "primary")
		b.name = "Raid_" + pl["id"]
		if not compact:
			_row_button(b, Style.CORAL)
	else:
		var x := Button.new()
		x.name = "Cross_" + pl["id"]
		x.text = loc.s("restore") if out else loc.s("cross_out")
		x.focus_mode = Control.FOCUS_NONE
		x.pressed.connect(func():
			crossed[pl["id"]] = not out
			show_board())
		v.add_child(x)
	return p


func _raid(place_id: String) -> void:
	if busy:
		return
	var name := ""
	for pl in state.places:
		if pl["id"] == place_id:
			name = loc.t(pl["name"])
	var r: Dictionary = state.raid(place_id)
	if r.is_empty():
		return
	if r.get("found", false):
		busy = true
		chase_result = ""
		await _cutscene("arrest", loc.s("won_recover", {"place": name}), state.current)
		busy = false
		show_results()
		return
	Sfx.play("fail", -4.0)
	city_note = loc.s("raid_miss", {"place": name})
	show_city()


func _card_text(clue: Dictionary) -> String:
	var pre := ""
	if clue.has("thief"):
		pre = loc.s("thief_1" if clue["thief"] == "a" else "thief_2") + ": "
	match clue.get("kind", ""):
		"dest":
			var t: String = loc.t(clue["text"])
			if clue.get("jammed", false):
				t = _jam(t)
			return pre + "«" + t + "»"
		"fact":
			return loc.t(clue["text"])
		"trait":
			var near: String = loc.s("near_short") + " " if clue.get("near", false) else ""
			return near + loc.t(clue["text"]) + "\n" + loc.s("about_trait", {"trait": loc.t(data.traits[clue["trait"]]["name"])})
		"hide":
			var near2: String = loc.s("near_short") + " " if clue.get("near", false) else ""
			return near2 + loc.t(clue["text"]) + "\n" + loc.s("about_hideout", {"attr": loc.s("hideout_" + str(clue["attr"]))})
		"street":
			if clue.get("hint_locked", false):
				return loc.s("cctv_locked")
			return loc.s("cctv_note_short", {"hint": loc.t(clue["street"]["hint"])})
		"near":
			return loc.s("near_only")
		_:
			return loc.s("deadend")


## Zero Signal interference: every third longer word blacked out (deterministic).
func _jam(t: String) -> String:
	var words := t.split(" ")
	for i in range(words.size()):
		if i % 3 == 1 and words[i].length() > 3:
			words[i] = "[?]"
	return " ".join(words)


func _clue_text(clue: Dictionary, spot: String) -> String:
	var src: String = loc.s("event_source") if spot == "event" else (loc.s("gadget_file_name") if spot == "file" else _spot_label(spot))
	return "%s · %s — %s" % [_city(state.current), src, _card_text(clue).replace("\n", " ")]


## Record a clue in the notebook (and as evidence / destination note).
func _note(clue: Dictionary, spot: String) -> void:
	if clue.is_empty():
		return
	var line := _clue_text(clue, spot)
	if not line in notebook:
		notebook.append(line)
	if clue.get("kind") in ["trait", "hide"] and not line in evidence:
		evidence.append(line)
	if clue.get("kind") in ["dest", "fact"] and state.on_trail() and not state.is_final():
		var dn := _card_text(clue)
		if not dn in leg_notes:
			leg_notes.append(dn)
	known_traits = state.known_traits


func _reveal_texts(spot: String, clue: Dictionary) -> Dictionary:
	var q: String = "q_who" if (state.is_final() or spot == "money") else "q_where"
	var t := {
		"title": _spot_label(spot), "subtitle": loc.s(q), "icon": spot,
		"color": Style.ROSE if q == "q_who" else Style.SKY,
		"body": _card_text(clue), "continue": loc.s("reveal_continue"),
		"hint": loc.s("tune_hint"), "status_search": loc.s("tune_search"), "status_close": loc.s("tune_close"),
		"status_locked": loc.s("tune_locked"), "status_locked_bonus": loc.s("tune_locked_bonus"),
		"pending": loc.s("cctv_pending"), "cam": "CAM-%02d" % (state.stop + 3),
		"who": loc.s("contact_who", {"city": _city(state.current)}),
		"receipts": [loc.s("receipt_1"), loc.s("receipt_2"), loc.s("receipt_3")],
		"game_bonus": loc.s("game_bonus"), "game_done": loc.s("game_done"),
		"game_hint_voice": loc.s("game_hint_voice"), "game_hint_focus": loc.s("game_hint_focus"),
		"game_hint_interrogate": "", "game_hint_order": loc.s("game_hint_order"),
		"voice_hint": loc.s("voice_hint"), "voice_ref": loc.s("voice_ref"), "focus_hint": loc.s("focus_hint"),
		"lens_hint": loc.s("lens_hint"), "lens_status": loc.s("lens_status"), "lens_status_found": loc.s("lens_status_found"),
		"order_hint": loc.s("order_hint"), "interro_status": loc.s("interro_status"),
		"mood_nervous": loc.s("mood_nervous"), "mood_greedy": loc.s("mood_greedy"), "mood_proud": loc.s("mood_proud"),
		"tone_nervous": loc.s("tone_nervous"), "tone_greedy": loc.s("tone_greedy"), "tone_proud": loc.s("tone_proud"),
	}
	for k in ["tiles_hint", "tiles_status", "post_hint", "post_wrong", "post_status", "pawn_hint", "pawn_wrong",
			"pawn_status", "courier_hint", "courier_status", "courier_from", "courier_to", "courier_original", "order_status"]:
		t[k] = loc.s(k)
	if _styled(spot):
		t.merge(_style_texts(spot))
	if clue.get("kind") == "street" and clue["street"].has("credit"):
		var cr: Dictionary = clue["street"]["credit"]
		t["credit"] = loc.s("photo_credit", {"artist": cr["artist"], "license": cr["license"]})
	return t


## Per-city details of the ADR-0022 games: the postmarks (this city and five others, never
## the next one) and the parcel's forwarding labels (P.O. boxes and depots, no cities: they
## must not look like a destination clue).
func _style_texts(spot: String) -> Dictionary:
	var out := {}
	var seed_s := "%s/%d/%s" % [state.current, state.stop, spot]
	if spot == "cctv":
		# Postcards: the stamps are flags; the suspect's has this country's. Look-alike flags
		# first (same layout, shared colours); never the next country's.
		var here_cc: String = str(data.cities[state.current]["country_code"])
		var nxt_cc := ""
		var c: Dictionary = state.peek("cctv")
		if c.get("kind") == "street" and data.cities.has(str(c.get("city", ""))):
			nxt_cc = str(data.cities[c["city"]]["country_code"])
		var names := {}
		for id in data.cities:
			var cc: String = str(data.cities[id]["country_code"])
			if not names.has(cc) and FlagView.has_flag(cc):
				names[cc] = loc.t(data.cities[id]["country"])
		var others: Array = names.keys().filter(func(cc): return cc != here_cc and cc != nxt_cc)
		var score := func(cc: String) -> int: return _flag_likeness(here_cc, cc) * 1000 + absi(hash(seed_s + cc)) % 1000
		others.sort_custom(func(a, b): return score.call(a) > score.call(b))
		var cards: Array = [[here_cc, names.get(here_cc, "")]]
		for cc in others.slice(0, 5):
			cards.append([cc, names[cc]])
		out["post_cards"] = cards
		out["post_city"] = _city(state.current)
		out["post_country"] = loc.t(data.cities[state.current]["country"])
	elif spot == "money":
		var h := absi(hash(seed_s))
		var labels: Array = []
		for k in range(2 + h % 2):
			var a: String = loc.s("courier_box", {"n": 1000 + (h / (k + 3)) % 8999})
			var b: String = loc.s("courier_depot", {"n": "%d-%s" % [1 + (h / (k + 7)) % 9, "ABCDEF"[(h / (k + 11)) % 6]]})
			labels.append({"from": a if k % 2 == 0 else b, "to": b if k % 2 == 0 else a})
		out["courier_labels"] = labels
	return out


## How alike two flags look: same layout (stripes across / down, plain field) and colours.
func _flag_likeness(a: String, b: String) -> int:
	var fa: Array = FlagView.FLAGS.get(a, [])
	var fb: Array = FlagView.FLAGS.get(b, [])
	if fa.is_empty() or fb.is_empty():
		return 0
	var sc := 0
	if str(fa[0][0]) == str(fb[0][0]):
		sc += 2
	var ca := str(fa).to_lower()
	for col in ["ffffff", "000000", "ce1126", "ff0000", "0055a4", "009246", "ffce00", "002395"]:
		if col in ca and col in str(fb).to_lower():
			sc += 1
	return sc


## Alternate between the classic reveal and a second interactive mini-game (ADR-0012).
const VARIANTS := {"wiretap": ["", "voice"], "cctv": ["lens"], "contact": ["", "interrogate"], "money": ["", "order"]}


func _pick_variant(kind: String, img) -> String:
	if not VARIANTS.has(kind):
		return ""
	if kind == "cctv" and (img == null or not ResourceLoader.exists(img)):
		return ""
	if _styled(kind):
		# ADR-0022: the setting of this city decides how it is read.
		return STYLE_GAME.get(state.source_style(kind), "")
	var opts: Array = VARIANTS[kind]
	return opts[randi() % opts.size()]


const STYLE_GAME := {"avenue": "lens", "subway": "tiles", "post": "post", "exchange": "order", "pawn": "pawn", "courier": "courier"}


func _investigate(spot: String) -> void:
	if spot in ["wiretap", "contact"]:
		_enter(spot)
		return
	if busy or state.visited.has(spot) or state.is_burned(spot):
		return
	busy = true
	city_note = ""
	var clue: Dictionary = state.peek(spot)
	var kind := spot if clue.get("kind") != "deadend" else "note"
	if kind == "wiretap" and not clue.get("kind") in ["dest", "fact"]:
		kind = "note"   # final-city wiretap gives a trait: no tuning needed
	if kind == "cctv" and clue.get("kind") != "street":
		kind = "note"   # final-city camera reports a trait, not a photo
	var rv := ClueReveal.new()
	_show_overlay(rv)
	var img = clue["street"].get("image") if clue.get("kind") == "street" else null
	var portrait := {"id": "contact_" + state.current + str(state.stop), "traits": {}}
	rv.setup(kind, _reveal_texts(spot, clue), img, portrait, _pick_variant(kind, img))
	var bonus: bool = await rv.done
	_close_overlay()
	var was_cold: bool = state.is_cold()
	var got: Dictionary = state.visit(spot, 1 if bonus else 0)
	_note(got, spot)
	if got.get("kind") == "fact":
		_tip("combo")
	if got.get("jammed", false):
		_tip("jam")
	if state.is_cold() and not was_cold and state.on_trail() and not state.is_final():
		_tip("cold")
	busy = false
	show_city()


## Hotel room and café witness (ADR-0019): entering costs the investigation; inside, the
## room's looks and the witness's questions are what you spend. You can come back later.
func _enter(spot: String) -> void:
	if busy or state.is_burned(spot):
		return
	busy = true
	city_note = ""
	var was_cold: bool = state.is_cold()
	if not state.visited.has(spot):
		var got: Dictionary = state.visit(spot)
		if got.is_empty():
			busy = false
			return
	if state.status != "playing":
		busy = false
		show_city()
		return
	var ov: Control = SearchRoom.new() if spot == "wiretap" else Witness.new()
	ov.name = "RoomOverlay" if spot == "wiretap" else "WitnessOverlay"
	_show_overlay(ov)
	ov.setup(self, state)
	if spot == "wiretap":
		ov.found.connect(_on_room_found)
		_tip("room")
	else:
		ov.answered.connect(_on_witness_answer)
		_tip("witness")
	await ov.closed
	_close_overlay()
	if state.is_cold() and not was_cold and state.on_trail() and not state.is_final():
		_tip("cold")
	busy = false
	show_city()


func _on_room_found(r: Dictionary) -> void:
	if r["type"] == "notepad":
		var clue: Dictionary = r["clue"]
		if clue.get("kind", "") != "deadend":
			_note(clue, "wiretap")
		if clue.get("kind") == "fact":
			_tip("combo")
		if clue.get("jammed", false):
			_tip("jam")
	elif r["type"] == "item":
		_note_item(r["item"])


func _on_witness_answer(r: Dictionary) -> void:
	if r.has("clue"):
		_note(r["clue"], "contact")
		if r.get("right", false):
			_tip("objection")
	elif r.has("item"):
		_note_item(r["item"])
	elif r.has("trait") and not (r["trait"] as Dictionary).is_empty():
		_note(r["trait"], "contact")
	known_traits = state.known_traits


func _note_item(it: Dictionary) -> void:
	var line := "%s · %s" % [_city(state.current), ev_line(it)]
	if not line in notebook:
		notebook.append(line)
	if it.get("local", false):
		_tip("local")


# ----------------------------------------------------------- evidence texts (ADR-0019)

## Texts an EvidenceView needs to draw an item.
func ev_texts(it: Dictionary) -> Dictionary:
	var f: Dictionary = data.facts
	var v := str(it.get("value", ""))
	match it.get("kind", ""):
		"bill":
			if it["cat"] == "currency":
				return {"symbol": f["symbols"].get(v, ""), "name": loc.t(f["values"]["currency"].get(v, {"es": v, "en": v}))}
			return {"symbol": v, "name": ""}
		"paper":
			return {"headline": f["headlines"].get(v, v)}
		"guide":
			return {"line1": loc.s("ev_guide_title"), "line2": loc.t(f["values"]["continent"].get(v, {"es": v, "en": v}))}
		"rental":
			return {"line1": loc.s("ev_rental_title"), "lines": [loc.s("ev_rental_car"), loc.s("ev_wheel_" + ("right" if v == "left" else "left"))]}
		"receipt":
			return {"line1": loc.s("ev_receipt_title"), "lines": [loc.s("ev_receipt_date")] + Array(loc.s("ev_receipt_" + ("winter" if v == "south" else "summer")).split(", "))}
		"ticket":
			return {"line1": loc.s("ev_ticket_time"), "line2": loc.s("ev_ticket_gate")}
	return {}


## One line for the notebook and the objection list.
func ev_line(it: Dictionary) -> String:
	var f: Dictionary = data.facts
	var v := str(it.get("value", ""))
	var out := ""
	match it.get("kind", ""):
		"bill":
			var sym: String = f["symbols"].get(v, "") if it["cat"] == "currency" else v
			out = loc.s("ev_bill", {"sym": sym, "n": it.get("amount", "")})
		"paper":
			out = loc.s("ev_paper", {"t": f["headlines"].get(v, v)})
		"guide":
			out = loc.s("ev_guide", {"c": loc.t(f["values"]["continent"].get(v, {"es": v, "en": v}))})
		"rental":
			out = loc.s("ev_rental", {"side": loc.s("side_" + ("right" if v == "left" else "left"))})
		"receipt":
			out = loc.s("ev_receipt_" + ("winter_line" if v == "south" else "summer_line"))
		"sticker":
			out = loc.s("ev_sticker")
		"ticket":
			out = loc.s("ev_ticket", {"t": v, "g": it.get("gate", "")})
	return out


## What the witness noticed about the thief, in plain words.
func trait_seen(c: Dictionary) -> String:
	var t: String = c.get("trait", "")
	var v: String = c.get("value", "")
	var lbl: String = loc.t(data.traits[t]["values"][v]["label"]) if data.traits.has(t) and data.traits[t]["values"].has(v) else v
	return loc.s("seen_" + t, {"v": lbl.to_lower()})


func _on_enhance() -> void:
	var old := _clue_text(state.visited["cctv"], "cctv")
	var clue: Dictionary = state.enhance_cctv()
	notebook.erase(old)
	leg_notes.erase(_card_text({"kind": "street", "hint_locked": true}))
	_note(clue, "cctv")
	show_city()


func _on_decrypt() -> void:
	var old := _clue_text(state.visited["wiretap"], "wiretap")
	var old_leg := _card_text(state.visited["wiretap"])
	var clue: Dictionary = state.decrypt()
	notebook.erase(old)
	leg_notes.erase(old_leg)
	_note(clue, "wiretap")
	show_city()


## Event card on arrival (ADR-0015 §2): choose, maybe play its mini-game, show what it gave.
func _run_event() -> void:
	var pe: Dictionary = state.pending_event
	if pe.is_empty():
		return
	var card: Dictionary = pe["card"]
	var reaction: bool = pe["deck"] == "reactions"
	var labels: Array = []
	for o in card["options"]:
		labels.append(loc.t(o["label"]))
	var ec := EventCard.new()
	_show_overlay(ec)
	ec.setup(loc.s("reaction_tag") if reaction else loc.s("event_tag", {"city": _city(state.current).to_upper()}),
		loc.t(card["title"]), loc.t(card["text"]), labels, reaction)
	var k: int = await ec.chosen
	_close_overlay()
	var r: Dictionary = state.choose_event(k)
	if r.has("minigame"):
		var kind: String = r["minigame"][0]
		var mg := Minigame.new()
		_show_overlay(mg)
		if kind == "sighting":
			mg.setup("sighting", {"title": loc.s("mg_pick_title"), "hint": loc.s("mg_pick_hint"), "status": loc.s("mg_pick_status"),
				"win": loc.s("mg_pick_win"), "lose": loc.s("mg_pick_lose")})
		else:
			mg.setup("checkpoint", {"title": loc.s("mg_ambush_title"), "hint": loc.s("mg_ambush_hint"), "action": loc.s("mg_ambush_action"),
				"status": loc.s("mg_ambush_status"), "win": loc.s("mg_ambush_win"), "lose": loc.s("mg_ambush_lose")})
		var ok: bool = await mg.finished
		_close_overlay()
		r = state.resolve_event_minigame(ok)
	var clue: Dictionary = r.get("clue", {})
	if not clue.is_empty():
		_note(clue, "event")
		var rv := ClueReveal.new()
		_show_overlay(rv)
		rv.setup("note", {"title": loc.s("event_clue_title"), "subtitle": loc.s("q_who" if clue.get("kind") in ["trait", "hide"] else "q_where"),
			"icon": "notebook", "color": Style.ROSE if clue.get("kind") in ["trait", "hide"] else Style.SKY,
			"body": _card_text(clue), "continue": loc.s("reveal_continue")})
		await rv.done
		_close_overlay()


func show_notebook() -> void:
	screen = "notebook"
	_chrome(loc.s("notebook"), false)
	if not compact:
		_notebook_desktop()
		return
	var row := _row(page, 14)
	for which in ["where", "who"]:
		var p := _card(row)
		(p.get_parent() as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var h := _hbox(p, 10)
		h.add_child(_icon_badge("globe" if which == "where" else "board", Style.SKY if which == "where" else Style.ROSE, 40))
		_title(h, loc.s(which + "_header"), 24)
		var list := _scroll(p)
		var lines: Array = notebook.filter(func(l): return not l in evidence) if which == "where" else evidence
		if lines.is_empty():
			_label(list, loc.s("none_yet"), 15, Style.MUTED)
		for line in lines:
			var item := PanelContainer.new()
			item.add_theme_stylebox_override("panel", Style.box(Style.SURFACE2, 12, 12, Style.LINE, 1, false))
			list.add_child(item)
			_label(item, line, 14, Style.INK, "mono")
	var side := _side(row, 240)
	_spacer(side)
	_button(side, loc.s("back"), show_city, "primary")


## PC notebook (ADR-0016): all on one screen. "Where?" shows the clues found here and in
## the previous city in full (the older ones already led somewhere: they are summed up as
## the route); "Who?" keeps every clue, since they all count until the arrest.
func _notebook_desktop() -> void:
	var col := _vbox(page, 10)
	var row := _hbox(col, 12)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var where_lines: Array = notebook.filter(func(l): return not l in evidence)
	var cities: Array = []   # in the order they were investigated
	for l in where_lines:
		var c: String = str(l).get_slice(" · ", 0)
		if not c in cities:
			cities.append(c)
	var shown: Array = cities.slice(maxi(0, cities.size() - 2))
	var wp := _notebook_card(row, "where")
	wp.get_parent().size_flags_stretch_ratio = 1.6
	if where_lines.is_empty():
		_label(wp, loc.s("none_yet"), 15, Style.MUTED)
	for i in range(shown.size() - 1, -1, -1):
		var city: String = shown[i]
		var key := "notebook_here" if i == shown.size() - 1 else "notebook_before"
		_label(wp, loc.s(key, {"city": city}).to_upper(), 12, Style.SKY.darkened(0.2), "ui_bold")
		var grid := _grid(wp, 2, 8)
		for l in where_lines:
			if str(l).get_slice(" · ", 0) == city:
				_notebook_item(grid, str(l).substr(city.length() + 3))
	if cities.size() > 2:
		_wrap(_label(wp, loc.s("notebook_earlier", {"route": " → ".join(cities.slice(0, cities.size() - 2))}), 13, Style.MUTED))
	var hp := _notebook_card(row, "who")
	if evidence.is_empty():
		_label(hp, loc.s("none_yet"), 15, Style.MUTED)
	for l in evidence:
		_notebook_item(hp, str(l))
	var bar := _hbox(col, 10)
	_spacer(bar, false)
	_button(bar, loc.s("back"), show_city, "primary").custom_minimum_size = Vector2(220, 0)


func _notebook_card(row: Control, which: String) -> VBoxContainer:
	var p := _card(row, 14)
	p.add_theme_constant_override("separation", 7)
	var pp := p.get_parent() as Control
	pp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var h := _hbox(p, 10)
	h.add_child(_icon_badge("globe" if which == "where" else "board", Style.SKY if which == "where" else Style.ROSE, 34))
	_title(h, loc.s(which + "_header"), 20)
	return p


func _notebook_item(parent: Control, text: String) -> void:
	var item := PanelContainer.new()
	item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	item.add_theme_stylebox_override("panel", Style.box(Style.SURFACE2, 10, 8, Style.LINE, 1, false))
	parent.add_child(item)
	_wrap(_label(item, text, 13, Style.INK, "mono"))


# ---------------------------------------------------------------- travel

## Globe + side panel. Returns [globe, side, here, foot, buttons]: `foot` holds the
## destination line and `buttons` the fly/back buttons. On phones the globe stays put,
## the side panel scrolls and the foot is pinned at the bottom (or right in landscape).
func _globe_screen(title_city: String, help: String, chips: Array, on_back: Callable, on_fly: Callable, pin_ref: String) -> Array:
	var here: Dictionary = data.cities[title_city]
	var globe := GlobeView.new()
	globe.name = "TravelGlobe"
	var side: VBoxContainer
	var foot: BoxContainer
	var buttons: BoxContainer
	if not compact:
		# PC (ADR-0016): globe with the destination line and the Back/Fly buttons under it;
		# the side panel only holds what the player knows.
		var row := _hbox(page, 12)
		var left := _vbox(row, 8)
		left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var gp := _card(left, 8, Color("eaf4fc"))
		var gpp := gp.get_parent() as Control
		gpp.size_flags_vertical = Control.SIZE_EXPAND_FILL
		globe.size_flags_vertical = Control.SIZE_EXPAND_FILL
		gp.add_child(globe)
		var fc := _card(left, 10)
		buttons = _hbox(fc, 10)
		foot = buttons
		side = _card(row, 14)
		side.add_theme_constant_override("separation", 8)
		(side.get_parent() as Control).custom_minimum_size.x = clampf(_vp().x * 0.38, 460.0, 600.0)
	else:
		var land := not _portrait()
		var outer: BoxContainer = _hbox(page, 8) if land else _vbox(page, 8)
		outer.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var gp := _card(outer, 6, Color("eaf4fc"))
		var gpp := gp.get_parent() as Control
		gpp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if land:
			gpp.size_flags_vertical = Control.SIZE_EXPAND_FILL
			globe.size_flags_vertical = Control.SIZE_EXPAND_FILL
		else:
			globe.custom_minimum_size = Vector2(0, clampf(_vp().y * 0.33, 220.0, 420.0))
		gp.add_child(globe)
		var col := _vbox(outer, 8)
		col.size_flags_vertical = Control.SIZE_EXPAND_FILL
		if land:
			col.custom_minimum_size.x = clampf(_vp().x * 0.42, 280.0, 380.0)
		var sc := ScrollContainer.new()
		sc.name = "SideScroll"
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		col.add_child(sc)
		side = _card(sc, 12)
		(side.get_parent() as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		foot = _card(col, 10)
		buttons = _hbox(foot, 8)
	globe.focus(here["lat"], here["lon"])
	globe.add_country_labels(data.countries, loc.lang)
	globe.add_city_markers(data.cities, loc.lang)
	globe.add_zoom_buttons()
	if compact:
		var dh := _hbox(side, 6)
		_label(dh, loc.s("departing"), 12, Style.MUTED, "ui_bold").size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_title(dh, _city(title_city), 20)
		_label(side, help, 13, Style.INK2)
	else:
		var dh2 := _hbox(side, 8)
		_label(dh2, loc.s("departing"), 12, Style.MUTED, "ui_bold").size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_title(dh2, _city(title_city), 26)
		_wrap(_label(side, help, 13, Style.INK2))
	return [globe, side, here, foot, buttons]


## The "where the pin is" line of a travel screen.
func _travel_info(parts: Array) -> Label:
	var info := _label(parts[3], "", 14 if compact else 15, Style.INK, "ui_bold")
	if compact:
		parts[3].move_child(info, 0)   # destination line above the buttons
	else:
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.custom_minimum_size.x = 260
		info.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return info


## Fly + back buttons for a travel screen (fly expands on phones).
func _travel_buttons(parts: Array, fly_kind: String, on_fly: Callable, on_back: Callable) -> Button:
	var buttons: BoxContainer = parts[4]
	var fly: Button
	if compact:
		_button(buttons, loc.s("back"), on_back)
		fly = _shrinkable(_button(buttons, loc.s("fly_here"), on_fly, fly_kind, true, "globe"))
		fly.name = "FlyButton"
	else:
		# PC: [destination line ......] [Back] [Fly to destination]
		_button(buttons, loc.s("back"), on_back).custom_minimum_size = Vector2(130, 0)
		fly = _button(buttons, loc.s("fly_here"), on_fly, fly_kind, true, "globe")
		fly.name = "FlyButton"
		fly.custom_minimum_size = Vector2(260, 0)
	return fly


func show_travel() -> void:
	screen = "travel"
	_chrome(loc.s("travel"), true, compact)
	var flights: Array = state.board()
	if board_pick != "" and not flights.any(func(f): return f["city"] == board_pick and not f["cancelled"]):
		board_pick = ""
	var sea: bool = state.is_sea_leg()
	var ev_col: VBoxContainer
	var board_col: VBoxContainer
	var alm_col: VBoxContainer
	var foot: BoxContainer
	if compact:
		var col := _vbox(page, 10)
		board_col = _card(col, 12)
		ev_col = _card(col, 12)
		alm_col = _card(col, 12)
		foot = _hbox(col, 8)
	else:
		var outer := _vbox(page, 10)
		outer.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var row := _hbox(outer, 12)
		row.size_flags_vertical = Control.SIZE_EXPAND_FILL
		ev_col = _card(row, 14)
		(ev_col.get_parent() as Control).custom_minimum_size.x = 330
		board_col = _card(row, 14)
		(board_col.get_parent() as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		alm_col = _card(row, 14)
		(alm_col.get_parent() as Control).custom_minimum_size.x = 330
		var fc := _card(outer, 10)
		foot = _hbox(fc, 10)
	board_col.name = "Departures"
	ev_col.name = "FoundHere"
	alm_col.name = "Almanac"
	# Departures
	var dh := _hbox(board_col, 8)
	dh.add_child(_icon("plane", Style.NAVY, 26))
	var bt := _wrap(_title(dh, loc.s("board_title_sea" if sea else "board_title", {"city": _city(state.current)}), 20 if compact else 22))
	bt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_wrap(_label(board_col, loc.s("board_help"), 13, Style.INK2))
	if state.is_split_city():
		_wrap(_label(board_col, loc.s("split_travel"), 13, Style.GOLD.darkened(0.3), "ui_bold"))
	if sea:
		_tip("sea")
	var rows := _vbox(board_col, 6)
	rows.name = "BoardRows"
	for f in flights:
		rows.add_child(_flight_row(f))
	_gear_bar(board_col, "travel")
	# What you found here
	_label(ev_col, loc.s("found_here").to_upper(), 11, Style.NAVY, "ui_bold")
	var here_code: String = data.cities[state.current]["country_code"]
	_wrap(_label(ev_col, loc.s("you_are_in", {"country": loc.t(data.countries[here_code]["name"]), "facts": _fact_short(here_code)}), 12, Style.MUTED))
	var items: Array = state.found_items()
	if items.is_empty() and leg_notes.is_empty():
		_wrap(_label(ev_col, loc.s("found_none"), 13, Style.MUTED))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	ev_col.add_child(grid)
	for it in items:
		var cell := _vbox(grid, 2)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var evv := EvidenceView.new()
		evv.custom_minimum_size = Vector2(0, 70 if compact else 78)
		cell.add_child(evv)
		evv.setup(it, ev_texts(it))
		var cap := _label(cell, ev_line(it), 11, Style.INK2, "ui_bold")
		_wrap(cap)
		if it.get("local", false):
			cap.add_theme_color_override("font_color", Style.MUTED)
	for n in leg_notes:
		_wrap(_label(ev_col, "• " + n, 12 if not compact else 13, Style.INK, "mono"))
	# Almanac
	_build_almanac(alm_col, flights)
	# Foot: back + board the flight
	var fly_text: String = loc.s("board_pick_one")
	for f in flights:
		if f["city"] == board_pick:
			fly_text = loc.s("board_fly", {"city": _city(board_pick), "h": state.flight_hours(board_pick)})
	if compact:
		_button(foot, loc.s("back"), show_city)
		var fb := _shrinkable(_button(foot, fly_text, _on_board_fly, "primary", board_pick == "", "globe"))
		fb.name = "FlyButton"
	else:
		_button(foot, loc.s("back"), show_city).custom_minimum_size = Vector2(130, 0)
		_spacer(foot, false)
		var fb2 := _button(foot, fly_text, _on_board_fly, "primary", board_pick == "", "globe")
		fb2.name = "FlyButton"
		fb2.custom_minimum_size = Vector2(320, 0)


## A row of the departures board: tap to see the country in the almanac; ✕ to cross it out.
func _flight_row(f: Dictionary, refresh := Callable()) -> Control:
	if not refresh.is_valid():
		refresh = show_travel
	var cid: String = f["city"]
	var h := HBoxContainer.new()
	h.name = "Flight_" + cid
	h.add_theme_constant_override("separation", 6)
	var b := Button.new()
	b.name = "Pick_" + cid
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	var country: String = loc.t(data.countries[f["code"]]["name"]) if data.countries.has(f["code"]) else ""
	if f.get("back", false):
		b.text = loc.s("board_back", {"city": _city(cid)})
	else:
		b.text = "%s   %s · %s   %s" % [f["time"], _city(cid), country, f["gate"]]
	b.add_theme_font_override("font", Style.font("mono"))
	b.add_theme_font_size_override("font_size", _fs(14 if compact else 15))
	var struck: bool = board_struck.get(cid, false)
	var sel: bool = cid == board_pick
	var bg := Color("1f2f4d") if sel else (Style.BG2 if struck else Style.SURFACE2)
	var fg := Color.WHITE if sel else (Style.MUTED if struck else Style.INK)
	for st in ["normal", "hover", "pressed", "disabled"]:
		b.add_theme_stylebox_override(st, Style.box(bg.lightened(0.05) if st == "hover" else bg, 10, 8, Style.LINE, 1, false))
	for k in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(k, fg)
	if f["cancelled"]:
		b.text = "%s   %s   %s" % [f["time"], _city(cid), loc.s("board_cancelled")]
		b.disabled = true
	if struck and not sel:
		b.text = "✕ " + b.text
	b.pressed.connect(func():
		board_pick = cid
		Sfx.play("click", -8.0)
		refresh.call()
		_coach_update.call_deferred())
	h.add_child(b)
	if not f.get("back", false) and not f["cancelled"]:
		var x := Button.new()
		x.name = "Strike_" + cid
		x.text = "↺" if struck else "✕"
		x.tooltip_text = loc.s("board_strike")
		x.focus_mode = Control.FOCUS_NONE
		x.custom_minimum_size = Vector2(40, 0)
		x.pressed.connect(func():
			board_struck[cid] = not board_struck.get(cid, false)
			if board_struck[cid] and board_pick == cid:
				board_pick = ""
			refresh.call())
		h.add_child(x)
	return h


## Short facts of a country (to recognise things from the city you are in).
func _fact_short(code: String) -> String:
	var parts: Array = []
	var cur = Evidence.fact(data, code, "currency")
	if cur != null:
		parts.append("%s %s" % [data.facts["symbols"].get(cur, ""), loc.t(data.facts["values"]["currency"][cur])])
	var lang = Evidence.fact(data, code, "language")
	if lang != null:
		parts.append(loc.t(data.facts["values"]["language"][lang]))
	return " · ".join(parts)


## The almanac card of the selected flight's country.
func _build_almanac(col: VBoxContainer, flights: Array) -> void:
	_label(col, loc.s("almanac_title").to_upper(), 11, Style.NAVY, "ui_bold")
	var f: Dictionary = {}
	for x in flights:
		if x["city"] == board_pick:
			f = x
	if f.is_empty():
		_wrap(_label(col, loc.s("almanac_pick"), 13, Style.MUTED))
		return
	var code: String = f["code"]
	var head := _hbox(col, 10)
	if FlagView.has_flag(code):
		var fv := FlagView.new()
		fv.setup(code)
		fv.custom_minimum_size = Vector2(72, 46)
		fv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head.add_child(fv)
	var hv := _vbox(head, 0)
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_wrap(_title(hv, loc.t(data.countries[code]["name"]), 20))
	_label(hv, _city(f["city"]), 13, Style.INK2, "ui_bold")
	var vals: Dictionary = data.facts["values"]
	var lines: Array = []
	var lang = Evidence.fact(data, code, "language")
	if lang != null:
		lines.append([loc.s("alm_language"), "%s — «%s»" % [loc.t(vals["language"][lang]), data.facts["headlines"].get(lang, "")]])
	var cur = Evidence.fact(data, code, "currency")
	if cur != null:
		lines.append([loc.s("alm_currency"), "%s (%s)" % [loc.t(vals["currency"][cur]), data.facts["symbols"].get(cur, "")]])
	var cont = Evidence.fact(data, code, "continent")
	lines.append([loc.s("alm_continent"), loc.t(vals["continent"][cont]) if cont != null else loc.s("alm_two_continents")])
	var drive = Evidence.fact(data, code, "drive")
	if drive != null:
		lines.append([loc.s("alm_drive"), loc.t(vals["drive"][drive])])
	var season = Evidence.fact(data, code, "season")
	lines.append([loc.s("alm_july"), loc.t(vals["season"][season]) if season != null else loc.s("alm_equator")])
	for ln in lines:
		var r := _vbox(col, 0)
		_label(r, str(ln[0]).to_upper(), 10, Style.MUTED, "ui_bold")
		_wrap(_label(r, ln[1], 14, Style.INK))


func _on_board_fly() -> void:
	if board_pick == "" or flying:
		return
	flying = true
	coach.hide_step()
	var prev_city: String = state.current
	var fake_target := ""
	var double_target := ""
	for spot in state.visited:
		var vc: Dictionary = state.visited[spot]
		if vc.get("fake", false):
			fake_target = str(vc.get("points_to", ""))
		if vc.get("double", false):
			double_target = str(vc.get("city", ""))
	var dest := board_pick
	var prev_stop: int = state.stop
	last_flight = state.travel_to_city(dest)
	board_pick = ""
	if state.stop != prev_stop:
		board_struck.clear()
	leg_notes.clear()
	city_note = ""
	map_selected = ""
	Sfx.play("plane", -3.0)
	if last_flight.get("hit", false):
		var scene: String = TRAIL_SCENES[state.stop % TRAIL_SCENES.size()]
		await _cutscene(scene, loc.s("cut_trail_" + scene, {"from": _city(prev_city), "city": _city(state.current)}), state.current)
		await _run_event()
		if state.has_sighting():
			await _sighting()
	elif not last_flight.is_empty():
		if fake_target != "" and state.current == fake_target:
			_tip("forged")
		elif double_target != "" and state.current == double_target:
			_tip("double")
	flying = false
	show_city()


## Analyst / smuggler shortlist. Picking a country is enough to travel:
## one game city -> pin goes there; several -> choose the city; none -> country centre.
func _country_chips(parent: Control, codes: Array, globe: Control) -> void:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	parent.add_child(grid)
	var city_box := VBoxContainer.new()
	city_box.add_theme_constant_override("separation", 6)
	parent.add_child(city_box)
	var here: String = state.current if state else esc.current
	var chips: Array = []
	for code in codes:
		var cc: Dictionary = data.countries[code]
		var b := _button(grid, loc.t(cc["name"]), func(): pass)
		b.name = "Chip_" + code
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 15)
		if compact:
			b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		chips.append(b)
		b.pressed.connect(func():
			for other in chips:
				other.remove_theme_stylebox_override("normal")
				other.remove_theme_color_override("font_color")
			b.add_theme_stylebox_override("normal", Style.pill(Color(Style.CORAL, 0.14), 18, 11, Style.CORAL, 2))
			b.add_theme_color_override("font_color", Style.CORAL_DARK)
			for ch in city_box.get_children():
				ch.queue_free()
			globe.highlight_country(code, cc["lat"], cc["lon"])
			var in_country: Array = data.cities.keys().filter(func(id): return data.cities[id].get("country_code", "") == code and id != here)
			in_country.sort()
			if in_country.size() == 1:
				globe.select_city(in_country[0])
			elif in_country.size() > 1:
				_label(city_box, loc.s("which_city"), 13, Style.CORAL, "ui_bold")
				var cg := GridContainer.new()
				cg.columns = 2
				cg.add_theme_constant_override("h_separation", 8)
				cg.add_theme_constant_override("v_separation", 8)
				city_box.add_child(cg)
				var city_btns: Array = []
				for cid in in_country:
					var cb := _button(cg, _city(cid), func(): pass)
					cb.name = "City_" + cid
					cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
					cb.add_theme_font_size_override("font_size", 15)
					if compact:
						cb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
					city_btns.append(cb)
					cb.pressed.connect(func():
						for o in city_btns:
							o.remove_theme_stylebox_override("normal")
							o.remove_theme_color_override("font_color")
						cb.add_theme_stylebox_override("normal", Style.pill(Style.NAVY, 18, 11))
						cb.add_theme_color_override("font_color", Color.WHITE)
						globe.select_city(cid))
			else:
				globe.set_pin(cc["lat"], cc["lon"])
				globe.pin_dropped.emit(cc["lat"], cc["lon"])
			_coach_update.call_deferred())   # e.g. guide moves on to "Which city?"


## Game city right under the pin (same rule the flight uses), or "".
func _city_at(p: Vector2) -> String:
	return Geo.city_under_pin(data.cities, p.x, p.y)


func _wire_pin(globe: Control, here: Dictionary, info: Label, fly: Button, fugitive: bool) -> void:
	var update_info := func():
		var p: Vector2 = esc_pin if fugitive else pin
		if p == Vector2.INF:
			info.text = loc.s("pin_none")
			fly.disabled = true
		else:
			var km := Geo.distance_km(here["lat"], here["lon"], p.x, p.y)
			var cid := _city_at(p)
			var here_id: String = esc.current if fugitive else state.current
			if cid == here_id:
				info.text = loc.s("pin_here", {"city": _city(cid)})
				fly.disabled = true
				return
			if cid != "":
				var cc: Dictionary = data.cities[cid]
				info.text = loc.s("pin_city", {"city": loc.t(cc["name"]), "country": loc.t(cc["country"]), "hours": Geo.travel_hours(km)})
			else:
				info.text = loc.s("pin_at", {"lat": _fmt_lat(p.x), "lon": _fmt_lon(p.y), "hours": Geo.travel_hours(km)})
			fly.disabled = false
	update_info.call()
	globe.pin_dropped.connect(func(lat: float, lon: float):
		if fugitive:
			esc_pin = Vector2(lat, lon)
		else:
			pin = Vector2(lat, lon)
		update_info.call()
		_coach_update.call_deferred()
		Fx.pulse(fly, 1))


func _fmt_lat(v: float) -> String:
	return "%.1f°%s" % [absf(v), "N" if v >= 0 else "S"]


func _fmt_lon(v: float) -> String:
	return "%.1f°%s" % [absf(v), "E" if v >= 0 else "W"]


func _animate_flight(from: Dictionary, to: Dictionary) -> void:
	var globe := body.find_child("TravelGlobe", true, false)
	for b in body.find_children("*", "Button", true, false):
		b.disabled = true
	if globe:
		globe.clear_pin()
		Sfx.play("plane", -3.0)
		globe.fly(from["lat"], from["lon"], to["lat"], to["lon"])
		await globe.flight_done
		await get_tree().create_timer(0.25).timeout


const TRAIL_SCENES := ["plane", "car", "rooftop"]


func _on_fly() -> void:
	if pin == Vector2.INF or flying or _city_at(pin) == state.current:
		return
	flying = true
	coach.hide_step()
	var prev_city: String = state.current
	var from: Dictionary = data.cities[state.current]
	# Remember what fooled the player, to explain it if they land where it pointed.
	var fake_target := ""
	var double_target := ""
	for spot in state.visited:
		var vc: Dictionary = state.visited[spot]
		if vc.get("fake", false):
			fake_target = str(vc.get("points_to", ""))
		if vc.get("double", false):
			double_target = str(vc.get("city", ""))
	last_flight = state.travel_to_pin(pin.x, pin.y)
	pin = Vector2.INF
	leg_notes.clear()
	city_note = ""
	map_selected = ""
	await _animate_flight(from, data.cities[state.current])
	if last_flight.get("hit", false):
		var scene: String = TRAIL_SCENES[state.stop % TRAIL_SCENES.size()]
		await _cutscene(scene, loc.s("cut_trail_" + scene, {"from": _city(prev_city), "city": _city(state.current)}), state.current)
		await _run_event()
		if state.has_sighting():
			await _sighting()
	elif not last_flight.is_empty():
		if fake_target != "" and state.current == fake_target:
			_tip("forged")
		elif double_target != "" and state.current == double_target:
			_tip("double")
	flying = false
	show_city()


func _sighting() -> void:
	var mg := Minigame.new()
	_show_overlay(mg)
	mg.setup("sighting", {
		"title": loc.s("sighting_title"), "hint": loc.s("sighting_hint", {"city": _city(state.current)}),
		"status": loc.s("sighting_status"), "win": loc.s("sighting_win", {"h": CaseState.SIGHTING_REFUND}), "lose": loc.s("sighting_lose"),
	})
	var ok: bool = await mg.finished
	_close_overlay()
	state.resolve_sighting(ok)


# ---------------------------------------------------------------- suspects board

func show_board() -> void:
	screen = "board"
	known_traits = state.known_traits
	if state.objective == "recover":
		_show_hideout_board()
		return
	_chrome(loc.s("board"), false)
	var row := _row(page, 14)
	var main := _card(row, 12 if compact else 16)
	(main.get_parent() as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(main, loc.s("cork_title"), 15, Style.INK2)
	var col := _scroll(main)
	var ids := _gang_ids()
	var grid := GridContainer.new()
	grid.columns = 4 if ids.size() > 6 else 3
	if compact:
		grid.columns = 2 if _vp().x < 700 else 3
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	col.add_child(grid)
	for sid in ids:
		grid.add_child(_suspect_card(sid))

	var side := _side(row, 330)
	var eh := _hbox(side, 10)
	eh.add_child(_icon_badge("money", Style.ROSE, 36))
	_title(eh, loc.s("cork_evidence_title"), 20)
	for line in evidence:
		var item := PanelContainer.new()
		item.add_theme_stylebox_override("panel", Style.box(Color("fdecec"), 12, 10, Color.TRANSPARENT, 0, false))
		side.add_child(item)
		_label(item, line, 13, Style.INK)
	if evidence.is_empty():
		_label(side, loc.s("cork_no_evidence"), 13, Style.MUTED)
	var remaining := ids.filter(func(i): return not crossed.get(i, false))
	if state.warrant != "":
		_chip(side, loc.s("warrant_for", {"name": data.suspects[state.warrant]["name"]}), Style.GREEN)
	_spacer(side)
	if remaining.size() == 1 and state.warrant != remaining[0]:
		_named(_button(side, loc.s("issue_warrant_for", {"name": data.suspects[remaining[0]]["name"]}), func():
			state.issue_warrant(remaining[0])
			show_board(), "primary"), "WarrantButton")
	elif remaining.size() != 1:
		_label(side, loc.s("issue_warrant_hint"), 14, Style.MUTED)
	_named(_button(side, loc.s("back"), show_city), "BackButton")


## Recover objective: cross out hideout candidates against what the money trail said.
func _show_hideout_board() -> void:
	_chrome(loc.s("board_hideout_title"), false)
	var row := _row(page, 14)
	var main := _card(row, 12 if compact else 16)
	(main.get_parent() as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(main, loc.s("cork_hideout"), 15, Style.INK2)
	var col := _scroll(main)
	var grid := _grid(col, 3, 12)
	for k in range(state.places.size()):
		grid.add_child(_hideout_card(state.places[k], k, false))
	var side := _side(row, 330)
	_title(side, loc.s("known_hideout_title"), 20)
	for line in evidence:
		var item := PanelContainer.new()
		item.add_theme_stylebox_override("panel", Style.box(Color("eef4ff"), 12, 10, Color.TRANSPARENT, 0, false))
		side.add_child(item)
		_label(item, line, 13, Style.INK)
	if evidence.is_empty():
		_label(side, loc.s("hideout_none"), 13, Style.MUTED)
	_spacer(side)
	_named(_button(side, loc.s("back"), show_city), "BackButton")


func _gang_ids() -> Array:
	var ids: Array = data.suspects.keys().filter(func(i): return data.suspects[i]["network"] == state.case_def["network"])
	ids.sort()
	return ids


func _suspect_card(sid: String) -> Control:
	var s: Dictionary = data.suspects[sid]
	var is_out: bool = crossed.get(sid, false)
	var warranted: bool = sid == state.warrant
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", Style.box(Style.SURFACE2 if not is_out else Color("efeae2"), 16, 10, Style.GREEN if warranted else Style.LINE, 2 if warranted else 1, false))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	card.add_child(v)
	var head := _hbox(v, 8)
	var portrait := SuspectPortrait.new()
	portrait.custom_minimum_size = Vector2(52, 62)
	portrait.setup(s, is_out)
	head.add_child(portrait)
	_wrap(_label(head, str(s["name"]), 14, Style.INK if not is_out else Style.MUTED, "ui_bold"))
	for tid in data.trait_ids:
		var tr: Dictionary = data.traits[tid]
		var val: String = s["traits"][tid]
		var vcol: Color = Style.INK if not is_out else Style.MUTED
		var mark := ""
		if known_traits.has(tid) and not is_out:
			var ok: bool = known_traits[tid] == val
			vcol = Style.GREEN if ok else Style.ROSE
			mark = "  ✓" if ok else "  ✗"
		if compact:
			# Narrow cards: one wrapping line per trait ("Vehicle: Private jet ✓").
			var rt := RichTextLabel.new()
			rt.bbcode_enabled = true
			rt.fit_content = true
			rt.scroll_active = false
			rt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			rt.mouse_filter = Control.MOUSE_FILTER_IGNORE
			rt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			rt.add_theme_font_size_override("normal_font_size", 12)
			rt.add_theme_font_size_override("bold_font_size", 12)
			rt.add_theme_font_override("bold_font", Style.font("ui_bold"))
			rt.add_theme_color_override("default_color", Style.MUTED)
			rt.text = "%s: [b][color=#%s]%s%s[/color][/b]" % [loc.t(tr["name"]), vcol.to_html(false), loc.t(tr["values"][val]["label"]), mark]
			v.add_child(rt)
			continue
		var r := _hbox(v, 4)
		_label(r, loc.t(tr["name"]) + ":", 11, Style.MUTED)
		_label(r, loc.t(tr["values"][val]["label"]) + mark, 11, vcol, "ui_bold")
	var b := Button.new()
	b.name = "Cross_" + sid
	b.text = loc.s("restore") if is_out else loc.s("cross_out")
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 13)
	b.pressed.connect(func():
		crossed[sid] = not is_out
		show_board())
	v.add_child(b)
	return card


# ---------------------------------------------------------------- chase & results

## Which arrest/escape action scene fits this city (ADR-0012).
func _arrest_kind(city_id: String, number: int) -> String:
	if city_id in WATER_CITIES:
		return "canal"
	return "roof" if number % 2 == 0 else "street"


func _make_chase(kind: String, fugitive: bool) -> Control:
	var c: Control = RoofChase.new() if kind == "roof" else ChaseView.new()
	c.labels = {"time": loc.s("chase_time"), "gap": loc.s("esc_chase_gap" if fugitive else "chase_gap"), "help": "", "jump": loc.s("jump")}
	return c


## Chase screen frame: [chase card, info box, buttons box]. Desktop: chase + side panel.
## Phones: no page scroll, the chase gets all the room left (stacked in portrait,
## side by side in landscape) and the start button is always on screen.
func _chase_layout() -> Array:
	if not compact:
		var row := _hbox(page, 14)
		var cw := _card(row, 6)
		(cw.get_parent() as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var side := _side(row, 340)
		return [cw, side, side]
	if _portrait():
		var col := _vbox(page, 8)
		col.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var info := _vbox(col, 4)
		var cw := _card(col, 4)
		(cw.get_parent() as Control).size_flags_vertical = Control.SIZE_EXPAND_FILL
		cw.size_flags_vertical = Control.SIZE_EXPAND_FILL
		return [cw, info, _vbox(col, 8)]
	var row := _hbox(page, 8)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var cw := _card(row, 4)
	var cwp := cw.get_parent() as Control
	cwp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cwp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cw.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var colr := _vbox(row, 8)
	colr.custom_minimum_size.x = clampf(_vp().x * 0.34, 240.0, 320.0)
	var info := _vbox(colr, 4)
	info.size_flags_vertical = Control.SIZE_EXPAND_FILL
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return [cw, info, _vbox(colr, 8)]


## Start + back buttons of a chase screen.
func _chase_buttons(box: BoxContainer, start_text: String, kind: String, icon: String, on_back: Callable) -> Button:
	var start_btn: Button
	if compact:
		if on_back.is_valid():
			_button(box, loc.s("back"), on_back)
		start_btn = _shrinkable(_button(box, start_text, func(): pass, kind, false, icon))
		start_btn.name = "StartChase"
		if box is VBoxContainer:
			box.move_child(start_btn, 0)
	else:
		_spacer(box)
		start_btn = _button(box, start_text, func(): pass, kind, false, icon)
		start_btn.name = "StartChase"
		if on_back.is_valid():
			_button(box, loc.s("back"), on_back)
	return start_btn


func show_chase() -> void:
	screen = "chase"
	var rescue: bool = state.objective == "rescue"
	var title: String = loc.s("chase_title_rescue") if rescue else loc.s("chase_title")
	_chrome(title, false, false)
	var parts := _chase_layout()
	var cw: VBoxContainer = parts[0]
	var side: VBoxContainer = parts[1]
	var kind := _arrest_kind(state.current, int(state.case_def["number"]))
	var chase := _make_chase(kind, rescue)
	cw.add_child(chase)
	if kind == "canal":
		chase.set_canal_theme()
	if rescue:
		chase.set_escape_mode()   # you flee with the hostage; survive the clock
	if not compact:
		_title(side, title, 28, Style.CORAL)
	_label(side, loc.s("chase_text_rescue", {"city": _city(state.current)}) if rescue else loc.s("chase_text_" + kind, {"city": _city(state.current)}), 14 if compact else 16, Style.INK)
	if state.warrant == "":
		_label(side, loc.s("chase_no_warrant"), 15, Style.ROSE, "ui_bold")
		_button(side, loc.s("board"), show_board)
	_label(side, loc.s("esc_chase_help_" + kind) if rescue else loc.s("chase_help_" + kind), 13 if compact else 14, Style.INK2)
	var start_btn := _chase_buttons(parts[2], loc.s("chase_start_rescue") if rescue else loc.s("chase_start"), "primary", "cuffs", show_city)
	start_btn.pressed.connect(func():
		start_btn.disabled = true
		coach.hide_step()
		chase.start())
	chase.finished.connect(func(caught: bool):
		chase_result = "chase_caught" if caught else "chase_escaped"
		state.arrest(caught)
		await get_tree().create_timer(0.6).timeout
		if state.status == "won":
			await _cutscene("arrest", loc.s("cut_arrest", {"name": data.suspects[state.culprit()]["name"]}), state.current)
		show_results())


func _result_card(won: bool, stamp: String, line1: String, line2: String, stars_n: int, rule: String, summary: String, art: Control, route_pts: Array = [], misses: Array = []) -> VBoxContainer:
	var outer := _row(page, 16)
	outer.alignment = BoxContainer.ALIGNMENT_CENTER
	var pc := PanelContainer.new()
	pc.custom_minimum_size = Vector2(0 if compact else 760, 0)
	pc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pc.add_theme_stylebox_override("panel", Style.box(Style.SURFACE, 22, 16 if compact else 28))
	outer.add_child(pc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	pc.add_child(v)
	Fx.pop_in(pc)
	if not route_pts.is_empty():
		var rc := _card(outer, 10, Color("eaf4fc"))
		var rp := rc.get_parent() as Control
		rp.custom_minimum_size = Vector2(0, clampf(_vp().x - 16.0, 240.0, 360.0)) if compact else Vector2(420, 420)
		rp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_label(rc, loc.s("your_route"), 13, Style.NAVY, "ui_bold")
		var g := GlobeView.new()
		g.interactive = false
		g.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rc.add_child(g)
		if compact:
			g.size_flags_vertical = Control.SIZE_EXPAND_FILL
		g.show_route(route_pts, misses)
		Fx.pop_in(rp, 0.15)
	var head := _hbox(v, 20)
	head.add_child(art)
	var hv := _vbox(head, 6)
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var st := _title(hv, stamp, 46, Style.GREEN if won else Style.ROSE)
	_wrap(_label(hv, line1, 17, Style.INK))
	if line2 != "":
		_wrap(_label(hv, line2, 15, Style.INK2))
	var stars := StarRow.new()
	stars.star_color = Style.GOLD
	stars.setup(stars_n, 34)
	v.add_child(stars)
	_label(v, rule, 13, Style.MUTED)
	var sumc := PanelContainer.new()
	sumc.add_theme_stylebox_override("panel", Style.box(Style.SURFACE2, 12, 12, Style.LINE, 1, false))
	v.add_child(sumc)
	_label(sumc, summary, 15, Style.INK, "ui_bold")
	if promoted:
		_title(v, loc.s("promoted", {"rank": loc.t(progress.rank())}), 26, Style.CORAL)
	_label(v, _rank_line(), 13, Style.MUTED)
	Sfx.play("stamp")
	Sfx.play("success" if won else "fail", -2.0)
	var tw := st.create_tween()
	tw.tween_interval(0.35)
	tw.tween_callback(Fx.pulse.bind(st, 2))
	return v


func _pts(city_ids: Array) -> Array:
	return city_ids.map(func(id): return Vector2(data.cities[id]["lat"], data.cities[id]["lon"]))


func show_results() -> void:
	screen = "results"
	_chrome(loc.s("results"), true)
	var won: bool = state.status == "won"
	var new_best := false
	if not recorded:
		recorded = true
		var old_rank: String = loc.t(progress.rank())
		match _kind():
			"daily":
				progress.record_daily(str(state.case_def["date"]), state.stars())
			"endless":
				if won:
					endless_run["solved"] = int(endless_run.get("solved", 0)) + 1
				new_best = progress.record_endless(int(endless_run.get("solved", 0)))
				endless_run["new_best"] = new_best
			_:
				progress.record(state.case_def["id"], state.stars())
		_collect(won)
		progress.save_file()
		promoted = loc.t(progress.rank()) != old_rank
	var culprit: Dictionary = data.suspects[state.culprit()]
	var art: Control
	var line1: String = loc.s(state.status)
	if state.objective == "recover":
		art = _icon_badge("money", Style.GREEN if won else Style.ROSE, 120)
		if won:
			line1 = loc.s("won_recover", {"place": loc.t(state._target_place().get("name", {"es": "", "en": ""}))})
	else:
		var portrait := SuspectPortrait.new()
		portrait.custom_minimum_size = Vector2(120, 144)
		portrait.setup(culprit, false)
		art = portrait
		if won:
			line1 = loc.s("won_rescue", {"name": culprit["name"]}) if state.objective == "rescue" else loc.s("won", {"name": culprit["name"]})
	var v := _result_card(won, loc.s("stamp_won") if won else loc.s("stamp_lost"), line1,
		loc.s(chase_result) if (chase_result != "" and won) else "", state.stars(), loc.s("stars_rule_recover") if state.objective == "recover" else loc.s("stars_rule"),
		loc.s("summary", {"used": state.hours_used, "budget": state.budget, "misses": state.misses}), art,
		_pts(state.route().slice(0, state.stop + 1)))
	var bh := _btn_row(v)
	if _kind() != "":
		_special_results(v, bh, won)
		return
	_button(bh, loc.s("menu"), show_menu)
	_button(bh, loc.s("play_again"), _start_case)
	var nxt = _cases_by_number().get(int(state.case_def["number"]) + 1)
	if won and nxt != null:
		var nb := _button(bh, loc.s("next_case", {"title": loc.t(nxt["title"])}), func():
			current_case = nxt["id"]
			_start_case(), "primary")
		if compact:
			bh.move_child(nb, 0)
	if won and not outro_played:
		outro_played = true
		_play_story.call_deferred("outro")


var collection_tab := "postcards"


func show_collection() -> void:
	screen = "collection"
	state = null
	esc = null
	_chrome(loc.s("collection_title"), true)
	var col := _scroll(page)
	var cities: Array = data.cities.keys().filter(func(c): return (data.cities[c].get("clues", []) as Array).size() >= 3)
	cities.sort_custom(func(a, b): return _city(a) < _city(b))
	var thieves: Array = data.suspects.keys()
	thieves.sort_custom(func(a, b): return str(data.suspects[a]["name"]) < str(data.suspects[b]["name"]))
	var have_c: int = cities.filter(func(c): return c in progress.postcards).size()
	var have_t: int = thieves.filter(func(t): return t in progress.caught).size()
	var top := _hbox(col, 10)
	for tab in ["postcards", "thieves"]:
		var txt: String = loc.s("collection_" + tab, {"n": have_c if tab == "postcards" else have_t, "max": cities.size() if tab == "postcards" else thieves.size()})
		var b: Button = _named(_button(top, txt, func():
			collection_tab = tab
			show_collection(), "dark" if collection_tab == tab else "secondary"), "Tab_" + tab)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not compact:
		_button(top, loc.s("back"), show_menu).custom_minimum_size = Vector2(150, 0)
	_wrap(_label(col, loc.s("collection_help_" + collection_tab), 14, Style.INK2))
	var g := GridContainer.new()
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 8)
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(g)
	var w := _vp().x
	if collection_tab == "postcards":
		g.columns = 9 if not compact else (3 if w < 560 else 5)
		for c in cities:
			g.add_child(_postcard(c, c in progress.postcards))
	else:
		g.columns = 8 if not compact else (3 if w < 560 else 5)
		for t in thieves:
			g.add_child(_thief_card(t, t in progress.caught))
	if compact:
		_button(col, loc.s("back"), show_menu, "primary")


func _postcard(city: String, have: bool) -> Control:
	var p := PanelContainer.new()
	p.name = "Postcard_" + city
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.custom_minimum_size = Vector2(0, 104 if not compact else 112)
	p.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	p.add_theme_stylebox_override("panel", Style.box(Style.SURFACE if have else Style.BG2, 12, 0, Style.LINE, 1, false))
	var img = (data.cities[city].get("street") as Dictionary).get("image") if data.cities[city].get("street") is Dictionary else null
	if have and img != null and ResourceLoader.exists(img):
		var tr := TextureRect.new()
		tr.texture = load(img)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_child(tr)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_END
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(v)
	if not have:
		var q := _label(v, "?", 30, Style.MUTED, "display")
		q.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		q.size_flags_vertical = Control.SIZE_EXPAND_FILL
		q.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var band := PanelContainer.new()
	band.add_theme_stylebox_override("panel", Style.box(Color(0.06, 0.1, 0.17, 0.72) if have else Color.TRANSPARENT, 0, 5, Color.TRANSPARENT, 0, false))
	v.add_child(band)
	var l := _label(band, _city(city), 12, Color.WHITE if have else Style.MUTED, "ui_bold")
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return p


func _thief_card(sid: String, have: bool) -> Control:
	var p := PanelContainer.new()
	p.name = "Thief_" + sid
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_theme_stylebox_override("panel", Style.box(Style.SURFACE if have else Style.BG2, 12, 6, Style.LINE, 1, false))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	p.add_child(v)
	var portrait := SuspectPortrait.new()
	portrait.custom_minimum_size = Vector2(0, 92 if not compact else 100)
	portrait.setup(data.suspects[sid], false)
	if not have:
		portrait.modulate = Color(0.1, 0.12, 0.16, 0.35)   # silhouette until caught
	v.add_child(portrait)
	var l := _label(v, str(data.suspects[sid]["name"]) if have else "???", 12, Style.INK if have else Style.MUTED, "ui_bold")
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return p


## Results of a daily case or an endless case: streak / run line and the right buttons.
func _special_results(v: VBoxContainer, bh: BoxContainer, won: bool) -> void:
	var line := ""
	if _kind() == "daily":
		line = loc.s("daily_result", {"n": progress.streak_now(_today())})
	else:
		var n := int(endless_run.get("solved", 0))
		line = loc.s("endless_result_won" if won else "endless_result_lost", {"n": n, "best": progress.endless_best})
		if endless_run.get("new_best", false) and not won:
			line += "  " + loc.s("endless_new_best")
	var lc := _card(v, 12, Color("eef5ff"), Color("cfe0ff"))
	_wrap(_label(lc, line, 15, Style.INK, "ui_bold"))
	if _kind() == "endless" and won:
		var nb: Button = _named(_button(bh, loc.s("endless_next", {"n": int(endless_run["level"]) + 1}), func():
			endless_run["level"] = int(endless_run["level"]) + 1
			endless_run.erase("new_best")
			_endless_case(), "primary"), "EndlessNext")
		_button(bh, loc.s("endless_stop"), show_menu)
		if not compact:
			bh.move_child(nb, bh.get_child_count() - 1)
		return
	_button(bh, loc.s("menu"), show_menu)
	if _kind() == "endless":
		_named(_button(bh, loc.s("endless_again"), start_endless, "primary"), "EndlessAgain")
	else:
		_button(bh, loc.s("play_again"), _start_case)
		_button(bh, loc.s("collection_btn"), show_collection, "primary")


## The room changes from city to city (ADR-0021): its name on the map follows it.
func _place_name(spot: String) -> String:
	if spot == "wiretap" and state != null:
		return loc.s("place_wiretap_" + state.room_scene())
	if _styled(spot):
		return loc.s("place_%s_%s" % [spot, state.source_style(spot)])
	return loc.s("place_" + spot)


func _place_desc(spot: String) -> String:
	if spot == "wiretap" and state != null:
		return loc.s("desc_wiretap_" + state.room_scene())
	if _styled(spot):
		return loc.s("desc_%s_%s" % [spot, state.source_style(spot)])
	return loc.s("desc_" + spot)


## So do the witness, the picture and the money trail (ADR-0022).
func _styled(spot: String) -> bool:
	return state != null and state.has_method("source_style") and spot in ["contact", "cctv", "money"]


func _spot_label(spot: String) -> String:
	if _styled(spot):
		return loc.s("spot_%s_%s" % [spot, state.source_style(spot)])
	return loc.s("spot_" + spot)


## Collection (ADR-0020): a postcard for every city reached, a card for every thief caught.
func _collect(won: bool) -> void:
	for i in range(state.stop + 1):
		progress.add_postcard(state.route()[i])
	if won and state.objective != "recover":
		progress.add_caught(state.culprit())


# ======================================================================
# Fugitive mode (ADR-0010/0011)
# ======================================================================

var esc_flight: Dictionary = {}
var esc_pin: Vector2 = Vector2.INF


func _escapes_by_number() -> Dictionary:
	var by := {}
	for eid in data.escapes:
		by[int(data.escapes[eid]["number"])] = data.escapes[eid]
	return by


func _escape_unlocked(n: int) -> bool:
	var by := _escapes_by_number()
	return n <= 1 or (by.has(n - 1) and progress.is_solved(by[n - 1]["id"]))


func show_escapes() -> void:
	screen = "escapes"
	state = null
	esc = null
	_chrome(loc.s("play_fugitive"), true)
	var col := _scroll(page)
	_hero_strip(col, "rooftop", "hero_escapes")
	_label(col, loc.s("escapes_help"), 16, Style.INK2)
	var by := _escapes_by_number()
	var nums: Array = by.keys()
	nums.sort()
	var row: Container
	var cards: Array = []
	if compact:
		row = _grid(col, 3)
	for i in range(nums.size()):
		if i % 3 == 0 and not compact:
			row = _hbox(col, 14)
		var ed: Dictionary = by[nums[i]]
		var meta: String = loc.s("escape_meta", {"from": _city(ed["route"][0]), "stops": ed["route"].size()})
		cards.append(_case_card(row, loc.t(ed["title"]), loc.t(ed["network_name"]), meta, progress.best(ed["id"]), _escape_unlocked(nums[i]), GANG_COLOR.get(ed["network"], Style.NAVY), func():
			current_escape = ed["id"]
			_start_escape()))
	_button(col, loc.s("menu"), show_menu)
	_stagger(cards, 0.04)


func _start_escape() -> void:
	tutorial = ""
	if current_escape == _first_id(data.escapes) and (force_tutorial or not progress.flag("tutorial_fugitive_done")):
		tutorial = "fugitive"
	force_tutorial = false
	_tut_seen = {}
	state = null
	esc = EscapeState.new(data, current_escape, randi() % 100000 + 1)
	esc_flight = {}
	esc_pin = Vector2.INF
	board_pick = ""
	board_struck = {}
	recorded = false
	promoted = false
	chase_result = ""
	show_escape_briefing()


func show_escape_briefing() -> void:
	screen = "esc_briefing"
	var ed: Dictionary = esc.def
	_chrome(loc.s("esc_briefing"), false)
	var v := _paper(page, 900)
	var head := _hbox(v, 12)
	var hv := _vbox(head, 2)
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(hv, loc.t(ed["network_name"]).to_upper(), 13, GANG_COLOR.get(ed["network"], Style.NAVY), "ui_bold")
	_title(hv, loc.t(ed["title"]), 40)
	head.add_child(_icon_badge("money", Style.NAVY, 44 if compact else 60))
	_wrap(_label(v, loc.t(ed["heist"]), 18, Style.INK2))
	var chips := _flow(v, 8)
	_chip(chips, loc.s("chip_cities", {"n": ed["route"].size()}), Style.SKY)
	_chip(chips, loc.s("chip_head_start", {"h": int(ed["head_start"])}), Style.GREEN)
	_chip(chips, loc.s("chip_inspector", {"h": int(ed["inspector_hours"])}), Style.ROSE)
	_label(v, loc.s("objective"), 13, Style.MUTED, "ui_bold")
	for i in range(1, 5):
		var r := _hbox(v, 10)
		r.add_child(_icon_badge(["wiretap", "clock", "board", "globe"][i - 1], Style.NAVY, 30))
		r.get_child(0).size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		_wrap(_label(r, loc.s("esc_objective_%d" % i), 15, Style.INK))
	var bh := _btn_row(v)
	if compact:
		_named(_button(bh, loc.s("start_escape"), _accept_escape, "dark", false, "money"), "StartEscape")
		_button(bh, loc.s("back"), show_escapes)
	else:
		_button(bh, loc.s("back"), show_escapes)
		_named(_button(bh, loc.s("start_escape"), _accept_escape, "dark", false, "money"), "StartEscape")


func _accept_escape() -> void:
	if busy:
		return
	busy = true
	await _cutscene("heist", loc.s("cut_esc_heist", {"city": _city(esc.route()[0])}), esc.route()[0])
	busy = false
	show_escape_city()


func show_escape_city() -> void:
	if esc.status != "playing":
		_after_escape_move()
		return
	screen = "esc_city"
	_chrome(loc.t(esc.def["title"]), false)
	var col := _vbox(page, 12)
	var c: Dictionary = data.cities[esc.current]
	var bv := _banner(col, esc.current, 124)
	var sub: Container = _flow(bv, 8) if compact else _hbox(bv, 10)
	_label(sub, loc.t(c["country"]), 17, Style.INK2, "ui_bold")
	if esc.on_route():
		_chip(sub, loc.s("esc_status_route", {"n": esc.stop + 1, "total": esc.route().size()}), Style.GREEN)
	else:
		_chip(sub, loc.s("esc_status_wrong"), Style.ROSE)
	if not esc_flight.is_empty():
		_label(col if compact else bv, loc.s("esc_flight_hit" if esc_flight["hit"] else "esc_flight_miss", {"city": _city(esc_flight["city"])}), 14, Style.INK2)

	var lead: float = esc.lead()
	var strip := PanelContainer.new()
	strip.add_theme_stylebox_override("panel", Style.box(Color(_lead_color(lead), 0.1), 14, 12, Color(_lead_color(lead), 0.4), 1, false))
	col.add_child(strip)
	var sh := _hbox(strip, 14)
	sh.add_child(_icon("clock", _lead_color(lead), 26))
	var lead_box: Control = _vbox(sh, 2) if compact else sh
	if compact:
		lead_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var lh := _hbox(lead_box, 10)
		_label(lh, loc.s("lead_title"), 15, _lead_color(lead), "ui_bold")
		_title(lh, loc.s("lead_hours", {"h": int(floor(lead))}), 28, _lead_color(lead))
	else:
		_label(sh, loc.s("lead_title"), 15, _lead_color(lead), "ui_bold")
		_title(sh, loc.s("lead_hours", {"h": int(floor(lead))}), 28, _lead_color(lead))
	_wrap(_label(lead_box, loc.s("lead_explain", {"city": _city(esc.current)}), 14, Style.INK))

	var cards: Container = _grid(col, 5, 10) if compact else _hbox(col, 10)
	cards.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var list: Array = []
	for action in EscapeState.ACTIONS:
		list.append(_escape_card(cards, action))
	var bar := _hbox(col, 10)
	if compact:
		_button(bar, loc.s("abandon"), show_escapes)
		_shrinkable(_named(_button(bar, loc.s("flee"), show_escape_travel, "dark", false, "globe"), "FleeButton"))
	else:
		_button(bar, loc.s("abandon"), show_escapes).custom_minimum_size = Vector2(180, 0)
		_spacer(bar, false)
		_named(_button(bar, loc.s("flee"), show_escape_travel, "dark", false, "globe"), "FleeButton").custom_minimum_size = Vector2(320, 0)
	_stagger(list, 0.05)


func _escape_card(parent: Control, action: String) -> Control:
	var leg_rev: Dictionary = esc.revealed.get(esc.stop, {})
	var here: Dictionary = esc.path[-1]
	var done := false
	match action:
		"message", "package":
			done = leg_rev.has(action)
		"clean":
			done = here["clean"]
		"decoy":
			done = here["decoy"]
	var go := action in EscapeState.GO_ACTIONS
	var accent: Color = Style.SKY if go else Style.ROSE
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	p.add_theme_stylebox_override("panel", Style.box(Style.SURFACE, 18, 14, accent if done else Color.TRANSPARENT, 2 if done else 0))
	parent.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	var badge := _icon_badge(ESC_ICON[action], accent, 42)
	badge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.add_child(badge)
	_title(v, loc.s("esc_" + action), 18)
	_label(v, loc.s("q_go" if go else "q_slow"), 11, accent, "ui_bold")
	if done:
		var holder: Control = v
		var l := _label(holder, _escape_text(action, leg_rev), 13, Style.INK, "mono")
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if action == "package" and not here["clean"] and esc.on_route():
			_wrap(_label(v, loc.s("esc_package_trace", {"h": EscapeState.PACKAGE_TRACE}), 12, Style.ROSE, "ui_bold"))
		return p
	var desc: String = loc.s("esc_desc_" + action)
	if action == "decoy":
		desc += " " + loc.s("esc_decoys_left", {"n": esc.decoys_left})
	_label(v, desc, 13, Style.INK2)
	_spacer(v)
	var b := _button(v, loc.s("esc_do", {"h": EscapeState.COST[action]}), _escape_act.bind(action), "secondary", not esc.can_act(action))
	b.name = "Act_" + action
	Style.primary(b, accent)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return p


func _escape_text(action: String, leg_rev: Dictionary) -> String:
	match action:
		"message":
			return "«" + loc.t(leg_rev[action]["text"]) + "»"
		"package":
			return "\n".join((leg_rev["package"]["items"] as Array).map(func(it): return "• " + ev_line(it)))
		"clean":
			return loc.s("esc_clean_done", {"h": EscapeState.CLEAN_BONUS})
		"decoy":
			return loc.s("esc_decoy_done", {"h": EscapeState.DECOY_BONUS})
	return ""


func _escape_act(action: String) -> void:
	if busy or not esc.can_act(action):
		return
	busy = true
	if action == "package":
		var items: Array = esc.leg_info[esc.stop]["package"]["items"]
		var pk := _package_view(items)
		_show_overlay(pk)
		await pk.get_meta("done_signal").pressed
		_close_overlay()
		esc.act(action)
		_tip("package")
		busy = false
		show_escape_city()
		return
	var preview: Dictionary = {}
	if action == "message":
		preview = {action: esc.leg_info[esc.stop][action]}
	var rv := ClueReveal.new()
	_show_overlay(rv)
	var go: bool = action in EscapeState.GO_ACTIONS
	var texts := {
		"title": loc.s("esc_" + action), "subtitle": loc.s("q_go" if go else "q_slow"),
		"icon": ESC_ICON[action], "color": Style.SKY if go else Style.ROSE,
		"body": _escape_text(action, preview) if not preview.is_empty() else _escape_text(action, {}),
		"continue": loc.s("reveal_continue"), "who": loc.s("boss_who"),
	}
	rv.setup("message" if action == "message" else "note", texts)
	await rv.done
	_close_overlay()
	esc.act(action)
	busy = false
	show_escape_city()


## The gang's package (ADR-0020): the evidence about the next safe house, drawn.
func _package_view(items: Array) -> PanelContainer:
	var p := PanelContainer.new()
	p.name = "PackageView"
	var w: float = minf(680.0, _vp().x - 16.0)
	p.custom_minimum_size = Vector2(w, 0)
	p.add_theme_stylebox_override("panel", Style.box(Style.SURFACE, 22, 14 if compact else 22))
	var v := _vbox(p, 10)
	var h := _hbox(v, 10)
	h.add_child(_icon_badge("room", Style.SKY, 40))
	var hv := _vbox(h, 0)
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title(hv, loc.s("esc_package"), 24)
	_label(hv, loc.s("q_go"), 12, Style.SKY, "ui_bold")
	_wrap(_label(v, loc.s("esc_package_hint"), 14, Style.INK2))
	var g := GridContainer.new()
	g.columns = 2 if compact else 3
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 10)
	v.add_child(g)
	for it in items:
		var cell := _vbox(g, 3)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var evv := EvidenceView.new()
		evv.custom_minimum_size = Vector2(0, 84 if compact else 104)
		cell.add_child(evv)
		evv.setup(it, ev_texts(it))
		_wrap(_label(cell, ev_line(it), 12, Style.INK2, "ui_bold"))
	_wrap(_label(v, loc.s("esc_package_trace", {"h": EscapeState.PACKAGE_TRACE}), 13, Style.ROSE, "ui_bold"))
	var ok: Button = _named(_button(v, loc.s("reveal_continue"), func(): pass, "primary"), "PackageOk")
	p.set_meta("done_signal", ok)
	return p


func show_escape_travel() -> void:
	screen = "esc_travel"
	_chrome(loc.s("flee"), true, compact)
	var flights: Array = esc.board()
	if board_pick != "" and not flights.any(func(f): return f["city"] == board_pick):
		board_pick = ""
	var ev_col: VBoxContainer
	var board_col: VBoxContainer
	var alm_col: VBoxContainer
	var foot: BoxContainer
	if compact:
		var col := _vbox(page, 10)
		board_col = _card(col, 12)
		ev_col = _card(col, 12)
		alm_col = _card(col, 12)
		foot = _hbox(col, 8)
	else:
		var outer := _vbox(page, 10)
		outer.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var row := _hbox(outer, 12)
		row.size_flags_vertical = Control.SIZE_EXPAND_FILL
		ev_col = _card(row, 14)
		(ev_col.get_parent() as Control).custom_minimum_size.x = 330
		board_col = _card(row, 14)
		(board_col.get_parent() as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		alm_col = _card(row, 14)
		(alm_col.get_parent() as Control).custom_minimum_size.x = 330
		var fc := _card(outer, 10)
		foot = _hbox(fc, 10)
	board_col.name = "Departures"
	ev_col.name = "FoundHere"
	alm_col.name = "Almanac"
	var dh := _hbox(board_col, 8)
	dh.add_child(_icon("plane", Style.NAVY, 26))
	var bt := _wrap(_title(dh, loc.s("board_title", {"city": _city(esc.current)}), 20 if compact else 22))
	bt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_wrap(_label(board_col, loc.s("esc_board_help"), 13, Style.INK2))
	var rows := _vbox(board_col, 6)
	rows.name = "BoardRows"
	for f in flights:
		rows.add_child(_flight_row(f, show_escape_travel))
	# What the gang told you
	_label(ev_col, loc.s("esc_from_gang").to_upper(), 11, Style.NAVY, "ui_bold")
	var leg_rev: Dictionary = esc.revealed.get(esc.stop, {})
	if leg_rev.is_empty():
		_wrap(_label(ev_col, loc.s("esc_nothing_yet"), 13, Style.MUTED))
	if leg_rev.has("message"):
		_wrap(_label(ev_col, "«" + loc.t(leg_rev["message"]["text"]) + "»", 12 if not compact else 13, Style.INK, "mono"))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	ev_col.add_child(grid)
	for it in esc.package_items():
		var cell := _vbox(grid, 2)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var evv := EvidenceView.new()
		evv.custom_minimum_size = Vector2(0, 70 if compact else 78)
		cell.add_child(evv)
		evv.setup(it, ev_texts(it))
		_wrap(_label(cell, ev_line(it), 11, Style.INK2, "ui_bold"))
	_build_almanac(alm_col, flights)
	var fly_text: String = loc.s("board_pick_one")
	for f in flights:
		if f["city"] == board_pick:
			fly_text = loc.s("esc_board_fly", {"city": _city(board_pick), "h": esc.flight_hours(board_pick)})
	if compact:
		_button(foot, loc.s("back"), show_escape_city)
		var fb := _shrinkable(_button(foot, fly_text, _on_escape_fly, "dark", board_pick == "", "globe"))
		fb.name = "FlyButton"
	else:
		_button(foot, loc.s("back"), show_escape_city).custom_minimum_size = Vector2(130, 0)
		_spacer(foot, false)
		var fb2 := _button(foot, fly_text, _on_escape_fly, "dark", board_pick == "", "globe")
		fb2.name = "FlyButton"
		fb2.custom_minimum_size = Vector2(320, 0)


func _on_escape_fly() -> void:
	if board_pick == "" or flying or board_pick == esc.current:
		return
	flying = true
	coach.hide_step()
	var from: Dictionary = data.cities[esc.current]
	esc_flight = esc.travel_to_city(board_pick)
	board_pick = ""
	board_struck = {}
	esc_pin = Vector2.INF
	await _animate_flight(from, data.cities[esc.current])
	if esc.status != "caught":
		await _cutscene("plane" if esc_flight.get("hit", false) else "car", loc.s("cut_esc_flee" if esc_flight.get("hit", false) else "cut_esc_wrong", {"city": _city(esc.current)}), esc.current)
	if esc.status == "playing" and esc.has_checkpoint():
		var mg := Minigame.new()
		_show_overlay(mg)
		mg.setup("checkpoint", {
			"title": loc.s("checkpoint_title"), "hint": loc.s("checkpoint_hint", {"city": _city(esc.current)}),
			"action": loc.s("checkpoint_action"), "status": loc.s("checkpoint_status"),
			"win": loc.s("checkpoint_win"), "lose": loc.s("checkpoint_lose", {"h": EscapeState.CHECKPOINT_DELAY}),
		})
		var ok: bool = await mg.finished
		_close_overlay()
		esc.resolve_checkpoint(ok)
	flying = false
	_after_escape_move()


func _after_escape_move() -> void:
	match esc.status:
		"playing": show_escape_city()
		"chase": show_escape_chase()
		_:
			if not busy:
				busy = true
				if esc.status == "escaped":
					await _cutscene("safehouse", loc.s("cut_safehouse", {"city": _city(esc.current)}), esc.current)
				else:
					await _cutscene("arrest", loc.s("cut_esc_arrest", {"city": _city(esc.current)}), esc.current)
				busy = false
			show_escape_results()


func show_escape_chase() -> void:
	screen = "esc_chase"
	_chrome(loc.s("esc_chase_title"), false, false)
	var parts := _chase_layout()
	var cw: VBoxContainer = parts[0]
	var side: VBoxContainer = parts[1]
	var kind := _arrest_kind(esc.current, int(esc.def["number"]) + 1)
	var chase := _make_chase(kind, true)
	cw.add_child(chase)
	if kind == "canal":
		chase.set_canal_theme()
	chase.set_escape_mode()
	if not compact:
		_title(side, loc.s("esc_chase_title"), 28, Style.ROSE)
	_label(side, loc.s("esc_chase_text_" + kind, {"city": _city(esc.current), "h": int(floor(maxf(0.0, esc.lead())))}), 14 if compact else 16, Style.INK)
	_label(side, loc.s("esc_chase_help_" + kind), 13 if compact else 14, Style.INK2)
	var start_btn := _chase_buttons(parts[2], loc.s("esc_chase_start"), "dark", "money", Callable())
	start_btn.pressed.connect(func():
		start_btn.disabled = true
		coach.hide_step()
		chase.start())
	chase.finished.connect(func(ok: bool):
		chase_result = "esc_chase_won" if ok else "esc_chase_lost"
		esc.finish_chase(ok)
		await get_tree().create_timer(0.6).timeout
		_after_escape_move())


func show_escape_results() -> void:
	screen = "esc_results"
	_chrome(loc.s("results"), true)
	if not recorded:
		recorded = true
		var old_rank: String = loc.t(progress.rank())
		progress.record(esc.def["id"], esc.stars())
		progress.save_file()
		promoted = loc.t(progress.rank()) != old_rank
	var won: bool = esc.status == "escaped"
	var art := _icon_badge("money" if won else "cuffs", Style.GREEN if won else Style.ROSE, 120)
	var v := _result_card(won, loc.s("esc_stamp_won") if won else loc.s("esc_stamp_lost"),
		loc.s("esc_won_text" if won else "esc_lost_text", {"city": _city(esc.current)}),
		loc.s(chase_result) if chase_result != "" else "", esc.stars(), loc.s("esc_stars_rule", {"h": int(EscapeState.COMFORT_LEAD)}),
		loc.s("esc_summary", {"h": int(floor(maxf(0.0, esc.lead()))), "wrong": esc.wrong_flights, "hours": esc.now}), art,
		_pts(esc.path.filter(func(e): return e["on_route"]).map(func(e): return e["city"])),
		_pts(esc.path.filter(func(e): return not e["on_route"]).map(func(e): return e["city"])))
	var bh := _btn_row(v)
	_button(bh, loc.s("menu"), show_menu)
	_button(bh, loc.s("play_again"), _start_escape)
	var nxt = _escapes_by_number().get(int(esc.def["number"]) + 1)
	if won and nxt != null:
		var nb := _button(bh, loc.s("next_case", {"title": loc.t(nxt["title"])}), func():
			current_escape = nxt["id"]
			_start_escape(), "dark")
		if compact:
			bh.move_child(nb, 0)


# ======================================================================
# Guided tutorial (ADR-0014)
# ======================================================================
# The first case / first escape (and any replay from "How to play") is played with a
# guide: a bubble says what to do and a spotlight marks the exact button. Each step is
# computed from the game state, so it always matches what is on screen; "read this"
# steps wait for "Got it". It never blocks: the player can do anything at any time.

func _first_id(defs: Dictionary) -> String:
	for id in defs:
		if int(defs[id]["number"]) == 1:
			return id
	return ""


## Visible control with this name in the current screen (old screens are hidden).
func _find(n_name: String) -> Control:
	for n in find_children(n_name, "", true, false):
		if n is Control and not n.is_queued_for_deletion() and n.is_visible_in_tree():
			return n
	return null


func _coach_update() -> void:
	if coach == null or not is_instance_valid(coach):
		return
	if (overlay and overlay.visible) or flying or busy:
		coach.hide_step()
		return
	if tutorial == "":
		if _pending_tip != "" and screen != _tip_screen:
			# The player moved on without reading it: show it again next time instead.
			_pending_tip = ""
		if _pending_tip != "":
			# Point at what the tip is about, so the bubble sits beside it (not on it).
			var tip_target: Control = _find(TIP_TARGET.get(_pending_tip, "")) if TIP_TARGET.has(_pending_tip) else null
			coach.show_step("tip_" + _pending_tip, loc.s("tip_tag"), loc.s("tip_" + _pending_tip, {"x": CaseState.COLD_SURCHARGE}), tip_target, loc.s("tip_ok"), "")
		else:
			coach.hide_step()
		return
	var step := _tut_step()
	if step.is_empty():
		coach.hide_step()
		return
	var target: Control = _find(step.get("target", "")) if step.get("target", "") != "" else null
	var tag: String = loc.s("tut_tag_" + tutorial)
	coach.show_step(step["id"], tag, loc.s(step["key"], _tut_args(step.get("args", {}))), target,
		loc.s("tut_ok") if step.get("ok", false) else "", loc.s("tut_skip"))


func _on_coach_ok() -> void:
	var id: String = coach.step_id
	if id.begins_with("tip_"):
		progress.set_flag(id)
		progress.save_file()
		_pending_tip = ""
		coach.hide_step()
		return
	_tut_seen[id] = true
	if id in ["won", "esc_won"]:
		_end_tutorial()
		return
	if id in ["lost", "esc_lost"]:
		coach.hide_step()
		return
	_coach_update()


## What each first-time tip talks about (node names on the screen that asks for it).
const TIP_TARGET := {"gear": "GearPicker", "lead": "LeadStrip", "cold": "TrailMeter", "split": "SplitNote", "sea": "SeaLeg"}


## Queue a first-time explanation (shown once ever, never during the guided case).
func _tip(id: String) -> void:
	if tutorial != "" or progress.flag("tip_" + id) or _pending_tip != "":
		return
	_pending_tip = id
	_tip_screen = screen
	_coach_update.call_deferred()


## Finish (or skip) the guide; it won't start by itself again.
func _end_tutorial() -> void:
	if tutorial != "":
		progress.set_flag("tutorial_%s_done" % tutorial)
		progress.save_file()
	tutorial = ""
	if coach:
		coach.hide_step()


## Button labels the guide quotes, plus step-specific values.
func _tut_args(extra: Dictionary) -> Dictionary:
	var a := {
		"accept": loc.s("accept_case"), "travel": loc.s("travel"), "fly": loc.s("fly_here"), "board_word": loc.s("board_word"),
		"board": loc.s("board"), "arrest": loc.s("arrest"), "cross": loc.s("cross_out"),
		"start": loc.s("chase_start"), "start_esc": loc.s("start_escape"), "flee": loc.s("flee"),
		"esc_start": loc.s("esc_chase_start"), "wiretap": loc.s("spot_wiretap"), "money": loc.s("spot_money"),
		"message": loc.s("esc_message"), "package": loc.s("esc_package"), "clean": loc.s("esc_clean"), "decoy": loc.s("esc_decoy"),
	}
	a.merge(extra, true)
	return a


## A quoted clue/fact without its final full stop (the guide's sentence adds its own).
func _unstop(t: String) -> String:
	t = t.strip_edges()
	while t.ends_with(".") or t.ends_with("…"):
		t = t.left(t.length() - 1)
	return t


func _city_args(city_id: String) -> Dictionary:
	return {"city": _city(city_id), "country": loc.t(data.cities[city_id]["country"])}


func _tut_step() -> Dictionary:
	if tutorial == "detective" and state != null:
		return _tut_detective()
	if tutorial == "fugitive" and esc != null:
		return _tut_fugitive()
	return {}


## Travel screen (both modes): point at the right chip on the first trip, then at Fly.
func _tut_travel_step(prefix: String, answer: String, guided: bool, has_chips: bool) -> Dictionary:
	var p: Vector2 = esc_pin if prefix == "esc_" else pin
	var args := _city_args(answer)
	if p != Vector2.INF and _city_at(p) != "":
		return {"id": prefix + "fly", "key": "tut_fly", "target": "FlyButton"}
	if not guided:
		return {"id": prefix + "pick_self", "key": "tut_%spick_self" % prefix}
	if not has_chips:
		return {"id": prefix + "pick_globe", "key": "tut_pick_globe", "args": args}
	if _find("City_" + answer) != null:
		return {"id": prefix + "pick_city", "key": "tut_pick_city", "target": "City_" + answer, "args": args}
	return {"id": prefix + "pick", "key": "tut_%spick" % prefix, "target": "Chip_" + data.cities[answer]["country_code"], "args": args}


func _tut_detective() -> Dictionary:
	var st = state
	match screen:
		"briefing":
			return {"id": "brief", "key": "tut_brief", "target": "AcceptButton"}
		"city":
			return _tut_city()
		"travel":
			if not st.on_trail():
				return {"id": "miss_travel", "key": "tut_miss_travel", "target": "Pick_" + st.route()[st.stop], "args": _city_args(st.route()[st.stop])}
			var answer: String = st.route()[st.stop + 1]
			if board_pick != "":
				return {"id": "board_fly", "key": "tut_board_fly", "target": "FlyButton"}
			if st.stop == 0:
				return {"id": "board_pick", "key": "tut_board_pick", "target": "Pick_" + answer, "args": _city_args(answer)}
			return {"id": "pick_self", "key": "tut_board_pick_self"}
		"board":
			return _tut_board()
		"chase":
			var b := _find("StartChase") as Button
			if b and not b.disabled:
				return {"id": "chase", "key": "tut_chase", "target": "StartChase"}
		"results":
			if st.status == "won":
				return {"id": "won", "key": "tut_won", "ok": true}
			return {"id": "lost", "key": "tut_lost", "ok": true}
	return {}


func _tut_city() -> Dictionary:
	var st = state
	if st.is_final():
		if not _tut_seen.has("final"):
			return {"id": "final", "key": "tut_final", "ok": true}
		if st.warrant != "":
			return {"id": "arrest", "key": "tut_arrest", "target": "ArrestButton"}
		var next_spot := ""
		for spot in CaseState.SPOTS:
			if not st.visited.has(spot):
				next_spot = spot
				break
		if _consistent_suspects().size() > 1 and next_spot != "":
			return {"id": "final_inv_" + next_spot, "key": "tut_final_investigate", "target": "Investigate_" + next_spot,
				"args": {"spot": _spot_label(next_spot)}}
		return {"id": "final_board", "key": "tut_final_board", "target": "BoardButton"}
	if not st.on_trail():
		return {"id": "miss", "key": "tut_miss", "target": "TravelButton", "args": _city_args(st.route()[st.stop])}
	if st.stop == 1 and not _tut_seen.has("repeat"):
		return {"id": "repeat", "key": "tut_repeat", "ok": true, "args": _city_args(st.current)}
	var answer: String = st.route()[st.stop + 1]
	var where_done := ""
	for sp in ["wiretap", "contact", "cctv"]:
		if st.visited.has(sp):
			where_done = sp
	if where_done == "":
		var best := "wiretap"
		var args := _city_args(st.current)
		args["place"] = _place_name(best)
		if st.stop == 0:
			return {"id": "investigate", "key": "tut_investigate", "target": "Investigate_" + best, "args": args}
		return {"id": "investigate_%d" % st.stop, "key": "tut_investigate_again", "target": "Investigate_" + best, "args": args}
	if st.stop == 0 and not _tut_seen.has("clue"):
		var clue: Dictionary = st.visited[where_done] if (where_done != "wiretap" or st.pad_read) else {}
		var cargs := _city_args(answer)
		if not st.found_items().is_empty():
			cargs["what"] = ev_line(st.found_items()[0])
			return {"id": "clue", "key": "tut_clue_room", "ok": true, "args": cargs}
		if clue.get("kind") == "dest":
			cargs["clue"] = _unstop(loc.t(clue["text"]))
			return {"id": "clue", "key": "tut_clue", "ok": true, "args": cargs}
		return {"id": "clue", "key": "tut_clue_generic", "ok": true, "args": cargs}
	if not st.visited.has("money"):
		var margs := {"place": loc.s("place_money")}
		if st.stop == 0:
			return {"id": "money", "key": "tut_money", "target": "Investigate_money", "args": margs}
		return {"id": "money_%d" % st.stop, "key": "tut_money_again", "target": "Investigate_money", "args": margs}
	if st.stop == 0 and not _tut_seen.has("money_done"):
		var m: Dictionary = st.visited["money"]
		var trait_text: String = _unstop(loc.t(m["text"])) if m.get("kind") == "trait" else loc.s("tut_trait_unknown")
		return {"id": "money_done", "key": "tut_money_done", "ok": true, "args": {"trait": trait_text}}
	return {"id": "travel_%d" % st.stop, "key": "tut_travel", "target": "TravelButton"}


## The clearest truthful where-source in this city (the guide starts there).
func _clearest_spot() -> String:
	var best := "wiretap"
	var best_tier := 99
	for sp in ["wiretap", "contact"]:
		var c: Dictionary = state.peek(sp)
		if c.get("kind") == "dest" and not c.get("fake", false) and int(c.get("tier", 9)) < best_tier:
			best = sp
			best_tier = int(c["tier"])
	return best


## Gang members not crossed out that match everything known so far.
func _consistent_suspects() -> Array:
	return _gang_ids().filter(func(sid):
		for tid in known_traits:
			if data.suspects[sid]["traits"][tid] != known_traits[tid]:
				return false
		return true)


func _mismatch(sid: String) -> bool:
	for tid in known_traits:
		if data.suspects[sid]["traits"][tid] != known_traits[tid]:
			return true
	return false


func _tut_board() -> Dictionary:
	var st = state
	if st.warrant != "":
		return {"id": "board_back", "key": "tut_board_back", "target": "BackButton"}
	var ids := _gang_ids()
	for sid in ids:   # crossed out by mistake (matches everything known)?
		if crossed.get(sid, false) and not _mismatch(sid) and not known_traits.is_empty():
			return {"id": "restore_" + sid, "key": "tut_board_restore", "target": "Cross_" + sid, "args": {"name": data.suspects[sid]["name"]}}
	var remaining := ids.filter(func(i): return not crossed.get(i, false))
	if remaining.size() == 1:
		return {"id": "warrant", "key": "tut_board_warrant", "target": "WarrantButton"}
	for sid in remaining:
		if _mismatch(sid):
			var first := remaining.size() == ids.size()   # nobody crossed yet: explain the board
			return {"id": "cross_" + sid, "key": "tut_board_cross" if first else "tut_board_cross_next", "target": "Cross_" + sid, "args": {"name": data.suspects[sid]["name"]}}
	if st.visited.size() < CaseState.SPOTS.size():
		return {"id": "board_more", "key": "tut_board_more", "target": "BackButton"}
	return {"id": "board_guess", "key": "tut_board_guess", "args": {"n": remaining.size()}}


func _tut_fugitive() -> Dictionary:
	var e = esc
	match screen:
		"esc_briefing":
			return {"id": "esc_brief", "key": "tut_esc_brief", "target": "StartEscape"}
		"esc_city":
			var rev: Dictionary = e.revealed.get(e.stop, {})
			if not e.on_route():
				return {"id": "esc_wrong", "key": "tut_esc_wrong", "target": "FleeButton"}
			if e.stop == 1 and not _tut_seen.has("esc_repeat"):
				return {"id": "esc_repeat", "key": "tut_esc_repeat", "ok": true}
			var answer: String = e.route()[e.stop + 1]
			if not rev.has("message"):
				if e.stop == 0:
					return {"id": "esc_message", "key": "tut_esc_message", "target": "Act_message"}
				return {"id": "esc_message_%d" % e.stop, "key": "tut_esc_message_again", "target": "Act_message"}
			if e.stop == 0 and not _tut_seen.has("esc_clue"):
				var args := _city_args(answer)
				args["clue"] = _unstop(loc.t(rev["message"]["text"]))
				return {"id": "esc_clue", "key": "tut_esc_clue", "ok": true, "args": args}
			if e.stop == 0 and not rev.has("package"):
				return {"id": "esc_package", "key": "tut_esc_package", "target": "Act_package"}
			if e.stop == 0 and not _tut_seen.has("esc_time"):
				return {"id": "esc_time", "key": "tut_esc_time", "ok": true}
			return {"id": "esc_flee_%d" % e.stop, "key": "tut_esc_flee", "target": "FleeButton"}
		"esc_travel":
			if not e.on_route():
				return {"id": "esc_wrong_travel", "key": "tut_esc_pick_self"}
			var answer2: String = e.route()[e.stop + 1]
			if board_pick != "":
				return {"id": "esc_board_fly", "key": "tut_esc_board_fly", "target": "FlyButton"}
			if e.stop == 0:
				return {"id": "esc_board_pick", "key": "tut_esc_board_pick", "target": "Pick_" + answer2, "args": _city_args(answer2)}
			return {"id": "esc_pick_self", "key": "tut_esc_pick_self"}
		"esc_chase":
			var b := _find("StartChase") as Button
			if b and not b.disabled:
				return {"id": "esc_chase", "key": "tut_esc_chase", "target": "StartChase"}
		"esc_results":
			if e.status == "escaped":
				return {"id": "esc_won", "key": "tut_esc_won", "ok": true}
			return {"id": "esc_lost", "key": "tut_esc_lost", "ok": true}
	return {}
