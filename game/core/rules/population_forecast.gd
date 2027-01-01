class_name PopulationForecast
extends RefCounted
## Source-game forecast. Outside-region totals are frozen background inputs;
## only cities and facilities in this campaign contribute mutable values.

const Companion := preload("res://core/rules/companion_economy.gd")
const Development := preload("res://core/rules/development.gd")
const Estimates := preload("res://core/sim/force_estimates.gd")

static func city_growth(state: GameState, city_id: int, requested_order: int = -1) -> int:
	var city: GameState.City = state.cities[city_id]
	var totals := _totals(state)
	var amount := _signed32(_signed32(int(totals["civilian"]) - int(totals["military"])) + 99999) / 100000
	amount = maxi(0, _signed32(amount * int(totals["civilian"])) / 1000)
	var order := Companion.conscription_order(state, city, city.order) if requested_order < 0 else requested_order
	var total_order := int(totals["order"])
	return 32767 if total_order == 0 else _signed32(amount * order) / total_order


static func settle_quarter(state: GameState) -> void:
	var totals := _totals(state)
	if not CampaignLoader.is_nationwide(state.campaign_id):
		var adjustments: Dictionary = CampaignLoader.region_reference(state.scenario_id)["quarterly_population_adjustment"]
		for field: String in totals:
			totals[field] += int(adjustments[field])
	var civilian := int(totals["civilian"])
	var military := int(totals["military"])
	var order := int(totals["order"])
	var recruitment := _signed32((civilian / 100) * (maxi(0, civilian - military + 99999) / 100000)) / 10
	for city: GameState.City in state.cities.values():
		if city.military_status == 0:
			continue
		var initial := city.population
		var city_order := Companion.conscription_order(state, city, city.order)
		var recruits := _signed32(recruitment * city_order) / order
		city.military_population = recruits if state.companion_economy["replace_conscription"] else mini(500000, city.military_population + recruits)
		if state.companion_economy["ai_auto_draft"]:
			_auto_draft(state, city)
		var movement := _signed32(civilian / 20 * city_order) / order - initial / 20
		city.population = mini(1000000, initial + maxi(30000 - initial, movement))


static func _auto_draft(state: GameState, city: GameState.City) -> void:
	var corps: GameState.Force = state.forces.get(city.owner)
	if corps == null:
		return
	var realm: GameState.Force = state.forces[corps.parent_force]
	if realm.id == state.player_force or (realm.relation_flags & 1) != 0:
		return
	if (corps.relation_flags & 4) == 0:
		var daily := Estimates.daily_food(Estimates.supply_troops(state, corps.id))
		var reserve := daily * (Estimates.remaining_days(state, true) + 150)
		if corps.food < reserve:
			return
		var harvest := 0
		for holding: GameState.City in state.cities.values():
			if holding.owner == corps.id and holding.military_status != 0:
				harvest += Development.projected_yield(state, holding, Development.AGRICULTURE)
		if corps.food < reserve + daily * 360 - harvest:
			return
	var drafted := mini(city.military_population, 500000 - city.soldiers)
	city.soldiers += drafted
	city.military_population -= drafted


static func _totals(state: GameState) -> Dictionary:
	var civilian: int = state.forecast_outside["civilian"]
	var military: int = state.forecast_outside["military"]
	var total_order: int = state.forecast_outside["order"]
	if state.companion_economy["enabled"]:
		total_order -= CampaignLoader.outside_neutral_order_reduction(state)
	for current: GameState.City in state.cities.values():
		civilian = _signed32(civilian + current.population)
		military = _signed32(military + current.military_population + current.soldiers + current.secondary_soldiers)
		total_order = _signed32(total_order + Companion.conscription_order(state, current, current.order))
	for facility: GameState.Facility in state.facilities.values():
		military = _signed32(military + facility.soldiers + facility.secondary_soldiers)
	for army: GameState.Army in state.armies.values():
		military = _signed32(military + army.soldiers + army.secondary_soldiers)
	return {"civilian": civilian, "military": military, "order": total_order}


static func _signed32(value: int) -> int:
	var bits := value & 0xffffffff
	return bits - 0x100000000 if bits >= 0x80000000 else bits
