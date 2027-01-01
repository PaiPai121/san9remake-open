class_name PersonSelectorRows
extends RefCounted
## Shared officer list, selection and detail fields for the current campaign.

const TacticAvailability = preload("res://core/rules/tactic_availability.gd")
const Definitions = preload("res://core/data/army_definitions.gd")
const Enlistment = preload("res://core/commands/officer_enlistment.gd")
const Estimates = preload("res://core/sim/force_estimates.gd")
const OrderTargets = preload("res://presentation/menu/order_targets.gd")
const BuildingNames = preload("res://core/data/building_names.gd")
const Vision = preload("res://core/rules/companion_vision.gd")

var _columns: Array
var _statuses: Array
var _health: Array
var _skill_symbols: Array
var _ranks: Array
var _title_limits: Array
var _traits: Array
var _not_applicable: PackedByteArray
var _unknown_unit: PackedByteArray
var _concealed_unit: PackedByteArray
var _wide_star: PackedByteArray
var _targets: OrderTargets
var _literals: Dictionary
var _actions: Dictionary
var _order_names: Array
var _field_groups: Array
var _moving: PackedByteArray
var _definitions: RefCounted
var _state: GameState
var _arrival_days: Callable
var _list_tactics := {}


func _init(state: GameState, columns: Array = [], arrival_days := Callable()) -> void:
	_state = state
	_arrival_days = arrival_days
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://imported/patrol/selector.json"))
	_columns = data["page_columns"] if columns.is_empty() else columns
	_statuses = data["status_names"]
	_health = data["health_names"]
	_skill_symbols = data["skill_symbols"]
	_ranks = data["rank_definitions"]
	_title_limits = data["title_limits"]
	_traits = data["traits"]
	_not_applicable = String(data["not_applicable"]).hex_decode().slice(0, -1)
	_unknown_unit = String(data["unknown_unit"]).hex_decode().slice(0, -1)
	_concealed_unit = String(data["concealed_unit"]).hex_decode().slice(0, -1)
	_actions = data["action_literals"]
	var columns_source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/person-columns-rules.json"))
	_moving = String(columns_source["literals"]["moving"]["bytes"]).hex_decode().slice(0, -1)
	var unit_suffix := String(columns_source["literals"]["military_name_suffix"]["bytes"]).hex_decode().slice(0, -1)
	var actions_source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/person-page3-rules.json"))
	_wide_star = String(actions_source["literals"]["concealed_wide"]["bytes_hex"]).hex_decode().slice(0, -1)
	_literals = actions_source["literals"]
	_targets = OrderTargets.new(state, _literals, unit_suffix)
	_order_names = actions_source["tables"]["order_names"]
	_field_groups = actions_source["tables"]["action_group"]
	_definitions = Definitions.new(state.scenario_id)


func prepare_list_entry(person: GameState.Person) -> bool:
	if person.status < 0 or person.status >= _statuses.size():
		return false
	# The nine tactic pages display columns 121..151. The remaining ten
	# stored levels have no individual glyphs on these pages.
	var levels := TacticAvailability.levels(_state, person)
	for index in 31:
		if levels[index] < 0 or levels[index] > 2:
			return false
	# Modal lists build a new formatter on open, including after an editor change.
	_list_tactics[person] = levels
	return true


func _levels(person: GameState.Person) -> Array[int]:
	# Detail views outside the prepared list always read current grants.
	if _list_tactics.has(person):
		return _list_tactics[person]
	return TacticAvailability.levels(_state, person)


func row(person: GameState.Person, page: int = 0) -> Dictionary:
	var values := page_values(person, page)
	if values.is_empty():
		return {"error": ERR_UNAVAILABLE}
	var output := PackedByteArray()
	var columns: Array = _columns[page]
	for index in columns.size():
		var column: Dictionary = columns[index]
		var raw: PackedByteArray = values[int(column["id"])]
		var end := raw.find(0)
		if end >= 0:
			raw = raw.slice(0, end)
		var header: PackedByteArray = String(column["header_hex"]).hex_decode()
		output.append_array(_format_column(int(column["width"]), header.find(0), raw, index == 0))
	return {"error": OK, "raw": output}


func page_values(person: GameState.Person, page: int) -> Dictionary:
	if page < 0 or page > 13 or person.status < 0 or person.status >= _statuses.size():
		return {}
	var values := {
		3: person.surname_code + person.given_name_code,
		29: str(person.effective_intelligence).to_ascii_buffer(),
		22: String(_statuses[person.status]["bytes_hex"]).hex_decode(),
		27: str(person.effective_leadership).to_ascii_buffer(),
		28: str(person.effective_strength).to_ascii_buffer(),
		30: str(person.effective_politics).to_ascii_buffer(),
		88: String(_health[0 if person.health == 0 else (2 if person.health > 4 else 1)]).hex_decode(),
		163: str(person.item_count).to_ascii_buffer(),
	}
	var columns: Array = _columns[page]
	var location := _state.building(person.location)
	var army: GameState.Army = _state.armies.get(person.location)
	var force: GameState.Force = _state.forces.get(_state.person_force(person.id))
	if page == 0 and _arrival_days.is_valid():
		values[175] = str(_arrival_days.call(person)).to_ascii_buffer()
	if page == 2 or (page == 0 and columns.any(func(column: Dictionary) -> bool: return int(column["id"]) in [14, 18, 81])):
		var canonical: GameState.Force = _state.forces[force.parent_force] if force != null else null
		var loyalty := _repeat(_unknown_unit, 3, 1) if person.status == 0 or canonical == null else str(mini(100, person.force_affinity[canonical.id])).to_ascii_buffer()
		var post := _state.building(army.service_site()) if army != null else location
		var posted: PackedByteArray = BuildingNames.short_name(post) if post != null else PackedByteArray()
		var current: PackedByteArray = posted if army == null else (_moving if (army.military_flags & 2) != 0 else _targets.army_name(army))
		var commander: bool = location.commander == person.id if location != null else (army != null and (army.military_flags & 2) == 0 and army.officers[0] == person.id)
		values.merge({16: _targets.person_name(canonical.ruler) if canonical != null else PackedByteArray(),
			18: _targets.person_name(force.ruler) if force != null else PackedByteArray(), 13: posted, 14: current,
			24: String(_skill_symbols[2]).hex_decode() if commander else PackedByteArray(), 81: loyalty})
	if page == 3:
		values.merge(_command_columns(person, army, columns))
	var rank_width := 0
	var show_limit := false
	for column: Dictionary in columns:
		if int(column["id"]) == 83:
			rank_width = int(column["width"]) & 255
		elif int(column["id"]) == 84:
			show_limit = true
	if rank_width > 0 or show_limit:
		var rank_valid := person.rank >= 0 and person.rank < _ranks.size()
		var rank: Dictionary = _ranks[person.rank] if rank_valid else {}
		var rank_name := PackedByteArray()
		if person.status == 0 or person.status >= 4:
			rank_name = _repeat(_not_applicable, rank_width, 2)
		elif rank_valid and person.rank != 76:
			rank_name = String(rank["name_hex"]).hex_decode()
		var limit := _command_limit(person)
		values.merge({83: rank_name, 84: _repeat(_unknown_unit, 5, 1) if person.status >= 4 else str(limit).to_ascii_buffer()})
	if page == 4:
		var wages := _repeat(_unknown_unit, int(columns[3]["width"]) & 255, 1) if person.status == 0 or person.status >= 4 else str(Estimates.officer_wage(_state, person)).to_ascii_buffer()
		var age := _repeat(_concealed_unit, int(columns[7]["width"]) & 255, 1) if _state.head_mode == 1 else str(_state.year - 130 + 1 - person.birth_year_offset).to_ascii_buffer()
		var parent_name := PackedByteArray()
		var parent: GameState.Person = _state.persons.get(person.parent)
		if parent != null and parent.status != -1:
			parent_name = parent.surname_code + parent.given_name_code
		values.merge({85: wages,
			96: String(_traits[person.disposition]["bytes_hex"]).hex_decode() if person.disposition >= 0 and person.disposition < _traits.size() else PackedByteArray(),
			90: parent_name, 10: age, 25: ("a46b" if person.female else "a86b").hex_decode(),
			185: String(_skill_symbols[2]).hex_decode() if person.id > 799 and person.id < 850 else PackedByteArray()})
	var tactics: Array[int] = []
	for column: Dictionary in columns:
		var id := int(column["id"])
		if id == 162 or id in range(121, 152):
			if tactics.is_empty():
				tactics = _levels(person)
			if id == 162:
				values[id] = str(tactics.count(1) + tactics.count(2)).to_ascii_buffer()
			else:
				var level := tactics[id - 121]
				if level < 0 or level > 2:
					return {}
				values[id] = String(_skill_symbols[level]).hex_decode()
		elif id == 11:
			values[11] = _repeat(_unknown_unit, int(column["width"]) & 255, 1) if person.status == 0 or person.status >= 4 else str(1 if _state.head_mode == 1 else _state.year - 130 + 1 - person.service_year_offset).to_ascii_buffer()
		elif id >= 98 and id <= 114:
			values[id] = str(person.proficiency[(id - 98) / 2]).to_ascii_buffer()
	return values


func _command_columns(person: GameState.Person, army: GameState.Army, columns: Array) -> Dictionary:
	var unavailable := String(_actions["not_applicable2"]).hex_decode()
	var values := {117: String(_actions["completed"]).hex_decode() if person.acted else PackedByteArray(),
		119: String(_actions["not_applicable4"]).hex_decode(), 118: String(_actions["not_applicable5"]).hex_decode(),
		166: _repeat(_unknown_unit, int(columns[4]["width"]) & 255, 1), 167: unavailable,
		115: _tactic_text(person, army, unavailable)}
	if not _can_see_orders(person):
		values[117] = _repeat(_wide_star, 4, 2)
		values[119] = _repeat(_wide_star, 8, 2)
		values[118] = _repeat(_wide_star, 10, 2)
		values[166] = _repeat(_concealed_unit, int(columns[4]["width"]) & 255, 1)
		return values
	if army == null:
		return values
	var order := OrderTargets.current_order(army)
	values[117] = String(_order_names[order]["bytes_hex"]).hex_decode() if order in range(_order_names.size()) else PackedByteArray()
	if order == 37 and army.study_tactic >= 0:
		values[117] = String(_literals["training"]["bytes_hex"]).hex_decode()
	if (army.military_flags & 2) != 0:
		values[166] = str(army.personnel_days).to_ascii_buffer()
	for column in [119, 118]:
		values[column] = _targets.text(army, column == 119, values[column])
	if _has_battle_group(person, army):
		values[167] = String(_field_groups[person.formation_position / 3]["bytes_hex"]).hex_decode()
	return values


func _tactic_text(person: GameState.Person, army: GameState.Army, unavailable: PackedByteArray) -> PackedByteArray:
	if person.default_tactic not in range(_definitions.tactic_names.size()):
		return PackedByteArray()
	if not _can_see_tactic(person):
		return _wide_star + _wide_star
	if _has_battle_group(person, army):
		return String(_definitions.tactic_names[person.default_tactic]).hex_decode()
	return unavailable


func _can_see_tactic(person: GameState.Person) -> bool:
	return _state.show_other_force_tactics or _is_player_officer(person)


func _can_see_orders(person: GameState.Person) -> bool:
	return _state.show_other_force_orders or _is_player_officer(person)


func _is_player_officer(person: GameState.Person) -> bool:
	return Vision.player_owned(_state, _state.person_force(person.id))


static func _has_battle_group(person: GameState.Person, army: GameState.Army) -> bool:
	return army != null and person.status in range(4) and army.order_type in range(38, 53) \
		and army.military_status not in [5, 6, 7] and army.formation not in [-1, 12, 13, 14, 24, 25, 27] \
		and person.formation_position in range(9)


static func name_order(column: int) -> bool:
	return column in [3, 5, 16, 18, 90]


func _command_limit(person: GameState.Person) -> int:
	if person.status == 0:
		var force: GameState.Force = _state.forces.get(_state.person_force(person.id))
		return int(_title_limits[force.rank]) if force != null and force.rank in range(_title_limits.size()) else 20000
	return int(_ranks[person.rank]["soldier_limit"]) if person.rank >= 0 and person.rank < _ranks.size() else 10000


func sort_key(person: GameState.Person, column: int) -> Dictionary:
	if column in [117, 118, 119, 166, 167] and not _can_see_orders(person):
		return {"error": OK, "value": 0 if column == 167 else -3}
	var army: GameState.Army = _state.armies.get(person.location)
	var value := 0
	match column:
		0, 3, 5: value = person.name_sort_key
		16, 18:
			var force: GameState.Force = _state.forces.get(_state.person_force(person.id))
			if column == 16 and force != null:
				force = _state.forces.get(force.parent_force)
			var ruler: GameState.Person = _state.persons.get(force.ruler) if force != null else null
			value = ruler.name_sort_key if ruler != null else 0x7fffffff
		13:
			var site := army.service_site() if army != null else person.location
			value = 250 - site if _state.building(site) != null else -1
		14:
			var building := _state.building(person.location)
			if building != null:
				value = ((97 if person.location < 50 else 98) << 20) | ((-building.id - 1) & 0xfffff)
			elif army == null:
				value = -1
			elif (army.military_flags & 2) != 0:
				value = (100 << 20) | ((-person.id - 1) & 0xfffff)
			else:
				value = (99 << 20) | ((-army.id - 1) & 0xfffff)
		22: value = 10 - person.status
		24:
			var building := _state.building(person.location)
			value = int(building.commander == person.id) if building != null else int(army != null and (army.military_flags & 2) == 0 and army.officers[0] == person.id)
		81: value = 256 if person.status == 0 else Enlistment.loyalty(_state, person)
		175: value = -int(_arrival_days.call(person))
		27: value = person.effective_leadership
		28: value = person.effective_strength
		29: value = person.effective_intelligence
		30: value = person.effective_politics
		162:
			var tactics := _levels(person)
			value = tactics.count(1) + tactics.count(2)
		88: value = 8 - person.health
		163: value = person.item_count
		117:
			value = 1 + int(person.acted)
			if army != null:
				var order := OrderTargets.current_order(army)
				value = 3 if order == 37 and army.study_tactic >= 0 else (71 - order) | (0x100 if (army.military_flags & 2) != 0 else 0x200)
		118, 119:
			value = _targets.sort_key(army, column == 119) if army != null else -1
		166: value = army.personnel_days if army != null and (army.military_flags & 2) != 0 else -1
		167: value = 3 - person.formation_position / 3 if _has_battle_group(person, army) else 0
		115:
			value = -2
			if person.default_tactic in range(_definitions.tactic_names.size()) and _can_see_tactic(person):
				value = 41 - person.default_tactic if _has_battle_group(person, army) else -1
		83: value = 78 if person.status == 0 else (77 - person.rank if person.rank >= 0 else 0)
		84: value = _command_limit(person)
		85: value = 37 if person.status == 0 else Estimates.officer_wage(_state, person)
		11: value = 0x7fffffff if person.status == 0 else (1 if _state.head_mode == 1 else _state.year - 130 + 1 - person.service_year_offset)
		96: value = 4 - person.disposition
		90:
			var parent: GameState.Person = _state.persons.get(person.parent)
			value = parent.name_sort_key if parent != null and parent.status != -1 else 0x7fffffff
		10: value = -3 if _state.head_mode == 1 else _state.year - 130 + 1 - person.birth_year_offset
		25: value = int(person.female)
		185: value = int(person.id > 799 and person.id < 850)
		_:
			if column >= 98 and column <= 114 and column % 2 == 0:
				value = person.proficiency[(column - 98) / 2]
			elif column >= 121 and column <= 151:
				value = _levels(person)[column - 121]
			else:
				return {"error": ERR_UNAVAILABLE}
	return {"error": OK, "value": value}


static func _format_column(encoded_width: int, heading_length: int, value: PackedByteArray, first: bool) -> PackedByteArray:
	var minimum := encoded_width & 255
	var alignment := 0 if first else (encoded_width >> 8) & 255
	var width := maxi(minimum, heading_length)
	if width - heading_length < 2:
		width = heading_length + 2
	if not first and alignment == 2 and width > minimum and (width - minimum) & 1:
		width += 1
	if value.size() > width:
		return _spaces(width - 1) + PackedByteArray([42, 32])
	var remaining := width - minimum
	var leading := remaining / 2
	match alignment:
		0:
			leading = 0
			remaining = width - value.size()
		1:
			leading = width - value.size()
		2:
			leading += (minimum - value.size()) / 2
			remaining = width - value.size()
	var trailing := maxi(remaining - leading, 0) + 1
	if alignment == 2 and trailing + leading >= 2:
		var spaces := trailing + leading
		leading = spaces / 2
		trailing = spaces - leading
	return _spaces(maxi(0, leading)) + value + _spaces(trailing)


static func _spaces(count: int) -> PackedByteArray:
	var bytes := PackedByteArray()
	bytes.resize(count)
	bytes.fill(32)
	return bytes


static func _repeat(value: PackedByteArray, width: int, divisor: int) -> PackedByteArray:
	var result := PackedByteArray()
	for unused in width / divisor:
		result.append_array(value)
	return result
