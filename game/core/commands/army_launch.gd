extends RefCounted
## Military allocation after the player or AI has chosen its officers and
## formation. Presentation and the subsequent military order are separate.

const Definitions = preload("res://core/data/army_definitions.gd")
const SortieMemory = preload("res://core/commands/sortie_memory.gd")
const BuildingTypes = preload("res://core/sim/path_costs.gd")

## Qualification for the player's own city menu. Officer order follows the
## city roster; the actual formation and soldier selection are separate.
static func eligibility(state: GameState, force_id: int, city_id: int) -> Dictionary:
	var city := state.building(city_id)
	if city == null or not state.forces.has(force_id) or force_id != state.player_force or city.owner != force_id:
		return {"error": ERR_INVALID_PARAMETER}
	if city.military_status == 0 or city.under_construction or not BuildingTypes.is_garrison_type(city.building_type):
		return {"error": OK, "available": false, "reason_id": -1, "people": []}
	if city.military_status == 6:
		return {"error": OK, "available": false, "reason_id": 0x176f, "people": []}
	var people: Array[int] = []
	for person_id: int in city.officers:
		if not state.persons[person_id].acted:
			people.append(person_id)
	if people.is_empty():
		return {"error": OK, "available": false, "reason_id": 0x1752, "people": people}
	if city.soldiers <= 0:
		return {"error": OK, "available": false, "reason_id": 0x16ff, "people": people}
	return {"error": OK, "available": true, "reason_id": 0x1788, "people": people}


static func launch(state: GameState, city_id: int, selected: Array[int], requested: int, formation: int, flag_one: bool, flag_two: bool, ship: int = -1, assignments: Array = []) -> Dictionary:
	var city := state.building(city_id)
	if city == null or not state.forces.has(city.owner) or city.military_status == 0 or city.under_construction or (city.military_flags & 1) == 0 or not BuildingTypes.is_garrison_type(city.building_type):
		return {"error": ERR_INVALID_PARAMETER}
	if selected.is_empty() or requested <= 0 or requested > city.soldiers or formation < -1 or formation >= 28 or ship < -1 or ship >= 28:
		return {"error": ERR_INVALID_PARAMETER}
	var seen := {}
	for person_id: int in selected:
		if seen.has(person_id) or not city.officers.has(person_id) or not state.persons.has(person_id):
			return {"error": ERR_INVALID_PARAMETER}
		if state.persons[person_id].status not in [0, 1, 2, 3]:
			return {"error": ERR_INVALID_PARAMETER}
		seen[person_id] = true
	if not assignments.is_empty():
		if assignments.size() != selected.size():
			return {"error": ERR_INVALID_PARAMETER}
		for assignment: Dictionary in assignments:
			if int(assignment["position"]) < 0 or int(assignment["position"]) > 31 or int(assignment["tactic"]) < -1 or int(assignment["tactic"]) >= 41:
				return {"error": ERR_INVALID_PARAMETER}
	var id := -1
	for candidate in range(250, 1100):
		if not state.armies.has(candidate):
			id = candidate
			break
	if id < 0:
		return {"error": ERR_UNAVAILABLE}
	# A ruler or governor takes the head when attached. A ruler can displace a
	# governor; otherwise an existing ruler/governor keeps the head.
	var ordered: Array[int] = []
	var demoted: Array[int] = []
	for person_id: int in selected:
		var person: GameState.Person = state.persons[person_id]
		if person.status in [0, 1]:
			if ordered.is_empty() or state.persons[ordered[0]].status not in [0, 1]:
				ordered.push_front(person_id)
			elif person.status == 0 and state.persons[ordered[0]].status == 1:
				demoted.append(ordered[0])
				ordered.push_front(person_id)
			else:
				if person.status == 1:
					demoted.append(person_id)
				ordered.append(person_id)
		else:
			ordered.append(person_id)
	var force: GameState.Force = state.forces[city.owner]
	if not state.forces.has(force.parent_force):
		return {"error": ERR_UNAVAILABLE}
	var definitions := Definitions.new(state.scenario_id)
	var commander: GameState.Person = state.persons[ordered[0]]
	var limit: int = definitions.soldier_limit(commander, state.forces[force.parent_force])
	var army := GameState.Army.new()
	army.id = id
	army.owner = city.owner
	army.source_city = city_id
	army.position = city.cell * 5 + Vector2i(2, 2)
	army.formation = formation
	army.ship = ship
	army.soldiers = mini(60000, mini(requested, limit))
	army.secondary_soldiers = 0
	army.morale = city.morale if army.soldiers > 0 else 0
	army.military_status = 1
	army.military_flags = (0x100000 if flag_one else 0) | (0x200000 if flag_two else 0)
	army.officers = ordered
	for index in assignments.size():
		state.persons[selected[index]].formation_position = int(assignments[index]["position"])
		state.persons[selected[index]].default_tactic = int(assignments[index]["tactic"])
	for person_id: int in selected:
		city.officers.erase(person_id)
		state.persons[person_id].location = id
	for person_id: int in demoted:
		state.persons[person_id].status = 3
	if city.commander in selected:
		city.commander = -1
	city.soldiers -= requested
	state.armies[id] = army
	SortieMemory.record(state, army)
	return {"error": OK, "army": id}
