extends RefCounted
## Assigns a field order after the caller has checked command eligibility.
const Engagement = preload("res://core/sim/engagement.gd")
const Construction = preload("res://core/commands/construction.gd")
const BuildingTypes = preload("res://core/sim/path_costs.gd")
const SiegeClaims = preload("res://core/sim/siege_claims.gd")

static func assign_city_attack(state: GameState, army_id: int, city_id: int, terrain: RefCounted = null) -> Error:
	if not state.cities.has(city_id):
		return ERR_INVALID_PARAMETER
	return assign_building_attack(state, army_id, city_id, terrain)


static func assign_building_attack(state: GameState, army_id: int, location: int, terrain: RefCounted = null) -> Error:
	if not state.armies.has(army_id) or state.building(location) == null:
		return ERR_INVALID_PARAMETER
	var army: GameState.Army = state.armies[army_id]
	return _assign(state, army, 38, location, terrain)


static func assign_intercept(state: GameState, army_id: int, target_id: int, terrain: RefCounted) -> Error:
	if army_id == target_id or not state.armies.has(army_id) or not state.armies.has(target_id):
		return ERR_INVALID_PARAMETER
	var army: GameState.Army = state.armies[army_id]
	var result := _assign(state, army, 38, -1, terrain)
	if result == OK:
		army.target_army = target_id
	return result


static func assign_friendly_advance(state: GameState, army_id: int, location: int, delay: int, terrain: RefCounted = null) -> Error:
	var army: GameState.Army = state.armies.get(army_id)
	var site := state.building(location)
	if army == null or site == null or delay < 0 or delay > 9:
		return ERR_INVALID_PARAMETER
	if army.military_status in [0, 4, 7] or (army.military_flags & 3) != 0 or not can_advance_to(state, army.owner, site):
		return ERR_UNAVAILABLE
	var prior_order := army.order_type
	var result := _assign(state, army, 39, location, terrain)
	if result != OK:
		return result
	if prior_order == 38 or (prior_order >= 40 and prior_order <= 50):
		army.military_flags |= 0x40000
	army.military_flags |= 0x10000
	army.movement_delay = delay
	return OK


static func can_advance_to(state: GameState, owner: int, site: RefCounted) -> bool:
	if site == null or site.military_status == 0 or site.under_construction or not BuildingTypes.is_garrison_type(site.building_type):
		return false
	return state.forces.has(site.owner) and state.forces[site.owner].parent_force == state.forces[owner].parent_force


static func assign_return(state: GameState, army_id: int, terrain: RefCounted = null) -> Error:
	if not state.armies.has(army_id):
		return ERR_INVALID_PARAMETER
	var army: GameState.Army = state.armies[army_id]
	return _assign(state, army, 52, army.source_city, terrain)


## Automatic withdrawal replaces the outbound route after any site and siege cleanup.
static func begin_withdrawal(army: GameState.Army) -> void:
	army.order_type = 52
	army.order_elapsed = 0
	army.target_building = army.source_city
	army.target_army = -1
	army.combat_target = -1
	army.waypoint = -1
	army.route_waypoint = -1
	army.movement_delay = 0
	army.military_flags |= 0x1000000 | 0x40000


static func redirect_transport(state: GameState, army: GameState.Army, location: int, terrain: RefCounted) -> Error:
	return _assign(state, army, army.order_type, location, terrain)


## A disappearing contact invalidates the automatic path, but not the
## player's intermediate stop or the objective of the standing order.
static func clear_lost_contact(army: GameState.Army) -> void:
	army.combat_target = -1
	army.military_flags &= ~4
	army.order_elapsed = 0
	army.waypoint = -1


## When an independent unit leaves the map, direct pursuers return home.
## An army with a building objective only loses its momentary combat contact.
static func clear_departing_target(state: GameState, terrain: RefCounted, departing_id: int) -> Error:
	for army: GameState.Army in state.armies.values():
		if army.id == departing_id:
			continue
		if army.target_army == departing_id:
			var recalled := assign_return(state, army.id, terrain)
			if recalled != OK:
				return recalled
		elif army.combat_target == departing_id:
			clear_lost_contact(army)
	for garrison: RefCounted in state.cities.values() + state.facilities.values():
		if garrison.combat_target == departing_id:
			garrison.combat_target = -1
			garrison.military_flags &= ~4
	return OK


static func _assign(state: GameState, army: GameState.Army, order_type: int, location: int, terrain: RefCounted) -> Error:
	if terrain == null and (army.military_flags & Construction.SITE_OPEN) != 0:
		return ERR_INVALID_PARAMETER
	var cleared := _clear_engagement(state, army, terrain)
	if cleared != OK:
		return cleared
	var continuing := order_type == 38 and location >= 0 and SiegeClaims.target(army) == location
	if not continuing:
		SiegeClaims.transfer(state, army)
		army.order_elapsed = 0
	if Construction.is_order(army.order_type):
		Construction.abandon_site(state, terrain, army)
	army.order_type = order_type
	army.target_building = location
	army.target_army = -1
	army.combat_target = -1
	army.waypoint = -1
	army.route_waypoint = -1
	army.military_flags |= 0x1000000
	return OK


static func _clear_engagement(state: GameState, army: GameState.Army, terrain: RefCounted) -> Error:
	if terrain == null:
		return OK if _can_replace_engagement(state, army) else ERR_UNAVAILABLE
	var plan := Engagement.prepare_clear(state, terrain, army.id)
	if plan["error"] != OK:
		return plan["error"] as Error
	Engagement.apply(state, plan)
	return OK


static func _can_replace_engagement(state: GameState, army: GameState.Army) -> bool:
	if (army.military_flags & 4) != 0:
		return false
	if army.combat_target == -1:
		return true
	var target: RefCounted
	if army.combat_target < 50:
		target = state.cities.get(army.combat_target)
	elif army.combat_target < 250:
		target = state.facilities.get(army.combat_target - 50)
	else:
		target = state.armies.get(army.combat_target)
	return target == null or (target.military_flags & 0x400000) == 0
