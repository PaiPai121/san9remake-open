extends RefCounted
## Original food-exhaustion and garrison-loss text for supply events.

const TEMPLATE := "res://imported/messages/supply.json"
const CLASSES := [0, 1, 2, 2, 2, 2, 3, 4, 5, 6, 7, 7, 8, 8, 9, 9, 10]
static var _data := {}


static func prepare(state: GameState, event: Dictionary) -> Dictionary:
	var kind: String = event.get("type", "")
	var replacement := PackedByteArray()
	var ids: Array
	if kind == "food_exhausted":
		var force: GameState.Force = state.forces.get(event.get("force", -1))
		if force == null or not state.persons.has(force.ruler):
			return {"error": ERR_UNAVAILABLE}
		var ruler: GameState.Person = state.persons[force.ruler]
		replacement = _styled(_without_terminator(ruler.surname_code) + _without_terminator(ruler.given_name_code))
		ids = [0x1874, 0x26b1, 0x1bc9, 0x272c]
	elif kind == "garrison_disbanded":
		var city: GameState.City = state.cities.get(event.get("city", -1))
		if city == null:
			return {"error": ERR_UNAVAILABLE}
		var facility_id: int = event.get("facility", -1)
		if facility_id < 0:
			replacement = _styled(_without_terminator(city.name_code))
		else:
			var facility: GameState.Facility = state.facilities.get(facility_id)
			if facility == null or facility.building_type < 0 or facility.building_type >= CLASSES.size():
				return {"error": ERR_UNAVAILABLE}
			var category: int = CLASSES[facility.building_type]
			var name := _without_terminator(facility.name_code)
			if category != 0 and category != 2:
				name.append_array(_field(_metadata()["building_class_names"][category]["bytes_hex"]))
			replacement = _styled(name)
			if category != 0:
				replacement.append_array(_field(_metadata()["parent_prefix"]))
				replacement.append_array(_styled(_without_terminator(city.name_code)))
				replacement.append_array(_field(_metadata()["parent_suffix"]))
		ids = [0x2714]
	else:
		return {"error": ERR_INVALID_PARAMETER}
	var messages := []
	for id: int in ids:
		var raw := String(_metadata()["messages"][str(id)]).hex_decode()
		var text := PackedByteArray()
		var cursor := 0
		while cursor < raw.size() and raw[cursor] != 5:
			if raw[cursor] == 2:
				if cursor + 2 >= raw.size() or raw.slice(cursor, cursor + 3) not in [PackedByteArray([2, 31, 203]), PackedByteArray([2, 61, 159])]:
					return {"error": ERR_FILE_CORRUPT}
				text.append_array(replacement)
				cursor += 3
			else:
				text.append(raw[cursor])
				cursor += 1
		text.append(0)
		var message := {"type": "report" if id in [0x26b1, 0x272c, 0x2714] else "dialog", "text": text}
		if message["type"] == "report":
			message["style"] = 2 if id == 0x272c else 1
		messages.append(message)
	return {"error": OK, "messages": messages}


static func _styled(name: PackedByteArray) -> PackedByteArray:
	return _field(_metadata()["name_prefix"]) + name + _field(_metadata()["name_suffix"])


static func _field(hex: String) -> PackedByteArray:
	return _without_terminator(hex.hex_decode())


static func _without_terminator(bytes: PackedByteArray) -> PackedByteArray:
	var end := bytes.find(0)
	return bytes if end < 0 else bytes.slice(0, end)


static func _metadata() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string(TEMPLATE))
	return _data
