extends RefCounted
## Training choices in the original frontier and morale priority order.

const Priority = preload("res://core/ai/domestic_priority.gd")
const Training = preload("res://core/rules/training.gd")
const Exploration = preload("res://core/commands/exploration.gd")
const BuildingClasses = preload("res://core/sim/path_costs.gd")


## Prepare the force's final pass on a snapshot. Unsupported orders reject
## the entire candidate before it is committed.
static func prepare_remaining(state: GameState, force_id: int) -> Dictionary:
	var simulation := state.begin_simulation()
	var candidate := simulation.candidate
	if candidate == null:
		return {"error": ERR_INVALID_DATA}
	var result := apply_remaining(candidate, force_id)
	if result["error"] != OK:
		return result
	return {"error": OK, "before": simulation.before, "after": candidate.to_snapshot(), "events": result["events"]}


static func apply_remaining(candidate: GameState, force_id: int) -> Dictionary:
	var force: GameState.Force = candidate.forces.get(force_id)
	if force == null or force_id == candidate.player_force or (force.relation_flags & 1) != 0:
		return {"error": OK, "events": []}
	var parent: GameState.Force = candidate.forces.get(force.parent_force)
	if parent == null or not candidate.forces.has(parent.parent_force):
		return {"error": ERR_UNAVAILABLE, "reason": "Remaining orders require the force's parent relationship"}
	var hidden: bool = not candidate.forces[parent.parent_force].ai_orders_enabled
	var multiplier := 2 if parent.ai_efficiency_reduced else 3
	if candidate.difficulty == 0:
		multiplier -= 1
	var remaining := clampi((255 * multiplier + 1) / 3, 1, 255)
	var buildings: Array[int] = []
	for group: Dictionary in [candidate.cities, candidate.facilities]:
		for building: RefCounted in group.values():
			var flags: int = building.military_flags
			var combat := (flags & 0x400000) != 0 if (flags & 1) != 0 else (flags & (4 | 0x400000)) != 0
			if building.owner == force_id and building.military_status == 1 and not combat and not building.officers.is_empty():
				buildings.append(building.id + 50 if building is GameState.Facility else building.id)
	buildings.sort()
	var events: Array[Dictionary] = []
	for id: int in buildings:
		var building: RefCounted = candidate.cities[id] if id < 50 else candidate.facilities[id - 50]
		var people: Array[int] = []
		for person_id: int in building.officers:
			var person: GameState.Person = candidate.persons[person_id]
			if person.status in [0, 1, 2, 3] and not person.acted:
				people.append(person_id)
		if people.is_empty():
			break
		var needs_training: bool = not building.training_done and building.morale < 100 and building.soldiers > 0
		var reserve: bool = people.size() == building.officers.size() and not needs_training
		Priority.rank_officers(candidate, people, Priority.Skill.RESERVE if reserve else Priority.Skill.RAW_STRENGTH)
		if reserve:
			people.pop_front()
		if people.is_empty():
			break
		while not people.is_empty() and remaining > 0:
			needs_training = not building.training_done and building.morale < 100 and building.soldiers > 0
			if not needs_training:
				if hidden:
					people.clear()
				else:
					var person_id: int = people.pop_front()
					if building.building_type < 0 or building.building_type >= BuildingClasses.BUILDING_CLASSES.size() or BuildingClasses.BUILDING_CLASSES[building.building_type] > 6:
						remaining -= 1
						continue
					var mission := Exploration.start_at_site(candidate, id, person_id)
					if mission["error"] != OK:
						return mission
					events.append({"type": "exploration", "military": mission["unit"], "person": mission["person"], "city": mission["city"], "site": id})
				remaining -= 1
				continue
			var chosen: Array[int] = []
			while not people.is_empty() and chosen.size() < 5:
				chosen.append(people.pop_front())
			var plan := Training.execute(candidate, force_id, id, chosen)
			if plan["error"] != OK:
				return plan
			events.append({"type": "training", "military": id, "people": plan["people"], "gain": plan["gain"], "critical": plan["critical"]})
			remaining -= 1
		if remaining <= 0:
			break
	return {"error": OK, "events": events}


static func run_turn(state: GameState, force_id: int, player_domestic := false) -> Dictionary:
	var force: GameState.Force = state.forces.get(force_id)
	if force == null or (not player_domestic and (force_id == state.player_force or (force.relation_flags & 1) != 0)):
		return {"error": OK, "events": []}
	if not state.forces.has(force.parent_force) or not state.forces.has(state.forces[force.parent_force].parent_force):
		return {"error": ERR_UNAVAILABLE, "reason": "Training requires the force's parent relationship"}
	var buildings: Array[int] = []
	for group: Dictionary in [state.cities, state.facilities]:
		for building: RefCounted in group.values():
			if building.owner != force_id or building.training_done or building.military_status != 1 or building.soldiers <= 0 or building.morale >= 100 or building.officers.is_empty():
				continue
			var combat: bool = (building.military_flags & 0x400000) != 0 if (building.military_flags & 1) != 0 else (building.military_flags & (4 | 0x400000)) != 0
			if not combat:
				buildings.append(building.id + 50 if building is GameState.Facility else building.id)
	if buildings.is_empty():
		return {"error": OK, "events": []}
	Priority.rank_buildings(state, force_id, buildings, false)
	var multiplier := 2 if state.forces[force.parent_force].ai_efficiency_reduced else 3
	if state.difficulty == 0:
		multiplier -= 1
	var remaining := clampi((255 * multiplier + 1) / 3, 1, 255)
	var events: Array[Dictionary] = []
	for id in buildings:
		var result := _train_building(state, force_id, id)
		if result["error"] != OK:
			return {"error": result["error"], "events": events}
		if result["event"].is_empty():
			break
		events.append(result["event"])
		remaining -= 1
		if remaining <= 0:
			break
	return {"error": OK, "events": events}


static func _train_building(state: GameState, force_id: int, id: int) -> Dictionary:
	var available := Training.candidates(state, force_id, id)
	Priority.rank_officers(state, available, Priority.Skill.STRENGTH)
	var before_rng := state.rng.state
	var chosen: Array[int] = []
	for index in mini(available.size(), maxi(1, available.size() / 2)):
		var person: GameState.Person = state.persons[available[index]]
		if state.rng.randi_range(0, 99) < person.effective_strength:
			chosen.append(person.id)
			if chosen.size() == 5:
				break
	if chosen.is_empty():
		return {"error": OK, "event": {}}
	var plan := Training.execute(state, force_id, id, chosen)
	if plan["error"] != OK:
		state.rng.state = before_rng
		return plan
	return {"error": OK, "event": {"type": "training", "military": id, "people": plan["people"], "gain": plan["gain"], "critical": plan["critical"]}}
