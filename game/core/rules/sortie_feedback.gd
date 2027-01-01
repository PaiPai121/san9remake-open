extends RefCounted
## Original departure speech for a city sortie. The caller is the
## actual person issuing the command; it is not inferred from a city name.

const SOURCE := "res://imported/sortie/target_warnings.json"
const SELECTOR := "res://imported/patrol/selector.json"
static var _source := {}
static var _ranks: Array = []


static func prepare(state: GameState, army_id: int, caller_id: int) -> Dictionary:
	if not state.armies.has(army_id) or not state.persons.has(caller_id):
		return {"error": ERR_INVALID_PARAMETER}
	var army: GameState.Army = state.armies[army_id]
	if army.officers.is_empty() or not state.persons.has(army.officers[0]) or not state.forces.has(army.owner):
		return {"error": ERR_UNAVAILABLE}
	var speaker: GameState.Person = state.persons[army.officers[0]]
	var caller: GameState.Person = state.persons[caller_id]
	var id := 0x15c9 if speaker.status == 0 else (0x15ca if senior_relative(speaker, caller) else 0x15cd)
	var destination: RefCounted = null
	if army.order_type == 39:
		destination = state.building(army.target_building)
		if destination == null:
			return {"error": ERR_UNAVAILABLE}
		# The female and male ruler/senior branches in this message alias
		# identical source variants. Keep a single copy of each.
		id = 0x168b if speaker.status == 0 else (0x168c if senior_relative(speaker, caller) else 0x168f)
	var random := RandomNumberGenerator.new()
	random.state = state.rng.state
	var variant := random.randi_range(0, 2)
	var text := render_variant(speaker, id, variant, destination)
	if text.is_empty():
		return {"error": ERR_UNAVAILABLE}
	return {"error": OK, "text": text, "speaker": speaker.id, "force": army.owner,
		"sound_id": 19, "message_id": id, "variant": variant, "rng_after": random.state}


static func render_variant(person: GameState.Person, message_id: int, variant: int, destination: RefCounted = null) -> PackedByteArray:
	_load()
	var options: Array = _source["sortie_lines"].get(str(message_id), [])
	if variant < 0 or variant >= options.size():
		return PackedByteArray()
	return render_template(person, String(options[variant]).hex_decode(), destination)


static func render_template(person: GameState.Person, raw: PackedByteArray, destination: RefCounted, military_name := PackedByteArray()) -> PackedByteArray:
	_load()
	var output := PackedByteArray()
	var index := 0
	while index < raw.size():
		if raw[index] == 2:
			var atom := raw.slice(index, index + 3)
			if atom == PackedByteArray([2, 1, 0xe3]):
				output.append_array(person_with_rank(person))
			elif atom == PackedByteArray([2, 1, 0xda]):
				output.append_array(_trim(String(_source["person_prefix_hex"]).hex_decode()))
				output.append_array(_trim(person.surname_code))
				output.append_array(_trim(person.given_name_code))
				output.append_array(_trim(String(_source["name_suffix_hex"]).hex_decode()))
			elif atom == PackedByteArray([2, 0x3d, 0xa8]) and destination != null:
				output.append_array(_trim(String(_source["force_prefix_hex"]).hex_decode()))
				output.append_array(_trim(destination.name_code))
				output.append_array(_trim(String(_source["name_suffix_hex"]).hex_decode()))
			elif atom == PackedByteArray([2, 0x33, 0x79]) and not military_name.is_empty():
				output.append_array(military_name)
			else:
				return PackedByteArray()
			index += 3
		else:
			output.append(raw[index])
			index += 1
	output.append(0)
	return output


static func person_with_rank(person: GameState.Person) -> PackedByteArray:
	_load()
	var result := PackedByteArray()
	if person.rank >= 0 and person.rank < _ranks.size() and person.rank != 76 and int(_ranks[person.rank]["soldier_limit"]) > 10000:
		result.append_array(_trim(String(_source["force_prefix_hex"]).hex_decode()))
		result.append_array(_trim(String(_ranks[person.rank]["name_hex"]).hex_decode()))
		result.append_array(_trim(String(_source["name_suffix_hex"]).hex_decode()))
		result.append_array(String(_source["rank_suffix_hex"]).hex_decode())
	result.append_array(_trim(String(_source["person_prefix_hex"]).hex_decode()))
	result.append_array(_trim(person.surname_code))
	result.append_array(_trim(person.given_name_code))
	result.append_array(_trim(String(_source["name_suffix_hex"]).hex_decode()))
	return result


static func senior_relative(person: GameState.Person, caller: GameState.Person) -> bool:
	var related := person.id == caller.parent or person.parent == caller.id or (person.parent >= 0 and person.parent == caller.parent)
	return person.character_key == 1 or (related and person.birth_year_offset < caller.birth_year_offset)


static func _trim(raw: PackedByteArray) -> PackedByteArray:
	var end := raw.find(0)
	return raw if end < 0 else raw.slice(0, end)


static func _load() -> void:
	if _source.is_empty():
		_source = JSON.parse_string(FileAccess.get_file_as_string(SOURCE))
		_ranks = JSON.parse_string(FileAccess.get_file_as_string(SELECTOR))["rank_definitions"]
