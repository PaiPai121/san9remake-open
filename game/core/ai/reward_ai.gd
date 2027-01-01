extends RefCounted
## Reward officers from the treasury after preserving the force's cash reserve.

const Reward = preload("res://core/rules/officer_reward.gd")
const RESERVE := 2000


static func run_turn(state: GameState, force_id: int) -> Dictionary:
	var force: GameState.Force = state.forces[force_id]
	var count := mini((force.funds - RESERVE) / Reward.COST, 20)
	var events: Array[Dictionary] = []
	if count <= 0:
		return {"error": OK, "events": events}
	var officers: Array[GameState.Person] = []
	for person: GameState.Person in state.persons.values():
		if person.status not in [1, 2, 3] or person.rewarded:
			continue
		var owner: GameState.Force = state.forces.get(state.person_force(person.id))
		if owner != null and owner.ruler == force.ruler and person.force_affinity[owner.parent_force] < 100:
			officers.append(person)
	officers.sort_custom(func(a: GameState.Person, b: GameState.Person) -> bool:
		var score_a := _priority(state, a)
		var score_b := _priority(state, b)
		return score_a > score_b or (score_a == score_b and a.id < b.id))
	for person: GameState.Person in officers.slice(0, count):
		events.append(Reward.apply(state, force_id, person))
	return {"error": OK, "events": events}


static func _priority(state: GameState, person: GameState.Person) -> int:
	var affinity := Reward.loyalty(state, person)
	return affinity * 255 + Reward.gain(affinity, person.honor)
