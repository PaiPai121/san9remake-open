extends RefCounted
## Apply the relationships changed when an attack order enters execution.

const Agreement = preload("res://core/rules/relief_agreement.gd")
const Feedback = preload("res://core/rules/battle_feedback.gd")


static func prepare(state: GameState) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	for army: GameState.Army in state.armies.values():
		if army.order_type != 38 or army.military_status in [0, 4, 7]:
			continue
		var target: RefCounted = state.armies.get(army.target_army) if army.target_army >= 250 else state.building(army.target_building)
		if target == null or not state.forces.has(target.owner):
			continue
		var attacker: GameState.Force = state.forces[state.forces[army.owner].parent_force]
		var defender: GameState.Force = state.forces[state.forces[target.owner].parent_force]
		if attacker.id == defender.id:
			continue
		var rapport: int = attacker.relations[defender.id]
		if rapport >= 40:
			var losses := Vector2i.ZERO
			if rapport >= 60:
				losses = Agreement.penalize(state, attacker, 20 if rapport >= 80 else 10, 1 if rapport >= 80 else 2)
			Agreement.set_relation(attacker, defender, 35)
			events.append(Feedback.declare_war(state, attacker, defender, army.source_city, losses))
		if (attacker.relation_flags & defender.relation_flags & 0x10) != 0:
			events.append_array(_withdraw_from_coalition(state, attacker, army.source_city))
		for court: GameState.Force in [attacker, defender]:
			var other := defender if court.id == attacker.id else attacker
			if court.relation_link != other.id:
				continue
			if attacker.id == state.player_force:
				events.append(Feedback.abandon_relief(state, attacker, defender, army.source_city))
			var losses := Agreement.penalize(state, attacker, 20)
			Agreement.set_relation(attacker, defender, int(attacker.relations[defender.id]) - 20)
			Agreement.clear(court)
			var notices := Feedback.broken_relief(state, attacker, defender, army.source_city, losses, court.id == state.player_force)
			if not notices.is_empty():
				events.append(notices)
	return events


static func _withdraw_from_coalition(state: GameState, attacker: GameState.Force, source: int) -> Array[Dictionary]:
	if state.scenario_countdown <= 0:
		return []
	var target: GameState.Force
	for force: GameState.Force in state.forces.values():
		if (force.relation_flags & 0x40) != 0:
			target = force
			break
	if target == null:
		return []
	var leader := (attacker.relation_flags & 0x20) != 0
	var losses := Agreement.penalize(state, attacker, 50)
	var initial: Array = CampaignLoader.region_reference(state.scenario_id)["forces"]
	var campaign := CampaignLoader.campaign_definition(state.campaign_id)
	var nationwide := bool(campaign.get("nationwide", false))
	var local: Array = campaign.get("forces", [])
	var members := 0
	for id: int in initial.size():
		var member: GameState.Force = state.forces.get(id)
		var flags: int = member.relation_flags if member != null else int(initial[id]["relation_flags"])
		if (flags & 0x10) == 0 or (member == null and (nationwide or id in local)):
			continue
		members += 1
		if id == attacker.id:
			continue
		var reduced := mini(35, maxi(0, int(attacker.relations[id]) - 30))
		if member != null:
			Agreement.set_relation(attacker, member, reduced)
		else:
			attacker.relations[id] = reduced
	var dissolves := leader or members < 3
	if dissolves:
		for force: GameState.Force in state.forces.values():
			force.relation_flags &= ~0x70
		state.scenario_countdown = 0
	else:
		attacker.relation_flags &= ~0x10
	return [Feedback.coalition_betrayal(state, attacker, target, source, leader, dissolves, losses)]
