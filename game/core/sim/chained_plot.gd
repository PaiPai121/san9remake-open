extends RefCounted
## The introductory plot and Lü Bu's coup are separate command-period events.

const Battle = preload("res://core/sim/historical_battle.gd")
const Feedback = preload("res://core/rules/battle_feedback.gd")
const Journal = preload("res://core/sim/campaign_journal.gd")
const Officers = preload("res://core/sim/officer_lifecycle.gd")
const Corps = preload("res://core/commands/corps_assignment.gd")
const Compatibility = preload("res://core/rules/patrol.gd")
const Stage = GameState.ChainedPlotStage
const DONG_ZHUO := 68
const LU_BU := 3
const WANG_YUN := 171
const SUPPORTERS := [171, 266]
const OPPONENTS := [69, 236, 392, 160, 417, 42, 292]


static func settle(state: GameState, terrain: CampaignTerrain) -> Dictionary:
	if state.story_mode != GameState.StoryMode.HISTORICAL or state.head_mode in [2, 9] or state.chained_plot_stage == Stage.CLOSED:
		return {"error": OK}
	var people := {}
	for person: GameState.Person in state.persons.values():
		if person.character_key in [DONG_ZHUO, LU_BU, WANG_YUN]:
			people[person.character_key] = person
	var ruler: GameState.Person = people.get(DONG_ZHUO)
	var successor: GameState.Person = people.get(LU_BU)
	var minister: GameState.Person = people.get(WANG_YUN)
	var realm: GameState.Force = Battle.realm(state, state.person_force(ruler.id)) if ruler != null else null
	var reigning := realm != null and ruler.status == 0 and realm.ruler == ruler.id
	var conspirators := reigning and _serving(state, successor, realm) and _serving(state, minister, realm)
	var court: GameState.City = state.cities.get(state.emperor_city)
	var holds_court := court != null and Battle.realm(state, court.owner) == realm and not state.han_dynasty_abolished
	if state.chained_plot_stage == Stage.UNSTARTED:
		if not conspirators or not holds_court or state.year < 192 or (state.year == 192 and state.month < 4):
			return {"error": OK}
		if realm.reputation >= 1000 and (successor.force_affinity[realm.id] >= 95 or minister.force_affinity[realm.id] >= 95):
			return {"error": OK}
		state.chained_plot_stage = Stage.STARTED
		Journal.historical_narration(state, realm, 11407)
		return _outcome([_event(realm.id, court.cell, [Battle.dialog(7520), {"type": "movie", "id": 4}])])
	state.chained_plot_stage = Stage.CLOSED
	if not state.han_dynasty_abolished:
		if not reigning:
			return _outcome([_event(-1, Vector2i.ZERO, [Battle.dialog(9349, "res://imported/messages/sound_2.wav")])])
		if not conspirators:
			return _outcome([_event(realm.id, Vector2i.ZERO, [Battle.dialog(9350, "res://imported/messages/sound_2.wav")])])
	if not holds_court:
		for person: GameState.Person in state.persons.values():
			if person.character_key in [563, 564, 565] and person.status == 9:
				var emperor := Feedback._person_name(Feedback._officer_name(person))
				return _outcome([_event(-1, Vector2i.ZERO, [Battle.dialog(9351, "res://imported/messages/sound_2.wav", {0x01da: emperor})])])
		return _outcome([])
	return _coup(state, terrain, realm, ruler, successor, court.cell)


static func _coup(state: GameState, terrain: CampaignTerrain, realm: GameState.Force, ruler: GameState.Person, successor: GameState.Person, square: Vector2i) -> Dictionary:
	var names := {0x01da: Feedback._person_name(Feedback._officer_name(ruler))}
	var messages: Array[Dictionary] = [Battle.dialog(7521), {"type": "movie", "id": 5},
		{"type": "officer_dialogue", "speaker": ruler.id, "force": realm.id, "sound_id": 4, "text": Battle.dialog(7192, "", names)["text"]},
		Battle.dialog(9348, "res://imported/messages/sound_2.wav", {0xd5: str(state.year).to_ascii_buffer(), 0xd7: str(state.month).to_ascii_buffer()})]
	for relative: GameState.Person in state.persons.values():
		if relative == ruler or relative == successor or relative.location != ruler.location or ruler.kinship_group < 0 or relative.kinship_group != ruler.kinship_group or not _serving(state, relative, realm):
			continue
		var death := Officers.resolve_death(state, terrain, relative)
		if death["error"] != OK:
			return death
	var changed := Corps.dissolve_officer_corps(state, successor)
	var death := Officers.resolve_death(state, terrain, ruler, {}, successor.id)
	if death["error"] != OK:
		return death
	ruler.location = -1
	for person: GameState.Person in state.persons.values():
		if Battle.realm(state, state.person_force(person.id)) != realm:
			continue
		var loyalty := int(person.force_affinity[realm.id])
		if person.character_key in SUPPORTERS:
			loyalty = maxi(96, loyalty)
		elif (ruler.kinship_group >= 0 and person.kinship_group == ruler.kinship_group) or person.character_key in OPPONENTS:
			loyalty = mini(80, loyalty)
		else:
			loyalty = maxi(0, loyalty - mini(50, Compatibility.compatibility_distance(successor.compatibility, person.compatibility)) / 2)
		person.force_affinity[realm.id] = loyalty
	Journal.historical_narration(state, realm, 11408)
	Journal.historical_succession(state, realm, ruler, successor)
	var events: Array[Dictionary] = [_event(realm.id, square, messages)]
	events.append_array(death["events"])
	return _outcome(events, changed)


static func _serving(state: GameState, person: GameState.Person, realm: GameState.Force) -> bool:
	return person != null and person.status in [0, 1, 2, 3] and Battle.realm(state, state.person_force(person.id)) == realm


static func _event(force: int, square: Vector2i, messages: Array[Dictionary]) -> Dictionary:
	return {"type": "chained_plot", "force": force, "square": square, "messages": messages}


static func _outcome(events: Array[Dictionary], changed: Array[int] = []) -> Dictionary:
	return {"error": OK, "events": events, "buildings": changed}
