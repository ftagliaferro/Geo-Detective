## Generated cases (ADR-0020): the daily case and the endless run.
## A generated case copies the difficulty of the campaign case with the same number
## (gang, clue tiers, radius, twists, starting lead) on a new random route and thief.
## The hours are the template's, corrected by how much longer the new flights are,
## so the time pressure matches the campaign. Objective is always "pursuit".
extends RefCounted

const Geo = preload("res://core/geo.gd")

const DAILY_NUMBERS := [4, 5, 6, 8, 9, 11, 12]   # Monday .. Sunday: harder towards the weekend


## Daily case for a date "YYYY-MM-DD": the same case for everyone that day.
static func daily(data, date: String) -> Dictionary:
	var parts := date.split("-")
	var wd := _weekday(int(parts[0]), int(parts[1]), int(parts[2]))
	var number: int = DAILY_NUMBERS[wd]
	var def := make(data, number, hash("daily" + date), "daily_" + date.replace("-", ""))
	def["kind"] = "daily"
	def["date"] = date
	def["title"] = {"es": "Caso del día · %s/%s" % [parts[2], parts[1]], "en": "Daily case · %s/%s" % [parts[2], parts[1]]}
	return def


## Case `level` (1, 2, ...) of an endless run started with `run_seed`.
static func endless(data, level: int, run_seed: int) -> Dictionary:
	var number := clampi(level + 2, 3, 15)
	var def := make(data, number, hash("endless%d_%d" % [run_seed, level]), "endless_%d_%d" % [run_seed, level])
	def["kind"] = "endless"
	def["level"] = level
	def["title"] = {"es": "Sin fin · caso %d" % level, "en": "Endless · case %d" % level}
	return def


static func make(data, number: int, seed_v: int, id: String) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var tpl: Dictionary = {}
	for cid in data.cases:
		if int(data.cases[cid]["number"]) == number:
			tpl = data.cases[cid]
	var net: String = tpl["network"]
	var route := _route(data, rng, (tpl["route"] as Array).size())
	# Only thieves that the five traits single out (some suspects share every trait).
	var gang: Array = data.suspects.keys().filter(func(s): return data.suspects[s].get("network", "") == net and _unique(data, s))
	gang.sort()
	var culprit: String = gang[rng.randi_range(0, gang.size() - 1)]
	var order: Array = (tpl["trait_order"] as Array).duplicate()
	_shuffle(order, rng)
	var hours := int(tpl["hours"]) + _flight_sum(data, route) - _flight_sum(data, tpl["route"])
	var first: Dictionary = data.cities[route[0]]
	return {
		"id": id,
		"number": number,
		"generated": true,
		"network": net,
		"network_name": tpl["network_name"],
		"title": tpl["title"],
		"crime": {
			"es": "%s dio un golpe en %s esta mañana. Nadie sabe todavía quién fue: seguí el rastro." % [tpl["network_name"]["es"], first["name"]["es"]],
			"en": "%s struck in %s this morning. Nobody knows yet who did it: follow the trail." % [tpl["network_name"]["en"], first["name"]["en"]],
		},
		"hours": maxi(hours, int(tpl["hours"]) - 10),
		"radius_km": tpl["radius_km"],
		"tiers": tpl["tiers"],
		"cctv_hint_free": tpl.get("cctv_hint_free", false),
		"route": route,
		"culprit": culprit,
		"trait_order": order,
		"objective": "pursuit",
		"lead0": tpl.get("lead0", 10),
		"twists": tpl.get("twists", 0),
	}


## A route of `n` distinct cities with clues, never twice the same country in a row.
static func _route(data, rng: RandomNumberGenerator, n: int) -> Array:
	var pool: Array = data.cities.keys().filter(func(c): return (data.cities[c].get("clues", []) as Array).size() >= 3)
	pool.sort()
	var out: Array = []
	while out.size() < n:
		var cands: Array = pool.filter(func(c):
			return not c in out and (out.is_empty() or data.cities[c]["country_code"] != data.cities[out[-1]]["country_code"]))
		out.append(cands[rng.randi_range(0, cands.size() - 1)])
	return out


static func _unique(data, sid: String) -> bool:
	var tr: Dictionary = data.suspects[sid]["traits"]
	for o in data.suspects:
		if o != sid and data.suspects[o]["traits"] == tr:
			return false
	return true


static func _flight_sum(data, route: Array) -> int:
	var t := 0
	for i in range(route.size() - 1):
		var a: Dictionary = data.cities[route[i]]
		var b: Dictionary = data.cities[route[i + 1]]
		t += Geo.travel_hours(Geo.distance_km(a["lat"], a["lon"], b["lat"], b["lon"]))
	return t


static func _shuffle(a: Array, rng: RandomNumberGenerator) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = a[i]
		a[i] = a[j]
		a[j] = tmp


## 0 = Monday .. 6 = Sunday (Sakamoto's method).
static func _weekday(y: int, m: int, d: int) -> int:
	var t := [0, 3, 2, 5, 0, 3, 5, 1, 4, 6, 2, 4]
	if m < 3:
		y -= 1
	var w: int = (y + y / 4 - y / 100 + y / 400 + t[m - 1] + d) % 7   # 0 = Sunday
	return (w + 6) % 7
