extends RefCounted
## Count eligible attackers of an army or city for combat power sharing.

const AttackRange = preload("res://core/rules/attack_range.gd")


static func against(state: GameState, terrain: RefCounted, target_id: int) -> Dictionary:
	var target: RefCounted = state.building(target_id) if target_id < 250 else state.armies.get(target_id)
	if target == null or target.military_status == 0 or not state.forces.has(target.owner):
		return {"error": ERR_UNAVAILABLE}
	# Preserve military ID order for simultaneous attacks, but only sort
	# units actually engaged with this target.
	var ids: Array[int] = []
	for city: GameState.City in state.cities.values():
		if city.combat_target == target_id:
			ids.append(city.id)
	for facility: GameState.Facility in state.facilities.values():
		if facility.combat_target == target_id:
			ids.append(facility.location_id)
	for army: GameState.Army in state.armies.values():
		if army.combat_target == target_id:
			ids.append(army.id)
	ids.sort()
	var result: Array[int] = []
	for id: int in ids:
		var source: RefCounted = state.building(id) if id < 250 else state.armies[id]
		if source == target or source.military_status not in [1, 5, 8] or source.soldiers <= 0 or (source.military_flags & 9) == 0:
			continue
		if ((source.military_flags | target.military_flags) & 2) != 0:
			continue
		if not state.forces.has(source.owner):
			return {"error": ERR_UNAVAILABLE}
		if state.forces[source.owner].parent_force == state.forces[target.owner].parent_force:
			continue
		var order: int = 52 if source.military_status in [4, 7] else source.order_type
		if order < 38 or order > 52:
			if source is GameState.Army:
				return {"error": ERR_UNAVAILABLE, "reason": "Non-marching army building context is not yet represented"}
			if source is GameState.Facility:
				var category: int = [0, 1, 2, 2, 2, 2, 3, 4, 5, 6, 7, 7, 8, 8, 9, 9, 10][source.building_type]
				if category > 6:
					continue
		var reach: Dictionary
		if source is GameState.Army:
			reach = AttackRange.army_in_army_range(state, terrain, id, target_id) if target is GameState.Army else AttackRange.building_in_range(state, terrain, id, target_id)
		elif target is GameState.Army:
			reach = AttackRange.army_in_building_range(state, terrain, id, target_id)
		else:
			return {"error": ERR_UNAVAILABLE, "reason": "Building-to-building attack range is not yet connected"}
		if reach["error"] != OK:
			return reach
		if reach["value"]:
			result.append(id)
	return {"error": OK, "attackers": result}


static func building_exchange(state: GameState, terrain: RefCounted, army_id: int, location: int) -> Dictionary:
	if not state.armies.has(army_id) or state.building(location) == null:
		return {"error": ERR_INVALID_PARAMETER}
	var against_building := against(state, terrain, location)
	if against_building["error"] != OK:
		return against_building
	var against_army := against(state, terrain, army_id)
	if against_army["error"] != OK:
		return against_army
	var attackers: Array = against_building["attackers"]
	var defenders: Array = against_army["attackers"]
	return {"error": OK, "army_divisor": attackers.size() + (0 if attackers.has(army_id) else 1),
		"building_divisor": defenders.size() + (0 if defenders.has(location) else 1)}
