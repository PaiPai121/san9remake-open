extends RefCounted
## Construction composition and placement use the campaign's original
## district records, terrain flags and facility definitions.

const Launch = preload("res://core/commands/army_launch.gd")
const Definitions = preload("res://core/data/army_definitions.gd")
const Commander = preload("res://core/rules/city_commander.gd")
const FIRST_TYPE := 6
const LAST_TYPE := 16
const ENGINEER_FORMATION := 13
const ENGINEER_SHIP := 24
const SITE_OPEN := 0x80000


static func candidates(state: GameState, terrain: CampaignTerrain, force_id: int, city_id: int) -> Dictionary:
	var eligible := Launch.eligibility(state, force_id, city_id)
	if eligible["error"] != OK or not eligible["available"]:
		return eligible
	if terrain.construction_types.is_empty():
		return {"error": ERR_UNAVAILABLE}
	var vacant := terrain.construction_districts.keys().any(func(id: int) -> bool:
		return state.building(id) == null)
	if not vacant:
		return {"error": OK, "available": false, "reason_id": 0x1730, "people": eligible["people"]}
	if state.forces[force_id].funds < cost(state, terrain, 10, eligible["people"]):
		return {"error": OK, "available": false, "reason_id": 0x1701, "people": eligible["people"]}
	return {"error": OK, "available": true, "reason_id": 0x1731, "people": eligible["people"]}


static func cost(state: GameState, terrain: CampaignTerrain, type: int, officers: Array) -> int:
	var base := int(terrain.construction_types[type - FIRST_TYPE]["cost"])
	var builders := 0
	for officer_id: int in officers:
		if state.persons[officer_id].skill_levels[19] == 2:
			builders += 1
	var discount_base := 4 if state.companion_economy["reduced_construction_discount"] else 2
	return base * discount_base / (builders + discount_base)


static func can_build_type(state: GameState, terrain: CampaignTerrain, force_id: int, type: int, officers: Array) -> bool:
	if type < FIRST_TYPE or type > LAST_TYPE or officers.is_empty():
		return false
	if cost(state, terrain, type, officers) > state.forces[force_id].funds:
		return false
	return type != LAST_TYPE or officers.any(func(id: int) -> bool:
		return state.persons[id].skill_levels[20] == 2)


static func troops_limit(state: GameState, city: RefCounted, officers: Array[int]) -> int:
	if officers.is_empty():
		return 0
	var commander: GameState.Person = state.persons[Commander.best_officer(state, officers)]
	var ruler := state.forces[city.owner] as GameState.Force
	return mini(city.soldiers, Definitions.new(state.scenario_id).soldier_limit(commander, state.forces[ruler.parent_force]))


static func district_at(state: GameState, terrain: CampaignTerrain, type: int, cell: Vector2i) -> int:
	if type < FIRST_TYPE or type > LAST_TYPE or cell.x not in range(terrain.width) or cell.y not in range(terrain.height):
		return -1
	var square := cell.y * terrain.width + cell.x
	if not terrain.contains(square) or terrain.blocked[square] != 0:
		return -1
	var district := terrain.region_location(square)
	if not terrain.construction_districts.has(district) or state.building(district) != null:
		return -1
	var flag := 1
	if type in [10, 12, 14]:
		flag = 4
	elif type in [11, 13, 15]:
		flag = 2
	return district if (terrain.construction_flags[square] & flag) != 0 else -1


static func contact_cells(type: int, center: Vector2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = [center]
	if type not in [10, 12, 14]:
		cells.append_array([center + Vector2i.LEFT, center + Vector2i.RIGHT])
	if type not in [11, 13, 15]:
		cells.append_array([center + Vector2i.UP, center + Vector2i.DOWN])
	if type in [6, 7, 8, 9, 16]:
		cells.append_array([center + Vector2i(-1, -1), center + Vector2i(1, -1),
			center + Vector2i(-1, 1), center + Vector2i(1, 1)])
	return cells


static func work_per_day(troops: int, leadership: int) -> int:
	var root := int(floor(sqrt(float(troops)) + 0.5))
	return maxi(1, (maxi(1, leadership / 20) + 5) * (root / 30))


static func is_order(order: int) -> bool:
	return order >= FIRST_TYPE + 34 and order <= LAST_TYPE + 34


static func district_for(terrain: RefCounted, army: GameState.Army) -> int:
	var cell := army.construction_cell
	return terrain.region_location(cell.y * terrain.width + cell.x)


static func abandon_site(state: GameState, terrain: RefCounted, army: GameState.Army) -> GameState.Facility:
	var site: GameState.Facility
	if (army.military_flags & SITE_OPEN) != 0:
		var district := district_for(terrain, army)
		site = state.facilities.get(district - 50)
		if site != null and site.under_construction:
			state.facilities.erase(site.id)
		else:
			site = null
		army.military_flags &= ~SITE_OPEN
	army.construction_cell = Vector2i(-1, -1)
	return site


static func in_work_range(army: GameState.Army) -> bool:
	if army.route_waypoint >= 0 or army.waypoint >= 0:
		return false
	for cell: Vector2i in contact_cells(army.order_type - 34, army.construction_cell):
		if army.position.distance_squared_to(cell * 5 + Vector2i(2, 2)) <= 30:
			return true
	return false


static func prepare(state: GameState, terrain: CampaignTerrain, city_id: int, type: int, cell: Vector2i,
		officers: Array[int], troops: int, settings: Array[bool], waypoint := -1) -> Dictionary:
	var city := state.building(city_id)
	if city == null or settings.size() != 4 or officers.size() > 5:
		return {"error": ERR_INVALID_PARAMETER}
	var eligible := candidates(state, terrain, city.owner, city_id)
	if eligible["error"] != OK or not eligible["available"]:
		return {"error": ERR_UNAVAILABLE}
	var selected: Array[int] = []
	for id: int in officers:
		if id not in eligible["people"] or id in selected:
			return {"error": ERR_INVALID_PARAMETER}
		selected.append(id)
	if not can_build_type(state, terrain, city.owner, type, selected) or troops < 1 or troops > troops_limit(state, city, selected):
		return {"error": ERR_INVALID_PARAMETER}
	if district_at(state, terrain, type, cell) == -1:
		return {"error": ERR_INVALID_PARAMETER}
	if waypoint != -1 and not terrain.can_use_waypoint(waypoint):
		return {"error": ERR_INVALID_PARAMETER}
	var simulation := state.begin_simulation()
	var candidate := simulation.candidate
	var leader := Commander.best_officer(candidate, selected)
	selected.erase(leader)
	selected.push_front(leader)
	var positions: Array = Definitions.new(state.scenario_id).formation_positions[ENGINEER_FORMATION]
	var assignments := []
	for index in selected.size():
		assignments.append({"position": int(positions[index]), "tactic": candidate.persons[selected[index]].default_tactic})
	var launched := Launch.launch(candidate, city_id, selected, troops, ENGINEER_FORMATION, true, false, ENGINEER_SHIP, assignments)
	if launched["error"] != OK:
		return launched
	var army: GameState.Army = candidate.armies[launched["army"]]
	army.order_type = type + 34
	army.construction_cell = cell
	army.route_waypoint = waypoint
	army.military_flags |= 0x1010000
	for index in settings.size():
		if settings[index]:
			army.military_flags |= 0x1000 << index
	candidate.forces[city.owner].funds -= cost(state, terrain, type, officers)
	Commander.select(candidate, candidate.building(city_id))
	return {"error": OK, "before": simulation.before, "after": candidate.to_snapshot(), "army": army.id}
