extends RefCounted
## Nearby military strength used by the execution phase's retreat decision.

const AttackRange = preload("res://core/rules/attack_range.gd")
const Classes = preload("res://core/sim/path_costs.gd")


## Returns the original retreat reason, or -1 when no retreat is selected.
## Message delivery and changing the army's order belong to the caller.
static func decide(state: GameState, terrain: RefCounted, army_id: int) -> Dictionary:
	if not state.armies.has(army_id):
		return {"error": ERR_INVALID_PARAMETER}
	var army: GameState.Army = state.armies[army_id]
	var order: int = 52 if army.military_status in [4, 7] else army.order_type
	if order < 38 or order >= 52 or army.military_status not in [1, 8]:
		return {"error": OK, "decision": -1}
	if order in [39, 51] and army.combat_target == -1:
		return {"error": OK, "decision": -1}
	if army.source_city < 0 or army.officers.is_empty():
		return {"error": OK, "decision": -1}
	if state.building(army.source_city) == null:
		return {"error": ERR_UNAVAILABLE, "reason": "Retreat source is outside the campaign"}
	var disposition: int = state.persons[army.officers[0]].disposition
	var ordered := (army.military_flags & 0x2000) != 0
	if not ordered and disposition in [0, 1]:
		return {"error": OK, "decision": -1}
	var caution := disposition if ordered else mini(disposition, 2)
	if army.morale < caution * 4 + 25:
		return {"error": OK, "decision": 0 if ordered else 2}
	# Only depleted units compare nearby strength. Morale takes precedence.
	var threshold := caution * 300 + 2000 if ordered else (caution + 3) * 500
	if army.soldiers >= threshold:
		return {"error": OK, "decision": -1}
	var pressure := query(state, terrain, army_id)
	if pressure["error"] != OK:
		return pressure
	var outnumbered := int(pressure["soldiers"]) > army.soldiers
	return {"error": OK, "decision": (1 if ordered else 3) if outnumbered else -1}


static func query(state: GameState, terrain: RefCounted, army_id: int) -> Dictionary:
	if not state.armies.has(army_id):
		return {"error": ERR_INVALID_PARAMETER}
	var target: GameState.Army = state.armies[army_id]
	if not state.forces.has(target.owner):
		return {"error": ERR_UNAVAILABLE, "reason": "Army force is not represented"}
	var target_parent: int = state.forces[target.owner].parent_force
	var ids: Array[int] = []
	for id: int in state.cities:
		ids.append(id)
	for id: int in state.facilities:
		ids.append(50 + id)
	for id: int in state.armies:
		ids.append(id)
	ids.sort()
	var nearby: Array[int] = []
	var soldiers := 0
	for id: int in ids:
		var source: RefCounted = state.cities.get(id) if id < 50 else (state.facilities.get(id - 50) if id < 250 else state.armies.get(id))
		if source.military_status == 0 or source.soldiers <= 0 or ((source.military_flags | target.military_flags) & 2) != 0:
			continue
		if not state.forces.has(source.owner):
			if source is GameState.Army:
				return {"error": ERR_UNAVAILABLE, "reason": "Army force is not represented"}
			continue
		if state.forces[source.owner].parent_force == target_parent:
			continue
		var reach: Dictionary
		if source is GameState.Army:
			reach = AttackRange.army_in_army_range(state, terrain, id, army_id)
		else:
			var category: int = Classes.BUILDING_CLASSES[source.building_type] if source.building_type >= 0 and source.building_type < Classes.BUILDING_CLASSES.size() else 11
			if (source.building_type < 0 and source.durability == 0) or source.under_construction or category in [7, 8, 9, 10]:
				continue
			reach = AttackRange.army_in_city_range(state, terrain, id, army_id) if id < 50 else AttackRange.army_in_facility_range(state, terrain, id - 50, army_id)
		if reach["error"] != OK:
			return reach
		if reach["value"]:
			nearby.append(id)
			soldiers += source.soldiers
	return {"error": OK, "militaries": nearby, "soldiers": soldiers}
