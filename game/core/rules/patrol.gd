class_name PatrolRules
extends RefCounted
## Qualification and numerical result for the original city's patrol command.

const Reputation = preload("res://core/rules/reputation.gd")


static func candidates(state: GameState, force_id: int, city_id: int) -> Array[int]:
	var result: Array[int] = []
	var city: GameState.City = state.cities.get(city_id)
	var force: GameState.Force = state.forces.get(force_id)
	if city == null or force == null or city.owner != force_id or city.patrol_done or city.order >= city.max_order or force.funds < 50:
		return result
	var flags := city.military_flags
	var in_combat := (flags & 0x400000) != 0 if (flags & 1) != 0 else (flags & (4 | 0x400000)) != 0
	if city.military_status == 6 or in_combat:
		return result
	for person_id: int in city.officers:
		var person: GameState.Person = state.persons.get(person_id)
		if person != null and not person.acted:
			result.append(person_id)
	return result


static func base_gain(order: int, intelligence_sum: int, count: int, order_limit := 1000) -> int:
	var remaining := order_limit - order
	var root := int(floor(sqrt(float(remaining * 4)) + 0.5))
	var gain := root * (21 - count) * 5 / 100
	gain = gain * intelligence_sum / 1000
	gain = gain * 9 / 5
	return mini(remaining, gain + count)


## Prepare without changing the campaign or consuming its random stream. The
## presentation can display the returned outcome before applying the order.
static func prepare(state: GameState, force_id: int, city_id: int, selected: Array[int]) -> Dictionary:
	var eligible := candidates(state, force_id, city_id)
	# The command menu allows some non-normal military statuses, but the
	# selected-person action itself requires a normal, non-combat building.
	var city: GameState.City = state.cities.get(city_id)
	if city == null or city.military_status != 1:
		return {"error": ERR_UNAVAILABLE}
	if selected.is_empty() or selected.size() > 5:
		return {"error": ERR_INVALID_PARAMETER}
	var unique := {}
	for person_id: int in selected:
		if not eligible.has(person_id) or unique.has(person_id):
			return {"error": ERR_INVALID_PARAMETER}
		unique[person_id] = true
	var force: GameState.Force = state.forces[force_id]
	var cost := selected.size() * 50
	if force.funds < cost:
		return {"error": ERR_CANT_ACQUIRE_RESOURCE}
	var people := selected.duplicate()
	people.sort_custom(func(a: int, b: int) -> bool:
		var pa: GameState.Person = state.persons[a]
		var pb: GameState.Person = state.persons[b]
		var ka := 200000 if pa.status == 0 else pa.effective_intelligence * 1000 + pa.id
		var kb := 200000 if pb.status == 0 else pb.effective_intelligence * 1000 + pb.id
		return ka > kb)
	var total := 0
	var inputs := []
	for person_id: int in people:
		var person: GameState.Person = state.persons[person_id]
		total += person.effective_intelligence
		inputs.append([person.id, person.status, person.effective_intelligence, person.compatibility, person.character_key])
	var gain := base_gain(city.order, total, people.size(), city.max_order)
	var rng := RandomNumberGenerator.new()
	rng.state = state.rng.state
	var special: Array[int] = []
	var critical_person := -1
	var critical := false
	if city.order + gain < city.max_order:
		if people.size() >= 2:
			for first_id: int in people:
				for second_id: int in people:
					var first: GameState.Person = state.persons[first_id]
					var second: GameState.Person = state.persons[second_id]
					if not state.patrol_special_pairs.has([first.character_key, second.character_key]):
						continue
					if rng.randi_range(0, 99) >= 10:
						continue
					var parent: GameState.Force = state.forces.get(force.parent_force)
					if parent == null or not state.forces.has(parent.parent_force):
						return {"error": ERR_UNAVAILABLE, "reason": "Special pair requires the force's parent relationship"}
					var ruler: GameState.Person = state.persons.get(state.forces[parent.parent_force].ruler)
					if ruler == null or (compatibility_distance(first.compatibility, ruler.compatibility) > 5 and compatibility_distance(second.compatibility, ruler.compatibility) > 5):
						continue
					if special_person(first) and special_person(second):
						special.assign([first_id, second_id])
						break
				if not special.is_empty():
					break
		critical = not special.is_empty()
		if not critical:
			var choice := critical_candidate(state, people)
			critical = rng.randi_range(0, 99) < int(choice["chance"])
			if critical:
				critical_person = int(choice["person"])
		if critical:
			gain += mini(city.max_order - city.order - gain, gain)
	return {"error": OK, "force": force_id, "city": city_id, "people": people,
		"cost": cost, "gain": gain, "critical": critical, "special_pair": special,
		"person_inputs": inputs,
		"critical_person": critical_person, "order_before": city.order,
		"funds_before": force.funds, "rng_before": state.rng.state, "rng_after": rng.state}


static func commit(state: GameState, plan: Dictionary) -> Error:
	if plan.get("error") != OK:
		return ERR_INVALID_PARAMETER
	var city: GameState.City = state.cities.get(plan["city"])
	var force: GameState.Force = state.forces.get(plan["force"])
	if city == null or force == null or city.order != plan["order_before"] or force.funds != plan["funds_before"] or state.rng.state != plan["rng_before"]:
		return ERR_BUSY
	var people: Array[int] = []
	people.assign(plan["people"])
	if prepare(state, force.id, city.id, people) != plan:
		return ERR_BUSY
	city.order += int(plan["gain"])
	city.patrol_done = true
	force.funds -= int(plan["cost"])
	for person_id: int in plan["people"]:
		state.persons[person_id].acted = true
	force.reputation = Reputation.calculate(state, force.id)
	state.rng.state = int(plan["rng_after"])
	return OK


static func special_person(person: GameState.Person) -> bool:
	return person.status == 0 if person.character_key in [3, 36, 60, 63, 64, 160] else person.status != 0


static func compatibility_distance(a: int, b: int) -> int:
	var distance := absi(a - b)
	if distance > 75:
		distance = 150 - distance
	return mini(distance, 50)


static func critical_candidate(state: GameState, people: Array[int]) -> Dictionary:
	if people.size() < 2:
		return {"chance": 0, "person": -1}
	var best := 0
	var person := -1
	for first_id: int in people:
		var weight := 1
		for second_id: int in people:
			if compatibility_distance(state.persons[first_id].compatibility, state.persons[second_id].compatibility) == 0:
				weight += 1
		if weight > best:
			best = weight
			person = first_id
	return {"chance": best * 5, "person": person}


static func critical_outcome(state: GameState, people: Array[int], ruler: GameState.Person, pairs: Array, rng: RandomNumberGenerator) -> Dictionary:
	var special: Array[int] = []
	if people.size() >= 2:
		for first_id: int in people:
			for second_id: int in people:
				var first: GameState.Person = state.persons[first_id]
				var second: GameState.Person = state.persons[second_id]
				if not pairs.has([first.character_key, second.character_key]) or rng.randi_range(0, 99) >= 10:
					continue
				if compatibility_distance(first.compatibility, ruler.compatibility) > 5 and compatibility_distance(second.compatibility, ruler.compatibility) > 5:
					continue
				if special_person(first) and special_person(second):
					special.assign([first_id, second_id])
					break
			if not special.is_empty():
				break
	var critical := not special.is_empty()
	var critical_person := -1
	if not critical:
		var choice := critical_candidate(state, people)
		critical = rng.randi_range(0, 99) < int(choice["chance"])
		if critical:
			critical_person = int(choice["person"])
	return {"critical": critical, "special_pair": special, "critical_person": critical_person}
