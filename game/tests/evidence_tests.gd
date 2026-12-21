## Evidence fairness (ADR-0019):  godot --headless --path game --script res://tests/evidence_tests.gd
## For every case, branch and many seeds: the departures board, the evidence, the room and
## the witness follow the rules, and a bot that only reads evidence finds every destination.
extends SceneTree

const GameData = preload("res://core/game_data.gd")
const CaseState = preload("res://core/case_state.gd")
const Evidence = preload("res://core/evidence.gd")
const CaseGen = preload("res://core/case_gen.gd")

const SEEDS := 40

var passed := 0
var failed := 0
var fail_lines := {}
var data
var stats := {"legs": 0, "single_fit": 0, "items": 0, "tickets": 0, "witness_items": 0, "local": 0, "forged": 0, "refutable": 0}


func _init() -> void:
	data = GameData.new()
	data.load_all()
	# Generated cases (ADR-0020): 28 daily cases and two endless runs.
	for d in range(28):
		var date := Time.get_date_string_from_unix_time(1797465600 + d * 86400)
		var dc: Dictionary = CaseGen.daily(data, date)
		data.generated[dc["id"]] = dc
	for run in [11, 23]:
		for lv in range(1, 14):
			var ec: Dictionary = CaseGen.endless(data, lv, run)
			data.generated[ec["id"]] = ec
	for m in get_method_list():
		var n: String = m["name"]
		if n.begins_with("test_"):
			call(n)
	print(stats)
	print(fail_lines)
	print("\n%d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func check(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		var key := msg.get_slice("|", 0)
		fail_lines[key] = int(fail_lines.get(key, 0)) + 1
		if int(fail_lines[key]) <= 3:
			print("FAIL: " + msg)


func _case_ids() -> Array:
	var ids: Array = data.cases.keys()
	ids.sort()
	var gen: Array = data.generated.keys()
	gen.sort()
	return ids + gen


func _seeds(cid: String) -> int:
	return SEEDS if data.cases.has(cid) else 8


func _legs(s) -> Array:
	# [plan entry, here city, targets]
	var out: Array = []
	var r: Array = s.case_def["route"]
	for i in range(r.size() - 1):
		var p: Dictionary = s.plan[i]
		var targets: Array = [r[i + 1]]
		if p.get("split", false):
			targets = [r[i + 1], s.case_def["route_b"][0]]
		out.append([p, r[i], targets])
	if s.objective == "split":
		var full: Array = r.slice(0, s.split_at() + 1) + (s.case_def["route_b"] as Array)
		for k in range(s.plan_b.size()):
			var i: int = s.split_at() + 1 + k
			if i < full.size() - 1:
				out.append([s.plan_b[k], full[i], [full[i + 1]]])
	return out


func test_legs_follow_the_rules() -> void:
	for cid in _case_ids():
		for sd in range(1, _seeds(cid) + 1):
			var s = CaseState.new(data, cid, sd * 7919)
			var n: int = s.case_number()
			var lv: int = Evidence.level(n)
			for lg in _legs(s):
				var p: Dictionary = lg[0]
				var here: String = lg[1]
				var targets: Array = lg[2]
				var tag := "%s/%d %s" % [cid, sd, here]
				check(p.has("ev"), "leg has evidence | " + tag)
				if not p.has("ev"):
					continue
				stats["legs"] += 1
				var ev: Dictionary = p["ev"]
				var board: Array = ev["board"]
				var cities: Array = board.map(func(f): return f["city"])
				var times: Array = board.map(func(f): return f["time"])
				check(board.size() == Evidence.board_size(n, p.get("sea", false)), "board size | %s %d" % [tag, board.size()])
				for t in targets:
					check(t in cities, "target on board | " + tag)
				check(not here in cities, "no flight to here | " + tag)
				var uc := {}
				var ut := {}
				var codes := {}
				for f in board:
					uc[f["city"]] = true
					ut[f["time"]] = true
					codes[f["code"]] = true
				check(uc.size() == board.size() and ut.size() == board.size() and codes.size() == board.size(), "unique cities, times, countries | " + tag)
				for c in p.get("suggest", []):
					check(codes.has(c), "analyst countries on board | " + tag)
				# Lies point at cities on the board.
				for spot in ["wiretap", "contact"]:
					if p[spot].get("fake", false):
						check(p[spot]["points_to"] in cities, "forged clue's city on board | " + tag)
				if p["cctv"].get("double", false):
					check(p["cctv"]["city"] in cities, "body double's city on board | " + tag)
				var items: Array = ev["items"]
				if targets.size() == 1:
					check(not items.is_empty(), "single-target leg has evidence | " + tag)
					var remaining: Array = cities.duplicate()
					for it in items:
						stats["items"] += 1
						if it["cat"] == "time":
							stats["tickets"] += 1
						var fits := Evidence.fits_list(data, it, board)
						check(targets[0] in fits, "evidence fits the destination | %s %s" % [tag, it])
						if lv >= 2:
							check(fits.size() >= 2, "from case 4 each piece alone is ambiguous | %s %s" % [tag, it])
						remaining = remaining.filter(func(x): return x in fits)
					check(remaining == [targets[0]], "all evidence together names the destination | %s %s" % [tag, remaining])
					if remaining.size() == 1:
						stats["single_fit"] += 1
				else:
					check(items.is_empty(), "split city: text clues only | " + tag)
				# Local things are true about where you are.
				var here_code: String = data.cities[here]["country_code"]
				for it in ev["local"]:
					stats["local"] += 1
					check(Evidence.fits_code(data, it, here_code), "local evidence is true here | " + tag)
					check(it.get("local", false), "local flagged | " + tag)
				check(lv >= 2 or (ev["local"] as Array).is_empty(), "no traps in cases 1-3 | " + tag)
				# Room and witness: every real item is findable.
				var room: Dictionary = ev["room"]
				check(room.size() <= Evidence.LOOKS, "contentful places <= looks | %s %d" % [tag, room.size()])
				var pads: Array = room.values().filter(func(c): return c["type"] == "notepad")
				check(pads.size() == 1, "one notepad | " + tag)
				var in_room: Array = []
				var scene: String = ev.get("scene", "")
				check(scene in Evidence.SCENES, "room scene valid | " + tag)
				check(scene != "boat" or str(data.cities[here].get("water", "none")) != "none", "boats only by the water | " + tag)
				stats["scene_" + scene] = stats.get("scene_" + scene, 0) + 1
				for spot in room:
					check(spot in Evidence.SCENE_SPOTS.get(scene, []), "room spot valid | " + tag)
					if room[spot]["type"] == "notepad":
						check(spot in Evidence.SECRET_SPOTS[scene], "message in a secret place | " + tag)
					if room[spot]["type"] == "item":
						in_room.append(room[spot]["id"])
				var pay: String = ev["witness"]["pay"]
				if pay != "" and not pay.begins_with("l"):
					stats["witness_items"] += 1
				for it in items:
					check(it["id"] in in_room or it["id"] == pay, "every clue in the room or with the witness | %s %s" % [tag, it["id"]])
				# A lie can be refuted with something found this city.
				if p["contact"].get("fake", false):
					stats["forged"] += 1
					var city: String = p["contact"]["points_to"]
					var ft := ""
					for f in board:
						if f["city"] == city:
							ft = f["time"]
					var refute := items.filter(func(it): return not Evidence.fits_code(data, it, data.cities[city]["country_code"], ft))
					check(not refute.is_empty(), "forged witness can be refuted | " + tag)
					if not refute.is_empty():
						stats["refutable"] += 1


## Play every case by evidence alone: search only places that hold something, ask how
## they paid, keep the flights that fit everything, fly. Never a wrong flight.
func test_evidence_bot_never_misses() -> void:
	for cid in _case_ids():
		for sd in range(1, 11):
			for br in ["a", "b"]:
				var s = CaseState.new(data, cid, sd * 104729)
				if br == "b" and s.objective != "split":
					continue
				var guard := 0
				while s.can_travel() and guard < 30:
					guard += 1
					if not s.pending_event.is_empty():
						s.choose_event(0)
						if not s.pending_minigame.is_empty():
							s.resolve_event_minigame(true)
						continue
					s.free_next = true
					s.visit("wiretap")
					s.free_next = true
					s.visit("contact")
					for spot in s.room():
						s.search(spot)
					s.ask("pay")
					var board: Array = s.board().filter(func(f): return not f["cancelled"])
					var dest := ""
					if s.is_split_city():
						var want: String = s.case_def["route_b"][0] if br == "b" else s.case_def["route"][s.stop + 1]
						dest = want
					else:
						var fits: Array = board
						for it in s.found_items().filter(func(i): return not i.get("local", false)):
							fits = fits.filter(func(f): return Evidence.fits_flight(data, it, f))
						check(fits.size() == 1, "evidence bot: one flight fits | %s/%d stop %d: %s" % [cid, sd, s.stop, fits.map(func(f): return f["city"])])
						if fits.is_empty():
							break
						dest = fits[0]["city"]
					var r: Dictionary = s.travel_to_city(dest)
					check(r.get("hit", false), "evidence bot: flight hits | %s/%d %s" % [cid, sd, dest])
					if not r.get("hit", false):
						break
				check(s.is_final() or s.status != "playing", "evidence bot reaches the final city | %s/%d/%s" % [cid, sd, br])
				check(s.misses == 0, "evidence bot: no wrong flights | %s/%d" % [cid, sd])


func test_search_and_questions_limits() -> void:
	var s = CaseState.new(data, "case_05", 12345)
	check(s.search("bed").is_empty(), "no searching before entering the room")
	s.visit("wiretap")
	var spots: Array = (Evidence.SCENE_SPOTS[s.room_scene()] as Array).duplicate()
	check(s.search("not_a_place").is_empty(), "unknown places can't be searched")
	var got := 0
	for spot in spots:
		if not s.search(spot).is_empty():
			got += 1
	check(got == Evidence.LOOKS, "looks are limited (%d)" % got)
	check(s.search(spots[0]).is_empty(), "a place is searched once")
	check(s.ask("where").is_empty(), "no questions before sitting with the witness")
	s.visit("contact")
	check(not s.ask("where").is_empty(), "ask where")
	check(not s.ask("look").is_empty(), "ask look")
	check(s.ask("pay").is_empty(), "two questions only")
	var b = CaseState.new(data, "case_05", 12345, ["book"])
	b.visit("contact")
	b.ask("where")
	b.ask("look")
	check(not b.ask("pay").is_empty(), "contact book: a third question")
	# Travel resets the room and the witness.
	var t = CaseState.new(data, "case_01", 1)
	t.visit("wiretap")
	t.search("desk")
	t.travel_to_city(t.route()[1])
	check(t.searched.is_empty() and t.asked.is_empty(), "travel resets searches and questions")


func test_objections() -> void:
	var right := 0
	var wrong := 0
	for cid in _case_ids():
		for sd in range(1, _seeds(cid) + 1):
			var s = CaseState.new(data, cid, sd * 7919)
			for i in range(s.plan.size() - 1):
				var p: Dictionary = s.plan[i]
				if not p["contact"].get("fake", false) or s.stop != i or not s.on_trail():
					continue
			# Find the first city with a lying witness and walk there along the trail.
			var lie := -1
			for i in range(s.plan.size() - 1):
				if s.plan[i]["contact"].get("fake", false) and not s.plan[i].get("split", false):
					lie = i
					break
			if lie < 0:
				continue
			while s.stop < lie and s.status == "playing":
				while not s.pending_event.is_empty():
					s.choose_event(0)
					if not s.pending_minigame.is_empty():
						s.resolve_event_minigame(true)
				s.travel_to_city(s.route()[s.stop + 1])
			while not s.pending_event.is_empty():
				s.choose_event(0)
				if not s.pending_minigame.is_empty():
					s.resolve_event_minigame(true)
			if s.status != "playing" or s.stop != lie or not s.visited.is_empty():
				continue
			if not s.plan_at(s.stop)["contact"].get("fake", false):
				continue   # a reaction replaced it
			s.free_next = true
			s.visit("wiretap")
			for spot in s.room():
				s.search(spot)
			s.visit("contact")
			s.ask("where")
			s.ask("pay")
			check(s.can_object(), "can object to a lie | %s/%d" % [cid, sd])
			var pts: String = s.visited["contact"]["points_to"]
			var bad := ""
			var good := ""
			var ft := ""
			for f in s.leg()["board"]:
				if f["city"] == pts:
					ft = f["time"]
			for it in s.found_items():
				if Evidence.fits_code(data, it, data.cities[pts]["country_code"], ft):
					bad = it["id"]
				else:
					good = it["id"]
			var h0: int = s.hours_used
			if good != "":
				var r: Dictionary = s.object(good)
				check(r.get("right", false), "refuting evidence wins the objection | %s/%d" % [cid, sd])
				check(s.hours_used == maxi(0, h0 - 1), "objection gives 1 h back")
				check(s.visited["contact"].get("confessed", false) and not s.visited["contact"].get("fake", false), "the witness tells the truth")
				check(not s.can_object(), "one objection per city")
				right += 1
			elif bad != "":
				var r2: Dictionary = s.object(bad)
				check(not r2.get("right", true), "non-refuting evidence loses")
				check(s.hours_used == h0 + 1, "wrong objection costs 1 h")
				wrong += 1
	check(right > 5, "objections exercised (%d right, %d wrong)" % [right, wrong])
	# Objecting to an honest witness always fails.
	var h = CaseState.new(data, "case_02", 3)
	h.free_next = true
	h.visit("wiretap")
	for spot in h.room():
		h.search(spot)
	h.visit("contact")
	h.ask("where")
	if not h.visited["contact"].get("fake", false) and not h.found_items().is_empty():
		var r3: Dictionary = h.object(h.found_items()[0]["id"])
		check(not r3.get("right", true), "an honest witness can't be broken")


func test_board_off_trail_and_cancellations() -> void:
	var s = CaseState.new(data, "case_06", 99)
	while not s.pending_event.is_empty():
		s.choose_event(0)
	var decoys: Array = s.board().filter(func(f): return f["city"] != s.route()[1])
	s.travel_to_city(decoys[0]["city"])
	check(not s.on_trail(), "a decoy flight lands off the trail")
	var b: Array = s.board()
	check(b.any(func(f): return f.get("back", false) and f["city"] == s.route()[0]), "off the trail: a flight back")
	check(b.any(func(f): return f["city"] == s.route()[1]), "off the trail: the real destination is still listed")
	check(not b.any(func(f): return f["city"] == s.current), "no flight to where you are")
	s.travel_to_city(s.route()[1])
	check(s.on_trail() and s.stop == 1, "recover straight to the next city")
	# Interpol contact cancels two decoys, never the destination.
	var g = CaseState.new(data, "case_06", 5, ["interpol"])
	g.use_gadget("interpol")
	var bb: Array = g.board()
	var cancelled: Array = bb.filter(func(f): return f["cancelled"])
	check(cancelled.size() == 2, "two flights cancelled (%d)" % cancelled.size())
	check(not cancelled.any(func(f): return f["city"] == g.route()[1]), "the destination is never cancelled")


## ADR-0021: where the thief slept changes from city to city.
func test_room_scenes_vary() -> void:
	for cid in _case_ids():
		for sd in range(1, 6):
			var s = CaseState.new(data, cid, sd * 7919)
			var r: Array = s.case_def["route"]
			var seen: Array = []
			for i in range(r.size() - 1):
				var p: Dictionary = s.plan[i]
				if not p.has("ev"):
					continue
				var sc: String = p["ev"]["scene"]
				if seen.size() >= 1:
					check(sc != seen[-1], "two cities in a row never share a place | %s/%d %d" % [cid, sd, i])
				if seen.size() >= 2:
					check(sc != seen[-2], "nor with the city before | %s/%d %d" % [cid, sd, i])
				seen.append(sc)
			var kinds := {}
			for sc in seen:
				kinds[sc] = true
			check(kinds.size() >= mini(3, seen.size()), "a case visits at least three kinds of places | %s/%d %s" % [cid, sd, seen])
			if s.case_number() == 1:
				check(seen[0] == "hotel", "the first city of the first case is the hotel")
	# Off the trail the place is fixed per city and valid.
	for c in data.cities:
		var sc := Evidence.scene_off(data, c)
		check(sc in Evidence.SCENES, "off-trail scene valid | " + c)
		check(sc == Evidence.scene_off(data, c), "off-trail scene stable | " + c)


## ADR-0022: the witness, the picture and the money trail change from city to city.
func test_source_styles_vary() -> void:
	var counts := {}
	for cid in _case_ids():
		for sd in range(1, 6):
			var s = CaseState.new(data, cid, sd * 7919)
			var r: Array = s.case_def["route"]
			var prev := {}
			var seen := {}
			for i in range(r.size() - 1):
				var p: Dictionary = s.plan[i]
				if not p.has("ev"):
					continue
				var st: Dictionary = p["ev"].get("styles", {})
				for spot in Evidence.SOURCE_STYLES:
					var v: String = str(st.get(spot, ""))
					check(v in Evidence.SOURCE_STYLES[spot], "style valid | %s/%d %d %s=%s" % [cid, sd, i, spot, v])
					if prev.has(spot):
						check(v != prev[spot], "never the same %s style twice in a row | %s/%d %d" % [spot, cid, sd, i])
					var key: String = spot + ":" + v
					counts[key] = int(counts.get(key, 0)) + 1
					var sk: Dictionary = seen.get(spot, {})
					sk[v] = true
					seen[spot] = sk
				prev = st
				if s.case_number() == 1 and i == 0:
					check(st == {"contact": "cafe", "cctv": "avenue", "money": "exchange"}, "the first city of the first case keeps the classic sources")
			if r.size() >= 4:
				for spot in seen:
					check((seen[spot] as Dictionary).size() >= 2, "a case shows at least two %s styles | %s/%d" % [spot, cid, sd])
	for key in counts:
		check(int(counts[key]) > 20, "every style shows up | %s %d" % [key, counts[key]])
	# Off the trail: fixed per city, valid.
	for c in data.cities:
		var st := Evidence.styles_off(c)
		for spot in Evidence.SOURCE_STYLES:
			check(st[spot] in Evidence.SOURCE_STYLES[spot], "off-trail style valid | " + c)
		check(st == Evidence.styles_off(c), "off-trail styles stable | " + c)


## The kiosk witness: matching her mood earns one more question; one try per city.
func test_kiosk_approach() -> void:
	var tried := 0
	for cid in _case_ids():
		for sd in range(1, 4):
			var s = CaseState.new(data, cid, sd * 104729)
			if not s.on_trail() or s.source_style("contact") != "kiosk":
				check(s.approach("nervous").is_empty(), "no approach where the witness is not at a kiosk | " + cid)
				continue
			check(s.approach(s.witness_mood()).is_empty(), "no approach before talking to her")
			s.visit("contact")
			var base: int = s.questions_left()
			var good: bool = (sd % 2) == 0
			var mood: String = s.witness_mood()
			if not good:
				mood = Evidence.MOODS[(Evidence.MOODS.find(mood) + 1) % 3]
			var r: Dictionary = s.approach(mood)
			check(r.get("right", null) == good, "approach right only with her mood | " + cid)
			check(s.questions_left() == base + (1 if good else 0), "right approach -> one more question | " + cid)
			check(s.approach(s.witness_mood()).is_empty(), "one try per city | " + cid)
			tried += 1
	check(tried >= 5, "kiosk witnesses were tried (%d)" % tried)
