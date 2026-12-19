## Campaign progress: best stars per case, unlocking and detective rank. Saved to user://.
extends RefCounted

const SAVE_PATH := "user://progress.json"
const RANKS := [
	[0, {"es": "Novato", "en": "Rookie"}],
	[6, {"es": "Agente de campo", "en": "Field Agent"}],
	[14, {"es": "Inspector", "en": "Inspector"}],
	[22, {"es": "Inspector jefe", "en": "Chief Inspector"}],
	[32, {"es": "Comandante", "en": "Commander"}],
	[42, {"es": "Director", "en": "Director"}],
]

var stars: Dictionary = {}   # case_id -> best stars (0..3); 0 = played but not solved
var flags: Dictionary = {}   # e.g. "tutorial_detective_done": true (old saves have none)
var loadout: Array = []      # gear ids chosen for the next case (ADR-0015 §5)
var path: String = SAVE_PATH
# ADR-0020: daily case, endless run, collection
var daily: Dictionary = {}    # "YYYY-MM-DD" -> best stars that day (0 = played, not solved)
var streak := 0               # days in a row with the daily case solved
var streak_last := ""         # date of the last solved daily case
var endless_best := 0         # most cases solved in one endless run
var postcards: Array = []     # city ids reached on the trail
var caught: Array = []        # suspect ids arrested


func _init(p_path: String = SAVE_PATH) -> void:
	path = p_path


func load_file() -> void:
	stars = {}
	flags = {}
	loadout = []
	daily = {}
	streak = 0
	streak_last = ""
	endless_best = 0
	postcards = []
	caught = []
	if not FileAccess.file_exists(path):
		return
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if parsed is Dictionary and parsed.get("stars") is Dictionary:
		for k in parsed["stars"]:
			stars[k] = int(parsed["stars"][k])
	if parsed is Dictionary and parsed.get("flags") is Dictionary:
		for k in parsed["flags"]:
			flags[k] = bool(parsed["flags"][k])
	if parsed is Dictionary and parsed.get("loadout") is Array:
		for g in parsed["loadout"]:
			loadout.append(str(g))
	if not parsed is Dictionary:
		return
	if parsed.get("daily") is Dictionary:
		for k in parsed["daily"]:
			daily[str(k)] = int(parsed["daily"][k])
	streak = int(parsed.get("streak", 0))
	streak_last = str(parsed.get("streak_last", ""))
	endless_best = int(parsed.get("endless_best", 0))
	for key in ["postcards", "caught"]:
		if parsed.get(key) is Array:
			var arr: Array = get(key)
			for x in parsed[key]:
				if not str(x) in arr:
					arr.append(str(x))


func save_file() -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"version": 1, "stars": stars, "flags": flags, "loadout": loadout,
			"daily": daily, "streak": streak, "streak_last": streak_last, "endless_best": endless_best,
			"postcards": postcards, "caught": caught}))


func flag(key: String) -> bool:
	return bool(flags.get(key, false))


func set_flag(key: String, value := true) -> void:
	flags[key] = value


func record(case_id: String, earned: int) -> void:
	stars[case_id] = max(int(stars.get(case_id, 0)), earned)


func best(case_id: String) -> int:
	return int(stars.get(case_id, 0))


func is_solved(case_id: String) -> bool:
	return best(case_id) > 0


## Case N is unlocked when case N-1 is solved (case 1 always).
func is_unlocked(case_number: int, cases_by_number: Dictionary) -> bool:
	if case_number <= 1:
		return true
	var prev = cases_by_number.get(case_number - 1)
	return prev != null and is_solved(prev["id"])


func total_stars() -> int:
	var t := 0
	for k in stars:
		t += int(stars[k])
	return t


func rank() -> Dictionary:
	var current: Dictionary = RANKS[0][1]
	for r in RANKS:
		if total_stars() >= int(r[0]):
			current = r[1]
	return current


# ----------------------------------------------------------- ADR-0020

## Result of the daily case of `date`. A solved day right after the last one grows the streak.
func record_daily(date: String, earned: int) -> void:
	daily[date] = max(int(daily.get(date, 0)), earned)
	if earned <= 0 or streak_last == date:
		return
	streak = streak + 1 if streak_last != "" and _days_between(streak_last, date) == 1 else 1
	streak_last = date


## The streak shown today: it is broken once a whole day passed without solving it.
func streak_now(today: String) -> int:
	if streak_last == "" or _days_between(streak_last, today) > 1:
		return 0
	return streak


func record_endless(solved: int) -> bool:
	if solved > endless_best:
		endless_best = solved
		return true
	return false


func add_postcard(city: String) -> bool:
	if city in postcards:
		return false
	postcards.append(city)
	return true


func add_caught(suspect: String) -> bool:
	if suspect in caught:
		return false
	caught.append(suspect)
	return true


static func _days_between(a: String, b: String) -> int:
	var ta := Time.get_unix_time_from_datetime_string(a + "T12:00:00")
	var tb := Time.get_unix_time_from_datetime_string(b + "T12:00:00")
	return int(round((tb - ta) / 86400.0))
