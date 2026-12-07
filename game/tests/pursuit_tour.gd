## Screenshot tour of the pursuit mode (ADR-0017). Needs a display (xvfb). Usage:
##   xvfb-run godot --path game --rendering-driver opengl3 --resolution 1280x720 \
##     --script res://tests/pursuit_tour.gd -- <out_dir> [--phone|--landscape]
extends SceneTree

var main
var host: SubViewport
var out_dir := "user://pursuit_shots"
var n := 0


func _initialize() -> void:
	var phone_size := Vector2i.ZERO
	for a in OS.get_cmdline_user_args():
		if a == "--phone":
			phone_size = Vector2i(390, 844)
		elif a == "--landscape":
			phone_size = Vector2i(844, 390)
		elif not a.begins_with("--"):
			out_dir = a
	DirAccess.make_dir_recursive_absolute(out_dir)
	main = load("res://ui/main.tscn").instantiate()
	host = SubViewport.new()
	host.size = phone_size if phone_size != Vector2i.ZERO else Vector2i(1280, 720)
	host.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	main.layout_override = "phone" if phone_size != Vector2i.ZERO else "desktop"
	root.add_child(host)
	host.add_child(main)
	_run.call_deferred()


func _frames(k: int) -> void:
	for i in range(k):
		await process_frame


func _shot(name: String, wait := 20) -> void:
	await _frames(wait)
	n += 1
	host.get_texture().get_image().save_png(out_dir.path_join("%02d_%s.png" % [n, name]))


func _screen():
	return main.find_child("PursuitScreen", true, false)


## Wait until the pursuit screen is ready for input (countdown, flights over).
func _ready_screen(max_frames := 600) -> void:
	for i in range(max_frames):
		await process_frame
		var ps = _screen()
		if ps and (not ps.debug_busy() or ps.find_child("ActionChase", true, false) or ps.find_child("SightingGame", true, false)):
			return


func _run() -> void:
	await _frames(3)
	main.progress.path = "user://pursuit_tour_progress.json"
	main.progress.load_file()
	main.progress.flags = {"tutorial_detective_done": true, "pursuit_tutorial_done": true}
	main.progress.pstars = {"case_01": 3, "case_02": 2, "case_03": 3, "case_04": 1}
	main.progress.pbest = {"case_01": 2380, "case_02": 1900, "case_03": 2860, "case_04": 1400}
	main.progress.postcards = ["buenos_aires", "lisbon", "budapest", "athens", "madrid", "paris", "rome", "cairo"]
	main.progress.gallery = ["dimitri_vask", "lucia_ferraz"]
	main.progress.endless_best = 6420
	main.show_menu()
	await _shot("home")
	main.show_cases()
	await _shot("cases")
	main.show_howto()
	await _shot("howto")
	main.show_collection()
	await _shot("collection")
	# A case: countdown, the round as clues arrive, a wrong answer, the next city.
	main.start_pursuit("case", "case_05")
	await _shot("countdown", 30)
	await _ready_screen()
	var ps = _screen()
	await _shot("round_start", 5)
	ps.run.t = 5.2
	ps._update_cards()
	await _shot("round_three_cards", 25)
	var wrong: Button = ps.debug_option(false)
	wrong.pressed.emit()
	await _shot("wrong_answer", 6)
	ps.run.t = 8.0
	ps._update_cards()
	await _frames(10)
	ps.debug_option(true).pressed.emit()
	await _shot("right_answer", 8)
	await _shot("flight", 30)
	# A message round (the 3rd city), then on to the first sighting
	await _ready_screen()
	while ps.run.status == "playing" and ps.run.current().get("type") != "wiretap":
		ps.run.t = 3.0
		ps.debug_option(true).pressed.emit()
		await _ready_screen()
	ps.run.t = 5.4
	ps._update_cards()
	await _shot("message_round", 40)
	while ps.run.status == "playing" and ps.run.current().get("beat", "") != "sighting":
		ps.run.t = 3.0
		ps.debug_option(true).pressed.emit()
		await _ready_screen()
	ps.run.t = 2.0
	ps.debug_option(true).pressed.emit()
	for i in range(200):
		await process_frame
		if ps.find_child("SightingGame", true, false):
			break
	await _shot("sighting", 30)
	var mg = ps.find_child("SightingGame", true, false)
	if mg:
		for i in range(3):
			mg.hit()
	await _ready_screen()
	await _shot("after_sighting", 10)
	# On to the action chase
	var action_shot := false
	# Run to the arrest
	while ps.run.status in ["playing", "sighting", "action"]:
		var ch = ps.find_child("ActionChase", true, false)
		if ch and not ch.is_queued_for_deletion():
			if not action_shot:
				for i in range(400):
					await process_frame
					if ch.running:
						break
				await _shot("action_chase", 60)
				action_shot = true
			if ch.running:
				ch._end(true)
			await _frames(5)
			continue
		await _ready_screen()
		if ps.run.status == "sighting":
			var mg2 = ps.find_child("SightingGame", true, false)
			if mg2:
				for i in range(3):
					mg2.hit()
			continue
		if ps.run.status == "action":
			continue
		if ps.run.status != "playing" or ps.debug_busy():
			if ps.run.status in ["arrest", "won", "lost"]:
				break
			await _frames(3)
			continue
		ps.run.t = 4.0
		var b: Button = ps.debug_option(true)
		if b:
			b.pressed.emit()
		await _frames(5)
	await _ready_screen()
	await _shot("arrest", 30)
	var wrong_s: String = ps.run.lineup.filter(func(s): return s != ps.run.culprit)[0]
	var wb: Button = ps.find_child("Suspect_" + wrong_s, true, false)
	wb.pressed.emit()
	await _shot("arrest_wrong", 8)
	(ps.find_child("Suspect_" + ps.run.culprit, true, false) as Button).pressed.emit()
	await _shot("caught", 20)
	for i in range(300):
		await process_frame
		if main.screen == "presults":
			break
	await _shot("results", 60)
	# Daily and endless
	main.start_pursuit("daily")
	await _ready_screen()
	await _shot("daily_round", 10)
	main.start_pursuit("endless")
	await _ready_screen()
	ps = _screen()
	ps.run.t = 7.6
	ps._update_cards()
	await _shot("endless_round", 25)
	# Endless: let the thief escape -> results
	ps.run.d = 99.5
	for i in range(600):
		await process_frame
		if main.screen == "presults":
			break
	await _shot("endless_results", 60)
	# First-time hints
	main.progress.flags = {}
	main.progress.pstars = {}
	main.show_menu()
	await _shot("home_first_time")
	main._start_guided()
	await _ready_screen(200)
	await _shot("hint_cards", 30)
	print("pursuit tour: %d shots" % n)
	quit(0)
