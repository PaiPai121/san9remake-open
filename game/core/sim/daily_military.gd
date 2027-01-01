extends RefCounted
## Daily military status, movement delays and garrison target selection.

const Threat = preload("res://core/sim/army_threat.gd")
const AttackRange = preload("res://core/rules/attack_range.gd")
const BuildingClasses = preload("res://core/sim/path_costs.gd")
const Feedback = preload("res://core/rules/battle_feedback.gd")


static func apply_low_wall_disorder(state: GameState, assaults: Array) -> void:
	if not state.companion_battle["low_wall_disorder"]:
		return
	var defended := {}
	for event: Dictionary in assaults:
		if event["type"] == "building_capture":
			defended.erase(int(event["building"]))
		elif event["type"] == "siege_exchange" and not event.has("capture"):
			defended[int(event["building"])] = true
	var ids := defended.keys()
	ids.sort()
	for id: int in ids:
		var site := state.building(id)
		if site == null or not BuildingClasses.is_garrison_type(site.building_type) \
				or site.military_status != 1 or site.soldiers <= 0 or site.durability * 5 >= site.max_durability:
			continue
		var commander: GameState.Person = state.persons.get(site.commander)
		var defense: int = commander.effective_leadership if commander != null else site.durability * 5
		if state.rng.randi_range(0, 99) < 60 - defense / 2:
			site.military_status = 6
			site.status_days = (120 - site.morale) / 20
			assaults.append({"type": "status_changed", "building": id, "military_status": site.military_status})


## Choose an eligible army by soldier count, preserving ties in slot order.
static func refresh_city_target(state: GameState, terrain: RefCounted, city_id: int) -> Dictionary:
	var city: GameState.City = state.cities.get(city_id)
	if city == null or city.military_status == 0 or city.under_construction:
		return {"error": ERR_INVALID_PARAMETER}
	var result := _select_building_target(state, terrain, city, city_id, 0, _field_armies(state))
	if result["error"] == OK:
		city.combat_target = int(result["target"])
	return result


static func refresh_facility_target(state: GameState, terrain: RefCounted, facility_id: int) -> Dictionary:
	var facility: GameState.Facility = state.facilities.get(facility_id)
	if facility == null or facility.military_status == 0 or facility.under_construction:
		return {"error": ERR_INVALID_PARAMETER}
	if facility.building_type < 0 or facility.building_type >= BuildingClasses.BUILDING_CLASSES.size():
		return {"error": ERR_UNAVAILABLE}
	var result := _select_building_target(state, terrain, facility, 50 + facility_id, BuildingClasses.BUILDING_CLASSES[facility.building_type], _field_armies(state))
	if result["error"] == OK:
		facility.combat_target = int(result["target"])
	return result


static func refresh_building_targets(state: GameState, terrain: RefCounted) -> Dictionary:
	var ids: Array[int] = []
	for id: int in state.cities:
		ids.append(id)
	for id: int in state.facilities:
		ids.append(50 + id)
	ids.sort()
	var plans := []
	var armies := _field_armies(state, true)
	for id: int in ids:
		var building: RefCounted = state.cities.get(id) if id < 50 else state.facilities.get(id - 50)
		if building.military_status == 0 or building.under_construction:
			continue
		if building.building_type < 0 or building.building_type >= BuildingClasses.BUILDING_CLASSES.size():
			return {"error": ERR_UNAVAILABLE}
		var plan := _select_building_target(state, terrain, building, id, BuildingClasses.BUILDING_CLASSES[building.building_type], armies)
		if plan["error"] != OK:
			return plan
		plans.append({"building": building, "target": plan["target"]})
	for plan: Dictionary in plans:
		plan["building"].combat_target = int(plan["target"])
	return {"error": OK}


class FieldArmies:
	# A garrison's maximum firing area usually spans one or two bins per axis.
	const SIDE := 96
	var ids: Array[int] = []
	var bins: Dictionary[Vector2i, Array] = {}

	func near(area: Rect2i) -> Array[int]:
		if bins.is_empty():
			return ids
		var first := area.position / SIDE
		var last := (area.end - Vector2i.ONE) / SIDE
		var nearby: Array[int] = []
		for y in range(first.y, last.y + 1):
			for x in range(first.x, last.x + 1):
				var bin := Vector2i(x, y)
				if bins.has(bin):
					nearby.append_array(bins[bin])
		nearby.sort()
		return nearby


static func _field_armies(state: GameState, shared := false) -> FieldArmies:
	var armies := FieldArmies.new()
	for army: GameState.Army in state.armies.values():
		var order := 52 if army.military_status in [4, 7] else army.order_type
		if order >= 38 and order <= 52 and (army.military_flags & 11) == 8:
			armies.ids.append(army.id)
	if shared and armies.ids.size() > 8:
		for id: int in armies.ids:
			var army: GameState.Army = state.armies[id]
			var bin := army.position / FieldArmies.SIDE
			if not armies.bins.has(bin):
				armies.bins[bin] = []
			armies.bins[bin].append(id)
	else:
		armies.ids.sort()
	return armies


static func _select_building_target(state: GameState, terrain: RefCounted, building: RefCounted, location: int,
		category: int, armies: FieldArmies) -> Dictionary:
	var selected := -1
	var smallest := 0
	if building.soldiers > 0 and not armies.ids.is_empty():
		# Maximum range is five cells including elevation or fortified
		# coverage. Allow a full footprint for armies clamped to a map edge.
		var vicinity: Rect2i = terrain.building_rect(state, location).grow(5 * 5 + 10)
		var hostile: Dictionary[int, bool] = {}
		for id in armies.near(vicinity):
			var army: GameState.Army = state.armies[id]
			if not vicinity.has_point(army.position):
				continue
			if category >= 7 and category <= 10:
				if not state.forces.has(army.owner):
					continue
				if not state.forces.has(state.forces[army.owner].parent_force):
					return {"error": ERR_UNAVAILABLE, "reason": "Target force relationship is outside the campaign"}
			else:
				if not hostile.has(army.owner):
					var relationship := Threat.enemy(state, building.owner, army.owner)
					if relationship["error"] != OK:
						return relationship
					hostile[army.owner] = relationship["value"]
				if not hostile[army.owner]:
					continue
			var reach := AttackRange.army_in_building_range(state, terrain, location, id)
			if reach["error"] != OK:
				return reach
			if reach["value"] and (selected < 0 or army.soldiers < smallest):
				selected = id
				smallest = army.soldiers
	return {"error": OK, "target": selected}

static func advance_statuses(state: GameState, terrain: RefCounted = null) -> Dictionary:
	var active: Array[RefCounted] = []
	for group: Dictionary in [state.cities, state.facilities, state.armies]:
		for military: RefCounted in group.values():
			if military.military_status == 0 or (military.military_flags & 2) != 0:
				continue
			if military is GameState.Army and military.route_waypoint >= 0 and terrain == null:
				return {"error": ERR_INVALID_PARAMETER, "reason": "A plotted waypoint requires campaign terrain"}
			var order: int = 52 if military.military_status in [4, 7] else military.order_type
			if military.status_days == 1 and military.military_status == 8:
				if order >= 38 and order <= 52:
					if not state.forces.has(military.owner) or not state.forces.has(state.forces[military.owner].parent_force):
						return {"error": ERR_UNAVAILABLE, "reason": "Status recovery requires the parent force"}
				elif military.morale <= 0:
					if military is GameState.Army:
						if (military.military_flags & 1) != 0 or military.officers.is_empty():
							return {"error": ERR_UNAVAILABLE, "reason": "Status recovery requires military loss resolution"}
					elif military.soldiers + military.secondary_soldiers > 0:
						return {"error": ERR_UNAVAILABLE, "reason": "Status recovery requires military loss resolution"}
			if not military is GameState.Army and order >= 38 and order <= 52:
				return {"error": ERR_UNAVAILABLE, "reason": "Garrison movement delay is not yet represented"}
			active.append(military)
	var events: Array[Dictionary] = []
	for military: RefCounted in active:
		var previous_status: int = military.military_status
		var first_event := events.size()
		var order: int = 52 if military.military_status in [4, 7] else military.order_type
		if order >= 38 and order <= 52:
			military.military_flags = (military.military_flags | 8) & ~0x40000
			if military is GameState.Army:
				military.movement_delay = maxi(0, military.movement_delay - 1)
		if military.status_days < 1:
			if military.military_status != 1:
				military.military_status = 1
				military.status_days = 0
		else:
			military.status_days -= 1
			if military.status_days == 0 and military.military_status in [4, 5, 6, 7]:
				if military is GameState.Army and military.military_status in [4, 7]:
					military.waypoint = -1
				military.military_status = 1
				var force: GameState.Force = state.forces.get(military.owner)
				if force != null and (force.id == state.player_force or (force.relation_flags & 1) != 0):
					if military is GameState.Army and not military.officers.is_empty():
						events.append(Feedback.army_recovered(state, military))
					elif not military is GameState.Army:
						events.append(Feedback.garrison_recovered(state, military))
			if military.status_days == 0 and military.military_status == 8:
				if order >= 38 and order <= 52:
					var lost := mini(military.morale - 1, 30)
					military.morale -= lost
					var parent: GameState.Force = state.forces[state.forces[military.owner].parent_force]
					if (parent.id == state.player_force or (parent.relation_flags & 1) != 0) and not military.officers.is_empty():
						events.append_array(Feedback.encouragement_expired(state, military, parent.id, lost))
				if military.morale > 0:
					military.military_status = 1
		# A visible opponent can recover without sending the player a report.
		if previous_status >= 4 and military.military_status == 1 and events.size() == first_event:
			if military is GameState.Army:
				events.append({"type": "status_changed", "army": military.id, "military_status": 1})
			else:
				var location: int = military.id + 50 if military is GameState.Facility else military.id
				events.append({"type": "status_changed", "building": location, "military_status": 1})
		if military is GameState.Army and military.route_waypoint >= 0:
			var square: Vector2i = military.position / 5
			var target_clear: bool = military.combat_target == -1 or military.military_status in [4, 7]
			if target_clear and military.route_waypoint == square.y * terrain.width + square.x:
				if not military.officers.is_empty():
					events.append_array(Feedback.route_waypoint_arrival(state, military))
				military.route_waypoint = -1
	return {"error": OK, "events": events}
