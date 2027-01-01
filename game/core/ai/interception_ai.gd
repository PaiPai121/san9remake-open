extends RefCounted
## Interception checks enemy routes before choosing a sortie.

const TacticAvailability = preload("res://core/rules/tactic_availability.gd")
const Paths := preload("res://core/sim/campaign_path.gd")
const Costs := preload("res://core/sim/path_costs.gd")
const Definitions := preload("res://core/data/army_definitions.gd")
const Threat := preload("res://core/sim/army_threat.gd")
const Launch := preload("res://core/commands/army_launch.gd")
const Orders := preload("res://core/commands/army_order.gd")
const Commander := preload("res://core/rules/city_commander.gd")
const Compatibility := preload("res://core/rules/patrol.gd")
const GarrisonRelief := preload("res://core/ai/garrison_relief_ai.gd")

const RESPONSE_GARRISON := 20000
const RESPONSE_DAYS := 20


static func run_turn(state: GameState, terrain: RefCounted, force_id: int) -> Dictionary:
	var force: GameState.Force = state.forces[force_id]
	for group: Dictionary in [state.cities, state.facilities]:
		for military: RefCounted in group.values():
			if military.military_status != 0 and (military.military_flags & 8) != 0:
				return {"error": ERR_UNAVAILABLE, "reason": "Interception requires active target selection"}
	for army: GameState.Army in state.armies.values():
		if army.military_status == 0 or (army.military_flags & 2) != 0:
			continue
		# The easier setting waits for the active marching flag. On the
		# higher setting an assembled army's route can already trigger a sortie.
		if state.difficulty == 0 and (army.military_flags & 8) == 0:
			continue
		# The route scan selects armies whose current command still has a
		# map destination. An independent combat target owns this step.
		if army.target_army >= 250 or army.combat_target >= 250:
			continue
		if army.order_type not in [38, 39, 52] and army.military_status not in [4, 7]:
			continue
		var owner: GameState.Force = state.forces[army.owner]
		var parent: GameState.Force = state.forces[owner.parent_force]
		if parent.id == force.parent_force:
			continue
		var hostile := Threat.enemy(state, force_id, owner.id)
		if hostile["error"] != OK:
			return hostile
		if not hostile["value"]:
			continue
		if friendly_route_is_clear(state, terrain, army, parent):
			continue
		var result := _choose_city_response(state, terrain, force, army)
		if result["error"] != OK:
			return result
		if result.has("city"):
			var dispatched := _launch(state, terrain, force, army, result)
			if dispatched["error"] != OK or not dispatched["events"].is_empty():
				return dispatched
	return GarrisonRelief.run_turn(state, terrain, force_id)


static func redeploy_for_defense(state: GameState, force_id: int, terrain: RefCounted) -> Dictionary:
	var force: GameState.Force = state.forces[force_id]
	var root: GameState.Force = state.forces[force.parent_force]
	var events: Array[Dictionary] = []
	if terrain == null:
		return {"error": ERR_INVALID_PARAMETER, "reason": "Redeployment requires terrain"}
	if (root.relation_flags & 4) != 0:
		return _recall_tribal_armies(state, force_id, terrain)
	var available: Array[GameState.Army] = []
	var threatened: Array[int] = []
	for unit: GameState.Army in state.armies.values():
		if unit.military_status not in [1, 8] or (unit.military_flags & 0xb) != 8:
			continue
		if unit.owner == force.id and unit.military_status == 1:
			available.append(unit)
			continue
		if unit.order_type != 38 or state.forces[state.forces[unit.owner].parent_force].ruler == root.ruler:
			continue
		for target_id: int in [unit.target_building, unit.combat_target]:
			var target := state.building(target_id)
			if target != null and target.owner == force.id and target_id not in threatened and Orders.can_advance_to(state, force.id, target):
				threatened.append(target_id)
	if available.is_empty():
		return {"error": OK, "events": events}
	threatened.sort()
	var paths := Paths.new(terrain)
	var definitions := Definitions.new(state.scenario_id, state)
	for location: int in threatened:
		var target := state.building(location)
		var reserve := _relief_reserve(state, paths, definitions, location, root.ruler)
		if reserve["error"] != OK:
			return reserve
		var covered: int = target.soldiers
		if covered >= int(reserve["soldiers"]):
			continue
		var candidates: Array[Dictionary] = []
		for unit: GameState.Army in available:
			var travel := _travel_days(state, paths, definitions, unit, location)
			if travel.get("unreachable", false):
				continue
			if travel["error"] != OK:
				return travel
			if int(travel["days"]) >= 10:
				continue
			if unit.target_building == location and unit.order_type in [39, 52]:
				covered += unit.soldiers + unit.secondary_soldiers / 2
			else:
				candidates.append({"unit": unit, "days": int(travel["days"])})
		candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return a["days"] < b["days"] if a["days"] != b["days"] else a["unit"].id < b["unit"].id)
		for entry: Dictionary in candidates:
			if covered >= int(reserve["soldiers"]):
				break
			var unit: GameState.Army = entry["unit"]
			var ordered := Orders.assign_friendly_advance(state, unit.id, location, 0, terrain)
			if ordered != OK:
				return {"error": ordered}
			available.erase(unit)
			covered += unit.soldiers + unit.secondary_soldiers / 2
			events.append({"type": "ai_defend_city", "army": unit.id, "city": location})
	return {"error": OK, "events": events}


static func _recall_tribal_armies(state: GameState, force_id: int, terrain: RefCounted) -> Dictionary:
	var events: Array[Dictionary] = []
	var paths := Paths.new(terrain)
	for home: RefCounted in state.cities.values() + state.facilities.values():
		if home.owner != force_id or home.military_status == 0 or Costs.BUILDING_CLASSES[home.building_type] not in [0, 2]:
			continue
		var location: int = home.id if home is GameState.City else home.id + 50
		for unit: GameState.Army in state.armies.values():
			if unit.owner != force_id or unit.military_status != 1 or (unit.military_flags & 0xb) != 8 or unit.order_type != 38:
				continue
			var target := state.building(unit.combat_target)
			if target == null or target.military_status == 0:
				target = state.building(unit.target_building)
			if target != null and target.military_status != 0:
				var owner: GameState.Force = state.forces.get(target.owner)
				if not target is GameState.City or target.soldiers >= 10000 or (owner != null and owner.parent_force == state.player_force):
					continue
			else:
				var field_target: GameState.Army = state.armies.get(unit.target_army)
				if field_target != null and field_target.military_status != 0 and field_target.soldiers > 0:
					continue
			var route := paths.army_to_building(state, unit.id, location)
			if route["error"] != OK:
				return route
			if not route["reached"]:
				continue
			var ordered := Orders.assign_friendly_advance(state, unit.id, location, 0, terrain)
			if ordered != OK:
				return {"error": ordered, "army": unit.id, "target": location}
			events.append({"type": "ai_defend_city", "army": unit.id, "city": location})
	return {"error": OK, "events": events}


static func _relief_reserve(state: GameState, paths: RefCounted, definitions: RefCounted, location: int, ruler: int) -> Dictionary:
	var near := 0
	for threat: GameState.Army in state.armies.values():
		if threat.order_type != 38 or threat.military_status not in [1, 8] or (threat.military_flags & 10) != 8:
			continue
		if location not in [threat.target_building, threat.combat_target] or state.forces[state.forces[threat.owner].parent_force].ruler == ruler:
			continue
		var distance := _travel_days(state, paths, definitions, threat, location)
		if distance.get("unreachable", false):
			continue
		if distance["error"] != OK:
			return distance
		if int(distance["days"]) <= 4:
			near += 1
	return {"error": OK, "soldiers": 6000 + mini(20000, near * 4000)}


static func _travel_days(state: GameState, paths: RefCounted, definitions: RefCounted, unit: GameState.Army, location: int) -> Dictionary:
	var land := int(definitions.formation_parameter(unit.formation, "speed"))
	var water := int(definitions.formation_parameter(20 if unit.ship < 0 else unit.ship, "speed"))
	return paths.army_travel_days(state, unit.id, location, land, water)


static func _choose_city_response(state: GameState, terrain: RefCounted, force: GameState.Force, army: GameState.Army) -> Dictionary:
	var returning := army.military_status in [4, 7] or army.order_type == 52
	var location := army.source_city if returning else army.target_building
	if (not returning and army.order_type not in [38, 39]) or state.building(location) == null:
		return {"error": ERR_UNAVAILABLE, "army": army.id, "reason": "Interception requires its field target selection"}
	var paths := Paths.new(terrain)
	var route := paths.army_to_building(state, army.id, location)
	if route["error"] != OK:
		return route
	if not route["reached"]:
		return {"error": OK}
	var threatened := _first_threatened_building(state, terrain, army, route["cells"])
	if threatened["error"] != OK:
		return threatened
	var reference := CampaignLoader.region_reference(state.scenario_id)
	var definitions := Definitions.new(state.scenario_id, state)
	var land_speed: int = definitions.formation_parameter(army.formation, "speed")
	var water_speed: int = definitions.formation_parameter(20 if army.ship < 0 else army.ship, "speed")
	for city: GameState.City in state.cities.values():
		if city.owner != force.id or city.military_status != 1 or city.soldiers < RESPONSE_GARRISON or city.officers.size() < 2:
			continue
		var direct := army.order_type == 38 and not returning and city.id == location
		if not direct and threatened["building"] != city.id and threatened["building"] not in reference["graph"][city.id]:
			continue
		var arrival := paths.army_travel_days(state, army.id, city.id, land_speed, water_speed)
		if arrival.get("unreachable", false):
			continue
		if arrival["error"] != OK:
			return arrival
		if int(arrival["days"]) + army.movement_delay >= RESPONSE_DAYS:
			continue
		var officers := _available_officers(state, city, definitions)
		if officers.size() < 2 or definitions.soldier_limit(state.persons[officers[0]], force) < 8000:
			continue
		var gap: int = int(arrival["days"])
		return {"error": OK, "city": city.id, "officers": officers,
			"delay": maxi(0, army.movement_delay + gap - 10) if direct else army.movement_delay}
	return {"error": OK}


static func _launch(state: GameState, terrain: RefCounted, force: GameState.Force, enemy: GameState.Army, response: Dictionary) -> Dictionary:
	var city: GameState.City = state.cities[response["city"]]
	var officers: Array[int] = response["officers"]
	var commander: GameState.Person = state.persons[officers.pop_front()]
	officers.sort_custom(func(a: int, b: int) -> bool:
		return Compatibility.compatibility_distance(state.persons[a].compatibility, commander.compatibility) < Compatibility.compatibility_distance(state.persons[b].compatibility, commander.compatibility))
	var selected: Array[int] = [commander.id]
	selected.append_array(officers.slice(0, mini(5, (officers.size() + 1) / 2) - 1))
	var definitions := Definitions.new(state.scenario_id, state)
	var paths := Paths.new(terrain)
	var attacks := 0
	for army: GameState.Army in state.armies.values():
		if army.order_type != 38 or (army.military_flags & 0xa) != 8:
			continue
		var target := army.combat_target if army.combat_target >= 0 else army.target_building
		if target != city.id:
			continue
		var land_speed: int = definitions.formation_parameter(army.formation, "speed")
		var water_speed: int = definitions.formation_parameter(army.ship if army.ship >= 0 else 20, "speed")
		var distance := paths.army_travel_days(state, army.id, city.id, land_speed, water_speed)
		if distance.get("unreachable", false):
			continue
		if distance["error"] != OK:
			return distance
		if int(distance["days"]) < 8:
			attacks += 1
	var reserve := 8000 + mini(20000, attacks * 4000)
	var soldiers := mini(city.soldiers - reserve, mini(25000, definitions.soldier_limit(commander, force)))
	if soldiers < 8000:
		return {"error": OK, "events": []}
	var tactics: Array[int] = []
	var groups := [0, 0, 0, 0]
	for id: int in selected:
		var person: GameState.Person = state.persons[id]
		var tactic := _land_tactic(state, person, definitions)
		tactics.append(tactic)
		if tactic >= 0:
			groups[int(definitions.tactic_groups[tactic])] += 1
	var formation := _land_formation(state, selected, groups, enemy)
	var ship := 20
	var cost: int = definitions.formation_parameter(formation, "cost") + definitions.formation_parameter(ship, "cost")
	if cost > force.funds:
		return {"error": OK, "events": []}
	var placements := []
	for index in selected.size():
		placements.append({"position": int(definitions.formation_positions[formation][index]), "tactic": tactics[index]})
	var launch := Launch.launch(state, city.id, selected, soldiers, formation, false, false, ship, placements)
	if launch["error"] != OK:
		return launch
	var army: GameState.Army = state.armies[launch["army"]]
	var error := Orders.assign_intercept(state, army.id, enemy.id, terrain)
	if error != OK:
		return {"error": error}
	army.military_flags |= 0x10000 | 0x2000 | 0x8000
	army.movement_delay = int(response["delay"])
	force.funds -= cost
	Commander.select(state, city)
	return {"error": OK, "events": [{"type": "interception", "force": force.id, "army": army.id, "city": city.id, "target": enemy.id}]}


static func _land_tactic(state: GameState, person: GameState.Person, definitions: RefCounted) -> int:
	var best := -1
	var score := -1
	var levels := TacticAvailability.levels(state, person)
	for id in range(12):
		if levels[id] <= 0:
			continue
		var strength: int = definitions.tactic_power(state, id)
		var value := strength * 1024 + person.proficiency[int(definitions.tactic_groups[id])]
		if value > score:
			score = value
			best = id
	return best


static func _land_formation(state: GameState, officers: Array[int], counts: Array, enemy: GameState.Army) -> int:
	var foot: int = counts[0]
	var horse: int = counts[1]
	var mounted_archers: int = counts[2]
	var archers: int = counts[3]
	if foot + horse + mounted_archers + archers == 0:
		return 7
	if horse >= foot and mounted_archers == 0 and archers <= horse:
		var best_strength := 0
		for id: int in officers:
			best_strength = maxi(best_strength, state.persons[id].effective_strength)
		if enemy.officers.is_empty() or best_strength > state.persons[enemy.officers[0]].effective_strength:
			return 3
	if mounted_archers + archers >= maxi(foot, maxi(horse, horse + mounted_archers)):
		return 5
	if horse + mounted_archers >= maxi(foot, maxi(horse, mounted_archers + archers)):
		return 2
	return state.rng.randi_range(0, 1)


static func _available_officers(state: GameState, city: GameState.City, definitions: RefCounted) -> Array[int]:
	var roster: Array[int] = []
	for id: int in city.officers:
		if state.persons[id].status in [0, 1, 2, 3] and not state.persons[id].acted:
			roster.append(id)
	roster.sort_custom(func(a: int, b: int) -> bool:
		return definitions.commander_priority(state.persons[a]) > definitions.commander_priority(state.persons[b]))
	return roster


static func _first_threatened_building(state: GameState, terrain: RefCounted, army: GameState.Army, cells: PackedInt32Array) -> Dictionary:
	var source_location: int = terrain.region_location(cells[0])
	for cell: int in cells:
		var id: int = terrain.region_location(cell)
		if id < 0 or id == source_location:
			continue
		var building: RefCounted = state.cities.get(id) if id < 50 else state.facilities.get(id - 50)
		if building == null or building.military_status == 0:
			continue
		var category: int = Costs.BUILDING_CLASSES[building.building_type]
		if category in [7, 8, 9, 10]:
			return {"error": OK, "building": id}
		var relationship := Threat.enemy(state, army.owner, building.owner)
		if relationship["error"] != OK:
			return relationship
		if relationship["value"]:
			return {"error": OK, "building": id}
	return {"error": OK, "building": -1}


static func friendly_route_is_clear(state: GameState, terrain: RefCounted, army: GameState.Army, parent: GameState.Force) -> bool:
	var destination: GameState.City = state.cities.get(army.target_building)
	if army.order_type not in [39, 52] or army.waypoint >= 0 or army.military_status in [4, 7] or army.combat_target >= 0 or (army.military_flags & (4 | 0x400000)) != 0:
		return false
	if destination == null or destination.owner != army.owner or destination.military_status == 0:
		return false
	var path := Paths.new(terrain).army_to_city(state, army.id, destination.id)
	if path["error"] != OK or not path["reached"]:
		return false
	var origin: int = terrain.building_at(state, path["cells"][0])
	for square: int in path["cells"]:
		var region: int = terrain.region_location(square)
		if region >= 0 and not terrain.building_rects.has(region) and region not in terrain.vacant_sites:
			return false
		var building_id: int = terrain.building_at(state, square)
		if building_id < 0:
			continue
		var building: RefCounted = state.cities[building_id] if building_id < 50 else state.facilities[building_id - 50]
		var kind: int = building.building_type
		var category: int = Costs.BUILDING_CLASSES[kind] if kind >= 0 and kind < Costs.BUILDING_CLASSES.size() else 11
		if category >= 7 and category <= 10:
			return false
		if building_id == origin or building.owner < 0:
			continue
		var building_force: GameState.Force = state.forces[building.owner]
		if state.forces[building_force.parent_force].ruler != parent.ruler:
			return false
	return true
