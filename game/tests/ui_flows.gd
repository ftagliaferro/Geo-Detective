## Exhaustive UI flow test (headless). Drives the real screens and buttons of main.gd:
##  * every case and every escape, every leg: presses every suggested country chip and
##    every city button, checks the pin, the "fly" button and the city it would land in;
##  * plays every case and escape to the end through the UI (investigate all spots,
##    travel by chip, board, warrant, chase, results, next case unlocked);
##  * on every screen, in both languages, scans all visible text for missing strings
##    ("<key>") or unfilled placeholders ("{name}");
##  * with -- --phone / --landscape: same run in the phone layout (360x740 / 844x390),
##    plus on every screen nothing may stick out past the screen edge, and a touch test
##    (dragging on a button scrolls the page without pressing it; a tap presses it).
## Any failed check or script error makes the process exit with code 1.
## Run:  godot --headless --path game --script res://tests/ui_flows.gd [-- --phone|--landscape]
extends SceneTree

const Geo = preload("res://core/geo.gd")
const CaseState = preload("res://core/case_state.gd")
const Evidence = preload("res://core/evidence.gd")

var main
var checks := 0
var objections := 0
var approaches := 0
var games := {}           # ADR-0022: reveal games played, by variant
var boards_solved := 0
var failures := 0
var _missing := RegEx.new()
var _placeholder := RegEx.new()
var _scanned := {}
var phone_size := Vector2i.ZERO   # set for --phone / --landscape
var host: SubViewport
var _one_screen_seen := 0
var _one_screen_bad := {}   # label -> first problems (PC layout)
var touch_index := 0   # Android numbers fingers 0, 1, 2; iOS Safari uses big arbitrary ids


func _initialize() -> void:
	_missing.compile("<[a-z0-9_]+>")
	_placeholder.compile("\\{[a-z_]+\\}")
	Engine.time_scale = 12.0
	for a in OS.get_cmdline_user_args():
		if a == "--phone":
			phone_size = Vector2i(360, 740)   # small Android phone; bigger ones only have more room
		elif a == "--landscape":
			phone_size = Vector2i(844, 390)
	main = load("res://ui/main.tscn").instantiate()
	if phone_size != Vector2i.ZERO:
		# A fixed-size viewport stands in for the phone screen.
		main.layout_override = "phone"
		host = SubViewport.new()
		host.size = phone_size
		host.gui_disable_input = false
		root.add_child(host)
		host.add_child(main)
	else:
		# PC: a real 1280x720 window (headless would otherwise be square and hide overflow).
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


# ------------------------------------------------------------------ helpers

func _frames(n: int) -> void:
	for i in range(n):
		await process_frame


func _flight_time(city: String) -> String:
	for f in main.state.leg().get("board", []):
		if f["city"] == city:
			return f["time"]
	return ""


func _overlay_child() -> Node:
	for i in range(main.overlay_center.get_child_count() - 1, -1, -1):
		var n: Node = main.overlay_center.get_child(i)
		if not n.is_queued_for_deletion():
			return n
	return null


func _finish_overlay(n: Node) -> void:
	if n.has_meta("done_signal"):            # the gang's package
		n.get_meta("done_signal").pressed.emit()
	elif n.has_signal("found"):                # hotel room: search every place that hides something
		for sp in main.state.room():
			n.search(sp)
			n.debug_finish()
		n.closed.emit()
	elif n.has_method("present"):          # witness: how they paid + where; catch a lie
		if n.get("style") == "kiosk" and n._approach_pending():
			# ADR-0022: win the kiosk seller over (every other time on purpose: right or wrong).
			var mood: String = main.state.witness_mood()
			approaches += 1
			if approaches % 2 == 0:
				mood = Evidence.MOODS[(Evidence.MOODS.find(mood) + 1) % 3]
			var before: int = main.state.questions_left()
			n._find_approach(mood).pressed.emit()
			check(main.state.questions_left() == before + (1 if approaches % 2 == 1 else 0), "kiosk approach changes the questions left")
			check(not n._approach_pending(), "the approach is one try")
		n.ask("pay")
		n.ask("where")
		var st = main.state
		if st.can_object() and st.visited["contact"].get("fake", false):
			var pts: String = st.visited["contact"]["points_to"]
			for it in st.found_items():
				if not Evidence.fits_code(main.data, it, main.data.cities[pts]["country_code"], _flight_time(pts)):
					n._show_objection()
					n.present(it["id"])
					objections += 1
					break
		n.closed.emit()
	elif n.has_method("debug_solve"):        # clue reveal mini-games
		var v := str(n.get("variant"))
		games[v] = int(games.get(v, 0)) + 1
		n.debug_solve()
		n.done.emit(true)
	elif n.has_method("hit"):              # sighting / checkpoint
		if n.kind == "sighting":
			for i in range(3):
				n.hit()
		else:
			n.debug_center_needle()
			n._try_pass()
	elif n.has_method("choose"):           # event card: first option
		n.choose(0)
	elif n.has_method("_finish"):          # cutscene / story scene
		n._finish()


## Let pending flights, cutscenes and mini-games finish (resolving every overlay).
func _settle(label: String, max_frames := 4000) -> void:
	var handled := {}
	var quiet := 0
	for i in range(max_frames):
		await process_frame
		var n := _overlay_child()
		if n != null:
			quiet = 0
			if not handled.has(n.get_instance_id()):
				handled[n.get_instance_id()] = true
				await process_frame
				# Cutscenes may end by themselves at any frame: re-check before each use.
				if is_instance_valid(n) and not n.is_queued_for_deletion():
					await _check_overlay(label, n)
				if is_instance_valid(n) and not n.is_queued_for_deletion():
					_finish_overlay(n)
			continue
		if main.busy or main.flying:
			quiet = 0
			continue
		quiet += 1
		if quiet >= 4:
			return
	check(false, "%s: UI did not settle (screen=%s)" % [label, main.screen])


func _wait_screen(label: String, screens: Array, max_frames := 4000) -> void:
	var handled := {}
	for i in range(max_frames):
		await process_frame
		var n := _overlay_child()
		if n != null and not handled.has(n.get_instance_id()):
			handled[n.get_instance_id()] = true
			await process_frame
			if is_instance_valid(n) and not n.is_queued_for_deletion():
				await _check_overlay(label, n)
			if is_instance_valid(n) and not n.is_queued_for_deletion():
				_finish_overlay(n)
		if main.screen in screens and _overlay_child() == null and not main.busy:
			return
	check(false, "%s: expected screen %s, got %s" % [label, screens, main.screen])


func _all(of_type: String) -> Array:
	var out: Array = []
	for n in main.find_children("*", of_type, true, false):
		if not n.is_queued_for_deletion() and n.is_visible_in_tree():
			out.append(n)
	return out


func _button(text: String) -> Button:
	for b in _all("Button"):
		if b.text.strip_edges() == text:
			return b
	return null


func _press(label: String, text: String) -> bool:
	var b := _button(text)
	check(b != null, "%s: button '%s' exists on %s" % [label, text, main.screen])
	if b == null:
		return false
	check(not b.disabled, "%s: button '%s' is enabled" % [label, text])
	if b.disabled:
		return false
	b.pressed.emit()
	return true


## Scan the current screen (and overlay) for missing strings in both languages.
func _scan(label: String) -> void:
	for pass_i in range(2):
		await process_frame
		var key: String = main.screen + "/" + main.loc.lang
		var texts: Array = []
		for n in _all("Label") + _all("Button") + _all("RichTextLabel"):
			texts.append(str(n.text))
		for n in main.find_children("*", "Label3D", true, false):
			texts.append(str(n.text))
		for t in texts:
			if _missing.search(t) != null or _placeholder.search(t) != null:
				check(false, "%s [%s]: bad text '%s'" % [label, key, t])
		if phone_size != Vector2i.ZERO:
			await _check_fits(label + " [" + key + "]")
		else:
			await _check_one_screen(label + " [" + key + "]")
		_scanned[key] = true
		if pass_i == 0:
			if main.screen in ["chase", "esc_chase"] or _overlay_child() != null:
				return   # don't rebuild live chases / overlays
			main.lang_btn.pressed.emit()
	main.lang_btn.pressed.emit()   # back to the original language
	await process_frame


## Phone layout: overlays (mini-games, events, cutscenes) must fit the screen width too.
func _check_overlay(label: String, n) -> void:   # untyped: the overlay may be freed meanwhile
	if not is_instance_valid(n):
		return
	if phone_size == Vector2i.ZERO:
		await _check_one_screen("%s overlay %s/%s" % [label, n.get_class(), n.get("kind")])
		return
	var what: String = "%s/%s/%s" % [n.get_class(), n.get("kind"), n.get("variant")]
	await _check_fits("%s overlay %s" % [label, what])


## PC layout (1280x720, the smallest a PC window gets: wider or taller windows only add
## room): everything on screen at once. No visible control past the window edge and no
## list that would need scrolling (ADR-0016).
func _check_one_screen(label: String) -> void:
	if DisplayServer.get_name() == "headless":
		return   # headless text metrics are ~2x too tall: sizes only mean something rendered
	await process_frame
	await process_frame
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
			if content != null:
				var need: Vector2 = content.get_combined_minimum_size()
				if need.y > n.size.y + 2.0:
					problems.append("%s needs %.0f px of height, has %.0f" % [n.name, need.y, n.size.y])
			continue
		var r: Rect2 = n.get_global_rect()
		if r.size.x <= 0.0 or r.size.y <= 0.0 or _inside_clip(n):
			continue
		if r.end.y > vp.y + 2.0 or r.end.x > vp.x + 2.0 or r.position.y < -2.0 or r.position.x < -2.0:
			problems.append("%s '%s' at %s outside %s" % [n.get_class(), str(n.get("text")).left(24) if n.get("text") != null else n.name, r, vp])
	# How much the page (or overlay) had to shrink to fit (FitBox, ADR-0016).
	var sc := 1.0
	for f in main.find_children("PageFit", "", true, false) + main.find_children("OverlayFit", "", true, false):
		if not f.is_queued_for_deletion() and f.is_visible_in_tree():
			sc = minf(sc, f.scale_used)
	if sc < 0.85:
		problems.append("shown at %d%%" % int(sc * 100))
	_one_screen_seen += 1
	if not problems.is_empty():
		_one_screen_bad[label.split(" [")[0]] = problems.slice(0, 3)
	check(problems.is_empty(), "%s: fits one PC screen (%s)" % [label, "; ".join(problems.slice(0, 2))])


## Inside a control that clips its children (maps, globe frames): the parent's check covers it.
func _inside_clip(n: Control) -> bool:
	var p := n.get_parent()
	while p != null and p != main:
		if p is Control and (p as Control).clip_contents and not (p is ScrollContainer):
			return true
		p = p.get_parent()
	return false


## Phone layout: no visible control may extend past the left/right screen edge.
func _check_fits(label: String) -> void:
	await process_frame
	var w := float(phone_size.x)
	var worst := ""
	for n in main.find_children("*", "Control", true, false):
		if n.is_queued_for_deletion() or not n.is_visible_in_tree():
			continue
		var r: Rect2 = n.get_global_rect()
		if r.size.x <= 0.0:
			continue
		if r.position.x < -4.0 or r.end.x > w + 4.0:
			worst = "%s %s x=%.0f..%.0f" % [n.get_class(), str(n.get("text")).left(30) if n.get("text") != null else n.name, r.position.x, r.end.x]
			break
	check(worst == "", "%s: fits the %d px screen (%s)" % [label, phone_size.x, worst])


## Phone: a drag that starts on a button scrolls the page and does not press it;
## a tap on the same button presses it. Simulates the browser's touch + emulated mouse.
func _touch_check() -> void:
	var label := "touch (finger id %d)" % touch_index
	main.current_case = "case_02"   # no guide: nothing floats over the page
	main._start_case()
	await _settle(label + " story")
	main._accept_case()
	await _wait_screen(label, ["city"])
	await _frames(6)
	if main.coach.visible and main.coach._ok.visible:
		main.coach._ok.pressed.emit()   # a first-time tip: the player taps "Got it"
		await _frames(3)
	var sc: ScrollContainer = main.body.find_child("PageScroll", true, false)
	check(sc != null, "%s: city page scrolls on phones" % label)
	if sc == null:
		return
	var btn := main._find("Investigate_money") as Button
	check(btn != null, "%s: investigate button found" % label)
	if btn == null:
		return
	# Put the button in the upper part of the screen, with room left to scroll down.
	sc.scroll_vertical = maxi(0, sc.scroll_vertical + int(btn.get_global_rect().position.y - sc.get_global_rect().position.y) - 40)
	await _frames(3)
	var p: Vector2 = btn.get_global_rect().get_center()
	check(sc.get_global_rect().has_point(p), "%s: button on screen at %s" % [label, p])
	var before := sc.scroll_vertical
	_touch(p, true)
	for k in range(1, 9):
		await process_frame
		_drag(p + Vector2(0, 12.0 * k), Vector2(0, 12))
	await process_frame
	_touch(p + Vector2(0, 96), false)
	await _frames(4)
	check(sc.scroll_vertical < before - 40, "%s: drag scrolled the page (%d -> %d)" % [label, before, sc.scroll_vertical])
	check(not main.overlay.visible and not main.busy, "%s: drag did not press the button" % label)
	await _frames(30)   # let any fling settle
	var b2 := main._find("Investigate_money") as Button
	sc.scroll_vertical = maxi(0, sc.scroll_vertical + int(b2.get_global_rect().position.y - sc.get_global_rect().position.y) - 40)
	await _frames(3)
	var q: Vector2 = b2.get_global_rect().get_center()
	check(sc.get_global_rect().has_point(q), "%s: button on screen for the tap at %s" % [label, q])
	_touch(q, true)
	await process_frame
	_touch(q, false)
	await _frames(3)
	check(main.overlay.visible, "%s: a tap presses the button" % label)
	await _settle("touch tap")
	check(main.state.visited.has("money"), "%s: tap investigated" % label)


func _push(ev: InputEvent) -> void:
	host.push_input(ev, true)


## Browser order: emulated mouse event first, then the touch event.
func _touch(p: Vector2, pressed: bool) -> void:
	var mb := InputEventMouseButton.new()
	mb.device = InputEvent.DEVICE_ID_EMULATION
	mb.button_index = MOUSE_BUTTON_LEFT
	mb.pressed = pressed
	mb.position = p
	mb.global_position = p
	mb.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	_push(mb)
	var t := InputEventScreenTouch.new()
	t.index = touch_index
	t.pressed = pressed
	t.position = p
	_push(t)


func _drag(p: Vector2, rel: Vector2) -> void:
	var mm := InputEventMouseMotion.new()
	mm.device = InputEvent.DEVICE_ID_EMULATION
	mm.position = p
	mm.global_position = p
	mm.relative = rel
	mm.button_mask = MOUSE_BUTTON_MASK_LEFT
	_push(mm)
	var d := InputEventScreenDrag.new()
	d.index = touch_index
	d.position = p
	d.relative = rel
	_push(d)


func _city_name(id: String) -> String:
	return main.loc.t(main.data.cities[id]["name"])


func _country_name(code: String) -> String:
	return main.loc.t(main.data.countries[code]["name"])


func _fly_button() -> Button:
	var b := main._find("FlyButton") as Button
	return b if b else _button(main.loc.s("fly_here"))


## On a travel screen: press every chip and city button; check what each would do.
## Returns nothing; leaves the target country/city selected.
func _check_chips(label: String, codes: Array, here: String, target: String, fugitive: bool, also_hits: Array = []) -> void:
	var data = main.data
	var eliminated: bool = not fugitive and main.state.eliminated.has(main.state.stop)
	check(codes.size() == (2 if eliminated else 4), "%s: %d chips (got %s)" % [label, 2 if eliminated else 4, codes])
	check(main.data.cities[target]["country_code"] in codes, "%s: chips include destination" % label)
	for code in codes + [data.cities[target]["country_code"]]:   # target last: leaves it selected
		var chip := _button(_country_name(code))
		check(chip != null, "%s: chip %s shown" % [label, code])
		if chip == null:
			continue
		chip.pressed.emit()
		await process_frame
		var in_country: Array = data.cities.keys().filter(func(id): return data.cities[id]["country_code"] == code and id != here)
		in_country.sort()
		check(not in_country.is_empty(), "%s: chip %s has a city to fly to" % [label, code])
		if code == data.cities[target]["country_code"]:
			in_country.erase(target)
			in_country.append(target)   # target last
		for cid in in_country:
			if in_country.size() > 1:
				var cb := _button(_city_name(cid))
				check(cb != null, "%s: city button %s for %s" % [label, cid, code])
				if cb == null:
					continue
				cb.pressed.emit()
				await process_frame
			var p: Vector2 = main.esc_pin if fugitive else main.pin
			check(p != Vector2.INF, "%s: %s/%s sets the pin" % [label, code, cid])
			if p == Vector2.INF:
				continue
			check(main._city_at(p) == cid, "%s: pin for %s is on %s (got '%s')" % [label, code, cid, main._city_at(p)])
			var fly := _fly_button()
			check(fly != null and not fly.disabled, "%s: can fly to %s" % [label, cid])
			var st = main.esc if fugitive else main.state
			var r: Dictionary = st.resolve_pin(p.x, p.y)
			check(r["city"] == cid, "%s: choosing %s lands in %s" % [label, cid, r["city"]])
			check(bool(r["hit"]) == (cid == target or cid in also_hits), "%s: %s hit=%s, target %s" % [label, cid, r["hit"], target])


# ------------------------------------------------------------------ flows

## Places a careful player investigates: the clearest truthful where-clue and the money
## trail; every third city also the camera (with the trail cold) to cover that path.
func _ui_plan(st, i: int) -> Array:
	if st.is_final():
		return ["money", "wiretap"]
	if not st.on_trail():
		return []
	var best := ""
	for spot in ["wiretap", "contact"]:
		var c: Dictionary = st.peek(spot)
		if c.get("kind") == "dest" and not c.get("fake", false) and not st.is_burned(spot):
			if best == "" or int(c["tier"]) < int(st.peek(best)["tier"]):
				best = spot
	var out: Array = ["wiretap", "money"]
	if i % 2 == 1:
		out.append("contact")
	if i % 3 == 2:
		out.append("cctv")
	return out.filter(func(sp): return not st.is_burned(sp))


## Departures board: the evidence found here fits the real flight (and, from case 4, a
## careful reader can rule out the rest); pick it, check the almanac, cross out a decoy.
func _board_pick(label: String, target: String, also: Array) -> void:
	var st = main.state
	var flights: Array = st.board()
	var tf: Array = flights.filter(func(f): return f["city"] == target)
	check(tf.size() == 1, "%s: the destination is on the board" % label)
	if tf.is_empty():
		return
	var real: Array = st.found_items().filter(func(it): return not it.get("local", false))
	for it in real:
		check(Evidence.fits_flight(main.data, it, tf[0]), "%s: evidence %s fits the real flight" % [label, it["id"]])
	var planned: Array = (st.leg().get("items", []) as Array).map(func(it): return it["id"])
	var got_all: bool = planned.all(func(id): return real.any(func(it): return it["id"] == id))
	if not st.is_split_city() and not real.is_empty() and got_all:
		var fit: Array = flights.filter(func(f): return not f["cancelled"] and real.all(func(it): return Evidence.fits_flight(main.data, it, f)))
		check(fit.size() == 1, "%s: everything found narrows it to one flight (%d)" % [label, fit.size()])
		boards_solved += 1
	check(main._find("FoundHere") != null and main._find("Almanac") != null, "%s: evidence and almanac panels" % label)
	var decoys: Array = flights.filter(func(f): return f["city"] != target and not f["city"] in also and not f["cancelled"] and not f.get("back", false))
	if not decoys.is_empty():
		var x := main._find("Strike_" + str(decoys[0]["city"])) as Button
		check(x != null, "%s: cross-out button" % label)
		if x:
			x.pressed.emit()
			await process_frame
			check(main.board_struck.get(decoys[0]["city"], false), "%s: decoy crossed out" % label)
	var pick := main._find("Pick_" + target) as Button
	check(pick != null and not pick.disabled, "%s: flight to %s can be picked" % [label, target])
	if pick == null:
		return
	pick.pressed.emit()
	await process_frame
	var cname: String = _country_name(str(tf[0]["code"]))
	check(_all("Label").any(func(l): return l.text == cname and l.is_visible_in_tree()), "%s: almanac shows %s" % [label, cname])
	await _scan(label + " board")


func _play_case(cid: String, take_b := false, start := Callable()) -> void:
	var label := cid
	if start.is_valid():
		start.call()
		cid = main.current_case
		label = cid
	else:
		main.current_case = cid
		main.show_cases()
		await _scan(label + " cases")
		main._start_case()
	await _settle(label + " story intro")
	await _scan(label + " briefing")
	_press(label, main.loc.s("accept_case"))
	await _wait_screen(label + " heist", ["city"])
	var st = main.state
	var i := 0
	while st.status == "playing" and i < 20:
		label = "%s stop %d (%s)" % [cid, i, st.current]
		check(st.current == st.route()[st.stop] and st.stop == i, "%s: on the trail" % label)
		await _scan(label + " city")
		check(main._find("CityMap") != null, "%s: city map shown" % label)
		for spot in _ui_plan(st, i):
			var before: int = st.visited.size()
			check(main._find("Investigate_" + spot) != null, "%s: %s place has an investigate button" % [label, spot])
			main._investigate(spot)
			await _settle(label + " " + spot)
			check(st.visited.has(spot) and st.visited.size() == before + 1, "%s: %s investigated" % [label, spot])
			check(main.screen == "city", "%s: back on city after %s" % [label, spot])
		if st.status != "playing":
			check(false, "%s: ran out of time while investigating (%d/%d h)" % [label, st.hours_used, st.budget])
			return
		main.show_notebook()
		await _scan(label + " notebook")
		main.show_city()
		await process_frame
		if st.is_final():
			break
		_press(label, main.loc.s("travel"))
		await process_frame
		check(main.screen == "travel", "%s: travel screen" % label)
		await _scan(label + " travel")
		var target: String = st.route()[st.stop + 1]
		var also: Array = []
		if st.is_split_city():
			var b: String = st.case_def["route_b"][0]
			also = [b] if not take_b else [target]
			if take_b:
				target = b
		await _board_pick(label, target, also)
		var fb := _fly_button()
		check(fb != null and not fb.disabled, "%s: can board the flight" % label)
		if fb:
			fb.pressed.emit()
		await _wait_screen(label + " flight", ["city", "results"])
		check(main.last_flight.get("hit", false), "%s: flight hit the trail" % label)
		i += 1
		if st.status != "playing":
			check(false, "%s: case ended early (%s)" % [label, st.status])
			return
	label = cid + " final"
	check(st.is_final(), "%s: reached the final city" % label)
	if take_b:
		check(st.branch == "b", "%s: followed the second thief" % label)
	if st.objective == "recover":
		main.show_board()
		await _scan(label + " hideout board")
		main.show_city()
		await process_frame
		await _scan(label + " raid map")
		var raid := main._find("Raid_" + st.target_place) as Button
		check(raid != null, "%s: raid button for the hideout" % label)
		if raid == null:
			return
		raid.pressed.emit()
		await _wait_screen(label + " raid", ["results"])
	else:
		main.show_board()
		await _scan(label + " board")
		var culprit: String = st.culprit()
		for sid in main._gang_ids():
			if sid != culprit:
				main.crossed[sid] = true
		main.show_board()
		await process_frame
		_press(label, main.loc.s("issue_warrant_for", {"name": main.data.suspects[culprit]["name"]}))
		await process_frame
		check(st.warrant == culprit, "%s: warrant issued" % label)
		main.show_city()
		await process_frame
		_press(label, main.loc.s("rescue_button") if st.objective == "rescue" else main.loc.s("arrest"))
		await process_frame
		check(main.screen == "chase", "%s: chase screen" % label)
		await _scan(label + " chase")
		var chase: Node = null
		for n in main.body.find_children("*", "", true, false):
			if n.has_signal("finished") and n.has_method("start") and not n.is_queued_for_deletion():
				chase = n
		check(chase != null, "%s: chase view present" % label)
		if chase == null:
			return
		_press(label, main.loc.s("chase_start_rescue") if st.objective == "rescue" else main.loc.s("chase_start"))
		await _frames(3)
		chase.finished.emit(true)
		await _wait_screen(label + " arrest", ["results"])
	check(st.status == "won", "%s: case won (%s)" % [label, st.status])
	if main.data.cases.has(cid):
		check(main.progress.best(cid) >= 1, "%s: stars recorded" % label)
	await _settle(label + " story outro")
	await _scan(label + " results")


func _play_escape(eid: String) -> void:
	var label := eid
	main.current_escape = eid
	main.show_escapes()
	await _scan(label + " escapes")
	main._start_escape()
	await _scan(label + " briefing")
	_press(label, main.loc.s("start_escape"))
	await _wait_screen(label + " heist", ["esc_city"])
	var e = main.esc
	var route: Array = e.route()
	for i in range(route.size() - 1):
		label = "%s leg %d (%s)" % [eid, i, e.current]
		check(e.current == route[i] and e.stop == i, "%s: on the route" % label)
		await _scan(label + " city")
		main._escape_act("package")
		await _settle(label + " package")
		check(e.revealed.get(e.stop, {}).has("package"), "%s: package opened" % label)
		main.show_escape_city()
		await _scan(label + " city after package")
		check(main._find("Act_clean") != null, "%s: clean-up offered" % label)
		main._escape_act("clean")
		await _settle(label + " clean")
		main.show_escape_city()
		_press(label, main.loc.s("flee"))
		await process_frame
		check(main.screen == "esc_travel", "%s: flee screen" % label)
		await _scan(label + " travel")
		var board: Array = e.board()
		var left: Array = board.map(func(f): return f["city"])
		for it in e.package_items():
			var fits := Evidence.fits_list(main.data, it, board)
			left = left.filter(func(x): return x in fits)
		check(left == [route[i + 1]], "%s: the package names the safe house on the board (%s)" % [label, left])
		check(main._find("FoundHere") != null and main._find("Almanac") != null, "%s: package and almanac beside the board" % label)
		var pick := main._find("Pick_" + route[i + 1]) as Button
		check(pick != null, "%s: safe house flight on the board" % label)
		if pick:
			pick.pressed.emit()
			await process_frame
		var fb := _fly_button()
		check(fb != null and not fb.disabled, "%s: can take the flight" % label)
		if fb:
			fb.pressed.emit()
		await _wait_screen(label + " flight", ["esc_city", "esc_chase", "esc_results"])
		check(main.esc_flight.get("hit", false), "%s: the chosen flight stayed on route" % label)
		if main.screen == "esc_chase":
			await _scan(label + " chase")
			var chase: Node = null
			for n in main.body.find_children("*", "", true, false):
				if n.has_signal("finished") and n.has_method("start"):
					chase = n
			check(chase != null, "%s: escape chase view present" % label)
			_press(label, main.loc.s("esc_chase_start"))
			await _frames(3)
			chase.finished.emit(true)
			await _wait_screen(label + " chase end", ["esc_results"])
		if main.screen == "esc_results":
			break
	label = eid + " end"
	check(main.screen == "esc_results", "%s: results shown (%s)" % [label, main.screen])
	check(e.status == "escaped", "%s: escaped (%s)" % [label, e.status])
	await _scan(label + " results")


## A wrong chip lands in the chosen decoy city and the case can recover.
func _wrong_chip_recovers() -> void:
	seed(3)
	main.current_case = "case_04"
	main._start_case()
	main._accept_case()
	await _wait_screen("recover", ["city"])
	await _settle("recover start")
	var st = main.state
	main.show_travel()
	await process_frame
	var target: String = st.route()[1]
	var decoy := ""
	for f in st.board():
		if f["city"] != target and not f["cancelled"]:
			decoy = f["city"]
	(main._find("Pick_" + decoy) as Button).pressed.emit()
	await process_frame
	_fly_button().pressed.emit()
	await _wait_screen("recover flight", ["city"])
	check(st.current == decoy, "recover: landed where the decoy flight went (%s)" % st.current)
	check(not st.on_trail(), "recover: off the trail after a decoy")
	await _scan("recover cold city")
	main.show_travel()
	await process_frame
	check(main._find("Pick_" + st.route()[0]) != null, "recover: a flight back to the last city")
	check(main._find("Pick_" + decoy) == null, "recover: no flight to where you are")
	(main._find("Pick_" + target) as Button).pressed.emit()
	await process_frame
	_fly_button().pressed.emit()
	await _wait_screen("recover flight 2", ["city"])
	check(st.on_trail() and st.current == target, "recover: straight back on the trail")
	main.show_travel()
	await process_frame
	var fly := _fly_button()
	check(fly != null and fly.disabled, "no flight picked: boarding is disabled")


## First-time tips and story scenes: a tip shows on the screen that asked for it, is
## dropped (not marked as read) when the player moves on, and returns next time; a tap
## on a story line that is still typing shows it whole instead of skipping it.
func _tips_and_story() -> void:
	main.progress.flags.erase("tip_lead")
	main.current_case = "case_05"
	main._start_case()
	await _settle("tips: briefing")
	var sc: Node = null
	main._accept_case()
	await _settle("tips: case start")
	var st = main.state
	var c: Dictionary = main.data.cities[st.route()[1]]
	while not st.pending_event.is_empty():
		st.choose_event(0)
		if not st.pending_minigame.is_empty():
			st.resolve_event_minigame(true)
	st.travel_to_pin(c["lat"], c["lon"])
	st.pending_event = {}
	main._pending_tip = ""
	main.show_city()
	await _frames(4)
	check(main.coach.visible and main.coach.step_id == "tip_lead", "tips: lead tip shows on the city screen (%s)" % main.coach.step_id)
	main.show_notebook()
	await _frames(4)
	check(not main.coach.visible, "tips: an unread tip does not follow the player to another screen")
	check(not main.progress.flag("tip_lead"), "tips: a tip the player never saw is not marked as read")
	main.show_city()
	await _frames(4)
	check(main.coach.visible and main.coach.step_id == "tip_lead", "tips: the tip returns on the city screen")
	main._on_coach_ok()
	await _frames(2)
	check(not main.coach.visible and main.progress.flag("tip_lead"), "tips: 'Got it' closes it for good")
	main.show_city()
	await _frames(4)
	check(not main.coach.visible, "tips: a read tip stays away")
	# Story: tap while typing completes the line first.
	var Story = load("res://ui/story_scene.gd")
	sc = Story.new()
	main._show_overlay(sc)
	sc.setup([{"id": "nico", "name": "Nico", "text": "A fairly long line so that typing takes a while to finish."},
		{"id": "rivas", "name": "Rivas", "text": "Second line."}], "Next", "Start", "Skip")
	await _frames(2)
	sc.advance()
	check(sc.index == 0 and is_equal_approx(sc._line.visible_ratio, 1.0), "story: first tap shows the whole line")
	sc.advance()
	check(sc.index == 1, "story: second tap moves on")
	sc._finish()
	main._close_overlay()
	await _frames(2)


## Daily case, endless run and collection (ADR-0020), through the menu buttons.
func _extras() -> void:
	main.show_menu()
	await _scan("menu extras")
	check(main.extras_unlocked(), "extras open after the campaign")
	var daily := main._find("DailyButton") as Button
	check(daily != null and not daily.disabled, "daily case button enabled")
	var stars_before: int = main.progress.total_stars()
	seed(77)
	await _play_case("", false, func(): daily.pressed.emit())
	var today: String = main._today()
	check(main.state.case_def.get("kind") == "daily", "daily: a generated daily case was played")
	check(int(main.progress.daily.get(today, 0)) >= 1 and main.progress.streak_now(today) >= 1, "daily: result and streak recorded")
	check(main.progress.total_stars() == stars_before, "daily: campaign stars untouched")
	check(main.screen == "results" and _button(main.loc.s("collection_btn")) != null, "daily: results offer the collection")
	main.show_menu()
	await _scan("menu after daily")
	var db := main._find("DailyButton") as Button
	check(db != null and db.text == main.loc.s("daily_done"), "menu shows today's case as done")
	var endless := main._find("EndlessButton") as Button
	check(endless != null and not endless.disabled, "endless button enabled")
	seed(78)
	await _play_case("", false, func(): endless.pressed.emit())
	check(main.state.case_def.get("kind") == "endless" and int(main.endless_run.get("solved", 0)) == 1, "endless: first case solved")
	var nxt := main._find("EndlessNext") as Button
	check(nxt != null, "endless: next case button")
	if nxt:
		var n1: int = int(main.state.case_def["number"])
		seed(79)
		await _play_case("", false, func(): nxt.pressed.emit())
		check(int(main.endless_run.get("solved", 0)) == 2 and int(main.state.case_def["number"]) > n1, "endless: second, harder case solved")
		check(main.progress.endless_best >= 2, "endless: record kept")
	main.show_collection()
	await _scan("collection postcards")
	var got: Array = main.progress.postcards
	check(got.size() >= 6, "collection: postcards collected (%d)" % got.size())
	for c in got:
		check(main._find("Postcard_" + c) != null, "collection: postcard for %s" % c)
	var tb := main._find("Tab_thieves") as Button
	check(tb != null, "collection: thieves tab")
	if tb:
		tb.pressed.emit()
		await process_frame
		await _scan("collection thieves")
		for t in main.progress.caught:
			check(main._find("Thief_" + t) != null, "collection: card for %s" % t)
		check(main.progress.caught.size() >= 3, "collection: thieves caught")
	main.collection_tab = "postcards"


func _run() -> void:
	await process_frame
	main.progress.path = "user://ui_flows_progress.json"
	main.progress.stars = {}
	main.show_menu()
	await _scan("menu")
	main.show_howto()
	await _scan("howto")
	var cases: Array = main.data.cases.keys()
	cases.sort()
	for cid in cases:
		seed(hash(cid))
		await _play_case(cid)
		if main.data.cases[cid].get("objective") == "split":
			seed(hash(cid) + 1)
			await _play_case(cid, true)
	var escapes: Array = main.data.escapes.keys()
	escapes.sort()
	for eid in escapes:
		seed(hash(eid))
		await _play_escape(eid)
	await _extras()
	await _wrong_chip_recovers()
	await _tips_and_story()
	if phone_size != Vector2i.ZERO:
		for id in [0, 1837465291]:   # Android-style, then iOS-style finger id
			touch_index = id
			await _touch_check()
	main.show_menu()
	await _scan("menu end")
	if phone_size == Vector2i.ZERO and DisplayServer.get_name() != "headless":
		print("PC one-screen check: %d screens checked, %d kinds too big" % [_one_screen_seen, _one_screen_bad.size()])
		for k in _one_screen_bad:
			print("  TOO BIG: %s -> %s" % [k, _one_screen_bad[k]])
	print("boards solved by evidence: %d, objections won: %d" % [boards_solved, objections])
	print("kiosk approaches: %d, reveal games: %s" % [approaches, games])
	for v in ["lens", "tiles", "post", "order", "pawn", "courier"]:
		check(int(games.get(v, 0)) > 0, "the %s game was played" % v)
	check(approaches > 0, "a kiosk witness was approached")
	print("UI flows%s: %d checks, %d failed, screens scanned: %s" % [" (%dx%d)" % [phone_size.x, phone_size.y] if phone_size != Vector2i.ZERO else "", checks, failures, _scanned.keys().size()])
	quit(1 if failures > 0 else 0)
