extends RefCounted
## Defensive advances from garrisons when interception cannot answer the attack.

const Definitions := preload("res://core/data/army_definitions.gd")
const Launch := preload("res://core/commands/army_launch.gd")
const Orders := preload("res://core/commands/army_order.gd")
const Paths := preload("res://core/sim/campaign_path.gd")
const Costs := preload("res://core/sim/path_costs.gd")
const Threat := preload("res://core/sim/army_threat.gd")
const Commander := preload("res://core/rules/city_commander.gd")
const Tactics := preload("res://core/rules/tactic_availability.gd")
const Calendar := preload("res://core/ai/ai_opening_orders.gd")

const FORMATION := 6
const SHIP := 20


static func run_turn(state: GameState, terrain: RefCounted, force_id: int) -> Dictionary:
	var force: GameState.Force = state.forces[force_id]
	var paths := Paths.new(terrain)
	var definitions := Definitions.new(state.scenario_id, state)
	var attacked := {}
	var approaching := {}
	var support := {}
	for unit: GameState.Army in state.armies.values():
		if unit.military_status == 0 or (unit.military_flags & 3) != 0:
			continue
		var location := unit.combat_target if unit.combat_target >= 0 else unit.target_building
		if state.forces[unit.owner].parent_force == force.parent_force:
			if unit.order_type in range(38, 53):
				support[unit.source_city] = int(support.get(unit.source_city, 0)) + unit.soldiers
			if unit.order_type == 39:
				support[location] = int(support.get(location, 0)) + unit.soldiers
			continue
		if unit.order_type != 38 or (unit.military_flags & 8) == 0 or unit.target_army >= 250:
			continue
		var site := state.building(location)
		if site == null or site.military_status != 1 or not state.forces.has(site.owner):
			continue
		if state.forces[site.owner].parent_force != force.parent_force:
			continue
		var hostile := Threat.enemy(state, site.owner, unit.owner)
		if hostile["error"] != OK:
			return hostile
		if not hostile["value"]:
			continue
		attacked[location] = int(attacked.get(location, 0)) + unit.soldiers
		var land: int = definitions.formation_parameter(unit.formation, "speed")
		var water: int = definitions.formation_parameter(SHIP if unit.ship < 0 else unit.ship, "speed")
		var route := paths.army_travel_days(state, unit.id, location, land, water)
		if route.get("unreachable", false):
			continue
		if route["error"] != OK:
			return route
		if int(route["days"]) < 20:
			approaching[location] = int(approaching.get(location, 0)) + unit.soldiers
	var demands := {}
	for location: int in approaching:
		var target := state.building(location)
		var gap: int = int(approaching[location]) - target.soldiers - int(support.get(location, 0))
		if gap > 0:
			demands[location] = gap + (500000 if target is GameState.City else 0)
	var targets := demands.keys()
	targets.sort_custom(func(a: int, b: int) -> bool:
		return demands[a] > demands[b] if demands[a] != demands[b] else a < b)
	if targets.is_empty():
		return {"error": OK, "events": []}
	var budgets := _mobilization_budgets(state, paths, definitions, force, attacked)
	if budgets["error"] != OK:
		return budgets
	var available: Dictionary = budgets["sites"]
	for target: int in targets:
		var selected := _find_sender(state, paths, definitions, force, target, available)
		if selected["error"] != OK:
			return selected
		if selected.has("source"):
			return _send(state, terrain, definitions, selected, target)
	if state.companion_relay_relief and force.id == force.parent_force:
		var today := Calendar.day_index(state.year, state.month, state.day)
		for target: int in targets:
			if today < int(state.companion_relay_retry_day.get(str(target), 0)):
				continue
			var site := state.building(target)
			var expected: int = site.soldiers + int(support.get(target, 0))
			var shortage := int(approaching[target]) - expected
			if shortage > maxi(20000, expected) * 11 / 16:
				continue
			var district: int = target if site is GameState.City else site.city
			for neighbor: int in CampaignLoader.strategic_neighbors(state, district):
				var hub: GameState.City = state.cities.get(neighbor)
				if hub == null or hub.id == target or not Orders.can_advance_to(state, force.id, hub) or hub.officers.is_empty():
					continue
				var hub_strength: int = hub.soldiers + int(support.get(hub.id, 0))
				if int(available.get(hub.id, 0)) > 0 or int(approaching.get(hub.id, 0)) > hub_strength:
					continue
				# The original adds temporary pressure to queue the hub. The
				# amount is always positive and never changes the dispatched force.
				var selected := _find_sender(state, paths, definitions, force, hub.id, available)
				if selected["error"] != OK:
					return selected
				if selected.has("source"):
					var sent := _send(state, terrain, definitions, selected, hub.id)
					if sent["error"] == OK:
						state.companion_relay_retry_day[str(target)] = today + 20
						sent["events"][0]["relay_for"] = target
					return sent
	return {"error": OK, "events": []}


static func _mobilization_budgets(state: GameState, paths: RefCounted, definitions: RefCounted, force: GameState.Force, attacked: Dictionary) -> Dictionary:
	var relay := state.companion_relay_relief
	var available := {}
	var sites := state.cities.keys()
	for facility: int in state.facilities:
		sites.append(facility + 50)
	sites.sort()
	for source: int in sites:
		var site := state.building(source)
		var owner: GameState.Force = state.forces.get(site.owner)
		if owner == null or site.military_status in [0, 6] or site.under_construction or not Costs.is_garrison_type(site.building_type):
			continue
		if owner.id != force.id and (not relay or force.id != force.parent_force or owner.parent_force != force.id or (owner.relation_flags & 1) != 0):
			continue
		var reserve := int(attacked.get(source, 0))
		if relay and site is GameState.City:
			var backup := _nearby_reinforcements(state, paths, definitions, site)
			if backup["error"] != OK:
				return backup
			available[source] = maxi(0, mini(site.soldiers + int(backup["soldiers"]) - 10000, site.soldiers - 1 - reserve))
			continue
		if Costs.BUILDING_CLASSES[site.building_type] in [0, 2]:
			reserve = maxi(10000, reserve)
		if relay:
			reserve = maxi(reserve, _facility_guard(state, paths.terrain, source))
		available[source] = maxi(0, site.soldiers - reserve)
	return {"error": OK, "sites": available}


static func _facility_guard(state: GameState, terrain: RefCounted, source: int) -> int:
	var site := state.building(source)
	var center: Vector2i = terrain.building_rect(state, source).get_center()
	var neighbors: Array = CampaignLoader.region_reference(state.scenario_id)["graph"][source]
	for neighbor: int in neighbors:
		var city: GameState.City = state.cities.get(neighbor)
		if city != null and Orders.can_advance_to(state, site.owner, city):
			var nearby: Vector2i = terrain.building_rect(state, neighbor).get_center()
			if nearby.distance_squared_to(center) < 81 * 81:
				return 4999
	return 1


static func _nearby_reinforcements(state: GameState, paths: RefCounted, definitions: RefCounted, city: GameState.City) -> Dictionary:
	var soldiers := 0
	var root: int = state.forces[city.owner].parent_force
	for unit: GameState.Army in state.armies.values():
		if unit.order_type not in [39, 51, 52] or unit.target_building != city.id or unit.combat_target != -1 \
				or unit.military_status in [0, 4, 6] or state.forces[unit.owner].parent_force != root:
			continue
		var center: Vector2i = paths.terrain.building_rect(state, city.id).get_center()
		if unit.position.distance_squared_to(center) >= 31 * 31:
			var land: int = definitions.formation_parameter(unit.formation, "speed")
			var water: int = definitions.formation_parameter(SHIP if unit.ship < 0 else unit.ship, "speed")
			var travel: Dictionary = paths.army_travel_days(state, unit.id, city.id, land, water)
			if travel.get("unreachable", false):
				continue
			if travel["error"] != OK:
				return travel
			if int(travel["days"]) > 9:
				continue
		soldiers += unit.soldiers
	return {"error": OK, "soldiers": soldiers}


static func _find_sender(state: GameState, paths: RefCounted, definitions: RefCounted, force: GameState.Force,
		target: int, available: Dictionary) -> Dictionary:
	var cost: int = definitions.formation_parameter(FORMATION, "cost") + definitions.formation_parameter(SHIP, "cost")
	var nearest := {"error": OK}
	var shortest := 0x7fffffff
	if not Orders.can_advance_to(state, force.id, state.building(target)):
		return nearest
	var last_city := false
	if state.companion_relay_relief and state.cities.has(target) and state.cities[target].owner == force.id:
		last_city = state.cities.values().filter(func(city: GameState.City) -> bool: return city.owner == force.id).size() == 1
	for source: int in available:
		var site := state.building(source)
		if source == target or site.soldiers <= 1000 or state.forces[site.owner].funds < cost:
			continue
		var spare: int = available[source]
		if last_city and source >= 50:
			spare = site.soldiers - _facility_guard(state, paths.terrain, source)
		if spare <= 0:
			continue
		var roster: Array[int] = site.officers.filter(func(id: int) -> bool: return not state.persons[id].acted)
		if roster.is_empty():
			continue
		var route: Dictionary = paths.between_buildings(state, source, target)
		if route["error"] != OK:
			return route
		var cells: PackedInt32Array = route["cells"]
		if not route["reached"] or cells.size() >= shortest:
			continue
		var blocked := false
		for cell: int in cells:
			var via := state.building(paths.terrain.building_at(state, cell))
			if via == null or via.military_status == 0:
				continue
			if Costs.is_obstacle_type(via.building_type) or Threat.enemy(state, force.id, via.owner)["value"]:
				blocked = true
				break
		if blocked:
			continue
		roster.sort_custom(func(a: int, b: int) -> bool:
			return definitions.commander_priority(state.persons[a]) > definitions.commander_priority(state.persons[b]))
		var envoy: GameState.Person = state.persons[roster[0]]
		var city_or_gate: bool = Costs.BUILDING_CLASSES[site.building_type] in [0, 2]
		var limit: int = 10000 if city_or_gate else definitions.soldier_limit(envoy, state.forces[force.parent_force])
		nearest = {"error": OK, "source": source, "officer": envoy.id, "soldiers": mini(spare, limit), "cost": cost}
		shortest = cells.size()
	return nearest


static func _send(state: GameState, terrain: RefCounted, definitions: RefCounted, choice: Dictionary, target: int) -> Dictionary:
	var officer: GameState.Person = state.persons[choice["officer"]]
	var levels := Tactics.levels(state, officer)
	var tactic := -1
	var proficiency := -1
	for id in levels.size():
		var group: int = definitions.tactic_groups[id]
		if levels[id] <= 0 or group not in [0, 1, 2, 3, 7, 8]:
			continue
		if officer.proficiency[group] > proficiency or (officer.proficiency[group] == proficiency and definitions.tactic_power(state, id) > definitions.tactic_power(state, tactic)):
			tactic = id
			proficiency = officer.proficiency[group]
	var placement := {"position": 4, "tactic": tactic}
	var roster: Array[int] = [officer.id]
	var launched := Launch.launch(state, choice["source"], roster, choice["soldiers"], FORMATION, false, true, SHIP, [placement])
	if launched["error"] != OK:
		return launched
	var unit: GameState.Army = state.armies[launched["army"]]
	var error := Orders.assign_friendly_advance(state, unit.id, target, 0, terrain)
	if error != OK:
		return {"error": error}
	state.forces[unit.owner].funds -= int(choice["cost"])
	Commander.select(state, state.building(choice["source"]))
	return {"error": OK, "events": [{"type": "ai_defend_city", "army": unit.id, "city": target, "source": choice["source"]}]}
