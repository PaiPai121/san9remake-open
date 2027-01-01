extends RefCounted
## Prepare the supported response when an acquired target begins retreating.

const ArmyOrder = preload("res://core/commands/army_order.gd")
const Feedback = preload("res://core/rules/threat_feedback.gd")
const RetreatFeedback = preload("res://core/rules/retreat_feedback.gd")
const Geometry = preload("res://core/sim/army_geometry.gd")
const Threat = preload("res://core/sim/army_threat.gd")


static func prepare_one(state: GameState, terrain: RefCounted, army_id: int) -> Dictionary:
	var simulation := state.begin_simulation()
	var candidate := simulation.candidate
	if candidate == null:
		return {"error": ERR_INVALID_DATA}
	var result := apply_to_candidate(candidate, terrain, army_id)
	if result["error"] == OK:
		result["before"] = simulation.before
		result["after"] = candidate.to_snapshot()
	return result


## Mutates only a private execution candidate. Discard it if this pass fails.
static func apply_to_candidate(candidate: GameState, terrain: RefCounted, army_id: int) -> Dictionary:
	if not candidate.armies.has(army_id):
		return {"error": ERR_INVALID_PARAMETER}
	var army: GameState.Army = candidate.armies[army_id]
	var events := []
	var decision := -1
	if (army.military_flags & 0x300000) == 0 and army.order_type in [38, 39] and army.military_status in [1, 8]:
		var id: int = army.combat_target
		var target: RefCounted = candidate.cities.get(id) if id >= 0 and id < 50 else (candidate.facilities.get(id - 50) if id >= 50 and id < 250 else candidate.armies.get(id))
		if id >= 0 and target == null:
			return {"error": ERR_UNAVAILABLE, "reason": "Retreating target is outside the represented campaign"}
		if target != null and target.military_status != 0:
			var target_order: int = 52 if target.military_status in [4, 7] else target.order_type
			if target_order == 52 and (target.military_flags & 0x40000) != 0:
				if army.officers.is_empty():
					return {"error": ERR_UNAVAILABLE, "reason": "Retreating target response requires a commander"}
				var commander: int = army.officers[0]
				var matched: bool = army.target_building == id or army.target_army == id
				var hold: bool = (army.military_flags & 0x4000) != 0 and (matched or candidate.persons[commander].disposition == 0)
				var withdraw: bool = matched and not hold
				var pursue := false
				if withdraw and candidate.persons[commander].disposition == 0:
					var nearby := _nearby_enemy(candidate, terrain, army_id)
					if nearby["error"] != OK:
						return nearby
					pursue = not nearby["value"]
					withdraw = not pursue
				var target_commander := -1
				if target is GameState.Army:
					if not target.officers.is_empty():
						target_commander = target.officers[0]
				else:
					target_commander = target.commander
				if (not withdraw and not candidate.persons.has(target_commander)) or not candidate.forces.has(army.owner):
					return {"error": ERR_UNAVAILABLE, "reason": "Retreating target response requires its commander and force"}
				if withdraw:
					if (army.military_flags & 0x80000) != 0:
						return {"error": ERR_UNAVAILABLE, "reason": "Retreat requires temporary building removal"}
					ArmyOrder.begin_withdrawal(army)
				elif not hold and not pursue:
					army.combat_target = -1
					army.waypoint = -1
				var feedback: Dictionary = RetreatFeedback.prepare(candidate, army_id, 4) if withdraw else Feedback.prepare(candidate, commander, target_commander, 5 if hold else (6 if pursue else 4), candidate.rng.state)
				if feedback["error"] != OK:
					return feedback
				candidate.rng.state = int(feedback["rng_after"])
				var square := army.position / 5
				var owner: GameState.Force = candidate.forces[army.owner]
				if army.owner == candidate.player_force or (owner.relation_flags & 1) != 0:
					events.append({"type": "report", "army": army_id, "square": square,
						"force": owner.parent_force, "text": feedback["report"]})
				events.append({"type": "speech", "army": army_id, "square": square,
					"speaker": commander, "text": feedback["line"]})
				decision = 3 if withdraw else (0 if hold else (1 if pursue else 2))
	return {"error": OK, "decision": decision, "events": events}


static func _nearby_enemy(state: GameState, terrain: RefCounted, army_id: int) -> Dictionary:
	var source: GameState.Army = state.armies[army_id]
	var area := Geometry.subcell_rect(source, terrain).grow(50)
	for group: Dictionary in [state.cities, state.facilities]:
		for building: RefCounted in group.values():
			if building.military_status == 0 or (building.military_flags & 8) == 0:
				continue
			var id: int = building.id if building is GameState.City else 50 + building.id
			if not terrain.garrison_rects.has(id):
				return {"error": ERR_UNAVAILABLE, "reason": "Nearby enemy query requires the garrison position"}
			if not area.intersects(terrain.garrison_rects[id]):
				continue
			var enemy := Threat.enemy(state, source.owner, building.owner)
			if enemy["error"] != OK:
				return enemy
			if enemy["value"]:
				return {"error": OK, "value": true}
	for other: GameState.Army in state.armies.values():
		if other.id == army_id or other.military_status == 0 or (other.military_flags & 8) == 0:
			continue
		if not area.intersects(Geometry.subcell_rect(other, terrain)):
			continue
		var enemy := Threat.enemy(state, source.owner, other.owner)
		if enemy["error"] != OK:
			return enemy
		if enemy["value"]:
			return {"error": OK, "value": true}
	return {"error": OK, "value": false}
