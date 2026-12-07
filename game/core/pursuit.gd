## "Persecución" (ADR-0017, rhythm and variety ADR-0018): a real-time chase through a
## string of cities, with set pieces on the way (sightings, an action chase), then an arrest.
## Engine-agnostic: the UI calls tick(dt) while a round runs and answer()/resolve_*() on
## taps; everything else (routes, clue cards, distractors, the line-up) is built here,
## deterministically from the seed.
extends RefCounted

const Looks = preload("res://core/looks.gd")

const CARD_EVERY := 2.5         # a new clue card every 2.5 s
const CARDS := ["photo", "info", "flag", "landmark"]
const PHOTO_CLEAR := 10.0       # the street photo is sharp after 10 s
const ESCAPE := 100.0           # thief distance at which they are gone
const WRONG_PENALTY := 12.0
const SIGHT_GAIN := 10.0
const SIGHT_POINTS := 150
const CORNER_BONUS := 250       # caught up with them: they bolt, you keep the points
const CORNER_RESET := 25.0      # ... and they are this far again
const ACTION_GAIN := 25.0       # action chase won: this much closer
const ACTION_LOSS := 10.0       # action chase lost: this much further
const ACTION_POINTS := 400
const WIRETAP_PACE := 0.8       # the thief is slower while you read a message
const ENDLESS_BEAT_EVERY := 4   # endless: a sighting or an action chase every 4 cities
const ARREST_POINTS := 300
const ARREST_SECOND := 30
const ARREST_WRONG := 2.0
const COMBO_STEP := 0.5
const COMBO_MAX := 3.0
const PERFECT_T := 2.5
const LINEUP := 6
const ENDLESS_CATCH_BONUS := 500

var data
var mode := "case"              # "case", "daily", "endless"
var case_id := ""
var seed_value := 0
var rng := RandomNumberGenerator.new()
var legs: Array = []            # [{from, to, type, twist, options, cards, beat}]
var leg := 0                    # current leg (round) index
var d := 40.0                   # thief distance: 0 caught, 100 escaped
var v := 2.2                    # how fast the thief pulls away (per second)
var level := 1                  # distractor closeness 1..3
var t := 0.0                    # seconds into the current round
var status := "playing"         # playing, sighting, action, arrest, won, lost
var network := ""               # the gang (campaign): picks the twists
var corners := 0                # times you caught up with them
var score := 0
var streak := 0
var best_streak := 0
var right := 0
var wrong := 0
var perfects := 0
var struck: Array = []          # wrong options tapped this round
var visited: Array = []         # cities reached (postcards)
# who
var culprit := ""
var features: Array = []        # the culprit's features in the order they are revealed
var known := 0                  # how many of them the player knows
var lineup: Array = []          # suspect ids for the arrest
var arrest_left := 0.0
var arrest_limit := 0.0
var last: Dictionary = {}       # what the last answer did (for the UI)
var _pool: Array = []           # cities usable as destinations / options


func _init(p_data, p_mode: String, p_case_id := "", p_seed := 0) -> void:
	data = p_data
	mode = p_mode
	case_id = p_case_id
	seed_value = p_seed if p_seed != 0 else (hash(p_case_id) if p_case_id != "" else 1)
	rng.seed = seed_value
	for cid in _sorted_keys(data.cities):
		var c: Dictionary = data.cities[cid]
		if c.get("street") and (c["street"] as Dictionary).get("image") and data.facts["countries"].has(str(c.get("country_code", ""))):
			_pool.append(cid)
	match mode:
		"case":
			_build_case()
		"daily":
			_build_daily()
		"endless":
			_build_endless()


static func _sorted_keys(dict: Dictionary) -> Array:
	var k: Array = dict.keys()
	k.sort()
	return k


# ======================================================================
# Building a run
# ======================================================================

func _build_case() -> void:
	var cd: Dictionary = data.cases[case_id]
	var n := int(cd["number"])
	network = str(cd.get("network", ""))
	# The first three cases are gentle (they teach the game); then the thief speeds up.
	v = (1.3 + 0.2 * (n - 1)) if n <= 3 else 2.2 + 0.14 * (n - 1)
	d = 30.0 if n <= 3 else 40.0
	level = 1 if n <= 3 else (2 if n <= 9 else 3)
	# 7 rounds in case 1 up to 15 in case 15 (about two to three minutes).
	var route := _expand_route(cd["route"], 7 + int((n - 1) * 0.6))
	for i in range(route.size() - 1):
		legs.append(_make_leg(route[i], route[i + 1], i))
	_mark_beats()
	_choose_culprit(str(cd["culprit"]))


func _build_daily() -> void:
	v = 2.8
	d = 40.0
	level = 2
	var route: Array = _random_route(12)
	for i in range(route.size() - 1):
		legs.append(_make_leg(route[i], route[i + 1], i))
	_mark_beats()
	var ids := _sorted_keys(data.suspects)
	_choose_culprit(ids[rng.randi_range(0, ids.size() - 1)])


func _build_endless() -> void:
	v = 2.4
	d = 40.0
	level = 1
	var start: String = _pool[rng.randi_range(0, _pool.size() - 1)]
	visited.append(start)
	legs.append(_make_leg(start, _next_city(start, [start]), 0))


## Endless: the next city, never one of the last few.
func _next_city(from: String, avoid: Array) -> String:
	var cands: Array = _pool.filter(func(c): return c != from and not c in avoid)
	return cands[rng.randi_range(0, cands.size() - 1)]


func _random_route(n: int) -> Array:
	var pool := _pool.duplicate()
	var out: Array = []
	for i in range(n):
		var k := rng.randi_range(0, pool.size() - 1)
		out.append(pool[k])
		pool.remove_at(k)
	return out


## The case's own cities stay in order (first and last included); extra cities from the
## pool are slotted in between until there are `rounds` legs. No city twice.
func _expand_route(route: Array, rounds: int) -> Array:
	var out: Array = route.duplicate()
	var spare: Array = _pool.filter(func(c): return not c in route)
	_shuffle(spare)
	while out.size() < rounds + 1 and not spare.is_empty():
		var at := rng.randi_range(1, out.size() - 1)
		out.insert(at, spare.pop_back())
	return out


## Set pieces on the way: a sighting at about a quarter, the action chase in the middle,
## another sighting at three quarters (never after the last leg).
func _mark_beats() -> void:
	var n := legs.size()
	var spots := {int(n * 0.25): "sighting", int(n * 0.5): "action", int(n * 0.75): "sighting"}
	for i in spots:
		if i < n - 1 and legs[i]["beat"] == "":
			legs[i]["beat"] = spots[i]


## Round types: the street camera (most rounds) and, every third round, an intercepted
## message (the city's text clues, hardest first). Gang twists (campaign, from case 4):
## Blue Harbour sails (no flag on camera rounds), Zero Signal jams the messages, the Glass
## Serpent does both.
func _make_leg(from: String, to: String, index: int) -> Dictionary:
	var options := _options_for(from, to)
	var type := "wiretap" if index % 3 == 2 else "camera"
	var twist := ""
	if mode == "case" and int(data.cases[case_id]["number"]) >= 4 and index % 2 == 1:
		if type == "camera" and network in ["blue_harbour", "glass_serpent"]:
			twist = "sea"
		elif type == "wiretap" and network in ["zero_signal", "glass_serpent"]:
			twist = "jam"
	var cards: Array = _cards_for(to, options) if type == "camera" else _message_cards(to)
	if twist == "sea":
		cards[2] = {"type": "sea"}
	return {"from": from, "to": to, "type": type, "twist": twist, "options": options, "cards": cards, "beat": ""}


## An intercepted message: three lines (hardest clue first), then the flag.
func _message_cards(to: String) -> Array:
	var c: Dictionary = data.cities[to]
	var lines: Array = []
	for tier in [3, 2, 1]:
		for cl in c.get("clues", []):
			if int(cl["tier"]) == tier:
				lines.append({"es": cl["es"], "en": cl["en"]})
				break
	return [{"type": "message", "lines": lines}, {"type": "none"}, {"type": "none"}, {"type": "flag", "cc": str(c["country_code"])}]


func _facts_of(city_id: String) -> Dictionary:
	return data.facts["countries"].get(str(data.cities[city_id].get("country_code", "")), {})


func _similarity(a: String, b: String) -> int:
	var fa := _facts_of(a)
	var fb := _facts_of(b)
	var s := 0
	if fa.get("continent") == fb.get("continent"):
		s += 2
	if fa.get("language") == fb.get("language"):
		s += 1
	if fa.get("currency") == fb.get("currency"):
		s += 1
	return s


## The right city and three others from three other countries; how close they are to the
## right one depends on the level (1: far apart … 3: neighbours that sound alike).
func _options_for(from: String, to: String) -> Array:
	var to_cc := str(data.cities[to]["country_code"])
	var cands: Array = _pool.filter(func(c): return c != from and c != to and str(data.cities[c]["country_code"]) != to_cc)
	_shuffle(cands)
	cands.sort_custom(func(a, b): return _similarity(a, to) > _similarity(b, to))   # shuffled first: equals come in random order
	var picked: Array = []
	var used := [to_cc]
	var order: Array = []
	match level:
		1:
			order = cands.duplicate()
			order.reverse()                       # least similar first
		2:
			var near: Array = cands.slice(0, 6)
			_shuffle(near)
			order = near.slice(0, 1)
			var rest: Array = cands.duplicate()
			_shuffle(rest)
			order += rest
		_:
			order = cands.duplicate()             # most similar first
	for c in order:
		var cc := str(data.cities[c]["country_code"])
		if cc in used:
			continue
		picked.append(c)
		used.append(cc)
		if picked.size() == 3:
			break
	picked.append(to)
	_shuffle(picked)
	return picked


## Clue cards for the destination: the photo, the most telling info, the flag, the landmark.
func _cards_for(to: String, options: Array) -> Array:
	var c: Dictionary = data.cities[to]
	var cc := str(c["country_code"])
	var f := _facts_of(to)
	var cards: Array = [{"type": "photo", "image": c["street"]["image"]}]
	# Info card: the category that splits the options best (ideally down to two).
	var best_cat := "language"
	var best_score := 99
	for cat in ["language", "currency", "continent"]:
		var same := 0
		for o in options:
			if _facts_of(o).get(cat) == f.get(cat):
				same += 1
		var sc: int = absi(same - 2)
		if sc < best_score:
			best_score = sc
			best_cat = cat
	cards.append({"type": "info", "cat": best_cat, "value": str(f.get(best_cat, ""))})
	cards.append({"type": "flag", "cc": cc})
	cards.append({"type": "landmark", "text": c.get("landmark", {})})
	return cards


func _choose_culprit(id: String) -> void:
	culprit = id
	var all_f: Array = Looks.features(data.suspects[id])
	# Line-up: the culprit + five others. Wanted: all features -> exactly one suspect;
	# the first feature alone -> two or three (so the sightings matter).
	var others: Array = _sorted_keys(data.suspects).filter(func(s): return s != id)
	var best: Array = []
	var best_fs: Array = []
	var best_bad := 999
	for attempt in range(400):
		var fs := all_f.duplicate()
		_shuffle(fs)
		fs = fs.slice(0, 3)
		var pool := others.duplicate()
		_shuffle(pool)
		var pick: Array = pool.slice(0, LINEUP - 1)
		var bad := _lineup_badness(pick, fs)
		if bad < best_bad:
			best_bad = bad
			best = pick
			best_fs = fs
		if bad == 0:
			break
	features = best_fs
	lineup = best + [id]
	_shuffle(lineup)
	known = mini(1, features.size())   # the witness gives the first one


func _matches(sid: String, fs: Array) -> bool:
	for f in fs:
		if not Looks.has_feature(data.suspects[sid], f):
			return false
	return true


func _lineup_badness(pick: Array, fs: Array) -> int:
	if fs.is_empty():
		return 100
	var bad := 0
	var all_n := pick.filter(func(s): return _matches(s, fs)).size()
	bad += all_n * 10                                   # someone else fits everything: unfair
	var first_n := pick.filter(func(s): return _matches(s, fs.slice(0, 1))).size()
	if first_n < 1:
		bad += 2                                        # the witness alone already solves it
	elif first_n > 2:
		bad += first_n - 2
	if fs.size() < 3:
		bad += 1
	return bad


func _shuffle(a: Array) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = a[i]
		a[i] = a[j]
		a[j] = tmp


# ======================================================================
# Playing
# ======================================================================

func current() -> Dictionary:
	return legs[leg] if leg < legs.size() else {}


func here() -> String:
	return str(current().get("from", visited[-1] if not visited.is_empty() else ""))


## Clue cards visible now (1..4).
func cards_shown() -> int:
	return mini(CARDS.size(), 1 + int(t / CARD_EVERY))


func photo_clarity() -> float:
	return clampf(t / PHOTO_CLEAR, 0.0, 1.0)


func combo() -> float:
	return minf(1.0 + COMBO_STEP * streak, COMBO_MAX)


## Advance the clock of a running round. The thief pulls away meanwhile.
func tick(dt: float) -> void:
	if status != "playing":
		return
	t += dt
	d += v * dt * (WIRETAP_PACE if current().get("type") == "wiretap" else 1.0)
	if d >= ESCAPE:
		d = ESCAPE
		status = "lost"


## 100 for the right city + up to 300 for speed (nothing after 8 s), times the combo.
func points_for(at: float) -> int:
	return int(round((100.0 + round(300.0 * maxf(0.0, 1.0 - at / 8.0))) * combo()))


func jump_for(at: float) -> float:
	return clampf(30.0 - 2.2 * at, 8.0, 30.0)


## The player picked a destination. Returns what happened (also kept in `last`).
func answer(city_id: String) -> Dictionary:
	last = {}
	if status != "playing" or city_id in struck:
		return last
	var lg := current()
	if city_id != lg["to"]:
		struck.append(city_id)
		wrong += 1
		streak = 0
		d = minf(ESCAPE, d + WRONG_PENALTY)
		last = {"ok": false, "penalty": WRONG_PENALTY}
		if d >= ESCAPE:
			status = "lost"
		return last
	var pts := points_for(t)
	var jump := jump_for(t)
	last = {"ok": true, "points": pts, "jump": jump, "perfect": t < PERFECT_T, "combo": combo(), "to": lg["to"]}
	score += pts
	right += 1
	streak += 1
	best_streak = maxi(best_streak, streak)
	if t < PERFECT_T:
		perfects += 1
	d -= jump
	if not lg["to"] in visited:
		visited.append(lg["to"])
	if lg.get("from", "") != "" and not lg["from"] in visited:
		visited.push_front(lg["from"])
	leg += 1
	t = 0.0
	struck.clear()
	if mode == "endless":
		return _endless_next(lg)
	if d <= 0.0:
		# Caught up with them: they see you and bolt. You keep the points and a good look.
		corners += 1
		score += CORNER_BONUS
		d = CORNER_RESET
		last["caught"] = true
		last["bonus"] = CORNER_BONUS
		if known < features.size():
			known += 1
			last["revealed"] = true
	match str(lg.get("beat", "")):
		"sighting":
			status = "sighting"
			last["sighting"] = true
		"action":
			status = "action"
			last["action"] = true
		_:
			if leg >= legs.size():
				_start_arrest()
	return last


func _endless_next(lg: Dictionary) -> Dictionary:
	var n := leg   # cities reached so far
	v = 2.4 + 0.1 * n
	level = 1 if n < 5 else (2 if n < 10 else 3)
	if d <= 0.0:
		corners += 1
		score += ENDLESS_CATCH_BONUS
		last["caught"] = true
		last["bonus"] = ENDLESS_CATCH_BONUS
		d = 35.0
		v += 0.3
	var recent: Array = legs.slice(maxi(0, legs.size() - 6)).map(func(l): return l["from"])
	legs.append(_make_leg(lg["to"], _next_city(lg["to"], recent), n))
	if n % ENDLESS_BEAT_EVERY == 0:
		status = "action" if n % (2 * ENDLESS_BEAT_EVERY) == 0 else "sighting"
		last[status] = true
	return last


## The sighting mini-game ended.
func resolve_sighting(won: bool) -> void:
	if status != "sighting":
		return
	if won:
		d = maxf(0.0, d - SIGHT_GAIN)
		score += SIGHT_POINTS
		if mode != "endless":
			known = mini(features.size(), known + 1)
	if mode != "endless" and leg >= legs.size():
		_start_arrest()
	else:
		status = "playing"


## The closer you got, the more time to pick them out (the first cases add three seconds).
## The action chase (rooftops, street or canal) ended.
func resolve_action(won: bool) -> void:
	if status != "action":
		return
	if won:
		d = maxf(0.0, d - ACTION_GAIN)
		score += ACTION_POINTS
		if mode != "endless":
			known = mini(features.size(), known + 1)
	else:
		d = minf(ESCAPE - 5.0, d + ACTION_LOSS)
	if mode != "endless" and leg >= legs.size():
		_start_arrest()
	else:
		status = "playing"


func _start_arrest() -> void:
	status = "arrest"
	arrest_limit = clampf(14.0 - d / 10.0, 6.0, 14.0) + (3.0 if gentle() else 0.0)
	arrest_left = arrest_limit


func gentle() -> bool:
	return mode == "case" and int(data.cases[case_id]["number"]) <= 3


func known_features() -> Array:
	return features.slice(0, known)


func arrest_tick(dt: float) -> void:
	if status != "arrest":
		return
	arrest_left -= dt
	if arrest_left <= 0.0:
		arrest_left = 0.0
		status = "lost"


## The player tapped a suspect in the line-up.
func arrest_pick(suspect_id: String) -> bool:
	if status != "arrest":
		return false
	if suspect_id == culprit:
		score += ARREST_POINTS + int(ARREST_SECOND * arrest_left)
		status = "won"
		return true
	arrest_left -= ARREST_WRONG
	if arrest_left <= 0.0:
		arrest_left = 0.0
		status = "lost"
	return false


## 1 caught, 2 at least 250 per city, 3 at least 500 per city (0 if not caught).
func stars() -> int:
	if status != "won":
		return 0
	var n := legs.size()
	if score >= 500 * n:
		return 3
	if score >= 250 * n:
		return 2
	return 1


func cities_reached() -> int:
	return leg
