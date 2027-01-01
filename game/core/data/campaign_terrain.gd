class_name CampaignTerrain
extends RefCounted
## Immutable terrain and region membership imported from the selected scenario.

const ROUTE_UNREACHED := 60001
const ROUTE_BLOCKED := 60002
const DATA_PATH := "res://imported/campaigns/%s-terrain.json"

# Keep the lookup, not the terrain, alive after the last campaign view closes.
static var _loaded: Dictionary[String, WeakRef] = {}


static func _cached(campaign_id: String) -> CampaignTerrain:
	var cached: WeakRef = _loaded.get(campaign_id)
	return cached.get_ref() if cached != null else null


static func for_campaign(campaign_id: String) -> CampaignTerrain:
	var terrain := _cached(campaign_id)
	if terrain == null:
		terrain = CampaignTerrain.new()
		terrain.load_campaign(campaign_id)
		_loaded[campaign_id] = weakref(terrain)
	return terrain


var width: int
var height: int
var allowed: PackedByteArray
var terrain_groups: PackedByteArray
var levels: PackedByteArray
var terrain_states: PackedByteArray
var blocked: PackedByteArray
var fully_blocked: PackedByteArray
var outside_buildings: PackedByteArray
var city_area_flag: PackedByteArray
var coverage_flag: PackedByteArray
var city_areas: Dictionary = {}
var building_coverage: Dictionary = {}
var building_rects: Dictionary = {}
var garrison_rects: Dictionary = {}
var vacant_sites: Array[int] = []
var construction_districts: Dictionary = {}
var construction_types: Array = []
var construction_flags: PackedByteArray
var region_locations: PackedByteArray
const DISTRICT_BLOCK := 8
var _district_blocks: Dictionary[Vector2i, Array] = {}
var _project_radius := 0
var _route_allowed: PackedByteArray
var _route_blocked: PackedByteArray
var _route_groups: PackedByteArray
var _route_costs: PackedByteArray
var _route_totals: PackedInt32Array


## A route modifies its costs and distances. Keep the base and its terrain
## inputs separate from both the calling search and mutable map data.
func route_base() -> Dictionary:
	if _route_allowed != allowed or _route_blocked != blocked or _route_groups != terrain_groups:
		_route_allowed = allowed.duplicate()
		_route_blocked = blocked.duplicate()
		_route_groups = terrain_groups.duplicate()
		_route_costs.resize(allowed.size())
		_route_totals.resize(allowed.size())
		for i in allowed.size():
			var closed := not allowed[i] or blocked[i] != 0
			_route_costs[i] = 255 if closed else (12 if terrain_groups[i] == 4 else 10)
			_route_totals[i] = ROUTE_BLOCKED if closed else ROUTE_UNREACHED
	return {"costs": _route_costs.duplicate(), "totals": _route_totals.duplicate()}


## A title-screen load only needs placement data. Never publish a partial
## terrain to the map or pathfinder.
static func for_save_check(campaign_id: String) -> CampaignTerrain:
	var terrain := _cached(campaign_id)
	if terrain != null:
		return terrain
	var path := DATA_PATH % campaign_id
	if not FileAccess.file_exists(path):
		return null
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if data is not Dictionary or data.get("building_rects") is not Dictionary:
		return null
	terrain = CampaignTerrain.new()
	terrain._load_layout(data)
	return terrain


func _load_layout(data: Dictionary) -> void:
	width = int(data["size"][0])
	height = int(data["size"][1])
	for location: String in data["building_rects"]:
		var rect: Array = data["building_rects"][location]
		building_rects[int(location)] = Rect2i(int(rect[0]), int(rect[1]), int(rect[2]), int(rect[3]))
	for location: String in data.get("construction_districts", {}):
		construction_districts[int(location)] = data["construction_districts"][location]
	construction_types = data.get("construction_types", [])
	_district_blocks.clear()
	_project_radius = 0
	for project: Dictionary in construction_types:
		var size: Array = project["size"]
		_project_radius = maxi(_project_radius, maxi(int(size[0]), int(size[1])) / 2)
	region_locations = Marshalls.base64_to_raw(data["region_locations"])


func load_campaign(campaign_id: String) -> void:
	var path := DATA_PATH % campaign_id
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	assert(data is Dictionary, "missing campaign terrain: %s" % path)
	_load_layout(data)
	allowed = Marshalls.base64_to_raw(data["allowed"])
	terrain_groups = Marshalls.base64_to_raw(data["terrain_groups"])
	levels = Marshalls.base64_to_raw(data["levels"])
	terrain_states = Marshalls.base64_to_raw(data["terrain_states"])
	blocked = Marshalls.base64_to_raw(data["blocked"])
	fully_blocked = Marshalls.base64_to_raw(data["fully_blocked"])
	outside_buildings = Marshalls.base64_to_raw(data["outside_buildings"])
	city_area_flag = Marshalls.base64_to_raw(data["city_area_flag"])
	coverage_flag = Marshalls.base64_to_raw(data["coverage_flag"])
	for city_id: String in data["city_areas"]:
		city_areas[int(city_id)] = Marshalls.base64_to_raw(data["city_areas"][city_id])
	for location: String in data["building_coverage"]:
		building_coverage[int(location)] = Marshalls.base64_to_raw(data["building_coverage"][location])
	for location: String in data["garrison_rects"]:
		var rect: Array = data["garrison_rects"][location]
		garrison_rects[int(location)] = Rect2i(int(rect[0]), int(rect[1]), int(rect[2]), int(rect[3]))
	for location: Variant in data["vacant_sites"]:
		vacant_sites.append(int(location))
	construction_flags = Marshalls.base64_to_raw(data.get("construction_flags", ""))
	var count := width * height
	assert(allowed.size() == count and terrain_groups.size() == count and levels.size() == count and terrain_states.size() == count and blocked.size() == count and city_area_flag.size() == count and coverage_flag.size() == count and region_locations.size() == count * 2)
	assert(fully_blocked.size() == count and outside_buildings.size() == count)


func level_at(square: int) -> int:
	var level := levels[square]
	return -1 if level == 255 else level


func contains(index: int) -> bool:
	return index >= 0 and index < allowed.size() and allowed[index] != 0


func can_use_waypoint(square: int) -> bool:
	return contains(square) and blocked[square] == 0


func can_plot_waypoint(source: int, objective: int, square: int) -> bool:
	if not can_use_waypoint(square):
		return false
	const WA_CITY := 45
	const MATSURA_PORT := 184
	const MATSURA_COAST := Vector2i(191, 67)
	const WA_COAST := Vector2i(198, 73)
	var cell := Vector2i(square % width, square / width)
	if objective == MATSURA_PORT:
		var offshore := region_location(square) in [WA_CITY, MATSURA_PORT]
		if source == WA_CITY:
			return offshore and cell != MATSURA_COAST
		return not offshore
	return objective != WA_CITY or cell != WA_COAST


func region_location(index: int) -> int:
	var location := region_locations.decode_u16(index * 2)
	return -1 if location == 65535 else location


func occupying_region_building(state: GameState, square: int) -> RefCounted:
	var building := state.building(region_location(square))
	var cell := Vector2i(square % width, square / width)
	return building if building != null and building.military_status != 0 and building.cell_rect.has_point(cell) else null


func building_at(state: GameState, index: int) -> int:
	var location := region_location(index)
	var cell := Vector2i(index % width, index / width)
	var building := state.building(location)
	if building != null and building.military_status != 0 and building.cell_rect.has_point(cell):
		return location
	for district: int in _nearby_districts(cell):
		if district == location:
			continue
		var facility: GameState.Facility = state.facilities.get(district - 50)
		if facility != null and facility.military_status != 0 and facility.cell_rect.has_point(cell):
			return district
	return -1


## A project can reach across a region edge. Index possible centers only,
## so construction, demolition and restored games share the same terrain.
func _nearby_districts(cell: Vector2i) -> Array:
	var block := cell / DISTRICT_BLOCK
	if _district_blocks.has(block):
		return _district_blocks[block]
	var area := Rect2i(block * DISTRICT_BLOCK, Vector2i.ONE * DISTRICT_BLOCK).grow(_project_radius)
	area = area.intersection(Rect2i(0, 0, width, height))
	var regions := {}
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			regions[region_location(y * width + x)] = true
	# Preserve district priority when two footprints overlap.
	var districts: Array[int] = []
	for district: int in construction_districts:
		if regions.has(district):
			districts.append(district)
	_district_blocks[block] = districts
	return districts


func building_rect(state: GameState, location: int) -> Rect2i:
	if building_rects.has(location):
		return building_rects[location]
	var facility: GameState.Facility = state.facilities[location - 50]
	return construction_rect(facility.building_type, facility.cell)


func construction_rect(type: int, cell: Vector2i) -> Rect2i:
	return project_rect(construction_types[type - 6]["size"], cell)


func construction_cell_rect(type: int, cell: Vector2i) -> Rect2i:
	return cell_footprint(construction_rect(type, cell))


static func project_rect(dimensions: Array, cell: Vector2i) -> Rect2i:
	var size := Vector2i(int(dimensions[0]), int(dimensions[1])) * 5
	return Rect2i(cell * 5 + Vector2i(2, 2) - size / 2, size)


static func cell_footprint(subcells: Rect2i) -> Rect2i:
	var first := subcells.position / 5
	var end := (subcells.end + Vector2i(4, 4)) / 5
	return Rect2i(first, end - first)


func in_controlled_city_area(state: GameState, owner: int, index: int) -> Dictionary:
	if not contains(index) or not state.forces.has(owner):
		return {"error": ERR_INVALID_PARAMETER}
	if city_area_flag[index] == 0:
		return {"error": OK, "value": false}
	var force: GameState.Force = state.forces[owner]
	if not state.forces.has(force.parent_force):
		return {"error": ERR_UNAVAILABLE}
	var root: GameState.Force = state.forces[force.parent_force]
	if not state.forces.has(root.parent_force):
		return {"error": ERR_UNAVAILABLE}
	var leader: int = state.forces[root.parent_force].ruler
	for city: GameState.City in state.cities.values():
		if city.military_status == 0 or not state.forces.has(city.owner):
			continue
		if not city_areas.has(city.id):
			return {"error": ERR_UNAVAILABLE}
		var city_force: GameState.Force = state.forces[city.owner]
		if not state.forces.has(city_force.parent_force):
			return {"error": ERR_UNAVAILABLE}
		if state.forces[city_force.parent_force].ruler == leader and city_areas[city.id][index] != 0:
			return {"error": OK, "value": true}
	return {"error": OK, "value": false}
