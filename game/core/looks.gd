## What a suspect looks like (ADR-0017): the same numbers the portrait draws with, so the
## features the game talks about ("red scarf", "blonde hair") are always what you see.
## Engine-agnostic: used by the pursuit core (arrest line-up) and by ui/suspect_portrait.gd.
extends RefCounted

const SKINS := 5
const HAIRS := 6
const COATS := 6
## Marks the arrest can ask about (all are drawn on the portrait).
const VISIBLE_MARKS := ["glasses", "scar", "red_scarf", "tattoo", "gold_ring"]
## Hair colours / coats that are easy to tell apart (navy vs dark grey, black vs dark
## brown look alike): only these are ever given as a feature.
const CLEAR_HAIRS := [3, 4, 5]
const CLEAR_COATS := [1, 2, 3, 5]


## {skin, hair, coat, hair_style (2 long, 3 bald), hat}. Story characters can fix it
## with a "look" dictionary; suspects vary by id.
static func look(s: Dictionary) -> Dictionary:
	var id := str(s.get("id", ""))
	var lk: Dictionary = s.get("look", {})
	return {
		"skin": int(lk["skin"]) if lk.has("skin") else _h(id, 1, SKINS),
		"hair": int(lk["hair"]) if lk.has("hair") else _h(id, 2, HAIRS),
		"coat": int(lk["coat"]) if lk.has("coat") else _h(id, 3, COATS),
		"hair_style": int(lk["hair_style"]) if lk.has("hair_style") else _h(id, 4, 4),
		"hat": bool(lk["hat"]) if lk.has("hat") else _h(id, 5, 3) == 0,
	}


static func _h(id: String, salt: int, n: int) -> int:
	return abs(hash(id + str(salt))) % n


## Features someone could spot on this suspect, most telling first.
static func features(s: Dictionary) -> Array:
	var lk := look(s)
	var out: Array = []
	var mark := str(s.get("traits", {}).get("mark", ""))
	if mark in VISIBLE_MARKS:
		out.append("mark_" + mark)
	if lk["hat"]:
		out.append("hat")
	if lk["hair_style"] == 3:
		out.append("bald")
	elif lk["hair_style"] == 2:
		out.append("long_hair")
	if not lk["hat"] and lk["hair_style"] != 3 and lk["hair"] in CLEAR_HAIRS:
		out.append("hair_%d" % lk["hair"])
	if lk["coat"] in CLEAR_COATS:
		out.append("coat_%d" % lk["coat"])
	return out


## Does this suspect show that feature?
static func has_feature(s: Dictionary, f: String) -> bool:
	var lk := look(s)
	if f.begins_with("mark_"):
		return str(s.get("traits", {}).get("mark", "")) == f.substr(5)
	match f:
		"hat":
			return lk["hat"]
		"bald":
			return lk["hair_style"] == 3
		"long_hair":
			return lk["hair_style"] == 2
	if f.begins_with("hair_"):
		return not lk["hat"] and lk["hair_style"] != 3 and lk["hair"] == int(f.substr(5))
	if f.begins_with("coat_"):
		return lk["coat"] == int(f.substr(5))
	return false
