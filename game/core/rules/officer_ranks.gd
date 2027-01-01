extends RefCounted
## A force may assign each available rank to one of its garrison officers.

const Definitions = preload("res://core/data/army_definitions.gd")
const Commander = preload("res://core/rules/city_commander.gd")


static func candidates(state: GameState, force_id: int) -> Array[int]:
	var force: GameState.Force = state.forces[force_id]
	var people: Array[int] = []
	for person: GameState.Person in state.persons.values():
		if person.status not in [1, 2, 3] or state.building(person.location) == null:
			continue
		var owner: GameState.Force = state.forces.get(state.person_force(person.id))
		if owner != null and owner.ruler == force.ruler:
			people.append(person.id)
	people.sort()
	return people


static func available(state: GameState, force_id: int, people: Array[int]) -> Array[int]:
	var force: GameState.Force = state.forces[force_id]
	var definitions := Definitions.new(state.scenario_id)
	var ranks: Array[int] = []
	for id in range(definitions.rank_titles.size() - 1):
		if int(definitions.rank_titles[id]) >= maxi(0, force.rank):
			ranks.append(id)
	for officer: GameState.Person in state.persons.values():
		if officer.rank < 0 or officer.id in people:
			continue
		var owner: GameState.Force = state.forces.get(state.person_force(officer.id))
		if owner != null and owner.ruler == force.ruler:
			ranks.erase(officer.rank)
	return ranks


static func wage_change(state: GameState, before: int, after: int) -> int:
	return (int(state.rank_wages[after]) / 2 if after >= 0 else 0) - (int(state.rank_wages[before]) / 2 if before >= 0 else 0)


static func apply(state: GameState, definitions: RefCounted, force_id: int, person: GameState.Person, rank: int) -> void:
	var change := wage_change(state, person.rank, rank)
	person.force_affinity[force_id] = clampi(int(person.force_affinity[force_id]) + change, 0, 255)
	definitions.set_rank(person, rank)


static func propose(state: GameState, roster: Dictionary, ranks: Array[int], promote: bool) -> void:
	var definitions := Definitions.new(state.scenario_id)
	var vacancies := ranks.filter(func(rank: int) -> bool: return rank not in roster.values())
	var people := roster.keys().filter(func(id: int) -> bool: return (int(roster[id]) >= 0) == promote)
	if promote:
		people.sort_custom(func(a: int, b: int) -> bool: return int(roster[a]) < int(roster[b]))
		for id: int in people:
			var old: int = roster[id]
			var military: bool = int(definitions.rank_limits[old]) > 10000
			for rank: int in vacancies:
				if rank < old and (int(definitions.rank_limits[rank]) > 10000) == military:
					roster[id] = rank
					vacancies.erase(rank)
					vacancies.append(old)
					vacancies.sort()
					break
		return
	if state.forces[state.player_force].rank == 0:
		people.sort_custom(func(a: int, b: int) -> bool:
			var first := _total_ability(state.persons[a])
			var second := _total_ability(state.persons[b])
			return first > second if first != second else _vacancy_priority(state.persons[a], true) > _vacancy_priority(state.persons[b], true))
		for rank: int in vacancies:
			if rank < 4 and not people.is_empty():
				roster[people.pop_front()] = rank
	for military: bool in [true, false]:
		people.sort_custom(func(a: int, b: int) -> bool:
			return _vacancy_priority(state.persons[a], military) > _vacancy_priority(state.persons[b], military))
		for rank: int in vacancies:
			if people.is_empty():
				return
			if rank < 4 or (int(definitions.rank_limits[rank]) > 10000) != military:
				continue
			roster[people.pop_front()] = rank


static func _vacancy_priority(person: GameState.Person, military: bool) -> int:
	return person.effective_intelligence + person.effective_politics + (1024 * person.effective_leadership if military else 0)


static func _total_ability(person: GameState.Person) -> int:
	return person.effective_leadership + person.effective_strength + person.effective_intelligence + person.effective_politics


static func commit(state: GameState, plan: Dictionary) -> Error:
	if not state.is_command_phase() or plan["force"] != state.player_force:
		return ERR_UNAVAILABLE
	var force_id: int = plan["force"]
	var changes: Dictionary = plan["ranks"]
	var people := candidates(state, force_id)
	if changes.keys().any(func(id: int) -> bool: return id not in people):
		return ERR_UNAVAILABLE
	var ranks := available(state, force_id, people)
	for id: int in people:
		var rank: int = changes.get(id, state.persons[id].rank)
		if rank >= 0 and (not ranks.has(rank)):
			return ERR_INVALID_DATA
		ranks.erase(rank)
	var definitions := Definitions.new(state.scenario_id)
	var sites := {}
	for id: int in changes:
		var person: GameState.Person = state.persons[id]
		apply(state, definitions, force_id, person, changes[id])
		sites[person.location] = true
	for id: int in sites:
		Commander.select(state, state.building(id))
	return OK
