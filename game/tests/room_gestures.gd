## The places where the thief sleeps (ADR-0021), played with real input events: a touch
## tap names a place and a second one searches it, a mouse click searches at once, and
## each hidden message is read with its gesture (rub, torn note, UV torch, phone pattern).
##   godot --headless --path game --script res://tests/room_gestures.gd [-- --phone]
extends SceneTree

const CaseState = preload("res://core/case_state.gd")
const Evidence = preload("res://core/evidence.gd")

var main
var host: SubViewport
var passed := 0
var failed := 0
var n := 0


func _initialize() -> void:
	var phone_size := Vector2i.ZERO
	for a in OS.get_cmdline_user_args():
		if a == "--phone":
			phone_size = Vector2i(390, 844)
		elif a == "--landscape":
			phone_size = Vector2i(844, 390)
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


func check(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("FAIL: " + msg)


func _run() -> void:
	await _frames(3)
	main.progress.path = "user://room_gestures_progress.json"
	main.progress.stars = {"case_01": 3, "case_02": 3, "case_03": 3, "case_04": 3, "case_05": 3, "case_06": 3}
	main.progress.flags = {"tutorial_detective_done": true, "tutorial_fugitive_done": true}
	for t in ["lead", "split", "combo", "jam", "sea", "forged", "double", "room", "witness", "objection", "local", "cold", "gear"]:
		main.progress.flags["tip_" + t] = true
	main.progress.loadout = []
	for scene in Evidence.SCENES:
		var at := _find_scene(scene)
		check(not at.is_empty(), "a city with " + scene)
		if at.is_empty():
			continue
		await _case_at(at[0], at[2], [], at[1])
		var st = main.state
		check(st.room_scene() == scene, "scene is " + scene)
		main._investigate("wiretap")
		await _frames(6)
		var room = _overlay()
		var plan: Dictionary = st.room()
		var empties: Array = (Evidence.SCENE_SPOTS[scene] as Array).filter(func(sp): return not plan.has(sp))
		# Touch: the first tap names the place, the second searches it.
		var a: String = _clear_spot(room, empties)
		_click(room, a, InputEvent.DEVICE_ID_EMULATION)
		check(room._picked == a and not a in st.searched, "%s: a tap names %s without searching" % [scene, a])
		_click(room, a, InputEvent.DEVICE_ID_EMULATION)
		check(a in st.searched, "%s: a second tap searches %s" % [scene, a])
		# Mouse: one click searches.
		var b: String = _clear_spot(room, empties.filter(func(sp): return sp != a))
		_click(room, b, 0)
		check(b in st.searched, "%s: a mouse click searches %s" % [scene, b])
		# The hidden message, read by hand.
		var secret := ""
		for sp in plan:
			if plan[sp]["type"] == "notepad":
				secret = sp
		_click(room, secret, 0)
		await _frames(6)
		var pad = room._pad
		check(pad != null, "%s: the message opens" % scene)
		if pad != null:
			await _read(pad, Evidence.READ[scene], scene)
			check(room._pad == null and st.pad_read, "%s: the message is read by hand (%s)" % [scene, Evidence.READ[scene]])
		room.closed.emit()
		await _clear_overlays()
	print("Room gestures: %d checks, %d failed" % [passed + failed, failed])
	quit(1 if failed > 0 else 0)


## A place whose centre no smaller place covers (so a tap there hits it).
func _clear_spot(room, spots: Array) -> String:
	for sp in spots:
		if room._spot_at(room._spot_rect(sp).get_center()) == sp:
			return sp
	return spots[0]


func _click(room, spot: String, device: int) -> void:
	var p: Vector2 = room._spot_rect(spot).get_center()
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = p
	e.device = device
	room._room_input(e)


func _btn(pad: Control, p: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.position = p
	pad._gui_input(e)


func _move(pad: Control, p: Vector2, rel := Vector2.ZERO, held := true) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	e.relative = rel
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	pad._gui_input(e)


func _read(pad, kind: String, scene: String) -> void:
	await _frames(2)
	var s: Vector2 = pad.size
	check(s.x > 50 and s.y > 50, "%s: the %s has room (%s)" % [scene, kind, s])
	match kind:
		"rub":
			_btn(pad, Vector2(4, 4), true)
			for y in range(0, int(s.y), 6):
				for x in range(0, int(s.x), 8):
					_move(pad, Vector2(x, y))
			_btn(pad, Vector2(s.x - 4, s.y - 4), false)
		"uv":
			for y in range(0, int(s.y), 8):
				for x in range(0, int(s.x), 10):
					_move(pad, Vector2(x, y), Vector2.ZERO, false)
		"pieces":
			for _k in range(8):
				var loose: Array = range(pad._pieces.size()).filter(func(i): return not pad._pieces[i]["placed"])
				if loose.is_empty():
					break
				var pc: Dictionary = pad._pieces[loose[0]]
				var c: Vector2 = pad._note.position + pc["pos"] + pad._centroid(pc["poly"])
				_btn(pad, c, true)
				# The piece under the finger (the top one where two overlap) comes to the top.
				var grabbed: Dictionary = pad._pieces[-1]
				check(pad._grab == pad._pieces.size() - 1 and not grabbed["placed"], "%s: a loose piece is grabbed" % scene)
				var rel: Vector2 = -grabbed["pos"] + Vector2(3, -2)
				_move(pad, c + rel, rel)
				_btn(pad, c + rel, false)
				check(grabbed["placed"], "%s: a piece dropped near its place snaps in" % scene)
		"phone":
			var pat: Array = pad.pattern()
			check(pat.size() == 4, "%s: a four-dot pattern" % scene)
			# A wrong stroke does not open it.
			var wrong := [0, 1, 2] if pat != [0, 1, 2] else [6, 7, 8]
			var wrongs := [0]
			pad.wrong.connect(func(): wrongs[0] += 1)
			_btn(pad, pad._dot(wrong[0]), true)
			for d in wrong.slice(1):
				_move(pad, pad._dot(d))
			_btn(pad, pad._dot(wrong[-1]), false)
			check(not pad._done and wrongs[0] == 1, "%s: a wrong pattern stays locked" % scene)
			# The smudged dots, traced backwards, open it.
			var back := pat.duplicate()
			back.reverse()
			_btn(pad, pad._dot(back[0]), true)
			for d in back.slice(1):
				_move(pad, pad._dot(d))
			_btn(pad, pad._dot(back[-1]), false)
	await _frames(2)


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


