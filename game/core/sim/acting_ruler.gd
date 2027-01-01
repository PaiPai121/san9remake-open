extends RefCounted
## A captured ruler retains allegiance while an officer is appointed to lead.

const Feedback = preload("res://core/rules/battle_feedback.gd")


static func appoint(state: GameState, force: GameState.Force, former: int, genuine_ruler: bool, square: Vector2i) -> Dictionary:
	var selected := _deputy(state, force)
	if selected == null:
		if state.persons[former].status == 4:
			return {"error": OK, "events": []}
		return {"error": ERR_UNAVAILABLE, "reason": "The court has no represented officer to lead it", "force": force.id}
	if genuine_ruler:
		force.captive_ruler = former
	for person: GameState.Person in state.persons.values():
		if person.status == 1 and person != selected and state.person_force(person.id) == force.id:
			person.status = 3
	selected.status = 1
	force.ruler = selected.id
	var events: Array[Dictionary] = []
	if force.id == state.player_force:
		events.append(Feedback.acting_ruler(state, force, selected, square))
	return {"error": OK, "events": events}


static func _deputy(state: GameState, force: GameState.Force) -> GameState.Person:
	var selected: GameState.Person
	var priority := -1
	for person: GameState.Person in state.persons.values():
		if person.status not in [0, 1, 2, 3] or state.person_force(person.id) != force.id:
			continue
		var site: RefCounted = state.armies.get(person.location) if person.location >= 250 else state.building(person.location)
		var post := 4 if person.status == 0 else (1 if person.status == 1 else 0)
		var score: int = (post << 24) + (site.soldiers / 1000 << 16) + ((77 - person.rank if person.rank >= 0 else 0) << 8) + person.effective_leadership
		if score > priority:
			priority = score
			selected = person
	return selected


static func release_status(state: GameState, officer: GameState.Person) -> void:
	var force: GameState.Force = state.forces.get(officer.prisoner_force)
	officer.status = 3
	if force != null and force.captive_ruler == officer.id:
		var acting: GameState.Person = state.persons[force.ruler]
		if acting.status == 1:
			acting.status = 3
		force.ruler = officer.id
		force.captive_ruler = -1
		officer.status = 0
	elif force != null and force.ruler == officer.id:
		officer.status = 0 if force.parent_force == force.id and force.captive_ruler < 0 else 1
	officer.prisoner_force = -1
