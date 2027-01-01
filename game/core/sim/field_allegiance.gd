extends RefCounted
## Resolve an ordinary commander's defection after the encirclement roll.

const ArmyOrder = preload("res://core/commands/army_order.gd")
const Return = preload("res://core/commands/personnel_return.gd")
const Defeat = preload("res://core/sim/army_defeat.gd")
const Patrol = preload("res://core/rules/patrol.gd")
const Definitions = preload("res://core/data/army_definitions.gd")
const Feedback = preload("res://core/rules/battle_feedback.gd")
const Commander = preload("res://core/rules/city_commander.gd")


static func defect(state: GameState, terrain: RefCounted, army: GameState.Army, target: GameState.Force, solicited := false, pledged_loyalty := -1) -> Dictionary:
	var former: GameState.Force = state.forces[state.forces[army.owner].parent_force]
	var commander: GameState.Person = state.persons[army.officers[0]]
	if terrain == null or commander.status == 0 or commander.id == former.ruler:
		return {"error": ERR_UNAVAILABLE, "reason": "A ruler's defection requires the force succession rule", "military": army.id}
	var destination := Return.closest_owned_site(state, army.position, target.id)
	var receiving_site := state.building(destination)
	var home := destination if receiving_site is GameState.City else Return.closest_owned_site(state, army.position, target.id, true)
	if receiving_site == null or not state.cities.has(home):
		return {"error": ERR_UNAVAILABLE, "reason": "The defecting army needs a receiving garrison", "military": army.id}
	var receiving := Return.receiving_site(state, army)
	var followers: Array[int] = [commander.id]
	var departing: Array[int] = []
	for id: int in army.officers.slice(1):
		var officer: GameState.Person = state.persons[id]
		var loyalty := int(officer.force_affinity[former.id])
		var chance := ((target.reputation - former.reputation) / 50 - loyalty + 100) * (16 - officer.honor) / 2
		if loyalty < 100 and chance > 0 and state.rng.randi_range(0, 99) < chance:
			followers.append(id)
		else:
			departing.append(id)
	if not departing.is_empty():
		if state.building(receiving) == null:
			return {"error": ERR_UNAVAILABLE, "reason": "The officers staying loyal need a receiving garrison", "military": army.id}
		var returned := Return.to_site(state, terrain, receiving, army.position / 5, departing)
		if returned["error"] != OK:
			return returned
	var freed := Defeat.release_prisoners(state, terrain, army.id, army.position)
	if freed != OK:
		return {"error": freed, "reason": "The defecting army's prisoners need a receiving garrison", "military": army.id}
	var recalled := ArmyOrder.clear_departing_target(state, terrain, army.id)
	if recalled != OK:
		return {"error": recalled, "military": army.id}
	_transfer_resources(state, army, former, target)
	army.owner = target.id
	army.source_city = home
	army.officers.assign(followers)
	var definitions := Definitions.new(state.scenario_id)
	var ruler: GameState.Person = state.persons[target.ruler]
	for id: int in followers:
		var officer: GameState.Person = state.persons[id]
		definitions.remove_rank(officer)
		officer.status = 3
		officer.service_year_offset = maxi(state.year - 130, 0)
		officer.force_affinity[target.id] = pledged_loyalty if pledged_loyalty >= 0 else 75 + (50 - Patrol.compatibility_distance(officer.compatibility, ruler.compatibility)) / 2
		if solicited:
			officer.force_affinity[former.id] = 45
	var return_error := ArmyOrder.assign_return(state, army.id, terrain)
	if return_error == OK and destination != home and army.military_status not in [4, 7]:
		return_error = ArmyOrder.assign_friendly_advance(state, army.id, destination, 0, terrain)
	if return_error != OK:
		return {"error": return_error, "military": army.id}
	var messages: Array[Dictionary] = []
	if not solicited and (former.id == state.player_force or target.id == state.player_force):
		messages.append(Feedback.field_defection(state, former, target, commander, army.position / 5))
	return {"error": OK, "events": messages}


static func accept_scripted_officer(state: GameState, terrain: RefCounted, officer: GameState.Person, recipient: GameState.Force) -> Dictionary:
	var prior: GameState.Force = state.forces.get(state.person_force(officer.id))
	var no_events := {"error": OK, "events": []}
	if officer.status in [7, 8, 9] or prior != null and prior.parent_force == recipient.id and officer.status != 4:
		return no_events
	var unit: GameState.Army = state.armies.get(officer.location)
	if officer.status != 4 and unit != null and (unit.military_flags & 2) == 0 and unit.officers[0] == officer.id:
		return defect(state, terrain, unit, recipient, true, 100)
	var ruler: GameState.Person = state.persons[recipient.ruler]
	var site := ruler.location
	if state.armies.has(site):
		site = Return.receiving_site(state, state.armies[site])
	var home := state.building(site)
	if home == null:
		return {"error": ERR_UNAVAILABLE, "reason": "The submitting officer requires a friendly garrison", "person": officer.id}
	if officer.status != 4:
		if unit != null:
			unit.officers.erase(officer.id)
			if unit.officers.is_empty():
				state.armies.erase(unit.id)
		else:
			var former := state.building(officer.location)
			if former != null:
				former.officers.erase(officer.id)
				Commander.select(state, former)
	Definitions.new(state.scenario_id).remove_rank(officer)
	officer.status = 3
	officer.location = site
	officer.prisoner_force = -1
	officer.home_site = -1
	officer.service_year_offset = state.year - 130
	officer.force_affinity[recipient.id] = 100
	home.officers.append(officer.id)
	Commander.select(state, home)
	return no_events


static func _transfer_resources(state: GameState, army: GameState.Army, former: GameState.Force, target: GameState.Force) -> void:
	var total := 0
	for group: Dictionary in [state.cities, state.facilities, state.armies]:
		for unit: RefCounted in group.values():
			if unit.owner == army.owner and unit.military_status != 0:
				total += unit.soldiers + unit.secondary_soldiers
	var part := roundi((army.soldiers + army.secondary_soldiers) * 250.0 / total)
	var funds := roundi(former.funds * part / 500.0)
	var food := roundi(former.food * part / 500.0)
	former.funds -= funds
	former.food -= food
	target.funds = mini(1000000, target.funds + funds)
	target.food = mini(1000000, target.food + food)
