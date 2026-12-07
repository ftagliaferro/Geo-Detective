## Simplified national flags drawn in code (ADR-0017): a clue card of the pursuit.
## Coordinates are 0..1 across the flag's width (x) and height (y); radii are relative to
## the height. Simplified on purpose (no coats of arms), but recognisable.
extends Control

const FLAGS := {
	"ARE": [["h", ["00732f", "ffffff", "000000"]], ["rect", 0, 0, 0.25, 1, "ff0000"]],
	"ARG": [["h", ["74acdf", "ffffff", "74acdf"]], ["circle", 0.5, 0.5, 0.11, "f6b40e"]],
	"AUS": [["rect", 0, 0, 1, 1, "012169"], ["ujack", 0, 0, 0.5, 0.5], ["star", 0.25, 0.76, 0.12, "ffffff", 7],
		["star", 0.75, 0.22, 0.055, "ffffff", 7], ["star", 0.64, 0.5, 0.055, "ffffff", 7], ["star", 0.86, 0.44, 0.055, "ffffff", 7], ["star", 0.75, 0.8, 0.055, "ffffff", 7]],
	"AUT": [["h", ["ed2939", "ffffff", "ed2939"]]],
	"BRA": [["rect", 0, 0, 1, 1, "009c3b"], ["poly", [[0.5, 0.08], [0.92, 0.5], [0.5, 0.92], [0.08, 0.5]], "ffdf00"], ["circle", 0.5, 0.5, 0.22, "002776"],
		["band", 0.36, 0.46, 0.64, 0.55, 0.035, "ffffff"]],
	"CAN": [["v", ["ff0000", "ffffff", "ff0000"], [1, 2, 1]], ["star", 0.5, 0.5, 0.26, "ff0000", 11, 0.55]],
	"CHL": [["h", ["ffffff", "d52b1e"]], ["rect", 0, 0, 0.333, 0.5, "0039a6"], ["star", 0.1667, 0.25, 0.12, "ffffff", 5]],
	"CHN": [["rect", 0, 0, 1, 1, "de2910"], ["star", 0.167, 0.25, 0.15, "ffde00", 5], ["star", 0.333, 0.1, 0.05, "ffde00", 5],
		["star", 0.4, 0.2, 0.05, "ffde00", 5], ["star", 0.4, 0.35, 0.05, "ffde00", 5], ["star", 0.333, 0.45, 0.05, "ffde00", 5]],
	"COL": [["h", ["fcd116", "003893", "ce1126"], [2, 1, 1]]],
	"CUB": [["h", ["002a8f", "ffffff", "002a8f", "ffffff", "002a8f"]], ["poly", [[0, 0], [0.43, 0.5], [0, 1]], "cf142b"], ["star", 0.14, 0.5, 0.12, "ffffff", 5]],
	"DEU": [["h", ["000000", "dd0000", "ffce00"]]],
	"EGY": [["h", ["ce1126", "ffffff", "000000"]], ["circle", 0.5, 0.5, 0.09, "c09300"]],
	"ESP": [["h", ["aa151b", "f1bf00", "aa151b"], [1, 2, 1]], ["rect", 0.24, 0.36, 0.09, 0.28, "aa151b"]],
	"FRA": [["v", ["0055a4", "ffffff", "ef4135"]]],
	"GBR": [["ujack", 0, 0, 1, 1]],
	"GRC": [["h", ["0d5eaf", "ffffff", "0d5eaf", "ffffff", "0d5eaf", "ffffff", "0d5eaf", "ffffff", "0d5eaf"]], ["rect", 0, 0, 0.37, 0.555, "0d5eaf"],
		["rect", 0.148, 0, 0.074, 0.555, "ffffff"], ["rect", 0, 0.222, 0.37, 0.111, "ffffff"]],
	"HUN": [["h", ["ce2939", "ffffff", "477050"]]],
	"IND": [["h", ["ff9933", "ffffff", "138808"]], ["ring", 0.5, 0.5, 0.11, 0.025, "000080"]],
	"ISL": [["rect", 0, 0, 1, 1, "02529c"], ["cross", 0.36, 0.22, "ffffff"], ["cross", 0.36, 0.11, "dc1e35"]],
	"ITA": [["v", ["009246", "ffffff", "ce2b37"]]],
	"JPN": [["rect", 0, 0, 1, 1, "ffffff"], ["circle", 0.5, 0.5, 0.3, "bc002d"]],
	"KEN": [["h", ["000000", "ffffff", "bb0000", "ffffff", "006600"], [6, 1, 6, 1, 6]], ["ellipse", 0.5, 0.5, 0.075, 0.4, "bb0000"], ["ellipse", 0.5, 0.5, 0.03, 0.16, "000000"]],
	"KOR": [["rect", 0, 0, 1, 1, "ffffff"], ["taegeuk", 0.5, 0.5, 0.25], ["rect", 0.12, 0.12, 0.1, 0.16, "000000"], ["rect", 0.78, 0.12, 0.1, 0.16, "000000"],
		["rect", 0.12, 0.72, 0.1, 0.16, "000000"], ["rect", 0.78, 0.72, 0.1, 0.16, "000000"]],
	"MAR": [["rect", 0, 0, 1, 1, "c1272d"], ["star_line", 0.5, 0.5, 0.25, "006233"]],
	"MEX": [["v", ["006847", "ffffff", "ce1126"]], ["circle", 0.5, 0.5, 0.12, "8c6239"], ["circle", 0.5, 0.5, 0.07, "2e7d32"]],
	"NGA": [["v", ["008751", "ffffff", "008751"]]],
	"NLD": [["h", ["ae1c28", "ffffff", "21468b"]]],
	"NZL": [["rect", 0, 0, 1, 1, "012169"], ["ujack", 0, 0, 0.5, 0.5], ["star", 0.75, 0.22, 0.075, "ffffff", 5], ["star", 0.75, 0.22, 0.05, "c8102e", 5],
		["star", 0.65, 0.48, 0.075, "ffffff", 5], ["star", 0.65, 0.48, 0.05, "c8102e", 5], ["star", 0.86, 0.42, 0.075, "ffffff", 5], ["star", 0.86, 0.42, 0.05, "c8102e", 5],
		["star", 0.75, 0.8, 0.075, "ffffff", 5], ["star", 0.75, 0.8, 0.05, "c8102e", 5]],
	"PER": [["v", ["d91023", "ffffff", "d91023"]]],
	"PRT": [["v", ["006600", "ff0000"], [2, 3]], ["circle", 0.4, 0.5, 0.2, "ffe900"], ["circle", 0.4, 0.5, 0.13, "ff0000"], ["circle", 0.4, 0.5, 0.08, "ffffff"]],
	"RUS": [["h", ["ffffff", "0039a6", "d52b1e"]]],
	"SGP": [["h", ["ef3340", "ffffff"]], ["crescent", 0.17, 0.25, 0.15, "ffffff", "ef3340"], ["star", 0.3, 0.14, 0.035, "ffffff", 5],
		["star", 0.36, 0.26, 0.035, "ffffff", 5], ["star", 0.24, 0.26, 0.035, "ffffff", 5], ["star", 0.33, 0.38, 0.035, "ffffff", 5], ["star", 0.27, 0.38, 0.035, "ffffff", 5]],
	"SWE": [["rect", 0, 0, 1, 1, "006aa7"], ["cross", 0.36, 0.2, "fecc00"]],
	"THA": [["h", ["a51931", "f4f5f8", "2d2a4a", "f4f5f8", "a51931"], [1, 1, 2, 1, 1]]],
	"TUR": [["rect", 0, 0, 1, 1, "e30a17"], ["crescent", 0.36, 0.5, 0.25, "ffffff", "e30a17"], ["star", 0.53, 0.5, 0.1, "ffffff", 5]],
	"USA": [["h", ["b22234", "ffffff", "b22234", "ffffff", "b22234", "ffffff", "b22234", "ffffff", "b22234", "ffffff", "b22234", "ffffff", "b22234"]],
		["rect", 0, 0, 0.4, 0.538, "3c3b6e"], ["dots", 0.025, 0.04, 0.375, 0.5, 6, 5, "ffffff"]],
	"ZAF": [["h", ["e03c31", "002395"]], ["poly", [[0, 0], [0.42, 0.36], [1, 0.36], [1, 0.64], [0.42, 0.64], [0, 1]], "ffffff"],
		["poly", [[0, 0.1], [0.38, 0.42], [1, 0.42], [1, 0.58], [0.38, 0.58], [0, 0.9]], "007749"],
		["poly", [[0, 0.16], [0.33, 0.5], [0, 0.84]], "ffb612"], ["poly", [[0, 0.24], [0.26, 0.5], [0, 0.76]], "000000"]],
}

var cc := ""


func setup(p_cc: String) -> void:
	cc = p_cc
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	queue_redraw()


static func has_flag(code: String) -> bool:
	return FLAGS.has(code)


func _draw() -> void:
	if not FLAGS.has(cc):
		return
	# Largest 3:2 rectangle that fits, centred.
	var w := minf(size.x, size.y * 1.5)
	var h := w / 1.5
	var r := Rect2((size - Vector2(w, h)) / 2.0, Vector2(w, h))
	draw_rect(r.grow(1.0), Color(0, 0, 0, 0.18))
	for op in FLAGS[cc]:
		_op(op, r)
	draw_rect(r, Color(0, 0, 0, 0.25), false, 1.0)


func _p(r: Rect2, x: float, y: float) -> Vector2:
	return r.position + Vector2(x * r.size.x, y * r.size.y)


func _op(op: Array, r: Rect2) -> void:
	var kind: String = op[0]
	match kind:
		"h", "v":
			var cols: Array = op[1]
			var weights: Array = op[2] if op.size() > 2 else cols.map(func(_c): return 1)
			var total := 0.0
			for wt in weights:
				total += float(wt)
			var acc := 0.0
			for i in range(cols.size()):
				var a := acc / total
				acc += float(weights[i])
				var b := acc / total
				var rr := Rect2(_p(r, 0, a), Vector2(r.size.x, (b - a) * r.size.y)) if kind == "h" else Rect2(_p(r, a, 0), Vector2((b - a) * r.size.x, r.size.y))
				draw_rect(rr, Color(cols[i]))
		"rect":
			draw_rect(Rect2(_p(r, op[1], op[2]), Vector2(op[3] * r.size.x, op[4] * r.size.y)), Color(op[5]))
		"circle":
			draw_circle(_p(r, op[1], op[2]), op[3] * r.size.y, Color(op[4]))
		"ring":
			draw_arc(_p(r, op[1], op[2]), op[3] * r.size.y, 0, TAU, 32, Color(op[5]), maxf(1.5, op[4] * r.size.y))
		"ellipse":
			draw_set_transform(_p(r, op[1], op[2]), 0, Vector2(op[3] / op[4], 1.0))
			draw_circle(Vector2.ZERO, op[4] * r.size.y, Color(op[5]))
			draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
		"star":
			var points: int = op[5]
			var inner: float = op[6] if op.size() > 6 else 0.42
			draw_colored_polygon(_star(_p(r, op[1], op[2]), op[3] * r.size.y, points, inner), Color(op[4]))
		"star_line":
			var pts := _star(_p(r, op[1], op[2]), op[3] * r.size.y, 5, 0.38)
			var c := _p(r, op[1], op[2])
			var rad: float = op[3] * r.size.y
			var outer := PackedVector2Array()
			for i in range(5):
				var ang := -PI / 2 + i * TAU / 5
				outer.append(c + Vector2(cos(ang), sin(ang)) * rad)
			for i in range(5):
				draw_line(outer[i], outer[(i + 2) % 5], Color(op[4]), maxf(1.5, r.size.y * 0.035))
		"poly":
			var poly := PackedVector2Array()
			for pt in op[1]:
				poly.append(_p(r, pt[0], pt[1]))
			draw_colored_polygon(poly, Color(op[2]))
		"band":
			draw_line(_p(r, op[1], op[2]), _p(r, op[3], op[4]), Color(op[6]), maxf(1.0, op[5] * r.size.y))
		"cross":
			var t: float = op[2] * r.size.y
			var x: float = r.position.x + op[1] * r.size.x
			draw_rect(Rect2(x - t / 2.0, r.position.y, t, r.size.y), Color(op[3]))
			draw_rect(Rect2(r.position.x, r.position.y + r.size.y / 2.0 - t / 2.0, r.size.x, t), Color(op[3]))
		"crescent":
			var c2 := _p(r, op[1], op[2])
			var rad2: float = op[3] * r.size.y
			draw_circle(c2, rad2, Color(op[4]))
			draw_circle(c2 + Vector2(rad2 * 0.28, 0), rad2 * 0.82, Color(op[5]))
		"taegeuk":
			var c3 := _p(r, op[1], op[2])
			var rad3: float = op[3] * r.size.y
			draw_circle(c3, rad3, Color("0047a0"))
			var top := PackedVector2Array()
			for i in range(33):
				var ang := PI + i * PI / 32
				top.append(c3 + Vector2(cos(ang), sin(ang)) * rad3)
			draw_colored_polygon(top, Color("cd2e3a"))
			draw_circle(c3 + Vector2(-rad3 / 2.0, 0), rad3 / 2.0, Color("cd2e3a"))
			draw_circle(c3 + Vector2(rad3 / 2.0, 0), rad3 / 2.0, Color("0047a0"))
		"dots":
			var area := Rect2(_p(r, op[1], op[2]), Vector2(op[3] * r.size.x, op[4] * r.size.y))
			var cols_n: int = op[5]
			var rows_n: int = op[6]
			for yy in range(rows_n):
				for xx in range(cols_n):
					var pos := area.position + Vector2((xx + 0.5) * area.size.x / cols_n, (yy + 0.5) * area.size.y / rows_n)
					draw_circle(pos, maxf(0.8, r.size.y * 0.018), Color(op[7]))
		"ujack":
			var ur := Rect2(_p(r, op[1], op[2]), Vector2(op[3] * r.size.x, op[4] * r.size.y))
			draw_rect(ur, Color("012169"))
			var hh := ur.size.y
			var bl := Vector2(ur.position.x, ur.end.y)
			var tr := Vector2(ur.end.x, ur.position.y)
			_band(ur, ur.position, ur.end, hh * 0.2, Color.WHITE)
			_band(ur, bl, tr, hh * 0.2, Color.WHITE)
			_band(ur, ur.position, ur.end, hh * 0.07, Color("c8102e"))
			_band(ur, bl, tr, hh * 0.07, Color("c8102e"))
			var cx := ur.position.x + ur.size.x / 2.0
			var cy := ur.position.y + ur.size.y / 2.0
			draw_rect(Rect2(cx - hh * 0.17, ur.position.y, hh * 0.34, hh), Color.WHITE)
			draw_rect(Rect2(ur.position.x, cy - hh * 0.17, ur.size.x, hh * 0.34), Color.WHITE)
			draw_rect(Rect2(cx - hh * 0.1, ur.position.y, hh * 0.2, hh), Color("c8102e"))
			draw_rect(Rect2(ur.position.x, cy - hh * 0.1, ur.size.x, hh * 0.2), Color("c8102e"))


## A straight band from a to b, clipped to `clip` (so the diagonals stay inside the flag).
func _band(clip: Rect2, a: Vector2, b: Vector2, width: float, col: Color) -> void:
	var n := (b - a).normalized().orthogonal() * width / 2.0
	var dir := (b - a).normalized() * width
	var band := PackedVector2Array([a - dir + n, b + dir + n, b + dir - n, a - dir - n])
	var box := PackedVector2Array([clip.position, Vector2(clip.end.x, clip.position.y), clip.end, Vector2(clip.position.x, clip.end.y)])
	for poly in Geometry2D.intersect_polygons(band, box):
		draw_colored_polygon(poly, col)


func _star(c: Vector2, rad: float, points: int, inner: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(points * 2):
		var ang := -PI / 2 + i * PI / points
		var rr := rad if i % 2 == 0 else rad * inner
		pts.append(c + Vector2(cos(ang), sin(ang)) * rr)
	return pts
