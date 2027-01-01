extends RefCounted
## Persuade an independent court to surrender its holdings.

const Gift = preload("res://core/commands/diplomatic_gift.gd")
const Frontier = preload("res://core/ai/frontier.gd")
const Overview = preload("res://core/sim/realm_overview.gd")
const Travel = preload("res://core/commands/personnel_return.gd")
const Diplomacy = preload("res://core/commands/covert_mission.gd")
const Agreement = preload("res://core/rules/relief_agreement.gd")
const Realm = preload("res://core/sim/realm_surrender.gd")
const Feedback = preload("res://core/rules/battle_feedback.gd")

const ORDER := 36


static func recipients(state: GameState, issuer_id: int) -> Array[int]:
	var issuer: GameState.Force = state.forces[state.forces[issuer_id].parent_force]
	var candidates: Array[int] = []
	for court: GameState.Force in state.forces.values():
		if court.id == issuer.id or court.parent_force != court.id or (court.relation_flags & 4) != 0:
			continue
		if (issuer.relation_flags & 0x30) != 0 and (court.relation_flags & 0x30) != 0:
			continue
		if issuer.relation_link == court.id or court.relation_link == issuer.id:
			continue
		candidates.append(court.id)
	return candidates


static func available(state: GameState, city: RefCounted) -> bool:
	return Gift.has_envoy(state, city) and not recipients(state, city.owner).is_empty()


static func start(state: GameState, terrain: RefCounted, city: RefCounted, envoy: GameState.Person, recipient: int) -> Dictionary:
	if not Gift.has_envoy(state, city, envoy) or recipient not in recipients(state, city.owner):
		return {"error": ERR_INVALID_PARAMETER}
	var ruler: GameState.Person = state.persons[state.forces[recipient].ruler]
	var origin: Vector2i = terrain.building_rect(state, city.location_id).get_center()
	var party := Travel.dispatch_diplomat(state, city.location_id, envoy, ORDER, origin, Diplomacy.person_position(state, terrain, ruler))
	if party == null:
		return {"error": ERR_UNAVAILABLE, "reason": "No personnel slot is available for the surrender envoy"}
	party.surrender_recipient = recipient
	party.surrender_roll = state.rng.randi_range(0, 99)
	return {"error": OK, "events": [{"type": "surrender_dispatched", "party": party.id, "recipient": recipient, "envoy": envoy.id}]}


static func advance(state: GameState, terrain: RefCounted, party: GameState.Army) -> Dictionary:
	var recipient: GameState.Force = state.forces.get(party.surrender_recipient)
	if recipient == null:
		return Travel.return_diplomat(state, terrain, party, true)
	return Travel.advance_diplomat(party, Diplomacy.person_position(state, terrain, state.persons[recipient.ruler]))


static func awaiting_player(state: GameState, party: GameState.Army) -> bool:
	return (party.order_type == ORDER and party.personnel_days == 0 and party.surrender_recipient == state.player_force
		and party.surrender_recipient in recipients(state, party.owner))


static func arrive(state: GameState, terrain: RefCounted, party: GameState.Army, decision: Variant = null) -> Dictionary:
	if awaiting_player(state, party) and not decision is bool:
		return {"error": ERR_BUSY, "reason": "The receiving ruler must answer the surrender envoy"}
	var issuer: GameState.Force = state.forces[state.forces[party.owner].parent_force]
	var target: GameState.Force = state.forces.get(party.surrender_recipient)
	if target == null:
		return Travel.return_diplomat(state, terrain, party, true)
	var envoy: GameState.Person = state.persons[party.officers[0]]
	var position := party.position / 5
	var events: Array[Dictionary] = []
	var accepted := false
	if target != null and target.id in recipients(state, issuer.id):
		accepted = decision if decision is bool else party.surrender_roll < acceptance(state, envoy, issuer.id, target.id)
		var notice := Feedback.surrender_decided(state, issuer.id, target.id, position, accepted)
		if accepted:
			var absorbed := Realm.absorb(state, terrain, issuer, target)
			if absorbed["error"] != OK:
				return absorbed
			notice["dependent_buildings"] = absorbed["buildings"]
			events.append(notice)
			events.append_array(absorbed["events"])
			if state.campaign_outcome() == GameState.Outcome.VICTORY:
				events.append(Feedback.campaign_victory(state, position))
		else:
			var rapport: int = issuer.relations[target.id]
			Agreement.set_relation(issuer, target, rapport - maxi(10, rapport - 39))
			if state.player_force in [issuer.id, target.id]:
				events.append(notice)
	var returned := Travel.return_diplomat(state, terrain, party)
	if returned["error"] != OK:
		return returned
	return {"error": OK, "events": events, "accepted": accepted}


static func acceptance(state: GameState, envoy: GameState.Person, issuer_id: int, recipient_id: int) -> int:
	var issuer: GameState.Force = state.forces[state.forces[issuer_id].parent_force]
	var recipient: GameState.Force = state.forces[recipient_id]
	var ruler: GameState.Person = state.persons[recipient.ruler]
	var unit: GameState.Army = state.armies.get(ruler.location)
	if unit != null and (unit.order_type == ORDER or unit.order_type in range(59, 65)):
		return 0
	if recipient.id not in Frontier.neighboring_realms(state, issuer.id):
		return 0
	var reference := CampaignLoader.region_reference(state.scenario_id)
	var reports := Overview.collect(state, reference, [issuer.id, recipient.id])
	var source: Dictionary = reports[issuer.id]
	var target: Dictionary = reports[recipient.id]
	var superiority := (int(source["soldiers"]) + int(source["wounded"])) / maxi(20000, int(target["soldiers"]) + int(target["wounded"]))
	if superiority < (3 if state.companion_diplomatic_affinity else 5):
		return 0
	var resistance := maxi(0, ruler.ambition * 5 - 40)
	var reputation := (clampi(issuer.reputation, 0, 1000) - clampi(recipient.reputation, 0, 1000)) / 40
	var politics := envoy.effective_politics
	var skill := maxi(1, mini(politics, 60) / 3 * 2) + maxi(0, mini(politics, 80) - 60) + maxi(0, politics * 2 - 160)
	var penalty := maxi(0, Gift.ruler_affinity_penalty(state, issuer.id, recipient.id))
	return (reputation + superiority - int(target["cities"]) * 10 - resistance + 10 - penalty) * skill / 60
