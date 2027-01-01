extends RefCounted
## Moves a garrison detachment to another installation of the same realm.

const Launch = preload("res://core/commands/army_launch.gd")
const Definitions = preload("res://core/data/army_definitions.gd")
const Commander = preload("res://core/rules/city_commander.gd")
const BuildingTypes = preload("res://core/sim/path_costs.gd")
const ORDER := 51
const LAND_FORMATION := 14
const SHIP_FORMATION := 25


static func officers(state: GameState, source: int) -> Array[int]:
	var city := state.building(source)
	var result: Array[int] = []
	if city == null or city.military_status in [0, 6] or city.soldiers <= 0 or city.under_construction \
			or not BuildingTypes.is_garrison_type(city.building_type):
		return result
	for id: int in city.officers:
		if not state.persons[id].acted:
			result.append(id)
	return result


static func can_receive(state: GameState, owner: int, location: int) -> bool:
	var site := state.building(location)
	if site == null or site.military_status == 0 or site.under_construction or not state.forces.has(site.owner):
		return false
	return state.forces[site.owner].parent_force == state.forces[owner].parent_force and BuildingTypes.is_garrison_type(site.building_type)


static func destinations(state: GameState, source: int) -> Array[int]:
	var site := state.building(source)
	var result: Array[int] = []
	if site == null or not state.forces.has(site.owner):
		return result
	for location: int in range(250):
		if location != source and can_receive(state, site.owner, location):
			result.append(location)
	return result


static func limit(state: GameState, source: int, officer: int) -> int:
	var city := state.building(source)
	var root: GameState.Force = state.forces[state.forces[city.owner].parent_force]
	return mini(city.soldiers, Definitions.new(state.scenario_id).soldier_limit(state.persons[officer], root))


static func dispatch(state: GameState, source: int, location: int, officer: int, soldiers: int, allow_retreat: bool, delay: int) -> Dictionary:
	var site := state.building(source)
	if officer not in officers(state, source) or location == source or not can_receive(state, site.owner, location):
		return {"error": ERR_INVALID_PARAMETER}
	if soldiers <= 0 or soldiers > limit(state, source, officer) or delay not in range(10):
		return {"error": ERR_INVALID_PARAMETER}
	var launched := Launch.launch(state, source, [officer], soldiers, LAND_FORMATION, false, true, SHIP_FORMATION)
	if launched["error"] != OK:
		return launched
	var army: GameState.Army = state.armies[launched["army"]]
	army.order_type = ORDER
	army.target_building = location
	army.movement_delay = delay
	army.military_flags |= 0x1010000
	if allow_retreat:
		army.military_flags |= 0x2000
	state.persons[officer].default_tactic = -1
	Commander.select(state, site)
	return launched
