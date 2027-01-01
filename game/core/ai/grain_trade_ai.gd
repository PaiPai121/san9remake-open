extends RefCounted
## Trade at a city with an available merchant when reserves are unbalanced.

const Market = preload("res://core/rules/grain_market.gd")
const Frontier = preload("res://core/ai/frontier.gd")
const Estimates = preload("res://core/sim/force_estimates.gd")


static func run_turn(state: GameState, force_id: int) -> Dictionary:
	var ids := state.cities.keys()
	ids.sort()
	for city_id: int in ids:
		var city: GameState.City = state.cities[city_id]
		if city.owner != force_id or not city.merchant_available or city.trade_done or city.officers.is_empty() or Frontier.is_frontier(state, force_id, city_id):
			continue
		var officers := Market.candidates(state, force_id, city_id)
		officers = officers.filter(func(id: int) -> bool: return state.persons[id].effective_politics >= 35)
		officers.sort_custom(func(a: int, b: int) -> bool:
			return _priority(state.persons[a]) > _priority(state.persons[b]))
		if officers.size() > 5:
			officers.resize(5)
		if not officers.is_empty():
			var quantity := _quantity(state, force_id, officers)
			if quantity != 0:
				var trade := Market.execute(state, force_id, city_id, officers, quantity)
				if trade["error"] != OK:
					return trade
				return {"error": OK, "events": [trade]}
		break
	return {"error": OK, "events": []}


static func _quantity(state: GameState, force_id: int, officers: Array[int]) -> int:
	var force: GameState.Force = state.forces[force_id]
	var wages := Estimates.wages(state, force_id)
	var supply := Estimates.food(state, force_id)
	var reserve_funds := wages + 2000
	var reserve_food := supply * 3 / 2 + 10000
	var price := state.grain_price
	if force.food < reserve_food and force.funds > reserve_funds:
		var quantity := mini((force.funds - reserve_funds) * price, Market.maximum(state, force_id, officers, true)) / 500 * 500
		if quantity >= 3000 and (force.funds - quantity / price > reserve_funds or force.food + quantity < reserve_food):
			return quantity
	elif force.funds < reserve_funds and force.food > reserve_food:
		var quantity := mini(force.food - reserve_food, Market.maximum(state, force_id, officers, false)) / 500 * 500
		if quantity >= 3000 and (force.funds + quantity / price < reserve_funds or force.food - quantity > reserve_food):
			return -quantity
	elif force.food == 0 and force.funds >= 100:
		return mini(supply * force.funds / maxi(1, supply / price + wages), Market.maximum(state, force_id, officers, true))
	elif force.funds == 0 and force.food >= 100:
		return -mini(force.food * wages / maxi(1, supply / price + wages), Market.maximum(state, force_id, officers, false))
	return 0


static func _priority(person: GameState.Person) -> int:
	var total := person.effective_strength + person.effective_intelligence + person.effective_politics + person.effective_leadership
	return person.effective_politics - mini(total / 46, 10)
