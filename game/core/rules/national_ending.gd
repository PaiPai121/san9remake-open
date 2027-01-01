extends RefCounted
## Resolves the victorious court's two policies from the final campaign state.

const Affinity = preload("res://core/rules/patrol.gd")
const Tactics = preload("res://core/rules/tactic_availability.gd")

enum Policy { EXPANSION, PROSPERITY }
enum Result { EMPIRE, COMMERCIAL, CULTURAL, CITY_STATE, ORDINARY, SOUTHERN, DIVIDED, FALLEN }

const WESTERN_ORDER := [17, 18, 20, 19]
const SOUTHERN_GATEWAYS := [48, 49]
const SOUTHERN_COMMERCE := [24, 25, 44, 43, 42, 23]
const DOMESTIC_DEFENSE := [1, 0, 18, 25, 43]
const NORTHERN_GATEWAYS := [46, 47]
const DOMESTIC_ORDER := [15, 29, 16, 40, 23]


static func candidates(state: GameState, winner: int) -> Array[int]:
	var people: Array[int] = []
	var ruler: int = state.forces[winner].ruler
	for person: GameState.Person in state.persons.values():
		if person.id != ruler and person.status in range(4) and _realm(state, state.person_force(person.id)) == winner:
			people.append(person.id)
	return people


static func resolve(state: GameState, winner: int, appointees: Array[int], policy: Policy) -> Dictionary:
	if policy not in Policy.values() or state.victorious_force() != winner or not state.forces.has(winner):
		return {"error": ERR_INVALID_PARAMETER}
	var eligible := candidates(state, winner)
	if eligible.size() < 4:
		if not appointees.is_empty():
			return {"error": ERR_INVALID_PARAMETER}
		return _result(Result.FALLEN, &"undersized", 1, false)
	if appointees.size() != 4 or not appointees.all(func(id: int) -> bool: return id in eligible and appointees.count(id) == 1):
		return {"error": ERR_INVALID_PARAMETER}
	var ruler: GameState.Person = state.persons[state.forces[winner].ruler]
	var chancellor: GameState.Person = state.persons[appointees[0]]
	var marshal: GameState.Person = state.persons[appointees[1]]
	var protector: GameState.Person = state.persons[appointees[2]]
	var successor: GameState.Person = state.persons[appointees[3]]
	var kin := successor.kinship_group >= 0 and successor.kinship_group == ruler.kinship_group
	var affinity := Affinity.compatibility_distance(successor.compatibility, chancellor.compatibility)
	var stable := chancellor.effective_politics >= 80 and ((successor.effective_politics >= 71 and affinity <= 15) or (kin and affinity <= 5))
	if policy == Policy.EXPANSION:
		return _expansion(state, winner, chancellor, marshal, protector, stable)
	return _prosperity(state, winner, ruler, chancellor, marshal, protector, stable)


static func _expansion(state: GameState, winner: int, chancellor: GameState.Person, marshal: GameState.Person,
		protector: GameState.Person, stable: bool) -> Dictionary:
	var soldiers := 0
	for site: RefCounted in state.cities.values() + state.facilities.values() + state.armies.values():
		if site.military_status != 0 and _realm(state, site.owner) == winner:
			soldiers += site.soldiers + site.secondary_soldiers
	if soldiers < 300000 or marshal.effective_leadership + protector.effective_leadership < 150:
		return _result(Result.SOUTHERN if stable else Result.FALLEN, &"soldiers" if soldiers < 300000 else &"leadership", 1, stable)
	var western_order := _total(state, WESTERN_ORDER, &"order")
	if western_order < 2000 or protector.effective_strength < 90:
		return _result(Result.ORDINARY if stable else Result.DIVIDED, &"order" if western_order < 2000 else &"strength", 2, stable)
	if not _owns(state, winner, SOUTHERN_GATEWAYS):
		var commerce := _total(state, SOUTHERN_COMMERCE, &"commerce")
		if commerce < 2500 or chancellor.proficiency[4] + marshal.proficiency[4] + protector.proficiency[4] < 1200:
			return _result(Result.COMMERCIAL if stable else Result.DIVIDED, &"commerce" if commerce < 2500 else &"naval", 3, stable)
	for force: GameState.Force in state.forces.values():
		if (force.relation_flags & 4) != 0:
			return _result(Result.COMMERCIAL, &"tribes", 4)
	var available := 0
	for officer: GameState.Person in [chancellor, marshal, protector]:
		var levels := Tactics.levels(state, officer)
		available += levels.count(1) + levels.count(2)
	return _result(Result.EMPIRE if available >= 60 else Result.COMMERCIAL, &"complete" if available >= 60 else &"tactics", 4)


static func _prosperity(state: GameState, winner: int, ruler: GameState.Person, chancellor: GameState.Person,
		marshal: GameState.Person, protector: GameState.Person, stable: bool) -> Dictionary:
	var durability := _total(state, DOMESTIC_DEFENSE, &"durability")
	if durability < 1500 or chancellor.proficiency[6] + marshal.proficiency[6] + protector.proficiency[6] < 600:
		return _result(Result.ORDINARY if stable else Result.FALLEN, &"durability" if durability < 1500 else &"knowledge", 1, stable)
	var reputation: int = state.forces[winner].reputation
	if reputation < 950 or Affinity.compatibility_distance(ruler.compatibility, chancellor.compatibility) > 15:
		return _result(Result.ORDINARY if stable else Result.DIVIDED, &"reputation" if reputation < 950 else &"affinity", 2, stable)
	if not _owns(state, winner, NORTHERN_GATEWAYS):
		var funds := 0
		var food := 0
		for corps: GameState.Force in state.forces.values():
			if corps.parent_force == winner:
				funds += corps.funds
				food += corps.food
		var supplies := funds >= 300000 and food >= 750000
		if not supplies or chancellor.effective_leadership + marshal.effective_leadership + protector.effective_leadership < 240:
			return _result(Result.SOUTHERN if stable else Result.FALLEN, &"leadership" if supplies else &"supplies", 3, stable)
	if _total(state, DOMESTIC_ORDER, &"order") < 4000:
		return _result(Result.CITY_STATE, &"order", 4)
	var cultural := 0
	var treasure_ids: Array = CampaignLoader.region_reference(state.scenario_id)["cultural_treasures"]
	for id: int in treasure_ids:
		var item: GameState.Treasure = state.treasures.get(id)
		if item != null and _realm(state, state.person_force(item.owner)) == winner:
			cultural += 1
	return _result(Result.CULTURAL if cultural >= 15 else Result.CITY_STATE, &"complete" if cultural >= 15 else &"treasures", 4)


static func _result(outcome: Result, reason: StringName, stage: int, stable := true) -> Dictionary:
	return {"error": OK, "outcome": outcome, "stage": stage, "reason": reason, "stable": stable}


static func _total(state: GameState, group: Array, field: StringName) -> int:
	var sum := 0
	for id: int in group:
		if state.cities.has(id):
			sum += int(state.cities[id].get(field))
	return sum


static func _owns(state: GameState, winner: int, cities: Array) -> bool:
	for id: int in cities:
		var city: GameState.City = state.cities.get(id)
		if city == null or city.military_status == 0 or _realm(state, city.owner) != winner:
			return false
	return true


static func _realm(state: GameState, owner: int) -> int:
	var force: GameState.Force = state.forces.get(owner)
	return force.parent_force if force != null else -1
