extends RefCounted
## Remaining-period wages and food requirements used by force displays and AI.

const Supply = preload("res://core/sim/daily_supply.gd")


static func remaining_days(state: GameState, food: bool) -> int:
	var quarters := maxi(3 - ((state.month - 1) % 3 + 1), 0)
	var days := (quarters * 3 + maxi(3 - state.day / 10, 0)) * 10
	if food:
		var season := (state.month - 1) / 3
		days += (maxi(0, 1 - season) if season < 2 else 5 - season) * 90
	return days


static func wages(state: GameState, force_id: int, days := -1) -> int:
	if days < 0:
		days = remaining_days(state, false)
	var total := 0
	for group: Dictionary in [state.cities, state.facilities, state.armies]:
		for military: RefCounted in group.values():
			if military.owner != force_id or military.military_status == 0:
				continue
			total += unit_wages(state, military) * days / 10
	return total


static func unit_wages(state: GameState, military: RefCounted) -> int:
	var wages := 0
	for id: int in military.officers:
		wages += officer_wage(state, state.persons[id])
	return wages


static func officer_wage(state: GameState, person: GameState.Person) -> int:
	if person.status == 0:
		return 0
	return state.rank_wages[person.rank] if person.rank >= 0 else state.companion_economy["no_office_wage"]


static func food(state: GameState, force_id: int) -> int:
	return daily_food(supply_troops(state, force_id)) * remaining_days(state, true)


static func supply_troops(state: GameState, force_id: int) -> Vector2i:
	var supply := Vector2i.ZERO
	for group: Dictionary in [state.cities, state.facilities, state.armies]:
		for military: RefCounted in group.values():
			if military.owner != force_id or military.military_status == 0:
				continue
			supply += unit_supply(military)
	return supply


static func unit_supply(military: RefCounted) -> Vector2i:
	var total: int = military.soldiers + military.secondary_soldiers
	var order: int = 52 if military.military_status in [4, 7] else military.order_type
	var combat := total if order >= 38 and order <= 52 else 0
	if military is GameState.Army or (military.military_flags & 1) == 0:
		return Vector2i(combat, 0)
	var kind: int = military.building_type
	var known := kind >= 0 and kind < Supply.BUILDING_CLASSES.size()
	var category: int = Supply.BUILDING_CLASSES[kind] if known else 11
	var built: bool = (known or military.durability != 0) and not military.under_construction and category not in [7, 8, 9, 10]
	return Vector2i(combat, total if built else 0)


static func daily_food(troops: Vector2i) -> int:
	return (troops.x + 333) * 3 / 1000 + (troops.y + 499) / 500
