## A piece of physical evidence drawn as an object (ADR-0019): banknote, newspaper, travel
## guide, car-rental contract, shop receipt, flag sticker, torn boarding pass, notepad.
## Call setup() with the item and the texts it needs (from main: `evidence_texts`).
extends Control

const Style = preload("res://ui/style.gd")
const FlagView = preload("res://ui/flag_view.gd")

var item: Dictionary = {}
var t: Dictionary = {}          # display texts: headline, name, line1, line2, ...
var _flag: Control


func setup(p_item: Dictionary, p_texts: Dictionary) -> void:
	item = p_item
	t = p_texts
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = Vector2(220, 132)
	if item.get("kind", "") == "sticker" and FlagView.has_flag(str(item["value"])):
		_flag = FlagView.new()
		_flag.setup(str(item["value"]))
		_flag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_flag)
	resized.connect(_place_flag)
	_place_flag()
	queue_redraw()


func _place_flag() -> void:
	if _flag:
		var w := minf(size.x * 0.62, size.y * 1.1)
		_flag.size = Vector2(w, w * 0.62)
		_flag.position = (size - _flag.size) / 2.0
	queue_redraw()


func _font(kind := "ui_bold") -> Font:
	return Style.font(kind)


func _text(s: String, pos: Vector2, px: float, col: Color, width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT, kind := "ui_bold") -> void:
	var f := _font(kind)
	var fs := int(maxf(8.0, px))
	if width > 0:
		# Shrink to fit on one line.
		while fs > 8 and f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width:
			fs -= 1
	draw_string(f, pos, s, align, width, fs, col)


func _draw() -> void:
	var w := size.x
	var h := size.y
	var k := h / 132.0
	match item.get("kind", ""):
		"bill":
			var r := Rect2(4, 10 * k, w - 8, h - 20 * k)
			draw_rect(r, Color("cfe3c8"))
			draw_rect(r.grow(-6 * k), Color("b7d3ae"), false, 2.0)
			for i in range(7):
				var y := r.position.y + r.size.y * (0.15 + i * 0.11)
				draw_line(Vector2(r.position.x + 10, y), Vector2(r.end.x - 10, y + sin(i) * 4), Color(0.3, 0.5, 0.3, 0.12), 1.0)
			draw_circle(Vector2(r.end.x - r.size.y * 0.42, r.get_center().y), r.size.y * 0.3, Color("a9c99f"))
			var sym: String = str(t.get("symbol", ""))
			_text(sym + " " + str(item.get("amount", "")), Vector2(r.position.x + 14, r.position.y + r.size.y * 0.5), 30 * k, Color("2f5a2a"), r.size.x * 0.62)
			_text(str(t.get("name", "")).to_upper(), Vector2(r.position.x + 14, r.end.y - 12 * k), 12 * k, Color("2f5a2a"), r.size.x * 0.6)
			_text(sym, Vector2(r.end.x - r.size.y * 0.42, r.get_center().y + 10 * k), 26 * k, Color("2f5a2a"), -1, HORIZONTAL_ALIGNMENT_LEFT)
		"paper":
			var r2 := Rect2(6, 4, w - 12, h - 8)
			draw_rect(r2, Color("f4f0e6"))
			draw_rect(r2, Color("c9c2b0"), false, 1.0)
			_text(str(t.get("headline", "")), Vector2(r2.position.x + 10, r2.position.y + 30 * k), 24 * k, Color("1d1d1d"), r2.size.x - 20, HORIZONTAL_ALIGNMENT_LEFT, "script_bold")
			draw_line(Vector2(r2.position.x + 8, r2.position.y + 40 * k), Vector2(r2.end.x - 8, r2.position.y + 40 * k), Color("1d1d1d"), 2.0)
			var cols := 3
			var cw := (r2.size.x - 16) / cols
			for c in range(cols):
				for i in range(6):
					var yy := r2.position.y + (52 + i * 12) * k
					if yy > r2.end.y - 8:
						break
					var x0 := r2.position.x + 8 + c * cw
					draw_line(Vector2(x0, yy), Vector2(x0 + cw - 8 - (i % 3) * 6, yy), Color(0, 0, 0, 0.25), 3.0 * k)
		"guide":
			var r3 := Rect2(w * 0.18, 4, w * 0.64, h - 8)
			draw_rect(r3, Color("2d6aa3"))
			draw_rect(Rect2(r3.position, Vector2(10 * k, r3.size.y)), Color("1f4f7d"))
			draw_circle(r3.get_center() + Vector2(0, 8 * k), r3.size.y * 0.22, Color("8cc6ef"))
			draw_arc(r3.get_center() + Vector2(0, 8 * k), r3.size.y * 0.22, 0, TAU, 32, Color.WHITE, 1.5)
			_text(str(t.get("line1", "")).to_upper(), Vector2(r3.position.x + 14 * k, r3.position.y + 20 * k), 11 * k, Color.WHITE, r3.size.x - 20 * k)
			_text(str(t.get("line2", "")), Vector2(r3.position.x + 14 * k, r3.end.y - 10 * k), 16 * k, Color.WHITE, r3.size.x - 20 * k)
		"rental", "receipt":
			var r4 := Rect2(w * 0.14, 2, w * 0.72, h - 4)
			draw_rect(r4, Color("fbfbf7"))
			draw_rect(r4, Color("d5d5cc"), false, 1.0)
			_text(str(t.get("line1", "")).to_upper(), Vector2(r4.position.x + 10, r4.position.y + 18 * k), 11 * k, Color("4a4a4a"), r4.size.x - 20)
			var lines: Array = t.get("lines", [])
			for i in range(lines.size()):
				_text(str(lines[i]), Vector2(r4.position.x + 10, r4.position.y + (40 + i * 18) * k), 13 * k, Color("222222"), r4.size.x - 20, HORIZONTAL_ALIGNMENT_LEFT, "mono")
			if item["kind"] == "rental":
				_wheel(Vector2(r4.end.x - 26 * k, r4.end.y - 26 * k), 16 * k)
		"sticker":
			draw_circle(Vector2(w, h) / 2.0, minf(w, h) * 0.47, Color("ffffff"))
			draw_arc(Vector2(w, h) / 2.0, minf(w, h) * 0.47, 0, TAU, 48, Color("d9d9d9"), 2.0)
		"ticket":
			var r5 := Rect2(4, h * 0.14, w - 8, h * 0.72)
			var cut := r5.size.x * 0.5
			# Two torn halves with a ragged edge between them.
			draw_rect(Rect2(r5.position, Vector2(cut, r5.size.y)), Color("ffe7b8"))
			draw_rect(Rect2(r5.position + Vector2(cut + 6, 0), Vector2(r5.size.x - cut - 6, r5.size.y)), Color("ffe7b8"))
			var pts := PackedVector2Array()
			for i in range(9):
				pts.append(Vector2(r5.position.x + cut + (3 if i % 2 == 0 else -2), r5.position.y + r5.size.y * i / 8.0))
			draw_polyline(pts, Color("c9a15e"), 1.5)
			_text(str(t.get("line1", "")).to_upper(), Vector2(r5.position.x + 10, r5.position.y + 18 * k), 11 * k, Color("8a6420"), cut - 14)
			_text(str(item.get("value", "")), Vector2(r5.position.x + 10, r5.position.y + 50 * k), 26 * k, Color("3a2a10"), cut - 14, HORIZONTAL_ALIGNMENT_LEFT, "mono")
			_text(str(t.get("line2", "")), Vector2(r5.position.x + cut + 16, r5.position.y + 18 * k), 11 * k, Color("8a6420"), r5.size.x - cut - 24)
			_text(str(item.get("gate", "")), Vector2(r5.position.x + cut + 16, r5.position.y + 50 * k), 26 * k, Color("3a2a10"), r5.size.x - cut - 24, HORIZONTAL_ALIGNMENT_LEFT, "mono")
		"notepad":
			var r6 := Rect2(w * 0.15, 2, w * 0.7, h - 4)
			draw_rect(r6, Color("fff8c8"))
			for i in range(1, 7):
				var y6 := r6.position.y + r6.size.y * i / 7.0
				draw_line(Vector2(r6.position.x, y6), Vector2(r6.end.x, y6), Color(0.4, 0.5, 0.8, 0.25), 1.0)
	if item.get("local", false) and t.get("local_badge", "") != "":
		pass


func _wheel(c: Vector2, r: float) -> void:
	draw_arc(c, r, 0, TAU, 28, Color("333333"), 3.0)
	draw_circle(c, r * 0.25, Color("333333"))
	for a in [PI * 0.5, PI * 1.17, PI * 1.83]:
		draw_line(c, c + Vector2(cos(a), sin(a)) * r, Color("333333"), 2.0)
