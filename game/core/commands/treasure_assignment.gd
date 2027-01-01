extends RefCounted
## Transfer a treasure between the court and an eligible officer or prisoner.

const Treasures = preload("res://core/rules/treasures.gd")


static func apply(state: GameState, plan: Dictionary) -> Dictionary:
	if not state.is_command_phase() or plan["force"] != state.player_force:
		return {"error": ERR_UNAVAILABLE}
	var force: GameState.Force = state.forces[plan["force"]]
	var item: GameState.Treasure = state.treasures[plan["item"]]
	if plan["confiscate"]:
		return confiscate(state, force, item)
	return award(state, force, item, state.persons[plan["person"]])


static func recipients(state: GameState, force: GameState.Force) -> Array[int]:
	var result: Array[int] = []
	for person: GameState.Person in state.persons.values():
		if person.status in [1, 2, 3] and _available_to_court(state, force, person):
			result.append(person.id)
	result.sort()
	return result


static func reclaimable(state: GameState, force: GameState.Force) -> Array[GameState.Treasure]:
	var result: Array[GameState.Treasure] = []
	for item: GameState.Treasure in state.treasures.values():
		var person: GameState.Person = state.persons.get(item.owner)
		if person != null and person.status in [1, 2, 3, 4] and _available_to_court(state, force, person):
			result.append(item)
	result.sort_custom(func(a: GameState.Treasure, b: GameState.Treasure) -> bool:
		return a.owner < b.owner if a.owner != b.owner else a.id < b.id)
	return result


static func award(state: GameState, force: GameState.Force, item: GameState.Treasure, recipient: GameState.Person, require_stationary := true) -> Dictionary:
	if item.owner != force.ruler or recipient.status not in [1, 2, 3] or not _available_to_court(state, force, recipient, require_stationary):
		return {"error": ERR_INVALID_PARAMETER}
	return _transfer(state, force, item, recipient, recipient.id, item.value)


static func confiscate(state: GameState, force: GameState.Force, item: GameState.Treasure, require_stationary := true) -> Dictionary:
	var person: GameState.Person = state.persons.get(item.owner)
	if person == null or person.status not in [1, 2, 3, 4] or not _available_to_court(state, force, person, require_stationary):
		return {"error": ERR_INVALID_PARAMETER}
	var change := item.value * 3 / 2
	return _transfer(state, force, item, person, force.ruler, -change)


static func _available_to_court(state: GameState, force: GameState.Force, person: GameState.Person, require_stationary := true) -> bool:
	var site: RefCounted = state.armies.get(person.location) if person.location >= 250 else state.building(person.location)
	if site == null or site.military_status == 0:
		return false
	if require_stationary and (site.military_status in [4, 7] or (site.military_flags & 2) != 0 or site.order_type in range(38, 53)):
		return false
	var owner: GameState.Force = state.forces.get(site.owner)
	return owner != null and state.forces[owner.parent_force].ruler == force.ruler


static func _transfer(state: GameState, force: GameState.Force, item: GameState.Treasure, subject: GameState.Person, owner: int, affinity_change: int) -> Dictionary:
	var affinity_force: int = force.parent_force if subject.status == 4 else state.forces[state.person_force(subject.id)].parent_force
	var previous := int(subject.force_affinity[affinity_force])
	var current := clampi(previous + affinity_change, 0, 255)
	Treasures.give(state, item, owner)
	subject.force_affinity[affinity_force] = current
	if item.id == Treasures.SEAL:
		force.reputation = ReputationRules.calculate(state, force.id)
	return {"error": OK, "person": subject.id, "loyalty_before": previous, "loyalty_after": current}
