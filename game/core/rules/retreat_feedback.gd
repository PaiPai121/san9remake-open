extends RefCounted
## Original retreat lines and reports, prepared without consuming live RNG.

const ROOTS := [0x27c5, 0x27ce, 0x27d7, 0x27e0, 0x2824]
const REPORTS := [0x2748, 0x2749, 0x274a, 0x274b, 0x2739]
const TEMPLATE := "res://imported/messages/retreat.json"
static var _data := {}


static func prepare(state: GameState, army_id: int, decision: int) -> Dictionary:
	if not state.armies.has(army_id) or decision < 0 or decision >= ROOTS.size():
		return {"error": ERR_INVALID_PARAMETER}
	var army: GameState.Army = state.armies[army_id]
	var city := state.building(army.source_city)
	if army.officers.is_empty() or city == null:
		return {"error": ERR_UNAVAILABLE}
	var person: GameState.Person = state.persons[army.officers[0]]
	var rng := RandomNumberGenerator.new()
	rng.state = state.rng.state
	var line := render_line(person, city, decision, rng.randi_range(0, 2))
	var report := render_report(person, city, decision)
	if line.is_empty() or report.is_empty():
		return {"error": ERR_FILE_CORRUPT}
	return {"error": OK, "line": line, "report": report, "rng_before": state.rng.state, "rng_after": rng.state}


static func render_line(person: GameState.Person, city: RefCounted, decision: int, variant: int) -> PackedByteArray:
	if decision < 0 or decision >= ROOTS.size() or variant < 0 or variant > 2:
		return PackedByteArray()
	var choice := person.disposition if person.disposition in [0, 1, 2] else 3
	var leaf: int = ROOTS[decision] + 1 + (0 if person.female else 4) + choice
	var variants: Array = _metadata()["lines"].get(str(leaf), [])
	if variants.size() != 3:
		return PackedByteArray()
	return _render(String(variants[variant]).hex_decode(), person, city)


static func render_report(person: GameState.Person, city: RefCounted, decision: int) -> PackedByteArray:
	if decision < 0 or decision >= REPORTS.size():
		return PackedByteArray()
	return _render(String(_metadata()["reports"].get(str(REPORTS[decision]), "")).hex_decode(), person, city)


static func _render(raw: PackedByteArray, person: GameState.Person, city: RefCounted) -> PackedByteArray:
	var result := PackedByteArray()
	var cursor := 0
	while cursor < raw.size() and raw[cursor] != 5:
		if raw[cursor] == 2:
			if cursor + 2 >= raw.size():
				return PackedByteArray()
			var atom := raw.slice(cursor, cursor + 3)
			if atom == PackedByteArray([2, 1, 0xda]):
				result.append_array(_field("person_prefix_hex"))
				result.append_array(_without_terminator(person.surname_code))
				result.append_array(_without_terminator(person.given_name_code))
			elif atom == PackedByteArray([2, 0x3d, 0xa8]):
				result.append_array(_field("building_prefix_hex"))
				result.append_array(_without_terminator(city.name_code))
			else:
				return PackedByteArray()
			result.append_array(_field("name_suffix_hex"))
			cursor += 3
		else:
			result.append(raw[cursor])
			cursor += 1
	result.append(0)
	return result


static func _field(key: String) -> PackedByteArray:
	return _without_terminator(String(_metadata()[key]).hex_decode())


static func _without_terminator(bytes: PackedByteArray) -> PackedByteArray:
	var end := bytes.find(0)
	return bytes if end < 0 else bytes.slice(0, end)


static func _metadata() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string(TEMPLATE))
	return _data
