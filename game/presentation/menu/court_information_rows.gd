extends RefCounted
## Current realm and military-district census, supply forecasts, and relations.

const Overview = preload("res://core/sim/realm_overview.gd")
const Policies = ["delegate", "develop", "conquer_realm", "conquer_site"]

var _state: GameState
var _reference: Dictionary
var _reports: Dictionary
var _kind: StringName
var _captions: Dictionary
var _policies: Dictionary
var _titles: Array
var _tactics: Array
var _own_realm: int
var _advisors := {}


func _init(state: GameState, kind: StringName, ids: Array[int], balance_overrides: Dictionary = {}) -> void:
	_state = state
	_kind = kind
	_own_realm = state.player_force
	if kind == &"realm":
		for person: GameState.Person in state.persons.values():
			if person.status != 2:
				continue
			var owner: GameState.Force = state.forces.get(state.person_force(person.id))
			if owner != null and not _advisors.has(owner.parent_force):
				_advisors[owner.parent_force] = person.id
	_reference = CampaignLoader.region_reference(state.scenario_id)
	_reports = Overview.collect(state, _reference, ids, kind == &"realm", balance_overrides)
	_captions = JSON.parse_string(FileAccess.get_file_as_string("res://imported/development/corps_realm_targets.json"))
	_titles = JSON.parse_string(FileAccess.get_file_as_string("res://imported/development/transport_titles.json"))
	_policies = (JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/development-dialog-rules.json")) as Dictionary)["corps_policy"]["captions"]
	_tactics = CampaignLoader.scenario_info(state.scenario_id).tactics


static func ids(state: GameState, kind: StringName) -> Array[int]:
	var result: Array[int] = []
	for force: GameState.Force in state.forces.values():
		if kind == &"corps" or force.id == force.parent_force:
			result.append(force.id)
	result.sort()
	return result


func fields(id: int) -> Dictionary:
	var report: Dictionary = _reports[id]
	var force: GameState.Force = _state.forces[id]
	return _realm_fields(force, report) if _kind == &"realm" else _corps_fields(force, report)


func _realm_fields(force: GameState.Force, report: Dictionary) -> Dictionary:
	var id := force.id
	var flags := force.relation_flags
	var alliance := 1 if (flags & 0x40) != 0 else (3 if (flags & 0x20) != 0 else ((flags >> 4) & 1) * 2)
	var relationship := int(force.relations[_own_realm]) if _own_realm >= 0 else -1
	var target := _state.building(force.relief_target)
	var relation_visible := force.relief_periods > 0 and _own_realm in [force.id, force.relation_link]
	var tactic := int(_reference["forces"][id]["tactic"])
	var values := {2: _person_name(force.ruler), 6: force.country_name_code if force.has_country_name else PackedByteArray(),
		10: _person_name(_advisors.get(id, -1)), 12: force.reputation,
		14: String(_titles[force.rank]).hex_decode() if force.rank in range(8) else PackedByteArray(),
		23: report["population"], 24: report["military_population"], 25: report["soldiers"], 26: report["wounded"],
		72: String(_tactics[tactic]).hex_decode() if tactic in range(_tactics.size()) else PackedByteArray(),
		76: String(_captions["alliance_names"][alliance]).hex_decode() if alliance > 0 else PackedByteArray(),
		130: _relation(relationship, id), 131: _ruler_name(force.relation_link) if relation_visible else PackedByteArray(),
		132: target.name_code if relation_visible and target != null else PackedByteArray(),
		134: force.relief_periods * 10 if relation_visible else -2,
		135: _state.scenario_countdown * 10 if (flags & 0x50) != 0 else -2,
		136: report["corps"], 137: report["cities"], 177: report["officers"],
		"coalition_leader": _coalition_name(0x20, flags), "coalition_enemy": _coalition_name(0x40, flags),
		"coalition_period": _state.scenario_countdown * 10 if (flags & 0x70) != 0 else -2,
	}
	var funds := _economy(report, false)
	var food := _economy(report, true)
	for pair: Array in [[15, funds[0]], [17, food[0]], [161, funds[1]], [163, funds[2]], [165, funds[3]],
			[169, food[1]], [171, food[2]], [173, food[3]], [179, funds[4]], [180, food[4]], [159, funds[0]], [167, food[0]]]:
		values[pair[0]] = pair[1] if (flags & 4) == 0 else -3
	if (flags & 4) != 0:
		values[12] = -3
	return values


func _corps_fields(force: GameState.Force, report: Dictionary) -> Dictionary:
	var goal := _state.building(force.corps_target_site)
	var policy := PackedByteArray()
	if force.corps_policy in range(Policies.size()):
		policy = String(_policies[Policies[force.corps_policy]]["text"]["raw_hex"]).hex_decode()
	var funds := _economy(report, false)
	var food := _economy(report, true)
	return {2: _ruler_name(force.parent_force), 4: _person_name(force.ruler),
		19: funds[0], 21: food[0], 27: report["population"], 28: report["military_population"],
		29: report["soldiers"], 30: report["wounded"], 78: policy,
		79: goal.name_code if goal != null else _ruler_name(force.corps_target_force),
		140: report["cities"], 160: funds[0], 162: funds[1], 164: funds[2], 166: funds[3],
		168: food[0], 170: food[1], 172: food[2], 174: food[3], 178: report["officers"],
		181: funds[4], 182: food[4]}


func related(id: int) -> Dictionary:
	var owners: Array[int] = [id]
	var districts: Array[int] = []
	if _kind == &"realm":
		for force: GameState.Force in _state.forces.values():
			if force.parent_force == id:
				districts.append(force.id)
		owners = districts
	var cities: Array[int] = []
	var regions: Array[int] = []
	var armies: Array[int] = []
	var people: Array[int] = []
	for city: GameState.City in _state.cities.values():
		if city.owner in owners:
			cities.append(city.id)
	for region: GameState.Facility in _state.facilities.values():
		if region.owner in owners:
			regions.append(region.id + 50)
	for army: GameState.Army in _state.armies.values():
		if army.owner in owners and army.order_type in range(38, 53):
			armies.append(army.id)
	for person: GameState.Person in _state.persons.values():
		if _state.person_force(person.id) in owners:
			people.append(person.id)
	people.sort_custom(func(a: int, b: int) -> bool: return _state.persons[a].name_sort_key < _state.persons[b].name_sort_key)
	return {&"corps": districts, &"city": cities, &"area": regions, &"army": armies, &"officer": people}


func name_for(id: int) -> PackedByteArray:
	return _ruler_name(id)


func display_text(value: Variant, column: Dictionary) -> PackedByteArray:
	if value is not int:
		var end: int = value.find(0)
		return value.slice(0, end) if end >= 0 else value
	if value >= 0:
		return str(value).to_ascii_buffer()
	if value == -3:
		var unit := String(_captions["concealed_wide"]).hex_decode().slice(0, -1)
		var row := PackedByteArray()
		for index in (int(column.get("width", 4)) & 255) / 2:
			row.append_array(unit)
		return row
	return PackedByteArray()


func _economy(report: Dictionary, grain: bool) -> Array:
	var balance: int = report["food" if grain else "funds"]
	var expense: int = report["food_cost" if grain else "funds_cost"]
	return [balance, expense, report["harvest" if grain else "revenue"], report["next_food" if grain else "next_funds"],
		String(_captions["warning_name"]).hex_decode() if balance < expense else PackedByteArray()]


func _coalition_name(flag: int, displayed_flags: int) -> PackedByteArray:
	if (displayed_flags & 0x70) != 0:
		for force: GameState.Force in _state.forces.values():
			if (force.relation_flags & flag) != 0:
				return _person_name(force.ruler)
		var forces: Array = _reference["forces"]
		for original: Dictionary in forces:
			if original["valid"] and (int(original["relation_flags"]) & flag) != 0:
				return _person_name(int(original["ruler"]))
	return PackedByteArray()


func _relation(value: int, id: int) -> PackedByteArray:
	if id == _own_realm or value < 0:
		return PackedByteArray([0xa1, 0xd0, 0xa1, 0xd0])
	return String(_captions["relation_names"][mini(value / 20, 4)]).hex_decode()


func _ruler_name(id: int) -> PackedByteArray:
	var force: GameState.Force = _state.forces.get(id)
	return _person_name(force.ruler) if force != null else PackedByteArray()


func _person_name(id: int) -> PackedByteArray:
	var person: GameState.Person = _state.persons.get(id)
	return person.surname_code + person.given_name_code if person != null else PackedByteArray()
