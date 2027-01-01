extends RefCounted
## Original directed building adjacency, with live ownership inside the
## campaign and the source scenario's explicitly retained outside ownership.

const BuildingTypes = preload("res://core/sim/path_costs.gd")

static func is_frontier(state: GameState, force_id: int, building_id: int) -> bool:
	var data := CampaignLoader.region_reference(state.scenario_id)
	var target := _label(state, data, force_id, 2)
	if _building_label(state, data, building_id) != target:
		return false
	for neighbor: Variant in data["graph"][building_id]:
		var id := int(neighbor)
		if _valid_building(state, data, id) and _building_label(state, data, id) != target:
			return true
	return false


static func has_rival_garrison(state: GameState, force_id: int, rival_id: int, minimum_soldiers: int) -> bool:
	var data := CampaignLoader.region_reference(state.scenario_id)
	var force := _label(state, data, force_id, 2)
	var rival := _label(state, data, rival_id, 2)
	for id: int in data["graph"].size():
		if not _valid_building(state, data, id) or _building_label(state, data, id) != force:
			continue
		for neighbor: int in data["graph"][id]:
			if not _valid_building(state, data, neighbor) or _building_label(state, data, neighbor) != rival:
				continue
			var garrison: RefCounted = state.cities.get(neighbor) if neighbor < 50 else state.facilities.get(neighbor - 50)
			if garrison != null:
				if garrison.soldiers >= minimum_soldiers:
					return true
			elif data["buildings"][neighbor]["can_station_officers"]:
				return true
	return false


static func neighboring_realms(state: GameState, force_id: int) -> Array[int]:
	var data := CampaignLoader.region_reference(state.scenario_id)
	var target := _label(state, data, force_id, 2)
	var neighbors: Array[int] = []
	for id: int in data["graph"].size():
		if not _valid_building(state, data, id) or _building_label(state, data, id) != target:
			continue
		for neighbor: int in data["graph"][id]:
			if _valid_building(state, data, neighbor):
				var owner := _building_label(state, data, neighbor)
				if owner >= 0 and owner != target and owner not in neighbors:
					neighbors.append(owner)
	return neighbors


static func shares_border_with_ordinary_territory(state: GameState, force_id: int, building_id: int) -> bool:
	var data := CampaignLoader.region_reference(state.scenario_id)
	var realm := _label(state, data, force_id, 2)
	for neighbor: int in data["graph"][building_id]:
		if not _valid_building(state, data, neighbor):
			continue
		var owner := _building_label(state, data, neighbor)
		if owner == realm:
			continue
		if _ordinary_territory(state, data, owner):
			return true
	return false


## Cities and class-2 forts also watch the territory of neighboring cities.
static func is_ordinary_frontline(state: GameState, force_id: int, building_id: int) -> bool:
	if shares_border_with_ordinary_territory(state, force_id, building_id):
		return true
	var site := state.building(building_id)
	if not BuildingTypes.is_garrison_type(site.building_type) or BuildingTypes.BUILDING_CLASSES[site.building_type] not in [0, 2]:
		return false
	var data := CampaignLoader.region_reference(state.scenario_id)
	var realm := _label(state, data, force_id, 2)
	var parent: int = state.district_city(building_id, data["buildings"][building_id]["parent_city"])
	var neighboring_cities := CampaignLoader.strategic_neighbors(state, parent)
	for id in data["buildings"].size():
		var row: Dictionary = data["buildings"][id]
		var district := state.district_city(id, row["parent_city"])
		if not _valid_building(state, data, id) or (district != parent and district not in neighboring_cities):
			continue
		var owner := _building_label(state, data, id)
		if owner == realm or not _ordinary_territory(state, data, owner):
			continue
		var neighbor := state.building(id)
		var empty: bool = row["empty"] if neighbor == null else (neighbor.building_type < 0 and neighbor.durability == 0)
		if id < 50 or owner >= 0 or empty:
			return true
	return false


static func _ordinary_territory(state: GameState, data: Dictionary, owner: int) -> bool:
	var force: GameState.Force = state.forces.get(owner)
	return owner < 0 or ((force.relation_flags & 4) == 0 if force != null else bool(data["forces"][owner]["ordinary"]))


static func _valid_building(state: GameState, data: Dictionary, id: int) -> bool:
	var building: RefCounted = state.cities.get(id) if id < 50 else state.facilities.get(id - 50)
	return building.military_status != 0 if building != null else (not CampaignLoader.is_nationwide(state.campaign_id) and bool(data["buildings"][id]["valid"]))


static func _building_label(state: GameState, data: Dictionary, id: int) -> int:
	var building: RefCounted = state.cities.get(id) if id < 50 else state.facilities.get(id - 50)
	var owner: int = building.owner if building != null else int(data["buildings"][id]["owner"])
	# Original special facilities inherit ownership from their parent city.
	var parent_city: int = state.district_city(id, data["buildings"][id]["parent_city"])
	if bool(data["buildings"][id]["inherits_owner"]) and state.cities.has(parent_city):
		owner = state.cities[parent_city].owner
	return _label(state, data, owner, 3)


static func _label(state: GameState, data: Dictionary, force_id: int, levels: int) -> int:
	var current := force_id
	for level in levels:
		if current < 0 or current >= 50:
			return -1
		var force: GameState.Force = state.forces.get(current)
		if force == null and (CampaignLoader.is_nationwide(state.campaign_id) or not bool(data["forces"][current]["valid"])):
			return -1
		current = force.parent_force if force != null else int(data["forces"][current]["parent"])
	return current
