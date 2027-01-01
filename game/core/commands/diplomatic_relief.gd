extends RefCounted
## Request a third court to campaign against a named city or facility.

const Travel = preload("res://core/commands/personnel_return.gd")
const Gift = preload("res://core/commands/diplomatic_gift.gd")
const Covert = preload("res://core/commands/covert_mission.gd")
const Agreement = preload("res://core/rules/relief_agreement.gd")
const Prisoners = preload("res://core/sim/prisoners.gd")
const Treasures = preload("res://core/rules/treasures.gd")
const Feedback = preload("res://core/rules/battle_feedback.gd")
const Estimates = preload("res://core/sim/force_estimates.gd")

const ORDER := 34
enum Answer { AGREE, PRISONER, FUNDS, TREASURE, REFUSE }


static func available(state: GameState, city: RefCounted) -> bool:
	return Gift.has_envoy(state, city) and not recipients(state, state.forces[city.owner].parent_force).is_empty()


static func recipients(state: GameState, requester: int) -> Array[int]:
	var ids: Array[int] = []
	var court: GameState.Force = state.forces[requester]
	var sites := state.cities.values() + state.facilities.values()
	for donor: GameState.Force in state.forces.values():
		if not _can_request(state, court, donor):
			continue
		for site in sites:
			if _valid_site(state, court, donor, site):
				ids.append(donor.id)
				break
	return ids


static func _can_request(state: GameState, court: GameState.Force, donor: GameState.Force) -> bool:
	return donor.id != court.id and donor.parent_force == donor.id and state.persons[donor.ruler].status == 0 and _compatible(court, donor)


static func _compatible(court: GameState.Force, donor: GameState.Force) -> bool:
	return not (((court.relation_flags & 0x40) != 0 and (donor.relation_flags & 0x30) != 0) \
		or ((court.relation_flags & 0x30) != 0 and (donor.relation_flags & 0x40) != 0))


static func _valid_site(state: GameState, court: GameState.Force, donor: GameState.Force, site: RefCounted) -> bool:
	if site == null or site.military_status == 0 or site.under_construction:
		return false
	var owner: GameState.Force = state.forces.get(site.owner)
	if owner == null or owner.parent_force == court.id or owner.parent_force == donor.id:
		return false
	var opponent: GameState.Force = state.forces[owner.parent_force]
	return (court.relation_flags & donor.relation_flags & 0x30) == 0 or (opponent.relation_flags & 0x30) == 0


static func objectives(state: GameState, requester: int, recipient: int) -> Array[int]:
	var ids: Array[int] = []
	var court: GameState.Force = state.forces[requester]
	var donor: GameState.Force = state.forces[recipient]
	if not _compatible(court, donor):
		return ids
	for site in state.cities.values() + state.facilities.values():
		if _valid_site(state, court, donor, site):
			ids.append(site.location_id)
	ids.sort()
	return ids


static func start(state: GameState, terrain: RefCounted, city: RefCounted, envoy: GameState.Person, recipient: int, target: int) -> Dictionary:
	if not state.forces.has(recipient) or not Gift.has_envoy(state, city, envoy):
		return {"error": ERR_INVALID_PARAMETER}
	var requester: GameState.Force = state.forces[city.owner]
	var court: GameState.Force = state.forces[requester.parent_force]
	var donor: GameState.Force = state.forces[recipient]
	if not _can_request(state, court, donor) or not _valid_site(state, court, donor, state.building(target)):
		return {"error": ERR_INVALID_PARAMETER}
	var ruler: GameState.Person = state.persons[state.forces[recipient].ruler]
	var origin: Vector2i = terrain.building_rect(state, city.location_id).get_center()
	var party := Travel.dispatch_diplomat(state, city.location_id, envoy, ORDER, origin, Covert.person_position(state, terrain, ruler))
	if party == null:
		return {"error": ERR_UNAVAILABLE, "reason": "No personnel slot is available for the reinforcement envoy"}
	party.relief_recipient = recipient
	party.relief_objective = target
	party.relief_roll = state.rng.randi_range(0, 99)
	return {"error": OK, "events": [{"type": "relief_dispatched", "party": party.id, "envoy": envoy.id, "recipient": recipient, "target": target}]}


static func advance(state: GameState, terrain: RefCounted, party: GameState.Army) -> Dictionary:
	var recipient: GameState.Force = state.forces.get(party.relief_recipient)
	if recipient == null:
		return Travel.return_diplomat(state, terrain, party, true)
	return Travel.advance_diplomat(party, Covert.person_position(state, terrain, state.persons[recipient.ruler]))


static func _mission_target(state: GameState, party: GameState.Army, requester: GameState.Force, recipient: GameState.Force) -> RefCounted:
	if recipient == null or not _compatible(requester, recipient):
		return null
	var site := state.building(party.relief_objective)
	return site if _valid_site(state, requester, recipient, site) else null


static func awaiting_player(state: GameState, party: GameState.Army) -> bool:
	if party.order_type != ORDER or party.personnel_days != 0:
		return false
	var requester: GameState.Force = state.forces[state.forces[party.owner].parent_force]
	var recipient: GameState.Force = state.forces.get(party.relief_recipient)
	if _mission_target(state, party, requester, recipient) == null:
		return false
	var current := offer(state, party)
	if current.get("existing", false):
		return false
	return party.relief_recipient == state.player_force or (requester.id == state.player_force and current["kind"] in [Answer.PRISONER, Answer.FUNDS, Answer.TREASURE])


static func demands(state: GameState, party: GameState.Army) -> Dictionary:
	var requester: GameState.Force = state.forces[state.forces[party.owner].parent_force]
	var recipient: GameState.Force = state.forces[party.relief_recipient]
	var items: Array[int] = []
	for item: GameState.Treasure in Treasures.held_by(state, requester.ruler):
		items.append(item.id)
	return {"prisoners": hostages(state, requester, recipient), "funds": requester.funds, "treasures": items}


static func advice(state: GameState, envoy: GameState.Person, issuer: int, recipient: int, target: int, confidence: int) -> int:
	var rng := RandomNumberGenerator.new()
	rng.state = state.rng.state
	var mission := GameState.Army.new()
	mission.owner = issuer
	mission.officers = [envoy.id]
	mission.relief_recipient = recipient
	mission.relief_objective = target
	mission.relief_roll = rng.randi_range(0, 99)
	var predicted: int = offer(state, mission)["kind"]
	if mission.relief_roll < confidence:
		return predicted
	if predicted == Answer.AGREE:
		return Answer.FUNDS if mission.relief_roll < 50 else Answer.AGREE
	if mission.relief_roll < 50:
		return Answer.AGREE
	return Answer.FUNDS if predicted == Answer.REFUSE else Answer.REFUSE


static func offer(state: GameState, party: GameState.Army) -> Dictionary:
	var requester: GameState.Force = state.forces[state.forces[party.owner].parent_force]
	var recipient: GameState.Force = state.forces.get(party.relief_recipient)
	var target := _mission_target(state, party, requester, recipient)
	if target == null:
		return {"kind": Answer.REFUSE, "value": 0}
	if recipient.relation_link == requester.id and recipient.relief_target == party.relief_objective:
		return {"kind": Answer.AGREE, "value": 0, "existing": true}
	var opposing: GameState.Force = state.forces[state.forces[target.owner].parent_force]
	var rapport := int(recipient.relations[requester.id])
	var opposition := int(recipient.relations[opposing.id])
	var envoy: GameState.Person = state.persons[party.officers[0]]
	var ruler: GameState.Person = state.persons[recipient.ruler]
	var politics := envoy.effective_politics
	var prisoners := hostages(state, requester, recipient)
	var ready := _can_campaign(state, requester, recipient, opposing, party.relief_objective)
	if ready and prisoners.is_empty() and rapport >= 80 and opposition < 40 and party.relief_roll < rapport - 80 + politics:
		return {"kind": Answer.AGREE, "value": 0}
	if not prisoners.is_empty() and (ruler.honor < 6 or (ready and party.relief_roll < rapport + politics)):
		return {"kind": Answer.PRISONER, "value": prisoners[0]}
	if ruler.honor >= 6 and (not ready or rapport < 60):
		return {"kind": Answer.REFUSE, "value": 0}
	var funds := (300 - rapport - politics) * 10
	if funds < requester.funds:
		return {"kind": Answer.FUNDS, "value": funds}
	var items := Treasures.held_by(state, requester.ruler)
	items.sort_custom(func(a: GameState.Treasure, b: GameState.Treasure) -> bool: return a.value < b.value if a.value != b.value else a.id < b.id)
	if not items.is_empty():
		return {"kind": Answer.TREASURE, "value": items[0].id}
	return {"kind": Answer.REFUSE, "value": 0}


static func _can_campaign(state: GameState, requester: GameState.Force, recipient: GameState.Force, enemy: GameState.Force, target: int) -> bool:
	if recipient.relief_periods > 0 or enemy.relation_link == recipient.id or recipient.relation_link == enemy.id:
		return false
	if ((requester.relation_flags & 0x30) != 0 and (recipient.relation_flags & 0x70) != 0) or ((recipient.relation_flags & 0x30) != 0 and (requester.relation_flags & 0x70) != 0):
		return false
	var site := state.building(target)
	var district: int = target if target < 50 else site.city
	var closest: GameState.City
	var distance := 0x7fffffff
	for city: GameState.City in state.cities.values():
		if state.forces.get(city.owner) == null or state.forces[city.owner].parent_force != recipient.id or (city.id != district and district not in CampaignLoader.strategic_neighbors(state, city.id)):
			continue
		var steps := roundi(Vector2(site.cell - city.cell).length() * 5)
		if steps < distance:
			distance = steps
			closest = city
	return recipient.food >= 1000 and closest != null and closest.soldiers >= 10000 and not state.armies.values().any(func(unit: GameState.Army) -> bool:
		return (unit.military_flags & 3) == 0 and unit.source_city == closest.id and recipient.relations[unit.owner] < 40 and unit.owner != recipient.id)


static func hostages(state: GameState, requester: GameState.Force, recipient: GameState.Force) -> Array[int]:
	var result: Array[int] = []
	for person: GameState.Person in state.persons.values():
		if person.status != 4 or person.prisoner_force != recipient.id:
			continue
		var holding := state.building(person.location)
		if holding != null and state.forces.has(holding.owner) and state.forces[holding.owner].parent_force == requester.id:
			result.append(person.id)
	result.sort_custom(func(a: int, b: int) -> bool: return _abilities(state.persons[a]) > _abilities(state.persons[b]))
	return result


static func _abilities(person: GameState.Person) -> int:
	return person.effective_leadership + person.effective_strength + person.effective_intelligence + person.effective_politics


static func arrive(state: GameState, terrain: RefCounted, party: GameState.Army, answer: Dictionary = {}) -> Dictionary:
	var requester: GameState.Force = state.forces[state.forces[party.owner].parent_force]
	var recipient: GameState.Force = state.forces.get(party.relief_recipient)
	if _mission_target(state, party, requester, recipient) == null:
		return Travel.return_diplomat(state, terrain, party, true)
	var result: Dictionary = offer(state, party) if not answer.has("offer") else answer["offer"]
	if awaiting_player(state, party) and answer.is_empty():
		return {"error": ERR_BUSY, "reason": "The relief envoy awaits the player's reply"}
	var accepted: bool = result["kind"] != Answer.REFUSE and (bool(answer["accepted"]) if answer.has("accepted") else _accepts_terms(state, party, result))
	if accepted and result["kind"] in [Answer.PRISONER, Answer.FUNDS, Answer.TREASURE]:
		var options := demands(state, party)
		var value: int = result["value"]
		match result["kind"]:
			Answer.PRISONER: accepted = value in options["prisoners"]
			Answer.FUNDS: accepted = value > 0 and value <= int(options["funds"])
			Answer.TREASURE: accepted = value in options["treasures"]
	var events: Array[Dictionary] = []
	var square := party.position / 5
	var text := Feedback.relief_decision(state, party, accepted, result.get("existing", false))
	if requester.id == state.player_force or recipient.id == state.player_force:
		events.append({"type": "relief_decided", "square": square, "force": requester.id, "messages": [text]})
	if accepted and not result.get("existing", false):
		if result["kind"] == Answer.PRISONER:
			var released := Prisoners.release(state, terrain, requester, state.persons[result["value"]])
			if released["error"] != OK:
				return released
		elif result["kind"] == Answer.FUNDS:
			requester.funds -= int(result["value"])
			recipient.funds = mini(1000000, recipient.funds + int(result["value"]))
		elif result["kind"] == Answer.TREASURE:
			Treasures.give(state, state.treasures[result["value"]], recipient.ruler)
		events.append_array(Agreement.accept(state, requester, recipient, party.relief_objective))
		var redirected := Gift.end_hostilities(state, terrain, requester.id, recipient.id)
		if redirected["error"] != OK:
			return redirected
	elif not accepted:
		Agreement.set_relation(requester, recipient, int(requester.relations[recipient.id]) - 5)
	var returned := Travel.return_diplomat(state, terrain, party)
	if returned["error"] != OK:
		return returned
	return {"error": OK, "events": events, "accepted": accepted}


static func _accepts_terms(state: GameState, party: GameState.Army, result: Dictionary) -> bool:
	var requester: GameState.Force = state.forces[state.forces[party.owner].parent_force]
	var recipient: GameState.Force = state.forces.get(party.relief_recipient)
	match result["kind"]:
		Answer.AGREE, Answer.PRISONER:
			return true
		Answer.FUNDS:
			var envoy: GameState.Person = state.persons[party.officers[0]]
			var ruler: GameState.Person = state.persons[requester.ruler]
			var limit := 4000 - (int(recipient.relations[requester.id]) + envoy.effective_politics) * ruler.honor + requester.base_reputation * 2
			var budget := mini(requester.funds / 2, requester.funds - Estimates.wages(state, requester.id))
			return int(result["value"]) <= limit and int(result["value"]) < budget
		Answer.TREASURE:
			var item: GameState.Treasure = state.treasures[result["value"]]
			return item.value < (int(recipient.relations[requester.id]) - 40) / 2
		_:
			return false
