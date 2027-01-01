extends RefCounted
## Prepare one execution-phase retreat and its ordered notifications.

const ArmyOrder = preload("res://core/commands/army_order.gd")
const Pressure = preload("res://core/ai/retreat_pressure.gd")
const Feedback = preload("res://core/rules/retreat_feedback.gd")
const Threat = preload("res://core/ai/army_threat_ai.gd")
const Construction = preload("res://core/commands/construction.gd")
const BattleFeedback = preload("res://core/rules/battle_feedback.gd")


static func prepare_all(state: GameState, terrain: RefCounted) -> Dictionary:
	var simulation := state.begin_simulation()
	var candidate := simulation.candidate
	if candidate == null:
		return {"error": ERR_INVALID_DATA}
	var result := apply_all_to_candidate(candidate, terrain)
	if result["error"] == OK:
		result["before"] = simulation.before
		result["after"] = candidate.to_snapshot()
	return result


## Mutates only a private execution candidate. Discard it if this pass fails.
static func apply_all_to_candidate(candidate: GameState, terrain: RefCounted) -> Dictionary:
	var ids := candidate.armies.keys()
	ids.sort()
	var events := []
	var decisions := []
	for id: int in ids:
		if candidate.armies[id].military_status == 0:
			continue
		var result := _apply_one(candidate, terrain, id)
		if result["error"] != OK:
			return result
		if result["decision"] >= 0:
			decisions.append({"army": id, "decision": result["decision"]})
		events.append_array(result["events"])
	return {"error": OK, "decisions": decisions, "events": events}


static func prepare_one(state: GameState, terrain: RefCounted, army_id: int) -> Dictionary:
	var simulation := state.begin_simulation()
	var candidate := simulation.candidate
	if candidate == null:
		return {"error": ERR_INVALID_DATA}
	var result := _apply_one(candidate, terrain, army_id)
	if result["error"] == OK:
		result["before"] = simulation.before
		result["after"] = candidate.to_snapshot()
	return result


static func _apply_one(candidate: GameState, terrain: RefCounted, army_id: int) -> Dictionary:
	var decision := Pressure.decide(candidate, terrain, army_id)
	if decision["error"] != OK:
		return decision
	var reason: int = decision["decision"]
	var events := []
	if reason >= 0:
		var army: GameState.Army = candidate.armies[army_id]
		if not candidate.forces.has(army.owner) or not candidate.forces.has(candidate.forces[army.owner].parent_force):
			return {"error": ERR_UNAVAILABLE, "reason": "Retreat force is not represented"}
		var feedback := Feedback.prepare(candidate, army_id, reason)
		if feedback["error"] != OK:
			return feedback
		candidate.rng.state = int(feedback["rng_after"])
		var square := army.position / 5
		var owner: GameState.Force = candidate.forces[army.owner]
		if army.owner == candidate.player_force or (owner.relation_flags & 1) != 0:
			events.append({"type": "report", "army": army_id, "square": square,
				"force": owner.parent_force, "text": feedback["report"]})
		events.append({"type": "speech", "army": army_id, "square": square,
			"speaker": army.officers[0], "text": feedback["line"]})
		var transferred := Threat.transfer_previous_elapsed(candidate, army_id)
		if transferred["error"] != OK:
			return transferred
		if Construction.is_order(army.order_type):
			var site := Construction.abandon_site(candidate, terrain, army)
			if site != null:
				if army.owner == candidate.player_force or (owner.relation_flags & 1) != 0:
					events.append(BattleFeedback.construction_abandoned(candidate, owner.parent_force, site))
				events.append({"type": "construction_site_removed", "army": army.id, "building": 50 + site.id})
		ArmyOrder.begin_withdrawal(army)
	return {"error": OK, "decision": reason, "events": events}
