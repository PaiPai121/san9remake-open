extends RefCounted
## PK's in-campaign editors validate an entire draft before writing the world.

const LIMIT := 1000000
const BuildingTypes := preload("res://core/sim/path_costs.gd")
const GarrisonCoverage := preload("res://core/rules/garrison_coverage.gd")
const Tactics := preload("res://core/rules/tactic_availability.gd")
const ABILITIES := ["leadership", "strength", "intelligence", "politics"]
const PERSONAL_FIELDS := ["honor", "ambition", "compatibility", "lifespan"]
const OFFICER_LIMITS := {"leadership": Vector2i(1, 100), "strength": Vector2i(1, 100),
	"intelligence": Vector2i(1, 100), "politics": Vector2i(1, 100), "honor": Vector2i(0, 15),
	"ambition": Vector2i(0, 15), "compatibility": Vector2i(0, 149), "lifespan": Vector2i(0, 7),
	"loyalty": Vector2i(0, 100), "disposition": Vector2i(0, 3)}
const CITY_TACTICS := [9, 10, 11, 23, 24, 25, 26, 30]
const COMPANION_CITY_TACTICS := [-1, 9, 10, 11, 23, 24, 25, 26, 27, 28, 29, 30]
const COMPANION_CITY_CAPS := {"max_garrison": Vector3i(10, 50, 10000), "max_order": Vector3i(4, 10, 100),
	"max_durability": Vector3i(6, 15, 100), "commerce_max": Vector3i(4, 10, 100), "agriculture_max": Vector3i(4, 10, 100),
	"attack_day_limit": Vector3i(20, 100, 1)}
const COMPANION_ATTACK_DAYS := [53, 52, 43, 52, 38, 40, 40, 46, 53, 34, 31, 30, 37, 44, 37, 45, 52, 56, 58, 54,
	56, 49, 42, 52, 28, 36, 52, 32, 46, 48, 54, 55, 52, 52, 52, 38, 49, 48, 49, 41, 55, 42, 43, 54, 42, 56, 40, 29, 35, 32]
const CITY_FIELDS := ["durability", "soldiers", "morale", "population", "military_population", "order",
	"commerce", "commerce_max", "agriculture", "agriculture_max", "max_durability",
	"extended_attack_range", "fortified_coverage", "defense_tactic"]
const FACILITY_FIELDS := ["durability", "soldiers", "morale"]
const OBSTACLE_FIELDS := ["durability"]


static func available(state: GameState) -> bool:
	return state.player_force >= 0 and state.head_mode not in [2, 9] and state.is_command_phase()


static func realm_candidates(state: GameState) -> Array[int]:
	var realms: Array[int] = []
	for force: GameState.Force in state.forces.values():
		if force.id == force.parent_force and (force.relation_flags & 4) == 0:
			realms.append(force.id)
	realms.sort()
	return realms


static func districts(state: GameState, realm: int) -> Array[int]:
	var ids: Array[int] = []
	for force: GameState.Force in state.forces.values():
		if force.parent_force == realm:
			ids.append(force.id)
	ids.sort()
	ids.erase(realm)
	ids.push_front(realm)
	return ids


static func apply_corps(state: GameState, changes: Dictionary) -> Error:
	if not available(state):
		return ERR_UNAVAILABLE
	for id: int in changes:
		var force: GameState.Force = state.forces.get(id)
		var root: GameState.Force = state.forces.get(force.parent_force) if force != null else null
		if root == null or (root.relation_flags & 4) != 0:
			return ERR_INVALID_PARAMETER
		var balance: Vector2i = changes[id]
		if (balance.x != force.funds and balance.x not in range(LIMIT + 1)) or (balance.y != force.food and balance.y not in range(LIMIT + 1)):
			return ERR_PARAMETER_RANGE_ERROR
	for id: int in changes:
		var force: GameState.Force = state.forces[id]
		var balance: Vector2i = changes[id]
		force.funds = balance.x
		force.food = balance.y
	return OK


static func has_officer_candidate(state: GameState) -> bool:
	for id in state.persons:
		if _officer_eligible(state.persons[id]):
			return true
	return false


static func officer_candidates(state: GameState) -> Array[int]:
	var ids: Array[int] = []
	for person: GameState.Person in state.persons.values():
		if _officer_eligible(person):
			ids.append(person.id)
	ids.sort_custom(func(a: int, b: int) -> bool: return state.persons[a].name_sort_key < state.persons[b].name_sort_key)
	return ids


static func _officer_eligible(person: GameState.Person) -> bool:
	return person != null and person.status in range(6) and person.id in range(850)


static func _loyalty_realm(state: GameState, person: GameState.Person) -> int:
	var force: GameState.Force = state.forces.get(state.person_force(person.id))
	return force.parent_force if force != null and person.status != 0 else -1


static func officer_values(state: GameState, person: GameState.Person, include_loyalty := true) -> Dictionary:
	var values := {"disposition": person.disposition, "proficiency": person.proficiency.duplicate(),
		"proficiency_talents": person.proficiency_talents, "skill_levels": person.skill_levels.duplicate()}
	for field: String in ABILITIES + PERSONAL_FIELDS:
		values[field] = person.get(field)
	var realm := _loyalty_realm(state, person) if include_loyalty else -1
	if realm >= 0:
		values["loyalty"] = person.force_affinity[realm]
	return values


static func officer_preview(state: GameState, person: GameState.Person, changes: Dictionary) -> GameState.Person:
	var preview := GameState.Person.new()
	for field: String in GameState.PERSON_FIELDS:
		preview.set(field, person.get(field))
	preview.force_affinity = person.force_affinity.duplicate()
	preview.proficiency = person.proficiency.duplicate()
	preview.skill_levels = person.skill_levels.duplicate()
	write_officer(state, preview, changes)
	return preview


static func write_officer(state: GameState, person: GameState.Person, changes: Dictionary) -> void:
	for field: String in ABILITIES:
		var baseline: int = person.get(field)
		var current: int = changes[field]
		var scaled_before := maxi(1, baseline * (10 - person.health) / 10)
		var scaled_after := maxi(1, current * (10 - person.health) / 10)
		person.set("effective_" + field, person.get("effective_" + field) + scaled_after - scaled_before)
		person.set(field, current)
	for field: String in PERSONAL_FIELDS:
		person.set(field, changes[field])
	person.disposition = changes["disposition"]
	if changes.has("loyalty"):
		person.force_affinity[_loyalty_realm(state, person)] = changes["loyalty"]
	person.proficiency.assign(changes["proficiency"])
	person.proficiency_talents = changes["proficiency_talents"]
	if person.skill_levels != changes["skill_levels"]:
		var before := Tactics.levels(state, person).count(0)
		person.skill_levels.assign(changes["skill_levels"])
		person.tactic_count += before - Tactics.levels(state, person).count(0)


static func apply_officers(state: GameState, changes: Dictionary) -> Error:
	if not available(state):
		return ERR_UNAVAILABLE
	for id: int in changes:
		var person: GameState.Person = state.persons.get(id)
		if not _officer_eligible(person):
			return ERR_INVALID_PARAMETER
		if not officer_values_valid(officer_values(state, person), changes[id]):
			return ERR_PARAMETER_RANGE_ERROR
	for id: int in changes:
		write_officer(state, state.persons[id], changes[id])
	return OK


static func officer_values_valid(before: Dictionary, after: Dictionary) -> bool:
	if before.size() != after.size() or not after.has_all(before.keys()):
		return false
	for field: String in OFFICER_LIMITS:
		if not after.has(field) or after[field] == before[field]:
			continue
		var limits: Vector2i = OFFICER_LIMITS[field]
		if after[field] is not int or after[field] < limits.x or after[field] > limits.y:
			return false
	if after["proficiency"].size() != 9 or after["skill_levels"].size() != before["skill_levels"].size():
		return false
	if ((after["proficiency_talents"] ^ before["proficiency_talents"]) & ~0xff8) != 0:
		return false
	for group in 9:
		var value: int = after["proficiency"][group]
		if value != before["proficiency"][group] and value not in range(1001):
			return false
	for tactic in after["skill_levels"].size():
		if after["skill_levels"][tactic] != before["skill_levels"][tactic] and (tactic >= 31 or after["skill_levels"][tactic] not in [0, 2]):
			return false
	return true


static func has_building_candidate(state: GameState, kind: StringName) -> bool:
	var sites: Dictionary = state.cities if kind == &"city" else state.facilities
	for id in sites:
		if _building_eligible(sites[id], kind):
			return true
	return false


static func building_candidates(state: GameState, kind: StringName) -> Array[int]:
	var ids: Array[int] = []
	if kind == &"city":
		for city: GameState.City in state.cities.values():
			if _building_eligible(city, kind):
				ids.append(city.id)
	else:
		for site: GameState.Facility in state.facilities.values():
			if _building_eligible(site, kind):
				ids.append(site.id + 50)
	ids.sort()
	return ids


static func _building_eligible(site: RefCounted, kind: StringName) -> bool:
	if site == null or site.military_status == 0 or site.under_construction:
		return false
	match kind:
		&"city":
			return site is GameState.City and site.owner >= 0
		&"facility":
			return site is GameState.Facility and site.owner >= 0 and BuildingTypes.is_garrison_type(site.building_type)
		&"obstacle":
			return site is GameState.Facility and BuildingTypes.is_obstacle_type(site.building_type)
	return false


static func building_values(site: RefCounted, kind: StringName) -> Dictionary:
	var fields := CITY_FIELDS if kind == &"city" else FACILITY_FIELDS if kind == &"facility" else OBSTACLE_FIELDS
	var result := {}
	for field: String in fields:
		result[field] = site.get(field)
	return result


static func building_preview(site: RefCounted, draft: Dictionary) -> RefCounted:
	var copy: RefCounted = GameState.City.new() if site is GameState.City else GameState.Facility.new()
	var fields := GameState.CITY_FIELDS if site is GameState.City else GameState.FACILITY_FIELDS
	for field: String in fields:
		copy.set(field, draft[field] if draft.has(field) else site.get(field))
	return copy


static func building_limits(site: RefCounted, draft: Dictionary, field: String) -> Vector2i:
	match field:
		"population": return Vector2i(3000, LIMIT)
		"military_population": return Vector2i(0, 500000)
		"soldiers": return Vector2i(0, GameState.garrison_capacity(site))
		"morale": return Vector2i(1, 100) if draft["soldiers"] > 0 else Vector2i.ZERO
		"order": return Vector2i(0, site.max_order)
		"commerce": return Vector2i(0, draft["commerce_max"])
		"agriculture": return Vector2i(0, draft["agriculture_max"])
		"durability": return Vector2i(1, draft.get("max_durability", site.max_durability))
		"commerce_max", "agriculture_max", "max_durability": return Vector2i(100, 1000)
	return Vector2i(-1, -1)


static func edit_building_number(draft: Dictionary, field: String, value: int) -> void:
	match field:
		"soldiers":
			if value == 0:
				draft["morale"] = 0
			elif draft["soldiers"] == 0:
				draft["morale"] = 70
		"commerce_max": draft["commerce"] = mini(draft["commerce"], value)
		"agriculture_max": draft["agriculture"] = mini(draft["agriculture"], value)
		"max_durability": draft["durability"] = mini(draft["durability"], value)
	draft[field] = value


static func set_companion_city_cap(city: GameState.City, field: String, value: int) -> void:
	city.set(field, value)
	match field:
		"max_garrison":
			city.soldiers = mini(city.soldiers, value)
			city.secondary_soldiers = mini(city.secondary_soldiers, value)
		"max_order": city.order = mini(city.order, value)
		"max_durability": city.durability = mini(city.durability, value)
		"commerce_max": city.commerce = mini(city.commerce, value)
		"agriculture_max": city.agriculture = mini(city.agriculture, value)


static func city_neighbor_slots(state: GameState, city: GameState.City) -> Array[int]:
	if not city.attack_neighbors.is_empty():
		return city.attack_neighbors.duplicate()
	var slots: Array[int] = [50, 50, 50, 50, 50, 50, 50, 50]
	var neighbors := CampaignLoader.strategic_neighbors(state, city.id)
	for index in neighbors.size():
		var neighbor := int(neighbors[index])
		if neighbor >= 0:
			slots[index] = neighbor
	return slots


static func select_city_defense(draft: Dictionary, tactic: int) -> void:
	if tactic in [39, 40]:
		var field := "fortified_coverage" if tactic == 39 else "extended_attack_range"
		var was_selected: bool = draft[field]
		draft["fortified_coverage"] = tactic == 39 and not was_selected
		draft["extended_attack_range"] = tactic == 40 and not was_selected
	elif tactic in CITY_TACTICS:
		draft["defense_tactic"] = -1 if draft["defense_tactic"] == tactic else tactic


static func apply_buildings(state: GameState, terrain: CampaignTerrain, kind: StringName, changes: Dictionary) -> Error:
	if not available(state):
		return ERR_UNAVAILABLE
	var refresh_coverage := false
	for id: int in changes:
		var site := state.building(id)
		if not _building_eligible(site, kind):
			return ERR_INVALID_PARAMETER
		var values: Dictionary = changes[id]
		var prior := building_values(site, kind)
		if not _building_values_valid(site, values, prior):
			return ERR_PARAMETER_RANGE_ERROR
		refresh_coverage = refresh_coverage or (kind == &"city" and values["fortified_coverage"] != site.fortified_coverage)
	for id: int in changes:
		var site := state.building(id)
		for field: String in changes[id]:
			site.set(field, changes[id][field])
	if refresh_coverage:
		GarrisonCoverage.refresh(state, terrain)
	return OK


static func _building_values_valid(site: RefCounted, values: Dictionary, prior: Dictionary) -> bool:
	if values.size() != prior.size() or not values.has_all(prior.keys()):
		return false
	if prior.has("fortified_coverage"):
		var tactics_changed: bool = values["fortified_coverage"] != prior["fortified_coverage"] or values["extended_attack_range"] != prior["extended_attack_range"]
		if tactics_changed and (values["fortified_coverage"] is not bool or values["extended_attack_range"] is not bool
				or (values["fortified_coverage"] and values["extended_attack_range"])):
			return false
		if values["defense_tactic"] != prior["defense_tactic"] and values["defense_tactic"] not in [-1] + CITY_TACTICS:
			return false
		for pair: Array in [["durability", "max_durability"], ["commerce", "commerce_max"], ["agriculture", "agriculture_max"]]:
			if values[pair[1]] != prior[pair[1]] and values[pair[0]] > values[pair[1]]:
				return false
	for field: String in values:
		var limits := building_limits(site, values, field)
		if limits.x < 0 or values[field] == prior[field]:
			continue
		if values[field] is not int or values[field] < limits.x or values[field] > limits.y:
			return false
	if prior.has("morale") and values["soldiers"] != prior["soldiers"]:
		if (values["soldiers"] == 0 and values["morale"] != 0) or (values["soldiers"] > 0 and values["morale"] == 0):
			return false
	return true
