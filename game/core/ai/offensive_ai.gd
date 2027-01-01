extends RefCounted
## The ordinary land offensive plans from frontier garrisons toward the
## current strategic rival. Orders are committed with the rest of the AI turn.

const TacticAvailability = preload("res://core/rules/tactic_availability.gd")
const Frontier := preload("res://core/ai/frontier.gd")
const Definitions := preload("res://core/data/army_definitions.gd")
const Compatibility := preload("res://core/rules/patrol.gd")
const Paths := preload("res://core/sim/campaign_path.gd")
const BuildingTypes := preload("res://core/sim/path_costs.gd")
const ArmyGeometry := preload("res://core/sim/army_geometry.gd")
const Threat := preload("res://core/sim/army_threat.gd")
const Launch := preload("res://core/commands/army_launch.gd")
const Orders := preload("res://core/commands/army_order.gd")
const Commander := preload("res://core/rules/city_commander.gd")
const Corps := preload("res://core/commands/corps_assignment.gd")
const AttackStrategy := preload("res://core/ai/attack_strategy.gd")

const ATTACK_NEARBY := 0x1000
const FISH_SCALE := 0
const WEDGE := 2
const LONG_SNAKE := 6
const SHANYUE := 18
const FIELD_TACTICS := {FISH_SCALE: Vector2i(0, 2), WEDGE: Vector2i(3, 8), 5: Vector2i(6, 11)}
const WEAPON_FORMATIONS := [[0, 1], [2, 3, 16, 17], [2, 5, 16], [4, 5, 8]]


## After the retreat pass, coordinate the remaining attacks before units depart.
static func prepare_departures(state: GameState, terrain: RefCounted, army_ids: Array) -> Dictionary:
	var formations := {}
	if not state.companion_ai_timed_departure and not state.companion_ai_tribal_formations and not state.companion_ai_field_formation:
		return {"error": OK, "formations": formations}
	var groups := {}
	for id: int in army_ids:
		var unit: GameState.Army = state.armies[id]
		if unit.order_type != 38 or unit.military_status not in [1, 8] or (unit.military_flags & 8) != 0 or unit.formation == LONG_SNAKE:
			continue
		var owner: GameState.Force = state.forces[unit.owner]
		if owner.id == state.player_force or (owner.relation_flags & 5) != 0:
			continue
		var target := state.building(unit.target_building)
		if target != null and target.military_status != 0:
			var key := Vector2i(owner.id, unit.target_building)
			var units: Array = groups.get_or_add(key, [])
			units.append(unit)
	var definitions := Definitions.new(state.scenario_id, state)
	var paths := Paths.new(terrain)
	for key: Vector2i in groups:
		var units: Array = groups[key]
		if units.size() < 2:
			continue
		if state.companion_ai_field_formation and units.size() > 2:
			_assign_field_formations(state, units, definitions, formations)
		var target_owner: GameState.Force = state.forces.get(state.building(key.y).owner)
		if state.companion_ai_tribal_formations and target_owner != null and (target_owner.id == state.player_force or (target_owner.relation_flags & 1) != 0):
			for unit: GameState.Army in units:
				if unit.formation == FISH_SCALE and state.rng.randi_range(0, 99) < 15:
					unit.formation = SHANYUE
					formations.get_or_add(unit.id, {})["formation"] = unit.formation
				elif unit.formation == WEDGE and state.rng.randi_range(0, 99) < 10:
					unit.formation = Definitions.WUHUAN
					formations.get_or_add(unit.id, {})["formation"] = unit.formation
		if state.companion_ai_timed_departure:
			var result := _assign_departure_dates(state, key.y, units, definitions, paths)
			if result != OK:
				return {"error": result, "reason": "Cannot estimate the coordinated attack's departure dates"}
	return {"error": OK, "formations": formations}


static func _assign_field_formations(state: GameState, units: Array, definitions: RefCounted, changes: Dictionary) -> void:
	var siege: Array = units.filter(func(unit: GameState.Army) -> bool: return (unit.military_flags & ATTACK_NEARBY) == 0)
	var convert := siege.size() - units.size() * 2 / 3
	if convert <= 0:
		return
	var parent: int = state.forces[units[0].owner].parent_force
	var grants := PackedInt32Array(CampaignLoader.region_reference(state.scenario_id)["forces"][parent]["provided_tactics"])
	var powers: Array[int] = []
	for tactic in range(12):
		powers.append(definitions.tactic_parameter(state, tactic, "tactic_power"))
	var ranked: Array[Dictionary] = []
	for unit: GameState.Army in siege:
		var choice := _field_formation(state, unit, powers, grants)
		choice["unit"] = unit
		ranked.append(choice)
	# The original descending sort retains the list order when both keys tie.
	ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["gain"] == b["gain"] and a["formation"] == b["formation"]:
			return a["unit"].id < b["unit"].id
		return a["formation"] > b["formation"] if a["gain"] == b["gain"] else a["gain"] > b["gain"])
	var already_field := units.filter(func(unit: GameState.Army) -> bool: return (unit.military_flags & ATTACK_NEARBY) != 0)
	units.assign(ranked.map(func(choice: Dictionary) -> GameState.Army: return choice["unit"]) + already_field)
	for index in convert:
		var choice := ranked[index]
		var unit: GameState.Army = choice["unit"]
		var formation: int = choice["formation"]
		var old_slots := PackedInt32Array(definitions.formation_positions[unit.formation])
		var new_slots: Array = definitions.formation_positions[formation]
		var placements := {}
		for id: int in unit.officers:
			var person: GameState.Person = state.persons[id]
			var slot := old_slots.find(person.formation_position)
			person.formation_position = int(new_slots[slot]) if slot >= 0 else 9
			person.default_tactic = choice["tactics"].get(id, person.default_tactic)
			placements[id] = {"position": person.formation_position, "tactic": person.default_tactic}
		unit.formation = formation
		unit.military_flags |= ATTACK_NEARBY
		changes[unit.id] = {"formation": formation, "attack_nearby": true, "placements": placements}


static func _field_formation(state: GameState, unit: GameState.Army, powers: Array[int], grants: PackedInt32Array) -> Dictionary:
	var armed: Array[GameState.Person] = []
	var siege_score := 0
	for id: int in unit.officers:
		var person: GameState.Person = state.persons[id]
		var tactic := person.default_tactic
		if tactic < 0 or tactic >= powers.size():
			continue
		armed.append(person)
		var compatible: bool = unit.formation in WEAPON_FORMATIONS[tactic / 3]
		# The original coefficients sit just below one and one half, with the
		# product rounded down to an even integer.
		siege_score += 2 * (maxi(0, powers[tactic] - 1) / (2 if compatible else 4))
	var best := {"formation": FISH_SCALE, "gain": -1 - siege_score, "tactics": {}}
	for formation: int in FIELD_TACTICS:
		var matched: Vector2i = FIELD_TACTICS[formation]
		var total := 0
		var tactics := {}
		for person: GameState.Person in armed:
			var power := -1
			var selected := -1
			for tactic in powers.size():
				if person.skill_levels[tactic] != 2 and not grants.has(tactic):
					continue
				var score := powers[tactic] if tactic >= matched.x and tactic <= matched.y else powers[tactic] / 2
				if score >= power:
					power = score
					selected = tactic
			total += maxi(0, power)
			tactics[person.id] = selected
		if total - siege_score > int(best["gain"]):
			best = {"formation": formation, "gain": total - siege_score, "tactics": tactics}
	return best


static func _assign_departure_dates(state: GameState, target: int, units: Array, definitions: RefCounted, paths: RefCounted) -> Error:
	var journeys := {}
	var total := 0
	var group_size := units.size()
	for unit: GameState.Army in units:
		if (unit.military_flags & ATTACK_NEARBY) != 0:
			continue
		var land: int = definitions.formation_parameter(unit.formation, "speed")
		var water: int = definitions.formation_parameter(20 if unit.ship < 0 else unit.ship, "speed")
		var travel: Dictionary = paths.army_travel_days(state, unit.id, target, land, water)
		if travel.get("unreachable", false):
			group_size -= 1
			continue
		if travel["error"] != OK:
			return travel["error"]
		var days: int = travel["days"]
		journeys[unit.id] = days
		total += days
	if group_size < 2:
		return OK
	var average := total / group_size
	var deviation := 0
	for days: int in journeys.values():
		deviation += absi(days - average)
	var reference := average + (deviation / group_size) / 2
	for id: int in journeys:
		state.armies[id].movement_delay = clampi(reference - int(journeys[id]), 0, 15)
	return OK


static func run_turn(state: GameState, terrain: RefCounted, force_id: int) -> Dictionary:
	var force: GameState.Force = state.forces[force_id]
	var events: Array[Dictionary] = []
	if force.funds < 500:
		return {"error": OK, "events": events}
	AttackStrategy.refresh(state)
	var definitions := Definitions.new(state.scenario_id, state)
	var sources: Array[GameState.City] = []
	for city: GameState.City in state.cities.values():
		if city.owner == force_id and _garrison_ready(city) and Frontier.is_frontier(state, force_id, city.id):
			sources.append(city)
	sources.sort_custom(func(a: GameState.City, b: GameState.City) -> bool: return a.soldiers > b.soldiers)
	var paths := Paths.new(terrain)
	var pressure: Variant = null
	var defense := GarrisonDefense.new()
	for city: GameState.City in sources:
		var reserve := maxi(10000, _incoming_troops(state, city.id) * 2 / 3)
		var spare: int = city.soldiers - reserve
		if spare < 10000:
			continue
		# No orders have been issued until the first city can spare a column.
		if pressure == null:
			pressure = _group_pressure(state, terrain, force)
		var strategic := _strategic_target(state, force, city.id, pressure, defense)
		if strategic["error"] != OK:
			return strategic
		var target: int = strategic["target"]
		if target < 0:
			continue
		var route := paths.between_buildings(state, city.id, target)
		if route["error"] != OK:
			return route
		if not route["reached"]:
			continue
		var objective := _first_objective(state, terrain, force_id, city.id, target, route["cells"])
		if objective["error"] != OK:
			return objective
		target = objective["target"]
		if target < 0:
			continue
		if not _can_join_attack(state, pressure, city.id, target) and not AttackStrategy.permits(state, force, city, state.building(target), spare, defense.at(state, target)):
			continue
		var dispatched := _dispatch(state, terrain, force, city, target, spare, definitions)
		if dispatched["error"] != OK:
			return dispatched
		if not dispatched["events"].is_empty():
			defense.waiting.clear()
		events.append_array(dispatched["events"])
	return {"error": OK, "events": events}


static func run_relief_turn(state: GameState, terrain: RefCounted, force_id: int) -> Dictionary:
	var force: GameState.Force = state.forces[force_id]
	var court: GameState.Force = state.forces[force.parent_force]
	if court.relief_periods == 0:
		return {"error": OK, "events": []}
	var target := state.building(court.relief_target)
	if target == null or target.military_status == 0 or target.owner == force.id or target.owner == court.relation_link:
		return {"error": OK, "events": []}
	if state.forces.has(target.owner):
		var opponent: GameState.Force = state.forces[state.forces[target.owner].parent_force]
		if opponent.id in [court.id, court.relation_link] or opponent.relation_link == court.id or court.relation_link == opponent.id:
			return {"error": OK, "events": []}
		if (court.relation_flags & opponent.relation_flags & 0x30) != 0 or court.relations[opponent.id] >= 60:
			return {"error": OK, "events": []}
	if state.armies.values().any(func(unit: GameState.Army) -> bool:
		return unit.owner == force_id and _ordered_attack_target(unit) == court.relief_target):
		return {"error": OK, "events": []}
	var district: int = court.relief_target if court.relief_target < 50 else target.city
	var sources: Array[GameState.City] = []
	for city: GameState.City in state.cities.values():
		if city.owner == force_id and city.soldiers >= 10000 and city.morale >= 70 and not city.officers.is_empty() and (district == city.id or district in CampaignLoader.strategic_neighbors(state, city.id)):
			sources.append(city)
	sources.sort_custom(func(a: GameState.City, b: GameState.City) -> bool: return a.cell.distance_squared_to(target.cell) < b.cell.distance_squared_to(target.cell))
	var paths := Paths.new(terrain)
	var definitions := Definitions.new(state.scenario_id, state)
	for city: GameState.City in sources:
		var reserve := maxi(10000, _incoming_troops(state, city.id) * 2 / 3)
		if city.soldiers - reserve < 10000:
			continue
		var route := paths.between_buildings(state, city.id, court.relief_target)
		if route["error"] != OK or not route["reached"]:
			continue
		var objective := _first_objective(state, terrain, force_id, city.id, court.relief_target, route["cells"])
		if objective["error"] != OK:
			return objective
		if objective["target"] >= 0:
			var dispatched := _dispatch(state, terrain, force, city, objective["target"], city.soldiers - reserve, definitions)
			if dispatched["error"] != OK or not dispatched["events"].is_empty():
				return dispatched
	return {"error": OK, "events": []}


static func _garrison_ready(building: RefCounted) -> bool:
	return building.military_status != 0 and building.soldiers > 0 and not building.officers.is_empty() and building.morale >= 90


static func _siege_distance(unit: GameState.Army, terrain: RefCounted, footprint: Rect2i) -> int:
	# Subtract doubled centers before rounding down each signed component.
	var body := ArmyGeometry.subcell_rect(unit, terrain)
	var delta := body.position + body.end - footprint.position - footprint.end
	return roundi(Vector2i(delta.x >> 1, delta.y >> 1).length())


static func _menace_days(state: GameState, unit: GameState.Army, soldiers: int, water: bool) -> int:
	if soldiers < 10000:
		return 12
	if unit.formation == 13:
		return 0
	if water:
		return 13 if unit.ship == 22 else (12 if unit.ship == 23 else 10)
	match unit.formation:
		8: return 15
		Definitions.CATAPULT: return 12
		4, 5: return 10
		WEDGE:
			var days := 8
			for id: int in unit.officers:
				if state.persons[id].default_tactic in [6, 7, 8]:
					days += 1
			return days
	return 8


static func _threatens_site(state: GameState, terrain: RefCounted, unit: GameState.Army, site: int) -> bool:
	var distance := _siege_distance(unit, terrain, terrain.building_rect(state, site))
	if distance <= 30:
		return true
	if distance > 60:
		return false
	var cell := unit.position / 5
	var square: int = cell.y * terrain.width + cell.x
	if not terrain.contains(square):
		return false
	var limit := _menace_days(state, unit, state.building(site).soldiers, terrain.terrain_groups[square] == 4)
	if limit == 0:
		return false
	var definitions := Definitions.new(state.scenario_id, state)
	var land := definitions.formation_parameter(unit.formation, "speed")
	var water := definitions.formation_parameter(20 if unit.ship < 0 else unit.ship, "speed")
	var travel := Paths.new(terrain).army_travel_days(state, unit.id, site, land, water)
	return travel["error"] == OK and travel["days"] <= limit


# Only player-held sites can affect group target selection. One player's
# column can threaten another player's garrison without a direct attack.
static func _nearby_pressure(state: GameState, terrain: RefCounted) -> Dictionary:
	var players := {}
	for corps: GameState.Force in state.forces.values():
		if corps.id == state.player_force or (corps.relation_flags & 1) != 0:
			players[corps.id] = true
	if players.size() < 2:
		return {}
	var columns: Array[GameState.Army] = []
	for unit: GameState.Army in state.armies.values():
		if unit.soldiers > 0 and players.has(unit.owner) and unit.military_status != 0 and (unit.military_flags & 3) == 0 and unit.combat_target < 0:
			columns.append(unit)
	if columns.is_empty():
		return {}
	var pressure := {}
	for sites: Dictionary in [state.cities, state.facilities]:
		for building: RefCounted in sites.values():
			if not players.has(building.owner) or building.military_status == 0 or not BuildingTypes.is_garrison_type(building.building_type):
				continue
			var site: int = building.id if building is GameState.City else building.location_id
			var troops := 0
			for unit in columns:
				if site == unit.target_building or not AttackStrategy.may_attack_garrison(state, building.owner, unit.owner):
					continue
				if _threatens_site(state, terrain, unit, site):
					troops += unit.soldiers
			if troops > 0:
				pressure[site] = Vector2i(troops, 0)
	return pressure


static func _group_pressure(state: GameState, terrain: RefCounted, force: GameState.Force) -> Dictionary:
	if not state.companion_ai_group_attack or force.corps_policy >= Corps.Policy.CONQUER_REALM:
		return {}
	var court: GameState.Force = state.forces[force.parent_force]
	if court.id == state.player_force or (court.relation_flags & 1) != 0:
		return {}
	# Planned attacks influence target selection. Only deployed units can
	# support a sortie, and that test uses the largest individual army.
	var pressure := _nearby_pressure(state, terrain)
	for unit: GameState.Army in state.armies.values():
		if unit.military_status == 0 or (unit.military_flags & 3) != 0:
			continue
		var site := unit.combat_target
		if site == -1:
			if unit.order_type != 38:
				continue
			site = unit.target_building
		elif site >= 250:
			var defender: GameState.Army = state.armies.get(site)
			site = unit.target_building
			var building := state.building(site)
			if defender == null or building == null or defender.owner != building.owner:
				continue
			if _siege_distance(unit, terrain, terrain.building_rect(state, site)) >= 40:
				continue
		var objective := state.building(site)
		if objective == null or not BuildingTypes.is_garrison_type(objective.building_type):
			continue
		var strength: Vector2i = pressure.get(site, Vector2i.ZERO)
		strength.x += unit.soldiers
		if _attack_target(unit) == site:
			strength.y = maxi(strength.y, unit.soldiers)
		pressure[site] = strength
	return pressure


static func _can_join_attack(state: GameState, pressure: Dictionary, source: int, target: int) -> bool:
	if not pressure.has(target) or pressure[target].y < 10000 or pressure.get(source, Vector2i.ZERO).y > 0:
		return false
	return Threat.player_garrison(state, target)


static func _group_target(state: GameState, force: GameState.Force, neighbors: PackedInt32Array, pressure: Dictionary) -> int:
	var graph: Array = CampaignLoader.region_reference(state.scenario_id)["graph"]
	for id: int in neighbors:
		if not Threat.player_garrison(state, id):
			continue
		var city: GameState.City = state.cities[id]
		if not AttackStrategy.may_attack_garrison(state, force.id, city.owner):
			continue
		if pressure.get(id, Vector2i.ZERO).x >= 9 * 1024:
			return id
		for site: int in graph[id]:
			if site < 50 or pressure.get(site, Vector2i.ZERO).x < 9 * 1024:
				continue
			var facility := state.building(site)
			if facility != null and facility.owner == city.owner:
				return id
	return -1


static func _strategic_target(state: GameState, force: GameState.Force, source: int, pressure := {}, defense := GarrisonDefense.new()) -> Dictionary:
	if force.corps_policy == Corps.Policy.CONQUER_SITE:
		var site := force.corps_target_site
		return {"error": OK, "target": site if Corps.can_target_site(state, force.parent_force, site) else -1}
	var assigned_realm := force.corps_policy == Corps.Policy.CONQUER_REALM
	if assigned_realm and not Corps.can_target_realm(state, force.parent_force, force.corps_target_force):
		return {"error": OK, "target": -1}
	var rival := force.corps_target_force if assigned_realm else force.ai_rival_force
	var target := -1
	var weakest := 0
	var fallback := -1
	var fallback_strength := 0
	var unoccupied_city := -1
	var neighbors := PackedInt32Array(CampaignLoader.strategic_neighbors(state, source))
	if not pressure.is_empty():
		var priority := _group_target(state, force, neighbors, pressure)
		if priority >= 0:
			return {"error": OK, "target": priority}
	for city_id: int in neighbors:
		var city: GameState.City = state.cities.get(city_id)
		if city == null or city.military_status == 0 or city.under_construction:
			continue
		var owner: GameState.Force = state.forces.get(city.owner)
		var realm_id: int = owner.parent_force if owner != null else city.owner
		if assigned_realm and realm_id != rival:
			continue
		if not assigned_realm:
			if BuildingTypes.is_unoccupied_garrison(city):
				if unoccupied_city < 0:
					unoccupied_city = city.id
				continue
			var hostility := Threat.enemy(state, force.id, city.owner)
			if hostility["error"] != OK:
				return hostility
			if not hostility["value"] or not AttackStrategy.accepts_city(state, force, realm_id):
				continue
		var strength := defense.at(state, city.id)
		for facility: GameState.Facility in state.facilities.values():
			if facility.city == city.id and facility.owner == city.owner and facility.military_status != 0:
				strength += defense.at(state, 50 + facility.id)
		if realm_id == rival and (target == -1 or strength < weakest):
			target = city.id
			weakest = strength
		if fallback == -1 or strength < fallback_strength:
			fallback = city.id
			fallback_strength = strength
	if target >= 0 or assigned_realm:
		return {"error": OK, "target": target}
	if fallback >= 0:
		return {"error": OK, "target": fallback}
	if unoccupied_city >= 0:
		return {"error": OK, "target": unoccupied_city}
	return _district_objective(state, force.id, source, neighbors, defense)


static func _district_objective(state: GameState, force_id: int, source: int, neighboring_cities: PackedInt32Array, defense: GarrisonDefense) -> Dictionary:
	var target := -1
	var weakest := 0
	for facility: GameState.Facility in state.facilities.values():
		if facility.military_status == 0 or facility.under_construction or not BuildingTypes.is_garrison_type(facility.building_type):
			continue
		if facility.city != source and facility.city not in neighboring_cities:
			continue
		if not BuildingTypes.is_unoccupied_garrison(facility):
			var hostility := Threat.enemy(state, force_id, facility.owner)
			if hostility["error"] != OK:
				return hostility
			if not hostility["value"]:
				continue
		var location := 50 + facility.id
		var strength := defense.at(state, location)
		if target < 0 or strength < weakest:
			target = location
			weakest = strength
	return {"error": OK, "target": target}


static func _first_objective(state: GameState, terrain: RefCounted, force_id: int, source: int, destination: int, cells: PackedInt32Array) -> Dictionary:
	for square: int in cells:
		var id: int = terrain.building_at(state, square)
		if id == -1 or id == source:
			continue
		var building := state.building(id)
		if building.under_construction or BuildingTypes.BUILDING_CLASSES[building.building_type] >= 7:
			continue
		for unit: GameState.Army in state.armies.values():
			if unit.owner == force_id and _attack_target(unit) == id:
				return {"error": OK, "target": -1}
		var hostility := Threat.enemy(state, force_id, building.owner)
		if hostility["error"] != OK:
			return hostility
		if hostility["value"]:
			return {"error": OK, "target": id}
	return {"error": OK, "target": destination}


static func _attack_target(unit: GameState.Army) -> int:
	return _ordered_attack_target(unit) if (unit.military_flags & 8) != 0 else -1


static func _ordered_attack_target(unit: GameState.Army) -> int:
	if (unit.military_flags & 2) != 0 or unit.military_status in [4, 7] or unit.order_type != 38:
		return -1
	return unit.combat_target if unit.combat_target >= 0 else unit.target_building


static func _incoming_troops(state: GameState, target: int) -> int:
	var troops := 0
	for unit: GameState.Army in state.armies.values():
		if _attack_target(unit) == target:
			troops += unit.soldiers
	return troops


class GarrisonDefense:
	var waiting := PackedInt64Array()

	func at(state: GameState, target: int) -> int:
		if waiting.is_empty():
			waiting.resize(250)
			for unit: GameState.Army in state.armies.values():
				if unit.military_status == 1 and (unit.military_flags & 0xb) == 0:
					waiting[unit.source_city] += unit.soldiers
		return state.building(target).soldiers + waiting[target]


static func _dispatch(state: GameState, terrain: RefCounted, force: GameState.Force, city: GameState.City, target: int, available: int, definitions: RefCounted) -> Dictionary:
	if not _attack_within_days(state, terrain, city.id, target):
		return {"error": OK, "events": []}
	var roster: Array[int] = []
	for id: int in city.officers:
		if state.persons[id].status in [0, 1, 2, 3] and not state.persons[id].acted:
			roster.append(id)
	if roster.is_empty():
		return {"error": OK, "events": []}
	roster.sort_custom(func(a: int, b: int) -> bool:
		return definitions.commander_priority(state.persons[a]) > definitions.commander_priority(state.persons[b]))
	var captain: GameState.Person = state.persons[roster.pop_front()]
	var allocated := mini(available, definitions.soldier_limit(captain, force))
	if allocated < 10000:
		return {"error": OK, "events": []}
	roster.sort_custom(func(a: int, b: int) -> bool:
		return Compatibility.compatibility_distance(state.persons[a].compatibility, captain.compatibility) < Compatibility.compatibility_distance(state.persons[b].compatibility, captain.compatibility))
	var selected: Array[int] = [captain.id]
	selected.append_array(roster.slice(0, mini(4, roster.size() / 2)))
	var tactics: Array[int] = []
	var groups := [0, 0, 0, 0]
	for id: int in selected:
		var tactic := _land_weapon(state, TacticAvailability.levels(state, state.persons[id]), definitions)
		tactics.append(tactic)
		if tactic >= 0:
			groups[int(definitions.tactic_groups[tactic])] += 1
	const SHIP := 20
	var ship_cost: int = definitions.formation_parameter(SHIP, "cost")
	var formation := _formation(state, selected, groups, force.funds - ship_cost, definitions)
	if formation < 0:
		return {"error": OK, "events": []}
	var first_position := clampi((85 - captain.effective_leadership) / 20, 0, 5 - selected.size())
	var placements := []
	for index in selected.size():
		placements.append({"position": int(definitions.formation_positions[formation][first_position + index]), "tactic": tactics[index]})
	var launched := Launch.launch(state, city.id, selected, allocated, formation, false, false, SHIP, placements)
	if launched["error"] != OK:
		return launched
	var id: int = launched["army"]
	var error := Orders.assign_building_attack(state, id, target, terrain)
	if error != OK:
		return {"error": error}
	var unit: GameState.Army = state.armies[id]
	unit.military_flags |= 0x10000 | 0x2000 | 0x8000
	force.funds -= ship_cost + int(definitions.formation_parameter(formation, "cost"))
	Commander.select(state, city)
	return {"error": OK, "events": [{"type": "offensive_sortie", "force": force.id, "army": id, "city": city.id, "target": target}]}


static func _attack_within_days(state: GameState, terrain: RefCounted, source: int, target: int) -> bool:
	var site := state.building(target)
	var district: GameState.City = site if site is GameState.City else state.cities.get(site.city)
	if district == null or district.attack_day_limit == 0:
		return true
	var lightly_defended: bool = site.soldiers <= 3000
	var limit := 30 if lightly_defended else district.attack_day_limit
	var travel := Paths.new(terrain).building_travel_days(state, source, target, 12, 20 if lightly_defended else 11)
	return travel["error"] == OK and travel["days"] <= limit


static func _land_weapon(state: GameState, levels: Array[int], definitions: RefCounted) -> int:
	var best := -1
	var strength := -1
	for tactic in range(12):
		if levels[tactic] <= 0:
			continue
		var power: int = definitions.tactic_power(state, tactic)
		if power > strength:
			best = tactic
			strength = power
	return best


static func _formation(state: GameState, officers: Array[int], groups: Array, funds: int, definitions: RefCounted) -> int:
	var available: Array[int] = []
	var levels := officers.map(func(id: int) -> Array[int]: return TacticAvailability.levels(state, state.persons[id]))
	for formation in Definitions.LAND_SORTIE_FORMATION_COUNT:
		if int(definitions.formation_parameter(formation, "cost")) > funds:
			continue
		if Definitions.REQUIRED_TACTICS.has(formation):
			var required: int = Definitions.REQUIRED_TACTICS[formation]
			if not levels.any(func(member: Array[int]) -> bool: return member[required] > 0):
				continue
		available.append(formation)
	if available.is_empty():
		return -1
	if groups[2] > 0 or groups[3] > 0:
		for formation: int in [8, 10, 2 if groups[3] == 0 else 5]:
			if formation in available:
				return formation
	available.sort_custom(func(a: int, b: int) -> bool:
		return definitions.formation_parameter(a, "siege") > definitions.formation_parameter(b, "siege"))
	return available[0]
