## Pursuit mode through the real UI (ADR-0017): every campaign case, the daily case and an
## endless run are played by tapping the actual buttons, in a PC (1280x720), phone (360x740)
## or landscape (844x390) viewport. On every screen: no missing text, nothing past the
## screen edge; on PC with real rendering also nothing shrunk below 85% (ADR-0016).
## Run: godot --headless --path game --script res://tests/pursuit_flows.gd [-- --phone|--landscape]
extends SceneTree

var main
var host: SubViewport
var size_px := Vector2i(1280, 720)
var phone := false
var checks := 0
var failures := 0
var _missing := RegEx.new()
var _placeholder := RegEx.new()
var screens := {}


func _initialize() -> void:
	_missing.compile("<[a-z0-9_]+>")
	_placeholder.compile("\\{[a-z_]+\\}")
	Engine.time_scale = 6.0
	for a in OS.get_cmdline_user_args():
		if a == "--phone":
			size_px = Vector2i(360, 740)
			phone = true
		elif a == "--landscape":
			size_px = Vector2i(844, 390)
			phone = true
	main = load("res://ui/main.tscn").instantiate()
	main.layout_override = "phone" if phone else "desktop"
	host = SubViewport.new()
	host.size = size_px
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


func _screen():
	var ps = main.find_child("PursuitScreen", true, false)
	return ps if ps and not ps.is_queued_for_deletion() else null


## Wait until the pursuit screen takes input (or the run ended).
func _ready(label: String, max_frames := 3000) -> bool:
	for i in range(max_frames):
		await process_frame
		var ps = _screen()
		if ps == null:
			return false
		if ps.run.status in ["won", "lost"]:
			return false
		var mg = ps.find_child("SightingGame", true, false)
		if mg and not mg.is_queued_for_deletion():
			return true
		var ch = ps.find_child("ActionChase", true, false)
		if ch and not ch.is_queued_for_deletion() and ch.running:
			return true
		if not ps.debug_busy():
			return true
	check(false, "%s: the pursuit screen never became ready" % label)
	return false


## Look at the current screen: texts complete, everything inside the viewport.
func _scan(label: String) -> void:
	await _frames(3)
	screens[main.screen] = true
	for n in main.find_children("*", "", true, false):
		if not (n is Label or n is Button):
			continue
		if n.is_queued_for_deletion() or not n.is_visible_in_tree():
			continue
		var t := str(n.text)
		if _missing.search(t) != null or _placeholder.search(t) != null:
			check(false, "%s: bad text '%s'" % [label, t])
	var vp := Vector2(size_px)
	var worst := ""
	for n in main.find_children("*", "Control", true, false):
		if n.is_queued_for_deletion() or not n.is_visible_in_tree() or n.get_viewport() != main.get_viewport():
			continue
		if _scrolled(n):
			continue
		var r: Rect2 = n.get_global_rect()
		if r.size.x <= 0.5 or r.size.y <= 0.5:
			continue
		var over_x: bool = r.position.x < -2.0 or r.end.x > vp.x + 2.0
		var over_y: bool = (not phone or main.screen == "pursuit") and (r.position.y < -2.0 or r.end.y > vp.y + 2.0)
		if over_x or over_y:
			worst = "%s '%s' %s" % [n.get_class(), str(n.get("text")).left(24) if n.get("text") != null else n.name, r]
			break
	check(worst == "", "%s: fits the %dx%d screen (%s)" % [label, size_px.x, size_px.y, worst])
	if not phone and DisplayServer.get_name() != "headless":
		var sc := 1.0
		for f in main.find_children("PageFit", "", true, false) + main.find_children("OverlayFit", "", true, false):
			if not f.is_queued_for_deletion() and f.is_visible_in_tree():
				sc = minf(sc, f.scale_used)
		check(sc >= 0.85, "%s: shown at %d%% (PC must fit at 85%% or more)" % [label, int(sc * 100)])


## Inside a scroll container (phone pages scroll vertically: only the width matters there).
func _scrolled(n: Node) -> bool:
	var p := n.get_parent()
	while p != null and p != main:
		if p is ScrollContainer:
			return true
		p = p.get_parent()
	return false


## Play the run on screen: answer right after `at` s (a wrong tap first every `wrong_every`
## rounds), win sightings, pick the culprit at the arrest (one wrong pick first if `miss`).
func _play(label: String, at := 1.0, wrong_every := 3, miss := true, max_rounds := 40) -> void:
	var rounds := 0
	var scanned_round := false
	var scanned_arrest := false
	var scanned_sight := false
	var scanned_action := false
	var scanned_message := false
	while rounds < max_rounds:
		if not await _ready(label):
			break
		var ps = _screen()
		var run = ps.run
		var mg = ps.find_child("SightingGame", true, false)
		if mg and not mg.is_queued_for_deletion():
			if not scanned_sight:
				await _scan(label + " sighting")
				scanned_sight = true
			for i in range(3):
				if is_instance_valid(mg):
					mg.hit()
			await _frames(4)
			continue
		var ch = ps.find_child("ActionChase", true, false)
		if ch and not ch.is_queued_for_deletion() and ch.running:
			if not scanned_action:
				await _scan(label + " action chase")
				scanned_action = true
			ch._end(true)
			await _frames(4)
			continue
		if run.status == "arrest":
			if not scanned_arrest:
				await _scan(label + " arrest")
				scanned_arrest = true
			if miss:
				var wrong_s: String = run.lineup.filter(func(s): return s != run.culprit)[0]
				var wb: Button = ps.find_child("Suspect_" + wrong_s, true, false)
				check(wb != null, "%s: wrong suspect button" % label)
				if wb:
					wb.pressed.emit()
				await _frames(2)
			var cb: Button = ps.find_child("Suspect_" + run.culprit, true, false)
			check(cb != null, "%s: culprit button in the line-up" % label)
			if cb:
				cb.pressed.emit()
			break
		if run.status != "playing":
			await _frames(2)
			continue
		# A round: let some clues arrive, maybe a wrong tap, then the right city.
		var t0: float = run.t
		while run.status == "playing" and run.t < t0 + at:
			await process_frame
		if not scanned_round:
			await _scan(label + " round")
			scanned_round = true
		if run.current().get("type") == "wiretap" and not scanned_message:
			while run.status == "playing" and run.t < 5.5:   # all three lines out
				await process_frame
			await _scan(label + " message round")
			scanned_message = true
		if wrong_every > 0 and rounds % wrong_every == wrong_every - 1:
			var wbtn: Button = ps.debug_option(false)
			check(wbtn != null, "%s: a wrong option to tap" % label)
			if wbtn:
				wbtn.pressed.emit()
				check(wbtn.disabled, "%s: a wrong option is struck out" % label)
			await _frames(2)
		var right: Button = ps.debug_option(true)
		check(right != null, "%s: the right destination is on screen" % label)
		if right == null:
			break
		right.pressed.emit()
		rounds += 1
		await _frames(2)
	# Results screen
	for i in range(3000):
		await process_frame
		if main.screen == "presults":
			break
	check(main.screen == "presults", "%s: ends on the results screen (%s)" % [label, main.screen])
	await _scan(label + " results")


func _run() -> void:
	await _frames(3)
	main.progress.path = "user://pursuit_flows_progress.json"
	main.progress.load_file()
	main.progress.flags = {"pursuit_tutorial_done": true}
	main.progress.pstars = {}
	main.progress.pbest = {}
	main.progress.postcards = []
	main.progress.gallery = []
	main.show_menu()
	await _scan("home")
	for b in ["PlayButton", "CasesButton", "DailyButton", "EndlessButton", "CollectionButton", "FugitiveButton", "HowtoButton"]:
		check(main._find(b) != null, "home: %s on screen" % b)
	main.show_cases()
	await _scan("cases")
	main.show_howto()
	await _scan("how to play")
	main.show_collection()
	await _scan("collection (empty)")
	# Every case of the campaign, in order, through the UI.
	var ids: Array = main.data.cases.keys()
	ids.sort()
	for cid in ids:
		main.start_pursuit("case", cid)
		await _play(cid, 1.0, 3, int(main.data.cases[cid]["number"]) % 2 == 0)
		check(main.prun.leg == main.prun.legs.size(), "%s: every city played (%d of %d)" % [cid, main.prun.leg, main.prun.legs.size()])
		check(main.prun.status == "won", "%s: won through the UI (%s, d %.0f)" % [cid, main.prun.status, main.prun.d])
		check(main.progress.p_stars(cid) >= 1, "%s: stars saved" % cid)
		check(main._find("RetryButton") != null and main._find("MenuButton") != null, "%s: retry and menu on the results" % cid)
		if cid != ids[-1]:
			check(main._find("NextButton") != null, "%s: next case offered" % cid)
	check(main.progress.gallery.size() >= 10, "thieves collected (%d)" % main.progress.gallery.size())
	check(main.progress.postcards.size() >= 20, "postcards collected (%d)" % main.progress.postcards.size())
	main.show_collection()
	await _scan("collection (full)")
	main.show_menu()
	await _scan("home after the campaign")
	# Daily case: twice the same day keeps the streak at 1.
	main.progress.daily_won = ""
	main.progress.daily_streak = 0
	(main._find("DailyButton") as Button).pressed.emit()
	await _play("daily", 1.0, 0, false)
	check(main.prun.mode == "daily" and main.prun.status == "won", "daily: won")
	check(main.progress.daily_streak == 1, "daily: streak 1 after the first win (%d)" % main.progress.daily_streak)
	var first_legs: String = str(main.prun.legs.map(func(l): return l["to"]))
	(main._find("RetryButton") as Button).pressed.emit()
	await _play("daily again", 1.0, 0, false)
	check(str(main.prun.legs.map(func(l): return l["to"])) == first_legs, "daily: the same case all day")
	check(main.progress.daily_streak == 1, "daily: replaying the same day doesn't grow the streak")
	# Endless: a few cities, then let the thief go.
	main.show_menu()
	await _frames(3)
	(main._find("EndlessButton") as Button).pressed.emit()
	for k in range(6):
		if not await _ready("endless"):
			break
		var ps = _screen()
		var mg = ps.find_child("SightingGame", true, false)
		if mg:
			for i in range(3):
				mg.hit()
			await _frames(4)
			continue
		var ch2 = ps.find_child("ActionChase", true, false)
		if ch2 and ch2.running:
			ch2._end(false)
			await _frames(4)
			continue
		if k == 1:
			await _scan("endless round")
		ps.debug_option(true).pressed.emit()
		await _frames(3)
	if await _ready("endless"):
		_screen().run.d = 99.9
	for i in range(3000):
		await process_frame
		if main.screen == "presults":
			break
	check(main.screen == "presults" and main.prun.mode == "endless", "endless: an escape ends the run")
	check(main.progress.endless_best > 0 and main.progress.endless_cities >= 3, "endless: best score and cities saved (%d, %d)" % [main.progress.endless_best, main.progress.endless_cities])
	await _scan("endless results")
	# Pause: resume, restart, quit.
	main.start_pursuit("case", "case_02")
	await _ready("pause")
	var ps2 = _screen()
	(ps2.find_child("PauseButton", true, false) as Button).pressed.emit()
	await _frames(3)
	var t_paused: float = ps2.run.t
	await _frames(20)
	check(is_equal_approx(ps2.run.t, t_paused), "pause: the clock stops")
	await _scan("pause menu")
	var snd: Button = ps2.find_child("PauseSound", true, false)
	check(snd != null, "pause: a sound switch")
	if snd:
		var was: bool = main.Sfx.muted
		snd.pressed.emit()
		check(main.Sfx.muted != was, "pause: the sound switch works")
		snd.pressed.emit()
	(ps2.find_child("ResumeButton", true, false) as Button).pressed.emit()
	await _frames(20)
	check(ps2.run.t > t_paused, "resume: the clock runs again")
	if not phone:
		# PC keys: a number picks a destination, Esc pauses.
		await _ready("keys")
		var lg: Dictionary = ps2.run.current()
		var idx: int = (lg["options"] as Array).find(lg["to"])
		var leg_before: int = ps2.run.leg
		var ev := InputEventKey.new()
		ev.keycode = KEY_1 + idx
		ev.pressed = true
		host.push_input(ev, true)
		await _frames(3)
		check(ps2.run.leg == leg_before + 1, "keys: pressing %d picks that destination" % (idx + 1))
		await _ready("keys esc")
		var esc_ev := InputEventKey.new()
		esc_ev.keycode = KEY_ESCAPE
		esc_ev.pressed = true
		host.push_input(esc_ev, true)
		await _frames(3)
		check(ps2.find_child("PauseMenu", true, false) != null, "keys: Esc pauses")
	else:
		(ps2.find_child("PauseButton", true, false) as Button).pressed.emit()
		await _frames(3)
	(ps2.find_child("RestartButton", true, false) as Button).pressed.emit()
	await _frames(5)
	check(_screen() != null and _screen() != ps2 and _screen().run.leg == 0, "restart: a fresh run")
	await _ready("quit")
	(_screen().find_child("PauseButton", true, false) as Button).pressed.emit()
	await _frames(3)
	(_screen().find_child("QuitButton", true, false) as Button).pressed.emit()
	await _frames(5)
	check(main.screen == "menu", "quit: back to the menu")
	# Language: the run screen in the other language
	main.loc.toggle()
	main.start_pursuit("case", "case_03")
	await _ready("other language")
	await _scan("round (other language)")
	main.loc.toggle()
	main.show_menu()
	print("Pursuit flows%s: %d checks, %d failed, screens %s" % [" (%dx%d)" % [size_px.x, size_px.y] if phone else "", checks, failures, screens.keys()])
	quit(1 if failures > 0 else 0)
