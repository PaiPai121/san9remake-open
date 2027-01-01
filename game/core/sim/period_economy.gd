class_name PeriodEconomy
extends RefCounted
## Salaries for officers in garrisons and units, plus the command-period resets.

const Patrol = preload("res://core/rules/patrol.gd")
const Reputation = preload("res://core/rules/reputation.gd")
const TurnOrder = preload("res://core/sim/turn_order.gd")
const GrainMarket = preload("res://core/rules/grain_market.gd")
const FreeOfficers = preload("res://core/sim/free_officers.gd")
const Prisoners = preload("res://core/sim/prisoners.gd")
const Population = preload("res://core/rules/population_forecast.gd")
const Development = preload("res://core/rules/development.gd")
const Health = preload("res://core/rules/officer_health.gd")
const Estimates = preload("res://core/sim/force_estimates.gd")
const BattleFeedback = preload("res://core/rules/battle_feedback.gd")
const OfficerLifecycle = preload("res://core/sim/officer_lifecycle.gd")
const ImperialCourt = preload("res://core/sim/imperial_court.gd")
const PrisonerNegotiation = preload("res://core/commands/prisoner_negotiation.gd")
const Gift = preload("res://core/commands/diplomatic_gift.gd")
const Exploration = preload("res://core/commands/exploration.gd")
const FieldAllegiance = preload("res://core/sim/field_allegiance.gd")
const GarrisonAllegiance = preload("res://core/sim/garrison_allegiance.gd")
const ReliefAgreement = preload("res://core/rules/relief_agreement.gd")
const Relief = preload("res://core/commands/diplomatic_relief.gd")
const Surrender = preload("res://core/commands/surrender.gd")
const OfficerTraining = preload("res://core/sim/officer_training.gd")
const RedCliffs = preload("res://core/sim/red_cliffs.gd")
const ThreeVisits = preload("res://core/sim/three_visits.gd")
const ChainedPlot = preload("res://core/sim/chained_plot.gd")
const CoalitionFormation = preload("res://core/sim/coalition_formation.gd")
const QiaoMarriage = preload("res://core/sim/qiao_marriage.gd")
const SunMarriage = preload("res://core/sim/sun_marriage.gd")
const Recognition = preload("res://core/sim/historical_recognition.gd")
const CourtPeerage = preload("res://core/sim/court_peerage.gd")
const TacticStudy = preload("res://core/sim/tactic_study.gd")
const XinyeTutorial = preload("res://core/sim/xinye_tutorial.gd")
const IntroTutorial = preload("res://core/sim/intro_tutorial.gd")
const XinyeSortieTutorial = preload("res://core/sim/xinye_sortie_tutorial.gd")
const XinyeSiegeTutorial = preload("res://core/sim/xinye_siege_tutorial.gd")
const XiapiTutorial = preload("res://core/sim/xiapi_tutorial.gd")
const Vision = preload("res://core/rules/companion_vision.gd")


## Open the next command period once the preceding day has committed.
static func prepare_command_period(state: GameState, terrain: RefCounted = null, imperial_choice := -1, prisoner_responses: Dictionary = {}, exploration_replies: Dictionary = {}, successor_choices: Dictionary = {}, gift_responses: Dictionary = {}, relief_responses: Dictionary = {}, surrender_responses: Dictionary = {}, coaching_response: Dictionary = {}, coalition_choice := -1, country_choice := -1, study_choices: Dictionary = {}) -> Dictionary:
	if not state.period_start_pending:
		return {"error": ERR_INVALID_PARAMETER}
	var start := CampaignLoader.scenario_start_date(state.scenario_id)
	var elapsed := (state.year - start.x) * 360 + (state.month - start.y) * 30 + state.day - start.z
	if state.head_mode not in [0, 1, 2, 9] or state.day not in [1, 11, 21] or elapsed <= 0:
		return {"error": ERR_UNAVAILABLE, "reason": "Campaign requires additional period-opening rules"}
	var special := state.head_mode in [2, 9]
	var simulation := state.begin_simulation()
	var candidate := simulation.candidate
	if candidate == null:
		return {"error": ERR_INVALID_DATA}
	var events: Array[Dictionary] = []
	var changed_buildings: Array[int] = []
	for party: GameState.Army in Exploration.pending_decisions(candidate):
		if not candidate.armies.has(party.id):
			continue
		if party.exploration_choice != GameState.ExplorationChoice.NONE:
			if not exploration_replies.has(party.id):
				return {"error": ERR_UNAVAILABLE, "reason": "A search proposal awaits a decision", "party": party.id}
			var settled := Exploration.settle_site_choice(candidate, terrain, party, exploration_replies[party.id], state.forces[party.owner].funds)
			if settled["error"] != OK:
				return settled
			if not settled["event"].is_empty():
				events.append(settled["event"])
			changed_buildings.append_array(settled.get("buildings", []))
			continue
		if party.exploration_discovery >= 0:
			if not exploration_replies.has(party.id):
				return {"error": ERR_UNAVAILABLE, "reason": "A discovered officer awaits an exploration decision", "party": party.id}
			var settled := Exploration.settle_discovery(candidate, terrain, party, bool(exploration_replies[party.id]))
			if settled["error"] != OK:
				return settled
			if settled["approached"]:
				events.append({"type": "exploration_report", "force": settled["force"], "square": CampaignLoader.exploration_site(candidate, settled["site"]).cell,
					"messages": [{"type": "dialog", "text": BattleFeedback.exploration_enlistment_report(candidate, settled["person"], settled["force"], settled["recruited"]),
						"sound_path": "res://imported/development/sound_%d.wav" % (5 if settled["recruited"] else 6)}]})
			if settled["improved_politics"]:
				var growth := BattleFeedback.exploration_growth(candidate, candidate.persons[settled["envoy"]], settled["force"], settled["site"])
				if growth.has("error"):
					return growth
				events.append(growth)
			continue
		if Gift.awaiting_player(candidate, party):
			var gift := Gift.arrive(candidate, terrain, party, gift_responses.get(party.id))
			if gift["error"] != OK:
				return gift
			events.append_array(gift["events"])
			continue
		if Relief.awaiting_player(candidate, party):
			var relief := Relief.arrive(candidate, terrain, party, relief_responses.get(party.id, {}))
			if relief["error"] != OK:
				return relief
			events.append_array(relief["events"])
			continue
		if Surrender.awaiting_player(candidate, party):
			var surrender := Surrender.arrive(candidate, terrain, party, surrender_responses.get(party.id))
			if surrender["error"] != OK:
				return surrender
			for event: Dictionary in surrender["events"]:
				changed_buildings.append_array(event.get("dependent_buildings", []))
				if event.has("messages") or event["type"] == "report":
					events.append(event)
			if candidate.campaign_outcome() != GameState.Outcome.IN_PROGRESS:
				return {"error": OK, "before": simulation.before, "after": candidate.to_snapshot(), "events": events, "changed_buildings": changed_buildings}
			continue
		if not PrisonerNegotiation.awaiting_player(candidate, party):
			continue
		var negotiated := PrisonerNegotiation.arrive(candidate, terrain, party, prisoner_responses.get(party.id, {}))
		if negotiated["error"] != OK:
			return negotiated
		events.append_array(negotiated["events"])
	var plot := ChainedPlot.settle(candidate, terrain)
	if plot["error"] != OK:
		return plot
	if plot.has("events"):
		events.append_array(plot["events"])
		changed_buildings.append_array(plot["buildings"])
	else:
		var expired_visits := ThreeVisits.expire(candidate)
		if not expired_visits.is_empty():
			events.append(expired_visits)
		else:
			var red_cliffs := RedCliffs.settle(candidate, terrain)
			if red_cliffs["error"] != OK:
				return red_cliffs
			if red_cliffs.has("event"):
				events.append(red_cliffs["event"])
				changed_buildings.append_array(red_cliffs["buildings"])
	var paid := pay_wages(candidate)
	if paid["error"] != OK:
		return paid
	events.append_array(paid["events"])
	recover_officers(candidate)
	recover_garrisons(candidate)
	reset_city_actions(candidate)
	var imperial := ImperialCourt.settle(candidate, imperial_choice)
	if imperial["error"] != OK:
		return imperial
	if imperial.has("event"):
		events.append(imperial["event"])
	var coalition_expires := candidate.scenario_countdown == 1
	candidate.scenario_countdown = maxi(candidate.scenario_countdown - 1, 0)
	if coalition_expires:
		var expiry := _expire_coalition(candidate)
		if expiry["error"] != OK:
			return expiry
		events.append(expiry["event"])
	GrainMarket.refresh(candidate)
	if elapsed >= 30 and not special:
		var settled := _settle_later_period(candidate, terrain)
		if settled["error"] != OK:
			return settled
		events.append_array(settled["events"])
		changed_buildings.append_array(settled["buildings"])
	events.append_array(ReliefAgreement.advance(candidate))
	if not special:
		var escapes := Prisoners.attempt_escape(candidate, terrain)
		if escapes["error"] != OK:
			return escapes
		events.append_array(escapes["events"])
	var quarter_opening := state.day == 1 and (state.month - 1) % 3 == 0
	if quarter_opening:
		var emperor_death := ImperialCourt.settle_deaths(candidate, start)
		if not emperor_death.is_empty():
			events.append(emperor_death)
		var alliance := CoalitionFormation.propose(candidate, elapsed)
		if not alliance.is_empty():
			var participation := CoalitionFormation.settle(candidate, terrain, alliance, coalition_choice)
			if participation["error"] != OK:
				return participation
			events.append_array(participation["events"])
		else:
			var wedding := QiaoMarriage.settle(candidate, start)
			if not wedding.is_empty():
				events.append(wedding)
			else:
				var marriage := SunMarriage.settle(candidate, terrain)
				if marriage["error"] != OK:
					return marriage
				if marriage.has("event"):
					events.append(marriage["event"])
					changed_buildings.append_array(marriage["buildings"])
				else:
					var recognition := Recognition.settle(candidate, elapsed)
					if not recognition.is_empty():
						events.append(recognition)
	if elapsed >= 30 and quarter_opening:
		settle_quarter(candidate)
		if not special:
			var study := TacticStudy.settle(candidate, study_choices)
			events.append_array(study.get("events", []))
			if study["error"] != OK:
				study["earlier_events"] = events
				return study
		var returns := Exploration.settle_daily_arrivals(candidate)
		if returns["error"] != OK:
			return returns
		events.append_array(returns["events"])
	if elapsed >= 360 and quarter_opening:
		var mortality := OfficerLifecycle.resolve_mortality(candidate, terrain, successor_choices)
		if mortality["error"] != OK:
			return mortality
		events.append_array(mortality["events"])
		for event: Dictionary in mortality["events"]:
			changed_buildings.append_array(event.get("dependent_buildings", []))
		if candidate.campaign_outcome() != GameState.Outcome.IN_PROGRESS:
			preload("res://core/sim/campaign_journal.gd").archive_reports(candidate, events)
			return {"error": OK, "before": simulation.before, "after": candidate.to_snapshot(), "events": events, "changed_buildings": changed_buildings}
	if candidate.month == 1 and candidate.day == 1 and not special:
		var debut := OfficerLifecycle.introduce_officers(candidate)
		if debut["error"] != OK:
			return debut
		events.append_array(debut["events"])
	reset_officer_and_garrison_actions(candidate)
	var coached := OfficerTraining.open_period(candidate, elapsed, coaching_response)
	if coached["error"] != OK:
		return coached
	events.append_array(coached.get("events", []))
	if quarter_opening:
		var politics := CourtPeerage.settle(candidate, elapsed, country_choice)
		if politics["error"] != OK:
			if politics.get("choice") == "country_title":
				politics["earlier_events"] = events
			return politics
		events.append_array(politics["events"])
		changed_buildings.append_array(politics.get("buildings", []))
	var force_order := TurnOrder.for_campaign(candidate)
	if force_order.is_empty():
		return {"error": ERR_UNAVAILABLE, "reason": "The following command order is unresolved"}
	candidate.command_force_order = force_order
	candidate.period_start_pending = false
	events.append_array(Vision.advisor_warnings(candidate))
	if candidate.head_mode == 2:
		var instruction := {"error": OK, "events": []}
		if IntroTutorial.applies(candidate):
			instruction = IntroTutorial.advance(candidate)
		elif XinyeTutorial.applies(candidate):
			instruction = XinyeTutorial.advance(candidate)
		elif XinyeSortieTutorial.applies(candidate):
			instruction = XinyeSortieTutorial.advance(candidate)
		elif XinyeSiegeTutorial.applies(candidate):
			instruction = XinyeSiegeTutorial.advance(candidate)
		elif XiapiTutorial.applies(candidate):
			instruction = XiapiTutorial.advance(candidate)
		if instruction["error"] != OK:
			return instruction
		events.append_array(instruction["events"])
	preload("res://core/sim/campaign_journal.gd").archive_reports(candidate, events)
	return {"error": OK, "before": simulation.before, "after": candidate.to_snapshot(), "force_order": force_order, "events": events, "changed_buildings": changed_buildings}


static func _expire_coalition(state: GameState) -> Dictionary:
	var target: GameState.Force
	for force: GameState.Force in state.forces.values():
		if force.id == force.parent_force and (force.relation_flags & 0x40) != 0:
			target = force
			break
	if target == null:
		return {"error": ERR_UNAVAILABLE, "reason": "Coalition expiry requires its active target"}
	var ruler: GameState.Person = state.persons[target.ruler]
	if state.building(ruler.location) == null and not state.armies.has(ruler.location):
		return {"error": ERR_UNAVAILABLE, "reason": "Coalition target location is not represented"}
	for force: GameState.Force in state.forces.values():
		if force.id == force.parent_force:
			force.relation_flags &= ~0x70
	return {"error": OK, "event": BattleFeedback.coalition_expired(state, target)}


static func settle_quarter(state: GameState) -> void:
	var reference := CampaignLoader.region_reference(state.scenario_id)
	var nationwide := CampaignLoader.is_nationwide(state.campaign_id)
	var active_forces := state.forces.keys() if nationwide else range(reference["forces"].size()).filter(func(id: int) -> bool:
		return bool(reference["forces"][id]["valid"]))
	for person: GameState.Person in state.persons.values():
		var owner: GameState.Force = state.forces.get(state.person_force(person.id))
		var parent := owner.parent_force if owner != null else -1
		for target: int in active_forces:
			if target != parent:
				var affinity: int = person.force_affinity[target]
				person.force_affinity[target] = affinity + (1 if affinity < 50 else (-1 if affinity > 50 else 0))
	for force: GameState.Force in state.forces.values():
		for target: int in active_forces:
			var other: GameState.Force = state.forces.get(target)
			if target == force.parent_force:
				continue
			if other != null and other.parent_force == force.parent_force:
				continue
			var ordinary: bool = other.ai_orders_enabled if other != null else bool(reference["forces"][target]["ordinary"])
			var allied_standard := force.ai_orders_enabled and ordinary
			var distance: int = force.relations[target]
			var step := 1 if allied_standard else 4
			if distance > 50:
				force.relations[target] = maxi(0, distance - step)
			elif distance >= (39 if allied_standard else 36):
				force.relations[target] = mini(100, distance + step)
	Population.settle_quarter(state)
	for city: GameState.City in state.cities.values():
		var owner: GameState.Force = state.forces.get(city.owner)
		if owner == null or city.military_status == 0:
			continue
		if owner.ai_orders_enabled:
			owner.funds = mini(1000000, owner.funds + Development.projected_yield(state, city, Development.COMMERCE))
			if state.month == 7:
				owner.food = mini(1000000, owner.food + Development.projected_yield(state, city, Development.AGRICULTURE))
		else:
			owner.funds = 30000


static func _settle_later_period(state: GameState, terrain: RefCounted) -> Dictionary:
	var source := CampaignLoader.region_reference(state.scenario_id)
	var events: Array[Dictionary] = []
	var buildings: Array[int] = []
	for group: Dictionary in [state.cities, state.facilities]:
		for building: RefCounted in group.values():
			var id: int = building.id if building is GameState.City else 50 + building.id
			var changed := GarrisonAllegiance.settle(state, terrain, source, id)
			if changed["error"] != OK:
				return changed
			events.append_array(changed["events"])
			buildings.append_array(changed.get("buildings", []))
	for army: GameState.Army in state.armies.values():
		if (army.military_flags & 8) == 0 or army.officers.is_empty():
			continue
		var force: GameState.Force = state.forces[state.forces[army.owner].parent_force]
		var commander: GameState.Person = state.persons[army.officers[0]]
		# A player-controlled ruler cannot defect with the army. Other
		# commanders with the maximum sense of duty never roll for defection.
		var can_defect := commander.status != 0 or (force.id != state.player_force and (force.relation_flags & 1) == 0)
		if not can_defect or (commander.status != 0 and commander.honor == 15):
			continue
		# The original only evaluates a mobile surrender after finding at least
		# two eligible opposing military units.
		var eligible := 0
		var opposition := {}
		var nearby_support := false
		for other: GameState.Army in state.armies.values():
			if other == army or other.military_status not in [1, 5, 8] or (other.military_flags & 3) != 0 or other.soldiers <= 0:
				continue
			if other.owner == army.owner and army.position.distance_squared_to(other.position) <= 2500:
				nearby_support = true
			if other.target_army != army.id and other.combat_target != army.id:
				continue
			if not GarrisonAllegiance.hostile(state, source, force, other.owner):
				continue
			eligible += 1
			var rival: int = state.forces[other.owner].parent_force
			opposition[rival] = int(opposition.get(rival, 0)) + other.soldiers
		if eligible <= 1 or nearby_support:
			continue
		var destination: GameState.Force
		for rival: int in opposition:
			var other: GameState.Force = state.forces[rival]
			if destination == null or other.reputation > destination.reputation:
				destination = other
		var present_loyalty := int(commander.force_affinity[force.id]) if commander.status != 0 else 255
		var future_loyalty := int(commander.force_affinity[destination.id]) if commander.status != 0 else 0
		var chance := (future_loyalty - present_loyalty) / 2 + int(opposition[destination.id]) / maxi(1000, army.soldiers)
		if chance > 0 and state.rng.randi_range(0, 99) < chance:
			var resolved := FieldAllegiance.defect(state, terrain, army, destination)
			if resolved["error"] != OK:
				return resolved
			events.append_array(resolved["events"])
	FreeOfficers.wander(state)
	var volunteers := FreeOfficers.offer_service(state)
	if volunteers["error"] != OK:
		return volunteers
	events.append_array(volunteers["events"])
	return {"error": OK, "events": events, "buildings": buildings}


static func pay_wages(state: GameState) -> Dictionary:
	var plans := []
	for force: GameState.Force in state.forces.values():
		if not state.forces.has(force.parent_force) or not state.forces.has(state.forces[force.parent_force].parent_force) or not state.persons.has(state.forces[force.parent_force].ruler):
			return {"error": ERR_UNAVAILABLE, "reason": "Salary loyalty requires the force's parent and ruler", "force": force.id}
		var people: Array[int] = []
		for city: GameState.City in state.cities.values():
			if city.owner == force.id:
				people.append_array(city.officers)
		for facility: GameState.Facility in state.facilities.values():
			if facility.owner == force.id:
				people.append_array(facility.officers)
		for army: GameState.Army in state.armies.values():
			if army.owner == force.id:
				people.append_array(army.officers)
		people.sort()
		for index in range(1, people.size()):
			var at := index
			while at > 0 and Estimates.officer_wage(state, state.persons[people[at]]) > Estimates.officer_wage(state, state.persons[people[at - 1]]):
				var previous := people[at - 1]
				people[at - 1] = people[at]
				people[at] = previous
				at -= 1
		plans.append({"force": force.id, "people": people})
	var events: Array[Dictionary] = []
	for plan: Dictionary in plans:
		var force: GameState.Force = state.forces[plan["force"]]
		var parent: GameState.Force = state.forces[force.parent_force]
		var affinity_force: GameState.Force = state.forces[parent.parent_force]
		var ruler: GameState.Person = state.persons[parent.ruler]
		var initial_funds := force.funds
		var discontent := false
		for id: int in plan["people"]:
			var person: GameState.Person = state.persons[id]
			if person.status not in [1, 2, 3]:
				continue
			var wage := Estimates.officer_wage(state, person)
			if force.funds < wage:
				if state.rng.randi_range(0, 99) < (16 - person.honor) * 5:
					person.force_affinity[affinity_force.id] = maxi(0, int(person.force_affinity[affinity_force.id]) - 1)
					discontent = true
				continue
			force.funds -= wage
			var distance := Patrol.compatibility_distance(person.compatibility, ruler.compatibility)
			var chance := (parent.reputation / 10 - distance + 50) / 20
			if state.rng.randi_range(0, 99) < chance:
				person.force_affinity[affinity_force.id] = mini(255, int(person.force_affinity[affinity_force.id]) + 1)
		if discontent and force.funds != initial_funds and force.id == state.player_force:
			events.append(BattleFeedback.unpaid_wages(state, force, ruler))
	return {"error": OK, "events": events}


static func recover_garrisons(state: GameState) -> void:
	var rates: Array[int] = []
	for group: Dictionary in [state.cities, state.facilities]:
		var ids := group.keys()
		ids.sort()
		for id: int in ids:
			var military: RefCounted = group[id]
			var wounded: int = military.secondary_soldiers
			if wounded <= 0 or military.military_status == 0 or (military.military_flags & 1) == 0:
				continue
			if rates.is_empty():
				rates = CampaignLoader.garrison_recovery_rates(state.scenario_id)
			var recovered := mini(1000, wounded / 10) + state.rng.randi_range(0, 99) + rates[military.building_type] * 100
			if (military.military_flags & 0x400000) == 0:
				recovered *= 2
			recovered = mini(recovered, wounded)
			var owner: GameState.Force = state.forces.get(military.owner)
			if owner != null:
				var reputation: int = state.forces[owner.parent_force].reputation
				var healing_morale := roundi(sqrt(float(reputation))) + 40
				var total: int = military.soldiers + recovered
				if total > 0:
					military.morale = (military.morale * military.soldiers + healing_morale * recovered) / total
			military.secondary_soldiers -= recovered
			military.soldiers = mini(military.soldiers + recovered, GameState.garrison_capacity(military))


static func recover_officers(state: GameState) -> void:
	for person: GameState.Person in state.persons.values():
		person.rewarded = false
		if person.health <= 0:
			continue
		Health.set_health(person, person.health - 1)


static func reset_city_actions(state: GameState) -> void:
	for city: GameState.City in state.cities.values():
		city.patrol_done = false
		city.commerce_done = false
		city.agriculture_done = false
		city.trade_done = false
		city.recruitment_done = false
		city.training_done = false
		city.repair_done = false
	for facility: GameState.Facility in state.facilities.values():
		facility.training_done = false
		facility.repair_done = false


static func reset_officer_and_garrison_actions(state: GameState) -> void:
	for city: GameState.City in state.cities.values():
		city.military_flags &= ~0x10000
	for facility: GameState.Facility in state.facilities.values():
		facility.military_flags &= ~0x10000
	for army: GameState.Army in state.armies.values():
		army.military_flags &= ~0x10000
	for person: GameState.Person in state.persons.values():
		person.acted = false
	for force_id: int in state.forces:
		if state.forces[force_id].parent_force == force_id:
			state.forces[force_id].reputation = Reputation.calculate(state, force_id)


