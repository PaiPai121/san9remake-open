extends RefCounted
## Retire the court after its final city and household are captured.

const Feedback = preload("res://core/rules/battle_feedback.gd")
const Officers = preload("res://core/sim/free_officers.gd")
const Engagement = preload("res://core/sim/engagement.gd")
const ArmyOrder = preload("res://core/commands/army_order.gd")
const Defeat = preload("res://core/sim/army_defeat.gd")
const Construction = preload("res://core/commands/construction.gd")
const ReliefAgreement = preload("res://core/rules/relief_agreement.gd")
const Coalition = preload("res://core/sim/coalition_lifecycle.gd")
const Covert = preload("res://core/commands/covert_mission.gd")
const ArmyDefinitions = preload("res://core/data/army_definitions.gd")
const Treasures = preload("res://core/rules/treasures.gd")


static func check_last_city(state: GameState, force: GameState.Force, city_id: int, source: Dictionary) -> Dictionary:
	var losing_district: int = state.cities[city_id].owner if city_id >= 0 else -1
	for other: GameState.Force in state.forces.values():
		if (other.relation_link == force.id and other.relief_periods == 0) or (other.id != force.id and other.id != losing_district and other.parent_force == force.id):
			return {"error": ERR_UNAVAILABLE, "reason": "The collapsing court has a dependent force"}
	if force.relation_link >= 0 and force.relief_periods == 0:
		return {"error": ERR_UNAVAILABLE, "reason": "The collapsing court has an active diplomatic agreement"}
	for id in source["buildings"].size():
		if id == city_id:
			continue
		var site := state.building(id)
		if site == null and int(source["buildings"][id]["owner"]) == force.id and source["buildings"][id]["can_station_officers"]:
			return {"error": ERR_UNAVAILABLE, "reason": "The collapsing court still has an outlying garrison", "building": id}
	return {"error": OK}


static func collapse(state: GameState, terrain: RefCounted, force: GameState.Force, square: Vector2i, source: Dictionary, victor: GameState.Force = null) -> Dictionary:
	var events := [Feedback.realm_collapsed(state, force, square)]
	var tribal := (force.relation_flags & 4) != 0
	var dissolution := Coalition.court_lost(state, force, square, victor)
	if not dissolution.is_empty():
		events.append(dissolution)
	var lost_buildings: Array[int] = []
	var lost_armies: Array[int] = []
	for site: GameState.City in state.cities.values():
		if site.owner == force.id:
			lost_buildings.append(site.id)
	for site: GameState.Facility in state.facilities.values():
		if site.owner == force.id:
			lost_buildings.append(50 + site.id)
	for army: GameState.Army in state.armies.values():
		if army.owner == force.id:
			lost_armies.append(army.id)
	for army: GameState.Army in state.armies.values():
		if army.id in lost_armies:
			continue
		if army.order_type == Covert.INSTIGATION and force.id in [army.covert_target, army.covert_other_force]:
			Covert.begin_return(state, terrain, army)
		if army.target_army in lost_armies or (army.order_type == 38 and army.target_building in lost_buildings):
			var recalled := ArmyOrder.assign_return(state, army.id, terrain)
			if recalled != OK:
				return {"error": recalled, "reason": "An army's objective vanished when the other force collapsed"}
		elif army.combat_target in lost_armies or army.combat_target in lost_buildings:
			ArmyOrder.clear_lost_contact(army)
	for person: GameState.Person in state.persons.values():
		if person.status not in [7, 8, 9]:
			person.force_affinity[force.id] = 0
		if person.status == 4 and person.prisoner_force == force.id:
			person.prisoner_force = -1
			person.service_year_offset = 0
	for id in lost_armies:
		var unit: GameState.Army = state.armies[id]
		var liberated := Defeat.release_prisoners(state, terrain, id, unit.position)
		if liberated != OK:
			return {"error": liberated, "reason": "A prisoner of the collapsing force needs a receiving site", "army": id}
		var site: int = unit.personnel_site
		var field_army := (unit.military_flags & 2) == 0
		if field_army:
			var field_square := unit.position / 5
			site = terrain.region_location(field_square.y * terrain.width + field_square.x)
		var demobilized := _release_roster(state, source, unit, site, field_army, tribal)
		if demobilized != OK:
			return {"error": demobilized, "reason": "The collapsing force has troops outside the represented districts", "army": id}
		Engagement.apply(state, Engagement.prepare_clear(state, terrain, id))
		Construction.abandon_site(state, terrain, unit)
		state.armies.erase(id)
		if field_army:
			events.append({"type": "actor_removal", "army": id})
	for id in lost_buildings:
		var site := state.building(id)
		if site == null:
			continue
		var liberated := Defeat.release_prisoners(state, terrain, id, site.cell * 5 + Vector2i(2, 2))
		if liberated != OK:
			return {"error": liberated, "reason": "A prisoner of the collapsing force needs a receiving site", "building": id}
		var demobilized := _release_roster(state, source, site, id, true, tribal)
		if demobilized != OK:
			return {"error": demobilized, "reason": "The lost garrison cannot demobilize into its district", "building": id}
		site.owner = -1
		site.soldiers = 0
		site.secondary_soldiers = 0
		site.morale = 0
		site.commander = -1
		site.military_status = 1
		site.status_days = 0
		site.order_type = -1
		site.combat_target = -1
		site.military_flags &= 1
	for military: RefCounted in state.cities.values() + state.facilities.values():
		if military.combat_target in lost_armies or military.combat_target in lost_buildings:
			military.combat_target = -1
			military.military_flags &= ~(4 | 0x400000)
	events[0]["dependent_buildings"] = lost_buildings
	for other: GameState.Force in state.forces.values():
		if other.ai_rival_force == force.id:
			other.ai_rival_force = -1
		if other.relation_link == force.id:
			ReliefAgreement.clear(other)
		if other.corps_target_force == force.id or other.corps_target_site in lost_buildings:
			other.corps_policy = 0
			other.corps_target_force = -1
			other.corps_target_site = -1
	state.command_force_order.erase(force.id)
	preload("res://core/sim/campaign_journal.gd").collapse(state, force)
	state.forces.erase(force.id)
	if state.campaign_outcome() == GameState.Outcome.VICTORY:
		events.append(Feedback.campaign_victory(state, square))
	return {"error": OK, "events": events}


static func _release_roster(state: GameState, source: Dictionary, military: RefCounted, origin: int, demobilize: bool, tribal: bool) -> Error:
	if demobilize:
		if origin not in range(source["buildings"].size()):
			return ERR_UNAVAILABLE
		var district: GameState.City = state.cities.get(state.district_city(origin, source["buildings"][origin]["parent_city"]))
		if district == null:
			return ERR_UNAVAILABLE
		district.military_population = mini(500000, district.military_population + military.soldiers + military.secondary_soldiers)
	for id: int in military.officers:
		var officer: GameState.Person = state.persons[id]
		if tribal:
			remove_tribal_officer(state, officer, origin)
		else:
			var freed := Officers.release(state, officer, origin)
			if freed != OK:
				return freed
	military.officers.clear()
	return OK


static func remove_tribal_officer(state: GameState, officer: GameState.Person, site: int) -> void:
	ArmyDefinitions.new(state.scenario_id).remove_rank(officer)
	officer.status = 8
	officer.prisoner_force = -1
	for treasure: GameState.Treasure in Treasures.held_by(state, officer.id):
		Treasures.leave_at(state, treasure, site)
