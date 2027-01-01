extends RefCounted
## Reissues the historical detachment when its garrison can field it.

const Launch := preload("res://core/commands/army_launch.gd")
const Orders := preload("res://core/commands/army_order.gd")
const History := preload("res://core/sim/historical_battle.gd")
const SHANYUE_RULER := 665


static func attack(state: GameState, terrain: RefCounted, force: int, route: Vector2i,
		officers: Array[int], soldiers: int, formation: int, ship: int, behavior_flags := 0) -> Dictionary:
	var launched := _launch(state, force, route.x, officers, soldiers, formation, ship, behavior_flags)
	if not launched.has("army"):
		return launched
	var order := Orders.assign_intercept(state, launched["army"], route.y, terrain) if route.y >= 250 \
		else Orders.assign_building_attack(state, launched["army"], route.y, terrain)
	return launched if order == OK else {"error": order}


static func reinforce(state: GameState, terrain: RefCounted, force: int, route: Vector2i,
		officers: Array[int], soldiers: int, formation: int, ship: int) -> Dictionary:
	if not Orders.can_advance_to(state, force, state.building(route.y)):
		return {"error": OK}
	var launched := _launch(state, force, route.x, officers, soldiers, formation, ship, 0)
	if not launched.has("army"):
		return launched
	var order := Orders.assign_friendly_advance(state, launched["army"], route.y, 0, terrain)
	return launched if order == OK else {"error": order}


static func shanyue_attack(state: GameState, terrain: RefCounted, route: Vector2i) -> Dictionary:
	var court := History.realm(state, state.person_force(SHANYUE_RULER))
	var garrison := state.building(route.x)
	if court == null or court.ruler != SHANYUE_RULER or SHANYUE_RULER not in garrison.officers:
		return {"error": OK}
	var escorts: Array[int] = []
	for id: int in garrison.officers:
		if state.persons[id].portrait == 683:
			escorts.append(id)
	if escorts.size() < 2:
		return {"error": OK}
	var lead := attack(state, terrain, court.id, route, [SHANYUE_RULER, escorts[0], escorts[1]], 20000, 18, 26)
	if lead.has("army") and escorts.size() >= 4:
		var flank := attack(state, terrain, court.id, route, [escorts[2], escorts[3]], 10000, 18, 26)
		if flank["error"] != OK:
			return flank
	return lead


static func _launch(state: GameState, force: int, site: int, officers: Array[int], soldiers: int,
		formation: int, ship: int, behavior_flags: int) -> Dictionary:
	var garrison := state.building(site)
	var owner: GameState.Force = state.forces.get(garrison.owner)
	if owner == null or owner.parent_force != force or garrison.military_status in [0, 6] or garrison.soldiers < soldiers:
		return {"error": OK}
	if not officers.all(func(id: int) -> bool: return id in garrison.officers):
		return {"error": OK}
	var launched := Launch.launch(state, site, officers, soldiers, formation, false, false, ship)
	if launched["error"] != OK:
		return launched
	var army: GameState.Army = state.armies[launched["army"]]
	army.military_flags |= 0x10000 | behavior_flags
	return launched
