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
# Pursuit (ADR-0017)
var pstars: Dictionary = {}  # case_id -> best stars
var pbest: Dictionary = {}   # case_id -> best score
var endless_best := 0        # best endless score
var endless_cities := 0      # most cities reached in one endless run
var daily_date := ""         # date of the last daily case played ("YYYY-MM-DD")
var daily_best := 0          # best score on that date
var daily_won := ""          # last date the daily case was won
var daily_streak := 0        # consecutive days won
var postcards: Array = []    # city ids reached at least once
var gallery: Array = []      # thieves arrested at least once
var path: String = SAVE_PATH


func _init(p_path: String = SAVE_PATH) -> void:
	path = p_path


func load_file() -> void:
	stars = {}
	flags = {}
	loadout = []
	pstars = {}
	pbest = {}
	endless_best = 0
	endless_cities = 0
	daily_date = ""
	daily_best = 0
	daily_won = ""
	daily_streak = 0
	postcards = []
	gallery = []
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
	if parsed is Dictionary and parsed.get("pursuit") is Dictionary:
		var pd: Dictionary = parsed["pursuit"]
		for k in pd.get("stars", {}):
			pstars[k] = int(pd["stars"][k])
		for k in pd.get("best", {}):
			pbest[k] = int(pd["best"][k])
		endless_best = int(pd.get("endless_best", 0))
		endless_cities = int(pd.get("endless_cities", 0))
		daily_date = str(pd.get("daily_date", ""))
		daily_best = int(pd.get("daily_best", 0))
		daily_won = str(pd.get("daily_won", ""))
		daily_streak = int(pd.get("daily_streak", 0))
		for c in pd.get("postcards", []):
			postcards.append(str(c))
		for g in pd.get("gallery", []):
			gallery.append(str(g))


func save_file() -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"version": 1, "stars": stars, "flags": flags, "loadout": loadout, "pursuit": {
			"stars": pstars, "best": pbest, "endless_best": endless_best, "endless_cities": endless_cities,
			"daily_date": daily_date, "daily_best": daily_best, "daily_won": daily_won, "daily_streak": daily_streak,
			"postcards": postcards, "gallery": gallery}}))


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


## Rank from the pursuit cases' stars and the escapes' stars (ADR-0017).
func rank() -> Dictionary:
	var current: Dictionary = RANKS[0][1]
	for r in RANKS:
		if rank_stars() >= int(r[0]):
			current = r[1]
	return current


func rank_stars() -> int:
	var t := p_total_stars()
	for k in stars:
		if str(k).begins_with("escape_"):
			t += int(stars[k])
	return t


# ---------------------------------------------------------------- pursuit (ADR-0017)

## Store a finished case. Returns true if it is a new best score.
func p_record(case_id: String, earned: int, score: int) -> bool:
	pstars[case_id] = maxi(int(pstars.get(case_id, 0)), earned)
	var record := score > int(pbest.get(case_id, 0))
	if record:
		pbest[case_id] = score
	return record


func p_stars(case_id: String) -> int:
	return int(pstars.get(case_id, 0))


func p_best(case_id: String) -> int:
	return int(pbest.get(case_id, 0))


## Case N is open when case N-1 was won (case 1 always).
func p_unlocked(case_number: int, cases_by_number: Dictionary) -> bool:
	if case_number <= 1:
		return true
	var prev = cases_by_number.get(case_number - 1)
	return prev != null and p_stars(prev["id"]) > 0


func p_total_stars() -> int:
	var t := 0
	for k in pstars:
		t += int(pstars[k])
	return t


## Endless run over. Returns true if it is a new best score.
func endless_record(score: int, cities: int) -> bool:
	endless_cities = maxi(endless_cities, cities)
	if score > endless_best:
		endless_best = score
		return true
	return false


## Daily case played on `date` (yesterday = the day before, both "YYYY-MM-DD").
## Winning on consecutive days grows the streak. Returns true if it is today's best.
func daily_record(date: String, yesterday: String, won: bool, score: int) -> bool:
	if daily_date != date:
		daily_date = date
		daily_best = 0
	if won and daily_won != date:
		daily_streak = daily_streak + 1 if daily_won == yesterday else 1
		daily_won = date
	if score > daily_best:
		daily_best = score
		return true
	return false


## Streak shown today: it is broken if neither today nor yesterday was won.
func streak_now(date: String, yesterday: String) -> int:
	return daily_streak if daily_won in [date, yesterday] else 0


## Add cities / a thief to the collection; returns the ones that are new.
func collect_postcards(cities: Array) -> Array:
	var fresh: Array = []
	for c in cities:
		if not c in postcards:
			postcards.append(c)
			fresh.append(c)
	return fresh


func collect_thief(id: String) -> bool:
	if id in gallery:
		return false
	gallery.append(id)
	return true
