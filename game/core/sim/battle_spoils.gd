extends RefCounted
## Share the defeated force's supplies in proportion to the lost garrison
## or army's share of its population and military.

const Economy := preload("res://core/rules/companion_economy.gd")

static func transfer(state: GameState, loser: RefCounted, winner: int, round_shares := false) -> void:
	var from: GameState.Force = state.forces[loser.owner]
	var to: GameState.Force = state.forces[winner]
	var total := 0
	for group: Dictionary in [state.cities, state.facilities, state.armies]:
		for military: RefCounted in group.values():
			if military.owner == from.id and military.military_status != 0:
				total += _population(military)
	if (total > 0 and loser is GameState.City and not round_shares and state.companion_economy["reduce_city_capture_spoils"]
			and (to.id == state.player_force or (to.relation_flags & 1) != 0)):
		var units := Economy.troop_reserve_units(state, to.parent_force)
		var divisor := 4 if units >= 128 else 1
		if units < 128:
			for threshold: int in state.companion_economy["conscription"]:
				if units >= threshold:
					divisor += 1
		total *= divisor
	var share := 250 if total == 0 else (_population(loser) * 250 + (total / 2 if round_shares else 0)) / total
	var rounding := 250 if round_shares else 0
	var funds := (from.funds * share + rounding) / 500
	var food := (from.food * share + rounding) / 500
	from.funds -= funds
	from.food -= food
	to.funds = mini(1000000, to.funds + funds)
	to.food = mini(1000000, to.food + food)


static func _population(military: RefCounted) -> int:
	var soldiers: int = military.soldiers + military.secondary_soldiers
	return soldiers + military.population + military.military_population if military is GameState.City else soldiers
