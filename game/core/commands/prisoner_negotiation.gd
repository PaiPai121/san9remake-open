extends RefCounted
## An envoy asks the holding force to release a captured officer.

const Travel = preload("res://core/commands/personnel_return.gd")
const Position = preload("res://core/commands/covert_mission.gd")
const Estimates = preload("res://core/sim/force_estimates.gd")
const Feedback = preload("res://core/rules/battle_feedback.gd")
const Treasures = preload("res://core/rules/treasures.gd")
const ActingRuler = preload("res://core/sim/acting_ruler.gd")

const ORDER := 35
enum Terms { RELEASE, EXCHANGE, RANSOM, TREASURE, REFUSE }


static func envoys(state: GameState, city: RefCounted) -> Array[int]:
	if state.head_mode == 9 or city.owner != state.player_force or not Travel.can_depart(city):
		return []
	var available: Array[int] = city.officers.filter(func(id: int) -> bool: return not state.persons[id].acted)
	available.sort_custom(func(a: int, b: int) -> bool: return state.persons[a].effective_politics > state.persons[b].effective_politics)
	return available


static func captives(state: GameState, force_id: int) -> Array[int]:
	var result: Array[int] = []
	for officer: GameState.Person in state.persons.values():
		if officer.prisoner_force != force_id:
			continue
		var holder := holding_force(state, officer)
		if holder >= 0 and holder != force_id:
			result.append(officer.id)
	return result


static func arrival_days(state: GameState, terrain: RefCounted, city_id: int, prisoner: GameState.Person) -> int:
	var origin: Vector2i = terrain.building_rect(state, city_id).get_center()
	var holder := holding_force(state, prisoner)
	return Travel.diplomatic_days(origin, _holder_position(state, terrain, holder))


static func holding_force(state: GameState, prisoner: GameState.Person) -> int:
	if prisoner.status != 4:
		return -1
	var custody: RefCounted = state.armies.get(prisoner.location) if prisoner.location >= 250 else state.building(prisoner.location)
	var force: GameState.Force = state.forces.get(custody.owner) if custody != null else null
	return force.parent_force if force != null else -1


static func start(state: GameState, terrain: RefCounted, city: RefCounted, envoy: GameState.Person, prisoner: GameState.Person) -> Dictionary:
	var holder := holding_force(state, prisoner)
	if state.head_mode == 9 or not Travel.can_depart(city) or holder < 0 or holder == city.owner or prisoner.prisoner_force != city.owner or envoy.acted or not city.officers.has(envoy.id):
		return {"error": ERR_INVALID_PARAMETER}
	var origin: Vector2i = terrain.building_rect(state, city.location_id).get_center()
	var destination := _holder_position(state, terrain, holder)
	var party := Travel.dispatch_diplomat(state, city.location_id, envoy, ORDER, origin, destination)
	if party == null:
		return {"error": ERR_UNAVAILABLE, "reason": "No slot is available for the envoy"}
	party.prisoner_request = prisoner.id
	party.prisoner_holder = holder
	return {"error": OK, "events": [{"type": "prisoner_request", "party": party.id, "officer": prisoner.id, "holder": holder}]}


static func advance(state: GameState, terrain: RefCounted, party: GameState.Army) -> Dictionary:
	var prisoner: GameState.Person = state.persons[party.prisoner_request]
	if not _still_held(state, party, prisoner):
		return Travel.return_diplomat(state, terrain, party, true)
	return Travel.advance_diplomat(party, _holder_position(state, terrain, party.prisoner_holder))


static func _holder_position(state: GameState, terrain: RefCounted, holder: int) -> Vector2i:
	var ruler: GameState.Person = state.persons[state.forces[holder].ruler]
	return Position.person_position(state, terrain, ruler)


static func prisoner_strength(prisoner: GameState.Person) -> Array[int]:
	var strengths: Array[int] = [prisoner.effective_leadership, prisoner.effective_strength, prisoner.effective_intelligence, prisoner.effective_politics]
	strengths.sort()
	return strengths


static func total_strength(person: GameState.Person) -> int:
	return person.effective_leadership + person.effective_strength + person.effective_intelligence + person.effective_politics


static func ransom_limit(envoy: GameState.Person, prisoner: GameState.Person, relation: int) -> int:
	var strengths := prisoner_strength(prisoner)
	var mean := (strengths[3] + strengths[2]) / 2
	return maxi(500, mean * mean / 4 - 8 * (envoy.effective_politics + relation))


static func counter_prisoners(state: GameState, holder: int, requester: int) -> Array[GameState.Person]:
	var result: Array[GameState.Person] = []
	for prisoner: GameState.Person in state.persons.values():
		if prisoner.prisoner_force == holder and holding_force(state, prisoner) == requester:
			result.append(prisoner)
	result.sort_custom(func(a: GameState.Person, b: GameState.Person) -> bool:
		return total_strength(a) > total_strength(b) if total_strength(a) != total_strength(b) else a.id < b.id)
	return result


static func affordable_ransom(state: GameState, requester: GameState.Force, maximum: int, amount: int) -> bool:
	return amount > 0 and amount <= maximum and amount < mini(requester.funds / 2, requester.funds - Estimates.wages(state, requester.id))


static func affordable_treasure(requester: GameState.Force, maximum: int, item: GameState.Treasure) -> bool:
	return item != null and item.owner == requester.ruler and item.value < mini(29, maximum / 100)


static func terms_for_ai(state: GameState, envoy: GameState.Person, prisoner: GameState.Person, holder: GameState.Force) -> Dictionary:
	var terms := propose(state, envoy, prisoner, holder)
	var requester: GameState.Force = state.forces[prisoner.prisoner_force]
	var maximum := ransom_limit(envoy, prisoner, requester.relations[holder.id])
	if terms["terms"] == Terms.RANSOM and not affordable_ransom(state, requester, maximum, terms["amount"]):
		return {"terms": Terms.REFUSE}
	return terms


static func propose(state: GameState, envoy: GameState.Person, prisoner: GameState.Person, holder: GameState.Force) -> Dictionary:
	var requester: GameState.Force = state.forces[prisoner.prisoner_force]
	var exchange := counter_prisoners(state, holder.id, requester.id)
	var relation: int = requester.relations[holder.id]
	if relation >= 80 and exchange.is_empty():
		return {"terms": Terms.RELEASE}
	if not exchange.is_empty():
		return {"terms": Terms.EXCHANGE, "officer": exchange[0].id}
	var amount := ransom_limit(envoy, prisoner, relation)
	if amount < requester.funds:
		return {"terms": Terms.RANSOM, "amount": amount}
	var valuables := Treasures.held_by(state, requester.ruler)
	valuables.sort_custom(func(a: GameState.Treasure, b: GameState.Treasure) -> bool: return a.value < b.value)
	for item: GameState.Treasure in valuables:
		if affordable_treasure(requester, amount, item):
			return {"terms": Terms.TREASURE, "item": item.id}
	return {"terms": Terms.REFUSE}


static func awaiting_player(state: GameState, party: GameState.Army) -> bool:
	if party.order_type != ORDER or party.personnel_days > 0 or state.player_force not in [party.owner, party.prisoner_holder]:
		return false
	return _still_held(state, party, state.persons[party.prisoner_request])


static func arrive(state: GameState, terrain: RefCounted, party: GameState.Army, response: Dictionary = {}) -> Dictionary:
	var prisoner: GameState.Person = state.persons[party.prisoner_request]
	if not _still_held(state, party, prisoner):
		return Travel.return_diplomat(state, terrain, party, true)
	var requester: GameState.Force = state.forces[party.owner]
	var envoy: GameState.Person = state.persons[party.officers[0]]
	var events: Array[Dictionary] = []
	var holder: GameState.Force = state.forces[party.prisoner_holder]
	var terms := response if state.player_force in [holder.id, requester.id] else terms_for_ai(state, envoy, prisoner, holder)
	if not terms.has("terms"):
		return {"error": ERR_UNAVAILABLE, "reason": "The envoy awaits a prisoner negotiation decision", "party": party.id}
	var outcome: int = terms["terms"]
	var exchanged: GameState.Person
	if outcome == Terms.EXCHANGE:
		exchanged = state.persons.get(terms["officer"])
		if exchanged == null or exchanged.prisoner_force != holder.id or holding_force(state, exchanged) != requester.id:
			return {"error": ERR_INVALID_PARAMETER}
	elif outcome == Terms.RANSOM:
		var amount: int = terms["amount"]
		var can_pay := amount > 0 and amount <= requester.funds if requester.id == state.player_force else affordable_ransom(state, requester, ransom_limit(envoy, prisoner, requester.relations[holder.id]), amount)
		if can_pay:
			requester.funds -= amount
			holder.funds = mini(1000000, holder.funds + amount)
		else:
			outcome = Terms.REFUSE
	elif outcome == Terms.TREASURE:
		var item: GameState.Treasure = state.treasures.get(terms["item"])
		if affordable_treasure(requester, ransom_limit(envoy, prisoner, requester.relations[holder.id]), item):
			Treasures.give(state, item, holder.ruler)
		else:
			outcome = Terms.REFUSE
	if outcome == Terms.REFUSE:
		var relation := maxi(0, holder.relations[requester.id] - 5)
		holder.relations[requester.id] = relation
		requester.relations[holder.id] = relation
	else:
		var release := _send_home(state, terrain, prisoner, requester.id)
		if release["error"] != OK:
			return release
		if exchanged != null:
			release = _send_home(state, terrain, exchanged, holder.id)
			if release["error"] != OK:
				return release
	var event := {"type": "prisoner_negotiated", "force": requester.id, "holder": holder.id,
		"square": party.position / 5, "officer": prisoner.id, "envoy": envoy.id, "terms": outcome,
		"exchange": exchanged.id if exchanged != null else -1}
	if holder.id == state.player_force or requester.id == state.player_force:
		var sound := "res://imported/messages/sound_27.wav"
		event["messages"] = [{"type": "dialog", "sound_path": sound,
			"text": Feedback.prisoner_negotiation_text(state, 0x199e if outcome == Terms.REFUSE else 0x18e7, requester.id, holder.id, prisoner.id)}]
		if exchanged != null:
			event["messages"].append({"type": "dialog", "sound_path": sound,
				"text": Feedback.prisoner_negotiation_text(state, 0x18e7, requester.id, holder.id, exchanged.id)})
	events.append(event)
	var returned := Travel.return_diplomat(state, terrain, party)
	if returned["error"] != OK:
		return returned
	return {"error": OK, "events": events}


static func _still_held(state: GameState, party: GameState.Army, prisoner: GameState.Person) -> bool:
	return prisoner.prisoner_force == party.owner and holding_force(state, prisoner) == party.prisoner_holder


static func _send_home(state: GameState, terrain: RefCounted, prisoner: GameState.Person, force_id: int) -> Dictionary:
	var origin := Position.person_position(state, terrain, prisoner)
	var destination := Travel.closest_owned_site(state, origin, force_id)
	if state.building(destination) == null:
		return {"error": ERR_UNAVAILABLE, "reason": "The freed officer needs a represented receiving garrison"}
	var returned := Travel.to_site(state, terrain, destination, origin / 5, [prisoner.id])
	if returned["error"] == OK:
		ActingRuler.release_status(state, prisoner)
	return returned
