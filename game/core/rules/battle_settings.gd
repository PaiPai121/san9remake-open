extends RefCounted
## Opening bonuses for forces outside the player's control.

enum Field { FUNDS, FOOD, DEVELOPMENT, SOLDIERS, MORALE, INTENSITY }

const LIMITS := [50000, 500000, 1000, 100000, 100, 200]
const DEFAULT := [0, 0, 0, 0, 0, 0]


static func valid(values: PackedInt32Array) -> bool:
	if values.size() != LIMITS.size():
		return false
	for field in LIMITS.size():
		if values[field] < 0 or values[field] > LIMITS[field]:
			return false
	return true


static func apply(state: GameState, values: PackedInt32Array) -> void:
	state.combat_intensity = values[Field.INTENSITY]
	var multiplier := 14 if state.difficulty == 1 else 12
	for force: GameState.Force in state.forces.values():
		var controller: GameState.Force = state.forces[force.parent_force]
		if controller.id != state.player_force and (controller.relation_flags & 4) == 0:
			force.funds = clampi(force.funds * multiplier / 10 + values[Field.FUNDS], 0, 1000000)
			force.food = clampi(force.food * multiplier / 10 + values[Field.FOOD], 0, 1000000)

	var development := values[Field.DEVELOPMENT]
	var morale := values[Field.MORALE]
	for city: GameState.City in state.cities.values():
		var owner: GameState.Force = state.forces.get(city.owner)
		var controller: GameState.Force = state.forces[owner.parent_force] if owner != null else null
		if controller != null and controller.id == state.player_force:
			continue
		if controller == null and (city.building_type >= 0 or city.durability != 0):
			continue
		if state.difficulty == 1 and (controller == null or (controller.relation_flags & 4) == 0):
			city.soldiers = mini(city.max_garrison, city.soldiers + 10000)
		city.soldiers = mini(city.max_garrison, city.soldiers + values[Field.SOLDIERS])
		city.order = mini(city.max_order, city.order + development)
		city.commerce = mini(city.commerce_max, city.commerce + development)
		city.agriculture = mini(city.agriculture_max, city.agriculture + development)
		city.durability = mini(city.max_durability, city.durability + development)
		city.morale = mini(100, city.morale + morale)

	for military: RefCounted in state.facilities.values() + state.armies.values():
		var owner: GameState.Force = state.forces.get(military.owner)
		if owner == null or owner.parent_force != state.player_force:
			military.morale = mini(100, military.morale + morale)
