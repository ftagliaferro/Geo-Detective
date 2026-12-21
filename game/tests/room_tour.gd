## Visual tour of the five places where the thief sleeps (ADR-0021): each scene fresh, with
## names, a place picked, something found and the hidden message half read and read.
## Needs a display (xvfb). Usage:
##   xvfb-run godot --path game --rendering-driver opengl3 --resolution 1280x720 \
##     --script res://tests/room_tour.gd -- <out_dir> [--phone|--landscape]
extends SceneTree

const CaseState = preload("res://core/case_state.gd")
const Evidence = preload("res://core/evidence.gd")

var main
var host: SubViewport
var out_dir := "user://room_shots"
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
	main.progress.path = "user://room_tour_progress.json"
	main.progress.stars = {"case_01": 3, "case_02": 3, "case_03": 3, "case_04": 3, "case_05": 3, "case_06": 3}
	main.progress.flags = {"tutorial_detective_done": true, "tutorial_fugitive_done": true}
	for t in ["lead", "split", "combo", "jam", "sea", "forged", "double", "room", "witness", "objection", "local", "cold", "gear"]:
		main.progress.flags["tip_" + t] = true
	main.progress.loadout = []
	for scene in Evidence.SCENES:
		var at := _find_scene(scene)
		if at.is_empty():
			print("no city with scene ", scene)
			continue
		await _case_at(at[0], at[2], [], at[1])
		var st = main.state
		main.room_names = null
		main._investigate("wiretap")
		await _frames(4)
		var room = _overlay()
		await _shot(scene + "_fresh")
		var plan: Dictionary = st.room()
		var empties: Array = (Evidence.SCENE_SPOTS[scene] as Array).filter(func(sp): return not plan.has(sp))
		room.pick(empties[0])
		main.room_names = true
		room._update_status()
		await _shot(scene + "_names_picked")
		main.room_names = false
		room.search(empties[0])
		for sp in plan:
			if plan[sp]["type"] == "item":
				room.search(sp)
				break
		await _shot(scene + "_item")
		for sp in plan:
			if plan[sp]["type"] == "notepad":
				room.search(sp)
				await _frames(4)
				_half_read(room._pad)
				await _shot(scene + "_reading")
				room.debug_finish()
				await _shot(scene + "_read")
		room.closed.emit()
		await _clear_overlays()
	quit()


func _find_scene(scene: String) -> Array:
	for cid in ["case_01", "case_02", "case_04", "case_05", "case_06", "case_03"]:
		for sd in range(1, 40):
			var s = CaseState.new(main.data, cid, sd)
			for i in range(s.plan.size() - 1):
				if s.plan[i].get("ev", {}).get("scene", "") == scene and not s.plan[i].get("split", false):
					var deadend: bool = s.plan[i].get("wiretap", {}).get("kind", "") == "deadend"
					if not deadend:
						return [cid, sd, i]
	return []


## Leave the hidden message half read, to show the gesture in the shot.
func _half_read(pad) -> void:
	if pad == null:
		return
	if "_pieces" in pad:
		for k in range(2):
			pad._pieces[k]["pos"] = Vector2.ZERO
			pad._pieces[k]["rot"] = 0.0
			pad._pieces[k]["placed"] = true
	elif "_pattern" in pad:
		pad._path = (pad._pattern as Array).slice(0, 2)
		pad._tracing = true
		pad._cursor = pad._dot(pad._pattern[2]) + Vector2(-8, 6)
	elif "_lamp" in pad:
		for x in range(0, 7):
			for y in range(0, 5):
				pad._cells[Vector2i(x, y)] = true
		pad._lamp = Vector2(pad.size.x * 0.4, pad.size.y * 0.5)
	elif "_cells" in pad:
		for x in range(0, 9):
			for y in range(0, 4):
				pad._cells[Vector2i(x, y)] = true
	pad.queue_redraw()
