extends RefCounted
## Draft and confirmation rules for original PK registered officers.

const Definitions := preload("res://core/data/army_definitions.gd")
const InputEncoding := preload("res://core/data/original_text_encoding.gd")
const ABILITIES := ["leadership", "strength", "intelligence", "politics"]
const FIRST_SLOT := 700
const SLOT_COUNT := 100
const FIRST_PORTRAIT := 686
const PORTRAIT_COUNT := 100
const MIN_BIRTH_YEAR := 135
const MAX_BIRTH_YEAR := 265
const NORMAL_BUDGET := 35
const SORCERY := 30
const TACTIC_COSTS := [
	3, 8, 16, 4, 10, 18, 5, 12, 20, 4, 10, 18, 6, 10, 20,
	6, 6, 12, 22, 1, 6, 8, 14, 2, 6, 12, 22, 2, 8, 16, 22,
]
const BELIEFS := [
	[Vector2i(11, 15), Vector2i(11, 15)],
	[Vector2i(11, 15), Vector2i(0, 5)],
	[Vector2i(6, 10), Vector2i(6, 10)],
	[Vector2i(6, 10), Vector2i(11, 15)],
	[Vector2i(0, 5), Vector2i(11, 15)],
]
const TEXT_LIMITS := {"surname": 4, "given_name": 4, "courtesy": 4, "reading": 10, "biography": 151}
const TEMPLATES := "res://assets/original/art/officer-registration.json"

var record: Dictionary
var unlimited := false
var _sorcery_clicks := 0


func start(registry: Dictionary, rng: RandomNumberGenerator) -> void:
	var portraits := {}
	for saved: Dictionary in registry.values():
		portraits[saved["portrait"]] = true
	var portrait := FIRST_PORTRAIT
	for id in range(FIRST_PORTRAIT, FIRST_PORTRAIT + PORTRAIT_COUNT):
		if not portraits.has(id):
			portrait = id
			break
	record = {
		"surname": "", "given_name": "", "courtesy": "", "reading": "", "biography": "",
		"portrait": portrait, "female": false, "birth_year": 150, "belief": 0, "disposition": 0,
		"leadership": 50, "strength": 50, "intelligence": 50, "politics": 50,
		"parent": -1, "affinity_officer": -1, "learned": 0,
	}
	unlimited = false
	choose_belief(0, rng)


func edit(saved: Dictionary) -> void:
	record = saved.duplicate(true)
	unlimited = (record["proficiency"] as Array).any(func(value: int) -> bool: return value >= 900)
	_sorcery_clicks = 0


func choose_belief(belief: int, rng: RandomNumberGenerator) -> void:
	var bounds: Array = BELIEFS[belief]
	record["belief"] = belief
	record["honor"] = rng.randi_range(bounds[0].x, bounds[0].y)
	record["ambition"] = rng.randi_range(bounds[1].x, bounds[1].y)
	reset_tactic_streak()


func points_left() -> int:
	var budget := 10000 if unlimited else NORMAL_BUDGET
	var learned: int = record["learned"]
	for tactic in TACTIC_COSTS.size():
		if learned & (1 << tactic):
			budget -= TACTIC_COSTS[tactic]
	return maxi(0, budget)


func toggle_tactic(tactic: int) -> bool:
	var flag := 1 << tactic
	var learned: int = record["learned"]
	var selected := (learned & flag) != 0
	if not selected and points_left() < TACTIC_COSTS[tactic]:
		return false
	if tactic == SORCERY:
		_sorcery_clicks += 1
		if _sorcery_clicks >= 20:
			unlimited = true
			return true
	else:
		reset_tactic_streak()
	record["learned"] = learned ^ flag
	return true


func reset_tactic_streak() -> void:
	_sorcery_clicks = 0


func set_text(field: String, input: String) -> bool:
	var encoded := InputEncoding.encode(input, field == "biography")
	if (not input.is_empty() and encoded.is_empty()) or encoded.size() > TEXT_LIMITS[field]:
		return false
	record[field] = input
	reset_tactic_streak()
	return true


func confirm(rng: RandomNumberGenerator, registry := {}) -> Dictionary:
	if record["surname"].strip_edges().is_empty() or record["given_name"].strip_edges().is_empty():
		return {}
	var original := _named_template(record["surname"] + record["given_name"], registry)
	if not original.is_empty():
		return original
	var saved := record.duplicate(true)
	var roll := rng.randi_range(0, 99)
	var lifespan := 4 + int(roll >= 10) + int(roll >= 30) + int(roll >= 60)
	var learned: int = saved["learned"]
	var groups := Definitions.new(19).tactic_groups
	var counts: Array[int] = []
	counts.resize(9)
	counts.fill(0)
	for tactic in TACTIC_COSTS.size():
		if learned & (1 << tactic):
			counts[groups[tactic]] += 1
	var all_groups := not counts.has(0)
	var proficiency: Array[int] = []
	var mastery := 0
	for group in counts.size():
		if unlimited:
			proficiency.append(rng.randi_range(900, 949))
		elif learned == 0:
			proficiency.append(rng.randi_range(500, 599))
		elif counts[group] > 0:
			proficiency.append(200 * counts[group] + rng.randi_range(0, 99))
		else:
			proficiency.append(0)
		if unlimited or learned == 0 or all_groups or counts[group] >= 2:
			mastery |= 8 << group
	saved["proficiency"] = proficiency
	saved["proficiency_talents"] = mastery
	saved["lifespan"] = 7 if unlimited else lifespan
	return saved


static func _named_template(name: String, registry: Dictionary) -> Dictionary:
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TEMPLATES))
	for entry: Dictionary in source["templates"]:
		if not entry["names"].has(name):
			continue
		var record: Dictionary = entry["record"].duplicate(true)
		var template := int(record["template"])
		if registry.values().any(func(saved: Dictionary) -> bool: return saved.get("template", -1) == template):
			return {}
		for key: String in record:
			if record[key] is float:
				record[key] = int(record[key])
		var proficiency: Array[int] = []
		for value: float in record["proficiency"]:
			proficiency.append(int(value))
		record["proficiency"] = proficiency
		return record
	return {}


static func next_slot(registry: Dictionary) -> int:
	for id in range(FIRST_SLOT, FIRST_SLOT + SLOT_COUNT):
		if not registry.has(id):
			return id
	return -1


static func tutorial_reward(registry: Dictionary) -> Dictionary:
	var granted := registry.duplicate()
	for name: String in ["馬雲騄", "黃月英"]:
		var record := _named_template(name, registry)
		if record.is_empty():
			return {"error": ERR_ALREADY_EXISTS}
		var id := next_slot(granted)
		if id == -1:
			return {"error": ERR_CANT_CREATE}
		granted[id] = record
	return {"error": OK, "records": granted}


static func birth_year_range(registry: Dictionary, reference: int) -> Vector2i:
	var birth: int = registry[reference]["birth_year"]
	var earliest := birth
	var latest := birth
	for person: Dictionary in registry.values():
		if person.get("template", -1) >= 0:
			continue
		earliest = mini(earliest, person["birth_year"])
		latest = maxi(latest, person["birth_year"])
	return Vector2i(birth + MIN_BIRTH_YEAR - earliest, birth + MAX_BIRTH_YEAR - latest)


static func shift_birth_years(registry: Dictionary, reference: int, year: int) -> Error:
	if not registry.has(reference) or registry[reference].get("template", -1) >= 0:
		return ERR_INVALID_PARAMETER
	var bounds := birth_year_range(registry, reference)
	if year < bounds.x or year > bounds.y:
		return ERR_PARAMETER_RANGE_ERROR
	var difference: int = year - registry[reference]["birth_year"]
	for officer: Dictionary in registry.values():
		if officer.get("template", -1) < 0:
			officer["birth_year"] += difference
	return OK


static func person_from_record(id: int, record: Dictionary, historical_people: Dictionary) -> GameState.Person:
	var person := GameState.Person.new()
	person.id = id
	person.surname = record["surname"]
	person.given_name = record["given_name"]
	person.surname_code = InputEncoding.encode(person.surname)
	person.given_name_code = InputEncoding.encode(person.given_name)
	person.portrait = record["portrait"]
	person.female = record["female"]
	person.character_key = record.get("template", id)
	if person.character_key < 0:
		person.character_key = id
	person.status = 7
	person.rank = -1
	person.default_tactic = -1
	person.location = -1
	person.home_site = -1
	person.emblem = -1
	person.parent = record["parent"]
	person.birth_year_offset = record["birth_year"] - 130
	person.service_year_offset = person.birth_year_offset + 14
	person.force_affinity.resize(50)
	person.force_affinity.fill(50)
	person.disposition = record["disposition"]
	person.honor = record["honor"]
	person.ambition = record["ambition"]
	person.lifespan = record["lifespan"]
	person.proficiency.assign(record["proficiency"])
	person.proficiency_talents = record["proficiency_talents"]
	for field: String in ABILITIES:
		person.set(field, record[field])
		person.set("effective_" + field, record[field])
	for tactic in 41:
		var learned := int((record["learned"] & (1 << tactic)) != 0)
		person.skill_levels.append(learned * 2)
		person.tactic_count += learned
	for source_id in FIRST_SLOT:
		var source: GameState.Person = historical_people.get(source_id)
		if source != null and source.emblem >= 0 and source.surname_code.slice(0, 2) == person.surname_code.slice(0, 2):
			person.emblem = source.emblem
			person.name_sort_key = source.name_sort_key
			break
	return person
