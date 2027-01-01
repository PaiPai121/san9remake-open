extends RefCounted
## Send one officer to investigate a building. Personnel travel uses the
## independent-unit slots, but is not a visible marching army.

const Commander = preload("res://core/rules/city_commander.gd")
const BuildingClasses = preload("res://core/sim/path_costs.gd")
const Patrol = preload("res://core/rules/patrol.gd")
const Return = preload("res://core/commands/personnel_return.gd")
const Enlistment = preload("res://core/commands/officer_enlistment.gd")
const CovertMission = preload("res://core/commands/covert_mission.gd")
const PrisonerNegotiation = preload("res://core/commands/prisoner_negotiation.gd")
const Gift = preload("res://core/commands/diplomatic_gift.gd")
const Relief = preload("res://core/commands/diplomatic_relief.gd")
const Surrender = preload("res://core/commands/surrender.gd")
const Treasures = preload("res://core/rules/treasures.gd")
const Feedback = preload("res://core/rules/battle_feedback.gd")
const Penglai = preload("res://core/sim/penglai.gd")
const ImperialRite = preload("res://core/sim/imperial_rite.gd")
const BronzeBirdTerrace = preload("res://core/sim/bronze_bird_terrace.gd")
const Shanyang = preload("res://core/sim/shanyang_gong.gd")
const SpecialistVisits = preload("res://core/sim/specialist_visits.gd")
const CaiYan = preload("res://core/sim/cai_yan_return.gd")
const MysticBook = preload("res://core/sim/mystic_book.gd")
const Scholars = preload("res://core/sim/scholar_encounters.gd")
const ThreeVisits = preload("res://core/sim/three_visits.gd")
const Community = preload("res://core/sim/community_exploration.gd")
const Landmarks = preload("res://core/sim/landmark_exploration.gd")
const Merchant = preload("res://core/sim/merchant_investment.gd")
const Wildlife = preload("res://core/sim/wildlife_exploration.gd")
const RuralConflict = preload("res://core/sim/rural_conflict.gd")
const Bandits = preload("res://core/sim/bandit_exploration.gd")


static func start_in_city(state: GameState, city_id: int, person_id: int) -> Dictionary:
	return start_at_site(state, city_id, person_id)


static func candidates(state: GameState, city_id: int, owner: int) -> Array[int]:
	var city := state.building(city_id)
	var result: Array[int] = []
	if city == null or city.owner != owner or state.head_mode == 9 or city.military_status != 1 or (city.military_flags & 0x400000) != 0:
		return result
	for id: int in city.officers:
		if not state.persons[id].acted:
			result.append(id)
	return result


## Searches resolve at a period boundary, including searches at the issuing site.
static func mission_days(state: GameState, terrain: RefCounted, site_id: int, target_id: int) -> int:
	if site_id == target_id:
		return 10
	var origin: Vector2i = state.building(site_id).cell * 5 + Vector2i(2, 2)
	var travel := Return.days_between(origin, destination_point(state, terrain, target_id))
	return maxi(10, (travel + 9) / 10 * 10)


static func start_at_site(state: GameState, site_id: int, person_id: int, destination := -1, terrain: RefCounted = null) -> Dictionary:
	var city: RefCounted = _site(state, site_id)
	var person: GameState.Person = state.persons.get(person_id)
	if city == null or person == null or not state.forces.has(city.owner) or not city.officers.has(person_id):
		return {"error": ERR_INVALID_PARAMETER}
	if city.building_type < 0 or city.building_type >= BuildingClasses.BUILDING_CLASSES.size() or BuildingClasses.BUILDING_CLASSES[city.building_type] > 6:
		return {"error": ERR_UNAVAILABLE}
	var flags: int = city.military_flags
	var combat: bool = (flags & 0x400000) != 0 if (flags & 1) != 0 else (flags & (4 | 0x400000)) != 0
	if city.military_status != 1 or combat or person.acted or person.status not in [0, 1, 2, 3]:
		return {"error": ERR_UNAVAILABLE}
	var target_id := site_id if destination < 0 else destination
	if not can_search_site(state, city.owner, target_id):
		return {"error": ERR_UNAVAILABLE, "reason": "The destination does not allow exploration"}
	if target_id != site_id and terrain == null:
		return {"error": ERR_INVALID_PARAMETER}
	var unit_id := -1
	for id in range(250, 1100):
		if not state.armies.has(id):
			unit_id = id
			break
	if unit_id < 0:
		return {"error": ERR_UNAVAILABLE, "reason": "No independent personnel slot is available"}
	var unit := GameState.Army.new()
	unit.id = unit_id
	unit.owner = city.owner
	unit.source_city = city.id if site_id < 50 else city.city
	unit.personnel_site = site_id
	unit.exploration_site = target_id
	unit.target_building = unit.source_city
	unit.position = city.cell * 5 + Vector2i(2, 2)
	unit.formation = -1
	unit.soldiers = 0
	unit.secondary_soldiers = 0
	unit.morale = 0
	unit.military_status = 1
	unit.military_flags = 2 | 0x1000000
	unit.order_type = 23
	unit.personnel_days = mission_days(state, terrain, site_id, target_id)
	# The source chooses this outcome from the officer, destination and date;
	# it does not consume the campaign's shared random stream.
	unit.exploration_roll = Return.mission_roll(state, person_id, target_id if target_id < 50 else target_id - 50)
	unit.officers = [person_id]
	person.acted = true
	person.location = unit_id
	city.officers.erase(person_id)
	if city.commander == person_id:
		city.commander = -1
	Commander.select(state, city)
	state.armies[unit_id] = unit
	return {"error": OK, "unit": unit_id, "person": person_id, "city": unit.source_city, "site": target_id}


## Resolve the missions that reach the command-period boundary.
static func prepare_turn_end(state: GameState, terrain: RefCounted = null) -> Dictionary:
	var simulation := state.begin_simulation()
	var candidate := simulation.candidate
	if candidate == null:
		return {"error": ERR_INVALID_DATA}
	var result := settle_turn_end(candidate, terrain)
	if result["error"] != OK:
		return result
	return {"error": OK, "before": simulation.before, "after": candidate.to_snapshot(), "events": result["events"]}


## The daily simulation already owns a disposable candidate. Discard it on error.
static func settle_turn_end(candidate: GameState, terrain: RefCounted) -> Dictionary:
	var due: Array[Vector2i] = []
	var returns: Array[int] = []
	var hidden_by_site: Dictionary[int, Array] = {}
	for unit: GameState.Army in candidate.armies.values():
		if (unit.military_flags & 2) == 0 or unit.personnel_days > 0:
			continue
		if unit.order_type in [21, 22, 23, Gift.ORDER, Relief.ORDER, PrisonerNegotiation.ORDER, Surrender.ORDER]:
			due.append(Vector2i(-boundary_priority(candidate, unit), unit.id))
			if unit.order_type == 23:
				hidden_by_site[unit.exploration_site] = []
		elif unit.order_type == 37:
			returns.append(unit.id)
	due.sort()
	var events: Array[Dictionary] = []
	if not hidden_by_site.is_empty():
		_collect_undiscovered(candidate, hidden_by_site)
	for entry: Vector2i in due:
		var id := entry.y
		var unit: GameState.Army = candidate.armies.get(id)
		if unit == null or unit.personnel_days != 0:
			continue
		if unit.order_type in [21, 22]:
			unit.personnel_site = unit.target_building
			returns.append(id)
			continue
		if unit.order_type == Gift.ORDER:
			if not Gift.awaiting_player(candidate, unit):
				var gift := Gift.arrive(candidate, terrain, unit)
				if gift["error"] != OK:
					return gift
				events.append_array(gift["events"])
				if unit.personnel_days == 0:
					returns.append(id)
			continue
		if unit.order_type == Relief.ORDER:
			if not Relief.awaiting_player(candidate, unit):
				var relief := Relief.arrive(candidate, terrain, unit)
				if relief["error"] != OK:
					return relief
				events.append_array(relief["events"])
				if unit.personnel_days == 0:
					returns.append(id)
			continue
		if unit.order_type == Surrender.ORDER:
			if not Surrender.awaiting_player(candidate, unit):
				var surrender := Surrender.arrive(candidate, terrain, unit)
				if surrender["error"] != OK:
					return surrender
				events.append_array(surrender["events"])
				if unit.personnel_days == 0:
					returns.append(id)
				if candidate.campaign_outcome() != GameState.Outcome.IN_PROGRESS:
					break
			continue
		if unit.order_type == PrisonerNegotiation.ORDER:
			if not PrisonerNegotiation.awaiting_player(candidate, unit):
				var negotiation := PrisonerNegotiation.arrive(candidate, terrain, unit)
				if negotiation["error"] != OK:
					return negotiation
				events.append_array(negotiation["events"].filter(func(event: Dictionary) -> bool: return event.has("messages")))
				if unit.personnel_days == 0:
					returns.append(id)
			continue
		var city: RefCounted = _site(candidate, unit.personnel_site)
		var site_id := unit.exploration_site
		var force: GameState.Force = candidate.forces.get(unit.owner)
		if city == null or force == null or city.owner != unit.owner or city.military_status == 0 or (city.military_flags & 1) == 0 or city.building_type < 0 or city.building_type >= BuildingClasses.BUILDING_CLASSES.size() or BuildingClasses.BUILDING_CLASSES[city.building_type] > 6 or unit.target_building != unit.source_city or (unit.personnel_site < 50 and city.id != unit.source_city) or (unit.personnel_site >= 50 and city.city != unit.source_city) or unit.officers.size() != 1:
			return {"error": ERR_UNAVAILABLE, "reason": "Exploration requires its original same-force city"}
		if unit.personnel_site != site_id and terrain == null:
			return {"error": ERR_INVALID_PARAMETER, "reason": "Exploration travel requires campaign terrain"}
		for group: Dictionary in [candidate.cities, candidate.facilities, candidate.armies]:
			for other: RefCounted in group.values():
				if other != unit and other.combat_target == id:
					return {"error": ERR_UNAVAILABLE, "reason": "Orders referring to the returning officer require cancellation"}
		var person: GameState.Person = candidate.persons[unit.officers[0]]
		if unit.exploration_discovery >= 0 or unit.exploration_choice != GameState.ExplorationChoice.NONE:
			continue
		# A district reassignment or new outpost can change control without
		# triggering a capture. The officer has already reached the site.
		if not can_search_site(candidate, force.id, site_id):
			_return_to_garrison(candidate, terrain, unit)
			unit.exploration_roll = -1
			if unit.personnel_days == 0:
				returns.append(id)
			continue
		var historical := {}
		var controlled := force.id == candidate.player_force or (force.relation_flags & 1) != 0
		if controlled:
			historical = ThreeVisits.visit(candidate, unit)
			if historical.is_empty() and Shanyang.eligible(candidate, unit) and not candidate.armies.values().any(
					func(other: GameState.Army) -> bool: return other.exploration_choice == GameState.ExplorationChoice.SHANYANG_GONG):
				unit.exploration_choice = GameState.ExplorationChoice.SHANYANG_GONG
				continue
			if historical.is_empty():
				if Penglai.eligible(candidate, terrain, unit):
					historical = Penglai.reveal(candidate, unit)
				elif ImperialRite.eligible(candidate, unit):
					var ceremony := ImperialRite.celebrate(candidate, unit)
					if ceremony["error"] != OK:
						return ceremony
					historical = ceremony["event"]
			if historical.is_empty() and Scholars.prepare_demand(candidate, unit):
				unit.exploration_choice = GameState.ExplorationChoice.SCHOLAR_DEMAND
				continue
			if historical.is_empty():
				historical = SpecialistVisits.settle(candidate, unit)
				if historical.has("error"):
					return historical
			if historical.is_empty() and SpecialistVisits.prepare_longevity(candidate, unit):
				unit.exploration_choice = GameState.ExplorationChoice.LONGEVITY
				continue
			if historical.is_empty():
				if Scholars.prepare_audience(candidate, unit):
					unit.exploration_choice = GameState.ExplorationChoice.SCHOLAR_AUDIENCE
					continue
				unit.exploration_choice = MysticBook.prepare(candidate, unit)
				if unit.exploration_choice != GameState.ExplorationChoice.NONE:
					continue
				if Scholars.prepare_insult(candidate, unit):
					unit.exploration_choice = GameState.ExplorationChoice.SCHOLAR_INSULT
					continue
				if CaiYan.prepare(candidate, unit) and not candidate.armies.values().any(
						func(other: GameState.Army) -> bool: return other.exploration_choice == GameState.ExplorationChoice.CAI_YAN):
					unit.exploration_choice = GameState.ExplorationChoice.CAI_YAN
					continue
		if not historical.is_empty():
			events.append(historical)
			_return_to_garrison(candidate, terrain, unit)
			if unit.personnel_days == 0:
				returns.append(id)
			continue
		if controlled and Community.prepare_disaster(candidate, unit):
			unit.exploration_choice = GameState.ExplorationChoice.DISASTER_RELIEF
			continue
		if controlled and Community.prepare_volunteers(candidate, unit):
			unit.exploration_choice = GameState.ExplorationChoice.VOLUNTEERS
			continue
		if controlled:
			if RuralConflict.prepare_thugs(candidate, unit):
				unit.exploration_choice = GameState.ExplorationChoice.THUGS
				continue
			unit.exploration_choice = Community.prepare_visitors(candidate, unit)
			if unit.exploration_choice != GameState.ExplorationChoice.NONE:
				continue
			if RuralConflict.prepare_impostors(candidate, unit):
				unit.exploration_choice = GameState.ExplorationChoice.IMPOSTORS
				continue
			unit.exploration_choice = Bandits.prepare(candidate, unit)
			if unit.exploration_choice != GameState.ExplorationChoice.NONE:
				continue
			unit.exploration_choice = Wildlife.prepare(candidate, unit)
			if unit.exploration_choice != GameState.ExplorationChoice.NONE:
				continue
			if BronzeBirdTerrace.eligible(candidate, unit):
				unit.exploration_choice = GameState.ExplorationChoice.BRONZE_BIRD_TERRACE
				continue
			unit.exploration_choice = Landmarks.prepare(candidate, unit)
			if unit.exploration_choice != GameState.ExplorationChoice.NONE:
				continue
			if Community.prepare_training(candidate, unit):
				unit.exploration_choice = GameState.ExplorationChoice.TRAINING_GROUND
				continue
			if Merchant.prepare(candidate, unit):
				unit.exploration_choice = GameState.ExplorationChoice.MERCHANT_INVESTMENT
				continue
		# Remove each discovery before the next party rolls at this site.
		var available := hidden_by_site[site_id]
		var skill := _politics_value(person.effective_politics)
		var threshold := _discovery_threshold(skill, available.size(), 15)
		var artifacts: Array[GameState.Treasure] = []
		if controlled or candidate.companion_ai_treasure_search:
			artifacts = Treasures.hidden_at(candidate, site_id)
		var treasure_threshold := _discovery_threshold(skill, artifacts.size(), 90)
		var found := 0
		var treasure := -1
		var discovery := {}
		var improved_politics := false
		if not available.is_empty() and unit.exploration_roll < threshold:
			var index := candidate.rng.randi_range(0, available.size() - 1)
			var target: GameState.Person = candidate.persons[available[index]]
			available.remove_at(index)
			if target.rank != -1:
				return {"error": ERR_UNAVAILABLE, "reason": "Exploration target requires rank recalculation"}
			var ruler: GameState.Person = candidate.persons[force.ruler]
			var distance := Patrol.compatibility_distance(target.compatibility, ruler.compatibility)
			var affinity := mini(255, int(target.force_affinity[force.id]) + (50 - distance) / 5 + 10)
			target.force_affinity[force.id] = affinity
			if controlled:
				target.status = 5
				target.acted = true
				unit.exploration_discovery = target.id
				continue
			discovery = _introduce(candidate, unit, target, true)
		elif not artifacts.is_empty() and unit.exploration_roll < treasure_threshold:
			var item: GameState.Treasure = artifacts[candidate.rng.randi_range(0, artifacts.size() - 1)]
			Treasures.give(candidate, item, candidate.forces[force.parent_force].ruler)
			treasure = item.id
			improved_politics = candidate.practice_ability(person, "politics")
		elif candidate.rng.randi_range(0, 99) < maxi(1, skill / 2):
			found = (candidate.rng.randi_range(0, 2) + 1) * skill + candidate.rng.randi_range(0, 9)
			force.funds = mini(1000000, force.funds + found)
		_return_to_garrison(candidate, terrain, unit)
		if unit.personnel_days == 0:
			returns.append(id)
		events.append({"type": "exploration_finished", "unit": id, "person": person.id, "city": unit.source_city,
			"site": site_id, "funds": found, "discovery": discovery, "treasure": treasure})
		if controlled or treasure >= 0:
			events.append(Feedback.exploration_report(candidate, force, site_id, person, found, treasure))
		if controlled and improved_politics:
			var growth := Feedback.exploration_growth(candidate, person, force.id, site_id)
			if growth.has("error"):
				return growth
			events.append(growth)
	returns.sort()
	for id: int in returns:
		var returning: GameState.Army = candidate.armies.get(id)
		if returning == null or returning.personnel_days > 0:
			continue
		var result := _finish_arrival(candidate, returning, events)
		if result["error"] != OK:
			return result
	return {"error": OK, "events": events}


static func boundary_priority(state: GameState, unit: GameState.Army) -> int:
	var politics := 0
	for officer: int in unit.officers:
		politics = maxi(politics, state.persons[officer].effective_politics)
	return politics + (1000 if unit.order_type in [Gift.ORDER, Relief.ORDER, PrisonerNegotiation.ORDER, Surrender.ORDER] else 0)


static func pending_decisions(state: GameState) -> Array[GameState.Army]:
	var queue: Array[GameState.Army] = []
	for unit: GameState.Army in state.armies.values():
		if (unit.exploration_choice != GameState.ExplorationChoice.NONE or unit.exploration_discovery >= 0
				or Gift.awaiting_player(state, unit) or Relief.awaiting_player(state, unit)
				or PrisonerNegotiation.awaiting_player(state, unit) or Surrender.awaiting_player(state, unit)):
			queue.append(unit)
	queue.sort_custom(func(a: GameState.Army, b: GameState.Army) -> bool:
		var first := boundary_priority(state, a)
		var second := boundary_priority(state, b)
		return first > second if first != second else a.id < b.id)
	return queue


static func settle_daily_orders(state: GameState, terrain: RefCounted) -> Dictionary:
	var events: Array[Dictionary] = []
	var due: Array[GameState.Army] = []
	for unit: GameState.Army in state.armies.values():
		if unit.order_type in range(24, 33) and (unit.military_flags & 2) != 0 and unit.personnel_days == 0:
			due.append(unit)
	due.sort_custom(func(a: GameState.Army, b: GameState.Army) -> bool:
		var first := _daily_priority(state, a)
		var second := _daily_priority(state, b)
		return first > second if first != second else a.id < b.id)
	for unit: GameState.Army in due:
		if not state.armies.has(unit.id) or unit.order_type not in range(24, 33):
			continue
		if unit.order_type == 24:
			var report := Enlistment.arrive(state, unit, terrain)
			if report["error"] != OK:
				return report
			events.append_array(report["notices"])
			events.append(report["event"])
		else:
			var resolved := CovertMission.arrive(state, unit, terrain)
			if resolved["error"] != OK:
				return resolved
			events.append_array(resolved["events"])
		if state.campaign_outcome() != GameState.Outcome.IN_PROGRESS:
			break
	return {"error": OK, "events": events}


static func _daily_priority(state: GameState, unit: GameState.Army) -> int:
	var officer: GameState.Person = state.persons[unit.officers[0]]
	match unit.order_type:
		24: return officer.effective_politics
		28: return officer.effective_leadership
		30, 31: return officer.effective_strength
		_: return officer.effective_intelligence


static func settle_daily_arrivals(candidate: GameState) -> Dictionary:
	var events: Array[Dictionary] = []
	var ids := candidate.armies.keys()
	ids.sort()
	for id: int in ids:
		var party: GameState.Army = candidate.armies[id]
		if party.order_type not in [21, 22, 37] or (party.military_flags & 2) == 0 or party.personnel_days > 0:
			continue
		party.personnel_site = party.service_site()
		var result := _finish_arrival(candidate, party, events)
		if result["error"] != OK:
			return result
	return {"error": OK, "events": events}


static func favorable_advice(state: GameState, person: GameState.Person, site: int, confidence: int) -> bool:
	var people := _undiscovered_officers(state, site).size()
	var items := Treasures.hidden_at(state, site).size()
	if people == 0 and items == 0:
		return false
	var skill := _politics_value(person.effective_politics)
	var roll := Return.mission_roll(state, person.id, site if site < 50 else site - 50)
	var threshold := maxi(_discovery_threshold(skill, people, 15), _discovery_threshold(skill, items, 90))
	return (roll < threshold) == (roll < confidence)


static func _collect_undiscovered(state: GameState, sites: Dictionary[int, Array]) -> void:
	for person: GameState.Person in state.persons.values():
		if person.status == 6 and sites.has(person.location):
			sites[person.location].append(person.id)


static func _undiscovered_officers(state: GameState, site: int) -> Array[int]:
	var people: Array[int] = []
	var sites: Dictionary[int, Array] = {site: people}
	_collect_undiscovered(state, sites)
	return people


static func _discovery_threshold(skill: int, candidates: int, divisor: int) -> int:
	return int(sqrt(float(candidates * 100))) * skill / divisor


static func _finish_arrival(state: GameState, party: GameState.Army, events: Array[Dictionary]) -> Dictionary:
	if not _receive_party(state, party):
		return {"error": ERR_UNAVAILABLE, "reason": "The receiving garrison can no longer accept the returning officers", "unit": party.id}
	if party.gift_funds > 0 or party.gift_food > 0:
		Gift.receive_returning_gift(state, party)
	if party.gift_funds > 0 or party.gift_food > 0 or party.gift_treasure >= 0:
		var messages := Feedback.returned_gift(state, party)
		if not messages.is_empty():
			events.append({"type": "gift_returned", "force": party.owner, "square": state.building(party.personnel_site).cell, "messages": messages})
	if party.raid_treasure >= 0:
		var officer: GameState.Person = state.persons[party.officers[0]]
		var item: GameState.Treasure = state.treasures[party.raid_treasure]
		Treasures.give(state, item, officer.id)
		var force: GameState.Force = state.forces[state.forces[party.owner].parent_force]
		if force.id == state.player_force or (force.relation_flags & 1) != 0:
			events.append(Feedback.raid_treasure_returned(state.building(party.personnel_site), officer, item, force.id))
	return {"error": OK}


static func settle_discovery(state: GameState, terrain: RefCounted, unit: GameState.Army, approached: bool) -> Dictionary:
	var target: GameState.Person = state.persons[unit.exploration_discovery]
	var event := _introduce(state, unit, target, approached)
	event["envoy"] = unit.officers[0]
	event["site"] = unit.exploration_site
	event["force"] = unit.owner
	_return_to_garrison(state, terrain, unit)
	if unit.personnel_days == 0 and not _receive_party(state, unit):
		return {"error": ERR_UNAVAILABLE, "reason": "The exploration party lost its receiving garrison", "unit": unit.id}
	event["error"] = OK
	return event


static func settle_site_choice(state: GameState, terrain: RefCounted, unit: GameState.Army, decision: Variant, opening_funds: int) -> Dictionary:
	var result: Dictionary
	match unit.exploration_choice:
		GameState.ExplorationChoice.SHANYANG_GONG: result = Shanyang.resolve(state, unit, decision)
		GameState.ExplorationChoice.VOLUNTEERS: result = Community.resolve_volunteers(state, unit, bool(decision))
		GameState.ExplorationChoice.DISASTER_RELIEF: result = Community.resolve_disaster(state, unit, int(decision))
		GameState.ExplorationChoice.BRIBE, GameState.ExplorationChoice.TRAVEL_PERMIT, GameState.ExplorationChoice.FESTIVAL:
			result = Community.resolve_visitors(state, unit, int(decision))
		GameState.ExplorationChoice.TRAINING_GROUND: result = Community.resolve_training(state, unit, bool(decision))
		GameState.ExplorationChoice.MONUMENT, GameState.ExplorationChoice.TREASURE_RITE:
			result = Landmarks.resolve(state, unit, bool(decision))
		GameState.ExplorationChoice.MERCHANT_INVESTMENT: result = Merchant.resolve(state, unit, decision, opening_funds)
		GameState.ExplorationChoice.TIGER, GameState.ExplorationChoice.SACRED_BEAST:
			result = Wildlife.resolve(state, unit, bool(decision))
		GameState.ExplorationChoice.THUGS, GameState.ExplorationChoice.IMPOSTORS:
			result = RuralConflict.resolve(state, unit, int(decision))
		GameState.ExplorationChoice.SUPPRESS_BANDITS, GameState.ExplorationChoice.RESCUE_TRAVELLER, GameState.ExplorationChoice.ARBITRATE_BANDITS:
			result = Bandits.resolve(state, unit, int(decision))
		GameState.ExplorationChoice.LONGEVITY: result = SpecialistVisits.resolve_longevity(state, unit, bool(decision))
		GameState.ExplorationChoice.CAI_YAN: result = CaiYan.resolve(state, unit, bool(decision))
		GameState.ExplorationChoice.MYSTIC_BOOK_OFFER, GameState.ExplorationChoice.MYSTIC_BOOK_RETURN:
			result = MysticBook.resolve(state, unit, bool(decision))
		GameState.ExplorationChoice.SCHOLAR_INSULT, GameState.ExplorationChoice.SCHOLAR_DEMAND, GameState.ExplorationChoice.SCHOLAR_AUDIENCE:
			result = Scholars.resolve(state, unit, bool(decision))
		_: result = {"error": OK, "event": BronzeBirdTerrace.resolve(state, unit, bool(decision))}
	if result["error"] != OK:
		return result
	_return_to_garrison(state, terrain, unit)
	if unit.personnel_days == 0 and not _receive_party(state, unit):
		return {"error": ERR_UNAVAILABLE, "reason": "The officer's receiving garrison is unavailable", "unit": unit.id}
	return result


static func _introduce(state: GameState, unit: GameState.Army, target: GameState.Person, approached: bool) -> Dictionary:
	var force: GameState.Force = state.forces[unit.owner]
	var officer: GameState.Person = state.persons[unit.officers[0]]
	var ruler: GameState.Person = state.persons[force.ruler]
	var distance := Patrol.compatibility_distance(target.compatibility, ruler.compatibility)
	var recruited := approached and state.rng.randi_range(0, 99) < _recruitment_chance(force, officer, target, distance)
	target.service_year_offset = maxi(state.year - 130, 0)
	target.timer_days = 0
	target.home_site = -1
	if recruited:
		target.status = 3
		target.location = unit.id
		target.force_affinity[force.id] = 75 + (50 - distance) / 2
		unit.officers.append(target.id)
	else:
		target.status = 5
		target.acted = true
		target.formation_position = 9
		target.prisoner_force = -1
		if approached:
			target.force_affinity[force.id] = 49
	return {"person": target.id, "recruited": recruited, "approached": approached,
		"improved_politics": state.practice_ability(officer, "politics")}


static func _return_to_garrison(state: GameState, terrain: RefCounted, unit: GameState.Army) -> void:
	var site := unit.exploration_site
	for id: int in unit.officers:
		state.persons[id].timer_days = 0
		state.persons[id].formation_position = 9
	unit.order_type = 37
	unit.exploration_site = -1
	unit.exploration_discovery = -1
	unit.exploration_choice = GameState.ExplorationChoice.NONE
	if site == unit.personnel_site:
		unit.personnel_days = 0
	else:
		unit.position = destination_point(state, terrain, site)
		unit.personnel_days = Return.travel_days(state, terrain, unit.position, unit.personnel_site)


static func _receive_party(state: GameState, unit: GameState.Army) -> bool:
	var city := state.building(unit.personnel_site)
	if city == null or city.owner != unit.owner or city.military_status == 0:
		return false
	if unit.order_type == 37 and unit.soldiers > 0:
		var total: int = city.soldiers + unit.soldiers
		city.morale = (city.soldiers * city.morale + unit.soldiers * unit.morale) / total
		city.soldiers = mini(GameState.garrison_capacity(city), total)
	for id: int in unit.officers:
		var person: GameState.Person = state.persons[id]
		person.location = unit.personnel_site
		if unit.order_type in [21, 22]:
			person.formation_position = 9
			person.timer_days = 0
		if person.status in [0, 1] and Commander.make_commander(state, city, person.id):
			continue
		if person.status == 1:
			person.status = 3
		city.officers.append(person.id)
	Commander.select(state, city)
	state.armies.erase(unit.id)
	return true


static func _site(state: GameState, site_id: int) -> RefCounted:
	return state.cities.get(site_id) if site_id < 50 else state.facilities.get(site_id - 50)


static func can_search_site(state: GameState, force_id: int, site_id: int) -> bool:
	var building := CampaignLoader.exploration_site(state, site_id)
	if building == null:
		return false
	var root: int = state.forces[force_id].parent_force
	var owner: GameState.Force = state.forces.get(building.owner)
	if owner != null:
		return owner.parent_force == root
	if site_id < 50:
		return true
	var parent: GameState.City = state.cities[building.city]
	var parent_force: GameState.Force = state.forces.get(parent.owner)
	return parent_force == null or parent_force.parent_force == root


static func destination_point(state: GameState, terrain: RefCounted, location: int) -> Vector2i:
	if state.building(location) != null:
		return terrain.building_rect(state, location).get_center()
	var point: Array = CampaignLoader.region_reference(state.scenario_id)["buildings"][location]["center"]
	return Vector2i(int(point[0]), int(point[1]))


static func _recruitment_chance(force: GameState.Force, person: GameState.Person, target: GameState.Person, distance: int) -> int:
	var affinity: int = target.force_affinity[force.id]
	if affinity <= 49:
		return 0
	var legacy := maxi(100 - person.politics, 0) if person.character_key == 0x24 else 0
	return force.reputation / 50 + (50 - distance) / 5 - target.honor - 70 + legacy + person.effective_politics - 37 + affinity


static func _politics_value(value: int) -> int:
	var upper := maxi(3 * maxi(value - 90, 0) + 2 * mini(value, 90) - 160, 0)
	return upper + maxi(mini(value, 80) - 60, 0) + maxi(mini(value, 60) / 2, 1)
