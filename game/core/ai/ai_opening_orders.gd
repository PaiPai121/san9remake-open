extends RefCounted
## Orders considered before ordinary strategy orders. The first group is
## independent of the strategy selected during force preparation.

const Frontier = preload("res://core/ai/frontier.gd")
const Corps = preload("res://core/commands/corps_assignment.gd")

const ROOT_ORDERS := [14, 12, 57, 58, 33, 36, 61, 24, 35, 22, 13, 17, 55, 16, 15, 34]
const SUBORDINATE_ORDERS := [57, 58, 61, 24, 22]
const RESTRICTED_ORDERS := [57, 58, 9, 59, 5, 4, 3, 33]
const SPECIAL_MODE_ORDERS := [57, 58, 26, 25, 28, 27, 4, 5, 3]
const RIVAL_ORDERS := [9, 59, 26, 25, 28, 27, 51, 4, 5, 56, 1, 2, 0, 3, 30, 31, 29, 32, 23, 63]
const EXPANSION_ORDERS := [9, 59, 26, 25, 28, 27, 51, 4, 5, 56, 1, 2, 0, 3, 23, 29, 30, 31, 32, 63]
const DEVELOPMENT_ORDERS := [26, 25, 28, 27, 51, 5, 1, 2, 0, 3, 31, 23, 63]
const PEACE_ORDERS := [59, 26, 25, 28, 27, 51, 4, 5, 56, 1, 2, 0, 3, 23, 31, 63]
const FORTIFICATION_ORDERS := [26, 25, 28, 27, 51, 4, 5, 3, 1, 2, 0, 23, 31, 63]
const PLAYER_DOMESTIC_ORDERS := [5, 3, 1, 2, 0, 23, 31]
const DOMESTIC_ACTIONS := {0: "patrol", 1: "commerce", 2: "agriculture", 3: "repair", 4: "recruitment", 5: "training", 12: "corps_organization", 13: "advisor_appointment", 14: "appointments", 15: "reward", 16: "treasure_award", 17: "treasure_confiscation", 22: "officer_transfer", 23: "exploration", 24: "officer_enlistment", 29: "discord", 30: "sabotage", 31: "raid", 32: "instigation", 33: "gift", 36: "surrender", 55: "prisoner_disposition", 56: "rival_enlistment", 61: "grain_trade", 63: "remaining"}

# Each rule contains the opening delay, repeat period, whether restricted AI
# can use it, and whether a subordinate force can use it.
const RULES := {
	0: [0, 0, false, true], 1: [0, 0, false, true], 2: [0, 0, false, true],
	3: [0, 0, true, true], 4: [60, 0, true, true], 5: [0, 0, true, true],
	9: [120, 0, true, true], 12: [120, 90, false, false], 13: [40, 30, false, false],
	14: [120, 30, false, false], 15: [90, 30, false, false], 16: [120, 30, false, false],
	17: [120, 30, false, false], 22: [60, 0, false, true], 23: [40, 0, false, true], 24: [90, 20, false, true],
	25: [0, 0, false, true], 26: [0, 0, false, true], 27: [100, 0, false, true],
	28: [100, 0, false, true], 29: [90, 20, false, true], 30: [90, 20, false, true],
	31: [90, 20, false, true], 32: [120, 20, false, true], 33: [180, 30, true, false],
	34: [120, 30, false, false], 35: [150, 30, false, false], 36: [180, 30, false, false],
	51: [90, 20, false, true], 55: [150, 45, false, false], 56: [90, 20, false, true],
	57: [0, 0, true, true], 58: [0, 0, true, true], 59: [10, 0, false, true],
	61: [60, 0, false, true], 63: [0, 0, true, true],
}


static func eligible(state: GameState, force_id: int, scenario_start_day: int, strategy_orders: Array = []) -> Dictionary:
	var force: GameState.Force = state.forces.get(force_id)
	if force == null or force_id == state.player_force or (force.relation_flags & 1) != 0:
		return {"error": ERR_INVALID_PARAMETER}
	var parent: GameState.Force = state.forces.get(force.parent_force)
	if parent == null or not state.forces.has(parent.parent_force):
		return {"error": ERR_INVALID_DATA}
	var root := force.id == parent.id
	var restricted := not parent.ai_orders_enabled
	var canonical_restricted: bool = not state.forces[parent.parent_force].ai_orders_enabled
	var sequence: Array = ROOT_ORDERS if root else SUBORDINATE_ORDERS
	if state.head_mode == 9:
		sequence = SPECIAL_MODE_ORDERS
	elif restricted:
		sequence = RESTRICTED_ORDERS
	else:
		sequence = sequence + strategy_orders
	return {"error": OK, "orders": _eligible_work(state, force_id, scenario_start_day, sequence, root, canonical_restricted)}


static func player_domestic(state: GameState, player: int, scenario_start_day: int) -> Array[int]:
	return _eligible_work(state, player, scenario_start_day, PLAYER_DOMESTIC_ORDERS, true, not state.forces[player].ai_orders_enabled)


static func _eligible_work(state: GameState, force_id: int, scenario_start_day: int, sequence: Array, root: bool, restricted: bool) -> Array[int]:
	var current_day := day_index(state.year, state.month, state.day)
	var orders: Array[int] = []
	for order: int in sequence:
		var rule: Array = RULES[order]
		var delay: int = int(rule[0]) / 2 if state.difficulty == 1 else int(rule[0])
		var cadence: int = rule[1]
		if current_day - scenario_start_day < delay:
			continue
		if cadence >= 11 and (current_day + force_id) % cadence >= 10:
			continue
		if (restricted and not rule[2]) or (not root and not rule[3]):
			continue
		orders.append(order)
	return orders


static func day_index(year: int, month: int, day: int) -> int:
	return (year - 130) * 360 + (month - 1) * 30 + day - 1


static func strategy_orders(state: GameState, force_id: int, rival: int) -> Array:
	var force: GameState.Force = state.forces[force_id]
	if force.corps_policy == Corps.Policy.DEVELOP:
		if not state.companion_development_corps_draft:
			return DEVELOPMENT_ORDERS
		var orders := DEVELOPMENT_ORDERS.duplicate()
		orders[orders.find(5)] = 4
		return orders
	if force.corps_policy == Corps.Policy.CONQUER_SITE and state.building(force.corps_target_site) != null:
		return RIVAL_ORDERS
	if rival >= 0:
		return RIVAL_ORDERS
	if (force.relation_flags & 0x30) != 0:
		return EXPANSION_ORDERS
	var agriculture := Vector2i.ZERO
	var commerce := Vector2i.ZERO
	var order := 0
	var durability := Vector2i.ZERO
	var morale := 0
	var border := false
	for city: GameState.City in state.cities.values():
		if city.owner != force_id or city.military_status == 0:
			continue
		agriculture += Vector2i(city.agriculture, city.agriculture_max)
		commerce += Vector2i(city.commerce, city.commerce_max)
		order += city.order
		durability += Vector2i(city.durability, city.max_durability)
		morale += city.morale
		border = border or Frontier.is_frontier(state, force_id, city.id)
	for id: int in state.facilities:
		var facility: GameState.Facility = state.facilities[id]
		if facility.owner != force_id or facility.military_status == 0:
			continue
		durability += Vector2i(facility.durability, facility.max_durability)
		morale += facility.morale
		border = border or Frontier.is_frontier(state, force_id, 50 + id)
	if not border:
		return PEACE_ORDERS
	var civil := (_ratio(agriculture) + _ratio(commerce) + order / 10) / 3
	if civil < 50:
		return DEVELOPMENT_ORDERS
	var military := (_ratio(durability) + morale) / 2
	return FORTIFICATION_ORDERS if military < 50 else EXPANSION_ORDERS


static func _ratio(current_and_limit: Vector2i) -> int:
	return current_and_limit.x * 100 / current_and_limit.y if current_and_limit.y > 0 else 100


## Coalition members assess the current marked target each command period.
static func scenario_rival(state: GameState, force_id: int) -> int:
	var force: GameState.Force = state.forces[force_id]
	if state.head_mode not in [0, 1] or not force.ai_orders_enabled:
		return -1
	if force.parent_force != force.id:
		match force.corps_policy:
			Corps.Policy.DELEGATE:
				return scenario_rival(state, force.parent_force)
			Corps.Policy.CONQUER_REALM:
				return force.corps_target_force if Corps.can_target_realm(state, force.parent_force, force.corps_target_force) else -1
			Corps.Policy.CONQUER_SITE:
				if Corps.can_target_site(state, force.parent_force, force.corps_target_site):
					return state.forces[state.building(force.corps_target_site).owner].parent_force
				return -1
			_:
				return -1
	if (force.relation_flags & 0x30) == 0:
		return _neighboring_rival(state, force)
	var rival := -1
	for other: GameState.Force in state.forces.values():
		if other.id == other.parent_force and (other.relation_flags & 0x40) != 0:
			if rival >= 0:
				return -1
			rival = other.id
	return -1 if rival == force_id else rival


static func _neighboring_rival(state: GameState, force: GameState.Force) -> int:
	# At a contested border, the ordinary policy scores proximity and
	# projects diplomacy from the prospective rival's view of this ruler.
	var candidates: Array[int] = []
	var neighboring := Frontier.neighboring_realms(state, force.id)
	for id: int in neighboring:
		var other: GameState.Force = state.forces.get(id)
		if other == null or other.parent_force != other.id or (other.relation_flags & 4) != 0:
			continue
		if other.ruler == force.ruler or force.relation_link == id or other.relation_link == force.id or force.relations[id] >= 60:
			continue
		candidates.append(id)
	if candidates.is_empty():
		return -1
	# The frontier list is collected in the scenario's force order. With
	# several diplomatic candidates, the first represented realm is tested.
	candidates.sort()
	var rival: GameState.Force = state.forces[candidates.front()]
	var ruler: GameState.Person = state.persons[force.ruler]
	var ambition := ruler.ambition
	var adjustment := ambition + (state.rng.randi_range(0, ambition - 1) if ambition >= 2 else 0)
	if rival.id == state.player_force:
		adjustment += 10
	var projected := maxi(0, int(rival.relations[force.id]) - adjustment)
	var independent := state.forces.values().filter(func(other: GameState.Force) -> bool:
		return other.parent_force == other.id and (other.relation_flags & 4) == 0)
	return rival.id if projected < (60 if independent.size() == 2 else 40) else -1
