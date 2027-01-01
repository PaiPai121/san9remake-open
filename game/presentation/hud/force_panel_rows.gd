extends RefCounted
## Data for the original force panel's city, officer and military tabs.
## Only entities represented by this campaign can be selected on its map.

const UNIT_SUFFIX := "b6a4"
const CITY_PREFIX := "fad0"

var state: GameState
var _building_classes: Array
var _class_suffixes: Array


func _init(campaign: GameState) -> void:
	state = campaign
	var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://imported/map/buildings.json"))
	_building_classes = rules["type_class"]
	_class_suffixes = rules["label"]["class_suffix_hex"]


func rows(force_id: int, tab: int) -> Dictionary:
	var force: GameState.Force = state.forces.get(force_id)
	if force == null or not state.forces.has(force.parent_force):
		return {"error": ERR_UNAVAILABLE}
	var ruler: int = state.forces[force.parent_force].ruler
	if not state.persons.has(ruler) or tab not in [8, 9, 10]:
		return {"error": ERR_UNAVAILABLE}
	if state.persons[ruler].location >= 0 and _military(state.persons[ruler].location) == null:
		return {"error": ERR_UNAVAILABLE, "reason": "Ruler location is outside the represented campaign"}
	var header := -1
	var ids: Array[int] = []
	if tab == 8:
		for city: GameState.City in state.cities.values():
			if city.owner == force_id and _building_visible(city):
				ids.append(city.id)
		for facility: GameState.Facility in state.facilities.values():
			if facility.owner == force_id and _building_visible(facility):
				ids.append(50 + facility.id)
		var location: int = state.persons[ruler].location
		var garrison := _military(location)
		if location < 250 and garrison != null and garrison.military_status != 0:
			header = location
	elif tab == 9:
		for person: GameState.Person in state.persons.values():
			if person.id < 850 and person.status != -1 and state.person_force(person.id) == force_id:
				if person.location >= 0 and _military(person.location) == null:
					return {"error": ERR_UNAVAILABLE, "reason": "Officer location is outside the represented campaign"}
				ids.append(person.id)
		header = ruler
	else:
		for group: Dictionary in [state.cities, state.facilities, state.armies]:
			for unit: RefCounted in group.values():
				if unit.owner == force_id and unit.military_status != 0 and _combat(unit):
					ids.append(unit.id + 50 if unit is GameState.Facility else unit.id)
		var location: int = state.persons[ruler].location
		var unit := _military(location)
		if unit != null and unit.military_status != 0 and _combat(unit):
			header = location
	ids.sort()
	ids.erase(header)
	var result := []
	if header >= 0:
		result.append(_row(tab, header, true))
	for id: int in ids:
		result.append(_row(tab, id, false))
	return {"error": OK, "rows": result}


func _building_visible(building: RefCounted) -> bool:
	var kind: int = building.building_type
	return kind >= 0 and kind < _building_classes.size() and not building.under_construction and int(_building_classes[kind]) not in [7, 8, 9, 10]


func _military(id: int) -> RefCounted:
	if id >= 0 and id < 50:
		return state.cities.get(id)
	if id >= 50 and id < 250:
		return state.facilities.get(id - 50)
	return state.armies.get(id)


func _combat(unit: RefCounted) -> bool:
	var order: int = 52 if unit.military_status in [4, 7] else unit.order_type
	return order >= 38 and order <= 52


func _row(tab: int, id: int, header: bool) -> Dictionary:
	var name := PackedByteArray()
	var prefix := false
	var unavailable := false
	if tab == 8:
		var building := _military(id)
		name = building.name_code.duplicate()
		var category: int = int(_building_classes[building.building_type])
		if category not in [0, 2]:
			name.append_array(String(_class_suffixes[category]).hex_decode())
		prefix = building is GameState.City
		unavailable = true
		for person_id: int in building.officers:
			if state.persons.has(person_id) and not state.persons[person_id].acted:
				unavailable = false
				break
	elif tab == 9:
		var person: GameState.Person = state.persons[id]
		name = person.surname_code + person.given_name_code
		var location := _military(person.location)
		if location != null and location.military_status != 0:
			var flags: int = location.military_flags
			prefix = location is GameState.City and ((flags & 1) != 0 or ((flags & 2) == 0 and not _combat(location)))
			unavailable = _combat(location) or (flags & 2) != 0
		unavailable = unavailable or person.acted
	else:
		var unit := _military(id)
		var commander: int = unit.commander if not unit is GameState.Army else (-1 if unit.officers.is_empty() else unit.officers[0])
		if state.persons.has(commander):
			name = state.persons[commander].surname_code + state.persons[commander].given_name_code
		name.append_array(UNIT_SUFFIX.hex_decode())
		unavailable = (unit.military_flags & 0x10000) != 0 or (unit.military_flags & 8) == 0
	var end := name.find(0)
	if end >= 0:
		name = name.slice(0, end)
	var text := CITY_PREFIX.hex_decode() if prefix else PackedByteArray([32, 32])
	text.append_array(name)
	for unused in maxi(0, 10 - name.size()):
		text.append(32)
	return {"id": id, "header": header, "text": text, "style": 26 if unavailable else 7}
