class_name DailySupply
extends RefCounted
## Daily food, morale and dispersal for garrisons and active armies.

const BUILDING_CLASSES := [0, 1, 2, 2, 2, 2, 3, 4, 5, 6, 7, 7, 8, 8, 9, 9, 10]
const Definitions = preload("res://core/data/army_definitions.gd")
const Defeat = preload("res://core/sim/army_defeat.gd")
const Feedback = preload("res://core/rules/battle_feedback.gd")


static func advance_garrisons(state: GameState, terrain: RefCounted = null) -> Dictionary:
	var plans := []
	var army_details := {}
	var definitions: RefCounted = null
	# Resolve the actual target lists before changing any resources.
	var force_ids := state.forces.keys()
	force_ids.sort()
	var by_force := _targets_by_force(state)
	for force_id: int in force_ids:
		var force: GameState.Force = state.forces[force_id]
		var targets: Array = by_force[force.id]
		var requirement := 0
		var warning_square := Vector2i(-1, -1)
		for target: RefCounted in targets:
			requirement += _food_requirement(target)
		var property: GameState.Force = null
		if requirement > 0:
			var canonical: GameState.Force = state.forces.get(force.parent_force)
			if canonical == null or not state.forces.has(canonical.parent_force):
				return {"error": ERR_UNAVAILABLE, "reason": "Supply requires the force's parent relationship"}
			property = state.forces[canonical.parent_force]
		if requirement > 0 and force.food > 0 and force.food <= requirement and not state.forces.has(force.parent_force):
			return {"error": ERR_UNAVAILABLE, "reason": "Food warning requires the parent force"}
		if requirement > 0 and force.food > 0 and force.food <= requirement:
			var parent: GameState.Force = state.forces[force.parent_force]
			if parent.id == state.player_force or (parent.relation_flags & 1) != 0:
				var location := _ruler_location(state, force)
				if location.is_empty():
					return {"error": ERR_UNAVAILABLE, "reason": "Food warning requires the ruler's current military location"}
				warning_square = location["square"]
		for target: RefCounted in targets:
			var order := _effective_order(target)
			if target is GameState.Army and requirement > 0:
				if terrain == null:
					return {"error": ERR_UNAVAILABLE, "reason": "Army supply requires campaign terrain"}
				var cell: Vector2i = target.position / 5
				var square: int = cell.y * terrain.width + cell.x
				if not terrain.contains(square):
					return {"error": ERR_UNAVAILABLE, "reason": "Army is outside the campaign region"}
				var remaining: int = maxi(0, force.food - requirement)
				var starving: bool = remaining == 0 or target.military_status == 7
				var area := {"error": OK, "value": false}
				if not starving and property.ai_orders_enabled:
					area = terrain.in_controlled_city_area(state, force.id, square)
					if area["error"] != OK:
						return area
				var penalty := 0
				if not starving and property.ai_orders_enabled and not area["value"]:
					penalty = (1 if state.day % 2 == 1 else 0) + (1 if (target.military_flags & (4 | 0x400000)) != 0 and state.day % 4 == 0 else 0)
				var region: GameState.City
				var dissolves: bool = target.morale <= 3 or target.soldiers <= (target.soldiers + 99) / 100 or target.officers.is_empty()
				if (starving and dissolves) or (not starving and property.ai_orders_enabled and not area["value"] and target.morale <= penalty):
					var disposition := Defeat.dispersal_destination(state, terrain, target, square)
					if disposition["error"] != OK:
						return disposition
					region = disposition["region"]
				var ratio := 5
				if starving:
					if definitions == null:
						definitions = Definitions.new(state.scenario_id)
					var effective: Dictionary = definitions.effective_formation(target.formation, target.ship, target.military_status, order, terrain.terrain_groups[square] == 4)
					if effective["error"] != OK:
						return effective
					if effective["formation"] == 7:
						ratio = 8
				army_details[target.id] = {"starving": starving, "area": area["value"], "penalty": penalty, "ratio": ratio, "region": region}
			elif requirement > 0 and force.food > requirement and property.ai_orders_enabled and order >= 38 and order <= 52 and target.military_status != 7:
				return {"error": ERR_UNAVAILABLE, "reason": "Garrison with a military order requires the movement system"}
		plans.append({"force": force.id, "targets": targets, "requirement": requirement, "warning_square": warning_square, "property": property.id if property != null else -1})
	var events: Array[Dictionary] = []
	for plan: Dictionary in plans:
		var force: GameState.Force = state.forces[plan["force"]]
		var requirement: int = plan["requirement"]
		if requirement <= 0:
			continue
		var property: GameState.Force = state.forces[plan["property"]]
		var old_food := force.food
		var remaining := maxi(0, old_food - requirement)
		force.food = remaining
		if old_food > 0 and remaining == 0:
			var parent: GameState.Force = state.forces[force.parent_force]
			if parent.id == state.player_force or (parent.relation_flags & 1) != 0:
				events.append({"type": "food_exhausted", "force": force.id, "square": plan["warning_square"]})
		for target: RefCounted in plan["targets"]:
			if target is GameState.Army:
				var details: Dictionary = army_details[target.id]
				if details["starving"]:
					target.morale = maxi(0, target.morale - 3)
					var casualties: int = (target.soldiers + 99) / 100
					target.soldiers = maxi(0, target.soldiers - casualties)
					target.secondary_soldiers = mini(50000, target.secondary_soldiers + casualties * int(details["ratio"]) / 10)
				elif property.ai_orders_enabled and not details["area"]:
					target.morale = maxi(0, target.morale - int(details["penalty"]))
				if details["region"] != null:
					events.append({"type": "actor_removal", "army": target.id, "retirement": "dispersal"})
					if not target.officers.is_empty():
						events.append(Feedback.army_disbanded(state, target))
					var error := Defeat.disperse(state, terrain, target, details["region"])
					if error != OK:
						return {"error": error, "army": target.id}
				continue
			if remaining == 0 or target.military_status == 7:
				target.morale = maxi(0, target.morale - 3)
				var casualties: int = (target.soldiers + 99) / 100
				target.soldiers = maxi(0, target.soldiers - casualties)
				target.secondary_soldiers = mini(50000, target.secondary_soldiers + casualties * 5 / 10)
				if _disband_if_needed(state, force, target, false, events):
					continue
			elif not property.ai_orders_enabled:
				continue
			elif state.day % 3 == 0:
				var maximum := 40 + int(floor(sqrt(float(property.reputation)) + 0.5))
				if target.morale < maximum:
					target.morale = mini(100, target.morale + 1)
			if target.morale == 0:
				_disband_if_needed(state, force, target, true, events)
	return {"error": OK, "events": events}


## Preserve slot order within each force. Military orders consume first,
## then ordinary garrisons, without charging a garrison in both passes.
static func _targets_by_force(state: GameState) -> Dictionary[int, Array]:
	var by_force: Dictionary[int, Array] = {}
	for id: int in state.forces:
		by_force[id] = []
	var garrisons: Array[RefCounted] = []
	for group: Dictionary in [state.cities, state.facilities, state.armies]:
		var ids := group.keys()
		ids.sort()
		for id: int in ids:
			var target: RefCounted = group[id]
			if target.military_status == 0 or not by_force.has(target.owner):
				continue
			var order := _effective_order(target)
			if order >= 38 and order <= 52:
				by_force[target.owner].append(target)
				continue
			if target is GameState.Army or (target.military_flags & 1) == 0 or target.under_construction:
				continue
			var category: int = BUILDING_CLASSES[target.building_type] if target.building_type >= 0 and target.building_type < BUILDING_CLASSES.size() else 11
			if category not in [7, 8, 9, 10]:
				garrisons.append(target)
	for target in garrisons:
		by_force[target.owner].append(target)
	return by_force


static func _ruler_location(state: GameState, force: GameState.Force) -> Dictionary:
	var ruler: GameState.Person = state.persons.get(force.ruler)
	if ruler == null:
		return {}
	var id := ruler.location
	var military: RefCounted = state.cities.get(id) if id >= 0 and id < 50 else (state.facilities.get(id - 50) if id >= 50 and id < 250 else state.armies.get(id))
	if military == null or military.military_status == 0:
		return {}
	return {"square": military.position / 5 if military is GameState.Army else military.cell}


static func _food_requirement(target: RefCounted) -> int:
	var total: int = target.soldiers + target.secondary_soldiers
	return (total + 499) / 500 if (target.military_flags & 1) != 0 else ((total + 333) * 3) / 1000


static func _effective_order(target: RefCounted) -> int:
	return 52 if target.military_status in [4, 7] else target.order_type


static func _disband_if_needed(state: GameState, force: GameState.Force, target: RefCounted, forced: bool, events: Array[Dictionary]) -> bool:
	var total: int = target.soldiers + target.secondary_soldiers
	if (not forced and target.morale != 0) or total <= 0:
		return false
	if force.id == state.player_force or (force.relation_flags & 1) != 0:
		events.append({"type": "garrison_disbanded", "force": force.id, "square": target.cell, "city": target.id if target is GameState.City else target.city,
			"facility": -1 if target is GameState.City else target.id})
	var parent_id: int = target.id if target is GameState.City else target.city
	var parent: GameState.City = state.cities.get(parent_id)
	if parent != null and parent.military_status != 0:
		parent.military_population = mini(500000, parent.military_population + total)
	target.soldiers = 0
	target.secondary_soldiers = 0
	target.morale = 0
	return true
