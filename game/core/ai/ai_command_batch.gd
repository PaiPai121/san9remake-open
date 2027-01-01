extends RefCounted
## Prepare the remaining forces' turns on a single candidate campaign.

const Domestic = preload("res://core/ai/domestic_ai.gd")
const Repair = preload("res://core/ai/repair_ai.gd")
const Training = preload("res://core/ai/training_ai.gd")
const OpeningOrders = preload("res://core/ai/ai_opening_orders.gd")
const Order = preload("res://core/sim/turn_order.gd")
const Interception = preload("res://core/ai/interception_ai.gd")
const Exploration = preload("res://core/ai/exploration_ai.gd")
const Market = preload("res://core/ai/grain_trade_ai.gd")
const Recruitment = preload("res://core/ai/recruitment_ai.gd")
const Reward = preload("res://core/ai/reward_ai.gd")
const TreasureAI = preload("res://core/ai/treasure_ai.gd")
const Enlistment = preload("res://core/ai/officer_enlistment_ai.gd")
const CovertMission = preload("res://core/ai/covert_mission_ai.gd")
const Appointments = preload("res://core/ai/appointments_ai.gd")
const Offensive := preload("res://core/ai/offensive_ai.gd")
const OfficerTransfer := preload("res://core/ai/officer_transfer_ai.gd")
const PrisonerDisposition := preload("res://core/ai/prisoner_disposition_ai.gd")
const PrisonerNegotiation := preload("res://core/ai/prisoner_negotiation_ai.gd")
const FieldSchemes := preload("res://core/ai/field_scheme_ai.gd")
const FieldSupport := preload("res://core/ai/field_support_ai.gd")
const TroopTransport := preload("res://core/ai/troop_transport_ai.gd")
const Relief := preload("res://core/ai/diplomatic_relief_ai.gd")
const Journal := preload("res://core/sim/campaign_journal.gd")
const CorpsOrganization := preload("res://core/ai/corps_organization.gd")
const DiplomaticPlanning := preload("res://core/ai/diplomatic_planning.gd")
const CompanionEconomy := preload("res://core/rules/companion_economy.gd")
const AttackStrategy := preload("res://core/ai/attack_strategy.gd")


static func prepare_after_player(state: GameState, player: int, terrain: RefCounted, successors: Dictionary = {}) -> Dictionary:
	var remaining := Order.remaining_after_player(state, player)
	if remaining["error"] != OK:
		return remaining
	return _prepare_turns(state, remaining["forces"], terrain, successors, player)


static func prepare_observed(state: GameState, terrain: RefCounted) -> Dictionary:
	return _prepare_turns(state, state.command_force_order, terrain, {})


static func _prepare_turns(state: GameState, force_ids: Array[int], terrain: RefCounted, successors: Dictionary, player := -1) -> Dictionary:
	var simulation := state.begin_simulation()
	var candidate := simulation.candidate
	if candidate == null:
		return {"error": ERR_INVALID_DATA}
	var events: Array[Dictionary] = []
	if candidate.companion_no_ai_corps:
		for id: int in force_ids:
			if not candidate.forces.has(id):
				continue
			var merged := CorpsOrganization.run_turn(candidate, id)
			if merged["error"] != OK:
				return merged
			events.append_array(merged["events"])
	var start := CampaignLoader.scenario_start_date(state.scenario_id)
	var start_day := OpeningOrders.day_index(start.x, start.y, start.z)
	DiplomaticPlanning.prepare_ranking(candidate, OpeningOrders.day_index(candidate.year, candidate.month, candidate.day))
	if player >= 0 and state.companion_auto_domestic and state.head_mode == 0 and state.forces[player].parent_force == player:
		candidate.forces[player].ai_rival_force = OpeningOrders.scenario_rival(candidate, player)
		var domestic := _apply_turn(candidate, player, OpeningOrders.player_domestic(candidate, player, start_day), terrain, successors, true)
		if domestic["error"] != OK:
			return domestic
		events.append_array(domestic["events"])
	var pending := force_ids.duplicate()
	var prepared_for_ai := false
	while not pending.is_empty():
		var force_id: int = pending.pop_front()
		if not candidate.forces.has(force_id):
			continue
		if not prepared_for_ai and candidate.forces[force_id].parent_force == force_id:
			CompanionEconomy.apply_unstaffed_decay(candidate)
			_adapt_officer_affinity(candidate)
			AttackStrategy.refresh(candidate)
			prepared_for_ai = true
		var rival := OpeningOrders.scenario_rival(candidate, force_id)
		var strategy := OpeningOrders.strategy_orders(candidate, force_id, rival)
		var schedule := OpeningOrders.eligible(candidate, force_id, start_day, strategy)
		if schedule["error"] != OK:
			schedule["force"] = force_id
			return schedule
		candidate.forces[force_id].ai_rival_force = rival
		var result := _apply_turn(candidate, force_id, schedule["orders"], terrain, successors)
		if result["error"] != OK:
			if result.get("choice", "") != "ruler_successor":
				result["force"] = force_id
			return result
		for event: Dictionary in result["events"]:
			if event.get("type") == "ai_corps_dissolved":
				pending.erase(event["corps"])
			elif event.get("type") == "ai_corps_created":
				pending.append(event["corps"])
		events.append_array(result["events"])
	Journal.archive_reports(candidate, events)
	return {"error": OK, "before": simulation.before, "candidate": candidate, "events": events}


static func _adapt_officer_affinity(state: GameState) -> void:
	var probability := state.companion_affinity_coefficient * 10
	if probability == 0:
		return
	var ids := state.persons.keys()
	ids.sort()
	for id: int in ids:
		var officer: GameState.Person = state.persons[id]
		if officer.status not in [1, 2, 3]:
			continue
		var court: GameState.Force = state.forces.get(state.person_force(id))
		if court == null:
			continue
		var ruler: GameState.Person = state.persons[state.forces[court.parent_force].ruler]
		if ruler.location < 0 or officer.location != ruler.location:
			continue
		if probability < 100 and (state.rng.randi_range(0, 32767) * officer.compatibility) % 100 >= probability:
			continue
		var distance := ruler.compatibility - officer.compatibility
		if distance == 0:
			continue
		var delta := 1 if (distance > 0 and distance <= 75) or distance < -75 else -1
		officer.compatibility = posmod(officer.compatibility + delta, 150)


static func prepare(state: GameState, force_id: int, commands: Array, terrain: RefCounted = null) -> Dictionary:
	var simulation := state.begin_simulation()
	var candidate := simulation.candidate
	if candidate == null:
		return {"error": ERR_INVALID_DATA}
	DiplomaticPlanning.prepare_ranking(candidate, OpeningOrders.day_index(candidate.year, candidate.month, candidate.day))
	var result := _apply_turn(candidate, force_id, commands, terrain)
	if result["error"] != OK:
		result["force"] = force_id
		return result
	return {"error": OK, "before": simulation.before, "after": candidate.to_snapshot(), "events": result["events"]}


static func _apply_turn(candidate: GameState, force_id: int, orders: Array, terrain: RefCounted = null, successors: Dictionary = {}, player_domestic := false) -> Dictionary:
	var events: Array[Dictionary] = []
	var realm: GameState.Force = candidate.forces[candidate.forces[force_id].parent_force]
	var restrict_support := (candidate.companion_no_delegated_support and force_id != realm.id
		and (realm.id == candidate.player_force or (realm.relation_flags & 1) != 0))
	for order: Variant in orders:
		if restrict_support and order in [28, 51, "troop_transport", "field_support"]:
			continue
		var command: String
		if order is String:
			command = order
		elif order == 9:
			command = "offensive_sortie"
		elif order == 57:
			command = "redeploy_for_defense"
		elif order == 58:
			command = "interception"
		elif order == 59:
			command = "relief_sortie"
		elif order in [25, 26]:
			command = "field_scheme"
		elif order in [27, 28]:
			command = "field_support"
		elif order == 34:
			command = "diplomatic_relief"
		elif order == 35:
			command = "prisoner_negotiation"
		elif order == 51:
			command = "troop_transport"
		else:
			command = OpeningOrders.DOMESTIC_ACTIONS.get(order, "")
			if command.is_empty():
				return {"error": ERR_UNAVAILABLE, "order": order, "reason": "AI opening order requires its candidate and action rules"}
		var result: Dictionary
		match command:
			"corps_organization":
				result = CorpsOrganization.run_turn(candidate, force_id)
			"patrol", "commerce", "agriculture":
				result = Domestic.run_turn(candidate, force_id, command, player_domestic)
			"training":
				result = Training.run_turn(candidate, force_id, player_domestic)
			"redeploy_for_defense":
				result = Interception.redeploy_for_defense(candidate, force_id, terrain)
			"repair":
				result = Repair.run_turn(candidate, force_id, player_domestic)
			"interception":
				result = Interception.run_turn(candidate, terrain, force_id) if terrain != null else {"error": ERR_INVALID_PARAMETER}
			"offensive_sortie":
				result = Offensive.run_turn(candidate, terrain, force_id) if terrain != null else {"error": ERR_INVALID_PARAMETER}
			"relief_sortie":
				result = Offensive.run_relief_turn(candidate, terrain, force_id) if terrain != null else {"error": ERR_INVALID_PARAMETER}
			"exploration":
				result = Exploration.run_turn(candidate, terrain, force_id) if terrain != null else {"error": ERR_INVALID_PARAMETER}
			"grain_trade":
				result = Market.run_turn(candidate, force_id)
			"recruitment":
				result = Recruitment.run_turn(candidate, force_id)
			"reward":
				result = Reward.run_turn(candidate, force_id)
			"treasure_award":
				result = TreasureAI.award(candidate, force_id)
			"treasure_confiscation":
				result = TreasureAI.confiscate(candidate, force_id)
			"advisor_appointment":
				result = Appointments.appoint_advisor(candidate, force_id)
			"appointments":
				result = Appointments.run_turn(candidate, force_id)
			"officer_enlistment":
				result = Enlistment.run_turn(candidate, force_id)
			"rival_enlistment":
				result = Enlistment.run_turn(candidate, force_id, true)
			"officer_transfer":
				result = OfficerTransfer.run_turn(candidate, terrain, force_id, OfficerTransfer.staffing_targets(candidate, force_id)) if terrain != null else {"error": ERR_INVALID_PARAMETER}
			"troop_transport":
				result = TroopTransport.run_turn(candidate, terrain, force_id)
			"prisoner_disposition":
				result = PrisonerDisposition.run_turn(candidate, terrain, force_id, successors) if terrain != null else {"error": ERR_INVALID_PARAMETER}
			"diplomatic_relief":
				result = Relief.run_turn(candidate, terrain, force_id) if terrain != null else {"error": ERR_INVALID_PARAMETER}
			"gift", "surrender":
				if candidate.companion_ai_diplomatic_ranking and terrain == null:
					return {"error": ERR_INVALID_PARAMETER, "command": command}
				result = DiplomaticPlanning.run_turn(candidate, terrain, force_id, command == "gift")
			"prisoner_negotiation":
				result = PrisonerNegotiation.run_turn(candidate, terrain, force_id) if terrain != null else {"error": ERR_INVALID_PARAMETER}
			"field_scheme":
				result = FieldSchemes.run_turn(candidate, terrain, force_id, order)
			"field_support":
				result = FieldSupport.run_turn(candidate, terrain, force_id, order)
			"discord", "sabotage", "raid", "instigation":
				var mission: int = {"discord": 29, "sabotage": 30, "raid": 31, "instigation": 32}[command]
				result = CovertMission.run_turn(candidate, terrain, force_id, mission) if terrain != null else {"error": ERR_INVALID_PARAMETER}
			"remaining":
				result = Training.apply_remaining(candidate, force_id)
			_:
				return {"error": ERR_UNAVAILABLE, "command": command}
		if result["error"] != OK:
			result["command"] = command
			return result
		events.append_array(result["events"])
	return {"error": OK, "events": events}
