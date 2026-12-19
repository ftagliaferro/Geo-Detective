## Screenshots of the ADR-0020 screens: magnifier, gang package, escape board, daily and
## endless results, collection.  Args: out_dir [--phone]
extends SceneTree

var main
var host: SubViewport
var out_dir := ""
var n := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	out_dir = args[0]
	main = load("res://ui/main.tscn").instantiate()
	if "--phone" in args:
		host = SubViewport.new()
		host.size = Vector2i(360, 740)
		host.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(host)
		host.add_child(main)
	else:
		root.add_child(main)
	_run()


func _frames(k: int) -> void:
	for i in range(k):
		await process_frame


func _shot(name: String, wait := 30) -> void:
	await _frames(wait)
	n += 1
	(host.get_texture() if host else root.get_texture()).get_image().save_png(out_dir.path_join("%02d_%s.png" % [n, name]))


func _overlay() -> Node:
	for i in range(main.overlay_center.get_child_count() - 1, -1, -1):
		var c: Node = main.overlay_center.get_child(i)
		if not c.is_queued_for_deletion():
			return c
	return null


func _clear() -> void:
	for k in range(600):
		await process_frame
		var o := _overlay()
		if o == null and not main.busy and not main.flying:
			return
		if o == null:
			continue
		if o.has_meta("done_signal"):
			o.get_meta("done_signal").pressed.emit()
		elif o.has_method("debug_solve"):
			o.debug_solve()
			o.done.emit(true)
		elif o.has_method("hit"):
			o.debug_center_needle()
			o._try_pass()
		elif o.has_method("choose"):
			o.choose(0)
		elif o.has_method("_finish"):
			o._finish()
		await _frames(2)


func _run() -> void:
	await _frames(3)
	main.progress.path = "user://finish_tour_progress.json"
	main.progress.stars = {"case_01": 3, "case_02": 3, "case_03": 2}
	main.progress.flags = {"tutorial_detective_done": true, "tutorial_fugitive_done": true}
	for t in ["lead", "split", "combo", "jam", "sea", "forged", "double", "room", "witness", "objection", "local", "cold", "gear", "package"]:
		main.progress.flags["tip_" + t] = true
	main.progress.postcards = ["lisbon", "budapest", "athens", "buenos_aires", "tokyo", "cairo"]
	main.progress.caught = ["dimitri_vask"]
	# Magnifier on a camera
	main.current_case = "case_02"
	main._start_case()
	await _clear()
	main._accept_case()
	await _clear()
	seed(3)
	main._investigate("cctv")
	await _frames(5)
	var rv = _overlay()
	if rv and rv.variant == "lens":
		await _shot("lens_start")
		rv.lens_at(Vector2(0.3, 0.5))
		rv.lens_at(Vector2(0.35, 0.45))
		await _shot("lens_looking")
		rv.debug_sweep(true)
		await _shot("lens_done")
	await _clear()
	# Daily case briefing and results
	main.show_menu()
	await _shot("menu")
	main.start_daily()
	await _clear()
	await _shot("daily_briefing")
	main.state.status = "won"
	main.show_results()
	await _clear()
	await _shot("daily_results")
	main.start_endless()
	await _clear()
	main.state.status = "won"
	main.show_results()
	await _clear()
	await _shot("endless_results")
	# Fugitive with the package and the board
	main.current_escape = "escape_02"
	main._start_escape()
	await _clear()
	main._accept_escape()
	await _clear()
	await _shot("esc_city")
	main._escape_act("package")
	await _frames(4)
	await _shot("esc_package")
	await _clear()
	await _shot("esc_city_after_package")
	main.board_pick = main.esc.route()[1]
	main.show_escape_travel()
	await _shot("esc_board")
	main.board_pick = ""
	main.show_collection()
	await _shot("collection")
	quit()
