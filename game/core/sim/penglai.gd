extends RefCounted
## The Langya exploration can reveal Wa and its port once per campaign.

const Feedback = preload("res://core/rules/battle_feedback.gd")
const Reputation = preload("res://core/rules/reputation.gd")
const Journal = preload("res://core/sim/campaign_journal.gd")
const PROVINCES := "res://imported/development/corps_city_targets.json"
const LANGYA := 86
const ORIGIN := CampaignLoader.WA_CITY


static func eligible(state: GameState, terrain: RefCounted, party: GameState.Army) -> bool:
	if party.exploration_site != LANGYA or state.head_mode in [2, 9] or state.cities.has(ORIGIN) \
			or terrain == null or not CampaignLoader.is_nationwide(state.campaign_id):
		return false
	var realm: GameState.Force = state.forces[state.forces[party.owner].parent_force]
	if realm.id != state.player_force or realm.reputation < 700:
		return false
	var areas: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PROVINCES))["provinces"]
	var controlled := {}
	for id: String in areas:
		var city: GameState.City = state.cities.get(int(id))
		var province: String = areas[id]
		var owner: GameState.Force = state.forces.get(city.owner) if city != null and city.military_status != 0 else null
		controlled[province] = controlled.get(province, true) and owner != null and owner.parent_force == realm.id
	if controlled.values().count(true) < 2:
		return false
	for army: GameState.Army in state.armies.values():
		if army.military_status != 0 and army.order_type in range(38, 53):
			var cell := army.position / 5
			if terrain.region_location(cell.y * terrain.width + cell.x) == ORIGIN:
				return false
	return true


static func reveal(state: GameState, party: GameState.Army) -> Dictionary:
	var realm: GameState.Force = state.forces[state.forces[party.owner].parent_force]
	var officer: GameState.Person = state.persons[party.officers[0]]
	var source := CampaignLoader.load_campaign(state.campaign_id)
	var wa: GameState.Force = source.forces[CampaignLoader.WA_FORCE]
	var city: GameState.City = source.cities[ORIGIN]
	var port: GameState.Facility = source.facilities[CampaignLoader.WA_PORT]
	city.soldiers = city.max_garrison
	city.defense_tactic = 26
	port.owner = wa.id
	if state.story_mode == GameState.StoryMode.FICTIONAL:
		wa.relations.fill(50)
	state.forces[wa.id] = wa
	state.cities[city.id] = city
	state.facilities[port.id] = port
	for person_id: int in city.officers:
		var participant: GameState.Person = source.persons[person_id]
		CampaignLoader.prepare_tribal_birth(participant, source.year)
		state.persons[person_id] = participant
	realm.base_reputation = mini(1000, realm.base_reputation + 10)
	realm.reputation = Reputation.calculate(state, realm.id)
	Journal.penglai(state, realm, officer)
	var date := {0xd5: str(state.year).to_ascii_buffer(), 0xd7: str(state.month).to_ascii_buffer()}
	var name := {0x1fc7: Feedback._name("name_inline_prefix", state.force_name_bytes(realm.id))}
	return {"type": "penglai", "force": realm.id, "square": CampaignLoader.exploration_site(state, LANGYA).cell,
		"cities": [city.id], "facilities": [port.id + 50], "messages": [
			{"type": "dialog", "text": Feedback._render_bytes(Feedback._source_text(0x1d66), {}, []), "sound_path": ""},
			{"type": "movie", "id": 10},
			{"type": "officer_dialogue", "speaker": officer.id, "force": realm.id, "text": Feedback._render_bytes(Feedback._source_text(0x248c), {}, [])},
			{"type": "dialog", "sound_id": 8, "text": Feedback._render_bytes(Feedback._colored_source_text(0x248d), date, [])},
			{"type": "dialog", "sound_id": 5, "text": Feedback._render_bytes(Feedback._source_text(0x246c), name, [])}]}
