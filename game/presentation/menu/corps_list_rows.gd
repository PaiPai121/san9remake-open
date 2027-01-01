extends RefCounted
## Existing military governors and the assignments shown in the 委任 table.

const Formatter = preload("res://presentation/menu/person_selector_rows.gd")
const PolicyCaptions := ["delegate", "develop", "conquer_realm", "conquer_site"]
var _columns: Array
var _values: Dictionary
var _order: Dictionary
var _minimum_width: int


func _init(state: GameState, ids: Array[int], captions: Dictionary) -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://imported/development/corps_corps_targets.json"))
	_columns = data["pages"][0]
	_minimum_width = data["minimum_width"]
	for id: int in ids:
		var corps: GameState.Force = state.forces[id]
		var city_count := 0
		var population := 0
		var soldiers := 0
		var officers := 0
		for city: GameState.City in state.cities.values():
			if city.owner == id:
				city_count += 1
				population += city.population + city.military_population
		for military: RefCounted in state.cities.values() + state.facilities.values() + state.armies.values():
			if military.owner == id:
				soldiers += military.soldiers
				officers += military.officers.size()
		var title := PackedByteArray()
		if corps.corps_policy in range(4):
			title = String(captions[PolicyCaptions[corps.corps_policy]]["text"]["raw_hex"]).hex_decode().slice(0, -1)
		var goal := state.force_name_bytes(corps.corps_target_force)
		if corps.corps_target_site >= 0:
			var objective := state.building(corps.corps_target_site)
			if objective != null:
				goal = objective.name_code
		_order[id] = {2: corps.ruler, 78: corps.corps_policy, 79: maxi(corps.corps_target_force, corps.corps_target_site),
			140: city_count, 19: corps.funds, 21: corps.food, 27: population, 29: soldiers, 141: officers}
		_values[id] = {2: state.force_name_bytes(id), 78: title, 79: goal}


func columns(_page: int) -> Array:
	return _columns


func page_count() -> int:
	return 1


func minimum_width() -> int:
	return _minimum_width


func sort_key(id: int, column: int) -> int:
	return _order[id][column]


func row(id: int, _page: int) -> Dictionary:
	var raw := PackedByteArray()
	for column: Dictionary in _columns:
		var key: int = int(column["id"])
		var caption := String(column["caption"]).hex_decode()
		var value: PackedByteArray = _values[id][key] if _values[id].has(key) else str(sort_key(id, key)).to_ascii_buffer()
		raw.append_array(Formatter._format_column(int(column["width"]), caption.find(0), value, raw.is_empty()))
	return {"error": OK, "raw": raw}
