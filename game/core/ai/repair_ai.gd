extends RefCounted
## Repair choices in the original frontier and damage priority order.

const Priority = preload("res://core/ai/domestic_priority.gd")
const Repair = preload("res://core/rules/repair.gd")
const Estimates = preload("res://core/sim/force_estimates.gd")


static func run_turn(state: GameState, force_id: int, player_domestic := false) -> Dictionary:
	var force: GameState.Force = state.forces.get(force_id)
	if force == null or (not player_domestic and (force_id == state.player_force or (force.relation_flags & 1) != 0)):
		return {"error": OK, "events": []}
	var minimum_funds := Estimates.wages(state, force_id) + 250
	if force.funds < minimum_funds:
		return {"error": OK, "events": []}
	if not state.forces.has(force.parent_force) or not state.forces.has(state.forces[force.parent_force].parent_force):
		return {"error": ERR_UNAVAILABLE, "reason": "Repair requires the force's parent relationship"}
	var buildings: Array[int] = []
	for group: Dictionary in [state.cities, state.facilities]:
		for building: RefCounted in group.values():
			if building.owner != force_id or building.repair_done or building.military_status != 1 or building.durability >= building.max_durability or building.officers.is_empty():
				continue
			var combat: bool = (building.military_flags & 0x400000) != 0 if (building.military_flags & 1) != 0 else (building.military_flags & (4 | 0x400000)) != 0
			if not combat:
				buildings.append(building.id + 50 if building is GameState.Facility else building.id)
	if buildings.is_empty():
		return {"error": OK, "events": []}
	Priority.rank_buildings(state, force_id, buildings, true)
	var multiplier := 2 if state.forces[force.parent_force].ai_efficiency_reduced else 3
	if state.difficulty == 0:
		multiplier -= 1
	var remaining := clampi((255 * multiplier + 1) / 3, 1, 255)
	var events: Array[Dictionary] = []
	for id in buildings:
		var result := _repair_building(state, force_id, id)
		if result["error"] != OK:
			return {"error": result["error"], "events": events}
		if result["event"].is_empty():
			break
		events.append(result["event"])
		remaining -= 1
		if remaining <= 0 or force.funds < minimum_funds:
			break
	return {"error": OK, "events": events}


static func _repair_building(state: GameState, force_id: int, military_id: int) -> Dictionary:
	var eligible := Repair.candidates(state, force_id, military_id)
	var people: Array[int] = []
	for id: int in eligible:
		if state.persons[id].effective_leadership >= 35:
			people.append(id)
	Priority.rank_officers(state, people, Priority.Skill.LEADERSHIP)
	var before_rng := state.rng.state
	var chosen: Array[int] = []
	for index in mini(people.size(), maxi(1, eligible.size() / 2)):
		var person: GameState.Person = state.persons[people[index]]
		if state.rng.randi_range(0, 99) < person.effective_leadership:
			chosen.append(person.id)
			if chosen.size() == 5:
				break
	if chosen.is_empty():
		return {"error": OK, "event": {}}
	var plan := Repair.execute(state, force_id, military_id, chosen)
	if plan["error"] != OK:
		state.rng.state = before_rng
		return plan
	return {"error": OK, "event": {"type": "repair", "military": military_id, "people": plan["people"], "gain": plan["gain"], "cost": plan["cost"], "critical": plan["critical"]}}
