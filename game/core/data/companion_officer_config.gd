extends RefCounted
## Text exchange with the 2014 Companion's San9PKHardPerson.txt.

const BattleOfficers := preload("res://core/rules/battle_officers.gd")
const OFFICERS := 800
const TIERS := 9
const PAIRS := GameState.COMPANION_FRIENDSHIP_COUNT
const EXPERIENCE_BOUNDS := Vector2i(1200, 3000)


static func decode(text: String) -> Dictionary:
	var lines := text.strip_edges().split("\n")
	if lines.size() != OFFICERS + PAIRS + 1:
		return {}
	var words := PackedInt32Array()
	for line in lines:
		var number := line.strip_edges()
		if not number.is_valid_int():
			return {}
		var value := number.to_int()
		if value < 0 or value >= 1 << 26:
			return {}
		words.append(value)
	var tiers := {}
	for id in OFFICERS:
		var word := words[id]
		if word >= 1 << (TIERS * 2):
			return {}
		var levels: Array[int] = []
		for group in TIERS:
			levels.append((word >> (group * 2)) & 3)
		tiers[str(id)] = levels
	var friendships := {}
	for index in PAIRS:
		var word := words[OFFICERS + index]
		var first := word & 1023
		var second := (word >> 10) & 1023
		var bonus := word >> 20
		if first >= OFFICERS or second >= OFFICERS or bonus > 60:
			return {}
		if first == second:
			continue
		var key := GameState.friendship_key(first, second)
		# The original lookup stops at the first match in either direction.
		if not friendships.has(key):
			friendships[key] = bonus
	var experience := words[-1]
	if experience < EXPERIENCE_BOUNDS.x or experience > EXPERIENCE_BOUNDS.y:
		return {}
	return {"tiers": tiers, "friendships": friendships, "experience": experience}


static func encode(records: Dictionary) -> String:
	var friendships: Dictionary = records["friendships"]
	if friendships.size() > PAIRS:
		return ""
	var lines := PackedStringArray()
	for id in OFFICERS:
		var levels: Array = records["tiers"].get(str(id), GameState.DEFAULT_OFFICER_TACTIC_TIERS)
		var word := 0
		for group in TIERS:
			word |= int(levels[group]) << (group * 2)
		lines.append(str(word))
	var pairs := friendships.keys()
	pairs.sort()
	for key: String in pairs:
		var ids := key.split(":")
		lines.append(str(int(ids[0]) | (int(ids[1]) << 10) | (int(friendships[key]) << 20)))
	for index in range(friendships.size(), PAIRS):
		lines.append("0")
	lines.append(str(records["experience"]))
	return "\n".join(lines) + "\n"


static func from_campaign(state: GameState) -> Dictionary:
	var friendships := {} if state.companion_friendship_table else BattleOfficers.original_friendships(state)
	friendships.merge(state.companion_friendships, true)
	var experience := state.companion_experience_limit
	return {"tiers": state.companion_officer_tiers, "friendships": friendships,
		"experience": experience if experience > 0 else GameState.COMPANION_EXPERIENCE_DEFAULT}


static func apply(state: GameState, records: Dictionary) -> void:
	state.companion_officer_tiers = records["tiers"]
	state.companion_friendships = records["friendships"]
	state.companion_friendship_table = true
	state.companion_experience_limit = records["experience"]
