class_name ReputationRules
extends RefCounted
## Force reputation from city order, population, the emperor and the seal.
## Contributions outside the local campaign remain frozen scenario inputs.


static func calculate(state: GameState, force_id: int) -> int:
	var force: GameState.Force = state.forces.get(force_id)
	if force == null:
		return 0
	var value := force.base_reputation + force.outside_support
	for city: GameState.City in state.cities.values():
		var owner: GameState.Force = state.forces.get(city.owner)
		if owner != null and (owner.ruler == force.ruler or owner.parent_force == force.id):
			var population := city.population + city.military_population
			value += (population * maxi(city.order - 300, 0) / 1000) / 5000
	if state.seal_holder == force.ruler:
		value += 100
	var emperor_owner := -1
	if state.cities.has(state.emperor_city):
		emperor_owner = state.cities[state.emperor_city].owner
	elif state.facilities.has(state.emperor_facility):
		emperor_owner = state.facilities[state.emperor_facility].owner
	var owner: GameState.Force = state.forces.get(emperor_owner)
	if not state.han_dynasty_abolished and owner != null and (owner.ruler == force.ruler or owner.parent_force == force.id):
		value += 100
	return clampi(value, 0, 1000)
