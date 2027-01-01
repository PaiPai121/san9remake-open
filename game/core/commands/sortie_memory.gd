extends RefCounted
## The Companion remembers each officer's most recent four- or five-person unit.

const Definitions = preload("res://core/data/army_definitions.gd")


static func record(state: GameState, army: GameState.Army) -> void:
	if not state.companion_sortie_memory or army.owner != state.player_force or army.officers.size() not in [4, 5]:
		return
	var leader: int = army.officers[0]
	var positions: Array = Definitions.new(state.scenario_id).formation_positions[army.formation] if army.formation >= 0 else []
	var ordered: Array[int] = []
	for slot: int in positions:
		for officer: int in army.officers:
			if state.persons[officer].formation_position == slot and not ordered.has(officer):
				ordered.append(officer)
	var leave_first: bool = not positions.is_empty() and not army.officers.any(func(id: int) -> bool: return state.persons[id].formation_position == positions[0])
	var band := army.soldiers / 5000 * 5000 if army.soldiers in range(10000, 45000) else 0
	for officer: int in army.officers:
		if not ordered.has(officer):
			ordered.append(officer)
	for index in ordered.size():
		state.sortie_memory[str(ordered[index])] = {"leader": leader, "order": index, "formation": army.formation,
			"ship": army.ship, "soldiers": band, "leave_first": leave_first}


static func leaders(state: GameState, available: Array[int]) -> Array[int]:
	var result: Array[int] = []
	for id: int in available:
		if state.sortie_memory.get(str(id), {}).get("leader", -1) == id:
			result.append(id)
	result.sort_custom(func(a: int, b: int) -> bool:
		var first: int = state.persons[a].leadership
		var second: int = state.persons[b].leadership
		return first > second if first != second else a < b)
	return result


static func members(state: GameState, available: Array[int], leader: int) -> Array[int]:
	var result: Array[int] = available.filter(func(id: int) -> bool: return state.sortie_memory.get(str(id), {}).get("leader", -1) == leader)
	result.sort_custom(func(a: int, b: int) -> bool:
		var first: int = state.sortie_memory[str(a)]["order"]
		var second: int = state.sortie_memory[str(b)]["order"]
		return first < second if first != second else a < b)
	if result.size() > 5:
		if result.find(leader) >= 5:
			result[4] = leader
		result.resize(5)
	return result


static func saved_records(state: GameState) -> Dictionary:
	var cohorts := {}
	for key: String in state.sortie_memory:
		var officer: GameState.Person = state.persons.get(int(key))
		if not _available_officer(state, officer) or officer.location >= 250:
			continue
		var cohort := Vector2i(officer.location, int(state.sortie_memory[key]["leader"]))
		cohorts[cohort] = int(cohorts.get(cohort, 0)) + 1
	var kept := {}
	for key: String in state.sortie_memory:
		var officer: GameState.Person = state.persons.get(int(key))
		var row: Dictionary = state.sortie_memory[key]
		if _available_officer(state, officer) and (officer.location >= 250 or int(cohorts.get(Vector2i(officer.location, int(row["leader"])), 0)) >= 3):
			kept[key] = row.duplicate()
	return kept


static func _available_officer(state: GameState, officer: GameState.Person) -> bool:
	return officer != null and officer.status in [0, 1, 2, 3] and state.person_force(officer.id) == state.player_force
