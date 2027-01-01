extends RefCounted
## Optional resource growth tiers from the Companion's economy settings.

const Estimates := preload("res://core/sim/force_estimates.gd")
const BASE_YIELD_FACTOR := 0x10624dd3


static func apply_unstaffed_decay(state: GameState) -> void:
	if not state.companion_economy["unstaffed_decay"]:
		return
	for city: GameState.City in state.cities.values():
		var owner: GameState.Force = state.forces.get(city.owner)
		if owner == null or (state.forces[owner.parent_force].relation_flags & 4) != 0 or (city.military_flags & 0x400000) != 0 or not city.officers.is_empty():
			continue
		for field: String in ["order", "commerce", "agriculture"]:
			var value: int = city.get(field)
			if value >= 200:
				city.set(field, value * 126 / 128)


static func apply_siege_decay(state: GameState, city: GameState.City, daily_engagements: Dictionary) -> void:
	var coefficient: int = state.companion_economy["siege_decay"]
	if coefficient == 0:
		city.order = city.order * 99 / 100
		city.commerce = city.commerce * 99 / 100
		city.agriculture = city.agriculture * 99 / 100
		return
	var previous: int = daily_engagements.get(city.id, 0)
	daily_engagements[city.id] = previous + 1
	var remaining_days := 10 - (state.day - 1) % 10
	var reduction := mini(10, coefficient * previous) if remaining_days % 4 <= coefficient / 3 else 0
	var multiplier := 0x52bf5a81 - reduction * 0x152ef0
	city.order = (city.order * 99 * multiplier) >> 37
	city.commerce = (city.commerce * 99 * multiplier) >> 37
	city.agriculture = (city.agriculture * 99 * multiplier) >> 37


static func yield_factor(state: GameState, city: GameState.City, food: bool) -> int:
	var settings := state.companion_economy
	if not settings["enabled"]:
		return BASE_YIELD_FACTOR
	var corps: GameState.Force = state.forces.get(city.owner)
	if corps == null:
		return BASE_YIELD_FACTOR
	var realm: GameState.Force = state.forces[corps.parent_force]
	if not food and (realm.relation_flags & 4) != 0:
		return BASE_YIELD_FACTOR
	var base := 2 * BASE_YIELD_FACTOR if settings["double_ai_income"] and realm.id != state.player_force else BASE_YIELD_FACTOR
	var reserve := 0
	for force: GameState.Force in state.forces.values():
		if force.parent_force != realm.id:
			continue
		reserve += force.food - Estimates.food(state, force.id) if food else force.funds
	var units := maxi(0, reserve) >> (13 if food else 12)
	return _tiered(base, units, settings["food" if food else "money"])


static func conscription_order(state: GameState, city: GameState.City, order: int) -> int:
	if not state.companion_economy["enabled"]:
		return order
	var corps: GameState.Force = state.forces.get(city.owner)
	if corps == null:
		return order / 2
	if corps.parent_force != state.player_force:
		return order
	return _tiered(order, troop_reserve_units(state, corps.parent_force), state.companion_economy["conscription"])


static func troop_reserve_units(state: GameState, realm: int) -> int:
	var population := 0
	for group: Dictionary in [state.cities, state.facilities, state.armies]:
		for military: RefCounted in group.values():
			var owner: GameState.Force = state.forces.get(military.owner)
			if owner == null or owner.parent_force != realm or military.military_status == 0:
				continue
			population += military.soldiers + military.secondary_soldiers
			if military is GameState.City:
				population += military.military_population
	return population >> 14


static func _tiered(value: int, units: int, thresholds: Array) -> int:
	var quarter := value >> 2
	if units >= 128:
		return quarter
	for threshold: int in thresholds:
		if units < threshold:
			break
		value -= quarter
	return value
