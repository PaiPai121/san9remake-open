extends RefCounted
## Cash rewards are available once per command period to officers below full loyalty.

const COST := 100


static func candidates(state: GameState, force_id: int) -> Array[int]:
	var people: Array[int] = []
	var force: GameState.Force = state.forces.get(force_id)
	if force == null or force.funds < COST:
		return people
	for person: GameState.Person in state.persons.values():
		if person.status not in [1, 2, 3] or person.rewarded:
			continue
		var owner: GameState.Force = state.forces.get(state.person_force(person.id))
		if owner == null or owner.ruler != force.ruler or person.force_affinity[owner.parent_force] >= 100:
			continue
		var army: GameState.Army = state.armies.get(person.location)
		if army != null and ((army.military_flags & 2) != 0 or army.order_type in range(38, 53)):
			continue
		people.append(person.id)
	return people


static func gain(affinity: int, honor: int) -> int:
	return mini((20 - honor) / 2, clampi(100 - affinity, 0, 10))


static func loyalty(state: GameState, person: GameState.Person) -> int:
	return person.force_affinity[state.forces[state.person_force(person.id)].parent_force]


static func prepare(state: GameState, force_id: int, people: Array[int]) -> Dictionary:
	var force: GameState.Force = state.forces.get(force_id)
	var available := candidates(state, force_id)
	if force == null or people.is_empty() or force.funds < people.size() * COST:
		return {"error": ERR_UNAVAILABLE}
	var loyalty_before := {}
	for id: int in people:
		if not available.has(id) or loyalty_before.has(id):
			return {"error": ERR_INVALID_PARAMETER}
		var person: GameState.Person = state.persons[id]
		loyalty_before[id] = loyalty(state, person)
	return {"error": OK, "kind": "reward", "force": force_id, "people": people.duplicate(), "loyalty": loyalty_before, "funds": force.funds}


static func commit(state: GameState, plan: Dictionary) -> Error:
	var current := prepare(state, plan["force"], plan["people"])
	if current != plan:
		return ERR_BUSY
	for id: int in plan["people"]:
		apply(state, plan["force"], state.persons[id])
	return OK


static func apply(state: GameState, force_id: int, person: GameState.Person) -> Dictionary:
	var parent: int = state.forces[state.person_force(person.id)].parent_force
	var increase := gain(person.force_affinity[parent], person.honor)
	person.force_affinity[parent] += increase
	person.rewarded = true
	state.forces[force_id].funds -= COST
	return {"type": "officer_reward", "person": person.id, "gain": increase, "cost": COST}
