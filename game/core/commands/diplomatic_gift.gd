extends RefCounted
## A diplomatic envoy carries one gift and brings it home if it is refused.

const Travel = preload("res://core/commands/personnel_return.gd")
const Realms = preload("res://core/commands/covert_mission.gd")
const Treasures = preload("res://core/rules/treasures.gd")
const Feedback = preload("res://core/rules/battle_feedback.gd")
const Orders = preload("res://core/commands/army_order.gd")
const Engagement = preload("res://core/sim/engagement.gd")

const ORDER := 33
const STORE_LIMIT := 1000000
const MIN_FUNDS := 1000
const MAX_FUNDS := 10000
const MIN_FOOD := 10000
const MAX_FOOD := 100000


static func has_envoy(state: GameState, city: RefCounted, envoy: GameState.Person = null) -> bool:
	if state.head_mode == 9 or not Travel.can_depart(city):
		return false
	if envoy != null:
		return envoy.id in city.officers and not state.persons[envoy.id].acted
	return city.officers.any(func(id: int) -> bool: return not state.persons[id].acted)


static func envoys(state: GameState, city: RefCounted) -> Array[int]:
	if state.head_mode == 9 or not Travel.can_depart(city):
		return []
	var candidates: Array[int] = city.officers.filter(func(id: int) -> bool: return not state.persons[id].acted)
	candidates.sort_custom(func(a: int, b: int) -> bool:
		var first: int = state.persons[a].effective_politics
		var second: int = state.persons[b].effective_politics
		return first > second if first != second else a < b)
	return candidates


static func receivers(state: GameState, sender: int) -> Array[int]:
	var result: Array[int] = []
	for id in range(50):
		if id != sender and _ruler(state, id) != null:
			result.append(id)
	return result


static func available(state: GameState, city: RefCounted) -> bool:
	if not has_envoy(state, city) or not state.forces.has(city.owner):
		return false
	var force: GameState.Force = state.forces[city.owner]
	var root: GameState.Force = state.forces[force.parent_force]
	return (force.funds >= MIN_FUNDS or force.food >= MIN_FOOD or not Treasures.held_by(state, root.ruler).is_empty()) and not receivers(state, root.id).is_empty()


static func attacking_recipient(state: GameState, sender: int, recipient: int) -> bool:
	for army: GameState.Army in state.armies.values():
		if army.order_type != 38 or state.forces[army.owner].parent_force != sender:
			continue
		var target := army.target_army if army.target_army >= 250 else army.target_building
		if _target_realm(state, target) == recipient:
			return true
	return false


static func days_to_receiver(state: GameState, terrain: RefCounted, city: RefCounted, receiver: GameState.Person) -> int:
	var origin: Vector2i = terrain.building_rect(state, city.location_id).get_center()
	return Travel.diplomatic_days(origin, Realms.person_position(state, terrain, receiver))


static func ruler_affinity_penalty(state: GameState, sender: int, target: int) -> int:
	if not state.companion_diplomatic_affinity:
		return -1
	var first := Realms.realm_ruler(state, sender)
	var second := Realms.realm_ruler(state, target)
	var distance := absi(first.compatibility - second.compatibility)
	return mini(distance, 150 - distance) / 5


static func acceptance_chance(politics: int, relation: int, funds: int, food: int, treasure_value: int, affinity_penalty := -1) -> int:
	var skill := maxi(1, mini(politics, 60) / 3 * 2) + maxi(0, mini(politics, 80) - 60) + maxi(0, politics * 2 - 160)
	var value := funds / 200 + food / 2000 + treasure_value * 2
	var relation_bonus := maxi(0, relation - 60) if affinity_penalty < 0 else maxi(-15, relation - 60 - affinity_penalty)
	return relation_bonus + value + skill / 10


static func start(state: GameState, terrain: RefCounted, city: RefCounted, envoy: GameState.Person, target: int, funds: int, food: int, treasure: int) -> Dictionary:
	var issuer: GameState.Force = state.forces.get(city.owner)
	if issuer == null or envoy.location != city.location_id or not has_envoy(state, city, envoy):
		return {"error": ERR_INVALID_PARAMETER}
	var receiver := _ruler(state, target)
	if receiver == null or target == issuer.parent_force:
		return {"error": ERR_INVALID_PARAMETER}
	if (funds != 0 and (funds < MIN_FUNDS or funds > mini(MAX_FUNDS, issuer.funds))) or (food != 0 and (food < MIN_FOOD or food > mini(MAX_FOOD, issuer.food))):
		return {"error": ERR_INVALID_PARAMETER}
	var item: GameState.Treasure = state.treasures.get(treasure)
	if treasure != -1 and (item == null or item.owner != state.forces[issuer.parent_force].ruler):
		return {"error": ERR_INVALID_PARAMETER}
	if int(funds > 0) + int(food > 0) + int(item != null) != 1:
		return {"error": ERR_INVALID_PARAMETER}
	var origin: Vector2i = terrain.building_rect(state, city.location_id).get_center()
	var party := Travel.dispatch_diplomat(state, city.location_id, envoy, ORDER, origin, Realms.person_position(state, terrain, receiver))
	if party == null:
		return {"error": ERR_UNAVAILABLE, "reason": "No personnel slot is available for the gift envoy"}
	party.gift_target = target
	party.gift_funds = funds
	party.gift_food = food
	party.gift_treasure = treasure
	party.gift_roll = state.rng.randi_range(0, 99)
	issuer.funds -= funds
	issuer.food -= food
	if item != null:
		Treasures.give(state, item, envoy.id)
	return {"error": OK, "events": [{"type": "gift_dispatched", "party": party.id, "target": target, "envoy": envoy.id}]}


static func advance(state: GameState, terrain: RefCounted, party: GameState.Army) -> Dictionary:
	var ruler := _ruler(state, party.gift_target)
	if ruler == null:
		return Travel.return_diplomat(state, terrain, party, true)
	return Travel.advance_diplomat(party, Realms.person_position(state, terrain, ruler))


static func awaiting_player(state: GameState, party: GameState.Army) -> bool:
	return party.order_type == ORDER and party.personnel_days == 0 and party.gift_target == state.player_force and _ruler(state, party.gift_target) != null


static func arrive(state: GameState, terrain: RefCounted, party: GameState.Army, response: Variant = null) -> Dictionary:
	var envoy: GameState.Person = state.persons[party.officers[0]]
	var target := party.gift_target
	var ruler := _ruler(state, target)
	if ruler == null:
		return Travel.return_diplomat(state, terrain, party, true)
	var events: Array[Dictionary] = []
	if awaiting_player(state, party) and not response is bool:
		return {"error": ERR_BUSY, "reason": "The recipient must answer the gift envoy"}
	var sender: GameState.Force = state.forces[state.forces[party.owner].parent_force]
	var reference := CampaignLoader.region_reference(state.scenario_id)
	var relation := Realms.relationship(state, reference, target, sender.id)
	var prize: GameState.Treasure = state.treasures.get(party.gift_treasure)
	var penalty := ruler_affinity_penalty(state, sender.id, target)
	var chance := acceptance_chance(envoy.effective_politics, relation, party.gift_funds, party.gift_food, prize.value if prize != null else 0, penalty)
	var accepted: bool = response if response is bool else party.gift_roll < chance
	var before := relation
	var receipt := {}
	if accepted:
		receipt = _deposit(state, target, party.gift_funds, party.gift_food, reference)
		if prize != null:
			Treasures.give(state, prize, ruler.id)
		party.gift_funds = 0
		party.gift_food = 0
		party.gift_treasure = -1
		relation = mini(100, relation + maxi(60 - relation, 20))
		state.practice_ability(envoy, "politics")
	else:
		relation = maxi(0, relation - 5)
	sender.relations[target] = relation
	if state.forces.has(target):
		state.forces[target].relations[sender.id] = relation
	var recalled := false
	if accepted and state.forces.has(target):
		var disengaged := end_hostilities(state, terrain, sender.id, target)
		if disengaged["error"] != OK:
			return disengaged
		recalled = disengaged["recalled"]
	var event := {"type": "gift_decided", "party": party.id, "force": sender.id, "target": target, "envoy": envoy.id,
		"accepted": accepted, "relation_before": before, "relation_after": relation, "square": party.position / 5,
		"deposit": receipt, "recalled": recalled}
	var messages := Feedback.gift_decision(state, event, Realms.realm_name(state, reference, target))
	if not messages.is_empty():
		event["messages"] = messages
	events.append(event)
	var returned := Travel.return_diplomat(state, terrain, party)
	if returned["error"] != OK:
		return returned
	return {"error": OK, "events": events}


static func receive_returning_gift(state: GameState, party: GameState.Army) -> void:
	var issuer: GameState.Force = state.forces[party.owner]
	issuer.funds = mini(STORE_LIMIT, issuer.funds + party.gift_funds)
	issuer.food = mini(STORE_LIMIT, issuer.food + party.gift_food)


static func _ruler(state: GameState, force_id: int) -> GameState.Person:
	if force_id not in range(50):
		return null
	if not state.forces.has(force_id):
		var campaign := CampaignLoader.campaign_definition(state.campaign_id)
		if bool(campaign.get("nationwide", false)) or force_id in campaign.get("forces", []):
			return null
	var ruler := Realms.realm_ruler(state, force_id)
	return ruler if ruler != null and ruler.status == 0 else null


static func _deposit(state: GameState, force_id: int, funds: int, food: int, reference: Dictionary) -> Dictionary:
	if funds == 0 and food == 0:
		return {}
	var receiver: GameState.Force = state.forces.get(force_id)
	var previous: Dictionary = state.foreign_stores.get(str(force_id), reference["forces"][force_id])
	var old_funds: int = receiver.funds if receiver != null else int(previous["funds"])
	var old_food: int = receiver.food if receiver != null else int(previous["food"])
	var next_funds := mini(STORE_LIMIT, old_funds + funds)
	var next_food := mini(STORE_LIMIT, old_food + food)
	if receiver != null:
		receiver.funds = next_funds
		receiver.food = next_food
	else:
		state.foreign_stores[str(force_id)] = {"funds": next_funds, "food": next_food}
	return {"funds": funds > 0, "total": next_funds if funds > 0 else next_food,
		"amount": next_funds - old_funds if funds > 0 else next_food - old_food}


static func end_hostilities(state: GameState, terrain: RefCounted, first: int, second: int) -> Dictionary:
	var recalled := false
	for army: GameState.Army in state.armies.values():
		if (army.military_flags & 2) != 0:
			continue
		var owner: int = state.forces[army.owner].parent_force
		if owner not in [first, second]:
			continue
		var opposing := second if owner == first else first
		var objective := army.target_army if army.target_army >= 250 else army.target_building
		if army.order_type == 38 and _target_realm(state, objective) == opposing:
			var error := Orders.assign_return(state, army.id, terrain)
			if error != OK:
				return {"error": error, "reason": "An attacking army could not disengage after the diplomatic settlement"}
			recalled = true
		elif _target_realm(state, army.combat_target) == opposing:
			Engagement.apply(state, Engagement.prepare_clear(state, terrain, army.id))
			army.combat_target = -1
	for building: RefCounted in state.cities.values() + state.facilities.values():
		var holder: GameState.Force = state.forces.get(building.owner)
		if holder == null or holder.parent_force not in [first, second]:
			continue
		var opposing := second if holder.parent_force == first else first
		if _target_realm(state, building.combat_target) == opposing:
			building.combat_target = -1
			building.military_flags &= ~4
	return {"error": OK, "recalled": recalled}


static func _target_realm(state: GameState, id: int) -> int:
	var target: RefCounted = state.armies.get(id) if id >= 250 else state.building(id)
	var holder: GameState.Force = state.forces.get(target.owner) if target != null else null
	return holder.parent_force if holder != null else -1
