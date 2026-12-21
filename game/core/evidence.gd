## Evidence planner (ADR-0019): the departures board, the physical evidence about the
## destination, the place where the thief slept and the café witness for one trail leg.
## Pure and deterministic: everything random comes from the rng passed in.
extends RefCounted

const Geo = preload("res://core/geo.gd")

## Where the thief slept (ADR-0021): it changes from city to city, and so do the places
## to search and the way the hidden message must be read.
const SCENES := ["hotel", "train", "boat", "hostel", "apartment"]
const SCENE_SPOTS := {
	"hotel": ["bed", "pillow", "nightstand", "desk", "bin", "suitcase", "wardrobe", "coat", "bathroom", "safe"],
	"train": ["bunk_top", "bunk_bottom", "pillow", "rack", "table", "coat", "sink", "door", "bin", "bag"],
	"boat": ["berth", "pillow", "shelf", "cupboard", "galley", "chart", "lifejacket", "hatch", "seabag", "cooler"],
	"hostel": ["bunk_top", "bunk_bottom", "pillow", "shelf", "board", "towel", "locker", "backpack", "bin", "laundry"],
	"apartment": ["bookshelf", "picture", "sofa", "coffee_table", "rug", "plant", "fridge", "counter", "cabinet", "bin"],
}
## Places that can hold the hidden message, and how it is read.
const SECRET_SPOTS := {
	"hotel": ["desk", "nightstand"], "train": ["table", "bin"], "boat": ["chart", "shelf"],
	"hostel": ["shelf", "locker", "pillow"], "apartment": ["fridge", "coffee_table"],
}
const READ := {"hotel": "rub", "train": "pieces", "boat": "uv", "hostel": "phone", "apartment": "rub"}
const LOOKS := 5
const QUESTIONS := 2
const QUESTION_IDS := ["where", "pay", "look"]
## Fact category -> drawn evidence kind.
const KIND := {"currency": "bill", "symbol": "bill", "language": "paper", "continent": "guide",
	"drive": "rental", "season": "receipt", "flag": "sticker", "time": "ticket"}
const AMOUNTS := [5, 10, 20, 50, 100, 200, 500, 1000, 5000]
const GATES := ["A", "B", "C", "D", "E"]


## 1 = cases 1–3 (each clue can settle it), 2 = cases 4–9, 3 = cases 10–15.
static func level(case_n: int) -> int:
	return 1 if case_n <= 3 else (2 if case_n <= 9 else 3)


## The place of a trail city: the first city of the first case is always the hotel (the
## tutorial); boats need water; never the same as either of the two previous cities.
static func scene_for(data, case_n: int, stop_i: int, city: String, prev: Array) -> String:
	if case_n == 1 and stop_i == 0:
		return "hotel"
	var water: bool = str(data.cities[city].get("water", "none")) != "none"
	var recent: Array = prev.slice(maxi(0, prev.size() - 2))
	var cands: Array = SCENES.filter(func(sc): return not sc in recent and (sc != "boat" or water))
	return cands[absi(hash("%d/%d/%s" % [case_n, stop_i, city])) % cands.size()]


## Off the trail and in the final city: a fixed place for the city.
static func scene_off(data, city: String) -> String:
	var water: bool = str(data.cities[city].get("water", "none")) != "none"
	var cands: Array = SCENES.filter(func(sc): return sc != "boat" or water)
	return cands[absi(hash("off/" + city)) % cands.size()]


## The other sources change from city to city too (ADR-0022): who the witness is, where the
## picture of the next city comes from, and where the money trail is read.
const SOURCE_STYLES := {"contact": ["cafe", "taxi", "kiosk"], "cctv": ["avenue", "subway", "post"],
	"money": ["exchange", "pawn", "courier"]}


## Styles of a trail city: the first city of the first case keeps the classic ones (the
## tutorial); otherwise never the same style as the previous city. Deterministic (no rng),
## so the daily case is the same for everyone and the evidence plan is untouched.
static func styles_for(case_n: int, stop_i: int, city: String, prev: Dictionary) -> Dictionary:
	var out := {}
	for spot in SOURCE_STYLES:
		var opts: Array = SOURCE_STYLES[spot]
		if case_n == 1 and stop_i == 0:
			out[spot] = opts[0]
			continue
		var cands: Array = opts.filter(func(st): return st != str(prev.get(spot, "")))
		out[spot] = cands[absi(hash("%s/%d/%d/%s" % [spot, case_n, stop_i, city])) % cands.size()]
	return out


## Off the trail and in the final city: fixed styles for the city.
static func styles_off(city: String) -> Dictionary:
	var out := {}
	for spot in SOURCE_STYLES:
		var opts: Array = SOURCE_STYLES[spot]
		out[spot] = opts[absi(hash("off/%s/%s" % [spot, city])) % opts.size()]
	return out


## The kiosk witness only opens up if you match her mood (one of MOODS, fixed per city).
const MOODS := ["nervous", "greedy", "proud"]


static func mood_for(case_n: int, stop_i: int, city: String) -> String:
	return MOODS[absi(hash("mood/%d/%d/%s" % [case_n, stop_i, city])) % MOODS.size()]


static func board_size(case_n: int, sea: bool) -> int:
	return [4, 5, 6][level(case_n) - 1] + (1 if sea else 0)


static func fact(data, code: String, cat: String):
	var c: Dictionary = data.facts.get("countries", {}).get(code, {})
	if cat == "symbol":
		var cur = c.get("currency")
		return null if cur == null else data.facts.get("symbols", {}).get(cur)
	if cat == "flag":
		return code
	return c.get(cat)


## Could a flight to country `code` leaving at `time` match this evidence?
## Unknown facts (null) can't rule a country out, exactly like the almanac shows them.
static func fits_code(data, item: Dictionary, code: String, time := "") -> bool:
	var cat: String = item["cat"]
	if cat == "time":
		return time != "" and time_matches(str(item["value"]), time)
	var v = fact(data, code, cat)
	if cat == "flag" or cat == "symbol" or cat == "currency":
		return v != null and str(v) == str(item["value"])
	return v == null or str(v) == str(item["value"])


static func fits_flight(data, item: Dictionary, flight: Dictionary) -> bool:
	return fits_code(data, item, str(flight["code"]), str(flight.get("time", "")))


static func time_matches(pattern: String, time: String) -> bool:
	if pattern.length() != time.length():
		return false
	for k in range(pattern.length()):
		if pattern[k] != "?" and pattern[k] != time[k]:
			return false
	return true


## Cities of the board an item fits.
static func fits_list(data, item: Dictionary, flights: Array) -> Array:
	var out: Array = []
	for f in flights:
		if fits_flight(data, item, f):
			out.append(f["city"])
	return out


## Plan one leg. `targets`: the real destination city (two in a two-thieves split city).
## `suggest`: the old analyst shortlist (country codes, targets included) — the core of the
## board. `prefer`: country code -> city to use for it (decoy cities named by forged clues
## or body doubles, so the board matches what those lies point to).
static func plan_leg(data, rng: RandomNumberGenerator, case_n: int, here: String, targets: Array,
		suggest: Array, sea: bool, prefer: Dictionary = {}, scene := "hotel") -> Dictionary:
	var lv := level(case_n)
	var n := board_size(case_n, sea)
	var here_code: String = str(data.cities[here].get("country_code", ""))
	var t_codes: Array = targets.map(func(c): return str(data.cities[c]["country_code"]))
	var codes: Array = []
	for c in suggest:
		if not c in codes and c != here_code:
			codes.append(c)
	for c in t_codes:
		if not c in codes:
			codes.append(c)
	var base: Array = codes.duplicate()
	var pool0: Array = Geo.landable_countries(data.cities, [here_code]).filter(func(c): return not c in base)
	var flights: Array = []
	var items: Array = []
	# First try: greedy decoys. If a single clue would still settle it (from case 4), retry
	# with other decoys; the last try is kept whatever happens.
	for attempt in range(30):
		codes = base.duplicate()
		var pool: Array = pool0.duplicate()
		_shuffle(pool, rng)
		while codes.size() < n and not pool.is_empty():
			var pick := 0
			if lv >= 2 and attempt == 0:
				# Decoys that share a fact the board doesn't share yet make single clues ambiguous.
				var best := -1
				for k in range(pool.size()):
					var sc := _ambiguity_gain(data, t_codes[0], codes, pool[k])
					if sc > best:
						best = sc
						pick = k
			codes.append(pool.pop_at(pick))
		flights = _flights(data, rng, codes, targets, t_codes, prefer, here)
		items = []
		if targets.size() == 1:
			items = _plan_items(data, rng, lv, targets[0], flights)
		if lv < 2 or targets.size() != 1 or _all_ambiguous(data, items, flights):
			break
	var leg := {"board": flights, "items": items, "local": [], "room": {}, "witness": {}, "scene": scene}
	leg["local"] = _plan_local(data, rng, lv, here_code, flights, leg["items"])
	_plan_room_and_witness(rng, lv, leg)
	flights.sort_custom(func(a, b): return str(a["time"]) < str(b["time"]))
	return leg


static func _flights(data, rng: RandomNumberGenerator, codes: Array, targets: Array, t_codes: Array, prefer: Dictionary, here: String) -> Array:
	var flights: Array = []
	for code in codes:
		var city := ""
		for k in range(targets.size()):
			if t_codes[k] == code:
				city = targets[k]
		if city == "":
			city = str(prefer.get(code, ""))
		if city == "":
			city = _pick_city(data, code, here, rng)
		if city == "":
			continue
		flights.append({"city": city, "code": code, "time": "", "gate": "%s%d" % [GATES[rng.randi_range(0, GATES.size() - 1)], rng.randi_range(1, 24)],
			"flight": "GD %d" % rng.randi_range(100, 989)})
	_assign_times(flights, rng)
	return flights


static func _all_ambiguous(data, items: Array, flights: Array) -> bool:
	if items.is_empty():
		return false
	for it in items:
		if fits_list(data, it, flights).size() < 2:
			return false
	return true


## How much adding `cand` to the board makes the destination's facts ambiguous: a fact only
## the destination has on the board so far counts 10, one already shared counts 1.
static func _ambiguity_gain(data, target: String, codes: Array, cand: String) -> int:
	var g := 0
	for cat in ["symbol", "language", "continent", "drive", "season"]:
		var tv = fact(data, target, cat)
		if tv == null or fact(data, cand, cat) != tv:
			continue
		var sharing := 0
		for c in codes:
			if c != target and fact(data, c, cat) == tv:
				sharing += 1
		g += 10 if sharing == 0 else 1
	return g


static func _pick_city(data, code: String, here: String, rng: RandomNumberGenerator) -> String:
	var ids: Array = []
	for id in data.cities:
		if id != here and str(data.cities[id].get("country_code", "")) == code:
			ids.append(id)
	if ids.is_empty():
		return ""
	ids.sort()
	return ids[rng.randi_range(0, ids.size() - 1)]


static func _valid_times() -> Array:
	var out: Array = []
	for h in range(6, 24):
		for m in range(0, 60, 5):
			out.append("%02d:%02d" % [h, m])
	return out


static func _assign_times(flights: Array, rng: RandomNumberGenerator) -> void:
	var all := _valid_times()
	_shuffle(all, rng)
	for k in range(flights.size()):
		flights[k]["time"] = all[k]


## Evidence about the destination for a single-target leg.
static func _plan_items(data, rng: RandomNumberGenerator, lv: int, target: String, flights: Array) -> Array:
	var t_code: String = str(data.cities[target]["country_code"])
	var t_flight: Dictionary = {}
	for f in flights:
		if f["city"] == target:
			t_flight = f
	var cands: Array = []   # [item, fits]
	var cats: Array = ["currency" if lv == 1 else "symbol", "language", "continent", "drive", "season"]
	for cat in cats:
		var v = fact(data, t_code, cat)
		if v == null:
			continue
		var it := {"cat": cat, "value": str(v)}
		cands.append([it, fits_list(data, it, flights)])
	_shuffle(cands, rng)
	var items: Array = []
	var remaining: Array = flights.map(func(f): return f["city"])
	if lv == 1:
		# Early cases: a flag sticker or the most telling fact, plus one more.
		cands.sort_custom(func(a, b): return (a[1] as Array).size() < (b[1] as Array).size())
		if rng.randf() < 0.5:
			items.append({"cat": "flag", "value": t_code})
			remaining = [target]
		for c in cands:
			if items.size() >= 2:
				break
			items.append(c[0])
			remaining = remaining.filter(func(x): return x in c[1])
	else:
		var ambiguous: Array = cands.filter(func(c): return (c[1] as Array).size() >= 2 and (c[1] as Array).size() < flights.size())
		for c in ambiguous:
			if items.size() >= 2:
				break
			var next: Array = remaining.filter(func(x): return x in c[1])
			if next.size() < remaining.size():
				items.append(c[0])
				remaining = next
		if items.is_empty() and not cands.is_empty():
			cands.sort_custom(func(a, b): return (a[1] as Array).size() < (b[1] as Array).size())
			items.append(cands[0][0])
			remaining = remaining.filter(func(x): return x in cands[0][1])
	if remaining.size() > 1 or lv == 3:
		var tk := _ticket(rng, lv, t_flight, flights, remaining)
		if not tk.is_empty():
			items.append(tk)
	for k in range(items.size()):
		var it: Dictionary = items[k]
		it["id"] = "i%d" % k
		it["kind"] = KIND[it["cat"]]
		_dress(rng, it)
	return items


## A torn boarding pass: a departure time with digits missing. It always fits the real
## flight, never another flight still in `remaining`, and (from case 4) at least one more.
static func _ticket(rng: RandomNumberGenerator, lv: int, t_flight: Dictionary, flights: Array, remaining: Array) -> Dictionary:
	var t_time: String = t_flight["time"]
	var others: Array = flights.filter(func(f): return f["city"] != t_flight["city"])
	var rivals: Array = others.filter(func(f): return f["city"] in remaining)
	var helpers: Array = others.filter(func(f): return not f["city"] in remaining)
	var positions := [0, 1, 3, 4]
	for _attempt in range(40):
		var hide: Array = positions.duplicate()
		_shuffle(hide, rng)
		hide = hide.slice(0, 1 if lv <= 2 else 2)
		var pat := ""
		for k in range(t_time.length()):
			pat += "?" if k in hide else t_time[k]
		var used: Array = flights.map(func(f): return f["time"])
		var free: Array = _valid_times().filter(func(t): return not t in used)
		_shuffle(free, rng)
		# Rivals must not match; move any that do.
		var ok := true
		for r in rivals:
			if time_matches(pat, r["time"]):
				var alt: Array = free.filter(func(t): return not time_matches(pat, t))
				if alt.is_empty():
					ok = false
					break
				r["time"] = alt[0]
				free.erase(alt[0])
		if not ok:
			continue
		if lv >= 2 and not helpers.is_empty():
			var matching: Array = helpers.filter(func(f): return time_matches(pat, f["time"]))
			if matching.is_empty():
				var alt2: Array = free.filter(func(t): return time_matches(pat, t))
				if alt2.is_empty():
					continue
				helpers[rng.randi_range(0, helpers.size() - 1)]["time"] = alt2[0]
		var gate: String = t_flight["gate"]
		return {"cat": "time", "value": pat, "gate": gate.substr(0, 1) + "?"}
	return {}


## Things from the city you are in (local money, the local paper): true, but no use.
static func _plan_local(data, rng: RandomNumberGenerator, lv: int, here_code: String, flights: Array, items: Array) -> Array:
	if lv < 2:
		return []
	var out: Array = []
	var cats: Array = ["symbol", "language"]
	_shuffle(cats, rng)
	var taken: Array = items.map(func(i): return i["cat"])
	for cat in cats:
		if out.size() >= (1 if lv == 2 else 2):
			break
		var v = fact(data, here_code, cat)
		if v == null:
			continue
		var it := {"cat": cat, "value": str(v), "local": true, "id": "l%d" % out.size(), "kind": KIND[cat]}
		# Same value as a real clue of the leg would just duplicate it: skip.
		var dup := false
		for i in items:
			if i["cat"] == cat and str(i["value"]) == str(v):
				dup = true
		if dup or (cat in taken and lv == 2 and out.size() > 0):
			continue
		_dress(rng, it)
		out.append(it)
	return out


## Where things are: the witness may hold the money (how they paid); the rest is in the room.
static func _plan_room_and_witness(rng: RandomNumberGenerator, lv: int, leg: Dictionary) -> void:
	var items: Array = leg["items"]
	var local: Array = leg["local"]
	var pay := ""
	var bill_idx := -1
	for k in range(items.size()):
		if items[k]["kind"] == "bill":
			bill_idx = k
	if bill_idx >= 0 and (lv == 1 or rng.randf() < 0.5):
		pay = items[bill_idx]["id"]
	var local_bill := ""
	for l in local:
		if l["kind"] == "bill":
			local_bill = l["id"]
	if pay == "" and local_bill != "":
		pay = local_bill
	leg["witness"] = {"pay": pay}
	var scene: String = leg.get("scene", "hotel")
	var spots: Array = (SCENE_SPOTS[scene] as Array).duplicate()
	_shuffle(spots, rng)
	var room := {}
	var secret: Array = SECRET_SPOTS[scene]
	var pad: String = secret[rng.randi_range(0, secret.size() - 1)]
	room[pad] = {"type": "notepad"}
	spots.erase(pad)
	for it in items + local:
		if it["id"] == pay:
			continue
		if room.size() >= LOOKS:
			break
		room[spots.pop_front()] = {"type": "item", "id": it["id"]}
	leg["room"] = room


## Display details (amount, gate) that don't change what the item means.
static func _dress(rng: RandomNumberGenerator, it: Dictionary) -> void:
	if it["kind"] == "bill":
		it["amount"] = AMOUNTS[rng.randi_range(0, AMOUNTS.size() - 1)]
	if it["kind"] == "receipt":
		it["value"] = str(it["value"])


static func _shuffle(arr: Array, rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp
