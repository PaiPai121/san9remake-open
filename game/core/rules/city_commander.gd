extends RefCounted
## Selects a garrison's remaining commander after its roster changes.

const Definitions = preload("res://core/data/army_definitions.gd")


static func select(state: GameState, city: RefCounted) -> void:
	var candidate := best_officer(state, city.officers)
	if candidate >= 0:
		make_commander(state, city, candidate)


static func best_officer(state: GameState, officers: Array) -> int:
	var candidate := -1
	var best := -1
	var special := false
	var definitions := Definitions.new(state.scenario_id)
	for person_id: int in officers:
		var person: GameState.Person = state.persons[person_id]
		if person.status in [0, 1]:
			special = true
			candidate = person_id
		elif not special:
			var priority: int = definitions.commander_priority(person)
			if candidate < 0 or priority > best:
				candidate = person_id
				best = priority
	return candidate


static func make_commander(state: GameState, city: RefCounted, person_id: int) -> bool:
	if city.commander != -1 and city.commander != person_id:
		var previous: GameState.Person = state.persons[city.commander]
		var incoming: GameState.Person = state.persons[person_id]
		if previous.status == 0 or (previous.status == 1 and incoming.status != 0):
			return false
		if previous.status == 1:
			previous.status = 3
	city.officers.erase(person_id)
	city.officers.push_front(person_id)
	city.commander = person_id
	return true
