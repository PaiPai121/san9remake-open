extends RefCounted
## The ruler of Liu Bei's court can receive Sun Shangxiang at a seasonal opening.

const Battle = preload("res://core/sim/historical_battle.gd")
const Commander = preload("res://core/rules/city_commander.gd")
const Corps = preload("res://core/commands/corps_assignment.gd")
const Lifecycle = preload("res://core/sim/officer_lifecycle.gd")
const Definitions = preload("res://core/data/army_definitions.gd")
const Availability = preload("res://core/rules/tactic_availability.gd")
const Journal = preload("res://core/sim/campaign_journal.gd")
const Agreement = preload("res://core/rules/relief_agreement.gd")
const Text = preload("res://core/rules/battle_feedback.gd")
const NOTICE := "res://imported/messages/sound_27.wav"
const BINDINGS := {36: "recipient", 538: "bride", 62: "sun_line"}


static func settle(state: GameState, terrain: RefCounted) -> Dictionary:
	if (state.sun_marriage_completed or state.head_mode in [2, 9]
			or state.story_mode != GameState.StoryMode.HISTORICAL or state.year > 209):
		return {"error": OK}
	var roles := {}
	for person: GameState.Person in state.persons.values():
		if BINDINGS.has(person.character_key) and not roles.has(BINDINGS[person.character_key]):
			roles[BINDINGS[person.character_key]] = person
	var ruler: GameState.Person = roles.get("recipient")
	var bride: GameState.Person = roles.get("bride")
	var family: GameState.Person = roles.get("sun_line")
	if ruler == null or ruler.status != 0 or bride == null or bride.status not in [1, 2, 3] or family == null:
		return {"error": OK}
	var realm := Battle.realm(state, state.person_force(ruler.id))
	var donor: GameState.Force
	var roots := 0
	var order := state.forces.keys()
	order.sort()
	for id: int in order:
		var court: GameState.Force = state.forces[id]
		if court.parent_force != court.id:
			continue
		roots += 1
		if donor == null and state.persons[court.ruler].kinship_group == family.kinship_group:
			donor = court
	if (roots < 3 or realm == null or donor == null or Battle.realm(state, state.person_force(bride.id)) != donor
			or int(realm.relations[donor.id]) <= 70):
		return {"error": OK}
	var destination_id := ruler.location
	var ruler_army: GameState.Army = state.armies.get(ruler.location)
	if ruler_army != null:
		var service := state.building(ruler_army.service_site())
		if Battle.is_garrison(service) and Battle.realm(state, service.owner) == realm:
			destination_id = ruler_army.service_site()
	var old_id := bride.location
	var changed: Array[int] = []
	if bride.status == 1:
		changed = Corps.dissolve_officer_corps(state, bride)
	if old_id != destination_id:
		var origin := state.building(old_id)
		if origin != null:
			origin.officers.erase(bride.id)
			if origin.commander == bride.id:
				origin.commander = -1
				Commander.select(state, origin)
			changed.append(old_id)
		else:
			var unit: GameState.Army = state.armies[old_id]
			var in_command: bool = unit.officers[0] == bride.id
			unit.officers.erase(bride.id)
			if in_command:
				var result := Lifecycle.reorganize_army(state, terrain, unit)
				if result != OK:
					return {"error": result, "reason": "The departing officer's military group could not be reorganized"}
		bride.location = destination_id
	Definitions.new(state.scenario_id).remove_rank(bride)
	bride.status = 3
	bride.home_site = -1
	bride.formation_position = 9
	bride.service_year_offset = maxi(state.year - 130, 0)
	bride.timer_days = 0
	bride.force_affinity[realm.id] = 150
	var destination := state.building(destination_id)
	if old_id != destination_id:
		if destination != null:
			destination.officers.append(bride.id)
			Commander.select(state, destination)
			changed.append(destination_id)
		else:
			ruler_army.officers.append(bride.id)
	if donor != realm:
		Agreement.set_relation(realm, donor, int(realm.relations[donor.id]) + 20)
	var player := realm.id == state.player_force or (realm.relation_flags & 1) != 0
	var learned := false
	if player:
		for officer: GameState.Person in [ruler, bride]:
			for tactic in [13, 1]:
				learned = Availability.learn(state, officer, tactic) or learned
	state.sun_marriage_completed = true
	Journal.historical_narration(state, realm, 11419)
	var date := {0xd5: str(state.year).to_ascii_buffer(), 0xd7: str(state.month).to_ascii_buffer()}
	var messages: Array[Dictionary] = []
	if player:
		messages.append(Battle.dialog(7533))
		messages.append({"type": "movie", "id": 17})
	messages.append(Battle.dialog(9374, NOTICE, date))
	if donor != realm:
		var donor_name := {0x1fc7: Text._name("name_inline_prefix", state.force_name_bytes(donor.id))}
		messages.append(Battle.dialog(9375, NOTICE, donor_name))
	if learned:
		messages.append(Battle.dialog(9376, "res://imported/development/sound_5.wav"))
	var square: Vector2i = destination.cell if destination != null else ruler_army.position / 5
	return {"error": OK, "buildings": changed,
		"event": {"type": "sun_marriage", "force": realm.id, "square": square, "messages": messages}}
