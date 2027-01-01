extends RefCounted
## Current location, garrison and independent-army contributions to route costs.

const BUILDING_CLASSES := [0, 1, 2, 2, 2, 2, 3, 4, 5, 6, 7, 7, 8, 8, 9, 9, 10]
const STONE_SENTINELS := 16

static func is_garrison_type(building_type: int) -> bool:
	return building_type in range(BUILDING_CLASSES.size()) and BUILDING_CLASSES[building_type] <= 6


static func is_unoccupied_garrison(site: RefCounted) -> bool:
	return site.owner == -1 and site.military_status != 0 and not site.under_construction \
		and is_garrison_type(site.building_type) and site.soldiers == 0 and site.officers.is_empty()


static func is_obstacle_type(building_type: int) -> bool:
	return building_type >= 10 and building_type <= STONE_SENTINELS


## Only valid during the movement pass, before combat, construction and
## arrivals can change garrisons. Field positions change after every step.
class March:
	var locations: Array
	var embedded: Array[RefCounted] = []
	var by_root := {}

	func _init(state: GameState) -> void:
		locations = state.cities.values() + state.facilities.values()
		for site: RefCounted in locations:
			if site.military_status != 0 and (site.military_flags & 8) != 0:
				embedded.append(site)


static func for_force(state: GameState, terrain: RefCounted, force_id: int, march: March = null) -> Dictionary:
	if not state.forces.has(force_id):
		return {"error": ERR_INVALID_PARAMETER}
	var force: GameState.Force = state.forces[force_id]
	if not state.forces.has(force.parent_force):
		return {"error": ERR_UNAVAILABLE}
	var root: GameState.Force = state.forces[force.parent_force]
	var shared := march != null
	if not shared:
		march = March.new(state)
	if not march.by_root.has(root.id):
		var sites := _site_costs(state, terrain, root, march)
		if sites["error"] != OK:
			return sites
		march.by_root[root.id] = sites["penalties"]
	var penalties: Dictionary = march.by_root[root.id]
	if shared:
		penalties = penalties.duplicate()
	for army: GameState.Army in state.armies.values():
		if army.military_status == 0 or (army.military_flags & 8) == 0:
			continue
		var same: bool = state.forces.has(army.owner) and state.forces[army.owner].parent_force == root.id
		var cell := army.position / 5
		_add(penalties, terrain, cell.y * terrain.width + cell.x, 5 if same else 40)
	return {"error": OK, "penalties": penalties}


static func _site_costs(state: GameState, terrain: RefCounted, root: GameState.Force, march: March) -> Dictionary:
	var penalties := {}
	for location: RefCounted in march.locations:
		var blocking := location_blocks(state, root, location)
		if blocking["error"] != OK:
			return blocking
		if blocking["value"]:
			for y in range(location.cell_rect.position.y, location.cell_rect.end.y):
				for x in range(location.cell_rect.position.x, location.cell_rect.end.x):
					_add(penalties, terrain, y * terrain.width + x, 50)
	for location: RefCounted in march.embedded:
		var same := false
		if state.forces.has(location.owner):
			same = state.forces[location.owner].parent_force == root.id
		_add(penalties, terrain, location.cell.y * terrain.width + location.cell.x, 5 if same else 40)
	return {"error": OK, "penalties": penalties}


static func location_blocks(state: GameState, root: GameState.Force, location: RefCounted) -> Dictionary:
	if location.military_status == 0 or location.under_construction or location.building_type < 0 or location.building_type >= BUILDING_CLASSES.size():
		return {"error": OK, "value": false}
	var category: int = BUILDING_CLASSES[location.building_type]
	if category >= 7 and category <= 10:
		return {"error": OK, "value": true}
	if not state.forces.has(location.owner):
		return {"error": OK, "value": false}
	var owner: GameState.Force = state.forces[location.owner]
	if not state.forces.has(owner.parent_force):
		return {"error": ERR_UNAVAILABLE}
	var other: GameState.Force = state.forces[owner.parent_force]
	var hostile: bool = root.ruler != other.ruler and not ((root.relation_flags & 0x30) != 0 and (other.relation_flags & 0x30) != 0) and root.relation_link != other.id and other.relation_link != root.id and root.relations[other.id] < 40
	return {"error": OK, "value": hostile}


static func _add(penalties: Dictionary, terrain: RefCounted, index: int, amount: int) -> void:
	if not terrain.contains(index) or terrain.blocked[index] != 0:
		return
	var base := 12 if terrain.terrain_groups[index] == 4 else 10
	penalties[index] = mini(250 - base, int(penalties.get(index, 0)) + amount)
