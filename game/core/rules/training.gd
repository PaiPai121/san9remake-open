extends RefCounted
## Training a garrison raises morale and the participating officers' skills.

const Patrol = preload("res://core/rules/patrol.gd")
const Proficiency = preload("res://core/rules/proficiency.gd")


static func candidates(state: GameState, force_id: int, military_id: int) -> Array[int]:
	var result: Array[int] = []
	var building := _building(state, military_id)
	if building == null or building.owner != force_id or building.training_done or building.military_status != 1 or building.soldiers <= 0 or building.morale >= 100:
		return result
	var combat: bool = (building.military_flags & 0x400000) != 0 if (building.military_flags & 1) != 0 else (building.military_flags & (4 | 0x400000)) != 0
	if combat:
		return result
	for id: int in building.officers:
		var person: GameState.Person = state.persons[id]
		if person.status in [0, 1, 2, 3] and not person.acted:
			result.append(id)
	return result


static func prepare(state: GameState, force_id: int, military_id: int, selected: Array[int]) -> Dictionary:
	var plan := _calculate(state, force_id, military_id, selected)
	if plan["error"] == OK:
		plan["before"] = state.to_snapshot()
	return plan


## AI orders run synchronously on the batch's private state.
static func execute(state: GameState, force_id: int, military_id: int, selected: Array[int]) -> Dictionary:
	var plan := _calculate(state, force_id, military_id, selected)
	if plan["error"] == OK:
		_apply(state, plan)
	return plan


static func _calculate(state: GameState, force_id: int, military_id: int, selected: Array[int]) -> Dictionary:
	var eligible := candidates(state, force_id, military_id)
	if selected.is_empty() or selected.size() > 5:
		return {"error": ERR_INVALID_PARAMETER}
	var unique := {}
	for id: int in selected:
		if id not in eligible or unique.has(id):
			return {"error": ERR_INVALID_PARAMETER}
		unique[id] = true
	var force: GameState.Force = state.forces.get(force_id)
	if force == null or not state.forces.has(force.parent_force):
		return {"error": ERR_UNAVAILABLE}
	var parent: GameState.Force = state.forces[force.parent_force]
	if not state.forces.has(parent.parent_force):
		return {"error": ERR_UNAVAILABLE}
	var property: GameState.Force = state.forces[parent.parent_force]
	var ruler: GameState.Person = state.persons.get(property.ruler)
	if ruler == null:
		return {"error": ERR_UNAVAILABLE}
	var building := _building(state, military_id)
	var people := selected.duplicate()
	people.sort_custom(func(a: int, b: int) -> bool:
		var first: GameState.Person = state.persons[a]
		var second: GameState.Person = state.persons[b]
		var first_key := 200000 if first.status == 0 else first.effective_strength * 1000 + first.id
		var second_key := 200000 if second.status == 0 else second.effective_strength * 1000 + second.id
		return first_key > second_key)
	var strength := 0
	for id: int in people:
		var value: int = state.persons[id].effective_strength
		strength += maxi(1, (mini(value, 60) / 3) * 2) + maxi(0, mini(value, 80) - 60) + maxi(0, value * 2 - 160)
	var maximum := 40 + int(floor(sqrt(float(property.reputation)) + 0.5))
	var scaled: int = (maximum - building.morale + 100) * (11 - people.size()) * 10 / 100
	scaled = scaled * strength / int(floor(sqrt(float(building.soldiers + 10000)) + 0.5)) / 10
	var gain: int = mini(100 - building.morale, scaled + people.size())
	var rng := RandomNumberGenerator.new()
	rng.state = state.rng.state
	var special: Array[int] = []
	var critical := false
	var critical_person := -1
	if building.morale + gain < 100:
		var outcome := Patrol.critical_outcome(state, people, ruler, state.training_special_pairs, rng)
		special.assign(outcome["special_pair"])
		critical = outcome["critical"]
		critical_person = outcome["critical_person"]
		if critical:
			gain += mini(100 - building.morale - gain, gain)
	return {"error": OK, "force": force_id, "military": military_id,
		"people": people, "gain": gain, "critical": critical, "special_pair": special,
		"critical_person": critical_person, "rng_after": rng.state}


static func commit(state: GameState, plan: Dictionary) -> Error:
	if plan.get("error") != OK:
		return ERR_INVALID_PARAMETER
	if state.to_snapshot() != plan["before"]:
		return ERR_BUSY
	_apply(state, plan)
	return OK


static func _apply(state: GameState, plan: Dictionary) -> void:
	var building := _building(state, int(plan["military"]))
	building.morale = mini(100, building.morale + int(plan["gain"]))
	building.training_done = true
	for id: int in plan["people"]:
		var person: GameState.Person = state.persons[id]
		person.acted = true
		for group in 5:
			Proficiency.award(state, person, group, 1)
	state.rng.state = int(plan["rng_after"])


static func _building(state: GameState, id: int) -> RefCounted:
	return state.cities.get(id) if id >= 0 and id < 50 else (state.facilities.get(id - 50) if id >= 50 and id < 250 else null)
