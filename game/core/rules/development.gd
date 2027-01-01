class_name DevelopmentRules
extends RefCounted
## Commercial and agricultural city orders share their source calculation.

const Patrol = preload("res://core/rules/patrol.gd")
const Companion = preload("res://core/rules/companion_economy.gd")
const COMMERCE := "commerce"
const AGRICULTURE := "agriculture"


## The parameter window shows one quarter's revenue or one year's harvest.
static func projected_yield(state: GameState, city: GameState.City, kind: String) -> int:
	var population := city.population + city.military_population
	var root := int(floor(sqrt(float(population)) + 0.5))
	if kind == COMMERCE:
		var commerce := (root + 600) * city.commerce * 6
		var base := commerce * Companion.yield_factor(state, city, false) / (1 << 38)
		return base * (2500 - city.commerce) / 2500
	if kind == AGRICULTURE:
		var base := (root + 300) * city.agriculture / 10
		var yearly := base * (4000 - city.agriculture)
		return yearly * Companion.yield_factor(state, city, true) / (1 << 40)
	return 0


static func candidates(state: GameState, force_id: int, city_id: int, kind: String) -> Array[int]:
	var result: Array[int] = []
	var city: GameState.City = state.cities.get(city_id)
	var force: GameState.Force = state.forces.get(force_id)
	if kind not in [COMMERCE, AGRICULTURE] or city == null or force == null or city.owner != force_id or force.funds < 50:
		return result
	var value: int = city.commerce if kind == COMMERCE else city.agriculture
	var maximum: int = city.commerce_max if kind == COMMERCE else city.agriculture_max
	var done: bool = city.commerce_done if kind == COMMERCE else city.agriculture_done
	var flags := city.military_flags
	var in_combat := (flags & 0x400000) != 0 if (flags & 1) != 0 else (flags & (4 | 0x400000)) != 0
	if done or value >= maximum or city.military_status == 6 or in_combat:
		return result
	for id: int in city.officers:
		if state.persons.has(id) and not state.persons[id].acted:
			result.append(id)
	return result


static func base_gain(value: int, maximum: int, politics_sum: int, count: int) -> int:
	var remaining := maximum - value
	var root := int(floor(sqrt(float(remaining * 4)) + 0.5))
	var gain := root * (21 - count) * 5 / 100
	gain = gain * politics_sum / 1000
	return mini(remaining, gain * 3 + count)


static func prepare(state: GameState, force_id: int, city_id: int, kind: String, selected: Array[int]) -> Dictionary:
	var eligible := candidates(state, force_id, city_id, kind)
	var city: GameState.City = state.cities.get(city_id)
	if city == null or city.military_status != 1:
		return {"error": ERR_UNAVAILABLE}
	if selected.is_empty() or selected.size() > 5:
		return {"error": ERR_INVALID_PARAMETER}
	var unique := {}
	for id: int in selected:
		if not eligible.has(id) or unique.has(id):
			return {"error": ERR_INVALID_PARAMETER}
		unique[id] = true
	var force: GameState.Force = state.forces[force_id]
	var cost := selected.size() * 50
	if force.funds < cost:
		return {"error": ERR_CANT_ACQUIRE_RESOURCE}
	var people := selected.duplicate()
	people.sort_custom(func(a: int, b: int) -> bool:
		var pa: GameState.Person = state.persons[a]
		var pb: GameState.Person = state.persons[b]
		var ka := 200000 if pa.status == 0 else pa.effective_politics * 1000 + pa.id
		var kb := 200000 if pb.status == 0 else pb.effective_politics * 1000 + pb.id
		return ka > kb)
	var total := 0
	var inputs := []
	for id: int in people:
		var person: GameState.Person = state.persons[id]
		total += person.effective_politics
		inputs.append([id, person.status, person.effective_politics, person.compatibility, person.character_key])
	var value: int = city.commerce if kind == COMMERCE else city.agriculture
	var maximum: int = city.commerce_max if kind == COMMERCE else city.agriculture_max
	var gain := base_gain(value, maximum, total, people.size())
	var rng := RandomNumberGenerator.new()
	rng.state = state.rng.state
	var special: Array[int] = []
	var critical_person := -1
	var critical := false
	if value + gain < maximum:
		var pairs: Array = state.commerce_special_pairs if kind == COMMERCE else state.agriculture_special_pairs
		if people.size() >= 2:
			for first_id: int in people:
				for second_id: int in people:
					var first: GameState.Person = state.persons[first_id]
					var second: GameState.Person = state.persons[second_id]
					if not pairs.has([first.character_key, second.character_key]) or rng.randi_range(0, 99) >= 10:
						continue
					var parent: GameState.Force = state.forces.get(force.parent_force)
					if parent == null or not state.forces.has(parent.parent_force):
						return {"error": ERR_UNAVAILABLE, "reason": "Special pair requires the force's parent relationship"}
					var ruler: GameState.Person = state.persons.get(state.forces[parent.parent_force].ruler)
					if ruler == null or (Patrol.compatibility_distance(first.compatibility, ruler.compatibility) > 5 and Patrol.compatibility_distance(second.compatibility, ruler.compatibility) > 5):
						continue
					if Patrol.special_person(first) and Patrol.special_person(second):
						special.assign([first_id, second_id])
						break
				if not special.is_empty():
					break
		critical = not special.is_empty()
		if not critical:
			var choice := Patrol.critical_candidate(state, people)
			critical = rng.randi_range(0, 99) < int(choice["chance"])
			if critical:
				critical_person = int(choice["person"])
		if critical:
			gain += mini(maximum - value - gain, gain)
	return {"error": OK, "force": force_id, "city": city_id, "kind": kind, "people": people,
		"cost": cost, "gain": gain, "critical": critical, "special_pair": special, "critical_person": critical_person,
		"person_inputs": inputs, "value_before": value, "maximum": maximum,
		"funds_before": force.funds, "rng_before": state.rng.state, "rng_after": rng.state}


static func commit(state: GameState, plan: Dictionary) -> Error:
	if plan.get("error") != OK:
		return ERR_INVALID_PARAMETER
	var city: GameState.City = state.cities.get(plan["city"])
	var force: GameState.Force = state.forces.get(plan["force"])
	if city == null or force == null or force.funds != plan["funds_before"] or state.rng.state != plan["rng_before"]:
		return ERR_BUSY
	var people: Array[int] = []
	people.assign(plan["people"])
	if prepare(state, force.id, city.id, plan["kind"], people) != plan:
		return ERR_BUSY
	if plan["kind"] == COMMERCE:
		city.commerce = mini(city.commerce + int(plan["gain"]), 1000)
		city.commerce_done = true
	else:
		city.agriculture = mini(city.agriculture + int(plan["gain"]), 1000)
		city.agriculture_done = true
	force.funds -= int(plan["cost"])
	for id: int in people:
		state.persons[id].acted = true
	state.rng.state = int(plan["rng_after"])
	return OK
