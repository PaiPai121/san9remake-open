extends RefCounted
## Transactional daily execution for the currently supported military actions.
## Presentation consumes the frozen events before accepting the candidate.

const PathCosts = preload("res://core/sim/path_costs.gd")
const Prelude = preload("res://core/sim/execution_prelude.gd")
const Movement = preload("res://core/sim/army_movement.gd")
const Arrival = preload("res://core/sim/army_arrival.gd")
const Daily = preload("res://core/sim/daily_update.gd")
const DailyMilitary = preload("res://core/sim/daily_military.gd")
const Exploration = preload("res://core/commands/exploration.gd")
const Siege = preload("res://core/sim/siege_combat.gd")
const FieldCombat = preload("res://core/sim/field_combat.gd")
const AttackRange = preload("res://core/rules/attack_range.gd")
const Engagement = preload("res://core/sim/engagement.gd")
const Threat = preload("res://core/sim/army_threat.gd")
const Transport = preload("res://core/commands/troop_transport.gd")
const Construction = preload("res://core/commands/construction.gd")
const ConstructionWork = preload("res://core/sim/construction_work.gd")
const SupportTactics = preload("res://core/rules/support_tactics.gd")
const BattleOfficers = preload("res://core/rules/battle_officers.gd")
const BattleFeedback = preload("res://core/rules/battle_feedback.gd")
const CapturedRulers = preload("res://core/sim/captive_ruler_disposition.gd")
const Diplomacy = preload("res://core/sim/attack_diplomacy.gd")
const Journal = preload("res://core/sim/campaign_journal.gd")
const TrialStory := preload("res://core/sim/trial_story.gd")
const YuanShuTrial := preload("res://core/sim/yuan_shu_trial.gd")
const WanTrial := preload("res://core/sim/wan_trial.gd")


static func prepare(state: GameState, terrain: RefCounted) -> Dictionary:
	var plan := prepare_playback(state, terrain)
	if plan["error"] == OK:
		if plan.has("closing"):
			plan["after"] = plan["closing"]["snapshot"]
		else:
			var candidate: GameState = plan["candidate"]
			plan["after"] = candidate.to_snapshot()
			plan.erase("candidate")
	return plan


## Playback owns the private candidate until it commits or cancels the day.
## A pending choice instead needs a snapshot to replay alternative decisions.
static func prepare_playback(state: GameState, terrain: RefCounted) -> Dictionary:
	if state.campaign_outcome() != GameState.Outcome.IN_PROGRESS:
		return {"error": ERR_UNAVAILABLE, "reason": "The campaign has ended"}
	if state.period_start_pending:
		return {"error": ERR_UNAVAILABLE, "reason": "The command period is awaiting preparation"}
	var simulation := state.begin_simulation()
	var candidate := simulation.candidate
	if candidate == null:
		return {"error": ERR_INVALID_DATA}
	var trial := TrialStory.rules(candidate)
	var events: Array = Diplomacy.prepare(candidate) if candidate.is_command_phase() else []
	var prelude := Prelude.apply_to_candidate(candidate, terrain)
	if prelude["error"] != OK:
		return prelude
	var sequence: Array = prelude["sequence"]
	for id: int in sequence:
		if not state.armies.has(id):
			return {"error": ERR_UNAVAILABLE, "reason": "Embedded military actions are not yet scheduled"}
	events.append_array(prelude["events"])
	var formations: Dictionary = prelude["formations"]
	var abandoned_units := {}
	var abandoned_facilities := {}
	for event: Dictionary in events:
		if event["type"] == "construction_site_removed":
			abandoned_units[event["army"]] = true
			abandoned_facilities[int(event["building"]) - 50] = true
	var visual_changes: Array[String] = []
	if _pre_action_changed(state, candidate, abandoned_units, abandoned_facilities, formations):
		visual_changes.append("pre_action")
	var march: PathCosts.March
	var planner := Movement.new()
	for army_id: int in sequence:
		var army: GameState.Army = candidate.armies[army_id]
		var order: int = 52 if army.military_status in [4, 7] else army.order_type
		var building_project := Construction.is_order(order)
		if building_project and Construction.in_work_range(army) and army.combat_target == -1:
			continue
		if order in [38, 39]:
			var contact_error := _field_contact(candidate, terrain, army)
			if contact_error != OK:
				return {"error": contact_error, "army": army_id, "reason": "Cannot determine field attack range"}
			if candidate.armies.has(army.combat_target):
				continue
		if candidate.building(army.combat_target) != null and army.military_status in [1, 8]:
			var held := _building_contact(candidate, terrain, army, false)
			if held["error"] != OK:
				return held
			if army.combat_target != -1:
				var stay := AttackRange.catapult_holds_position(candidate, terrain, army, army.combat_target)
				if stay["error"] != OK:
					return stay
				if stay["value"] or (order != 38 and AttackRange.building_in_contact(candidate, terrain, army, army.combat_target)):
					continue
		if order not in [38, 39, Transport.ORDER, 52] and not building_project:
			return {"error": ERR_UNAVAILABLE, "reason": "Military action requires its combat or command resolution"}
		var approaching_garrison := army.military_status in [1, 8] and candidate.building(army.combat_target) != null
		if march == null:
			march = PathCosts.March.new(candidate)
		var movement := planner.advance(candidate, terrain, army_id, approaching_garrison, march)
		if movement["error"] != OK:
			return movement
		# Field obstacles stop this march. The daily threat pass decides
		# whether to engage them while preserving the original attack order.
		if movement["from"] != movement["to"]:
			events.append({"type": "army_moved", "army": army_id, "from": movement["from"], "to": movement["to"], "unit": GameState.army_snapshot(army)})
	# The military-action phase ends with the source's movement playback
	# boundary before the daily update's notifications are consumed.
	events.append({"type": "movement_interval"})
	if candidate.campaign_id == "trial_05":
		var duel := WanTrial.duels(candidate, terrain)
		if duel["error"] != OK:
			return duel
		events.append_array(duel["events"])
	var daily_sieges := {}
	for army_id: int in sequence:
		var army: GameState.Army = candidate.armies.get(army_id)
		if army == null or army.military_status not in [1, 8] or army.movement_delay > 0:
			continue
		if army.order_type in [38, 39]:
			var contact_error := _field_contact(candidate, terrain, army)
			if contact_error != OK:
				return {"error": contact_error, "army": army_id, "reason": "Cannot determine field attack range"}
		if army.order_type in [38, 39] and candidate.armies.has(army.combat_target):
			if candidate.campaign_id in TrialStory.FIELD_ENCOUNTERS:
				var duel: Dictionary = trial.encounter(candidate, terrain, army, candidate.armies[army.combat_target])
				if duel["error"] != OK:
					return duel
				if not duel["events"].is_empty():
					events.append_array(duel["events"])
					continue
			var engagement := FieldCombat.exchange(candidate, terrain, army_id, army.combat_target)
			if engagement["error"] != OK:
				return engagement
			events.append_array(engagement["tactic_events"])
			if engagement.has("type"):
				events.append(engagement)
			if engagement.has("defeat"):
				var defeat := TrialStory.army_defeated(candidate, terrain, state.armies.get(engagement["defeat"]["army"]), engagement["defeat"]["victor"])
				if defeat["error"] != OK:
					return defeat
				events.append_array(defeat["events"])
				events.append({"type": "actor_removal", "army": engagement["defeat"]["army"], "retirement": "defeat"})
				if not engagement["defeat"]["speech"].is_empty():
					events.append(engagement["defeat"]["speech"])
				events.append(engagement["defeat"]["report"])
				events.append_array(engagement["defeat"]["notices"])
		else:
			var approach := _building_contact(candidate, terrain, army, army.order_type == 38)
			if approach["error"] != OK:
				return approach
			if candidate.building(army.combat_target) == null:
				if Construction.is_order(army.order_type):
					var work := ConstructionWork.advance(candidate, terrain, army)
					if work["error"] != OK:
						return work
					events.append_array(work["events"])
				continue
			if YuanShuTrial.applies(candidate):
				var truce := YuanShuTrial.shouchun_encounter(candidate, terrain, army)
				if truce["error"] != OK:
					return truce
				if not truce["events"].is_empty():
					events.append_array(truce["events"])
					continue
			if candidate.campaign_id in TrialStory.GARRISON_ENCOUNTERS:
				var encounter: Dictionary = trial.garrison_encounter(candidate, terrain, army, army.combat_target)
				if encounter["error"] != OK:
					return encounter
				if not encounter["events"].is_empty():
					events.append_array(encounter["events"])
					if not encounter.get("resume_combat", false):
						continue
			var exchange := Siege.apply_exchange(candidate, terrain, army_id, army.combat_target, daily_sieges)
			if exchange["error"] != OK:
				return exchange
			events.append_array(exchange.get("tactic_events", []))
			if exchange.has("army"):
				exchange["type"] = "siege_exchange"
				events.append(exchange)
			if exchange.has("capture"):
				events.append(exchange["capture"])
				events.append({"type": "actor_removal", "army": army_id})
			events.append_array(exchange.get("aftermath", []))
			if exchange.has("defeat"):
				var defeat := TrialStory.army_defeated(candidate, terrain, army, exchange["defeat"]["victor"])
				if defeat["error"] != OK:
					return defeat
				events.append_array(defeat["events"])
				events.append({"type": "actor_removal", "army": army_id, "retirement": "defeat"})
				if not exchange["defeat"]["speech"].is_empty():
					events.append(exchange["defeat"]["speech"])
				events.append(exchange["defeat"]["report"])
				events.append_array(exchange["defeat"]["notices"])
		if candidate.campaign_outcome() != GameState.Outcome.IN_PROGRESS:
			if candidate.campaign_outcome() == GameState.Outcome.VICTORY:
				Journal.victory(candidate)
			Journal.archive_reports(candidate, events)
			return {"error": OK, "before": simulation.before, "candidate": candidate, "events": events,
				"visual_changes": visual_changes, "formations": formations}
	for army_id: int in sequence:
		var army: GameState.Army = candidate.armies.get(army_id)
		if army != null:
			events.append_array(_advance_unengaged_support_tactics(candidate, army))
	var daily := Daily.apply_to_candidate(candidate, terrain)
	if daily["error"] != OK:
		return daily
	events.append_array(daily["events"])
	DailyMilitary.apply_low_wall_disorder(candidate, events)
	for group: Dictionary in [candidate.cities, candidate.facilities, candidate.armies]:
		for id: int in group:
			var military: RefCounted = group[id]
			if military.military_status != 0 and not _handled_combat_contact(candidate, id, military) and (military.combat_target != -1 or (military.military_flags & (4 | 0x400000)) != 0):
				return {"error": ERR_UNAVAILABLE, "reason": "Daily contact requires complete combat resolution",
					"military": 50 + id if military is GameState.Facility else id, "target": military.combat_target, "flags": military.military_flags}
	if trial != null:
		for index in events.size():
			var event: Dictionary = events[index]
			if event["type"] == "building_capture":
				var building: int = event["building"]
				if candidate.campaign_id in TrialStory.CAPTURE_EVENTS:
					var capture: Dictionary = trial.building_captured(candidate, terrain, building, event["former_ruler"])
					if capture["error"] != OK:
						return capture
					events.append_array(capture["events"])
				var arrival: Dictionary = trial.building_entered(candidate, building, candidate.building(building).owner)
				if arrival["error"] != OK:
					return arrival
				events.append_array(arrival["events"])
	if candidate.campaign_id in TrialStory.COLLAPSE_EVENTS:
		var collapse: Dictionary = trial.courts_collapsed(candidate, terrain, events)
		if collapse["error"] != OK:
			return collapse
		events.append_array(collapse["events"])
	var resolution_ids := candidate.armies.keys()
	resolution_ids.sort()
	for army_id: int in resolution_ids:
		var army: GameState.Army = candidate.armies[army_id]
		if army.military_status == 0:
			continue
		var destination := Arrival.destination_city(army)
		if destination >= 0 and (army.route_waypoint == -1 or army.military_status in [4, 7] or army.order_type == 52):
			if army.order_type == Transport.ORDER and army.military_status not in [4, 7] and not Transport.can_receive(candidate, army.owner, destination):
				continue
			var cell: Vector2i = army.position / 5
			if terrain.building_at(candidate, cell.y * terrain.width + cell.x) == destination:
				if candidate.campaign_id in TrialStory.ARRIVAL_EVENTS:
					var messenger: Dictionary = trial.army_arrived(candidate, army, destination)
					if messenger["error"] != OK:
						return messenger
					events.append_array(messenger["events"])
				if trial != null:
					var arrival: Dictionary = trial.building_entered(candidate, destination, army.owner)
					if arrival["error"] != OK:
						return arrival
					events.append_array(arrival["events"])
				var controlled: bool = army.owner == candidate.player_force or (candidate.forces[army.owner].relation_flags & 1) != 0
				if controlled:
					var received := Arrival.apply_controlled_return(candidate, terrain, army_id)
					if received["error"] != OK:
						return received
					events.append_array(received["events"])
				else:
					var received := Arrival.return_to_city(candidate, terrain, army_id)
					if received["error"] != OK:
						return received
					events.append({"type": "actor_removal", "army": army_id})
	if candidate.campaign_outcome() == GameState.Outcome.IN_PROGRESS:
		var personnel := Exploration.settle_daily_orders(candidate, terrain)
		if personnel["error"] != OK:
			return personnel
		events.append_array(personnel["events"])
	var next_period := candidate.increment_calendar_day()
	var day_end: Dictionary = candidate.to_snapshot() if not CapturedRulers.captives(candidate).is_empty() else {}
	var closing := finish_day_end(candidate, terrain, next_period)
	if closing.has("choice"):
		return {"error": OK, "before": simulation.before, "events": events, "visual_changes": visual_changes, "formations": formations,
			"closing": {"snapshot": day_end, "next_period": next_period, "prompt": closing}}
	if closing["error"] != OK:
		return closing
	events.append_array(closing["events"])
	candidate = closing["state"]
	Journal.archive_reports(candidate, events)
	return {"error": OK, "before": simulation.before, "candidate": candidate, "events": events,
		"visual_changes": visual_changes, "formations": formations}


static func finish_day_end(candidate: GameState, terrain: RefCounted, next_period: bool,
		choices: Dictionary = {}, successors: Dictionary = {}) -> Dictionary:
	var events: Array = []
	var dispositions := CapturedRulers.settle(candidate, terrain, choices, successors)
	if dispositions["error"] != OK:
		return dispositions
	events.append_array(dispositions["events"])
	var trial := TrialStory.rules(candidate)
	if candidate.campaign_id in TrialStory.COLLAPSE_EVENTS:
		var collapse: Dictionary = trial.courts_collapsed(candidate, terrain, dispositions["events"])
		if collapse["error"] != OK:
			return collapse
		events.append_array(collapse["events"])
	if trial != null and candidate.trial_outcome == GameState.Outcome.IN_PROGRESS:
		candidate.trial_outcome = trial.settle(candidate)
		if candidate.campaign_id == "trial_13" and candidate.trial_outcome == GameState.Outcome.VICTORY:
			var conclusion: Dictionary = trial.conclude(candidate, terrain)
			if conclusion["error"] != OK:
				return conclusion
		if candidate.trial_outcome == GameState.Outcome.IN_PROGRESS:
			var advance: Dictionary = trial.advance(candidate, terrain)
			if advance["error"] != OK:
				return advance
			events.append_array(advance["events"])
	if candidate.campaign_outcome() == GameState.Outcome.IN_PROGRESS:
		if next_period:
			var turn_end := Exploration.settle_turn_end(candidate, terrain)
			if turn_end["error"] != OK:
				return turn_end
			events.append_array(turn_end["events"])
		else:
			var arrivals := Exploration.settle_daily_arrivals(candidate)
			if arrivals["error"] != OK:
				return arrivals
			events.append_array(arrivals["events"])
	if next_period:
		candidate.period_start_pending = true
		if candidate.head_mode != 9:
			match candidate.campaign_outcome():
				GameState.Outcome.VICTORY: Journal.victory(candidate)
				GameState.Outcome.TIME_LIMIT: Journal.time_limit(candidate)
	return {"error": OK, "state": candidate, "events": events}


static func _field_contact(state: GameState, terrain: RefCounted, army: GameState.Army) -> Error:
	if army.movement_delay > 0:
		return OK
	var target_id := army.combat_target if army.combat_target >= 250 else army.target_army
	if not state.armies.has(target_id):
		return OK
	var reach := AttackRange.army_in_army_range(state, terrain, army.id, target_id)
	if reach["error"] != OK:
		return reach["error"]
	var defending_realm := Threat.group_attack_realm(state, army)
	if reach["value"] and (defending_realm < 0 or state.forces[state.armies[target_id].owner].parent_force == defending_realm):
		army.combat_target = target_id
		army.waypoint = -1
	elif army.combat_target == target_id:
		Engagement.apply(state, Engagement.prepare_clear(state, terrain, army.id))
		army.combat_target = -1
		army.waypoint = -1
	return OK


static func _building_contact(state: GameState, terrain: RefCounted, army: GameState.Army, acquire := true) -> Dictionary:
	if army.combat_target >= 250 or army.movement_delay > 0:
		return {"error": OK}
	if state.building(army.combat_target) != null:
		var held := AttackRange.building_in_range(state, terrain, army.id, army.combat_target) if Movement.can_attack_building(state, army, state.building(army.combat_target)) else {"error": OK, "value": false}
		if held["error"] != OK or held["value"]:
			return held
		# Casualties can shrink the attacker's formation before its next
		# action. Reopen the march while preserving its original objective.
		Engagement.apply(state, Engagement.prepare_clear(state, terrain, army.id))
		army.combat_target = -1
		army.waypoint = -1
	if not acquire or not Movement.can_attack_building(state, army, state.building(army.target_building)):
		return {"error": OK}
	var reach := AttackRange.building_in_range(state, terrain, army.id, army.target_building)
	if reach["error"] == OK and reach["value"]:
		army.combat_target = army.target_building
		army.waypoint = -1
	return reach


static func _advance_unengaged_support_tactics(state: GameState, army: GameState.Army) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if army.military_status not in [1, 8] or (army.military_flags & 8) == 0 or (army.military_flags & (4 | 0x400000 | 0x300000)) != 0:
		return events
	if army.combat_target != -1:
		return events
	var ready: Array[GameState.Person] = []
	for id: int in army.officers:
		var officer: GameState.Person = state.persons[id]
		if officer.health == 0 and officer.timer_days == 0 and not officer.acted:
			ready.append(officer)
	ready.sort_custom(func(a: GameState.Person, b: GameState.Person) -> bool:
		return BattleOfficers.combat_row(a, army) < BattleOfficers.combat_row(b, army))
	for officer: GameState.Person in ready.slice(0, 5):
		if officer.default_tactic in [SupportTactics.ENCOURAGE, SupportTactics.HEAL]:
			var result := SupportTactics.resolve(state, army, officer, officer.default_tactic)
			if not result.is_empty():
				events.append_array(BattleFeedback.support_tactic(state, army, null, result))
	return events


static func _handled_combat_contact(state: GameState, id: int, military: RefCounted) -> bool:
	if military is GameState.Army:
		return (military.order_type in range(38, 53) and state.building(military.combat_target) != null) \
			or (military.order_type in [38, 39] and state.armies.has(military.combat_target))
	var location := 50 + id if military is GameState.Facility else id
	var army: GameState.Army = state.armies.get(military.combat_target)
	# The daily garrison selector can see an approaching army before that
	# army can reach the building. An idle garrison only records its target.
	if army != null and military.order_type == -1 and (military.military_flags & (4 | 8 | 0x400000)) == 0:
		return true
	return army != null and army.order_type in range(38, 53) and army.combat_target == location


## Compare the live and proposed actors directly. The formation and
## abandoned-site events already account for those specific visual changes.
static func _pre_action_changed(before: GameState, after: GameState, abandoned_units: Dictionary,
		abandoned_facilities: Dictionary, formations: Dictionary) -> bool:
	if before.armies.size() != after.armies.size() or before.cities.size() != after.cities.size():
		return true
	for unit: GameState.Army in before.armies.values():
		var next: GameState.Army = after.armies.get(unit.id)
		if next == null or unit.ship != next.ship or _actor_changed(unit, next, abandoned_units.has(unit.id)):
			return true
		var formation := unit.formation
		if formations.has(unit.id):
			formation = formations[unit.id].get("formation", formation)
		if formation != next.formation:
			return true
	for city: GameState.City in before.cities.values():
		var next: GameState.City = after.cities.get(city.id)
		if _garrison_changed(city, next) or city.order != next.order or city.commerce != next.commerce or city.agriculture != next.agriculture:
			return true
	var count := before.facilities.size() - after.facilities.size()
	for id: int in abandoned_facilities:
		count -= int(before.facilities.has(id)) - int(after.facilities.has(id))
	if count != 0:
		return true
	for site: GameState.Facility in before.facilities.values():
		if not abandoned_facilities.has(site.id) and _garrison_changed(site, after.facilities.get(site.id)):
			return true
	return false


static func _garrison_changed(site: RefCounted, next: RefCounted) -> bool:
	return next == null or site.order_type != next.order_type or site.durability != next.durability \
		or site.under_construction != next.under_construction or site.commander != next.commander or _actor_changed(site, next)


static func _actor_changed(unit: RefCounted, next: RefCounted, abandoned := false) -> bool:
	var flags := 1 | 4 | 0x400000 | 0x100000 | 0x200000
	if not abandoned:
		flags |= Construction.SITE_OPEN
	return unit.owner != next.owner or unit.military_status != next.military_status or unit.soldiers != next.soldiers \
		or unit.morale != next.morale or ((unit.military_flags ^ next.military_flags) & flags) != 0 or unit.officers != next.officers
