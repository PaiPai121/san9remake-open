extends RefCounted
## Assign the best available officer to the most numerous relevant threat.

const Schemes = preload("res://core/commands/field_schemes.gd")
const Travel = preload("res://core/commands/personnel_return.gd")


static func run_turn(state: GameState, terrain: RefCounted, force_id: int, order: int) -> Dictionary:
	var force: GameState.Force = state.forces[force_id]
	var root: GameState.Force = state.forces[force.parent_force]
	if root.ai_efficiency_reduced and state.rng.randi_range(0, 99) < 50:
		return {"error": OK, "events": []}
	var targets: Array[GameState.Army] = []
	for unit: GameState.Army in state.armies.values():
		if (unit.military_flags & 3) != 0 or unit.soldiers < 5000 or unit.military_status not in [1, 6]:
			continue
		if state.forces[unit.owner].parent_force == root.id:
			continue
		var objective := unit.combat_target
		if objective < 0:
			objective = unit.target_army if unit.target_army >= 0 else unit.target_building
		var threatened: RefCounted = state.armies.get(objective) if objective >= 250 else state.building(objective)
		if threatened == null or not state.forces.has(threatened.owner):
			continue
		var threatened_force: GameState.Force = state.forces[threatened.owner]
		if (order == Schemes.FALSE_REPORT and threatened_force.id == force.id) or (order == Schemes.DISRUPTION and threatened_force.parent_force == root.id):
			targets.append(unit)
	targets.sort_custom(func(a: GameState.Army, b: GameState.Army) -> bool: return a.id < b.id if a.soldiers == b.soldiers else a.soldiers > b.soldiers)
	for unit: GameState.Army in targets:
		var best: GameState.Person
		var score := 14
		for town: GameState.City in state.cities.values():
			if town.owner != force_id or town.military_status != 1 or town.under_construction or (town.military_flags & 0x400000) != 0:
				continue
			var origin: Vector2i = terrain.building_rect(state, town.id).get_center()
			if Travel.days_between(origin, unit.position) > 30:
				continue
			for id: int in town.officers:
				var person: GameState.Person = state.persons[id]
				if person.acted or person.effective_intelligence not in range(45, 116):
					continue
				var suitability := Schemes.chance(state, person, unit, order)
				if suitability > score:
					score = suitability
					best = person
		if best != null:
			return Schemes.start(state, terrain, best, unit, order)
	return {"error": OK, "events": []}
