class_name DomesticAI
extends RefCounted
## Shared selection and sampling for the source's domestic AI orders.

const Priority = preload("res://core/ai/domestic_priority.gd")
const Development = preload("res://core/rules/development.gd")
const Patrol = preload("res://core/rules/patrol.gd")
const Estimates = preload("res://core/sim/force_estimates.gd")
const PATROL := "patrol"


static func run_turn(state: GameState, force_id: int, kind: String, player_domestic := false) -> Dictionary:
	var force: GameState.Force = state.forces.get(force_id)
	var events: Array[Dictionary] = []
	if kind not in [PATROL, Development.COMMERCE, Development.AGRICULTURE]:
		return {"error": ERR_INVALID_PARAMETER, "events": events}
	if force == null or (not player_domestic and (force_id == state.player_force or (force.relation_flags & 1) != 0)):
		return {"error": OK, "events": events}
	var parent: GameState.Force = state.forces.get(force.parent_force)
	if parent == null or not state.forces.has(parent.parent_force):
		return {"error": ERR_UNAVAILABLE, "events": events, "reason": "Domestic orders require the force's parent relationship"}
	if not state.forces[parent.parent_force].ai_orders_enabled:
		return {"error": OK, "events": events}
	var minimum_funds := wage_reserve(state, force_id) + 250
	if force.funds < minimum_funds:
		return {"error": OK, "events": events}
	var multiplier := 2 if parent.ai_efficiency_reduced else 3
	if state.difficulty == 0:
		multiplier -= 1
	var remaining := clampi((255 * multiplier + 1) / 3, 1, 255)
	var cities: Array[GameState.City] = []
	for city: GameState.City in state.cities.values():
		if city.owner == force_id and _city_eligible(city, kind):
			cities.append(city)
	cities.sort_custom(func(a: GameState.City, b: GameState.City) -> bool:
		var left := _city_priority(a, kind)
		var right := _city_priority(b, kind)
		return left > right or (left == right and a.id < b.id))
	for city in cities:
		var available := _candidates(state, force_id, city.id, kind)
		var eligible_count := 0
		var people: Array[int] = []
		for id: int in available:
			var person: GameState.Person = state.persons[id]
			if person.status not in [0, 1, 2, 3]:
				continue
			eligible_count += 1
			if _ability(person, kind) >= 35:
				people.append(id)
		Priority.rank_officers(state, people, Priority.Skill.INTELLIGENCE if kind == PATROL else Priority.Skill.POLITICS)
		var chosen: Array[int] = []
		var attempts := mini(people.size(), maxi(1, eligible_count / 2))
		for index in attempts:
			var person: GameState.Person = state.persons[people[index]]
			if state.rng.randi_range(0, 99) < _ability(person, kind):
				chosen.append(person.id)
				if chosen.size() == 5:
					break
		if chosen.is_empty():
			break
		var plan := Patrol.prepare(state, force_id, city.id, chosen) if kind == PATROL else Development.prepare(state, force_id, city.id, kind, chosen)
		if plan["error"] != OK:
			return {"error": plan["error"], "events": events}
		var result := Patrol.commit(state, plan) if kind == PATROL else Development.commit(state, plan)
		if result != OK:
			return {"error": result, "events": events}
		events.append(plan)
		remaining -= 1
		if remaining <= 0 or force.funds < minimum_funds:
			break
	return {"error": OK, "events": events}


static func _candidates(state: GameState, force_id: int, city_id: int, kind: String) -> Array[int]:
	return Patrol.candidates(state, force_id, city_id) if kind == PATROL else Development.candidates(state, force_id, city_id, kind)


static func _city_eligible(city: GameState.City, kind: String) -> bool:
	var flags := city.military_flags
	var combat := (flags & 0x400000) != 0 if (flags & 1) != 0 else (flags & (4 | 0x400000)) != 0
	if city.military_status != 1 or combat or city.officers.is_empty():
		return false
	if kind == PATROL:
		return not city.patrol_done and city.order < city.max_order
	if kind == Development.COMMERCE:
		return not city.commerce_done and city.commerce < city.commerce_max
	return not city.agriculture_done and city.agriculture < city.agriculture_max


static func _city_priority(city: GameState.City, kind: String) -> int:
	var value: int = city.order if kind == PATROL else (city.commerce if kind == Development.COMMERCE else city.agriculture)
	return (city.population + city.military_population) * 1000 + maxi(1000 - value, 0)


static func _ability(person: GameState.Person, kind: String) -> int:
	return person.effective_intelligence if kind == PATROL else person.effective_politics


static func wage_reserve(state: GameState, force_id: int) -> int:
	return Estimates.wages(state, force_id)
