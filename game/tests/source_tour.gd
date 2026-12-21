## Visual tour of the sources that change from city to city (ADR-0022): the three
## witnesses, the three ways to get the next city's picture and the three money trails,
## fresh, half done and done.
## Needs a display (xvfb). Usage:
##   xvfb-run godot --path game --rendering-driver opengl3 --resolution 1280x720 \
##     --script res://tests/source_tour.gd -- <out_dir> [--phone|--landscape]
extends SceneTree

const CaseState = preload("res://core/case_state.gd")
const Evidence = preload("res://core/evidence.gd")

var main
var host: SubViewport
var out_dir := "user://source_shots"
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
	main.progress.path = "user://source_tour_progress.json"
	main.progress.stars = {"case_01": 3, "case_02": 3, "case_03": 3, "case_04": 3, "case_05": 3, "case_06": 3}
	main.progress.flags = {"tutorial_detective_done": true, "tutorial_fugitive_done": true}
	for t in ["lead", "split", "combo", "jam", "sea", "forged", "double", "room", "witness", "objection", "local", "cold", "gear"]:
		main.progress.flags["tip_" + t] = true
	main.progress.loadout = []
	for spot in ["contact", "cctv", "money"]:
		for style in Evidence.SOURCE_STYLES[spot]:
			var at := _find_style(spot, style)
			if at.is_empty():
				print("no city with ", spot, " ", style)
				continue
			await _case_at(at[0], at[2], [], at[1])
			if spot == "contact":
				await _witness(style)
			else:
				await _reveal(spot, style)
	quit()


func _witness(style: String) -> void:
	var st = main.state
	main._investigate("contact")
	await _frames(4)
	var w = _overlay()
	await _shot("witness_%s_fresh" % style)
	if style == "kiosk":
		w.approach(st.witness_mood())
		await _shot("witness_kiosk_approached")
	w.ask("where")
	await _shot("witness_%s_where" % style)
	w.ask("pay")
	await _shot("witness_%s_pay" % style)
	w.closed.emit()
	await _clear_overlays()
	main._show_row("Place_contact") if main.has_method("_show_row") else null
	await _shot("city_%s" % style)


func _reveal(spot: String, style: String) -> void:
	main._investigate(spot)
	await _frames(6)
	var rv = _overlay()
	await _shot("%s_%s_fresh" % [spot, style])
	var g = rv.get("_game")
	if g != null:
		match style:
			"subway":
				for k in range(2):
					for i in range(9):
						if g.perm[i] != i:
							g.tap(i)
							g.tap(g.perm.find(i))
							break
				g.tap(8 if g.perm[8] != 8 else 0)
			"post":
				g.pick((g.right + 1) % g.codes.size())
			"pawn":
				g.pick((g.right + 3) % 8)
			"courier":
				g.peel()
				g._drag = Vector2(60, -14)
				g.queue_redraw()
		await _shot("%s_%s_half" % [spot, style])
	elif style == "exchange":
		rv._order_btns[0].pressed.emit()
		await _shot("%s_%s_half" % [spot, style])
	rv.debug_solve()
	if style == "exchange":
		var hours: Array = rv._order_btns.map(func(b): return b.text)
		for b in rv._order_btns:
			pass
	await _frames(30)
	await _shot("%s_%s_done" % [spot, style])
	rv.done.emit(true)
	await _clear_overlays()
	await _shot("city_%s" % style)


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
