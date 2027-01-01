extends RefCounted
## The original military-object list's six displayed columns.

const Classes = preload("res://core/sim/path_costs.gd")
const Formatter = preload("res://presentation/menu/person_selector_rows.gd")
const Vision = preload("res://core/rules/companion_vision.gd")

const COLUMN_ORDER := [0, 1, 2, 3, 5, 4]

var state: GameState
static var _rules: Dictionary
var rules: Dictionary:
	get: return _rules
static var _heading_lengths: Array[int] = []
var observers: Array[Dictionary]


func _init(campaign: GameState) -> void:
	state = campaign
	observers = Vision.observers(state)
	if not _rules.is_empty():
		return
	_rules = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/sortie-dialog-rules.json"))["target_picker"]["military_list"]
	var names: Array = JSON.parse_string(FileAccess.get_file_as_string("res://imported/sortie/target_list.json"))["column_names_hex"]
	for name: String in names:
		var header := name.hex_decode()
		var end := header.find(0)
		_heading_lengths.append(header.size() if end < 0 else end)


func _target(id: int) -> RefCounted:
	return state.building(id) if id < 250 else state.armies.get(id)


static func _commander(id: int, military: RefCounted) -> int:
	if id < 250:
		return military.commander
	return -1 if military.officers.is_empty() else military.officers[0]


func valid_target(id: int) -> bool:
	var military := _target(id)
	if military == null or military.military_status < 0 or military.military_status >= 9:
		return false
	var commander := _commander(id, military)
	if commander >= 0 and not state.persons.has(commander):
		return false
	if military.owner < 0:
		return true
	var force: GameState.Force = state.forces.get(military.owner)
	return force != null and state.forces.has(force.parent_force) and state.persons.has(state.forces[force.parent_force].ruler)


func values(id: int) -> Dictionary:
	if not valid_target(id):
		return {"error": ERR_UNAVAILABLE}
	var military := _target(id)
	var commander := _commander(id, military)
	var leader := PackedByteArray()
	if commander >= 0:
		leader = state.persons[commander].surname_code + state.persons[commander].given_name_code
	leader.append_array(String(rules["unit_suffix_hex"]).hex_decode())
	var force_name := PackedByteArray()
	if military.owner >= 0:
		var force: GameState.Force = state.forces[military.owner]
		var ruler: GameState.Person = state.persons[state.forces[force.parent_force].ruler]
		force_name = ruler.surname_code + ruler.given_name_code
	var status: int = military.military_status
	if status == 1 and (military.military_flags & (0x400000 if (military.military_flags & 1) != 0 else 0x400004)) != 0:
		status = 2
	if _foreign_garrison(id, military):
		var scout := Vision.observing_site(military, id, observers)
		var unknown := String(rules["unknown_hex"]).hex_decode()
		var soldiers := unknown if scout < 0 else str(Vision.estimate(state, id, scout, military.soldiers)).to_ascii_buffer()
		return {"error": OK, "columns": [leader if scout >= 0 else _site_name(military), force_name, soldiers, unknown, unknown, unknown]}
	var morale := str(military.morale).to_ascii_buffer()
	if military.soldiers == 0:
		morale = PackedByteArray()
		for unused in (int(rules["column_metadata"][5]["width"]) & 255):
			morale.append_array(String(rules["unknown_hex"]).hex_decode())
	return {"error": OK, "columns": [leader, force_name, str(military.soldiers).to_ascii_buffer(),
		str(military.secondary_soldiers).to_ascii_buffer(), String(rules["status_names_hex"][status]).hex_decode(), morale]}


func row(id: int) -> Dictionary:
	var result := values(id)
	if result["error"] != OK:
		return result
	var output := PackedByteArray()
	for column: int in COLUMN_ORDER:
		output.append_array(Formatter._format_column(int(rules["column_metadata"][column]["width"]),
			_heading_lengths[column], result["columns"][column], column == 0))
	return {"error": OK, "raw": output}


func sort_key(id: int, column: int) -> int:
	var military := _target(id)
	if column >= 2 and _foreign_garrison(id, military):
		var scout := Vision.observing_site(military, id, observers)
		return Vision.estimate(state, id, scout, military.soldiers) if column == 2 and scout >= 0 else -1
	match column:
		0:
			var identity := id if id < 50 else (id - 50 if id < 250 else id - 250)
			return (3 << 16) | ((-identity - 1) & 0xffff)
		1:
			if not state.forces.has(military.owner):
				return -2
			var force: GameState.Force = state.forces[state.forces[military.owner].parent_force]
			var priority := (force.reputation + 1) if force.ai_orders_enabled else 0
			return (priority << 12) | (850 - force.ruler)
		2: return military.soldiers
		3: return military.secondary_soldiers
		4:
			var status: int = military.military_status
			if status == 1 and (military.military_flags & (0x400000 if (military.military_flags & 1) != 0 else 0x400004)) != 0:
				status = 2
			return 9 - status
		5: return military.morale if military.soldiers != 0 else -1
	return 0


func _foreign_garrison(id: int, military: RefCounted) -> bool:
	return id < 250 and Vision.active(state) and not Vision.player_owned(state, military.owner)


static func _site_name(military: RefCounted) -> PackedByteArray:
	var name: PackedByteArray = military.name_code
	var end := name.find(0)
	return name if end < 0 else name.slice(0, end)


static func building_feature(site: RefCounted) -> int:
	if site.building_type < 0:
		return -1
	var category: int = Classes.BUILDING_CLASSES[site.building_type]
	if category == 6:
		return 39
	if category == 5:
		return 40
	if site.fortified_coverage:
		return 39
	return 40 if site.extended_attack_range else -1
