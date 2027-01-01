extends RefCounted
## The urban and regional listings read the same live garrisons as the map.

const MessagePool = preload("res://core/data/message_pool.gd")
const Development = preload("res://core/rules/development.gd")
const MilitaryRows = preload("res://presentation/menu/sortie_target_rows.gd")

var _state: GameState
var _reference: Dictionary
var _military: RefCounted
var _scenario: CampaignLoader.ScenarioInfo
static var _merchant_names: Array
static var _strings: Dictionary
var _counts: Dictionary
static var _labels: Dictionary


func _init(state: GameState) -> void:
	_state = state
	_reference = CampaignLoader.region_reference(state.scenario_id)
	_scenario = CampaignLoader.scenario_info(state.scenario_id)
	_military = MilitaryRows.new(state)
	if _labels.is_empty():
		var art: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/territory-catalogs.json"))
		_labels = art["labels"]
		var city_art: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/city-info-rules.json"))
		_merchant_names = city_art["merchant_names"]
		var selection: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/scenario-ui-rules.json"))
		_strings = selection["selection_dialogs"]["entity_strings"]
	for officer: GameState.Person in state.persons.values():
		if officer.status not in range(6):
			continue
		var site := officer.location
		if state.armies.has(site):
			site = state.armies[site].source_city
		if _state.building(site) != null:
			if not _counts.has(site):
				_counts[site] = [0, 0, 0]
			_counts[site][maxi(officer.status - 3, 0)] += 1


func ids(kind: StringName) -> Array[int]:
	var result: Array[int] = []
	if kind == &"city":
		result.assign(_state.cities.keys())
	else:
		for id: int in _state.facilities:
			if not _state.facilities[id].name_code.is_empty():
				result.append(id + 50)
	result.sort()
	return result


func dependents(city: int) -> Array[int]:
	var result: Array[int] = []
	for id in ids(&"area"):
		if _state.building(id).city == city:
			result.append(id)
	return result


func people(id: int) -> Array[int]:
	var result: Array[int] = []
	for officer: GameState.Person in _state.persons.values():
		var site := officer.location
		if _state.armies.has(site):
			site = _state.armies[site].source_city
		if site == id and officer.status in range(6):
			result.append(officer.id)
	result.sort_custom(func(a: int, b: int) -> bool: return _state.persons[a].name_sort_key < _state.persons[b].name_sort_key)
	return result


func fields(id: int, preview: RefCounted = null, as_district := false) -> Dictionary:
	var site := _state.building(id) if preview == null else preview
	var city_id: int = site.id if site is GameState.City else site.city
	var force: GameState.Force = _state.forces.get(site.owner)
	var realm: GameState.Force = _state.forces.get(force.parent_force) if force != null else null
	var counts: Array = _counts.get(id, [0, 0, 0])
	var military: Array = _military.values(id)["columns"] if site.soldiers > 0 else []
	var area := int(_scenario.cities[city_id]["area"])
	var values := {
		2: site.soldiers, 5: site.morale if site.soldiers > 0 else -1,
		12: _message(0x3bf + site.building_type) if site.building_type >= 0 else PackedByteArray(),
		19: _message(0x88 + area * 2) if area in range(14) else String(_strings["special_area"]["bytes_hex"]).hex_decode() if area == 14 else PackedByteArray(),
		24: _person_name(realm.ruler) if realm != null else PackedByteArray(),
		25: _person_name(force.ruler) if force != null else PackedByteArray(),
		27: _building_name(city_id), 29: site.soldiers, 30: site.secondary_soldiers,
		34: counts[0], 35: counts[1], 36: counts[2], 40: _person_name(site.commander),
		44: military[4] if site.soldiers > 0 else PackedByteArray(),
		45: site.morale if site.soldiers > 0 else -1, 55: site.durability, 56: site.max_durability,
		98: _tactic(MilitaryRows.building_feature(site)), 100: site.name_code,
	}
	if site is GameState.City and not as_district:
		return _city_fields(values, site, id)
	var nearby: Array = _reference["graph"][id]
	values.merge({
		126: _place_names(nearby), 127: _yes(_frontline(id, nearby)),
		132: _tactic(_facility_tactic(site.building_type)), 133: _scenario.recovery[site.building_type] if site.building_type >= 0 else 0,
	})
	return values


func _city_fields(values: Dictionary, city: GameState.City, id: int) -> Dictionary:
	var adjacent: Array = _reference["city_graph"][id]
	var features := {0: 2, 3: 0, 8: 7, 14: 6, 17: 8, 20: 1, 25: 4, 36: 5, 42: 3}
	var feature: int = features.get(id, -1)
	var dependents_source: Array[int] = []
	for site in range(50, int(_reference["buildings"].size())):
		if _state.district_city(site, _reference["buildings"][site]["parent_city"]) == id and not _building_name(site).is_empty():
			dependents_source.append(site)
	values.merge({
		17: String(_merchant_names[2 if city.trade_done else 1 if city.merchant_available else 0]["raw_hex"]).hex_decode(),
		31: city.population + city.military_population, 33: city.military_population,
		50: city.order, 51: city.commerce, 52: city.commerce_max, 53: city.agriculture, 54: city.agriculture_max,
		99: _place_names(adjacent), 104: Development.projected_yield(_state, city, Development.COMMERCE),
		105: Development.projected_yield(_state, city, Development.AGRICULTURE), 120: PopulationForecast.city_growth(_state, id),
		122: _yes(_state.emperor_city == id and not _state.han_dynasty_abolished),
		123: _yes(dependents_source.any(func(site: int) -> bool:
			return _owner(site) == city.owner and _frontline(site, _reference["graph"][site]))),
		124: String(_labels["city_features"][feature]).hex_decode() if feature >= 0 else PackedByteArray(),
		128: _place_names(dependents_source), 136: _tactic(city.defense_tactic),
	})
	return values


func _frontline(id: int, adjacent: Array) -> bool:
	var owner := _owner(id)
	var root := _realm(owner)
	if root < 0:
		return false
	return adjacent.any(func(site: Variant) -> bool:
		var other := _realm(_owner(int(site)))
		return other >= 0 and root != other)


func _owner(id: int) -> int:
	var live := _state.building(id)
	return live.owner if live != null else _state.vacant_owner(id, _reference["buildings"][id])


func _realm(owner: int) -> int:
	if owner < 0:
		return -1
	var live: GameState.Force = _state.forces.get(owner)
	return live.parent_force if live != null else int(_reference["forces"][owner]["parent"])


func _building_name(id: int) -> PackedByteArray:
	if id < 0:
		return PackedByteArray()
	var live := _state.building(id)
	if live != null:
		return live.name_code
	return _scenario.names.get(id, PackedByteArray())


func _place_names(places: Array) -> PackedByteArray:
	var result := PackedByteArray()
	for place: Variant in places:
		var name := _building_name(int(place))
		if name.is_empty():
			continue
		if not result.is_empty():
			result.append_array(String(_labels["separator"]).hex_decode())
		result.append_array(name)
	return result


func _person_name(id: int) -> PackedByteArray:
	var person: GameState.Person = _state.persons.get(id)
	return person.surname_code + person.given_name_code if person != null else PackedByteArray()


static func _facility_tactic(building_type: int) -> int:
	match building_type:
		2, 3, 4, 5: return 11
		7, 9: return 9
		8: return 10
		_: return -1


func _tactic(id: int) -> PackedByteArray:
	return String(_scenario.tactics[id]).hex_decode() if id in range(_scenario.tactics.size()) else PackedByteArray()


func _yes(mark: bool) -> PackedByteArray:
	return String(_labels["positive"]).hex_decode() if mark else PackedByteArray()


static func _message(id: int) -> PackedByteArray:
	if MessagePool.ensure_loaded() != OK:
		push_error("Cannot read original territory labels")
		return PackedByteArray()
	return MessagePool.source.literal_message(id)["display_bytes"]


static func display_text(value: Variant) -> PackedByteArray:
	if value is int:
		return str(value).to_ascii_buffer() if value >= 0 else PackedByteArray()
	var end: int = value.find(0)
	return value.slice(0, end) if end >= 0 else value
