extends RefCounted
## Prepare the supported pre-action checks and ordered military list together.

const Retreat = preload("res://core/ai/retreat_ai.gd")
const Follow = preload("res://core/ai/follow_ai.gd")
const ExecutionOrder = preload("res://core/sim/execution_order.gd")
const ArmyOrder = preload("res://core/commands/army_order.gd")
const Transport = preload("res://core/commands/troop_transport.gd")
const Return = preload("res://core/commands/personnel_return.gd")
const Offensive = preload("res://core/ai/offensive_ai.gd")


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
	for army: GameState.Army in candidate.armies.values():
		if army.order_type != Transport.ORDER or Transport.can_receive(candidate, army.owner, army.target_building):
			continue
		# Return orders require the convoy's own corps, unlike deliveries.
		if not Transport.can_receive(candidate, army.owner, army.source_city) or candidate.building(army.source_city).owner != army.owner:
			var closest := Return.closest_owned_site(candidate, army.position, army.owner, false, true)
			if closest < 0:
				return {"error": ERR_UNAVAILABLE, "reason": "Displaced transport requires a receiving garrison", "army": army.id}
			army.source_city = closest
		var redirected := ArmyOrder.assign_return(candidate, army.id, terrain)
		if redirected != OK:
			return {"error": redirected, "army": army.id}
		army.movement_delay = 0
	var retreat := Retreat.apply_all_to_candidate(candidate, terrain)
	if retreat["error"] != OK:
		return retreat
	var events: Array = retreat["events"]
	var ids := candidate.armies.keys()
	ids.sort()
	var scheduled := Offensive.prepare_departures(candidate, terrain, ids)
	if scheduled["error"] != OK:
		return scheduled
	for id: int in ids:
		if candidate.armies[id].military_status == 0:
			continue
		var follow := Follow.apply_to_candidate(candidate, terrain, id)
		if follow["error"] != OK:
			return follow
		events.append_array(follow["events"])
	var order := ExecutionOrder.select(candidate, terrain)
	if order["error"] != OK:
		return order
	return {"error": OK, "events": events, "retreat_decisions": retreat["decisions"],
		"sequence": order["sequence"], "formations": scheduled["formations"]}
