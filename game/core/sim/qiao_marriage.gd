extends RefCounted
## The Sun court's quarterly marriage celebration.

const History = preload("res://core/sim/historical_battle.gd")
const Journal = preload("res://core/sim/campaign_journal.gd")
const Reputation = preload("res://core/rules/reputation.gd")
const Text = preload("res://core/rules/battle_feedback.gd")
const YANG_CITIES_EXCEPT_LUJIANG := [22, 23, 24, 25, 26]
const BIOGRAPHIES := {63: "ruler", 91: "companion", 567: "elder", 568: "younger", 60: "rival"}


static func settle(state: GameState, scenario_start: Vector3i) -> Dictionary:
	if (state.qiao_marriage_completed or state.head_mode in [2, 9] or state.story_mode != GameState.StoryMode.HISTORICAL
			or scenario_start.x > 199 or state.year > 209):
		return {}
	var roles := {}
	for person: GameState.Person in state.persons.values():
		if BIOGRAPHIES.has(person.character_key) and not roles.has(BIOGRAPHIES[person.character_key]):
			roles[BIOGRAPHIES[person.character_key]] = person
	var ruler: GameState.Person = roles.get("ruler")
	var companion: GameState.Person = roles.get("companion")
	var elder: GameState.Person = roles.get("elder")
	var younger: GameState.Person = roles.get("younger")
	if (ruler == null or ruler.status != 0 or companion == null or companion.status not in [0, 1, 2, 3]
			or elder == null or elder.status == 8 or younger == null or younger.status == 8):
		return {}
	var court := History.realm(state, state.person_force(ruler.id))
	if (court == null or (court.id != state.player_force and (court.relation_flags & 1) == 0)
			or History.realm(state, state.person_force(companion.id)) != court):
		return {}
	for id: int in YANG_CITIES_EXCEPT_LUJIANG:
		var city: GameState.City = state.cities.get(id)
		if city == null or city.military_status == 0 or History.realm(state, city.owner) != court:
			return {}
	state.qiao_marriage_completed = true
	ruler.lifespan = mini(7, ruler.lifespan + 3)
	companion.lifespan = mini(7, companion.lifespan + 3)
	court.base_reputation = mini(1000, court.base_reputation + 20)
	court.reputation = Reputation.calculate(state, court.id)
	var date := {0xd5: str(state.year).to_ascii_buffer(), 0xd7: str(state.month).to_ascii_buffer()}
	var name := {0x1fc7: Text._name("name_inline_prefix", state.force_name_bytes(court.id))}
	var messages: Array[Dictionary] = [
		History.dialog(7532),
		{"type": "movie", "id": 16},
		History.dialog(9371, "res://imported/messages/sound_27.wav", date),
		History.dialog(9324, "res://imported/development/sound_5.wav", name),
	]
	var rival: GameState.Person = roles.get("rival")
	if rival != null and rival.status == 0:
		var rival_court := History.realm(state, state.person_force(rival.id))
		if rival_court != null and rival_court != court:
			var relation := maxi(0, int(court.relations[rival_court.id]) - 25)
			court.relations[rival_court.id] = relation
			rival_court.relations[court.id] = relation
			messages.append(History.dialog(9373, "res://imported/development/sound_6.wav"))
	Journal.historical_narration(state, court, 11418)
	var site := state.building(ruler.location)
	var square: Vector2i = site.cell if site != null else state.armies[ruler.location].position / 5
	return {"type": "qiao_marriage", "force": court.id, "square": square, "messages": messages}
