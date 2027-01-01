extends RefCounted
## The military advisor is a force-wide office with a shared judgment rule.


static func candidates(state: GameState, force: GameState.Force) -> Array[int]:
	var ids: Array[int] = []
	for person: GameState.Person in state.persons.values():
		if person.status == 3 and person.effective_intelligence in range(70, 116) and belongs_to(state, person, force):
			ids.append(person.id)
	ids.sort_custom(func(a: int, b: int) -> bool:
		return state.persons[a].effective_intelligence > state.persons[b].effective_intelligence)
	return ids


static func current(state: GameState, force: GameState.Force) -> GameState.Person:
	for person: GameState.Person in state.persons.values():
		if person.status == 2 and belongs_to(state, person, force):
			return person
	return null


static func confidence(state: GameState, advisor: GameState.Person) -> int:
	var intelligence := advisor.effective_intelligence
	if not state.companion_advisor_judgment:
		return 60 + maxi(0, intelligence - 70) + maxi(0, intelligence - 90)
	var district: GameState.Force = state.forces[state.person_force(advisor.id)]
	var realm: GameState.Force = state.forces[district.parent_force]
	if (realm.relation_flags & 1) == 0:
		intelligence += 9
	if intelligence <= 80:
		return maxi(0, intelligence - 10)
	if intelligence <= 90:
		return intelligence * 2 - 90
	if intelligence <= 95:
		return intelligence
	return 95 + (intelligence - 95) / 3


static func belongs_to(state: GameState, person: GameState.Person, force: GameState.Force) -> bool:
	var owner: GameState.Force = state.forces.get(state.person_force(person.id))
	return owner != null and owner.ruler == force.ruler


static func apply(force: GameState.Force, next: GameState.Person, previous: GameState.Person, penalty: int) -> void:
	if previous != null:
		previous.force_affinity[force.id] = maxi(0, int(previous.force_affinity[force.id]) - penalty)
		previous.status = 3
	next.status = 2


static func loyalty_penalty(next: GameState.Person, previous: GameState.Person, rng: RandomNumberGenerator) -> int:
	return rng.randi_range(0, 2) if previous != null and next.effective_intelligence <= previous.effective_intelligence else 0


static func commit(state: GameState, plan: Dictionary, penalty: int) -> Error:
	var force: GameState.Force = state.forces[plan["force"]]
	var previous := current(state, force)
	if not state.is_command_phase() or plan["person"] not in candidates(state, force):
		return ERR_UNAVAILABLE
	var next: GameState.Person = state.persons[plan["person"]]
	apply(force, next, previous, penalty)
	return OK
