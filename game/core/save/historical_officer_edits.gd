extends RefCounted
## The title editor records a full attribute snapshot from the Heroes scenario.

const WorldEdit = preload("res://core/commands/world_edit.gd")
const ProfileFile = preload("res://core/save/profile_file.gd")
const BASE_CAMPAIGN := "china_281_heroes"
const PROFILE := "user://historical-officer-edits.cfg"
const SECTION := "HistoricalOfficers"
const FORMAT_VERSION := 1
const TACTIC_COUNT := 41


static func candidates(state: GameState) -> Array[int]:
	var ids: Array[int] = []
	for person: GameState.Person in state.persons.values():
		if person.id < 700 and person.status in range(9):
			ids.append(person.id)
	ids.sort_custom(func(a: int, b: int) -> bool: return state.persons[a].name_sort_key < state.persons[b].name_sort_key)
	return ids


static func load_profile(path: String) -> Dictionary:
	var profile := ConfigFile.new()
	if path.is_empty() or not FileAccess.file_exists(path):
		return {"error": OK, "officers": {}}
	var error := profile.load(path)
	if error != OK:
		return {"error": error, "officers": {}}
	if profile.get_value("Profile", "Version", 0) != FORMAT_VERSION or not profile.has_section(SECTION):
		return {"error": ERR_INVALID_DATA, "officers": {}}
	var officers := {}
	for key: String in profile.get_section_keys(SECTION):
		var values: Variant = profile.get_value(SECTION, key)
		if not key.is_valid_int() or int(key) not in range(700) or not _valid_record(values):
			return {"error": ERR_INVALID_DATA, "officers": {}}
		officers[int(key)] = values
	return {"error": OK, "officers": officers}


static func save_profile(path: String, state: GameState, drafts: Dictionary) -> Error:
	if path.is_empty():
		return ERR_INVALID_PARAMETER
	var profile := ConfigFile.new()
	profile.set_value("Profile", "Version", FORMAT_VERSION)
	for id: int in candidates(state):
		var original := WorldEdit.officer_values(state, state.persons[id], false)
		var values: Dictionary = drafts[id].duplicate()
		if not WorldEdit.officer_values_valid(original, values):
			return ERR_INVALID_DATA
		var learned := 0
		for tactic in TACTIC_COUNT:
			if values["skill_levels"][tactic] == 2:
				learned |= 1 << tactic
		values.erase("skill_levels")
		values["learned"] = learned
		profile.set_value(SECTION, str(id), values)
	return ProfileFile.save(profile, path)


static func apply(state: GameState, officers: Dictionary) -> void:
	for id: int in officers:
		var person: GameState.Person = state.persons.get(id)
		if person == null or person.status not in range(9):
			continue
		var values: Dictionary = officers[id].duplicate()
		var levels := person.skill_levels.duplicate()
		var learned: int = values["learned"]
		for tactic in TACTIC_COUNT:
			if learned & (1 << tactic):
				levels[tactic] = 2
			elif levels[tactic] == 2:
				levels[tactic] = 0
		values["skill_levels"] = levels
		WorldEdit.write_officer(state, person, values)


static func _valid_record(record: Variant) -> bool:
	if record is not Dictionary or record.size() != 12:
		return false
	for key: String in WorldEdit.ABILITIES + WorldEdit.PERSONAL_FIELDS + ["disposition"]:
		var value: Variant = record.get(key)
		var limits: Vector2i = WorldEdit.OFFICER_LIMITS[key]
		if not value is int or value < limits.x or value > limits.y:
			return false
	var proficiency: Variant = record.get("proficiency")
	if not proficiency is Array or proficiency.size() != 9:
		return false
	for value: Variant in proficiency:
		if not value is int or value not in range(1001):
			return false
	var talents: Variant = record.get("proficiency_talents")
	var learned: Variant = record.get("learned")
	return talents is int and (talents & ~0xff8) == 0 and learned is int and learned >= 0 and learned < (1 << TACTIC_COUNT)
