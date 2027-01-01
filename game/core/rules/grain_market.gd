extends RefCounted
## Merchant availability, grain quotes and grain transactions.

const RESOURCE_LIMIT := 1000000

const QUOTES := [
	[10, 8, 9, 6, 7], [9, 8, 6, 5, 7], [8, 7, 5, 6, 7],
	[7, 6, 5, 6, 5], [6, 5, 6, 5, 6], [6, 5, 5, 5, 6],
	[15, 13, 11, 14, 12], [15, 10, 12, 11, 9], [14, 10, 12, 11, 9],
	[13, 10, 11, 12, 9], [12, 10, 11, 9, 8], [11, 8, 7, 10, 9],
]


static func refresh(state: GameState) -> void:
	var ids := state.cities.keys()
	ids.sort()
	for id: int in ids:
		var city: GameState.City = state.cities[id]
		city.merchant_available = city.military_status != 0 and (city.major_city or city.resident_merchant or state.rng.randi_range(0, 99) < 20)
	state.grain_price = QUOTES[state.month - 1][state.rng.randi_range(0, 4)]


static func candidates(state: GameState, force_id: int, city_id: int) -> Array[int]:
	var result: Array[int] = []
	var city: GameState.City = state.cities.get(city_id)
	if city == null or city.owner != force_id or not city.merchant_available or city.trade_done:
		return result
	if city.military_status != 1 or (city.military_flags & 0x400000) != 0:
		return result
	for id: int in city.officers:
		var person: GameState.Person = state.persons[id]
		if person.status in [0, 1, 2, 3] and not person.acted:
			result.append(id)
	return result


static func available(state: GameState, force_id: int, city_id: int, buying: bool) -> bool:
	var force: GameState.Force = state.forces.get(force_id)
	if force == null or candidates(state, force_id, city_id).is_empty():
		return false
	if buying:
		return force.funds > 0 and force.food < RESOURCE_LIMIT
	return force.food >= state.grain_price and force.funds < RESOURCE_LIMIT


static func maximum(state: GameState, force_id: int, officers: Array[int], buying: bool) -> int:
	var force: GameState.Force = state.forces[force_id]
	var capacity := 0
	for id: int in officers:
		var politics: int = state.persons[id].effective_politics
		capacity += maxi(1, mini(politics, 60) / 3 * 2)
		capacity += maxi(0, mini(politics, 80) - 60)
		capacity += maxi(0, politics * 2 - 160)
	var price := state.grain_price
	if buying:
		return mini(capacity * 100, mini(force.funds * price, RESOURCE_LIMIT - force.food))
	return mini(capacity * 100, mini(force.food, (RESOURCE_LIMIT - force.funds) * price))


static func funds_change(grain: int, price: int) -> int:
	return -(grain + price - 1) / price if grain > 0 else -grain / price


static func prepare_trade(state: GameState, force_id: int, city_id: int, officers: Array[int], grain: int) -> Dictionary:
	var plan := _quote(state, force_id, city_id, officers, grain)
	if plan["error"] == OK:
		plan["before"] = state.to_snapshot()
		plan["kind"] = "buy_grain" if grain > 0 else "sell_grain"
	return plan


static func commit_trade(state: GameState, plan: Dictionary) -> Error:
	if state.to_snapshot() != plan["before"]:
		return ERR_BUSY
	return execute(state, plan["force"], plan["city"], plan["officers"], plan["grain"])["error"]


## Positive grain buys, negative grain sells. Food is the quantity entered.
static func execute(state: GameState, force_id: int, city_id: int, officers: Array[int], grain: int) -> Dictionary:
	var trade := _quote(state, force_id, city_id, officers, grain)
	if trade["error"] != OK:
		return trade
	var force: GameState.Force = state.forces[force_id]
	force.funds += int(trade["funds"])
	force.food += grain
	state.cities[city_id].trade_done = true
	for id in officers:
		state.persons[id].acted = true
	return trade


static func _quote(state: GameState, force_id: int, city_id: int, officers: Array[int], grain: int) -> Dictionary:
	if officers.is_empty() or officers.size() > 5 or grain == 0:
		return {"error": ERR_INVALID_PARAMETER}
	var eligible := candidates(state, force_id, city_id)
	var selected: Array[int] = []
	for id in officers:
		if not eligible.has(id) or selected.has(id):
			return {"error": ERR_UNAVAILABLE}
		selected.append(id)
	if absi(grain) > maximum(state, force_id, selected, grain > 0):
		return {"error": ERR_PARAMETER_RANGE_ERROR}
	return {"error": OK, "type": "grain_trade", "city": city_id, "force": force_id,
		"officers": selected, "funds": funds_change(grain, state.grain_price), "grain": grain}
