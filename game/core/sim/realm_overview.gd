extends RefCounted
## Read-only realm census and forecasts from live campaign and source holdings.

const Estimates = preload("res://core/sim/force_estimates.gd")
const Development = preload("res://core/rules/development.gd")


static func collect(state: GameState, reference: Dictionary, realms: Array[int], include_corps := true, balance_overrides: Dictionary = {}) -> Dictionary:
	var reports: Dictionary = {}
	var quarter_days := Estimates.remaining_days(state, false)
	var harvest_days := Estimates.remaining_days(state, true)
	for id: int in realms:
		reports[id] = {"corps": 0, "cities": 0, "officers": 0, "population": 0, "military_population": 0,
			"soldiers": 0, "wounded": 0, "funds": 0, "food": 0, "revenue": 0, "harvest": 0,
			"funds_cost": 0, "food_cost": 0, "next_funds": 0, "next_food": 0}
	var owners: Dictionary = {}
	var campaign := CampaignLoader.campaign_definition(state.campaign_id)
	var nationwide := bool(campaign.get("nationwide", false))
	var local: Array = campaign.get("forces", [])
	for id in range(50):
		var original: Dictionary = reference["forces"][id]
		var force: GameState.Force = state.forces.get(id)
		if force == null and (nationwide or not original["valid"] or id in local):
			continue
		var root: int = force.parent_force if force != null else int(original["parent"])
		if not include_corps:
			root = id
		if reports.has(root):
			owners[id] = root
	var holdings := {}
	for id: int in owners:
		var original: Dictionary = reference["forces"][id]
		var totals: Dictionary = original["outside_activity"].duplicate()
		if nationwide:
			for key: String in totals:
				totals[key] = 0
		holdings[id] = totals
	_add_local_holdings(state, holdings)
	# Keep caps and rounding per district, even when reporting a whole realm.
	for id: int in owners:
		var force: GameState.Force = state.forces.get(id)
		var totals: Dictionary = holdings[id]
		var original: Dictionary = reference["forces"][id]
		var outside: Dictionary = state.foreign_stores.get(str(id), original)
		var funds: int = force.funds if force != null else int(outside["funds"])
		var food: int = force.food if force != null else int(outside["food"])
		if balance_overrides.has(id):
			var balance: Vector2i = balance_overrides[id]
			funds = balance.x
			food = balance.y
		var supply := Vector2i(int(totals["combat_supply"]), int(totals["garrison_supply"]))
		var funds_cost: int = int(totals["wages"]) * quarter_days / 10
		var food_cost := Estimates.daily_food(supply) * harvest_days
		var report: Dictionary = reports[owners[id]]
		for key: String in ["cities", "population", "military_population", "soldiers", "wounded", "revenue", "harvest"]:
			report[key] += int(totals[key])
		report["corps"] += 1
		report["funds"] += funds
		report["food"] += food
		report["funds_cost"] += funds_cost
		report["food_cost"] += food_cost
		report["next_funds"] += mini(1000000, int(totals["revenue"]) + maxi(0, funds - funds_cost))
		report["next_food"] += mini(1000000, int(totals["harvest"]) + maxi(0, food - food_cost))
	for person: GameState.Person in state.persons.values():
		# Only serving officers and prisoners can contribute to a force census.
		if person.status < 0 or person.status > 4:
			continue
		var owner := state.person_force(person.id)
		if not nationwide and owner < 0 and person.status != 4 and person.location in range(250) and state.building(person.location) == null:
			owner = int(reference["buildings"][person.location]["owner"])
		if owners.has(owner):
			reports[owners[owner]]["officers"] += 1
	return reports


static func _add_local_holdings(state: GameState, holdings: Dictionary) -> void:
	for city: GameState.City in state.cities.values():
		if not holdings.has(city.owner) or not state.forces.has(city.owner):
			continue
		var totals: Dictionary = holdings[city.owner]
		totals["cities"] += 1
		totals["population"] += city.population + city.military_population
		totals["military_population"] += city.military_population
		totals["revenue"] += Development.projected_yield(state, city, Development.COMMERCE)
		totals["harvest"] += Development.projected_yield(state, city, Development.AGRICULTURE)
	for group: Dictionary in [state.cities, state.facilities, state.armies]:
		for military: RefCounted in group.values():
			if military.military_status == 0 or not holdings.has(military.owner) or not state.forces.has(military.owner):
				continue
			var totals: Dictionary = holdings[military.owner]
			totals["soldiers"] += military.soldiers
			totals["wounded"] += military.secondary_soldiers
			totals["wages"] += Estimates.unit_wages(state, military)
			var supply := Estimates.unit_supply(military)
			totals["combat_supply"] += supply.x
			totals["garrison_supply"] += supply.y
