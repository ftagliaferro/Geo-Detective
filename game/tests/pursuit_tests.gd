## Logic tests for the pursuit core (ADR-0017), with bots of different skill.
## Run: godot --headless --path game --script res://tests/pursuit_tests.gd
extends SceneTree

const GameData = preload("res://core/game_data.gd")
const Pursuit = preload("res://core/pursuit.gd")
const Looks = preload("res://core/looks.gd")

var passed := 0
var failed := 0
var data


func _init() -> void:
	data = GameData.new()
	data.load_all()
	for m in get_method_list():
		var n: String = m["name"]
		if n.begins_with("test_"):
			call(n)
	print("\nPursuit: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func check(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("FAIL: " + msg)


func _cases() -> Array:
	var ids: Array = data.cases.keys()
	ids.sort()
	return ids


## A bot: answers at `at` seconds into each round; every `wrong_every`-th round it first
## taps a wrong option; wins sightings if `sight`; taps the culprit after `arrest_wait` s
## (after `arrest_misses` wrong suspects).
func _play(p, at: float, wrong_every := 0, sight := true, arrest_wait := 1.5, arrest_misses := 0, max_legs := 200) -> void:
	var rounds := 0
	while p.status in ["playing", "sighting", "arrest"] and rounds < max_legs:
		match p.status:
			"playing":
				var lg: Dictionary = p.current()
				var did_wrong := false
				while p.status == "playing" and p.t < at:
					if wrong_every > 0 and not did_wrong and rounds % wrong_every == wrong_every - 1 and p.t >= at * 0.5:
						for o in lg["options"]:
							if o != lg["to"]:
								p.answer(o)
								break
						did_wrong = true
					p.tick(0.1)
				if p.status == "playing":
					p.answer(lg["to"])
					rounds += 1
			"sighting":
				p.resolve_sighting(sight)
			"arrest":
				p.arrest_tick(arrest_wait)
				var misses := 0
				for s in p.lineup:
					if misses >= arrest_misses or p.status != "arrest":
						break
					if s != p.culprit:
						p.arrest_pick(s)
						misses += 1
				if p.status == "arrest":
					p.arrest_pick(p.culprit)


func test_looks_are_consistent() -> void:
	var few: Array = []
	for sid in data.suspects:
		var s: Dictionary = data.suspects[sid]
		var fs: Array = Looks.features(s)
		for f in fs:
			check(Looks.has_feature(s, f), "%s shows its own feature %s" % [sid, f])
		if fs.size() < 2:
			few.append(sid)
	print("  suspects with fewer than 2 visible features: %s" % [few])
	check(few.is_empty(), "every suspect has at least two visible features (%d don't)" % few.size())


func test_runs_are_well_formed() -> void:
	for cid in _cases():
		var p = Pursuit.new(data, "case", cid)
		var route: Array = data.cases[cid]["route"]
		check(p.legs.size() == route.size() - 1, "%s: one round per leg" % cid)
		var sightings := 0
		for i in range(p.legs.size()):
			var lg: Dictionary = p.legs[i]
			var opts: Array = lg["options"]
			check(opts.size() == 4 and lg["to"] in opts and not lg["from"] in opts, "%s leg %d: four options with the answer, not the start" % [cid, i])
			var ccs := {}
			for o in opts:
				ccs[str(data.cities[o]["country_code"])] = true
			check(ccs.size() == 4, "%s leg %d: four different countries (%s)" % [cid, i, opts])
			var types: Array = (lg["cards"] as Array).map(func(c): return c["type"])
			check(types == ["photo", "info", "flag", "landmark"], "%s leg %d: card order %s" % [cid, i, types])
			var info: Dictionary = lg["cards"][1]
			check(data.facts["values"][info["cat"]].has(info["value"]), "%s leg %d: info card has a label" % [cid, i])
			if lg["sighting"]:
				sightings += 1
		check(sightings == 2, "%s: two sightings (%d)" % [cid, sightings])
		check(not p.legs[-1]["sighting"], "%s: no sighting on the last leg" % cid)
		# Line-up: everything known -> exactly the culprit.
		check(p.lineup.size() == 6 and p.culprit in p.lineup, "%s: six in the line-up incl. the culprit" % cid)
		var all_match: Array = p.lineup.filter(func(s): return p._matches(s, p.features))
		check(all_match == [p.culprit], "%s: all features point to the culprit only (%s, features %s)" % [cid, all_match, p.features])
		var first_match: Array = p.lineup.filter(func(s): return p._matches(s, p.features.slice(0, 1)))
		check(first_match.size() >= 2 and first_match.size() <= 3, "%s: the witness alone leaves 2-3 suspects (%d)" % [cid, first_match.size()])
		check(p.known == 1, "%s: the witness gives one feature" % cid)


func test_plan_is_deterministic() -> void:
	for cid in ["case_03", "case_12"]:
		var a = Pursuit.new(data, "case", cid, 77)
		var b = Pursuit.new(data, "case", cid, 77)
		check(str(a.legs) == str(b.legs) and a.lineup == b.lineup and a.features == b.features, "%s: same seed, same run" % cid)
	var d1 = Pursuit.new(data, "daily", "", 20261207)
	var d2 = Pursuit.new(data, "daily", "", 20261207)
	var d3 = Pursuit.new(data, "daily", "", 20261208)
	check(str(d1.legs) == str(d2.legs), "daily: same date, same case")
	check(str(d1.legs) != str(d3.legs), "daily: another date, another case")
	check(d1.legs.size() == 6, "daily: six cities to chase through")


func test_fast_player_wins_everything() -> void:
	var stars := []
	for cid in _cases():
		var p = Pursuit.new(data, "case", cid)
		_play(p, 3.0)
		check(p.status == "won", "fast bot wins %s (%s, d %.0f)" % [cid, p.status, p.d])
		stars.append(p.stars())
	print("  fast bot stars: %s" % [stars])
	check(stars.filter(func(s): return s == 3).size() >= 12, "a fast player gets three stars almost everywhere")


func test_average_player_mostly_wins() -> void:
	var won := 0
	var stars := []
	for cid in _cases():
		var p = Pursuit.new(data, "case", cid)
		_play(p, 5.5, 3, true, 3.0)
		if p.status == "won":
			won += 1
		stars.append(p.stars())
	print("  average bot: won %d of 15, stars %s" % [won, stars])
	check(won >= 12, "an average player wins most cases (%d)" % won)
	check(stars.filter(func(s): return s == 3).size() <= 3, "but three stars take a fast player")


func test_slow_player_loses_later_cases() -> void:
	var lost_late := 0
	var lost_early := 0
	for cid in _cases():
		var p = Pursuit.new(data, "case", cid)
		_play(p, 8.5, 2, false, 4.0, 1)
		var n := int(data.cases[cid]["number"])
		if p.status != "won":
			if n >= 7:
				lost_late += 1
			elif n <= 3:
				lost_early += 1
	print("  slow bot: lost %d of cases 7-15, %d of cases 1-3" % [lost_late, lost_early])
	check(lost_late >= 7, "a slow, careless player loses the later cases (%d of 9)" % lost_late)
	check(lost_early <= 1, "but the first cases are forgiving (%d lost)" % lost_early)


func test_scoring_and_combo() -> void:
	var p = Pursuit.new(data, "case", "case_05")
	var lg: Dictionary = p.current()
	p.tick(1.0)
	var r: Dictionary = p.answer(lg["to"])
	check(r["ok"] and r["perfect"] and r["points"] == 363, "first answer at 1 s: 100 + 263, x1, perfect (%s)" % [r])
	lg = p.current()
	if p.status == "sighting":
		p.resolve_sighting(true)
	p.tick(4.0)
	var wrong_opt: String = (lg["options"] as Array).filter(func(o): return o != lg["to"])[0]
	var d_before: float = p.d
	var rw: Dictionary = p.answer(wrong_opt)
	check(not rw["ok"] and is_equal_approx(p.d, d_before + 12.0) and p.streak == 0, "a wrong answer costs 12 and the combo")
	check(p.answer(wrong_opt).is_empty(), "a struck option can't be tapped again")
	var r2: Dictionary = p.answer(lg["to"])
	check(r2["ok"] and r2["combo"] == 1.0, "after a mistake the combo starts over")


func test_escape_and_arrest_rules() -> void:
	var p = Pursuit.new(data, "case", "case_10")
	while p.status == "playing":
		p.tick(0.5)
	check(p.status == "lost" and p.d >= 100.0, "doing nothing lets the thief escape")
	var q = Pursuit.new(data, "case", "case_02")
	_play(q, 6.0, 0, true, 1.0, 0, q.legs.size() - 1)
	while q.status in ["playing", "sighting"]:
		if q.status == "sighting":
			q.resolve_sighting(true)
		else:
			q.answer(q.current()["to"])
	check(q.status == "arrest", "the last right answer leads to the arrest (%s)" % q.status)
	var left: float = q.arrest_left
	var wrong_s: String = q.lineup.filter(func(s): return s != q.culprit)[0]
	check(not q.arrest_pick(wrong_s) and is_equal_approx(q.arrest_left, left - 2.0), "a wrong suspect costs two seconds")
	q.arrest_tick(100.0)
	check(q.status == "lost", "running out of time at the arrest loses the case")


func test_catching_up_early() -> void:
	var early := 0
	for cid in _cases():
		var p = Pursuit.new(data, "case", cid)
		_play(p, 0.8)
		if p.caught_early:
			early += 1
			check(p.known == p.features.size(), "%s: caught early, every feature in sight" % cid)
		check(p.status == "won", "%s: a lightning player wins" % cid)
	print("  lightning bot caught the thief early in %d cases" % early)
	check(early >= 8, "answering instantly catches the thief before the end in long cases")


func test_daily_is_fair() -> void:
	var won := 0
	for day in range(20261201, 20261231):
		var p = Pursuit.new(data, "daily", "", day)
		check(p.lineup.filter(func(s): return p._matches(s, p.features)) == [p.culprit], "daily %d: the line-up has one answer" % day)
		_play(p, 5.5, 3, true, 3.0)
		if p.status == "won":
			won += 1
	print("  average bot wins %d of 30 daily cases" % won)
	check(won >= 24, "an average player wins most daily cases")


func test_endless_gets_harder_and_ends() -> void:
	var lengths := []
	for s in range(1, 21):
		var p = Pursuit.new(data, "endless", "", s)
		var v0: float = p.v
		_play(p, 5.5, 3, true, 1.0, 0, 300)
		check(p.status == "lost", "endless %d ends with an escape" % s)
		check(p.v > v0, "endless %d: the thief speeds up" % s)
		lengths.append(p.leg)
		var repeats := 0
		for i in range(1, p.legs.size()):
			if p.legs[i]["to"] in p.legs.slice(maxi(0, i - 5), i).map(func(l): return l["from"]):
				repeats += 1
		check(repeats == 0, "endless %d: no city comes back too soon" % s)
	lengths.sort()
	print("  endless, average bot reaches: %s cities" % [lengths])
	check(lengths[0] >= 6 and lengths[-1] <= 80, "an average run lasts a while but ends (%d..%d)" % [lengths[0], lengths[-1]])


func test_progress_records_streak_and_collection() -> void:
	var Progress = load("res://core/progress.gd")
	var pr = Progress.new("user://pursuit_test_progress.json")
	pr.load_file()
	pr.pstars = {}
	pr.pbest = {}
	check(pr.p_record("case_01", 2, 1500), "first score is a record")
	check(not pr.p_record("case_01", 1, 900), "a lower score is not")
	check(pr.p_stars("case_01") == 2 and pr.p_best("case_01") == 1500, "best stars and score are kept")
	var by := {}
	for cid in data.cases:
		by[int(data.cases[cid]["number"])] = data.cases[cid]
	check(pr.p_unlocked(2, by) and not pr.p_unlocked(3, by), "winning case 1 opens case 2 only")
	pr.daily_won = ""
	pr.daily_streak = 0
	pr.daily_date = ""
	pr.daily_record("2026-12-05", "2026-12-04", true, 1000)
	pr.daily_record("2026-12-06", "2026-12-05", true, 1200)
	check(pr.daily_streak == 2, "two days in a row: streak 2")
	pr.daily_record("2026-12-06", "2026-12-05", true, 1300)
	check(pr.daily_streak == 2 and pr.daily_best == 1300, "replaying the same day keeps the streak, raises the best")
	check(pr.streak_now("2026-12-07", "2026-12-06") == 2 and pr.streak_now("2026-12-08", "2026-12-07") == 0, "a missed day breaks the streak")
	pr.daily_record("2026-12-09", "2026-12-08", true, 500)
	check(pr.daily_streak == 1, "after a gap the streak starts again")
	pr.postcards = []
	check(pr.collect_postcards(["paris", "rome"]) == ["paris", "rome"] and pr.collect_postcards(["rome", "oslo"]) == ["oslo"], "postcards: only new cities count")
	pr.gallery = []
	check(pr.collect_thief("dimitri_vask") and not pr.collect_thief("dimitri_vask"), "a thief joins the gallery once")
	pr.endless_best = 0
	pr.endless_cities = 0
	check(pr.endless_record(4000, 15) and not pr.endless_record(3000, 20) and pr.endless_cities == 20, "endless best score and most cities")
	pr.save_file()
	var pr2 = Progress.new("user://pursuit_test_progress.json")
	pr2.load_file()
	check(pr2.p_best("case_01") == 1500 and pr2.daily_streak == 1 and pr2.postcards.size() == 3 and pr2.gallery == ["dimitri_vask"] and pr2.endless_best == 4000, "everything survives a save and load")
