extends RefCounted
## Officer service begins on New Year's Day. Natural mortality runs at seasonal
## openings once a full year has elapsed from the scenario start.

const Commander = preload("res://core/rules/city_commander.gd")
const Compatibility = preload("res://core/rules/patrol.gd")
const Feedback = preload("res://core/rules/battle_feedback.gd")
const ArmyDefinitions = preload("res://core/data/army_definitions.gd")
const Succession = preload("res://core/sim/ruler_succession.gd")
const ActingRuler = preload("res://core/sim/acting_ruler.gd")
const Treasures = preload("res://core/rules/treasures.gd")
const ArmyDefeat = preload("res://core/sim/army_defeat.gd")
const ArmyOrder = preload("res://core/commands/army_order.gd")
const PersonnelReturn = preload("res://core/commands/personnel_return.gd")
const Coalition = preload("res://core/sim/coalition_lifecycle.gd")
const Corps = preload("res://core/commands/corps_assignment.gd")
const Collapse = preload("res://core/sim/force_collapse.gd")
const Journal = preload("res://core/sim/campaign_journal.gd")


static func resolve_mortality(state: GameState, terrain: RefCounted = null, choices: Dictionary = {}) -> Dictionary:
	var events: Array[Dictionary] = []
	if state.companion_no_natural_death or state.head_mode in [1, 2, 9]:
		return {"error": OK, "events": events}
	for id: int in state.persons:
		var person: GameState.Person = state.persons[id]
		if person.status not in range(8) or (state.building(person.location) == null and not state.armies.has(person.location)):
			continue
		var force: GameState.Force = state.forces.get(state.person_force(id))
		if force != null:
			var realm: GameState.Force = state.forces[force.parent_force]
			if (realm.relation_flags & 4) != 0 or (person.status == 0 and (realm.id == state.player_force or (realm.relation_flags & 1) != 0)):
				continue
		var age := state.year - 129 - person.birth_year_offset
		if death_chance(age, person.lifespan) <= state.rng.randi_range(0, 99):
			continue
		var resolved := resolve_death(state, terrain, person, choices)
		if resolved["error"] != OK:
			return resolved
		events.append_array(resolved["events"])
		if state.campaign_outcome() != GameState.Outcome.IN_PROGRESS:
			break
	return {"error": OK, "events": events}


static func resolve_death(state: GameState, terrain: RefCounted, person: GameState.Person, choices: Dictionary = {}, historical_heir := -1) -> Dictionary:
	var site := state.building(person.location)
	var army: GameState.Army = state.armies.get(person.location)
	var former_status := person.status
	var owner: GameState.Force = state.forces.get(state.person_force(person.id))
	var realm: GameState.Force = state.forces.get(owner.parent_force) if owner != null else null
	var succession := realm != null and (person.status == 0 or (person.status == 4 and (realm.captive_ruler == person.id or realm.ruler == person.id)))
	var choosing := succession and realm.id == state.player_force
	var square: Vector2i = site.cell if site != null else army.position / 5
	var estate_site: int = person.location if site != null else army.service_site()
	var events: Array[Dictionary] = []
	var heir := -1
	if succession and historical_heir >= 0:
		heir = historical_heir
		var heir_force: GameState.Force = state.forces.get(state.person_force(heir))
		if heir_force == null or heir_force.parent_force != realm.id:
			return {"error": ERR_INVALID_PARAMETER, "reason": "The historical successor is outside the court"}
	elif succession:
		var heirs := Succession.candidates(state, realm, person, choosing and not choices.has(person.id))
		var death := Feedback.ruler_death(person, realm.id, square)
		if not heirs.is_empty() and choosing and not choices.has(person.id):
			return {"error": ERR_BUSY, "choice": "ruler_successor", "person": person.id, "force": realm.id,
				"candidates": heirs, "death": death, "campaign": state}
		heir = int(choices.get(person.id, -1)) if choosing else -1
		if heir >= 0 and heir not in heirs:
			return {"error": ERR_INVALID_PARAMETER, "reason": "The chosen officer cannot inherit the realm", "person": heir}
		if heir < 0 and not heirs.is_empty():
			heir = heirs[0]
		events.append(death)
	elif former_status in [1, 2, 3, 4, 5]:
		events.append(Feedback.officer_death(state, person, state.building(estate_site), square))
	var recipient := realm.ruler if realm != null else -1
	if former_status == 4:
		var captor: GameState.Force = state.forces.get(site.owner if site != null else army.owner)
		recipient = state.forces[captor.parent_force].ruler if captor != null else -1
	if succession and former_status != 4:
		recipient = heir
	if former_status in [0, 1, 2, 3]:
		if site != null:
			site.officers.erase(person.id)
			if site.commander == person.id:
				site.commander = -1
				Commander.select(state, site)
		else:
			var commanded: bool = army.officers[0] == person.id
			army.officers.erase(person.id)
			if commanded:
				var disposition := reorganize_army(state, terrain, army)
				if disposition != OK:
					return {"error": disposition, "reason": "A death requires its unit to reorganize", "person": person.id}
	ArmyDefinitions.new(state.scenario_id).remove_rank(person)
	person.status = 8
	person.prisoner_force = -1
	if succession:
		var dissolution := Coalition.ruler_died(state, realm, person, square)
		if not dissolution.is_empty():
			events.append(dissolution)
		if heir >= 0:
			var next: GameState.Person = state.persons[heir]
			var buildings := Succession.appoint(state, realm, next, historical_heir < 0)
			if historical_heir < 0:
				var succeeded := Feedback.ruler_succeeded(state, realm, person, next, square)
				succeeded["dependent_buildings"] = buildings
				events.append(succeeded)
				Journal.historical_succession(state, realm, person, next)
		else:
			for id in Corps.corps_ids(state, realm.id):
				Corps.dissolve(state, state.forces[id])
			var retired := Collapse.collapse(state, terrain, realm, square, CampaignLoader.region_reference(state.scenario_id))
			if retired["error"] != OK:
				return retired
			events.append_array(retired["events"])
	elif realm != null and realm.ruler == person.id:
		var acting := ActingRuler.appoint(state, realm, person.id, false, square)
		if acting["error"] != OK:
			return acting
		events.append_array(acting["events"])
		recipient = realm.ruler
	for treasure: GameState.Treasure in Treasures.held_by(state, person.id):
		if recipient >= 0 and recipient != person.id:
			Treasures.give(state, treasure, recipient)
		else:
			Treasures.leave_at(state, treasure, estate_site)
	return {"error": OK, "events": events}


static func reorganize_army(state: GameState, terrain: RefCounted, army: GameState.Army) -> Error:
	if not army.officers.is_empty():
		var replacement := Commander.best_officer(state, army.officers)
		army.officers.erase(replacement)
		army.officers.push_front(replacement)
		return OK
	if (army.military_flags & 2) == 0:
		if terrain == null:
			return ERR_UNAVAILABLE
		var square := army.position / 5
		var disposition := ArmyDefeat.dispersal_destination(state, terrain, army, square.y * terrain.width + square.x)
		return disposition["error"] if disposition["error"] != OK else ArmyDefeat.disperse(state, terrain, army, disposition["region"])
	var cleared := ArmyOrder.clear_departing_target(state, terrain, army.id)
	if cleared == OK:
		state.armies.erase(army.id)
	return cleared


static func death_chance(age: int, lifespan: int) -> int:
	return 100 if age >= 100 else clampi((age - 35 - lifespan * 6) * 3, 0, 100)


static func introduce_officers(state: GameState) -> Dictionary:
	var reference := CampaignLoader.region_reference(state.scenario_id)
	var careers: Dictionary = reference["officer_careers"]
	var ids := state.persons.keys()
	ids.sort()
	var events: Array[Dictionary] = []
	for id: int in ids:
		var person: GameState.Person = state.persons[id]
		if person.status != 7:
			continue
		var debut := person.birth_year_offset + 144 if state.registered_officer_texts.has(str(id)) else int(careers[str(id)]["debut_year"])
		if state.year < debut:
			continue
		var patron: GameState.Person = state.persons.get(person.parent)
		if patron == null or patron.status == 8:
			patron = _senior_relative(state, ids, person)
			var ruler := _senior_relative(state, ids, person, true)
			if ruler != null:
				patron = ruler
			else:
				person.location = _residence(state, patron) if patron != null else person.location
				person.status = 6
				_reset_affinities(state, person, reference, -1)
				continue
		var captive_with_allegiance := patron.status == 4 and patron.prisoner_force >= 0
		if captive_with_allegiance:
			var receiver := _captive_parent_reception(state, patron, reference)
			if receiver < 0:
				return {"error": ERR_UNAVAILABLE, "reason": "No site of the captive parent's corps can receive an officer", "person": id}
			person.location = receiver
		elif patron.status in [0, 1, 2, 3, 5]:
			var residence := _residence(state, patron)
			if residence >= 0:
				person.location = residence
		var owner := -1
		if captive_with_allegiance or patron.status in [0, 1, 2, 3]:
			var site := state.building(person.location)
			owner = site.owner if site != null else int(reference["buildings"][person.location]["owner"])
			if site != null and state.forces.has(owner):
				var force: GameState.Force = state.forces[owner]
				site.officers.append(id)
				person.status = 3
				person.service_year_offset = state.year - 130
				if force.parent_force == state.player_force or (force.relation_flags & 1) != 0:
					events.append(Feedback.officer_comes_of_age(state, state.forces[force.parent_force], person, site.cell))
			if site != null and owner >= 0:
				Commander.select(state, site)
		else:
			person.status = 6
		_reset_affinities(state, person, reference, owner)
	return {"error": OK, "events": events}


static func _captive_parent_reception(state: GameState, parent: GameState.Person, reference: Dictionary) -> int:
	var escort: GameState.Army = state.armies.get(parent.location)
	if escort != null:
		return PersonnelReturn.closest_owned_site(state, escort.position, parent.prisoner_force)
	var prison := state.building(parent.location)
	if prison != null:
		return PersonnelReturn.closest_owned_site(state, prison.cell * 5 + Vector2i(2, 2), parent.prisoner_force)
	if parent.location in range(reference["buildings"].size()):
		var center: Array = reference["buildings"][parent.location]["center"]
		return PersonnelReturn.closest_owned_site(state, Vector2i(center[0], center[1]), parent.prisoner_force)
	return -1


static func _senior_relative(state: GameState, ids: Array, person: GameState.Person, rulers_only := false) -> GameState.Person:
	var bloodline := person.kinship_group
	if bloodline < 0:
		return null
	var eldest: GameState.Person
	for id: int in ids:
		var relative: GameState.Person = state.persons[id]
		if relative.status not in [0, 1, 2, 3, 5] or (rulers_only and relative.status != 0) or relative.kinship_group != bloodline:
			continue
		if eldest == null or relative.birth_year_offset < eldest.birth_year_offset:
			eldest = relative
	return eldest


static func _residence(state: GameState, person: GameState.Person) -> int:
	var unit: GameState.Army = state.armies.get(person.location)
	if unit != null:
		return unit.personnel_site if unit.personnel_site >= 0 else unit.source_city
	return person.location


static func _reset_affinities(state: GameState, person: GameState.Person, reference: Dictionary, owner: int) -> void:
	var live: GameState.Force = state.forces.get(owner)
	var realm := live.parent_force if live != null else (int(reference["forces"][owner]["parent"]) if owner >= 0 else -1)
	for id: int in reference["forces"].size():
		if bool(reference["forces"][id]["valid"]):
			person.force_affinity[id] = 50
	if realm >= 0:
		var force: GameState.Force = state.forces.get(realm)
		var ruler_id := force.ruler if force != null else int(reference["forces"][realm]["ruler"])
		var ruler: GameState.Person = state.persons[ruler_id]
		var distance := mini(50, Compatibility.compatibility_distance(person.compatibility, ruler.compatibility))
		person.force_affinity[realm] = 75 + (50 - distance) / 2
