extends RefCounted
## Values shared by the army catalog's five pages and the full-screen card.

const Definitions := preload("res://core/data/army_definitions.gd")
const BuildingNames := preload("res://core/data/building_names.gd")
const Vision := preload("res://core/rules/companion_vision.gd")
const FormationRows := preload("res://presentation/menu/formation_selector_rows.gd")
const MilitaryRows := preload("res://presentation/menu/sortie_target_rows.gd")
const OrderTargets = preload("res://presentation/menu/order_targets.gd")
const TextColumns := preload("res://presentation/menu/person_selector_rows.gd")

var state: GameState
var definitions: RefCounted
var _formation: RefCounted
var _military: RefCounted
var _targets: OrderTargets
var _orders: Array
var _concealed: PackedByteArray
var _settings: Dictionary


func _init(campaign: GameState, profile: Dictionary) -> void:
	state = campaign
	definitions = Definitions.new(state.scenario_id, state)
	_formation = FormationRows.new(definitions)
	_military = MilitaryRows.new(state)
	_settings = profile["settings"]
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/person-page3-rules.json"))
	_orders = source["tables"]["order_names"]
	_targets = OrderTargets.new(state, source["literals"], String(_military.rules["unit_suffix_hex"]).hex_decode())
	_concealed = String(source["literals"]["concealed_wide"]["bytes_hex"]).hex_decode().slice(0, -1)


func row(army: GameState.Army, columns: Array) -> Dictionary:
	var cells := values(army)
	var text := PackedByteArray()
	var keys: Array = []
	for index in columns.size():
		var column: Dictionary = columns[index]
		var label: PackedByteArray = column["label"]
		var id := int(column["id"])
		var value: Variant = cells[id]
		var raw := value_text(value)
		text.append_array(TextColumns._format_column(int(column["width"]), label.size(), raw, index == 0))
		match id:
			18: keys.append(army.morale if army.soldiers > 0 else -1)
			20: keys.append(71 - OrderTargets.current_order(army) if _visible_orders(army) else -2)
			24: keys.append(_targets.sort_key(army) if _visible_orders(army) else -2)
			26: keys.append(250 - army.source_city if state.building(army.source_city) != null else -1)
			_: keys.append(value if value is int else raw.hex_encode())
	return {"raw": text, "keys": keys}


func _visible_orders(army: GameState.Army) -> bool:
	return state.show_other_force_orders or Vision.player_owned(state, army.owner)


func values(army: GameState.Army) -> Dictionary:
	var owner: GameState.Force = state.forces[army.owner]
	var force: GameState.Force = state.forces[owner.parent_force]
	var stats: Array = _military.values(army.id)["columns"]
	var prisoners := 0
	for person: GameState.Person in state.persons.values():
		if person.status == 4 and person.location == army.id:
			prisoners += 1
	var morale: Variant = army.morale if army.soldiers > 0 else stats[5]
	var result := {2: army.soldiers, 5: morale, 11: stats[0], 12: army.soldiers,
		13: army.secondary_soldiers, 15: stats[4], 18: morale, 26: BuildingNames.departure(state, army),
		29: army.officers.size(), 30: prisoners, 33: state.force_name_bytes(force.id),
		34: person_name(owner.ruler), 41: formation_name(army.ship), 42: formation_name(army.formation),
		70: _table_setting("permission", false) if (army.military_flags & 0x10000) != 0 else PackedByteArray()}
	var land := formation_for(army, false)
	var water := formation_for(army, true)
	for index in 5:
		result[60 + index] = _formation.sort_key(land, 3 + index) if land >= 0 else 0
		result[65 + index] = _formation.sort_key(water, 3 + index) if water >= 0 else 0
	if not _visible_orders(army):
		for column in [20, 24, 43, 44, 45, 46]:
			result[column] = _concealed + _concealed
		return result
	result.merge({20: order_name(OrderTargets.current_order(army)), 24: _targets.text(army),
		43: _table_setting("engage", (army.military_flags & 0x1000) == 0),
		44: _table_setting("permission", (army.military_flags & 0x2000) == 0),
		45: _table_setting("permission", (army.military_flags & 0x4000) == 0),
		46: order_name(38 if (army.military_flags & 0x8000) != 0 else 52)})
	return result


func formation_for(army: GameState.Army, water: bool) -> int:
	return int(definitions.effective_formation(army.formation, army.ship, army.military_status, army.order_type, water)["formation"])


func person_name(id: int) -> PackedByteArray:
	var person: GameState.Person = state.persons.get(id)
	return person.surname_code + person.given_name_code if person != null else PackedByteArray()


func formation_name(id: int) -> PackedByteArray:
	return String(definitions.formation_names[id]).hex_decode() if id >= 0 else PackedByteArray()


func order_name(id: int) -> PackedByteArray:
	return String(_orders[id]["bytes_hex"]).hex_decode() if id in range(_orders.size()) else PackedByteArray()


func _table_setting(key: String, alternate: bool) -> PackedByteArray:
	return String(_settings[key][int(alternate)]).hex_decode()


static func value_text(value: Variant) -> PackedByteArray:
	if value is int:
		return str(value).to_ascii_buffer()
	var raw: PackedByteArray = value
	var end := raw.find(0)
	return raw if end < 0 else raw.slice(0, end)
