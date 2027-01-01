extends RefCounted
## Opening rival strategy's conscription order.

const Priority = preload("res://core/ai/domestic_priority.gd")
const Recruitment = preload("res://core/rules/recruitment.gd")
const Estimates = preload("res://core/sim/force_estimates.gd")
const Frontier = preload("res://core/ai/frontier.gd")
const BuildingTypes = preload("res://core/sim/path_costs.gd")


static func run_turn(state: GameState, force_id: int) -> Dictionary:
	var force: GameState.Force = state.forces[force_id]
	if force.funds < Estimates.wages(state, force_id) + 1000 or force.food < Estimates.food(state, force_id) * 3 / 2 + 1000:
		return {"error": OK, "events": []}
	var selected: GameState.City
	var best := -1
	for city: GameState.City in state.cities.values():
		if city.owner == force_id and not city.recruitment_done and city.military_population > 0 and not city.officers.is_empty() and city.soldiers < city.max_garrison and (city.soldiers < 10000 or city.morale >= 90):
			var score := _city_priority(state, force_id, city)
			if score > best or (score == best and city.id < selected.id):
				best = score
				selected = city
	if selected == null:
		return {"error": OK, "events": []}
	var people := Recruitment.candidates(state, selected)
	people = people.filter(func(id: int) -> bool: return state.persons[id].effective_leadership >= 35)
	Priority.rank_officers(state, people, Priority.Skill.LEADERSHIP)
	people.resize(mini(5, people.size()))
	if people.is_empty():
		return {"error": OK, "events": []}
	var amount := Recruitment.maximum(state, selected, people)
	if amount <= 0:
		return {"error": OK, "events": []}
	return Recruitment.execute(state, selected, people, amount)


static func _city_priority(state: GameState, force_id: int, city: GameState.City) -> int:
	if not city.under_construction and Frontier.is_frontier(state, force_id, city.id):
		return city.military_population + 500000
	for site: GameState.Facility in state.facilities.values():
		if site.city != city.id or site.under_construction or site.military_status == 0:
			continue
		if BuildingTypes.BUILDING_CLASSES[site.building_type] not in [7, 8, 9, 10] and Frontier.is_frontier(state, force_id, site.id + 50):
			return city.military_population + 500000
	return city.military_population
