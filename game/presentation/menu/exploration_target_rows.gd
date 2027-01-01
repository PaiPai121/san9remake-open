extends "res://presentation/menu/territory_information_rows.gd"
## Searches include cities and vacant districts, all addressed by region ID.

const Travel = preload("res://core/commands/personnel_return.gd")
const Exploration = preload("res://core/commands/exploration.gd")
const Formatter = preload("res://presentation/menu/person_selector_rows.gd")
const Classes = preload("res://core/sim/path_costs.gd")

static var _pages: Array
var _selection: RefCounted
var _sites: Dictionary[int, RefCounted] = {}
var _fields: Dictionary[int, Dictionary] = {}


func _init(selection: RefCounted) -> void:
	super(selection.state)
	_selection = selection
	if _pages.is_empty():
		_pages = JSON.parse_string(FileAccess.get_file_as_string("res://imported/development/exploration_targets.json"))["pages"]
	for id: int in selection.destinations:
		_sites[id] = CampaignLoader.exploration_site(_state, id)


## Opening order uses unrounded travel time. The visible arrival column
## instead groups all searches resolving in the same period.
func travel_days(id: int) -> int:
	var terrain: RefCounted = _selection.terrain
	var origin: Vector2i = terrain.building_rect(_state, _selection.city_id).get_center()
	return Travel.days_between(origin, Exploration.destination_point(_state, terrain, id))


func valid_target(id: int) -> bool:
	return _sites.get(id) != null


func page_count() -> int:
	return _pages.size()


func columns(page: int) -> Array:
	return _pages[page]


func minimum_width() -> int:
	return 435


func row(id: int, page: int) -> Dictionary:
	# The picker is modal. Keep previously visited rows only until it closes.
	if not _fields.has(id):
		_fields[id] = fields(id, _sites[id], true)
		_fields[id][119] = _selection.days_to(id)
	var raw := PackedByteArray()
	for column: Dictionary in columns(page):
		var key := int(column["id"])
		var value := display_text(_fields[id][key])
		var length := String(column["caption"]).hex_decode().find(0)
		raw.append_array(Formatter._format_column(int(column["width"]), length, value, key == 100))
	return {"error": OK, "raw": raw}


func sort_key(id: int, column: int) -> int:
	var site := _sites[id]
	match column:
		100: return 250 - id
		119: return _selection.days_to(id)
		19: return 15 - int(_scenario.cities[site.district_id]["area"])
		27: return 50 - site.district_id
		24: return 50 - _state.forces[site.owner].parent_force if _state.forces.has(site.owner) else -1
		25: return 50 - site.owner if site.owner >= 0 else -1
		40: return 850 - site.commander if site.commander >= 0 else -1
		34, 35, 36: return _counts[id][column - 34] if _counts.has(id) else 0
		29: return site.soldiers
		30: return site.secondary_soldiers
		45: return site.morale if site.soldiers > 0 else -1
		44: return _military.sort_key(id, 4) if site.soldiers > 0 else -1
		12: return 11 - int(Classes.BUILDING_CLASSES[site.building_type]) if site.building_type >= 0 else -1
		55: return site.durability
		56: return site.max_durability
		133: return _scenario.recovery[site.building_type] if site.building_type >= 0 else 0
		132:
			var tactic := _facility_tactic(site.building_type)
			return 41 - tactic if tactic >= 0 else -1
		98:
			var feature := MilitaryRows.building_feature(site)
			return 41 - feature if feature >= 0 else -1
		127: return int(_frontline(id, _reference["graph"][id]))
		126: return _reference["graph"][id].size()
	return 0
