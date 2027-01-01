extends RefCounted
## Prepares the currently supported daily passes in their original order.
## The caller owns presentation, calendar advancement and committing the result.

const Supply = preload("res://core/sim/daily_supply.gd")
const SupplyFeedback = preload("res://core/rules/supply_feedback.gd")
const People = preload("res://core/sim/daily_people.gd")
const Military = preload("res://core/sim/daily_military.gd")
const Threat = preload("res://core/ai/army_threat_ai.gd")
const Speech = preload("res://core/sim/daily_speech.gd")
const Enlistment = preload("res://core/commands/officer_enlistment.gd")
const CovertMission = preload("res://core/commands/covert_mission.gd")
const PrisonerNegotiation = preload("res://core/commands/prisoner_negotiation.gd")
const Gift = preload("res://core/commands/diplomatic_gift.gd")
const Relief = preload("res://core/commands/diplomatic_relief.gd")
const Surrender = preload("res://core/commands/surrender.gd")
const IntroTutorial = preload("res://core/sim/intro_tutorial.gd")


static func prepare(state: GameState, terrain: RefCounted) -> Dictionary:
	var simulation := state.begin_simulation()
	var candidate := simulation.candidate
	if candidate == null:
		return {"error": ERR_INVALID_DATA}
	var result := apply_to_candidate(candidate, terrain)
	if result["error"] == OK:
		result["before"] = simulation.before
		result["after"] = candidate.to_snapshot()
	return result


## Mutates only a private execution candidate. Discard it if this pass fails.
static func apply_to_candidate(candidate: GameState, terrain: RefCounted) -> Dictionary:
	for group: Dictionary in [candidate.cities, candidate.facilities, candidate.armies]:
		for military: RefCounted in group.values():
			var order: int = 52 if military.military_status in [4, 7] else military.order_type
			if military.military_status != 0 and order >= 21 and order <= 37:
				if not military is GameState.Army or order not in [21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32, Gift.ORDER, Relief.ORDER, PrisonerNegotiation.ORDER, Surrender.ORDER, 37] or (military.military_flags & 2) == 0:
					return {"error": ERR_UNAVAILABLE, "reason": "Personnel order or exploration result is not yet represented"}
	var events: Array = []
	var result := Supply.advance_garrisons(candidate, terrain)
	if result["error"] != OK:
		return result
	for event: Dictionary in result["events"]:
		if event["type"] in ["actor_removal", "report"]:
			events.append(event)
			continue
		var feedback := SupplyFeedback.prepare(candidate, event)
		if feedback["error"] != OK:
			return feedback
		var frozen := event.duplicate(true)
		frozen["messages"] = feedback["messages"]
		events.append(frozen)
	People.decrement_timers(candidate)
	result = People.award_military_proficiency(candidate, terrain)
	if result["error"] != OK:
		return result
	result = Military.advance_statuses(candidate, terrain)
	if result["error"] != OK:
		return result
	events.append_array(result["events"])
	for army: GameState.Army in candidate.armies.values():
		if army.order_type == 24:
			Enlistment.advance(candidate, army)
		elif army.order_type in range(33, 37):
			match army.order_type:
				Gift.ORDER: result = Gift.advance(candidate, terrain, army)
				Relief.ORDER: result = Relief.advance(candidate, terrain, army)
				PrisonerNegotiation.ORDER: result = PrisonerNegotiation.advance(candidate, terrain, army)
				Surrender.ORDER: result = Surrender.advance(candidate, terrain, army)
			if result["error"] != OK:
				return result
			events.append_array(result["events"])
		elif army.order_type in [25, 26, 27, 28, 29, 30, 31, 32]:
			CovertMission.advance(candidate, army, terrain)
		elif army.order_type in [21, 22] and army.personnel_days > 0:
			var destination: Vector2i = terrain.building_rect(candidate, army.target_building).get_center()
			army.position = Vector2i(Vector2(army.position).move_toward(Vector2(destination), 30.0).round())
			army.personnel_days -= 1
		elif army.order_type in [23, 37] and (army.military_flags & 2) != 0 and army.personnel_days > 0:
			army.personnel_days -= 1
	result = Threat.apply_all_to_candidate(candidate, terrain)
	if result["error"] != OK:
		return result
	events.append_array(result["events"])
	result = Military.refresh_building_targets(candidate, terrain)
	if result["error"] != OK:
		return result
	result = Speech.prepare_common(candidate, terrain)
	if result["error"] != OK:
		return result
	candidate.rng.state = int(result["rng_after"])
	# One caption per map actor. Keep explicit notices such as waypoint arrival
	# when incidental dialogue rolls for the same actor on this day.
	var speaking := {}
	for event: Dictionary in events:
		if event["type"] == "speech":
			speaking[event.get("military", event.get("army"))] = true
	for line: Dictionary in result["events"]:
		if not speaking.has(line["military"]):
			events.append(line)
	events.append_array(IntroTutorial.daily_reports(candidate))
	return {"error": OK, "events": events}
