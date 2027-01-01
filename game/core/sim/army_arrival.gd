extends RefCounted
## Receive a returning or advancing field army at its friendly destination.

const Commander = preload("res://core/rules/city_commander.gd")
const Engagement = preload("res://core/sim/engagement.gd")
const Orders = preload("res://core/commands/army_order.gd")
const Feedback = preload("res://core/rules/arrival_feedback.gd")
const BattleFeedback = preload("res://core/rules/battle_feedback.gd")
const Transport = preload("res://core/commands/troop_transport.gd")

static func return_to_city(state: GameState, terrain: RefCounted, army_id: int) -> Dictionary:
	return _receive(state, terrain, army_id, false)


static func destination_city(army: GameState.Army) -> int:
	if army.order_type == 52 or army.military_status in [4, 7]:
		return army.source_city
	return army.target_building if army.order_type in [39, Transport.ORDER] else -1


## Controlled arrival is prepared on a copy so its actor removals and paired
## message can be presented in source order before the candidate is committed.
static func prepare_controlled_return(state: GameState, terrain: RefCounted, army_id: int) -> Dictionary:
	if not state.armies.has(army_id):
		return {"error": ERR_INVALID_PARAMETER}
	var simulation := state.begin_simulation()
	var candidate := simulation.candidate
	if candidate == null:
		return {"error": ERR_INVALID_DATA}
	var result := apply_controlled_return(candidate, terrain, army_id)
	if result["error"] != OK:
		return result
	return {"error": OK, "before": simulation.before, "after": candidate.to_snapshot(), "events": result["events"]}


## The day already owns a private candidate. Discard it on any arrival error.
static func apply_controlled_return(candidate: GameState, terrain: RefCounted, army_id: int) -> Dictionary:
	var army: GameState.Army = candidate.armies[army_id]
	var location := destination_city(army)
	var site := candidate.building(location)
	if site == null:
		return {"error": ERR_UNAVAILABLE}
	if not candidate.forces.has(army.owner):
		return {"error": ERR_UNAVAILABLE}
	var force: GameState.Force = candidate.forces[army.owner]
	if army.owner != candidate.player_force and (force.relation_flags & 1) == 0:
		return {"error": ERR_INVALID_PARAMETER}
	var transporting := army.order_type == Transport.ORDER and army.military_status not in [4, 7]
	var square: Vector2i = site.cell
	var arrival: Dictionary
	if transporting:
		arrival = BattleFeedback.transport_arrival(candidate, army, site)
	else:
		var feedback := Feedback.prepare(candidate, army_id, location)
		if feedback["error"] != OK:
			return feedback
		arrival = {"type": "arrival_notice", "army": army_id, "city": location, "square": square,
			"force": force.parent_force, "dialog": feedback["dialog"], "report": feedback["report"]}
	var received := _receive(candidate, terrain, army_id, true)
	if received["error"] != OK:
		return received
	if army.order_type == 52 or army.military_status in [4, 7]:
		candidate.player_army_returned = true
	var events := [
		{"type": "actor_removal", "army": army_id},
		arrival,
		{"type": "actor_removal", "army": army_id}]
	if site.commander != int(received["previous_commander"]) and site.commander >= 0:
		var commander_notice := Feedback.commander_change(candidate, location)
		if commander_notice["error"] != OK:
			return commander_notice
		events.append({"type": "commander_notice", "city": location, "square": square,
			"force": force.parent_force, "dialog": commander_notice["dialog"], "report": commander_notice["report"]})
	return {"error": OK, "events": events}


static func _receive(state: GameState, terrain: RefCounted, army_id: int, controlled_prepared: bool) -> Dictionary:
	if not state.armies.has(army_id):
		return {"error": ERR_INVALID_PARAMETER}
	var army: GameState.Army = state.armies[army_id]
	var location := destination_city(army)
	var site := state.building(location)
	if site == null or site.military_status == 0 or (army.military_flags & 3) != 0:
		return {"error": ERR_UNAVAILABLE}
	var transporting := army.order_type == Transport.ORDER and army.military_status not in [4, 7]
	var advancing := army.order_type == 39 and army.military_status not in [4, 7]
	var accepted: bool = Transport.can_receive(state, army.owner, location) if transporting else (
		Orders.can_advance_to(state, army.owner, site) if advancing else site.owner == army.owner)
	if not accepted:
		return {"error": ERR_UNAVAILABLE, "reason": "Army %d of %d cannot enter %d owned by %d (order %d, status %d, source %d, target %d)" % [
			army_id, army.owner, location, site.owner, army.order_type, army.military_status, army.source_city, army.target_building]}
	if not controlled_prepared and (army.owner == state.player_force or (state.forces[army.owner].relation_flags & 1) != 0):
		return {"error": ERR_UNAVAILABLE, "reason": "Controlled arrivals require player feedback"}
	var cell := army.position / 5
	var square: int = cell.y * terrain.width + cell.x
	if not terrain.contains(square) or terrain.building_at(state, square) != location:
		return {"error": ERR_INVALID_PARAMETER}
	var engagement := Engagement.prepare_clear(state, terrain, army_id)
	if engagement["error"] != OK:
		return engagement
	Engagement.apply(state, engagement)
	var cleared := Orders.clear_departing_target(state, terrain, army_id)
	if cleared != OK:
		return {"error": cleared}
	var previous_commander := station(state, site, location, army)
	return {"error": OK, "previous_commander": previous_commander, "event": {"type": "army_returned", "army": army_id, "city": location}}


## A friendly arrival and a victorious occupation consolidate the same
## troops, officers and prisoners into the embedded garrison.
static func station(state: GameState, garrison: RefCounted, location: int, army: GameState.Army) -> int:
	var total: int = garrison.soldiers + army.soldiers
	var capacity := GameState.garrison_capacity(garrison)
	garrison.morale = (garrison.morale * garrison.soldiers + army.morale * army.soldiers) / total if total != 0 else 0
	garrison.soldiers = mini(capacity, total)
	garrison.secondary_soldiers = mini(capacity, garrison.secondary_soldiers + army.secondary_soldiers)
	for person_id: int in army.officers:
		var person: GameState.Person = state.persons[person_id]
		person.location = location
		if person.status in [0, 1]:
			if Commander.make_commander(state, garrison, person_id):
				continue
			if person.status == 1:
				person.status = 3
		garrison.officers.erase(person_id)
		garrison.officers.append(person_id)
	for prisoner: GameState.Person in state.persons.values():
		if prisoner.status == 4 and prisoner.location == army.id:
			prisoner.location = location
	var previous_commander: int = garrison.commander
	Commander.select(state, garrison)
	state.armies.erase(army.id)
	return previous_commander
