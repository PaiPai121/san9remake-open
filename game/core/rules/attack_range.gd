extends RefCounted
## Physical range to a city; declaring an attack and resolving combat are
## separate operations.

const Definitions = preload("res://core/data/army_definitions.gd")
const Geometry = preload("res://core/sim/army_geometry.gd")
const PathCosts = preload("res://core/sim/path_costs.gd")
const GarrisonCoverage = preload("res://core/rules/garrison_coverage.gd")


static func army_in_army_range(state: GameState, terrain: RefCounted, source_id: int, target_id: int) -> Dictionary:
	if not state.armies.has(source_id) or not state.armies.has(target_id):
		return {"error": ERR_INVALID_PARAMETER}
	var source: GameState.Army = state.armies[source_id]
	var target: GameState.Army = state.armies[target_id]
	if source.soldiers <= 0 or ((source.military_flags | target.military_flags) & 2) != 0:
		return {"error": OK, "value": false}
	var from := source.position / 5
	var to := target.position / 5
	var first: int = from.y * terrain.width + from.x
	var second: int = to.y * terrain.width + to.x
	if not terrain.contains(first) or not terrain.contains(second):
		return {"error": ERR_UNAVAILABLE}
	var order := 52 if source.military_status in [4, 7] else source.order_type
	var definitions := Definitions.new(state.scenario_id, state)
	var effective := definitions.effective_formation(source.formation, source.ship, source.military_status, order, terrain.terrain_groups[first] == 4)
	if effective["error"] != OK:
		return effective
	var formation: int = effective["formation"]
	if formation == -1:
		return {"error": OK, "value": false}
	var distance := definitions.formation_parameter(formation, "attack_range")
	if formation in [21, 26] and terrain.terrain_groups[second] != 4:
		var location: int = terrain.building_at(state, second)
		var building: RefCounted = state.cities.get(location) if location < 50 else state.facilities.get(location - 50)
		if building == null or building.building_type < 0 or building.building_type >= PathCosts.BUILDING_CLASSES.size() or PathCosts.BUILDING_CLASSES[building.building_type] != 1:
			return {"error": OK, "value": false}
	if formation not in [20, 21, 22, 23, 24, 25, 26]:
		distance += _elevation_bonus(terrain, first, second)
	return {"error": OK, "value": Geometry.subcell_rect(source, terrain).grow(distance * 5).intersects(Geometry.subcell_rect(target, terrain))}

static func building_in_range(state: GameState, terrain: RefCounted, army_id: int, location: int) -> Dictionary:
	var building := state.building(location)
	if not state.armies.has(army_id) or building == null:
		return {"error": ERR_INVALID_PARAMETER}
	var army: GameState.Army = state.armies[army_id]
	if army.soldiers <= 0 or building.military_status == 0 or ((army.military_flags | building.military_flags) & 2) != 0:
		return {"error": OK, "value": false}
	var cell := army.position / 5
	var square: int = cell.y * terrain.width + cell.x
	var building_square: int = building.cell.y * terrain.width + building.cell.x
	if not terrain.contains(square) or not terrain.contains(building_square):
		return {"error": ERR_UNAVAILABLE}
	var order := 52 if army.military_status in [4, 7] else army.order_type
	var definitions := Definitions.new(state.scenario_id, state)
	var definition := definitions.effective_formation(army.formation, army.ship, army.military_status, order, terrain.terrain_groups[square] == 4)
	if definition["error"] != OK:
		return definition
	var formation: int = definition["formation"]
	if formation == -1 or formation in [21, 26]:
		return {"error": OK, "value": false}
	if building.soldiers == 0 and not (formation == Definitions.CATAPULT and PathCosts.is_obstacle_type(building.building_type)):
		return {"error": OK, "value": building_in_contact(state, terrain, army, location)}
	var distance := definitions.formation_parameter(formation, "attack_range")
	if formation not in [20, 21, 22, 23, 24, 25, 26]:
		distance += _elevation_bonus(terrain, square, building_square)
	var area: Rect2i = Geometry.subcell_rect(army, terrain).grow(distance * 5)
	return {"error": OK, "value": area.intersects(terrain.building_rect(state, location))}


static func building_in_contact(state: GameState, terrain: RefCounted, army: GameState.Army, location: int) -> bool:
	return Geometry.subcell_rect(army, terrain).grow(5).intersects(terrain.building_rect(state, location))


## An already acquired target is kept at range while it can withstand a
## bombardment and its garrison cannot shoot back. Other siege units approach.
static func catapult_holds_position(state: GameState, terrain: RefCounted, army: GameState.Army, location: int) -> Dictionary:
	var garrison := state.building(location)
	var cell := army.position / 5
	var square: int = cell.y * terrain.width + cell.x
	if army.formation != Definitions.CATAPULT or terrain.terrain_groups[square] == 4 or garrison.soldiers < 1000 or garrison.durability < 20:
		return {"error": OK, "value": false}
	var counter := army_in_building_range(state, terrain, location, army.id)
	return {"error": OK, "value": not counter["value"]} if counter["error"] == OK else counter


static func army_in_city_range(state: GameState, terrain: RefCounted, city_id: int, army_id: int) -> Dictionary:
	return army_in_building_range(state, terrain, city_id, army_id)


static func army_in_facility_range(state: GameState, terrain: RefCounted, facility_id: int, army_id: int) -> Dictionary:
	return army_in_building_range(state, terrain, 50 + facility_id, army_id)


static func army_in_building_range(state: GameState, terrain: RefCounted, location: int, army_id: int) -> Dictionary:
	var building := state.building(location)
	if not state.armies.has(army_id) or building == null:
		return {"error": ERR_INVALID_PARAMETER}
	var army: GameState.Army = state.armies[army_id]
	if building.military_status == 0 or building.soldiers <= 0 or (army.military_flags & 3) != 0:
		return {"error": OK, "value": false}
	var cell := army.position / 5
	var square: int = cell.y * terrain.width + cell.x
	var building_square: int = building.cell.y * terrain.width + building.cell.x
	if not terrain.contains(square) or not terrain.contains(building_square):
		return {"error": ERR_UNAVAILABLE}
	if building.building_type < 0 or building.building_type >= PathCosts.BUILDING_CLASSES.size():
		return {"error": ERR_UNAVAILABLE}
	var category: int = PathCosts.BUILDING_CLASSES[building.building_type]
	var distance := 3 if building.extended_attack_range or category == 5 else 2
	if GarrisonCoverage.can_cover(building) and GarrisonCoverage.covers(state, terrain, location, square):
		distance = 5
	else:
		distance += _elevation_bonus(terrain, building_square, square)
	var area: Rect2i = terrain.building_rect(state, location).grow(distance * 5)
	return {"error": OK, "value": area.intersects(Geometry.subcell_rect(army, terrain))}


static func _elevation_bonus(terrain: RefCounted, source: int, target: int) -> int:
	var difference: int = terrain.level_at(source) - terrain.level_at(target)
	return 1 if difference == 1 else (2 if difference > 1 else 0)
