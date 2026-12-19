## PC layout check (ADR-0016): drives the game into every kind of screen and overlay in a
## 1280x720 window (the smallest a PC window gets: wider or taller windows only add room)
## and asserts that everything is on screen at once, with nothing that needs scrolling.
## Fast (seconds); tests/ui_flows.gd repeats the check on every screen of every case.
## Run: godot --headless --path game --script res://tests/pc_fit.gd [-- --verbose]
extends SceneTree

const CaseState = preload("res://core/case_state.gd")
const Gadgets = preload("res://core/gadgets.gd")

var main
var host: SubViewport
var checks := 0
var failures := 0
var verbose := false
var scales: Array = []   # [scale, label]
const READABLE := 0.85   # the safety shrink may never make a screen smaller than this


func _initialize() -> void:
	verbose = "--verbose" in OS.get_cmdline_user_args()
	Engine.time_scale = 12.0
	main = load("res://ui/main.tscn").instantiate()
	main.layout_override = "desktop"
	host = SubViewport.new()
	host.size = Vector2i(1280, 720)
	host.gui_disable_input = false
	root.add_child(host)
	host.add_child(main)
	_run.call_deferred()


func check(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		failures += 1
		printerr("FAIL: " + msg)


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
	for k in range(900):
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


## Everything inside the window, nothing that needs scrolling.
func _fits(label: String) -> void:
	await _frames(8)
	var vp: Vector2 = main.get_viewport().get_visible_rect().size
	var problems: Array = []
	for n in main.find_children("*", "Control", true, false):
		if n.is_queued_for_deletion() or not n.is_visible_in_tree() or n.get_viewport() != main.get_viewport():
			continue
		if n is ScrollContainer:
			var content: Control = null
			for c in n.get_children():
				if c is Control and not (c is ScrollBar) and c.visible:
					content = c
			if content != null and content.get_combined_minimum_size().y > n.size.y + 2.0:
				problems.append("%s needs %.0f px, has %.0f" % [n.name, content.get_combined_minimum_size().y, n.size.y])
			continue
		var r: Rect2 = n.get_global_rect()
		if r.size.x <= 0.0 or r.size.y <= 0.0 or _inside_clip(n):
			continue
		if r.end.y > vp.y + 2.0 or r.end.x > vp.x + 2.0 or r.position.y < -2.0 or r.position.x < -2.0:
			problems.append("%s '%s' %s" % [n.get_class(), str(n.get("text")).left(20) if n.get("text") != null else n.name, r])
	check(problems.is_empty(), "%s: fits one 1280x720 screen (%s)" % [label, "; ".join(problems.slice(0, 2))])
	var sc := _scale()
	scales.append([sc, label])
	check(sc >= READABLE, "%s: shown at %d%% (needs at least %d%% to read well)" % [label, int(sc * 100), int(READABLE * 100)])
	if sc < READABLE and not verbose:
		_dump(label)
	if not problems.is_empty() or verbose:
		_dump(label)


## How much the page (or the open overlay) had to shrink to fit: 1.0 = not at all.
func _scale() -> float:
	var s := 1.0
	for f in main.find_children("PageFit", "", true, false) + main.find_children("OverlayFit", "", true, false):
		if not f.is_queued_for_deletion() and f.is_visible_in_tree():
			s = minf(s, f.scale_used)
	return s


func _inside_clip(n: Control) -> bool:
	var p := n.get_parent()
	while p != null and p != main:
		if p is Control and (p as Control).clip_contents and not (p is ScrollContainer):
			return true
		p = p.get_parent()
	return false


## Where the height goes: the screen's blocks with their minimum heights.
func _dump(label: String) -> void:
	var lines: Array = ["  %s — body %.0f px tall, needs %.0f" % [label, main.body.size.y, main.body.get_combined_minimum_size().y]]
	_dump_node(main.body, 1, lines)
	var o := _overlay()
	if o and main.overlay.visible:
		lines.append("    overlay %s min %.0f" % [o.get_class(), (o as Control).get_combined_minimum_size().y])
	print("\n".join(lines))


func _dump_node(n: Node, depth: int, lines: Array) -> void:
	if depth > 5:
		return
	for c in n.get_children():
		if not (c is Control) or not c.visible or c.is_queued_for_deletion():
			continue
		var h: float = (c as Control).get_combined_minimum_size().y
		if h < 30.0 and depth > 1:
			continue
		var t := ""
		if c.get("text") != null:
			t = " '%s'" % str(c.text).left(30)
		lines.append("%s%s %s min %.0f%s" % ["    ".repeat(depth), c.get_class(), c.name if not c.name.begins_with("@") else "", h, t])
		_dump_node(c, depth + 1, lines)


func _case(cid: String, gear: Array = [], seed_v := 7) -> void:
	main.current_case = cid
	main._start_case()
	await _clear_overlays()
	main.case_seed = seed_v
	main.loadout = gear
	main._accept_case()
	await _clear_overlays()


func _go_to(target: int) -> void:
	var st = main.state
	while st.stop < target and st.status == "playing":
		_settle_events()
		var c: Dictionary = main.data.cities[st.route()[st.stop + 1]]
		st.travel_to_pin(c["lat"], c["lon"])
	_settle_events()
	main.last_flight = {}
	main.show_city()
	await _frames(3)


func _settle_events() -> void:
	var st = main.state
	while not st.pending_event.is_empty():
		st.choose_event(0)
		if not st.pending_minigame.is_empty():
			st.resolve_event_minigame(true)


func _visit_all() -> void:
	for spot in CaseState.SPOTS:
		if main.state.visited.has(spot) or main.state.is_burned(spot):
			continue
		main._investigate(spot)
		await _clear_overlays()
	main._pending_tip = ""
	main.coach.hide_step()


func _overlay_check(label: String) -> void:
	await _frames(4)
	await _fits(label)


func _run() -> void:
	await _frames(3)
	main.progress.path = "user://pc_fit_progress.json"
	var all := {}
	for i in range(1, 16):
		all["case_%02d" % i] = 3
	main.progress.stars = {}
	main.progress.flags = {"tutorial_detective_done": true, "tutorial_fugitive_done": true}
	for t in ["gear", "lead", "split", "combo", "jam", "sea", "forged", "double", "cold"]:
		main.progress.flags["tip_" + t] = true
	main.show_menu()
	await _fits("menu (new player)")
	main.progress.stars = all
	main.show_menu()
	await _fits("menu")
	main.show_cases()
	await _fits("cases")
	main.show_howto()
	await _fits("how to play")
	main.show_escapes()
	await _fits("escapes")
	for lang in ["en", "es"]:
		main.loc.lang = lang
		for i in range(1, 16):
			var cid := "case_%02d" % i
			main.current_case = cid
			main._start_case()
			await _frames(4)
			if i == 1 and lang == "en":
				await _overlay_check("story intro overlay")
			await _clear_overlays()
			for g in Gadgets.ids():
				if main.loadout.size() < Gadgets.slots(all.size() * 3) and not g in main.loadout:
					main._toggle_gear(g)
			await _fits("%s briefing [%s]" % [cid, lang])
	main.loc.lang = "es"
	# City screens: first stop, after visiting everything, deep in a long case.
	for cid in ["case_01", "case_05", "case_10", "case_15"]:
		await _case(cid, ["interpol", "lens", "detector"])
		await _fits("%s city start" % cid)
		main._investigate("wiretap")
		await _overlay_check("%s wiretap overlay" % cid)
		await _clear_overlays()
		main._investigate("cctv")
		await _overlay_check("%s cctv overlay" % cid)
		await _clear_overlays()
		main._investigate("contact")
		await _overlay_check("%s contact overlay" % cid)
		await _clear_overlays()
		main._investigate("money")
		await _overlay_check("%s money overlay" % cid)
		await _clear_overlays()
		main._pending_tip = ""
		await _fits("%s city all visited" % cid)
		main.show_travel()
		await _fits("%s travel" % cid)
		var last: int = main.state.route().size() - 2
		await _go_to(mini(last, 6))
		main.state.message = {"type": "close", "index": 0}
		main.last_flight = {"hit": true, "city": main.state.current, "km_off": 12.0}
		main.city_note = "The detector marked a forged clue: Café."
		main.show_city()
		await _fits("%s city deep (all strips)" % cid)
		await _visit_all()
		main.state.message = {"type": "close", "index": 0}
		main.last_flight = {"hit": true, "city": main.state.current, "km_off": 12.0}
		main.show_city()
		await _fits("%s city deep, all visited" % cid)
		main.show_travel()
		await _fits("%s travel deep" % cid)
		main.show_notebook()
		await _fits("%s notebook deep" % cid)
		await _go_to(main.state.route().size() - 1)
		await _visit_all()
		await _fits("%s final city" % cid)
		main.show_notebook()
		await _fits("%s notebook final" % cid)
		main.show_board()
		await _fits("%s board" % cid)
		if main.state.objective != "recover":
			main.state.issue_warrant(main.state.culprit())
			main.show_chase()
			await _fits("%s chase" % cid)
			main.state.status = "won"
			main.state.chase_caught = true
			main.outro_played = true
			main.show_results()
			await _fits("%s results" % cid)
	# Events and reactions
	await _case("case_05", [])
	var st = main.state
	var c: Dictionary = main.data.cities[st.route()[1]]
	st.travel_to_pin(c["lat"], c["lon"])
	_settle_events()
	main.show_city()
	for card in ["witness", "storm", "informant", "colleague"]:
		st.pending_event = {"deck": "events", "card": st._card("events", card), "stop": st.stop}
		main._run_event()
		await _overlay_check("event %s" % card)
		await _clear_overlays()
	st.pending_event = {"deck": "reactions", "card": st._card("reactions", "thugs"), "stop": st.stop}
	main._run_event()
	await _overlay_check("reaction")
	await _clear_overlays()
	# Split, recover, rescue
	await _case("case_07", [])
	await _go_to(2)
	await _fits("split city")
	main.show_travel()
	await _fits("split travel")
	for cid in ["case_04", "case_08", "case_10"]:
		await _case(cid, [])
		await _go_to(main.data.cases[cid]["route"].size() - 1)
		await _fits("%s raid map" % cid)
		main.show_board()
		await _fits("%s hideout board" % cid)
	await _case("case_11", [])
	await _go_to(main.data.cases["case_11"]["route"].size() - 1)
	main.state.issue_warrant(main.state.culprit())
	main.show_chase()
	await _fits("rescue chase")
	# Collection and the extra modes (ADR-0020)
	for tab in ["postcards", "thieves"]:
		main.collection_tab = tab
		main.show_collection()
		await _fits("collection " + tab)
	main.collection_tab = "postcards"
	# Fugitive mode
	for eid in main.data.escapes.keys():
		main.current_escape = eid
		main._start_escape()
		await _clear_overlays()
		await _fits("%s escape briefing" % eid)
		main._accept_escape()
		await _clear_overlays()
		await _fits("%s escape city" % eid)
		main.show_escape_travel()
		await _fits("%s escape travel" % eid)
		main.show_escape_city()
		main._escape_act("package")
		await process_frame
		await _fits("%s escape package" % eid)
		await _clear_overlays()
		await _fits("%s escape city after package" % eid)
		main.board_pick = main.esc.route()[1]
		main.show_escape_travel()
		await _fits("%s escape travel with package" % eid)
		main.board_pick = ""
	main.show_menu()
	scales.sort_custom(func(a, b): return a[0] < b[0])
	print("Smallest scales:")
	for e in scales.slice(0, 25):
		print("  %3d%%  %s" % [int(e[0] * 100), e[1]])
	print("PC fit (1280x720): %d checks, %d failed" % [checks, failures])
	quit(1 if failures > 0 else 0)
