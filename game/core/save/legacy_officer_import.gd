extends RefCounted
## Convert the Traditional Chinese VIII system save's registered roster.

const Encoding = preload("res://core/data/original_text_encoding.gd")
const Registration = preload("res://core/commands/officer_registration.gd")
const Registry = preload("res://core/save/officer_registry.gd")
const HEADER_SIZE := 24
const RECORD_SIZE := 148
const FILE_NAME := "svd_sys.sav"


static func read_roster(bytes: PackedByteArray, registered: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	if bytes.size() < HEADER_SIZE + Registration.SLOT_COUNT * RECORD_SIZE:
		return {"error": ERR_FILE_CORRUPT}
	var portraits := {}
	for record: Dictionary in registered.values():
		portraits[record["portrait"]] = true
	var records := {}
	for index in Registration.SLOT_COUNT:
		var from := HEADER_SIZE + index * RECORD_SIZE
		var raw := bytes.slice(from, from + RECORD_SIZE)
		if raw[0] == 0 or raw[5] == 0:
			continue
		var candidate := _convert(raw, portraits, rng)
		if not Registry.valid(candidate):
			return {"error": ERR_FILE_CORRUPT}
		records[Registration.FIRST_SLOT + index] = candidate
	return {"error": OK, "records": records}


static func _convert(raw: PackedByteArray, portraits: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var honor := raw[52] >> 4
	var ambition := raw[52] & 15
	var female := (raw[52] & 32) != 0
	var courage := raw[54] >> 5
	var caution := (raw[54] >> 2) & 7
	var belief := 4
	if honor >= 11:
		belief = int(ambition < 11)
	elif honor >= 6:
		belief = 2 + int(ambition >= 11)
	var disposition := 1 + int(caution < 5) if courage >= 3 else (0 if caution >= 5 else 3)
	var surname := Encoding.decode(raw.slice(0, 5))
	var given := Encoding.decode(raw.slice(5, 10))
	var courtesy := Encoding.decode(raw.slice(10, 15))
	var reading := " " if raw[15] == 0 else Encoding.decode(raw.slice(15, 26))
	if (raw[10] != 0 and courtesy.is_empty()) or (raw[15] != 0 and reading.is_empty()):
		return {}
	var strength := int(raw[37])
	var leadership := mini(100, (strength + int(raw[40])) / 2 + rng.randi_range(0, 9))
	return {
		"surname": surname, "given_name": given, "courtesy": courtesy, "reading": reading,
		"biography": "", "template": -1, "portrait": _reserve_portrait(portraits, female),
		"birth_year": maxi(130, 100 + int(raw[36])), "female": female,
		"leadership": leadership, "strength": strength, "intelligence": int(raw[38]), "politics": int(raw[39]),
		"belief": belief, "disposition": disposition, "honor": honor, "ambition": ambition,
		"parent": -1, "affinity_officer": -1, "lifespan": 0, "learned": 0,
		"proficiency": [0, 0, 0, 0, 0, 0, 0, 0, 0], "proficiency_talents": 0,
	}


static func _reserve_portrait(portraits: Dictionary, female: bool) -> int:
	for step in Registration.PORTRAIT_COUNT:
		var index := (step + (70 if female else 0)) % Registration.PORTRAIT_COUNT
		var portrait := Registration.FIRST_PORTRAIT + index
		if not portraits.has(portrait):
			portraits[portrait] = true
			return portrait
	return Registration.FIRST_PORTRAIT
