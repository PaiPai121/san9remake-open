extends RefCounted
## Original realm columns for the diplomatic selectors.

const Mission = preload("res://core/commands/covert_mission.gd")
const Travel = preload("res://core/commands/personnel_return.gd")
const Formatter = preload("res://presentation/menu/person_selector_rows.gd")
const Overview = preload("res://core/sim/realm_overview.gd")
const Definitions = preload("res://core/data/army_definitions.gd")

var _data: Dictionary
var _values: Dictionary = {}
var _numbers: Dictionary = {}


func _init(state: GameState, terrain: RefCounted, city: RefCounted, candidates: Array[int], mode: String, reference_force: int) -> void:
	var variant := mode if mode in ["diplomatic_gift", "diplomatic_relief", "surrender", "corps_realm"] else "instigation_" + mode
	_data = JSON.parse_string(FileAccess.get_file_as_string("res://imported/development/%s_targets.json" % variant))
	var titles: Array = JSON.parse_string(FileAccess.get_file_as_string("res://imported/development/transport_titles.json"))
	var tactics := Definitions.new(state.scenario_id).tactic_names
	var reference := CampaignLoader.region_reference(state.scenario_id)
	var reports := Overview.collect(state, reference, candidates)
	var source_position: Vector2i = terrain.building_rect(state, city.location_id).get_center()
	for id: int in candidates:
		var report: Dictionary = reports[id]
		var roster := Mission.realm_officers(state, id, reference)
		var force: GameState.Force = state.forces.get(id)
		var original: Dictionary = reference["forces"][id]
		var advisor: GameState.Person
		if force == null:
			advisor = state.persons.get(int(original["advisor"]))
		else:
			for person in roster:
				if person.status == 2:
					advisor = person
					break
		var flags: int = force.relation_flags if force != null else int(original["relation_flags"])
		var alliance := 1 if (flags & 0x40) != 0 else (3 if (flags & 0x20) != 0 else ((flags >> 4) & 1) * 2)
		var relation := Mission.relationship(state, reference, id, reference_force)
		var bucket := mini(relation / 20, 4) if relation <= 100 else 5
		var ruler := Mission.realm_ruler(state, id)
		var days := Travel.days_between(source_position, Mission.person_position(state, terrain, ruler))
		var scheduled_days := maxi(10, (days + 9) / 10 * 10)
		var reputation: int = force.reputation if force != null else int(original["reputation"])
		var rank: int = force.rank if force != null else int(original["rank"])
		var country := String(original["country_name_hex"]).hex_decode()
		if force != null:
			country = force.country_name_code if force.has_country_name else PackedByteArray()
		var title := preload("res://core/rules/country_titles.gd").title(state, force) if force != null else int(original["country_title"])
		var tactic := int(original["tactic"])
		var investment_warning := int(report["funds"] < report["funds_cost"])
		var supply_warning := int(report["food"] < report["food_cost"])
		_numbers[id] = {
			2: ((reputation + 1) << 12) | (850 - ruler.id),
			6: _country_priority(title), 10: advisor.id if advisor != null else -1,
			12: reputation, 14: 9 - rank if rank in range(9) else -1,
			15: report["funds"], 17: report["food"], 23: report["population"], 24: report["military_population"],
			25: report["soldiers"], 26: report["wounded"], 72: 41 - id if tactic >= 0 else -1,
			76: alliance, 130: bucket, 131: -3, 132: -3, 134: -3,
			135: state.scenario_countdown * 10 if (flags & 0x50) != 0 else -2,
			136: report["corps"], 137: report["cities"], 138: roster.size(), 148: days,
			158: scheduled_days, 161: report["funds_cost"], 163: report["revenue"], 165: report["next_funds"],
			169: report["food_cost"], 171: report["harvest"], 173: report["next_food"],
			177: report["officers"], 179: investment_warning, 180: supply_warning,
		}
		_values[id] = {
			2: _name(ruler), 6: country, 10: _name(advisor),
			14: String(titles[rank]).hex_decode() if rank in range(titles.size()) else PackedByteArray(),
			72: String(tactics[tactic]).hex_decode() if tactic >= 0 else PackedByteArray(),
			76: String(_data["alliance_names"][alliance]).hex_decode() if alliance != 0 else PackedByteArray(),
			130: String(_data["relation_names"][bucket]).hex_decode() if bucket < 5 else PackedByteArray(),
			179: String(_data["warning_name"]).hex_decode() if investment_warning else PackedByteArray(),
			180: String(_data["warning_name"]).hex_decode() if supply_warning else PackedByteArray(),
		}
		if (flags & 4) != 0:
			_numbers[id][2] = 850 - ruler.id
			for column: int in [12, 15, 17, 161, 163, 165, 169, 171, 173, 179, 180]:
				_numbers[id][column] = -3
			for column: int in [179, 180]:
				_values[id][column] = String(_data["concealed_wide"]).hex_decode()


func columns(page: int) -> Array:
	return _data["pages"][page]


func page_count() -> int:
	return _data["pages"].size()


func minimum_width() -> int:
	return int(_data["minimum_width"])


func row(id: int, page: int) -> Dictionary:
	var raw := PackedByteArray()
	for cell: Dictionary in columns(page):
		var column := int(cell["id"])
		var width := int(cell["width"])
		var caption := String(cell["caption"]).hex_decode()
		var value: PackedByteArray = _values[id][column] if _values[id].has(column) else _numeric_text(id, column, width & 255)
		var end := value.find(0)
		if end >= 0:
			value = value.slice(0, end)
		raw.append_array(Formatter._format_column(width, caption.find(0), value, raw.is_empty()))
	return {"error": OK, "raw": raw}


func sort_key(id: int, column: int) -> int:
	return _numbers[id][column]


func _numeric_text(id: int, column: int, width: int) -> PackedByteArray:
	var number := sort_key(id, column)
	if number >= 0:
		return str(number).to_ascii_buffer()
	var unit := ""
	match number:
		-1: unit = _data["unknown_unit"]
		-3:
			var wide := column in [131, 132]
			unit = _data["concealed_wide" if wide else "concealed_unit"]
			if wide:
				width /= 2
	var text := unit.hex_decode().slice(0, -1)
	var output := PackedByteArray()
	for unused in width:
		output.append_array(text)
	return output


static func _name(person: GameState.Person) -> PackedByteArray:
	return person.surname_code + person.given_name_code if person != null else PackedByteArray()


static func _country_priority(title: int) -> int:
	if title < 0:
		return -2
	if title in range(4, 9):
		return 8 - title
	if title == 9:
		return 5
	return 19 - title if title < 10 else 25 - title
