extends RefCounted
## Occupation of a defeated or unoccupied garrison by an arriving army.

const Arrival = preload("res://core/sim/army_arrival.gd")
const Engagement = preload("res://core/sim/engagement.gd")
const Feedback = preload("res://core/rules/battle_feedback.gd")
const Spoils = preload("res://core/sim/battle_spoils.gd")
const Defeat = preload("res://core/sim/army_defeat.gd")
const Definitions = preload("res://core/data/army_definitions.gd")
const Return = preload("res://core/commands/personnel_return.gd")
const Order = preload("res://core/commands/army_order.gd")
const BuildingTypes = preload("res://core/sim/path_costs.gd")
const ForceCollapse = preload("res://core/sim/force_collapse.gd")
const ImperialCourt = preload("res://core/sim/imperial_court.gd")
const FreeOfficers = preload("res://core/sim/free_officers.gd")
const Treasures = preload("res://core/rules/treasures.gd")
const ActingRuler = preload("res://core/sim/acting_ruler.gd")
const Transport = preload("res://core/commands/troop_transport.gd")
const Corps = preload("res://core/commands/corps_assignment.gd")
const OfficerTraining = preload("res://core/sim/officer_training.gd")
const SiegeClaims = preload("res://core/sim/siege_claims.gd")
const Threat = preload("res://core/sim/army_threat.gd")


static func occupy(state: GameState, terrain: RefCounted, army: GameState.Army, location: int) -> Dictionary:
	var garrison := state.building(location)
	if garrison == null or not BuildingTypes.is_garrison_type(garrison.building_type):
		return {"error": ERR_UNAVAILABLE, "reason": "Occupation requires a stationable garrison"}
	var unoccupied := BuildingTypes.is_unoccupied_garrison(garrison)
	if army.soldiers <= 0 or (not unoccupied and not state.forces.has(garrison.owner)):
		return {"error": ERR_UNAVAILABLE, "reason": "Occupation requires a surviving army and a valid garrison"}
	var source := CampaignLoader.region_reference(state.scenario_id)
	var defender: GameState.Force = null if unoccupied else state.forces[state.forces[garrison.owner].parent_force]
	var claim := SiegeClaims.receive(state, terrain, location, army)
	var recipient: int = claim["district"]
	var claimants: Array[int] = claim["armies"]
	var lead: GameState.Army = army if army.id in claimants else state.armies[claimants[0]]
	var attacker: GameState.Force = state.forces[state.forces[recipient].parent_force]
	var relinquish := (attacker.relation_flags & 4) != 0
	var occupiers: Array[int] = []
	if not relinquish:
		occupiers.assign(claimants)
	var city_refuge := -1 if unoccupied else refuge(state, terrain, source, location, defender.id, true)
	var last_city := not unoccupied and garrison is GameState.City and city_refuge == -1
	if last_city:
		var collapse := ForceCollapse.check_last_city(state, defender, location, source)
		if collapse["error"] != OK:
			return collapse
	elif not unoccupied and city_refuge == -1:
		return {"error": ERR_UNAVAILABLE, "reason": "Occupation requires the defender's city or force collapse"}
	var imperial_site := state.building(ImperialCourt.site_id(state))
	var former_imperial_owner: int = imperial_site.owner if imperial_site != null else -1
	if state.forces.has(former_imperial_owner):
		former_imperial_owner = state.forces[former_imperial_owner].parent_force
	SiegeClaims.reset_for(state, location)
	var retargeted := _end_siege_orders(state, terrain, recipient, occupiers, location,
		defender.id if last_city else -1, relinquish)
	if retargeted["error"] != OK:
		return retargeted
	var event := Feedback.garrison_captured(state, lead, garrison)
	event["former_ruler"] = defender.ruler if defender != null else -1
	if defender != null and (defender.relation_flags & 4) != 0 and location in range(45, 50) \
			and (attacker.id == state.player_force or (attacker.relation_flags & 1) != 0):
		event["tribal_unlock"] = 4 << (location - 45)
	var aftermath: Array[Dictionary] = []
	if relinquish:
		var recovery_id := claimants[0] if claimants.size() == 1 else claimants[state.rng.randi_range(0, claimants.size() - 1)]
		var recovery: GameState.Army = state.armies[recovery_id]
		recovery.secondary_soldiers = mini(50000, recovery.secondary_soldiers + garrison.soldiers + garrison.secondary_soldiers)
	if not garrison.officers.is_empty():
		var resolved := _displace_officers(state, terrain, source, army, garrison, location, defender, city_refuge)
		if resolved["error"] != OK:
			return resolved
		var messages: Array = event["messages"]
		var disposition := Feedback.defenders_displaced(state, army, defender, resolved["captured"], resolved["escaped"])
		var offset := mini(2, messages.size())
		for index in disposition.size():
			messages.insert(offset + index, disposition[index])
		aftermath.append_array(resolved["notices"])
		if not resolved["captured"].is_empty():
			OfficerTraining.recommend_after_prisoner_capture(state, army)
	if garrison is GameState.City:
		OfficerTraining.recommend_after_city_capture(state, army)
	event["building"] = location
	if not unoccupied:
		Spoils.transfer(state, garrison, recipient)
	var withdrawn := Corps.withdraw_before_city_loss(state, location)
	if not withdrawn.is_empty():
		withdrawn.erase(location)
		event["dependent_buildings"] = withdrawn
	var new_owner := -1 if relinquish else recipient
	if garrison is GameState.City:
		if not relinquish:
			var old_order: int = garrison.order
			var reputation_change := attacker.reputation - (300 if unoccupied else defender.reputation)
			var acceptance := 150 + attacker.reputation + state.rng.randi_range(0, 49)
			garrison.order = clampi(mini(mini(old_order + reputation_change, acceptance), old_order + 300), 0, garrison.max_order)
			if event["force"] == state.player_force or (attacker.relation_flags & 1) != 0 or (defender != null and (defender.relation_flags & 1) != 0):
				if (garrison.order >= old_order and reputation_change >= 100) or (garrison.order <= old_order and reputation_change <= -100):
					event["messages"].append(Feedback.reception(state, garrison, attacker, reputation_change > 0))
		for site: GameState.Facility in state.facilities.values():
			if site.city == location and source["buildings"][site.id + 50]["inherits_owner"]:
				site.owner = new_owner
				if not event.has("dependent_buildings"):
					event["dependent_buildings"] = []
				if site.id + 50 not in event["dependent_buildings"]:
					event["dependent_buildings"].append(site.id + 50)
	garrison.owner = new_owner
	var changed: Array = event.get("dependent_buildings", []).duplicate()
	changed.append(location)
	var redirected := redirect_displaced_units(state, terrain, changed, defender.id if last_city else -1, occupiers)
	if redirected["error"] != OK:
		return redirected
	var liberation := _liberate_prisoners(state, terrain, source, location, attacker)
	if liberation["error"] != OK:
		return liberation
	ImperialCourt.record_transfer(state, former_imperial_owner)
	garrison.military_status = 1
	garrison.status_days = 0
	garrison.combat_target = -1
	garrison.military_flags &= ~0x40000c
	garrison.durability = maxi(garrison.durability, garrison.max_durability / 4)
	if relinquish:
		garrison.soldiers = 0
		garrison.secondary_soldiers = 0
		garrison.morale = 0
	for id: int in occupiers:
		var arriving: GameState.Army = state.armies[id]
		arriving.morale = mini(100, arriving.morale + 10)
		Arrival.station(state, garrison, location, arriving)
	preload("res://core/sim/campaign_journal.gd").occupation(state, attacker, defender, garrison)
	if last_city:
		var collapse := ForceCollapse.collapse(state, terrain, defender, garrison.cell, source, attacker)
		if collapse["error"] != OK:
			return collapse
		aftermath.append_array(collapse["events"])
	var removal_index := aftermath.size()
	if not aftermath.is_empty() and aftermath.back()["type"] == "campaign_victory":
		removal_index -= 1
	for id: int in occupiers:
		aftermath.insert(removal_index, {"type": "actor_removal", "army": id})
		removal_index += 1
	return {"error": OK, "event": event, "aftermath": aftermath}


static func redirect_displaced_units(state: GameState, terrain: RefCounted, changed: Array,
		collapsing_force: int, occupiers: Array[int] = []) -> Dictionary:
	var field := redirect_field_returns(state, terrain, changed, collapsing_force, occupiers)
	if field["error"] != OK:
		return field
	return redirect_personnel(state, terrain, changed, collapsing_force)


## A restored game has no change list. Check every active field order in that case.
static func redirect_field_returns(state: GameState, terrain: RefCounted = null, changed: Array = [],
		collapsing_force := -1, occupiers: Array[int] = []) -> Dictionary:
	for army: GameState.Army in state.armies.values():
		if army.id in occupiers or army.owner == collapsing_force or (army.military_flags & 3) != 0 or army.military_status == 0:
			continue
		var returning := army.order_type == 52 or army.military_status in [4, 7]
		var lost_home: bool = (changed.is_empty() or army.source_city in changed) and state.building(army.source_city).owner != army.owner
		var lost_destination := army.order_type == 39 and army.target_building >= 0 and (changed.is_empty() or army.target_building in changed) \
			and not Order.can_advance_to(state, army.owner, state.building(army.target_building))
		if lost_home:
			var fallback := Return.receiving_site(state, army)
			if state.building(fallback) == null:
				return {"error": ERR_UNAVAILABLE, "reason": "Displaced field army needs a represented receiving garrison", "army": army.id}
			army.source_city = fallback
		if (returning and lost_home) or lost_destination:
			if terrain == null:
				terrain = CampaignTerrain.for_campaign(state.campaign_id)
			var redirected := Order.assign_return(state, army.id, terrain)
			if redirected != OK:
				return {"error": redirected, "army": army.id}
			army.movement_delay = 0
	return {"error": OK}


static func redirect_personnel(state: GameState, terrain: RefCounted, changed: Array, collapsing_force: int) -> Dictionary:
	for party: GameState.Army in state.armies.values():
		if (party.military_flags & 2) == 0 or party.owner == collapsing_force:
			continue
		var old_home := party.service_site()
		var lost_home: bool = old_home in changed and state.building(old_home).owner != party.owner
		var transferring: bool = party.order_type in [21, 22]
		var lost_search := false
		if party.order_type == 23:
			var destination := CampaignLoader.exploration_site(state, party.exploration_site)
			if destination != null:
				var region: int = destination.city if state.building(party.exploration_site) == null else party.exploration_site
				var owner: GameState.Force = state.forces.get(destination.owner)
				lost_search = region in changed and owner != null and owner.parent_force != state.forces[party.owner].parent_force
		if not lost_home and not lost_search:
			if transferring and party.personnel_site in changed and state.building(party.personnel_site).owner != party.owner:
				var station := state.building(old_home)
				party.personnel_site = old_home
				party.source_city = station.id if station is GameState.City else station.city
			continue
		var redirecting := party.order_type == 37 or transferring or lost_search
		if redirecting:
			var old_target := party.exploration_site if lost_search else old_home
			if state.building(old_target) != null:
				party.position = terrain.building_rect(state, old_target).get_center()
			else:
				var point: Array = CampaignLoader.region_reference(state.scenario_id)["buildings"][old_target]["center"]
				party.position = Vector2i(int(point[0]), int(point[1]))
		var refuge := Return.receiving_site(state, party) if lost_home else old_home
		var home := state.building(refuge)
		if home == null:
			return {"error": ERR_UNAVAILABLE, "reason": "A displaced officer party needs a receiving garrison", "army": party.id}
		party.personnel_site = refuge
		party.source_city = home.id if home is GameState.City else home.city
		party.target_building = party.source_city
		if redirecting:
			party.order_type = 37
			party.study_tactic = -1
			var distance := Return.travel_days(state, terrain, party.position, refuge)
			party.personnel_days = Return.interrupted_days(distance, party.personnel_days, lost_search)
			for person_id: int in party.officers:
				state.persons[person_id].formation_position = 9
				state.persons[person_id].timer_days = 0
			if lost_search:
				party.exploration_site = -1
				party.exploration_discovery = -1
				party.exploration_choice = GameState.ExplorationChoice.NONE
				party.exploration_roll = -1
	return {"error": OK}


static func _liberate_prisoners(state: GameState, terrain: RefCounted, source: Dictionary, location: int, attacker: GameState.Force) -> Dictionary:
	var garrison := state.building(location)
	var returning := {}
	for person: GameState.Person in state.persons.values():
		if person.status != 4 or person.location != location:
			continue
		var allegiance := person.prisoner_force
		var home_force: GameState.Force = state.forces.get(allegiance)
		if home_force != null and home_force.parent_force == attacker.id:
			var ruler := person.id in [home_force.ruler, home_force.captive_ruler]
			if not ruler or (home_force.id == garrison.owner and garrison.durability > 0):
				ActingRuler.release_status(state, person)
				garrison.officers.append(person.id)
				continue
		var destination := refuge(state, terrain, source, location, allegiance, false) if allegiance >= 0 else -1
		if destination < 0:
			var released := FreeOfficers.release(state, person, location)
			if released != OK:
				return {"error": released, "person": person.id}
			continue
		if state.building(destination) == null:
			return {"error": ERR_UNAVAILABLE, "reason": "A liberated prisoner must return outside the campaign region", "person": person.id, "site": destination}
		if not returning.has(destination):
			var party: Array[int] = []
			returning[destination] = party
		returning[destination].append(person.id)
		ActingRuler.release_status(state, person)
	for destination: int in returning:
		var returned := Return.to_site(state, terrain, destination, garrison.cell, returning[destination])
		if returned["error"] != OK:
			return returned
	return {"error": OK}


static func _end_siege_orders(state: GameState, terrain: RefCounted, recipient: int, occupiers: Array[int],
		location: int, collapsing_force: int, relinquish: bool) -> Dictionary:
	for army: GameState.Army in state.armies.values():
		if army.id in occupiers or army.owner == collapsing_force:
			continue
		if (army.military_flags & 2) != 0:
			continue
		if army.order_type not in [38, 39, Transport.ORDER, 52] and army.target_building == location:
			return {"error": ERR_UNAVAILABLE, "reason": "Occupation changes the destination of a field army", "army": army.id, "order": army.order_type}
		var explicit_target := army.order_type == 38 and army.target_building == location
		if not explicit_target and army.combat_target != location:
			continue
		var hostility := Threat.enemy(state, army.owner, recipient)
		if hostility["error"] != OK:
			return hostility
		var may_continue: bool = army.owner != recipient if relinquish else hostility["value"]
		if may_continue:
			continue
		if explicit_target:
			var result := Order.assign_return(state, army.id, terrain)
			if result != OK:
				return {"error": result}
			army.military_flags |= 0x40000
			army.movement_delay = 0
		elif army.combat_target == location:
			Order.clear_lost_contact(army)
	for id: int in occupiers:
		var engagement := Engagement.prepare_clear(state, terrain, id)
		if engagement["error"] != OK:
			return engagement
		Engagement.apply(state, engagement)
		var cleared := Order.clear_departing_target(state, terrain, id)
		if cleared != OK:
			return {"error": cleared}
	return {"error": OK}


static func _displace_officers(state: GameState, terrain: RefCounted, source: Dictionary, army: GameState.Army, garrison: RefCounted, location: int, defender: GameState.Force, city_refuge: int) -> Dictionary:
	var escaped: Array[int] = []
	var captured: Array[int] = []
	var tribal := (defender.relation_flags & 4) != 0
	if tribal and garrison is GameState.City:
		for id: int in garrison.officers:
			ForceCollapse.remove_tribal_officer(state, state.persons[id], location)
		garrison.officers.clear()
		garrison.commander = -1
		return {"error": OK, "captured": captured, "escaped": escaped, "notices": []}
	var attacker: GameState.Force = state.forces[state.forces[army.owner].parent_force]
	var definitions := Definitions.new(state.scenario_id)
	var participants := Defeat.capture_participants(state, terrain, army.owner, terrain.building_rect(state, location))
	var limit: int = (garrison.officers.size() * state.companion_battle["garrison_capture_coefficient"] + 9) / 10
	var controlled := attacker.id == state.player_force or (attacker.relation_flags & 1) != 0
	var roll_on_collapse: bool = state.companion_battle["last_city_capture_roll"] and controlled
	var automatic_capture := city_refuge == -1 and not roll_on_collapse
	var genuine_ruler := false
	for id: int in garrison.officers:
		var officer: GameState.Person = state.persons[id]
		var capture := false
		if attacker.ai_orders_enabled and defender.ai_orders_enabled:
			if automatic_capture:
				capture = true
			elif captured.size() < limit:
				var chance := Defeat.capture_chance(officer, participants, army.formation, Treasures.has_mount(state, id))
				capture = chance > 0 and state.rng.randi_range(0, 99) < chance
		if capture:
			if id == defender.ruler:
				genuine_ruler = officer.status == 0
			Defeat.take_prisoner(officer, definitions, garrison.owner, army.id)
			captured.append(id)
		else:
			escaped.append(id)
	if not escaped.is_empty() and city_refuge == -1:
		for id in escaped:
			var freed := FreeOfficers.release(state, state.persons[id], location)
			if freed != OK:
				return {"error": freed, "reason": "The fallen court's escaped officers need a home district", "officer": id}
	elif not escaped.is_empty():
		var destination := refuge(state, terrain, source, location, garrison.owner, false)
		if destination == -1:
			destination = city_refuge
		if state.building(destination) == null:
			return {"error": ERR_UNAVAILABLE, "reason": "The defenders' refuge needs a receiving garrison", "building": destination}
		var returned := Return.to_site(state, terrain, destination, garrison.cell, escaped)
		if returned["error"] != OK:
			return returned
	garrison.officers.clear()
	garrison.commander = -1
	var notices: Array[Dictionary] = []
	if city_refuge >= 0 and defender.ruler in captured:
		var appointed := ActingRuler.appoint(state, defender, defender.ruler, genuine_ruler, garrison.cell)
		if appointed["error"] != OK:
			return appointed
		notices.assign(appointed["events"])
	return {"error": OK, "captured": captured, "escaped": escaped, "notices": notices}


static func refuge(state: GameState, terrain: RefCounted, source: Dictionary, location: int, owner: int, cities_only: bool) -> int:
	var best := -1
	var distance := 0x7fffffff
	var origin: Vector2i = terrain.building_rect(state, location).get_center()
	for id in (50 if cities_only else 250):
		if id == location:
			continue
		var site := state.building(id)
		var row: Dictionary = source["buildings"][id]
		if site == null:
			if not row["can_station_officers"]:
				continue
		elif site.military_status == 0 or site.under_construction or (site.building_type in range(17) and BuildingTypes.BUILDING_CLASSES[site.building_type] in [7, 8, 9, 10]):
			continue
		var site_owner: int = int(row["owner"]) if site == null else site.owner
		if site_owner < 0:
			continue
		if cities_only:
			var force: GameState.Force = state.forces.get(site_owner)
			site_owner = force.parent_force if force != null else int(source["forces"][site_owner]["parent"])
		if site_owner != owner:
			continue
		var center: Vector2i = terrain.building_rect(state, id).get_center() if site != null else Vector2i(int(row["center"][0]), int(row["center"][1]))
		var candidate := roundi(origin.distance_to(center))
		if candidate < distance:
			best = id
			distance = candidate
	return best
