extends RefCounted
## Resolve the loss of an independent land army on a private day candidate.

const Definitions = preload("res://core/data/army_definitions.gd")
const Engagement = preload("res://core/sim/engagement.gd")
const Geometry = preload("res://core/sim/army_geometry.gd")
const Order = preload("res://core/commands/army_order.gd")
const SiegeClaims = preload("res://core/sim/siege_claims.gd")
const Return = preload("res://core/commands/personnel_return.gd")
const BuildingTypes = preload("res://core/sim/path_costs.gd")
const Spoils = preload("res://core/sim/battle_spoils.gd")
const Treasures = preload("res://core/rules/treasures.gd")
const ActingRuler = preload("res://core/sim/acting_ruler.gd")
const FreeOfficers = preload("res://core/sim/free_officers.gd")
const Construction = preload("res://core/commands/construction.gd")
const Feedback = preload("res://core/rules/battle_feedback.gd")
const BattleOfficers = preload("res://core/rules/battle_officers.gd")
const OfficerTraining = preload("res://core/sim/officer_training.gd")


static func resolve(state: GameState, terrain: RefCounted, loser: GameState.Army, victor: RefCounted, footprint: Rect2i,
		critical_defeat := false) -> Dictionary:
	var receiving_site := Return.receiving_site(state, loser)
	var source := state.building(receiving_site)
	if source == null:
		return {"error": ERR_UNAVAILABLE, "reason": "The defeated army has no represented receiving garrison"}
	var definitions := Definitions.new(state.scenario_id)
	var victor_id: int = 50 + victor.id if victor is GameState.Facility else victor.id
	var participants := capture_participants(state, terrain, victor.owner, footprint)
	var escaping: Array[int] = []
	var captured: Array[int] = []
	var realm: GameState.Force = state.forces[state.forces[loser.owner].parent_force]
	var report := Feedback.army_defeat(state, loser, victor)
	var speech := Feedback.defeated_army_speech(state, loser) if state.head_mode != 9 else {}
	var notices: Array[Dictionary] = []
	var deaths: Array[int] = []
	var winner: GameState.Force = state.forces[state.forces[victor.owner].parent_force]
	var roll_deaths := state.battle_deaths_enabled and critical_defeat and (realm.id == state.player_force or winner.id == state.player_force)
	if roll_deaths:
		# Finish every fatality before drawing any capture rolls.
		for person_id: int in loser.officers:
			var officer: GameState.Person = state.persons[person_id]
			var chance := battle_death_chance(officer, loser)
			if chance > 0 and BattleOfficers.can_die(state, loser, officer) and state.rng.randi_range(0, 99) < chance:
				deaths.append(person_id)
				notices.append_array(Feedback.battle_death(officer, realm.id, loser.position / 5))
		for person_id: int in deaths:
			BattleOfficers.record_death(state, loser, state.persons[person_id])
	var ruler_was_captured := false
	var original_ruler := false
	for person_id: int in loser.officers:
		var officer: GameState.Person = state.persons[person_id]
		var odds := capture_chance(officer, participants, victor.formation, Treasures.has_mount(state, officer.id))
		if odds > 0 and state.rng.randi_range(0, 99) < odds:
			if realm.ruler == officer.id:
				ruler_was_captured = true
				original_ruler = officer.status == 0
			captured.append(officer.id)
		else:
			escaping.append(officer.id)
	if not escaping.is_empty():
		var party := Return.to_site(state, terrain, receiving_site, loser.position / 5, escaping)
		if party["error"] != OK:
			return party
	for person_id: int in captured:
		take_prisoner(state.persons[person_id], definitions, loser.owner, victor_id)
	if not captured.is_empty():
		OfficerTraining.recommend_after_prisoner_capture(state, victor)
	if ruler_was_captured:
		var appointed := ActingRuler.appoint(state, realm, realm.ruler, original_ruler, loser.position / 5)
		if appointed["error"] != OK:
			return appointed
		notices.append_array(appointed["events"])
	var liberated := release_prisoners(state, terrain, loser.id, loser.position)
	if liberated != OK:
		return {"error": liberated, "reason": "A liberated prisoner needs a receiving garrison"}
	var site := Construction.abandon_site(state, terrain, loser)
	if site != null:
		var owner: GameState.Force = state.forces[loser.owner]
		if loser.owner == state.player_force or (owner.relation_flags & 1) != 0:
			notices.append(Feedback.construction_abandoned(state, owner.parent_force, site))
		notices.append({"type": "construction_site_removed", "army": loser.id, "building": 50 + site.id})
	Spoils.transfer(state, loser, victor.owner)
	var displaced := (loser.soldiers + loser.secondary_soldiers) / 2
	source.secondary_soldiers = mini(GameState.garrison_capacity(source), source.secondary_soldiers + displaced)
	victor.secondary_soldiers = mini(50000, victor.secondary_soldiers + displaced)
	victor.morale = mini(100, victor.morale + 10)
	var error := _detach(state, terrain, loser)
	if error != OK:
		return {"error": error, "army": loser.id}
	return {"error": OK, "army": loser.id, "victor": victor_id, "captured": captured, "escaped": escaping,
		"deaths": deaths, "notices": notices, "report": report, "speech": speech}


static func battle_death_chance(officer: GameState.Person, army: GameState.Army) -> int:
	var row := BattleOfficers.combat_row(officer, army)
	return clampi(80 - officer.effective_strength - (row * 15 if row < 3 else 0), 0, 30)


static func dispersal_destination(state: GameState, terrain: RefCounted, army: GameState.Army, square: int) -> Dictionary:
	if state.building(Return.receiving_site(state, army)) == null:
		return {"error": ERR_UNAVAILABLE, "reason": "Dispersal needs a represented receiving garrison"}
	var location: int = terrain.region_location(square)
	var districts: Array = CampaignLoader.region_reference(state.scenario_id)["buildings"]
	var district_id := state.district_city(location, districts[location]["parent_city"]) if location >= 0 else -1
	var city: GameState.City = state.cities.get(district_id)
	if city == null:
		return {"error": ERR_UNAVAILABLE, "reason": "Dispersal needs the army's regional city"}
	if not army.officers.is_empty() and state.armies.size() >= 850:
		return {"error": ERR_UNAVAILABLE, "reason": "Dispersal needs an available return party"}
	return {"error": OK, "region": city}


static func disperse(state: GameState, terrain: RefCounted, army: GameState.Army, region: GameState.City) -> Error:
	var receiving_site := Return.receiving_site(state, army)
	if not army.officers.is_empty():
		var officers: Array[int] = []
		officers.assign(army.officers)
		var party := Return.to_site(state, terrain, receiving_site, army.position / 5, officers)
		if party["error"] != OK:
			return party["error"]
	var survivors := (army.soldiers + army.secondary_soldiers) / 2
	var home := state.building(receiving_site)
	home.secondary_soldiers = mini(GameState.garrison_capacity(home), home.secondary_soldiers + survivors)
	region.military_population = mini(500000, region.military_population + survivors)
	var liberated := release_prisoners(state, terrain, army.id, army.position)
	if liberated != OK:
		return liberated
	Construction.abandon_site(state, terrain, army)
	return _detach(state, terrain, army)


static func release_prisoners(state: GameState, terrain: RefCounted, holding_site: int, position: Vector2i) -> Error:
	var origin := position / 5
	var groups := {}
	for prisoner: GameState.Person in state.persons.values():
		if prisoner.status != 4 or prisoner.location != holding_site:
			continue
		var old_force: GameState.Force = state.forces.get(prisoner.prisoner_force)
		var receiving := Return.closest_owned_site(state, position, old_force.id) if old_force != null else -1
		if receiving != -1 and state.building(receiving) == null:
			return ERR_UNAVAILABLE
		if receiving == -1:
			var location: int = terrain.region_location(origin.y * terrain.width + origin.x)
			var freed := FreeOfficers.release(state, prisoner, location)
			if freed != OK:
				return freed
			continue
		if not groups.has(receiving):
			var people: Array[int] = []
			groups[receiving] = people
		groups[receiving].append(prisoner.id)
		ActingRuler.release_status(state, prisoner)
	for destination: int in groups:
		var returned := Return.to_site(state, terrain, destination, origin, groups[destination])
		if returned["error"] != OK:
			return returned["error"]
	return OK


static func _detach(state: GameState, terrain: RefCounted, loser: GameState.Army) -> Error:
	var engagement := Engagement.prepare_clear(state, terrain, loser.id)
	if engagement["error"] != OK:
		return engagement["error"]
	Engagement.apply(state, engagement)
	var cleared := Order.clear_departing_target(state, terrain, loser.id)
	if cleared != OK:
		return cleared
	SiegeClaims.transfer(state, loser)
	state.armies.erase(loser.id)
	return OK


static func capture_chance(officer: GameState.Person, participants: int, formation: int, escape_mount: bool) -> int:
	if escape_mount:
		return 0
	var agility := BattleOfficers.strength_score(officer.effective_strength)
	var chance := maxi(0, 120 - agility) / 3 * participants
	if formation == 1:
		chance *= 2
	if officer.formation_position in range(3):
		return (chance * 3 + 1) / 2
	if officer.formation_position in range(6, 9):
		return chance / 2
	return chance


static func take_prisoner(officer: GameState.Person, definitions: RefCounted, allegiance: int, holding_site: int) -> void:
	definitions.remove_rank(officer)
	officer.prisoner_force = allegiance
	officer.status = 4
	officer.location = holding_site
	officer.formation_position = 9
	officer.acted = false
	officer.timer_days = 0


static func capture_participants(state: GameState, terrain: RefCounted, owner: int, footprint: Rect2i) -> int:
	var root: int = state.forces[owner].parent_force
	var count := 0
	for army: GameState.Army in state.armies.values():
		if (army.military_flags & 9) == 8 and state.forces[army.owner].parent_force == root:
			if Geometry.subcell_rect(army, terrain).grow(5).intersects(footprint):
				count += 1
	for group: Dictionary in [state.cities, state.facilities]:
		for building: RefCounted in group.values():
			if building.military_status == 0 or (building.military_flags & 1) == 0 or not state.forces.has(building.owner):
				continue
			var category: int = BuildingTypes.BUILDING_CLASSES[building.building_type]
			if category >= 7 or state.forces[building.owner].parent_force != root:
				continue
			var id: int = building.id if building is GameState.City else 50 + building.id
			if terrain.building_rect(state, id).grow(5).intersects(footprint):
				count += 1
	return count
