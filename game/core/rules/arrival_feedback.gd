extends RefCounted
## Original paired report for an ordinary army entering a friendly garrison.

const TEMPLATE := "res://imported/messages/arrival.json"
static var _data := {}


static func prepare(state: GameState, army_id: int, location: int = -1) -> Dictionary:
	if not state.armies.has(army_id):
		return {"error": ERR_INVALID_PARAMETER}
	var army: GameState.Army = state.armies[army_id]
	if location < 0:
		location = army.source_city
	var site := state.building(location)
	if army.officers.is_empty() or site == null:
		return {"error": ERR_UNAVAILABLE}
	var incoming: GameState.Person = state.persons[army.officers[0]]
	if not state.forces.has(site.owner):
		return {"error": ERR_UNAVAILABLE, "reason": "Arrival message requires the garrison's force"}
	var canonical: int = state.forces[site.owner].parent_force
	if not state.forces.has(canonical) or not state.forces.has(state.forces[canonical].parent_force):
		return {"error": ERR_UNAVAILABLE, "reason": "Arrival message requires the force ruler"}
	var ruler: GameState.Person = state.persons.get(state.forces[state.forces[canonical].parent_force].ruler)
	if ruler == null:
		return {"error": ERR_UNAVAILABLE, "reason": "Arrival message requires the force ruler"}
	var prefix := "advance_" if army.order_type == 39 and army.military_status not in [4, 7] else ""
	var first := _render(String(_metadata()[prefix + ("ruler_line" if incoming.status == 0 else "officer_line")]).hex_decode(), ruler, incoming, site)
	var second := _render(String(_metadata()[prefix + "report"]).hex_decode(), incoming, null, site)
	if first.is_empty() or second.is_empty():
		return {"error": ERR_FILE_CORRUPT}
	return {"error": OK, "dialog": first, "report": second}


static func commander_change(state: GameState, city_id: int) -> Dictionary:
	var city := state.building(city_id)
	if city == null:
		return {"error": ERR_INVALID_PARAMETER}
	if not state.persons.has(city.commander):
		return {"error": ERR_UNAVAILABLE}
	var person: GameState.Person = state.persons[city.commander]
	var first := _render(String(_metadata()["commander_dialog"]).hex_decode(), person, null, city)
	var second := _render(String(_metadata()["commander_report"]).hex_decode(), person, null, city)
	if first.is_empty() or second.is_empty():
		return {"error": ERR_FILE_CORRUPT}
	return {"error": OK, "dialog": first, "report": second}


static func _render(raw: PackedByteArray, first: GameState.Person, second: GameState.Person, city: RefCounted) -> PackedByteArray:
	var result := PackedByteArray()
	var cursor := 0
	while cursor < raw.size() and raw[cursor] != 5:
		if raw[cursor] == 2:
			if cursor + 2 >= raw.size():
				return PackedByteArray()
			var atom := raw.slice(cursor, cursor + 3)
			if atom == PackedByteArray([2, 0x3d, 0x9f]) or atom == PackedByteArray([2, 0x33, 0x79]):
				result.append_array(_field("building_prefix_hex"))
				result.append_array(_trim(city.name_code))
			elif atom == PackedByteArray([2, 1, 0xda]) or atom == PackedByteArray([2, 2, 0xda]):
				var person: GameState.Person = first if atom[1] == 1 else second
				if person == null:
					return PackedByteArray()
				result.append_array(_field("person_prefix_hex"))
				result.append_array(_trim(person.surname_code))
				result.append_array(_trim(person.given_name_code))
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
	return _trim(String(_metadata()[key]).hex_decode())


static func _trim(bytes: PackedByteArray) -> PackedByteArray:
	var end := bytes.find(0)
	return bytes if end < 0 else bytes.slice(0, end)


static func _metadata() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string(TEMPLATE))
	return _data
