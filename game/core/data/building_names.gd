extends RefCounted
## Original building labels for orders, information screens and battle captions.

const BuildingTypes = preload("res://core/sim/path_costs.gd")
const SITE_NAMES := "res://assets/original/art/scenario-ui-rules.json"
static var _suffixes: Array[PackedByteArray] = []


static func departure(state: GameState, army: GameState.Army) -> PackedByteArray:
	var source := state.building(army.source_city)
	return short_name(source) if source != null else PackedByteArray()


static func short_name(site: RefCounted) -> PackedByteArray:
	if site.building_type < 0:
		return site.name_code
	var category: int = BuildingTypes.BUILDING_CLASSES[site.building_type]
	if category in [0, 2]:
		return site.name_code
	if _suffixes.is_empty():
		var labels: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://imported/development/transfer_targets.json"))
		for row: Dictionary in labels["class_names"]:
			_suffixes.append(String(row["bytes_hex"]).trim_suffix("00").hex_decode())
	return site.name_code + _suffixes[category]


static func full_name(state: GameState, site: RefCounted) -> PackedByteArray:
	var name := short_name(site)
	if site is GameState.Facility:
		var parent: GameState.City = state.cities.get(site.city)
		if parent != null:
			var strings: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SITE_NAMES))["selection_dialogs"]["entity_strings"]
			name += String(strings["parent_name_prefix"]["bytes_hex"]).trim_suffix("00").hex_decode()
			name += parent.name_code
			name += String(strings["parent_name_suffix"]["bytes_hex"]).trim_suffix("00").hex_decode()
	return name
