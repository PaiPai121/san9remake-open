extends RefCounted
## Independent officer records are carried between campaigns by the title.

const Registration := preload("res://core/commands/officer_registration.gd")
const InputEncoding := preload("res://core/data/original_text_encoding.gd")
const ProfileFile := preload("res://core/save/profile_file.gd")
const PATH := "user://registered-officers.cfg"
const SECTION := "RegisteredOfficers"
const VERSION := 1


static func load_records(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"error": OK, "records": {}}
	var profile := ConfigFile.new()
	var error := profile.load(path)
	if error != OK:
		return {"error": error, "records": {}}
	if profile.get_value("Profile", "Version", 0) != VERSION:
		return {"error": ERR_INVALID_DATA, "records": {}}
	var records := {}
	if profile.has_section(SECTION):
		for key: String in profile.get_section_keys(SECTION):
			var record: Variant = profile.get_value(SECTION, key)
			if not key.is_valid_int() or not _valid_slot(int(key)) or not valid(record):
				return {"error": ERR_INVALID_DATA, "records": {}}
			records[int(key)] = record
	return {"error": OK, "records": records}


static func save_records(path: String, records: Dictionary) -> Error:
	if path.is_empty():
		return ERR_INVALID_PARAMETER
	var profile := ConfigFile.new()
	profile.set_value("Profile", "Version", VERSION)
	for id: int in records:
		if not _valid_slot(id) or not valid(records[id]):
			return ERR_INVALID_DATA
		profile.set_value(SECTION, str(id), records[id])
	return ProfileFile.save(profile, path)


static func erase(records: Dictionary, slots: Array[int]) -> void:
	for id: int in slots:
		records.erase(id)
	for record: Dictionary in records.values():
		for field: String in ["parent", "affinity_officer"]:
			if record[field] in slots:
				record[field] = -1


static func _valid_slot(id: int) -> bool:
	return id in range(Registration.FIRST_SLOT, Registration.FIRST_SLOT + Registration.SLOT_COUNT)


static func valid(record: Variant) -> bool:
	if record is not Dictionary:
		return false
	for field: String in Registration.TEXT_LIMITS:
		var value: Variant = record.get(field)
		if value is not String:
			return false
		var encoded := InputEncoding.encode(value, field == "biography")
		if (encoded.is_empty() and not value.is_empty()) or encoded.size() > Registration.TEXT_LIMITS[field]:
			return false
	if record["surname"].strip_edges().is_empty() or record["given_name"].strip_edges().is_empty():
		return false
	var limits := {
		"portrait": Vector2i(0, 835), "belief": Vector2i(0, 4), "disposition": Vector2i(0, 3),
		"birth_year": Vector2i(130, 385),
		"parent": Vector2i(-1, 849), "affinity_officer": Vector2i(-1, 849),
		"honor": Vector2i(0, 15), "ambition": Vector2i(0, 15), "lifespan": Vector2i(0, 7),
		"proficiency_talents": Vector2i(0, 4088),
	}
	for ability: String in Registration.ABILITIES:
		limits[ability] = Vector2i(1, 100)
	for field: String in limits:
		var value: Variant = record.get(field)
		if not value is int or value < limits[field].x or value > limits[field].y:
			return false
	var proficiency: Variant = record.get("proficiency")
	if proficiency is not Array or proficiency.size() != 9:
		return false
	for value: Variant in proficiency:
		if not value is int or value not in range(1001):
			return false
	var learned: Variant = record.get("learned")
	return (
		record.get("female") is bool and learned is int and learned >= 0 and learned < (1 << 41)
		and (record["proficiency_talents"] & ~0xff8) == 0 and record.get("template", -1) in [-1, 664, 665]
	)
