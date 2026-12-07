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
		if o.has_method("debug_solve"):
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


func _pursuit_ready(max_frames := 900) -> Node:
	for i in range(max_frames):
		await process_frame
		var ps = main.find_child("PursuitScreen", true, false)
		if ps and not ps.is_queued_for_deletion() and not ps.debug_busy():
			return ps
	return null


func _run() -> void:
	await _frames(3)
	main.progress.path = "user://pc_fit_progress.json"
	var all := {}
	for i in range(1, 16):
		all["case_%02d" % i] = 3
	main.progress.pstars = {}
	main.progress.postcards = []
	main.progress.gallery = []
	main.progress.flags = {"tutorial_fugitive_done": true}
	main.show_menu()
	await _fits("home (new player)")
	main.progress.flags["pursuit_tutorial_done"] = true
	main.progress.pstars = all
	main.progress.pbest = {"case_01": 3200, "case_15": 6100}
	main.progress.postcards = main._photo_cities()
	main.progress.gallery = main.data.suspects.keys()
	for lang in ["en", "es"]:
		main.loc.lang = lang
		main.show_menu()
		await _fits("home [%s]" % lang)
		main.show_cases()
		await _fits("cases [%s]" % lang)
		main.show_howto()
		await _fits("how to play [%s]" % lang)
		main.show_collection()
		await _fits("collection, everything collected [%s]" % lang)
		# A round with every clue out, in a short and a long case
		for cid in ["case_01", "case_15"]:
			main.start_pursuit("case", cid)
			var ps = await _pursuit_ready()
			check(ps != null, "%s: the chase starts" % cid)
			if ps == null:
				continue
			ps.run.t = 9.0
			ps._update_cards()
			await _fits("%s round, all clues [%s]" % [cid, lang])
			ps._pause()
			await _fits("%s pause menu [%s]" % [cid, lang])
		main.start_pursuit("endless")
		var pe = await _pursuit_ready()
		if pe:
			pe.run.t = 9.0
			pe._update_cards()
			await _fits("endless round [%s]" % lang)
	main.loc.lang = "es"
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
	main.show_menu()
	scales.sort_custom(func(a, b): return a[0] < b[0])
	print("Smallest scales:")
	for e in scales.slice(0, 12):
		print("  %3d%%  %s" % [int(e[0] * 100), e[1]])
	print("PC fit (1280x720): %d checks, %d failed" % [checks, failures])
	quit(1 if failures > 0 else 0)
