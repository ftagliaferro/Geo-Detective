## UI smoke test: drives every screen, overlay, cutscene and mini-game of both modes
## headless; any script error fails CI.
## Run:  godot --headless --path game --script res://tests/smoke_ui.gd
extends SceneTree

var main
var frames := 0
var step := 0
var wait := 0


func _initialize() -> void:
	main = load("res://ui/main.tscn").instantiate()
	root.add_child(main)


func _overlay_child() -> Node:
	if main.overlay_center.get_child_count() == 0:
		return null
	return main.overlay_center.get_child(main.overlay_center.get_child_count() - 1)


func _finish_overlay() -> void:
	var n := _overlay_child()
	if n == null:
		return
	if n.has_method("debug_solve"):
		n.debug_solve()
		n.done.emit(true)
	elif n.has_signal("done"):
		n.done.emit(false)
	elif n.has_method("hit"):
		if n.kind == "sighting":
			for i in range(3):
				n.hit()
		else:
			n.debug_center_needle()
			n._try_pass()
	elif n.has_method("_finish"):
		n._finish()


func _process(_delta: float) -> bool:
	frames += 1
	if frames == 1:
		main.progress.path = "user://smoke_progress.json"
	if wait > 0:
		wait -= 1
		return false
	wait = 3
	step += 1
	match step:
		1: main.show_howto()
		2: main.show_cases()
		3: main.show_collection()
		4: main.start_pursuit("case", "case_01")
		5: wait = 120                   # countdown
		6:
			var ps = main.find_child("PursuitScreen", true, false)
			if ps:
				var b = ps.debug_option(true)
				if b:
					b.pressed.emit()
		7: wait = 90                    # flight
		8: main.start_pursuit("daily")
		9: wait = 60
		10: main.start_pursuit("endless")
		11: wait = 60
		12:
			var ps2 = main.find_child("PursuitScreen", true, false)
			if ps2:
				ps2.run.d = 99.9
		13: wait = 200                  # escape -> results
		14: main.show_menu()
		15: pass
		16: pass
		17: pass
		18: pass
		19: pass
		20: pass
		21: pass
		22: pass
		23: main.show_escapes()
		24:
			main.current_escape = "escape_03"
			main._start_escape()
		25: main._accept_escape()
		26: _finish_overlay()
		27: main._escape_act("message")  # boss chat
		28: _finish_overlay()
		29: main._escape_act("map")
		30: _finish_overlay()
		31: main._escape_act("decoy")
		32: _finish_overlay()
		33: main.show_escape_travel()
		34:
			var c2: Dictionary = main.data.cities[main.esc.route()[1]]
			main.esc_pin = Vector2(c2["lat"], c2["lon"])
			main._on_escape_fly()
		35: wait = 150
		36: _finish_overlay()            # flee cutscene
		37: _finish_overlay()            # checkpoint (if any)
		38:
			main.esc.status = "chase"
			main.show_escape_chase()
		39:
			main.esc.finish_chase(true)
			main._after_escape_move()
		40: _finish_overlay()            # safehouse cutscene
		41: main.show_menu()
		42:
			print("UI smoke OK (screen=%s)" % main.screen)
			quit(0)
	return false
