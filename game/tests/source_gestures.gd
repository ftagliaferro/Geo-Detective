## The sources that change from city to city (ADR-0022), played with real input events:
## the scrambled metro footage, the postcards, the pawnshop shelf, the parcel labels, the
## money trail without a clock, the taxi chat and the kiosk seller who must be won over.
##   godot --headless --path game --script res://tests/source_gestures.gd [-- --phone]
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


const GAME := {"avenue": "lens", "subway": "tiles", "post": "post", "exchange": "order", "pawn": "pawn", "courier": "courier"}


func _run() -> void:
	await _frames(3)
	main.progress.path = "user://source_gestures_progress.json"
	main.progress.stars = {"case_01": 3, "case_02": 3, "case_03": 3, "case_04": 3, "case_05": 3, "case_06": 3}
	main.progress.flags = {"tutorial_detective_done": true, "tutorial_fugitive_done": true}
	for t in ["lead", "split", "combo", "jam", "sea", "forged", "double", "room", "witness", "objection", "local", "cold", "gear"]:
		main.progress.flags["tip_" + t] = true
	main.progress.loadout = []
	for spot in ["contact", "cctv", "money"]:
		for style in Evidence.SOURCE_STYLES[spot]:
			var at := _find_style(spot, style)
			check(not at.is_empty(), "a city with %s %s" % [spot, style])
			if at.is_empty():
				continue
			await _case_at(at[0], at[2], [], at[1])
			var st = main.state
			check(st.source_style(spot) == style, "%s style is %s" % [spot, style])
			var name: String = main._place_name(spot)
			check(name == main.loc.s("place_%s_%s" % [spot, style]), "the map names the place: " + name)
			if spot == "contact":
				await _witness(style)
			else:
				await _reveal(spot, style)
	print("Source gestures: %d checks, %d failed" % [passed + failed, failed])
	quit(1 if failed > 0 else 0)


func _witness(style: String) -> void:
	var st = main.state
	main._investigate("contact")
	await _frames(6)
	var w = _overlay()
	check(w != null and w.style == style, "the witness is the %s one" % style)
	if w == null:
		return
	var q: Button = w.find_child("Ask_where", true, false)
	match style:
		"kiosk":
			check(w._approach_box.visible and not w._qbox.visible, "kiosk: first, how to talk to her")
			var right: Button = w._find_approach(st.witness_mood())
			check(right != null, "kiosk: a button for her mood")
			_press(right)
			await _frames(2)
			check(st.approached == "right" and st.questions_left() == 3, "kiosk: the right tone earns a third question")
			check(not w._approach_box.visible and w._qbox.visible, "kiosk: then the questions")
		"taxi":
			check(not w._you_row.visible, "taxi: no message from you yet")
		"cafe":
			check(w._approach_box.get_child_count() == 0 and w._qbox.visible, "cafe: questions at once")
	q = w.find_child("Ask_where", true, false)
	_press(q)
	await _frames(2)
	check("where" in st.asked, "%s: a tap asks the question" % style)
	if style == "taxi":
		check(w._you_row.visible and w._you.text == main.loc.s("witness_q_where"), "taxi: your question shows in the chat")
	_press(w.find_child("Ask_look", true, false))
	_press(w.find_child("Ask_pay", true, false))
	await _frames(2)
	check(st.asked.size() == (3 if style == "kiosk" else 2), "%s: %d questions answered" % [style, st.asked.size()])
	_press(w.find_child("LeaveWitness", true, false))
	await _clear_overlays()


func _reveal(spot: String, style: String) -> void:
	var st = main.state
	main._investigate(spot)
	await _frames(8)
	var rv = _overlay()
	check(rv != null and rv.variant == GAME[style], "%s %s opens the %s game (%s)" % [spot, style, GAME[style], rv.variant if rv else "-"])
	if rv == null:
		return
	var g = rv.get("_game")
	match style:
		"subway":
			check(g.size.x > 100 and g.size.y > 80, "tiles: room to play (%s)" % g.size)
			# Tap a piece twice: picked, then put down.
			_click(g, g.cell_rect(0).get_center())
			check(g.picked == 0, "tiles: a tap picks a piece")
			_click(g, g.cell_rect(0).get_center())
			check(g.picked == -1 and g.swaps == 0, "tiles: tapping it again puts it down")
			var guard := 0
			while not g.done and guard < 20:
				guard += 1
				for i in range(9):
					if g.perm[i] != i:
						var before: int = g.swaps
						_click(g, g.cell_rect(i).get_center())
						_click(g, g.cell_rect(g.perm.find(i)).get_center())
						check(g.swaps == before + 1 and g.perm[i] == i, "tiles: two taps swap two pieces")
						break
			check(g.done and rv._game_over and rv.bonus, "tiles: solved in the fewest swaps saves 1 h")
		"post":
			var wrong: int = (g.right + 1) % g.codes.size()
			_click(g, g.card_rect(wrong).get_center())
			check(wrong in g.wrong and not g.done, "post: a wrong stamp is crossed out")
			check(g.names[wrong] in rv._status.text, "post: it says whose stamp that was")
			check(g.codes[g.right] == str(main.data.cities[st.current]["country_code"]), "post: the right stamp is this country's flag")
			check(not str(main.data.cities[str(st.peek("cctv").get("city"))]["country_code"]) in g.codes, "post: never the next country's flag")
			_click(g, g.card_rect(g.right).get_center())
			check(g.done and rv._game_over and not rv.bonus, "post: the right postcard turns over (no bonus after a miss)")
		"pawn":
			var hint_ok := false
			for l in rv.find_children("*", "Label", true, false):
				if str(g.ticket()) in l.text:
					hint_ok = true
			check(hint_ok, "pawn: the ticket number is in the hint")
			var w2: int = (g.right + 2) % 8
			_click(g, g.tag_rect(w2).get_center())
			check(w2 in g.wrong and not g.done, "pawn: a wrong tag")
			_click(g, g._to_screen(g.ITEMS[g.right][0]).get_center())
			check(g.done and rv._game_over and not rv.bonus, "pawn: tapping the item itself works")
		"courier":
			var lr: Rect2 = g.label_rect()
			_drag(g, lr.get_center(), lr.get_center() + Vector2(12, 0))
			check(g.peeled == 0, "courier: a short drag does not peel the label")
			for k in range(g.total()):
				_drag(g, lr.get_center(), lr.get_center() + Vector2(lr.size.x * 0.6, -20))
			check(g.peeled == g.total() and g.done and rv._game_over, "courier: peeling every label shows the original")
		"exchange":
			var btns: Array = rv._order_btns
			check(btns.size() == 4 and rv._timer_bar == null, "order: four movements, no clock")
			var sorted_b: Array = btns.duplicate()
			sorted_b.sort_custom(func(a, b): return a.text < b.text)
			for b in sorted_b:
				_press(b)
			check(rv._game_over and rv.bonus, "order: earliest to latest, no mistakes, saves 1 h")
		"avenue":
			rv.debug_sweep(true)
			check(rv._game_over, "lens: swept")
	await _frames(2)
	check(rv._continue.visible, "%s: the clue can be noted" % style)
	_press(rv._continue)
	await _clear_overlays()
	check(st.visited.has(spot), "%s: investigated" % style)


func _press(b: Button) -> void:
	if b != null and not b.disabled:
		b.pressed.emit()


func _click(c: Control, p: Vector2) -> void:
	_btn(c, p, true)
	_btn(c, p, false)


func _drag(c: Control, a: Vector2, b: Vector2) -> void:
	_btn(c, a, true)
	for k in range(1, 6):
		_move(c, a.lerp(b, k / 5.0), (b - a) / 5.0)
	_btn(c, b, false)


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


func _find_style(spot: String, style: String) -> Array:
	for cid in ["case_02", "case_04", "case_05", "case_06", "case_03"]:
		for sd in range(1, 40):
			var s = CaseState.new(main.data, cid, sd)
			for i in range(1, s.plan.size() - 1):
				var p: Dictionary = s.plan[i]
				if p.get("split", false) or p.get("ev", {}).get("styles", {}).get(spot, "") != style:
					continue
				if spot == "cctv" and (p["cctv"].get("kind", "") != "street" or p["cctv"]["street"].get("image") == null or p["cctv"].get("double", false)):
					continue
				if spot == "contact" and p["contact"].get("fake", false):
					continue
				if spot == "money" and not p["money"].get("kind", "") in ["trait", "dest"]:
					continue
				return [cid, sd, i]
	return []
