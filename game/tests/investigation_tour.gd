## Visual tour of the investigation core (ADR-0019): drives the game into each new situation
## and saves a PNG. Needs a display (xvfb). Usage:
##   xvfb-run godot --path game --rendering-driver opengl3 --resolution 1280x720 \
##     --script res://tests/investigation_tour.gd -- <out_dir> [--phone|--landscape]
extends SceneTree

const CaseState = preload("res://core/case_state.gd")
const Evidence = preload("res://core/evidence.gd")

var main
var host: SubViewport
var out_dir := "user://invest_shots"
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
	if phone_size != Vector2i.ZERO:
		main.layout_override = "phone"
		host = SubViewport.new()
		host.size = phone_size
		host.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(host)
		host.add_child(main)
	else:
		root.add_child(main)
	_run.call_deferred()


func _frames(k: int) -> void:
	for i in range(k):
		await process_frame


func _shot(name: String, wait := 25) -> void:
	await _frames(wait)
	n += 1
	(host.get_texture() if host else root.get_texture()).get_image().save_png(out_dir.path_join("%02d_%s.png" % [n, name]))


func _overlay() -> Node:
	for i in range(main.overlay_center.get_child_count() - 1, -1, -1):
		var c: Node = main.overlay_center.get_child(i)
		if not c.is_queued_for_deletion():
			return c
	return null


func _clear_overlays() -> void:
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
			if o.kind == "sighting":
				for i in range(3):
					o.hit()
			else:
				o.debug_center_needle()
				o._try_pass()
		elif o.has_method("choose"):
			o.choose(0)
		elif o.has_method("_finish"):
			o._finish()
		await _frames(2)


## Start a case (gear on) and stand at stop `target` of its route.
func _case_at(cid: String, target: int, gear: Array = [], seed_v := 7) -> void:
	main.current_case = cid
	main._start_case()
	await _clear_overlays()
	main.case_seed = seed_v
	main.loadout = gear
	main._accept_case()
	await _clear_overlays()
	var st = main.state
	while st.stop < target and st.status == "playing":
		while not st.pending_event.is_empty():
			st.choose_event(0)
			if not st.pending_minigame.is_empty():
				st.resolve_event_minigame(true)
		var c: Dictionary = main.data.cities[st.route()[st.stop + 1]]
		st.travel_to_pin(c["lat"], c["lon"])
	while not st.pending_event.is_empty():
		st.choose_event(0)
		if not st.pending_minigame.is_empty():
			st.resolve_event_minigame(true)
	main.leg_notes.clear()
	main.last_flight = {}
	main.show_city()
	await _frames(3)


## Scroll the page so the named row is in view (to show its result in the shot).
func _show_row(row_name: String) -> void:
	await _frames(3)
	var row: Control = main._find(row_name)
	if row == null:
		return
	var p := row.get_parent()
	while p != null and not (p is ScrollContainer):
		p = p.get_parent()
	if p is ScrollContainer:
		(p as ScrollContainer).ensure_control_visible(row)


func _first_stop(cid: String, key: String, value, seed_v := 7) -> int:
	var s = CaseState.new(main.data, cid, seed_v)
	for i in range(s.plan.size() - 1):
		if s.plan[i].get(key) == value:
			return i
	return -1


func _contact_fake_stop(cid: String, seed_v: int) -> int:
	var s = CaseState.new(main.data, cid, seed_v)
	for i in range(1, s.plan.size() - 1):
		if s.plan[i]["contact"].get("fake", false) and not s.plan[i].get("split", false):
			return i
	return -1


func _run() -> void:
	await _frames(3)
	main.progress.path = "user://invest_tour_progress.json"
	main.progress.stars = {"case_01": 3, "case_02": 3, "case_03": 3, "case_04": 3, "case_05": 3, "case_06": 3, "case_07": 3, "case_08": 3, "case_09": 3, "case_10": 3, "case_11": 3, "case_12": 2}
	main.progress.flags = {"tutorial_detective_done": true, "tutorial_fugitive_done": true}
	for t in ["lead", "split", "combo", "jam", "sea", "forged", "double", "room", "witness", "objection", "local", "cold", "gear"]:
		main.progress.flags["tip_" + t] = true
	main.progress.loadout = []
	await _case_at("case_05", 1, [], 11)
	await _shot("city")
	var st = main.state
	main._investigate("wiretap")
	await _frames(4)
	var room = _overlay()
	await _shot("room_fresh")
	var plan: Dictionary = st.room()
	var empties: Array = []
	for sp in Evidence.SCENE_SPOTS[st.room_scene()]:
		if not plan.has(sp):
			empties.append(sp)
	room.search(empties[0])
	await _shot("room_empty")
	for sp in plan:
		if plan[sp]["type"] == "item":
			room.search(sp)
			await _shot("room_item_" + sp)
			break
	for sp in plan:
		if plan[sp]["type"] == "notepad":
			room.search(sp)
			await _frames(3)
			var pad = room._pad
			if pad:
				for x in range(0, 9):
					for y in range(0, 4):
						pad._cells[Vector2i(x, y)] = true
				pad.queue_redraw()
			await _shot("room_rubbing")
			room.debug_finish()
			await _shot("room_pad_read")
	for sp in plan:
		if plan[sp]["type"] == "item":
			room.search(sp)
	await _shot("room_done")
	room.closed.emit()
	await _frames(6)
	main._investigate("contact")
	await _frames(4)
	var w = _overlay()
	await _shot("witness_fresh")
	w.ask("pay")
	await _shot("witness_pay")
	w.ask("where")
	await _shot("witness_where")
	w.closed.emit()
	await _frames(6)
	await _shot("city_after")
	main.show_travel()
	await _shot("board")
	main.board_pick = st.route()[st.stop + 1]
	main.show_travel()
	await _shot("board_almanac")
	# A lying witness and an objection
	# (Events on the way can change the plan, so try seeds until the witness lies.)
	var lie := -1
	for sd in range(1, 40):
		lie = _contact_fake_stop("case_02", sd)
		if lie <= 0:
			continue
		await _case_at("case_02", lie, [], sd)
		st = main.state
		if st.plan_at(st.stop)["contact"].get("fake", false):
			break
	if lie > 0:
		if st.plan_at(st.stop)["contact"].get("fake", false):
			main._investigate("wiretap")
			await _frames(4)
			room = _overlay()
			for sp in st.room():
				room.search(sp)
				if room._pad:
					room.debug_finish()
			room.closed.emit()
			await _frames(6)
			main._investigate("contact")
			await _frames(4)
			w = _overlay()
			w.ask("where")
			await _shot("witness_lie")
			w._show_objection()
			await _shot("witness_objection_pick")
			var pts: String = st.visited["contact"]["points_to"]
			for it in st.found_items():
				if not main.Evidence.fits_code(main.data, it, main.data.cities[pts]["country_code"]):
					w.present(it["id"])
					break
			await _shot("witness_confess")
	quit()
