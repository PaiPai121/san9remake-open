extends RefCounted
## Resolve threats in military slot order, preserving notice and retargeting order.

const SiegeClaims = preload("res://core/sim/siege_claims.gd")
const Threat = preload("res://core/sim/army_threat.gd")
const Combat = preload("res://core/rules/combat_stats.gd")
const Feedback = preload("res://core/rules/threat_feedback.gd")

static func refresh_one(state: GameState, terrain: RefCounted, army_id: int) -> Dictionary:
	return _refresh_one(state, terrain, army_id, false)


## Prepare the original ordered notifications and state changes without changing
## the live campaign. A presentation consumer must handle the returned events.
static func prepare_one(state: GameState, terrain: RefCounted, army_id: int) -> Dictionary:
	var simulation := state.begin_simulation()
	var candidate := simulation.candidate
	if candidate == null:
		return {"error": ERR_INVALID_DATA}
	var result := apply_to_candidate(candidate, terrain, army_id)
	if result["error"] != OK:
		return result
	result["before"] = simulation.before
	result["after"] = candidate.to_snapshot()
	return result


## Mutates only a private execution candidate. Discard it if this pass fails.
static func apply_to_candidate(candidate: GameState, terrain: RefCounted, army_id: int) -> Dictionary:
	return _refresh_one(candidate, terrain, army_id, true)


static func apply_all_to_candidate(state: GameState, terrain: RefCounted) -> Dictionary:
	var ids := state.armies.keys()
	ids.sort()
	var targets: Threat.Targets
	var events := []
	for id: int in ids:
		var source: GameState.Army = state.armies[id]
		if source.military_status == 0 or (source.military_flags & 2) != 0:
			continue
		if targets == null:
			targets = Threat.collect_targets(state, terrain)
		var result := _refresh_one(state, terrain, id, true, targets)
		if result["error"] != OK:
			return result
		if result.has("events"):
			events.append_array(result["events"])
	return {"error": OK, "events": events}


static func _refresh_one(state: GameState, terrain: RefCounted, army_id: int, prepare_events: bool, positions: Threat.Targets = null) -> Dictionary:
	if not state.armies.has(army_id):
		return {"error": ERR_INVALID_PARAMETER}
	var source: GameState.Army = state.armies[army_id]
	if (source.military_flags & 2) != 0:
		return {"error": OK, "skipped": true}
	var targets := Threat.candidates(state, terrain, army_id, positions)
	if targets["error"] != OK:
		return targets
	var qualified: Array = targets["qualified"]
	if qualified.is_empty():
		source.military_flags |= 0x800000
		return {"error": OK, "decision": -1, "target": -1}
	var new_flags := source.military_flags & ~0x800000
	var order := 52 if source.military_status in [4, 7] else source.order_type
	var subject := source.source_city if source.military_status in [4, 7] else source.target_building
	if source.military_status not in [4, 7] and source.target_army >= 0:
		subject = source.target_army
	var current_target := -1 if source.military_status in [4, 7] else source.combat_target
	var gated := (source.military_flags & (0x300000 | 4 | 0x400000)) != 0 or order not in [38, 39] or source.military_status not in [1, 8]
	if gated or qualified.has(subject) or qualified.has(current_target):
		source.military_flags = new_flags
		return {"error": OK, "decision": -1, "target": -1}
	if source.officers.is_empty():
		return {"error": ERR_UNAVAILABLE, "reason": "Threat decision requires a commander"}
	var target_id := -1
	var best_score := 0
	var target_power := 0
	for id: int in qualified:
		if not state.armies.has(id):
			return {"error": ERR_UNAVAILABLE, "reason": "Threat decision requires an independent target"}
		var rate := Combat.army_power(state, id, 1)
		if rate["error"] != OK:
			return rate
		var other: GameState.Army = state.armies[id]
		var value: int = rate["value"]
		if not other.officers.is_empty() and state.persons[other.officers[0]].status == 0:
			value /= 20
		var score := wrapi(value * other.soldiers, -2147483648, 2147483648)
		# The first slot wins ties. The officer penalty affects selection only.
		if target_id < 0 or score > best_score:
			target_id = id
			best_score = score
			target_power = _total_power(rate["value"], other.soldiers)
	var source_rate := Combat.army_power(state, army_id, 1)
	if source_rate["error"] != OK:
		return source_rate
	var first := _total_power(source_rate["value"], source.soldiers)
	var ratio := int(wrapi(first * 100, -2147483648, 2147483648) / target_power)
	var disposition: int = state.persons[source.officers[0]].disposition
	var decision: int
	if (source.military_flags & 0x1000) != 0:
		decision = 0 if disposition in [0, 1] or wrapi(ratio + (25 if disposition == 2 else 0), -2147483648, 2147483648) > 100 else 1
	else:
		decision = 2 if disposition in [2, 3] or maxi(0, wrapi(ratio - (0 if disposition == 1 else 25), -2147483648, 2147483648)) < 100 else 3
	var controlled: bool = source.owner == state.player_force or (state.forces[source.owner].relation_flags & 1) != 0
	var needs_message := (source.military_flags & 0x800000) != 0 or decision in [0, 3]
	if not prepare_events and (needs_message or controlled):
		return {"error": ERR_UNAVAILABLE, "reason": "Threat retargeting or original notifications are not yet connected", "decision": decision}
	var events := []
	var feedback := {}
	var square := source.position / 5
	if needs_message:
		var target: GameState.Army = state.armies[target_id]
		if target.officers.is_empty():
			return {"error": ERR_UNAVAILABLE, "reason": "Threat message requires a target commander"}
		feedback = Feedback.prepare(state, source.officers[0], target.officers[0], decision, state.rng.state)
		if feedback["error"] != OK:
			return feedback
	if decision in [0, 3]:
		var transfer := transfer_previous_elapsed(state, army_id)
		if transfer["error"] != OK:
			return transfer
		source.combat_target = target_id
		source.waypoint = -1
	if controlled:
		events.append({"type": "target_notice", "army": army_id, "target": target_id})
	if needs_message:
		state.rng.state = int(feedback["rng_after"])
		if controlled:
			events.append({"type": "report", "army": army_id, "square": square,
				"force": state.forces[source.owner].parent_force, "text": feedback["report"]})
		events.append({"type": "speech", "army": army_id, "square": square,
			"speaker": source.officers[0], "text": feedback["line"]})
	source.military_flags = new_flags
	return {"error": OK, "decision": decision, "target": target_id, "ratio": ratio, "events": events}


static func _total_power(rate: int, soldiers: int) -> int:
	return maxi(1, wrapi(rate * soldiers, -2147483648, 2147483648) / 100)


## When an attacker changes target, transfer its accumulated progress to an
## ally pursuing the previous target. Raw owner takes precedence over ruler.
static func transfer_previous_elapsed(state: GameState, army_id: int) -> Dictionary:
	if not state.armies.has(army_id):
		return {"error": ERR_INVALID_PARAMETER}
	return SiegeClaims.transfer(state, state.armies[army_id])
