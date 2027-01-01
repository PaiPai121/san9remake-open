extends RefCounted
## Facility names and current garrison values for the two transfer pages.

const Formatter = preload("res://presentation/menu/person_selector_rows.gd")
const MilitaryRows = preload("res://presentation/menu/sortie_target_rows.gd")
const Definitions = preload("res://core/data/army_definitions.gd")
const Classes = preload("res://core/sim/path_costs.gd")
const DIR := "res://imported/development/"

var _selection: RefCounted
var _data: Dictionary
var _statuses: Array
var _tactics: Array
var _deployed: Dictionary[int, int] = {}
var _prisoners: Dictionary[int, int] = {}


func _init(selection: RefCounted, mode := "transfer") -> void:
	_selection = selection
	_data = JSON.parse_string(FileAccess.get_file_as_string(DIR + mode + "_targets.json"))
	var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/sortie-dialog-rules.json"))
	_statuses = rules["target_picker"]["military_list"]["status_names_hex"]
	_tactics = Definitions.new(selection.state.scenario_id).tactic_names
	# This view is created on each opening, while the command phase is stationary.
	if mode == "raid":
		for person: GameState.Person in selection.state.persons.values():
			if person.status == 4:
				_prisoners[person.location] = _prisoners.get(person.location, 0) + 1
	elif mode != "sabotage":
		for army: GameState.Army in selection.state.armies.values():
			var site := army.service_site()
			_deployed[site] = _deployed.get(site, 0) + army.officers.size()


func valid_target(id: int) -> bool:
	return _selection.state.building(id) != null


func columns(page: int) -> Array:
	return _data["pages"][page]


func page_count() -> int:
	return _data["pages"].size()


func minimum_width() -> int:
	return 90


func row(id: int, page: int) -> Dictionary:
	var state: GameState = _selection.state
	var site := state.building(id)
	var force: GameState.Force = state.forces.get(site.owner)
	var ruler: GameState.Person = state.persons[force.ruler] if force != null else null
	var root_name := state.force_name_bytes(force.parent_force) if force != null else PackedByteArray()
	var commander: GameState.Person = state.persons.get(site.commander)
	var feature := MilitaryRows.building_feature(site)
	var values := {
		0: _selection.destination_name(id),
		24: root_name,
		25: ruler.surname_code + ruler.given_name_code if ruler != null else PackedByteArray(),
		40: PackedByteArray() if commander == null else commander.surname_code + commander.given_name_code,
		41: PackedByteArray() if commander == null else str(commander.effective_leadership).to_ascii_buffer(),
		29: str(site.soldiers).to_ascii_buffer(),
		34: str(site.officers.size() + _deployed.get(id, 0)).to_ascii_buffer(),
		115: str(_selection.days_to(id)).to_ascii_buffer(),
		30: str(site.secondary_soldiers).to_ascii_buffer(),
		45: str(site.morale).to_ascii_buffer(),
		44: String(_statuses[_status(site)]).hex_decode(),
		12: String(_data["building_type_names"][site.building_type]).hex_decode() if site.building_type >= 0 else PackedByteArray(),
		55: str(site.durability).to_ascii_buffer(),
		56: str(site.max_durability).to_ascii_buffer(),
		98: PackedByteArray() if feature < 0 else String(_tactics[feature]).hex_decode(),
	}
	if _data.has("provinces"):
		var province := String(_data["provinces"][str(id)]).hex_decode()
		var end := province.find(0)
		values[19] = province if end < 0 else province.slice(0, end)
		values[31] = str(site.population + site.military_population).to_ascii_buffer()
		values[50] = str(site.order).to_ascii_buffer()
	if _data.has("relation_names"):
		values[121] = String(_data["relation_names"][sort_key(id, 121)]).hex_decode().slice(0, -1) if force != null else PackedByteArray()
	var raw := PackedByteArray()
	for column: Dictionary in columns(page):
		var caption: PackedByteArray = String(column["caption"]).hex_decode()
		var key := int(column["id"])
		var value := str(_prisoners.get(id, 0)).to_ascii_buffer() if key == 35 else (values[key] as PackedByteArray)
		raw.append_array(Formatter._format_column(int(column["width"]), caption.find(0), value, key == 0))
	return {"error": OK, "raw": raw}


func sort_key(id: int, column: int) -> int:
	var state: GameState = _selection.state
	var site := state.building(id)
	match column:
		0: return 250 - id
		24: return 50 - state.forces[site.owner].parent_force if state.forces.has(site.owner) else -1
		25: return 50 - site.owner
		40: return 850 - site.commander if site.commander >= 0 else -1
		41: return state.persons[site.commander].effective_leadership if site.commander >= 0 else -1
		29: return site.soldiers
		31: return site.population + site.military_population
		50: return site.order
		34: return site.officers.size() + _deployed.get(id, 0)
		35: return _prisoners.get(id, 0)
		115: return _selection.days_to(id)
		30: return site.secondary_soldiers
		45: return site.morale
		44: return 9 - _status(site)
		12: return 11 - int(Classes.BUILDING_CLASSES[site.building_type]) if site.building_type >= 0 else -1
		55: return site.durability
		56: return site.max_durability
		98:
			var feature := MilitaryRows.building_feature(site)
			return 41 - feature if feature >= 0 else -1
		121:
			var issuer: GameState.Force = state.forces[_selection.force_id]
			return mini(4, int(issuer.relations[state.forces[site.owner].parent_force]) / 20) if state.forces.has(site.owner) else -1
	return 0


func raid_priority(id: int) -> int:
	var state: GameState = _selection.state
	var site := state.building(id)
	var leadership: int = state.persons[site.commander].effective_leadership if site.commander >= 0 else 0
	return int(site.soldiers) + (leadership << 16)


static func _status(site: RefCounted) -> int:
	return 2 if site.military_status == 1 and (site.military_flags & 0x400000) != 0 else site.military_status
