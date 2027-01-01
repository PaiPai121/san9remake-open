extends RefCounted
## Assign a politics-qualified officer to search for people and eligible treasures.

const Exploration = preload("res://core/commands/exploration.gd")
const Travel = preload("res://core/commands/personnel_return.gd")


static func run_turn(state: GameState, terrain: RefCounted, force_id: int) -> Dictionary:
	var events: Array[Dictionary] = []
	# Everyone in a city has the same reach. Keep the first officer on ties.
	var candidates: Dictionary[GameState.City, GameState.Person] = {}
	for city: GameState.City in state.cities.values():
		if city.owner != force_id or city.military_status != 1 or (city.military_flags & 0x400000) != 0:
			continue
		var leader: GameState.Person
		for person_id: int in city.officers:
			var person: GameState.Person = state.persons[person_id]
			if not person.acted and person.effective_politics >= 45 and (leader == null or person.effective_politics > leader.effective_politics):
				leader = person
		if leader != null:
			candidates[city] = leader
	if candidates.is_empty():
		return {"error": OK, "events": events}

	var targets: Dictionary[int, bool] = {}
	for person: GameState.Person in state.persons.values():
		if person.status == 6:
			targets[person.location] = true
	if state.companion_ai_treasure_search:
		for item: GameState.Treasure in state.treasures.values():
			if item.owner == -1 and item.site >= 0:
				targets[item.site] = true
	targets.sort()
	for id: int in targets:
		if not Exploration.can_search_site(state, force_id, id):
			continue
		var best: GameState.Person
		var destination := Exploration.destination_point(state, terrain, id)
		for city: GameState.City in candidates:
			var leader := candidates[city]
			if best != null and leader.effective_politics <= best.effective_politics:
				continue
			if Travel.days_between(city.cell * 5 + Vector2i(2, 2), destination) <= 255:
				best = leader
		if best == null:
			continue
		var order := Exploration.start_at_site(state, best.location, best.id, id, terrain)
		if order["error"] != OK:
			return order
		events.append({"type": "exploration", "military": order["unit"], "person": best.id, "city": order["city"], "site": id})
		break
	return {"error": OK, "events": events}
